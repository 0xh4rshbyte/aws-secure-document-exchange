import pytest
from httpx import ASGITransport, AsyncClient

from app.middleware.api_gateway_stage import ApiGatewayStagePrefixMiddleware


@pytest.fixture
def anyio_backend():
    return "asyncio"


@pytest.mark.anyio
@pytest.mark.parametrize(
    ("request_path", "prefix", "expected_path", "expected_raw_path"),
    [
        (
            "/api/api/v1/tenants",
            "/api",
            "/api/v1/tenants",
            b"/api/v1/tenants",
        ),
        (
            "/api/health",
            "/api",
            "/health",
            b"/health",
        ),
        (
            "/api",
            "/api",
            "/",
            b"/",
        ),
        (
            "/api/v1/tenants",
            "",
            "/api/v1/tenants",
            b"/api/v1/tenants",
        ),
        (
            "/other/path",
            "/api",
            "/other/path",
            b"/other/path",
        ),
        (
            "/apix/health",
            "/api",
            "/apix/health",
            b"/apix/health",
        ),
    ],
)
async def test_stage_prefix_path_transformation(
    request_path,
    prefix,
    expected_path,
    expected_raw_path,
):
    captured = {}

    async def capture_app(scope, receive, send):
        captured["scope"] = scope

        await send(
            {
                "type": "http.response.start",
                "status": 200,
                "headers": [],
            }
        )
        await send(
            {
                "type": "http.response.body",
                "body": b"ok",
            }
        )

    middleware = ApiGatewayStagePrefixMiddleware(
        capture_app,
        prefix=prefix,
    )

    async with AsyncClient(
        transport=ASGITransport(app=middleware),
        base_url="http://test",
    ) as client:
        response = await client.get(request_path)

    assert response.status_code == 200
    assert response.text == "ok"
    assert captured["scope"]["path"] == expected_path
    assert captured["scope"]["raw_path"] == expected_raw_path


@pytest.mark.anyio
async def test_non_http_scope_is_passed_through_unchanged():
    captured = {}

    async def capture_app(scope, receive, send):
        captured["scope"] = scope

    middleware = ApiGatewayStagePrefixMiddleware(
        capture_app,
        prefix="/api",
    )

    scope = {
        "type": "websocket",
        "path": "/api/socket",
        "raw_path": b"/api/socket",
    }

    async def receive():
        return {"type": "websocket.disconnect"}

    async def send(message):
        pass

    await middleware(scope, receive, send)

    assert captured["scope"] is scope
    assert captured["scope"]["path"] == "/api/socket"
    assert captured["scope"]["raw_path"] == b"/api/socket"


@pytest.mark.anyio
async def test_missing_raw_path_is_handled_safely():
    captured = {}

    async def capture_app(scope, receive, send):
        captured["scope"] = scope

    middleware = ApiGatewayStagePrefixMiddleware(
        capture_app,
        prefix="/api",
    )

    scope = {
        "type": "http",
        "method": "GET",
        "path": "/api/v1/tenants",
        "headers": [],
    }

    async def receive():
        return {"type": "http.request", "body": b"", "more_body": False}

    async def send(message):
        pass

    await middleware(scope, receive, send)

    assert captured["scope"]["path"] == "/v1/tenants"
    assert "raw_path" not in captured["scope"]
    assert scope["path"] == "/api/v1/tenants"


@pytest.mark.anyio
async def test_inconsistent_raw_path_leaves_scope_unchanged():
    captured = {}

    async def capture_app(scope, receive, send):
        captured["scope"] = scope

    middleware = ApiGatewayStagePrefixMiddleware(
        capture_app,
        prefix="/api",
    )

    scope = {
        "type": "http",
        "method": "GET",
        "path": "/api/v1/tenants",
        "raw_path": b"/different/v1/tenants",
        "headers": [],
    }

    async def receive():
        return {"type": "http.request", "body": b"", "more_body": False}

    async def send(message):
        pass

    await middleware(scope, receive, send)

    assert captured["scope"] is scope
    assert captured["scope"]["path"] == "/api/v1/tenants"
    assert captured["scope"]["raw_path"] == b"/different/v1/tenants"


@pytest.mark.anyio
async def test_encoded_path_suffix_is_preserved():
    captured = {}

    async def capture_app(scope, receive, send):
        captured["scope"] = scope

    middleware = ApiGatewayStagePrefixMiddleware(
        capture_app,
        prefix="/api",
    )

    scope = {
        "type": "http",
        "method": "GET",
        "path": "/api/documents/café",
        "raw_path": b"/api/documents/caf%C3%A9",
        "headers": [],
    }

    async def receive():
        return {"type": "http.request", "body": b"", "more_body": False}

    async def send(message):
        pass

    await middleware(scope, receive, send)

    assert captured["scope"]["path"] == "/documents/café"
    assert captured["scope"]["raw_path"] == b"/documents/caf%C3%A9"
    assert scope["path"] == "/api/documents/café"


@pytest.mark.anyio
async def test_raw_path_prefix_boundary_mismatch_leaves_scope_unchanged():
    captured = {}

    async def capture_app(scope, receive, send):
        captured["scope"] = scope

    middleware = ApiGatewayStagePrefixMiddleware(
        capture_app,
        prefix="/api",
    )

    scope = {
        "type": "http",
        "method": "GET",
        "path": "/api/v1/documents",
        "raw_path": b"/apix/v1/documents",
        "headers": [],
    }

    async def receive():
        return {"type": "http.request", "body": b"", "more_body": False}

    async def send(message):
        pass

    await middleware(scope, receive, send)

    assert captured["scope"] is scope
    assert captured["scope"]["path"] == "/api/v1/documents"
    assert captured["scope"]["raw_path"] == b"/apix/v1/documents"
