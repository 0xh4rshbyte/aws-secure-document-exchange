from uuid import UUID

import pytest
from fastapi import FastAPI, Query, Response
from fastapi.exceptions import RequestValidationError
from httpx import ASGITransport, AsyncClient

from app.core.config import Settings
from app.core.exceptions import validation_exception_handler
from app.core.logging import request_id_context
from app.main import create_app
from app.middleware.request_context import RequestContextMiddleware


@pytest.fixture
def anyio_backend():
    return "asyncio"


@pytest.fixture
def client():
    test_app = create_app(Settings(_env_file=None, environment="test"))
    transport = ASGITransport(app=test_app)

    return AsyncClient(
        transport=transport,
        base_url="http://test",
    )


@pytest.mark.anyio
async def test_root_endpoint(client):
    async with client as test_client:
        response = await test_client.get("/")

    assert response.status_code == 200
    assert response.json() == {
        "message": "Secure Document Exchange API",
        "version": "0.1.0",
        "documentation": "/docs",
    }


@pytest.mark.anyio
async def test_root_health_endpoint(client):
    async with client as test_client:
        response = await test_client.get("/health")

    assert response.status_code == 200
    assert response.json()["status"] == "healthy"


@pytest.mark.anyio
async def test_versioned_health_endpoint(client):
    async with client as test_client:
        response = await test_client.get("/api/v1/health")

    assert response.status_code == 200
    assert response.json() == {
        "status": "healthy",
        "service": "document-exchange-api",
    }


@pytest.mark.anyio
async def test_openapi_documentation(client):
    async with client as test_client:
        response = await test_client.get("/openapi.json")

    assert response.status_code == 200
    assert response.json()["info"]["title"] == (
        "Secure Multi-Tenant Document Exchange Platform"
    )


@pytest.mark.anyio
async def test_request_id_is_generated(client):
    async with client as test_client:
        response = await test_client.get("/health")

    request_id = response.headers["X-Request-ID"]

    UUID(request_id)


@pytest.mark.anyio
async def test_client_cannot_choose_request_id(client):
    async with client as test_client:
        response = await test_client.get(
            "/health",
            headers={"X-Request-ID": "attacker-controlled-value"},
        )

    assert response.headers["X-Request-ID"] != ("attacker-controlled-value")

    UUID(response.headers["X-Request-ID"])


@pytest.mark.anyio
async def test_not_found_error_format(client):
    async with client as test_client:
        response = await test_client.get("/does-not-exist")

    assert response.status_code == 404
    assert response.json()["error"]["code"] == "http_error"
    assert response.json()["error"]["message"] == "Not Found"
    assert "request_id" in response.json()


@pytest.mark.anyio
async def test_validation_error_format():
    test_app = FastAPI()

    test_app.add_middleware(RequestContextMiddleware)

    test_app.add_exception_handler(
        RequestValidationError,
        validation_exception_handler,
    )

    @test_app.get("/validate")
    async def validate_document(
        document_id: int = Query(...),
    ):
        return {"document_id": document_id}

    transport = ASGITransport(app=test_app)

    async with AsyncClient(
        transport=transport,
        base_url="http://test",
    ) as test_client:
        response = await test_client.get("/validate")

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "validation_error"
    assert response.json()["error"]["message"] == ("Request validation failed")
    assert "request_id" in response.json()
    assert "input" not in str(response.json())


@pytest.mark.anyio
async def test_response_contains_only_server_generated_request_id():
    test_app = FastAPI()
    test_app.add_middleware(RequestContextMiddleware)

    @test_app.get("/request-id")
    async def request_id_endpoint(response: Response):
        response.headers["X-Request-ID"] = "downstream-controlled-value"
        return {"status": "ok"}

    transport = ASGITransport(app=test_app)

    async with AsyncClient(
        transport=transport,
        base_url="http://test",
    ) as client:
        response = await client.get("/request-id")

    request_ids = response.headers.get_list("x-request-id")

    assert response.status_code == 200
    assert len(request_ids) == 1
    assert request_ids[0] != "downstream-controlled-value"
    UUID(request_ids[0])


@pytest.mark.anyio
async def test_logging_failure_does_not_break_request_or_leak_context(monkeypatch):
    from app.middleware import request_context

    test_app = FastAPI()
    test_app.add_middleware(RequestContextMiddleware)

    @test_app.get("/logging-failure")
    async def logging_failure_endpoint():
        return {"status": "ok"}

    def fail_logging(*args, **kwargs):
        raise RuntimeError("simulated logging handler failure")

    monkeypatch.setattr(request_context.logger, "info", fail_logging)

    transport = ASGITransport(app=test_app)

    async with AsyncClient(
        transport=transport,
        base_url="http://test",
    ) as test_client:
        response = await test_client.get("/logging-failure")

    assert response.status_code == 200
    assert response.json() == {"status": "ok"}
    UUID(response.headers["X-Request-ID"])
    assert request_id_context.get() == "-"
