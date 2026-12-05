"""数据表。

约定：
- 金额一律存「分」（整数），不会有小数误差。
- 数量存到小数点后 3 位（Numeric）。
- 不真正删除数据：用 active / status 标记，改动写操作记录。
"""
from __future__ import annotations

from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import (
    JSON,
    Boolean,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    Numeric,
    String,
    Text,
    UniqueConstraint,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from .db import Base

QTY = Numeric(14, 3)
RATE = Numeric(12, 4)


class Setting(Base):
    """店铺级设置（键值对），比如商行名、单行金额凑整方式。"""

    __tablename__ = "setting"
    key: Mapped[str] = mapped_column(String(64), primary_key=True)
    value: Mapped[dict] = mapped_column(JSON)


class Staff(Base):
    __tablename__ = "staff"
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(32), unique=True)
    pin_hash: Mapped[str] = mapped_column(String(128))
    role: Mapped[str] = mapped_column(String(16), default="cashier")  # owner / cashier
    active: Mapped[bool] = mapped_column(Boolean, default=True)


# ---------- 买家 ----------


class Buyer(Base):
    """买家：算钱的这一级（欠款、报价单、结算方式都挂这里）。"""

    __tablename__ = "buyer"
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(64), index=True)
    pinyin: Mapped[str] = mapped_column(String(64), default="", index=True)
    contact: Mapped[str] = mapped_column(String(32), default="")
    phone: Mapped[str] = mapped_column(String(32), default="")
    note: Mapped[str] = mapped_column(Text, default="")
    settle_mode: Mapped[str] = mapped_column(String(8), default="credit")  # credit 赊欠 / cash 现结
    label_by_item: Mapped[bool] = mapped_column(Boolean, default=False)
    label_by_point: Mapped[bool] = mapped_column(Boolean, default=False)
    pricelist_id: Mapped[int | None] = mapped_column(ForeignKey("pricelist.id"), nullable=True)
    caixm_old_debt: Mapped[int] = mapped_column(Integer, default=0)  # 菜小秘旧欠，只看
    balance: Mapped[int] = mapped_column(Integer, default=0)  # 多付/改单退回的余额
    is_walk_in: Mapped[bool] = mapped_column(Boolean, default=False)  # 临时客户
    active: Mapped[bool] = mapped_column(Boolean, default=True)

    points: Mapped[list[DeliveryPoint]] = relationship(
        back_populates="buyer", order_by="DeliveryPoint.sort", lazy="selectin"
    )


class DeliveryPoint(Base):
    """收货点：买家下面的第二级，只管送哪、装给谁。"""

    __tablename__ = "delivery_point"
    id: Mapped[int] = mapped_column(primary_key=True)
    buyer_id: Mapped[int] = mapped_column(ForeignKey("buyer.id"), index=True)
    name: Mapped[str] = mapped_column(String(64))
    plate: Mapped[str] = mapped_column(String(32), default="")  # 车牌号
    phone: Mapped[str] = mapped_column(String(32), default="")
    note: Mapped[str] = mapped_column(Text, default="")
    sort: Mapped[int] = mapped_column(Integer, default=0)
    active: Mapped[bool] = mapped_column(Boolean, default=True)

    buyer: Mapped[Buyer] = relationship(back_populates="points")


# ---------- 货品：分类 → 品名 → 规格 ----------


class Category(Base):
    __tablename__ = "category"
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(32), unique=True)
    sort: Mapped[int] = mapped_column(Integer, default=0)


class Product(Base):
    __tablename__ = "product"
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(64), index=True)
    pinyin: Mapped[str] = mapped_column(String(64), default="", index=True)
    category_id: Mapped[int | None] = mapped_column(ForeignKey("category.id"), nullable=True)
    graded: Mapped[bool] = mapped_column(Boolean, default=False)
    allow_oversell: Mapped[bool] = mapped_column(Boolean, default=True)
    active: Mapped[bool] = mapped_column(Boolean, default=True)

    specs: Mapped[list[Spec]] = relationship(back_populates="product", order_by="Spec.sort", lazy="selectin")


class Spec(Base):
    """规格：最底下一层，自己定单位、换算、成本、算价公式和库存。

    大单位 = 件 / 盒 / 斤…；小单位 = 包 / 斤…（可以没有）。
    per_big = 1 个大单位等于几个小单位；库存按小单位记（没有小单位就按大单位记）。
    价格公式：mode = mul（成本×）/ add（成本+）/ fixed（固定价）/ none（没定）；
    value 对 mul 是倍数，对 add / fixed 是「元」；round = up / down（凑整到 1 元）。
    """

    __tablename__ = "spec"
    id: Mapped[int] = mapped_column(primary_key=True)
    product_id: Mapped[int] = mapped_column(ForeignKey("product.id"), index=True)
    name: Mapped[str] = mapped_column(String(32), default="")  # 空 = 只有一种规格
    big_unit: Mapped[str] = mapped_column(String(8))
    small_unit: Mapped[str] = mapped_column(String(8), default="")
    per_big: Mapped[Decimal] = mapped_column(QTY, default=Decimal(1))
    small_jin: Mapped[Decimal | None] = mapped_column(QTY, nullable=True)  # 1 小单位几斤，显示用
    default_sell: Mapped[str] = mapped_column(String(8), default="big")  # big / small
    cost_big: Mapped[int | None] = mapped_column(Integer, nullable=True)  # 件成本（分）
    big_mode: Mapped[str] = mapped_column(String(8), default="none")
    big_value: Mapped[Decimal | None] = mapped_column(RATE, nullable=True)
    big_round: Mapped[str] = mapped_column(String(4), default="up")
    small_mode: Mapped[str] = mapped_column(String(8), default="none")
    small_value: Mapped[Decimal | None] = mapped_column(RATE, nullable=True)
    small_round: Mapped[str] = mapped_column(String(4), default="up")
    sort: Mapped[int] = mapped_column(Integer, default=0)
    active: Mapped[bool] = mapped_column(Boolean, default=True)

    product: Mapped[Product] = relationship(back_populates="specs")


# ---------- 报价单 ----------


class PriceList(Base):
    __tablename__ = "pricelist"
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(64))
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    start_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    end_date: Mapped[date | None] = mapped_column(Date, nullable=True)  # 空 = 长期有效

    items: Mapped[list[PriceListItem]] = relationship(back_populates="pricelist", lazy="selectin")


class PriceListItem(Base):
    """报价单里每个规格单独一条公式（格式同规格上的默认价公式）。"""

    __tablename__ = "pricelist_item"
    __table_args__ = (UniqueConstraint("pricelist_id", "spec_id"),)
    id: Mapped[int] = mapped_column(primary_key=True)
    pricelist_id: Mapped[int] = mapped_column(ForeignKey("pricelist.id"), index=True)
    spec_id: Mapped[int] = mapped_column(ForeignKey("spec.id"))
    big_mode: Mapped[str] = mapped_column(String(8), default="none")
    big_value: Mapped[Decimal | None] = mapped_column(RATE, nullable=True)
    big_round: Mapped[str] = mapped_column(String(4), default="up")
    small_mode: Mapped[str] = mapped_column(String(8), default="none")
    small_value: Mapped[Decimal | None] = mapped_column(RATE, nullable=True)
    small_round: Mapped[str] = mapped_column(String(4), default="up")

    pricelist: Mapped[PriceList] = relationship(back_populates="items")


# ---------- 票号 ----------


class TicketCounter(Base):
    """全店一个流水号；只有一行。"""

    __tablename__ = "ticket_counter"
    id: Mapped[int] = mapped_column(primary_key=True)
    next_no: Mapped[int] = mapped_column(Integer, default=1)


class TicketBlock(Base):
    """每台设备领一段号，断网时用自己手里的号。"""

    __tablename__ = "ticket_block"
    id: Mapped[int] = mapped_column(primary_key=True)
    device_id: Mapped[str] = mapped_column(String(64), index=True)
    start_no: Mapped[int] = mapped_column(Integer)
    end_no: Mapped[int] = mapped_column(Integer)  # 含
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# ---------- 开单和收钱 ----------


class Order(Base):
    """订单。改单生成同票号的新一版，旧版 status = superseded。"""

    __tablename__ = "order"
    __table_args__ = (UniqueConstraint("ticket_no", "version"),)
    id: Mapped[int] = mapped_column(primary_key=True)
    ticket_no: Mapped[int] = mapped_column(Integer, index=True)
    version: Mapped[int] = mapped_column(Integer, default=1)
    buyer_id: Mapped[int] = mapped_column(ForeignKey("buyer.id"), index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    order_date: Mapped[date] = mapped_column(Date)
    goods_total: Mapped[int] = mapped_column(Integer)  # 货款合计
    discount: Mapped[int] = mapped_column(Integer, default=0)  # 优惠 + 抹零
    surcharge: Mapped[int] = mapped_column(Integer, default=0)  # 多收
    extra_fee: Mapped[int] = mapped_column(Integer, default=0)  # 额外费用
    receivable: Mapped[int] = mapped_column(Integer)  # 应收
    paid: Mapped[int] = mapped_column(Integer, default=0)  # 当场实收
    unpaid: Mapped[int] = mapped_column(Integer, default=0)  # 还欠多少（还款会冲减）
    status: Mapped[str] = mapped_column(String(12), index=True)  # paid / credit / void / superseded
    note: Mapped[str] = mapped_column(Text, default="")
    staff_id: Mapped[int | None] = mapped_column(ForeignKey("staff.id"), nullable=True)
    source: Mapped[str] = mapped_column(String(8), default="manual")  # manual / ai
    device_id: Mapped[str] = mapped_column(String(64), default="")
    offline_id: Mapped[str | None] = mapped_column(String(64), unique=True, nullable=True)
    print_labels: Mapped[dict] = mapped_column(JSON, default=dict)  # {"item": bool, "point": bool}

    buyer: Mapped[Buyer] = relationship(lazy="selectin")
    lines: Mapped[list[OrderLine]] = relationship(
        back_populates="order", order_by="OrderLine.line_no", cascade="all, delete-orphan", lazy="selectin"
    )


class OrderLine(Base):
    __tablename__ = "order_line"
    id: Mapped[int] = mapped_column(primary_key=True)
    order_id: Mapped[int] = mapped_column(ForeignKey("order.id"), index=True)
    line_no: Mapped[int] = mapped_column(Integer)
    point_id: Mapped[int | None] = mapped_column(ForeignKey("delivery_point.id"), nullable=True)
    spec_id: Mapped[int] = mapped_column(ForeignKey("spec.id"))
    sell_unit: Mapped[str] = mapped_column(String(8))  # big / small
    unit_name: Mapped[str] = mapped_column(String(8))  # 开单当时的单位名，打印用
    product_name: Mapped[str] = mapped_column(String(64), default="")  # 开单当时的品名，以后改名旧单不变
    spec_name: Mapped[str] = mapped_column(String(32), default="")  # 开单当时的规格名
    qty: Mapped[Decimal] = mapped_column(QTY)
    unit_price: Mapped[int] = mapped_column(Integer)  # 分
    amount: Mapped[int] = mapped_column(Integer)  # 分
    unit_cost: Mapped[int | None] = mapped_column(Integer, nullable=True)  # 开单当时的成本快照
    price_source: Mapped[str] = mapped_column(String(12), default="manual")
    note: Mapped[str] = mapped_column(Text, default="")
    label_copies: Mapped[int] = mapped_column(Integer, default=1)

    order: Mapped[Order] = relationship(back_populates="lines")
    spec: Mapped[Spec] = relationship(lazy="selectin")
    point: Mapped[DeliveryPoint | None] = relationship()


class Payment(Base):
    """还款。一笔还款可以冲好几张单（见 PaymentAllocation）。"""

    __tablename__ = "payment"
    id: Mapped[int] = mapped_column(primary_key=True)
    buyer_id: Mapped[int] = mapped_column(ForeignKey("buyer.id"), index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    amount: Mapped[int] = mapped_column(Integer)  # 收到的钱
    discount: Mapped[int] = mapped_column(Integer, default=0)  # 还款优惠
    staff_id: Mapped[int | None] = mapped_column(ForeignKey("staff.id"), nullable=True)
    note: Mapped[str] = mapped_column(Text, default="")
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    revoked_by: Mapped[int | None] = mapped_column(ForeignKey("staff.id"), nullable=True)

    allocations: Mapped[list[PaymentAllocation]] = relationship(back_populates="payment", lazy="selectin")


class PaymentAllocation(Base):
    __tablename__ = "payment_allocation"
    id: Mapped[int] = mapped_column(primary_key=True)
    payment_id: Mapped[int] = mapped_column(ForeignKey("payment.id"), index=True)
    order_id: Mapped[int] = mapped_column(ForeignKey("order.id"), index=True)
    amount: Mapped[int] = mapped_column(Integer)

    payment: Mapped[Payment] = relationship(back_populates="allocations")


# ---------- 库存 ----------


class StockMove(Base):
    """库存流水；库存 = 流水累加（按小单位记，可以是负数）。"""

    __tablename__ = "stock_move"
    id: Mapped[int] = mapped_column(primary_key=True)
    spec_id: Mapped[int] = mapped_column(ForeignKey("spec.id"), index=True)
    at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    kind: Mapped[str] = mapped_column(String(12))  # opening / purchase / sale / void / edit / count / loss
    qty: Mapped[Decimal] = mapped_column(QTY)  # 小单位数，正 = 进，负 = 出
    order_id: Mapped[int | None] = mapped_column(ForeignKey("order.id"), nullable=True)
    staff_id: Mapped[int | None] = mapped_column(ForeignKey("staff.id"), nullable=True)


# ---------- 记录 ----------


class AuditLog(Base):
    """操作记录：订单的一生和异常操作都从这里出。"""

    __tablename__ = "audit_log"
    id: Mapped[int] = mapped_column(primary_key=True)
    at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    staff_id: Mapped[int | None] = mapped_column(ForeignKey("staff.id"), nullable=True)
    kind: Mapped[str] = mapped_column(String(24), index=True)
    ref_type: Mapped[str] = mapped_column(String(24))
    ref_id: Mapped[int] = mapped_column(Integer, index=True)
    before: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    after: Mapped[dict | None] = mapped_column(JSON, nullable=True)
