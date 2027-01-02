# 삭제 항목 복구 문의

카드와 수입은 계정을 유지하는 동안 보관한다. 지갑과 일반 수입 조회에서 숨기고, 요청을 처리하면 원래 ID와 날짜로 복구한다. 거래는 삭제 후 30일 미만에 복구할 수 있다. 계정을 삭제하면 보관된 카드와 수입도 제거된다.

## 접수 API

회원이 접근할 수 있는 가계부에서 `GET /ledgers/{ledger_id}/recovery-requests/deleted-items?target_type=payment_method`를 호출한다. 유형은 `transaction`, `payment_method`, `income_record`, `income_plan`이다. 응답의 각 항목은 `id`, `label`, `deleted_at`, `record_date`, `amount_cents`를 가진다. 카드는 신청자 소유만 반환하며 카드의 `record_date`와 `amount_cents`는 null이다.

`POST /ledgers/{ledger_id}/recovery-requests`에 선택한 항목과 대략적인 삭제일을 보낸다. 날짜는 `deleted_at`을 앱 시간대로 표시해 미리 채울 수 있다. 메모인 `details`는 선택이다.

```json
{
  "target_type": "payment_method",
  "target_id": "00000000-0000-0000-0000-000000000001",
  "approx_deleted_on": "2026-11-28"
}
```

성공하면 201과 `id`, `status`가 `pending`인 접수증, `created_at`을 반환한다. 로그인 필요는 401, 가계부 접근 권한이 없거나 선택할 수 없는 삭제 항목은 404, 새 요청에서 필수 필드가 비어 있으면 422다. 이전 거래 복구 폼은 `target_type`과 `target_id`를 생략하고 날짜 또는 메모를 보내는 기존 계약을 사용한다.

## 운영자 처리

담당자가 제한된 운영용 Supabase SQL Editor에서 대기 건을 확인한다. 사용자 이메일은 신청자의 인증 UUID로 조회한다.

```sql
SELECT r.id, r.target_type, r.target_id, r.ledger_id, r.approx_deleted_on,
       r.details, r.created_at, u.email
FROM public.recovery_requests AS r
JOIN auth.users AS u ON u.id = r.user_id
WHERE r.status = 'pending'
ORDER BY r.created_at;
```

무료 회원에게 활성 신용카드가 이미 2장 있으면 신용카드 복구는 `409 CREDIT_CARD_LIMIT_REACHED`로 거부되고 문의는 대기 상태로 남는다. 활성 신용카드 한 장을 보관한 뒤 같은 문의를 다시 처리할 수 있다.

대상이 지정된 문의는 EC2의 `~/spendTracker/backend`에서 `--restore-requested`로 처리한다. 운영 명령은 신청자가 소유한 카드 또는 해당 가계부 데이터인지 다시 확인하고 복구와 요청 상태 변경을 함께 저장한다. 예정 회차에 이미 기록이 있거나 다시 확인을 기다리는 상태면 실제 수입 복구를 409로 거부하고 문의는 대기 상태로 유지한다.

```sh
sudo docker compose exec -T api python -m app.recovery_requests.resolve REQUEST_UUID --restore-requested
sudo docker compose exec -T api python -m app.recovery_requests.resolve REQUEST_UUID --close
```

이전 거래 문의의 `target_id`는 null이다. 아래처럼 후보를 확인한 뒤 `--restore TRANSACTION_UUID`를 사용한다.

```sql
SELECT t.id, t.deleted_at, t.transacted_at, t.merchant, t.total_cents, m.name AS payment_method
FROM public.recovery_requests AS r
JOIN public.transactions AS t ON t.ledger_id = r.ledger_id
JOIN public.payment_methods AS m ON m.id = t.payment_method_id
WHERE r.id = '<REQUEST_UUID>' AND r.status = 'pending'
  AND r.target_type = 'transaction' AND r.target_id IS NULL
  AND t.deleted_at > now() - interval '30 days'
ORDER BY t.deleted_at DESC;
```

배포 전에 `7ef4cc68d921`을 적용한다. 운영에서 기존 수입 정리 명령을 별도로 등록했다면 배포 전에 중지한다. 거래 만료 정리는 기존 절차를 사용한다.
