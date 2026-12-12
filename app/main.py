import json
import logging
import os
import sys
import time
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request, Response
from prometheus_client import (CONTENT_TYPE_LATEST,Counter,Histogram,generate_latest)

from dotenv import load_dotenv

load_dotenv()

APP_VERSION = os.getenv("APP_VERSION", "1.0.0")
ENVIRONMENT = os.getenv("ENVIRONMENT", "development")
LOG_LEVEL = os.getenv("LOG_LEVEL", "INFO").upper()
PORT = int(os.getenv("PORT", "8080"))


# Structured JSON logging to stdout
class JSONFormatter(logging.Formatter):
    def format(self, record):
        return json.dumps({
            "timestamp": self.formatTime(record),
            "level": record.levelname,
            "message": record.getMessage(),
            "environment": ENVIRONMENT,
        })


logger = logging.getLogger("devops-task")
logger.setLevel(LOG_LEVEL)

handler = logging.StreamHandler(sys.stdout)
handler.setFormatter(JSONFormatter())

logger.handlers.clear()
logger.addHandler(handler)

# Prometheus metrics
REQUEST_COUNT = Counter(
    "http_requests_total",
    "Total number of HTTP requests",
    ["method", "path", "status"],
)

ERROR_COUNT = Counter(
    "http_errors_total",
    "Total number of HTTP errors",
    ["method", "path", "status"],
)

REQUEST_LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request latency in seconds",
    ["method", "path"],
)

@asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info("Application starting")
    yield
    logger.info("Application shutting down gracefully")


app = FastAPI(
    title="DevOps Assessment Service",
    version=APP_VERSION,
    lifespan=lifespan,
)

@app.middleware("http")
async def metrics_middleware(request: Request, call_next):
    start_time = time.perf_counter()

    method = request.method
    path = request.url.path

    # Avoid unbounded Prometheus label cardinality.
    if path not in {"/", "/health", "/metrics"}:
        path = "/other"

    status_code = 500

    try:
        response = await call_next(request)
        status_code = response.status_code
        return response

    except Exception:
        logger.exception("Unhandled request exception")
        raise

    finally:
        duration = time.perf_counter() - start_time
        status = str(status_code)

        REQUEST_COUNT.labels(
            method=method,
            path=path,
            status=status,
        ).inc()

        if status_code >= 400:
            ERROR_COUNT.labels(
                method=method,
                path=path,
                status=status,
            ).inc()

        REQUEST_LATENCY.labels(
            method=method,
            path=path,
        ).observe(duration)

        logger.info(json.dumps({
            "event": "http_request",
            "method": method,
            "path": path,
            "status_code": status_code,
            "duration_seconds": round(duration, 6),
        }))


@app.get("/")
async def root():
    return {
        "message": "Hello from DevOps Task!",
        "status": "running",
        "version": APP_VERSION,
    }

@app.get("/health")
async def health():
    return {"status": "healthy"}


@app.get("/metrics")
async def metrics():
    return Response(
        content=generate_latest(),
        media_type=CONTENT_TYPE_LATEST
    )