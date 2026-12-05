"""票号、开单、改单、作废、还款、操作记录、设置。"""
from __future__ import annotations

from datetime import date

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..auth import current_staff, owner_only
from ..db import get_db
from ..models import AuditLog, Buyer, DeliveryPoint, Order, Payment, Setting, Spec, Staff
from ..schemas import (
    AuditOut,
    LineOut,
    OrderIn,
    OrderOut,
    PaymentIn,
    PaymentOut,
    TicketBlockIn,
    TicketBlockOut,
    VoidIn,
)
from ..services import orders as svc
from ..services import payments as pay_svc
from ..services.common import DEFAULT_SETTINGS, audit, get_setting

router = APIRouter()


def order_out(db: Session, o: Order) -> OrderOut:
    buyer = db.get(Buyer, o.buyer_id)
    lines = []
    for ln in sorted(o.lines, key=lambda x: x.line_no):
        spec = db.get(Spec, ln.spec_id)
        pt = db.get(DeliveryPoint, ln.point_id) if ln.point_id else None
        lines.append(
            LineOut.model_validate(ln).model_copy(
                update={
                    "product_name": ln.product_name or spec.product.name,
                    "spec_name": ln.spec_name if ln.product_name else spec.name,
                    "point_name": pt.name if pt else None,
                }
            )
        )
    out = OrderOut.model_validate(o)
    return out.model_copy(update={"buyer_name": buyer.name if buyer else "", "lines": lines})


# ---------- 票号 ----------


@router.post("/tickets/block", response_model=TicketBlockOut, tags=["开单"])
def ticket_block(data: TicketBlockIn, db: Session = Depends(get_db), _: Staff = Depends(current_staff)):
    """断网开单用：给这台设备领一段票号。"""
    b = svc.take_block(db, data.device_id, data.size)
    db.commit()
    return TicketBlockOut(device_id=b.device_id, start_no=b.start_no, end_no=b.end_no)


# ---------- 订单 ----------


@router.post("/orders", response_model=OrderOut, tags=["开单"])
def create_order(data: OrderIn, db: Session = Depends(get_db), me: Staff = Depends(current_staff)):
    o = svc.create_order(db, data, me.id)
    db.commit()
    return order_out(db, o)


@router.get("/orders", response_model=list[OrderOut], tags=["开单"])
def list_orders(
    day_from: date | None = None,
    day_to: date | None = None,
    buyer_id: int | None = None,
    status: str | None = Query(default=None, description="paid / credit / void；不填 = 不含已被改掉的旧版本"),
    limit: int = Query(default=200, le=1000),
    db: Session = Depends(get_db),
    _: Staff = Depends(current_staff),
):
    q = select(Order)
    if day_from:
        q = q.where(Order.order_date >= day_from)
    if day_to:
        q = q.where(Order.order_date <= day_to)
    if buyer_id:
        q = q.where(Order.buyer_id == buyer_id)
    if status:
        q = q.where(Order.status == status)
    else:
        q = q.where(Order.status != "superseded")
    rows = db.scalars(q.order_by(Order.ticket_no.desc()).limit(limit)).all()
    return [order_out(db, o) for o in rows]


@router.get("/orders/ticket/{ticket_no}", response_model=list[OrderOut], tags=["开单"])
def ticket_history(ticket_no: int, db: Session = Depends(get_db), _: Staff = Depends(current_staff)):
    """同一个票号的所有版本（改单记录），最早的在前。"""
    rows = svc.history(db, ticket_no)
    if not rows:
        raise HTTPException(404, "没有这个票号")
    return [order_out(db, o) for o in rows]


@router.get("/orders/{order_id}", response_model=OrderOut, tags=["开单"])
def get_order(order_id: int, db: Session = Depends(get_db), _: Staff = Depends(current_staff)):
    o = db.get(Order, order_id)
    if o is None:
        raise HTTPException(404, "订单不存在")
    return order_out(db, o)


@router.put("/orders/{order_id}", response_model=OrderOut, tags=["开单"])
def edit_order(order_id: int, data: OrderIn, db: Session = Depends(get_db), me: Staff = Depends(current_staff)):
    """改单：票号不变，生成新一版，旧版留底。"""
    o = svc.edit_order(db, order_id, data, me.id)
    db.commit()
    return order_out(db, o)


@router.post("/orders/{order_id}/void", response_model=OrderOut, tags=["开单"])
def void_order(order_id: int, data: VoidIn, db: Session = Depends(get_db), me: Staff = Depends(current_staff)):
    o = svc.void_order(db, order_id, data.reason, me.id)
    db.commit()
    return order_out(db, o)


# ---------- 还款 ----------


@router.post("/payments", response_model=PaymentOut, tags=["还款"])
def create_payment(data: PaymentIn, db: Session = Depends(get_db), me: Staff = Depends(current_staff)):
    p, to_balance = pay_svc.create_payment(db, data, me.id)
    db.commit()
    db.refresh(p)
    return PaymentOut.model_validate(p).model_copy(update={"to_balance": to_balance})


@router.get("/payments", response_model=list[PaymentOut], tags=["还款"])
def list_payments(
    buyer_id: int | None = None,
    limit: int = Query(default=200, le=1000),
    db: Session = Depends(get_db),
    _: Staff = Depends(current_staff),
):
    q = select(Payment)
    if buyer_id:
        q = q.where(Payment.buyer_id == buyer_id)
    return db.scalars(q.order_by(Payment.id.desc()).limit(limit)).all()


@router.post("/payments/{payment_id}/revoke", response_model=PaymentOut, tags=["还款"])
def revoke_payment(payment_id: int, db: Session = Depends(get_db), me: Staff = Depends(current_staff)):
    p = pay_svc.revoke_payment(db, payment_id, me.id)
    db.commit()
    return p


# ---------- 操作记录 ----------


@router.get("/audit", response_model=list[AuditOut], tags=["设置"])
def list_audit(
    ref_type: str | None = None,
    ref_id: int | None = None,
    limit: int = Query(default=200, le=1000),
    db: Session = Depends(get_db),
    _: Staff = Depends(owner_only),
):
    q = select(AuditLog)
    if ref_type:
        q = q.where(AuditLog.ref_type == ref_type)
    if ref_id:
        q = q.where(AuditLog.ref_id == ref_id)
    return db.scalars(q.order_by(AuditLog.id.desc()).limit(limit)).all()


# ---------- 设置 ----------


@router.get("/settings", tags=["设置"])
def get_settings(db: Session = Depends(get_db), _: Staff = Depends(current_staff)) -> dict:
    return {k: get_setting(db, k) for k in DEFAULT_SETTINGS}


@router.put("/settings", tags=["设置"])
def put_settings(data: dict, db: Session = Depends(get_db), me: Staff = Depends(owner_only)) -> dict:
    unknown = set(data) - set(DEFAULT_SETTINGS)
    if unknown:
        raise HTTPException(400, f"不认识的设置：{', '.join(sorted(unknown))}")
    if "line_round" in data and data["line_round"] not in ("yuan", "fen"):
        raise HTTPException(400, "line_round 只能是 yuan 或 fen")
    before = {k: get_setting(db, k) for k in data}
    for k, v in data.items():
        row = db.get(Setting, k)
        if row is None:
            db.add(Setting(key=k, value={"v": v}))
        else:
            row.value = {"v": v}
    audit(db, me.id, "settings", "setting", 0, before=before, after=data)
    db.commit()
    return {k: get_setting(db, k) for k in DEFAULT_SETTINGS}
