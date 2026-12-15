"""Prepare the ECS TLS certificate files and start Uvicorn."""

import json
import os
import ssl
import sys
from pathlib import Path
from typing import Any

TLS_ENVIRONMENT_VARIABLE = "ECS_TLS_BUNDLE"
CERTIFICATE_PATH = Path("/tmp/cloudsec-ecs-server.crt")
PRIVATE_KEY_PATH = Path("/tmp/cloudsec-ecs-server.key")
EXPECTED_BUNDLE_FIELDS = {"certificate_pem", "private_key_pem"}


def _reject_duplicate_json_properties(
    properties: list[tuple[str, Any]],
) -> dict[str, Any]:
    result: dict[str, Any] = {}
    for key, value in properties:
        if key in result:
            raise ValueError("TLS secret contains duplicate JSON properties")
        result[key] = value
    return result


def _write_private_file(path: Path, value: str) -> None:
    if not isinstance(value, str) or not value.strip():
        raise ValueError("TLS bundle contains an empty PEM value")

    descriptor = os.open(
        path,
        os.O_WRONLY | os.O_CREAT | os.O_EXCL,
        0o600,
    )
    try:
        output = os.fdopen(descriptor, "w", encoding="utf-8")
        descriptor = -1
        with output:
            output.write(value)
            if not value.endswith("\n"):
                output.write("\n")
    except Exception:
        if descriptor >= 0:
            os.close(descriptor)
        path.unlink(missing_ok=True)
        raise


def _validate_certificate_and_private_key() -> None:
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(
        certfile=str(CERTIFICATE_PATH),
        keyfile=str(PRIVATE_KEY_PATH),
    )


def main() -> None:
    raw_bundle = os.environ.pop(TLS_ENVIRONMENT_VARIABLE, None)
    if raw_bundle is None:
        raise RuntimeError("Required ECS TLS secret was not injected")

    try:
        bundle = json.loads(
            raw_bundle,
            object_pairs_hook=_reject_duplicate_json_properties,
        )
    finally:
        del raw_bundle

    if not isinstance(bundle, dict):
        raise ValueError("TLS secret must be a JSON object")

    if set(bundle) != EXPECTED_BUNDLE_FIELDS:
        raise ValueError("TLS secret must contain exactly the required PEM fields")

    certificate = bundle["certificate_pem"]
    private_key = bundle["private_key_pem"]

    if not isinstance(certificate, str) or not certificate.startswith(
        "-----BEGIN CERTIFICATE-----"
    ):
        raise ValueError("TLS certificate PEM is missing or malformed")

    if not isinstance(private_key, str) or not (
        private_key.startswith("-----BEGIN PRIVATE KEY-----")
        or private_key.startswith("-----BEGIN RSA PRIVATE KEY-----")
    ):
        raise ValueError("TLS private key PEM is missing or malformed")

    _write_private_file(CERTIFICATE_PATH, certificate)
    private_key_written = False

    try:
        _write_private_file(PRIVATE_KEY_PATH, private_key)
        private_key_written = True
        _validate_certificate_and_private_key()
    except Exception:
        CERTIFICATE_PATH.unlink(missing_ok=True)
        if private_key_written:
            PRIVATE_KEY_PATH.unlink(missing_ok=True)
        raise

    del bundle, certificate, private_key

    os.execv(
        sys.executable,
        [
            sys.executable,
            "-m",
            "uvicorn",
            "app.main:app",
            "--host",
            "0.0.0.0",
            "--port",
            "8080",
            "--workers",
            "1",
            "--ssl-certfile",
            str(CERTIFICATE_PATH),
            "--ssl-keyfile",
            str(PRIVATE_KEY_PATH),
        ],
    )


if __name__ == "__main__":
    main()
