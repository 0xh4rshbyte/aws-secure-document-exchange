"""Regression tests for production container trust material."""

from pathlib import Path

from cryptography import x509
from cryptography.x509.oid import NameOID


ROOT = Path(__file__).resolve().parents[2]
CA_CERTIFICATE = ROOT / "app" / "trust" / "private-root-ca.crt"
DOCKERFILE = ROOT / "Dockerfile"
SMOKE_TEST = ROOT / "scripts" / "container_tls_smoke_test.sh"


def test_production_trust_certificate_is_a_public_root_ca():
    assert CA_CERTIFICATE.is_file()

    pem = CA_CERTIFICATE.read_bytes()
    assert b"-----BEGIN CERTIFICATE-----" in pem
    assert b"PRIVATE KEY" not in pem

    certificate = x509.load_pem_x509_certificate(pem)

    common_names = certificate.subject.get_attributes_for_oid(NameOID.COMMON_NAME)
    assert [attribute.value for attribute in common_names] == [
        "CloudSec-Local-Private-Root-CA"
    ]
    assert certificate.issuer == certificate.subject

    constraints = certificate.extensions.get_extension_for_class(
        x509.BasicConstraints
    ).value
    assert constraints.ca is True

    key_usage = certificate.extensions.get_extension_for_class(x509.KeyUsage).value
    assert key_usage.key_cert_sign is True


def test_dockerfile_validates_production_ca_during_image_build():
    content = DOCKERFILE.read_text()

    assert "COPY --chown=cloudsec:cloudsec app/ ./app/" in content
    assert "private-root-ca.crt" in content
    assert "ssl.create_default_context(cafile=str(ca))" in content


def test_smoke_test_checks_image_ca_before_ephemeral_mount():
    content = SMOKE_TEST.read_text()

    image_check = content.index("docker run --rm")
    entrypoint_check = content.index("--entrypoint python")
    container_start = content.index("docker run --detach")
    certificate_mount = content.index("--mount ")

    assert image_check < entrypoint_check < container_start
    assert container_start < certificate_mount
    assert "private-root-ca.crt" in content
    assert "Production image CA certificate: PASS" in content
