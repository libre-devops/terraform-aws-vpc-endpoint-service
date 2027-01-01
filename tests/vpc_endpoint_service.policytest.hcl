policytest {
  targets = ["vpc_endpoint_service.policy.hcl"]
}

# What the module builds when only the required inputs are given.
resource "aws_vpc_endpoint_service" "module_defaults" {
  attrs = {
    acceptance_required = true
    allowed_principals  = []
    tags                = { Name = "vpce-svc-ldo-euw2-prd-001" }
  }
}

resource "aws_vpc_endpoint_service" "named_principals" {
  attrs = {
    acceptance_required = true
    allowed_principals  = ["arn:aws:iam::111122223333:root", "arn:aws:iam::444455556666:role/consumer"]
    tags                = { Name = "vpce-svc-ldo-euw2-prd-001" }
  }
}

# Without a list AWS lets nobody connect.
resource "aws_vpc_endpoint_service" "principals_null" {
  attrs = {
    acceptance_required = true
    allowed_principals  = null
    tags                = { Name = "vpce-svc-ldo-euw2-prd-001" }
  }
}

resource "aws_vpc_endpoint_service" "acceptance_off" {
  expect_failure = true
  attrs = {
    acceptance_required = false
    allowed_principals  = []
    tags                = { Name = "vpce-svc-ldo-euw2-prd-001" }
  }
}

resource "aws_vpc_endpoint_service" "every_account" {
  expect_failure = true
  attrs = {
    acceptance_required = true
    allowed_principals  = ["*"]
    tags                = { Name = "vpce-svc-ldo-euw2-prd-001" }
  }
}

resource "aws_vpc_endpoint_service" "every_account_beside_a_named_one" {
  expect_failure = true
  attrs = {
    acceptance_required = true
    allowed_principals  = ["arn:aws:iam::111122223333:root", "*"]
    tags                = { Name = "vpce-svc-ldo-euw2-prd-001" }
  }
}

resource "aws_vpc_endpoint_service" "no_tags" {
  expect_failure = true
  attrs = {
    acceptance_required = true
    allowed_principals  = []
    tags                = null
  }
}

resource "aws_vpc_endpoint_service" "no_name_among_the_tags" {
  expect_failure = true
  attrs = {
    acceptance_required = true
    allowed_principals  = []
    tags                = { Environment = "prd" }
  }
}

resource "aws_vpc_endpoint_service" "empty_name" {
  expect_failure = true
  attrs = {
    acceptance_required = true
    allowed_principals  = []
    tags                = { Name = "" }
  }
}
