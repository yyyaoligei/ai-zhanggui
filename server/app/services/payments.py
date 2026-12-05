"""还款：按单冲账，最后一张可以只冲一部分；撤销还款把冲掉的钱退回各张单。"""
from __future__ import annotations

from datetime import datetime, timezone

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..models import Buyer, Order, Payment, PaymentAllocation
from ..schemas import PaymentIn
from .common import LIVE, audit


def create_payment(db: Session, data: PaymentIn, staff_id: int | None) -> tuple[Payment, int]:
    buyer = db.get(Buyer, data.buyer_id)
    if buyer is None:
        raise HTTPException(404, "买家不存在")
    total = data.amount + data.discount
    if total <= 0:
        raise HTTPException(400, "还款金额要大于 0")
    q = select(Order).where(Order.buyer_id == buyer.id, Order.status.in_(LIVE), Order.unpaid > 0)
    if data.order_ids:
        q = q.where(Order.id.in_(data.order_ids))
    orders = list(db.scalars(q.order_by(Order.order_date, Order.id).with_for_update()))
    if data.order_ids and len(orders) != len(set(data.order_ids)):
        raise HTTPException(400, "勾选的单里有不属于这个买家、已经还清或已作废的")
    pay = Payment(
        buyer_id=buyer.id, amount=data.amount, discount=data.discount, staff_id=staff_id, note=data.note
    )
    db.add(pay)
    db.flush()
    left = total
    for o in orders:
        if left <= 0:
            break
        take = min(left, o.unpaid)
        o.unpaid -= take
        if o.unpaid == 0:
            o.status = "paid"
        db.add(PaymentAllocation(payment_id=pay.id, order_id=o.id, amount=take))
        left -= take
    to_balance = left
    if to_balance:
        buyer.balance += to_balance
    db.flush()
    audit(
        db,
        staff_id,
        "payment",
        "payment",
        pay.id,
        after={"amount": data.amount, "discount": data.discount, "to_balance": to_balance},
    )
    return pay, to_balance


def revoke_payment(db: Session, payment_id: int, staff_id: int | None) -> Payment:
    pay = db.scalar(select(Payment).where(Payment.id == payment_id).with_for_update())
    if pay is None:
        raise HTTPException(404, "还款记录不存在")
    if pay.revoked_at:
        raise HTTPException(409, "这笔还款已经撤销过了")
    allocated = 0
    for alloc in pay.allocations:
        o = db.get(Order, alloc.order_id)
        allocated += alloc.amount
        if o.status in LIVE:
            o.unpaid += alloc.amount
            o.status = "credit" if o.unpaid > 0 else "paid"
    extra = pay.amount + pay.discount - allocated
    if extra > 0:
        buyer = db.get(Buyer, pay.buyer_id)
        buyer.balance -= extra
    pay.revoked_at = datetime.now(timezone.utc)
    pay.revoked_by = staff_id
    audit(db, staff_id, "revoke_payment", "payment", pay.id)
    return pay
