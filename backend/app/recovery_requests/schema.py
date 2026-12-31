from datetime import date, datetime
from typing import Literal, Self
from uuid import UUID

from pydantic import BaseModel, ConfigDict, model_validator

RecoveryTargetType = Literal["transaction", "payment_method", "income_record", "income_plan"]


class DeletedRecoveryItem(BaseModel):
    id: UUID
    label: str
    deleted_at: datetime
    record_date: date | None
    amount_cents: int | None


class RecoveryRequestCreate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra="forbid")

    target_type: RecoveryTargetType | None = None
    target_id: UUID | None = None
    approx_deleted_on: date | None = None
    details: str | None = None

    @model_validator(mode="after")
    def validate_target(self) -> Self:
        """새 폼에서는 항목과 날짜를 받고 이전 거래 폼은 단서만으로 접수한다."""
        if self.target_type is not None:
            if self.target_id is None or self.approx_deleted_on is None:
                raise ValueError("Provide a recovery item and its approximate deletion date")
        elif self.target_id is not None:
            raise ValueError("Provide a recovery item type")
        elif not self.details and self.approx_deleted_on is None:
            raise ValueError("Provide an approximate deletion date or transaction details")
        return self


class RecoveryRequestRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    status: Literal["pending", "restored", "closed"]
    created_at: datetime
