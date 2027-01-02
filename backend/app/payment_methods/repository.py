from datetime import datetime
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.db.models.payment_method import PaymentMethod


def add_payment_method(db: Session, user_id: UUID, name: str, method_type: str, closing_day: int|None, color: str) -> PaymentMethod:
    """결제수단을 추가하고 생성된 ID를 사용할 수 있게 flush한다."""
    payment_method = PaymentMethod(user_id=user_id, type=method_type, closing_day=closing_day, name=name, color=color)
    db.add(payment_method)
    db.flush()
    return payment_method

def lock_user_payment_method(db: Session, payment_method_id: UUID, user_id: UUID) -> PaymentMethod | None:
    """삭제와 결제수단을 연결하는 쓰기가 동시에 진행되지 않도록 잠근다."""
    statement = (
        select(PaymentMethod)
        .where(PaymentMethod.id == payment_method_id, PaymentMethod.user_id == user_id)
        .with_for_update(key_share=True)
    )
    return db.execute(statement=statement).scalar_one_or_none()

def find_cash_payment_method(db: Session, user_id: UUID) -> PaymentMethod | None:
    """사용자 지갑에 이미 현금 결제수단이 있는지 확인한다."""
    statement = select(PaymentMethod).where(
        PaymentMethod.user_id == user_id,
        PaymentMethod.archived_at.is_(None),
        PaymentMethod.type == "cash-like",
        func.lower(PaymentMethod.name) == "cash",
    ).limit(1)
    return db.execute(statement).scalar_one_or_none()

def list_payment_methods(db: Session, user_id: UUID) -> list[PaymentMethod]:
    """현재 사용자에게 속한 활성 결제수단을 조회한다."""
    statement = (
        select(PaymentMethod)
        .where(PaymentMethod.user_id == user_id, PaymentMethod.archived_at.is_(None))
        .order_by(PaymentMethod.created_at, PaymentMethod.id)
    )
    return list(db.execute(statement).scalars().all())

def lock_credit_card_slots(db: Session, user_id: UUID) -> None:
    """같은 사용자의 신용카드 추가·복구를 트랜잭션 단위로 직렬화한다."""
    lock_key = f"wallet-credit:{user_id}"
    statement = select(func.pg_advisory_xact_lock(func.hashtextextended(lock_key, 0)))
    db.execute(statement)


def count_active_credit_cards(db: Session, user_id: UUID) -> int:
    """사용자의 활성 신용카드만 한도에 포함한다."""
    statement = (
        select(func.count())
        .select_from(PaymentMethod)
        .where(
            PaymentMethod.user_id == user_id,
            PaymentMethod.type == "credit",
            PaymentMethod.archived_at.is_(None),
        )
    )
    return db.execute(statement).scalar_one()


def update_payment_method_details(db: Session, payment_method: PaymentMethod, *, name: str | None = None, closing_day: int | None = None, update_closing_day: bool = False, color: str | None = None) -> PaymentMethod:
    """요청에 포함된 결제수단 필드만 반영한다."""
    if name is not None:
        payment_method.name = name
    if update_closing_day:
        payment_method.closing_day = closing_day
    if color is not None:
        payment_method.color = color

    db.flush()
    return payment_method


def set_payment_method_archived_at(db: Session, payment_method: PaymentMethod, archived_at: datetime | None) -> None:
    """카드 행과 과거 거래의 연결을 보존하고 보관 상태를 갱신한다."""
    payment_method.archived_at = archived_at
    db.flush()
