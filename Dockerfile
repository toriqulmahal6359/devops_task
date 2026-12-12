## Build dependencies
# FROM python:3.13.9-alpine3.21 AS builder
FROM python:3.13.18-alpine3.25 AS builder

WORKDIR /build

RUN python -m venv /opt/venv

ENV PATH="/opt/venv/bin:$PATH"

COPY requirements.txt .

RUN pip install --no-cache-dir --upgrade pip==25.2 \
    && pip install --no-cache-dir -r requirements.txt


## Minimal runtime image
# FROM python:3.13.9-alpine3.21 AS runtime
FROM python:3.13.18-alpine3.25 AS runtime

LABEL org.opencontainers.image.title="DevOps Assessment Service"
LABEL org.opencontainers.image.description="FastAPI service for DevOps assessment"
LABEL org.opencontainers.image.version="1.0.0"
LABEL org.opencontainers.image.vendor="DevOps Assessment"

ENV PATH="/opt/venv/bin:$PATH"
ENV PORT=8080
ENV LOG_LEVEL=INFO
ENV ENVIRONMENT=production
ENV APP_VERSION=1.0.0
ENV PYTHONUNBUFFERED=1

WORKDIR /app

COPY --from=builder /opt/venv /opt/venv
COPY app ./app

## Create and use a non-root user.
RUN addgroup -S appgroup \
    && adduser -S appuser -G appgroup \
    && chown -R appuser:appgroup /app /opt/venv

USER appuser

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import os,urllib.request; urllib.request.urlopen('http://127.0.0.1:'+os.getenv('PORT','8080')+'/health',timeout=3)" || exit 1

CMD ["sh", "-c", "exec uvicorn app.main:app --host 0.0.0.0 --port \"$PORT\" --no-access-log"]