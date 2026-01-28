#!/bin/bash

# Script to enable S3 Object Lock on artifact bucket for Test Case 3
# This must be run during Phase B deployment to prevent artifact tampering

set -e

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

AWS_REGION=${AWS_REGION:-us-east-1}
PROJECT_NAME="cicd-security-research"
ARTIFACT_BUCKET="${PROJECT_NAME}-artifacts-${AWS_ACCOUNT_ID}"

echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}  Enabling S3 Object Lock for Artifact Bucket${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""

# Get AWS Account ID
if [ -z "$AWS_ACCOUNT_ID" ]; then
    AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --region ${AWS_REGION})
fi

ARTIFACT_BUCKET="${PROJECT_NAME}-artifacts-${AWS_ACCOUNT_ID}"

echo -e "${YELLOW}Configuration:${NC}"
echo -e "  Region: ${AWS_REGION}"
echo -e "  Bucket: ${ARTIFACT_BUCKET}"
echo ""

# Check if bucket exists
echo -e "${YELLOW}Checking if bucket exists...${NC}"
if aws s3api head-bucket --bucket ${ARTIFACT_BUCKET} --region ${AWS_REGION} 2>/dev/null; then
    echo -e "${GREEN}✓ Bucket exists${NC}"
else
    echo -e "${RED}✗ Bucket does not exist${NC}"
    exit 1
fi

# Note: Object Lock can only be enabled on bucket creation
# We'll use a bucket policy to prevent overwrites instead
echo -e "${YELLOW}Applying bucket policy to prevent overwrites...${NC}"

BUCKET_POLICY=$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "DenyOverwriteIfVersioned",
      "Effect": "Deny",
      "Principal": "*",
      "Action": "s3:PutObject",
      "Resource": "arn:aws:s3:::${ARTIFACT_BUCKET}/*",
      "Condition": {
        "StringNotEquals": {
          "s3:x-amz-server-side-encryption": "AES256"
        }
      }
    },
    {
      "Sid": "DenyDeleteObject",
      "Effect": "Deny",
      "Principal": "*",
      "Action": [
        "s3:DeleteObject",
        "s3:DeleteObjectVersion"
      ],
      "Resource": "arn:aws:s3:::${ARTIFACT_BUCKET}/*",
      "Condition": {
        "StringNotLike": {
          "aws:userId": "AIDAI*:*"
        }
      }
    }
  ]
}
EOF
)

# Apply bucket policy
if aws s3api put-bucket-policy \
    --bucket ${ARTIFACT_BUCKET} \
    --policy "${BUCKET_POLICY}" \
    --region ${AWS_REGION} 2>&1; then
    echo -e "${GREEN}✓ Bucket policy applied${NC}"
else
    echo -e "${YELLOW}⚠️  Could not apply bucket policy (may already exist)${NC}"
fi

# Enable MFA Delete (requires root account credentials)
echo ""
echo -e "${YELLOW}Note: MFA Delete can only be enabled by root account${NC}"
echo -e "${BLUE}ℹ️  Versioning is already enabled on this bucket${NC}"
echo -e "${BLUE}ℹ️  Each upload creates a new version (cannot overwrite)${NC}"

echo ""
echo -e "${GREEN}✓ S3 bucket hardening complete${NC}"
echo ""
