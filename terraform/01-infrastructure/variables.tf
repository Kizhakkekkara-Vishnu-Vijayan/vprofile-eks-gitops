variable "environment" {
  description = "Must match the selected CLI Terraform workspace: dev, uat, or prod."
  type        = string
  validation {
    condition     = contains(["dev", "uat", "prod"], var.environment)
    error_message = "Allowed environments: dev, uat, prod."
  }
}

variable "aws_region" {
  type    = string
  default = "ap-southeast-2"
}

variable "vpc_cidr" {
  type        = string
  description = "Non-overlapping CIDR for this environment."
}

variable "kubernetes_version" {
  type    = string
  default = "1.36"
}

variable "node_instance_type" {
  type    = string
  default = "c7i-flex.large"
}

variable "desired_nodes" { type = number }
variable "min_nodes"     { type = number }
variable "max_nodes"     { type = number }

locals {
  cluster_name = "vprofile-${terraform.workspace}-eks"
  vpc_name     = "vprofile-${terraform.workspace}-vpc"
}

# TODO: add resource definitions and an apply-blocking workspace/env guard
# BEFORE creating any AWS resources. At present these files are intentionally
# a configuration scaffold rather than a deployable cluster definition.
