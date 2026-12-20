# Stage 02 — Helm platform (workspace-scoped)

[Terraform index](../README.md) · [Beginner instructions](../../docs/terraform/03-PLATFORM.md) · [HTTPS automation](../../docs/terraform/05-HTTPS-CERT-MANAGER.md)

Depends on Stage 01 state and a reachable EKS API. Installs Helm releases for AWS Load Balancer Controller, F5 NGINX Ingress, Argo CD and cert-manager. The current app itself is Argo CD-managed, **not** a Helm release in Terraform. Use a matching workspace and `environments/<workspace>.tfvars`.

```bash
terraform workspace show                       # prod
terraform init
terraform fmt
terraform validate
terraform plan -var-file=environments/prod.tfvars -out=prod-platform.tfplan
terraform show -no-color prod-platform.tfplan | less
# After deliberate approval:
terraform apply prod-platform.tfplan
terraform state list
helm list -A
```

When deleting the lab, delete the MySQL PVC and NLB-backed Service **before** destroying this root, then destroy Stage 01 last. See [teardown](../../docs/terraform/08-TEARDOWN.md).
