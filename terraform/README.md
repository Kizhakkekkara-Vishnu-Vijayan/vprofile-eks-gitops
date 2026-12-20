# Terraform workspace scaffold — not yet deployable

The uploaded `vprofile-eks-gitops-main.zip` does not contain Terraform modules. This overlay establishes the root directories, backend declarations, environment variable definitions and a safe workspace-selector script.

**Do not run `terraform apply` expecting EKS to be created yet.** The VPC, EKS, IAM, EKS add-ons and Helm `helm_release` resource definitions need to be implemented and planned. The starter script does *not* provision anything.

- `01-infrastructure`: future VPC/EKS IAM resources; `environments/*.tfvars` explicitly specify the environment for the selected CLI workspace.
- `02-platform`: future Helm and Argo CD installation, separate Terraform state and identical workspace names.
- `../scripts/select-workspace.sh`: safe workspace selection for both stages after a precreated S3 backend bucket is supplied.

Follow [docs/terraform/README.md](../docs/terraform/README.md) and [docs/terraform/WORKSPACES.md](../docs/terraform/WORKSPACES.md).
