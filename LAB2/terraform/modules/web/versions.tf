# The module declares the providers it needs itself, so it can't silently be
# used with an incompatible provider version. The caller configures them.
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
