"""从菜小秘 / AI菜 的旧文件导入买家名和货品。只读这两个文件，不碰别的。

    python -m scripts.import_caixm --buyers 系统客户.csv --catalog caixm_auto.py

- 买家：系统客户.csv 第一列是客户名，只导名字（旧欠款留在菜小秘）。
- 货品：caixm_auto.py 里的 CATALOG（货品 -> "件/包" 或 "斤"），用语法解析读出，不运行那个文件。
  每个货品建一个规格；分类按名字猜（干货 / 冻品 / 野生菌 / 鲜菇）。
  旧数据里没有「1件=几包」，导进来先记成 1，要在货品页里补上真实换算和成本。
- 同名的买家 / 货品已经有了就跳过，所以可以放心重复跑。
"""
from __future__ import annotations

import argparse
import ast
import csv
from decimal import Decimal
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import Buyer, Category, Product, Spec
from app.services.common import initials


def parse_catalog(path: Path) -> dict[str, str]:
    tree = ast.parse(Path(path).read_text("utf-8"))
    for node in tree.body:
        if isinstance(node, ast.Assign) and any(
            isinstance(t, ast.Name) and t.id == "CATALOG" for t in node.targets
        ):
            return ast.literal_eval(node.value)
    raise ValueError("文件里没找到 CATALOG")


def guess_category(name: str) -> str:
    if name.startswith("干"):
        return "干货"
    if "冻" in name:
        return "冻品"
    if name.startswith("野生"):
        return "野生菌"
    return "鲜菇"


def import_buyers(db: Session, path: Path) -> int:
    existing = set(db.scalars(select(Buyer.name)))
    added = 0
    with open(path, encoding="utf-8-sig", newline="") as f:
        for i, row in enumerate(csv.reader(f)):
            name = row[0].strip() if row else ""
            if not name or (i == 0 and name == "客户名") or name in existing:
                continue
            db.add(Buyer(name=name, pinyin=initials(name)))
            existing.add(name)
            added += 1
    db.flush()
    return added


def import_products(db: Session, catalog: dict[str, str]) -> int:
    existing = set(db.scalars(select(Product.name)))
    cats = {c.name: c for c in db.scalars(select(Category))}
    added = 0
    for name, units in catalog.items():
        if name in existing:
            continue
        cname = guess_category(name)
        if cname not in cats:
            cats[cname] = Category(name=cname)
            db.add(cats[cname])
            db.flush()
        big, _, small = units.partition("/")
        spec = Spec(name="", big_unit=big, small_unit=small, per_big=Decimal(1), default_sell="big")
        db.add(Product(name=name, pinyin=initials(name), category_id=cats[cname].id, specs=[spec]))
        existing.add(name)
        added += 1
    db.flush()
    return added


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--buyers", type=Path, help="系统客户.csv")
    ap.add_argument("--catalog", type=Path, help="caixm_auto.py")
    args = ap.parse_args()
    from app.db import SessionLocal

    with SessionLocal() as db:
        if args.buyers:
            print(f"买家：新导入 {import_buyers(db, args.buyers)} 个")
        if args.catalog:
            print(f"货品：新导入 {import_products(db, parse_catalog(args.catalog))} 个")
        db.commit()


if __name__ == "__main__":
    main()
