# Container Image Security Assessment

**Assessment date:** 28 December 2026
**Project:** AWS Secure Document Exchange
**Environment:** Development
**Region:** ap-south-1
**Assessment type:** Deployed container vulnerability and runtime-hardening review

## 1. Executive Summary

The deployed ECS application image was inspected for known vulnerabilities, application exposure, Linux privileges, filesystem permissions, and runtime hardening.

The assessment confirms that the application uses several effective container security controls:

- Non-root execution.
- Read-only root filesystem.
- All Linux capabilities dropped in the ECS task definition.
- Restricted temporary filesystem.
- Restricted network egress.
- Tenant-aware application authorization.

However, the deployed image contains unresolved Debian security findings, including multiple HIGH-severity findings reported by Trivy.

No application-level exploitation path was demonstrated during this assessment.

**Overall verdict: Security hardening controls verified, with residual container-image vulnerabilities requiring documented risk acceptance or future remediation.**

## 2. Deployed Image Identity

| Attribute | Verified value |
|---|---|
| ECS cluster | cloudsec-application-cluster |
| ECS service | cloudsec-document-api |
| Task definition | Revision 8 |
| Task status | RUNNING |
| Launch type | EC2 |
| Container | cloudsec-document-api |
| Image digest | `sha256:ca9c875bad3ab1eedb8aaa13039e633a55cd0a8e15a61e95add873cfa85f9ed7` |
| Operating system | Debian 13.8 |
| Python runtime | Python 3.14.11 |
| Trivy version | 0.76.2 |

The scanned image digest exactly matches the image running in ECS.

This establishes that the vulnerability findings apply to the deployed artifact.

## 3. Vulnerability Scan Results

Trivy reported:

| Severity | Finding records |
|---|---:|
| HIGH | 53 |
| MEDIUM | 83 |
| LOW | 68 |
| UNKNOWN | 29 |
| **Total** | **233** |

The report contained 132 unique vulnerability identifiers overall, including identifiers that are not necessarily CVEs.

The HIGH findings included 16 distinct CVE identifiers.

### HIGH-severity findings

| Component | CVE identifiers |
|---|---|
| util-linux family | CVE-2026-76642, CVE-2026-78408, CVE-2026-78409, CVE-2026-78410 |
| dpkg | CVE-2026-91094 |
| ACL | CVE-2026-54369 |
| glibc | CVE-2026-146838 |
| ncurses | CVE-2025-69720 |
| SQLite | CVE-2026-119373, CVE-2026-119374, CVE-2026-119379, CVE-2026-119586, CVE-2026-154739, CVE-2026-154740 |
| systemd | CVE-2026-16742 |
| Perl | CVE-2026-9538 |

Trivy did not report fixed versions for these findings. Perl was marked `fix_deferred`.

These are scanner findings, not proof that every vulnerable code path is reachable. Individual Debian advisory status and package-specific remediation availability should be revalidated before any remediation decision.

## 4. Application Exposure Investigation

### 4.1 Source-code inspection

The following references were searched across:

- `app/`
- `pyproject.toml`
- `uv.lock`
- `Dockerfile`

Search terms included SQLite, SQLAlchemy, curses, ncurses, ACL, udev, mount, blkid, and systemd.

**Result:** No direct application references were found.

This does not exclude dynamically loaded functionality or indirect dependency behavior.

### 4.2 Native library linkage

Inspection of Python native extensions identified:

| Extension | Linked library |
|---|---|
| `_curses` | libncursesw |
| `_curses_panel` | libncursesw |
| `_sqlite3` | libsqlite3 |

SQLite FTS5 and several other SQLite compile options were enabled.

Therefore, the absence of application-level SQLite references does not establish that the vulnerable library functionality is unavailable.

### 4.3 Executable availability

| Executable | Availability |
|---|---|
| mount | Present |
| umount | Present |
| nsenter | Present |
| infocmp | Present |
| sqlite3 CLI | Absent |
| dpkg | Present |
| dpkg-source | Absent |
| perl | Present |
| systemd-homed | Absent |

The absence of the SQLite CLI and systemd-homed reduces exposure to functionality associated with those executables. It does not remediate the underlying library findings.

### 4.4 glibc locale investigation

| Attribute | Result |
|---|---|
| glibc version | 2.41-12+deb13u6 |
| Configured locale | C.UTF-8 |
| Installed locales | C, C.utf8, POSIX |
| CP1255 locale | Not installed |

The affected locale was not present in the inspected image. This indicates reduced apparent exposure, not definitive CVE inapplicability.

## 5. Container Privilege Assessment

### 5.1 Runtime hardening

The ECS task definition was previously inspected.

| Control | Configuration | Result |
|---|---|---|
| Container user | 10001:10001 | PASS |
| Privileged mode | Not enabled | PASS |
| Linux capabilities | Drop ALL | PASS |
| Read-only root filesystem | Enabled | PASS |
| Init process | Enabled | PASS |
| Temporary filesystem | Restricted `/tmp` | PASS |
| Temporary filesystem flags | noexec, nosuid, nodev | PASS |

### 5.2 Setuid/setgid inventory

Nine privileged executables were identified:

- `/usr/sbin/unix_chkpwd`
- `/usr/bin/gpasswd`
- `/usr/bin/expiry`
- `/usr/bin/chfn`
- `/usr/bin/su`
- `/usr/bin/chage`
- `/usr/bin/chsh`
- `/usr/bin/newgrp`
- `/usr/bin/passwd`

No file capabilities were found.

The application user is not a member of the shadow or sudo groups.

Account database permissions:

| File | Permissions | Ownership |
|---|---|---|
| `/etc/passwd` | 644 | root:root |
| `/etc/group` | 644 | root:root |
| `/etc/shadow` | 640 | root:shadow |

These findings demonstrate account isolation controls, but the remaining setuid/setgid executables represent residual local privilege-escalation attack surface.

### 5.3 Network restrictions

Previously inspected ECS security-group rules established:

- Application ingress on TCP 8080 only from the ALB security group.
- Application egress restricted to TCP 443 through S3 and DynamoDB managed prefix lists.
- No broad internet egress.
- ALB ingress restricted to the VPC Link security group.

These controls reduce network exposure.

## 6. Findings and Disposition

| ID | Finding | Disposition |
|---|---|---|
| CI-01 | Multiple HIGH Debian vulnerability findings | OPEN |
| CI-02 | SQLite library present and dynamically linked | OPEN — exposure reduced |
| CI-03 | ncurses dynamically linked through standard-library extensions | OPEN — application use not demonstrated |
| CI-04 | glibc locale-related finding | OPEN — affected locale absent |
| CI-05 | Nine setuid/setgid executables | OPEN — residual attack surface |
| CI-06 | Non-root execution | PASS |
| CI-07 | Linux capabilities dropped in ECS | PASS |
| CI-08 | Read-only root filesystem | PASS |
| CI-09 | Restricted temporary filesystem | PASS |
| CI-10 | Restricted application network egress | PASS |
| CI-11 | Application account isolation | PASS |
| CI-12 | Scanned image matches running ECS image | PASS |

## 7. Risk and Remediation Recommendations

No infrastructure changes were performed as part of this assessment.

Recommended future actions:

1. Monitor Debian security advisories for fixed Trixie package versions.
2. Rebuild the container when applicable security updates become available.
3. Review whether account-management utilities and their setuid/setgid permissions are necessary in the runtime image.
4. Consider a minimal runtime image to reduce the number of installed operating-system components.
5. Re-run Trivy against the rebuilt image.
6. Verify that the replacement image is deployed before closing vulnerability findings.
7. Retain the original Trivy JSON report as assessment evidence.

Do not suppress unresolved findings simply because the application does not directly reference the affected components.

## 8. Assessment Limitations

This assessment was not a complete penetration test.

It did not establish:

- Exploitability of every reported CVE.
- Absence of all local privilege-escalation paths.
- Exhaustive behavior of dynamically loaded libraries.
- Complete Debian advisory applicability for every package.
- Successful remediation of the reported vulnerabilities.

The ECS task configuration and image identity were verified, but the local Docker privilege inspection was not equivalent to inspecting every process-level property inside the running ECS container.

## 9. Final Conclusion

The deployed application demonstrates meaningful container security hardening through non-root execution, dropped Linux capabilities, read-only filesystem enforcement, restricted temporary storage, and constrained network access.

The vulnerability investigation also identified unresolved operating-system package findings and residual privileged executables.

The application-level investigation did not demonstrate a direct exploitation path for the reviewed findings.

**Final status: HARDENING VERIFIED — VULNERABILITY REMEDIATION PENDING.**

The deployed image should not be described as vulnerability-free or fully remediated.
