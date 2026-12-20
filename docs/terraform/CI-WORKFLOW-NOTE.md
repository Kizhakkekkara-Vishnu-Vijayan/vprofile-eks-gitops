# Current CI workflow changes needed before deploying multiple environments

The uploaded `.github/workflows/ci.yaml` has `paths-ignore` entries for Helm, bootstrap, Argo CD and manual docs but does **not** yet ignore `terraform/**` or `scripts/**`. Add these two entries, plus keep `docs/**` ignored, to prevent Terraform/docs-only commits from building the application:

```yaml
paths-ignore:
  - 'terraform/**'
  - 'scripts/**'
  - 'docs/**'
```

**Separate larger change:** currently the `update-helm` job changes the shared `helm/vprofile-chart/values.yaml`. Before adding dev/UAT/prod Argo CD Applications, refactor that job to change only `values-dev.yaml`; make UAT and prod image updates happen only through approved promotion commits. Merely ignoring Terraform paths is NOT enough to prevent unwanted prod deployments.
