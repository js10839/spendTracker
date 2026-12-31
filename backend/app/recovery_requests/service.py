from datetime import UTC, datetime
from uuid import UUID

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.income.service import (
    restore_deleted_income_plan_for_admin,
    restore_deleted_income_record_for_admin,
)
from app.payment_methods.service import restore_payment_method_for_admin
from app.recovery_requests import repository
from app.recovery_requests.schema import (
    DeletedRecoveryItem,
    RecoveryRequestCreate,
    RecoveryRequestRead,
    RecoveryTargetType,
)
from app.transactions.service import (
    TRANSACTION_RETENTION,
    restore_deleted_transaction_for_admin,
)


def list_deleted_items(
    db: Session, ledger_id: UUID, user_id: UUID, target_type: RecoveryTargetType
) -> list[DeletedRecoveryItem]:
    """사용자가 복구 요청 폼에서 선택할 삭제 항목을 최근 삭제순으로 표시한다."""
    cutoff = datetime.now(UTC) - TRANSACTION_RETENTION
    items = repository.deleted_items_statement(
        target_type, ledger_id, user_id, cutoff
    ).subquery()
    rows = db.execute(
        select(items).order_by(items.c.deleted_at.desc(), items.c.id)
    ).mappings()
    return [DeletedRecoveryItem.model_validate(dict(row)) for row in rows]


def submit_request(
    db: Session, ledger_id: UUID, user_id: UUID, data: RecoveryRequestCreate
) -> RecoveryRequestRead:
    """선택한 삭제 항목의 범위를 확인하고 요청을 접수한다."""
    try:
        if data.target_type is not None:
            cutoff = datetime.now(UTC) - TRANSACTION_RETENTION
            items = repository.deleted_items_statement(
                data.target_type, ledger_id, user_id, cutoff
            ).subquery()
            if (
                db.scalar(select(items.c.id).where(items.c.id == data.target_id))
                is None
            ):
                raise HTTPException(404, "Deleted recovery item not found")
        receipt = RecoveryRequestRead.model_validate(
            repository.add_request(db, ledger_id, user_id, data)
        )
        db.commit()
        return receipt
    except Exception:
        db.rollback()
        raise


def resolve_request(
    db: Session, request_id: UUID, target_id: UUID | None = None, *, close: bool = False
) -> None:
    """지정된 삭제 항목과 문의 상태를 같은 트랜잭션으로 복구한다."""
    try:
        request = repository.lock_pending(db, request_id)
        if request is None:
            raise HTTPException(404, "Pending recovery request not found")
        if close:
            request.status = "closed"
            db.commit()
            return

        if (
            target_id is not None
            and request.target_id is not None
            and target_id != request.target_id
        ):
            raise HTTPException(
                409, "Recovery target does not match the requested item"
            )
        item_id = request.target_id or target_id
        if item_id is None:
            raise HTTPException(
                422, "Provide the transaction ID for this legacy request"
            )

        # 각 복구 함수가 소유권을 다시 확인하고 문의 상태와 함께 커밋한다.
        request.status = "restored"
        match request.target_type:
            case "payment_method":
                restore_payment_method_for_admin(db, request.user_id, item_id)
            case "income_record":
                restore_deleted_income_record_for_admin(db, request.ledger_id, item_id)
            case "income_plan":
                restore_deleted_income_plan_for_admin(db, request.ledger_id, item_id)
            case "transaction":
                restore_deleted_transaction_for_admin(db, request.ledger_id, item_id)
    except Exception:
        db.rollback()
        raise
