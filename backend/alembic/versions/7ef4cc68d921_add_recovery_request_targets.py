"""복구 요청에 항목 유형과 선택한 항목 ID를 기록한다."""

import sqlalchemy as sa

from alembic import op

revision = "7ef4cc68d921"
down_revision = "34de769f5ac8"
branch_labels = None
depends_on = None


def upgrade() -> None:
    """기존 거래 문의를 유지하면서 새 복구 유형을 추가한다."""
    op.add_column(
        "recovery_requests",
        sa.Column(
            "target_type", sa.Text(), server_default="transaction", nullable=False
        ),
    )
    op.add_column("recovery_requests", sa.Column("target_id", sa.Uuid()))
    op.create_check_constraint(
        "ck_recovery_requests_target_type",
        "recovery_requests",
        "target_type IN ('transaction', 'payment_method', 'income_record', 'income_plan')",
    )
    op.create_check_constraint(
        "ck_recovery_requests_target_details",
        "recovery_requests",
        "(target_type = 'transaction' AND target_id IS NULL) "
        "OR (target_id IS NOT NULL AND approx_deleted_on IS NOT NULL)",
    )


def downgrade() -> None:
    """추가한 대상 필드와 검증 제약을 제거한다."""
    op.drop_constraint(
        "ck_recovery_requests_target_details", "recovery_requests", type_="check"
    )
    op.drop_constraint(
        "ck_recovery_requests_target_type", "recovery_requests", type_="check"
    )
    op.drop_column("recovery_requests", "target_id")
    op.drop_column("recovery_requests", "target_type")
