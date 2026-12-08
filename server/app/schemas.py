"""接口的输入输出格式。金额一律用「分」（整数）。"""
from __future__ import annotations

from datetime import date, datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

Mode = Literal["mul", "add", "fixed", "none"]
Round = Literal["up", "down"]
Unit = Literal["big", "small"]


class ORM(BaseModel):
    model_config = ConfigDict(from_attributes=True)


# ---------- 登录 ----------


class LoginIn(BaseModel):
    name: str
    pin: str = Field(pattern=r"^\d{4}$")


class LoginOut(BaseModel):
    token: str
    staff_id: int
    name: str
    role: str


class StaffIn(BaseModel):
    name: str
    pin: str = Field(pattern=r"^\d{4}$")
    role: Literal["owner", "cashier"] = "cashier"


class StaffOut(ORM):
    id: int
    name: str
    role: str
    active: bool


# ---------- 买家 / 收货点 ----------


class PointCreate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    name: str = Field(min_length=1, max_length=64)


class PointIn(BaseModel):
    id: int | None = None  # 带 id = 改，不带 = 新加
    name: str
    plate: str = ""
    phone: str = ""
    note: str = ""
    sort: int = 0
    active: bool = True


class PointOut(ORM):
    id: int
    name: str
    plate: str
    phone: str
    note: str
    sort: int
    active: bool


class BuyerIn(BaseModel):
    name: str
    pinyin: str | None = None  # 不填就自动生成
    contact: str = ""
    phone: str = ""
    note: str = ""
    settle_mode: Literal["credit", "cash"] = "credit"
    label_by_item: bool = False
    label_by_point: bool = False
    pricelist_id: int | None = None
    caixm_old_debt: int = 0
    active: bool = True
    points: list[PointIn] = []


class BuyerOut(ORM):
    id: int
    name: str
    pinyin: str
    contact: str
    phone: str
    note: str
    settle_mode: str
    label_by_item: bool
    label_by_point: bool
    pricelist_id: int | None
    caixm_old_debt: int
    balance: int
    is_walk_in: bool
    active: bool
    points: list[PointOut]


class BuyerBrief(BuyerOut):
    debt: int  # AI掌柜里的欠款


class UnpaidOrder(BaseModel):
    order_id: int
    ticket_no: int
    order_date: date
    receivable: int
    unpaid: int
    days: int
    goods: str = ""  # 「牛肝菌 3件、鸡枞 8斤」


class BuyerSummary(BaseModel):
    buyer: BuyerOut
    debt: int
    oldest_days: int | None
    caixm_old_debt: int
    unpaid_orders: list[UnpaidOrder]


# ---------- 货品 ----------


class CategoryIn(BaseModel):
    name: str
    sort: int = 0


class CategoryOut(ORM):
    id: int
    name: str
    sort: int


class SpecIn(BaseModel):
    id: int | None = None
    name: str = ""
    big_unit: str
    small_unit: str = ""
    per_big: Decimal = Decimal(1)
    small_jin: Decimal | None = None
    default_sell: Unit = "big"
    cost_big: int | None = None
    big_mode: Mode = "none"
    big_value: Decimal | None = None
    big_round: Round = "up"
    small_mode: Mode = "none"
    small_value: Decimal | None = None
    small_round: Round = "up"
    sort: int = 0
    active: bool = True
    opening_stock: Decimal | None = None  # 期初库存（小单位），只在新建时用


class SpecOut(ORM):
    id: int
    product_id: int
    name: str
    big_unit: str
    small_unit: str
    per_big: Decimal
    small_jin: Decimal | None
    default_sell: str
    cost_big: int | None
    big_mode: str
    big_value: Decimal | None
    big_round: str
    small_mode: str
    small_value: Decimal | None
    small_round: str
    sort: int
    active: bool
    stock: Decimal = Decimal(0)  # 小单位
    price_big: int | None = None  # 按公式算出的默认价
    price_small: int | None = None
    locked: bool = False  # 开过单：单位和换算不能再改


class ProductIn(BaseModel):
    name: str
    pinyin: str | None = None
    category_id: int | None = None
    graded: bool = False
    allow_oversell: bool = True
    active: bool = True
    specs: list[SpecIn] = Field(min_length=1)


class ProductOut(ORM):
    id: int
    name: str
    pinyin: str
    category_id: int | None
    graded: bool
    allow_oversell: bool
    active: bool
    specs: list[SpecOut]


class CostChange(BaseModel):
    cost_big: int


class PriceChange(BaseModel):
    where: str  # 「默认价」或报价单名
    pricelist_id: int | None
    unit: Unit
    before: int | None
    after: int | None


# ---------- 报价单 ----------


class PriceItemIn(BaseModel):
    spec_id: int
    big_mode: Mode = "none"
    big_value: Decimal | None = None
    big_round: Round = "up"
    small_mode: Mode = "none"
    small_value: Decimal | None = None
    small_round: Round = "up"


class PriceItemOut(PriceItemIn, ORM):
    id: int
    price_big: int | None = None
    price_small: int | None = None


class PriceListIn(BaseModel):
    name: str
    active: bool = True
    start_date: date | None = None
    end_date: date | None = None
    buyer_ids: list[int] = []
    items: list[PriceItemIn] = []


class PriceListOut(ORM):
    id: int
    name: str
    active: bool
    start_date: date | None
    end_date: date | None
    buyer_ids: list[int] = []
    items: list[PriceItemOut] = []


class ResolvedPriceOut(BaseModel):
    price: int | None
    source: str


class PriceHint(BaseModel):
    spec_id: int
    unit: Unit
    price: int
    source: str  # pricelist / last


class PriceHints(BaseModel):
    last_specs: dict[int, int]  # 品名 id -> 上次买的规格 id
    prices: list[PriceHint]


# ---------- 票号 ----------


class TicketBlockIn(BaseModel):
    device_id: str
    size: int = Field(default=20, ge=1, le=500)


class TicketBlockOut(BaseModel):
    device_id: str
    start_no: int
    end_no: int


# ---------- 开单 ----------


class LineIn(BaseModel):
    spec_id: int
    sell_unit: Unit | None = None  # 不填用规格的「开单默认按」
    qty: Decimal = Field(gt=0)
    unit_price: int | None = Field(default=None, ge=0)  # 不填就自动带价
    point_id: int | None = None
    note: str = ""
    label_copies: int = Field(default=1, ge=1, le=99)


class OrderIn(BaseModel):
    buyer_id: int | None = None  # 不填 = 临时客户
    lines: list[LineIn] = Field(min_length=1)
    discount: int = Field(default=0, ge=0)  # 优惠 + 抹零
    surcharge: int = Field(default=0, ge=0)  # 多收
    extra_fee: int = Field(default=0, ge=0)  # 额外费用
    paid: int | None = Field(default=None, ge=0)  # 实收；不填按买家默认结算方式
    order_date: date | None = None
    note: str = ""
    source: Literal["manual", "ai"] = "manual"
    device_id: str = ""
    offline_id: str | None = None  # 断网开单的编号，重复传不会变成两张
    ticket_no: int | None = None  # 断网时用自己号段里的号
    print_labels: dict[str, bool] = {}


class LineOut(ORM):
    id: int
    line_no: int
    point_id: int | None
    spec_id: int
    sell_unit: str
    unit_name: str
    qty: Decimal
    unit_price: int
    amount: int
    unit_cost: int | None
    price_source: str
    note: str
    label_copies: int
    product_name: str = ""
    spec_name: str = ""
    point_name: str | None = None


class OrderOut(ORM):
    id: int
    ticket_no: int
    version: int
    buyer_id: int
    buyer_name: str = ""
    created_at: datetime
    order_date: date
    goods_total: int
    discount: int
    surcharge: int
    extra_fee: int
    receivable: int
    paid: int
    unpaid: int
    status: str
    note: str
    staff_id: int | None
    source: str
    device_id: str
    offline_id: str | None
    print_labels: dict
    lines: list[LineOut]


class VoidIn(BaseModel):
    reason: str = ""


# ---------- 还款 ----------


class PaymentIn(BaseModel):
    buyer_id: int
    amount: int = Field(ge=0)
    discount: int = Field(default=0, ge=0)
    order_ids: list[int] | None = None  # 勾选的单；不填 = 从最早的欠款单开始冲
    note: str = ""


class AllocationOut(ORM):
    order_id: int
    amount: int


class PaymentOut(ORM):
    id: int
    buyer_id: int
    created_at: datetime
    amount: int
    discount: int
    note: str
    revoked_at: datetime | None
    allocations: list[AllocationOut]
    to_balance: int = 0  # 冲完还多出来、记到买家余额的钱


class AuditOut(ORM):
    id: int
    at: datetime
    staff_id: int | None
    kind: str
    ref_type: str
    ref_id: int
    before: dict | None
    after: dict | None
