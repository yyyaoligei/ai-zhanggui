from __future__ import annotations

from datetime import date
from decimal import Decimal

from pypinyin import Style, lazy_pinyin
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ..models import AuditLog, Buyer, Order, Setting, Spec, StockMove

DEFAULT_SETTINGS = {
    "shop_name": "",
    "market_line": "",
    "address_phone": "",
    "line_round": "yuan",  # 单行金额凑整：yuan 到元 / fen 到分
    "note_presets": ["挑大的", "分开装", "要新鲜的", "晚点来拿"],  # 单品备注常用词
}


def initials(text: str) -> str:
    """拼音首字母，大写；非汉字原样保留字母数字。"""
    parts = lazy_pinyin(text, style=Style.FIRST_LETTER, errors=lambda s: list(s))
    return "".join(p for p in parts if p.isalnum()).upper()[:64]


def get_setting(db: Session, key: str):
    row = db.get(Setting, key)
    if row is None:
        return DEFAULT_SETTINGS.get(key)
    return row.value.get("v")


def audit(
    db: Session,
    staff_id: int | None,
    kind: str,
    ref_type: str,
    ref_id: int,
    before: dict | None = None,
    after: dict | None = None,
) -> None:
    db.add(
        AuditLog(
            staff_id=staff_id, kind=kind, ref_type=ref_type, ref_id=ref_id, before=before, after=after
        )
    )


def to_small(spec: Spec, unit: str, qty: Decimal) -> Decimal:
    """把开单数量换成库存用的小单位数。没有小单位的规格按大单位记。"""
    if unit == "big" and spec.small_unit:
        return Decimal(qty) * Decimal(spec.per_big)
    return Decimal(qty)


def stock_of(db: Session, spec_id: int) -> Decimal:
    v = db.scalar(select(func.coalesce(func.sum(StockMove.qty), 0)).where(StockMove.spec_id == spec_id))
    return Decimal(v)


def stock_map(db: Session, spec_ids: list[int]) -> dict[int, Decimal]:
    if not spec_ids:
        return {}
    rows = db.execute(
        select(StockMove.spec_id, func.sum(StockMove.qty))
        .where(StockMove.spec_id.in_(spec_ids))
        .group_by(StockMove.spec_id)
    ).all()
    out = {sid: Decimal(0) for sid in spec_ids}
    out.update({sid: Decimal(q) for sid, q in rows})
    return out


LIVE = ("paid", "credit")


def buyer_debt(db: Session, buyer_id: int) -> int:
    v = db.scalar(
        select(func.coalesce(func.sum(Order.unpaid), 0)).where(
            Order.buyer_id == buyer_id, Order.status.in_(LIVE)
        )
    )
    return int(v)


def debt_map(db: Session) -> dict[int, int]:
    rows = db.execute(
        select(Order.buyer_id, func.sum(Order.unpaid))
        .where(Order.status.in_(LIVE))
        .group_by(Order.buyer_id)
    ).all()
    return {b: int(v) for b, v in rows}


def walk_in_buyer(db: Session) -> Buyer:
    b = db.scalar(select(Buyer).where(Buyer.is_walk_in.is_(True)))
    if b is None:
        b = Buyer(name="临时客户", pinyin="LSKH", is_walk_in=True, settle_mode="cash")
        db.add(b)
        db.flush()
    return b


def days_since(d: date) -> int:
    return (date.today() - d).days
