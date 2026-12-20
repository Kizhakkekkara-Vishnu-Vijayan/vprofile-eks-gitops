# The LBC IAM role/policy and its EKS Pod Identity association are owned by Stage 01.
# Stage 02 installs ONLY its Kubernetes Helm release.
resource "helm_release" "aws_load_balancer_controller" {
  name       = "aws-load-balancer-controller"
  namespace  = "kube-system"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = "3.6.3"

  wait    = true
  timeout = 900

  values = [yamlencode({
    clusterName  = data.aws_eks_cluster.this.name
    region       = var.aws_region
    vpcId        = data.aws_eks_cluster.this.vpc_config[0].vpc_id
    replicaCount = 1
    serviceAccount = {
      create = true
      name   = "aws-load-balancer-controller"
    }
  })]

  depends_on = [terraform_data.workspace_guard]
}
