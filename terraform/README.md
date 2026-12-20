# Terraform for VProfile EKS — two independent states, three CLI workspaces

[Project root](../README.md) · [Full Phase 8 tutorial](../docs/terraform/README.md) · [Terraform file reference](../docs/terraform/09-FILE-REFERENCE.md)

- [`01-infrastructure/`](01-infrastructure/README.md): Terraform AWS VPC, EKS, IAM, managed node and add-ons.
- [`02-platform/`](02-platform/README.md): Terraform Helm releases for AWS LBC, F5 NGINX, Argo CD and cert-manager.
- [`../scripts/select-workspace.sh`](../scripts/select-workspace.sh): initializes S3 backends and selects the same `dev`, `uat` or `prod` CLI workspace in **both roots**.

The old manually created cluster was made using `eksctl`; **this replacement cluster was created using Terraform**, so its AWS resources should be destroyed with Terraform rather than eksctl. The `prod` workspace is a **single-node disposable demo**, not commercial production.

[Read setup guide](../docs/terraform/01-SETUP-AND-WORKSPACES.md), [infrastructure guide](../docs/terraform/02-INFRASTRUCTURE.md), [platform guide](../docs/terraform/03-PLATFORM.md), and [teardown guide](../docs/terraform/08-TEARDOWN.md).
