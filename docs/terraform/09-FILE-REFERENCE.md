# Terraform and Kubernetes code — file-by-file explanation

[Documentation hub](README.md) · [Stage 01 tutorial](02-INFRASTRUCTURE.md) · [Stage 02 tutorial](03-PLATFORM.md)

This is a map of **the source files actually used**. Click each path to open the file in GitHub after you commit it. The separate documentation ZIP **does not overwrite** Terraform `.tf` files that have already been applied successfully. It links to your own committed versions.

## Terraform root `01-infrastructure`

| File (click to open) | Core HCL concept | Responsibilities |
| --- | --- | --- |
| [`backend.tf`](../../terraform/01-infrastructure/backend.tf) | `terraform { backend "s3" {} }` | Remote state setup; backend settings supplied on `init` |
| [`providers.tf`](../../terraform/01-infrastructure/providers.tf) | `required_providers`, `provider "aws"` | AWS & HTTP provider selection, region, default tags |
| [`variables.tf`](../../terraform/01-infrastructure/variables.tf) | `variable`, `locals` | Env names, VPC CIDR, node sizes, Kubernetes version |
| [`access-variables.tf`](../../terraform/01-infrastructure/access-variables.tf) | validation | Restricted EKS public endpoint admin CIDR |
| [`vpc.tf`](../../terraform/01-infrastructure/vpc.tf) | `module`, `cidrsubnet`, tags | VPC, subnets, route, Internet Gateway, workspace guard |
| [`eks.tf`](../../terraform/01-infrastructure/eks.tf) | EKS module, nodegroup | Cluster 1.36, add-ons, public worker, encrypted gp3 node disk |
| [`iam.tf`](../../terraform/01-infrastructure/iam.tf) | role, trust policy, attachment | Pod Identity roles for LBC and EBS CSI; LBC IAM permissions |
| [`addons.tf`](../../terraform/01-infrastructure/addons.tf) | `aws_eks_addon` | EBS CSI Driver with Pod Identity |
| [`outputs.tf`](../../terraform/01-infrastructure/outputs.tf) | `output` | Exports EKS name/endpoint, VPC/subnet IDs, IAM role ARNs |
| [`environments/prod.tfvars`](../../terraform/01-infrastructure/environments/prod.tfvars) | variable assignment | Non-secret values for workspace `prod` |
| [`environments/dev.tfvars`](../../terraform/01-infrastructure/environments/dev.tfvars) | variable assignment | Dev configuration, not provisioned during this demo |
| [`environments/uat.tfvars`](../../terraform/01-infrastructure/environments/uat.tfvars) | variable assignment | UAT configuration, not provisioned during this demo |
| [`.terraform.lock.hcl`](../../terraform/01-infrastructure/.terraform.lock.hcl) | lockfile | Pins provider versions/checksums; **commit this** |

**Module versus resource:** the VPC and EKS modules internally create many AWS resources, which is why 50 AWS resources can appear even though the root has relatively few HCL files. `terraform init` downloads modules and providers into `.terraform/` (local cache, **ignore**). Terraform **state** is the record of managed resources and belongs in private S3, not Git.

## Terraform root `02-platform`

| File (click to open) | Main feature | Responsibilities |
| --- | --- | --- |
| [`backend.tf`](../../terraform/02-platform/backend.tf) | independent S3 state | Helm lifecycle isolated from Stage 01 |
| [`providers.tf`](../../terraform/02-platform/providers.tf) | `terraform_remote_state`, Helm exec auth | Reads matching Stage 01 workspace, connects to EKS |
| [`variables.tf`](../../terraform/02-platform/variables.tf) | account/workspace guard | Validates `prod` and AWS account identity |
| [`load-balancer-controller.tf`](../../terraform/02-platform/load-balancer-controller.tf) | `helm_release` | Controller install in `kube-system`; IAM from Stage 01 |
| [`nginx.tf`](../../terraform/02-platform/nginx.tf) | `helm_release`, `depends_on`, `file()` | F5 NGINX and dynamic NLB Service; reads `eks/nginx-values.yaml` |
| [`argocd.tf`](../../terraform/02-platform/argocd.tf) | `helm_release` | Argo CD GitOps controllers and private dashboard |
| [`cert-manager.tf`](../../terraform/02-platform/cert-manager.tf) | `helm_release` | ACME certificate controller, CRDs enabled |
| [`outputs.tf`](../../terraform/02-platform/outputs.tf) | output | Cluster, Helm release names, access guidance |
| [`environments/prod.tfvars`](../../terraform/02-platform/environments/prod.tfvars) | variable assignment | S3 bucket, region, expected AWS account, environment |
| [`environments/dev.tfvars`](../../terraform/02-platform/environments/dev.tfvars) | variable assignment | Dev platform inputs |
| [`environments/uat.tfvars`](../../terraform/02-platform/environments/uat.tfvars) | variable assignment | UAT platform inputs |
| [`.terraform.lock.hcl`](../../terraform/02-platform/.terraform.lock.hcl) | lockfile | Provider exact resolutions; **commit this** |

**State distinction:** running `terraform state list` from the repository root gave `No state file was found!`. Running it from `terraform/02-platform` listed `helm_release.argocd`, `helm_release.nginx_ingress`, `helm_release.aws_load_balancer_controller`, plus state/guard data. After cert-manager apply, it also owns `helm_release.cert_manager`.

## Bootstrap / application source

| Path | Owner | Meaning |
| --- | --- | --- |
| [`bootstrap/storageclass.yaml`](../../bootstrap/storageclass.yaml) | `kubectl`, then EBS CSI | Defines `gp3`, encryption, WaitForFirstConsumer |
| [`bootstrap/db-pvc.yaml`](../../bootstrap/db-pvc.yaml) | `kubectl`, then CSI | 5 GiB MySQL claim |
| [`bootstrap/letsencrypt-clusterissuer.yaml`](../../bootstrap/letsencrypt-clusterissuer.yaml) | `kubectl`, cert-manager | ACME account, HTTP-01 solver referencing `vpro-ingress` |
| [`bootstrap/vprofile-certificate.yaml`](../../bootstrap/vprofile-certificate.yaml) | `kubectl`, cert-manager | Generates TLS Secret `vprofile-tls` |
| [`argocd/application.yaml`](../../argocd/application.yaml) | `kubectl` bootstrap, then Argo CD | Connects Git revision to VProfile chart |
| [`helm/vprofile-chart/templates/appingress.yaml`](../../helm/vprofile-chart/templates/appingress.yaml) | Argo CD | Host `/` routing, TLS reference, ACME path exemption |
| [`helm/vprofile-chart/templates/appdeploy.yaml`](../../helm/vprofile-chart/templates/appdeploy.yaml) | Argo CD | VProfile pod, dependent services, Secret env var |
| [`helm/vprofile-chart/values.yaml`](../../helm/vprofile-chart/values.yaml) | GitHub Actions + Argo CD | Docker tag, host, resources and other Helm values |
| [`src/main/resources/application.properties`](../../src/main/resources/application.properties) | Maven build | JDBC and application configuration; demo credential remediation needs verification |
| [`.github/workflows/ci.yaml`](../../.github/workflows/ci.yaml) | GitHub Actions | Build/test/image publishing/Helm-tag commit |
| [`scripts/select-workspace.sh`](../../scripts/select-workspace.sh) | Admin CLI | Initialize both backends, select workspace and check AWS account |

## Lifecycle of a single resource

For MySQL EBS: Terraform installs EBS CSI add-on and Pod Identity; `bootstrap/db-pvc.yaml` creates claim; EBS CSI dynamically creates volume after MySQL is scheduled; PV becomes `Bound`; **the actual volume is NOT a Terraform `aws_ebs_volume` resource**. Removing the PVC while CSI is healthy triggers deletion under reclaim policy `Delete`. The same ownership separation applies to AWS NLB (Kubernetes Service + AWS LBC, not Terraform `aws_lb`).

See [safe teardown](08-TEARDOWN.md) to avoid orphaned AWS costs.
