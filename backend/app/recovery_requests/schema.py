from datetime import date, datetime
from typing import Literal, Self
from uuid import UUID

from pydantic import BaseModel, ConfigDict, model_validator


class RecoveryRequestCreate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra="forbid")

    approx_deleted_on: date | None = None
    details: str | None = None

    @model_validator(mode="after")
    def require_clue(self) -> Self:
        """정확한 날짜를 몰라도 거래 단서만으로 문의할 수 있다."""
        if not self.details and self.approx_deleted_on is None:
            raise ValueError("Provide an approximate deletion date or transaction details")
        return self


class RecoveryRequestRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    status: Literal["pending", "restored", "closed"]
    created_at: datetime
