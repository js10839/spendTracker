from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import DateTime, ForeignKey, Index, func
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class ReceiptScan(Base):
    """월 사용량 집계에 필요한 성공 시각만 남긴다."""

    __tablename__ = "receipt_scans"
    __table_args__ = (Index("ix_receipt_scans_user_time", "user_id", "scanned_at"),)

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    scanned_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
