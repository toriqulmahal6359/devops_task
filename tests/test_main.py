from fastapi.testclient import TestClient

from app.main import app, APP_VERSION


client = TestClient(app)


def test_root_endpoint():
    response = client.get("/")

    assert response.status_code == 200

    data = response.json()

    assert data["message"] == "Hello from DevOps Task!"
    assert data["status"] == "running"
    assert data["version"] == APP_VERSION


def test_health_endpoint():
    response = client.get("/health")

    assert response.status_code == 200
    assert response.json() == {"status": "healthy"}


def test_metrics_endpoint():
    # Generate requests so metrics are populated.
    client.get("/")
    client.get("/health")

    response = client.get("/metrics")

    assert response.status_code == 200
    assert "http_requests_total" in response.text
    assert "http_errors_total" in response.text
    assert "http_request_duration_seconds" in response.text
    assert "http_request_duration_seconds_bucket" in response.text