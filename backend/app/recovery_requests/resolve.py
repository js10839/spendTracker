import argparse
from uuid import UUID

from fastapi import HTTPException

from app.db.session import SessionLocal
from app.recovery_requests.service import resolve_request


def main() -> None:
    """서버 콘솔에서 확인한 거래를 복원하거나 복구 불가 문의를 닫는다."""
    parser = argparse.ArgumentParser(description="Resolve a pending transaction recovery request")
    parser.add_argument("request_id", type=UUID)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--restore", type=UUID, metavar="TRANSACTION_ID")
    action.add_argument("--close", action="store_true")
    args = parser.parse_args()
    with SessionLocal() as db:
        try:
            resolve_request(db, args.request_id, args.restore)
        except HTTPException as exc:
            parser.exit(1, f"{exc.detail}\n")


if __name__ == "__main__":
    main()
