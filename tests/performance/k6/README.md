# k6 API Performance Tests

Authenticated, read-only tests against `GET /tenants`.

## Requirements

- Docker
- A short-lived Cognito bearer token
- Authorized access to the development API

Pinned image:
`grafana/k6@sha256:d41bb79cd8de5a7ad619b53570e3712633e8bff0937010a5c6c57a4747e7a276`

## Configure

Run from the repository root:

```bash
export K6_BASE_URL='https://i7xunlptu4.execute-api.ap-south-1.amazonaws.com/api/api/v1'
read -rsp 'Short-lived Cognito bearer token: ' K6_BEARER_TOKEN
printf '\\n'
export K6_BEARER_TOKEN
```

Do not place tokens in scripts, command-line arguments, reports, or Git.

## Smoke: 5 requests

```bash
docker run --rm \
  --user "$(id -u):$(id -g)" \
  -e K6_BASE_URL \
  -e K6_BEARER_TOKEN \
  -e K6_PROFILE=smoke \
  -v "$PWD/tests/performance/k6:/scripts:ro" \
  grafana/k6@sha256:d41bb79cd8de5a7ad619b53570e3712633e8bff0937010a5c6c57a4747e7a276 \
  run --include-system-env-vars /scripts/api-readonly.js
```

## Baseline: 1 request/second for 30 seconds

Use the same command with `-e K6_PROFILE=baseline`.

## Controlled load: 3 requests/second for 60 seconds

Use the same command with `-e K6_PROFILE=load`.

The controlled profile remains below the configured API Gateway rate of
5 requests/second. Do not increase the rate against the shared development
environment without explicitly planning and authorizing the test.

## Cleanup

```bash
unset K6_BEARER_TOKEN
unset K6_BASE_URL
```

## Interpretation

The script checks for HTTP 200, JSON content type, less than 1% failed HTTP
requests, and p95 latency below 2 seconds. A pass applies only to the tested
profile and does not establish production capacity or an SLA.
