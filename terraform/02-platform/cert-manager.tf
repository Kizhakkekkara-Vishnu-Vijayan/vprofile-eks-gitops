resource "helm_release" "cert_manager" {
  name             = "cert-manager"
  namespace        = "cert-manager"
  create_namespace = true

  repository = "oci://quay.io/jetstack/charts"
  chart      = "cert-manager"
  version    = "v1.22.0"

  values = [
    yamlencode({
      crds = {
        enabled = true
      }
    })
  ]

  wait    = true
  timeout = 600
}
