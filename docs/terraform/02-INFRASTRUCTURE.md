# Step 2 — Terraform Stage 01: VPC, EKS, IAM, Pod Identity, EBS CSI

[Overview](PHASE-08-IMPLEMENTATION.md) · [Previous: workspaces](01-SETUP-AND-WORKSPACES.md) · [Next: platform](03-PLATFORM.md)

This stage provisions **AWS infrastructure**, not VProfile Deployments. The observed successful run created **50 resources** in workspace `prod`.

## Configuration and network layout

| Item | Demo value | Source |
| --- | --- | --- |
| EKS | `vprofile-prod-eks`, Kubernetes 1.36 | [`eks.tf`](../../terraform/01-infrastructure/eks.tf) |
| VPC | `vprofile-prod-vpc`, `10.43.0.0/16` | [`vpc.tf`](../../terraform/01-infrastructure/vpc.tf) |
| Public subnets | `10.43.0.0/20` and `10.43.16.0/20`, Sydney AZ a/b | `cidrsubnet()` in `vpc.tf` |
| NAT Gateway | Disabled (cost-saving demo) | `vpc.tf` |
| Worker | one On-Demand `c7i-flex.large`, AL2023, encrypted 30 GiB gp3 root disk | `eks.tf` |
| Access | public+private EKS API endpoints; public restricted to `admin_cidr` | [`access-variables.tf`](../../terraform/01-infrastructure/access-variables.tf) |
| IAM | EBS CSI role and LBC role/policy, EKS Pod Identity | [`iam.tf`](../../terraform/01-infrastructure/iam.tf) |
| Storage | EKS `aws-ebs-csi-driver` managed add-on | [`addons.tf`](../../terraform/01-infrastructure/addons.tf) |
| Metadata | `cluster_endpoint`, `cluster_name`, `vpc_id`, subnets, role ARNs | [`outputs.tf`](../../terraform/01-infrastructure/outputs.tf) |

## Explanation of code in execution order

1. `providers.tf`: AWS provider uses `var.aws_region` and default tags (`Project`, `Environment`, `ManagedBy`). HTTP provider fetches the **version-pinned** AWS Load Balancer Controller IAM policy from its upstream project at plan time.
2. `variables.tf`: declares `environment`, `aws_region`, `vpc_cidr`, Kubernetes version, instance type and node min/desired/max. `locals` derive names from `terraform.workspace`.
3. `access-variables.tf`: validates that `admin_cidr` is a valid limited CIDR, not `0.0.0.0/0`. The observed EC2 obtained its outbound public IP from `checkip.amazonaws.com`.
4. `vpc.tf`: uses AWS VPC module version `6.9.0`, sets two public subnets, an Internet Gateway, public IP mapping, and Kubernetes ELB subnet discovery tags. The `terraform_data.workspace_guard` blocks using `default` or mismatched workspace/vars.
5. `eks.tf`: uses EKS module `21.30.2`, EKS standard mode, managed node group, AWS EKS add-ons `vpc-cni`, `coredns`, `kube-proxy` and `eks-pod-identity-agent`. Note that a single worker was deliberately placed in the first public subnet; **not HA**.
6. `iam.tf`: trusts `pods.eks.amazonaws.com` and creates IAM roles for EBS CSI and LBC. LBC Pod Identity association binds `kube-system/aws-load-balancer-controller` to its role.
7. `addons.tf`: installs EBS CSI as an EKS add-on, with its service account bound to the EBS CSI role.
8. `outputs.tf`: exposes the cluster identifier, endpoint, VPC, public subnets and role ARNs for verification and Stage 02 consumption.

**EKS encryption correction made during the recorded build:** the first plan failed with `encryption_config.0.provider.0.key_arn` missing. The fix in the live `eks.tf` disabled a custom KMS encryption configuration by setting `encryption_config = null` alongside `create_kms_key = false` (and `attach_encryption_policy = false` when supported). Modern EKS provides AWS-managed encryption at rest. Check the **actual current** EKS module schema rather than copying an old failed plan. This overlay does not overwrite your working `eks.tf`.

## Run from Git repository root

```bash
cd /home/ubuntu/vprofile-eks-gitops
aws sts get-caller-identity
terraform -chdir=terraform/01-infrastructure workspace show

# Example: restrict public EKS Kubernetes API to the admin host's egress IPv4
export TF_VAR_admin_cidr="$(curl -fsS https://checkip.amazonaws.com | tr -d '\n')/32"

a='terraform/01-infrastructure'
terraform -chdir="$a" init
terraform -chdir="$a" fmt
terraform -chdir="$a" validate
terraform -chdir="$a" plan -var-file=environments/prod.tfvars -out=prod-infra.tfplan
terraform -chdir="$a" show -no-color prod-infra.tfplan | less
```

Expect a plan with only intended additions for an empty `prod` workspace. Check name (`vprofile-prod-eks`), subnets, IAM trust, API CIDR and EC2 instance/disk **before** apply. Terraform plan itself does not provision EKS. When ready:

```bash
terraform -chdir=terraform/01-infrastructure apply prod-infra.tfplan
```

Observed result (20 Dec 2026): `Apply complete! Resources: 50 added, 0 changed, 0 destroyed.` Never reuse a saved plan after changing configuration or state; regenerate it. Saved plan files should stay local and be deleted when no longer needed.

## Verify

```bash
terraform -chdir=terraform/01-infrastructure output
aws eks update-kubeconfig --name vprofile-prod-eks --region ap-southeast-2
kubectl get nodes -o wide
kubectl get pods -n kube-system
aws eks describe-addon --cluster-name vprofile-prod-eks   --addon-name aws-ebs-csi-driver --region ap-southeast-2 --query addon.status
terraform -chdir=terraform/01-infrastructure state list
```

Observed: one worker `Ready`, Kubernetes `v1.36.7`, CSI controller and node pods `Running`, `aws-ebs-csi-driver` `ACTIVE`. The initially missing kubectl CLI was installed before verification. The root/admin host is separate EC2 and **is not managed by Stage 01**.

## Security and billing notes

The worker's public IP and missing NAT Gateway are deliberate lab compromises. This topology incurs hourly EKS control plane, EC2, EBS and public IPv4 charges as soon as resources are provisioned. It is not a recommended commercial production pattern. Stage 01's state may include sensitive configuration and must remain in encrypted access-controlled S3.
