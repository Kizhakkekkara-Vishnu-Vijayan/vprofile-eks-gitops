#!/usr/bin/env bash
set -euo pipefail

ENVIRONMENT="${1:-}"
case "$ENVIRONMENT" in
  dev|uat|prod) ;;
  *) echo 'Usage: TF_STATE_BUCKET=private-bucket ./scripts/select-workspace.sh dev|uat|prod' >&2; exit 2 ;;
esac

: "${TF_STATE_BUCKET:?Set TF_STATE_BUCKET to an existing private S3 backend bucket}"
: "${EXPECTED_AWS_ACCOUNT_ID:?Set EXPECTED_AWS_ACCOUNT_ID to the intended AWS account ID}"
command -v terraform >/dev/null || { echo 'Terraform CLI not installed' >&2; exit 2; }
command -v aws >/dev/null || { echo 'AWS CLI not installed' >&2; exit 2; }

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AWS_REGION="${AWS_REGION:-ap-southeast-2}"

# No resources are created by this script. terraform init may create state lock
# objects in the user-owned backend bucket, but it does not provision EKS.
CURRENT_AWS_ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
if [[ "$CURRENT_AWS_ACCOUNT_ID" != "$EXPECTED_AWS_ACCOUNT_ID" ]]; then
  echo "STOP: AWS account mismatch: actual=$CURRENT_AWS_ACCOUNT_ID expected=$EXPECTED_AWS_ACCOUNT_ID" >&2
  exit 1
fi
aws sts get-caller-identity --query '{Account:Account,Arn:Arn}' --output table

echo "Backend bucket: $TF_STATE_BUCKET; AWS region: $AWS_REGION; workspace: $ENVIRONMENT"
for stage in 01-infrastructure 02-platform; do
  dir="$ROOT/terraform/$stage"
  echo "--- Initializing $stage ---"
  terraform -chdir="$dir" init -input=false \
    -backend-config="bucket=$TF_STATE_BUCKET" \
    -backend-config="key=vprofile-eks/$stage.tfstate" \
    -backend-config="workspace_key_prefix=vprofile-workspaces" \
    -backend-config="region=$AWS_REGION" \
    -backend-config="encrypt=true" \
    -backend-config="use_lockfile=true"
  terraform -chdir="$dir" workspace select -or-create "$ENVIRONMENT"
  active="$(terraform -chdir="$dir" workspace show)"
  if [[ "$active" != "$ENVIRONMENT" ]]; then
    echo "STOP: workspace mismatch in $stage: $active" >&2
    exit 1
  fi
  echo "Selected $stage workspace $active"
done

echo 'Workspace initialization complete. No AWS EKS infrastructure was deployed.'
