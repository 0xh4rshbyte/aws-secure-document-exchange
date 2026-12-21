# Tenant Administrator Provisioning Runbook

## Purpose

This runbook describes the controlled bootstrap process for provisioning the initial tenant administrator in the Secure Multi-Tenant Document Exchange Platform.

The provisioning script validates the target Cognito user, checks for an existing active tenant administrator, and conditionally creates the initial tenant membership and corresponding audit records.

The process uses a dedicated, short-lived IAM role rather than the operator's ambient permissions for Cognito and DynamoDB operations.

## Prerequisites

Before running the script, verify the following:

1. The AWS CLI and Python dependencies are configured for the project.
2. The operator is authenticated through the approved `CloudSecurityProjectAdmin` role.
3. The operator's IAM permissions include `sts:AssumeRole` on the exact role ARN:

   `arn:aws:iam::<AWS_ACCOUNT_ID>:role/cloudsec-tenant-admin-provisioner`

   Replace `<AWS_ACCOUNT_ID>` with the target AWS account ID. Do not grant wildcard role-assumption permissions for this operation.

4. The `cloudsec-tenant-admin-provisioner` role trust policy allows the `CloudSecurityProjectAdmin` IAM role to assume it.
5. The target Cognito user exists, is enabled, has `CONFIRMED` status, and has a valid UUID `sub` attribute.
6. The target tenant exists and the provisioning configuration points to the intended AWS account, region, Cognito user pool, and DynamoDB tables.

## IAM Role and Credential Requirements

The dedicated `cloudsec-tenant-admin-provisioner` role has a restricted permissions policy and permissions boundary for the provisioning operation.

Its trust policy must allow the project operator role:

`arn:aws:iam::<AWS_ACCOUNT_ID>:role/CloudSecurityProjectAdmin`

The operator must separately have `sts:AssumeRole` permission on the exact provisioner role ARN. The trust policy and the operator's identity permissions must both permit the role assumption.

After obtaining the original operator identity, the script assumes the dedicated provisioner role using a short-lived session. **All Cognito and DynamoDB operations must use the assumed-role session**, including read-only validation and preflight operations during a dry run.

The original operator ARN is retained as the actor identity in the provisioning audit record. The assumed-role ARN must not replace the original operator identity in that record.

The script does not create, update, attach, detach, or otherwise modify IAM roles, policies, trust policies, or permissions boundaries. IAM access and trust configuration must be managed separately through the approved infrastructure and access-management process.

## Provisioning Procedure

Run commands from the repository root with the project's Python environment activated.

### 1. Dry Run

First execute the provisioning command without `--execute`:

```bash
python -m scripts.provision_tenant_admin --tenant-id tenant-a --cognito-username user@example.com
```

The dry run performs the required Cognito validation and DynamoDB preflight reads using the assumed provisioner role. It does not write membership, audit, or bootstrap-control records.

Review the output and verify that:

- The AWS account and target tenant are correct.
- The intended Cognito user was found and validated.
- No existing active tenant administrator prevents the bootstrap operation.
- The dedicated provisioner role was assumed successfully.
- No unexpected validation or permission errors occurred.

Do not proceed if the target account, tenant, Cognito user, or role identity is incorrect.

### 2. Execute Provisioning

Only after reviewing the dry-run results, execute the operation with the explicit execution flag and tenant confirmation:

```bash
python -m scripts.provision_tenant_admin --tenant-id tenant-a --cognito-username user@example.com --execute --confirm-tenant-id tenant-a
```

The value supplied to `--confirm-tenant-id` must exactly match the value supplied to `--tenant-id`.

The script uses a conditional DynamoDB transaction to create the initial tenant administrator membership, the corresponding audit record, and the bootstrap control record. The transaction protects against duplicate or concurrent bootstrap operations.

If the transaction fails, investigate the reported error before attempting another execution. Do not manually create or modify the membership or bootstrap-control records to bypass the transaction safeguards.

## Safety and Operational Notes

- Always perform a dry run before executing provisioning.
- Use the dedicated `cloudsec-tenant-admin-provisioner` role for both dry-run reads and execution.
- Do not run provisioning with broad ambient administrator permissions as a substitute for the dedicated role.
- Do not bypass the explicit `--execute` and `--confirm-tenant-id` safeguards.
- Do not assume that a successful preflight read guarantees the transaction will succeed. The conditional transaction is the authoritative protection against duplicate bootstrap operations.
- Preserve the original operator ARN in audit records for attribution.
- The script does not modify IAM. Any required role, trust-policy, identity-policy, or permissions-boundary changes must be handled separately.
- Never include AWS access keys, secret keys, session tokens, or other credentials in command-line arguments, logs, documentation, or audit records.

## Troubleshooting

### `sts:AssumeRole` AccessDenied

Verify both sides of role assumption:

- The operator's identity policy allows `sts:AssumeRole` on the exact provisioner role ARN.
- The provisioner role trust policy allows `CloudSecurityProjectAdmin`.
- The operator is authenticated with the expected AWS account and role.

The provisioning script does not repair IAM permissions automatically.

### Cognito Validation Failure

Verify that the Cognito username identifies the intended user and that the user is enabled, confirmed, and has a valid UUID `sub` attribute.

### Existing Active Tenant Administrator

Do not bypass the preflight or conditional transaction. Confirm whether the tenant has already been bootstrapped and follow the approved tenant-administration process.

### DynamoDB Transaction Failure

Review the AWS error and current tenant membership/bootstrap state. Conditional transaction failures can indicate that another provisioning attempt already succeeded or that the bootstrap state changed concurrently. Resolve the underlying condition before retrying.

## Completion

After successful execution, verify the tenant administrator membership and associated audit record through the approved administrative verification process.

Retain the command output and relevant audit evidence according to the project's operational record-retention requirements. Do not retain temporary AWS credentials or session tokens.