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
