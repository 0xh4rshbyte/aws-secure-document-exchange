# Operator IAM Policy Evidence Manifest

**Evidence status:** Local repository snapshots and proposals. The proposed
documents are not deployed by this documentation step.

SHA-256 hashes are calculated over the exact preserved JSON files.

## Observed live customer-managed policy snapshots

| Policy snapshot | Observed default version | SHA-256 |
|---|---:|---|
| `CloudSec-IAM-Lifecycle.json` | v6 | `23a1eaeaca121d417f41c6a0b9bca7623e01b9a5186a76119da0dbb0e09c2881` |
| `CloudSec-Identity-API-Data.json` | v10 | `7675276c81659afd57093938a1e7016a53c9ec731177458b0fd80c31fc159c18` |
| `CloudSec-Monitoring-Security.json` | v7 | `5497124d12b04b45b72a15b3e1907748a952bf7fa602d6b9d6d726ef601ba5f3` |
| `CloudSec-Networking-Compute.json` | v5 | `a31847212befc02cf294885123b46c72b6ea2007e626f0d0df493312f943fead` |
| `CloudSec-PassRole.json` | v1 | `447e302587aae85068e69fa4ba2560a27e30bb836254d72d371be35b1c1ccd47` |
| `CloudSec-SSM-Signer.json` | v4 | `8aa2b2f5c09c41f4dc28a966610f3d8ffe33283a1e93beaf4f6f8feb07cada02` |
| `CloudSec-Serverless.json` | v4 | `72dcbe88d56307b145cf7c787d5016b9bbe6b231cc9fbcd6e6ba02d329ba5db0` |
| `CloudSec-Storage-KMS.json` | v7 | `47a7824063c83a9deaec11f5ea66acd864b0471d1adf148e8a94880211cb88e5` |

These are historical AWS exports. They do not establish current AWS policy
versions, attachments, or effective permissions.

## Preserved local proposal files

The table records hashes for all 17 preserved proposal files: 12 documents in the active proposed policy set and five superseded original snapshots. The superseded snapshots are retained for historical comparison and are not substitutes for the revised documents.

| Preserved proposal document | SHA-256 |
|---|---|
| `CloudSec-BoundaryAdministrator-PolicyCreation-proposed-v1.json` | `38f6a93a06daabc64db266262aad2ccb5442c7b7020972a2003584fd0e392344` |
| `CloudSec-IAM-Lifecycle-proposed-v11.json` | `92be28a616d17412f3deaa837b3b525be06a17c0eaff699442b5e992cf550538` |
| `CloudSec-Monitoring-Audit-proposed-v1.json` | `f5009984a43dd2d511352888b87ce71ef13ab9fbd094472504f59a1331be7017` |
| `CloudSec-Monitoring-EdgeSecurity-proposed-v1.json` | `264fd8822822eab1c8eeb018e423543080d0d82a771c568e540b7e054c36ee29` |
| `CloudSec-Monitoring-EdgeSecurity-proposed-v2.json` | `dee887593b803e4225f0228b7fe7f731739caf69171496b44d64cbf24892339e` |
| `CloudSec-Monitoring-Observability-proposed-v1.json` | `d9abad24c2587afa75fb4f6094a84daa34b4e951660841a5f6ae7cb739ef4994` |
| `CloudSec-Monitoring-Observability-proposed-v2.json` | `5db0ae0d604feaf255d519856046b9d95d125afcff0394d6eb2f10d2a1f3c22e` |
| `CloudSec-Monitoring-Security-proposed-v8.json` | `3d513876cdc770f329d5a6659a9ffd687a21f91d25323fd3f94b53322d639cb3` |
| `CloudSec-TerraformProvisioner-OIDCProvider-PrivilegedMaintenance-proposed-v1.json` | `b275c38cb953abb8a1339a5be351355613c8867ccff20bbd6317c3201f2c9dd8` |
| `CloudSec-TerraformProvisioner-OIDCProvider-proposed-v1.json` | `18bfa137679313e30d7954f8469324412b10dcb30fbd8e543026a2bee7e40f6e` |
| `CloudSec-TerraformProvisioner-OIDCProvider-proposed-v2.json` | `90b5fdb666e72c141d0cf4d19aa981593b2e2d896474204d82437701edde1419` |
| `CloudSec-TerraformProvisioner-RoleGovernance-Core-proposed-v1.json` | `3d952c06bc8ff844ae92bfaa6edb5119cd283b769ec9dfd833097edd6c7e1cc3` |
| `CloudSec-TerraformProvisioner-RoleGovernance-Core-proposed-v2.json` | `26c67ed982b15a3b1e17fd92007d9d694b6f26c80d0b45b102ecdb070b2ff9ee` |
| `CloudSec-TerraformProvisioner-RoleGovernance-GitHub-proposed-v1.json` | `01d49b99010d55c8ac5ce4345bf908e2d613a78fbce2b73d0fc9391d6eb6c123` |
| `CloudSec-TerraformProvisioner-RoleGovernance-GitHub-proposed-v2.json` | `a3954f2c5d682c58ed4e8f45bb6f5ac8167eebff93a18fb47e5d34e8ced5a4ae` |
| `CloudSec-TerraformProvisioner-Teardown-proposed-v1.json` | `608cd19c60fe3fa1acf524e13090b6ac838c0d98ebc0e09d49a0f7a8881c9cca` |
| `CloudSec-TerraformProvisioner-TrustAdministration-proposed-v1.json` | `cab559b67e35faa5fbc4ea1c6e3a46118325ce4e5de19c6108886afcb35f1223` |

## Superseded historical proposal evidence

The following hashes and validation result refer to an earlier proposal set.
These names are retained as historical audit evidence and are not the current
proposal filenames.

| Historical proposal document | SHA-256 |
|---|---|
| `CloudSec-IAM-Lifecycle-proposed-v10.json` | `1f96ce98ab42847854d6918784efe72f1dcaf5019e66cb0f52c866e89a3619fa` |
| `CloudSec-IAM-RoleCreation-Core-proposed-v2.json` | `c2fff1deac9cdcc4866a0a8da8faa4d96e32563a8df18b39a456874963e3e99b` |
| `CloudSec-IAM-RoleCreation-GitHub-proposed-v2.json` | `e89e9f2a52c2994bf784ea9dc32220b5e76a88cb4334eb3a8924832e58475ffb` |
| `CloudSec-BoundaryPolicy-Bootstrap-proposed-v1.json` | `38f6a93a06daabc64db266262aad2ccb5442c7b7020972a2003584fd0e392344` |

The earlier Access Analyzer result reported zero findings for those four
historical proposal documents only. It does not validate the current proposal
set or the revisions recorded above.

## Evidence interpretation

- Live files are policy-version snapshots exported from AWS during the IAM audit.
- The live policy versions are observed default versions at export time, not a
  guarantee of current AWS state.
- The original ten proposal files are retained unchanged as historical local
  snapshots. Five revised documents and two additional split documents form
  the seven new proposal files.
- The revised and newly split proposals are local policy documents, not evidence
  of deployment or effective permissions.
- The user subsequently reported detaching `AdministratorAccess`; current AWS
  attachment state has not been re-exported in this local review.
- Access Analyzer validation of the four superseded proposals must not be
  represented as validation of the current proposals.
- Re-run IAM Access Analyzer and policy simulation against the current proposal
  set before any migration.
- Re-export live policy versions and attachments before any future IAM migration.
