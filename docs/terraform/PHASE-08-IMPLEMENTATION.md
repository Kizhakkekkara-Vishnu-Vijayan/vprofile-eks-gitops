# Phase 8: Full Terraform + EKS + Helm + Argo CD + HTTPS implementation

[Documentation index](README.md) · [Step 1: backend/workspaces](01-SETUP-AND-WORKSPACES.md) · [Main README](../../README.md)

## Goal and final outcome

Rebuild the earlier manually created VProfile EKS lab using **Terraform IaC** and a GitOps application deployment. The outcome was verified on **20 December 2026**: a working VProfile website over HTTPS, successful user login, Argo CD `Synced/Healthy`, 4/4 application pods `Running`, a 5 GiB gp3 MySQL PVC `Bound`, and separate Terraform state files for AWS resources and Helm.

**This is a cost-conscious disposable demo.** `prod` is only a convenient CLI workspace label. One public `c7i-flex.large` worker, public subnets, default/demo accounts and a single database volume must **not** be interpreted as a production HA or security architecture.

## How traffic and automation flow

```text
GitHub source change
  └─> GitHub Actions: Maven build -> test -> Docker Hub SHA tag
        └─> GitHub bot updates helm/vprofile-chart/values.yaml
              └─> Argo CD Application vprofile syncs Helm manifests
                    ├─> Tomcat VProfile pod -> MySQL / Memcached / RabbitMQ
                    └─> NGINX Ingress / -> vproapp-service:8080
                          ^
Public browser HTTPS:443 -> GoDaddy CNAME -> AWS internet-facing NLB (TCP:443)
                          -> F5 NGINX (TLS using secret vprofile-tls)

Terraform 01-infrastructure -> VPC + EKS + IAM + add-ons + worker
Terraform 02-platform       -> AWS LBC + NGINX + Argo CD + cert-manager Helm releases
cert-manager ClusterIssuer + Certificate -> ACME HTTP-01 -> renews Kubernetes TLS Secret
EBS CSI + PVC -> 5 GiB encrypted gp3 EBS volume
```

## Steps for a clean repeatable rebuild

| Order | Implementation | Link | Verification |
| --- | --- | --- | --- |
| 0 | Read earlier manual architecture and clone repository | [Manual stages](../eks-cluster/README.md) | Repository cloned, AWS identity correct |
| 1 | Provision PRIVATE versioned/encrypted S3 state bucket; initialize both workspaces | [Backend/workspaces](01-SETUP-AND-WORKSPACES.md) | `workspace show` returns `prod` for BOTH roots |
| 2 | Define `vpc.tf`, `eks.tf`, `iam.tf`, `addons.tf`, run plan and apply | [Infrastructure](02-INFRASTRUCTURE.md) | `terraform output` returns `vprofile-prod-eks`; 1 node Ready |
| 3 | Define Helm releases, plan and apply stage 02 | [Platform](03-PLATFORM.md) | 3 Helm releases deployed; NLB created |
| 4 | Create gp3 StorageClass, PVC and demo Secret; register GitOps Application | [Bootstrap/GitOps](04-BOOTSTRAP-AND-GITOPS.md) | 4 Deployments available; MySQL PVC Bound; Argo CD Synced/Healthy |
| 5 | Install cert-manager by Terraform, configure ClusterIssuer / Certificate, fix HTTP-01 redirect | [HTTP-01 TLS](05-HTTPS-CERT-MANAGER.md) | TLS Secret Ready, `curl -Iv` verifies Let's Encrypt cert |
| 6 | Resolve new cluster's database credential mismatch, CI build and Argo rollout | [Login/CI](06-LOGIN-AND-CI.md) | Browser loads `/welcome` after login |
| 7 | Record proof and commit all code/documentation, not state | [Evidence](07-VERIFIED-EVIDENCE.md) · [Git checklist](11-GIT-CHECKLIST.md) | No `.tfplan` or `.terraform/` committed |
| 8 | After the lab, remove workload/PVC/NLB, then destroy Terraform stages in reverse order | [Teardown](08-TEARDOWN.md) | No EKS, EBS or NLB charges remaining from lab |

### Your observed stage completion

- `01-infrastructure`: **Plan 50 add, 0 change, 0 destroy**; **Apply complete: 50 added**; EKS v1.36.7 / Ready worker.
- `02-platform`: **Plan 4 add** (three Helm releases and a guard); **Apply complete: 4 added**.
- `02-platform` later modification: **Plan 1 add** (`cert-manager`); **Apply complete: 1 added**.
- Kubernetes: Argo CD `Synced / Healthy`, 4 Deployments ready, MySQL PVC 5 GiB `Bound`.
- ACME: HTTP-01 Order `valid`, Certificate `Ready=True`, signed for `vprofile.vishnuhosting.xyz`, valid through **20 March 2027** at observation.
- Application: after fixing JDBC password mismatch, `kubectl rollout status deployment/vproapp` succeeded and browser showed the post-login welcome page.

## Visual proof for the GitOps flow

Use the following screenshots when explaining the Terraform lab to another engineer or interviewer:

1. [SSH tunnel with the EC2 public IP highlighted](screenshots/phase8-ssh-tunnel-annotated.png)
2. [Argo CD showing `Synced` and commit `cc2ec08`](screenshots/phase8-argocd-sync-annotated.png)
3. [Docker Hub showing the built `sha-0c6f1a151f1179e82c6a68636f05a15ace4a0e0d` tag](screenshots/phase8-dockerhub-tag-annotated.png)
4. [GitHub bot commit `cc2ec08` updating `helm/vprofile-chart/values.yaml`](screenshots/phase8-github-values-history-annotated.png)

### How to explain these four screenshots

- The **source/application change** was committed first.
- GitHub Actions built a Docker image tagged as `sha-0c6f1a151f1179e82c6a68636f05a15ace4a0e0d`.
- GitHub Actions then created **bot commit `cc2ec08`** to update the Helm chart image tag in `helm/vprofile-chart/values.yaml`.
- Argo CD does **not** sync the original source commit directly in this pattern. It syncs the **Git commit that changed the Helm manifest**, which in this run was `cc2ec08`.
- Therefore it is expected that **Argo CD revision = `cc2ec08`**, while **the deployed container tag = `sha-0c6f1a...`**.

This distinction is important and helps explain why the Git commit visible in Argo CD can differ from the source commit that produced the Docker image.

## Key naming and repository conventions

```text
terraform/01-infrastructure    AWS infrastructure state  (workspace prod)
terraform/02-platform          Helm platform state       (workspace prod)
terraform/01-infrastructure/environments/prod.tfvars
terraform/02-platform/environments/prod.tfvars
bootstrap/storageclass.yaml, db-pvc.yaml, letsencrypt-clusterissuer.yaml,
          vprofile-certificate.yaml
helm/vprofile-chart/          VProfile Application chart (NOT a Helm release)
argocd/application.yaml       Argo CD Application (applied by kubectl)
docs/terraform/               This Phase 8 documentation
```

**Do not apply two different Terraform roots at the same time**. Stage 02 reads Stage 01 outputs; Stage 01 must exist first and must be destroyed last. Do not run `eksctl delete cluster` on this Terraform-managed rebuild.

**Important**: Don't call Terraform state or plan files "deployed infrastructure". `terraform plan` reads state and calculates proposed changes; only an approved `terraform apply` provisions billable resources. Using the S3 backend, `prod` is a separate remote state from `dev` and `uat`.
