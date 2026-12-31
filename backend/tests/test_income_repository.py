from datetime import UTC, date, datetime, timedelta
from uuid import uuid4

from sqlalchemy import create_engine
from sqlalchemy.orm import Session

from app.db import models  # noqa: F401 - FK 대상 테이블을 metadata에 등록한다.
from app.db.base import Base
from app.db.models.income_record import IncomeRecord
from app.db.models.income_source import IncomeSource
from app.income import service


def test_recovery_keeps_the_link_between_old_deleted_plan_and_record() -> None:
    """장기 보관한 예정 수입과 확정 기록을 같은 ID와 참조로 복구한다."""
    engine = create_engine("sqlite:///:memory:")
    ledger_id = uuid4()
    deleted_at = datetime.now(UTC) - timedelta(days=180)
    received_at = date(2025, 4, 25)
    with engine.begin() as connection:
        connection.exec_driver_sql("PRAGMA foreign_keys=ON")
        connection.exec_driver_sql("CREATE TABLE ledgers (id CHAR(32) PRIMARY KEY)")
        connection.exec_driver_sql(
            "CREATE TABLE payment_methods (id CHAR(32) PRIMARY KEY)"
        )
        Base.metadata.create_all(
            connection, tables=[IncomeSource.__table__, IncomeRecord.__table__]
        )
        connection.exec_driver_sql(
            "INSERT INTO ledgers (id) VALUES (?)", (ledger_id.hex,)
        )

    with Session(engine) as db:
        source = IncomeSource(
            ledger_id=ledger_id,
            income_type="paycheck",
            expected_amount_cents=1000,
            frequency="monthly",
            reference_date=received_at,
            next_expected_date=date(2025, 5, 25),
            is_active=True,
            deleted_at=deleted_at,
        )
        db.add(source)
        db.flush()
        record = IncomeRecord(
            ledger_id=ledger_id,
            income_source_id=source.id,
            income_type="paycheck",
            amount_cents=1000,
            received_at=received_at,
            expected_date=received_at,
            deleted_at=deleted_at,
        )
        db.add(record)
        db.flush()
        source_id, record_id = source.id, record.id
        db.commit()

        service.restore_deleted_income_plan_for_admin(db, ledger_id, source_id)
        service.restore_deleted_income_record_for_admin(db, ledger_id, record_id)

        assert [
            plan.id for plan in service.list_ledger_income_sources(db, ledger_id)
        ] == [source_id]
        [restored] = service.list_ledger_income_records(db, ledger_id)
        assert (restored.id, restored.income_source_id, restored.received_at) == (
            record_id,
            source_id,
            received_at,
        )

    engine.dispose()
