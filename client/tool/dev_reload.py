# -*- coding: utf-8 -*-
"""AI掌柜 开发预览：自动拉取 GitHub 最新代码并热重载 Windows 客户端。

只用 Python 标准库。用法（在 client 目录下）：
    python tool/dev_reload.py

做的事：
  1. 启动 `flutter run -d windows --machine`，从 stdout 读 JSON 事件拿 appId。
  2. 每 10 秒在仓库根目录 `git pull --ff-only`。
  3. 拉到新提交后：
       - 只改了 client/lib 等 Dart 代码  -> 热重载 (fullRestart=false)
       - 改了 pubspec.yaml / pubspec.lock -> flutter pub get + 热重启 (fullRestart=true)
       - 改了 client/windows 原生文件     -> 结束进程，重新 flutter run
       - 改了 client 下其它文件（资源等） -> 热重启
       - 只改了 server/docs 等           -> 不动客户端
"""
import json
import os
import shutil
import subprocess
import sys
import threading
import time
from datetime import datetime

POLL_SECONDS = 10

CLIENT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO_DIR = os.path.dirname(CLIENT_DIR)

try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception:
    pass


def log(msg):
    print(f"[{datetime.now():%H:%M:%S}] {msg}", flush=True)


def find_flutter():
    for name in ("flutter.bat", "flutter"):
        p = shutil.which(name)
        if p:
            return p
    fallback = r"E:\dev\flutter\bin\flutter.bat"
    if os.path.exists(fallback):
        return fallback
    log("找不到 flutter，请确认 E:\\dev\\flutter\\bin 在 PATH 里。")
    sys.exit(1)


FLUTTER = find_flutter()
ENV = dict(os.environ)
ENV.setdefault("PUB_HOSTED_URL", "https://pub.flutter-io.cn")
ENV.setdefault("FLUTTER_STORAGE_BASE_URL", "https://storage.flutter-io.cn")


def git(*args, check=False):
    r = subprocess.run(
        ["git", *args], cwd=REPO_DIR, capture_output=True,
        text=True, encoding="utf-8", errors="replace", env=ENV,
    )
    if check and r.returncode != 0:
        raise RuntimeError((r.stderr or r.stdout).strip())
    return r


def head():
    return git("rev-parse", "HEAD", check=True).stdout.strip()


class FlutterApp:
    def __init__(self):
        self.proc = None
        self.app_id = None
        self.started = threading.Event()
        self.exited = threading.Event()
        self._next_id = 1
        self._pending = {}  # request id -> description
        self._lock = threading.Lock()
        self.stopping = False

    def start(self):
        self.app_id = None
        self.started.clear()
        self.exited.clear()
        self.stopping = False
        log("正在启动 AI掌柜（flutter run -d windows），首次编译要一两分钟……")
        self.proc = subprocess.Popen(
            [FLUTTER, "run", "-d", "windows", "--machine"],
            cwd=CLIENT_DIR, env=ENV,
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, encoding="utf-8", errors="replace", bufsize=1,
        )
        threading.Thread(target=self._reader, daemon=True).start()

    def _reader(self):
        proc = self.proc
        for line in proc.stdout:
            line = line.strip()
            if not line:
                continue
            if not (line.startswith("[{") and line.endswith("}]")):
                # 非 JSON 的普通输出（编译日志等）
                print("    " + line, flush=True)
                continue
            try:
                msgs = json.loads(line)
            except ValueError:
                print("    " + line, flush=True)
                continue
            for m in msgs:
                self._handle(m)
        proc.wait()
        self.exited.set()

    def _handle(self, m):
        ev = m.get("event")
        params = m.get("params") or {}
        if ev == "app.start":
            self.app_id = params.get("appId")
        elif ev == "app.started":
            self.app_id = params.get("appId", self.app_id)
            log("AI掌柜 窗口已打开，开始每 10 秒检查 GitHub 更新。")
            self.started.set()
        elif ev == "app.progress":
            msg = params.get("message")
            if msg and params.get("finished") is not True:
                log("  " + msg)
        elif ev == "app.log":
            text = (params.get("log") or "").rstrip()
            if text:
                prefix = "  [错误] " if params.get("error") else "  [日志] "
                print(prefix + text, flush=True)
        elif ev == "daemon.logMessage":
            text = (params.get("message") or "").rstrip()
            if text and params.get("level") in ("error", "warning"):
                print("  [flutter] " + text, flush=True)
        elif ev == "app.stop":
            if params.get("error"):
                log("应用退出，错误：" + str(params.get("error")))
        elif "id" in m:
            desc = self._pending.pop(m["id"], None)
            if desc is None:
                return
            if "error" in m:
                log(f"{desc}失败：{m['error']}")
            else:
                res = m.get("result") or {}
                if isinstance(res, dict) and res.get("code", 0) != 0:
                    log(f"{desc}失败：{res.get('message')}")
                else:
                    log(f"{desc}完成。")

    def _send(self, method, params, desc):
        with self._lock:
            rid = self._next_id
            self._next_id += 1
            self._pending[rid] = desc
            payload = json.dumps([{"id": rid, "method": method, "params": params}])
            try:
                self.proc.stdin.write(payload + "\n")
                self.proc.stdin.flush()
            except (OSError, ValueError) as e:
                log(f"{desc}发送失败：{e}")

    def restart(self, full):
        if not self.app_id:
            log("应用还没启动好，跳过本次重载。")
            return
        desc = "热重启" if full else "热重载"
        self._send("app.restart",
                   {"appId": self.app_id, "fullRestart": full, "pause": False}, desc)

    def stop(self):
        if not self.proc or self.proc.poll() is not None:
            return
        self.stopping = True
        if self.app_id:
            self._send("app.stop", {"appId": self.app_id}, "停止应用")
            if self.exited.wait(15):
                return
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(self.proc.pid)],
                       capture_output=True)
        self.exited.wait(10)


def classify(files):
    """返回 'native' / 'deps' / 'restart' / 'reload' / None"""
    client = [f for f in files if f.startswith("client/")]
    if not client:
        return None
    if any(f.startswith("client/windows/") for f in client):
        return "native"
    if any(f in ("client/pubspec.yaml", "client/pubspec.lock") for f in client):
        return "deps"
    if all(f.startswith("client/lib/") for f in client):
        return "reload"
    if all(f.startswith(("client/lib/", "client/test/", "client/tool/",
                         "client/android/", "client/linux/"))
           or f.endswith(".md") for f in client):
        return "reload"
    return "restart"


# flutter 会自动改写的文件：pub get 走国内镜像会改 pubspec.lock 里的地址，
# flutter run 会重新生成插件注册文件（换行符不同）。pull 前先还原，避免 ff 失败。
GENERATED = [
    "client/pubspec.lock",
    "client/windows/flutter/generated_plugin_registrant.cc",
    "client/windows/flutter/generated_plugin_registrant.h",
    "client/windows/flutter/generated_plugins.cmake",
    "client/linux/flutter/generated_plugin_registrant.cc",
    "client/linux/flutter/generated_plugin_registrant.h",
    "client/linux/flutter/generated_plugins.cmake",
]


def restore_local_lock():
    dirty = [line[3:] for line in
             git("status", "--porcelain", "--", *GENERATED).stdout.splitlines()
             if line.startswith(" M")]
    if dirty:
        git("checkout", "--", *dirty)


def pull_once():
    """拉一次代码；有新提交返回 (old, new, files)，否则 None。"""
    old = head()
    restore_local_lock()
    r = git("pull", "--ff-only", "--quiet")
    if r.returncode != 0:
        err = (r.stderr or r.stdout).strip().splitlines()
        log("git pull 失败（稍后重试）：" + (err[-1] if err else "未知错误"))
        return None
    new = head()
    if new == old:
        return None
    files = git("diff", "--name-only", old, new).stdout.split()
    return old, new, files


def pub_get():
    log("pubspec 有变化，正在 flutter pub get ……")
    r = subprocess.run([FLUTTER, "pub", "get"], cwd=CLIENT_DIR, env=ENV,
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode != 0:
        log("flutter pub get 失败：\n" + (r.stdout + r.stderr)[-2000:])
        return False
    return True


def main():
    os.system("title AI掌柜 开发预览（关掉此窗口即停止）")
    log(f"仓库：{REPO_DIR}")
    try:
        log(f"当前提交：{git('log', '-1', '--format=%h %s').stdout.strip()}")
    except Exception:
        pass

    app = FlutterApp()
    app.start()
    last_poll = 0.0
    try:
        while True:
            if app.exited.is_set():
                if app.stopping:
                    app.start()
                else:
                    log("AI掌柜 窗口已关闭（或启动失败），预览结束。")
                    return
            if not app.started.is_set() or time.time() - last_poll < POLL_SECONDS:
                time.sleep(0.5)
                continue
            last_poll = time.time()
            try:
                got = pull_once()
            except Exception as e:
                log(f"检查更新出错：{e}")
                continue
            if not got:
                continue
            old, new, files = got
            subj = git("log", "-1", "--format=%h %s", new).stdout.strip()
            kind = classify(files)
            count = git("rev-list", "--count", f"{old}..{new}").stdout.strip()
            log(f"拉到 {count} 个新提交，已更新到 {subj}（改动 {len(files)} 个文件）")
            if kind is None:
                log("这次没有客户端改动，界面不用刷新。")
            elif kind == "reload":
                app.restart(full=False)
                log("已更新，正在热重载……")
            elif kind == "restart":
                app.restart(full=True)
                log("已更新，正在热重启……")
            elif kind == "deps":
                if pub_get():
                    app.restart(full=True)
                    log("依赖已更新，正在热重启……")
            elif kind == "native":
                log("改了 windows 原生文件，需要重新编译，正在重启 flutter run ……")
                app.stop()
                # 主循环看到 exited+stopping 后会重新 start
    except KeyboardInterrupt:
        log("收到 Ctrl+C，正在关闭 AI掌柜 ……")
        app.stop()


if __name__ == "__main__":
    main()
