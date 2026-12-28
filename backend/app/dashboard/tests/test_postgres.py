"""Actual raw-SQL results against retained PostgreSQL test2 fixtures."""

from datetime import date

import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.auth.dependencies import get_current_user_id
from app.dashboard import repository
from app.dashboard.schema import NextPayday
from app.db.session import get_db
from app.main import app


def test_empty_ledger_returns_zero_buckets_and_all_cards(samples):
    result = samples.read()
    assert result.spending_30_days.total_cents == 0
    assert result.payment_method_breakdown.total_cents == 0
    assert result.payment_method_breakdown.payment_methods == []
    assert len(result.monthly_spending.buckets) == 30
    assert len(result.yearly_spending.buckets) == 12
    assert all(b.total_cents == 0 for b in result.monthly_spending.buckets)
    assert all(b.payment_methods == [] for b in result.monthly_spending.buckets)
    assert all(b.total_cents == 0 for b in result.yearly_spending.buckets)
    assert all(b.payment_methods == [] for b in result.yearly_spending.buckets)
    assert len(result.card_statements) == 2
    assert all(
        c.total_cents == 0 and not c.top_categories for c in result.card_statements
    )
    assert len(result.cycle_pace) == 3
    assert result.next_payday is None
    assert result.category_breakdown.categories == []


def test_rolling_window_is_inclusive_and_ledger_scoped(samples):
    samples.tx("before", "2026-10-14", 900)
    samples.tx("first", "2026-10-15", 100)
    samples.tx("today", "2026-11-13", 200, items=(("Food", 50), ("Food", 150)))
    samples.tx("cash", "2026-11-01", 50, method="cash")
    samples.tx("future", "2026-11-14", 999)
    samples.tx("deleted", "2026-11-13", 999, deleted=True)
    samples.tx("foreign", "2026-11-13", 999, method="foreign", ledger="other_ledger")
    result = samples.read()
    assert result.spending_30_days.start_date == date(2026, 10, 15)
    assert result.spending_30_days.total_cents == 350
    assert sum(b.total_cents for b in result.monthly_spending.buckets) == 250
    assert sum(b.total_cents for b in result.yearly_spending.buckets) == 1250


def test_statement_cycle_top_three_categories_and_pie_reconcile(samples):
    samples.tx(
        "receipt",
        "2026-11-13",
        1200,
        items=(("Food", 400), ("Travel", 300), ("Shopping", 200), ("Other", 100)),
    )
    samples.tx("previous", "2026-11-12", 600, items=(("Other", 600),))
    samples.tx("future", "2026-11-14", 9000, items=(("Other", 9000),))
    result = samples.read()
    card = next(
        c for c in result.card_statements if c.payment_method_id == samples.id("card")
    )
    assert (card.start_date, card.end_date, card.spent_through) == (
        date(2026, 11, 13),
        date(2026, 12, 12),
        date(2026, 11, 13),
    )
    assert card.total_cents == 1200
    assert [c.amount_cents for c in card.top_categories] == [400, 300, 200]
    assert [c.category_id for c in card.top_categories] == [
        samples.id("Food"),
        samples.id("Travel"),
        samples.id("Shopping"),
    ]
    pie = result.category_breakdown
    assert pie.total_cents == 1800
    assert sum(c.amount_cents for c in pie.categories) == 1800
    assert next(c for c in pie.categories if c.category_id is None).amount_cents == 200


def test_cycle_pace_compares_same_elapsed_days(samples):
    for key, day, amount in (
        ("a", "2026-10-13", 100),
        ("b", "2026-10-20", 200),
        ("c", "2026-10-21", 400),
        ("d", "2026-11-13", 300),
        ("e", "2026-11-20", 500),
        ("future", "2026-11-21", 999),
    ):
        samples.tx(key, day, amount)
    samples.tx("cash", "2026-10-01", 50, method="cash")
    result = samples.read("2026-11-20")
    card = next(
        c for c in result.cycle_pace if c.payment_method_id == samples.id("card")
    )
    assert card.elapsed_days == card.previous_elapsed_days == 8
    assert card.current.total_cents == 800
    assert card.previous.total_cents == 300
    assert card.previous.end_date == date(2026, 10, 20)
    all_mode = next(c for c in result.cycle_pace if c.mode == "all")
    assert all_mode.elapsed_days == 20
    assert all_mode.previous.total_cents == 350


@pytest.mark.parametrize(
    "as_of,previous_days", [("2026-03-31", 28), ("2024-03-31", 29)]
)
def test_short_previous_month_is_clamped(samples, as_of, previous_days):
    result = samples.read(as_of)
    card = next(
        c for c in result.cycle_pace if c.payment_method_id == samples.id("second")
    )
    assert card.elapsed_days == 31
    assert card.previous_elapsed_days == previous_days
    assert card.previous.end_date.month == 2
    assert card.previous.end_date.day == previous_days
    february = samples.read(as_of[:4] + "-02-15")
    assert len(february.monthly_spending.buckets) == previous_days


def test_selected_card_filters_charts_and_pie_but_not_global_summaries(samples):
    samples.tx("card", "2026-11-13", 100)
    samples.tx("second", "2026-11-13", 200, method="second")
    samples.tx("cash", "2026-11-13", 300, method="cash")
    result = samples.read(payment_method_id=samples.id("card"))
    assert sum(b.total_cents for b in result.monthly_spending.buckets) == 100
    day = result.monthly_spending.buckets[12]
    assert [(m.payment_method_id, m.total_cents) for m in day.payment_methods] == [
        (samples.id("card"), 100)
    ]
    assert sum(b.total_cents for b in result.yearly_spending.buckets) == 100
    assert [
        (m.payment_method_id, m.total_cents)
        for m in result.yearly_spending.buckets[10].payment_methods
    ] == [(samples.id("card"), 100)]
    assert result.category_breakdown.total_cents == 100
    assert result.spending_30_days.total_cents == 600
    assert len(result.card_statements) == 2
    assert len(result.cycle_pace) == 3
    assert (
        next(
            c
            for c in result.card_statements
            if c.payment_method_id == samples.id("second")
        ).total_cents
        == 200
    )
    with pytest.raises(HTTPException) as error:
        samples.read(payment_method_id=samples.id("foreign"))
    assert error.value.status_code == 404


def test_cash_like_filters_charts_and_categories_by_method_id(samples):
    """현금과 체크카드 거래가 같은 날짜에도 결제수단별로 분리되는지 확인한다."""
    debit_id = samples.insert(
        "payment_methods",
        "debit",
        user_id=samples.id("user"),
        name="Debit",
        type="cash-like",
        closing_day=None,
        color="#3366FF",
    )
    foreign_cash_id = samples.insert(
        "payment_methods",
        "foreign_cash",
        user_id=samples.id("other"),
        name="Foreign Cash",
        type="cash-like",
        closing_day=None,
        color="#3366FF",
    )
    samples.tx("card", "2026-11-13", 100, items=(("Shopping", 100),))
    samples.tx("cash", "2026-11-13", 300, method="cash", items=(("Food", 300),))
    samples.tx("debit", "2026-11-13", 400, method="debit", items=(("Travel", 400),))

    for method_id, amount, category in (
        (samples.id("cash"), 300, "Food"),
        (debit_id, 400, "Travel"),
    ):
        result = samples.read(payment_method_id=method_id)
        assert result.payment_method_id == method_id
        for chart in (result.monthly_spending, result.yearly_spending):
            assert sum(bucket.total_cents for bucket in chart.buckets) == amount
            assert [
                (method.payment_method_id, method.total_cents)
                for bucket in chart.buckets
                for method in bucket.payment_methods
            ] == [(method_id, amount)]
        assert result.category_breakdown.total_cents == amount
        assert [
            (item.category_id, item.amount_cents)
            for item in result.category_breakdown.categories
        ] == [(samples.id(category), amount)]
        assert result.payment_method_breakdown.total_cents == 800
        assert {
            method.payment_method_id: method.total_cents
            for method in result.payment_method_breakdown.payment_methods
        } == {samples.id("card"): 100, samples.id("cash"): 300, debit_id: 400}
        statement_ids = {
            statement.payment_method_id for statement in result.card_statements
        }
        assert statement_ids == {samples.id("card"), samples.id("second")}

    for method_id in (foreign_cash_id, samples.id("unknown_method")):
        with pytest.raises(HTTPException) as error:
            samples.read(payment_method_id=method_id)
        assert error.value.status_code == 404


def test_spending_stacks_group_by_method_and_reconcile_bucket_totals(samples):
    samples.tx("first", "2026-11-13", 1000, items=(("Food", 600), ("Travel", 400)))
    samples.tx("second_purchase", "2026-11-13", 200)
    samples.tx("refund", "2026-11-13", -300)
    samples.tx("other_card", "2026-11-13", 400, method="second")
    samples.tx("cash", "2026-11-13", 500, method="cash")
    samples.tx("earlier_day", "2026-11-12", 50, method="cash")
    samples.tx("outside_month", "2026-10-31", 9000)
    samples.tx("outside_month_refund", "2026-10-31", -400, method="cash")
    samples.tx("future", "2026-11-14", 9000)
    samples.tx("deleted", "2026-11-13", 9000, deleted=True)
    samples.tx(
        "other_ledger", "2026-11-13", 9000, method="foreign", ledger="other_ledger"
    )
    result = samples.read()
    chart = result.monthly_spending
    assert (chart.start_date, chart.end_date) == (date(2026, 11, 1), date(2026, 11, 30))
    assert len(chart.buckets) == 30
    day = chart.buckets[12]
    assert day.total_cents == 1800
    assert [
        (m.name, m.payment_method_id, m.color, m.total_cents)
        for m in day.payment_methods
    ] == [
        ("card", samples.id("card"), "#3366FF", 900),
        ("cash", samples.id("cash"), "#3366FF", 500),
        ("second", samples.id("second"), "#3366FF", 400),
    ]
    assert chart.buckets[11].payment_methods[0].total_cents == 50
    assert chart.buckets[13].payment_methods == []
    assert all(
        b.total_cents == sum(m.total_cents for m in b.payment_methods)
        for b in chart.buckets
    )
    assert "total_cents" not in chart.model_dump()

    october, november, december = result.yearly_spending.buckets[9:]
    assert october.total_cents == 8600
    assert [(m.name, m.total_cents) for m in october.payment_methods] == [
        ("card", 9000),
        ("cash", -400),
    ]
    assert november.total_cents == 1850
    assert [(m.name, m.color, m.total_cents) for m in november.payment_methods] == [
        ("card", "#3366FF", 900),
        ("cash", "#3366FF", 550),
        ("second", "#3366FF", 400),
    ]
    assert december.payment_methods == []
    assert all(
        b.total_cents == sum(m.total_cents for m in b.payment_methods)
        for b in result.yearly_spending.buckets
    )


def test_month_year_and_category_windows_can_be_selected_independently(samples):
    samples.tx("sep", "2025-09-30", 100)
    samples.tx("oct", "2025-10-01", 200)
    samples.tx("today", "2026-11-13", 300)
    result = samples.read(
        month=date(2025, 10, 18),
        year=2025,
        category_start=date(2025, 9, 30),
        category_end=date(2025, 9, 30),
    )
    assert len(result.monthly_spending.buckets) == 31
    assert result.monthly_spending.buckets[0].total_cents == 200
    assert sum(b.total_cents for b in result.yearly_spending.buckets) == 300
    assert result.category_breakdown.total_cents == 100
    assert result.spending_30_days.total_cents == 300


def test_payment_method_breakdown_includes_cash_and_ignores_card_filter(samples):
    samples.insert(
        "payment_methods",
        "transfer",
        user_id=samples.id("user"),
        name="Bank transfer",
        type="cash-like",
        color="#999999",
    )
    samples.tx(
        "cash_purchase",
        "2025-10-01",
        500,
        method="cash",
        items=(("Food", 300), ("Travel", 200)),
    )
    samples.tx("transfer_purchase", "2025-10-31", 800, method="transfer")
    samples.tx("refund", "2025-10-15", -100, method="cash")
    samples.tx("credit", "2025-10-15", 9000)
    samples.tx("second_card", "2025-10-16", 2000, method="second")
    samples.tx("before", "2025-09-30", 9000, method="cash")
    samples.tx("after", "2025-11-01", 9000, method="cash")
    samples.tx("deleted", "2025-10-15", 9000, method="cash", deleted=True)
    samples.tx("foreign", "2025-10-15", 9000, method="cash", ledger="other_ledger")
    samples.tx("future", "2026-11-14", 9000, method="cash")
    all_result = samples.read(month=date(2025, 10, 1))
    selected = samples.read(
        month=date(2025, 10, 1), payment_method_id=samples.id("card")
    )
    summary = selected.payment_method_breakdown
    assert summary == all_result.payment_method_breakdown
    assert (summary.start_date, summary.end_date, summary.total_cents) == (
        date(2025, 10, 1),
        date(2025, 10, 31),
        12200,
    )
    assert [(m.payment_method_id, m.total_cents) for m in summary.payment_methods] == [
        (samples.id("card"), 9000),
        (samples.id("second"), 2000),
        (samples.id("transfer"), 800),
        (samples.id("cash"), 400),
    ]
    assert summary.payment_methods[2].name == "Bank transfer"
    assert summary.payment_methods[2].color == "#999999"
    assert sum(m.total_cents for m in summary.payment_methods) == summary.total_cents
    assert (
        sum(b.total_cents for b in all_result.monthly_spending.buckets)
        == summary.total_cents
    )
    assert sum(b.total_cents for b in selected.monthly_spending.buckets) == 9000
    assert samples.read().payment_method_breakdown.total_cents == 0
    assert "monthly_cash_spending" not in selected.model_dump()


def test_payment_method_pie_preserves_signed_refunds_and_omits_zero_methods(samples):
    samples.tx("purchase", "2026-11-13", 200, method="cash")
    samples.tx("refunded_purchase", "2026-11-13", 100, method="second")
    samples.tx("full_refund", "2026-11-13", -100, method="second")
    samples.tx("net_refund", "2026-11-13", -50)
    summary = samples.read().payment_method_breakdown
    assert summary.total_cents == 150
    assert [(m.payment_method_id, m.total_cents) for m in summary.payment_methods] == [
        (samples.id("cash"), 200),
        (samples.id("card"), -50),
    ]


def test_next_payday_combines_same_day_sources_and_ignores_other_income(samples):
    samples.plan("job1", "2026-11-13", amount=2000)
    samples.plan("job2", "2026-11-13", amount=3000)
    samples.plan("later", "2026-11-20", amount=9999)
    samples.plan("old", "2026-10-01", amount=9999)
    samples.plan("cashback", "2026-11-13", amount=9999, income_type="cashback")
    samples.plan("other", "2026-11-13", amount=9999, income_type="other")
    samples.plan("inactive", "2026-11-13", amount=9999, is_active=False)
    samples.plan("deleted", "2026-11-13", amount=9999, deleted_at=date(2026, 11, 1))
    samples.plan(
        "foreign", "2026-11-13", amount=9999, ledger_id=samples.id("other_ledger")
    )
    payday = samples.read().next_payday
    assert payday.date == date(2026, 11, 13)
    assert payday.days_remaining == 0
    assert payday.amount_cents == 5000
    assert len(payday.sources) == 2


@pytest.mark.parametrize(("frequency", "expected_day", "display_day"), [("weekly", 22, 20), ("biweekly", 29, 27)])
def test_week_based_payday_skips_past_adjusted_occurrences(samples, frequency, expected_day, display_day):
    """11월 15일 회차의 조정일은 이미 지났으므로 다음 회차를 반환한다."""
    samples.plan("paycheck", "2026-11-01", frequency=frequency)
    payday = samples.read("2026-11-14").next_payday
    assert payday.date == date(2026, 11, display_day)
    assert payday.sources[0].expected_date == date(2026, 11, expected_day)
    assert payday.days_remaining == display_day - 14


def test_monthly_payday_retains_original_day_and_skips_past_adjusted_date(samples):
    samples.plan("monthly", "2026-01-31", frequency="monthly")
    assert samples.read("2026-02-26").next_payday.date == date(2026, 2, 27)
    payday = samples.read("2026-02-28").next_payday
    assert payday.date == date(2026, 3, 31)
    assert payday.sources[0].expected_date == date(2026, 3, 31)


def test_payday_crosses_year_and_bank_holiday(samples):
    samples.plan("newyear", "2027-01-01")
    payday = samples.read("2026-12-30").next_payday
    assert payday.date == date(2026, 12, 31)
    assert payday.days_remaining == 1
    assert payday.sources[0].expected_date == date(2027, 1, 1)


def test_missing_bank_cache_keeps_expected_date(samples):
    samples.plan("uncached", "2030-06-01")  # Saturday; no 2030 cache in test2.
    payday = NextPayday.model_validate(
        repository.read_payday(samples.db, samples.id("ledger"), date(2030, 5, 31))
    )
    assert payday.date == date(2030, 6, 1)


def test_refund_amounts_stay_signed_and_total_is_not_multiplied(samples):
    samples.tx("purchase", "2026-11-13", 1000, items=(("Food", 600), ("Travel", 400)))
    samples.tx("refund", "2026-11-13", -200, items=(("Food", -200),))
    result = samples.read()
    assert result.spending_30_days.total_cents == 800
    assert result.category_breakdown.total_cents == 800
    assert sorted(c.amount_cents for c in result.category_breakdown.categories) == [
        400,
        400,
    ]


def test_non_usd_rejected(samples):
    samples.tx("eur", "2026-11-13", 100, currency="EUR")
    with pytest.raises(HTTPException) as error:
        samples.read()
    assert error.value.status_code == 422


def test_real_api_response_with_auth_and_ledger_dependencies(samples):
    samples.tx("receipt", "2026-11-13", 1234)
    original = app.dependency_overrides.copy()
    db = Session(bind=samples.db, join_transaction_mode="create_savepoint")
    app.dependency_overrides[get_current_user_id] = lambda: samples.id("user")
    app.dependency_overrides[get_db] = lambda: db
    try:
        with TestClient(app) as client:
            response = client.get(
                f"/ledgers/{samples.id('ledger')}/dashboard",
                params={"as_of": "2026-11-13"},
            )
        assert response.status_code == 200
        assert response.json()["spending_30_days"]["total_cents"] == 1234
        assert response.json()["currency"] == "USD"
        denied = client.get(
            f"/ledgers/{samples.id('other_ledger')}/dashboard",
            params={"as_of": "2026-11-13"},
        )
        assert denied.status_code in (403, 404)
    finally:
        db.close()
        app.dependency_overrides.clear()
        app.dependency_overrides.update(original)


def test_query_plan_uses_one_spending_aggregation_statement(samples):
    params = {
        "ledger_id": samples.id("ledger"),
        "user_id": samples.id("user"),
        "as_of": date(2026, 11, 13),
        "month": date(2026, 11, 1),
        "year": 2026,
        "category_start": None,
        "category_end": None,
        "payment_method_id": None,
    }
    plan = samples.db.scalar(
        text("EXPLAIN (ANALYZE, FORMAT JSON) " + repository.DASHBOARD_SQL), params
    )
    assert plan[0]["Plan"]["Actual Rows"] == 1
