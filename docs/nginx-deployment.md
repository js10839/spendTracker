# EC2에 FastAPI 배포하기

Ubuntu 24.04 EC2 한 대에서 Nginx가 외부 요청을 받아 Compose 내부의 `api:8000`으로 전달한다. 데이터와 계정은 기존 Supabase 프로젝트를 계속 사용한다. 아래 명령은 Ubuntu의 Bash와 기본 SSH 사용자 `ubuntu`를 기준으로 한다.

## 1. 최초 1회 준비

1. EC2에 고정 공인 IPv4(Elastic IP)를 연결하고 API 전용 도메인(예: `api.dadali.app`)의 A 레코드를 그 IP로 지정한다. Cloudflare에서는 이 레코드를 **DNS only**로 둔다. Nginx가 직접 접속한 IP로 요청 횟수를 세므로 프록시를 켜면 여러 사용자가 한 한도를 공유할 수 있다. IPv4만 운영할 때에는 이 이름에 AAAA 레코드를 게시하지 않는다.
2. 보안 그룹 인바운드는 TCP 80·443을 인터넷에 열고 SSH 22는 관리자 IP로 제한한다. FastAPI 8000은 Compose 내부에서만 사용한다. 아웃바운드는 기존 Supabase DB 연결 포트와 Auth·OpenAI 등 HTTPS 서비스에 도달해야 한다.
3. 새 EC2에서 Docker Engine과 Compose 플러그인, 인증서 갱신을 담당할 Certbot을 설치한다. 80·443은 컨테이너의 Nginx가 사용한다. [Docker 공식 Ubuntu 설치 문서](https://docs.docker.com/engine/install/ubuntu/)

```bash
sudo apt-get update
sudo apt-get install -y ca-certificates curl git certbot
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
sudo tee /etc/apt/sources.list.d/docker.sources >/dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "$VERSION_CODENAME")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo systemctl enable --now docker
sudo docker compose version
```

저장소를 가져온 뒤 이후 명령은 모두 **`backend/` 디렉터리에서** 실행한다. 비공개 저장소라면 EC2에 읽기 권한을 먼저 부여한다.

```bash
cd /home/ubuntu
git clone https://github.com/js10839/spendTracker.git
cd spendTracker/backend
(umask 077 && cp -n .env.example .env)
nano .env
sudo install -d -m 0755 /var/www/spendtracker-acme
```

[`.env.example`](../backend/.env.example)을 기준으로 Render에서 사용하던 `DB_URL`과 `SUPABASE_URL`을 입력한다. 계정 삭제, 영수증 파싱, 은행 휴일 동기화를 운영한다면 각각의 키도 옮긴다. Compose가 특수문자를 보간하지 않도록 필요한 값은 작은따옴표로 감싼다. 실제 비밀값은 EC2의 `.env`에만 보관한다. 처음에는 `NGINX_MODE`를 생략한다.

## 2. HTTP로 처음 기동하고 DB revision 확인

```bash
sudo docker compose config --quiet
sudo docker compose build --pull api
sudo docker compose pull nginx
sudo docker compose run --rm --no-deps api alembic heads
sudo docker compose run --rm --no-deps api alembic current
```

`heads`는 이미지에 포함된 migration, `current`는 연결된 Supabase DB의 revision을 보여준다. 같으면 다음 기동 단계로 간다. DB가 뒤처져 있으면 Render와 같은 DB를 쓰는 점을 고려해 변경 내용과 기존 앱 호환성을 먼저 확인한다. migration이 필요한 배포에서만 아래 명령을 한 번 실행한다.

```bash
sudo docker compose run --rm --no-deps api alembic upgrade head
sudo docker compose run --rm --no-deps api alembic current
```

```bash
sudo docker compose up -d --wait
sudo docker compose exec -T nginx nginx -t
sudo docker compose ps
sudo docker compose logs --tail 50 api nginx
curl -fsS http://127.0.0.1/health/live
```

기대 응답은 `{"status":"ok"}`다. 이 요청은 Nginx와 FastAPI 프로세스를 확인한다. 회원 토큰을 보내는 검증은 HTTPS를 활성화한 뒤 수행한다. 두 서비스의 `restart: unless-stopped`와 Docker의 systemd 자동 시작 설정이 EC2 재부팅 후 컨테이너를 다시 띄운다.

## 3. 운영 HTTPS와 자동 갱신

아래 변수는 실제 DNS에 등록한 API 도메인으로 설정한다. 외부 기기에서 `http://도메인/health/live`에 접근할 수 있는지 확인한다. Certbot은 공개 80번 포트의 `/.well-known/acme-challenge/`로 도메인 소유를 검증한다. 인증서 이름은 저장소 TLS 설정과 같은 `spendtracker-api`를 사용한다.

```bash
API_DOMAIN=api.dadali.app
sudo certbot certonly --webroot -w /var/www/spendtracker-acme \
  --cert-name spendtracker-api -d "$API_DOMAIN"
sudo env NGINX_MODE=https docker compose run --rm --no-deps nginx nginx -t
```

검사가 성공하면 **EC2의 `backend/.env`**에 `NGINX_MODE=https`를 한 줄 추가하고 Nginx를 다시 생성한다. Compose는 [공통 프록시 설정](../deploy/nginx/spendtracker.conf)에 [HTTPS 리스너](../deploy/nginx/https/listener.conf)를 조합한다. HTTP에서 인증서 검증 요청은 그대로 받고 다른 경로는 HTTPS로 308 리다이렉트한다.

```bash
sudo docker compose up -d --no-deps --force-recreate nginx
sudo docker compose exec -T nginx nginx -t
curl -sSI "http://$API_DOMAIN/health/live"
curl -fsS "https://$API_DOMAIN/health/live"
```

Certbot이 새 인증서를 저장하면 Nginx가 읽어야 한다. EC2에서 아래 훅과 타이머를 한 번 설치한다. 훅은 Compose 프로젝트명 `spendtracker`와 서비스명 `nginx`로 실행 중인 컨테이너를 찾는다. [Certbot 갱신·배포 훅 문서](https://eff-certbot.readthedocs.io/en/stable/using.html#renewing-certificates)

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
sudo systemctl enable --now certbot.timer
sudo certbot renew --cert-name spendtracker-api --dry-run --run-deploy-hooks
systemctl list-timers certbot.timer
```

## 4. AI 호출 없이 프록시 정책 검증

`BASE_URL="https://$API_DOMAIN"`을 사용한다. 최초 HTTP 단계에서 EC2 내부를 검증하려면 `BASE_URL=http://127.0.0.1`로 설정한다.

```bash
BASE_URL="https://$API_DOMAIN"
probe_file=$(mktemp)
truncate -s 12M "$probe_file"
curl -sS -i -F "file=@$probe_file" "$BASE_URL/receipts/parse"
rm -- "$probe_file"
```

기대 결과는 Nginx의 **413**과 JSON 메시지 `Request body exceeds 11 MiB`다. 해당 요청은 FastAPI에 전달되지 않는다. 프록시는 multipart 본문 전체에 11 MiB를 허용하고 FastAPI는 이미지 자체를 10 MiB로 제한한다.

아래 검사는 이미지를 생략하므로 파싱 서비스가 실행되지 않는다. 최근 60초 동안 파싱 요청이 없었던 IP에서 실행한다.

```bash
for attempt in 1 2 3 4 5; do
  curl -sS -o /dev/null -w '%{http_code}\n' -X POST "$BASE_URL/receipts/parse"
done
curl -sS -i -X POST "$BASE_URL/receipts/parse/?probe=1"
curl -fsS "$BASE_URL/health/live"
```

처음 5회가 12초 이내에 끝나면 파일 누락으로 각 **422**, 여섯 번째는 **429**와 JSON 본문, `Retry-After: 12`가 기대값이다. 끝의 슬래시와 쿼리는 같은 IP 한도를 공유한다. 헬스체크는 계속 200이다. 실제 사용자와 같은 공인 IP에서 검사하면 잠시 그 한도를 공유한다.

## 5. 앱 전환과 이후 재배포

1. 앱이 사용하는 Supabase 프로젝트에서 발급한 **테스트 회원의 access token**으로 EC2를 확인한다. Bash에서 아래처럼 입력하면 토큰이 명령 이력에 들어가지 않는다. 기존 프로필이 있는 계정으로 200이 반환되면 HTTPS·JWT 검증·Supabase DB 조회가 함께 확인된다.
2. Flutter 빌드에 사용하는 환경 파일의 `API_BASE_URL`을 `https://도메인`으로 변경하고 기존 방식으로 앱을 **다시 빌드**한다. Supabase Auth 설정은 계속 같은 프로젝트를 사용한다.
3. 실제 기기에서 로그인, 프로필, 달력 조회를 확인한다. Render 주소가 포함된 기존 앱 빌드는 계속 Render를 사용하므로 지원 대상 빌드까지 전환된 뒤 Render를 종료한다. 확인 중 오류가 생기면 기존 Render 빌드로 테스트를 계속할 수 있다.

```bash
read -rs -p 'Supabase access token: ' ACCESS_TOKEN
echo
printf 'Authorization: Bearer %s\n' "$ACCESS_TOKEN" | \
  curl -sS -H @- -o /dev/null -w '%{http_code}\n' "https://$API_DOMAIN/users/me"
unset ACCESS_TOKEN
```

이후 배포는 EC2의 `backend/`에서 다음 순서로 진행한다. `git pull --ff-only`가 실패하면 브랜치 상태부터 확인한다.

```bash
git pull --ff-only
sudo docker compose config --quiet
sudo docker compose build --pull api
sudo docker compose pull nginx
sudo docker compose run --rm --no-deps api alembic heads
sudo docker compose run --rm --no-deps api alembic current
# DB가 뒤처진 경우에만 2절의 migration을 적용한다.
sudo docker compose run --rm --no-deps nginx nginx -t
sudo docker compose up -d --force-recreate --wait
sudo docker compose exec -T nginx nginx -t
sudo docker compose ps
curl -fsS "https://$API_DOMAIN/health/live"
```

새 SSH 세션에서는 `API_DOMAIN`을 다시 설정한다. 재생성 시 Nginx가 Git으로 교체된 설정 파일을 다시 마운트한다. 문제가 있으면 `sudo docker compose logs --tail 100 nginx api`에서 어느 서비스가 실패했는지 확인한다.

## 검증 범위

| 환경 | 확인한 내용 |
| --- | --- |
| 로컬 Docker | 운영 이미지 빌드, HTTP·HTTPS Compose 설정 및 `nginx -t` 통과. 임시 인증서로 HTTPS 헬스체크 200, HTTP 리다이렉트 308, 두 모드의 ACME 검증 파일 조회 200을 확인했다. |
| 로컬 API·프록시 | 12 MiB 업로드 413, 파일 없는 요청 5회 422 후 429와 `Retry-After: 12`, 토큰 없는 HTTPS 프로필 조회 401을 확인했다. 이미지에서 `alembic heads`도 실행했다. 헬스·영수증 API·영수증 스키마 테스트 22개가 통과했다. |
| EC2에서 운영자가 확인할 항목 | 공인 DNS·보안 그룹, 실제 인증서 발급과 갱신 dry-run, Supabase DB revision, 실제 회원 토큰으로 프로필 조회 200, 모바일 앱 전환 및 재부팅 후 서비스 복구. |
