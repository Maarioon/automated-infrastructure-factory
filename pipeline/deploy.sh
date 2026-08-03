#!/bin/bash
set -e

REGION="us-east-1"
TF_STATE_BUCKET="REPLACE-your-terraform-state-bucket"

echo "Step 1: Create the S3 bucket for Terraform remote state (with versioning, for state history/recovery)"
aws s3api create-bucket --bucket "$TF_STATE_BUCKET" --region "$REGION"
aws s3api put-bucket-versioning --bucket "$TF_STATE_BUCKET" --versioning-configuration Status=Enabled

echo "Step 2: Create the CodeBuild service role for running Terraform"
aws iam create-role --role-name InfraFactoryTerraformRole \
  --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"codebuild.amazonaws.com"},"Action":"sts:AssumeRole"}]}' \
  --permissions-boundary "arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):policy/InfraFactoryBoundary"

echo "(First create the boundary policy itself, then re-run role creation with the --permissions-boundary flag)"
aws iam create-policy --policy-name InfraFactoryBoundary --policy-document file://pipeline/permissions-boundary-example.json || true

aws iam put-role-policy --role-name InfraFactoryTerraformRole --policy-name TerraformExecutionPolicy \
  --policy-document file://pipeline/codebuild-terraform-role-policy.json

echo "Step 3: Create the CodeBuild projects (one for plan-on-PR, one for apply-on-merge)"
ROLE_ARN=$(aws iam get-role --role-name InfraFactoryTerraformRole --query 'Role.Arn' --output text)

aws codebuild create-project --name "infra-factory-plan" \
  --source "type=GITHUB,location=REPLACE_WITH_YOUR_REPO_URL,buildspec=pipeline/buildspec-plan.yml" \
  --artifacts "type=NO_ARTIFACTS" \
  --environment "type=LINUX_CONTAINER,image=aws/codebuild/amazonlinux2-x86_64-standard:5.0,computeType=BUILD_GENERAL1_SMALL,environmentVariables=[{name=TF_ENVIRONMENT,value=dev}]" \
  --service-role "$ROLE_ARN" --region "$REGION"

aws codebuild create-project --name "infra-factory-apply" \
  --source "type=GITHUB,location=REPLACE_WITH_YOUR_REPO_URL,buildspec=pipeline/buildspec-apply.yml" \
  --artifacts "type=NO_ARTIFACTS" \
  --environment "type=LINUX_CONTAINER,image=aws/codebuild/amazonlinux2-x86_64-standard:5.0,computeType=BUILD_GENERAL1_SMALL" \
  --service-role "$ROLE_ARN" --region "$REGION"

echo ""
echo "=== Pipeline infrastructure ready ==="
echo "Next (manual, in the CodeBuild Console): add a webhook to 'infra-factory-plan' filtered to"
echo "PULL_REQUEST_CREATED/UPDATED events, and a webhook to 'infra-factory-apply' filtered to"
echo "PUSH events on the main branch. This wires GitHub PR/merge activity to the right build."
echo ""
echo "Also update the backend 'bucket' value in every environments/*/main.tf to: $TF_STATE_BUCKET"
