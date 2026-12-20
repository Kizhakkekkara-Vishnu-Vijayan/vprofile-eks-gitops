# One low-cost lab VPC per Terraform workspace.
# Only public subnets; no NAT gateway for this disposable demonstration.
resource "terraform_data" "workspace_guard" {
  input = var.environment

  lifecycle {
    precondition {
      condition     = terraform.workspace != "default" && terraform.workspace == var.environment
      error_message = "Wrong workspace: select dev/uat/prod and use its matching environments/<workspace>.tfvars file."
    }
  }
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.9.0"

  name = local.vpc_name
  cidr = var.vpc_cidr

  azs = ["${var.aws_region}a", "${var.aws_region}b"]

  # Subdivide environment VPC /16 into non-overlapping /20 networks.
  public_subnets = [
    cidrsubnet(var.vpc_cidr, 4, 0),
    cidrsubnet(var.vpc_cidr, 4, 1)
  ]

  create_igw              = true
  enable_nat_gateway      = false
  enable_dns_support      = true
  enable_dns_hostnames    = true
  map_public_ip_on_launch = true

  public_subnet_tags = {
    "kubernetes.io/role/elb"                      = "1"
    "kubernetes.io/cluster/${local.cluster_name}" = "shared"
  }

  depends_on = [terraform_data.workspace_guard]
}
