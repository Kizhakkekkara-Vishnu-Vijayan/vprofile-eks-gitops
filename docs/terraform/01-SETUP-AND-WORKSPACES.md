# Step 1 — Tools, remote state and Terraform CLI workspaces

[Phase 8 overview](PHASE-08-IMPLEMENTATION.md) · [Next: AWS infrastructure](02-INFRASTRUCTURE.md) · [Index](README.md)

## What is a workspace, and why do directories show `default`?

A **Terraform CLI workspace** selects a *state instance* for one **initialized Terraform root directory**. `01-infrastructure` and `02-platform` are **separate** Terraform roots, each with its own backend and selected workspace. The root of the Git repository, `terraform/` and `terraform/01-infrastructure/environments/` are **not initialized Terraform roots** and showing `default` there is normal. Only run Terraform from the correct root or use `-chdir`.

```bash
cd /home/ubuntu/vprofile-eks-gitops
terraform -chdir=terraform/01-infrastructure workspace show  # prod
terraform -chdir=terraform/02-platform workspace show        # prod
```

CLI workspaces **do not automatically load** environment `.tfvars`, do not create separate AWS accounts, and do not provide production-grade security boundaries. Here `prod` means **demo workspace only**; `dev` and `uat` can be selected without launching their clusters.

## Requirements

Linux/Ubuntu administrative host or WSL with: AWS CLI v2, Terraform (>=1.6), Git, `kubectl`, Helm, `curl`, `dig` (dnsutils), `unzip`. Check `aws sts get-caller-identity`, AWS region and IAM permissions before any apply. The demonstrated lab used `ap-southeast-2` in one AWS account. Avoid root AWS credentials and prefer temporary federated credentials in a real deployment.

```bash
terraform version
aws --version
kubectl version --client
helm version
git --version
aws sts get-caller-identity
```

## Create a dedicated S3 remote-state bucket (one-time prerequisite)

The demonstrated bucket was `s3-eks-prod-gitops-bucket`. Use your **own globally unique bucket** name when reproducing. Backend bucket is deliberately **not managed by the disposable EKS Terraform root**. Never delete your backend bucket while it contains live state.

Run only if you do **not** already have a suitable private bucket:

```bash
export AWS_REGION=ap-southeast-2
export TF_STATE_BUCKET=YOUR_UNIQUE_PRIVATE_TFSTATE_BUCKET

aws s3api create-bucket --bucket "$TF_STATE_BUCKET" --region "$AWS_REGION"   --create-bucket-configuration LocationConstraint="$AWS_REGION"
aws s3api put-public-access-block --bucket "$TF_STATE_BUCKET"   --public-access-block-configuration   BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-versioning --bucket "$TF_STATE_BUCKET"   --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "$TF_STATE_BUCKET"   --server-side-encryption-configuration   '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
```

Check that the bucket exists and meets your security requirements. Bucket encryption and versioning are a *recommendation* here; the screenshot establishes state object existence, not the full bucket policy.

## How backend initialization works

Both roots contain only this HCL block in `backend.tf`:

```hcl
terraform { backend "s3" {} }
```

Backend bucket, S3 object key and lockfile settings are supplied by [`scripts/select-workspace.sh`](../../scripts/select-workspace.sh) via `terraform init -backend-config=...`. This is why a `backend.tf` without a bucket name is intentional. The script verifies the AWS account, initializes **both** roots, and creates/selects the same workspace in each without running `terraform apply`.

```bash
cd /home/ubuntu/vprofile-eks-gitops
export TF_STATE_BUCKET=YOUR_UNIQUE_PRIVATE_TFSTATE_BUCKET
export EXPECTED_AWS_ACCOUNT_ID=YOUR_AWS_ACCOUNT_ID
export AWS_REGION=ap-southeast-2
chmod +x scripts/select-workspace.sh
./scripts/select-workspace.sh prod
```

Selected `prod` non-default workspace yields these paths in S3:

```text
vprofile-workspaces/prod/vprofile-eks/01-infrastructure.tfstate
vprofile-workspaces/prod/vprofile-eks/02-platform.tfstate
```

Other workspaces have a corresponding `dev/` or `uat/` path. These are **objects**, not folders you have to create manually. The state includes sensitive metadata; keep the bucket private. The selected workspace is specific to each directory.

## Why two states?

Stage 1 creates the EKS API server. Stage 2 needs that API server and retrieves its endpoint and CA via `data.terraform_remote_state.infrastructure` and `data.aws_eks_cluster.this`. Splitting them avoids installing Kubernetes resources before the cluster exists; later, teardown reverses the order.

## Workspace and environment values must match

```bash
terraform -chdir=terraform/01-infrastructure workspace show  # prod
terraform -chdir=terraform/02-platform workspace show        # prod

# Variables are not loaded just because workspace name is 'prod':
terraform -chdir=terraform/01-infrastructure plan   -var-file=environments/prod.tfvars
```

Your Stage 01 `variables.tf` defines `cluster_name = "vprofile-${terraform.workspace}-eks"` and `vpc_name = "vprofile-${terraform.workspace}-vpc"`; the Stage 01 workspace guard fails if `terraform.workspace != var.environment` or the workspace is `default`. Stage 02 checks the same naming convention, plus matching AWS account and remote state.

## Choosing `dev`, `uat`, `prod` without creating them

```bash
./scripts/select-workspace.sh dev
./scripts/select-workspace.sh uat
./scripts/select-workspace.sh prod
```

Those commands select state contexts and may write backend metadata, but they do **not** create EKS clusters. Only run an apply in the environment you intend to pay for. Always specify a matching `environments/<workspace>.tfvars` with plan/apply/destroy.

References: [Terraform CLI workspaces](https://developer.hashicorp.com/terraform/cli/workspaces), [S3 backend including workspace key prefixes](https://developer.hashicorp.com/terraform/language/backend/s3).
