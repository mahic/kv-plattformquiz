FROM python:3.13-slim

WORKDIR /app
COPY pyproject.toml uv.lock ./
RUN --mount=from=ghcr.io/astral-sh/uv:0.13.17,source=/uv,target=/bin/uv \
    uv sync --locked --no-dev --no-cache
ENV PATH="/app/.venv/bin:$PATH"
COPY main.py database.py models.py ./
COPY migrations ./migrations

USER 10001
EXPOSE 8080
CMD ["sh", "-c", "exec uvicorn main:app --host 0.0.0.0 --port ${PORT:-8080}"]
