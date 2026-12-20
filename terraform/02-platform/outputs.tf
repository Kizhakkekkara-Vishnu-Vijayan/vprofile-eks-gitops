output "environment" {
  value = terraform.workspace
}

output "cluster_name" {
  value = data.aws_eks_cluster.this.name
}

output "helm_releases" {
  value = [
    helm_release.aws_load_balancer_controller.name,
    helm_release.nginx_ingress.name,
    helm_release.argocd.name,
  ]
}

output "nginx_loadbalancer_service" {
  value = "nginx-ingress/nginx-ingress-controller"
}

output "argocd_access" {
  value = "kubectl -n argocd port-forward svc/argocd-server 8080:443"
}
