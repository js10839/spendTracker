"""가계부별 거래 복구 문의를 보관한다."""

import sqlalchemy as sa

from alembic import op

revision = "2d6fa03c58e1"
down_revision = "ab73c4e981f2"
branch_labels = None
depends_on = None


def upgrade() -> None:
    """인증된 API와 운영자만 문의를 처리하도록 저장소를 만든다."""
    op.create_table(
        "recovery_requests",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("ledger_id", sa.Uuid(), sa.ForeignKey("ledgers.id", ondelete="CASCADE"), nullable=False),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("approx_deleted_on", sa.Date()),
        sa.Column("details", sa.Text()),
        sa.Column("status", sa.Text(), server_default="pending", nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.CheckConstraint("status IN ('pending', 'restored', 'closed')", name="ck_recovery_requests_status"),
    )
    op.execute("ALTER TABLE recovery_requests ENABLE ROW LEVEL SECURITY")


def downgrade() -> None:
    """복구 문의 테이블을 제거한다."""
    op.drop_table("recovery_requests")
