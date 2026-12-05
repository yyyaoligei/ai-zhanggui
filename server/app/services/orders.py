"""开单、改单、作废。"""
from __future__ import annotations

from datetime import date
from decimal import Decimal

from fastapi import HTTPException
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from .. import pricing
from ..models import (
    Buyer,
    DeliveryPoint,
    Order,
    OrderLine,
    Payment,
    PaymentAllocation,
    Spec,
    StockMove,
    TicketBlock,
    TicketCounter,
)
from ..schemas import OrderIn
from .common import audit, get_setting, to_small, walk_in_buyer


# ---------- 票号 ----------


def _counter(db: Session) -> TicketCounter:
    c = db.scalar(select(TicketCounter).with_for_update())
    if c is None:
        c = TicketCounter(id=1, next_no=1)
        db.add(c)
        db.flush()
        c = db.scalar(select(TicketCounter).with_for_update())
    return c


def take_block(db: Session, device_id: str, size: int) -> TicketBlock:
    c = _counter(db)
    block = TicketBlock(device_id=device_id, start_no=c.next_no, end_no=c.next_no + size - 1)
    c.next_no += size
    db.add(block)
    db.flush()
    return block


def next_ticket(db: Session) -> int:
    c = _counter(db)
    no = c.next_no
    c.next_no += 1
    return no


def check_offline_ticket(db: Session, device_id: str, no: int) -> None:
    ok = db.scalar(
        select(func.count())
        .select_from(TicketBlock)
        .where(TicketBlock.device_id == device_id, TicketBlock.start_no <= no, TicketBlock.end_no >= no)
    )
    if not ok:
        raise HTTPException(400, f"票号 {no} 不在这台设备领到的号段里")
    used = db.scalar(select(func.count()).select_from(Order).where(Order.ticket_no == no))
    if used:
        raise HTTPException(409, f"票号 {no} 已经用过了")


# ---------- 公用 ----------


def order_snapshot(o: Order) -> dict:
    return {
        "ticket_no": o.ticket_no,
        "version": o.version,
        "buyer_id": o.buyer_id,
        "receivable": o.receivable,
        "paid": o.paid,
        "unpaid": o.unpaid,
        "status": o.status,
        "lines": [
            {
                "spec_id": ln.spec_id,
                "unit": ln.sell_unit,
                "qty": str(ln.qty),
                "price": ln.unit_price,
                "amount": ln.amount,
                "point_id": ln.point_id,
                "note": ln.note,
            }
            for ln in o.lines
        ],
    }


def allocated_total(db: Session, order_id: int) -> int:
    v = db.scalar(
        select(func.coalesce(func.sum(PaymentAllocation.amount), 0))
        .join(Payment, Payment.id == PaymentAllocation.payment_id)
        .where(PaymentAllocation.order_id == order_id, Payment.revoked_at.is_(None))
    )
    return int(v)


def _build(db: Session, data: OrderIn, buyer: Buyer, on: date) -> tuple[list[OrderLine], int]:
    mode = get_setting(db, "line_round") or "yuan"
    lines: list[OrderLine] = []
    total = 0
    for i, li in enumerate(data.lines, start=1):
        spec = db.get(Spec, li.spec_id)
        if spec is None or not spec.active:
            raise HTTPException(400, f"第 {i} 行：货品规格不存在或已停用")
        unit = li.sell_unit or spec.default_sell
        if unit == "small" and not spec.small_unit:
            raise HTTPException(400, f"第 {i} 行：这个规格没有小单位")
        if li.point_id is not None:
            pt = db.get(DeliveryPoint, li.point_id)
            if pt is None or pt.buyer_id != buyer.id:
                raise HTTPException(400, f"第 {i} 行：收货点不属于这个买家")
        if li.unit_price is not None:
            price, source = li.unit_price, "manual"
        else:
            r = pricing.resolve_price(db, buyer, spec, unit, on)
            if r.price is None:
                raise HTTPException(400, f"第 {i} 行：{spec.product.name} 没有可用的价格，请手填单价")
            price, source = r.price, r.source
        cost = pricing.unit_cost(spec, unit)
        amount = pricing.line_amount(li.qty, price, mode)
        total += amount
        lines.append(
            OrderLine(
                line_no=i,
                point_id=li.point_id,
                spec_id=spec.id,
                sell_unit=unit,
                unit_name=spec.big_unit if unit == "big" else spec.small_unit,
                product_name=spec.product.name,
                spec_name=spec.name,
                qty=li.qty,
                unit_price=price,
                amount=amount,
                unit_cost=int(cost.quantize(Decimal(1))) if cost is not None else None,
                price_source=source,
                note=li.note,
                label_copies=li.label_copies,
            )
        )
    return lines, total


def _money(data: OrderIn, buyer: Buyer, goods_total: int) -> tuple[int, int]:
    receivable = goods_total - data.discount + data.surcharge + data.extra_fee
    if receivable < 0:
        raise HTTPException(400, "优惠比货款还多")
    if data.paid is None:
        paid = receivable if buyer.settle_mode == "cash" else 0
    else:
        paid = data.paid
    if paid > receivable:
        raise HTTPException(400, "实收比应收多，多出来的请填在「多收」里")
    return receivable, paid


def _stock(db: Session, order: Order, sign: int, kind: str, staff_id: int | None) -> None:
    for ln in order.lines:
        spec = db.get(Spec, ln.spec_id)
        db.add(
            StockMove(
                spec_id=ln.spec_id,
                kind=kind,
                qty=sign * to_small(spec, ln.sell_unit, ln.qty),
                order_id=order.id,
                staff_id=staff_id,
            )
        )


def _resolve_buyer(db: Session, buyer_id: int | None) -> Buyer:
    if buyer_id is None:
        return walk_in_buyer(db)
    buyer = db.get(Buyer, buyer_id)
    if buyer is None or not buyer.active:
        raise HTTPException(400, "买家不存在或已停用")
    return buyer


# ---------- 开单 ----------


def create_order(db: Session, data: OrderIn, staff_id: int | None) -> Order:
    if data.offline_id:
        existing = db.scalar(select(Order).where(Order.offline_id == data.offline_id))
        if existing:
            return existing
    buyer = _resolve_buyer(db, data.buyer_id)
    on = data.order_date or date.today()
    lines, goods_total = _build(db, data, buyer, on)
    receivable, paid = _money(data, buyer, goods_total)
    if data.ticket_no is not None:
        check_offline_ticket(db, data.device_id, data.ticket_no)
        ticket = data.ticket_no
    else:
        ticket = next_ticket(db)
    unpaid = receivable - paid
    order = Order(
        ticket_no=ticket,
        version=1,
        buyer_id=buyer.id,
        order_date=on,
        goods_total=goods_total,
        discount=data.discount,
        surcharge=data.surcharge,
        extra_fee=data.extra_fee,
        receivable=receivable,
        paid=paid,
        unpaid=unpaid,
        status="credit" if unpaid > 0 else "paid",
        note=data.note,
        staff_id=staff_id,
        source=data.source,
        device_id=data.device_id,
        offline_id=data.offline_id,
        print_labels=data.print_labels,
        lines=lines,
    )
    db.add(order)
    db.flush()
    _stock(db, order, -1, "sale", staff_id)
    audit(db, staff_id, "create", "order", order.id, after=order_snapshot(order))
    return order


# ---------- 改单 ----------


def edit_order(db: Session, order_id: int, data: OrderIn, staff_id: int | None) -> Order:
    old = db.scalar(select(Order).where(Order.id == order_id).with_for_update())
    if old is None:
        raise HTTPException(404, "订单不存在")
    if old.status not in ("paid", "credit"):
        raise HTTPException(409, "这张单已经作废或已经改过，不能再改")
    buyer = _resolve_buyer(db, data.buyer_id if data.buyer_id is not None else old.buyer_id)
    if buyer.id != old.buyer_id and allocated_total(db, old.id):
        raise HTTPException(409, "这张单已经有还款冲过，不能换买家；请先撤销还款")
    on = data.order_date or old.order_date
    lines, goods_total = _build(db, data, buyer, on)
    receivable, paid = _money(data, buyer, goods_total)
    allocated = allocated_total(db, old.id)
    unpaid = receivable - paid - allocated
    to_balance = 0
    if unpaid < 0:
        to_balance, unpaid = -unpaid, 0
    new = Order(
        ticket_no=old.ticket_no,
        version=old.version + 1,
        buyer_id=buyer.id,
        created_at=old.created_at,
        order_date=on,
        goods_total=goods_total,
        discount=data.discount,
        surcharge=data.surcharge,
        extra_fee=data.extra_fee,
        receivable=receivable,
        paid=paid,
        unpaid=unpaid,
        status="credit" if unpaid > 0 else "paid",
        note=data.note,
        staff_id=staff_id,
        source=old.source,
        device_id=data.device_id or old.device_id,
        print_labels=data.print_labels or old.print_labels,
        lines=lines,
    )
    before = order_snapshot(old)
    old.status = "superseded"
    db.add(new)
    db.flush()
    # 已经冲过这张单的还款，跟着挪到新一版
    for alloc in db.scalars(select(PaymentAllocation).where(PaymentAllocation.order_id == old.id)):
        alloc.order_id = new.id
    if to_balance:
        buyer.balance += to_balance
    _stock(db, old, +1, "edit", staff_id)
    _stock(db, new, -1, "sale", staff_id)
    after = order_snapshot(new)
    after["to_balance"] = to_balance
    audit(db, staff_id, "edit", "order", new.id, before=before, after=after)
    return new


# ---------- 作废 ----------


def void_order(db: Session, order_id: int, reason: str, staff_id: int | None) -> Order:
    o = db.scalar(select(Order).where(Order.id == order_id).with_for_update())
    if o is None:
        raise HTTPException(404, "订单不存在")
    if o.status not in ("paid", "credit"):
        raise HTTPException(409, "这张单已经作废或已经改过")
    if allocated_total(db, o.id):
        raise HTTPException(409, "这张单已经有还款冲过，要先撤销还款才能作废")
    before = order_snapshot(o)
    o.status = "void"
    o.unpaid = 0
    _stock(db, o, +1, "void", staff_id)
    audit(db, staff_id, "void", "order", o.id, before=before, after={"reason": reason})
    return o


def history(db: Session, ticket_no: int) -> list[Order]:
    return list(db.scalars(select(Order).where(Order.ticket_no == ticket_no).order_by(Order.version)))
