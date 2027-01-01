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
