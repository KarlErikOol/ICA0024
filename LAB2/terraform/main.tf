# Root module: shared lookups plus one call of the web module.
#
# Each environment (dev/prod) has its own Terraform workspace, so its own state,
# and its own <env>.tfvars. The tfvars file names its environment, and the
# precondition below refuses to run unless that matches the workspace, so
# prod.tfvars can never be applied into dev's state (or the other way round).

locals {
  project = "karool-lab2"
  env     = terraform.workspace
  name    = "${local.project}-${local.env}"
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = local.project
      Environment = local.env
      ManagedBy   = "terraform"
    }
  }
}

# The default VPC has a public subnet in every AZ, so there's no network code.
data "aws_vpc" "default" {
  default = true

  lifecycle {
    precondition {
      condition     = var.environment == terraform.workspace
      error_message = "Workspace \"${terraform.workspace}\" doesn't match ${var.environment}.tfvars. Run: terraform workspace select ${var.environment} (or use scripts/deploy.sh ${var.environment})."
    }
  }
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

# Newest image built in Lab 1 (Packer + Ansible roles common and nginx).
data "aws_ami" "web" {
  most_recent = true
  owners      = ["self"] # the whole shared student account, hence the tag filter too

  filter {
    name   = "name"
    values = [var.ami_name_pattern]
  }
  filter {
    name   = "tag:Project"
    values = ["karool-lab1"]
  }
}

module "web" {
  source = "./modules/web"

  name          = local.name
  env           = local.env
  vpc_id        = data.aws_vpc.default.id
  subnet_ids    = data.aws_subnets.default.ids
  ami_id        = data.aws_ami.web.id
  ami_root_dev  = data.aws_ami.web.root_device_name
  instance_type = var.instance_type
  min_size      = var.min_size
  max_size      = var.max_size
}
