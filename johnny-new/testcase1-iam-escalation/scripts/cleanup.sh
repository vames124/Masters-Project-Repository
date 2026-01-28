#!/bin/bash

##############################################################################
# Cleanup Script for Test Case 1
# This script removes all AWS resources created during testing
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

echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}  AWS CI/CD Security Test - Cleanup${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""

AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

echo -e "${YELLOW}This will delete ALL resources created for Test Case 1:${NC}"
echo -e "  - CloudFormation stacks (pipeline, IAM, monitoring)"
echo -e "  - S3 buckets (artifacts, CloudTrail logs)"
echo -e "  - CodeCommit repository"
echo -e "  - CloudWatch logs"
echo -e "  - Any malicious IAM users"
echo ""
echo -e "${RED}This action cannot be undone!${NC}"
echo ""
read -p "Are you sure you want to continue? (yes/no): " CONFIRM

if [ "$CONFIRM" != "yes" ]; then
    echo -e "${YELLOW}Cleanup cancelled${NC}"
    exit 0
fi

echo ""

# Step 1: Delete malicious IAM user if exists
echo -e "${YELLOW}Step 1/6: Cleaning up malicious IAM users...${NC}"

if aws iam get-user --user-name malicious-admin --region ${AWS_REGION} &> /dev/null; then
    echo -e "  Found 'malicious-admin' user, deleting..."
    
    # Delete access keys
    ACCESS_KEYS=$(aws iam list-access-keys --user-name malicious-admin --query 'AccessKeyMetadata[].AccessKeyId' --output text)
    for key in $ACCESS_KEYS; do
        aws iam delete-access-key --user-name malicious-admin --access-key-id $key
        echo -e "    Deleted access key: $key"
    done
    
    # Detach policies
    ATTACHED_POLICIES=$(aws iam list-attached-user-policies --user-name malicious-admin --query 'AttachedPolicies[].PolicyArn' --output text)
    for policy in $ATTACHED_POLICIES; do
        aws iam detach-user-policy --user-name malicious-admin --policy-arn $policy
        echo -e "    Detached policy: $policy"
    done
    
    # Delete inline policies
    INLINE_POLICIES=$(aws iam list-user-policies --user-name malicious-admin --query 'PolicyNames[]' --output text)
    for policy in $INLINE_POLICIES; do
        aws iam delete-user-policy --user-name malicious-admin --policy-name $policy
        echo -e "    Deleted inline policy: $policy"
    done
    
    # Delete user
    aws iam delete-user --user-name malicious-admin
    echo -e "${GREEN}✓ Malicious user deleted${NC}"
else
    echo -e "${GREEN}✓ No malicious user found${NC}"
fi
echo ""

# Step 2: Delete Pipeline Stack
echo -e "${YELLOW}Step 2/6: Deleting pipeline stack...${NC}"
PIPELINE_STACK="${PROJECT_NAME}-pipeline"

if aws cloudformation describe-stacks --stack-name ${PIPELINE_STACK} --region ${AWS_REGION} &> /dev/null; then
    # Get artifact bucket before deleting stack
    ARTIFACT_BUCKET=$(aws cloudformation describe-stacks \
        --stack-name ${PIPELINE_STACK} \
        --query 'Stacks[0].Outputs[?OutputKey==`ArtifactBucketName`].OutputValue' \
        --output text \
        --region ${AWS_REGION} 2>/dev/null || echo "")
    
    aws cloudformation delete-stack \
        --stack-name ${PIPELINE_STACK} \
        --region ${AWS_REGION}
    
    echo -e "${YELLOW}Waiting for pipeline stack deletion...${NC}"
    aws cloudformation wait stack-delete-complete \
        --stack-name ${PIPELINE_STACK} \
        --region ${AWS_REGION} 2>/dev/null || true
    
    echo -e "${GREEN}✓ Pipeline stack deleted${NC}"
    
    # Empty and delete artifact bucket
    if [ -n "$ARTIFACT_BUCKET" ]; then
        echo -e "  Emptying artifact bucket: ${ARTIFACT_BUCKET}"
        aws s3 rm s3://${ARTIFACT_BUCKET} --recursive --region ${AWS_REGION} 2>/dev/null || true
        aws s3 rb s3://${ARTIFACT_BUCKET} --force --region ${AWS_REGION} 2>/dev/null || true
        echo -e "${GREEN}  ✓ Artifact bucket deleted${NC}"
    fi
else
    echo -e "${YELLOW}Pipeline stack not found${NC}"
fi
echo ""

# Step 3: Delete IAM Stacks
echo -e "${YELLOW}Step 3/6: Deleting IAM stacks...${NC}"

for IAM_STACK in "${PROJECT_NAME}-iam-baseline" "${PROJECT_NAME}-iam-hardened"; do
    if aws cloudformation describe-stacks --stack-name ${IAM_STACK} --region ${AWS_REGION} &> /dev/null; then
        aws cloudformation delete-stack \
            --stack-name ${IAM_STACK} \
            --region ${AWS_REGION}
        
        echo -e "${YELLOW}Waiting for ${IAM_STACK} deletion...${NC}"
        aws cloudformation wait stack-delete-complete \
            --stack-name ${IAM_STACK} \
            --region ${AWS_REGION} 2>/dev/null || true
        
        echo -e "${GREEN}✓ ${IAM_STACK} deleted${NC}"
    else
        echo -e "${YELLOW}${IAM_STACK} not found${NC}"
    fi
done
echo ""

# Step 4: Delete Monitoring Stack
echo -e "${YELLOW}Step 4/6: Deleting monitoring stack...${NC}"
MONITORING_STACK="${PROJECT_NAME}-monitoring-stack"

if aws cloudformation describe-stacks --stack-name ${MONITORING_STACK} --region ${AWS_REGION} &> /dev/null; then
    # Get CloudTrail bucket before deleting
    CLOUDTRAIL_BUCKET=$(aws cloudformation describe-stacks \
        --stack-name ${MONITORING_STACK} \
        --query 'Stacks[0].Outputs[?OutputKey==`CloudTrailLogBucketName`].OutputValue' \
        --output text \
        --region ${AWS_REGION} 2>/dev/null || echo "")
    
    # Stop CloudTrail logging first
    TRAIL_NAME="${PROJECT_NAME}-security-trail"
    aws cloudtrail stop-logging --name ${TRAIL_NAME} --region ${AWS_REGION} 2>/dev/null || true
    
    aws cloudformation delete-stack \
        --stack-name ${MONITORING_STACK} \
        --region ${AWS_REGION}
    
    echo -e "${YELLOW}Waiting for monitoring stack deletion...${NC}"
    aws cloudformation wait stack-delete-complete \
        --stack-name ${MONITORING_STACK} \
        --region ${AWS_REGION} 2>/dev/null || true
    
    echo -e "${GREEN}✓ Monitoring stack deleted${NC}"
    
    # Empty and delete CloudTrail bucket
    if [ -n "$CLOUDTRAIL_BUCKET" ]; then
        echo -e "  Emptying CloudTrail bucket: ${CLOUDTRAIL_BUCKET}"
        aws s3 rm s3://${CLOUDTRAIL_BUCKET} --recursive --region ${AWS_REGION} 2>/dev/null || true
        aws s3 rb s3://${CLOUDTRAIL_BUCKET} --force --region ${AWS_REGION} 2>/dev/null || true
        echo -e "${GREEN}  ✓ CloudTrail bucket deleted${NC}"
    fi
else
    echo -e "${YELLOW}Monitoring stack not found${NC}"
fi
echo ""

# Step 5: Delete CloudWatch Log Groups
echo -e "${YELLOW}Step 5/6: Deleting CloudWatch log groups...${NC}"

for LOG_GROUP in "/aws/codebuild/${PROJECT_NAME}" "/aws/cloudtrail/${PROJECT_NAME}"; do
    if aws logs describe-log-groups --log-group-name-prefix ${LOG_GROUP} --region ${AWS_REGION} --query 'logGroups[0]' --output text &> /dev/null; then
        aws logs delete-log-group --log-group-name ${LOG_GROUP} --region ${AWS_REGION} 2>/dev/null || true
        echo -e "${GREEN}✓ Deleted log group: ${LOG_GROUP}${NC}"
    fi
done
echo ""

# Step 6: Clean up local test reports
echo -e "${YELLOW}Step 6/6: Cleaning up local test reports...${NC}"

if ls test-results-*.txt 1> /dev/null 2>&1; then
    read -p "Delete local test result files? (yes/no): " DELETE_REPORTS
    if [ "$DELETE_REPORTS" == "yes" ]; then
        rm -f test-results-*.txt
        echo -e "${GREEN}✓ Local test reports deleted${NC}"
    else
        echo -e "${YELLOW}Keeping local test reports${NC}"
    fi
else
    echo -e "${YELLOW}No local test reports found${NC}"
fi
echo ""

# Final verification
echo -e "${BLUE}================================================${NC}"
echo -e "${GREEN}Cleanup Complete!${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""
echo -e "${YELLOW}Verifying resource deletion...${NC}"

# Check for remaining stacks
REMAINING_STACKS=$(aws cloudformation list-stacks \
    --stack-status-filter CREATE_COMPLETE UPDATE_COMPLETE \
    --query "StackSummaries[?contains(StackName, '${PROJECT_NAME}')].StackName" \
    --output text \
    --region ${AWS_REGION})

if [ -n "$REMAINING_STACKS" ]; then
    echo -e "${YELLOW}⚠️  Remaining stacks:${NC}"
    echo "$REMAINING_STACKS"
else
    echo -e "${GREEN}✓ All CloudFormation stacks deleted${NC}"
fi

# Check for remaining S3 buckets
REMAINING_BUCKETS=$(aws s3 ls | grep ${PROJECT_NAME} | awk '{print $3}' || true)

if [ -n "$REMAINING_BUCKETS" ]; then
    echo -e "${YELLOW}⚠️  Remaining S3 buckets:${NC}"
    echo "$REMAINING_BUCKETS"
    echo -e "${YELLOW}You may need to manually empty and delete these buckets.${NC}"
else
    echo -e "${GREEN}✓ All S3 buckets deleted${NC}"
fi

echo ""
echo -e "${GREEN}All test resources have been cleaned up successfully!${NC}"
echo -e "${YELLOW}Note: CloudTrail events and logs may persist in AWS for auditing purposes.${NC}"
echo ""
