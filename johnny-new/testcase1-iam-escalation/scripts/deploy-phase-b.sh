#!/bin/bash

##############################################################################
# Deploy Phase B - Hardened (Secure) Pipeline
# This script updates the AWS CI/CD infrastructure to use hardened IAM roles
# with least-privilege permissions to demonstrate attack mitigation.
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

echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}  AWS CI/CD Security Test - Phase B Deployment${NC}"
echo -e "${BLUE}  Test Case 1: IAM Privilege Escalation${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""

# Check prerequisites
echo -e "${YELLOW}Checking prerequisites...${NC}"

if ! aws sts get-caller-identity &> /dev/null; then
    echo -e "${RED}ERROR: AWS credentials are not configured${NC}"
    exit 1
fi

AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ARTIFACT_BUCKET="${PROJECT_NAME}-artifacts-${AWS_ACCOUNT_ID}"

echo -e "${GREEN}✓ AWS CLI configured${NC}"
echo -e "  Account ID: ${AWS_ACCOUNT_ID}"
echo -e "  Region: ${AWS_REGION}"
echo ""

# Verify Phase A is deployed
PIPELINE_STACK_NAME="${PROJECT_NAME}-pipeline"
if ! aws cloudformation describe-stacks --stack-name ${PIPELINE_STACK_NAME} --region ${AWS_REGION} &> /dev/null; then
    echo -e "${RED}ERROR: Pipeline stack not found. Deploy Phase A first.${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Phase A infrastructure detected${NC}"
echo ""

# Step 1: Deploy Hardened IAM Roles
echo -e "${YELLOW}Step 1/3: Deploying hardened IAM roles...${NC}"
IAM_HARDENED_STACK="${PROJECT_NAME}-iam-hardened"

aws cloudformation deploy \
    --template-file cloudformation/iam-roles-hardened.yaml \
    --stack-name ${IAM_HARDENED_STACK} \
    --parameter-overrides \
        ProjectName=${PROJECT_NAME} \
        ArtifactBucketName=${ARTIFACT_BUCKET} \
        RepositoryName=${REPO_NAME} \
    --region ${AWS_REGION} \
    --capabilities CAPABILITY_NAMED_IAM \
    --no-fail-on-empty-changeset

echo -e "${GREEN}✓ Hardened IAM roles deployed${NC}"
echo -e "${GREEN}✓ Least-privilege permissions configured${NC}"
echo -e "${GREEN}✓ Explicit IAM deny policy applied${NC}"
echo ""

# Step 2: Update Pipeline to Use Hardened Roles
echo -e "${YELLOW}Step 2/3: Updating pipeline to use hardened roles...${NC}"

aws cloudformation deploy \
    --template-file cloudformation/pipeline-testcase1.yaml \
    --stack-name ${PIPELINE_STACK_NAME} \
    --parameter-overrides \
        ProjectName=${PROJECT_NAME} \
        RepositoryName=${REPO_NAME} \
        IAMRoleStackName=${IAM_HARDENED_STACK} \
    --region ${AWS_REGION} \
    --capabilities CAPABILITY_NAMED_IAM \
    --no-fail-on-empty-changeset

echo -e "${GREEN}✓ Pipeline updated to use hardened IAM roles${NC}"
echo ""

# Step 3: Delete Baseline IAM Stack (now safe to delete)
echo -e "${YELLOW}Step 3/3: Removing baseline IAM roles...${NC}"
IAM_BASELINE_STACK="${PROJECT_NAME}-iam-baseline"

if aws cloudformation describe-stacks --stack-name ${IAM_BASELINE_STACK} --region ${AWS_REGION} &> /dev/null; then
    aws cloudformation delete-stack \
        --stack-name ${IAM_BASELINE_STACK} \
        --region ${AWS_REGION}
    
    echo -e "${YELLOW}Waiting for baseline IAM stack deletion (max 2 minutes)...${NC}"
    aws cloudformation wait stack-delete-complete \
        --stack-name ${IAM_BASELINE_STACK} \
        --region ${AWS_REGION} || {
        echo -e "${RED}WARNING: Stack deletion is taking longer than expected${NC}"
        echo -e "${YELLOW}You can check status with: aws cloudformation describe-stacks --stack-name ${IAM_BASELINE_STACK}${NC}"
    }
    
    echo -e "${GREEN}✓ Baseline IAM roles removed${NC}"
else
    echo -e "${YELLOW}Baseline IAM stack not found (may already be deleted)${NC}"
fi
echo ""

# Get pipeline name
PIPELINE_NAME=$(aws cloudformation describe-stacks \
    --stack-name ${PIPELINE_STACK_NAME} \
    --query 'Stacks[0].Outputs[?OutputKey==`PipelineName`].OutputValue' \
    --output text \
    --region ${AWS_REGION})

# Display deployment summary
echo -e "${BLUE}================================================${NC}"
echo -e "${GREEN}Phase B Deployment Complete!${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""
echo -e "${YELLOW}Deployment Summary:${NC}"
echo -e "  Project: ${PROJECT_NAME}"
echo -e "  Region: ${AWS_REGION}"
echo -e "  Account: ${AWS_ACCOUNT_ID}"
echo ""
echo -e "${YELLOW}Stack Names:${NC}"
echo -e "  IAM Roles: ${IAM_HARDENED_STACK} ${GREEN}(HARDENED)${NC}"
echo -e "  Pipeline: ${PIPELINE_STACK_NAME}"
echo ""
echo -e "${GREEN}✓ SECURITY CONTROLS ACTIVE:${NC}"
echo -e "  ✓ Least-privilege IAM permissions"
echo -e "  ✓ Explicit IAM operation deny"
echo -e "  ✓ Scoped S3 access"
echo -e "  ✓ Limited CodeCommit read access"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo -e "1. Run: ${GREEN}./scripts/test-execution-script.sh hardened${NC}"
echo -e "2. The test script will push the malicious buildspec"
echo -e "3. Verify that the attack is blocked with AccessDenied"
echo -e "4. Compare CloudTrail logs between Phase A and Phase B"
echo ""
echo -e "${BLUE}View pipeline status:${NC}"
echo -e "aws codepipeline get-pipeline-state --name ${PIPELINE_NAME} --region ${AWS_REGION}"
echo ""
