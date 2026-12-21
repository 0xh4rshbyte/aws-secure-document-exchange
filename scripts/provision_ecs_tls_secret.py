from __future__ import annotations

import argparse
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from uuid import uuid4

import boto3
from botocore.exceptions import BotoCoreError, ClientError
from cryptography import x509
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec, ed25519, ed448, padding, rsa
from cryptography.x509.oid import ExtendedKeyUsageOID


REQUIRED_DNS_NAMES = {"localhost", "ecs.cloudsec.internal"}
REQUIRED_BUNDLE_KEYS = {"certificate_pem", "private_key_pem"}


class ProvisioningError(Exception):
    """Safe, user-facing provisioning failure."""


def _reject_duplicate_keys(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
    result = {}
    for key, value in pairs:
        if key in result:
            raise ProvisioningError("TLS bundle contains duplicate JSON properties.")
        result[key] = value
    return result


def _verify_signature(
    certificate: x509.Certificate,
    public_key: Any,
) -> None:
    signature = certificate.signature
    data = certificate.tbs_certificate_bytes
    algorithm = certificate.signature_hash_algorithm

    if isinstance(public_key, rsa.RSAPublicKey):
        public_key.verify(signature, data, padding.PKCS1v15(), algorithm)
    elif isinstance(public_key, ec.EllipticCurvePublicKey):
        public_key.verify(signature, data, ec.ECDSA(algorithm))
    elif isinstance(public_key, (ed25519.Ed25519PublicKey, ed448.Ed448PublicKey)):
        public_key.verify(signature, data)
    else:
        raise ProvisioningError("Unsupported certificate signing key algorithm.")


def _validate_certificate_chain(
    certificate: x509.Certificate,
    root: x509.Certificate,
) -> None:
    now = datetime.now(timezone.utc)

    if not certificate.not_valid_before_utc <= now <= certificate.not_valid_after_utc:
        raise ProvisioningError("TLS server certificate is not currently valid.")

    if not root.not_valid_before_utc <= now <= root.not_valid_after_utc:
        raise ProvisioningError("Local root CA certificate is not currently valid.")

    if certificate.issuer != root.subject:
        raise ProvisioningError(
            "TLS certificate issuer does not match the supplied root CA."
        )

    try:
        root_constraints = root.extensions.get_extension_for_class(
            x509.BasicConstraints
        ).value
        root_usage = root.extensions.get_extension_for_class(x509.KeyUsage).value
    except x509.ExtensionNotFound as exc:
        raise ProvisioningError("Root CA is missing required CA extensions.") from exc

    if not root_constraints.ca or not root_usage.key_cert_sign:
        raise ProvisioningError("Supplied root certificate is not a valid signing CA.")

    try:
        leaf_constraints = certificate.extensions.get_extension_for_class(
            x509.BasicConstraints
        ).value
        leaf_usage = certificate.extensions.get_extension_for_class(x509.KeyUsage).value
        extended_usage = certificate.extensions.get_extension_for_class(
            x509.ExtendedKeyUsage
        ).value
    except x509.ExtensionNotFound as exc:
        raise ProvisioningError(
            "TLS certificate is missing required extensions."
        ) from exc

    if leaf_constraints.ca:
        raise ProvisioningError("TLS server certificate must not be a CA certificate.")

    if not leaf_usage.digital_signature or not leaf_usage.key_encipherment:
        raise ProvisioningError("TLS certificate has unsuitable key usage.")

    if ExtendedKeyUsageOID.SERVER_AUTH not in extended_usage:
        raise ProvisioningError(
            "TLS certificate is not authorized for server authentication."
        )

    try:
        san = certificate.extensions.get_extension_for_class(
            x509.SubjectAlternativeName
        ).value
    except x509.ExtensionNotFound as exc:
        raise ProvisioningError(
            "TLS certificate has no subject alternative names."
        ) from exc

    dns_names = set(san.get_values_for_type(x509.DNSName))
    missing_names = REQUIRED_DNS_NAMES - dns_names
    if missing_names:
        raise ProvisioningError(
            "TLS certificate is missing required DNS SAN entries: "
            + ", ".join(sorted(missing_names))
        )

    try:
        _verify_signature(root, root.public_key())
        _verify_signature(certificate, root.public_key())
    except Exception as exc:
        if isinstance(exc, ProvisioningError):
            raise
        raise ProvisioningError(
            "TLS certificate chain signature verification failed."
        ) from exc


def load_and_validate_bundle(
    bundle_path: Path,
    ca_path: Path,
) -> dict[str, str]:
    """Load and validate the exact TLS bundle expected by the ECS entrypoint."""
    try:
        raw = bundle_path.read_text(encoding="utf-8")
        bundle = json.loads(raw, object_pairs_hook=_reject_duplicate_keys)
    except ProvisioningError:
        raise
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise ProvisioningError("Unable to read or parse the TLS bundle.") from exc

    if not isinstance(bundle, dict) or set(bundle) != REQUIRED_BUNDLE_KEYS:
        raise ProvisioningError(
            "TLS bundle must contain exactly certificate_pem and private_key_pem."
        )

    certificate_pem = bundle["certificate_pem"]
    private_key_pem = bundle["private_key_pem"]

    if not isinstance(certificate_pem, str) or not certificate_pem.startswith(
        "-----BEGIN CERTIFICATE-----"
    ):
        raise ProvisioningError("TLS bundle certificate PEM is invalid.")

    if not isinstance(private_key_pem, str) or not (
        private_key_pem.startswith("-----BEGIN " + "PRIVATE KEY-----")
        or private_key_pem.startswith("-----BEGIN RSA " + "PRIVATE KEY-----")
    ):
        raise ProvisioningError("TLS bundle private-key PEM is invalid.")

    try:
        root_pem = ca_path.read_bytes()
        certificate = x509.load_pem_x509_certificate(certificate_pem.encode("ascii"))
        root = x509.load_pem_x509_certificate(root_pem)
        private_key = serialization.load_pem_private_key(
            private_key_pem.encode("ascii"),
            password=None,
        )
    except (OSError, UnicodeError, ValueError, TypeError) as exc:
        raise ProvisioningError(
            "Unable to parse TLS certificate, key or root CA."
        ) from exc

    certificate_public_key = certificate.public_key().public_bytes(
        serialization.Encoding.DER,
        serialization.PublicFormat.SubjectPublicKeyInfo,
    )
    private_public_key = private_key.public_key().public_bytes(
        serialization.Encoding.DER,
        serialization.PublicFormat.SubjectPublicKeyInfo,
    )

    if certificate_public_key != private_public_key:
        raise ProvisioningError(
            "TLS private key does not match the server certificate."
        )

    _validate_certificate_chain(certificate, root)

    return {
        "certificate_pem": certificate_pem,
        "private_key_pem": private_key_pem,
    }


def validate_kms_arn(kms_arn: str, region: str) -> None:
    pattern = r"^arn:[a-z0-9-]+:kms:([a-z0-9-]+):\d{12}:key/[A-Za-z0-9-]+$"
    match = re.fullmatch(pattern, kms_arn)
    if not match or match.group(1) != region:
        raise ProvisioningError(
            "Expected KMS key ARN is invalid or in the wrong region."
        )


def validate_secret_arn(
    secret_arn: str,
    *,
    secret_id: str,
    expected_kms_key_arn: str,
    region: str,
) -> None:
    """Ensure the target secret ARN identifies the exact expected resource."""
    kms_match = re.fullmatch(
        r"^arn:([^:]+):kms:([^:]+):(\d{12}):key/[A-Za-z0-9-]+$",
        expected_kms_key_arn,
    )
    if not kms_match:
        raise ProvisioningError("Expected KMS key ARN is invalid.")

    expected_partition, expected_region, expected_account = kms_match.groups()

    if expected_region != region:
        raise ProvisioningError("Expected KMS key ARN is in the wrong region.")

    secret_match = re.fullmatch(
        r"^arn:([^:]+):secretsmanager:([^:]+):(\d{12}):secret:(.+)-([A-Za-z0-9]{6})$",
        secret_arn,
    )
    if not secret_match:
        raise ProvisioningError("Target secret ARN has an invalid format.")

    partition, secret_region, account, resource_name, _ = secret_match.groups()

    if partition != expected_partition:
        raise ProvisioningError("Target secret ARN uses the wrong AWS partition.")

    if secret_region != region:
        raise ProvisioningError("Target secret ARN is in the wrong region.")

    if account != expected_account:
        raise ProvisioningError("Target secret ARN belongs to the wrong AWS account.")

    if resource_name != secret_id:
        raise ProvisioningError(
            "Target secret ARN does not match the expected secret name."
        )


def upload_secret(
    *,
    bundle: dict[str, str],
    profile: str,
    region: str,
    secret_id: str,
    expected_kms_key_arn: str,
) -> None:
    """Verify the existing secret's KMS key and upload one new secret version."""
    validate_kms_arn(expected_kms_key_arn, region)

    session = boto3.Session(profile_name=profile, region_name=region)
    client = session.client("secretsmanager", region_name=region)

    try:
        metadata = client.describe_secret(SecretId=secret_id)
    except ClientError as exc:
        code = exc.response.get("Error", {}).get("Code", "AWS error")
        raise ProvisioningError(
            f"Unable to describe the target Secrets Manager secret ({code})."
        ) from exc
    except BotoCoreError as exc:
        raise ProvisioningError("Unable to contact AWS Secrets Manager.") from exc

    if metadata.get("DeletedDate") is not None:
        raise ProvisioningError("Target secret is pending deletion.")

    actual_kms_key = metadata.get("KmsKeyId")
    if actual_kms_key != expected_kms_key_arn:
        raise ProvisioningError(
            "Target secret KMS key does not exactly match the expected KMS key ARN."
        )

    secret_arn = metadata.get("ARN", "")
    validate_secret_arn(
        secret_arn,
        secret_id=secret_id,
        expected_kms_key_arn=expected_kms_key_arn,
        region=region,
    )

    secret_string = json.dumps(bundle, separators=(",", ":"))

    try:
        response = client.put_secret_value(
            SecretId=secret_id,
            SecretString=secret_string,
            ClientRequestToken=str(uuid4()),
        )
    except ClientError as exc:
        code = exc.response.get("Error", {}).get("Code", "AWS error")
        raise ProvisioningError(
            f"Secrets Manager rejected the new secret version ({code})."
        ) from exc
    except BotoCoreError as exc:
        raise ProvisioningError("Unable to upload the new secret version.") from exc

    print("Secret version uploaded successfully.")
    print(f"Secret ARN: {response.get('ARN', secret_arn)}")
    print(f"Version ID: {response.get('VersionId', 'not returned')}")
    print("Secret material was not displayed.")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Validate and securely provision the ECS backend TLS secret."
    )
    parser.add_argument(
        "--bundle",
        type=Path,
        default=Path("certs/ecs-tls-bundle.json"),
    )
    parser.add_argument(
        "--ca-cert",
        type=Path,
        default=Path("certs/root-ca.crt"),
    )
    parser.add_argument("--profile", default="cloudsec-project")
    parser.add_argument("--region", default="ap-south-1")
    parser.add_argument("--secret-id", required=True)
    parser.add_argument("--expected-kms-key-arn", required=True)
    parser.add_argument(
        "--apply",
        action="store_true",
        help="Actually upload after validation and exact interactive confirmation.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)

    try:
        bundle = load_and_validate_bundle(args.bundle, args.ca_cert)
        validate_kms_arn(args.expected_kms_key_arn, args.region)
    except ProvisioningError as exc:
        print(f"VALIDATION FAILED: {exc}", file=sys.stderr)
        return 1

    print("TLS bundle validation: PASS")
    print("Private key matches certificate: PASS")
    print("Certificate chain and validity: PASS")
    print("Required DNS SANs: PASS")
    print("Expected KMS ARN format and region: PASS")

    if not args.apply:
        print("DRY RUN: no AWS session created and no AWS API calls made.")
        print("No secret was uploaded.")
        return 0

    confirmation = input(f'Type exactly "UPLOAD {args.secret_id}" to continue: ')
    if confirmation != f"UPLOAD {args.secret_id}":
        print("Upload cancelled. No AWS API calls made.")
        return 0

    try:
        upload_secret(
            bundle=bundle,
            profile=args.profile,
            region=args.region,
            secret_id=args.secret_id,
            expected_kms_key_arn=args.expected_kms_key_arn,
        )
    except ProvisioningError as exc:
        print(f"UPLOAD FAILED: {exc}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
