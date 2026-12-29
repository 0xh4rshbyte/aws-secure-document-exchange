# AWS WAF Sensitive Header Log Redaction

**Project:** AWS Secure Document Exchange
**Environment:** Development (`ap-south-1`)
**Finding:** Sensitive Cognito token exposed in AWS WAF logs
**Status:** Remediated and live-verified
**Date:** 29 December 2026

## 1. Executive Summary

During a security review of AWS WAF logging, a Cognito ID token was found in plaintext within logged HTTP request headers.

The WAF logging configuration redacted the standard `authorization` header but did not redact the custom `x-cognito-id-token` header used by the application.

The logging configuration was updated through Terraform to redact both headers. A subsequent test using a dummy header value confirmed that AWS WAF logs now record the custom header value as `REDACTED`.

## 2. Finding and Impact

### Original condition

The live WAF logging configuration contained only:

```json
[
  {
    "SingleHeader": {
      "Name": "authorization"
    }
  }
]
```

Inspection of existing WAF log events revealed that `x-cognito-id-token` values were recorded in plaintext.

### Security impact

Cognito ID tokens are bearer credentials containing authentication claims. Exposure in centralized logs can increase the risk of unauthorized access if log readers or downstream systems are compromised.

The previously exposed token was treated as compromised. The remediation does not retroactively redact historical log events.

## 3. Root Cause

The Terraform resource `aws_wafv2_web_acl_logging_configuration.application` in:

`terraform/environments/dev/workloads/waf-logging.tf`

configured redaction for `authorization` but omitted the application's custom authentication header, `x-cognito-id-token`.

The application-specific header was therefore not covered by the original WAF logging redaction configuration.

## 4. Remediation

Added the following redaction rule to the existing Terraform logging configuration:

```hcl
redacted_fields {
  single_header {
    name = "authorization"
  }
}

redacted_fields {
  single_header {
    name = "x-cognito-id-token"
  }
}
```

The existing `authorization` redaction was retained.

### Deployment scope

A targeted Terraform plan was generated for:

`aws_wafv2_web_acl_logging_configuration.application`

Plan summary:

| Action | Count |
|---|---:|
| Resources added | 0 |
| Resources changed | 1 |
| Resources destroyed | 0 |

The targeted plan was applied successfully.

Terraform reported:

```text
Apply complete! Resources: 0 added, 1 changed, 0 destroyed.
```

No application deployment was required.

## 5. Verification Evidence

### 5.1 Live AWS configuration

The AWS WAF `get-logging-configuration` API returned both configured redaction fields:

```json
[
  {
    "SingleHeader": {
      "Name": "authorization"
    }
  },
  {
    "SingleHeader": {
      "Name": "x-cognito-id-token"
    }
  }
]
```

**Result: PASS**

### 5.2 Controlled test request

An unauthenticated request was sent to:

`GET /api/api/v1/tenants`

The request included a harmless dummy value in the `x-cognito-id-token` header. No real Cognito token was used.

Response:

```text
HTTP 401
```

The corresponding AWS WAF log event showed:

```json
{
  "action": "ALLOW",
  "method": "GET",
  "cognito_header": "REDACTED"
}
```

The request was allowed through WAF logging evaluation and rejected by the application's authentication layer, as expected.

**Result: PASS**

### 5.3 Verification summary

| Control | Result |
|---|---|
| Authorization header redaction configured | PASS |
| Custom Cognito header redaction configured | PASS |
| Terraform targeted apply successful | PASS |
| Live AWS configuration verified | PASS |
| Dummy-header log redaction verified | PASS |
| Application authentication rejected unauthenticated request | PASS |

## 6. Historical Log Considerations

WAF redaction applies to newly generated log events. It does not modify previously stored log records.

Historical events containing plaintext authentication tokens must therefore be treated as sensitive security data.

Recommended follow-up actions:

- Restrict access to the WAF CloudWatch log group using least-privilege IAM policies.
- Review log retention settings and remove historical exposed records when permitted by the applicable retention and audit requirements.
- Avoid copying authentication tokens or raw WAF events into tickets, terminal transcripts, or chat systems.
- Review other custom authentication headers whenever application authentication mechanisms change.

## 7. Final Assessment

The identified WAF sensitive-header logging issue has been remediated and verified against the live AWS configuration and a controlled test request.

The fix protects future WAF log events from exposing values in both the standard `authorization` header and the custom `x-cognito-id-token` header.

**Final status: REMEDIATED — LIVE VERIFICATION PASSED**

Historical log exposure remains a separate retention and access-control consideration.
