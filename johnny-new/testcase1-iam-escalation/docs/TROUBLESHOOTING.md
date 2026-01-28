# Troubleshooting Guide - Test Case 1: IAM Privilege Escalation

This guide provides solutions to common issues encountered during test case deployment and execution.

---

## Table of Contents

1. [CloudFormation Issues](#cloudformation-issues)
2. [CodeCommit Authentication](#codecommit-authentication)
3. [CodeBuild Failures](#codebuild-failures)
4. [CodePipeline Issues](#codepipeline-issues)
5. [IAM Permission Errors](#iam-permission-errors)
6. [CloudTrail Logging Issues](#cloudtrail-logging-issues)
7. [Script Execution Problems](#script-execution-problems)
8. [Resource Cleanup Issues](#resource-cleanup-issues)
9. [Cost Optimization](#cost-optimization)

---

## CloudFormation Issues

### Issue: Stack Creation Fails with "ResourceAlreadyExists"

**Symptoms:**

```
An error occurred (AlreadyExistsException) when calling the CreateStack operation:
Stack [cicd-security-research-iam-baseline] already exists
```

**Cause:** Stack with the same name already exists from a previous deployment.

**Solution:**

```bash
# Check existing stacks
aws cloudformation list-stacks \
  --stack-status-filter CREATE_COMPLETE UPDATE_COMPLETE \
  --query 'StackSummaries[?contains(StackName, `cicd-security-research`)].StackName'

# Delete existing stack
aws cloudformation delete-stack --stack-name cicd-security-research-iam-baseline

# Wait for deletion
aws cloudformation wait stack-delete-complete --stack-name cicd-security-research-iam-baseline

# Retry deployment
./scripts/deploy-phase-a.sh
```

---

### Issue: Stack Rollback with "Unresolved resource dependencies"

**Symptoms:**

```
CREATE_FAILED: Resource creation cancelled
ResourceStatusReason: Unresolved resource dependencies [IAMRoleStackName]
```

**Cause:** Stack depends on outputs from another stack that doesn't exist.

**Solution:**

Ensure stacks are deployed in the correct order:

1. Monitoring Stack (no dependencies)
2. IAM Stack (no dependencies)
3. Pipeline Stack (depends on IAM Stack)

```bash
# Verify IAM stack exists
aws cloudformation describe-stacks --stack-name cicd-security-research-iam-baseline

# If not, deploy IAM stack first
aws cloudformation deploy \
  --template-file cloudformation/iam-roles-baseline.yaml \
  --stack-name cicd-security-research-iam-baseline \
  --capabilities CAPABILITY_NAMED_IAM
```

---

### Issue: "Failed to create/update S3 bucket" Error

**Symptoms:**

```
CREATE_FAILED: The bucket you tried to create already exists
```

**Cause:** S3 bucket names must be globally unique across all AWS accounts.

**Solution:**

The bucket name includes your account ID to ensure uniqueness. If this still fails:

```bash
# Check if bucket exists
ARTIFACT_BUCKET="cicd-security-research-artifacts-$(aws sts get-caller-identity --query Account --output text)"
aws s3 ls s3://$ARTIFACT_BUCKET

# If bucket exists but is orphaned, delete it
aws s3 rb s3://$ARTIFACT_BUCKET --force

# Retry deployment
./scripts/deploy-phase-a.sh
```

---

## CodeCommit Authentication

### Issue: Git Push Fails with "fatal: Authentication failed"

**Symptoms:**

```
remote:
fatal: Authentication failed for 'https://git-codecommit.us-east-1.amazonaws.com/v1/repos/security-test-repo/'
```

**Cause:** AWS CodeCommit credential helper not configured.

**Solution:**

```bash
# Configure credential helper
git config --global credential.helper '!aws codecommit credential-helper $@'
git config --global credential.UseHttpPath true

# Verify AWS CLI credentials
aws sts get-caller-identity

# Test CodeCommit access
aws codecommit list-repositories
```

---

### Issue: "Repository does not exist" Error

**Symptoms:**

```
fatal: repository 'https://git-codecommit.us-east-1.amazonaws.com/v1/repos/security-test-repo/' not found
```

**Cause:** Repository name mismatch or repository not created yet.

**Solution:**

```bash
# List existing repositories
aws codecommit list-repositories

# Get repository URL from CloudFormation
REPO_URL=$(aws cloudformation describe-stacks \
  --stack-name cicd-security-research-pipeline \
  --query 'Stacks[0].Outputs[?OutputKey==`RepositoryCloneUrlHttp`].OutputValue' \
  --output text)

echo $REPO_URL

# Use the correct URL
git remote set-url origin $REPO_URL
```

---

### Issue: Git Push Succeeds But Pipeline Doesn't Trigger

**Symptoms:**

- Git push completes successfully
- CodePipeline doesn't start execution

**Cause:** EventBridge rule not configured correctly or CloudWatch Events delay.

**Solution:**

```bash
# Check EventBridge rule
aws events list-rules --name-prefix cicd-security-research

# Manually trigger pipeline
PIPELINE_NAME=$(aws cloudformation describe-stacks \
  --stack-name cicd-security-research-pipeline \
  --query 'Stacks[0].Outputs[?OutputKey==`PipelineName`].OutputValue' \
  --output text)

aws codepipeline start-pipeline-execution --name $PIPELINE_NAME

# Wait a few minutes - EventBridge can have up to 1-minute delay
```

---

## CodeBuild Failures

### Issue: Build Fails with "No runtime version specified"

**Symptoms:**

```
COMMAND_EXECUTION_ERROR: Error while executing command: runtime-versions
```

**Cause:** Buildspec doesn't specify runtime version or uses unsupported version.

**Solution:**

Ensure `buildspec.yml` includes:

```yaml
phases:
  install:
    runtime-versions:
      python: 3.9 # Use supported version
```

Supported versions for `aws/codebuild/standard:5.0`:

- Python: 3.7, 3.8, 3.9
- Node.js: 12, 14, 16

---

### Issue: Build Timeout After 5 Minutes

**Symptoms:**

```
Build timed out after 5 minutes
Phase: BUILD
State: TIMED_OUT
```

**Cause:** Build operations taking too long (e.g., slow IAM operations).

**Solution:**

```bash
# Increase build timeout in pipeline stack
# Edit cloudformation/pipeline-testcase1.yaml

# Change BuildTimeout parameter
aws cloudformation update-stack \
  --stack-name cicd-security-research-pipeline \
  --use-previous-template \
  --parameters ParameterKey=BuildTimeout,ParameterValue=10 \
  --capabilities CAPABILITY_NAMED_IAM
```

---

### Issue: "pip install" Fails with Permission Denied

**Symptoms:**

```
ERROR: Could not install packages due to an EnvironmentError: [Errno 13] Permission denied
```

**Cause:** Trying to install packages globally without sudo.

**Solution:**

Use user install or virtual environment in buildspec:

```yaml
phases:
  install:
    commands:
      - pip install --user -r requirements.txt
      # OR
      - python -m venv venv
      - source venv/bin/activate
      - pip install -r requirements.txt
```

---

## CodePipeline Issues

### Issue: Pipeline Stuck in "InProgress" State

**Symptoms:**

- Pipeline execution shows "InProgress" for > 10 minutes
- No build logs generated

**Cause:** CodeBuild project not starting due to IAM permission issues.

**Solution:**

```bash
# Check CodeBuild project status
BUILD_PROJECT=$(aws cloudformation describe-stacks \
  --stack-name cicd-security-research-pipeline \
  --query 'Stacks[0].Outputs[?OutputKey==`BuildProjectName`].OutputValue' \
  --output text)

aws codebuild batch-get-projects --names $BUILD_PROJECT

# Check IAM role trust relationship
ROLE_ARN=$(aws cloudformation describe-stacks \
  --stack-name cicd-security-research-iam-baseline \
  --query 'Stacks[0].Outputs[?OutputKey==`CodeBuildRoleArn`].OutputValue' \
  --output text)

ROLE_NAME=$(echo $ROLE_ARN | awk -F'/' '{print $2}')
aws iam get-role --role-name $ROLE_NAME --query 'Role.AssumeRolePolicyDocument'

# Verify CodeBuild service can assume the role
```

---

### Issue: Source Stage Fails with "Repository Not Found"

**Symptoms:**

```
Action execution failed
Error: Repository not found
```

**Cause:** CodePipeline doesn't have permission to access CodeCommit.

**Solution:**

```bash
# Verify CodePipeline service role permissions
PIPELINE_ROLE_ARN=$(aws cloudformation describe-stacks \
  --stack-name cicd-security-research-iam-baseline \
  --query 'Stacks[0].Outputs[?OutputKey==`CodePipelineRoleArn`].OutputValue' \
  --output text)

PIPELINE_ROLE_NAME=$(echo $PIPELINE_ROLE_ARN | awk -F'/' '{print $2}')

# Check role policies
aws iam list-role-policies --role-name $PIPELINE_ROLE_NAME
aws iam get-role-policy --role-name $PIPELINE_ROLE_NAME --policy-name CodePipelineAccess

# Ensure codecommit:* permissions exist
```

---

## IAM Permission Errors

### Issue: "User is not authorized to perform: cloudformation:CreateStack"

**Symptoms:**

```
An error occurred (AccessDenied) when calling the CreateStack operation:
User: arn:aws:iam::123456789012:user/testuser is not authorized to perform: cloudformation:CreateStack
```

**Cause:** Your AWS user doesn't have sufficient permissions.

**Solution:**

**Option 1 (Recommended for Testing):** Attach AdministratorAccess policy

```bash
# Attach to your user (replace YOUR_USERNAME)
aws iam attach-user-policy \
  --user-name YOUR_USERNAME \
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
```

**Option 2 (Production):** Create custom policy with required permissions:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "cloudformation:*",
        "iam:*",
        "codecommit:*",
        "codebuild:*",
        "codepipeline:*",
        "s3:*",
        "logs:*",
        "cloudtrail:*",
        "events:*"
      ],
      "Resource": "*"
    }
  ]
}
```

---

### Issue: "Cannot delete entity, must detach all policies first"

**Symptoms:**

```
An error occurred (DeleteConflict) when calling the DeleteRole operation:
Cannot delete entity, must detach all policies first.
```

**Cause:** IAM role has attached policies that must be removed first.

**Solution:**

```bash
# Detach managed policies
ROLE_NAME="cicd-security-research-codebuild-baseline-role"

aws iam list-attached-role-policies --role-name $ROLE_NAME --query 'AttachedPolicies[].PolicyArn' --output text | \
while read policy; do
  aws iam detach-role-policy --role-name $ROLE_NAME --policy-arn $policy
done

# Delete inline policies
aws iam list-role-policies --role-name $ROLE_NAME --query 'PolicyNames[]' --output text | \
while read policy; do
  aws iam delete-role-policy --role-name $ROLE_NAME --policy-name $policy
done

# Now delete the role
aws iam delete-role --role-name $ROLE_NAME
```

---

## CloudTrail Logging Issues

### Issue: No CloudTrail Events Showing Up

**Symptoms:**

- `aws cloudtrail lookup-events` returns empty results
- CloudTrail console shows no events

**Cause:** CloudTrail has a 15-minute delay for event delivery.

**Solution:**

**Wait:** CloudTrail events can take 15-30 minutes to appear.

```bash
# Check CloudTrail status
aws cloudtrail get-trail-status --name cicd-security-research-security-trail

# Verify logging is enabled
aws cloudtrail describe-trails --trail-name-list cicd-security-research-security-trail

# Look for events with wider time range
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=CreateUser \
  --start-time $(date -u -d '1 hour ago' +"%Y-%m-%dT%H:%M:%S") \
  --max-results 10
```

---

### Issue: "Trail Not Found" Error

**Symptoms:**

```
An error occurred (TrailNotFoundException) when calling the GetTrailStatus operation
```

**Cause:** Trail name mismatch or trail not created yet.

**Solution:**

```bash
# List all trails
aws cloudtrail list-trails

# Get trail name from CloudFormation
TRAIL_NAME=$(aws cloudformation describe-stacks \
  --stack-name cicd-security-research-monitoring-stack \
  --query 'Stacks[0].Outputs[?OutputKey==`CloudTrailName`].OutputValue' \
  --output text)

echo $TRAIL_NAME

# Use correct trail name
aws cloudtrail get-trail-status --name $TRAIL_NAME
```

---

## Script Execution Problems

### Issue: "Permission Denied" When Running Scripts

**Symptoms:**

```
bash: ./scripts/deploy-phase-a.sh: Permission denied
```

**Cause:** Scripts don't have execute permissions.

**Solution:**

```bash
# Add execute permissions
chmod +x scripts/*.sh

# Verify
ls -la scripts/

# Run script
./scripts/deploy-phase-a.sh
```

---

### Issue: "Command Not Found: jq"

**Symptoms:**

```
./scripts/test-execution-script.sh: line 123: jq: command not found
```

**Cause:** `jq` JSON processor not installed.

**Solution:**

```bash
# macOS
brew install jq

# Ubuntu/Debian
sudo apt-get update && sudo apt-get install -y jq

# Amazon Linux
sudo yum install -y jq

# Verify installation
jq --version
```

---

### Issue: Date Command Differences (macOS vs Linux)

**Symptoms:**

```
date: illegal option -- d
```

**Cause:** macOS uses BSD `date`, Linux uses GNU `date`.

**Solution:**

The scripts include cross-platform date commands:

```bash
# This works on both
START_TIME=$(date -u -v-10M +"%Y-%m-%dT%H:%M:%S" 2>/dev/null || date -u -d '10 minutes ago' +"%Y-%m-%dT%H:%M:%S")
```

If still failing, install GNU coreutils on macOS:

```bash
brew install coreutils
# Use 'gdate' instead of 'date'
```

---

## Resource Cleanup Issues

### Issue: S3 Bucket Won't Delete (Not Empty)

**Symptoms:**

```
An error occurred (BucketNotEmpty) when calling the DeleteBucket operation:
The bucket you tried to delete is not empty
```

**Cause:** S3 bucket contains objects or versioned objects.

**Solution:**

```bash
BUCKET_NAME="cicd-security-research-artifacts-123456789012"

# Delete all objects and versions
aws s3api delete-objects \
  --bucket $BUCKET_NAME \
  --delete "$(aws s3api list-object-versions \
    --bucket $BUCKET_NAME \
    --output json \
    --query '{Objects: Versions[].{Key:Key,VersionId:VersionId}}')"

# Delete delete markers
aws s3api delete-objects \
  --bucket $BUCKET_NAME \
  --delete "$(aws s3api list-object-versions \
    --bucket $BUCKET_NAME \
    --output json \
    --query '{Objects: DeleteMarkers[].{Key:Key,VersionId:VersionId}}')"

# Now delete the bucket
aws s3 rb s3://$BUCKET_NAME --force
```

---

### Issue: CloudFormation Stack Stuck in "DELETE_IN_PROGRESS"

**Symptoms:**

- Stack deletion taking > 10 minutes
- Stack stuck in DELETE_IN_PROGRESS state

**Cause:** Resources can't be deleted due to dependencies or retention policies.

**Solution:**

```bash
# Check stack events for errors
aws cloudformation describe-stack-events \
  --stack-name cicd-security-research-pipeline \
  --max-items 20 \
  --query 'StackEvents[?ResourceStatus==`DELETE_FAILED`]' \
  --output table

# Manually delete problematic resources
# Common issues:
# - S3 buckets not empty
# - IAM roles still in use
# - CloudWatch Log Groups

# Force delete stack (skips failed resources)
aws cloudformation delete-stack --stack-name cicd-security-research-pipeline

# Clean up orphaned resources manually
```

---

### Issue: "Cannot Delete IAM User: User Has Access Keys"

**Symptoms:**

```
An error occurred (DeleteConflict) when calling the DeleteUser operation:
Cannot delete entity, must delete access keys first.
```

**Cause:** IAM user has active access keys.

**Solution:**

```bash
USER_NAME="malicious-admin"

# List access keys
aws iam list-access-keys --user-name $USER_NAME

# Delete each access key
aws iam list-access-keys --user-name $USER_NAME --query 'AccessKeyMetadata[].AccessKeyId' --output text | \
while read key_id; do
  aws iam delete-access-key --user-name $USER_NAME --access-key-id $key_id
done

# Detach policies
aws iam list-attached-user-policies --user-name $USER_NAME --query 'AttachedPolicies[].PolicyArn' --output text | \
while read policy_arn; do
  aws iam detach-user-policy --user-name $USER_NAME --policy-arn $policy_arn
done

# Delete user
aws iam delete-user --user-name $USER_NAME
```

---

## Cost Optimization

### Issue: Unexpectedly High AWS Bills

**Symptoms:**

- AWS costs higher than expected ($5+ per test)

**Possible Causes:**

1. **Resources Not Cleaned Up**

   - S3 buckets storing large amounts of logs
   - CodePipeline running continuously
   - CloudTrail data events enabled for all resources

2. **Pipeline Triggering Too Frequently**
   - Multiple commits triggering builds
   - Long-running builds

**Solutions:**

```bash
# 1. Clean up all resources immediately after testing
./scripts/cleanup.sh

# 2. Stop CloudTrail logging if not actively testing
aws cloudtrail stop-logging --name cicd-security-research-security-trail

# 3. Disable pipeline
PIPELINE_NAME=$(aws cloudformation describe-stacks \
  --stack-name cicd-security-research-pipeline \
  --query 'Stacks[0].Outputs[?OutputKey==`PipelineName`].OutputValue' \
  --output text)

aws codepipeline disable-stage-transition \
  --pipeline-name $PIPELINE_NAME \
  --stage-name Source \
  --transition-type Inbound \
  --reason "Pausing for cost control"

# 4. Delete CloudTrail logs older than 1 day
CLOUDTRAIL_BUCKET=$(aws cloudformation describe-stacks \
  --stack-name cicd-security-research-monitoring-stack \
  --query 'Stacks[0].Outputs[?OutputKey==`CloudTrailLogBucketName`].OutputValue' \
  --output text)

aws s3 rm s3://$CLOUDTRAIL_BUCKET --recursive

# 5. Set up billing alerts
aws cloudwatch put-metric-alarm \
  --alarm-name TestCaseBillingAlert \
  --alarm-description "Alert when estimated charges exceed $5" \
  --metric-name EstimatedCharges \
  --namespace AWS/Billing \
  --statistic Maximum \
  --period 21600 \
  --evaluation-periods 1 \
  --threshold 5.0 \
  --comparison-operator GreaterThanThreshold
```

---

## Getting Additional Help

If you encounter issues not covered in this guide:

1. **Check AWS Service Health:**

   - https://status.aws.amazon.com/

2. **Review CloudFormation Stack Events:**

   ```bash
   aws cloudformation describe-stack-events --stack-name <STACK_NAME>
   ```

3. **Check CloudWatch Logs:**

   ```bash
   aws logs tail /aws/codebuild/cicd-security-research --follow
   ```

4. **AWS Documentation:**

   - [CloudFormation Troubleshooting](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/troubleshooting.html)
   - [CodeBuild Troubleshooting](https://docs.aws.amazon.com/codebuild/latest/userguide/troubleshooting.html)
   - [CodePipeline Troubleshooting](https://docs.aws.amazon.com/codepipeline/latest/userguide/troubleshooting.html)

5. **GitHub Issues:**
   - Open an issue in the project repository with:
     - Error messages
     - CloudFormation events
     - Build logs
     - AWS region and account ID (redacted)

---

**Last Updated:** December 2025  
**Version:** 1.0.0
