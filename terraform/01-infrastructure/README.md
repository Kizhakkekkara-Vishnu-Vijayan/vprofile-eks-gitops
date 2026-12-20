# Stage 01 — AWS infrastructure (workspace-scoped)

[Terraform index](../README.md) · [Beginner instructions](../../docs/terraform/02-INFRASTRUCTURE.md) · [File-by-file explanation](../../docs/terraform/09-FILE-REFERENCE.md)

This root creates a workspace-specific VPC, EKS control plane, one managed worker, IAM roles/Pod Identity and EBS CSI add-on. It uses S3 state. The observed `prod` run created 50 resources. Prerequisite: existing S3 state bucket and correct AWS account; don't run from `environments/`.

```bash
terraform workspace show                       # prod
terraform init
terraform fmt
terraform validate
terraform plan -var-file=environments/prod.tfvars -out=prod-infra.tfplan
terraform show -no-color prod-infra.tfplan | less
# After deliberate approval:
terraform apply prod-infra.tfplan
terraform output
```

Do not commit `prod-infra.tfplan`, `.terraform/` or state files. Do commit `.terraform.lock.hcl`, all `.tf` source files and reviewed environment `.tfvars`.
