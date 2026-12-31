from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, status
from sqlalchemy.orm import Session

from app.auth.dependencies import get_active_user_id
from app.db.models.ledger import Ledger
from app.db.session import get_db
from app.ledgers.dependencies import get_user_ledger
from app.recovery_requests.schema import (
    DeletedRecoveryItem,
    RecoveryRequestCreate,
    RecoveryRequestRead,
    RecoveryTargetType,
)
from app.recovery_requests.service import list_deleted_items, submit_request

router = APIRouter(prefix="/ledgers/{ledger_id}/recovery-requests", tags=["recovery requests"])


@router.get("/deleted-items")
def get_deleted_recovery_items(target_type: RecoveryTargetType, ledger: Annotated[Ledger, Depends(get_user_ledger)], user_id: Annotated[UUID, Depends(get_active_user_id)], db: Annotated[Session, Depends(get_db)]) -> list[DeletedRecoveryItem]:
    """복구 요청에서 선택할 삭제 항목과 삭제 시각을 조회한다."""
    return list_deleted_items(db, ledger.id, user_id, target_type)


@router.post("", status_code=status.HTTP_201_CREATED)
def create_recovery_request(data: RecoveryRequestCreate, ledger: Annotated[Ledger, Depends(get_user_ledger)], user_id: Annotated[UUID, Depends(get_active_user_id)], db: Annotated[Session, Depends(get_db)]) -> RecoveryRequestRead:
    """현재 회원이 접근하는 삭제 항목의 복구 문의를 접수한다."""
    return submit_request(db, ledger.id, user_id, data)
