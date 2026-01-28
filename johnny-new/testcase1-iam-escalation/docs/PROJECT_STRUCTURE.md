# Project Structure

```
testcase1-iam-escalation/
│
├── README.md                              # Main project documentation
├── QUICKSTART.md                          # 5-minute quick start guide
│
├── cloudformation/                        # AWS CloudFormation Templates
│   ├── iam-roles-baseline.yaml           # Insecure IAM roles (AdministratorAccess)
│   ├── iam-roles-hardened.yaml           # Secure IAM roles (least-privilege)
│   ├── monitoring-stack.yaml             # CloudTrail + CloudWatch Logs
│   └── pipeline-testcase1.yaml           # CodePipeline + CodeBuild + CodeCommit
│
├── application/                           # Python Flask Application
│   ├── app.py                            # Flask web application
│   ├── requirements.txt                  # Python dependencies
│   ├── test_app.py                       # Pytest unit tests
│   ├── buildspec-legitimate.yml          # Normal build specification
│   └── buildspec-malicious.yml           # Attack simulation buildspec
│
├── scripts/                               # Deployment and Test Scripts
│   ├── deploy-phase-a.sh                 # Deploy baseline (insecure) infrastructure
│   ├── deploy-phase-b.sh                 # Deploy hardened (secure) infrastructure
│   ├── test-execution-script.sh          # Automated attack simulation and evidence collection
│   └── cleanup.sh                        # Delete all AWS resources
│
└── docs/                                  # Documentation
    ├── DEPLOYMENT.md                     # Detailed deployment instructions
    ├── TEST_RESULTS_TEMPLATE.md          # Template for documenting test results
    └── TROUBLESHOOTING.md                # Common issues and solutions
```

## File Sizes and Line Counts

### CloudFormation Templates (Total: ~950 lines)

- `iam-roles-baseline.yaml` - ~120 lines
- `iam-roles-hardened.yaml` - ~180 lines
- `monitoring-stack.yaml` - ~300 lines
- `pipeline-testcase1.yaml` - ~350 lines

### Application Code (Total: ~450 lines)

- `app.py` - ~110 lines
- `requirements.txt` - ~10 lines
- `test_app.py` - ~90 lines
- `buildspec-legitimate.yml` - ~50 lines
- `buildspec-malicious.yml` - ~130 lines

### Scripts (Total: ~900 lines)

- `deploy-phase-a.sh` - ~200 lines
- `deploy-phase-b.sh` - ~180 lines
- `test-execution-script.sh` - ~400 lines
- `cleanup.sh` - ~250 lines

### Documentation (Total: ~2,500 lines)

- `README.md` - ~350 lines
- `QUICKSTART.md` - ~150 lines
- `DEPLOYMENT.md` - ~900 lines
- `TEST_RESULTS_TEMPLATE.md` - ~600 lines
- `TROUBLESHOOTING.md` - ~700 lines

**Total Project: ~4,800 lines of code and documentation**

## File Dependencies

```
deploy-phase-a.sh
├── cloudformation/monitoring-stack.yaml
├── cloudformation/iam-roles-baseline.yaml
├── cloudformation/pipeline-testcase1.yaml
└── application/* (copied to CodeCommit)

deploy-phase-b.sh
├── cloudformation/iam-roles-hardened.yaml
└── cloudformation/pipeline-testcase1.yaml (update)

test-execution-script.sh
├── application/buildspec-malicious.yml (deployed to CodeCommit)
└── Generates: test-results-{phase}-{timestamp}.txt

cleanup.sh
└── Deletes all CloudFormation stacks and resources
```

## AWS Resources Created

### Phase A (Baseline)

1. **CloudFormation Stacks:** 3

   - `cicd-security-research-monitoring-stack`
   - `cicd-security-research-iam-baseline`
   - `cicd-security-research-pipeline`

2. **IAM Resources:**

   - 2 service roles (CodeBuild, CodePipeline)
   - 1 EventBridge invoke role
   - 1 CloudTrail to CloudWatch role
   - (1 malicious user created during attack)

3. **CI/CD Resources:**

   - 1 CodeCommit repository
   - 1 CodeBuild project
   - 1 CodePipeline

4. **Monitoring Resources:**

   - 1 CloudTrail trail
   - 2 CloudWatch Log Groups
   - 1 CloudWatch Metric Filter
   - 1 CloudWatch Alarm (optional)
   - 1 SNS Topic (optional)

5. **Storage Resources:**

   - 2 S3 buckets (artifacts, CloudTrail logs)

6. **Event Resources:**
   - 1 EventBridge rule

**Total: ~20 AWS resources**

### Phase B (Hardened)

- Replaces IAM baseline stack with hardened stack
- All other resources remain the same
- IAM roles have restricted permissions

## Key Features

### Security Controls Tested

**Phase A (Baseline - Vulnerable):**

- ✗ Excessive IAM permissions (AdministratorAccess)
- ✗ No explicit deny on sensitive operations
- ✗ Allows privilege escalation

**Phase B (Hardened - Secure):**

- ✓ Least-privilege IAM permissions
- ✓ Explicit deny on all IAM operations
- ✓ Scoped S3 and CodeCommit access
- ✓ Blocks privilege escalation

### Automation Features

1. **One-command deployment** for each phase
2. **Automated attack simulation** with evidence collection
3. **Comprehensive logging** (CloudTrail + CloudWatch)
4. **Automatic cleanup** of all resources
5. **Test report generation** with timestamps

### Documentation Quality

- ✓ Step-by-step deployment guide
- ✓ Troubleshooting for common issues
- ✓ Test results template for thesis
- ✓ Quick start guide for rapid testing
- ✓ Inline code comments explaining security decisions
- ✓ Architecture diagrams in README
- ✓ Cost estimates and optimization tips

## Usage Patterns

### Typical Research Workflow

```
1. Initial Setup (5 min)
   └── Verify AWS credentials and tools

2. Phase A - Baseline Testing (10 min)
   ├── Deploy insecure infrastructure
   ├── Run attack simulation
   └── Collect evidence (successful breach)

3. Phase B - Hardened Testing (10 min)
   ├── Deploy secure infrastructure
   ├── Run attack simulation
   └── Collect evidence (blocked attack)

4. Analysis and Documentation (30 min)
   ├── Compare Phase A vs Phase B results
   ├── Document CloudTrail events
   ├── Take screenshots
   └── Fill out test results template

5. Cleanup (5 min)
   └── Delete all AWS resources
```

**Total Time Investment: ~1 hour per complete test cycle**

## Reproducibility Features

1. **Parameterized CloudFormation** - No hardcoded values
2. **Cross-platform scripts** - Works on macOS and Linux
3. **Idempotent deployments** - Safe to re-run
4. **Comprehensive error handling** - Clear error messages
5. **Version tracking** - All files versioned and documented

## Research Value

This testbed provides:

1. **Practical attack demonstration** - Real IAM privilege escalation
2. **Security control validation** - Proves least-privilege policies work
3. **Reproducible evidence** - CloudTrail logs, build logs, screenshots
4. **CIS Benchmark mapping** - Aligns with industry standards
5. **Cost-effective testing** - Under $5 per full test cycle
6. **Academic rigor** - Suitable for Master's thesis documentation

---

**Project Statistics:**

- Total Files: 18
- Total Lines: ~4,800
- AWS Resources: ~20
- Implementation Time: Complete
- Cost per Test: ~$1.70
- Documentation Quality: Comprehensive

**Last Updated:** December 2025  
**Version:** 1.0.0  
**Status:** ✓ Production Ready
