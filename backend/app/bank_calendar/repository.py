from datetime import date, datetime

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.engine import Connection, RowMapping

from app.db.models.bank_calendar_year import BankCalendarYear


def find_bank_year(connection: Connection, year: int) -> RowMapping | None:
    """연도별 휴일 목록과 마지막 갱신 시각을 같은 행에서 읽는다."""
    table = BankCalendarYear.__table__
    statement = select(table.c.holidays, table.c.fetched_at).where(table.c.year == year)
    return connection.execute(statement).mappings().one_or_none()


def upsert_bank_year(connection: Connection, year: int, holidays: set[date], fetched_at: datetime) -> None:
    """같은 연도는 한 행에 유지하고 새 목록과 갱신 시각을 함께 저장한다."""
    table = BankCalendarYear.__table__
    statement = insert(table).values(
        year=year, holidays=sorted(day.isoformat() for day in holidays), fetched_at=fetched_at
    )
    connection.execute(
        statement.on_conflict_do_update(
            index_elements=[table.c.year],
            set_={"holidays": statement.excluded.holidays, "fetched_at": statement.excluded.fetched_at},
        )
    )
