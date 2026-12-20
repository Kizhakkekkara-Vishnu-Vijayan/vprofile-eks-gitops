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

# TODO: configure the AWS and Helm providers for the EKS cluster created in
# terraform/01-infrastructure in the IDENTICAL workspace.
# Avoid configuring Helm against an unknown EKS endpoint at initial cluster plan.
