import json
from datetime import datetime, timedelta, timezone
from unittest.mock import Mock

import pytest
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID

from scripts import provision_ecs_tls_secret as provisioner


KMS_ARN = "arn:aws:kms:ap-south-1:123456789012:key/12345678-abcd-1234-abcd-123456789012"
SECRET_ARN = (
    "arn:aws:secretsmanager:ap-south-1:123456789012:"
    "secret:cloudsec/ecs/backend-tls-AbCdEf"
)


def create_tls_material(tmp_path, dns_names=None):
    dns_names = dns_names or ["localhost", "ecs.cloudsec.internal"]

    ca_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    ca_name = x509.Name(
        [x509.NameAttribute(NameOID.COMMON_NAME, "CloudSec-Local-Private-Root-CA")]
    )
    now = datetime.now(timezone.utc).replace(tzinfo=None)

    ca_cert = (
        x509.CertificateBuilder()
        .subject_name(ca_name)
        .issuer_name(ca_name)
        .public_key(ca_key.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(now - timedelta(days=1))
        .not_valid_after(now + timedelta(days=3650))
        .add_extension(x509.BasicConstraints(ca=True, path_length=0), critical=True)
        .add_extension(
            x509.KeyUsage(
                digital_signature=False,
                content_commitment=False,
                key_encipherment=False,
                data_encipherment=False,
                key_agreement=False,
                key_cert_sign=True,
                crl_sign=True,
                encipher_only=None,
                decipher_only=None,
            ),
            critical=True,
        )
        .sign(ca_key, hashes.SHA256())
    )

    server_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    server_name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "localhost")])

    server_cert = (
        x509.CertificateBuilder()
        .subject_name(server_name)
        .issuer_name(ca_name)
        .public_key(server_key.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(now - timedelta(minutes=1))
        .not_valid_after(now + timedelta(days=30))
        .add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
        .add_extension(
            x509.KeyUsage(
                digital_signature=True,
                content_commitment=False,
                key_encipherment=True,
                data_encipherment=False,
                key_agreement=False,
                key_cert_sign=False,
                crl_sign=False,
                encipher_only=None,
                decipher_only=None,
            ),
            critical=True,
        )
        .add_extension(
            x509.ExtendedKeyUsage([ExtendedKeyUsageOID.SERVER_AUTH]),
            critical=False,
        )
        .add_extension(
            x509.SubjectAlternativeName([x509.DNSName(name) for name in dns_names]),
            critical=False,
        )
        .sign(ca_key, hashes.SHA256())
    )

    bundle = {
        "certificate_pem": server_cert.public_bytes(serialization.Encoding.PEM).decode(
            "ascii"
        ),
        "private_key_pem": server_key.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.PKCS8,
            serialization.NoEncryption(),
        ).decode("ascii"),
    }

    bundle_path = tmp_path / "bundle.json"
    ca_path = tmp_path / "root-ca.crt"
    bundle_path.write_text(json.dumps(bundle), encoding="utf-8")
    ca_path.write_bytes(ca_cert.public_bytes(serialization.Encoding.PEM))
    return bundle_path, ca_path, bundle


def cli_args(bundle_path, ca_path, *extra):
    return [
        "--bundle",
        str(bundle_path),
        "--ca-cert",
        str(ca_path),
        "--secret-id",
        "cloudsec/ecs/backend-tls",
        "--expected-kms-key-arn",
        KMS_ARN,
        *extra,
    ]


def test_valid_bundle_passes_validation(tmp_path):
    bundle_path, ca_path, expected = create_tls_material(tmp_path)

    result = provisioner.load_and_validate_bundle(bundle_path, ca_path)

    assert result == expected


def test_bundle_rejects_duplicate_json_properties(tmp_path):
    _, ca_path, bundle = create_tls_material(tmp_path)
    bundle_path = tmp_path / "duplicate.json"
    cert = json.dumps(bundle["certificate_pem"])
    key = json.dumps(bundle["private_key_pem"])
    bundle_path.write_text(
        '{"certificate_pem":'
        + cert
        + ',"certificate_pem":'
        + cert
        + ',"private_key_pem":'
        + key
        + "}",
        encoding="utf-8",
    )

    with pytest.raises(provisioner.ProvisioningError, match="duplicate"):
        provisioner.load_and_validate_bundle(bundle_path, ca_path)


def test_bundle_rejects_unexpected_properties(tmp_path):
    bundle_path, ca_path, bundle = create_tls_material(tmp_path)
    bundle["unexpected"] = "value"
    bundle_path.write_text(json.dumps(bundle), encoding="utf-8")

    with pytest.raises(provisioner.ProvisioningError, match="exactly"):
        provisioner.load_and_validate_bundle(bundle_path, ca_path)


def test_bundle_rejects_certificate_without_required_san(tmp_path):
    bundle_path, ca_path, _ = create_tls_material(
        tmp_path,
        dns_names=["localhost"],
    )

    with pytest.raises(provisioner.ProvisioningError, match="DNS SAN"):
        provisioner.load_and_validate_bundle(bundle_path, ca_path)


def test_bundle_rejects_mismatched_private_key(tmp_path):
    bundle_path, ca_path, bundle = create_tls_material(tmp_path)
    other_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    bundle["private_key_pem"] = other_key.private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    ).decode("ascii")
    bundle_path.write_text(json.dumps(bundle), encoding="utf-8")

    with pytest.raises(provisioner.ProvisioningError, match="does not match"):
        provisioner.load_and_validate_bundle(bundle_path, ca_path)


def test_bundle_rejects_wrong_ca(tmp_path):
    bundle_path, _, _ = create_tls_material(tmp_path)
    other_dir = tmp_path / "other"
    other_dir.mkdir()
    _, wrong_ca_path, _ = create_tls_material(other_dir)

    with pytest.raises(provisioner.ProvisioningError, match="signature"):
        provisioner.load_and_validate_bundle(bundle_path, wrong_ca_path)


def test_dry_run_does_not_create_aws_session(tmp_path, monkeypatch, capsys):
    bundle_path, ca_path, _ = create_tls_material(tmp_path)
    session = Mock()
    monkeypatch.setattr(provisioner.boto3, "Session", session)

    result = provisioner.main(cli_args(bundle_path, ca_path))

    assert result == 0
    session.assert_not_called()
    assert "DRY RUN" in capsys.readouterr().out


def test_invalid_kms_region_is_rejected(tmp_path):
    bundle_path, ca_path, _ = create_tls_material(tmp_path)
    wrong_region_arn = KMS_ARN.replace("ap-south-1", "us-east-1")

    result = provisioner.main(
        [
            "--bundle",
            str(bundle_path),
            "--ca-cert",
            str(ca_path),
            "--secret-id",
            "cloudsec/ecs/backend-tls",
            "--expected-kms-key-arn",
            wrong_region_arn,
        ]
    )

    assert result == 1


def test_apply_uploads_only_after_confirmation(
    tmp_path,
    monkeypatch,
    capsys,
):
    bundle_path, ca_path, expected_bundle = create_tls_material(tmp_path)

    secrets_client = Mock()
    secrets_client.describe_secret.return_value = {
        "ARN": SECRET_ARN,
        "KmsKeyId": KMS_ARN,
    }
    secrets_client.put_secret_value.return_value = {
        "ARN": SECRET_ARN,
        "VersionId": "test-version-id",
    }

    session = Mock()
    session.client.return_value = secrets_client
    session_factory = Mock(return_value=session)
    monkeypatch.setattr(provisioner.boto3, "Session", session_factory)
    monkeypatch.setattr("builtins.input", lambda _: "UPLOAD cloudsec/ecs/backend-tls")

    result = provisioner.main(cli_args(bundle_path, ca_path, "--apply"))

    assert result == 0
    session_factory.assert_called_once_with(
        profile_name="cloudsec-project",
        region_name="ap-south-1",
    )
    secrets_client.describe_secret.assert_called_once_with(
        SecretId="cloudsec/ecs/backend-tls"
    )
    secrets_client.put_secret_value.assert_called_once()
    call = secrets_client.put_secret_value.call_args.kwargs
    assert call["SecretId"] == "cloudsec/ecs/backend-tls"
    assert json.loads(call["SecretString"]) == expected_bundle
    assert "Secret material was not displayed." in capsys.readouterr().out


@pytest.mark.parametrize(
    "secret_arn",
    [
        (
            "arn:aws:secretsmanager:ap-south-1:999999999999:"
            "secret:cloudsec/ecs/backend-tls-AbCdEf"
        ),
        (
            "arn:aws:secretsmanager:ap-south-1:123456789012:"
            "secret:cloudsec/ecs/other-secret-AbCdEf"
        ),
    ],
)
def test_secret_arn_rejects_wrong_account_or_secret_name(secret_arn):
    with pytest.raises(provisioner.ProvisioningError):
        provisioner.validate_secret_arn(
            secret_arn,
            secret_id="cloudsec/ecs/backend-tls",
            expected_kms_key_arn=KMS_ARN,
            region="ap-south-1",
        )


def test_secret_arn_accepts_exact_expected_resource():
    provisioner.validate_secret_arn(
        SECRET_ARN,
        secret_id="cloudsec/ecs/backend-tls",
        expected_kms_key_arn=KMS_ARN,
        region="ap-south-1",
    )


def test_apply_refuses_wrong_existing_kms_key(
    tmp_path,
    monkeypatch,
):
    bundle_path, ca_path, _ = create_tls_material(tmp_path)

    secrets_client = Mock()
    secrets_client.describe_secret.return_value = {
        "ARN": SECRET_ARN,
        "KmsKeyId": "arn:aws:kms:ap-south-1:123456789012:key/wrong-key",
    }
    session = Mock()
    session.client.return_value = secrets_client
    monkeypatch.setattr(
        provisioner.boto3,
        "Session",
        Mock(return_value=session),
    )
    monkeypatch.setattr("builtins.input", lambda _: "UPLOAD cloudsec/ecs/backend-tls")

    result = provisioner.main(cli_args(bundle_path, ca_path, "--apply"))

    assert result == 1
    secrets_client.put_secret_value.assert_not_called()


def test_apply_refuses_when_confirmation_does_not_match(
    tmp_path,
    monkeypatch,
):
    bundle_path, ca_path, _ = create_tls_material(tmp_path)
    session_factory = Mock()
    monkeypatch.setattr(provisioner.boto3, "Session", session_factory)
    monkeypatch.setattr("builtins.input", lambda _: "yes")

    result = provisioner.main(cli_args(bundle_path, ca_path, "--apply"))

    assert result == 0
    session_factory.assert_not_called()
