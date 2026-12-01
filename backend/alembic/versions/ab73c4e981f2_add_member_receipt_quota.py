"""회원 플랜의 월 스캔 한도와 성공 사용 기록을 추가한다."""

import sqlalchemy as sa

from alembic import op

revision = "ab73c4e981f2"
down_revision = "8573dd84a5e3"
branch_labels = None
depends_on = None


def upgrade() -> None:
    """기존 프로필과 앞으로 생성될 프로필에 동일한 플랜 정책을 적용한다."""
    op.add_column("users", sa.Column("receipt_scan_limit", sa.Integer(), sa.Computed("CASE WHEN plan = 'pro' THEN 50 ELSE 15 END", persisted=True), nullable=False))
    op.create_table(
        "receipt_scans",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("scanned_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_receipt_scans_user_time", "receipt_scans", ["user_id", "scanned_at"])
    # 사용량은 서버만 기록하고 모바일은 인증된 프로필 API로 읽는다.
    op.execute("ALTER TABLE receipt_scans ENABLE ROW LEVEL SECURITY")


def downgrade() -> None:
    """월 사용 기록과 플랜에서 계산한 한도 컬럼을 제거한다."""
    op.drop_table("receipt_scans")
    op.drop_column("users", "receipt_scan_limit")
