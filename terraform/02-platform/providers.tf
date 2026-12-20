terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "vprofile-eks-gitops"
      Environment = terraform.workspace
      ManagedBy   = "terraform"
    }
  }
}

# This is the remote state of 01-infrastructure in the SAME workspace.
# IMPORTANT: there is no state snapshot to read until stage 01 is applied.
data "terraform_remote_state" "infrastructure" {
  backend   = "s3"
  workspace = terraform.workspace

  config = {
    bucket               = var.state_bucket
    key                  = "vprofile-eks/01-infrastructure.tfstate"
    region               = var.aws_region
    workspace_key_prefix = "vprofile-workspaces"
  }
}

# Read EKS CA/endpoint details after the control plane exists.
data "aws_eks_cluster" "this" {
  name = data.terraform_remote_state.infrastructure.outputs.cluster_name
}

# Helm provider v3 uses an object for kubernetes authentication.
# aws eks get-token supplies short-lived credentials on every connection.
provider "helm" {
  kubernetes = {
    host                   = data.aws_eks_cluster.this.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)

    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args = [
        "eks", "get-token",
        "--region", var.aws_region,
        "--cluster-name", data.aws_eks_cluster.this.name,
      ]
    }
  }
}
