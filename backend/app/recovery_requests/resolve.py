import argparse
from uuid import UUID

from fastapi import HTTPException

from app.db.session import SessionLocal
from app.recovery_requests.service import resolve_request


def main() -> None:
    """운영 서버에서 요청한 항목을 복구하거나 문의를 닫는다."""
    parser = argparse.ArgumentParser(description="Resolve a pending recovery request")
    parser.add_argument("request_id", type=UUID)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--restore", type=UUID, metavar="TRANSACTION_ID")
    action.add_argument("--restore-requested", action="store_true")
    action.add_argument("--close", action="store_true")
    args = parser.parse_args()
    with SessionLocal() as db:
        try:
            resolve_request(db, args.request_id, args.restore, close=args.close)
        except HTTPException as exc:
            parser.exit(1, f"{exc.detail}\n")


if __name__ == "__main__":
    main()
