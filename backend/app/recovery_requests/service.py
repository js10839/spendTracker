from uuid import UUID

from fastapi import HTTPException
from sqlalchemy.orm import Session

from app.recovery_requests import repository
from app.recovery_requests.schema import RecoveryRequestCreate, RecoveryRequestRead
from app.transactions.service import restore_deleted_transaction_for_admin


def submit_request(db: Session, ledger_id: UUID, user_id: UUID, data: RecoveryRequestCreate) -> RecoveryRequestRead:
    """접수가 커밋된 뒤에만 접수증을 반환한다."""
    try:
        receipt = RecoveryRequestRead.model_validate(repository.add_request(db, ledger_id, user_id, data))
        db.commit()
        return receipt
    except Exception:
        db.rollback()
        raise


def resolve_request(db: Session, request_id: UUID, transaction_id: UUID | None) -> None:
    """운영자가 선택한 거래 복구와 문의 종결을 같은 트랜잭션으로 처리한다."""
    try:
        request = repository.lock_pending(db, request_id)
        if request is None:
            raise HTTPException(404, "Pending recovery request not found")
        if transaction_id is None:
            request.status = "closed"
            db.commit()
        else:
            # 기존 관리자 함수의 커밋에 상태 변경을 함께 포함한다. 복구 실패 시 둘 다 롤백한다.
            request.status = "restored"
            restore_deleted_transaction_for_admin(db, request.ledger_id, transaction_id)
    except Exception:
        db.rollback()
        raise
