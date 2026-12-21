import json
import os
import ssl
from datetime import datetime, timedelta, timezone
from unittest.mock import Mock

import pytest

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.x509.oid import NameOID

from app import tls_entrypoint, tls_healthcheck


def _valid_tls_bundle():
    private_key = rsa.generate_private_key(
        public_exponent=65537,
        key_size=2048,
    )
    subject = issuer = x509.Name(
        [
            x509.NameAttribute(NameOID.COMMON_NAME, "localhost"),
        ]
    )
    now = datetime.now(timezone.utc).replace(tzinfo=None)

    certificate = (
        x509.CertificateBuilder()
        .subject_name(subject)
        .issuer_name(issuer)
        .public_key(private_key.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(now - timedelta(minutes=1))
        .not_valid_after(now + timedelta(days=2))
        .sign(private_key, hashes.SHA256())
    )

    return {
        "certificate_pem": certificate.public_bytes(
            serialization.Encoding.PEM,
        ).decode("ascii"),
        "private_key_pem": private_key.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.PKCS8,
            serialization.NoEncryption(),
        ).decode("ascii"),
    }


def test_entrypoint_writes_private_tls_files_and_executes_uvicorn(
    tmp_path,
    monkeypatch,
):
    certificate_path = tmp_path / "server.crt"
    private_key_path = tmp_path / "server.key"

    monkeypatch.setattr(tls_entrypoint, "CERTIFICATE_PATH", certificate_path)
    monkeypatch.setattr(tls_entrypoint, "PRIVATE_KEY_PATH", private_key_path)

    bundle = _valid_tls_bundle()
    monkeypatch.setenv("ECS_TLS_BUNDLE", json.dumps(bundle))

    exec_call = Mock()
    monkeypatch.setattr(tls_entrypoint.os, "execv", exec_call)

    tls_entrypoint.main()

    assert certificate_path.read_text().startswith("-----BEGIN CERTIFICATE-----")
    assert private_key_path.read_text().startswith("-----BEGIN PRIVATE KEY-----")
    assert certificate_path.read_text().endswith("\n")
    assert private_key_path.read_text().endswith("\n")
    assert os.stat(certificate_path).st_mode & 0o777 == 0o600
    assert os.stat(private_key_path).st_mode & 0o777 == 0o600
    assert "ECS_TLS_BUNDLE" not in os.environ

    exec_call.assert_called_once()
    executable, arguments = exec_call.call_args.args
    assert executable == tls_entrypoint.sys.executable
    assert arguments[1:4] == ["-m", "uvicorn", "app.main:app"]
    assert "--ssl-certfile" in arguments
    assert "--ssl-keyfile" in arguments


def test_entrypoint_rejects_missing_secret(monkeypatch):
    monkeypatch.delenv("ECS_TLS_BUNDLE", raising=False)

    with pytest.raises(RuntimeError, match="not injected"):
        tls_entrypoint.main()


@pytest.mark.parametrize(
    "bundle",
    [
        "not-json",
        json.dumps([]),
        json.dumps({"certificate_pem": "invalid", "private_key_pem": "invalid"}),
        json.dumps(
            {
                "certificate_pem": "-----BEGIN CERTIFICATE-----",
                "private_key_pem": "invalid",
            }
        ),
    ],
)
def test_entrypoint_rejects_malformed_secret(bundle, monkeypatch):
    monkeypatch.setenv("ECS_TLS_BUNDLE", bundle)

    with pytest.raises((ValueError, json.JSONDecodeError)):
        tls_entrypoint.main()


@pytest.mark.parametrize(
    "bundle",
    [
        json.dumps({"private_key_pem": "-----BEGIN PRIVATE KEY-----"}),
        json.dumps({"certificate_pem": "-----BEGIN CERTIFICATE-----"}),
        json.dumps(
            {
                "certificate_pem": "-----BEGIN CERTIFICATE-----",
                "private_key_pem": None,
            }
        ),
        json.dumps(
            {
                "certificate_pem": "-----BEGIN CERTIFICATE-----",
                "private_key_pem": "-----BEGIN " + "PRIVATE KEY-----",
                "unexpected": "field",
            }
        ),
    ],
)
def test_entrypoint_rejects_missing_or_invalid_bundle_fields(bundle, monkeypatch):
    monkeypatch.setenv("ECS_TLS_BUNDLE", bundle)

    with pytest.raises(ValueError):
        tls_entrypoint.main()


def test_entrypoint_rejects_duplicate_json_properties(monkeypatch):
    bundle = _valid_tls_bundle()
    raw = json.dumps(bundle)
    raw = raw[:-1] + ',"certificate_pem":"duplicate"}'
    monkeypatch.setenv("ECS_TLS_BUNDLE", raw)

    with pytest.raises(ValueError, match="duplicate JSON properties"):
        tls_entrypoint.main()


def test_entrypoint_rejects_mismatched_certificate_and_private_key(
    tmp_path,
    monkeypatch,
):
    certificate_path = tmp_path / "server.crt"
    private_key_path = tmp_path / "server.key"

    monkeypatch.setattr(tls_entrypoint, "CERTIFICATE_PATH", certificate_path)
    monkeypatch.setattr(tls_entrypoint, "PRIVATE_KEY_PATH", private_key_path)

    bundle = _valid_tls_bundle()
    other_bundle = _valid_tls_bundle()
    bundle["private_key_pem"] = other_bundle["private_key_pem"]
    monkeypatch.setenv("ECS_TLS_BUNDLE", json.dumps(bundle))

    with pytest.raises(ssl.SSLError):
        tls_entrypoint.main()

    assert not certificate_path.exists()
    assert not private_key_path.exists()


@pytest.mark.parametrize(
    ("field", "invalid_value"),
    [
        ("certificate_pem", "-----BEGIN CERTIFICATE-----\nnot-a-certificate"),
        ("private_key_pem", "-----BEGIN PRIVATE KEY-----\nnot-a-private-key"),
    ],
)
def test_entrypoint_rejects_unparseable_tls_material(
    tmp_path,
    monkeypatch,
    field,
    invalid_value,
):
    certificate_path = tmp_path / "server.crt"
    private_key_path = tmp_path / "server.key"

    monkeypatch.setattr(tls_entrypoint, "CERTIFICATE_PATH", certificate_path)
    monkeypatch.setattr(tls_entrypoint, "PRIVATE_KEY_PATH", private_key_path)

    bundle = _valid_tls_bundle()
    bundle[field] = invalid_value
    monkeypatch.setenv("ECS_TLS_BUNDLE", json.dumps(bundle))

    with pytest.raises((ssl.SSLError, ValueError)):
        tls_entrypoint.main()

    assert not certificate_path.exists()
    assert not private_key_path.exists()


def test_entrypoint_removes_certificate_if_private_key_write_fails(
    tmp_path,
    monkeypatch,
):
    certificate_path = tmp_path / "server.crt"
    private_key_path = tmp_path / "server.key"

    monkeypatch.setattr(tls_entrypoint, "CERTIFICATE_PATH", certificate_path)
    monkeypatch.setattr(tls_entrypoint, "PRIVATE_KEY_PATH", private_key_path)
    monkeypatch.setenv("ECS_TLS_BUNDLE", json.dumps(_valid_tls_bundle()))

    original_writer = tls_entrypoint._write_private_file

    def failing_writer(path, value):
        if path == private_key_path:
            raise OSError("Simulated private-key write failure")
        original_writer(path, value)

    monkeypatch.setattr(tls_entrypoint, "_write_private_file", failing_writer)

    with pytest.raises(OSError, match="Simulated private-key write failure"):
        tls_entrypoint.main()

    assert not certificate_path.exists()
    assert not private_key_path.exists()


def test_entrypoint_refuses_to_overwrite_existing_key(tmp_path):
    existing_key = tmp_path / "existing.key"
    existing_key.write_text("existing-content")

    with pytest.raises(FileExistsError):
        tls_entrypoint._write_private_file(existing_key, "replacement")

    assert existing_key.read_text() == "existing-content"


def test_entrypoint_preserves_preexisting_private_key_on_write_failure(
    tmp_path,
    monkeypatch,
):
    certificate_path = tmp_path / "server.crt"
    private_key_path = tmp_path / "server.key"
    private_key_path.write_text("pre-existing-key")

    monkeypatch.setattr(tls_entrypoint, "CERTIFICATE_PATH", certificate_path)
    monkeypatch.setattr(tls_entrypoint, "PRIVATE_KEY_PATH", private_key_path)
    monkeypatch.setenv("ECS_TLS_BUNDLE", json.dumps(_valid_tls_bundle()))

    with pytest.raises(FileExistsError):
        tls_entrypoint.main()

    assert not certificate_path.exists()
    assert private_key_path.read_text() == "pre-existing-key"


def test_healthcheck_requires_root_ca(monkeypatch, tmp_path):
    missing_ca = tmp_path / "missing-root-ca.crt"
    monkeypatch.setattr(tls_healthcheck, "CA_CERTIFICATE", missing_ca)

    with pytest.raises(RuntimeError, match="root CA certificate is missing"):
        tls_healthcheck.main()


def test_healthcheck_uses_ca_and_requires_http_200(monkeypatch, tmp_path):
    ca_file = tmp_path / "root-ca.crt"
    ca_file.write_text("test certificate")
    monkeypatch.setattr(tls_healthcheck, "CA_CERTIFICATE", ca_file)

    context = Mock()
    create_context = Mock(return_value=context)
    monkeypatch.setattr(ssl, "create_default_context", create_context)

    response = Mock()
    response.status = 200
    response.__enter__ = Mock(return_value=response)
    response.__exit__ = Mock(return_value=False)

    urlopen = Mock(return_value=response)
    monkeypatch.setattr(tls_healthcheck.urllib.request, "urlopen", urlopen)

    tls_healthcheck.main()

    create_context.assert_called_once_with(cafile=str(ca_file))
    request = urlopen.call_args.args[0]
    assert request.full_url == "https://localhost:8080/health"
    assert urlopen.call_args.kwargs == {
        "context": context,
        "timeout": 3,
    }


def test_healthcheck_rejects_non_200_status(monkeypatch, tmp_path):
    ca_file = tmp_path / "root-ca.crt"
    ca_file.write_text("test certificate")
    monkeypatch.setattr(tls_healthcheck, "CA_CERTIFICATE", ca_file)
    monkeypatch.setattr(
        ssl,
        "create_default_context",
        Mock(return_value=Mock()),
    )

    response = Mock()
    response.status = 503
    response.__enter__ = Mock(return_value=response)
    response.__exit__ = Mock(return_value=False)

    monkeypatch.setattr(
        tls_healthcheck.urllib.request,
        "urlopen",
        Mock(return_value=response),
    )

    with pytest.raises(RuntimeError, match="non-200 status"):
        tls_healthcheck.main()
