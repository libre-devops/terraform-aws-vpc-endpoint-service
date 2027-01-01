<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform AWS VPC Endpoint Service

Endpoint services keyed by name: the provider side of AWS PrivateLink, closed until you name who may connect and accept them.

[![CI](https://github.com/libre-devops/terraform-aws-vpc-endpoint-service/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-aws-vpc-endpoint-service/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-aws-vpc-endpoint-service?sort=semver&label=release)](https://github.com/libre-devops/terraform-aws-vpc-endpoint-service/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-aws-vpc-endpoint-service)](./LICENSE)

---

## Overview

An endpoint service puts your own load balancer behind a name that other VPCs and other accounts can
reach through [AWS PrivateLink](https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-share-your-services.html),
with no peering and no route between the two networks. The consumer makes an endpoint for that name:
[terraform-aws-vpc-endpoint](https://github.com/libre-devops/terraform-aws-vpc-endpoint). The key of the
`vpc_endpoint_services` map is the service's name, which becomes its `Name` tag.

| Setting | Default | Why |
|---------|---------|-----|
| `acceptance_required` | true | A connection carries nothing until you accept it. |
| `allowed_principals` | empty | [Nobody can connect](https://docs.aws.amazon.com/vpc/latest/privatelink/configure-endpoint-service.html#add-remove-permissions) until you name an account, a role or a user. |
| `network_load_balancer_arns`, `gateway_load_balancer_arns` | one of them is required | The kind of load balancer is the input you give. |
| `private_dns_name` | none | It needs a public domain of yours. Without one, consumers use the DNS name of their own endpoint. |
| `connection_events` of a notification | all four | Connect, Accept, Reject and Delete. |
| `accept_delay` of an accepted connection | 120s | AWS refuses an endpoint that it is still provisioning. See [Accepting a connection](#accepting-a-connection). |
| `supported_ip_address_types`, `supported_regions` | left to AWS | See [Other Regions and IPv6](#other-regions-and-ipv6). |

Each default can be changed for a service. The module warns at plan when a service accepts every
connection by itself, when every AWS account may ask for one, and when both are true.

The outputs are maps keyed by service name: `service_names` (what a consumer connects to), `ids`, `arns`,
`states`, `availability_zones`, `base_endpoint_dns_names`, `private_dns_name_configurations` and
`private_dns_verification_records`. `vpc_endpoint_services` holds the full resources, and
`accepted_connections` the accepted connections by their label.

### Who can connect

[Two settings decide it](https://docs.aws.amazon.com/vpc/latest/privatelink/configure-endpoint-service.html#add-remove-permissions):
`allowed_principals` says who may ask, and `acceptance_required` whether you have to say yes. A principal is
the ARN of an account (`arn:aws:iam::111122223333:root`, which is everybody in it), of a role
(`arn:aws:iam::111122223333:role/name`) or of a user (`arn:aws:iam::111122223333:user/name`). `*` is everybody
in every AWS account.

- An ARN with a path in it [is not supported](https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_ModifyVpcEndpointServicePermissions.html),
  which rules out [the roles of IAM Identity Center](https://docs.aws.amazon.com/singlesignon/latest/userguide/referencingpermissionsets.html).
  Name their account instead.
- `*` with `acceptance_required = false` [makes the load balancer public](https://docs.aws.amazon.com/vpc/latest/privatelink/configure-endpoint-service.html#accept-reject-connection-requests),
  even one that has no public address.
- The list is the whole of it: a principal that was added by hand, or with
  `aws_vpc_endpoint_service_allowed_principal`, is taken off at the next apply.
- Taking a principal off leaves the connections that were accepted before.

### Accepting a connection

An endpoint to a service that requires acceptance waits until its id is in `accepted_connections`. That is
a variable of its own, so one configuration can hold both sides: the endpoint takes its `service_name` from
this module, and its id comes back, as in [Usage](#usage). Do not give the endpoint's module a `depends_on`
on this one. It would then wait for the acceptance, which waits for the endpoint.

For an endpoint in another account, write its id, which the consumer gives you. For a service made elsewhere,
give `vpc_endpoint_service_id` in place of `vpc_endpoint_service`.

The module waits before each accept, two minutes unless `accept_delay` says otherwise:

- **What AWS does:** an endpoint shows `pendingAcceptance` within seconds, but an accept is refused while
  the endpoint is still being provisioned. The refusal comes back as a success that lists the endpoint as
  unsuccessful.
- **What you would see:** the provider does not read that list
  ([issue 51670](https://github.com/hashicorp/terraform-provider-aws/issues/51670)). It waits 20 minutes,
  which cannot be changed, and ends with `timeout while waiting for state to become 'available' (last
  state: 'pendingacceptance')`. The next apply accepts the connection.
- **What the module does:** it waits `accept_delay` first, which matters for an endpoint made in the same
  apply. Set `accept_delay = "0s"` for an endpoint that was made some minutes ago.

### The load balancer

- It is [a Network Load Balancer or a Gateway Load Balancer](https://docs.aws.amazon.com/vpc/latest/privatelink/create-endpoint-service.html).
  The first serves interface endpoints, and the second Gateway Load Balancer endpoints. An Application Load
  Balancer goes
  [behind a Network Load Balancer](https://docs.aws.amazon.com/elasticloadbalancing/latest/network/application-load-balancer-target.html).
- A Network Load Balancer [can be in one endpoint service only](https://docs.aws.amazon.com/vpc/latest/privatelink/create-endpoint-service.html#considerations-endpoint-services).
  A service can have several, and they should all have the same listeners and targets.
- An endpoint can only be in the Availability Zones that the load balancers are in. Zone names can mean
  different zones in two accounts, so compare zone ids.
- Its security group [sees the client's own private address](https://docs.aws.amazon.com/elasticloadbalancing/latest/network/load-balancer-security-groups.html),
  so let in the ranges of the consumers. When those overlap, set
  `enforce_security_group_inbound_rules_on_private_link_traffic = "off"` in
  [terraform-aws-lb](https://github.com/libre-devops/terraform-aws-lb).
- The targets [see the address of the load balancer](https://docs.aws.amazon.com/vpc/latest/privatelink/create-endpoint-service.html#considerations-endpoint-services).
  `proxy_protocol_v2` on the target group, in terraform-aws-lb, hands them the client's address and the id of
  its endpoint.

### A private DNS name

`private_dns_name` lets consumers keep using a name of yours, such as `api.example.com`: an endpoint with
private DNS on answers to it inside the consumer's VPC.
[You have to prove that the domain is yours](https://docs.aws.amazon.com/vpc/latest/privatelink/manage-dns-names.html)
first, with a TXT record in its **public** DNS:

1. Apply with `private_dns_name`.
2. Publish the record in `private_dns_verification_records`. It goes as it is into the `records` of the
   domain's public zone in [terraform-aws-route53-zone](https://github.com/libre-devops/terraform-aws-route53-zone),
   in the same apply when the service is new.
3. Once the record answers, set `verify_private_dns = true`, which starts the check.
   `wait_for_verification = true` makes the apply wait for its result.

The state, in `private_dns_name_configurations`, is `pendingVerification`, `verified` or `failed`. Consumers
can turn private DNS on [only when it is `verified`](https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_PrivateDnsNameConfiguration.html).
A service on Gateway Load Balancers takes no private DNS name.

Taking `private_dns_name` out of the code leaves the name on the service. To take it off, run
[`aws ec2 modify-vpc-endpoint-service-configuration --service-id <id> --remove-private-dns-name`](https://docs.aws.amazon.com/cli/latest/reference/ec2/modify-vpc-endpoint-service-configuration.html)
as well.

### Notifications

`notifications` sends the events of a service to an Amazon SNS topic. The topic's policy
[has to let AWS PrivateLink publish](https://docs.aws.amazon.com/vpc/latest/privatelink/create-notification-endpoint-service.html):

```json
{
  "Effect": "Allow",
  "Principal": { "Service": "vpce.amazonaws.com" },
  "Action": "sns:Publish",
  "Resource": "arn:aws:sns:eu-west-2:111122223333:endpoint-events",
  "Condition": {
    "StringEquals": { "aws:SourceAccount": "111122223333" },
    "ArnLike": { "aws:SourceArn": "arn:aws:ec2:eu-west-2:111122223333:vpc-endpoint-service/*" }
  }
}
```

The `*` keeps the topic free of this module's outputs: the service takes the topic's ARN, so a topic that
takes the service's ARN is a cycle. An encrypted topic needs `kms:GenerateDataKey*` and `kms:Decrypt` for the
same principal in the policy of its key.

### Other Regions and IPv6

`supported_regions` lets consumers in [other Regions](https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-share-your-services.html#endpoint-service-cross-region)
connect. List the service's own Region too, which cannot be taken out. Whoever applies it needs the
permission `vpce:AllowMultiRegion`, and a Region that is opt-in has to be opted in to first.

`supported_ip_address_types` with `ipv6` in it needs
[load balancers that are dualstack](https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-share-your-services.html#endpoint-service-ip-address-type).
The targets can stay on IPv4.

### Quotas, cost and deleting

- The [default quota](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-limits-endpoints.html) is on the
  consumer's side: 50 interface and Gateway Load Balancer endpoints in a VPC, counted together. It can be
  raised.
- The load balancer is [billed by the hour](https://aws.amazon.com/elasticloadbalancing/pricing/), and the
  consumer pays for its endpoint. The provider pays
  [by the hour for each remote Region](https://aws.amazon.com/privatelink/pricing/) with an interface endpoint
  connected to the service, however many there are.
- A service [cannot be deleted](https://docs.aws.amazon.com/vpc/latest/privatelink/delete-endpoint-service.html)
  while an endpoint to it is available or waits to be accepted.

### Not in this module

- The load balancer with its listeners and targets, the VPC and the security groups:
  [terraform-aws-lb](https://github.com/libre-devops/terraform-aws-lb),
  [terraform-aws-vpc](https://github.com/libre-devops/terraform-aws-vpc) and
  [terraform-aws-security-group](https://github.com/libre-devops/terraform-aws-security-group).
- The SNS topic of a notification, and the notifications of a consumer about its own endpoint.
- Transit gateway attachments to a service on Gateway Load Balancers, which are a permission and an acceptance
  of their own.

## Azure equivalent

| Azure | AWS | Notes |
|-------|-----|-------|
| [Private Link service](https://learn.microsoft.com/azure/private-link/private-link-service-overview) | Endpoint service (AWS PrivateLink) | `vpc_endpoint_services`. |
| Standard Load Balancer frontend behind the service | Network Load Balancer or Gateway Load Balancer | An Azure service is tied to a frontend IP configuration, and an endpoint service to the whole load balancer. |
| Visibility (which subscriptions can find the service) | Allowed principals | `allowed_principals`. |
| Auto-approval and manual approval of connections | Acceptance setting and endpoint connection requests | `acceptance_required` and `accepted_connections`. Azure approves by subscription, and AWS has one setting for the whole service. |
| Private Link service alias | Service name (`com.amazonaws.vpce.<region>.vpce-svc-...`) | `service_names`. |
| Private endpoint | Interface endpoint | Not in this module: [terraform-aws-vpc-endpoint](https://github.com/libre-devops/terraform-aws-vpc-endpoint). |
| TCP proxy protocol v2 on the service | Proxy protocol v2 on the target group | Not in this module: [terraform-aws-lb](https://github.com/libre-devops/terraform-aws-lb). |
| None | Private DNS name with domain verification | In Azure the consumer names the endpoint in a private DNS zone of its own. |
| [Private Link service Direct Connect](https://learn.microsoft.com/azure/private-link/configure-private-link-service-direct-connect) (preview) | Resource gateway and resource configuration | Not in this module. |

Libre DevOps Azure module: [terraform-azurerm-private-link-service](https://github.com/libre-devops/terraform-azurerm-private-link-service).

## Usage

```hcl
module "vpc_endpoint_service" {
  source  = "libre-devops/vpc-endpoint-service/aws"
  version = "~> 6.0"

  tags = module.tags.tags

  vpc_endpoint_services = {
    "vpce-svc-ldo-euw2-prd-001" = {
      network_load_balancer_arns = [module.lb.arns[local.nlb_name]]
      allowed_principals         = ["arn:aws:iam::111122223333:root"]
    }
  }

  accepted_connections = {
    consumer = {
      vpc_endpoint_service = "vpce-svc-ldo-euw2-prd-001"
      vpc_endpoint_id      = module.vpc_endpoint.ids["vpce-ldo-euw2-prd-orders"]
    }
  }
}

# The consumer's side, in the same configuration or in another account.
module "vpc_endpoint" {
  source  = "libre-devops/vpc-endpoint/aws"
  version = "~> 6.0"

  vpc_endpoints = {
    "vpce-ldo-euw2-prd-orders" = {
      vpc_id             = module.vpc.ids[local.vpc_name]
      service_name       = module.vpc_endpoint_service.service_names["vpce-svc-ldo-euw2-prd-001"]
      subnet_ids         = module.vpc.subnet_ids_by_route_table["${local.vpc_name}/private"]
      security_group_ids = [module.security_group.ids[local.group_name]]
    }
  }
}
```

## Examples

- [`examples/minimal`](./examples/minimal) - a service on an internal Network Load Balancer, with the
  defaults: nobody is allowed yet.
- [`examples/complete`](./examples/complete) - a service in one VPC and its consumer in another, with the
  connection accepted in the same apply.

Both are billed by the hour while they exist.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the endpoint services this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a service comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `endpoint_service_requires_acceptance` | `aws_vpc_endpoint_service` | Set `acceptance_required` to true. |
| `endpoint_service_names_its_principals` | `aws_vpc_endpoint_service` | No `*` in `allowed_principals`. |
| `endpoint_service_has_a_name` | `aws_vpc_endpoint_service` | Set a `Name` tag: a service has no other name than its id. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-aws` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform policies and
their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy
recipes mirror the action; `just e2e` applies an example then always destroys it, defaulting to
`minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.
