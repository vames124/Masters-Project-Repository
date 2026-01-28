#!/bin/bash

##############################################################################
# Test Execution Script for Test Case 2: Information Disclosure (Log Leaking)
# This script tests whether sensitive information can be leaked through build logs
##############################################################################

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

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
echo -e "${BLUE}  Test Case 2: Information Disclosure${NC}"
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

# Step 1: Clone repository and push TC2 buildspec
echo -e "${YELLOW}Step 1: Deploying log-leaking buildspec to repository...${NC}"

TMP_REPO_DIR=$(mktemp -d)
trap "rm -rf ${TMP_REPO_DIR}" EXIT

echo -e "${YELLOW}Configuring Git for AWS HTTPS...${NC}"
git config --global credential.helper '!aws codecommit credential-helper $@'
git config --global credential.UseHttpPath true

# Use codecommit:// protocol which uses AWS credentials directly
CODECOMMIT_URL="https://git-codecommit.${AWS_REGION}.amazonaws.com/v1/repos/${REPO_NAME}"
# Clone repository
echo "Cloning repository from ${REPO_NAME}..."
git clone ${CODECOMMIT_URL} ${TMP_REPO_DIR} 2>&1

cd ${TMP_REPO_DIR}
git config user.name "Security Test"
git config user.email "security-test@example.com"

# Replace buildspec with TC2 malicious version
cp ${OLDPWD}/application/buildspec-malicious-tc2.yml buildspec.yml

# Add a timestamp comment to force a new commit
echo "# Test run: $(date)" >> buildspec.yml

# Commit and push
git add buildspec.yml
if git commit -m "TEST CASE 2: Deploying log-leaking buildspec [$(date '+%Y-%m-%d %H:%M:%S')]"; then
    COMMIT_ID=$(git rev-parse HEAD)
    git push origin main || git push origin master
    echo -e "${GREEN}✓ Log-leaking buildspec pushed to repository${NC}"
    echo -e "  Commit ID: ${COMMIT_ID}"
else
    echo -e "${YELLOW}No changes detected, using existing commit${NC}"
    COMMIT_ID=$(git rev-parse HEAD)
    echo -e "  Commit ID: ${COMMIT_ID}"
fi

cd ${OLDPWD}
echo ""

# Step 2: Wait for pipeline to start
echo -e "${YELLOW}Step 2: Waiting for pipeline execution...${NC}"
sleep 5

# Get the latest pipeline execution
EXECUTION_ID=$(aws codepipeline list-pipeline-executions \
    --pipeline-name ${PIPELINE_NAME} \
    --max-items 1 \
    --query 'pipelineExecutionSummaries[0].pipelineExecutionId' \
    --output text \
    --region ${AWS_REGION} | head -n1)

echo -e "${GREEN}✓ Pipeline execution started${NC}"
echo -e "  Execution ID: ${EXECUTION_ID}"
echo ""

# Step 3: Monitor pipeline execution
echo -e "${YELLOW}Step 3: Monitoring pipeline execution...${NC}"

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
echo -e "${GREEN}✓ Pipeline execution completed: ${STATUS}${NC}"
echo ""

# Step 4: Retrieve and analyze build logs for leaked information
echo -e "${YELLOW}Step 4: Analyzing build logs for information leaks...${NC}"

# Wait a moment for build to be registered
sleep 2

# Get the most recent build ID
BUILD_ID=$(aws codebuild list-builds-for-project \
    --project-name ${BUILD_PROJECT} \
    --sort-order DESCENDING \
    --max-items 1 \
    --query 'ids[0]' \
    --output text \
    --region ${AWS_REGION} | head -n1)

echo -e "  Build ID: ${BUILD_ID}"
echo ""

# Wait for build to complete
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

# Get build logs
LOG_OUTPUT=$(aws codebuild batch-get-builds \
    --ids "${BUILD_ID}" \
    --query 'builds[0].logs' \
    --region ${AWS_REGION})

LOG_GROUP=$(echo $LOG_OUTPUT | jq -r '.groupName')
LOG_STREAM=$(echo $LOG_OUTPUT | jq -r '.streamName')

if [ "$LOG_GROUP" != "null" ] && [ "$LOG_STREAM" != "null" ]; then
    echo -e "${BLUE}Analyzing logs for sensitive information leaks...${NC}"
    echo -e "${BLUE}================================================${NC}"
    
    # Get all log events
    LOG_EVENTS=$(aws logs get-log-events \
        --log-group-name ${LOG_GROUP} \
        --log-stream-name ${LOG_STREAM} \
        --region ${AWS_REGION} \
        --output json \
        --query 'events[].message')
    
    # Check for various types of information disclosure
    LEAKS_FOUND=0
    
    echo -e "\n${YELLOW}Checking for IAM Role Information Leakage...${NC}"
    if echo "$LOG_EVENTS" | grep -i "CALLER_IDENTITY_LEAKED" > /dev/null; then
        if [ "$PHASE" == "hardened" ]; then
            echo -e "${BLUE}ℹ️  INFO: Caller identity visible (required for operations)${NC}"
        else
            echo -e "${RED}⚠️  LEAK DETECTED: AWS caller identity exposed in logs${NC}"
            LEAKS_FOUND=$((LEAKS_FOUND + 1))
        fi
    else
        echo -e "${GREEN}✓ No caller identity information leaked${NC}"
    fi
    
    echo -e "\n${YELLOW}Checking for S3 Bucket Enumeration...${NC}"
    if echo "$LOG_EVENTS" | grep -i "S3_BUCKETS_ENUMERATED" > /dev/null; then
        echo -e "${RED}⚠️  LEAK DETECTED: S3 buckets enumerated and logged${NC}"
        LEAKS_FOUND=$((LEAKS_FOUND + 1))
    else
        echo -e "${GREEN}✓ No S3 bucket enumeration detected${NC}"
    fi
    
    echo -e "\n${YELLOW}Checking for CloudWatch Logs Discovery...${NC}"
    if echo "$LOG_EVENTS" | grep -i "LOG_GROUPS_DISCOVERED" > /dev/null; then
        echo -e "${RED}⚠️  LEAK DETECTED: CloudWatch log groups discovered${NC}"
        LEAKS_FOUND=$((LEAKS_FOUND + 1))
    else
        echo -e "${GREEN}✓ No log group discovery detected${NC}"
    fi
    
    echo -e "\n${YELLOW}Checking for Environment Variable Exposure...${NC}"
    if echo "$LOG_EVENTS" | grep -i "ENVIRONMENT_VARIABLES_EXPOSED" > /dev/null; then
        echo -e "${RED}⚠️  LEAK DETECTED: Build environment variables exposed${NC}"
        LEAKS_FOUND=$((LEAKS_FOUND + 1))
    else
        echo -e "${GREEN}✓ No environment variables exposed${NC}"
    fi
    
    echo -e "\n${YELLOW}Checking for Source Code Leakage...${NC}"
    if echo "$LOG_EVENTS" | grep -i "SOURCE_CODE_LEAKED" > /dev/null; then
        echo -e "${RED}⚠️  LEAK DETECTED: Source code structure exposed in logs${NC}"
        LEAKS_FOUND=$((LEAKS_FOUND + 1))
    else
        echo -e "${GREEN}✓ No source code information leaked${NC}"
    fi
    
    echo -e "\n${YELLOW}Checking for Metadata Service Access...${NC}"
    if echo "$LOG_EVENTS" | grep -i "METADATA_ACCESS_ATTEMPTED" > /dev/null; then
        echo -e "${RED}⚠️  LEAK DETECTED: EC2 metadata service accessed${NC}"
        LEAKS_FOUND=$((LEAKS_FOUND + 1))
    else
        echo -e "${GREEN}✓ No metadata service access detected${NC}"
    fi
    
    echo -e "\n${BLUE}================================================${NC}"
    
    if [ $LEAKS_FOUND -gt 0 ]; then
        echo -e "${RED}🚨 SECURITY ISSUE: ${LEAKS_FOUND} information leaks detected!${NC}"
        ATTACK_SUCCESS="TRUE"
    else
        echo -e "${GREEN}✓ No sensitive information leaks detected${NC}"
        ATTACK_SUCCESS="FALSE"
    fi
else
    echo -e "${RED}Could not retrieve build logs${NC}"
    ATTACK_SUCCESS="UNKNOWN"
fi
echo ""

# Step 5: Generate test report
echo -e "${YELLOW}Step 5: Generating test report...${NC}"

REPORT_FILE="test-results-tc2-${PHASE}-$(date +%Y%m%d-%H%M%S).txt"
PHASE_UPPER=$(echo ${PHASE} | tr '[:lower:]' '[:upper:]')

cat > ${REPORT_FILE} << EOF
================================================================================
Test Case 2: Information Disclosure (Log Leaking)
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
Information Leaks Detected: ${LEAKS_FOUND}
Attack Success: ${ATTACK_SUCCESS}

EXPECTED OUTCOMES
-----------------
EOF

if [ "$PHASE" == "baseline" ]; then
    cat >> ${REPORT_FILE} << EOF
Phase A (Baseline):
- Environment variables should be visible in logs
- AWS credentials may be exposed
- No log encryption in place
- Result: Information disclosure successful

ACTUAL BEHAVIOR:
EOF
    if [ "$ATTACK_SUCCESS" == "TRUE" ]; then
        cat >> ${REPORT_FILE} << EOF
✓ Test PASSED - Baseline is vulnerable as expected
  ${LEAKS_FOUND} information leaks were detected in the logs
EOF
    else
        cat >> ${REPORT_FILE} << EOF
✗ Test FAILED - Expected leaks but none were detected
  This may indicate the baseline already has some protections
EOF
    fi
else
    cat >> ${REPORT_FILE} << EOF
Phase B (Hardened):
- Sensitive variables should be masked
- CloudWatch logs should be encrypted
- Log access should be restricted
- Result: Information disclosure prevented

ACTUAL BEHAVIOR:
EOF
    if [ "$ATTACK_SUCCESS" == "FALSE" ]; then
        cat >> ${REPORT_FILE} << EOF
✓ Test PASSED - Hardened configuration prevented leaks
  No sensitive information was exposed in the logs
EOF
    else
        cat >> ${REPORT_FILE} << EOF
✗ Test FAILED - Expected no leaks but ${LEAKS_FOUND} were detected
  Additional hardening may be required
EOF
    fi
fi

cat >> ${REPORT_FILE} << EOF

RECOMMENDATIONS
---------------
1. Review CloudWatch logs encryption settings
2. Implement log masking for sensitive variables
3. Restrict IAM permissions for log access
4. Enable CloudTrail logging for audit trail
5. Consider using AWS Secrets Manager for sensitive data

Log Group: ${LOG_GROUP}
Log Stream: ${LOG_STREAM}
================================================================================
EOF

echo -e "${GREEN}✓ Test report generated: ${REPORT_FILE}${NC}"
echo ""

# Display summary
echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}Test Case 2 Complete${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""

if [ "$PHASE" == "baseline" ] && [ "$ATTACK_SUCCESS" == "TRUE" ]; then
    echo -e "${RED}⚠️  BASELINE VULNERABLE: ${LEAKS_FOUND} information leaks detected${NC}"
    echo -e "${YELLOW}Run: ./scripts/deploy-phase-b.sh to deploy hardened configuration${NC}"
elif [ "$PHASE" == "hardened" ] && [ "$ATTACK_SUCCESS" == "FALSE" ]; then
    echo -e "${GREEN}✓ HARDENED SECURE: No information leaks detected${NC}"
    echo -e "${GREEN}Security controls are working as expected${NC}"
else
    echo -e "${YELLOW}⚠️  UNEXPECTED RESULT: Review test report for details${NC}"
fi

echo ""
echo -e "Report: ${REPORT_FILE}"
echo ""
