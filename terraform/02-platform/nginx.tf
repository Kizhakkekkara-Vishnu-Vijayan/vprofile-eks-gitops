# F5 NGINX Ingress Controller. Its Service provisions an internet-facing AWS NLB.
# Reuses the tested values from the previous manual VProfile lab.
resource "helm_release" "nginx_ingress" {
  name             = "nginx-ingress"
  namespace        = "nginx-ingress"
  create_namespace = true

  repository = "oci://ghcr.io/nginx/charts"
  chart      = "nginx-ingress"
  version    = "2.9.2"

  wait    = true
  timeout = 900

  values = [file("${path.module}/../../eks/nginx-values.yaml")]

  # LBC must be present before the LoadBalancer Service is created.
  depends_on = [helm_release.aws_load_balancer_controller]
}
