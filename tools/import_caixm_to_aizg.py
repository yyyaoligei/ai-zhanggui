"""把菜小秘的买家名和货品导进 AI掌柜（走服务器接口，不碰数据库）。

双击同目录的「导入菜小秘到AI掌柜.bat」，或者：
    python import_caixm_to_aizg.py

- 只读两个文件：E:\\菜小秘\\系统客户.csv（第一列客户名）和 E:\\菜小秘\\caixm_auto.py 里的 CATALOG
  （用语法解析读出，不运行那个文件）。
- 同名的买家 / 货品已经有了就跳过，可以放心重复跑。
- 旧数据里没有「1件=几包」，货品先记成 1，要在货品页里补上真实换算和成本（会标「待补」）。
- 只用 Python 自带的库。
"""
from __future__ import annotations

import ast
import csv
import getpass
import json
import sys
import urllib.error
import urllib.request
from pathlib import Path

SRC = Path(r"E:\菜小秘")


def parse_catalog(path: Path) -> dict[str, str]:
    tree = ast.parse(path.read_text("utf-8"))
    for node in tree.body:
        if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "CATALOG" for t in node.targets):
            return ast.literal_eval(node.value)
    raise ValueError("文件里没找到 CATALOG")


def read_buyers(path: Path) -> list[str]:
    names: list[str] = []
    with open(path, encoding="utf-8-sig", newline="") as f:
        for i, row in enumerate(csv.reader(f)):
            name = row[0].strip() if row else ""
            if name and not (i == 0 and name == "客户名") and name not in names:
                names.append(name)
    return names


def guess_category(name: str) -> str:
    if name.startswith("干"):
        return "干货"
    if "冻" in name:
        return "冻品"
    if name.startswith("野生"):
        return "野生菌"
    return "鲜菇"


class Api:
    def __init__(self, base: str):
        self.base = base.rstrip("/")
        self.token = ""

    def call(self, method: str, path: str, body=None):
        data = None if body is None else json.dumps(body).encode("utf-8")
        req = urllib.request.Request(self.base + path, data=data, method=method)
        req.add_header("Content-Type", "application/json")
        if self.token:
            req.add_header("Authorization", "Bearer " + self.token)
        try:
            with urllib.request.urlopen(req, timeout=20) as r:
                return json.loads(r.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            detail = e.read().decode("utf-8", "replace")
            try:
                detail = json.loads(detail).get("detail", detail)
            except ValueError:
                pass
            raise SystemExit(f"服务器报错（{e.code}）：{detail}")
        except urllib.error.URLError as e:
            raise SystemExit(f"连不上服务器 {self.base}：{e.reason}")


def normalize(server: str) -> str:
    s = server.strip() or "192.168.99.99:8686"
    if not s.startswith("http"):
        s = "http://" + s
    return s


def run(api: Api, buyers: list[str], catalog: dict[str, str]) -> tuple[int, int]:
    have_buyers = {b["name"] for b in api.call("GET", "/buyers?include_inactive=true")}
    have_products = {p["name"] for p in api.call("GET", "/products?include_inactive=true")}
    cats = {c["name"]: c["id"] for c in api.call("GET", "/categories")}

    added_p = 0
    for name, units in catalog.items():
        if name in have_products:
            continue
        cname = guess_category(name)
        if cname not in cats:
            cats[cname] = api.call("POST", "/categories", {"name": cname, "sort": 0})["id"]
        big, _, small = units.partition("/")
        api.call("POST", "/products", {
            "name": name, "category_id": cats[cname],
            "specs": [{"name": "", "big_unit": big, "small_unit": small, "per_big": "1", "default_sell": "big"}],
        })
        added_p += 1

    added_b = 0
    for i, name in enumerate(buyers):
        if name in have_buyers:
            continue
        api.call("POST", "/buyers", {"name": name})
        added_b += 1
        if added_b % 100 == 0:
            print(f"  买家已导入 {added_b} 个……")
    return added_b, added_p


def main() -> None:
    buyers_csv = SRC / "系统客户.csv"
    catalog_py = SRC / "caixm_auto.py"
    for p in (buyers_csv, catalog_py):
        if not p.exists():
            raise SystemExit(f"找不到 {p}")
    buyers = read_buyers(buyers_csv)
    catalog = parse_catalog(catalog_py)
    print(f"读到 {len(buyers)} 个买家、{len(catalog)} 个货品。")

    api = Api(normalize(input("服务器地址（直接回车 = 192.168.99.99:8686）：")))
    name = input("你的名字（登录用的）：").strip()
    pin = getpass.getpass("4 位密码（输入时不显示）：").strip()
    j = api.call("POST", "/auth/login", {"name": name, "pin": pin})
    api.token = j["token"]
    print("登录成功，开始导入……")
    b, p = run(api, buyers, catalog)
    print(f"好了：新导入买家 {b} 个、货品 {p} 个（已有的跳过）。")


if __name__ == "__main__":
    try:
        main()
    except SystemExit as e:
        if e.code not in (None, 0):
            print(e.code)
    except Exception as e:  # 别让窗口一闪就关
        print("出错了：", repr(e))
    input("按回车关闭")
