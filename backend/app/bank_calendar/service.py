from datetime import UTC, date, datetime, timedelta

from sqlalchemy.engine import Connection

from app.bank_calendar import repository
from app.integrations import bankday


def get_year_holidays(connection: Connection, year: int) -> tuple[set[date] | None, bool]:
    """연간 휴일과 이번 호출의 저장 여부를 반환해 호출 서비스가 커밋을 결정하게 한다."""
    cached = repository.find_bank_year(connection, year)
    now = datetime.now(UTC)
    saved_holidays = None
    if cached is not None:
        saved_holidays = {date.fromisoformat(value) for value in cached["holidays"]}
        fetched_at = cached["fetched_at"]
        # 시간대가 없는 UTC 저장값만 보정하고, 시간대가 있으면 해당 시각을 그대로 비교한다.
        if fetched_at.tzinfo is None:
            fetched_at = fetched_at.replace(tzinfo=UTC)
        if year < now.year or now - fetched_at < timedelta(days=30):
            return saved_holidays, False

    try:
        holidays = bankday.fetch_bank_holidays(year)
    except bankday.BankdayUnavailable:
        return saved_holidays, False

    repository.upsert_bank_year(connection, year, holidays, now)
    return holidays, True
