from datetime import date, datetime
from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Text, func
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class RecoveryRequest(Base):
    """삭제 항목과 운영자의 복구 요청 처리 상태를 보관한다."""

    __tablename__ = "recovery_requests"
    __table_args__ = (
        CheckConstraint("status IN ('pending', 'restored', 'closed')", name="ck_recovery_requests_status"),
        CheckConstraint(
            "target_type IN ('transaction', 'payment_method', 'income_record', 'income_plan')",
            name="ck_recovery_requests_target_type",
        ),
        CheckConstraint(
            "(target_type = 'transaction' AND target_id IS NULL) "
            "OR (target_id IS NOT NULL AND approx_deleted_on IS NOT NULL)",
            name="ck_recovery_requests_target_details",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    ledger_id: Mapped[UUID] = mapped_column(ForeignKey("ledgers.id", ondelete="CASCADE"))
    user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    # 기존 거래 문의에는 ID가 없어서 운영자가 가계부 내 거래를 확인한다.
    target_type: Mapped[str] = mapped_column(Text, server_default="transaction")
    target_id: Mapped[UUID | None]
    approx_deleted_on: Mapped[date | None]
    details: Mapped[str | None] = mapped_column(Text)
    status: Mapped[str] = mapped_column(Text, server_default="pending")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
