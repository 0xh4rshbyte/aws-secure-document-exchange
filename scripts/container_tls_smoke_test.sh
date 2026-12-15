#!/usr/bin/env bash
set -Eeuo pipefail

IMAGE="${1:-}"
if [[ -z "$IMAGE" ]]; then
    echo "Usage: $0 <docker-image>"
    exit 2
fi

for command in docker openssl python3; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "ERROR: Required command not found: $command" >&2
        exit 2
    fi
done

if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
    echo "ERROR: Docker image does not exist locally: $IMAGE" >&2
    exit 2
fi

# Verify the production CA is baked into the image before the ephemeral
# smoke-test CA is mounted over the same path.
docker run --rm \
    --entrypoint python \
    "$IMAGE" \
    -c 'from pathlib import Path; import ssl; ca = Path("/app/app/trust/private-root-ca.crt"); assert ca.is_file() and ca.stat().st_size > 0, "Production CA certificate is missing from image"; ssl.create_default_context(cafile=str(ca))'

echo "Production image CA certificate: PASS"

TRUST_PATH="app/trust/private-root-ca.crt"
if [[ ! -f "$TRUST_PATH" ]]; then
    echo "ERROR: Required public CA trust file is missing: $TRUST_PATH" >&2
    exit 2
fi

umask 077
TEMP_DIR="$(mktemp -d)"
CONTAINER_NAME="cloudsec-tls-smoke-${RANDOM}-${RANDOM}"
HOST_PORT=""

cleanup() {
    local status=$?
    if [[ -n "${CONTAINER_NAME:-}" ]]; then
        docker rm --force "$CONTAINER_NAME" >/dev/null 2>&1 || true
    fi
    if [[ -n "${TRUST_DIR:-}" && -d "$TRUST_DIR" ]]; then
        rm -rf -- "$TRUST_DIR"
    fi
    if [[ -n "${TEMP_DIR:-}" && -d "$TEMP_DIR" ]]; then
        rm -rf -- "$TEMP_DIR"
    fi
    exit "$status"
}
trap cleanup EXIT INT TERM

CA_KEY="$TEMP_DIR/test-ca.key"
CA_CERT="$TEMP_DIR/test-ca.crt"
SERVER_KEY="$TEMP_DIR/server.key"
SERVER_CSR="$TEMP_DIR/server.csr"
SERVER_CERT="$TEMP_DIR/server.crt"
EXT_FILE="$TEMP_DIR/server.ext"
CA_EXT_FILE="$TEMP_DIR/ca.ext"
ENV_FILE="$TEMP_DIR/container.env"

openssl genpkey -algorithm RSA \
    -pkeyopt rsa_keygen_bits:2048 \
    -out "$CA_KEY" >/dev/null 2>&1

cat > "$CA_EXT_FILE" <<'EOF'
[v3_ca]
basicConstraints = critical, CA:TRUE
keyUsage = critical, keyCertSign, cRLSign
subjectKeyIdentifier = hash
EOF

openssl req -x509 -new \
    -key "$CA_KEY" \
    -sha256 \
    -days 2 \
    -subj "/CN=CloudSec Ephemeral Smoke Test CA" \
    -extensions v3_ca \
    -config "$CA_EXT_FILE" \
    -out "$CA_CERT"

openssl req -new -newkey rsa:2048 -nodes \
    -keyout "$SERVER_KEY" \
    -out "$SERVER_CSR" \
    -subj "/CN=localhost" >/dev/null 2>&1

cat > "$EXT_FILE" <<'EOF'
[v3_server]
basicConstraints = critical, CA:FALSE
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid,issuer
subjectAltName = DNS:localhost
EOF

openssl x509 -req \
    -in "$SERVER_CSR" \
    -CA "$CA_CERT" \
    -CAkey "$CA_KEY" \
    -CAcreateserial \
    -out "$SERVER_CERT" \
    -days 2 \
    -sha256 \
    -extensions v3_server \
    -extfile "$EXT_FILE" >/dev/null 2>&1

TRUST_DIR="$(mktemp -d)"
chmod 0755 "$TRUST_DIR"
install -m 0644 "$CA_CERT" "$TRUST_DIR/private-root-ca.crt"

python3 - "$SERVER_CERT" "$SERVER_KEY" "$ENV_FILE" <<'PYTHON'
import json
import os
import sys
from pathlib import Path

certificate = Path(sys.argv[1]).read_text()
private_key = Path(sys.argv[2]).read_text()
destination = Path(sys.argv[3])

payload = {
    "certificate_pem": certificate,
    "private_key_pem": private_key,
}

with destination.open("w", encoding="utf-8") as stream:
    stream.write("ECS_TLS_BUNDLE=" + json.dumps(payload, separators=(",", ":")) + "\n")
    stream.write("COGNITO_REGION=ap-south-1\n")
    stream.write("COGNITO_USER_POOL_ID=ap-south-1_0000000000\n")
    stream.write("COGNITO_API_CLIENT_ID=smoketestclient123\n")

os.chmod(destination, 0o600)
PYTHON

HOST_PORT="$(python3 - <<'PYTHON'
import socket

with socket.socket() as sock:
    sock.bind(("127.0.0.1", 0))
    print(sock.getsockname()[1])
PYTHON
)"

echo "Starting container smoke test for image: $IMAGE"

docker run --detach \
    --name "$CONTAINER_NAME" \
    --env-file "$ENV_FILE" \
    --publish "127.0.0.1:${HOST_PORT}:8080" \
    --mount "type=bind,src=${TRUST_DIR}/private-root-ca.crt,dst=/app/app/trust/private-root-ca.crt,readonly" \
    --read-only \
    --tmpfs /tmp:rw,noexec,nosuid,nodev,size=64m \
    --cap-drop ALL \
    --security-opt no-new-privileges:true \
    --health-interval 2s \
    --health-timeout 5s \
    --health-retries 5 \
    --health-start-period 5s \
    --user 10001:10001 \
    "$IMAGE" >/dev/null

HEALTH_STATUS="starting"
for attempt in $(seq 1 45); do
    HEALTH_STATUS="$(docker inspect \
        --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}missing{{end}}' \
        "$CONTAINER_NAME" 2>/dev/null || printf 'unavailable')"

    if [[ "$HEALTH_STATUS" == "healthy" ]]; then
        break
    fi

    if [[ "$HEALTH_STATUS" == "unhealthy" || "$HEALTH_STATUS" == "missing" ]]; then
        echo "ERROR: Container health check status: $HEALTH_STATUS" >&2
        docker logs "$CONTAINER_NAME" >&2 || true
        docker inspect --format '{{json .State.Health.Log}}' "$CONTAINER_NAME" >&2 || true
        exit 1
    fi

    sleep 2
done

if [[ "$HEALTH_STATUS" != "healthy" ]]; then
    echo "ERROR: Container did not become healthy; final status: $HEALTH_STATUS" >&2
    docker logs "$CONTAINER_NAME" >&2 || true
    docker inspect --format '{{json .State.Health.Log}}' "$CONTAINER_NAME" >&2 || true
    exit 1
fi

python3 - "$HOST_PORT" "$CA_CERT" <<'PYTHON'
import ssl
import sys
import time
import urllib.error
import urllib.request

port = int(sys.argv[1])
context = ssl.create_default_context(cafile=sys.argv[2])
url = f"https://localhost:{port}/health"
last_error = None

for _ in range(20):
    try:
        request = urllib.request.Request(url, method="GET")
        with urllib.request.urlopen(request, context=context, timeout=3) as response:
            body = response.read()
            if response.status != 200:
                raise RuntimeError(f"Unexpected HTTP status: {response.status}")

            import json
            payload = json.loads(body)
            if payload.get("status") != "healthy":
                raise RuntimeError("Health endpoint returned an unexpected payload")

            print("HTTPS health endpoint: PASS")
            print("Certificate verification: PASS")
            print("HTTP response: 200")
            break
    except (OSError, urllib.error.URLError, RuntimeError) as exc:
        last_error = exc
        time.sleep(1)
else:
    raise SystemExit(f"ERROR: HTTPS health endpoint verification failed: {last_error}")
PYTHON

echo "Container Docker health check: PASS"
echo "Non-root execution: configured as UID/GID 10001"
echo "Read-only root filesystem: enabled"
echo "Temporary TLS material: removed during cleanup"
echo "Container TLS smoke test: PASS"
