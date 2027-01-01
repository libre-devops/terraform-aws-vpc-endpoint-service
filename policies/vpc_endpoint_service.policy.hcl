# The secure defaults of this module's endpoint services. In an HCP Terraform or Terraform Enterprise policy set they
# check every aws_vpc_endpoint_service in a plan, whichever module or resource block it comes from.
policy {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0, < 7.0.0"
    }
  }
}

resource_policy "aws_vpc_endpoint_service" "endpoint_service_requires_acceptance" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.acceptance_required == true
    error_message = "Set acceptance_required to true, so that a connection carries nothing until you accept it. Ignore this when allowed_principals names only accounts you trust."
  }
}

resource_policy "aws_vpc_endpoint_service" "endpoint_service_names_its_principals" {
  enforcement_level = "advisory"

  enforce {
    # Left out, the service lets nobody connect.
    condition     = attrs.allowed_principals != null ? core::contains(attrs.allowed_principals, "*") == false : true
    error_message = "Name accounts, roles or users in allowed_principals instead of \"*\", so that not every AWS account can ask to connect."
  }
}

resource_policy "aws_vpc_endpoint_service" "endpoint_service_has_a_name" {
  enforcement_level = "advisory"

  enforce {
    condition     = core::try(attrs.tags["Name"] != null && attrs.tags["Name"] != "", false)
    error_message = "Set a Name tag, because an endpoint service has no other name than its id."
  }
}
