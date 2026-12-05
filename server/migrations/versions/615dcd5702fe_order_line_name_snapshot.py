"""order line name snapshot

Revision ID: 615dcd5702fe
Revises: 4c0d6fdf93fe
Create Date: 2026-12-05 10:29:49.843759

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '615dcd5702fe'
down_revision: Union[str, Sequence[str], None] = '4c0d6fdf93fe'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """订单行记下开单当时的品名、规格名；已有的旧单用现在的名字补上。"""
    op.add_column("order_line", sa.Column("product_name", sa.String(length=64), nullable=False, server_default=""))
    op.add_column("order_line", sa.Column("spec_name", sa.String(length=32), nullable=False, server_default=""))
    op.execute(
        "UPDATE order_line SET product_name = p.name, spec_name = s.name "
        "FROM spec s JOIN product p ON p.id = s.product_id WHERE s.id = order_line.spec_id"
    )


def downgrade() -> None:
    op.drop_column("order_line", "spec_name")
    op.drop_column("order_line", "product_name")
