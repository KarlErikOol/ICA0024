# PROD: same code, same AMI, bigger servers and fleet. The only difference from dev.
environment   = "prod" # must match the workspace; Terraform checks it
instance_type = "t3.small"
min_size      = 3
max_size      = 6
