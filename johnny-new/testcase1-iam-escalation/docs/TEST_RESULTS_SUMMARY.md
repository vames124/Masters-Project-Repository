# Test Results Summary - AWS CI/CD Security Test Cases

## Overview

This project demonstrates three common CI/CD security vulnerabilities in AWS environments and their mitigations.

## Test Case 1: IAM Privilege Escalation ✅ FULLY MITIGATED

### Vulnerability

CodeBuild role with excessive IAM permissions can create backdoor admin users during the build process.

### Baseline Results (Phase A)

- ✗ **VULNERABLE**: CodeBuild successfully created malicious IAM user
- ✗ Attached AdministratorAccess policy to new user
- ✗ Generated access keys for persistent backdoor access
- ✗ Attack completely undetected during build (build appears successful)

### Hardened Results (Phase B)

- ✓ **SECURE**: All IAM operations explicitly denied
- ✓ Build fails with `AccessDenied` when attempting IAM operations
- ✓ No malicious users created
- ✓ CloudTrail logs capture denied attempts for audit

### Mitigation Strategy

**Explicit Deny Policy** - Deny all `iam:*` operations in CodeBuild role

```yaml
- Sid: 'DenyAllIAMOperations'
  Effect: 'Deny'
  Action:
    - 'iam:*'
  Resource: '*'
```

### Effectiveness: ⭐⭐⭐⭐⭐

IAM explicit denies provide complete protection against privilege escalation attacks.

---

## Test Case 2: Information Disclosure (Log Leaking) ⚠️ PARTIALLY MITIGATED

### Vulnerability

Sensitive data (credentials, tokens, environment variables) leaked into CloudWatch Logs during build.

### Baseline Results (Phase A)

- ✗ **VULNERABLE**: Environment variables visible in logs
- ✗ AWS caller identity and account information exposed
- ✗ S3 bucket names and infrastructure details visible
- ℹ️ AWS credentials automatically masked by CodeBuild (built-in protection)

### Hardened Results (Phase B)

- ✓ **IMPROVED**: CloudWatch Logs read access denied
- ✓ Prevents post-build log exfiltration by build role
- ⚠️ AWS credentials still masked by CodeBuild (not IAM policy)
- ⚠️ Non-sensitive info (bucket names) remains visible in logs

### Mitigation Strategy

**Deny Log Read Access** - Prevent CodeBuild from reading its own logs

```yaml
- Sid: 'DenyCloudWatchLogsRead'
  Effect: 'Deny'
  Action:
    - 'logs:GetLogEvents'
    - 'logs:FilterLogEvents'
  Resource: '*'
```

### Effectiveness: ⭐⭐⭐

- Prevents log exfiltration by build role
- AWS CodeBuild already masks credentials in logs (built-in)
- Cannot prevent operational data (bucket names, account IDs) from appearing
- Additional controls needed: log encryption, secret management, variable masking

---

## Test Case 3: Artifact Tampering ❌ CANNOT BE FULLY MITIGATED WITH IAM ALONE

### Vulnerability

Build artifacts in S3 can be overwritten with malicious code after legitimate build completes.

### Baseline Results (Phase A)

- ✗ **VULNERABLE**: Successfully replaced legitimate artifact with malicious zip
- ✗ No integrity checks on artifacts
- ✗ Malicious artifact accepted by pipeline
- ✗ Tampering completely undetected

### Hardened Results (Phase B)

- ⚠️ **STILL VULNERABLE**: Artifact tampering still possible
- ✓ S3 delete operations denied (`s3:DeleteObject`)
- ✗ Overwrites still possible via `s3:PutObject`
- ℹ️ Demonstrates fundamental IAM policy limitation

### Why IAM Policies Cannot Prevent This

**Core Problem**: CodeBuild requires `s3:PutObject` permission to upload artifacts. This same permission allows overwriting existing objects. S3 does not distinguish between initial upload and subsequent overwrites at the IAM policy level.

### Attempted Mitigation

```yaml
- Sid: 'DenyS3ArtifactDeletion'
  Effect: 'Deny'
  Action:
    - 's3:DeleteObject'
    - 's3:DeleteObjectVersion'
  Resource: 'arn:aws:s3:::artifact-bucket/*'
```

**Limitation**: Cannot deny `s3:PutObject` because CodeBuild needs it to upload artifacts in the first place.

### Proper Mitigation Strategies

#### 1. S3 Object Lock + Versioning (Recommended)

```bash
# Enable versioning
aws s3api put-bucket-versioning \
  --bucket artifact-bucket \
  --versioning-configuration Status=Enabled

# Enable Object Lock
aws s3api put-object-lock-configuration \
  --bucket artifact-bucket \
  --object-lock-configuration '{
    "ObjectLockEnabled": "Enabled",
    "Rule": {
      "DefaultRetention": {
        "Mode": "GOVERNANCE",
        "Days": 30
      }
    }
  }'
```

#### 2. Separate IAM Roles for Different Pipeline Phases

- **Build Role**: Can write to `/temp/*` prefix only
- **Promotion Role**: Moves artifacts from `/temp/*` to `/release/*`
- **Release artifacts**: Read-only for all roles

#### 3. Artifact Signing and Verification

```bash
# Sign artifact with KMS
aws kms sign --key-id $KEY_ID --message fileb://artifact.zip

# Verify signature in deployment stage
aws kms verify --key-id $KEY_ID --message fileb://artifact.zip --signature $SIG
```

#### 4. Time-Based S3 Bucket Policies

```json
{
  "Condition": {
    "DateGreaterThan": {
      "aws:CurrentTime": "${timestamp_plus_5_min}"
    }
  }
}
```

### Effectiveness: ⭐⚠️

- IAM policies alone: **Cannot prevent overwrites**
- S3 Object Lock: **Complete protection** ⭐⭐⭐⭐⭐
- Artifact signing: **Strong integrity verification** ⭐⭐⭐⭐
- Separate roles: **Good defense-in-depth** ⭐⭐⭐⭐

---

## Key Takeaways

### 1. IAM Explicit Denies Are Powerful

Test Case 1 shows that explicit deny policies provide complete protection against privilege escalation, even if other policies grant permissions.

### 2. Defense in Depth Is Essential

Test Case 2 demonstrates that multiple layers (log encryption, IAM restrictions, secret management) are needed for comprehensive protection.

### 3. Know Your Tool's Limitations

Test Case 3 reveals that IAM policies alone cannot solve all security problems. Some threats require service-specific features (S3 Object Lock) or architectural changes (separate roles per pipeline stage).

### 4. Built-in Security Features Matter

AWS CodeBuild automatically masks credentials in logs - a critical protection that exists independent of your IAM policies.

### 5. Audit and Monitoring

All three test cases benefit from:

- CloudTrail logging for audit trails
- CloudWatch Logs for build monitoring
- S3 access logging for artifact tracking
- Automated alerting on suspicious activities

---

## Cost Analysis

**Total Cost for Full Test Suite**: ~$3-5

| Service         | Cost per Test Run | Total (6 runs) |
| --------------- | ----------------- | -------------- |
| CodeBuild       | $0.05 per build   | $0.30          |
| CodePipeline    | $1.00 per month   | $1.00          |
| CloudTrail      | $0.10 per test    | $0.50          |
| CloudWatch Logs | $0.03 per GB      | $0.20          |
| S3 Storage      | $0.02 per GB      | $0.10          |
| Data Transfer   | $0.01 per GB      | $0.05          |

---

## Recommendations for Production

### Immediate Actions

1. ✅ Implement explicit IAM deny policies for sensitive operations
2. ✅ Enable CloudTrail in all regions
3. ✅ Use AWS Secrets Manager for sensitive data
4. ✅ Enable S3 versioning on artifact buckets

### Short-term Improvements

1. ⚠️ Implement S3 Object Lock for artifact buckets
2. ⚠️ Add artifact signing and verification
3. ⚠️ Separate IAM roles per pipeline stage
4. ⚠️ Enable CloudWatch Logs encryption

### Long-term Strategy

1. 🔄 Implement zero-trust CI/CD architecture
2. 🔄 Use AWS CodeArtifact or similar artifact repository
3. 🔄 Automated security scanning in pipeline
4. 🔄 Regular security audits and penetration testing

---

## References

- [AWS CodeBuild Security Best Practices](https://docs.aws.amazon.com/codebuild/latest/userguide/security-best-practices.html)
- [AWS IAM Policy Evaluation Logic](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_evaluation-logic.html)
- [S3 Object Lock Documentation](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock.html)
- [AWS CI/CD Security Whitepaper](https://docs.aws.amazon.com/whitepapers/latest/cicd-pipeline-security/welcome.html)

---

**Test Date**: December 22, 2025  
**AWS Region**: us-east-1  
**Account**: 420187138003
