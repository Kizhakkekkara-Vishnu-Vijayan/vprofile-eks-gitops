# Argo CD manages VProfile manifests; Terraform owns only the Argo CD installation.
# Dashboard is private (kubectl port-forward); no extra public LoadBalancer.
resource "helm_release" "argocd" {
  name             = "argocd"
  namespace        = "argocd"
  create_namespace = true

  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = "10.20.12"

  wait    = true
  timeout = 900

  values = [yamlencode({
    server = {
      service = {
        type = "ClusterIP"
      }
    }
  })]

  depends_on = [terraform_data.workspace_guard]
}
