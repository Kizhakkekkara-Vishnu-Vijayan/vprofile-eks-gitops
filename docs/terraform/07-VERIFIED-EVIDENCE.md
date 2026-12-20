# Step 7 — Real evidence and verification commands

[Overview](PHASE-08-IMPLEMENTATION.md) · [Previous: login/CI](06-LOGIN-AND-CI.md) · [Next: teardown](08-TEARDOWN.md)

The following values were seen in the supplied **20 December 2026** terminal history and screenshots. They are observations from one short-lived run, not stable identifiers for future rebuilds.

## Stage 01 — verified

```text
Terraform workspace: prod
Apply complete! Resources: 50 added, 0 changed, 0 destroyed.
cluster_name = "vprofile-prod-eks"
vpc_id = "vpc-0445aaae878b31694"
Kubernetes node: Ready, v1.36.7-eks-609cc31, AL2023
aws-ebs-csi-driver addon: ACTIVE
```

## Stage 02 — verified

```text
First platform apply: 4 added, 0 changed, 0 destroyed.
cert-manager follow-up apply: 1 added, 0 changed, 0 destroyed.
helm list -A: argocd, aws-load-balancer-controller, cert-manager, nginx-ingress
```

## GitOps and storage — verified

```text
argocd/Application vprofile: Synced / Healthy
vproapp, vprodb, vpromc, vprormq: all 1/1 Running
MySQL PVC db-pv-claim: Bound, gp3, 5 GiB RWO
app-secret: Opaque, 3 keys
Ingress host: vprofile.vishnuhosting.xyz
Ingress class: nginx
```

## Let's Encrypt HTTP-01 — verified

```text
ClusterIssuer letsencrypt-prod: Ready=True
ACME Order: valid
Certificate vprofile-tls: Ready=True
Secret vprofile-tls: kubernetes.io/tls
Certificate CN: vprofile.vishnuhosting.xyz
Issuer: Let's Encrypt YR2
Observed certificate expiry: 2027-03-20 10:48:39 GMT
curl -Iv https://vprofile.vishnuhosting.xyz -> TLS verified, HTTP/1.1 200
```

## Application login — verified

MySQL contained 10 users and the `admin_vp` row. Runtime JDBC password did **not** initially match `app-secret/db-pass`. After source/Helm commit and CI/Argo CD rollout, browser access to `/welcome` succeeded. This demonstrates a working login, **not conclusive proof of secure secret interpolation inside the WAR**.

## Commit/image trace — verified

```text
Argo CD synced Git revision: cc2ec08
GitHub bot commit: cc2ec08
values.yaml image tag: sha-0c6f1a151f1179e82c6a68636f05a15ace4a0e0d
Docker Hub repository: docvishnu1/vprofileapp
Visible image digest in Docker Hub list: 70cbfeebbdd
```

Interpretation:

- `cc2ec08` is the **GitOps/Helm update commit** that Argo CD synced.
- `sha-0c6f1a151f1179e82c6a68636f05a15ace4a0e0d` is the **application image tag** built from the source commit.
- Docker Hub stores the pushed image and shows the digest for the published artifact.

## Screenshots supplied by the user

### Login page after Terraform rebuild

![VProfile login screen](screenshots/phase8-vprofile-login.webp)

### Authenticated VProfile welcome page

![VProfile welcome screen](screenshots/phase8-vprofile-welcome.webp)

### AWS Network Load Balancer, internet-facing

![AWS NLB](screenshots/phase8-nlb.webp)

### S3 Terraform remote state in `prod` workspace

![S3 state objects](screenshots/phase8-remote-state-s3.webp)

**Publishing note:** Screenshots are included as the user supplied them and may display AWS account IDs, user names, domain and other metadata. Review/redact locally before publishing to a public repository. Do not upload tokens, private keys, raw Secrets, state files or unredacted terminal logs.

## Read-only verification on a recreated cluster

```bash
terraform -chdir=terraform/01-infrastructure workspace show
terraform -chdir=terraform/01-infrastructure output
terraform -chdir=terraform/02-platform state list
helm list -A
kubectl get nodes -o wide
kubectl get pods -A
kubectl get application vprofile -n argocd
kubectl get storageclass,pvc -n default
kubectl get certificate,clusterissuer -A
kubectl get ingress -n default
curl -Iv https://vprofile.vishnuhosting.xyz/
```

`kubectl get storageclass,pvc -n default` will show cluster-scoped StorageClasses and namespace-scoped PVCs together; the namespace applies to PVCs. DNS will require updating each time the NLB is replaced.

### SSH tunneling and Argo CD access

![SSH tunnel and EC2 public IP highlighted](screenshots/phase8-ssh-tunnel-annotated.png)

### Argo CD application status and synced commit

![Argo CD sync status with commit cc2ec08 highlighted](screenshots/phase8-argocd-sync-annotated.png)

### Docker Hub image tag / digest evidence

![Docker Hub tag and digest highlighted](screenshots/phase8-dockerhub-tag-annotated.png)

### GitHub bot commit and values.yaml history

![GitHub values.yaml history with commit cc2ec08 highlighted](screenshots/phase8-github-values-history-annotated.png)

### Screenshot interpretation

These screenshots are meant to be read in the following order:

1. **SSH tunnel screenshot** proves how the local browser reached the private Argo CD service through the EC2 host.
2. **Argo CD screenshot** proves the application was `Synced` and shows the synced Git revision `cc2ec08`.
3. **GitHub screenshot** proves commit `cc2ec08` updated `helm/vprofile-chart/values.yaml`.
4. **Docker Hub screenshot** proves the built image tag `sha-0c6f1a151f1179e82c6a68636f05a15ace4a0e0d` exists in the image registry.

Together, these show the full path from **source commit → container image → Helm values update → Argo CD deployment**.

For a dedicated screenshot index, see [screenshots/README.md](screenshots/README.md).
