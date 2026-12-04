from uuid import UUID

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.models.recovery_request import RecoveryRequest
from app.recovery_requests.schema import RecoveryRequestCreate


def add_request(db: Session, ledger_id: UUID, user_id: UUID, data: RecoveryRequestCreate) -> RecoveryRequest:
    """서버에서 확인한 가계부와 신청자에게 문의를 연결한다."""
    request = RecoveryRequest(ledger_id=ledger_id, user_id=user_id, approx_deleted_on=data.approx_deleted_on, details=data.details or None)
    db.add(request)
    db.flush()
    return request


def lock_pending(db: Session, request_id: UUID) -> RecoveryRequest | None:
    """두 운영자가 같은 문의를 중복 처리하지 않도록 대기 건을 잠근다."""
    return db.scalar(select(RecoveryRequest).where(RecoveryRequest.id == request_id, RecoveryRequest.status == "pending").with_for_update())
