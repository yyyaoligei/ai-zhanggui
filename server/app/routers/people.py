"""登录、员工、买家、收货点。"""
from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from ..auth import check_pin, current_staff, hash_pin, make_token, owner_only
from ..db import get_db
from ..models import Buyer, DeliveryPoint, Order, Staff
from ..schemas import (
    BuyerBrief,
    BuyerIn,
    BuyerOut,
    BuyerSummary,
    PointCreate,
    LoginIn,
    LoginOut,
    StaffIn,
    StaffOut,
    UnpaidOrder,
)
from ..services.common import LIVE, audit, buyer_debt, days_since, debt_map, initials

router = APIRouter()


# ---------- 登录 / 员工 ----------


@router.post("/auth/login", response_model=LoginOut, tags=["登录"])
def login(data: LoginIn, db: Session = Depends(get_db)):
    staff = db.scalar(select(Staff).where(Staff.name == data.name, Staff.active.is_(True)))
    if not staff or not check_pin(data.pin, staff.pin_hash):
        raise HTTPException(401, "名字或密码不对")
    return LoginOut(token=make_token(staff.id), staff_id=staff.id, name=staff.name, role=staff.role)


@router.get("/staff", response_model=list[StaffOut], tags=["登录"])
def list_staff(db: Session = Depends(get_db), _: Staff = Depends(current_staff)):
    return db.scalars(select(Staff).order_by(Staff.id)).all()


@router.post("/staff", response_model=StaffOut, tags=["登录"])
def add_staff(data: StaffIn, db: Session = Depends(get_db), me: Staff = Depends(owner_only)):
    if db.scalar(select(Staff).where(Staff.name == data.name)):
        raise HTTPException(409, "这个名字已经有了")
    s = Staff(name=data.name, pin_hash=hash_pin(data.pin), role=data.role)
    db.add(s)
    db.flush()
    audit(db, me.id, "add_staff", "staff", s.id, after={"name": s.name, "role": s.role})
    db.commit()
    return s


# ---------- 买家 ----------


def _apply_points(db: Session, buyer: Buyer, points) -> None:
    existing = {p.id: p for p in buyer.points}
    for i, p in enumerate(points):
        if p.id is not None:
            row = existing.get(p.id)
            if row is None:
                raise HTTPException(400, f"收货点 {p.id} 不属于这个买家")
        else:
            row = DeliveryPoint(buyer_id=buyer.id)
            db.add(row)
        row.name, row.plate, row.phone, row.note = p.name, p.plate, p.phone, p.note
        row.sort = p.sort or i
        row.active = p.active


@router.get("/buyers", response_model=list[BuyerBrief], tags=["买家"])
def list_buyers(
    q: str = "",
    include_inactive: bool = False,
    db: Session = Depends(get_db),
    _: Staff = Depends(current_staff),
):
    stmt = select(Buyer)
    if not include_inactive:
        stmt = stmt.where(Buyer.active.is_(True))
    if q:
        like = f"%{q}%"
        stmt = stmt.where(or_(Buyer.name.ilike(like), Buyer.pinyin.ilike(f"%{q.upper()}%")))
    debts = debt_map(db)
    rows = db.scalars(stmt.order_by(Buyer.is_walk_in.desc(), Buyer.pinyin)).all()
    return [BuyerBrief(**BuyerOut.model_validate(b).model_dump(), debt=debts.get(b.id, 0)) for b in rows]


@router.post("/buyers", response_model=BuyerOut, tags=["买家"])
def add_buyer(data: BuyerIn, db: Session = Depends(get_db), me: Staff = Depends(current_staff)):
    b = Buyer(**data.model_dump(exclude={"points", "pinyin"}), pinyin=data.pinyin or initials(data.name))
    db.add(b)
    db.flush()
    _apply_points(db, b, data.points)
    audit(db, me.id, "add_buyer", "buyer", b.id, after={"name": b.name})
    db.commit()
    db.refresh(b)
    return b


@router.get("/buyers/{buyer_id}", response_model=BuyerOut, tags=["买家"])
def get_buyer(buyer_id: int, db: Session = Depends(get_db), _: Staff = Depends(current_staff)):
    b = db.get(Buyer, buyer_id)
    if not b:
        raise HTTPException(404, "买家不存在")
    return b


@router.post("/buyers/{buyer_id}/points", response_model=BuyerBrief, tags=["买家"])
def add_buyer_point(buyer_id: int, data: PointCreate, db: Session = Depends(get_db), me: Staff = Depends(current_staff)):
    buyer = db.scalar(select(Buyer).where(Buyer.id == buyer_id).with_for_update())
    if buyer is None or not buyer.active or buyer.is_walk_in:
        raise HTTPException(400, "请先选择有效的具名买家")
    # 同一买家的并发追加按顺序处理；回执丢失后重试同名地点，直接返回原地点。
    if not any(p.active and p.name == data.name for p in buyer.points):
        point = DeliveryPoint(name=data.name, sort=max((p.sort for p in buyer.points), default=-1) + 1)
        buyer.points.append(point)
        db.flush()
        audit(db, me.id, "add_point", "buyer", buyer.id, after={"point_id": point.id, "name": point.name})
    result = BuyerBrief(**BuyerOut.model_validate(buyer).model_dump(), debt=buyer_debt(db, buyer.id))
    db.commit()
    return result


@router.put("/buyers/{buyer_id}", response_model=BuyerOut, tags=["买家"])
def update_buyer(
    buyer_id: int, data: BuyerIn, db: Session = Depends(get_db), me: Staff = Depends(current_staff)
):
    b = db.get(Buyer, buyer_id)
    if not b:
        raise HTTPException(404, "买家不存在")
    before = BuyerOut.model_validate(b).model_dump(mode="json")
    for k, v in data.model_dump(exclude={"points", "pinyin"}).items():
        setattr(b, k, v)
    b.pinyin = data.pinyin or initials(data.name)
    _apply_points(db, b, data.points)
    db.flush()
    db.refresh(b)
    audit(db, me.id, "edit_buyer", "buyer", b.id, before=before,
          after=BuyerOut.model_validate(b).model_dump(mode="json"))
    db.commit()
    return b


def _goods_text(o: Order) -> str:
    parts = []
    for ln in sorted(o.lines, key=lambda x: x.line_no):
        pname, sname = (ln.product_name, ln.spec_name) if ln.product_name else (ln.spec.product.name, ln.spec.name)
        name = pname + (f"({sname})" if sname else "")
        qty = format(ln.qty.normalize(), "f")
        parts.append(f"{name} {qty}{ln.unit_name}")
    return "、".join(parts)


@router.get("/buyers/{buyer_id}/summary", response_model=BuyerSummary, tags=["买家"])
def buyer_summary(buyer_id: int, db: Session = Depends(get_db), _: Staff = Depends(current_staff)):
    b = db.get(Buyer, buyer_id)
    if not b:
        raise HTTPException(404, "买家不存在")
    orders = db.scalars(
        select(Order)
        .where(Order.buyer_id == b.id, Order.status.in_(LIVE), Order.unpaid > 0)
        .order_by(Order.order_date, Order.id)
    ).all()
    unpaid = [
        UnpaidOrder(
            order_id=o.id,
            ticket_no=o.ticket_no,
            order_date=o.order_date,
            receivable=o.receivable,
            unpaid=o.unpaid,
            days=days_since(o.order_date),
            goods=_goods_text(o),
        )
        for o in orders
    ]
    return BuyerSummary(
        buyer=BuyerOut.model_validate(b),
        debt=buyer_debt(db, b.id),
        oldest_days=unpaid[0].days if unpaid else None,
        caixm_old_debt=b.caixm_old_debt,
        unpaid_orders=unpaid,
    )
