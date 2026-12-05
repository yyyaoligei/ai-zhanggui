from conftest import ok


def test_spec_prices_and_stock(client, goods):
    big = goods["product"]["specs"][0]
    assert big["price_big"] == 24000  # 200 × 1.2
    assert big["price_small"] == 2300  # 20 + 3
    assert big["stock"] == "100.000" or float(big["stock"]) == 100
    assert goods["product"]["specs"][1]["price_big"] == 11000


def test_search_by_pinyin(client, goods):
    rows = ok(client.get("/products", params={"q": "JZG"}))
    assert [r["name"] for r in rows] == ["金针菇"]


def test_cost_preview_then_apply(client, goods):
    pl = ok(client.post("/pricelists", json={
        "name": "万象报价", "items": [{"spec_id": goods["big"], "big_mode": "add", "big_value": "20"}],
    }))
    changes = ok(client.post(f"/specs/{goods['big']}/cost-preview", json={"cost_big": 25000}))
    by = {(c["where"], c["unit"]): c for c in changes}
    assert by[("默认价", "big")]["after"] == 30000
    assert any(c["pricelist_id"] == pl["id"] and c["after"] == 27000 for c in changes)
    # 预览不落库
    p = ok(client.get(f"/products/{goods['product']['id']}"))
    assert p["specs"][0]["cost_big"] == 20000
    ok(client.put(f"/specs/{goods['big']}/cost", json={"cost_big": 25000}))
    p = ok(client.get(f"/products/{goods['product']['id']}"))
    assert p["specs"][0]["price_big"] == 30000


def test_price_order(client, goods):
    b = ok(client.post("/buyers", json={"name": "天地生鲜"}))
    r = ok(client.get("/price", params={"spec_id": goods["big"], "unit": "big", "buyer_id": b["id"]}))
    assert r == {"price": 24000, "source": "default"}
    ok(client.post("/orders", json={"buyer_id": b["id"], "lines": [
        {"spec_id": goods["big"], "sell_unit": "big", "qty": "1", "unit_price": 23000}]}))
    r = ok(client.get("/price", params={"spec_id": goods["big"], "unit": "big", "buyer_id": b["id"]}))
    assert r == {"price": 23000, "source": "last"}
    ok(client.post("/pricelists", json={"name": "天地", "buyer_ids": [b["id"]], "items": [
        {"spec_id": goods["big"], "big_mode": "fixed", "big_value": "220"}]}))
    r = ok(client.get("/price", params={"spec_id": goods["big"], "unit": "big", "buyer_id": b["id"]}))
    assert r == {"price": 22000, "source": "pricelist"}
    # 报价单上没设的小单位，退回上次价 / 默认价
    r = ok(client.get("/price", params={"spec_id": goods["big"], "unit": "small", "buyer_id": b["id"]}))
    assert r["source"] == "default"


def test_price_hints_for_buyer(client, goods):
    b = ok(client.post("/buyers", json={"name": "四膳鲜"}))
    other = ok(client.post("/buyers", json={"name": "别家"}))
    # 别家买过小包，不影响四膳鲜
    ok(client.post("/orders", json={"buyer_id": other["id"], "lines": [{"spec_id": goods["small"], "qty": "1"}]}))
    ok(client.post("/orders", json={"buyer_id": b["id"], "lines": [
        {"spec_id": goods["big"], "qty": "2", "unit_price": 2500}]}))
    ok(client.post("/pricelists", json={"name": "四膳鲜", "buyer_ids": [b["id"]], "items": [
        {"spec_id": goods["xg"], "big_mode": "fixed", "big_value": "80"}]}))
    h = ok(client.get(f"/buyers/{b['id']}/price-hints"))
    assert h["last_specs"] == {str(goods["product"]["id"]): goods["big"]}
    prices = {(p["spec_id"], p["unit"]): (p["price"], p["source"]) for p in h["prices"]}
    assert prices[(goods["big"], "small")] == (2500, "last")
    assert prices[(goods["xg"], "big")] == (8000, "pricelist")
    assert (goods["small"], "big") not in prices


def test_note_presets_setting(client):
    s = ok(client.get("/settings"))
    assert s["note_presets"] == ["挑大的", "分开装", "要新鲜的", "晚点来拿"]
    s = ok(client.put("/settings", json={"note_presets": ["打冰"]}))
    assert s["note_presets"] == ["打冰"]


def _put_body(p, **spec0):
    specs = [{k: v for k, v in s.items() if k not in ("stock", "price_big", "price_small", "product_id", "locked")} for s in p["specs"]]
    specs[0].update(spec0)
    return {"name": p["name"], "category_id": p["category_id"], "specs": specs}


def test_spec_locked_after_order(client, goods):
    p = goods["product"]
    assert p["specs"][0]["locked"] is False
    ok(client.post("/orders", json={"lines": [{"spec_id": goods["big"], "qty": "1"}]}))
    p = ok(client.get(f"/products/{p['id']}"))
    assert p["specs"][0]["locked"] is True
    assert p["specs"][1]["locked"] is False
    # 开过单：单位、换算不能改
    for change in ({"per_big": "12"}, {"big_unit": "箱"}, {"small_unit": "袋"}):
        r = client.put(f"/products/{p['id']}", json=_put_body(p, **change))
        assert r.status_code == 400, change
        assert "开过单" in r.json()["detail"]
    # 名字、斤数、公式、默认卖法照样能改
    ok(client.put(f"/products/{p['id']}", json={**_put_body(p, name="大大包", small_jin="6", big_value="1.5", default_sell="big"), "name": "金针菇王"}))
    # 没开过单的规格随便改
    body = _put_body(p)
    body["specs"][1]["per_big"] = "50"
    ok(client.put(f"/products/{p['id']}", json=body))


def test_order_keeps_names_at_order_time(client, goods):
    o = ok(client.post("/orders", json={"lines": [{"spec_id": goods["big"], "qty": "1"}]}))
    p = ok(client.get(f"/products/{goods['product']['id']}"))
    ok(client.put(f"/products/{p['id']}", json={**_put_body(p, name="特大包"), "name": "金针菇王"}))
    o = ok(client.get(f"/orders/{o['id']}"))
    assert o["lines"][0]["product_name"] == "金针菇"
    assert o["lines"][0]["spec_name"] == "大包"
