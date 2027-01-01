<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

**Billed while it exists:** the load balancer is charged
[by the hour](https://aws.amazon.com/elasticloadbalancing/pricing/), and so is the consumer's endpoint
[for each subnet it is in](https://aws.amazon.com/privatelink/pricing/), which is two here.

Both sides of AWS PrivateLink in one account and one apply. The environment comes from the Terraform workspace
(`terraform.workspace`), not a variable. Run it with `just e2e complete`, which applies the stack then always
destroys it.

| Side | What it has |
|------|-------------|
| Provider | A VPC, an internal Network Load Balancer with a TCP listener on port 443, and the endpoint service, which allows this account. |
| Consumer | A VPC of its own, with no route to the other, and an interface endpoint to the service in two zones. |

The endpoint takes the name of the service from this module, and its id goes back into
`accepted_connections`, so the connection is accepted in the same apply, after the module's two minute wait
for AWS to finish the endpoint. For a consumer in another account, put that account in `allowed_principals`
and write the id of its endpoint.

The target group is empty, as it is before an Auto Scaling group or an Amazon ECS service fills it, so nothing
answers behind the endpoint.

The plan warns that the load balancer has no access logs and no deletion protection, that its listener passes
TCP through, and that the VPCs have no flow logs. A test stack can do without them.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.71.0, < 7.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.71.0, < 7.0.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_lb"></a> [lb](#module\_lb) | libre-devops/lb/aws | ~> 6.0 |
| <a name="module_security_group"></a> [security\_group](#module\_security\_group) | libre-devops/security-group/aws | ~> 6.0 |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/aws | ~> 6.0 |
| <a name="module_vpc"></a> [vpc](#module\_vpc) | libre-devops/vpc/aws | ~> 6.0, >= 6.0.1 |
| <a name="module_vpc_endpoint"></a> [vpc\_endpoint](#module\_vpc\_endpoint) | libre-devops/vpc-endpoint/aws | ~> 6.0 |
| <a name="module_vpc_endpoint_service"></a> [vpc\_endpoint\_service](#module\_vpc\_endpoint\_service) | ../../ | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/availability_zones) | data source |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_consumer_cidr_block"></a> [consumer\_cidr\_block](#input\_consumer\_cidr\_block) | IPv4 range of the consumer's VPC. | `string` | `"10.1.0.0/16"` | no |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_branch. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_repo. | `string` | `""` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_provider_cidr_block"></a> [provider\_cidr\_block](#input\_provider\_cidr\_block) | IPv4 range of the VPC that the service is in. | `string` | `"10.0.0.0/16"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_availability_zones"></a> [availability\_zones](#output\_availability\_zones) | Map of endpoint service name to the Availability Zones it is in. |
| <a name="output_connection_states"></a> [connection\_states](#output\_connection\_states) | Map of accepted connection to the state of its endpoint. |
| <a name="output_consumer_dns_names"></a> [consumer\_dns\_names](#output\_consumer\_dns\_names) | Map of the consumer's endpoint to the name that the service answers on in the consumer's VPC. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of endpoint service name to id. |
| <a name="output_service_names"></a> [service\_names](#output\_service\_names) | Map of endpoint service name to the name consumers connect to. |
<!-- END_TF_DOCS -->
