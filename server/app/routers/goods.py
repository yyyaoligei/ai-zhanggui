"""分类、货品、规格、改成本预览、报价单、带价。"""
from __future__ import annotations

from datetime import date
from decimal import Decimal

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from .. import pricing
from ..auth import current_staff
from ..db import get_db
from ..models import Buyer, Category, Order, OrderLine, PriceList, PriceListItem, Product, Spec, Staff, StockMove
from ..schemas import (
    CategoryIn,
    CategoryOut,
    CostChange,
    PriceChange,
    PriceHint,
    PriceHints,
    PriceItemOut,
    PriceListIn,
    PriceListOut,
    ProductIn,
    ProductOut,
    ResolvedPriceOut,
    SpecOut,
    Unit,
)
from ..services.common import LIVE, audit, initials, stock_map

router = APIRouter()

SPEC_FIELDS = (
    "name big_unit small_unit per_big small_jin default_sell cost_big big_mode big_value "
    "big_round small_mode small_value small_round sort active"
).split()


# ---------- 分类 ----------


@router.get("/categories", response_model=list[CategoryOut], tags=["货品"])
def list_categories(db: Session = Depends(get_db), _: Staff = Depends(current_staff)):
    return db.scalars(select(Category).order_by(Category.sort, Category.id)).all()


@router.post("/categories", response_model=CategoryOut, tags=["货品"])
def add_category(data: CategoryIn, db: Session = Depends(get_db), _: Staff = Depends(current_staff)):
    if db.scalar(select(Category).where(Category.name == data.name)):
        raise HTTPException(409, "这个分类已经有了")
    c = Category(**data.model_dump())
    db.add(c)
    db.commit()
    return c


# ---------- 货品 ----------


def locked_specs(db: Session, spec_ids: list[int]) -> set[int]:
    """开过单（含作废的单）的规格：单位和换算不能再改，不然旧单退库存会按新换算算错。"""
    if not spec_ids:
        return set()
    return set(db.scalars(select(OrderLine.spec_id).where(OrderLine.spec_id.in_(spec_ids)).distinct()))


def spec_out(spec: Spec, stock, locked: bool = False) -> SpecOut:
    return SpecOut.model_validate(spec).model_copy(
        update={
            "stock": stock,
            "locked": locked,
            "price_big": pricing.default_price(spec, "big"),
            "price_small": pricing.default_price(spec, "small") if spec.small_unit else None,
        }
    )


def product_out(db: Session, p: Product) -> ProductOut:
    stocks = stock_map(db, [s.id for s in p.specs])
    locked = locked_specs(db, [s.id for s in p.specs])
    return ProductOut(
        id=p.id,
        name=p.name,
        pinyin=p.pinyin,
        category_id=p.category_id,
        graded=p.graded,
        allow_oversell=p.allow_oversell,
        active=p.active,
        specs=[spec_out(s, stocks[s.id], s.id in locked) for s in p.specs],
    )


@router.get("/products", response_model=list[ProductOut], tags=["货品"])
def list_products(
    q: str = "",
    category_id: int | None = None,
    include_inactive: bool = False,
    db: Session = Depends(get_db),
    _: Staff = Depends(current_staff),
):
    stmt = select(Product)
    if not include_inactive:
        stmt = stmt.where(Product.active.is_(True))
    if category_id is not None:
        stmt = stmt.where(Product.category_id == category_id)
    if q:
        stmt = stmt.where(or_(Product.name.ilike(f"%{q}%"), Product.pinyin.ilike(f"%{q.upper()}%")))
    products = db.scalars(stmt.order_by(Product.pinyin)).all()
    all_ids = [s.id for p in products for s in p.specs]
    stocks = stock_map(db, all_ids)
    locked = locked_specs(db, all_ids)
    return [
        ProductOut(
            id=p.id,
            name=p.name,
            pinyin=p.pinyin,
            category_id=p.category_id,
            graded=p.graded,
            allow_oversell=p.allow_oversell,
            active=p.active,
            specs=[spec_out(s, stocks[s.id], s.id in locked) for s in p.specs],
        )
        for p in products
    ]


def _check_spec(s) -> None:
    if s.small_unit and s.per_big <= 0:
        raise HTTPException(400, "「1 个大单位等于几个小单位」要大于 0")
    if s.default_sell == "small" and not s.small_unit:
        raise HTTPException(400, "没有小单位，不能默认按小单位开单")


@router.post("/products", response_model=ProductOut, tags=["货品"])
def add_product(data: ProductIn, db: Session = Depends(get_db), me: Staff = Depends(current_staff)):
    p = Product(
        name=data.name,
        pinyin=data.pinyin or initials(data.name),
        category_id=data.category_id,
        graded=data.graded,
        allow_oversell=data.allow_oversell,
        active=data.active,
    )
    db.add(p)
    db.flush()
    for i, s in enumerate(data.specs):
        _check_spec(s)
        spec = Spec(product_id=p.id, **{k: getattr(s, k) for k in SPEC_FIELDS})
        spec.sort = s.sort or i
        db.add(spec)
        db.flush()
        if s.opening_stock:
            db.add(StockMove(spec_id=spec.id, kind="opening", qty=s.opening_stock, staff_id=me.id))
    audit(db, me.id, "add_product", "product", p.id, after={"name": p.name})
    db.commit()
    db.refresh(p)
    return product_out(db, p)


@router.get("/products/{product_id}", response_model=ProductOut, tags=["货品"])
def get_product(product_id: int, db: Session = Depends(get_db), _: Staff = Depends(current_staff)):
    p = db.get(Product, product_id)
    if not p:
        raise HTTPException(404, "货品不存在")
    return product_out(db, p)


@router.put("/products/{product_id}", response_model=ProductOut, tags=["货品"])
def update_product(
    product_id: int, data: ProductIn, db: Session = Depends(get_db), me: Staff = Depends(current_staff)
):
    """改货品和规格。规格不删：不要的规格传 active = false。成本请用「改成本」接口，好先看价格变化。"""
    p = db.get(Product, product_id)
    if not p:
        raise HTTPException(404, "货品不存在")
    before = product_out(db, p).model_dump(mode="json")
    p.name, p.category_id = data.name, data.category_id
    p.pinyin = data.pinyin or initials(data.name)
    p.graded, p.allow_oversell, p.active = data.graded, data.allow_oversell, data.active
    existing = {s.id: s for s in p.specs}
    locked = locked_specs(db, list(existing))
    for i, s in enumerate(data.specs):
        _check_spec(s)
        if s.id is not None:
            spec = existing.get(s.id)
            if spec is None:
                raise HTTPException(400, f"规格 {s.id} 不属于这个货品")
            if spec.id in locked and (
                s.big_unit != spec.big_unit or s.small_unit != spec.small_unit or Decimal(s.per_big) != spec.per_big
            ):
                label = spec.name or p.name
                raise HTTPException(400, f"「{label}」已经开过单，单位和换算不能改；要改请停用这个规格，再加一个新规格")
        else:
            spec = Spec(product_id=p.id)
            db.add(spec)
        for k in SPEC_FIELDS:
            setattr(spec, k, getattr(s, k))
        spec.sort = s.sort or i
        db.flush()
        if s.id is None and s.opening_stock:
            db.add(StockMove(spec_id=spec.id, kind="opening", qty=s.opening_stock, staff_id=me.id))
    db.flush()
    db.refresh(p)
    out = product_out(db, p)
    audit(db, me.id, "edit_product", "product", p.id, before=before, after=out.model_dump(mode="json"))
    db.commit()
    return out


# ---------- 改成本：先预览价格变化，再确认 ----------


def _price_changes(db: Session, spec: Spec, new_cost: int) -> list[PriceChange]:
    units: list[Unit] = ["big", "small"] if spec.small_unit else ["big"]
    old_cost = spec.cost_big
    rows: list[tuple[str, int | None, object]] = [("默认价", None, spec)]
    items = db.execute(
        select(PriceListItem, PriceList)
        .join(PriceList, PriceList.id == PriceListItem.pricelist_id)
        .where(PriceListItem.spec_id == spec.id)
    ).all()
    rows += [(pl.name, pl.id, item) for item, pl in items]
    out: list[PriceChange] = []
    for where, pl_id, rule in rows:
        for u in units:
            spec.cost_big = old_cost
            before = pricing.rule_price(rule, spec, u)
            spec.cost_big = new_cost
            after = pricing.rule_price(rule, spec, u)
            if before != after:
                out.append(PriceChange(where=where, pricelist_id=pl_id, unit=u, before=before, after=after))
    spec.cost_big = old_cost
    return out


@router.post("/specs/{spec_id}/cost-preview", response_model=list[PriceChange], tags=["货品"])
def cost_preview(
    spec_id: int, data: CostChange, db: Session = Depends(get_db), _: Staff = Depends(current_staff)
):
    spec = db.get(Spec, spec_id)
    if not spec:
        raise HTTPException(404, "规格不存在")
    changes = _price_changes(db, spec, data.cost_big)
    db.rollback()
    return changes


@router.put("/specs/{spec_id}/cost", response_model=list[PriceChange], tags=["货品"])
def set_cost(
    spec_id: int, data: CostChange, db: Session = Depends(get_db), me: Staff = Depends(current_staff)
):
    spec = db.get(Spec, spec_id)
    if not spec:
        raise HTTPException(404, "规格不存在")
    changes = _price_changes(db, spec, data.cost_big)
    before = spec.cost_big
    spec.cost_big = data.cost_big
    audit(db, me.id, "set_cost", "spec", spec.id, before={"cost_big": before},
          after={"cost_big": data.cost_big, "changes": [c.model_dump() for c in changes]})
    db.commit()
    return changes


# ---------- 报价单 ----------


def pricelist_out(db: Session, pl: PriceList) -> PriceListOut:
    buyer_ids = list(db.scalars(select(Buyer.id).where(Buyer.pricelist_id == pl.id)))
    items = []
    for it in pl.items:
        spec = db.get(Spec, it.spec_id)
        items.append(
            PriceItemOut.model_validate(it).model_copy(
                update={
                    "price_big": pricing.rule_price(it, spec, "big"),
                    "price_small": pricing.rule_price(it, spec, "small") if spec.small_unit else None,
                }
            )
        )
    return PriceListOut(
        id=pl.id, name=pl.name, active=pl.active, start_date=pl.start_date, end_date=pl.end_date,
        buyer_ids=buyer_ids, items=items,
    )


def _save_pricelist(db: Session, pl: PriceList, data: PriceListIn) -> None:
    pl.name, pl.active, pl.start_date, pl.end_date = data.name, data.active, data.start_date, data.end_date
    db.flush()
    keep = {i.spec_id for i in data.items}
    by_spec = {it.spec_id: it for it in pl.items}
    for it in list(pl.items):
        if it.spec_id not in keep:
            db.delete(it)
    for i in data.items:
        if db.get(Spec, i.spec_id) is None:
            raise HTTPException(400, f"规格 {i.spec_id} 不存在")
        row = by_spec.get(i.spec_id) or PriceListItem(pricelist_id=pl.id, spec_id=i.spec_id)
        for k, v in i.model_dump().items():
            setattr(row, k, v)
        db.add(row)
    # 一个买家同一时间只用一张报价单
    for b in db.scalars(select(Buyer).where(Buyer.pricelist_id == pl.id)):
        if b.id not in data.buyer_ids:
            b.pricelist_id = None
    for bid in data.buyer_ids:
        b = db.get(Buyer, bid)
        if b is None:
            raise HTTPException(400, f"买家 {bid} 不存在")
        b.pricelist_id = pl.id


@router.get("/pricelists", response_model=list[PriceListOut], tags=["报价单"])
def list_pricelists(db: Session = Depends(get_db), _: Staff = Depends(current_staff)):
    return [pricelist_out(db, pl) for pl in db.scalars(select(PriceList).order_by(PriceList.id))]


@router.post("/pricelists", response_model=PriceListOut, tags=["报价单"])
def add_pricelist(data: PriceListIn, db: Session = Depends(get_db), me: Staff = Depends(current_staff)):
    pl = PriceList(name=data.name)
    db.add(pl)
    db.flush()
    _save_pricelist(db, pl, data)
    audit(db, me.id, "add_pricelist", "pricelist", pl.id, after=data.model_dump(mode="json"))
    db.commit()
    db.refresh(pl)
    return pricelist_out(db, pl)


@router.get("/pricelists/{pl_id}", response_model=PriceListOut, tags=["报价单"])
def get_pricelist(pl_id: int, db: Session = Depends(get_db), _: Staff = Depends(current_staff)):
    pl = db.get(PriceList, pl_id)
    if not pl:
        raise HTTPException(404, "报价单不存在")
    return pricelist_out(db, pl)


@router.put("/pricelists/{pl_id}", response_model=PriceListOut, tags=["报价单"])
def update_pricelist(
    pl_id: int, data: PriceListIn, db: Session = Depends(get_db), me: Staff = Depends(current_staff)
):
    pl = db.get(PriceList, pl_id)
    if not pl:
        raise HTTPException(404, "报价单不存在")
    before = pricelist_out(db, pl).model_dump(mode="json")
    _save_pricelist(db, pl, data)
    db.flush()
    db.refresh(pl)
    out = pricelist_out(db, pl)
    audit(db, me.id, "edit_pricelist", "pricelist", pl.id, before=before, after=out.model_dump(mode="json"))
    db.commit()
    return out


# ---------- 带价 ----------


@router.get("/price", response_model=ResolvedPriceOut, tags=["报价单"])
def resolve(
    spec_id: int,
    unit: Unit | None = None,
    buyer_id: int | None = None,
    on: date | None = None,
    db: Session = Depends(get_db),
    _: Staff = Depends(current_staff),
):
    """开单时带出的单价：报价单 → 这个买家上次的价 → 默认价。"""
    spec = db.get(Spec, spec_id)
    if not spec:
        raise HTTPException(404, "规格不存在")
    buyer = db.get(Buyer, buyer_id) if buyer_id else None
    r = pricing.resolve_price(db, buyer, spec, unit or spec.default_sell, on)
    return ResolvedPriceOut(price=r.price, source=r.source)


@router.get("/buyers/{buyer_id}/price-hints", response_model=PriceHints, tags=["报价单"])
def price_hints(buyer_id: int, db: Session = Depends(get_db), _: Staff = Depends(current_staff)):
    """开单页一次拿全：这个买家每个品名上次买的规格，以及报价单价 / 上次价（没有的就用默认价，不在这里）。"""
    buyer = db.get(Buyer, buyer_id)
    if not buyer:
        raise HTTPException(404, "买家不存在")
    rows = db.execute(
        select(Spec.product_id, OrderLine.spec_id, OrderLine.sell_unit)
        .join(Order, Order.id == OrderLine.order_id)
        .join(Spec, Spec.id == OrderLine.spec_id)
        .where(Order.buyer_id == buyer.id, Order.status.in_(LIVE))
        .order_by(Order.created_at.desc(), Order.id.desc(), OrderLine.line_no)
    ).all()
    last_specs: dict[int, int] = {}
    candidates: set[tuple[int, str]] = set()
    for product_id, spec_id, unit in rows:
        last_specs.setdefault(product_id, spec_id)
        candidates.add((spec_id, unit))
    pl = pricing.active_pricelist(db, buyer, date.today())
    if pl:
        for item in pl.items:
            candidates.update({(item.spec_id, "big"), (item.spec_id, "small")})
    prices = []
    for spec_id, unit in sorted(candidates):
        spec = db.get(Spec, spec_id)
        if unit == "small" and not spec.small_unit:
            continue
        r = pricing.resolve_price(db, buyer, spec, unit)
        if r.source in ("pricelist", "last"):
            prices.append(PriceHint(spec_id=spec_id, unit=unit, price=r.price, source=r.source))
    return PriceHints(last_specs=last_specs, prices=prices)
