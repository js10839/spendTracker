# 삭제한 거래 복구 문의

회원이 Profile에서 대략적인 삭제일 또는 가게·금액·카드 등 단서를 제출하면 FastAPI가 접수증을 반환한다. 회원 토큰으로 `POST /ledgers/{ledger_id}/recovery-requests`에 `{"approx_deleted_on":"2026-11-28","details":"Costco, about $86"}`을 보낸다. 둘 중 하나는 생략할 수 있다. 성공은 201과 `id`, `status: pending`, `created_at`이다. 로그인 필요는 401, 접근할 수 없는 가계부는 404, 두 단서가 모두 비었으면 422다. 접수만으로 거래가 복원되거나 30일 기한이 연장되지는 않는다.

## 운영자 처리

담당자가 제한된 운영용 Supabase SQL Editor에서 대기 건을 확인한다. 사용자 이메일은 신청자의 인증 UUID로 조회한다. 회신 담당자·확인 주기는 팀에서 지정한다.

```sql
SELECT r.id, r.ledger_id, r.approx_deleted_on, r.details, r.created_at, u.email
FROM public.recovery_requests AS r
JOIN auth.users AS u ON u.id = r.user_id
WHERE r.status = 'pending'
ORDER BY r.created_at;
```

해당 문의 ID를 아래에 넣어서 그 가계부 안에서 후보를 확인한다. 날짜는 사용자 기억에 따른 참고값이다. 후보가 여럿이면 신청자의 계정 이메일로 단서를 더 받아 거래를 특정한다.

```sql
SELECT t.id, t.deleted_at, t.transacted_at, t.merchant, t.total_cents, m.name AS payment_method
FROM public.recovery_requests AS r
JOIN public.transactions AS t ON t.ledger_id = r.ledger_id
JOIN public.payment_methods AS m ON m.id = t.payment_method_id
WHERE r.id = '<REQUEST_UUID>' AND r.status = 'pending'
  AND t.deleted_at > now() - interval '30 days'
ORDER BY t.deleted_at DESC;
```

EC2의 `~/spendTracker/backend`에서 확인한 UUID를 사용한다. 성공한 복원은 거래와 기존 품목을 보이게 하고 문의를 `restored`로 변경한다. 다른 가계부·이미 복원된 거래·만료된 거래를 선택하면 문의는 `pending`으로 남는다. 복구 불가 또는 요청 철회는 담당자가 확인한 후 `--close`로 마무리한다. 결과는 담당자가 계정 이메일로 안내한다.

```sh
sudo docker compose exec -T api python -m app.recovery_requests.resolve REQUEST_UUID --restore TRANSACTION_UUID
# 복원 없이 문의만 종결할 때
sudo docker compose exec -T api python -m app.recovery_requests.resolve REQUEST_UUID --close
```

배포 시 API 이미지의 새 마이그레이션을 먼저 적용한다. 이전 버전으로 DB를 downgrade하면 접수 내역이 제거된다.
