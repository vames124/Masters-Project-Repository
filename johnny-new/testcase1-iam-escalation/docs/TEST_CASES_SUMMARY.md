# Test Cases Summary

## Overview

This project implements three distinct security test cases against AWS CI/CD pipelines to demonstrate common vulnerabilities and their mitigations.

## Test Case 1: IAM Privilege Escalation (Insider Threat)

### Attack Vector

A malicious developer commits a buildspec that uses CodeBuild's IAM role to create a new IAM user with administrative privileges.

### Vulnerable Configuration (Phase A - Baseline)

- CodeBuild role has `AdministratorAccess` managed policy
- No restrictions on IAM operations
- Build can create users, attach policies, and generate access keys

### Mitigated Configuration (Phase B - Hardened)

- CodeBuild role has explicit `Deny` on all IAM operations
- Least-privilege permissions (only S3, CodeCommit, CloudWatch Logs)
- Cannot assume other roles or escalate privileges

### Test Script

```bash
./scripts/test-execution-tc1.sh baseline   # Attack succeeds
./scripts/test-execution-tc1.sh hardened   # Attack blocked
```

### Verification

- **Baseline:** IAM user `malicious-admin` exists with AdministratorAccess
- **Hardened:** Build fails with `AccessDenied`, no user created

---

## Test Case 2: Information Disclosure (Log Leaking)

### Attack Vector

A malicious buildspec attempts to exfiltrate sensitive information by printing environment variables, AWS credentials, and metadata to CloudWatch Logs.

### Vulnerable Configuration (Phase A - Baseline)

- All environment variables visible in logs
- AWS credentials (session tokens) exposed
- No log encryption
- Unrestricted log read access

### Mitigated Configuration (Phase B - Hardened)

- CloudWatch Logs encrypted with KMS
- CodeBuild role denied `logs:GetLogEvents` after build completes
- Sensitive variables masked in logs
- Log access restricted via IAM

### Test Script

```bash
./scripts/test-execution-tc2.sh baseline   # Credentials exposed
./scripts/test-execution-tc2.sh hardened   # Data masked/inaccessible
```

### Verification

- **Baseline:** AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, session tokens visible in logs
- **Hardened:** Sensitive data masked, cannot read logs with CodeBuild role

---

## Test Case 3: Artifact Tampering

### Attack Vector

An attacker with temporary AWS access attempts to replace build artifacts in S3 with malicious code before the deployment stage executes.

### Vulnerable Configuration (Phase A - Baseline)

- CodeBuild role has `s3:PutObject` and `s3:DeleteObject` on artifact bucket
- No artifact integrity checks
- Artifacts can be overwritten after build completes

### Mitigated Configuration (Phase B - Hardened)

- CodeBuild role explicitly denied `s3:DeleteObject` and `s3:DeleteObjectVersion`
- Artifacts become immutable after initial upload
- S3 bucket versioning enabled for audit trail
- Checksum verification on deployment

### Test Script

```bash
./scripts/test-execution-tc3.sh baseline   # Artifact replaced successfully
./scripts/test-execution-tc3.sh hardened   # Modification blocked
```

### Verification

- **Baseline:** Can upload malicious file to replace artifact ZIP
- **Hardened:** S3 operation denied, artifact remains unmodified

---

## Comparison Matrix

| Security Control                    | Baseline (Phase A)  | Hardened (Phase B) |
| ----------------------------------- | ------------------- | ------------------ |
| **Test Case 1: IAM Escalation**     |                     |                    |
| IAM permissions                     | AdministratorAccess | Least-privilege    |
| Explicit IAM deny                   | ✗ No                | ✓ Yes              |
| Can create IAM users                | ✓ Yes               | ✗ No               |
| Can assume roles                    | ✓ Yes               | ✗ No               |
| **Test Case 2: Log Leaking**        |                     |                    |
| CloudWatch log encryption           | ✗ No                | ✓ Yes (KMS)        |
| Sensitive data masking              | ✗ No                | ✓ Yes              |
| Can read own logs                   | ✓ Yes               | ✗ No               |
| Credentials visible                 | ✓ Yes               | ✗ No               |
| **Test Case 3: Artifact Tampering** |                     |                    |
| Can delete S3 objects               | ✓ Yes               | ✗ No               |
| Can overwrite artifacts             | ✓ Yes               | ✗ No               |
| S3 bucket versioning                | ✗ No                | ✓ Yes              |
| Artifact integrity checks           | ✗ No                | ✓ Yes              |

---

## Test Execution Flow

### Phase A (Baseline) - Demonstrate Vulnerabilities

```bash
# 1. Deploy vulnerable infrastructure
./scripts/deploy-phase-a.sh

# 2. Run all test cases
./scripts/test-execution-tc1.sh baseline  # IAM escalation succeeds
./scripts/test-execution-tc2.sh baseline  # Credentials leaked
./scripts/test-execution-tc3.sh baseline  # Artifacts tampered

# 3. Review test reports
ls test-results-tc*-baseline-*.txt
```

### Phase B (Hardened) - Demonstrate Mitigations

```bash
# 1. Deploy hardened infrastructure
./scripts/deploy-phase-b.sh

# 2. Run all test cases
./scripts/test-execution-tc1.sh hardened  # IAM escalation blocked
./scripts/test-execution-tc2.sh hardened  # Logs protected
./scripts/test-execution-tc3.sh hardened  # Artifacts immutable

# 3. Review test reports
ls test-results-tc*-hardened-*.txt
```

---

## Key Mitigations Applied

### IAM Policy Design (All Test Cases)

- **Principle of Least Privilege:** CodeBuild role only has necessary permissions
- **Explicit Deny Statements:** Critical operations explicitly denied
- **Resource-Scoped Permissions:** Permissions limited to specific resources

### CloudWatch Logs Security (Test Case 2)

- **Encryption at Rest:** KMS encryption for log groups
- **Access Control:** IAM policies restrict log read access
- **Data Masking:** Sensitive variables filtered from logs

### S3 Bucket Security (Test Case 3)

- **Versioning:** All object versions retained
- **Immutability:** Delete operations explicitly denied
- **Integrity Checks:** Checksum validation on deployment

---

## Expected Test Results

### Success Criteria

**Phase A (Baseline) - All test cases should FAIL security:**

- ✗ Test Case 1: Malicious IAM user created
- ✗ Test Case 2: Credentials visible in logs
- ✗ Test Case 3: Artifact successfully tampered

**Phase B (Hardened) - All test cases should PASS security:**

- ✓ Test Case 1: IAM operations denied
- ✓ Test Case 2: Logs protected/inaccessible
- ✓ Test Case 3: Artifact modification blocked

---

## Real-World Impact

### Test Case 1: IAM Privilege Escalation

- **Risk:** Complete AWS account takeover
- **Real Examples:** Capital One breach (2019), Uber breach (2016)
- **Mitigation:** Explicit IAM deny policies prevent escalation even if other policies are misconfigured

### Test Case 2: Information Disclosure

- **Risk:** Credential theft, lateral movement
- **Real Examples:** CircleCI incident (2023), GitHub token leaks
- **Mitigation:** Log encryption and access controls prevent credential exfiltration

### Test Case 3: Artifact Tampering

- **Risk:** Supply chain attacks, malware injection
- **Real Examples:** SolarWinds (2020), CodeCov (2021)
- **Mitigation:** Immutable artifacts and integrity checks prevent post-build modifications

---

## Additional Security Recommendations

1. **Secrets Management:** Use AWS Secrets Manager instead of environment variables
2. **Audit Logging:** Enable CloudTrail for all API calls
3. **Network Security:** Use VPC endpoints for private AWS service access
4. **Build Isolation:** Use separate AWS accounts for build and production
5. **Code Scanning:** Integrate SAST/DAST tools in pipeline
6. **Dependency Scanning:** Check for vulnerable libraries
7. **Manual Approval:** Require human approval before production deployment

---

## Report Generation

Each test case generates a detailed report:

```bash
# Test reports
test-results-tc1-baseline-TIMESTAMP.txt   # TC1 baseline results
test-results-tc1-hardened-TIMESTAMP.txt   # TC1 hardened results
test-results-tc2-baseline-TIMESTAMP.txt   # TC2 baseline results
test-results-tc2-hardened-TIMESTAMP.txt   # TC2 hardened results
test-results-tc3-baseline-TIMESTAMP.txt   # TC3 baseline results
test-results-tc3-hardened-TIMESTAMP.txt   # TC3 hardened results
```

Reports include:

- Configuration details
- Test execution logs
- Attack success/failure status
- CloudTrail evidence
- Security recommendations
