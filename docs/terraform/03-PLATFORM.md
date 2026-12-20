# Step 3 — Terraform Stage 02: Helm platform and AWS NLB

[Overview](PHASE-08-IMPLEMENTATION.md) · [Previous: infrastructure](02-INFRASTRUCTURE.md) · [Next: bootstrap](04-BOOTSTRAP-AND-GITOPS.md)

Stage 02 was executed only **after** Stage 01 succeeded and a `Ready` node existed. It reads the Stage 01 outputs from S3 and installs Helm packages. It does **not** run `eksctl` or recreate the VPC/cluster.

## Why `terraform_remote_state`?

[`providers.tf`](../../terraform/02-platform/providers.tf) uses `data.terraform_remote_state.infrastructure` with the same `terraform.workspace`, S3 bucket, `workspace_key_prefix`, and key `vprofile-eks/01-infrastructure.tfstate`. It reads `cluster_name` and then the AWS EKS data source obtains the API endpoint/CA. Helm provider v3 authenticates with a short-lived token from `aws eks get-token`. Requiring the same workspace prevents `prod` Helm releases from being installed into an unrelated cluster.

## Releases and ownership

| Helm Terraform resource | Kubernetes namespace | Chart | Observed version | Why |
| --- | --- | --- | --- | --- |
| `helm_release.aws_load_balancer_controller` | `kube-system` | `eks/aws-load-balancer-controller` | `3.6.3` | Reconciles LoadBalancer Services into AWS NLB and target groups |
| `helm_release.nginx_ingress` | `nginx-ingress` | `oci://ghcr.io/nginx/charts/nginx-ingress` | `2.9.2` (NGINX 5.8.2) | IngressClass `nginx`, public NLB Service, HTTP routing and TLS termination |
| `helm_release.argocd` | `argocd` | `argo/argo-cd` | `10.20.12` (Argo CD v3.6.6 observed) | GitOps reconciliation for VProfile Helm chart |
| `helm_release.cert_manager` | `cert-manager` | `oci://quay.io/jetstack/charts/cert-manager` | `v1.22.0` | Automates Let's Encrypt certificate issuance/renewal |

Stage 02 plan initially showed **4 additions**: guard + first three Helm releases. A later plan showed **1 addition** for cert-manager. All were successfully applied in the recorded run.

## How the files work

- [`load-balancer-controller.tf`](../../terraform/02-platform/load-balancer-controller.tf) sets region, clusterName, vpcId, replica count and ServiceAccount. Stage 01 owns its AWS IAM role, policy and Pod Identity association; Stage 02 only installs the Helm chart.
- [`nginx.tf`](../../terraform/02-platform/nginx.tf) reuses [`eks/nginx-values.yaml`](../../eks/nginx-values.yaml). The controller's `Service` type `LoadBalancer` has annotations for an AWS **internet-facing NLB**, IP-type targets and LBC. Terraform `depends_on` ensures LBC exists before NGINX Service.
- [`argocd.tf`](../../terraform/02-platform/argocd.tf) installs Argo CD with a **ClusterIP** dashboard Service, avoiding another public LB. `kubectl port-forward` is the admin access route.
- [`cert-manager.tf`](../../terraform/02-platform/cert-manager.tf) installs cert-manager and its CRDs; this file was added **after** the initial Stage 02 apply, in a second incremental plan.
- [`variables.tf`](../../terraform/02-platform/variables.tf) includes `environment`, `state_bucket`, `aws_region` and `expected_aws_account_id`; the guard checks workspace, account and cluster output.
- [`outputs.tf`](../../terraform/02-platform/outputs.tf) lists release names and platform lookup hints.

## Exact run sequence

```bash
cd /home/ubuntu/vprofile-eks-gitops
terraform -chdir=terraform/02-platform workspace show  # prod
terraform -chdir=terraform/02-platform init
terraform -chdir=terraform/02-platform fmt
terraform -chdir=terraform/02-platform validate
terraform -chdir=terraform/02-platform plan   -var-file=environments/prod.tfvars -out=prod-platform.tfplan
terraform -chdir=terraform/02-platform show -no-color prod-platform.tfplan | less
terraform -chdir=terraform/02-platform apply prod-platform.tfplan
```

Observed initial platform result: `4 added, 0 changed, 0 destroyed`. Later, after adding `cert-manager.tf`:

```bash
terraform -chdir=terraform/02-platform plan   -var-file=environments/prod.tfvars -out=prod-cert-manager.tfplan
terraform -chdir=terraform/02-platform apply prod-cert-manager.tfplan
```

Observed later result: `1 added, 0 changed, 0 destroyed`. A fresh deployment with `cert-manager.tf` already present will normally plan **all four Helm releases in one go**, rather than reproducing the original 4+1 history.

## Verify Helm, Pods, NLB and state

```bash
terraform -chdir=terraform/02-platform state list
terraform -chdir=terraform/02-platform output
helm list -A
kubectl get pods -n argocd
kubectl get pods -n nginx-ingress
kubectl get pods -n cert-manager
kubectl get pods -n kube-system
kubectl get svc nginx-ingress-controller -n nginx-ingress
aws elbv2 describe-load-balancers --region ap-southeast-2 --output table
```

The screenshot shows AWS NLB `k8s-nginxing-nginxing-6f5674268e` active and internet-facing, with listeners TCP/80 and TCP/443. The NLB is **dynamically provisioned by the AWS controller from the Kubernetes Service**, not a separate `aws_lb` Terraform resource; don't attempt to let both owners manage the same NLB.

![NLB dashboard showing active load balancer](screenshots/phase8-nlb.webp)

## Argo CD access

```bash
kubectl -n argocd port-forward svc/argocd-server 8080:443
# from a browser on the same host: https://localhost:8080
```

When EC2 is remote, forward SSH port locally; don't expose Argo CD directly to the internet. Obtain initial admin password only when needed using the Argo CD initial admin Secret, and don't paste it into a Git commit or screenshots.

## Important difference: `helm list -A` versus VProfile chart

`helm list -A` includes Stage 02 Helm releases because Terraform uses the Helm provider. VProfile itself is deployed by **Argo CD's Helm renderer** from Git, so VProfile does **not** appear as a conventional Helm release. Keep Terraform ownership and Argo CD ownership separate.
