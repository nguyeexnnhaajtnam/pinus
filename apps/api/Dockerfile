FROM ghcr.io/astral-sh/uv:0.12.5 AS uv

FROM python:3.12-slim
COPY --from=uv /uv /usr/local/bin/uv
WORKDIR /srv
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy PYTHONUNBUFFERED=1
COPY pyproject.toml uv.lock ./
RUN uv sync --locked --no-dev --no-install-project
COPY alembic.ini ./
COPY alembic ./alembic
COPY app ./app
ENV PATH=/srv/.venv/bin:$PATH PYTHONPATH=/srv PINUS_ENVIRONMENT=production
RUN useradd --system --no-create-home pinus
USER pinus
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s CMD \
  python -c "import urllib.request as r; r.urlopen('http://127.0.0.1:8000/health', timeout=3)"
# Set FORWARDED_ALLOW_IPS to the address of the proxy that ends HTTPS. Sign-in
# limits count the addresses that it reports.
CMD ["uvicorn", "app.main:create_app", "--factory", "--host", "0.0.0.0", \
     "--port", "8000", "--proxy-headers", "--no-access-log", "--no-server-header"]
