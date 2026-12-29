# 금액 및 데이터 검증

from decimal import Decimal
from enum import StrEnum

from pydantic import BaseModel

from .schemas import ReceiptData

# USD의 최소 금액 단위
CENT = Decimal("0.01")


class ValidationIssueCode(StrEnum):
    """표시 문구와 독립적으로 유지하는 영수증 검증 이슈 코드."""

    MERCHANT_UNREADABLE = "MERCHANT_UNREADABLE"
    DATE_UNREADABLE = "DATE_UNREADABLE"
    NO_ITEMS = "NO_ITEMS"
    ITEM_SUB_CENT_PRECISION = "ITEM_SUB_CENT_PRECISION"
    TAX_SUB_CENT_PRECISION = "TAX_SUB_CENT_PRECISION"
    TIP_SUB_CENT_PRECISION = "TIP_SUB_CENT_PRECISION"
    TOTAL_SUB_CENT_PRECISION = "TOTAL_SUB_CENT_PRECISION"
    TOTAL_UNREADABLE = "TOTAL_UNREADABLE"
    TOTAL_MISMATCH = "TOTAL_MISMATCH"


class ValidationIssue(BaseModel):
    code: ValidationIssueCode


class ValidationReport(BaseModel):
    status: str  # 문제 없으면 pass, 검토가 필요하면 review
    calculated_total: Decimal  # 항목 금액 합계 + 세금 + 팁
    receipt_total: Decimal | None  # 영수증에서 추출한 총액
    difference: Decimal | None  # calculated_total - receipt_total
    item_count: int  # 항목 수
    issues: list[ValidationIssue]

# Parsing한 데이터의 금액을 검사한다
def validate_receipt(data: ReceiptData) -> ValidationReport:
    issues: list[ValidationIssue] = []

    # 가게 이름이 없거나 공백만 있는 경우
    if data.merchant is None or not data.merchant.strip():
        issues.append(ValidationIssue(code=ValidationIssueCode.MERCHANT_UNREADABLE))

    # 구매 날짜를 읽지 못한 경우
    if data.date is None:
        issues.append(ValidationIssue(code=ValidationIssueCode.DATE_UNREADABLE))

    # 구매한 item 항목이 하나도 없는 경우
    if not data.items:
        issues.append(ValidationIssue(code=ValidationIssueCode.NO_ITEMS))

    # 원래 금액과 소수 둘째자리 값까지 반올림한 금액 비교
    # 예: 1.234는 문제지만, 값이 같은 1.230과 1.23은 허용한다.
    for item in data.items:
        if item.price != item.price.quantize(CENT):
            issues.append(ValidationIssue(code=ValidationIssueCode.ITEM_SUB_CENT_PRECISION))
    # 세금·팁·총액에도 같은 검사를 적용한다.
    for field, code in (
        ("tax", ValidationIssueCode.TAX_SUB_CENT_PRECISION),
        ("tip", ValidationIssueCode.TIP_SUB_CENT_PRECISION),
        ("total", ValidationIssueCode.TOTAL_SUB_CENT_PRECISION),
    ):
        value = getattr(data, field)
        if value is not None and value != value.quantize(CENT):
            issues.append(ValidationIssue(code=code))

    # 음수인 환불·할인 항목도 그대로 합산한다. 소수 둘째자리까지 계산
    calculated = sum((item.price for item in data.items), Decimal(0)) + data.tax + data.tip
    calculated = calculated.quantize(CENT)

    # 총액을 읽었을 때만 차이를 계산한다. 양수면 계산값이 더 크고, 음수면 더 작다.
    difference = None if data.total is None else (calculated - data.total).quantize(CENT)
    if data.total is None:
        issues.append(ValidationIssue(code=ValidationIssueCode.TOTAL_UNREADABLE))
    elif difference != 0:
        issues.append(ValidationIssue(code=ValidationIssueCode.TOTAL_MISMATCH))
        
    # 금액 일치 여부뿐 아니라 위에서 수집한 모든 문제를 기준으로 상태를 정한다.
    return ValidationReport(status="pass" if not issues else "review", calculated_total=calculated, receipt_total=data.total, difference=difference, item_count=len(data.items), issues=issues)
