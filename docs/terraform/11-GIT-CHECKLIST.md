# GitHub publishing and `.gitignore`: what to commit and what not to commit

[Phase 8 overview](PHASE-08-IMPLEMENTATION.md) · [File index](09-FILE-REFERENCE.md) · [Main README](../../README.md)

This guide was written for your observed `git status`: most Terraform `.tf` files and both lock files were untracked; three `providers.tf`/`variables.tf` files were modified; temporary `.terraform/` and saved `prod-*.tfplan` files were also untracked. **Do not use `git add -f` on ignored artifacts.** The documentation ZIP updates the root [`.gitignore`](../../.gitignore) without overwriting your applied Terraform resources.

## Commit to GitHub

| Include | Reason |
| --- | --- |
| `terraform/01-infrastructure/*.tf` | Entire AWS configuration; includes newly created `vpc.tf`, `eks.tf`, `iam.tf`, `addons.tf`, `access-variables.tf`, `outputs.tf` and modified providers/variables |
| `terraform/02-platform/*.tf` | Helm platform configuration incl. `cert-manager.tf` and modified provider |
| `terraform/01-infrastructure/environments/{dev,uat,prod}.tfvars` | Non-secret environment topology values; verify before push |
| `terraform/02-platform/environments/{dev,uat,prod}.tfvars` | Non-secret workspace/account/bucket values; verify before push |
| `terraform/01-infrastructure/.terraform.lock.hcl` | Provider exact version/checksum lock file |
| `terraform/02-platform/.terraform.lock.hcl` | Same, independent Stage 02 lock file |
| `bootstrap/letsencrypt-clusterissuer.yaml` | ACME issuer configuration (check email privacy) |
| `bootstrap/vprofile-certificate.yaml` | Certificate specification; no private key |
| `bootstrap/db-pvc.yaml` and `storageclass.yaml` | Existing shared manifest definitions |
| `helm/vprofile-chart/templates/appingress.yaml` | HTTP-01 annotation must be in Git, so Argo CD does not revert it |
| `helm/vprofile-chart/templates/appdeploy.yaml` and `src/main/resources/application.properties` | Already pushed for JDBC work; verify correct committed revision |
| `docs/terraform/**`, including `docs/terraform/screenshots/**`, `README.md`, `.gitignore`, `scripts/select-workspace.sh` | Documentation, navigation, screenshot evidence, safe repository behavior |

## Do NOT commit

| Exclude | Reason |
| --- | --- |
| `terraform/**/.terraform/` | Downloaded modules/providers/cache; re-create using `terraform init` |
| `*.tfstate`, `*.tfstate.*`, `*.tfstate.backup` | State includes resource metadata and may expose sensitive information |
| `*.tfplan`, `prod-infra.tfplan`, `prod-platform.tfplan`, `prod-cert-manager.tfplan` | Binary saved plans can embed secrets/configuration and are not reproducible documentation |
| `.env`, `.env.*`, `*.pem`, `*.key`, kubeconfigs, AWS profiles | Local secrets and private keys |
| `terraform.tfvars`, `*.auto.tfvars` | Common places for local secrets; only track the explicitly reviewed environment `*.tfvars` files |
| Live Kubernetes Secret YAML, TLS private key, `kubectl get secret -o yaml` outputs | Credential exposure |
| Raw shell history / full transcripts with passwords/tokens | Unreviewed security exposure |

## Exact safe staging commands

After extracting the ZIP **at the Git repository root** and ensuring source files are correct:

```bash
cd /home/ubuntu/vprofile-eks-gitops

git status --short
# Confirm sensitive Terraform plan files are ignored:
git check-ignore terraform/01-infrastructure/prod-infra.tfplan
git check-ignore terraform/01-infrastructure/.terraform/
git check-ignore terraform/02-platform/prod-platform.tfplan
# Lock files must NOT be ignored:
git check-ignore terraform/01-infrastructure/.terraform.lock.hcl || true

# Add only required paths (never force-add ignored state/plans):
git add .gitignore README.md docs/terraform/ terraform/01-infrastructure/   terraform/02-platform/ bootstrap/letsencrypt-clusterissuer.yaml   bootstrap/vprofile-certificate.yaml scripts/select-workspace.sh

# Stage recent Helm/application changes only if they aren't already committed:
git add helm/vprofile-chart/templates/appingress.yaml   helm/vprofile-chart/templates/appdeploy.yaml   src/main/resources/application.properties

# Inspect precisely which files are staged:
git diff --cached --name-status
git diff --cached --check

# Guard against local caches/plans/state accidentally being staged:
if git diff --cached --name-only | grep -E '(^|/)\.terraform/|\.tfplan$|\.tfstate(\.|$)'; then
  echo 'ERROR: Remove Terraform state/plan/cache from staging'; exit 1
fi

git commit -m 'docs: add Terraform IaC phase 8 and multi-workspace implementation guide'
git push origin main
```

The `.gitignore` file **does not ignore `*.tfvars` globally**, because your explicit `environments/prod.tfvars`, `dev.tfvars`, `uat.tfvars` are intended to be committed if they contain **only non-sensitive values**. S3 bucket and AWS account ID are not authentication credentials but are publicly visible if published. Review the ACME account email and screenshots too.

### One more GitHub Actions improvement

The previous CI workflow ignored `helm/**`, `bootstrap/**`, `argocd/**`, `eks/**`, `docs/**` and `README.md`. Add two more `paths-ignore` entries to its existing push configuration if absent:

```yaml
      - 'terraform/**'
      - 'scripts/**'
```

This prevents documentation-only or Terraform-only pushes from rebuilding Java Docker images. Avoid replacing the entire workflow with an unreviewed template. New commits may themselves trigger one build depending on GitHub's path matching.

### Review before publishing screenshots

The included images were supplied by the user and may contain AWS account identifiers, names and domain metadata. Remove/redact anything you do not want public. No live database credentials or Terraform state objects are included in the documentation ZIP.

## Additional files added by the screenshot/documentation update

These are the **documentation files modified/added in the screenshot-enhanced overlay**:

- `README.md`
- `docs/terraform/README.md`
- `docs/terraform/PHASE-08-IMPLEMENTATION.md`
- `docs/terraform/06-LOGIN-AND-CI.md`
- `docs/terraform/07-VERIFIED-EVIDENCE.md`
- `docs/terraform/11-GIT-CHECKLIST.md`
- `docs/terraform/screenshots/README.md`
- `docs/terraform/screenshots/phase8-ssh-tunnel-annotated.png`
- `docs/terraform/screenshots/phase8-argocd-sync-annotated.png`
- `docs/terraform/screenshots/phase8-dockerhub-tag-annotated.png`
- `docs/terraform/screenshots/phase8-github-values-history-annotated.png`
- `docs/terraform/screenshots/phase8-argocd-port-forward.png`
- `docs/terraform/screenshots/phase8-ssh-tunnel-original.png`
- `docs/terraform/screenshots/phase8-argocd-login.png`
- `docs/terraform/screenshots/phase8-argocd-sync-original.png`
- `docs/terraform/screenshots/phase8-dockerhub-original.png`
- `docs/terraform/screenshots/phase8-github-values-history-original.png`

If these image names already exist in your repo, keep the newer versions from this overlay.

## Suggested `.gitignore` additions

Append the following lines to the root `.gitignore` if they are not already present:

```gitignore
# Terraform local cache / state / plans
**/.terraform/*
*.tfstate
*.tfstate.*
*.tfstate.backup
*.tfplan
crash.log
crash.*.log

# Terraform variable override files that may contain local secrets
terraform.tfvars
terraform.tfvars.json
*.auto.tfvars
*.auto.tfvars.json

# CLI leftovers
*.retry
```

Keep both `terraform/01-infrastructure/.terraform.lock.hcl` and `terraform/02-platform/.terraform.lock.hcl` tracked. Do **not** ignore `.terraform.lock.hcl`.
