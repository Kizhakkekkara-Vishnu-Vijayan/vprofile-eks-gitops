# Step 4 — Kubernetes bootstrap and Argo CD GitOps application

[Overview](PHASE-08-IMPLEMENTATION.md) · [Previous: Helm platform](03-PLATFORM.md) · [Next: HTTPS](05-HTTPS-CERT-MANAGER.md)

Stage 02 installs Argo CD, but **the application and its required initial storage/credentials were separately bootstrapped**. These commands were part of the real run; they are **not Terraform-managed resources** yet. For a fresh environment, apply them *before* allowing the VProfile Application to sync to avoid startup errors.

## 1. Verify the correct target cluster

```bash
cd /home/ubuntu/vprofile-eks-gitops
kubectl config current-context
kubectl get nodes
```

Expected EKS name: `vprofile-prod-eks` in Sydney. Running from the Git repository root is important for relative `bootstrap/...` paths; `bootstrap/db-pvc.yaml` fails when invoked from `terraform/02-platform/` without the correct relative path.

## 2. StorageClass for encrypted gp3 EBS

[`bootstrap/storageclass.yaml`](../../bootstrap/storageclass.yaml) uses CSI provisioner `ebs.csi.aws.com`, volume type `gp3`, encryption, reclaim policy `Delete` and `volumeBindingMode: WaitForFirstConsumer`. EBS CSI is already installed by Stage 01.

```bash
kubectl apply -f bootstrap/storageclass.yaml
kubectl get storageclass
```

## 3. MySQL PVC

[`bootstrap/db-pvc.yaml`](../../bootstrap/db-pvc.yaml) creates `db-pv-claim`, 5 GiB `ReadWriteOnce`, StorageClass `gp3`.

```bash
kubectl apply -f bootstrap/db-pvc.yaml
kubectl get pvc -n default
```

`Pending` is expected **before** the MySQL pod requests it because of `WaitForFirstConsumer`. After MySQL schedules, it should become `Bound`. The live verified PVC received dynamic PV `pvc-43f0682d-6dbb-473d-8714-0642eda3119a` (an old run-specific ID, not suitable for a future cluster).

## 4. Application Secret (demo; do not commit values)

The existing MySQL and RabbitMQ pod templates expect `app-secret` with keys `db-pass`, `rmq-user`, `rmq-pass`. The originally recorded run created this Secret manually. To reproduce, use an interactive prompt and **avoid shell history**, rather than embedding a password in YAML committed to Git:

```bash
read -rsp 'Demo MySQL root password: ' DB_PASS; echo
kubectl create secret generic app-secret -n default   --from-literal=db-pass="$DB_PASS"   --from-literal=rmq-user=guest   --from-literal=rmq-pass=guest   --dry-run=client -o yaml | kubectl apply -f -
unset DB_PASS
kubectl get secret app-secret -n default   -o go-template='{{range $k,$v := .data}}{{printf "%s\n" $k}}{{end}}'
```

The new database initializes its root password from `MYSQL_ROOT_PASSWORD` **only once when the EBS data directory is empty**. Changing the Secret later does not automatically change the existing MySQL user's stored password. Use a real Secrets Manager/External Secrets solution for a production service; `guest` is demo-only.

## 5. Argo CD Application from existing GitHub repo

[`argocd/application.yaml`](../../argocd/application.yaml) points at the public GitHub repository, path `helm/vprofile-chart`, revision `main`, namespace `default`. It renders Helm and applies Deployments, Services, ConfigMap and `vpro-ingress`.

```bash
kubectl apply -n argocd -f argocd/application.yaml
kubectl get application vprofile -n argocd
kubectl get deployments,pods,svc,ingress -n default
kubectl get pvc -n default
```

**Recorded observation:** `vprofile` became `Synced / Healthy`, all four Deployments `1/1 Available`, all four Pods `Running`, and the 5 GiB PVC `Bound`. The Git revision was `e4a929cecbb900a248345a5bb7efe5258dbb4f02` at that checkpoint; later commits change it.

## 6. Why VProfile was not in `helm list -A`

Terraform's `helm_release` resources appear in `helm list`. Argo CD uses `helm template`/chart rendering, then directly manages Kubernetes resources; it does **not** necessarily create a native Helm release. VProfile is tracked in `kubectl get application -n argocd`, not in the Helm release list.

## 7. GitOps pipeline

Your [GitHub Actions CI workflow](../../.github/workflows/ci.yaml) builds Maven WAR, runs tests, builds/pushes `docvishnu1/vprofileapp:sha-<commit>`, builds the database bootstrap image, then commits an updated Helm chart image tag. Argo CD detects this chart change and rolls out `vproapp`. The bot's Helm-only commit SHA differs from the source commit used for the Docker tag; this is expected. Do not execute `helm install vprofile` against the same Argo CD-managed resources.

## 8. Configuration lifecycle gap to automate later

The S3 state is reproducible, but the bootstrap manifests, demo credentials, GoDaddy CNAME and initial `argocd/Application` were **not recorded as Terraform resources**. Future lab scripts can automate these with explicit ordering. Do not represent the current implementation as `terraform apply` creating every Kubernetes object.
