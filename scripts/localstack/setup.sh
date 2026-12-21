#!/usr/bin/env bash
set -Eeuo pipefail

ENDPOINT="http://127.0.0.1:4566"
REGION="ap-south-1"
ENV_DIR=".localstack"
ENV_FILE="${ENV_DIR}/localstack.env"

cd "$(git rev-parse --show-toplevel)"

echo "===== Checking LocalStack ====="

HEALTH="$(curl -fsS "${ENDPOINT}/_localstack/health")"

python -c '
import json, sys
health = json.loads(sys.argv[1])

for service in ("s3", "kms", "dynamodb"):
    status = health["services"].get(service)
    print(f"{service.upper()}: {status}")
    if status not in {"running", "available"}:
        raise SystemExit(f"{service} is not ready (status: {status})")

persistence = health.get("features", {}).get("persistence")
print(f"Persistence: {persistence}")

if persistence != "disabled":
    raise SystemExit("LocalStack persistence must be disabled")
' "$HEALTH"

awslocal() {
    env -u AWS_PROFILE -u AWS_DEFAULT_PROFILE \
        -u AWS_ENDPOINT_URL -u AWS_ENDPOINT_URL_S3 \
        AWS_ACCESS_KEY_ID=test \
        AWS_SECRET_ACCESS_KEY=test \
        AWS_DEFAULT_REGION="$REGION" \
        AWS_EC2_METADATA_DISABLED=true \
        aws --endpoint-url="$ENDPOINT" "$@"
}

KEY_CREATED=0
BUCKET_CREATED=0
ENV_FILE_CREATED=0
SETUP_COMPLETED=0

rollback() {
    local exit_code=$?
    local bucket_cleanup_succeeded=1
    local key_cleanup_succeeded=1

    if (( SETUP_COMPLETED == 1 || exit_code == 0 )); then
        return
    fi

    trap - EXIT
    set +e

    echo
    echo "===== Setup failed: starting rollback ====="

    if (( BUCKET_CREATED == 1 )); then
        echo "Attempting to delete bucket: $BUCKET"

        if awslocal s3api delete-bucket --bucket "$BUCKET"; then
            echo "Bucket deletion completed."
        else
            echo "WARNING: Could not delete bucket: $BUCKET"
            bucket_cleanup_succeeded=0
        fi
    fi

    if (( KEY_CREATED == 1 )); then
        if (( bucket_cleanup_succeeded == 1 )); then
            echo "Attempting to schedule KMS key deletion: $KEY_ARN"

            if awslocal kms schedule-key-deletion \
                --key-id "$KEY_ARN" \
                --pending-window-in-days 7; then
                echo "KMS key deletion scheduled."
            else
                echo "WARNING: Could not schedule KMS key deletion."
                key_cleanup_succeeded=0
            fi
        else
            echo "WARNING: KMS key retained because bucket cleanup failed."
            key_cleanup_succeeded=0
        fi
    fi

    if (( ENV_FILE_CREATED == 1 )); then
        if (( bucket_cleanup_succeeded == 1 && key_cleanup_succeeded == 1 )); then
            if [[ -f "$ENV_FILE" ]]; then
                rm -f "$ENV_FILE"
                echo "Removed environment file."
            fi
        else
            echo "WARNING: Environment file retained for manual recovery."
        fi
    fi

    echo "Rollback attempt finished."
    exit "$exit_code"
}

if [[ -f "$ENV_FILE" ]]; then
    echo "Existing LocalStack environment file found: $ENV_FILE"
    echo "Refusing to overwrite it. Run teardown first."
    exit 1
fi

trap rollback EXIT

BUCKET="cloudsec-documents-it-$(date +%s)-${RANDOM}"

echo
echo "===== Creating KMS key ====="

KEY_ARN="$(
    awslocal kms create-key \
        --description "Temporary CloudSec LocalStack integration-test key" \
        --query 'KeyMetadata.Arn' \
        --output text
)"
KEY_CREATED=1

echo "KMS key: $KEY_ARN"

echo
echo "===== Creating S3 bucket ====="

awslocal s3api create-bucket \
    --bucket "$BUCKET" \
    --create-bucket-configuration "LocationConstraint=${REGION}"
BUCKET_CREATED=1

echo
echo "===== Enabling versioning ====="

awslocal s3api put-bucket-versioning \
    --bucket "$BUCKET" \
    --versioning-configuration Status=Enabled

echo
echo "===== Blocking public access ====="

awslocal s3api put-public-access-block \
    --bucket "$BUCKET" \
    --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

echo
echo "===== Configuring default SSE-KMS encryption ====="

ENCRYPTION_CONFIG="$(
    python -c '
import json, sys
print(json.dumps({
    "Rules": [{
        "ApplyServerSideEncryptionByDefault": {
            "SSEAlgorithm": "aws:kms",
            "KMSMasterKeyID": sys.argv[1]
        },
        "BucketKeyEnabled": True
    }]
}))
' "$KEY_ARN"
)"

awslocal s3api put-bucket-encryption \
    --bucket "$BUCKET" \
    --server-side-encryption-configuration "$ENCRYPTION_CONFIG"

echo
echo "===== Saving local environment ====="

umask 077
mkdir -p "$ENV_DIR"

ENV_FILE_CREATED=1

cat > "$ENV_FILE" <<EOF
export LOCALSTACK_ENDPOINT_URL="${ENDPOINT}"
export LOCALSTACK_S3_BUCKET="${BUCKET}"
export LOCALSTACK_KMS_KEY_ARN="${KEY_ARN}"
EOF

chmod 600 "$ENV_FILE"

echo
echo "===== Verifying resources ====="

awslocal s3api head-bucket --bucket "$BUCKET"

awslocal s3api get-bucket-versioning \
    --bucket "$BUCKET" \
    --query 'Status' \
    --output text

awslocal s3api get-bucket-encryption \
    --bucket "$BUCKET" \
    --query 'ServerSideEncryptionConfiguration.Rules[0].ApplyServerSideEncryptionByDefault' \
    --output json

awslocal kms describe-key \
    --key-id "$KEY_ARN" \
    --query 'KeyMetadata.{Arn:Arn,Enabled:Enabled,State:KeyState}' \
    --output json

SETUP_COMPLETED=1
trap - EXIT

echo
echo "Setup completed."
echo "Environment file: $ENV_FILE"
echo "Bucket: $BUCKET"
echo "KMS key: $KEY_ARN"
echo
echo "Load the environment using:"
echo "source $ENV_FILE"
