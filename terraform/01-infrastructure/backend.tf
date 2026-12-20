# Backend settings are supplied at init time through scripts/select-workspace.sh.
# Bucket must already exist with versioning, encryption, and blocked public access.
terraform {
  backend "s3" {}
}
