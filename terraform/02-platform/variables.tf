variable "environment" {
  description = "dev, uat, or prod; must match the selected CLI workspace."
  type        = string

  validation {
    condition     = contains(["dev", "uat", "prod"], var.environment)
    error_message = "Environment must be dev, uat, or prod."
  }
}

variable "aws_region" {
  description = "AWS region where Stage 01 created EKS."
  type        = string
  default     = "ap-southeast-2"
}

variable "state_bucket" {
  description = "Existing S3 Terraform state bucket shared by both stages."
  type        = string
}

variable "expected_aws_account_id" {
  description = "Account ID safety check before deploying the platform."
  type        = string
}

locals {
  expected_cluster_name = "vprofile-${terraform.workspace}-eks"
}

data "aws_caller_identity" "current" {}

# Guards against using dev.tfvars in prod, or an unintended AWS account.
resource "terraform_data" "workspace_guard" {
  input = var.environment

  lifecycle {
    precondition {
      condition     = terraform.workspace != "default" && terraform.workspace == var.environment
      error_message = "Workspace must be dev/uat/prod and match environments/<workspace>.tfvars."
    }
    precondition {
      condition     = data.aws_caller_identity.current.account_id == var.expected_aws_account_id
      error_message = "AWS account mismatch. Check your credentials and expected_aws_account_id."
    }
    precondition {
      condition     = data.terraform_remote_state.infrastructure.outputs.cluster_name == local.expected_cluster_name
      error_message = "Infrastructure remote state does not match the selected workspace/cluster name."
    }
  }
}
