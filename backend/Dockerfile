FROM ghcr.io/astral-sh/uv:0.12.9 AS uv
FROM python:3.12-slim

WORKDIR /app
COPY --from=uv /uv /usr/local/bin/uv
COPY pyproject.toml uv.lock ./
RUN uv sync --locked --no-dev --no-install-project --no-cache --python /usr/local/bin/python
ENV PATH="/app/.venv/bin:$PATH" PYTHONUNBUFFERED=1

COPY app/ app/
COPY alembic/ alembic/
COPY alembic.ini ./
USER 10001:10001
EXPOSE 8000
# api 포트는 Compose 내부에서 Nginx만 접근하도록 배포한다.
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers", "--forwarded-allow-ips", "*"]
