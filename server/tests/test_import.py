from sqlalchemy import select

from app.db import SessionLocal
from app.models import Buyer, Product
from scripts.import_caixm import guess_category, import_buyers, import_products, parse_catalog


def test_parse_catalog_reads_dict_without_running_code(tmp_path):
    f = tmp_path / "caixm_auto.py"
    f.write_text('import os\nos.system("echo bad")\nCATALOG = {"金针菇":"件/包","见手青":"斤"}  # 注释\n', "utf-8")
    assert parse_catalog(f) == {"金针菇": "件/包", "见手青": "斤"}


def test_guess_category():
    assert guess_category("干香菇") == "干货"
    assert guess_category("冻松茸A") == "冻品"
    assert guess_category("野生鸡枞") == "野生菌"
    assert guess_category("金针菇") == "鲜菇"


def test_import_buyers_skips_header_blank_and_duplicates(client, tmp_path):
    f = tmp_path / "c.csv"
    f.write_text("﻿客户名\r\n王清娥\r\n\r\nA115阿勇\r\n王清娥\r\n", "utf-8")
    with SessionLocal() as db:
        assert import_buyers(db, f) == 2
        assert import_buyers(db, f) == 0  # 再导一次不重复
        db.commit()
        names = db.scalars(select(Buyer.name).order_by(Buyer.id)).all()
        assert names == ["王清娥", "A115阿勇"]
        assert db.scalar(select(Buyer.pinyin).where(Buyer.name == "王清娥")) == "WQE"


def test_import_products_units(client):
    with SessionLocal() as db:
        n = import_products(db, {"金针菇": "件/包", "见手青": "斤", "干香菇": "斤"})
        assert n == 3
        assert import_products(db, {"金针菇": "件/包"}) == 0
        db.commit()
        p = db.scalar(select(Product).where(Product.name == "金针菇"))
        s = p.specs[0]
        assert (s.big_unit, s.small_unit, s.default_sell) == ("件", "包", "big")
        p2 = db.scalar(select(Product).where(Product.name == "见手青"))
        assert (p2.specs[0].big_unit, p2.specs[0].small_unit) == ("斤", "")
