# Troubleshooting issues actually encountered during Phase 8

[Documentation hub](README.md) · [AWS stage](02-INFRASTRUCTURE.md) · [HTTPS](05-HTTPS-CERT-MANAGER.md)

| Symptom | What happened | Safe response |
| --- | --- | --- |
| `terraform workspace show` = `default` from `terraform/` or `environments/` | Workspaces scoped to initialized Terraform root | Run from `terraform/01-infrastructure` or `/02-platform`, or use `-chdir` |
| `terraform state list` at repo root says no state | Not a Terraform root | Use `terraform -chdir=terraform/02-platform state list` |
| `encryption_config.0.provider.0.key_arn` missing | EKS module asked for custom KMS config without key | Set `encryption_config = null` with `create_kms_key = false` in matching EKS module version; re-init/plan |
| `kubectl` not found on admin EC2 | Tool was not installed for shell user | Install kubectl using official Kubernetes instructions, then update kubeconfig |
| Relative path `bootstrap/db-pvc.yaml` not found | Command executed from `terraform/02-platform` | Run from repo root or use absolute path |
| PVC `Pending` before MySQL scheduled | `WaitForFirstConsumer` | Start MySQL; PVC should become Bound after scheduling |
| `User Not Found`/POST `/login` HTTP 500 | Runtime JDBC password differed from MySQL Secret | Verify MySQL TCP, seeded users, app properties, Secret refs; don't erase PVC |
| `mysql -u root -p` => ERROR 1045 | Typed password different from configured runtime root password | Use container's `MYSQL_ROOT_PASSWORD` internally for verification; keep values secret |
| HTTP-01 Challenge `pending`, `tls: unrecognized name` | Challenge redirected to HTTPS before certificate existed | Set F5 `acme.cert-manager.io/http01-edit-in-place: "true"`; issuer solver `name: vpro-ingress`, sync through Git/Argo CD |
| ClusterIssuer `Ready` but Certificate `False` | Issuer exists; ACME challenge not yet validated | `kubectl describe challenge`, inspect `Presented` and `Reason`, DNS and port 80 |
| `vprofile-tls` Secret not found | Certificate still being requested | Wait/check Certificate, Order, Challenge; do not delete valid resources |
| Helm lint `did not find expected '-' indicator` | YAML indentation under container env was wrong | Fix YAML nesting, run `helm lint` and `helm template` before commit |
| `helm list -A` lacks VProfile | Argo CD renders Helm templates without creating Helm release | Check `kubectl get application vprofile -n argocd` instead |
| Running WAR still has literal `jdbc.password=` | Environment var is present but actual substitution unresolved | Check Maven resource filtering, startup script and live image; don't assume secret not baked in |
| Git status includes `.terraform/`, `*.tfplan` | Local provider/plan artifacts, should not be committed | Update `.gitignore`, add `.terraform.lock.hcl`, stage only safe source files |
| NLB persists during destroy | Kubernetes finalizer/LBC needs to reconcile deletion | Delete NGINX `LoadBalancer` Service while controller/cluster exist; verify in AWS before Terraform destroy |

## Useful commands (no secret values)

```bash
cd /home/ubuntu/vprofile-eks-gitops
terraform -chdir=terraform/01-infrastructure workspace show
terraform -chdir=terraform/02-platform workspace show
terraform -chdir=terraform/02-platform state list
kubectl get pods -A
kubectl get application vprofile -n argocd
kubectl describe ingress vpro-ingress -n default
kubectl get certificate,certificaterequest,orders,challenges -n default
kubectl get pvc -n default
kubectl logs -n kube-system deployment/aws-load-balancer-controller --tail=80
helm lint helm/vprofile-chart
```

If errors appear, read the **exact current log/event** before modifying CloudFormation, Terraform state, CSI volumes or Kubernetes finalizers.
