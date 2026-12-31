from datetime import datetime
from uuid import UUID

from sqlalchemy import Select, func, null, select
from sqlalchemy.orm import Session

from app.db.models.income_record import IncomeRecord
from app.db.models.income_source import IncomeSource
from app.db.models.payment_method import PaymentMethod
from app.db.models.recovery_request import RecoveryRequest
from app.db.models.transaction import Transaction
from app.recovery_requests.schema import RecoveryRequestCreate, RecoveryTargetType


def add_request(db: Session, ledger_id: UUID, user_id: UUID, data: RecoveryRequestCreate) -> RecoveryRequest:
    """서버에서 확인한 가계부와 신청자에게 문의를 연결한다."""
    request = RecoveryRequest(
        ledger_id=ledger_id, user_id=user_id, target_type=data.target_type or "transaction",
        target_id=data.target_id, approx_deleted_on=data.approx_deleted_on, details=data.details or None,
    )
    db.add(request)
    db.flush()
    return request


def lock_pending(db: Session, request_id: UUID) -> RecoveryRequest | None:
    """두 운영자가 같은 문의를 중복 처리하지 않도록 대기 건을 잠근다."""
    return db.scalar(select(RecoveryRequest).where(RecoveryRequest.id == request_id, RecoveryRequest.status == "pending").with_for_update())


def deleted_items_statement(target_type: RecoveryTargetType, ledger_id: UUID, user_id: UUID, transaction_cutoff: datetime) -> Select:
    """본인 카드 또는 접근 가능한 가계부의 삭제 항목을 같은 조회 형태로 반환한다."""
    match target_type:
        case "payment_method":
            return select(
                PaymentMethod.id, PaymentMethod.name.label("label"),
                PaymentMethod.archived_at.label("deleted_at"),
                null().label("record_date"), null().label("amount_cents"),
            ).where(PaymentMethod.user_id == user_id, PaymentMethod.archived_at.is_not(None))
        case "income_record":
            return select(
                IncomeRecord.id, func.coalesce(IncomeRecord.from_name, IncomeRecord.income_type).label("label"),
                IncomeRecord.deleted_at, IncomeRecord.received_at.label("record_date"), IncomeRecord.amount_cents,
            ).where(IncomeRecord.ledger_id == ledger_id, IncomeRecord.deleted_at.is_not(None))
        case "income_plan":
            return select(
                IncomeSource.id, func.coalesce(IncomeSource.from_name, IncomeSource.income_type).label("label"),
                IncomeSource.deleted_at, IncomeSource.next_expected_date.label("record_date"),
                IncomeSource.expected_amount_cents.label("amount_cents"),
            ).where(IncomeSource.ledger_id == ledger_id, IncomeSource.deleted_at.is_not(None))
        case "transaction":
            return select(
                Transaction.id, func.coalesce(Transaction.merchant, "Expense").label("label"),
                Transaction.deleted_at, Transaction.transacted_at.label("record_date"),
                Transaction.total_cents.label("amount_cents"),
            ).where(Transaction.ledger_id == ledger_id, Transaction.deleted_at > transaction_cutoff)
