# Terraform CLI workspaces — VProfile dev / uat / prod

## What a workspace does

A CLI workspace selects a **distinct Terraform state** while running the **same Terraform source files**. `terraform workspace show` must match the intended environment. A workspace does not create a separate AWS account, protect prod credentials, or automatically configure different AWS regions.

A distinct root configuration already exists for each management layer:

- `terraform/01-infrastructure/`: AWS VPC, EKS and supporting AWS resources (**implementation pending**).
- `terraform/02-platform/`: Helm releases inside the created EKS cluster (**implementation pending**).

Workspaces must be selected in **both** directories: choosing `prod` in 01 does not also select `prod` in 02.

## S3 remote state (create the backend bucket first)

Create a dedicated S3 bucket *outside* the disposable cluster, with versioning, encryption, blocked public access and least-privilege IAM. Never store AWS access keys in backend configuration or commit `.tfstate` files. The templates in both directories declare `backend "s3" {}` and `scripts/select-workspace.sh` supplies backend values through `terraform init`.

Example (not yet runnable until the bucket exists):

```bash
export TF_STATE_BUCKET='your-existing-private-terraform-state-bucket'
export EXPECTED_AWS_ACCOUNT_ID='your-intended-AWS-account-ID'
./scripts/select-workspace.sh prod
```

The script initializes both roots and creates/selects `prod`; it **does not run `terraform apply`**.

For a bucket configured with:

- `workspace_key_prefix=vprofile-workspaces`
- infrastructure `key=vprofile-eks/01-infrastructure.tfstate`
- platform `key=vprofile-eks/02-platform.tfstate`

The non-default workspace object paths are:

```
vprofile-workspaces/prod/vprofile-eks/01-infrastructure.tfstate
vprofile-workspaces/prod/vprofile-eks/02-platform.tfstate
vprofile-workspaces/uat/vprofile-eks/01-infrastructure.tfstate
vprofile-workspaces/uat/vprofile-eks/02-platform.tfstate
vprofile-workspaces/dev/vprofile-eks/01-infrastructure.tfstate
vprofile-workspaces/dev/vprofile-eks/02-platform.tfstate
```

The CLI's `default` workspace uses a different key layout; **we do not deploy from `default`**.

## Beginner's command sequence

```bash
# From the cloned repository root, on a machine with AWS CLI and Terraform
aws sts get-caller-identity
terraform version

export TF_STATE_BUCKET='your-existing-private-terraform-state-bucket'
export EXPECTED_AWS_ACCOUNT_ID='your-intended-AWS-account-ID'
./scripts/select-workspace.sh prod

terraform -chdir=terraform/01-infrastructure workspace show
terraform -chdir=terraform/02-platform workspace show

# Only when the VPC/EKS resource definitions are implemented and reviewed:
terraform -chdir=terraform/01-infrastructure plan \
  -var-file=environments/prod.tfvars
```

The plan example is intentionally **not** `apply`. The matching `environment = "prod"` value in the tfvars must agree with `terraform.workspace` before a real apply; guard this in both roots with lifecycle preconditions and deployment scripts.

To prepare a dev workspace *without creating resources*:

```bash
./scripts/select-workspace.sh dev
terraform -chdir=terraform/01-infrastructure workspace show
```

To return safely to prod:

```bash
./scripts/select-workspace.sh prod
terraform -chdir=terraform/01-infrastructure workspace show
```

**Important:** Some Terraform CLI commands require the workspace to be selected separately in each root module; use the script and never assume the last workspace in one directory changed the other.

## Production isolation

HashiCorp does **not** recommend using CLI workspaces alone where stages require different AWS credentials and access boundaries. For a commercial deployment use the same Terraform modules with separate AWS accounts, backend buckets/keys and AWS roles for production and non-production. CLI workspaces are convenient for this single-account learning project, but are not a security boundary.

References:
- https://developer.hashicorp.com/terraform/cli/workspaces
- https://developer.hashicorp.com/terraform/language/backend/s3
