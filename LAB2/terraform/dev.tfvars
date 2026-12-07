# DEV: small and cheap. The only difference from prod.
environment   = "dev" # must match the workspace; Terraform checks it
instance_type = "t3.micro"
min_size      = 2
max_size      = 4
