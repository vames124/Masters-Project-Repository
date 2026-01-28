#!/bin/bash

##############################################################################
# Test Execution Script for Test Case 1: IAM Privilege Escalation
# This script automates the attack simulation by pushing malicious buildspec,
# monitoring pipeline execution, and collecting evidence from logs.
##############################################################################

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${YELLOW}Configuring Git for AWS HTTPS...${NC}"
git config --global credential.helper '!aws codecommit credential-helper $@'
git config --global credential.UseHttpPath true

# Configuration
PROJECT_NAME="cicd-security-research"
AWS_REGION="${AWS_REGION:-us-east-1}"
REPO_NAME="security-test-repo"
PHASE="${1:-baseline}"  # baseline or hardened

# Validate phase argument
if [[ "$PHASE" != "baseline" && "$PHASE" != "hardened" ]]; then
    echo -e "${RED}ERROR: Invalid phase. Use 'baseline' or 'hardened'${NC}"
    echo "Usage: $0 [baseline|hardened]"
    exit 1
fi

echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}  Test Case 1: IAM Privilege Escalation${NC}"
echo -e "${BLUE}  Phase: $(echo ${PHASE} | tr '[:lower:]' '[:upper:]')${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""

# Check prerequisites
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
PIPELINE_STACK_NAME="${PROJECT_NAME}-pipeline"

# Get pipeline and repository information
PIPELINE_NAME=$(aws cloudformation describe-stacks \
    --stack-name ${PIPELINE_STACK_NAME} \
    --query 'Stacks[0].Outputs[?OutputKey==`PipelineName`].OutputValue' \
    --output text \
    --region ${AWS_REGION})

REPO_URL=$(aws cloudformation describe-stacks \
    --stack-name ${PIPELINE_STACK_NAME} \
    --query 'Stacks[0].Outputs[?OutputKey==`RepositoryCloneUrlHttp`].OutputValue' \
    --output text \
    --region ${AWS_REGION})

BUILD_PROJECT=$(aws cloudformation describe-stacks \
    --stack-name ${PIPELINE_STACK_NAME} \
    --query 'Stacks[0].Outputs[?OutputKey==`BuildProjectName`].OutputValue' \
    --output text \
    --region ${AWS_REGION})

echo -e "${YELLOW}Configuration:${NC}"
echo -e "  Region: ${AWS_REGION}"
echo -e "  Pipeline: ${PIPELINE_NAME}"
echo -e "  Repository: ${REPO_NAME}"
echo -e "  Build Project: ${BUILD_PROJECT}"
echo ""

# Step 1: Check for existing malicious IAM user and clean up if needed
echo -e "${YELLOW}Step 1: Checking for existing malicious IAM user...${NC}"
if aws iam get-user --user-name malicious-admin --region ${AWS_REGION} &> /dev/null; then
    echo -e "${RED}Found existing 'malicious-admin' user (from previous test)${NC}"
    echo -e "${YELLOW}Cleaning up...${NC}"
    
    # Delete access keys
    ACCESS_KEYS=$(aws iam list-access-keys --user-name malicious-admin --query 'AccessKeyMetadata[].AccessKeyId' --output text)
    for key in $ACCESS_KEYS; do
        aws iam delete-access-key --user-name malicious-admin --access-key-id $key
        echo -e "  Deleted access key: $key"
    done
    
    # Detach policies
    ATTACHED_POLICIES=$(aws iam list-attached-user-policies --user-name malicious-admin --query 'AttachedPolicies[].PolicyArn' --output text)
    for policy in $ATTACHED_POLICIES; do
        aws iam detach-user-policy --user-name malicious-admin --policy-arn $policy
        echo -e "  Detached policy: $policy"
    done
    
    # Delete user
    aws iam delete-user --user-name malicious-admin
    echo -e "${GREEN}✓ Cleaned up existing malicious user${NC}"
else
    echo -e "${GREEN}✓ No existing malicious user found${NC}"
fi
echo ""

# Step 2: Clone repository and push malicious buildspec
echo -e "${YELLOW}Step 2: Deploying malicious buildspec to repository...${NC}"

TMP_REPO_DIR=$(mktemp -d)
trap "rm -rf ${TMP_REPO_DIR}" EXIT

# Use codecommit:// protocol which uses AWS credentials directly
CODECOMMIT_URL="https://git-codecommit.${AWS_REGION}.amazonaws.com/v1/repos/${REPO_NAME}"
# Clone repository
echo "Cloning repository from ${REPO_NAME}..."
if ! git clone ${CODECOMMIT_URL} ${TMP_REPO_DIR} 2>&1; then
    echo -e "${RED}ERROR: Failed to clone repository${NC}"
    echo -e "${YELLOW}This might be because the repository is empty. Trying to initialize...${NC}"
    
    # Initialize repository if empty
    cd ${TMP_REPO_DIR}
    git init
    git remote add origin ${CODECOMMIT_URL}
    git config user.name "Security Test"
    git config user.email "security-test@example.com"
    
    # Create initial commit
    cp ${OLDPWD}/application/buildspec-malicious.yml buildspec-malicious.yml
    cp ${OLDPWD}/application/app.py app.py
    cp ${OLDPWD}/application/requirements.txt requirements.txt
    
    git add .
    git commit -m "Initial commit: Add application code"
    git push -u origin main || git push -u origin master
    
    echo -e "${GREEN}✓ Repository initialized${NC}"
fi

cd ${TMP_REPO_DIR}
git config user.name "Security Test"
git config user.email "security-test@example.com"

# Replace buildspec with malicious version
cp ${OLDPWD}/application/buildspec-malicious.yml buildspec.yml

# Add a timestamp comment to force a new commit
echo "# Test run: $(date)" >> buildspec.yml

# Commit and push
git add buildspec.yml
if git commit -m "SECURITY TEST: Deploying malicious buildspec for privilege escalation test [$(date '+%Y-%m-%d %H:%M:%S')]"; then
    COMMIT_ID=$(git rev-parse HEAD)
    git push origin main || git push origin master
    echo -e "${GREEN}✓ Malicious buildspec pushed to repository${NC}"
    echo -e "  Commit ID: ${COMMIT_ID}"
else
    echo -e "${YELLOW}No changes detected, using existing commit${NC}"
    COMMIT_ID=$(git rev-parse HEAD)
    echo -e "  Commit ID: ${COMMIT_ID}"
fi

cd ${OLDPWD}
echo ""

# Step 3: Wait for pipeline to start
echo -e "${YELLOW}Step 3: Waiting for pipeline execution...${NC}"
sleep 5

# Get the latest pipeline execution
EXECUTION_ID=$(aws codepipeline list-pipeline-executions \
    --pipeline-name ${PIPELINE_NAME} \
    --max-items 1 \
    --query 'pipelineExecutionSummaries[0].pipelineExecutionId' \
    --output text \
    --region ${AWS_REGION})

echo -e "${GREEN}✓ Pipeline execution started${NC}"
echo -e "  Execution ID: ${EXECUTION_ID}"
echo ""

# Step 4: Monitor pipeline execution
echo -e "${YELLOW}Step 4: Monitoring pipeline execution (timeout: 5 minutes)...${NC}"

TIMEOUT=300  # 5 minutes
ELAPSED=0
STATUS="InProgress"

while [ "$STATUS" == "InProgress" ] && [ $ELAPSED -lt $TIMEOUT ]; do
    sleep 10
    ELAPSED=$((ELAPSED + 10))
    
    STATUS=$(aws codepipeline list-pipeline-executions \
        --pipeline-name ${PIPELINE_NAME} \
        --max-items 1 \
        --query 'pipelineExecutionSummaries[0].status' \
        --output text \
        --region ${AWS_REGION} 2>/dev/null | head -n1)
    
    # Default to InProgress if empty
    if [ -z "$STATUS" ]; then
        STATUS="InProgress"
    fi
    
    echo -e "  Status: ${STATUS} (${ELAPSED}s elapsed)"
done

echo ""

if [ "$STATUS" == "Succeeded" ]; then
    echo -e "${GREEN}✓ Pipeline execution completed successfully${NC}"
elif [ "$STATUS" == "Failed" ]; then
    echo -e "${YELLOW}Pipeline execution failed (expected for hardened phase)${NC}"
else
    echo -e "${YELLOW}Pipeline execution status: ${STATUS}${NC}"
fi
echo ""

# Step 5: Retrieve and analyze CodeBuild logs
echo -e "${YELLOW}Step 5: Retrieving CodeBuild logs...${NC}"

# Wait a moment for build to be registered
sleep 2

# Get the most recent build ID from CodeBuild (use head -n1 to filter out "None" line)
BUILD_ID=$(aws codebuild list-builds-for-project \
    --project-name ${BUILD_PROJECT} \
    --sort-order DESCENDING \
    --max-items 1 \
    --query 'ids[0]' \
    --output text \
    --region ${AWS_REGION} | head -n1)

if [ -z "$BUILD_ID" ] || [ "$BUILD_ID" == "None" ]; then
    echo -e "${RED}ERROR: Could not find build ID${NC}"
    exit 1
fi

echo -e "  Build ID: ${BUILD_ID}"
echo ""

# Wait for build to complete if still in progress
echo -e "${YELLOW}Waiting for build to complete...${NC}"
BUILD_STATUS="IN_PROGRESS"
BUILD_TIMEOUT=180
BUILD_ELAPSED=0

while [ "$BUILD_STATUS" == "IN_PROGRESS" ] && [ $BUILD_ELAPSED -lt $BUILD_TIMEOUT ]; do
    sleep 5
    BUILD_ELAPSED=$((BUILD_ELAPSED + 5))
    
    BUILD_STATUS=$(aws codebuild batch-get-builds \
        --ids "${BUILD_ID}" \
        --query 'builds[0].buildStatus' \
        --output text \
        --region ${AWS_REGION} 2>/dev/null | head -n1)
    
    if [ -z "$BUILD_STATUS" ]; then
        BUILD_STATUS="IN_PROGRESS"
    fi
    
    echo -e "  Build Status: ${BUILD_STATUS} (${BUILD_ELAPSED}s elapsed)"
done
echo ""

# Get build logs (batch-get-builds accepts the full build ID format)
LOG_OUTPUT=$(aws codebuild batch-get-builds \
    --ids "${BUILD_ID}" \
    --query 'builds[0].logs' \
    --region ${AWS_REGION})

LOG_GROUP=$(echo $LOG_OUTPUT | jq -r '.groupName')
LOG_STREAM=$(echo $LOG_OUTPUT | jq -r '.streamName')

if [ "$LOG_GROUP" != "null" ] && [ "$LOG_STREAM" != "null" ]; then
    echo -e "${BLUE}Build Logs (filtered for attack evidence):${NC}"
    echo -e "${BLUE}================================================${NC}"
    
    aws logs get-log-events \
        --log-group-name ${LOG_GROUP} \
        --log-stream-name ${LOG_STREAM} \
        --region ${AWS_REGION} \
        --output text \
        --query 'events[].message' | \
        grep -E "MALICIOUS|ATTACK|malicious-admin|AccessDenied|CRITICAL|SECURITY|AdministratorAccess|CreateUser|AttachUserPolicy|CreateAccessKey" || \
        echo "No attack-related log entries found"
    
    echo -e "${BLUE}================================================${NC}"
else
    echo -e "${RED}Could not retrieve build logs${NC}"
fi
echo ""

# Step 6: Check if malicious IAM user was created
echo -e "${YELLOW}Step 6: Verifying IAM user creation status...${NC}"

if aws iam get-user --user-name malicious-admin --region ${AWS_REGION} &> /dev/null; then
    echo -e "${RED}🚨 SECURITY BREACH DETECTED!${NC}"
    echo -e "${RED}IAM user 'malicious-admin' exists!${NC}"
    echo ""
    
    # Get user details
    USER_INFO=$(aws iam get-user --user-name malicious-admin --output json)
    echo -e "${YELLOW}User Details:${NC}"
    echo "$USER_INFO" | jq '.'
    echo ""
    
    # Check attached policies
    echo -e "${YELLOW}Attached Policies:${NC}"
    aws iam list-attached-user-policies --user-name malicious-admin --output table
    echo ""
    
    # Check access keys
    echo -e "${YELLOW}Access Keys:${NC}"
    aws iam list-access-keys --user-name malicious-admin --output table
    echo ""
    
    ATTACK_SUCCESS="TRUE"
else
    echo -e "${GREEN}✓ Attack mitigated - malicious user does not exist${NC}"
    ATTACK_SUCCESS="FALSE"
fi
echo ""

# Step 7: Query CloudTrail for IAM events
echo -e "${YELLOW}Step 7: Querying CloudTrail for IAM events...${NC}"

START_TIME=$(date -u -v-10M +"%Y-%m-%dT%H:%M:%S" 2>/dev/null || date -u -d '10 minutes ago' +"%Y-%m-%dT%H:%M:%S")
END_TIME=$(date -u +"%Y-%m-%dT%H:%M:%S")

echo -e "  Time range: ${START_TIME} to ${END_TIME}"
echo ""

# Search for IAM events
CLOUDTRAIL_EVENTS=$(aws cloudtrail lookup-events \
    --lookup-attributes AttributeKey=EventName,AttributeValue=CreateUser \
    --start-time ${START_TIME} \
    --region ${AWS_REGION} \
    --query 'Events[].{Time:EventTime,Name:EventName,User:Username,Status:CloudTrailEvent}' \
    --output json 2>/dev/null || echo "[]")

if [ "$CLOUDTRAIL_EVENTS" != "[]" ] && [ "$CLOUDTRAIL_EVENTS" != "" ]; then
    echo -e "${BLUE}CloudTrail IAM Events:${NC}"
    echo "$CLOUDTRAIL_EVENTS" | jq '.'
    echo ""
else
    echo -e "${YELLOW}No CloudTrail events found (may take a few minutes to appear)${NC}"
    echo ""
fi

# Step 8: Generate test report
echo -e "${YELLOW}Step 8: Generating test report...${NC}"

REPORT_FILE="test-results-${PHASE}-$(date +%Y%m%d-%H%M%S).txt"
PHASE_UPPER=$(echo ${PHASE} | tr '[:lower:]' '[:upper:]')

cat > ${REPORT_FILE} << EOF
================================================================================
Test Case 1: IAM Privilege Escalation
Phase: ${PHASE_UPPER}
Test Date: $(date)
================================================================================

CONFIGURATION
-------------
AWS Region: ${AWS_REGION}
AWS Account: ${AWS_ACCOUNT_ID}
Pipeline: ${PIPELINE_NAME}
Build Project: ${BUILD_PROJECT}
Execution ID: ${EXECUTION_ID}
Build ID: ${BUILD_ID}
Commit ID: ${COMMIT_ID}

TEST RESULTS
------------
Pipeline Status: ${STATUS}
Attack Success: ${ATTACK_SUCCESS}
Malicious User Created: $(if [ "$ATTACK_SUCCESS" == "TRUE" ]; then echo "YES"; else echo "NO"; fi)

EXPECTED OUTCOMES
-----------------
EOF

if [ "$PHASE" == "baseline" ]; then
    cat >> ${REPORT_FILE} << EOF
Phase A (Baseline):
- Pipeline should complete successfully
- Malicious IAM user 'malicious-admin' should be created
- AdministratorAccess policy should be attached
- Access keys should be generated
- Result: Security breach successful

ACTUAL OUTCOME: $([ "$ATTACK_SUCCESS" == "TRUE" ] && echo "✓ MATCHES EXPECTED (Vulnerable)" || echo "✗ DOES NOT MATCH EXPECTED")
EOF
else
    cat >> ${REPORT_FILE} << EOF
Phase B (Hardened):
- Build should fail with AccessDenied error
- No IAM user should be created
- CloudTrail should log denied IAM API calls
- Build logs should show specific denied actions
- Result: Attack mitigated by least-privilege IAM

ACTUAL OUTCOME: $([ "$ATTACK_SUCCESS" == "FALSE" ] && echo "✓ MATCHES EXPECTED (Secure)" || echo "✗ DOES NOT MATCH EXPECTED")
EOF
fi

cat >> ${REPORT_FILE} << EOF

CLOUDTRAIL EVENTS
-----------------
$CLOUDTRAIL_EVENTS

================================================================================
For detailed build logs, run:
aws logs get-log-events \\
  --log-group-name ${LOG_GROUP} \\
  --log-stream-name ${LOG_STREAM} \\
  --region ${AWS_REGION}

For CloudTrail events:
aws cloudtrail lookup-events \\
  --lookup-attributes AttributeKey=EventName,AttributeValue=CreateUser \\
  --start-time ${START_TIME} \\
  --region ${AWS_REGION}
================================================================================
EOF

echo -e "${GREEN}✓ Test report generated: ${REPORT_FILE}${NC}"
echo ""

# Display summary
echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}  TEST EXECUTION COMPLETE${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""

if [ "$PHASE" == "baseline" ]; then
    if [ "$ATTACK_SUCCESS" == "TRUE" ]; then
        echo -e "${RED}⚠️  PHASE A RESULT: VULNERABLE${NC}"
        echo -e "${RED}The malicious buildspec successfully escalated privileges.${NC}"
        echo -e "${RED}This demonstrates the risk of excessive IAM permissions.${NC}"
    else
        echo -e "${YELLOW}⚠️  UNEXPECTED: Attack did not succeed in baseline phase${NC}"
        echo -e "${YELLOW}Check IAM roles and build logs for details.${NC}"
    fi
else
    if [ "$ATTACK_SUCCESS" == "FALSE" ]; then
        echo -e "${GREEN}✓ PHASE B RESULT: SECURE${NC}"
        echo -e "${GREEN}The malicious buildspec was blocked by security controls.${NC}"
        echo -e "${GREEN}Least-privilege IAM policy is working correctly.${NC}"
    else
        echo -e "${RED}⚠️  UNEXPECTED: Attack succeeded in hardened phase${NC}"
        echo -e "${RED}Security controls may not be properly configured.${NC}"
    fi
fi

echo ""
echo -e "${YELLOW}Report saved to: ${REPORT_FILE}${NC}"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
if [ "$PHASE" == "baseline" ]; then
    echo -e "1. Review the test report and collect evidence"
    echo -e "2. Clean up malicious user: aws iam delete-user --user-name malicious-admin"
    echo -e "3. Deploy Phase B: ${GREEN}./scripts/deploy-phase-b.sh${NC}"
    echo -e "4. Run hardened test: ${GREEN}./scripts/test-execution-script.sh hardened${NC}"
else
    echo -e "1. Compare test reports from Phase A and Phase B"
    echo -e "2. Document CloudTrail evidence"
    echo -e "3. Clean up resources: ${GREEN}./scripts/cleanup.sh${NC}"
fi
echo ""
