# Dadali — AWS Infrastructure & Deployment

> 작성 기준: 2026-12-01 · 미국 동부(Ohio) · Render → AWS EC2 백엔드 이전 기록 및 운영 Runbook

## 0. 한눈에 보는 결론

Dadali의 FastAPI 백엔드를 Docker 이미지로 패키징하고, AWS EC2에 Nginx와 함께 배포했다. 데이터베이스와 사용자 인증은 기존 Supabase를 유지한다. AWS RDS는 생성 및 연결을 검증했지만 비용과 이전 복잡도를 고려해 사용하지 않기로 결정했다. 향후 GCP로 서버만 이전할 수 있도록 애플리케이션과 인프라를 분리한다.

**현재 상태:** AWS 배포, HTTPS, 인증서 갱신 모의 테스트, Nginx 요청 제한, Supabase DB 연결 검증 완료. Flutter의 실제 요청도 EC2에 도달했지만 사용자 bootstrap 500 오류는 아직 해결되지 않았다. Render 종료 여부와 RDS 삭제 완료 여부도 확인이 필요하다.

| 항목 | 구성 |
|---|---|
| API endpoint | `https://api.dadali.app` |
| Compute | EC2 `t3.micro`, Amazon Linux 2023, `us-east-2` |
| Public IPv4 | Elastic IP `3.136.46.169` |
| SSH user | `ec2-user` |
| Repository | `js10839/spendTracker`, 배포 브랜치 `main` |
| Deployment path | `/home/ec2-user/spendTracker/backend` |
| Runtime | Docker Engine 25.0.14 / Compose 2.39.4 / Buildx 0.12.2 (구축 당시) |
| Application | FastAPI, Uvicorn, Python 3.12 컨테이너 |
| Reverse proxy | Nginx (`nginx:stable-alpine`) |
| Database / Auth | Supabase PostgreSQL / Supabase Auth |
| TLS / DNS | Let's Encrypt, Certbot, Cloudflare DNS only |

## 1. 전체 아키텍처와 요청 흐름

```mermaid
flowchart TB
    U[Flutter App]
    DNS[Cloudflare DNS only]
    SG[Security Group: TCP 80 / 443]
    EIP[Elastic IP: 3.136.46.169]
    subgraph EC2[EC2 - Amazon Linux 2023]
        subgraph COMPOSE[Docker Compose]
            N[Nginx: TLS / rate limit / body limit]
            A[FastAPI + Uvicorn: api:8000]
            N -->|Internal HTTP| A
        end
        C[Certbot + systemd timer]
        C -->|Renew and reload| N
    end
    subgraph SUPA[Supabase]
        AUTH[Auth]
        DB[(PostgreSQL)]
    end
    U -.->|DNS lookup| DNS
    DNS -.->|Returns IPv4| U
    U -->|HTTPS| EIP --> SG --> N
    U <-->|Login / token| AUTH
    A -.->|JWKS and auth operations| AUTH
    A <-->|SQL| DB
    A -->|Receipt parsing| AI[OpenAI API]
```

DNS only는 Cloudflare가 요청을 중계하지 않고 IP를 알려준다는 의미다. HTTPS 요청은 EC2로 직접 들어온다. Security Group은 네트워크 수준에서 허용 포트와 소스를 제한하며, Nginx는 EC2 내부에서 HTTP 수준의 처리를 수행한다. FastAPI가 사용자 인증 및 접근 권한, 서비스 로직을 책임진다.

### 기술별 역할

| 구성 요소 | 하는 일 | 비유 |
|---|---|---|
| EC2 | CPU, RAM을 가진 가상 컴퓨터를 제공 | 건물 |
| Amazon Linux | VM의 운영체제 | 건물 기반 시설 |
| EBS | 운영체제, Docker 이미지, 코드와 로그 저장 | 디스크 |
| Security Group | 네트워크 방화벽 | 건물 정문 |
| Docker image | 코드, Python 런타임, 라이브러리를 패키징 | 사무실 설계도 |
| Docker container | 이미지를 실행하는 격리된 프로세스 | 운영 중인 사무실 |
| Docker Compose | API와 Nginx의 실행, 네트워크, 마운트 관리 | 운영 관리자 |
| Nginx | HTTPS 종료, Reverse Proxy, 요청 제한 | 안내 데스크 |
| FastAPI | 실제 비즈니스 로직 | 직원 |
| Supabase | 데이터 저장과 인증 | 자료 보관소 및 신원 확인 |
| GitHub | 코드 원본과 변경 이력 | 설계도 보관소 |
| Certbot | TLS 인증서 발급 및 갱신 | 보안 인증 관리 |

### 영수증 파싱 요청 예시

1. Flutter가 Supabase Auth에서 발급받은 JWT와 이미지를 HTTPS로 API에 전송한다.
2. AWS Security Group이 443번 포트로 들어오는 네트워크 연결을 허용한다.
3. Nginx가 TLS를 처리하고 요청 크기와 IP별 호출 제한을 검사한다.
4. 허용된 요청은 Docker 내부 네트워크의 `api:8000`으로 전달한다.
5. FastAPI가 인증, 입력 검증, 서비스 로직을 처리하고 필요한 경우 OpenAI 또는 PostgreSQL을 호출한다.
6. 응답은 Nginx를 거쳐 Flutter로 돌아간다.

## 2. 의사결정 기록 (Architecture Decisions)

| 결정 | 이유 | Trade-off |
|---|---|---|
| Render 대신 EC2 | 운영 환경 및 Nginx 정책에 대한 제어권 확보, 클라우드 실습 | OS, TLS, 배포, 보안을 직접 관리 |
| Ohio 리전 유지 | 계정의 초기 리전에서 구축 진행 | Supabase 실제 리전과의 지연 측정 필요 |
| Amazon Linux 유지 | 이미 생성한 VM을 재사용 | 기존 Ubuntu 문서의 설치 명령을 수정해야 함 |
| Docker Compose | 기존 Dockerfile, Nginx 설정 재사용, 환경 재현성과 이동성 | 컨테이너 이미지와 호스트 업데이트 필요 |
| Nginx 앞단 | TLS, 요청 크기 제한, IP별 rate limiting | 모든 공격 및 인증을 대신 처리하지는 않음 |
| Elastic IP + 자체 도메인 | VM 주소 변경과 앱 API 주소 분리 | 공인 IPv4 비용 발생 |
| Cloudflare DNS only | Nginx에서 실제 접속 IP로 제한 적용 | Cloudflare 프록시의 WAF/CDN 보호는 받지 않음 |
| Supabase DB/Auth 유지 | 비용 절감, 기존 FK 및 인증 관계 유지 | 외부 DB 네트워크 및 Supabase 한도 의존 |
| RDS 미사용 | 별도 DB 비용과 동기화 부담 회피 | AWS VPC 내부 DB의 이점은 미사용 |
| GCP 이전 가능성 유지 | 특정 클라우드에 대한 의존 최소화 | VM/네트워크/인증서 운영 설정은 다시 구성 필요 |

## 3. 실제 구축 이력 (Chronology)

### 3.1 AWS 콘솔, 리전, EC2

프로젝트 기반 AWS 콘솔에서 리전 선택 메뉴를 찾기 어려웠다. URL과 콘솔에서 `us-east-2`를 확인하고 그대로 구축했다. 자유로운 리전 변경을 위해 유료 전환하지 않았다. 계정 정책의 세부 제한은 재사용 시 AWS Settings에서 확인한다.

EC2 `dadali`를 생성했다. Amazon Linux 2023, t3.micro, SSH 키 `dadali.pem`을 사용했다. 기존 문서는 Ubuntu 24.04였으므로 `apt` 대신 `dnf`, 사용자 `ubuntu` 대신 `ec2-user`를 사용했다.

### 3.2 Security Group

`launch-wizard-2`의 인바운드 규칙을 수정했다. EC2 인스턴스의 보안 그룹 변경 메뉴는 연결된 그룹을 교체하는 곳이므로, 실제 규칙은 EC2 → Network & Security → Security Groups → 해당 그룹 → Edit inbound rules에서 수정한다.

| 포트 | 소스 | 최종 권장 설정 |
|---|---|---|
| 22 SSH | 관리자 공인 IPv4/32 | 필요 |
| 80 HTTP | `0.0.0.0/0` | ACME 검증 및 HTTPS 리다이렉트 |
| 443 HTTPS | `0.0.0.0/0` | 외부 API |
| 8000 | 없음 | 초기 테스트용 규칙을 추가했으나 제거 권장. 실제 제거 여부 미확인 |
| 5432 | 없음 | EC2 인바운드에서 열 필요 없음 |

기본 아웃바운드는 Supabase 및 외부 API에 접근할 수 있도록 유지한다. EC2와 RDS 자동 연결 시 생성했던 추가 SG(`ec2-rds-1`, `rds-ec2-1`)는 RDS 삭제 완료 후 참조 여부를 확인하고 불필요할 때만 정리한다.

### 3.3 Aurora / RDS 실험과 중단

처음 Aurora PostgreSQL Serverless를 생성했는데 일반적인 VPC 연결 방식과 달라 DB 연결 설정에 혼선이 있었다. 이후 일반 RDS PostgreSQL로 교체해 동일 VPC와 EC2 자동 연결 기능을 사용했다. 실제 연결 테스트 결과는 다음과 같다.

- RDS `dadali`, `db.t4g.micro`, 20 GiB, Single-AZ, private access.
- EC2에서 `postgresql17` 클라이언트 설치, PostgreSQL 18.3 서버 연결 성공.
- TLS 1.3 연결 성공 (`sslmode=require`, 서버 인증서 검증까지 한 것은 아님).
- PostgreSQL 내부 `dadali` 데이터베이스 생성 후 `SELECT current_database()` 확인.
- 앱 전용 role 생성은 안내했지만 실행 결과는 확인되지 않았다.
- 서비스 데이터를 이관하지 않았고 EC2의 FastAPI는 Supabase DB를 사용했다.
- 비용 절감을 위해 RDS 삭제 진행 중이라고 확인했다. 삭제 완료 및 백업/스냅샷 잔존 여부는 콘솔에서 확인 필요.

이전할 경우 `public.users`와 `auth.users` 같은 cross-schema FK를 다른 PostgreSQL 인스턴스에 그대로 유지할 수 없으므로 별도 사용자 동기화 및 권한 설계가 필요하다.

### 3.4 SSH, Docker, GitHub, 환경 변수

SSH 접속 성공 후 Git과 Docker를 설치했다. Compose 플러그인은 별도 설치했고 Docker daemon을 시작했다. Mac의 Docker Desktop과 EC2 Docker Engine은 별개다.

EC2 clone 당시 배포 문서는 있었지만 Dockerfile/Compose가 누락됐다. 로컬에서 Push하지 않았던 배포 파일을 커밋하고 main에 반영한 뒤 EC2에서 pull하여 해결했다.

Render의 DB_URL, SUPABASE_URL, SUPABASE_SECRET_KEY, OPENAI_API_KEY, BANKDAY_KEY를 EC2 `.env`에 설정했다. Render 전용 PYTHON_VERSION은 Dockerfile이 런타임을 정의하므로 옮기지 않았다. 실제 비밀값은 문서와 Git에 남기지 않는다.

### 3.5 Alembic migration 불일치

```mermaid
flowchart LR
    A[e60dcaf31b72 - main head] --> B[8573dd84a5e3 - receipt categories]
    B --> C[Supabase DB recorded revision]
    B -.->|Initially absent in main| D[EC2 image: cannot locate revision]
    E[Commit 6e5e386 on fix branch] -->|Restore migration file only| F[main + rebuilt image]
    F --> G[heads = current = 8573dd84a5e3]
```

DB의 현재 revision은 `8573dd84a5e3`였고 EC2의 head는 `e60dcaf31b72`였다. `git log --all -S8573dd84a5e3 -- alembic/`으로 다른 브랜치 `fix/receipt-categories-calendar-tests`의 커밋 `6e5e386`에 누락 파일이 있는 것을 찾았다. 실제 파일에서 부모 revision이 `e60dcaf31b72`임을 확인했다. Grocery, Education, Drinks, Smoking을 추가하는 migration이었다.

로컬에서 해당 파일 하나만 `git restore --source=6e5e386 -- alembic/versions/8573dd84a5e3_add_missing_receipt_categories.py`로 복구했다. 로컬 `uv run alembic heads` 확인 후 해당 파일만 커밋/Push, main Merge, EC2 pull/rebuild를 수행했다. 두 Alembic 명령 모두 `8573dd84a5e3 (head)`가 반환되었다. 기존 DB에 upgrade나 stamp를 수행하지 않았다. Revision 일치는 전체 DB 스키마 일치를 보장하지 않는다.

### 3.6 네트워크, DNS, HTTPS

HTTP 내부 health check 성공 후 Elastic IP를 하나 할당하여 기존 EC2에 연결했다. 기존 공인 IP `18.217.95.217`에서 `3.136.46.169`로 바뀌었다. SSH timeout이 발생했지만 외부 HTTP는 정상이라 SSH 접근 문제로 범위를 좁혔다. 현재 관리자 IP 확인 및 SSH 규칙 점검 후 새 IP로 접속 성공했다. 기존 ED25519 fingerprint도 일치했다. 정확한 timeout 원인은 별도 로그로 확정하지 않았다.

Cloudflare에서 `api` A 레코드를 Elastic IP로 설정했다. Proxy status DNS only, TTL Auto. IPv4만 운영할 경우 AAAA 레코드를 추가하지 않는다. Certbot webroot 방식으로 TLS 인증서를 발급했고, `NGINX_MODE=https`를 적용하는 배포 흐름을 진행했다. 이후 실제 HTTPS 요청 성공 및 갱신 dry-run 성공이 확인되었다.

## 4. 재현 가능한 설치 및 배포 Runbook (Amazon Linux 2023)

이 절은 초기 구축 또는 새 VM에 적용하는 명령이다. 이미 운영 중인 EC2에서 전체를 다시 실행할 필요는 없다. 기존 `nginx-deployment.md`는 Ubuntu 24.04용 원본 절차이며 이 문서는 실제 사용한 Amazon Linux 환경에 맞춘 통합 기록이다.

### 4.1 Mac — SSH 접속

```bash
chmod 400 ~/Downloads/dadali.pem
TERM=xterm-256color ssh -o ServerAliveInterval=60 -o ServerAliveCountMax=3 -i ~/Downloads/dadali.pem ec2-user@3.136.46.169
```

Ghostty의 `xterm-ghostty`를 원격 VM이 인식하지 못해 nano가 실행되지 않았으므로 TERM을 지정한다. 접속 전 호스트 키를 신뢰할 수 있는 기존 기록과 비교한다. Post-quantum KEX 미사용 경고는 접속 실패는 아니지만 향후 OpenSSH 보안 업데이트를 검토한다.

### 4.2 EC2 — Docker runtime

```bash
sudo dnf install -y git docker
sudo systemctl enable --now docker
sudo mkdir -p /usr/local/lib/docker/cli-plugins
sudo curl -fSL https://github.com/docker/compose/releases/download/v2.39.4/docker-compose-linux-$(uname -m) -o /usr/local/lib/docker/cli-plugins/docker-compose
sudo chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
git --version
sudo docker --version
sudo docker compose version
sudo docker buildx version
systemctl is-active docker
systemctl is-enabled docker
```

위 Compose 버전은 구축 당시 사용한 버전이다. 새 구축 시 지원되는 버전, 다운로드 출처/체크섬 및 Engine/Buildx 호환성을 다시 확인한다. 수동 설치 플러그인은 자동 업데이트되지 않는다. 호스트 Python 3.9는 변경하지 않는다. API Python은 이미지 안에서 실행한다.

### 4.3 EC2 — 코드 및 비밀값

```bash
cd ~
git clone https://github.com/js10839/spendTracker.git
cd spendTracker/backend
(umask 077 && cp -n .env.example .env)
export TERM=xterm-256color
nano .env
chmod 600 .env
git check-ignore .env
sudo install -d -m 0755 /var/www/spendtracker-acme
sudo docker compose config --quiet
```

기존 Render에서 실제 값을 옮기되 `DB_URL`과 `SUPABASE_URL`이 같은 Supabase 프로젝트인지 확인한다. URL 비밀번호의 특수문자는 URL 인코딩한다. Compose 보간이 필요한 경우 dotenv의 리터럴 표기법을 사용한다. 초기 HTTP 실행 시 NGINX_MODE를 설정하지 않는다. `.dockerignore`가 `.env`를 이미지에 포함하지 않는지도 확인한다. 비공개 저장소라면 읽기 전용 Deploy Key 등 적절한 권한을 구성한다.

### 4.4 EC2 — 빌드 및 DB revision 확인

```bash
sudo docker compose build --pull api
sudo docker compose pull nginx
sudo docker compose run --rm --no-deps api alembic heads
sudo docker compose run --rm --no-deps api alembic current
```

두 revision이 다르면 DB를 수정하기 전에 Git 이력과 migration chain, 스키마 및 기존 앱 호환성을 검토한다. 정상적으로 뒤처진 DB에만 백업 및 변경 검토 후 `alembic upgrade head`를 적용한다. 누락 migration을 `stamp head`로 덮지 않는다.

```bash
sudo docker compose up -d --wait
sudo docker compose ps
sudo docker compose exec -T nginx nginx -t
curl -fsS http://127.0.0.1/health/live
```

초기 HTTP 단계에서 실행한다. 8000은 외부에 publish하지 않고 Nginx가 내부 `api:8000`으로 연결한다.

### 4.5 Elastic IP와 DNS

AWS EC2 → Elastic IPs → Allocate → Associate → 기존 Dadali 인스턴스의 기본 private IP를 선택한다. IP를 변경하면 기존 SSH 세션이 끊길 수 있다. Cloudflare DNS에 다음 레코드를 추가한다.

| Type | Name | Value | Proxy status | TTL |
|---|---|---|---|---|
| A | api | 3.136.46.169 | DNS only | Auto |

Mac에서 `dig +short api.dadali.app`로 확인하고 HTTP health check를 수행한다. .app 브라우저는 HSTS로 HTTPS를 강제하므로 최초 HTTP 검증은 curl을 사용한다.

### 4.6 Certbot 및 HTTPS

```bash
sudo dnf install -y certbot
sudo certbot certonly --webroot -w /var/www/spendtracker-acme \
  --cert-name spendtracker-api -d api.dadali.app
sudo env NGINX_MODE=https docker compose run --rm --no-deps nginx nginx -t
```

성공하면 `.env`에 `NGINX_MODE=https` 추가 후 다음을 실행한다.

```bash
sudo docker compose up -d --no-deps --force-recreate nginx
sudo docker compose exec -T nginx nginx -t
curl -sSI http://api.dadali.app/health/live
curl -fsS https://api.dadali.app/health/live
```

HTTP 308 리다이렉트가 기대 동작이며 실제 응답은 추가 확인 항목이다. HTTPS 요청 성공은 실제 정책 테스트로 확인되었다. 포트 80의 ACME challenge 경로는 유지한다.

### 4.7 인증서 자동 갱신

```bash
sudo install -d /etc/letsencrypt/renewal-hooks/deploy
sudo tee /etc/letsencrypt/renewal-hooks/deploy/spendtracker-nginx >/dev/null <<'HOOK'
#!/bin/sh
set -eu
[ "$RENEWED_LINEAGE" = /etc/letsencrypt/live/spendtracker-api ] || exit 0
id=$(/usr/bin/docker ps -q --filter label=com.docker.compose.project=spendtracker --filter label=com.docker.compose.service=nginx)
/usr/bin/docker exec "$id" nginx -t
/usr/bin/docker exec "$id" nginx -s reload
HOOK
sudo chmod 0755 /etc/letsencrypt/renewal-hooks/deploy/spendtracker-nginx
sudo systemctl enable --now certbot-renew.timer
systemctl list-timers --no-pager certbot-renew.timer
sudo certbot renew --cert-name spendtracker-api --dry-run --run-deploy-hooks
```

Amazon Linux에서는 실제 확인된 `certbot-renew.timer`를 사용한다. Ubuntu 원본 문서의 `certbot.timer`와 다르다. Dry-run 성공 및 Nginx reload 로그를 확인했다. `error output` 표시는 nginx의 stderr 출력에 의해 발생한 것으로 보이며 실제 갱신 모의 테스트는 성공했다. 실제 만료 시점의 갱신 성공까지 확인된 것은 아니다.

## 5. 검증 결과 및 남은 이슈

| 테스트 | 결과 | 판단 |
|---|---|---|
| SSH / EC2 Docker | 성공 | 원격 관리 가능 |
| Supabase DB / Alembic | 8573dd84a5e3 양쪽 일치 | 연결 및 migration 기록 확인 |
| FastAPI / Nginx | 컨테이너 실행 | API healthy |
| 내부 HTTP 및 Elastic IP 외부 HTTP | status ok | 기본 라우팅 성공 |
| DNS 및 HTTPS | 성공 | 실제 HTTPS 정책 요청 도달 |
| Certbot dry-run + hook | 성공 | 갱신 경로와 reload 모의 검증 |
| 12 MiB 업로드 | 413 | Nginx multipart 전체 11 MiB 제한 |
| 파일 없는 POST 6회 | 422, 422, 422, 422, 422, 429 | 요청 제한 동작 |
| 토큰 없는 `/users/me` | 401, Bearer | 비인증 접근 거절 |
| Flutter에서 bootstrap | 500 | FK 오류, 앱 전환 완료 아님 |
| 실제 재부팅 후 복구 / HTTP 308 / Retry-After | 확인 필요 | 원본 배포 문서의 기대 동작 |
| RDS 삭제 / Render 종료 | 확인 필요 | 중복 비용 방지 |

### 5.1 Nginx 정책 재검증 (AI 호출 없음)

```bash
BASE_URL=https://api.dadali.app
probe_file=$(mktemp)
truncate -s 12M "$probe_file"
curl -sS -i -F "file=@$probe_file" "$BASE_URL/receipts/parse"
rm -- "$probe_file"
```

Nginx는 multipart 전체 11 MiB를 허용하며 FastAPI는 이미지 자체를 10 MiB로 제한하도록 기존 배포 문서에 명시되어 있다. 실제 12 MiB 요청은 413으로 거부되었다.

```bash
for attempt in 1 2 3 4 5; do
  curl -sS -o /dev/null -w '%{http_code}\n' -X POST "$BASE_URL/receipts/parse"
done
curl -sS -i -X POST "$BASE_URL/receipts/parse/?probe=1"
curl -fsS "$BASE_URL/health/live"
```

최근 60초 동안 요청이 없었던 테스트 IP에서 처음 5개가 12초 안에 끝날 때 422 다섯 번, 여섯 번째 429 및 Retry-After: 12가 기대된다. 실제 배포에서는 동일 경로에 6회 요청하여 422 다섯 번 및 429를 확인했다. 슬래시/쿼리 공유 한도 및 Retry-After 헤더는 재검증 대상이다. 실제 사용자와 같은 공인 IP에서 반복 실행하지 않는다.

### 5.2 현재 blocker — Bootstrap Foreign Key Violation

Flutter의 API_BASE_URL 변경 후 요청은 EC2에 도달했지만 `POST /users/me/bootstrap`에서 500이 발생했다. 로그는 `users_id_fkey` 위반으로 사용자의 INSERT가 실패했다고 보고한다. `app/users/router.py` → `bootstrap_user` → `user_repo.add_user` → `db.flush()`에서 발생했다.

추정 구조: `public.users.id` → `auth.users.id`. 실제 FK 대상과 부모 row를 먼저 확인해야 한다. Flutter, FastAPI의 SUPABASE_URL 및 DB_URL이 동일 프로젝트인지 확인하며 DB 비밀번호와 JWT는 로그/문서에 남기지 않는다.

Supabase SQL Editor에서 읽기 전용으로 확인한다. `<USER_UUID>`는 오류가 난 테스트 사용자 ID로 교체한다.

```sql
SELECT id, created_at FROM auth.users WHERE id = '<USER_UUID>';
SELECT id FROM public.users WHERE id = '<USER_UUID>';
SELECT conrelid::regclass AS source_table,
       confrelid::regclass AS referenced_table,
       pg_get_constraintdef(oid) AS definition
FROM pg_constraint WHERE conname = 'users_id_fkey';
```

가능한 원인은 삭제된 사용자 세션, 서로 다른 Supabase 프로젝트, 실제 FK 정의 또는 bootstrap 로직 문제다. 아직 확정되지 않았다. FK 제거나 임의 user INSERT, migration stamp를 해결책으로 사용하지 않는다. 기존 Render는 정상 전환 검증까지 유지한다.

## 6. 일상 운영 Runbook

### 6.1 Mac은 꺼도 되는가?

`docker compose up -d`는 EC2에서 detached mode로 실행한다. Mac 터미널, VS Code, Mac Docker Desktop, SSH 세션과 독립적으로 실행된다. EC2 자체 또는 EC2 Docker Engine을 종료하면 API는 중단된다. Compose의 restart 정책과 Docker systemd 자동 시작으로 재부팅 복구를 의도했지만 실제 재부팅 검증은 아직 하지 않았다.

```bash
cd ~/spendTracker/backend
sudo docker compose ps
sudo docker compose logs --tail 100 api nginx
sudo docker compose logs -f api nginx
```

실시간 로그 종료는 Ctrl+C, SSH 종료는 `exit`. 로그에는 사용자 식별 정보가 포함될 수 있으므로 공유 전에 마스킹한다.

### 6.2 코드 업데이트 배포

로컬에서 테스트 후 main에 Merge하고, EC2에서 다음을 수행한다.

```bash
cd ~/spendTracker/backend
git pull --ff-only
sudo docker compose config --quiet
sudo docker compose build --pull api
sudo docker compose pull nginx
sudo docker compose run --rm --no-deps api alembic heads
sudo docker compose run --rm --no-deps api alembic current
```

Revision, 변경 사항, DB 호환성을 확인하고 다음 단계로 진행한다. 이전 이미지/커밋의 rollback 경로를 유지한다.

```bash
sudo docker compose run --rm --no-deps nginx nginx -t
sudo docker compose up -d --force-recreate --wait
sudo docker compose exec -T nginx nginx -t
sudo docker compose ps
curl -fsS https://api.dadali.app/health/live
```

추후 GitHub Actions와 안전한 배포 인증을 이용해 자동화할 수 있다. 현재 자동 배포는 구성했다고 확인되지 않았다. t3.micro의 RAM이 1 GiB이므로 `free -h`, `df -h`, `sudo docker stats --no-stream`으로 메모리, 디스크, CPU를 확인한다. OS/이미지 패치, 로그 로테이션, EBS 및 DB 백업, AWS Budgets를 검토한다. Budget 알림은 강제 사용량 제한이 아니다.

## 7. 비용 분석 (2026-12-01 기준, USD)

월 730시간, Linux 온디맨드, EC2 EBS gp3 20 GiB 가정, 공인 IPv4 1개, RDS Single-AZ gp3 20 GiB, 무료 크레딧 전 정상 요금 기준이다. EC2 실제 EBS 용량, Supabase 플랜, AWS 크레딧 잔액은 미확인이다.

| 항목 | 계산 | 월 비용 |
|---|---|---:|
| EC2 t3.micro | 730 × $0.0104 | $7.59 |
| EBS gp3 | 20 × $0.08 | $1.60 |
| 공인 IPv4 | 730 × $0.005 | $3.65 |
| AWS 공통 합계 | 위 3개 | $12.84 |
| RDS db.t4g.micro | 730 × $0.016 | $11.68 |
| RDS gp3 | 20 × $0.115 | $2.30 |
| RDS 추가 합계 | 인스턴스 + 스토리지 | $13.98 |

RDS의 $0.016/hr은 Ohio 가격 비교 자료를 기반으로 한 추정이다. 기존 생성 과정에서 제시된 $0.019/hr을 적용하면 RDS는 $16.17/월, EC2와의 합계는 $29.01/월이 된다. 재생성 시 공식 계산기 및 실제 콘솔 예상 단가로 확인한다.

| 시나리오 | 월간 | 연간 (월 반올림 × 12) |
|---|---:|---:|
| EC2 + Supabase Free DB/Auth | **$12.84** | **$154.08** |
| EC2 + RDS + Supabase Free Auth | $26.82 | $321.84 |
| EC2 + Supabase Pro DB/Auth | $37.84 | $454.08 |
| EC2 + RDS + Supabase Pro Auth | $51.82 | $621.84 |
| GCP e2-micro + Supabase Free (무료 등급 충족) | 약 $3.65 | 약 $43.80 |
| GCP e2-micro + Supabase Pro (무료 등급 충족) | 약 $28.65 | 약 $343.80 |

```mermaid
xychart-beta
    title Monthly baseline infrastructure cost USD
    x-axis [AWS-Supa-Free, AWS-RDS-Free, AWS-Supa-Pro, AWS-RDS-Pro, GCP-Supa-Free, GCP-Supa-Pro]
    y-axis USD 0 --> 60
    bar [12.84, 26.82, 37.84, 51.82, 3.65, 28.65]
```

RDS 미사용으로 동일 Supabase 플랜 기준 월 $13.98, 연 $167.76 절감 추정. Supabase Free 기준 전체 기본 비용 약 52% 절감. Supabase Pro는 $25부터이며 1개 Micro 프로젝트 기준 기본 compute 크레딧이 포함된다. Free는 DB 500 MB, Pro는 기본 디스크 8 GB와 일일 백업 7일 보관을 제공한다. 자세한 사용량 한도와 휴면 정책은 요금표를 확인한다.

OpenAI, Bankday, 도메인 갱신, Render 중복 운영, 초과 egress, 추가 CPU credit, 백업/스냅샷, 로그 및 모니터링, 세금은 제외했다. AWS 100GB 인터넷 송신 무료 한도는 계정 전체 적용 조건을 확인한다. RDS의 추가 백업 및 cross-AZ 트래픽도 과금될 수 있다.

### AWS 무료 크레딧

$200 잔액을 가정하면 EC2 단독 AWS 비용 6개월분은 $77.04, RDS 포함 시 $160.92이다. 크레딧만 산술적으로 보면 15.6개월과 7.5개월에 해당하지만 Free 계정은 최대 6개월 또는 크레딧 소진 중 빠른 시점에 종료된다. 유료 전환 또는 다른 서비스 이전을 제때 준비한다. 실제 잔액/만료일은 Billing에서 확인한다. Supabase와 외부 API는 AWS 크레딧 적용 대상이 아니다.

## 8. Cloud Portability & Future Migration Strategy — GCP

현재 AWS는 VM 호스팅과 네트워크만 담당한다. FastAPI/Nginx 이미지와 Compose, 데이터베이스, 인증, 도메인을 AWS에서 분리해 놓았기 때문에 GCP 이전 시 DB 데이터 이관이나 앱 API 주소 변경을 피할 수 있다. 단, 완전한 무종속 구조는 아니다. 호스트 설치, 방화벽, IP, TLS, 모니터링, 비밀값 배치는 클라우드별로 다시 구성한다.

```mermaid
flowchart LR
    A[Flutter: api.dadali.app] -->|DNS lookup| DNS[Cloudflare DNS]
    DNS -.->|Current A record| AWS[EC2: Nginx + FastAPI]
    DNS -.->|Future A record| GCP[Compute Engine: same Compose]
    AWS --> S[(Supabase DB and Auth)]
    GCP --> S
```

| AWS | GCP | 이전할 내용 |
|---|---|---|
| EC2 | Compute Engine | VM과 OS 구성 |
| EBS | Persistent Disk | 디스크 용량/유형 |
| Elastic IP | Static External IP | 신규 고정 IP |
| Security Group | VPC firewall rules | TCP 22/80/443 접근 정책 |
| CloudWatch | Cloud Monitoring | 필요 시 모니터링 구성 |
| Docker Compose/Nginx/FastAPI | 동일 | 이미지와 배포 코드 재사용 |
| Certbot | Certbot | 인증서 및 갱신 타이머 |
| Supabase | Supabase | 동일 프로젝트 유지 |
| Cloudflare | Cloudflare | A 레코드 변경 |

### 8.1 Compute Engine 비용과 조건

GCP Free Tier는 `us-west1`, `us-central1`, `us-east1` 중 적격 non-preemptible e2-micro VM의 월 전체 시간 및 30 GB-month Standard Persistent Disk를 지원한다. VM과 디스크가 무료 한도 안에 있고 공인 IPv4 한 개가 연결된 경우 $0.005/hr × 730 ≈ $3.65/월이다(공인 IPv4 월 1시간 무료 한도 무시한 반올림 추정). Google Cloud의 전송 요금은 네트워크 티어와 목적지에 따라 달라지므로 따로 확인한다. Compute Engine 무료 등급 안내에는 북미발 적격 목적지 송신 월 1GB가 명시되어 있다. e2-micro와 t3.micro는 동일 CPU 성능이 아니다. 1 GiB RAM과 CPU 부하에서 실제 API 빌드 및 처리 성능을 비교한다.

### 8.2 Cloud Run 대안

요청 기반 관리형 컨테이너 플랫폼으로, min instances 0으로 설정하면 유휴 시 scale-to-zero 가능하다. 무료 사용량 내 실행 비용이 0일 수 있지만 Artifact Registry, 네트워크, 도메인 및 부하분산 비용은 별도로 검토한다. 기존 Compose를 그대로 올리는 VM 이전과 다르며 서비스 포트, 시작 방식, TLS 종료, 프록시와 sidecar 구성에 조정이 필요하다. Cold start와 인스턴스별 rate limit, DB connection pool, background 작업도 검토해야 한다.

### 8.3 실제 이전 순서

```mermaid
flowchart TD
    A[Compare actual AWS costs and GCP eligibility] --> B[Create GCP VM and firewall]
    B --> C[Install Docker and deploy same Git revision]
    C --> D[Copy secrets securely and test DB/API]
    D --> E[Verify TLS and plan DNS cutover]
    E --> F[Switch Cloudflare A record]
    F --> G{Production tests pass?}
    G -->|Yes| H[Remove AWS resources after rollback window]
    G -->|No| I[Restore old DNS record and investigate]
```

GCP에서 새 VM을 먼저 구축한다. 실제 DB에 변경 없는 테스트를 수행하고, 인증서를 안전하게 이전하거나 DNS-01 또는 임시 테스트 도메인을 활용해 최종 도메인 TLS 전환을 계획한다. 기존 webroot HTTP-01은 DNS가 새 VM으로 향해야 검증된다. 따라서 DNS를 바꾸기 전에 새 서버의 인증서 준비 방법을 결정한다. TTL과 캐시로 인해 잠시 두 서버가 요청을 받을 수 있으므로 중복 작업과 스키마 호환성을 확인한다. DB/Auth는 기존 Supabase 유지, Flutter URL도 유지한다. 실제 요청 검증 및 롤백 기간 후 기존 EC2/EIP/EBS 등 불필요한 AWS 리소스를 정리한다.

## 9. 앱 전환과 운영 체크리스트

- [x] EC2, SSH, Security Group, Docker, Git 구성
- [x] FastAPI/Nginx 실행, Supabase 연결, Alembic 기록 검증
- [x] Elastic IP, DNS, HTTPS, Certbot timer 및 dry-run
- [x] 413/429/401 정책 테스트
- [x] Flutter API 주소 변경 및 요청 도달 확인
- [ ] `users/me/bootstrap` 500 원인 분석 및 수정
- [ ] 유효한 테스트 회원 토큰으로 `/users/me` 200 확인
- [ ] 로그인, 거래 조회/생성/수정/삭제, 캘린더, 영수증 파싱, 로그아웃/재로그인 검증
- [ ] HTTP 308, Retry-After, 재부팅 복구 확인
- [ ] RDS 삭제 완료 및 잔여 스냅샷/보안 그룹 확인
- [ ] 8000 인바운드 제거 여부 및 SSH IP 제한 확인
- [ ] 기존 Render 주소를 사용하는 앱 빌드 전환 후 Render 종료
- [ ] AWS 비용, 리소스 사용량, 백업, 패치 및 로그 로테이션 점검
- [ ] AWS 크레딧 종료 전 GCP 비용/성능 비교

Flutter 환경 파일은 API_BASE_URL만 `https://api.dadali.app`로 변경하고 기존 Supabase URL 및 publishable key는 유지한다. 환경 파일 변경 후 기존 방식대로 앱을 재빌드한다. 기존 Render 앱 빌드는 계속 Render로 접속할 수 있으므로 지원 대상 빌드 전환 후에 종료한다.

## 10. 참고 자료

구축 절차 및 기대 동작: 기존 `docs/nginx-deployment.md` (Ubuntu 24.04 원본), 2026-11-30~12-01 실제 터미널 로그 및 대화 기록. AWS 리소스/계정은 직접 감사한 것이 아니며 확인되지 않은 항목은 위에 구분했다.

가격 및 서비스 참고 링크 (2026-12-01 확인):

- [AWS EC2 T3](https://aws.amazon.com/ec2/instance-types/t3/) · [Ohio 지역 가격 비교](https://instances.usage.ai/aws/ec2/region/us-east-2)
- [AWS EBS gp3](https://aws.amazon.com/ebs/general-purpose/) · [AWS IPv4 pricing](https://aws.amazon.com/vpc/pricing/)
- [AWS RDS PostgreSQL pricing](https://aws.amazon.com/rds/postgresql/pricing/) · [Ohio RDS 가격 비교](https://instances.usage.ai/aws/rds/region/us-east-2) · [스토리지 참고](https://www.cloudroutehq.com/aws/rds-pricing)
- [AWS Free Tier](https://docs.aws.amazon.com/us_en/awsaccountbilling/latest/aboutv2/free-tier-plans.html) · [AWS Pricing Calculator](https://calculator.aws/)
- [Supabase pricing](https://supabase.com/pricing) · [Database-only cost](https://supabase.com/kb/faqs/platform/database-only-cost)
- [GCP Free Tier](https://docs.cloud.google.com/free/docs/free-cloud-features) · [GCP network pricing](https://cloud.google.com/vpc/network-pricing) · [Cloud Run pricing](https://cloud.google.com/run/pricing)
- [Certbot renewal hooks](https://eff-certbot.readthedocs.io/en/stable/using.html#renewing-certificates)

## English executive summary

Dadali moved its FastAPI hosting from Render to a self-managed Amazon Linux 2023 EC2 VM. Docker Compose runs Nginx and FastAPI on an internal container network. Nginx terminates TLS, enforces request body and IP-based rate limits, and forwards eligible requests to FastAPI. Cloudflare provides DNS resolution only, and an Elastic IP provides a stable public endpoint. Certbot handles certificate renewal; a systemd timer and reload hook were tested successfully.

Supabase PostgreSQL and Auth remain the selected data and identity services. A private RDS PostgreSQL instance was tested but is being removed to avoid additional cost and cross-database identity synchronization. Estimated baseline costs are $12.84/month with Supabase Free, $26.82/month with additional RDS, and approximately $3.65/month for an eligible Google Compute Engine free-tier VM with one public IPv4 and Supabase Free, before variable charges. The VM can be replaced with GCP Compute Engine while retaining application containers, Supabase, and the API domain. Cloud Run is a managed alternative requiring additional deployment changes.

The migration restored a missing Alembic revision from Git without modifying the existing database. Infrastructure and proxy checks have passed, but the Flutter bootstrap endpoint returned a foreign key violation. Resolve the application-level error and verify authenticated workflows before retiring Render. The RDS deletion and actual reboot recovery still require confirmation.
