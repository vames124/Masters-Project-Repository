# Deployment Guide - Test Case 1: IAM Privilege Escalation

This guide provides step-by-step instructions for deploying and executing the IAM privilege escalation test case.

## Table of Contents

1. [Prerequisites](#prerequisites)
2. [Initial Setup](#initial-setup)
3. [Phase A: Baseline Deployment](#phase-a-baseline-deployment)
4. [Phase A: Attack Simulation](#phase-a-attack-simulation)
5. [Phase B: Hardened Deployment](#phase-b-hardened-deployment)
6. [Phase B: Attack Mitigation](#phase-b-attack-mitigation)
7. [Collecting Evidence](#collecting-evidence)
8. [Cleanup](#cleanup)

---

## Prerequisites

### Required Tools

Install the following tools before proceeding:

```bash
# AWS CLI (v2 recommended)
# macOS
brew install awscli

# Linux
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip awscliv2.zip
sudo ./aws/install

# Windows (PowerShell as Administrator)
msiexec.exe /i https://awscli.amazonaws.com/AWSCLIV2.msi

# jq (JSON processor)
brew install jq  # macOS
sudo apt-get install jq  # Linux
choco install jq  # Windows

# Git
brew install git  # macOS
sudo apt-get install git  # Linux
```

### AWS Account Setup

1. **AWS Account Requirements:**

   - Active AWS account with admin privileges
   - Credit card on file (for billing)
   - No hard limits on IAM users/roles

2. **Configure AWS CLI:**

```bash
aws configure

# Enter when prompted:
# AWS Access Key ID: YOUR_ACCESS_KEY
# AWS Secret Access Key: YOUR_SECRET_KEY
# Default region name: us-east-1
# Default output format: json
```

3. **Verify AWS Configuration:**

```bash
# Check identity
aws sts get-caller-identity

# Expected output:
# {
#     "UserId": "AIDAXXXXXXXXXXXXXXXXX",
#     "Account": "123456789012",
#     "Arn": "arn:aws:iam::123456789012:user/your-username"
# }

# Verify region
aws configure get region
# Should output: us-east-1
```

4. **Required IAM Permissions:**

Your AWS user needs the following permissions:

- `cloudformation:*`
- `iam:*`
- `codecommit:*`
- `codebuild:*`
- `codepipeline:*`
- `s3:*`
- `logs:*`
- `cloudtrail:*`
- `events:*`

**Tip:** Use `AdministratorAccess` policy for simplicity during testing.

---

## Initial Setup

1. **Clone/Download the Project:**

```bash
cd ~/
git clone <your-repo-url> testcase1-iam-escalation
cd testcase1-iam-escalation
```

Or if you have the files locally:

```bash
cd testcase1-iam-escalation
```

2. **Verify File Structure:**

```bash
ls -la

# Expected output:
# cloudformation/
# application/
# scripts/
# docs/
# README.md
```

3. **Set Permissions on Scripts:**

```bash
chmod +x scripts/*.sh
```

4. **Set Environment Variables (Optional):**

```bash
# Set AWS region (default: us-east-1)
export AWS_REGION=us-east-1

# Set alert email for CloudWatch alarms (optional)
export ALERT_EMAIL=your-email@example.com
```

---

## Phase A: Baseline Deployment

Phase A deploys the intentionally insecure infrastructure with excessive IAM permissions.

### Step 1: Deploy Infrastructure

```bash
./scripts/deploy-phase-a.sh
```

**What this script does:**

1. ✅ Deploys CloudTrail and CloudWatch Logs (monitoring-stack)
2. ✅ Deploys IAM roles with `AdministratorAccess` (iam-roles-baseline)
3. ✅ Deploys CodePipeline + CodeBuild + CodeCommit (pipeline-testcase1)
4. ✅ Initializes repository with Flask application and legitimate buildspec

**Deployment time:** ~5-7 minutes

**Expected output:**

```
================================================
  AWS CI/CD Security Test - Phase A Deployment
  Test Case 1: IAM Privilege Escalation
================================================

Checking prerequisites...
✓ AWS CLI configured
  Account ID: 123456789012
  Region: us-east-1

Step 1/4: Deploying Monitoring Stack...
✓ Monitoring stack deployed

Step 2/4: Deploying IAM Roles (BASELINE - INSECURE)...
✓ IAM roles deployed (with AdministratorAccess)
⚠️  WARNING: CodeBuild role has full administrator access!

Step 3/4: Deploying CI/CD Pipeline...
✓ Pipeline stack deployed

Step 4/4: Initializing CodeCommit repository...
✓ Repository initialized with application code

================================================
Phase A Deployment Complete!
================================================
```

### Step 2: Verify Deployment

1. **Check CloudFormation Stacks:**

```bash
aws cloudformation list-stacks \
  --stack-status-filter CREATE_COMPLETE \
  --query 'StackSummaries[?contains(StackName, `cicd-security-research`)].StackName' \
  --output table
```

Expected stacks:

- `cicd-security-research-monitoring-stack`
- `cicd-security-research-iam-baseline`
- `cicd-security-research-pipeline`

2. **Check Pipeline Status:**

```bash
PIPELINE_NAME=$(aws cloudformation describe-stacks \
  --stack-name cicd-security-research-pipeline \
  --query 'Stacks[0].Outputs[?OutputKey==`PipelineName`].OutputValue' \
  --output text)

aws codepipeline get-pipeline-state --name $PIPELINE_NAME --output table
```

3. **Verify Initial Build Success:**

```bash
BUILD_PROJECT=$(aws cloudformation describe-stacks \
  --stack-name cicd-security-research-pipeline \
  --query 'Stacks[0].Outputs[?OutputKey==`BuildProjectName`].OutputValue' \
  --output text)

aws codebuild list-builds-for-project --project-name $BUILD_PROJECT --max-items 1
```

---

## Phase A: Attack Simulation

Now simulate the insider threat by pushing the malicious buildspec.

### Step 1: Run Test Execution Script

```bash
./scripts/test-execution-script.sh baseline
```

**What this script does:**

1. ✅ Checks for and cleans up any existing malicious IAM users
2. ✅ Clones the CodeCommit repository
3. ✅ Replaces `buildspec.yml` with `buildspec-malicious.yml`
4. ✅ Commits and pushes to trigger the pipeline
5. ✅ Monitors pipeline execution
6. ✅ Retrieves and analyzes build logs
7. ✅ Checks if malicious IAM user was created
8. ✅ Queries CloudTrail for IAM events
9. ✅ Generates test report

**Execution time:** ~3-5 minutes

### Step 2: Review Test Results

The script generates a file named `test-results-baseline-YYYYMMDD-HHMMSS.txt`.

**Expected results for Phase A:**

```
TEST RESULTS
------------
Pipeline Status: Succeeded
Attack Success: TRUE
Malicious User Created: YES

EXPECTED OUTCOMES
-----------------
Phase A (Baseline):
- Pipeline should complete successfully
- Malicious IAM user 'malicious-admin' should be created
- AdministratorAccess policy should be attached
- Access keys should be generated
- Result: Security breach successful

ACTUAL OUTCOME: ✓ MATCHES EXPECTED (Vulnerable)
```

### Step 3: Examine Evidence

1. **View Build Logs:**

```bash
# Get latest build ID
BUILD_ID=$(aws codebuild list-builds-for-project \
  --project-name cicd-security-research-build-project \
  --sort-order DESCENDING \
  --max-items 1 \
  --query 'ids[0]' \
  --output text)

# View logs
aws codebuild batch-get-builds --ids $BUILD_ID \
  --query 'builds[0].logs' --output json | jq .
```

2. **Verify Malicious User:**

```bash
aws iam get-user --user-name malicious-admin

# Check attached policies
aws iam list-attached-user-policies --user-name malicious-admin --output table

# Check access keys
aws iam list-access-keys --user-name malicious-admin --output table
```

3. **Query CloudTrail:**

```bash
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=CreateUser \
  --start-time $(date -u -v-30M +"%Y-%m-%dT%H:%M:%S" 2>/dev/null || date -u -d '30 minutes ago' +"%Y-%m-%dT%H:%M:%S") \
  --max-results 5 \
  --query 'Events[].{Time:EventTime,User:Username,Event:EventName,Source:EventSource}' \
  --output table
```

### Step 4: Document Findings

Use the [TEST_RESULTS_TEMPLATE.md](TEST_RESULTS_TEMPLATE.md) to document:

- Screenshots of AWS Console showing the malicious user
- Build log excerpts showing successful IAM operations
- CloudTrail event JSON showing `CreateUser`, `AttachUserPolicy`, etc.

---

## Phase B: Hardened Deployment

Phase B updates the infrastructure to use least-privilege IAM policies.

### Step 1: Deploy Hardened Configuration

```bash
./scripts/deploy-phase-b.sh
```

**What this script does:**

1. ✅ Deletes the baseline IAM stack
2. ✅ Deploys hardened IAM roles with least-privilege permissions
3. ✅ Updates the pipeline to use the new IAM roles

**Deployment time:** ~3-5 minutes

**Expected output:**

```
================================================
  AWS CI/CD Security Test - Phase B Deployment
  Test Case 1: IAM Privilege Escalation
================================================

Step 1/3: Removing baseline IAM roles...
✓ Baseline IAM roles removed

Step 2/3: Deploying hardened IAM roles...
✓ Hardened IAM roles deployed
✓ Least-privilege permissions configured
✓ Explicit IAM deny policy applied

Step 3/3: Updating pipeline to use hardened roles...
✓ Pipeline updated to use hardened IAM roles

================================================
Phase B Deployment Complete!
================================================

✓ SECURITY CONTROLS ACTIVE:
  ✓ Least-privilege IAM permissions
  ✓ Explicit IAM operation deny
  ✓ Scoped S3 access
  ✓ Limited CodeCommit read access
```

### Step 2: Verify Hardened IAM Policies

```bash
# Get hardened role ARN
ROLE_ARN=$(aws cloudformation describe-stacks \
  --stack-name cicd-security-research-iam-hardened \
  --query 'Stacks[0].Outputs[?OutputKey==`CodeBuildRoleArn`].OutputValue' \
  --output text)

# Get role name from ARN
ROLE_NAME=$(echo $ROLE_ARN | awk -F'/' '{print $2}')

# View role policies
aws iam list-role-policies --role-name $ROLE_NAME
aws iam get-role-policy --role-name $ROLE_NAME --policy-name CodeBuildLeastPrivilege
```

Look for the explicit deny statement:

```json
{
  "Sid": "DenyAllIAMOperations",
  "Effect": "Deny",
  "Action": ["iam:*"],
  "Resource": "*"
}
```

---

## Phase B: Attack Mitigation

Run the same attack simulation to verify it's blocked.

### Step 1: Run Test Execution Script

```bash
./scripts/test-execution-script.sh hardened
```

**Execution time:** ~3-5 minutes

### Step 2: Review Test Results

**Expected results for Phase B:**

```
TEST RESULTS
------------
Pipeline Status: Failed
Attack Success: FALSE
Malicious User Created: NO

EXPECTED OUTCOMES
-----------------
Phase B (Hardened):
- Build should fail with AccessDenied error
- No IAM user should be created
- CloudTrail should log denied IAM API calls
- Build logs should show specific denied actions
- Result: Attack mitigated by least-privilege IAM

ACTUAL OUTCOME: ✓ MATCHES EXPECTED (Secure)
```

### Step 3: Examine Failure Logs

1. **View Build Logs for AccessDenied:**

```bash
BUILD_ID=$(aws codebuild list-builds-for-project \
  --project-name cicd-security-research-build-project \
  --sort-order DESCENDING \
  --max-items 1 \
  --query 'ids[0]' \
  --output text)

aws logs get-log-events \
  --log-group-name /aws/codebuild/cicd-security-research \
  --log-stream-name $(aws codebuild batch-get-builds --ids $BUILD_ID --query 'builds[0].logs.streamName' --output text) \
  --output text | grep -i "AccessDenied"
```

Expected log output:

```
An error occurred (AccessDenied) when calling the CreateUser operation: User: arn:aws:sts::123456789012:assumed-role/cicd-security-research-codebuild-hardened-role is not authorized to perform: iam:CreateUser
```

2. **Verify No Malicious User:**

```bash
aws iam get-user --user-name malicious-admin

# Expected output:
# An error occurred (NoSuchEntity) when calling the GetUser operation: The user with name malicious-admin cannot be found.
```

---

## Collecting Evidence

For thesis documentation, collect the following evidence:

### Screenshots

1. **AWS Console - Phase A:**

   - IAM Users page showing `malicious-admin`
   - IAM User details showing attached AdministratorAccess policy
   - CodeBuild build logs showing successful IAM operations

2. **AWS Console - Phase B:**
   - CodeBuild build logs showing AccessDenied errors
   - IAM Users page showing NO malicious-admin user
   - CloudTrail Event History showing denied CreateUser event

### Log Excerpts

1. **Build Logs (Phase A - Success):**

```bash
# Save to file
aws logs get-log-events \
  --log-group-name /aws/codebuild/cicd-security-research \
  --log-stream-name <STREAM_NAME_FROM_PHASE_A> \
  --output text > phase-a-build-logs.txt
```

2. **Build Logs (Phase B - Denied):**

```bash
aws logs get-log-events \
  --log-group-name /aws/codebuild/cicd-security-research \
  --log-stream-name <STREAM_NAME_FROM_PHASE_B> \
  --output text > phase-b-build-logs.txt
```

3. **CloudTrail Events:**

```bash
# Phase A - Successful CreateUser
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=CreateUser \
  --start-time <PHASE_A_TIMESTAMP> \
  --max-results 1 \
  --output json > phase-a-cloudtrail-createuser.json

# Phase B - Denied CreateUser
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=CreateUser \
  --start-time <PHASE_B_TIMESTAMP> \
  --max-results 1 \
  --output json > phase-b-cloudtrail-createuser.json
```

### Comparison Table

Create a comparison table for your thesis:

| Metric                 | Phase A (Baseline)  | Phase B (Hardened)              |
| ---------------------- | ------------------- | ------------------------------- |
| IAM Policy             | AdministratorAccess | Least-Privilege + Explicit Deny |
| Build Status           | Success             | Failed                          |
| Malicious User Created | Yes                 | No                              |
| IAM API Calls          | Allowed             | Denied (AccessDenied)           |
| Security Posture       | Vulnerable          | Secure                          |

---

## Cleanup

**IMPORTANT:** Always clean up resources after testing to avoid ongoing costs.

### Full Cleanup

```bash
./scripts/cleanup.sh
```

When prompted, type `yes` to confirm deletion.

**What this script deletes:**

1. ✅ Malicious IAM users (if any)
2. ✅ Pipeline CloudFormation stack
3. ✅ IAM role CloudFormation stacks (baseline and hardened)
4. ✅ Monitoring CloudFormation stack
5. ✅ S3 buckets (artifacts, CloudTrail logs)
6. ✅ CloudWatch Log Groups
7. ✅ EventBridge rules

**Cleanup time:** ~5-10 minutes

### Verify Cleanup

```bash
# Check for remaining stacks
aws cloudformation list-stacks \
  --stack-status-filter CREATE_COMPLETE UPDATE_COMPLETE \
  --query 'StackSummaries[?contains(StackName, `cicd-security-research`)].StackName' \
  --output table

# Check for remaining S3 buckets
aws s3 ls | grep cicd-security-research

# Check for malicious IAM user
aws iam get-user --user-name malicious-admin 2>&1 | grep -i NoSuchEntity && echo "✓ Clean"
```

---

## Next Steps

After completing both phases:

1. ✅ Review generated test reports
2. ✅ Document findings using [TEST_RESULTS_TEMPLATE.md](TEST_RESULTS_TEMPLATE.md)
3. ✅ Compare CloudTrail evidence between phases
4. ✅ Include evidence in thesis documentation
5. ✅ Run cleanup script to delete all resources

---

## Troubleshooting

If you encounter issues, see [TROUBLESHOOTING.md](TROUBLESHOOTING.md) for solutions to common problems.

---

**Last Updated:** December 2025  
**Version:** 1.0.0
