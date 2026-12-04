from datetime import datetime
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.db.models.receipt_scan import ReceiptScan


def count_member_scans(db: Session, user_id: UUID, start: datetime, end: datetime) -> int:
    """사용자의 UTC 달력 월에 속한 성공 기록을 집계한다."""
    return db.scalar(select(func.count()).select_from(ReceiptScan).where(ReceiptScan.user_id == user_id, ReceiptScan.scanned_at >= start, ReceiptScan.scanned_at < end))


def add_member_scan(db: Session, user_id: UUID, scanned_at: datetime) -> None:
    """이미지나 파싱 결과 없이 사용량 집계용 기록만 추가한다."""
    db.add(ReceiptScan(user_id=user_id, scanned_at=scanned_at))
