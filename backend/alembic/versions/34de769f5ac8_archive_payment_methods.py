"""삭제한 결제수단을 과거 거래와 함께 보존한다."""

import sqlalchemy as sa

from alembic import op

revision = "34de769f5ac8"
down_revision = "2d6fa03c58e1"
branch_labels = None
depends_on = None


def upgrade() -> None:
    """기존 결제수단은 활성 상태로 유지하고 보관 시각을 추가한다."""
    op.add_column(
        "payment_methods", sa.Column("archived_at", sa.DateTime(timezone=True))
    )


def downgrade() -> None:
    """보관 시각 컬럼을 제거한다."""
    op.drop_column("payment_methods", "archived_at")
