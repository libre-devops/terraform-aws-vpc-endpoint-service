terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    # The region argument, which every resource here sets, arrived in 6.0.0.
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0, < 7.0.0"
    }
  }
}
