# Receive and process actual API requests
# - Excute API requests
# - Swagger
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, File, HTTPException, Request, UploadFile
from fastapi.security import HTTPAuthorizationCredentials
from sqlalchemy.orm import Session

from app.auth.dependencies import bearer_scheme, get_current_user_id
from app.db.session import get_db
from app.receipts.parser import MAX_FILE_BYTES
from app.receipts.service import (
    ReceiptParseResponse,
    parse_member_receipt,
    parse_uploaded_receipt,
)

# 이 라우터의 모든 주소 앞에 /receipts 추가, swagger에서 receipts 그룹으로 표시
router = APIRouter(prefix="/receipts", tags=["receipts"])

def get_receipt_user_id(request: Request, credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(bearer_scheme)]) -> UUID | None:
    """인증 헤더가 없는 게스트만 기존 체험 경로로 처리한다."""
    if "authorization" not in request.headers:
        return None
    return get_current_user_id(credentials)


# receipts/parse
# response_model은 반환 데이터를 ReceiptParseResponse구조로 검증
@router.post("/parse", response_model=ReceiptParseResponse, openapi_extra={"security": [{}]})
def parse_receipt_image(
    file: Annotated[
        UploadFile, 
        File(description="JPEG, PNG, WEBP or MPO; up to 10 MiB")
    ],
    user_id: Annotated[UUID | None, Depends(get_receipt_user_id)],
    db: Annotated[Session, Depends(get_db)],
) -> ReceiptParseResponse:
    """영수증 이미지를 파싱하고 금액 검증 결과를 반환한다. 회원의 성공 사용량만 기록한다."""

    # 파일을 bytes로 로드
    image = file.file.read(MAX_FILE_BYTES + 1)

    # 413: 파일 크기 초과 에러
    if len(image) > MAX_FILE_BYTES:
        raise HTTPException(status_code=413, detail="Image exceeds 10 MiB")
    # 422: 파일 없음 에러
    if not image:
        raise HTTPException(status_code=422, detail="Receipt image is empty")

    # 이미지 데이터를 service.py로 전달
    # 반환: {receipt, validation}
    if user_id is not None:
        return parse_member_receipt(db, user_id, image)
    return parse_uploaded_receipt(image)
