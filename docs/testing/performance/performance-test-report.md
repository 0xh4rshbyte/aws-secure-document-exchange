# Performance Test Report

**Project:** AWS Secure Document Exchange
**Environment:** Development
**Region:** ap-south-1
**Test date:** 28 December 2026
**Test scope:** Authenticated API performance, concurrent requests, application latency, infrastructure utilisation and gateway response times.

## 1. Executive Summary

The deployed application successfully handled authenticated read-only API requests during controlled concurrency testing.

No HTTP 5xx responses, observed throttling, or ECS resource saturation occurred during the recorded tests.

Backend measurements indicate healthy application and gateway response times. Browser-observed latency was substantially higher than backend measurements, but the available browser timing information was insufficient to identify its precise cause.

**Overall assessment: PASS for the tested development workload, with browser latency investigation remaining inconclusive.**

## 2. Browser Concurrency Testing

### Test A — 15 concurrent requests

Endpoint: `GET /tenants`

- Requests: 15
- Successful responses: 15
- HTTP errors: 0
- Total duration: 1.580 seconds
- Median latency: 857 ms
- Maximum latency: 1,576 ms

### Test B — 30 concurrent requests

Endpoint: `GET /tenants`

- Requests: 30
- Successful responses: 30
- HTTP errors: 0
- Total duration: 3.703 seconds
- Approximate aggregate throughput: 8.10 requests/second
- Median latency: 2,242 ms
- Maximum latency: 3,698 ms

The increasing latency across the concurrent request results suggests queuing or scheduling effects. The precise layer responsible has not been established.

### Test C — 10 concurrent requests

Endpoint: `GET /tenants`

- Requests: 10
- Successful responses: 10
- HTTP errors: 0
- Fastest observed latency: 212.6 ms
- Slowest observed latency: 707.7 ms
- Median latency: 621.45 ms

## 3. API Gateway Performance

CloudWatch access-log analysis over the 14:20–14:30 UTC window:

| Metric                      |   Result |
| --------------------------- | -------: |
| Successful requests         |       70 |
| Average response latency    | 80.17 ms |
| p50 response latency        |    92 ms |
| p95 response latency        |   188 ms |
| p99 response latency        |   289 ms |
| Maximum response latency    |   289 ms |
| Average integration latency | 54.99 ms |
| p95 integration latency     |   179 ms |
| Maximum integration latency |   258 ms |

These measurements include other traffic in the observation window and are not exclusively attributable to the 30-request test.

## 4. ECS Application Performance

CloudWatch Logs Insights analysis over the same observation window:

| Endpoint          | Requests |  Average |      p50 |       p95 |   Maximum |
| ----------------- | -------: | -------: | -------: | --------: | --------: |
| `/api/v1/tenants` |       50 | 68.33 ms | 54.49 ms | 199.73 ms | 201.99 ms |
| `/health`         |       60 |  0.74 ms |  0.71 ms |   0.91 ms |   1.16 ms |

Application timings were collected using the existing `RequestContextMiddleware`.

These are application-side request durations, not end-to-end client response times.

## 5. Infrastructure Resource Utilisation

ECS service metrics during the observation period:

| Metric                           |             Observed value |
| -------------------------------- | -------------------------: |
| CPU average during test interval |        Approximately 6.16% |
| CPU maximum                      |                     14.04% |
| Memory utilisation               | Approximately 11.46–11.68% |
| Running tasks                    |                          1 |
| Desired tasks                    |                          1 |

No evidence of CPU or memory saturation was observed.

ALB target response time:

- Average observed across available five-minute datapoints: approximately 58–113 ms.
- Maximum observed: approximately 205 ms.
- Target health: Healthy.

## 6. Rate-Limiting Configuration

Live AWS configuration was inspected and matched the Terraform configuration.

**API Gateway stage throttling:**

- Rate limit: 5 requests/second.
- Burst limit: 10 requests.

**AWS WAF rate-based rule:**

- Threshold: 300 requests.
- Evaluation window: 300 seconds.
- Aggregation: Source IP.
- Action: Block.

The configuration was verified, but these tests do not constitute a controlled behavioural verification of either rate limit.

## 7. Browser Timing Investigation

Browser Resource Timing recorded all 10 probe requests.

However, the following fields were unavailable:

- DNS lookup duration.
- TCP connection duration.
- TLS handshake duration.
- Request start timing.
- Response start timing.
- Transfer size.

The API response did not expose a readable `Timing-Allow-Origin` header.

Consequently, browser-side TTFB could not be reliably calculated.

The browser-observed latency was higher than API Gateway and ECS measurements. The available evidence does not establish whether the additional delay originated from client scheduling, connection handling, network conditions, or another layer.

## 8. Findings

| Finding                            | Assessment                     |
| ---------------------------------- | ------------------------------ |
| Authenticated API availability     | PASS                           |
| 15-request concurrency test        | PASS                           |
| 30-request concurrency test        | PASS                           |
| 10-request concurrency test        | PASS                           |
| API Gateway latency                | PASS                           |
| ECS application latency            | PASS                           |
| ECS CPU/memory saturation          | Not observed                   |
| ALB target health                  | PASS                           |
| Rate-limit configuration           | Configuration verified         |
| Rate-limit behavioural enforcement | Not yet verified               |
| Browser end-to-end latency         | Further investigation required |
| Browser TTFB visibility            | Limited                        |

## 9. Limitations

1. Concurrency tests used read-only GET requests. They do not establish write-path performance.
2. The sample sizes are insufficient to establish production capacity or sustained throughput.
3. API Gateway and ECS aggregate measurements cover the same observation window but do not represent perfectly correlated request samples.
4. No long-duration soak test or controlled saturation test was performed.
5. Browser Resource Timing restrictions prevented reliable decomposition of end-to-end latency.
6. Development-environment measurements should not be presented as production SLA guarantees.

## 10. Final Assessment

The application demonstrated successful authenticated request handling under controlled, low-volume concurrency testing.

API Gateway, ECS application timing, ALB response measurements, and infrastructure utilisation showed no evidence of backend saturation.

The observed browser latency discrepancy remains unresolved. Further investigation would require more precise request correlation and browser timing visibility.

**Result: Development performance validation completed for the tested workload. Production capacity and SLA claims remain unverified.**
