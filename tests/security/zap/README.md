# OWASP ZAP Baseline DAST

Pinned image pulled locally:
`ghcr.io/zaproxy/zaproxy@sha256:d0fa70b1d435b883ed66ab97f8b50a5406dc75e9fbaeef80a8884293c8f9437c`

## Safety

- Scan only systems you own or are explicitly authorized to test.
- Use the development frontend or a dedicated test deployment.
- Baseline scanning performs spidering and passive analysis.
- Do not run active/full scans against the shared live environment.
- The initial scan does not authenticate to Cognito-protected API routes.

## Run a baseline scan

From the repository root, set the target to an authorized test frontend:

```bash
export ZAP_TARGET_URL='https://YOUR_AUTHORIZED_TEST_FRONTEND'
mkdir -p tests/security/zap/artifacts

docker run --rm \
  -v "$PWD/tests/security/zap/artifacts:/zap/wrk/:rw" \
  ghcr.io/zaproxy/zaproxy@sha256:d0fa70b1d435b883ed66ab97f8b50a5406dc75e9fbaeef80a8884293c8f9437c \
  zap-baseline.py \
  -t "$ZAP_TARGET_URL" \
  -m 2 \
  -J zap-report.json \
  -r zap-report.html
```

Review alerts manually. A baseline scan is not proof that the application
is secure.

## Active scanning

Active scanning is excluded from this initial harness. Use it only against
an isolated test deployment with explicit authorization and an agreed scope.

Generated reports remain in `artifacts/` and are excluded from Git.
