# Production readiness — gaps identified in the uploaded repository

**Important:** A Terraform workspace called `prod` changes only Terraform state selection and derived resource names. It does **not** turn the old disposable EKS lab into a secure and highly available production service.

## Observations grounded in current repository

- `eks/cluster.yaml` uses one `c7i-flex.large` managed node, public networking and no NAT Gateway. The worker node is a single point of failure; the old lab is not HA.
- `helm/vprofile-chart/values.yaml` sets one application replica and one MySQL Deployment (`Recreate`) attached to a single 5Gi gp3 RWO PVC. The application and database are not highly available; database storage and backups require explicit design.
- `src/main/resources/application.properties` contains literal demo MySQL, RabbitMQ and website credentials. **Do not use these real values in production**; migrate to workload configuration and secrets before exposure. There is also a demo RabbitMQ `guest` account and `loopback_users = none` ConfigMap.
- The current Argo CD Application has automated sync with `selfHeal: true`, and the GitHub Actions workflow updates the shared Helm `values.yaml` after every CI success. Split environment overlays and introduce a gated prod promotion process first.
- `docs/https-tls/README.md` confirms HTTPS was issued through manual Let's Encrypt DNS-01 and the certificate **does not auto-renew**. Moving to a new EKS cluster does not automatically migrate the old TLS Secret.
- `docs/argo-cd/` and other documentation refer to the **manual lab**. Treat screenshots and previously observed output as historical evidence, not automatically applicable to new Terraform-managed resources.

## Minimum changes before treating this as actual business production

| Area | Upgrade to make |
|---|---|
| Account isolation | Separate prod AWS account/role and S3 state backend; least privilege and manual approvals |
| Availability | Worker capacity across at least two AZs; multiple app replicas and PodDisruptionBudget |
| Networking | Private worker subnets, controlled API endpoint, reviewed egress (NAT or endpoints), network policies |
| Database | Managed RDS Multi-AZ or a properly operated HA database; encrypted automated backups and restore tests |
| Secrets | Remove plaintext demo credentials; use AWS Secrets Manager with External Secrets or another approved integration |
| TLS | Automated certificate issuance/renewal (cert-manager with supported DNS integration or appropriate managed certificate termination) |
| CI/CD | Build once, immutable tag/digest, SAST/dependency scans, environment promotion and prod approval |
| Operations | Logs/metrics/alerts, resource limits and health probes, disaster recovery procedure and cost budgets |
| Terraform safety | Protected remote state, locking, CI-only prod role, plan review and gated destroy |

For cost-sensitive learning, you can first reproduce the previous architecture **inside the `prod` workspace** and label it `prod-lab`. It must not be represented as production-ready or used with real user data. Moving to a genuine production topology will cost more than one public worker with no NAT.

External references:
- https://docs.aws.amazon.com/eks/latest/best-practices/subnets.html
- https://developer.hashicorp.com/terraform/cli/workspaces
