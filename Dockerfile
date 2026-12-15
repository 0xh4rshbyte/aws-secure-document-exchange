FROM python:3.14-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /app

ENV PATH="/app/.venv/bin:${PATH}"

COPY --from=ghcr.io/astral-sh/uv:0.13.12 /uv /uvx /bin/

RUN groupadd --system --gid 10001 cloudsec \
    && useradd --system \
       --uid 10001 \
       --gid cloudsec \
       --no-create-home \
       --shell /usr/sbin/nologin \
       cloudsec

RUN apt-get update \
    && apt-get install -y --no-install-recommends zlib1g libzstd1=1.5.7+dfsg-1+deb13u1 \
    && rm -rf /var/lib/apt/lists/*

RUN chmod u-s /usr/bin/mount /usr/bin/umount

COPY pyproject.toml uv.lock ./

RUN uv sync --locked --no-install-project --no-cache \
    && /usr/local/bin/python -m pip uninstall -y pip --root-user-action=ignore \
    && rm -f /bin/uv /bin/uvx

COPY --chown=cloudsec:cloudsec app/ ./app/

RUN python -c 'from pathlib import Path; import ssl; ca = Path("/app/app/trust/private-root-ca.crt"); assert ca.is_file() and ca.stat().st_size > 0, "Production CA certificate is missing"; ssl.create_default_context(cafile=str(ca))'

USER 10001:10001

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
    CMD ["python", "-m", "app.tls_healthcheck"]

CMD ["python", "-m", "app.tls_entrypoint"]
