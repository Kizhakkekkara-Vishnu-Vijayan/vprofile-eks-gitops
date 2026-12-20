# Initial single-node LAB settings, NOT production-grade HA.
# Do not deploy every workspace merely to test workspace creation.
environment         = "prod"
aws_region          = "ap-southeast-2"
vpc_cidr            = "10.43.0.0/16"
kubernetes_version  = "1.36"
node_instance_type  = "c7i-flex.large"
min_nodes           = 1
desired_nodes       = 1
max_nodes           = 1
