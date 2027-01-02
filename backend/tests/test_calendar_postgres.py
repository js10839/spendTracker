"""실제 PostgreSQL에서 실행별 스키마와 테스트별 트랜잭션으로 달력을 검증한다."""

import os
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from datetime import UTC, date, datetime, timedelta
from threading import Barrier
from unittest.mock import Mock
from uuid import UUID, uuid4

import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, insert, text
from sqlalchemy.orm import Session
from sqlalchemy.schema import CreateSchema, DropSchema

from app.auth.dependencies import get_current_user_id
from app.bank_calendar.service import get_year_holidays
from app.calendar import repository
from app.calendar.service import _read_calendar as read_calendar
from app.core.config import settings
from app.db.base import Base
from app.db.models import (
    BankCalendarYear,
    Category,
    IncomeRecord,
    IncomeSource,
    Ledger,
    LedgerMember,
    PaymentMethod,
    Transaction,
    TransactionItem,
    User,
)
from app.db.models.user import auth_users
from app.db.session import get_db
from app.income import service as income_service
from app.integrations import bankday
from app.main import app
from app.transactions import service as transaction_service


@pytest.fixture(scope="module")
def calendar_db_url():
    url = os.environ.get("CALENDAR_TEST_DB_URL")
    if not url and os.environ.get("CALENDAR_TEST_USE_CONFIGURED_DB") == "1":
        url = settings.db_url
    if not url:
        pytest.skip(
            "Set CALENDAR_TEST_DB_URL to run PostgreSQL calendar integration tests"
        )
    return url


@contextmanager
def isolated_calendar_engine(url):
    engine = create_engine(url, connect_args={"connect_timeout": 10})
    schema = f"calendar_test_{uuid4().hex}"
    auth_schema = f"{schema}_auth"
    with engine.begin() as conn:
        conn.execute(CreateSchema(schema))
        conn.execute(CreateSchema(auth_schema))
    isolated = engine.execution_options(
        schema_translate_map={None: schema, "auth": auth_schema}
    )
    try:
        Base.metadata.create_all(isolated)
        yield isolated
    finally:
        # 이번 실행에서 만든 두 스키마만 정리한다.
        with engine.begin() as conn:
            conn.execute(DropSchema(schema, cascade=True))
            conn.execute(DropSchema(auth_schema, cascade=True))
        engine.dispose()


@pytest.fixture(scope="module")
def calendar_engine(calendar_db_url):
    with isolated_calendar_engine(calendar_db_url) as engine:
        yield engine


@pytest.fixture
def db(calendar_engine, monkeypatch):
    # Bankday is deterministic here; API cache failure is tested separately.
    monkeypatch.setattr(bankday, "fetch_bank_holidays", lambda year: set())
    with calendar_engine.connect() as conn:
        transaction = conn.begin()
        # Raw SQL does not honor SQLAlchemy's schema_translate_map. Keep its
        # unqualified table names inside the same isolated test schema as ORM setup.
        schema = calendar_engine.get_execution_options()["schema_translate_map"][None]
        conn.execute(
            text("SELECT set_config('search_path', :schema, true)"), {"schema": schema}
        )
        assert conn.scalar(text("SELECT current_schema()")) == schema
        try:
            yield conn
        finally:
            transaction.rollback()


@pytest.fixture
def data(db):
    return seed_calendar_data(db)


def seed_calendar_data(db):
    # 각 테스트에서 독립적인 사용자·가계부·결제수단을 생성한다.
    user, other, ledger, other_ledger, card, second, cash, foreign, category = (
        uuid4() for _ in range(9)
    )
    db.execute(insert(auth_users), [{"id": user}, {"id": other}])
    db.execute(insert(User.__table__), [{"id": user}, {"id": other}])
    db.execute(
        insert(Ledger.__table__),
        [
            {"id": ledger, "owner_user_id": user, "name": "Mine"},
            {"id": other_ledger, "owner_user_id": other, "name": "Other"},
        ],
    )
    db.execute(
        insert(LedgerMember.__table__),
        {"ledger_id": ledger, "user_id": user, "role": "owner"},
    )
    db.execute(
        insert(PaymentMethod.__table__),
        [
            {
                "id": card,
                "user_id": user,
                "name": "Chase",
                "type": "credit",
                "closing_day": 12,
                "color": "#3366FF",
            },
            {
                "id": second,
                "user_id": user,
                "name": "Other card",
                "type": "credit",
                "closing_day": 31,
                "color": "#FF3300",
            },
            {
                "id": cash,
                "user_id": user,
                "name": "Cash",
                "type": "cash-like",
                "closing_day": None,
                "color": "#999999",
            },
            {
                "id": foreign,
                "user_id": other,
                "name": "Foreign",
                "type": "credit",
                "closing_day": 8,
                "color": "#000000",
            },
        ],
    )
    db.execute(insert(Category.__table__), {"id": category, "name": "Food"})
    return {
        "user": user,
        "other": other,
        "ledger": ledger,
        "other_ledger": other_ledger,
        "card": card,
        "second": second,
        "cash": cash,
        "foreign": foreign,
        "category": category,
    }


def seed_insert(db, table, values):
    """시나리오의 행을 추가하고 다른 테스트 데이터에서 참조할 ID를 반환한다."""
    identifier = uuid4()
    db.execute(insert(table), {"id": identifier, **values})
    return identifier


def transaction(
    db, data, day, amount=100, method=None, ledger=None, deleted=False, item_count=0
):
    identifier = seed_insert(
        db,
        Transaction.__table__,
        {
            "ledger_id": ledger or data["ledger"],
            "payment_method_id": method or data["card"],
            "transacted_at": date.fromisoformat(day),
            "merchant": "Shop",
            "memo": "Receipt note",
            "total_cents": amount,
            "tax_cents": 10,
            "tip_cents": 20,
            "deleted_at": datetime.now(UTC) if deleted else None,
        },
    )
    for index in range(item_count):
        seed_insert(
            db,
            TransactionItem.__table__,
            {
                "transaction_id": identifier,
                "name": f"Item {index}",
                "category_id": data["category"],
                "amount_cents": 40,
            },
        )
    return identifier


def plan(
    db,
    data,
    expected,
    frequency="once",
    reference=None,
    income_type="paycheck",
    **extra,
):
    identifier = seed_insert(
        db,
        IncomeSource.__table__,
        {
            "ledger_id": data["ledger"],
            "income_type": income_type,
            "from_name": "Employer",
            "expected_amount_cents": 1000,
            "frequency": frequency,
            "reference_date": date.fromisoformat(reference or expected),
            "next_expected_date": date.fromisoformat(expected),
            **extra,
        },
    )
    return identifier


@pytest.mark.parametrize("closing", [None, 1, 12, 28, 29, 30, 31])
def test_periods_partition_dates_and_navigation(db, closing):
    # Batch leap February, ordinary February and New Year, including
    # anchor-on-close, using the same raw period SQL as the endpoint.
    from calendar import monthrange

    anchors = [
        date(year, month, day)
        for year, month in [(2024, 2), (2025, 2), (2026, 12)]
        for day in range(1, monthrange(year, month)[1] + 1)
    ]
    values = ", ".join(f"(CAST(:anchor_{i} AS date), {i})" for i in range(len(anchors)))
    period_sql = repository.PERIOD_SQL.replace(":anchor_date", "a.anchor_date")
    rows = (
        db.execute(
            text(
                f"WITH anchors(anchor_date, ordinal) AS (VALUES {values}) "
                f"SELECT bounds.* FROM anchors a CROSS JOIN LATERAL ({period_sql}) bounds "
                "ORDER BY a.ordinal"
            ),
            {
                "closing_day": closing,
                **{f"anchor_{i}": day for i, day in enumerate(anchors)},
            },
        )
        .mappings()
        .all()
    )
    for anchor, row in zip(anchors, rows, strict=True):
        start, end = row["start_date"], row["end_date"]
        assert start <= anchor <= end
        assert (row["next_anchor_date"] - end).days == 1
        assert (start - row["previous_anchor_date"]).days == 1
        if closing is None:
            assert start.day == 1
            assert end.day == monthrange(end.year, end.month)[1]
        else:
            assert end.day == min(closing, monthrange(end.year, end.month)[1])


def test_full_day_items_dots_totals_and_empty_days(db, data):
    transaction(db, data, "2026-11-06", amount=130, item_count=2)
    transaction(db, data, "2026-11-06", amount=-30)
    transaction(db, data, "2026-11-06", amount=200, method=data["cash"])
    transaction(db, data, "2026-11-06", amount=999, deleted=True)
    transaction(db, data, "2026-10-31", amount=999)
    transaction(db, data, "2026-12-01", amount=999)
    transaction(db, data, "2026-11-06", amount=999, ledger=data["other_ledger"])
    result = read_calendar(db, data["ledger"], data["user"], date(2026, 11, 6))
    assert len(result.days) == 30
    assert {card.id for card in result.cards} == {data["card"], data["second"]}
    day = result.days[5]
    assert len(day.transactions) == 3
    assert (
        day.spending_cents == 300
    )  # Not multiplied by items, nor tax/tip added twice.
    assert sum(len(tx.items) for tx in day.transactions) == 2
    assert (
        next(tx for tx in day.transactions if tx.items).items[0].category_id
        == data["category"]
    )
    assert sorted(dot.transaction_count for dot in day.dots) == [1, 2]
    assert (
        next(dot for dot in day.dots if dot.payment_method_id == data["card"]).color
        == "#3366FF"
    )
    assert result.days[0].transactions == []
    assert result.days[0].spending_cents == 0


def test_card_filter_hides_other_closings_and_general_income(db, data):
    transaction(db, data, "2026-10-13")
    transaction(db, data, "2026-11-12")
    transaction(db, data, "2026-11-13")
    transaction(db, data, "2026-11-06", method=data["second"])
    seed_insert(
        db,
        IncomeRecord.__table__,
        {
            "ledger_id": data["ledger"],
            "income_type": "other",
            "amount_cents": 500,
            "received_at": date(2026, 10, 31),
            "payment_method_id": data["second"],
        },
    )
    result = read_calendar(
        db, data["ledger"], data["user"], date(2026, 11, 6), data["card"]
    )
    assert (result.start_date, result.end_date) == (
        date(2026, 10, 13),
        date(2026, 11, 12),
    )
    assert sum(len(day.transactions) for day in result.days) == 2
    day = next(day for day in result.days if day.date == date(2026, 10, 31))
    assert day.income == []
    assert day.received_income_cents == 0
    assert day.closing_cards == []
    assert [card.id for card in result.days[-1].closing_cards] == [data["card"]]
    following = read_calendar(
        db, data["ledger"], data["user"], result.next_anchor_date, data["card"]
    )
    assert following.start_date == date(2026, 11, 13)
    assert sum(len(day.transactions) for day in following.days) == 1


@pytest.mark.parametrize("selected", [None, "card", "second"])
def test_closing_indicators_follow_card_selection(db, data, selected):
    # February clamps the second card's 31st to the actual month-end. Filtering
    # must not remove the card from the dropdown or hide the selected closing.
    result = read_calendar(
        db,
        data["ledger"],
        data["user"],
        date(2026, 2, 6),
        data[selected] if selected else None,
    )
    closings = [
        (day.date, card.id) for day in result.days for card in day.closing_cards
    ]
    if selected == "card":
        assert closings == [(date(2026, 2, 12), data["card"])]
    elif selected == "second":
        assert closings == [(date(2026, 2, 28), data["second"])]
    else:
        assert closings == [
            (date(2026, 2, 12), data["card"]),
            (date(2026, 2, 28), data["second"]),
        ]
    assert {card.id for card in result.cards} == {data["card"], data["second"]}


@pytest.mark.parametrize("selected", [None, "card"])
def test_income_filter_matches_type_card_and_status(db, data, monkeypatch, selected):
    from unittest.mock import Mock

    entries = [
        ("paycheck", None, 100),
        ("cashback", data["card"], 200),
        ("cashback", data["second"], 300),
        ("other", None, 400),
        # A payment-method link alone must not turn Other into Cashback.
        ("other", data["card"], 500),
    ]
    for income_type, method, amount in entries:
        plan(
            db,
            data,
            "2026-11-06",
            income_type=income_type,
            payment_method_id=method,
            expected_amount_cents=amount,
        )
        seed_insert(
            db,
            IncomeRecord.__table__,
            {
                "ledger_id": data["ledger"],
                "income_type": income_type,
                "payment_method_id": method,
                "amount_cents": amount,
                "received_at": date(2026, 11, 6),
            },
        )
    # Matching cashback must still obey date, ledger and deletion restrictions.
    for extra in [
        {"ledger_id": data["other_ledger"]},
        {"received_at": date(2027, 1, 1)},
        {"deleted_at": datetime.now(UTC)},
    ]:
        seed_insert(
            db,
            IncomeRecord.__table__,
            {
                "ledger_id": data["ledger"],
                "income_type": "cashback",
                "payment_method_id": data["card"],
                "amount_cents": 999,
                "received_at": date(2026, 11, 6),
                **extra,
            },
        )
    holiday_fetch = Mock(return_value=set())
    monkeypatch.setattr(bankday, "fetch_bank_holidays", holiday_fetch)
    result = read_calendar(
        db,
        data["ledger"],
        data["user"],
        date(2026, 11, 6),
        data[selected] if selected else None,
    )
    day = next(day for day in result.days if day.date == date(2026, 11, 6))
    if selected:
        assert len(day.income) == 2
        assert {entry.status for entry in day.income} == {"planned", "received"}
        assert all(
            entry.income_type == "cashback" and entry.payment_method_id == data["card"]
            for entry in day.income
        )
        assert day.received_income_cents == 200
        holiday_fetch.assert_not_called()
    else:
        assert len(day.income) == 10
        assert {entry.income_type for entry in day.income} == {
            "paycheck",
            "cashback",
            "other",
        }
        assert day.received_income_cents == 1500


@pytest.mark.parametrize("selected", [None, "card", "cash"])
def test_calendar_unqualified_tables_with_recursive_ctes(db, data, selected):
    """스키마 없는 테이블 이름을 쓰는 실제 요청에서도 달력을 조회한다."""
    transaction(db, data, "2026-11-06", amount=200, method=data["cash"])
    transaction(db, data, "2026-11-06", amount=300, method=data["card"])
    schema_map = db.get_execution_options()["schema_translate_map"]
    db.execute(
        text("SELECT set_config('search_path', :schema, true)"),
        {"schema": schema_map[None]},
    )
    db.execution_options(schema_translate_map=None)

    with Session(bind=db, join_transaction_mode="create_savepoint") as session:
        app.dependency_overrides[get_db] = lambda: session
        app.dependency_overrides[get_current_user_id] = lambda: data["user"]
        try:
            with TestClient(app) as client:
                params = {"anchor_date": "2026-11-06"}
                if selected:
                    params["payment_method_id"] = str(data[selected])
                response = client.get(
                    f"/ledgers/{data['ledger']}/calendar", params=params
                )
                assert response.status_code == 200
                body = response.json()
                assert body["mode"] == (selected or "all")
                day = next(day for day in body["days"] if day["date"] == "2026-11-06")
                assert (
                    day["spending_cents"]
                    == {None: 500, "card": 300, "cash": 200}[selected]
                )
                assert len(day["transactions"]) == (2 if selected is None else 1)
        finally:
            app.dependency_overrides.clear()


def test_cash_calendar_filters_transactions_and_hides_income(db, data):
    """Cash는 월별 거래만 보여주고 모든 수입과 마감일을 숨긴다."""
    transaction(db, data, "2026-11-06", amount=200, method=data["cash"])
    transaction(db, data, "2026-11-06", amount=300, method=data["card"])
    transaction(db, data, "2026-10-31", method=data["cash"])
    transaction(db, data, "2026-11-06", method=data["cash"], deleted=True)
    transaction(
        db, data, "2026-11-06", method=data["cash"], ledger=data["other_ledger"]
    )
    for income_type, method in [("paycheck", None), ("cashback", data["cash"])]:
        plan(db, data, "2026-11-06", income_type=income_type, payment_method_id=method)
        seed_insert(
            db,
            IncomeRecord.__table__,
            {
                "ledger_id": data["ledger"],
                "income_type": income_type,
                "payment_method_id": method,
                "amount_cents": 100,
                "received_at": date(2026, 11, 6),
            },
        )

    result = read_calendar(
        db, data["ledger"], data["user"], date(2026, 11, 6), data["cash"]
    )
    assert result.mode == "cash"
    assert result.payment_method_id == data["cash"]
    assert (result.start_date, result.end_date) == (
        date(2026, 11, 1),
        date(2026, 11, 30),
    )
    assert len(result.days) == 30
    day = result.days[5]
    assert [item.payment_method_id for item in day.transactions] == [data["cash"]]
    assert day.spending_cents == 200
    assert all(
        not day.income and day.received_income_cents == 0 and not day.closing_cards
        for day in result.days
    )


@pytest.mark.parametrize("kind", ["foreign", "missing"])
def test_invalid_selected_payment_method_is_404(db, data, kind):
    from fastapi import HTTPException

    with pytest.raises(HTTPException) as error:
        read_calendar(
            db, data["ledger"], data["user"], date(2026, 11, 6), data.get(kind, uuid4())
        )
    assert error.value.status_code == 404


def test_missing_wallet_metadata_does_not_drop_transaction(db, data):
    transaction(db, data, "2026-11-06", method=data["foreign"])
    day = read_calendar(db, data["ledger"], data["user"], date(2026, 11, 6)).days[5]
    assert len(day.transactions) == 1
    assert day.dots[0].label == "Unknown payment method"
    assert day.dots[0].color is None


def test_cache_age_uses_elapsed_time_in_non_utc_database(db, monkeypatch):
    """뉴욕 시간대로 반환된 갱신 시각도 실제 30일 경과 여부로 판단한다."""
    now = datetime.now(UTC)
    holiday = date(now.year, 1, 1)
    db.execute(text("SET LOCAL TIME ZONE 'America/New_York'"))
    db.execute(insert(BankCalendarYear.__table__).values(
        year=now.year, holidays=[holiday.isoformat()], fetched_at=now - timedelta(days=30) + timedelta(hours=1),
    ))

    def unexpected_fetch(year):
        """아직 한 시간 남은 캐시를 다시 요청하면 실패시킨다."""
        pytest.fail(f"Unexpected Bankday request for {year}")

    monkeypatch.setattr(bankday, "fetch_bank_holidays", unexpected_fetch)
    assert get_year_holidays(db, now.year) == ({holiday}, False)


def test_income_and_calendar_share_holiday_cache(db, data, monkeypatch):
    """수입에서 저장한 휴일을 통합 달력이 재호출 없이 급여일 조정에 사용한다."""
    calls = []
    holiday = date(2026, 11, 2)

    def fetch(year):
        """이웃 연도 요청을 허용하면서 같은 연도 중복 호출을 기록한다."""
        calls.append(year)
        return {holiday} if year == holiday.year else set()

    monkeypatch.setattr(bankday, "fetch_bank_holidays", fetch)
    plan(db, data, holiday.isoformat())
    with Session(bind=db, join_transaction_mode="create_savepoint") as session:
        entries = income_service.list_income_calendar(session, data["ledger"], date(2026, 10, 1), holiday)
    assert any(entry.display_date == date(2026, 10, 30) for entry in entries)
    assert calls.count(holiday.year) == 1

    result = read_calendar(db, data["ledger"], data["user"], date(2026, 10, 1))
    assert result.days[29].income
    assert calls.count(holiday.year) == 1


def test_recurring_income_holiday_boundary_and_deleted_records(db, data, monkeypatch):
    monkeypatch.setattr(
        bankday,
        "fetch_bank_holidays",
        lambda year: {date(2026, 11, 2)} if year == 2026 else set(),
    )
    # Sunday Nov 1 and holiday Monday Nov 2 both shift into October.
    plan(db, data, "2026-11-01")
    plan(db, data, "2026-11-02")
    plan(db, data, "2020-01-31", "monthly")
    plan(db, data, "2020-01-03", "biweekly")
    plan(db, data, "2026-10-15", is_active=False)
    plan(db, data, "2026-10-15", deleted_at=datetime.now(UTC))
    for deleted in [None, datetime.now(UTC)]:
        seed_insert(
            db,
            IncomeRecord.__table__,
            {
                "ledger_id": data["ledger"],
                "income_type": "other",
                "amount_cents": 500,
                "received_at": date(2026, 10, 30),
                "deleted_at": deleted,
            },
        )
    result = read_calendar(db, data["ledger"], data["user"], date(2026, 10, 6))
    day = result.days[29]
    assert day.received_income_cents == 500
    assert {entry.expected_date for entry in day.income} >= {
        date(2026, 11, 1),
        date(2026, 11, 2),
        date(2026, 10, 31),
    }
    entries = [
        entry
        for day in result.days
        for entry in day.income
        if entry.status == "planned"
    ]
    assert all(entry.display_date.month == 10 for entry in entries)
    assert (
        len([entry for entry in entries if entry.expected_date == date(2026, 10, 15)])
        == 0
    )


def test_monthly_reference_day_survives_february_and_year_shift(db, data, monkeypatch):
    plan(db, data, "2024-02-29", "monthly", reference="2024-01-31")
    result = read_calendar(db, data["ledger"], data["user"], date(2024, 3, 1))
    assert any(
        entry.expected_date == date(2024, 3, 31)
        for day in result.days
        for entry in day.income
    )
    monkeypatch.setattr(
        bankday,
        "fetch_bank_holidays",
        lambda year: {date(2027, 1, 1)} if year == 2027 else set(),
    )
    plan(db, data, "2027-01-01")
    result = read_calendar(db, data["ledger"], data["user"], date(2026, 12, 1))
    assert any(
        entry.expected_date == date(2027, 1, 1) for entry in result.days[-1].income
    )


def test_api_uses_real_authorization_and_raw_sql_response(db, data):
    # 서비스가 커밋해도 테스트 종료 시 외부 트랜잭션에서 모두 롤백한다.
    with Session(bind=db, join_transaction_mode="create_savepoint") as session:
        app.dependency_overrides[get_db] = lambda: session
        app.dependency_overrides[get_current_user_id] = lambda: data["user"]
        try:
            with TestClient(app) as client:
                path = f"/ledgers/{data['ledger']}/calendar"
                response = client.get(path, params={"anchor_date": "2026-11-06"})
                assert response.status_code == 200
                assert len(response.json()["days"]) == 30
                cash_response = client.get(
                    path,
                    params={
                        "anchor_date": "2026-11-06",
                        "payment_method_id": str(data["cash"]),
                    },
                )
                assert cash_response.status_code == 200
                assert cash_response.json()["mode"] == "cash"
                assert cash_response.json()["payment_method_id"] == str(data["cash"])
                assert client.get(path).status_code == 422
                assert (
                    client.get(path, params={"anchor_date": "bad"}).status_code == 422
                )
                assert (
                    client.get(
                        f"/ledgers/{data['other_ledger']}/calendar",
                        params={"anchor_date": "2026-11-06"},
                    ).status_code
                    == 404
                )
        finally:
            app.dependency_overrides.clear()


@pytest.fixture
def wallet_client(db, data, monkeypatch):
    """순차 HTTP 요청마다 별도 세션을 열고 테스트의 외부 트랜잭션은 유지한다."""

    def request_db():
        """서비스가 커밋한 변경을 다음 요청에서 다시 읽을 수 있게 한다."""
        with Session(bind=db, join_transaction_mode="create_savepoint") as session:
            yield session

    monkeypatch.setitem(app.dependency_overrides, get_db, request_db)
    monkeypatch.setitem(
        app.dependency_overrides, get_current_user_id, lambda: data["user"]
    )
    with TestClient(app) as client:
        yield client


def test_direct_paycheck_uses_scheduled_date_for_recurrence(data, wallet_client, monkeypatch):
    """목요일에 받은 금요일 급여는 목요일에 표시하고 금요일 주기로 반복한다."""
    monkeypatch.setattr(bankday, "fetch_bank_holidays", lambda year: {date(2027, 1, 1)} if year == 2027 else set())
    ledger_path = f"/ledgers/{data['ledger']}"
    records = f"{ledger_path}/income-records"

    response = wallet_client.post(records, json={
        "income_type": "paycheck",
        "amount_cents": 120000,
        "received_at": "2026-12-24",
        "expected_date": "2026-12-25",
        "frequency": "weekly",
        "from_name": "Employer",
    })
    assert response.status_code == 201
    record = response.json()
    assert record["received_at"] == "2026-12-24"

    response = wallet_client.get(f"{ledger_path}/income-plans")
    assert response.status_code == 200
    [plan] = response.json()
    assert plan["id"] == record["income_source_id"]
    assert plan["reference_date"] == "2026-12-25"
    assert plan["next_expected_date"] == "2027-01-01"
    assert plan["adjusted_expected_date"] == "2026-12-31"

    response = wallet_client.get(f"{ledger_path}/income-calendar", params={"start_date": "2026-12-24", "end_date": "2026-12-25"})
    assert response.status_code == 200
    [entry] = response.json()
    assert entry["status"] == "received"
    assert entry["display_date"] == "2026-12-24"

    # 직접 입력한 기록은 기존 예정 회차를 확정한 이력이 아니다.
    undo = wallet_client.post(f"{records}/{record['id']}/undo-confirmation")
    assert undo.status_code == 404


def test_weekly_paycheck_plan_keeps_unadjusted_weekly_dates(data, wallet_client, monkeypatch):
    """주간 급여의 월말 표시일, 확정 후 다음 회차, Undo를 API로 확인한다."""
    holidays = {2026: {date(2026, 12, 25)}, 2027: {date(2027, 1, 1)}}
    monkeypatch.setattr(bankday, "fetch_bank_holidays", lambda year: holidays.get(year, set()))
    ledger_path = f"/ledgers/{data['ledger']}"
    plans = f"{ledger_path}/income-plans"
    payload = {"expected_amount_cents": 120000, "expected_date": "2026-12-20", "frequency": "weekly", "from_name": "Employer"}

    created = wallet_client.post(plans, json={"income_type": "paycheck", **payload})
    assert created.status_code == 201
    assert created.json()["frequency"] == "weekly"
    assert created.json()["adjusted_expected_date"] == "2026-12-18"
    plan_path = f"{plans}/{created.json()['id']}"

    updated = wallet_client.put(plan_path, json={**payload, "expected_date": "2026-12-27"})
    assert updated.status_code == 200
    assert updated.json()["reference_date"] == "2026-12-27"

    # 일요일인 기준일을 유지하면 연초 휴일로 앞당겨진 회차도 12월에 보인다.
    expected = [("2026-12-27", "2026-12-24"), ("2027-01-03", "2026-12-31")]
    income = wallet_client.get(f"{ledger_path}/income-calendar", params={"start_date": "2026-12-24", "end_date": "2026-12-31"})
    assert income.status_code == 200
    assert [(entry["expected_date"], entry["display_date"]) for entry in income.json()] == expected
    calendar = wallet_client.get(f"{ledger_path}/calendar", params={"anchor_date": "2026-12-01"})
    assert calendar.status_code == 200
    assert [(entry["expected_date"], day["date"]) for day in calendar.json()["days"] for entry in day["income"]] == expected

    receipt = wallet_client.post(f"{plan_path}/confirm", json={"expected_date": "2026-12-27", "received_at": "2026-12-24"})
    assert receipt.status_code == 201
    advanced = wallet_client.get(plans)
    assert advanced.status_code == 200
    assert advanced.json()[0]["next_expected_date"] == "2027-01-03"
    assert advanced.json()[0]["adjusted_expected_date"] == "2026-12-31"

    undone = wallet_client.post(f"{ledger_path}/income-records/{receipt.json()['id']}/undo-confirmation")
    assert undone.status_code == 200
    assert undone.json()["next_expected_date"] == "2026-12-27"
    assert undone.json()["adjusted_expected_date"] == "2026-12-24"


def test_transaction_list_filters_ledger_dates_deletion_and_payment_method(db, data, wallet_client):
    """거래 목록은 지정 기간의 활성 거래만 반환하고 카드 선택 시 결과를 좁힌다."""
    first = transaction(db, data, "2026-11-01", item_count=1)
    other_card = transaction(db, data, "2026-11-15", method=data["second"], item_count=1)
    last = transaction(db, data, "2026-11-30", item_count=1)
    transaction(db, data, "2026-10-31", item_count=1)
    transaction(db, data, "2026-12-01", item_count=1)
    transaction(db, data, "2026-11-16", deleted=True, item_count=1)
    transaction(db, data, "2026-11-17", method=data["foreign"], ledger=data["other_ledger"], item_count=1)

    path = f"/ledgers/{data['ledger']}/transactions"
    params = {"start_date": "2026-11-01", "end_date": "2026-11-30"}
    all_methods = wallet_client.get(path, params=params)
    selected_card = wallet_client.get(path, params={**params, "payment_method_id": str(data["card"])})

    assert all_methods.status_code == selected_card.status_code == 200
    assert [entry["id"] for entry in all_methods.json()] == [str(last), str(other_card), str(first)]
    assert [entry["id"] for entry in selected_card.json()] == [str(last), str(first)]


def test_transaction_search_treats_special_characters_as_literals(db, data, wallet_client):
    """품목·가게·카테고리의 특수문자를 검색어에 입력한 그대로 찾는다."""
    day = date(2026, 11, 15)
    term = r"50%_off\promo/eu"
    label = f"Sale {term} today"
    matching_category = seed_insert(db, Category.__table__, {"name": label})
    expected_matches = {}
    for field, merchant, item_name, category_id in (
        ("item", "Shop", label, data["category"]),
        ("store", label, "Bread", data["category"]),
        ("category", "Shop", "Bread", matching_category),
        (None, label.replace("%", "XX"), "Bread", data["category"]),
        (None, label.replace("_", "X"), "Bread", data["category"]),
    ):
        transaction_id = seed_insert(db, Transaction.__table__, {
            "ledger_id": data["ledger"],
            "payment_method_id": data["card"],
            "transacted_at": day,
            "merchant": merchant,
            "total_cents": 100,
        })
        item_id = seed_insert(db, TransactionItem.__table__, {
            "transaction_id": transaction_id,
            "name": item_name,
            "category_id": category_id,
            "amount_cents": 100,
        })
        if field is not None:
            expected_matches[str(item_id)] = [field]

    response = wallet_client.get(
        f"/ledgers/{data['ledger']}/transactions/search",
        params={"query": term.upper(), "start_date": day.isoformat(), "end_date": day.isoformat()},
    )

    assert response.status_code == 200
    result = response.json()
    assert {item["item_id"]: item["matched_fields"] for item in result["items"]} == expected_matches
    assert result["matched_items_total_cents"] == 300


def test_undo_delete_restores_transaction_items_and_calendar_total(db, data, wallet_client):
    """삭제와 Undo 전후에 동일 거래·품목이 목록과 달력 합계에 함께 반영되는지 확인한다."""
    day = "2026-11-06"
    transaction_id = transaction(db, data, day, amount=110, item_count=2)
    ledger_path = f"/ledgers/{data['ledger']}"
    collection = f"{ledger_path}/transactions"
    path = f"{collection}/{transaction_id}"

    def list_day():
        """당일 거래 목록을 API로 다시 조회한다."""
        response = wallet_client.get(
            collection, params={"start_date": day, "end_date": day}
        )
        assert response.status_code == 200
        return response.json()

    def calendar_day():
        """달력을 다시 열었을 때 해당 날짜에 표시되는 데이터를 읽는다."""
        response = wallet_client.get(
            f"{ledger_path}/calendar", params={"anchor_date": day}
        )
        assert response.status_code == 200
        return next(entry for entry in response.json()["days"] if entry["date"] == day)

    before_list, before_day = list_day(), calendar_day()
    assert before_list[0]["id"] == str(transaction_id)
    assert len({item["id"] for item in before_list[0]["items"]}) == 2
    assert before_day["transactions"][0]["id"] == str(transaction_id)
    assert before_day["spending_cents"] == 110

    assert wallet_client.delete(path).status_code == 204
    assert list_day() == []
    deleted_day = calendar_day()
    assert deleted_day["transactions"] == []
    assert deleted_day["spending_cents"] == 0
    assert (
        wallet_client.post(
            f"/ledgers/{data['other_ledger']}/transactions/{transaction_id}/undo-delete"
        ).status_code
        == 404
    )
    foreign_id = transaction(db, data, day, ledger=data["other_ledger"], deleted=True)
    for unavailable_id in (foreign_id, uuid4()):
        assert (
            wallet_client.post(f"{collection}/{unavailable_id}/undo-delete").status_code
            == 404
        )

    # 토스트가 사라진 뒤에도 서버에서는 보관 기간 안이면 복구할 수 있다.
    db.execute(
        text(
            "UPDATE transactions SET deleted_at = now() - interval '1 day' WHERE id = :id"
        ),
        {"id": transaction_id},
    )
    response = wallet_client.post(f"{path}/undo-delete")
    assert response.status_code == 204
    assert response.content == b""
    assert list_day() == before_list
    assert calendar_day() == before_day
    assert wallet_client.post(f"{path}/undo-delete").status_code == 404


def test_transaction_restore_and_purge_share_exact_cutoff(
    db, data, wallet_client, monkeypatch
):
    """30일 경계에서 사용자·관리자 복구와 영구 삭제가 같은 기준을 쓰는지 확인한다."""
    now = datetime.now(UTC)
    clock = Mock(wraps=datetime)
    clock.now.return_value = now
    monkeypatch.setattr(transaction_service, "datetime", clock)
    cutoff = now - timedelta(days=30)
    expired, recent = [
        transaction(db, data, "2026-11-06", item_count=2) for _ in range(2)
    ]
    for identifier, deleted_at in (
        (expired, cutoff),
        (recent, cutoff + timedelta(microseconds=1)),
    ):
        db.execute(
            text("UPDATE transactions SET deleted_at = :at WHERE id = :id"),
            {"at": deleted_at, "id": identifier},
        )
    path = f"/ledgers/{data['ledger']}/transactions/{expired}/undo-delete"
    assert wallet_client.post(path).status_code == 404
    with Session(bind=db, join_transaction_mode="create_savepoint") as session:
        with pytest.raises(HTTPException) as error:
            transaction_service.restore_deleted_transaction_for_admin(
                session, data["ledger"], expired
            )
        assert error.value.status_code == 404
        transaction_service.restore_deleted_transaction_for_admin(
            session, data["ledger"], recent
        )
        assert transaction_service.purge_expired_transactions(session) == 1
    assert db.execute(text("SELECT id, deleted_at FROM transactions")).one() == (
        recent,
        None,
    )
    assert db.scalars(text("SELECT transaction_id FROM transaction_items")).all() == [
        recent,
        recent,
    ]
    assert wallet_client.post(path).status_code == 404


def test_updated_card_color_in_wallet_and_calendar(db, data, wallet_client):
    """카드 색상 변경 후 지갑과 달력의 거래 도트·마감 카드가 같은 색상을 반환한다."""
    transaction(db, data, "2026-11-12", method=data["card"])
    card_id = str(data["card"])
    color = "#ab12CD"
    wallet_path = "/users/me/payment-methods"
    response = wallet_client.patch(
        f"{wallet_path}/{card_id}", json={"color": color}
    )
    assert response.status_code == 200
    assert response.json() == {
        "id": card_id,
        "name": "Chase",
        "type": "credit",
        "closing_day": 12,
        "color": color,
    }

    wallet = wallet_client.get(wallet_path)
    assert wallet.status_code == 200
    assert (
        next(method for method in wallet.json() if method["id"] == card_id)
        == response.json()
    )
    calendar = wallet_client.get(
        f"/ledgers/{data['ledger']}/calendar", params={"anchor_date": "2026-11-12"}
    )
    assert calendar.status_code == 200
    closing_day = next(
        day for day in calendar.json()["days"] if day["date"] == "2026-11-12"
    )
    assert (
        next(
            dot["color"]
            for dot in closing_day["dots"]
            if dot["payment_method_id"] == card_id
        )
        == color
    )
    assert (
        next(
            card["color"]
            for card in closing_day["closing_cards"]
            if card["id"] == card_id
        )
        == color
    )


def test_patch_card_details_changes_calendar_cycle(data, wallet_client):
    """같은 기준일로 재조회하면 수정한 마감일로 사이클과 마감 표시가 이동한다."""
    card_id = str(data["card"])
    path = f"/users/me/payment-methods/{card_id}"
    calendar_path = f"/ledgers/{data['ledger']}/calendar"
    params = {"anchor_date": "2026-11-15", "payment_method_id": card_id}

    before = wallet_client.get(calendar_path, params=params)
    assert before.status_code == 200
    assert (before.json()["start_date"], before.json()["end_date"]) == (
        "2026-11-13",
        "2026-12-12",
    )

    renamed = wallet_client.patch(path, json={"name": "  Daily card  "})
    assert renamed.status_code == 200
    assert renamed.json() == {
        "id": card_id,
        "name": "Daily card",
        "type": "credit",
        "closing_day": 12,
        "color": "#3366FF",
    }
    changes = {"name": "Main card", "closing_day": 20, "color": "#AACCEE"}
    updated = wallet_client.patch(path, json=changes)
    assert updated.status_code == 200
    assert updated.json() == {**renamed.json(), **changes}

    after = wallet_client.get(calendar_path, params=params)
    assert after.status_code == 200
    calendar = after.json()
    assert (calendar["start_date"], calendar["end_date"]) == (
        "2026-10-21",
        "2026-11-20",
    )
    closings = [
        (day["date"], card)
        for day in calendar["days"]
        for card in day["closing_cards"]
        if card["id"] == card_id
    ]
    assert closings == [("2026-11-20", updated.json())]


def test_patch_details_hides_foreign_and_missing_methods(db, data, wallet_client):
    """소유하지 않은 결제수단은 404로 처리하고 이름과 마감일을 보존한다."""
    for method_id in (data["foreign"], uuid4()):
        response = wallet_client.patch(
            f"/users/me/payment-methods/{method_id}",
            json={"name": "Changed", "closing_day": 20, "color": "#AACCEE"},
        )
        assert response.status_code == 404
    stored = db.execute(
        text("SELECT name, closing_day, color FROM payment_methods WHERE id = :id"),
        {"id": data["foreign"]},
    ).one()
    assert tuple(stored) == ("Foreign", 8, "#000000")


@pytest.mark.parametrize(
    ("key", "payload"),
    [
        ("card", {"name": "Changed", "closing_day": None, "color": "#AACCEE"}),
        ("card", {"name": "Changed", "closing_day": 20, "color": "invalid"}),
        ("cash", {"closing_day": 12}),
        ("cash", {"name": "Renamed cash"}),
    ],
)
def test_invalid_wallet_details_preserve_wallet(data, wallet_client, key, payload):
    """종류별 마감일이나 기본 Cash 이름 규칙을 위반하면 부분 변경도 저장하지 않는다."""
    path = "/users/me/payment-methods"
    before = wallet_client.get(path)
    assert before.status_code == 200
    assert wallet_client.patch(f"{path}/{data[key]}", json=payload).status_code == 422
    after = wallet_client.get(path)
    assert after.status_code == 200
    assert after.json() == before.json()


def test_cash_like_details_accept_null_and_reserve_cash_name(wallet_client):
    """직접 추가한 현금성 수단은 마감일 없이 개명하되 기본 Cash 이름을 쓸 수 없다."""
    path = "/users/me/payment-methods"
    created = wallet_client.post(
        path, json={"name": "Debit", "type": "cash-like", "color": "#123456"}
    )
    assert created.status_code == 201
    method_path = f"{path}/{created.json()['id']}"
    renamed = wallet_client.patch(
        method_path, json={"name": "Checking", "closing_day": None}
    )
    assert renamed.status_code == 200
    assert renamed.json() == {**created.json(), "name": "Checking", "closing_day": None}
    assert wallet_client.patch(method_path, json={"name": " cAsH "}).status_code == 422


def test_free_credit_card_limit_excludes_archived_cards_and_debit(data, wallet_client):
    """한도에 도달해도 Debit과 카드 수정은 가능하고 보관하면 자리가 생긴다."""
    path = "/users/me/payment-methods"
    card = {"name": "New credit", "type": "credit", "closing_day": 15, "color": "#123456"}
    blocked = wallet_client.post(path, json=card)
    assert blocked.status_code == 409
    assert blocked.json() == {"detail": "CREDIT_CARD_LIMIT_REACHED"}
    assert wallet_client.post(
        path, json={"name": "Debit", "type": "cash-like", "color": "#123456"}
    ).status_code == 201
    assert wallet_client.patch(f"{path}/{data['card']}", json={"closing_day": 16}).status_code == 200
    assert wallet_client.delete(f"{path}/{data['second']}").status_code == 204
    created = wallet_client.post(path, json=card)
    assert created.status_code == 201
    active_credit_ids = {method["id"] for method in wallet_client.get(path).json() if method["type"] == "credit"}
    assert active_credit_ids == {str(data["card"]), created.json()["id"]}


def test_pro_wallet_accepts_a_third_credit_card(db, data, wallet_client):
    """Pro 회원은 Free 한도보다 많은 신용카드를 추가할 수 있다."""
    db.execute(User.__table__.update().where(User.id == data["user"]).values(plan="pro"))
    response = wallet_client.post(
        "/users/me/payment-methods",
        json={"name": "Third credit", "type": "credit", "closing_day": 15, "color": "#123456"},
    )
    assert response.status_code == 201


def test_simultaneous_requests_can_only_add_one_last_credit_card(calendar_engine, monkeypatch):
    """서로 다른 DB 세션으로 들어온 두 요청 중 하나만 마지막 자리를 차지한다."""
    user_id = uuid4()
    with calendar_engine.begin() as conn:
        conn.execute(auth_users.insert().values(id=user_id))
        conn.execute(User.__table__.insert().values(id=user_id))
        seed_insert(conn, PaymentMethod.__table__, {
            "user_id": user_id, "name": "First credit", "type": "credit",
            "closing_day": 12, "color": "#3366FF",
        })

    starting = Barrier(2)

    def request_db():
        """각 요청이 독립 트랜잭션에서 같은 커밋된 카드를 읽게 한다."""
        with Session(calendar_engine) as session:
            yield session

    monkeypatch.setitem(app.dependency_overrides, get_db, request_db)
    monkeypatch.setitem(app.dependency_overrides, get_current_user_id, lambda: user_id)
    path = "/users/me/payment-methods"
    with TestClient(app) as client, ThreadPoolExecutor(max_workers=2) as pool:
        def add_card(name):
            """마지막 한 자리에 동시 추가 요청을 보낸다."""
            starting.wait(timeout=10)
            return client.post(path, json={
                "name": name, "type": "credit", "closing_day": 15, "color": "#123456",
            })

        responses = list(pool.map(add_card, ["Second credit A", "Second credit B"]))
        assert sorted(response.status_code for response in responses) == [201, 409]
        assert next(response for response in responses if response.status_code == 409).json() == {
            "detail": "CREDIT_CARD_LIMIT_REACHED",
        }
        assert len(client.get(path).json()) == 2


def test_delete_payment_method_permissions_and_retries(db, data, wallet_client):
    """기본 Cash와 타인 카드는 보호하고 Debit 삭제는 안전하게 재시도한다."""
    path = "/users/me/payment-methods"
    assert wallet_client.delete(f"{path}/{data['cash']}").status_code == 409
    for method_id in (data["foreign"], uuid4()):
        assert wallet_client.delete(f"{path}/{method_id}").status_code == 404

    created = wallet_client.post(
        path, json={"name": "Debit", "type": "cash-like", "color": "#123456"}
    )
    assert created.status_code == 201
    debit_id = created.json()["id"]
    debit_path = f"{path}/{debit_id}"
    removed = wallet_client.delete(debit_path)
    assert removed.status_code == 204
    assert not removed.content

    archive_query = text("SELECT archived_at FROM payment_methods WHERE id = :id")
    archived_at = db.scalar(archive_query, {"id": debit_id})
    assert archived_at is not None
    assert wallet_client.delete(debit_path).status_code == 204
    assert db.scalar(archive_query, {"id": debit_id}) == archived_at
    assert wallet_client.patch(debit_path, json={"name": "Checking"}).status_code == 404

    wallet = wallet_client.get(path)
    assert wallet.status_code == 200
    assert {method["id"] for method in wallet.json()} == {
        str(data["cash"]),
        str(data["card"]),
        str(data["second"]),
    }
    assert db.scalar(archive_query, {"id": data["foreign"]}) is None


def test_archived_card_preserves_history_and_blocks_new_assignments(
    data, wallet_client
):
    """카드를 숨겨도 과거 지출·캐시백과 예정 캐시백의 연결을 유지한다."""
    card_id = str(data["card"])
    ledger = f"/ledgers/{data['ledger']}"
    transaction_path = f"{ledger}/transactions"
    records_path = f"{ledger}/income-records"
    plans_path = f"{ledger}/income-plans"
    day = "2026-11-12"
    expense = {
        "payment_method_id": card_id,
        "transacted_at": day,
        "tax_cents": 0,
        "tip_cents": 0,
        "items": [
            {
                "name": "Coffee",
                "category_id": str(data["category"]),
                "amount_cents": 800,
            }
        ],
    }
    cashback = {
        "income_type": "cashback",
        "applied_to": card_id,
        "received_at": day,
        "amount_cents": 50,
    }
    cashback_plan = {
        "income_type": "cashback",
        "applied_to": card_id,
        "expected_date": "2026-12-05",
        "expected_amount_cents": 100,
        "frequency": "once",
    }
    saved = wallet_client.post(transaction_path, json=expense)
    received = wallet_client.post(records_path, json=cashback)
    planned = wallet_client.post(plans_path, json=cashback_plan)
    assert (saved.status_code, received.status_code, planned.status_code) == (
        201,
        201,
        201,
    )

    wallet_path = "/users/me/payment-methods"
    original_card = next(
        method
        for method in wallet_client.get(wallet_path).json()
        if method["id"] == card_id
    )
    assert wallet_client.delete(f"{wallet_path}/{card_id}").status_code == 204

    calendar = wallet_client.get(f"{ledger}/calendar", params={"anchor_date": day})
    assert calendar.status_code == 200
    window = calendar.json()
    assert window["archived_payment_methods"] == [original_card]
    assert all(
        method["id"] != card_id
        for method in window["payment_methods"] + window["cards"]
    )
    assert all(
        card["id"] != card_id
        for entry in window["days"]
        for card in entry["closing_cards"]
    )
    entry = next(entry for entry in window["days"] if entry["date"] == day)
    assert entry["spending_cents"] == 800
    assert entry["transactions"] == [saved.json()]
    assert entry["received_income_cents"] == 50
    assert entry["income"][0]["payment_method_id"] == card_id
    assert entry["dots"][0]["color"] == original_card["color"]

    dashboard = wallet_client.get(
        f"{ledger}/dashboard", params={"as_of": day, "payment_method_id": card_id}
    )
    assert dashboard.status_code == 200
    summary = dashboard.json()
    assert summary["spending_30_days"]["total_cents"] == 800
    assert summary["category_breakdown"]["total_cents"] == 800
    assert summary["payment_method_breakdown"]["payment_methods"] == [
        {
            "payment_method_id": card_id,
            "name": original_card["name"],
            "color": original_card["color"],
            "total_cents": 800,
        }
    ]
    assert all(
        card["payment_method_id"] != card_id
        for card in summary["card_statements"] + summary["cycle_pace"]
    )

    for path, payload in (
        (transaction_path, expense),
        (records_path, cashback),
        (plans_path, cashback_plan),
    ):
        assert wallet_client.post(path, json=payload).status_code == 404

    saved_id = saved.json()["id"]
    edited = {**expense, "items": saved.json()["items"], "memo": "Edited"}
    response = wallet_client.put(f"{transaction_path}/{saved_id}", json=edited)
    assert response.status_code == 200
    assert response.json()["payment_method_id"] == card_id

    moved = {**edited, "payment_method_id": str(data["second"])}
    assert (
        wallet_client.put(f"{transaction_path}/{saved_id}", json=moved).status_code
        == 200
    )
    assert (
        wallet_client.put(f"{transaction_path}/{saved_id}", json=edited).status_code
        == 404
    )

    record_id = received.json()["id"]
    received_update = {
        key: value for key, value in cashback.items() if key != "income_type"
    }
    response = wallet_client.put(
        f"{records_path}/{record_id}", json={**received_update, "memo": "Edited"}
    )
    assert response.status_code == 200
    assert response.json()["payment_method_id"] == card_id

    plan_date = cashback_plan["expected_date"]
    planned_calendar = wallet_client.get(
        f"{ledger}/calendar", params={"anchor_date": plan_date}
    )
    assert planned_calendar.status_code == 200
    assert planned_calendar.json()["archived_payment_methods"] == [original_card]

    plan_id = planned.json()["id"]
    plan_update = {
        key: value for key, value in cashback_plan.items() if key != "income_type"
    }
    assert (
        wallet_client.put(f"{plans_path}/{plan_id}", json=plan_update).status_code
        == 200
    )
    confirmation = wallet_client.post(
        f"{plans_path}/{plan_id}/confirm",
        json={"expected_date": plan_date, "received_at": plan_date},
    )
    assert confirmation.status_code == 201
    assert confirmation.json()["payment_method_id"] == card_id


def test_calendar_requires_authentication():
    with TestClient(app) as client:
        assert (
            client.get(
                f"/ledgers/{uuid4()}/calendar?anchor_date=2026-11-06"
            ).status_code
            == 401
        )


def test_weekend_after_friday_month_end_moves_into_window(db, data):
    plan(db, data, "2026-08-01")
    plan(db, data, "2026-08-02")
    result = read_calendar(db, data["ledger"], data["user"], date(2026, 7, 1))
    assert {entry.expected_date for entry in result.days[-1].income} == {
        date(2026, 8, 1),
        date(2026, 8, 2),
    }


def test_holiday_provider_failure_uses_original_date_or_stale_cache(
    db, data, monkeypatch
):
    from app.integrations.bankday import BankdayUnavailable

    def unavailable(year):
        raise BankdayUnavailable("offline")

    monkeypatch.setattr(bankday, "fetch_bank_holidays", unavailable)
    plan(db, data, "2026-11-08")  # Sunday, unadjusted if no calendar is known.
    result = read_calendar(db, data["ledger"], data["user"], date(2026, 11, 1))
    assert len(result.days[7].income) == 1
    db.execute(
        insert(BankCalendarYear.__table__),
        {
            "year": 2026,
            "holidays": ["2026-11-06"],
            "fetched_at": datetime(2026, 1, 1, tzinfo=UTC),
        },
    )
    result = read_calendar(db, data["ledger"], data["user"], date(2026, 11, 1))
    assert result.days[4].income[0].expected_date == date(2026, 11, 8)


def test_confirmed_occurrence_is_received_without_duplicate_plan(db, data):
    source = plan(db, data, "2026-11-30", "monthly", reference="2026-10-31")
    seed_insert(
        db,
        IncomeRecord.__table__,
        {
            "ledger_id": data["ledger"],
            "income_source_id": source,
            "income_type": "paycheck",
            "amount_cents": 1200,
            "expected_date": date(2026, 10, 31),
            "received_at": date(2026, 10, 30),
        },
    )
    result = read_calendar(db, data["ledger"], data["user"], date(2026, 10, 1))
    entries = [entry for day in result.days for entry in day.income]
    assert len(entries) == 1
    assert entries[0].status == "received"
    assert result.days[29].received_income_cents == 1200


def test_constant_query_count_and_explain(db, data):
    from sqlalchemy import event

    for _ in range(30):
        transaction(db, data, "2026-11-06", item_count=2)
    queries = []

    def record_query(connection, cursor, statement, parameters, context, executemany):
        queries.append(statement)

    event.listen(db, "before_cursor_execute", record_query)
    try:
        result = read_calendar(db, data["ledger"], data["user"], date(2026, 11, 1))
    finally:
        event.remove(db, "before_cursor_execute", record_query)
    assert len(queries) == 3  # Bounds, paycheck existence, one full aggregate.
    assert result.days[5].spending_cents == 3000
    statement = repository.calendar_statement(
        data["ledger"], data["user"], result.start_date, result.end_date, None
    )
    explanation = db.execute(
        text("EXPLAIN (ANALYZE, FORMAT JSON) " + repository.CALENDAR_SQL),
        statement.compile().params,
    ).scalar_one()[0]
    assert explanation["Plan"]["Actual Rows"] == 1
    print(
        f"Calendar SQL execution: {explanation['Execution Time']} ms; planning: {explanation['Planning Time']} ms"
    )


def test_dart_adapter_over_http_to_postgres(calendar_db_url, monkeypatch):
    """Optional real transport test without requiring a Supabase Auth session."""
    import socket
    import subprocess
    import threading
    import time
    from pathlib import Path

    import uvicorn

    dart = os.environ.get("CALENDAR_TEST_DART")
    if not dart:
        pytest.skip(
            "Set CALENDAR_TEST_DART to a Dart executable for the cross-stack smoke test"
        )
    monkeypatch.setattr(bankday, "fetch_bank_holidays", lambda year: set())
    with isolated_calendar_engine(calendar_db_url) as engine:
        # Commit the seed so requests on separate connections can see it.
        with engine.begin() as conn:
            data = seed_calendar_data(conn)
            transaction(conn, data, "2026-11-06", amount=130, item_count=1)

        schema = engine.get_execution_options()["schema_translate_map"][None]

        def request_db():
            with Session(engine) as session:
                session.execute(
                    text("SELECT set_config('search_path', :schema, true)"),
                    {"schema": schema},
                )
                yield session

        monkeypatch.setitem(app.dependency_overrides, get_db, request_db)
        monkeypatch.setitem(
            app.dependency_overrides, get_current_user_id, lambda: data["user"]
        )
        server = uvicorn.Server(
            uvicorn.Config(app, log_level="error", access_log=False)
        )
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            port = listener.getsockname()[1]
            thread = threading.Thread(
                target=server.run, kwargs={"sockets": [listener]}, daemon=True
            )
            thread.start()
            try:
                for _ in range(500):
                    if server.started or not thread.is_alive():
                        break
                    time.sleep(0.01)
                assert server.started
                result = subprocess.run(
                    [dart, "run", "test/support/calendar_http_smoke.dart"],
                    cwd=Path(__file__).resolve().parents[2] / "frontend",
                    env={
                        **os.environ,
                        "CALENDAR_SMOKE_URL": f"http://127.0.0.1:{port}",
                        "CALENDAR_SMOKE_LEDGER": str(data["ledger"]),
                        "CALENDAR_SMOKE_CARD": str(data["card"]),
                    },
                    check=False,
                    capture_output=True,
                    text=True,
                    timeout=60,
                )
                assert result.returncode == 0, result.stdout + result.stderr
                print(result.stdout.strip())
            finally:
                server.should_exit = True
                thread.join(timeout=10)


def test_profile_recovery_request_workflow(db, data, wallet_client):
    """인증·접수·운영자 복원 후 동일 거래·품목과 달력 합계를 확인한다."""
    from app.recovery_requests.service import resolve_request

    ledger = f"/ledgers/{data['ledger']}"
    path = f"{ledger}/recovery-requests"
    day = "2026-11-06"
    tx_id = transaction(db, data, day, amount=110, item_count=2)
    collection = f"{ledger}/transactions"
    period = {"start_date": day, "end_date": day}
    original = wallet_client.get(collection, params=period).json()
    assert wallet_client.delete(f"{collection}/{tx_id}").status_code == 204
    assert wallet_client.post(path, json={"details": "  "}).status_code == 422
    assert wallet_client.post(f"/ledgers/{data['other_ledger']}/recovery-requests", json={"details": "Shop"}).status_code == 404
    response = wallet_client.post(path, json={"details": " Shop "})
    assert response.status_code == 201
    receipt = response.json()
    assert receipt["status"] == "pending" and receipt["created_at"]
    assert wallet_client.get(collection, params=period).json() == []
    request_id = UUID(receipt["id"])
    foreign_id = transaction(db, data, day, ledger=data["other_ledger"], deleted=True)
    with Session(bind=db, join_transaction_mode="create_savepoint") as session:
        with pytest.raises(HTTPException):
            resolve_request(session, request_id, foreign_id)
        saved = db.execute(text("SELECT user_id, details, status FROM recovery_requests WHERE id=:id"), {"id": request_id}).one()
        assert tuple(saved) == (data["user"], "Shop", "pending")
        resolve_request(session, request_id, tx_id)
        assert db.scalar(text("SELECT status FROM recovery_requests WHERE id=:id"), {"id": request_id}) == "restored"
        with pytest.raises(HTTPException):
            resolve_request(session, request_id, close=True)
        date_only = wallet_client.post(path, json={"approx_deleted_on": day})
        assert date_only.status_code == 201
        second_id = UUID(date_only.json()["id"])
        resolve_request(session, second_id, close=True)
        assert db.scalar(text("SELECT status FROM recovery_requests WHERE id=:id"), {"id": second_id}) == "closed"
    assert wallet_client.get(collection, params=period).json() == original
    calendar = wallet_client.get(f"{ledger}/calendar", params={"anchor_date": day}).json()
    assert next(entry["spending_cents"] for entry in calendar["days"] if entry["date"] == day) == 110


@pytest.mark.parametrize(
    "target_type", ["payment_method", "income_record", "income_plan", "transaction"]
)
def test_typed_recovery_uses_selected_item_and_preserves_old_wallet_and_income(
    db, data, wallet_client, target_type
):
    """항목·날짜는 필수이고 오래된 카드·수입도 선택한 ID로 복구된다."""
    from app.recovery_requests.service import resolve_request

    ledger = f"/ledgers/{data['ledger']}"
    request_path = f"{ledger}/recovery-requests"
    deleted_at = datetime.now(UTC) - timedelta(days=180)
    if target_type == "payment_method":
        target_id = data["card"]
        other_id = data["foreign"]
        db.execute(
            text(
                "UPDATE payment_methods SET archived_at = :archived WHERE id IN (:owned, :foreign)"
            ),
            {"archived": deleted_at, "owned": target_id, "foreign": other_id},
        )
        content_path = "/users/me/payment-methods"
        params = {}
    elif target_type == "income_record":
        values = {
            "ledger_id": data["ledger"],
            "income_type": "other",
            "received_at": date(2025, 4, 25),
            "amount_cents": 550,
            "deleted_at": deleted_at,
        }
        target_id = seed_insert(db, IncomeRecord.__table__, values)
        other_id = seed_insert(
            db, IncomeRecord.__table__, {**values, "ledger_id": data["other_ledger"]}
        )
        content_path = f"{ledger}/income-records"
        params = {}
    elif target_type == "income_plan":
        target_id = plan(
            db, data, "2025-04-25", frequency="monthly", deleted_at=deleted_at
        )
        other_id = plan(
            db,
            {**data, "ledger": data["other_ledger"]},
            "2025-04-25",
            deleted_at=deleted_at,
        )
        content_path = f"{ledger}/income-plans"
        params = {}
    else:
        target_id = transaction(db, data, "2026-11-06", deleted=True)
        other_id = transaction(db, data, "2026-11-06", deleted=True)
        db.execute(
            text("UPDATE transactions SET deleted_at = :deleted_at WHERE id = :id"),
            {"deleted_at": deleted_at, "id": other_id},
        )
        content_path = f"{ledger}/transactions"
        params = {"start_date": "2026-11-01", "end_date": "2026-11-30"}

    list_path = f"{request_path}/deleted-items"
    active = wallet_client.get(content_path, params=params)
    assert active.status_code == 200
    assert all(item["id"] != str(target_id) for item in active.json())
    listed = wallet_client.get(list_path, params={"target_type": target_type})
    assert listed.status_code == 200
    [item] = listed.json()
    assert item["id"] == str(target_id)
    payload = {
        "target_type": target_type,
        "target_id": item["id"],
        "approx_deleted_on": item["deleted_at"][:10],
    }
    for required in ("target_id", "approx_deleted_on"):
        incomplete = {key: value for key, value in payload.items() if key != required}
        assert wallet_client.post(request_path, json=incomplete).status_code == 422
    assert (
        wallet_client.post(
            request_path, json={**payload, "target_id": str(other_id)}
        ).status_code
        == 404
    )

    created = wallet_client.post(request_path, json=payload)
    assert created.status_code == 201
    request_id = UUID(created.json()["id"])
    assert created.json()["status"] == "pending"
    with Session(bind=db, join_transaction_mode="create_savepoint") as session:
        with pytest.raises(HTTPException) as mismatch:
            resolve_request(session, request_id, other_id)
        assert mismatch.value.status_code == 409
        resolve_request(session, request_id)
    stored = db.execute(
        text("SELECT status, target_id, details FROM recovery_requests WHERE id = :id"),
        {"id": request_id},
    ).one()
    assert tuple(stored) == ("restored", target_id, None)
    assert (
        wallet_client.get(list_path, params={"target_type": target_type}).json() == []
    )
    restored = wallet_client.get(content_path, params=params)
    assert restored.status_code == 200
    assert any(item["id"] == str(target_id) for item in restored.json())


def test_credit_card_recovery_waits_for_a_free_slot(db, data, wallet_client):
    """카드 한도에서 복구를 거절하면 문의는 대기 상태이며 자리가 생기면 같은 ID를 복구한다."""
    from app.recovery_requests.service import resolve_request

    wallet_path = "/users/me/payment-methods"
    archived = data["card"]
    assert wallet_client.delete(f"{wallet_path}/{archived}").status_code == 204
    replacement = wallet_client.post(wallet_path, json={
        "name": "Replacement", "type": "credit", "closing_day": 15, "color": "#123456",
    })
    assert replacement.status_code == 201
    recovery = wallet_client.post(f"/ledgers/{data['ledger']}/recovery-requests", json={
        "target_type": "payment_method",
        "target_id": str(archived),
        "approx_deleted_on": datetime.now(UTC).date().isoformat(),
    })
    assert recovery.status_code == 201
    request_id = UUID(recovery.json()["id"])
    with Session(bind=db, join_transaction_mode="create_savepoint") as session:
        with pytest.raises(HTTPException) as blocked:
            resolve_request(session, request_id)
        assert blocked.value.status_code == 409
        assert blocked.value.detail == "CREDIT_CARD_LIMIT_REACHED"
    status = text("SELECT status FROM recovery_requests WHERE id = :id")
    assert db.scalar(status, {"id": request_id}) == "pending"
    assert str(archived) not in {method["id"] for method in wallet_client.get(wallet_path).json()}

    assert wallet_client.delete(f"{wallet_path}/{data['second']}").status_code == 204
    with Session(bind=db, join_transaction_mode="create_savepoint") as session:
        resolve_request(session, request_id)
    assert db.scalar(status, {"id": request_id}) == "restored"
    assert str(archived) in {method["id"] for method in wallet_client.get(wallet_path).json()}


def test_profile_recovery_requires_auth():
    """로그인 전에는 복구 문의 제출을 거절한다."""
    with TestClient(app) as client:
        path = f"/ledgers/{uuid4()}/recovery-requests"
        assert client.post(path, json={"details": "Shop"}).status_code == 401
        assert client.get(f"{path}/deleted-items", params={"target_type": "payment_method"}).status_code == 401
