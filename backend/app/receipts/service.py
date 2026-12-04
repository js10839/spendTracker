"""영수증 이미지 파싱과 검증 결과를 함께 제공한다."""

from datetime import UTC, datetime, timedelta
from uuid import UUID

from fastapi import HTTPException
from openai import APITimeoutError, OpenAI, OpenAIError
from pydantic import BaseModel, ValidationError
from sqlalchemy.orm import Session

from app.core.config import settings
from app.db.models.user import User
from app.receipts import repository
from app.receipts.parser import parse_receipt
from app.receipts.schemas import ReceiptData
from app.receipts.validator import ValidationReport, validate_receipt
from app.users import repository as user_repo
from app.users.schema import ReceiptQuotaRead


# 반환: {receipt, validation}
class ReceiptParseResponse(BaseModel):
    receipt: ReceiptData
    validation: ValidationReport


def parse_uploaded_receipt(image: bytes) -> ReceiptParseResponse:
    # 503: NOT OPEN_API_KEY
    if settings.openai_api_key is None:
        raise HTTPException(status_code=503, detail="OPEN_API_KEY is not configured")

    # Call OpenAI in parser.py
    try:
        with OpenAI(
            api_key=settings.openai_api_key.get_secret_value(),
            timeout=30.0,
            max_retries=0,
        ) as client:
            receipt = parse_receipt(image, client=client)

    # 504: OpenAI 응답 시간 초과
    except APITimeoutError as exc:
        raise HTTPException(status_code=504, detail="Receipt parsing timed out") from exc
    # 502: OpenAI 오류, 파싱 결과 오류
    except (OpenAIError, ValidationError, RuntimeError) as exc:
        raise HTTPException(status_code=502, detail="Could not parse receipt") from exc
    # 422: 잘못되거나 지원하지 않은 이미지
    except ValueError as exc:
        raise HTTPException(status_code=422, detail="Invalid or unsupported receipt image") from exc

    return ReceiptParseResponse(receipt=receipt, validation=validate_receipt(receipt))

def get_receipt_quota(db: Session, user: User, now: datetime | None = None) -> ReceiptQuotaRead:
    """UTC 월의 성공 기록으로 잔여량을 구해 리셋 배치와 이월을 피한다."""
    start = (now or datetime.now(UTC)).replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    end = (start + timedelta(days=32)).replace(day=1)
    used = repository.count_member_scans(db, user.id, start, end)
    return ReceiptQuotaRead(limit=user.receipt_scan_limit, remaining=max(0, user.receipt_scan_limit - used), resets_at=end)


def _require_scan_available(db: Session, user: User | None, now: datetime) -> None:
    """활성 프로필과 남은 횟수가 있는 회원만 결과를 받을 수 있다."""
    if user is None:
        raise HTTPException(status_code=404, detail="User profile not found")
    if user.deletion_requested_at is not None:
        raise HTTPException(status_code=409, detail="Account deletion is in progress")
    if get_receipt_quota(db, user, now).remaining == 0:
        raise HTTPException(status_code=429, detail="Monthly receipt scan limit reached")


def parse_member_receipt(db: Session, user_id: UUID, image: bytes) -> ReceiptParseResponse:
    """외부 파싱이 끝난 뒤 같은 회원의 성공 기록만 직렬로 확정한다."""
    try:
        _require_scan_available(db, user_repo.find_user_by_id(db, user_id=user_id), datetime.now(UTC))
        db.commit()  # AI 응답 대기 중 DB 연결을 점유하지 않는다.
        result = parse_uploaded_receipt(image)
        if not result.receipt.items:
            raise HTTPException(status_code=422, detail="Receipt contains no items")

        user = user_repo.lock_user_by_id(db, user_id=user_id)
        now = datetime.now(UTC)
        _require_scan_available(db, user, now)
        repository.add_member_scan(db, user_id, now)
        db.commit()
        return result
    except Exception:
        db.rollback()
        raise
