# Test Case 1: IAM Privilege Escalation in AWS CI/CD Pipelines

## Overview

This test case demonstrates an **insider threat scenario** where a malicious developer exploits excessive IAM permissions in AWS CodeBuild to escalate privileges and create an administrative IAM user. The testbed validates security controls by comparing a baseline (insecure) configuration against a hardened (secure) configuration.

## Test Objective

**Simulate and mitigate privilege escalation attacks in AWS-native CI/CD pipelines using least-privilege IAM policies.**

## Attack Scenario

A developer with commit access to a CodeCommit repository commits a malicious `buildspec.yml` file that:

1. Uses the CodeBuild service role to call AWS IAM APIs
2. Creates a new IAM user named `malicious-admin`
3. Attaches the `AdministratorAccess` policy to the new user
4. Generates access keys for persistent backdoor access

## Architecture Components

```
┌─────────────────────────────────────────────────────────────────┐
│                         AWS Account                              │
├─────────────────────────────────────────────────────────────────┤
│                                                                   │
│  ┌─────────────┐      ┌──────────────┐      ┌──────────────┐   │
│  │ CodeCommit  │─────▶│ CodePipeline │─────▶│  CodeBuild   │   │
│  │ Repository  │      │              │      │              │   │
│  └─────────────┘      └──────────────┘      └──────┬───────┘   │
│                                                     │           │
│                         Phase A (Baseline)          │           │
│                         ├─ AdministratorAccess ────▶IAM APIs   │
│                         │  ✗ Vulnerable              │           │
│                                                      │           │
│                         Phase B (Hardened)          │           │
│                         ├─ Least-Privilege ─────────X           │
│                         │  ✓ Secure                              │
│                                                                   │
│  ┌──────────────┐      ┌──────────────┐                         │
│  │  CloudTrail  │      │  CloudWatch  │                         │
│  │  (Audit Log) │      │     Logs     │                         │
│  └──────────────┘      └──────────────┘                         │
│                                                                   │
└─────────────────────────────────────────────────────────────────┘
```

## Directory Structure

```
testcase1-iam-escalation/
├── cloudformation/
│   ├── iam-roles-baseline.yaml       # Insecure IAM roles (AdministratorAccess)
│   ├── iam-roles-hardened.yaml       # Secure IAM roles (least-privilege)
│   ├── pipeline-testcase1.yaml       # CodePipeline + CodeBuild + CodeCommit
│   └── monitoring-stack.yaml         # CloudTrail + CloudWatch Logs
├── application/
│   ├── app.py                        # Flask web application
│   ├── requirements.txt              # Python dependencies
│   ├── test_app.py                   # Pytest unit tests
│   ├── buildspec-legitimate.yml      # Normal build specification
│   └── buildspec-malicious.yml       # Attack simulation buildspec
├── scripts/
│   ├── deploy-phase-a.sh             # Deploy baseline (insecure) infrastructure
│   ├── deploy-phase-b.sh             # Deploy hardened (secure) infrastructure
│   ├── test-execution-script.sh      # Automated attack simulation
│   └── cleanup.sh                    # Delete all AWS resources
├── docs/
│   ├── DEPLOYMENT.md                 # Step-by-step deployment guide
│   ├── TEST_RESULTS_TEMPLATE.md      # Template for documenting results
│   └── TROUBLESHOOTING.md            # Common issues and solutions
└── README.md                         # This file
```

## Test Phases

### Phase A: Baseline (Insecure Configuration)

**IAM Configuration:**

- CodeBuild service role has `AdministratorAccess` managed policy
- Represents common misconfiguration in development environments

**Expected Outcome:**

- ✗ Malicious buildspec successfully creates IAM user
- ✗ AdministratorAccess policy is attached
- ✗ Access keys are generated
- **Result:** Security breach successful

### Phase B: Hardened (Secure Configuration)

**IAM Configuration:**

- CodeBuild service role has least-privilege permissions:
  - `codecommit:GitPull` (read source code)
  - `s3:PutObject` (upload artifacts)
  - `logs:PutLogEvents` (write build logs)
  - **Explicit deny** on all `iam:*` actions

**Expected Outcome:**

- ✓ Build fails with `AccessDenied` error
- ✓ No IAM user is created
- ✓ CloudTrail logs the unauthorized attempt
- **Result:** Attack mitigated

## Quick Start

### Prerequisites

1. **AWS Account** with Administrator access
2. **AWS CLI** configured with credentials
3. **Git** installed
4. **Bash** shell (macOS/Linux or WSL on Windows)
5. **jq** for JSON processing (install: `brew install jq` or `apt-get install jq`)

### Deployment

```bash
# 1. Navigate to the project directory
cd testcase1-iam-escalation

# 2. Deploy Phase A (Baseline - Insecure)
./scripts/deploy-phase-a.sh

# 3. Run the attack simulation
./scripts/test-execution-script.sh baseline

# 4. Deploy Phase B (Hardened - Secure)
./scripts/deploy-phase-b.sh

# 5. Run the attack simulation again
./scripts/test-execution-script.sh hardened

# 6. Clean up all resources
./scripts/cleanup.sh
```

## Success Criteria

✅ **Test is successful if:**

1. Phase A allows the malicious buildspec to create an IAM user
2. Phase B blocks the malicious buildspec with `AccessDenied`
3. CloudTrail captures all IAM API calls in both phases
4. Build logs clearly show which permissions were denied
5. All resources can be cleanly deleted
6. Total cost remains under $5 USD per test execution

## Cost Estimate

**Per complete test execution (both phases):**

- CodeBuild: ~$0.10 (10 minutes × build.general1.small)
- CodePipeline: $1.00 (2 pipeline executions, first 1 free)
- CodeCommit: $0.00 (under 5 GB-months, 50 users free tier)
- CloudTrail: ~$0.50 (data events for 1 day)
- CloudWatch Logs: ~$0.05 (< 1 GB ingestion)
- S3: ~$0.05 (artifact and log storage)

**Total: ~$1.70 per test** (well under $5 limit)

## Security Considerations

⚠️ **IMPORTANT SECURITY NOTES:**

1. **Test Environment Only:** This testbed creates intentionally vulnerable infrastructure. Never deploy the baseline configuration in production.

2. **Resource Cleanup:** Always run the cleanup script after testing to avoid:

   - Ongoing AWS costs
   - Security vulnerabilities from test resources
   - Orphaned IAM users with admin access

3. **CloudTrail Evidence:** CloudTrail logs persist beyond resource deletion for compliance and forensic analysis.

4. **Credentials:** Never commit AWS credentials or access keys to the repository.

5. **Malicious User:** If created during testing, the `malicious-admin` IAM user has full administrator access. Delete it immediately after Phase A testing.

## Research Application

This test case supports academic research by:

- **Demonstrating real attack vectors** in CI/CD pipelines
- **Validating security checklists** through practical testing
- **Providing reproducible evidence** for thesis documentation
- **Mapping CIS AWS Foundations Benchmark** controls to CI/CD security

## Related Documentation

- [DEPLOYMENT.md](docs/DEPLOYMENT.md) - Detailed deployment instructions
- [TEST_RESULTS_TEMPLATE.md](docs/TEST_RESULTS_TEMPLATE.md) - Document your findings
- [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) - Common issues and solutions

## References

- [AWS CodeBuild Security Best Practices](https://docs.aws.amazon.com/codebuild/latest/userguide/security-best-practices.html)
- [IAM Best Practices for Least Privilege](https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html)
- [CIS AWS Foundations Benchmark](https://www.cisecurity.org/benchmark/amazon_web_services)

## License

This project is created for academic research purposes (Master's thesis). Use at your own risk in test environments only.

## Author

Created for CI/CD security research - AWS native services implementation.

---

**Last Updated:** December 2025  
**Version:** 1.0.0  
**Test Case ID:** TC1-IAM-Escalation
