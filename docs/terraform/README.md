# Phase 08 — Terraform migration and multi-environment architecture

> **Status:** Design, documentation and workspace bootstrap prepared from the archived repository as of 20 Dec 2026. **Not yet provisioned or validated by `terraform plan`.** This overlay intentionally does not create AWS resources. Implement VPC/EKS and Helm resources in subsequent phases before `apply`.

## Why this documentation is separate

The existing `docs/ec2-administration/`, `docs/eks-cluster/`, `docs/persistent-storage/`, `docs/load-balancing/`, `docs/ci-cd/`, `docs/argo-cd/`, and `docs/https-tls/` chapters contain verified evidence of the old `eksctl`-based lab. **Do not replace them.** The new `docs/terraform/` directory documents a distinct *Terraform-managed* implementation, not an alteration of the historical record.

## Repository decision

Keep a **single repository** `vprofile-eks-gitops` while one developer owns both the infrastructure and application. This keeps existing Dockerfiles, Maven sources, Helm chart and CI workflow together. A separate infrastructure repository is reasonable in a larger organization when teams, permissions, release schedules or compliance boundaries are different. A single Git repository does **not** imply one Terraform state or unrestricted production permissions.

## Owner boundary

| Layer | Authoritative owner | Notes |
|---|---|---|
| VPC, subnets, IAM, EKS managed node groups, EKS add-ons | Terraform `01-infrastructure` | Replaces `eksctl` for **new** clusters only |
| AWS Load Balancer Controller, F5 NGINX Ingress, Argo CD | Terraform Helm resources in `02-platform` | Do not also `helm install` these independently |
| App Deployments, ClusterIP Services, ingress, RabbitMQ ConfigMap | Argo CD | Helm is the manifest template engine; it won't show as an ordinary Helm release |
| MySQL gp3 PVC, demo Secret, TLS Secret | Controlled bootstrap / secret integration | Kubernetes CSI dynamically provisions EBS; Terraform must not manage that same EBS volume |
| App images | GitHub Actions and Docker Hub | Tag by source commit SHA; use digest for stronger immutability |
| Public DNS | GoDaddy or approved DNS automation | Different record per environment |

## Workspaces and environments

- The intended CLI workspaces are `dev`, `uat`, `prod` for **each** of the two Terraform root modules.
- `terraform.workspace` supplies the environment name, but environment-specific input `.tfvars` files are supplied explicitly.
- Each workspace has independent Terraform state; **workspaces are not security isolation**. For real production, separate AWS accounts, IAM roles, approval gates and ideally state backends are preferred. See [WORKSPACES.md](WORKSPACES.md).
- Build **only** `prod` initially if this is the only environment desired. Merely adding `dev.tfvars` and `uat.tfvars` does not create clusters or incur charges.

## Read next

1. [WORKSPACES.md](WORKSPACES.md): backend design, workspace commands and consistency checks.
2. [ENVIRONMENTS.md](ENVIRONMENTS.md): resource-name matrix, CIDRs, URLs, Helm values and CI promotion flow.
3. [PRODUCTION-READINESS.md](PRODUCTION-READINESS.md): gap analysis against actual source and operational concerns.

## Roadmap before any AWS apply

1. Complete `terraform/01-infrastructure/` VPC, EKS, IAM and add-on resources; plan the `prod` workspace.
2. Complete `terraform/02-platform/` Kubernetes provider, LBC Pod Identity role, Helm releases and Argo CD bootstrap; plan separately.
3. Replace inline demo credentials and unrenewable TLS approach before exposing the production hostname.
4. Adjust GitHub Actions to update `values-dev.yaml` automatically and use review/approval to promote the same image tag to UAT, then production. Do **not** give the CI bot an automatic production rollout path.
5. Validate resource capacity, backup/restore, upgrade, DNS and teardown procedures. The old lab's one worker and single MySQL pod are not highly available.
