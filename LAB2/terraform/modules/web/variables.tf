variable "name" {
  type        = string
  description = "Prefix for every resource name, e.g. karool-lab2-dev."
}

variable "env" {
  type        = string
  description = "Environment name, shown on the page."
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  type        = list(string)
  description = "Subnets in different AZs for the load balancer and the servers."
}

variable "ami_id" {
  type = string
}

variable "ami_root_dev" {
  type        = string
  description = "Root device name of the AMI (e.g. /dev/sda1), so the launch template's encryption setting applies to the root volume."
}

variable "instance_type" {
  type = string
}

variable "min_size" {
  type = number
}

variable "max_size" {
  type = number
}
