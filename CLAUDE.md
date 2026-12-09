# AI掌柜

农批档口的开单、赊账、还款系统，替换商业软件「菜小秘」。服务器放在家里 NAS（Docker），客户端用 Flutter（先 Windows，再安卓平板）。

- `server/`：FastAPI + SQLAlchemy 2 + PostgreSQL。金额一律存「分」（整数），数量 Numeric(14,3)。
- 设计文档：https://claude.ai/artifact/CWavwZRKyE33BbeqHZKDhH ；界面样稿：https://claude.ai/artifact/636Xtam2P748J7VHrpD5xT
- 跟用户交流用中文。

## 写代码的方法（.claude/skills 里装好的）

- 新功能、修 bug：用 `test-driven-development`，先写会失败的测试，看它失败，再写代码。
- 遇到 bug 或测试失败：用 `systematic-debugging`，先找根因再改。
- 说「好了 / 通过了」之前：用 `verification-before-completion`，当场跑命令拿证据。
- 大块新功能：`brainstorming` → `writing-plans` → `executing-plans`。需求已经在设计文档里定好的，不要重新问。
- Flutter / 网页界面：`frontend-design`；网页自动化测试：`webapp-testing`。
- 界面审查、打磨：`impeccable`（critique / audit / polish / layout / typeset / animate，按 Operate 模式）、`design-critique`（结构化挑问题）。impeccable 没装 scripts，按它的「Launcher unavailable」流程走。
- 这些 skill 里写的 `superpowers:xxx` 指的就是这里同名的 skill。

## 看真实画面（开发预览版）

debug 桌面版启动时开一个只听本机的截图接口 `http://127.0.0.1:8770`（被 Windows 保留就自动换端口，实际地址写在 client/.shots/port.txt）（代码 client/lib/dev/shot_api.dart，release 不带）：
`/pages`、`/keys`、`/go?page=订单`、`/tap?key=nav.订单`、`/back`、`/shot?page=订单&name=xx&scale=1`（返回 PNG，同时存到 client/.shots/xx.png，已 gitignore）。
在用户电脑上用 `curl -o x.png "http://127.0.0.1:8770/shot?page=..."` 或直接读 client/.shots/。

## 自动热重载（dev_reload.py）

在 `client` 目录下跑 `python tool/dev_reload.py`（纯标准库，Windows 专用）：它启动 `flutter run -d windows --machine`，每 10 秒 `git pull --ff-only`，按改动文件自动选动作——只改 `client/lib` 就热重载（秒级、界面不关），改 `pubspec.*` 先 `pub get` 再热重启，改 `client/windows/**` 原生代码整轮重编，只改 `server/` 或文档则不刷新。远端 push 完，本机不用手动重启就能看到新界面。

拉之前它会先还原 flutter 自己改写的 `pubspec.lock` 和 `generated_plugin_registrant.*` / `generated_plugins.cmake`（走国内镜像会改写 lock，导致 `--ff-only` 冲突）。

限制：编译失败脚本直接退出、不会重试；只 pull 不 push；没有单例锁，别开两个窗口。

## 规矩

- 先提方案，用户同意再动手（设计文档里已定的除外）。
- 不抓包菜小秘的接口，不反编译。
- 不读 `E:\菜小秘\config.json`（可能有密钥）。
- 删数据一律软删除（active / status），每次改动写 audit_log。

## 跑测试

```bash
cd server && python -m pytest -q        # 需要本地 PostgreSQL，库 aizg_test，用户 aizg/aizg
```
