"""算价：按成本公式算价、凑整，以及开单时带价的顺序。

带价顺序：生效中的报价单上的价 → 这个买家上次的价 → 规格默认价。
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import date
from decimal import ROUND_CEILING, ROUND_FLOOR, ROUND_HALF_UP, Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session

from .models import Buyer, Order, OrderLine, PriceList, PriceListItem, Spec

MODES = {"mul", "add", "fixed", "none"}
ROUNDS = {"up", "down"}


def unit_cost(spec: Spec, unit: str) -> Decimal | None:
    """某个卖法的单位成本（分）。小单位成本 = 件成本 ÷ 换算。"""
    if spec.cost_big is None:
        return None
    if unit == "big":
        return Decimal(spec.cost_big)
    if not spec.per_big:
        return None
    return Decimal(spec.cost_big) / Decimal(spec.per_big)


def apply_formula(
    mode: str, value: Decimal | None, rnd: str, cost: Decimal | None
) -> int | None:
    """按公式算出价格（分），凑整到 1 元。算不出来（没成本 / 没定价）返回 None。"""
    if mode == "none" or value is None:
        return None
    value = Decimal(value)
    if mode == "fixed":
        raw = value * 100
    elif cost is None:
        return None
    elif mode == "mul":
        raw = cost * value
    elif mode == "add":
        raw = cost + value * 100
    else:
        raise ValueError(f"未知的算价方式：{mode}")
    yuan = raw / 100
    q = yuan.quantize(Decimal(1), rounding=ROUND_CEILING if rnd == "up" else ROUND_FLOOR)
    return int(q) * 100


def rule_price(rule, spec: Spec, unit: str) -> int | None:
    """rule 是带 big_*/small_* 公式字段的对象（规格本身或报价单条目）。"""
    p = "big" if unit == "big" else "small"
    return apply_formula(
        getattr(rule, f"{p}_mode"),
        getattr(rule, f"{p}_value"),
        getattr(rule, f"{p}_round"),
        unit_cost(spec, unit),
    )


def default_price(spec: Spec, unit: str) -> int | None:
    return rule_price(spec, spec, unit)


def active_pricelist(db: Session, buyer: Buyer, on: date) -> PriceList | None:
    if not buyer.pricelist_id:
        return None
    pl = db.get(PriceList, buyer.pricelist_id)
    if not pl or not pl.active:
        return None
    if pl.start_date and on < pl.start_date:
        return None
    if pl.end_date and on > pl.end_date:
        return None
    return pl


def last_price(db: Session, buyer_id: int, spec_id: int, unit: str) -> int | None:
    stmt = (
        select(OrderLine.unit_price)
        .join(Order, Order.id == OrderLine.order_id)
        .where(
            Order.buyer_id == buyer_id,
            Order.status.in_(("paid", "credit")),
            OrderLine.spec_id == spec_id,
            OrderLine.sell_unit == unit,
        )
        .order_by(Order.created_at.desc(), Order.id.desc())
        .limit(1)
    )
    return db.scalar(stmt)


@dataclass
class ResolvedPrice:
    price: int | None
    source: str  # pricelist / last / default / none


def resolve_price(
    db: Session, buyer: Buyer | None, spec: Spec, unit: str, on: date | None = None
) -> ResolvedPrice:
    on = on or date.today()
    if buyer is not None and not buyer.is_walk_in:
        pl = active_pricelist(db, buyer, on)
        if pl:
            item = db.scalar(
                select(PriceListItem).where(
                    PriceListItem.pricelist_id == pl.id, PriceListItem.spec_id == spec.id
                )
            )
            if item:
                p = rule_price(item, spec, unit)
                if p:
                    return ResolvedPrice(p, "pricelist")
        p = last_price(db, buyer.id, spec.id, unit)
        if p:
            return ResolvedPrice(p, "last")
    p = default_price(spec, unit)
    if p:
        return ResolvedPrice(p, "default")
    return ResolvedPrice(None, "none")


def line_amount(qty: Decimal, unit_price: int, mode: str = "yuan") -> int:
    """单行金额（分）。mode = yuan：凑到元（四舍五入，和菜小秘小票一致）；fen：到分。"""
    raw = Decimal(qty) * unit_price
    if mode == "fen":
        return int(raw.quantize(Decimal(1), rounding=ROUND_HALF_UP))
    return int((raw / 100).quantize(Decimal(1), rounding=ROUND_HALF_UP)) * 100
