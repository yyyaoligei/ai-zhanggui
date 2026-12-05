"""买家、货品列表别一条一条去查（1300 个买家时会很慢）。"""
from sqlalchemy import event

from app.db import engine
from app.models import Buyer, DeliveryPoint
from app.db import SessionLocal


class QueryCounter:
    def __init__(self):
        self.n = 0

    def __enter__(self):
        event.listen(engine, "before_cursor_execute", self._on)
        return self

    def __exit__(self, *a):
        event.remove(engine, "before_cursor_execute", self._on)

    def _on(self, *a, **k):
        self.n += 1


def test_buyer_list_query_count_does_not_grow_with_buyers(client):
    with SessionLocal() as db:
        for i in range(60):
            b = Buyer(name=f"买家{i}", pinyin=f"MJ{i}")
            b.points.append(DeliveryPoint(name="天地", sort=0))
            db.add(b)
        db.commit()
    with QueryCounter() as qc:
        r = client.get("/buyers")
    assert r.status_code == 200
    assert len(r.json()) == 60
    assert qc.n < 10, f"列买家查了 {qc.n} 次数据库"


def test_product_list_query_count_does_not_grow_with_products(client):
    for i in range(30):
        r = client.post("/products", json={"name": f"货{i}", "specs": [{"big_unit": "件"}, {"name": "小", "big_unit": "件"}]})
        assert r.status_code in (200, 201), r.text
    with QueryCounter() as qc:
        r = client.get("/products")
    assert r.status_code == 200
    assert len(r.json()) == 30
    assert qc.n < 10, f"列货品查了 {qc.n} 次数据库"
