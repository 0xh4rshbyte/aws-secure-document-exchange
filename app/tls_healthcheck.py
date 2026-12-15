"""Verify the local HTTPS health endpoint and its private CA chain."""

import ssl
import urllib.request
from pathlib import Path

CA_CERTIFICATE = Path(__file__).parent / "trust" / "private-root-ca.crt"
HEALTH_URL = "https://localhost:8080/health"


def main() -> None:
    if not CA_CERTIFICATE.is_file():
        raise RuntimeError("Private root CA certificate is missing")

    context = ssl.create_default_context(cafile=str(CA_CERTIFICATE))
    request = urllib.request.Request(
        HEALTH_URL,
        headers={"Accept": "application/json"},
    )

    with urllib.request.urlopen(
        request,
        context=context,
        timeout=3,
    ) as response:
        if response.status != 200:
            raise RuntimeError("HTTPS health endpoint returned a non-200 status")


if __name__ == "__main__":
    main()
