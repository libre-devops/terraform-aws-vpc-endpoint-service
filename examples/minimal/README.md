<!--
  Header for the minimal example README. Edit this file, then run `just docs`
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

# Minimal example

**Billed while it exists:** the load balancer is charged
[by the hour](https://aws.amazon.com/elasticloadbalancing/pricing/), with no traffic as well.

The smallest useful call to this module: an endpoint service on an internal Network Load Balancer in two
private subnets, with the defaults. Nobody can connect to it until `allowed_principals` names somebody. The
load balancer has no listener, because there is no application behind it here. The environment comes from the
Terraform workspace (`terraform.workspace`), not a variable. Run it with `just e2e minimal`, which applies
the stack then always destroys it.

The plan warns that the load balancer has no security group, no access logs and no deletion protection, and
that the VPC has no flow log. A test stack can do without them. Give one of your own a security group from the
start: it cannot be added later.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.61.0, < 7.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.61.0, < 7.0.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_lb"></a> [lb](#module\_lb) | libre-devops/lb/aws | ~> 6.0 |
| <a name="module_vpc"></a> [vpc](#module\_vpc) | libre-devops/vpc/aws | ~> 6.0, >= 6.0.1 |
| <a name="module_vpc_endpoint_service"></a> [vpc\_endpoint\_service](#module\_vpc\_endpoint\_service) | ../../ | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/availability_zones) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cidr_block"></a> [cidr\_block](#input\_cidr\_block) | IPv4 range of the VPC. | `string` | `"10.0.0.0/16"` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of endpoint service name to id. |
| <a name="output_service_names"></a> [service\_names](#output\_service\_names) | Map of endpoint service name to the name consumers connect to. |
<!-- END_TF_DOCS -->
