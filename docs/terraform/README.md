# Phase 8 — Terraform IaC, GitOps and automated TLS

> **Verified lab (20 Dec 2026):** Amazon EKS `vprofile-prod-eks` (`ap-southeast-2`), Terraform CLI workspace `prod`, S3 remote state, one managed worker, three platform Helm releases plus cert-manager, Argo CD `Synced/Healthy`, MySQL on gp3 EBS, and a public HTTPS VProfile login. The `prod` name is **lab-only**, not production-grade infrastructure.

[← Main README](../../README.md) · [← Manual Phase 7 (DNS-01)](../https-tls/README.md) · [Start Phase 8](PHASE-08-IMPLEMENTATION.md)

## Reading order — follow these links in sequence

1. [**End-to-end Phase 8: architecture and execution order**](PHASE-08-IMPLEMENTATION.md)
2. [**Prerequisites, S3 backend and workspace selection**](01-SETUP-AND-WORKSPACES.md)
3. [**Terraform Stage 01: VPC/EKS/IAM/EBS CSI**](02-INFRASTRUCTURE.md)
4. [**Terraform Stage 02: Helm controllers/Argo CD/cert-manager**](03-PLATFORM.md)
5. [**Bootstrap: storage, credentials, Argo CD and Helm application**](04-BOOTSTRAP-AND-GITOPS.md)
6. [**HTTPS: cert-manager, Let's Encrypt HTTP-01 and F5 NGINX**](05-HTTPS-CERT-MANAGER.md)
7. [**MySQL/JDBC login fix and CI deployment**](06-LOGIN-AND-CI.md)
8. [**Observed verification output and screenshots**](07-VERIFIED-EVIDENCE.md)
9. [**Screenshot gallery and GitOps image trace**](screenshots/README.md)
10. [**Cleanup: dependency-aware safe teardown**](08-TEARDOWN.md)
11. [**What every Terraform source file means**](09-FILE-REFERENCE.md)
12. [**Troubleshooting table**](10-TROUBLESHOOTING.md)
13. [**Git tracking, .gitignore and exact commit procedure**](11-GIT-CHECKLIST.md)

## Existing code and the manual learning path

- [Terraform parent directory](../../terraform/README.md) · [Stage 01 directory](../../terraform/01-infrastructure/README.md) · [Stage 02 directory](../../terraform/02-platform/README.md)
- [Manual EC2](../ec2-administration/README.md) · [Manual EKS](../eks-cluster/README.md) · [Manual PVC](../persistent-storage/README.md)
- [Manual NLB](../load-balancing/README.md) · [CI/CD](../ci-cd/README.md) · [Argo CD](../argo-cd/README.md) · [Old manual HTTPS](../https-tls/README.md)
- [Bootstrap manifests](../../bootstrap/) · [VProfile Helm chart](../../helm/vprofile-chart/) · [Argo CD manifest](../../argocd/application.yaml) · [GitHub Actions workflow](../../.github/workflows/ci.yaml)

## Quick proof points to show in a demo

- [SSH tunnel / port-forward setup with highlighted EC2 public IP](screenshots/phase8-ssh-tunnel-annotated.png)
- [Argo CD `Synced` application state and synced Git commit `cc2ec08`](screenshots/phase8-argocd-sync-annotated.png)
- [Docker Hub `sha-...` tag and digest evidence](screenshots/phase8-dockerhub-tag-annotated.png)
- [GitHub Actions bot commit `cc2ec08` updating `helm/vprofile-chart/values.yaml`](screenshots/phase8-github-values-history-annotated.png)

These four screenshots make it easy to explain the end-to-end flow from **source commit → Docker image tag → bot update of `values.yaml` → Argo CD sync → running application**.

## Current ownership matrix

| Layer | Owner | What it creates |
| --- | --- | --- |
| 01-infrastructure `prod` state | Terraform AWS provider, modules | VPC, public subnets, EKS, 1 worker, EKS add-ons, Pod Identity IAM |
| 02-platform `prod` state | Terraform Helm provider | AWS LBC, F5 NGINX, Argo CD, cert-manager Helm releases |
| Application | Argo CD | VProfile Helm rendered Deployments, Services, Ingress, ConfigMap |
| Initial bootstrap | `kubectl apply` during this run | gp3 StorageClass, `db-pv-claim`, `app-secret`, ClusterIssuer, Certificate, Argo CD Application |
| Controllers | EBS CSI, AWS LBC, cert-manager | EBS gp3 volume, NLB, trusted TLS Secret respectively |

**Replicability limitation:** Bootstrap resources and the GoDaddy DNS update were not yet Terraform-managed/automated in the recorded execution. The commands below reproduce them, but `terraform apply` alone does not create every resource. The teardown must account for these external dependencies explicitly.

## Official background references

- [Terraform CLI workspaces](https://developer.hashicorp.com/terraform/cli/workspaces)
- [Terraform S3 state backend](https://developer.hashicorp.com/terraform/language/backend/s3)
- [Terraform AWS EKS module](https://registry.terraform.io/modules/terraform-aws-modules/eks/aws/latest)
- [Terraform AWS VPC module](https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws/latest)
- [Terraform Helm provider](https://registry.terraform.io/providers/hashicorp/helm/latest/docs)
- [cert-manager HTTP-01 solvers](https://cert-manager.io/docs/configuration/acme/http01/)
- [F5 NGINX Ingress annotation reference](https://docs.f5.com/nginx-ingress-controller/configuration/ingress-resources/advanced-configuration-with-annotations/)
