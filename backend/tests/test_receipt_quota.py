from datetime import UTC, datetime
from unittest.mock import Mock
from uuid import uuid4

import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, select
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool

from app.auth.dependencies import get_current_user_id
from app.db.base import Base
from app.db.models.receipt_scan import ReceiptScan
from app.db.models.user import User, auth_users
from app.db.session import get_db
from app.main import app
from app.receipts import router, service


@pytest.fixture
def member_db():
    """실제 프로필과 성공 기록 테이블을 가진 격리 DB를 준비한다."""
    engine = create_engine("sqlite://", poolclass=StaticPool, connect_args={"check_same_thread": False})
    with engine.begin() as conn:
        conn.exec_driver_sql("ATTACH DATABASE ':memory:' AS auth")
        conn.exec_driver_sql("PRAGMA foreign_keys=ON")
        Base.metadata.create_all(conn, tables=[auth_users, User.__table__, ReceiptScan.__table__])
    with Session(engine) as db:
        user = User(id=uuid4())
        db.execute(auth_users.insert().values(id=user.id))
        db.add(user)
        db.commit()
        yield db, user
    engine.dispose()


def test_quota_calendar_boundary(member_db):
    """12월 사용량은 다른 계정이나 1월 잔여량에 영향을 주지 않는다."""
    db, user = member_db
    other = User(id=uuid4())
    db.execute(auth_users.insert().values(id=other.id))
    db.add(other)
    db.commit()
    december = datetime(2026, 12, 31, 23, 59, tzinfo=UTC)
    january = datetime(2027, 1, 1, tzinfo=UTC)
    db.add(ReceiptScan(user_id=user.id, scanned_at=december))
    db.commit()
    quota = service.get_receipt_quota(db, user, december)
    assert (quota.limit, quota.remaining, quota.resets_at) == (15, 14, january)
    assert service.get_receipt_quota(db, user, january).remaining == 15
    assert service.get_receipt_quota(db, other, december).remaining == 15


def test_member_scan_debit(member_db, monkeypatch):
    """성공한 마지막 1회를 차감하고 소진 후 외부 호출을 막는다."""
    db, user = member_db
    uid = user.id
    db.add_all([ReceiptScan(user_id=uid) for _ in range(14)])
    db.commit()
    receipt = service.ReceiptData.model_validate({
        "merchant": "Market", "date": "2026-12-01", "currency": "USD", "location": "NY",
        "items": [{"name": "Bread", "price": "1.00", "category": "Grocery"}],
        "tax": "0", "tip": "0", "total": "1.00",
    })
    parsed = service.ReceiptParseResponse(receipt=receipt, validation=service.validate_receipt(receipt))
    parser = Mock(return_value=parsed)
    monkeypatch.setattr(service, "parse_uploaded_receipt", parser)
    monkeypatch.setattr(router, "get_current_user_id", lambda credentials: uid)
    app.dependency_overrides[get_current_user_id] = lambda: uid
    app.dependency_overrides[get_db] = lambda: db
    try:
        with TestClient(app) as client:
            headers = {"Authorization": "Bearer test"}
            for expected in (200, 429):
                response = client.post("/receipts/parse", headers=headers, files={"file": ("r.png", b"img")})
                assert response.status_code == expected
            assert client.get("/users/me", headers=headers).json()["receipt_quota"]["remaining"] == 0
    finally:
        app.dependency_overrides.clear()
    parser.assert_called_once()


def test_failed_scan_keeps_balance(member_db, monkeypatch):
    """외부 파싱 실패와 빈 품목 응답은 모두 미차감이다."""
    db, user = member_db
    parser = Mock(side_effect=[HTTPException(502), Mock(receipt=Mock(items=[]))])
    monkeypatch.setattr(service, "parse_uploaded_receipt", parser)
    for status in (502, 422):
        with pytest.raises(HTTPException) as error:
            service.parse_member_receipt(db, user.id, b"image")
        assert error.value.status_code == status
    assert db.scalar(select(ReceiptScan.id)) is None


def test_invalid_authorization_is_not_guest():
    """잘못된 인증 방식으로 게스트 파싱을 실행하지 않는다."""
    with TestClient(app) as client:
        response = client.post("/receipts/parse", headers={"Authorization": "Basic invalid"}, files={"file": ("r.png", b"img")})
    assert response.status_code == 401
