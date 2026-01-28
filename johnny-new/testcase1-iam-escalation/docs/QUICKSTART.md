# Quick Start Guide - AWS CI/CD Security Test Cases

## Complete Test Suite (All 3 Test Cases)

This project includes three test cases demonstrating common CI/CD security vulnerabilities:

- **Test Case 1:** IAM Privilege Escalation (Insider Threat)
- **Test Case 2:** Information Disclosure (Log Leaking)
- **Test Case 3:** Artifact Tampering

## Quick Start (15 Minutes)

```bash
# 1. Navigate to project
cd testcase1-iam-escalation

# 2. Verify prerequisites
aws sts get-caller-identity
jq --version

# 3. Deploy Phase A (Baseline - Insecure)
./scripts/deploy-phase-a.sh

# 4. Run all three test cases against baseline
./scripts/test-execution-tc1.sh baseline  # IAM Escalation
./scripts/test-execution-tc2.sh baseline  # Log Leaking
./scripts/test-execution-tc3.sh baseline  # Artifact Tampering

# 5. Deploy Phase B (Hardened - Secure)
./scripts/deploy-phase-b.sh

# 6. Run all three test cases against hardened config
./scripts/test-execution-tc1.sh hardened  # Should be blocked
./scripts/test-execution-tc2.sh hardened  # Should be blocked
./scripts/test-execution-tc3.sh hardened  # Should be blocked

# 7. Clean up everything
./scripts/cleanup.sh
```

## Individual Test Case Quick Start

### Test Case 1: IAM Privilege Escalation

```bash
# Phase A (Baseline)
./scripts/deploy-phase-a.sh
./scripts/test-execution-tc1.sh baseline

# Phase B (Hardened)
./scripts/deploy-phase-b.sh
./scripts/test-execution-tc1.sh hardened
```

### Test Case 2: Information Disclosure (Log Leaking)

```bash
# Phase A (Baseline)
./scripts/deploy-phase-a.sh
./scripts/test-execution-tc2.sh baseline

# Phase B (Hardened)
./scripts/deploy-phase-b.sh
./scripts/test-execution-tc2.sh hardened
```

### Test Case 3: Artifact Tampering

```bash
# Phase A (Baseline)
./scripts/deploy-phase-a.sh
./scripts/test-execution-tc3.sh baseline

# Phase B (Hardened)
./scripts/deploy-phase-b.sh
./scripts/test-execution-tc3.sh hardened
```

## Expected Timeline

- **Phase A Deployment:** 5-7 minutes
- **Each Test Case Execution:** 3-5 minutes
- **All 3 Test Cases:** 10-15 minutes
- **Phase B Deployment:** 3-5 minutes
- **Cleanup:** 5-10 minutes
- **Complete Test Suite:** ~40-50 minutes

## Key Files

| File                                      | Purpose                                  |
| ----------------------------------------- | ---------------------------------------- |
| `cloudformation/iam-roles-baseline.yaml`  | Insecure IAM roles (AdministratorAccess) |
| `cloudformation/iam-roles-hardened.yaml`  | Secure IAM roles (all mitigations)       |
| `application/buildspec-malicious.yml`     | TC1: IAM privilege escalation attack     |
| `application/buildspec-malicious-tc2.yml` | TC2: Log leaking attack                  |
| `scripts/test-execution-tc1.sh`           | TC1: Run IAM escalation test             |
| `scripts/test-execution-tc2.sh`           | TC2: Run log leaking test                |
| `scripts/test-execution-tc3.sh`           | TC3: Run artifact tampering test         |
| `scripts/deploy-phase-a.sh`               | Deploy vulnerable infrastructure         |
| `scripts/deploy-phase-b.sh`               | Deploy hardened infrastructure           |

## Success Indicators

### Test Case 1: IAM Privilege Escalation

**Phase A (Should FAIL security):**

- ✗ Malicious IAM user created
- ✗ AdministratorAccess attached
- ✗ Access keys generated

**Phase B (Should PASS security):**

- ✓ Build fails with AccessDenied
- ✓ No IAM user created
- ✓ CloudTrail logs explicit deny

### Test Case 2: Information Disclosure

**Phase A (Should FAIL security):**

- ✗ Environment variables visible in logs
- ✗ Caller identity information exposed
- ✗ S3 bucket enumeration successful

**Phase B (Should PASS security):**

- ✓ AWS credentials masked by CodeBuild
- ✓ Sensitive environment variables hidden
- ✓ API calls logged but limited access

### Test Case 3: Artifact Tampering

**Phase A (Should FAIL security):**

- ✗ Can modify S3 artifacts
- ✗ No integrity checks
- ✗ Malicious artifact accepted

**Phase B (Should FAIL security - IAM limitations):**

- ⚠️ S3 delete operations denied
- ✗ Overwrites still possible (PutObject needed for builds)
- ℹ️ Proper mitigation requires S3 Object Lock + Versioning
- ℹ️ Demonstrates IAM policy limitations for artifact integrity

## Common Commands

```bash
# Check pipeline status
aws codepipeline get-pipeline-state \
  --name cicd-security-research-pipeline \
  --query 'stageStates[].{Stage:stageName,Status:latestExecution.status}'

# Check build logs
aws logs tail /aws/codebuild/cicd-security-research --follow

# Check for malicious user
aws iam get-user --user-name malicious-admin

# View CloudTrail events
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=CreateUser \
  --max-results 5

# Delete malicious user (after Phase A)
aws iam delete-user --user-name malicious-admin
```

## Cost Estimate

**~$3-5 per complete test suite** (all 3 test cases, both phases)

- CodeBuild: $0.30 (6 builds)
- CodePipeline: $1.00
- CloudTrail: $0.50
- CloudWatch Logs: $0.20
- S3: $0.10
- Other: $0.20

**Single test case:** ~$1.70

## Troubleshooting Quick Fixes

**"Permission denied" on scripts:**

```bash
chmod +x scripts/*.sh
```

**Git push authentication fails:**

```bash
git config --global credential.helper '!aws codecommit credential-helper $@'
git config --global credential.UseHttpPath true
```

**CloudTrail events not showing:**

```bash
# Wait 15-30 minutes for CloudTrail delivery
```

**S3 bucket won't delete:**

```bash
aws s3 rm s3://BUCKET_NAME --recursive
aws s3 rb s3://BUCKET_NAME --force
```

## Getting Help

- Full documentation: [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)
- Troubleshooting: [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)
- Test results template: [docs/TEST_RESULTS_TEMPLATE.md](docs/TEST_RESULTS_TEMPLATE.md)

---

Ready to start? Run: `./scripts/deploy-phase-a.sh`
