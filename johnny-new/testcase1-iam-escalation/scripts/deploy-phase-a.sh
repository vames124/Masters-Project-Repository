#!/bin/bash

##############################################################################
# Deploy Phase A - Baseline (Insecure) Pipeline
# This script deploys the AWS CI/CD infrastructure with an insecure IAM
# configuration to demonstrate successful privilege escalation attacks.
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
ALERT_EMAIL="${ALERT_EMAIL:-}"

echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}  AWS CI/CD Security Test - Phase A Deployment${NC}"
echo -e "${BLUE}  Test Case 1: IAM Privilege Escalation${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""

# Check prerequisites
echo -e "${YELLOW}Checking prerequisites...${NC}"

if ! command -v aws &> /dev/null; then
    echo -e "${RED}ERROR: AWS CLI is not installed${NC}"
    exit 1
fi

if ! aws sts get-caller-identity &> /dev/null; then
    echo -e "${RED}ERROR: AWS credentials are not configured${NC}"
    exit 1
fi

AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
echo -e "${GREEN}✓ AWS CLI configured${NC}"
echo -e "  Account ID: ${AWS_ACCOUNT_ID}"
echo -e "  Region: ${AWS_REGION}"
echo ""

# Step 1: Deploy Monitoring Stack
echo -e "${YELLOW}Step 1/4: Deploying Monitoring Stack...${NC}"
MONITORING_STACK_NAME="${PROJECT_NAME}-monitoring-stack"

if [ -n "$ALERT_EMAIL" ]; then
    ALERT_PARAM="AlertEmailAddress=${ALERT_EMAIL}"
else
    ALERT_PARAM=""
fi

aws cloudformation deploy \
    --template-file cloudformation/monitoring-stack.yaml \
    --stack-name ${MONITORING_STACK_NAME} \
    --parameter-overrides \
        ProjectName=${PROJECT_NAME} \
        ${ALERT_PARAM} \
    --region ${AWS_REGION} \
    --capabilities CAPABILITY_NAMED_IAM \
    --no-fail-on-empty-changeset

echo -e "${GREEN}✓ Monitoring stack deployed${NC}"
echo ""

# Wait for CloudTrail to be ready
echo -e "${YELLOW}Waiting for CloudTrail to become active...${NC}"
sleep 10
echo -e "${GREEN}✓ CloudTrail is ready${NC}"
echo ""

# Step 2: Deploy IAM Roles (Baseline - Insecure)
echo -e "${YELLOW}Step 2/4: Deploying IAM Roles (BASELINE - INSECURE)...${NC}"
IAM_STACK_NAME="${PROJECT_NAME}-iam-baseline"

aws cloudformation deploy \
    --template-file cloudformation/iam-roles-baseline.yaml \
    --stack-name ${IAM_STACK_NAME} \
    --parameter-overrides \
        ProjectName=${PROJECT_NAME} \
    --region ${AWS_REGION} \
    --capabilities CAPABILITY_NAMED_IAM \
    --no-fail-on-empty-changeset

echo -e "${GREEN}✓ IAM roles deployed (with AdministratorAccess)${NC}"
echo -e "${RED}⚠️  WARNING: CodeBuild role has full administrator access!${NC}"
echo ""

# Step 3: Deploy Pipeline Stack
echo -e "${YELLOW}Step 3/4: Deploying CI/CD Pipeline...${NC}"
PIPELINE_STACK_NAME="${PROJECT_NAME}-pipeline"

# Get artifact bucket name first (will be created by the stack)
ARTIFACT_BUCKET="${PROJECT_NAME}-artifacts-${AWS_ACCOUNT_ID}"

aws cloudformation deploy \
    --template-file cloudformation/pipeline-testcase1.yaml \
    --stack-name ${PIPELINE_STACK_NAME} \
    --parameter-overrides \
        ProjectName=${PROJECT_NAME} \
        RepositoryName=${REPO_NAME} \
        IAMRoleStackName=${IAM_STACK_NAME} \
    --region ${AWS_REGION} \
    --capabilities CAPABILITY_NAMED_IAM \
    --no-fail-on-empty-changeset

echo -e "${GREEN}✓ Pipeline stack deployed${NC}"
echo ""

# Get stack outputs
REPO_URL=$(aws cloudformation describe-stacks \
    --stack-name ${PIPELINE_STACK_NAME} \
    --query 'Stacks[0].Outputs[?OutputKey==`RepositoryCloneUrlHttp`].OutputValue' \
    --output text \
    --region ${AWS_REGION})

PIPELINE_NAME=$(aws cloudformation describe-stacks \
    --stack-name ${PIPELINE_STACK_NAME} \
    --query 'Stacks[0].Outputs[?OutputKey==`PipelineName`].OutputValue' \
    --output text \
    --region ${AWS_REGION})

# Step 4: Initialize Repository with Application Code
echo -e "${YELLOW}Step 4/4: Initializing CodeCommit repository...${NC}"

# Create temporary directory for git operations
TMP_REPO_DIR=$(mktemp -d)
cd ${TMP_REPO_DIR}

# Initialize git repository
git init
git config user.name "Security Test"
git config user.email "security-test@example.com"

# Copy application files
cp -r ${OLDPWD}/application/* .

# Use legitimate buildspec initially
cp buildspec-legitimate.yml buildspec.yml

# Create .gitignore
cat > .gitignore << 'EOF'
__pycache__/
*.pyc
*.pyo
*.pyd
.Python
env/
venv/
dist/
*.egg-info/
.pytest_cache/
.coverage
EOF

# Initial commit
git add .
git commit -m "Initial commit - Flask application with legitimate buildspec"
git branch -M main
git remote -v

# Push to CodeCommit using codecommit:// protocol (force push to overwrite any existing content)
git remote add origin ${REPO_URL}
git config credential.helper '!aws codecommit credential-helper $@'
git config credential.UseHttpPath true
git push -u origin main --force

cd ${OLDPWD}
rm -rf ${TMP_REPO_DIR}

echo -e "${GREEN}✓ Repository initialized with application code${NC}"
echo ""

# Wait for initial pipeline execution
echo -e "${YELLOW}Waiting for initial pipeline execution...${NC}"
sleep 5

# Display deployment summary
echo -e "${BLUE}================================================${NC}"
echo -e "${GREEN}Phase A Deployment Complete!${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""
echo -e "${YELLOW}Deployment Summary:${NC}"
echo -e "  Project: ${PROJECT_NAME}"
echo -e "  Region: ${AWS_REGION}"
echo -e "  Account: ${AWS_ACCOUNT_ID}"
echo ""
echo -e "${YELLOW}Stack Names:${NC}"
echo -e "  Monitoring: ${MONITORING_STACK_NAME}"
echo -e "  IAM Roles: ${IAM_STACK_NAME}"
echo -e "  Pipeline: ${PIPELINE_STACK_NAME}"
echo ""
echo -e "${YELLOW}Resources:${NC}"
echo -e "  Repository URL: ${REPO_URL}"
echo -e "  Pipeline Name: ${PIPELINE_NAME}"
echo -e "  Artifact Bucket: ${ARTIFACT_BUCKET}"
echo ""
echo -e "${RED}⚠️  SECURITY WARNING:${NC}"
echo -e "${RED}This configuration is INTENTIONALLY INSECURE for testing purposes.${NC}"
echo -e "${RED}CodeBuild has AdministratorAccess and can be exploited for privilege escalation.${NC}"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo -e "1. Verify the pipeline runs successfully with legitimate buildspec"
echo -e "2. Run: ${GREEN}./scripts/test-execution-script.sh baseline${NC}"
echo -e "3. The test script will push the malicious buildspec and monitor results"
echo ""
echo -e "${BLUE}View pipeline status:${NC}"
echo -e "aws codepipeline get-pipeline-state --name ${PIPELINE_NAME} --region ${AWS_REGION}"
echo ""
