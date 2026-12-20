# EKS v21 module: cluster + one managed Amazon Linux 2023 EC2 worker.
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.30.2"

  name               = local.cluster_name
  kubernetes_version = var.kubernetes_version

  # Standard EKS mode (not EKS Auto Mode).
  compute_config = { enabled = false }

  authentication_mode                      = "API_AND_CONFIG_MAP"
  enable_cluster_creator_admin_permissions = true

  endpoint_public_access       = true
  endpoint_private_access      = true
  endpoint_public_access_cidrs = [var.admin_cidr]

  # This lab uses EKS Pod Identity instead of IRSA/OIDC.
  enable_irsa                 = false
  create_kms_key              = false
  encryption_config        = null
  attach_encryption_policy = false
  create_cloudwatch_log_group = false
  enabled_log_types           = []

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.public_subnets

  addons = {
    vpc-cni                = { before_compute = true }
    eks-pod-identity-agent = { before_compute = true }
    kube-proxy             = {}
    coredns                = {}
  }

  eks_managed_node_groups = {
    vprofile-workers = {
      name           = "vprofile-workers"
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = [var.node_instance_type]
      capacity_type  = "ON_DEMAND"

      # The EKS control plane uses 2 AZs; the demo has 1 worker in AZ a.
      subnet_ids   = [module.vpc.public_subnets[0]]
      min_size     = var.min_nodes
      desired_size = var.desired_nodes
      max_size     = var.max_nodes

      # EKS-managed node group launch template: 30 GiB encrypted gp3.
      block_device_mappings = {
        xvda = {
          device_name = "/dev/xvda"
          ebs = {
            volume_size           = 30
            volume_type           = "gp3"
            encrypted             = true
            delete_on_termination = true
          }
        }
      }
    }
  }
}
