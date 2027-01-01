# The zones of the region that every account has: Local Zones, which are opted in to, are left out.
data "aws_availability_zones" "available" {
  state = "available"

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  region = lookup(var.regions, var.loc, "eu-west-2")

  vpc_name = "vpc-${var.short}-${var.loc}-${terraform.workspace}-001"
  nlb_name = "nlb-${var.short}-${var.loc}-${terraform.workspace}-svc-min-001"
}

module "vpc" {
  source  = "libre-devops/vpc/aws"
  version = "~> 6.0, >= 6.0.1"

  vpcs = {
    (local.vpc_name) = {
      cidr_block = var.cidr_block

      subnets = {
        "private-a" = { cidr_block = cidrsubnet(var.cidr_block, 8, 0), availability_zone = data.aws_availability_zones.available.names[0] }
        "private-b" = { cidr_block = cidrsubnet(var.cidr_block, 8, 1), availability_zone = data.aws_availability_zones.available.names[1] }
      }
    }
  }
}

# What stands in front of your application. It has no listener yet, so it answers nobody.
module "lb" {
  source  = "libre-devops/lb/aws"
  version = "~> 6.0"

  load_balancers = {
    (local.nlb_name) = {
      load_balancer_type = "network"
      subnets            = module.vpc.subnet_ids_by_route_table["${local.vpc_name}/private"]
    }
  }
}

# Minimal call: an endpoint service on that load balancer. Nobody can connect to it until a principal is
# named, and every connection waits to be accepted. The environment comes from the Terraform workspace
# (terraform.workspace), not a variable.
module "vpc_endpoint_service" {
  source = "../../"

  vpc_endpoint_services = {
    "vpce-svc-${var.short}-${var.loc}-${terraform.workspace}-001" = {
      network_load_balancer_arns = [module.lb.arns[local.nlb_name]]
    }
  }
}
