from datetime import date
from unittest.mock import Mock
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient

from app.auth.dependencies import get_active_user_id, get_current_user_id
from app.db.models.ledger import Ledger
from app.db.session import get_db
from app.ledgers import repository as ledgers_repository
from app.ledgers.dependencies import get_user_ledger
from app.main import app
from app.transactions import router as transactions_router


def _group_response(ledger_id: UUID, payment_method_id: UUID, category_id: UUID, item_id: UUID) -> dict:
    """API 테스트에서 결제와 품목 응답을 같은 형식으로 사용한다."""
    return {"id": str(uuid4()), "ledger_id": str(ledger_id), "payment_method_id": str(payment_method_id), "merchant": "Cafe", "transacted_at": "2026-10-18", "memo": "Lunch", "source": "manual", "tax_cents": 100, "tip_cents": 200, "total_cents": 1599, "items": [{"id": str(item_id), "name": "Sandwich", "category_id": str(category_id), "amount_cents": 1299}]}


def _create_payload(payment_method_id: UUID, category_id: UUID, amount_cents: int = 1299) -> dict:
    """수동 결제 생성 요청에 품목과 결제 전체 금액을 포함한다."""
    return {"payment_method_id": str(payment_method_id), "merchant": "Cafe", "transacted_at": "2026-10-18", "memo": "Lunch", "tax_cents": 100, "tip_cents": 200, "items": [{"name": "Sandwich", "category_id": str(category_id), "amount_cents": amount_cents}]}


def test_create_transaction_returns_grouped_expense(monkeypatch) -> None:
    """가계부 멤버의 생성 요청은 품목과 저장된 총액을 반환한다."""
    user_id, ledger_id, payment_method_id, category_id, item_id = (uuid4() for _ in range(5))
    expected = _group_response(ledger_id, payment_method_id, category_id, item_id)
    create_transaction = Mock(return_value=expected)
    db = Mock()
    monkeypatch.setattr(transactions_router, "create_grouped_manual_transaction", create_transaction)
    app.dependency_overrides[get_current_user_id] = lambda: user_id
    app.dependency_overrides[get_active_user_id] = lambda: user_id
    app.dependency_overrides[get_user_ledger] = lambda: Ledger(id=ledger_id, name="Personal", owner_user_id=user_id)
    app.dependency_overrides[get_db] = lambda: db

    try:
        with TestClient(app) as client:
            response = client.post(f"/ledgers/{ledger_id}/transactions", json=_create_payload(payment_method_id, category_id))
    finally:
        app.dependency_overrides.clear()

    assert response.status_code == 201
    assert response.json() == expected
    create_transaction.assert_called_once()
    assert create_transaction.call_args.args == (db,)
    assert create_transaction.call_args.kwargs["ledger_id"] == ledger_id
    assert create_transaction.call_args.kwargs["user_id"] == user_id
    assert create_transaction.call_args.kwargs["data"].items[0].amount_cents == 1299


@pytest.mark.parametrize("omit_items", [True, False], ids=["missing", "empty"])
def test_create_transaction_rejects_no_items(monkeypatch, omit_items: bool) -> None:
    """품목을 생략하거나 빈 배열로 보내면 수동 거래 생성 요청을 거절한다."""
    user_id, ledger_id, payment_method_id, category_id = (uuid4() for _ in range(4))
    create_transaction = Mock()
    monkeypatch.setattr(transactions_router, "create_grouped_manual_transaction", create_transaction)
    app.dependency_overrides[get_current_user_id] = lambda: user_id
    app.dependency_overrides[get_active_user_id] = lambda: user_id
    app.dependency_overrides[get_user_ledger] = lambda: Ledger(id=ledger_id, name="Personal", owner_user_id=user_id)
    app.dependency_overrides[get_db] = lambda: Mock()

    try:
        with TestClient(app) as client:
            payload = _create_payload(payment_method_id, category_id)
            if omit_items:
                payload.pop("items")
            else:
                payload["items"] = []
            response = client.post(f"/ledgers/{ledger_id}/transactions", json=payload)
    finally:
        app.dependency_overrides.clear()

    assert response.status_code == 422
    assert response.json()["detail"][0]["loc"] == ["body", "items"]
    create_transaction.assert_not_called()


def test_create_transaction_rejects_client_total(monkeypatch) -> None:
    """요청자가 총액을 직접 보내면 저장 전에 거부한다."""
    user_id, ledger_id = uuid4(), uuid4()
    create_transaction = Mock()
    monkeypatch.setattr(transactions_router, "create_grouped_manual_transaction", create_transaction)
    app.dependency_overrides[get_current_user_id] = lambda: user_id
    app.dependency_overrides[get_active_user_id] = lambda: user_id
    app.dependency_overrides[get_user_ledger] = lambda: Ledger(id=ledger_id, name="Personal", owner_user_id=user_id)
    app.dependency_overrides[get_db] = lambda: Mock()

    try:
        with TestClient(app) as client:
            payload = _create_payload(uuid4(), uuid4())
            payload["total_cents"] = 1
            response = client.post(f"/ledgers/{ledger_id}/transactions", json=payload)
    finally:
        app.dependency_overrides.clear()

    assert response.status_code == 422
    create_transaction.assert_not_called()


def test_create_transaction_rejects_nonmembers(monkeypatch) -> None:
    """가계부에 속하지 않은 사용자는 거래를 만들지 못한다."""
    user_id, ledger_id = uuid4(), uuid4()
    create_transaction = Mock()
    monkeypatch.setattr(transactions_router, "create_grouped_manual_transaction", create_transaction)
    monkeypatch.setattr(ledgers_repository, "find_member_ledger", Mock(return_value=None))
    app.dependency_overrides[get_current_user_id] = lambda: user_id
    app.dependency_overrides[get_active_user_id] = lambda: user_id
    app.dependency_overrides[get_db] = lambda: Mock()

    try:
        with TestClient(app) as client:
            response = client.post(f"/ledgers/{ledger_id}/transactions", json=_create_payload(uuid4(), uuid4()))
    finally:
        app.dependency_overrides.clear()

    assert response.status_code == 404
    create_transaction.assert_not_called()


@pytest.mark.parametrize("amount_cents", [0, -250])
def test_create_transaction_accepts_zero_and_negative_item_amount(monkeypatch, amount_cents: int) -> None:
    """무료 품목과 할인처럼 0 또는 음수인 품목도 Service에 전달한다."""
    user_id, ledger_id = uuid4(), uuid4()
    create_transaction = Mock(return_value=_group_response(ledger_id, uuid4(), uuid4(), uuid4()))
    monkeypatch.setattr(transactions_router, "create_grouped_manual_transaction", create_transaction)
    app.dependency_overrides[get_current_user_id] = lambda: user_id
    app.dependency_overrides[get_active_user_id] = lambda: user_id
    app.dependency_overrides[get_user_ledger] = lambda: Ledger(id=ledger_id, name="Personal", owner_user_id=user_id)
    app.dependency_overrides[get_db] = lambda: Mock()

    try:
        with TestClient(app) as client:
            response = client.post(f"/ledgers/{ledger_id}/transactions", json=_create_payload(uuid4(), uuid4(), amount_cents=amount_cents))
    finally:
        app.dependency_overrides.clear()

    assert response.status_code == 201
    assert create_transaction.call_args.kwargs["data"].items[0].amount_cents == amount_cents


def test_list_transactions_returns_grouped_expenses(monkeypatch) -> None:
    """기간 조회는 Service의 결제·품목 응답을 그대로 전달한다."""
    user_id, ledger_id, payment_method_id, category_id, item_id = (uuid4() for _ in range(5))
    expected = _group_response(ledger_id, payment_method_id, category_id, item_id)
    list_transactions = Mock(return_value=[expected])
    db = Mock()
    monkeypatch.setattr(transactions_router, "list_ledger_transactions", list_transactions)
    app.dependency_overrides[get_user_ledger] = lambda: Ledger(id=ledger_id, name="Personal", owner_user_id=user_id)
    app.dependency_overrides[get_db] = lambda: db

    try:
        with TestClient(app) as client:
            response = client.get(f"/ledgers/{ledger_id}/transactions", params={"start_date": "2026-10-01", "end_date": "2026-10-31"})
    finally:
        app.dependency_overrides.clear()

    assert response.status_code == 200
    assert response.json() == [expected]
    list_transactions.assert_called_once_with(db, ledger_id=ledger_id, start_date=date(2026, 10, 1), end_date=date(2026, 10, 31), payment_method_id=None)


def test_list_transactions_passes_selected_payment_method(monkeypatch) -> None:
    """카드를 선택한 기간 조회는 결제수단 ID를 Service에 전달한다."""
    user_id, ledger_id, payment_method_id = (uuid4() for _ in range(3))
    list_transactions = Mock(return_value=[])
    db = Mock()
    monkeypatch.setattr(transactions_router, "list_ledger_transactions", list_transactions)
    app.dependency_overrides[get_user_ledger] = lambda: Ledger(id=ledger_id, name="Personal", owner_user_id=user_id)
    app.dependency_overrides[get_db] = lambda: db

    try:
        with TestClient(app) as client:
            response = client.get(f"/ledgers/{ledger_id}/transactions", params={"start_date": "2026-10-01", "end_date": "2026-10-31", "payment_method_id": str(payment_method_id)})
    finally:
        app.dependency_overrides.clear()

    assert response.status_code == 200
    assert response.json() == []
    list_transactions.assert_called_once_with(db, ledger_id=ledger_id, start_date=date(2026, 10, 1), end_date=date(2026, 10, 31), payment_method_id=payment_method_id)


def test_update_transaction_keeps_item_id(monkeypatch) -> None:
    """PUT 요청과 응답이 같은 기존 품목 ID를 사용한다."""
    user_id, ledger_id, payment_method_id, category_id, item_id = (uuid4() for _ in range(5))
    expected = _group_response(ledger_id, payment_method_id, category_id, item_id)
    transaction_id = UUID(expected["id"])
    update_transaction = Mock(return_value=expected)
    db = Mock()
    monkeypatch.setattr(transactions_router, "update_transaction_group", update_transaction)
    app.dependency_overrides[get_current_user_id] = lambda: user_id
    app.dependency_overrides[get_active_user_id] = lambda: user_id
    app.dependency_overrides[get_user_ledger] = lambda: Ledger(id=ledger_id, name="Personal", owner_user_id=user_id)
    app.dependency_overrides[get_db] = lambda: db
    payload = _create_payload(payment_method_id, category_id)
    payload["items"][0]["id"] = str(item_id)

    try:
        with TestClient(app) as client:
            response = client.put(f"/ledgers/{ledger_id}/transactions/{transaction_id}", json=payload)
    finally:
        app.dependency_overrides.clear()

    assert response.status_code == 200
    assert response.json() == expected
    update_transaction.assert_called_once()
    assert update_transaction.call_args.kwargs["data"].items[0].id == item_id
    assert update_transaction.call_args.kwargs["transaction_id"] == transaction_id


def test_update_transaction_accepts_new_item_without_id(monkeypatch) -> None:
    """ID 없는 PUT 품목은 새 품목으로 Service에 전달한다."""
    user_id, ledger_id = uuid4(), uuid4()
    expected = _group_response(ledger_id, uuid4(), uuid4(), uuid4())
    update_transaction = Mock(return_value=expected)
    monkeypatch.setattr(transactions_router, "update_transaction_group", update_transaction)
    app.dependency_overrides[get_current_user_id] = lambda: user_id
    app.dependency_overrides[get_active_user_id] = lambda: user_id
    app.dependency_overrides[get_user_ledger] = lambda: Ledger(id=ledger_id, name="Personal", owner_user_id=user_id)
    app.dependency_overrides[get_db] = lambda: Mock()

    try:
        with TestClient(app) as client:
            response = client.put(f"/ledgers/{ledger_id}/transactions/{uuid4()}", json=_create_payload(uuid4(), uuid4()))
    finally:
        app.dependency_overrides.clear()

    assert response.status_code == 200
    assert update_transaction.call_args.kwargs["data"].items[0].id is None


def test_update_transaction_rejects_empty_items(monkeypatch) -> None:
    """품목을 모두 제거하는 요청은 거래 수정 전에 거절한다."""
    user_id, ledger_id, transaction_id = (uuid4() for _ in range(3))
    update_transaction = Mock()
    monkeypatch.setattr(transactions_router, "update_transaction_group", update_transaction)
    app.dependency_overrides[get_current_user_id] = lambda: user_id
    app.dependency_overrides[get_active_user_id] = lambda: user_id
    app.dependency_overrides[get_user_ledger] = lambda: Ledger(id=ledger_id, name="Personal", owner_user_id=user_id)
    app.dependency_overrides[get_db] = lambda: Mock()

    try:
        with TestClient(app) as client:
            payload = _create_payload(uuid4(), uuid4())
            payload["items"] = []
            response = client.put(f"/ledgers/{ledger_id}/transactions/{transaction_id}", json=payload)
    finally:
        app.dependency_overrides.clear()

    assert response.status_code == 422
    assert response.json()["detail"][0]["loc"] == ["body", "items"]
    update_transaction.assert_not_called()


def test_delete_transaction_returns_no_content(monkeypatch) -> None:
    """가계부 멤버는 거래 전체를 soft delete할 수 있다."""
    user_id, ledger_id, transaction_id = uuid4(), uuid4(), uuid4()
    delete_transaction = Mock()
    monkeypatch.setattr(transactions_router, "soft_delete_transaction", delete_transaction)
    app.dependency_overrides[get_current_user_id] = lambda: user_id
    app.dependency_overrides[get_active_user_id] = lambda: user_id
    app.dependency_overrides[get_user_ledger] = lambda: Ledger(id=ledger_id, name="Personal", owner_user_id=user_id)
    app.dependency_overrides[get_db] = lambda: Mock()

    try:
        with TestClient(app) as client:
            response = client.delete(f"/ledgers/{ledger_id}/transactions/{transaction_id}")
    finally:
        app.dependency_overrides.clear()

    assert response.status_code == 204
    assert response.content == b""
    assert delete_transaction.call_args.kwargs["ledger_id"] == ledger_id
    assert delete_transaction.call_args.kwargs["transaction_id"] == transaction_id


@pytest.mark.parametrize("method", ["get", "put", "delete"])
def test_transaction_read_and_update_reject_nonmembers(monkeypatch, method: str) -> None:
    """가계부 멤버가 아니면 조회·수정·삭제 Service를 호출하지 않는다."""
    user_id, ledger_id = uuid4(), uuid4()
    list_transactions, update_transaction, delete_transaction = Mock(), Mock(), Mock()
    monkeypatch.setattr(transactions_router, "list_ledger_transactions", list_transactions)
    monkeypatch.setattr(transactions_router, "update_transaction_group", update_transaction)
    monkeypatch.setattr(transactions_router, "soft_delete_transaction", delete_transaction)
    monkeypatch.setattr(ledgers_repository, "find_member_ledger", Mock(return_value=None))
    app.dependency_overrides[get_current_user_id] = lambda: user_id
    app.dependency_overrides[get_active_user_id] = lambda: user_id
    app.dependency_overrides[get_db] = lambda: Mock()

    try:
        with TestClient(app) as client:
            if method == "get":
                response = client.get(f"/ledgers/{ledger_id}/transactions", params={"start_date": "2026-10-01", "end_date": "2026-10-31"})
            elif method == "put":
                payload = _create_payload(uuid4(), uuid4())
                payload["items"][0]["id"] = str(uuid4())
                response = client.put(f"/ledgers/{ledger_id}/transactions/{uuid4()}", json=payload)
            else:
                response = client.delete(f"/ledgers/{ledger_id}/transactions/{uuid4()}")
    finally:
        app.dependency_overrides.clear()

    assert response.status_code == 404
    list_transactions.assert_not_called()
    update_transaction.assert_not_called()
    delete_transaction.assert_not_called()


def test_transaction_routes_require_authentication(monkeypatch) -> None:
    """인증 없이 생성·조회·수정·삭제 Service에 접근하지 못한다."""
    create_transaction, list_transactions, update_transaction, delete_transaction = Mock(), Mock(), Mock(), Mock()
    monkeypatch.setattr(transactions_router, "create_grouped_manual_transaction", create_transaction)
    monkeypatch.setattr(transactions_router, "list_ledger_transactions", list_transactions)
    monkeypatch.setattr(transactions_router, "update_transaction_group", update_transaction)
    monkeypatch.setattr(transactions_router, "soft_delete_transaction", delete_transaction)
    ledger_id = uuid4()
    with TestClient(app) as client:
        created = client.post(f"/ledgers/{ledger_id}/transactions", json=_create_payload(uuid4(), uuid4()))
        listed = client.get(f"/ledgers/{ledger_id}/transactions", params={"start_date": "2026-10-01", "end_date": "2026-10-31"})
        payload = _create_payload(uuid4(), uuid4())
        payload["items"][0]["id"] = str(uuid4())
        updated = client.put(f"/ledgers/{ledger_id}/transactions/{uuid4()}", json=payload)
        deleted = client.delete(f"/ledgers/{ledger_id}/transactions/{uuid4()}")
        restored = client.post(f"/ledgers/{ledger_id}/transactions/{uuid4()}/undo-delete")

    assert [created.status_code, listed.status_code, updated.status_code, deleted.status_code] == [401, 401, 401, 401]
    assert restored.status_code == 401
    create_transaction.assert_not_called()
    list_transactions.assert_not_called()
    update_transaction.assert_not_called()
    delete_transaction.assert_not_called()
