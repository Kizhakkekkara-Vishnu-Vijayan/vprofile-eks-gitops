# Supply from the current administration host's outbound public IPv4 address.
# For example: export TF_VAR_admin_cidr="$(curl -fsS https://checkip.amazonaws.com | tr -d '\n')/32"
variable "admin_cidr" {
  description = "IPv4 CIDR allowed to access the EKS public Kubernetes API endpoint (e.g. 203.0.113.10/32)."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && var.admin_cidr != "0.0.0.0/0"
    error_message = "Supply a valid, limited IPv4 CIDR such as your administration host's public IP /32; do not use 0.0.0.0/0."
  }
}
