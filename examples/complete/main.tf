data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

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

  provider_vpc_name = "vpc-${var.short}-${var.loc}-${terraform.workspace}-provider-001"
  consumer_vpc_name = "vpc-${var.short}-${var.loc}-${terraform.workspace}-consumer-001"

  # AWS refuses a name that begins sg-, so these begin secgrp-.
  nlb_group_name      = "secgrp-${var.short}-${var.loc}-${terraform.workspace}-nlb"
  endpoint_group_name = "secgrp-${var.short}-${var.loc}-${terraform.workspace}-endpoint"

  nlb_name          = "nlb-${var.short}-${var.loc}-${terraform.workspace}-svc-001"
  target_group_name = "tg-${var.short}-${var.loc}-${terraform.workspace}-svc-001"
  service_name      = "vpce-svc-${var.short}-${var.loc}-${terraform.workspace}-001"
  endpoint_name     = "vpce-${var.short}-${var.loc}-${terraform.workspace}-consumer-001"
}

module "tags" {
  source  = "libre-devops/tags/aws"
  version = "~> 6.0"

  environment = "prd"
  cost_centre = "1888/67"
  owner       = "platform@example.com"

  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo

  additional_tags = {
    Application = "terraform-aws-vpc-endpoint-service"
    ManagedBy   = "Terraform"
  }
}

# Two VPCs with no route between them and no way out. Both are in the same two zones, because an
# endpoint can only be in a zone that its service is in.
module "vpc" {
  source  = "libre-devops/vpc/aws"
  version = "~> 6.0, >= 6.0.1"

  region = local.region
  tags   = module.tags.tags

  vpcs = {
    for name, cidr_block in { (local.provider_vpc_name) = var.provider_cidr_block, (local.consumer_vpc_name) = var.consumer_cidr_block } : name => {
      cidr_block                                        = cidr_block

      subnets = {
        "private-a" = { cidr_block = cidrsubnet(cidr_block, 8, 0), availability_zone = data.aws_availability_zones.available.names[0] }
        "private-b" = { cidr_block = cidrsubnet(cidr_block, 8, 1), availability_zone = data.aws_availability_zones.available.names[1] }
      }
    }
  }
}

module "security_group" {
  source  = "libre-devops/security-group/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  security_groups = {
    # Traffic through AWS PrivateLink comes from the client's own address, which is in the consumer's VPC.
    (local.nlb_group_name) = {
      vpc_id      = module.vpc.ids[local.provider_vpc_name]
      description = "Load balancer of the endpoint service"

      ingress = {
        https = { cidr_ipv4 = module.vpc.cidr_blocks[local.consumer_vpc_name], port = 443, description = "HTTPS from the consumer" }
      }

      egress = {
        targets = { cidr_ipv4 = module.vpc.cidr_blocks[local.provider_vpc_name], port = 443, description = "HTTPS to the targets" }
      }
    }

    (local.endpoint_group_name) = {
      vpc_id      = module.vpc.ids[local.consumer_vpc_name]
      description = "Endpoint of the consumer"

      ingress = {
        https = { cidr_ipv4 = module.vpc.cidr_blocks[local.consumer_vpc_name], port = 443, description = "HTTPS from the consumer" }
      }
    }
  }
}

# TCP goes through as it came, so TLS ends at the targets. There are none here: an Auto Scaling group or
# an Amazon ECS service registers its own.
module "lb" {
  source  = "libre-devops/lb/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  target_groups = {
    (local.target_group_name) = {
      target_type = "ip"
      protocol    = "TCP"
      port        = 443
      vpc_id      = module.vpc.ids[local.provider_vpc_name]
    }
  }

  load_balancers = {
    (local.nlb_name) = {
      load_balancer_type = "network"
      subnets            = module.vpc.subnet_ids_by_route_table["${local.provider_vpc_name}/private"]
      security_groups    = [module.security_group.ids[local.nlb_group_name]]

      listeners = {
        https = {
          port     = 443
          protocol = "TCP"
          forward  = { target_group = local.target_group_name }
        }
      }
    }
  }
}

# Complete call: a service that this account may connect to, and the one connection it accepts.
module "vpc_endpoint_service" {
  source = "../../"

  region = local.region
  tags   = module.tags.tags

  vpc_endpoint_services = {
    (local.service_name) = {
      network_load_balancer_arns = [module.lb.arns[local.nlb_name]]
      allowed_principals         = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"]
      supported_ip_address_types = ["ipv4"]

      tags     = { Component = "private-link" }
      timeouts = { create = "15m" }
    }
  }

  accepted_connections = {
    consumer = {
      vpc_endpoint_service = local.service_name
      vpc_endpoint_id      = module.vpc_endpoint.ids[local.endpoint_name]
    }
  }
}

# The consumer's side. The endpoint takes the name of the service from the module above, which accepts it
# by its id.
module "vpc_endpoint" {
  source  = "libre-devops/vpc-endpoint/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  vpc_endpoints = {
    (local.endpoint_name) = {
      vpc_id             = module.vpc.ids[local.consumer_vpc_name]
      service_name       = module.vpc_endpoint_service.service_names[local.service_name]
      subnet_ids         = module.vpc.subnet_ids_by_route_table["${local.consumer_vpc_name}/private"]
      security_group_ids = [module.security_group.ids[local.endpoint_group_name]]

      # Only an AWS service takes an endpoint policy, so there is nothing to look up. Private DNS is off by
      # itself for a service that is not AWS's own.
      policy_supported = false
    }
  }
}
