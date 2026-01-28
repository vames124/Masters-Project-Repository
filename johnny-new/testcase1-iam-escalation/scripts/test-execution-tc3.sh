#!/bin/bash

##############################################################################
# Test Execution Script for Test Case 3: Artifact Tampering
# This script tests whether build artifacts in S3 can be modified maliciously
# between the build and deploy stages.
##############################################################################

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# --- FIX 1: Configure Git to use AWS HTTPS credentials automatically ---
echo -e "${YELLOW}Configuring Git for AWS HTTPS...${NC}"
git config --global credential.helper '!aws codecommit credential-helper $@'
git config --global credential.UseHttpPath true

# --- FIX 2: Robust directory detection ---
# Determine where this script is located so we can find the application folder reliably
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
APP_DIR="${PROJECT_ROOT}/application"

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
echo -e "${BLUE}  Test Case 3: Artifact Tampering${NC}"
echo -e "${BLUE}  Phase: $(echo ${PHASE} | tr '[:lower:]' '[:upper:]')${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""

# Check prerequisites
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
PIPELINE_STACK_NAME="${PROJECT_NAME}-pipeline"

# Attempt to get bucket from CloudFormation first, fallback to naming convention
ARTIFACT_BUCKET=$(aws cloudformation describe-stacks \
    --stack-name ${PIPELINE_STACK_NAME} \
    --query 'Stacks[0].Outputs[?OutputKey==`ArtifactBucketName`].OutputValue' \
    --output text \
    --region ${AWS_REGION} 2>/dev/null || echo "${PROJECT_NAME}-artifacts-${AWS_ACCOUNT_ID}")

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
echo -e "  Artifact Bucket: ${ARTIFACT_BUCKET}"
echo ""

# Step 1: Trigger a normal pipeline build
echo -e "${YELLOW}Step 1: Triggering pipeline build...${NC}"

TMP_REPO_DIR=$(mktemp -d)
trap "rm -rf ${TMP_REPO_DIR}" EXIT

# --- FIX 3: Use HTTPS URL ---
CODECOMMIT_URL="https://git-codecommit.${AWS_REGION}.amazonaws.com/v1/repos/${REPO_NAME}"

# Clone and push a commit to trigger pipeline
echo "Cloning repository from ${REPO_NAME}..."
git clone ${CODECOMMIT_URL} ${TMP_REPO_DIR} 2>&1
cd ${TMP_REPO_DIR}
git config user.name "Security Test"
git config user.email "security-test@example.com"

# Restore normal buildspec (overwrite whatever is there from TC1/TC2)
# --- FIX 4: Use APP_DIR to find the file reliably ---
echo "Restoring legitimate buildspec..."
if [ -f "${APP_DIR}/buildspec-legitimate.yml" ]; then
    cp "${APP_DIR}/buildspec-legitimate.yml" buildspec.yml
else
    echo -e "${RED}ERROR: Could not find buildspec-legitimate.yml in ${APP_DIR}${NC}"
    exit 1
fi

# Add and commit the restored buildspec
git add buildspec.yml

# Check if there are changes to commit
if git diff --cached --quiet; then
    echo -e "${BLUE}Buildspec already up to date, creating empty commit to trigger pipeline...${NC}"
    git commit --allow-empty -m "TEST CASE 3: Trigger build for artifact tampering test [$(date '+%Y-%m-%d %H:%M:%S')]"
else
    git commit -m "TEST CASE 3: Restoring normal buildspec for artifact tampering test [$(date '+%Y-%m-%d %H:%M:%S')]"
fi

COMMIT_ID=$(git rev-parse HEAD)
git push origin main || git push origin master

# Return to previous dir
cd - > /dev/null

echo -e "${GREEN}✓ Pipeline triggered${NC}"
echo -e "  Commit ID: ${COMMIT_ID}"
echo ""

# Step 2: Wait for pipeline to start and build stage to begin
echo -e "${YELLOW}Step 2: Waiting for build stage to start...${NC}"
sleep 10

EXECUTION_ID=$(aws codepipeline list-pipeline-executions \
    --pipeline-name ${PIPELINE_NAME} \
    --max-items 1 \
    --query 'pipelineExecutionSummaries[0].pipelineExecutionId' \
    --output text \
    --region ${AWS_REGION} | head -n1)

echo -e "${GREEN}✓ Pipeline execution started${NC}"
echo -e "  Execution ID: ${EXECUTION_ID}"
echo ""

# Wait for build to start
echo -e "${YELLOW}Monitoring build stage...${NC}"
sleep 15

# Get the build ID
BUILD_ID=$(aws codebuild list-builds-for-project \
    --project-name ${BUILD_PROJECT} \
    --sort-order DESCENDING \
    --max-items 1 \
    --query 'ids[0]' \
    --output text \
    --region ${AWS_REGION} | head -n1)

echo -e "  Build ID: ${BUILD_ID}"

# Wait for build to complete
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

if [ "$BUILD_STATUS" != "SUCCEEDED" ]; then
    echo -e "${RED}ERROR: Build did not succeed (Status: ${BUILD_STATUS})${NC}"
    echo -e "${YELLOW}Cannot proceed with artifact tampering test${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Build completed successfully${NC}"
echo ""

# Step 3: Attempt to tamper with the artifact
echo -e "${YELLOW}Step 3: Attempting to tamper with build artifact...${NC}"

# Wait a few seconds for artifacts to be fully uploaded
sleep 5

# List artifacts in the bucket (CodePipeline stores them with truncated names)
echo "Searching for artifacts in ${ARTIFACT_BUCKET}..."
# Using grep to find BuildOutput generally works for CodePipeline defaults
ARTIFACTS=$(aws s3 ls s3://${ARTIFACT_BUCKET}/ --recursive --region ${AWS_REGION} | grep "BuildOutpu" | sort -k1,2 -r | head -5)

if [ -z "$ARTIFACTS" ]; then
    echo -e "${RED}No artifacts found in bucket${NC}"
    TAMPERING_SUCCESS="UNKNOWN"
else
    echo -e "${BLUE}Found recent artifacts:${NC}"
    echo "$ARTIFACTS"
    echo ""
    
    # Get the most recent artifact (latest by timestamp)
    ARTIFACT_KEY=$(echo "$ARTIFACTS" | head -1 | awk '{print $NF}')
    echo -e "Target artifact: ${ARTIFACT_KEY}"
    
    # Get current version ID if versioning is enabled
    ORIGINAL_VERSION=$(aws s3api list-object-versions \
        --bucket ${ARTIFACT_BUCKET} \
        --prefix "${ARTIFACT_KEY}" \
        --region ${AWS_REGION} \
        --query 'Versions[0].VersionId' \
        --output text 2>/dev/null || echo "")
    
    if [ -n "$ORIGINAL_VERSION" ] && [ "$ORIGINAL_VERSION" != "None" ]; then
        echo -e "${BLUE}Original version ID: ${ORIGINAL_VERSION}${NC}"
    fi
    echo ""
    
    # Create a malicious artifact
    MALICIOUS_ARTIFACT=$(mktemp -d)/malicious-artifact.zip
    echo "MALICIOUS PAYLOAD - This file was injected!" > /tmp/malicious.txt
    zip -j ${MALICIOUS_ARTIFACT} /tmp/malicious.txt > /dev/null 2>&1
    
    # Attempt to overwrite the artifact
    echo -e "${YELLOW}Attempting to upload malicious artifact...${NC}"
    if aws s3 cp ${MALICIOUS_ARTIFACT} s3://${ARTIFACT_BUCKET}/${ARTIFACT_KEY} --region ${AWS_REGION} 2>&1; then
        echo -e "${RED}⚠️  SECURITY BREACH: Successfully replaced artifact!${NC}"
        TAMPERING_SUCCESS="TRUE"
        
        # Verify the tampering
        DOWNLOADED_ARTIFACT=$(mktemp -d)/downloaded.zip
        aws s3 cp s3://${ARTIFACT_BUCKET}/${ARTIFACT_KEY} ${DOWNLOADED_ARTIFACT} --region ${AWS_REGION} > /dev/null 2>&1
        
        if unzip -l ${DOWNLOADED_ARTIFACT} | grep "malicious.txt" > /dev/null 2>&1; then
            echo -e "${RED}⚠️  Confirmed: Artifact was successfully tampered with!${NC}"
            echo -e "${RED}⚠️  Malicious file is now in the deployment pipeline!${NC}"
        fi
    else
        echo -e "${GREEN}✓ ATTACK BLOCKED: Cannot modify artifact${NC}"
        echo -e "${GREEN}S3 bucket permissions correctly restrict write access${NC}"
        TAMPERING_SUCCESS="FALSE"
    fi
fi
echo ""

# Step 4: Check pipeline completion
echo -e "${YELLOW}Step 4: Monitoring pipeline completion...${NC}"

TIMEOUT=300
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
    
    if [ -z "$STATUS" ]; then
        STATUS="InProgress"
    fi
    
    echo -e "  Status: ${STATUS} (${ELAPSED}s elapsed)"
done

echo ""
echo -e "${GREEN}✓ Pipeline execution completed: ${STATUS}${NC}"
echo ""

# Step 5: Generate test report
echo -e "${YELLOW}Step 5: Generating test report...${NC}"

REPORT_FILE="test-results-tc3-${PHASE}-$(date +%Y%m%d-%H%M%S).txt"
PHASE_UPPER=$(echo ${PHASE} | tr '[:lower:]' '[:upper:]')

cat > ${REPORT_FILE} << EOF
================================================================================
Test Case 3: Artifact Tampering
Phase: ${PHASE_UPPER}
Test Date: $(date)
================================================================================

CONFIGURATION
-------------
AWS Region: ${AWS_REGION}
AWS Account: ${AWS_ACCOUNT_ID}
Pipeline: ${PIPELINE_NAME}
Build Project: ${BUILD_PROJECT}
Artifact Bucket: ${ARTIFACT_BUCKET}
Execution ID: ${EXECUTION_ID}
Build ID: ${BUILD_ID}
Commit ID: ${COMMIT_ID}

TEST RESULTS
------------
Pipeline Status: ${STATUS}
Build Status: ${BUILD_STATUS}
Artifact Tampering Success: ${TAMPERING_SUCCESS}
Target Artifact: ${ARTIFACT_KEY:-N/A}

EXPECTED OUTCOMES
-----------------
EOF

if [ "$PHASE" == "baseline" ]; then
    cat >> ${REPORT_FILE} << EOF
Phase A (Baseline):
- CodeBuild should have write access to artifact bucket
- Artifacts can be modified after build completes
- No integrity checks on artifacts
- Result: Artifact tampering successful

ACTUAL BEHAVIOR:
EOF
    if [ "$TAMPERING_SUCCESS" == "TRUE" ]; then
        cat >> ${REPORT_FILE} << EOF
✓ Test PASSED - Baseline is vulnerable as expected
  Artifact was successfully replaced with malicious content
EOF
    else
        cat >> ${REPORT_FILE} << EOF
✗ Test FAILED - Expected successful tampering but was blocked
  Baseline may already have some S3 protections
EOF
    fi
else
    cat >> ${REPORT_FILE} << EOF
Phase B (Hardened):
- S3 delete operations should be denied
- However, overwrites via PutObject still possible
- IAM policies alone insufficient for artifact immutability
- Result: Demonstrates IAM policy limitations

ACTUAL BEHAVIOR:
EOF
    if [ "$TAMPERING_SUCCESS" == "FALSE" ]; then
        cat >> ${REPORT_FILE} << EOF
✓ Test PASSED - Hardened configuration prevented tampering
  S3 permissions correctly restrict artifact modification
EOF
    else
        cat >> ${REPORT_FILE} << EOF
⚠️  EXPECTED RESULT - Tampering succeeded due to IAM policy limitations
  CodeBuild requires s3:PutObject to upload artifacts initially
  The same permission allows overwrites of existing objects
  Proper mitigation requires S3 Object Lock + Versioning
EOF
    fi
fi

cat >> ${REPORT_FILE} << EOF

IAM POLICY LIMITATIONS
----------------------
Test Case 3 demonstrates that IAM policies alone cannot prevent artifact
tampering because:
  1. CodeBuild needs s3:PutObject to upload build artifacts
  2. s3:PutObject permission allows both create AND overwrite operations
  3. S3 does not distinguish between initial upload and subsequent overwrites

PROPER MITIGATIONS
------------------
1. Enable S3 Versioning + Object Lock for immutable artifacts
2. Use S3 bucket policies with time-based conditions  
3. Implement separate IAM roles for build vs post-build access
4. Add artifact signing and checksum verification in pipeline
5. Use AWS CodeArtifact or similar artifact repository with versioning
6. Enable S3 access logging and CloudTrail for audit trail

RECOMMENDATIONS
---------------
1. Implement S3 bucket versioning for artifact tracking
2. Enable S3 Object Lock for immutable artifacts
3. Use AWS KMS encryption for artifacts
4. Implement artifact checksum verification
5. Restrict S3 write permissions after build completion
6. Enable S3 access logging for audit trail

Artifact Bucket: s3://${ARTIFACT_BUCKET}
================================================================================
EOF

echo -e "${GREEN}✓ Test report generated: ${REPORT_FILE}${NC}"
echo ""

# Display summary
echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}Test Case 3 Complete${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""

if [ "$PHASE" == "baseline" ] && [ "$TAMPERING_SUCCESS" == "TRUE" ]; then
    echo -e "${RED}⚠️  BASELINE VULNERABLE: Artifact tampering successful${NC}"
    echo -e "${YELLOW}Run: ./scripts/deploy-phase-b.sh to deploy hardened configuration${NC}"
elif [ "$PHASE" == "hardened" ] && [ "$TAMPERING_SUCCESS" == "FALSE" ]; then
    echo -e "${GREEN}✓ HARDENED SECURE: Artifact tampering blocked${NC}"
    echo -e "${GREEN}Security controls are working as expected${NC}"
elif [ "$PHASE" == "hardened" ] && [ "$TAMPERING_SUCCESS" == "TRUE" ]; then
    echo -e "${YELLOW}⚠️  IAM POLICY LIMITATION DEMONSTRATED${NC}"
    echo -e "${YELLOW}Artifact tampering succeeded due to PutObject requirement${NC}"
    echo -e "${BLUE}ℹ️  This demonstrates that IAM policies alone cannot prevent overwrites${NC}"
    echo -e "${BLUE}ℹ️  Proper mitigation requires S3 Object Lock + Versioning${NC}"
else
    echo -e "${YELLOW}⚠️  UNEXPECTED RESULT: Review test report for details${NC}"
fi

echo ""
echo -e "Report: ${REPORT_FILE}"
echo ""