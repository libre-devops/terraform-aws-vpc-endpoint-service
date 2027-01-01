terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    # This module needs 6.0.0, and the vpc-endpoint module 6.71.0, the most of those used here.
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.71.0, < 7.0.0"
    }
  }

  # The bucket, region and key come from init (-backend-config). The lock is a file beside the state.
  backend "s3" {
    use_lockfile = true
  }
}
