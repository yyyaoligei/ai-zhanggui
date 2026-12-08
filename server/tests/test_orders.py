from conftest import ok


def buyer(client, name="天地生鲜", **kw):
    return ok(client.post("/buyers", json={"name": name, **kw}))


def line(spec, qty="1", **kw):
    return {"spec_id": spec, "qty": qty, **kw}


def test_credit_and_cash_buyers(client, goods):
    credit = buyer(client)
    cash = buyer(client, "华发", settle_mode="cash")
    o1 = ok(client.post("/orders", json={"buyer_id": credit["id"], "lines": [line(goods["xg"], "2")]}))
    assert (o1["receivable"], o1["paid"], o1["unpaid"], o1["status"]) == (17000, 0, 17000, "credit")
    o2 = ok(client.post("/orders", json={"buyer_id": cash["id"], "lines": [line(goods["xg"])]}))
    assert (o2["paid"], o2["status"]) == (8500, "paid")
    assert o2["ticket_no"] == o1["ticket_no"] + 1


def test_default_unit_and_stock(client, goods):
    b = buyer(client)
    o = ok(client.post("/orders", json={"buyer_id": b["id"], "lines": [line(goods["big"], "3")]}))
    ln = o["lines"][0]
    assert (ln["sell_unit"], ln["unit_name"], ln["unit_price"], ln["amount"]) == ("small", "包", 2300, 6900)
    assert ln["unit_cost"] == 2000
    p = ok(client.get(f"/products/{goods['product']['id']}"))
    assert float(p["specs"][0]["stock"]) == 97
    ok(client.post("/orders", json={"buyer_id": b["id"], "lines": [line(goods["big"], "1", sell_unit="big")]}))
    p = ok(client.get(f"/products/{goods['product']['id']}"))
    assert float(p["specs"][0]["stock"]) == 87


def test_walk_in(client, goods):
    o = ok(client.post("/orders", json={"lines": [line(goods["xg"])]}))
    assert o["buyer_name"] == "临时客户" and o["status"] == "paid"


def test_delivery_points(client, goods):
    b = buyer(client, points=[{"name": "天地", "plate": "云A12345"}, {"name": "万象"}])
    other = buyer(client, "别家", points=[{"name": "别处"}])
    p1, p2 = b["points"][0]["id"], b["points"][1]["id"]
    o = ok(client.post("/orders", json={"buyer_id": b["id"], "lines": [
        line(goods["xg"], point_id=p1), line(goods["xg"], "2", point_id=p2)]}))
    assert [ln["point_name"] for ln in o["lines"]] == ["天地", "万象"]
    r = client.post("/orders", json={"buyer_id": b["id"], "lines": [
        line(goods["xg"], point_id=other["points"][0]["id"])]})
    assert r.status_code == 400


def test_no_price_needs_manual(client, goods):
    p = ok(client.post("/products", json={"name": "松茸", "specs": [{"big_unit": "斤"}]}))
    r = client.post("/orders", json={"lines": [line(p["specs"][0]["id"])]})
    assert r.status_code == 400 and "手填" in r.json()["detail"]


def test_discount_and_overpay(client, goods):
    b = buyer(client)
    o = ok(client.post("/orders", json={"buyer_id": b["id"], "discount": 500, "paid": 3000,
                                        "lines": [line(goods["xg"])]}))
    assert (o["receivable"], o["unpaid"]) == (8000, 5000)
    r = client.post("/orders", json={"buyer_id": b["id"], "paid": 9000, "lines": [line(goods["xg"])]})
    assert r.status_code == 400


def test_offline_ticket_and_idempotent(client, goods):
    blk = ok(client.post("/tickets/block", json={"device_id": "pad1", "size": 5}))
    body = {"lines": [line(goods["xg"])], "device_id": "pad1", "ticket_no": blk["start_no"],
            "offline_id": "pad1-0001"}
    o1 = ok(client.post("/orders", json=body))
    o2 = ok(client.post("/orders", json=body))
    assert o1["id"] == o2["id"] and o1["ticket_no"] == blk["start_no"]
    # 别的设备不能用这个号段
    r = client.post("/orders", json={**body, "device_id": "pc", "offline_id": "x"})
    assert r.status_code == 400
    # 在线开单跳过已发出去的号段
    o3 = ok(client.post("/orders", json={"lines": [line(goods["xg"])]}))
    assert o3["ticket_no"] == blk["end_no"] + 1


def test_edit_keeps_ticket_and_moves_payment(client, goods):
    b = buyer(client)
    o = ok(client.post("/orders", json={"buyer_id": b["id"], "lines": [line(goods["xg"], "2")]}))
    pay = ok(client.post("/payments", json={"buyer_id": b["id"], "amount": 10000}))
    assert pay["allocations"] == [{"order_id": o["id"], "amount": 10000}]
    # 改成 1 件：应收 8500，已冲 10000，多出 1500 进余额
    new = ok(client.put(f"/orders/{o['id']}", json={"buyer_id": b["id"], "lines": [line(goods["xg"], "1")]}))
    assert new["ticket_no"] == o["ticket_no"] and new["version"] == 2
    assert (new["unpaid"], new["status"]) == (0, "paid")
    assert ok(client.get(f"/buyers/{b['id']}"))["balance"] == 1500
    hist = ok(client.get(f"/orders/ticket/{o['ticket_no']}"))
    assert [h["status"] for h in hist] == ["superseded", "paid"]
    # 旧版本不能再改
    assert client.put(f"/orders/{o['id']}", json={"lines": [line(goods["xg"])]}).status_code == 409
    # 列表默认不显示旧版本
    rows = ok(client.get("/orders", params={"buyer_id": b["id"]}))
    assert [r["version"] for r in rows] == [2]


def test_void(client, goods):
    b = buyer(client)
    o = ok(client.post("/orders", json={"buyer_id": b["id"], "lines": [line(goods["big"], "4")]}))
    ok(client.post("/payments", json={"buyer_id": b["id"], "amount": 100}))
    assert client.post(f"/orders/{o['id']}/void", json={"reason": "开错"}).status_code == 409
    pays = ok(client.get("/payments", params={"buyer_id": b["id"]}))
    ok(client.post(f"/payments/{pays[0]['id']}/revoke"))
    v = ok(client.post(f"/orders/{o['id']}/void", json={"reason": "开错"}))
    assert v["status"] == "void"
    p = ok(client.get(f"/products/{goods['product']['id']}"))
    assert float(p["specs"][0]["stock"]) == 100
    assert ok(client.get(f"/buyers/{b['id']}/summary"))["debt"] == 0


def test_payment_oldest_first_and_revoke(client, goods):
    b = buyer(client)
    o1 = ok(client.post("/orders", json={"buyer_id": b["id"], "lines": [line(goods["xg"])]}))
    o2 = ok(client.post("/orders", json={"buyer_id": b["id"], "lines": [line(goods["xg"])]}))
    pay = ok(client.post("/payments", json={"buyer_id": b["id"], "amount": 10000, "discount": 0}))
    assert pay["allocations"] == [
        {"order_id": o1["id"], "amount": 8500}, {"order_id": o2["id"], "amount": 1500}]
    s = ok(client.get(f"/buyers/{b['id']}/summary"))
    assert s["debt"] == 7000 and len(s["unpaid_orders"]) == 1
    ok(client.post(f"/payments/{pay['id']}/revoke"))
    s = ok(client.get(f"/buyers/{b['id']}/summary"))
    assert s["debt"] == 17000
    assert client.post(f"/payments/{pay['id']}/revoke").status_code == 409


def test_payment_picked_orders_and_balance(client, goods):
    b = buyer(client)
    ok(client.post("/orders", json={"buyer_id": b["id"], "lines": [line(goods["xg"])]}))
    o2 = ok(client.post("/orders", json={"buyer_id": b["id"], "lines": [line(goods["xg"])]}))
    pay = ok(client.post("/payments", json={"buyer_id": b["id"], "amount": 9000, "order_ids": [o2["id"]]}))
    assert pay["allocations"] == [{"order_id": o2["id"], "amount": 8500}] and pay["to_balance"] == 500
    assert ok(client.get(f"/buyers/{b['id']}"))["balance"] == 500
    ok(client.post(f"/payments/{pay['id']}/revoke"))
    assert ok(client.get(f"/buyers/{b['id']}"))["balance"] == 0


def test_audit_and_settings(client, goods):
    ok(client.post("/orders", json={"lines": [line(goods["xg"])]}))
    logs = ok(client.get("/audit", params={"ref_type": "order"}))
    assert logs[0]["kind"] == "create"
    s = ok(client.put("/settings", json={"shop_name": "老何菌菇", "line_round": "fen"}))
    assert s["shop_name"] == "老何菌菇"
    assert client.put("/settings", json={"bad": 1}).status_code == 400


def test_cashier_limits(client, goods):
    r = client.post("/auth/login", json={"name": "妈妈", "pin": "5678"})
    tok = r.json()["token"]
    h = {"Authorization": "Bearer " + tok}
    assert client.get("/audit", headers=h).status_code == 403
    assert client.post("/orders", json={"lines": [line(goods["xg"])]}, headers=h).status_code == 200
    assert client.get("/buyers", headers={"Authorization": "Bearer bad"}).status_code == 401
    assert client.post("/auth/login", json={"name": "妈妈", "pin": "0000"}).status_code == 401


def test_summary_unpaid_orders_show_goods(client, goods):
    b = buyer(client)
    ok(client.post("/orders", json={"buyer_id": b["id"], "lines": [line(goods["xg"], "2"), line(goods["big"], "3")]}))
    s = ok(client.get(f"/buyers/{b['id']}/summary"))
    assert s["unpaid_orders"][0]["goods"] == "香菇 2件、金针菇(大包) 3包"


def test_create_point_from_cashier(client):
    b = ok(client.post("/buyers", json={"name": "新港", "phone": "123", "points": [{"name": "一号库"}]}))
    path = f"/buyers/{b['id']}/points"
    assert client.post(path, json={"name": " "}).status_code == 422
    result = ok(client.post(path, json={"name": " 二号库 "}))
    assert result["phone"] == "123"
    assert [p["name"] for p in result["points"]] == ["一号库", "二号库"]
    assert ok(client.post(path, json={"name": "二号库"}))["points"] == result["points"]
    assert ok(client.get(f"/buyers/{b['id']}"))["points"] == result["points"]
