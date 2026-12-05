import os

os.environ.setdefault("AIZG_DATABASE_URL", "postgresql+psycopg://aizg:aizg@localhost:5432/aizg_test")
os.environ.setdefault("AIZG_SECRET_KEY", "test-secret")

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402

from app.auth import hash_pin  # noqa: E402
from app.db import Base, SessionLocal, engine  # noqa: E402
from app.main import app  # noqa: E402
from app.models import Staff  # noqa: E402


@pytest.fixture()
def client():
    Base.metadata.drop_all(engine)
    Base.metadata.create_all(engine)
    with SessionLocal() as db:
        db.add(Staff(name="老板", pin_hash=hash_pin("1234"), role="owner"))
        db.add(Staff(name="妈妈", pin_hash=hash_pin("5678"), role="cashier"))
        db.commit()
    c = TestClient(app)
    r = c.post("/auth/login", json={"name": "老板", "pin": "1234"})
    assert r.status_code == 200, r.text
    c.headers["Authorization"] = "Bearer " + r.json()["token"]
    yield c


def ok(r, code=200):
    assert r.status_code == code, r.text
    return r.json()


@pytest.fixture()
def goods(client):
    """金针菇 大包/小包 两个规格，带成本和公式；香菇 只有大单位、固定价。"""
    cat = ok(client.post("/categories", json={"name": "菌菇"}))
    jzg = ok(
        client.post(
            "/products",
            json={
                "name": "金针菇",
                "category_id": cat["id"],
                "specs": [
                    {
                        "name": "大包", "big_unit": "件", "small_unit": "包", "per_big": "10",
                        "small_jin": "5", "default_sell": "small", "cost_big": 20000,
                        "big_mode": "mul", "big_value": "1.2", "big_round": "up",
                        "small_mode": "add", "small_value": "3", "small_round": "down",
                        "opening_stock": "100",
                    },
                    {
                        "name": "小包", "big_unit": "件", "small_unit": "包", "per_big": "40",
                        "small_jin": "1", "default_sell": "big", "cost_big": 10000,
                        "big_mode": "add", "big_value": "10",
                    },
                ],
            },
        )
    )
    xg = ok(
        client.post(
            "/products",
            json={"name": "香菇", "specs": [{"big_unit": "件", "big_mode": "fixed", "big_value": "85"}]},
        )
    )
    return {
        "big": jzg["specs"][0]["id"],
        "small": jzg["specs"][1]["id"],
        "xg": xg["specs"][0]["id"],
        "product": jzg,
    }
