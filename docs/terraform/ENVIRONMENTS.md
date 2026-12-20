# Environment layout and promotion workflow

## Intended initial deployment

Only `prod` will be **planned and eventually deployed**. `dev` and `uat` are defined as future, independent workspaces and do not create resources by themselves. **Production here initially means the named deployment stage, not verified production-grade reliability.**

| Property | dev | uat | prod |
|---|---|---|---|
| Workspace | `dev` | `uat` | `prod` |
| EKS cluster | `vprofile-dev-eks` | `vprofile-uat-eks` | `vprofile-prod-eks` |
| VPC name | `vprofile-dev-vpc` | `vprofile-uat-vpc` | `vprofile-prod-vpc` |
| Example CIDR | `10.41.0.0/16` | `10.42.0.0/16` | `10.43.0.0/16` |
| Host | `vprofile-dev.vishnuhosting.xyz` | `vprofile-uat.vishnuhosting.xyz` | `vprofile.vishnuhosting.xyz` |
| Terraform state | Separate | Separate | Separate |
| Application release approval | Dev builds | QA approval | Human approval required |

CIDRs above are examples only. Validate non-overlap with peered VPCs, VPNs and corporate networks before implementation. Each cluster creates ongoing AWS charges once provisioned.

## Suggested overlays for the existing Helm chart

**Don't duplicate the Helm templates.** Use the current `helm/vprofile-chart` and separate overrides:

```
helm/vprofile-chart/values.yaml         # common defaults
helm/vprofile-chart/values-dev.yaml     # dev only
helm/vprofile-chart/values-uat.yaml     # uat only
helm/vprofile-chart/values-prod.yaml    # prod only
```

For each Argo CD Application, specify `helm.valueFiles` in this order: `[values.yaml, values-prod.yaml]` for prod (and analogous dev/uat). The second file overrides only changed values. Every Argo CD Application must target the **correct cluster** and namespace; using the in-cluster URL in all three Applications only works if each Argo CD installation runs inside its own environment's cluster.

Example overlay values (do not deploy until secrets/TLS are prepared):

```yaml
# helm/vprofile-chart/values-prod.yaml
app:
  replicas: 1 # current demo topology; increase after capacity/HA review
  image:
    tag: sha-REPLACE_WITH_TESTED_IMAGE_COMMIT

ingress:
  host: vprofile.vishnuhosting.xyz
  tlsSecretName: vprofile-tls
```

The TLS Secret `vprofile-tls` is **not** copied by Terraform or Argo CD between clusters. It must exist independently in the application's destination namespace, and automatic renewal must be addressed.

## CI vs CD separation: avoid an unintended production release

The ZIP's current `.github/workflows/ci.yaml` updates `helm/vprofile-chart/values.yaml` on **every successful main-branch build**. If this common file is used by prod, a new source-code commit can automatically deploy to production because `argocd/application.yaml` currently sets `automated.enabled: true` and `selfHeal: true`.

Before launching prod, change the workflow and chart usage:

1. Build/test Docker images with full Git commit SHA tags; publish a single version.
2. Automatically update **`values-dev.yaml` only** on approved dev pushes.
3. Promote the **same already-built image tag**, not a rebuild, to `values-uat.yaml` via review.
4. Promote to **`values-prod.yaml`** only after tests and protected-environment approval.
5. Configure the production Argo CD Application to consume the prod override, and control sync policy during initial launch.

Do **not** point dev/UAT/prod applications at one shared auto-mutated Helm image tag. Keep environment settings (especially domain, secret name, and capacity) distinct. For production change management, require protected Git branches, CODEOWNERS and GitHub Environment approval before any prod write.

## DNS and TLS

The existing `vprofile.vishnuhosting.xyz` CNAME is the prod hostname. Separate hostnames are recommended for dev and UAT. The previously documented wildcard `*.vishnuhosting.xyz` would cover each **single-level** name in the table, but certificates still require controlled private-key handling and automated renewal.
