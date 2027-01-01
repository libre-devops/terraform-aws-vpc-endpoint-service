terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    # This module needs 6.0.0, the vpc module 6.56.0 and the lb module 6.61.0.
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.61.0, < 7.0.0"
    }
  }

  # The bucket, region and key come from init (-backend-config). The lock is a file beside the state.
  backend "s3" {
    use_lockfile = true
  }
}
