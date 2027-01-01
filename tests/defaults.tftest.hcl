# Plan-time tests for the module. The aws provider is mocked, so no credentials and no cloud calls
# are needed:
#   terraform init -backend=false && terraform test

mock_provider "aws" {
  # Names, ids and ARNs in the right format, because the provider and the module look at them.
  mock_resource "aws_vpc_endpoint_service" {
    defaults = {
      id                      = "vpce-svc-0123456789abcdef0"
      arn                     = "arn:aws:ec2:eu-west-2:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0"
      service_name            = "com.amazonaws.vpce.eu-west-2.vpce-svc-0123456789abcdef0"
      state                   = "Available"
      availability_zones      = ["eu-west-2a", "eu-west-2b"]
      base_endpoint_dns_names = ["vpce-svc-0123456789abcdef0.eu-west-2.vpce.amazonaws.com"]

      private_dns_name_configuration = [{
        name  = "_6e86v84tqgqubxbwii1m"
        state = "pendingVerification"
        type  = "TXT"
        value = "vpce:l6p0ERxlTt45jevFwOCp"
      }]
    }
  }

  mock_resource "aws_vpc_endpoint" {
    defaults = {
      id = "vpce-0123456789abcdef0"
    }
  }

  mock_resource "aws_lb" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"
    }
  }

  mock_resource "aws_sns_topic" {
    defaults = {
      arn = "arn:aws:sns:eu-west-2:111122223333:sns-ldo-euw2-tst-001"
    }
  }
}

# Mocked so that a test does not sit through the wait before an accept.
mock_provider "time" {}

variables {
  vpc_endpoint_services = {
    "vpce-svc-ldo-euw2-tst-001" = {
      network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
    }
  }
}

# What the module builds from the required inputs only.
run "secure_defaults" {
  command = plan

  assert {
    condition     = aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].acceptance_required == true
    error_message = "A connection should wait until it is accepted."
  }

  assert {
    condition     = aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].allowed_principals != null && length(aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].allowed_principals) == 0
    error_message = "Nobody should be allowed, and the empty list should be sent, or principals that are there already would stay."
  }

  assert {
    condition     = aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].network_load_balancer_arns == toset(["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]) && aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].gateway_load_balancer_arns == null
    error_message = "The service should have its Network Load Balancer, and no list of Gateway Load Balancers."
  }

  assert {
    condition     = aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].tags == tomap({ Name = "vpce-svc-ldo-euw2-tst-001" })
    error_message = "The key should be the Name tag."
  }

  assert {
    condition     = length(aws_vpc_endpoint_service_private_dns_verification.this) + length(aws_vpc_endpoint_connection_notification.this) + length(aws_vpc_endpoint_connection_accepter.this) == 0
    error_message = "Nothing should be verified, notified or accepted unless it is asked for."
  }

  assert {
    condition     = length(output.private_dns_verification_records) == 0 && length(output.private_dns_name_configurations) == 0
    error_message = "A service without a private DNS name should have no record to publish."
  }
}

run "region_tags_and_timeouts_pass_through" {
  command = plan

  variables {
    region = "eu-west-1"
    tags   = { Environment = "tst", Owner = "platform" }
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw1-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/net/nlb-ldo-euw1-tst-001/0123456789abcdef"]
        private_dns_name           = "api.example.com"
        verify_private_dns         = true
        notifications              = { operations = { connection_notification_arn = "arn:aws:sns:eu-west-1:111122223333:sns-ldo-euw1-tst-001" } }
        tags                       = { Owner = "network" }
        timeouts                   = { create = "15m", update = "16m", delete = "17m" }
        verification_timeouts      = { create = "45m" }
      }
    }
    accepted_connections = {
      consumer = { vpc_endpoint_service = "vpce-svc-ldo-euw1-tst-001", vpc_endpoint_id = "vpce-0123456789abcdef0" }
    }
  }

  assert {
    condition = alltrue([
      aws_vpc_endpoint_service.this["vpce-svc-ldo-euw1-tst-001"].region == "eu-west-1",
      aws_vpc_endpoint_service_private_dns_verification.this["vpce-svc-ldo-euw1-tst-001"].region == "eu-west-1",
      aws_vpc_endpoint_connection_notification.this["vpce-svc-ldo-euw1-tst-001/operations"].region == "eu-west-1",
      aws_vpc_endpoint_connection_accepter.this["consumer"].region == "eu-west-1",
    ])
    error_message = "Everything should be in the region that was given."
  }

  assert {
    condition     = aws_vpc_endpoint_service.this["vpce-svc-ldo-euw1-tst-001"].tags == tomap({ Environment = "tst", Name = "vpce-svc-ldo-euw1-tst-001", Owner = "network" })
    error_message = "The module's tags, the Name tag and the service's own tags should be merged, the service's winning."
  }

  assert {
    condition     = aws_vpc_endpoint_service.this["vpce-svc-ldo-euw1-tst-001"].timeouts.create == "15m" && aws_vpc_endpoint_service.this["vpce-svc-ldo-euw1-tst-001"].timeouts.update == "16m" && aws_vpc_endpoint_service.this["vpce-svc-ldo-euw1-tst-001"].timeouts.delete == "17m"
    error_message = "The timeouts of the service should pass through."
  }

  assert {
    condition     = aws_vpc_endpoint_service_private_dns_verification.this["vpce-svc-ldo-euw1-tst-001"].timeouts.create == "45m"
    error_message = "The timeout of the verification should pass through."
  }
}

run "principals_address_types_and_regions_pass_through" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        allowed_principals         = ["arn:aws:iam::111122223333:root", "arn:aws:iam::444455556666:role/consumer", "arn:aws:iam::444455556666:user/operator"]
        supported_ip_address_types = ["ipv4", "ipv6"]
        supported_regions          = ["eu-west-1", "eu-west-2"]
      }
    }
  }

  assert {
    condition     = aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].allowed_principals == toset(["arn:aws:iam::111122223333:root", "arn:aws:iam::444455556666:role/consumer", "arn:aws:iam::444455556666:user/operator"])
    error_message = "An account, a role and a user should all be allowed."
  }

  assert {
    condition     = aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].supported_ip_address_types == toset(["ipv4", "ipv6"]) && aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].supported_regions == toset(["eu-west-1", "eu-west-2"])
    error_message = "The address types and the Regions should pass through."
  }
}

run "service_on_gateway_load_balancers" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        gateway_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/gwy/gwlb-ldo-euw2-tst-001/0123456789abcdef"]
      }
    }
  }

  assert {
    condition     = aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].gateway_load_balancer_arns == toset(["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/gwy/gwlb-ldo-euw2-tst-001/0123456789abcdef"]) && aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].network_load_balancer_arns == null
    error_message = "The service should have its Gateway Load Balancer, and no list of Network Load Balancers."
  }
}

run "private_dns_is_verified_only_when_asked" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        private_dns_name           = "api.example.com"
      }
      "vpce-svc-ldo-euw2-tst-002" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-002/0123456789abcdef"]
        private_dns_name           = "shop.example.com"
        verify_private_dns         = true
        wait_for_verification      = true
      }
    }
  }

  assert {
    condition     = aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].private_dns_name == "api.example.com"
    error_message = "The private DNS name should pass through."
  }

  assert {
    condition     = toset(keys(aws_vpc_endpoint_service_private_dns_verification.this)) == toset(["vpce-svc-ldo-euw2-tst-002"]) && aws_vpc_endpoint_service_private_dns_verification.this["vpce-svc-ldo-euw2-tst-002"].wait_for_verification == true
    error_message = "Only the service with verify_private_dns should be verified, and wait_for_verification should pass through."
  }
}

# An apply, because AWS makes up the name and the value of the record.
run "verification_records_fit_a_public_zone" {
  command = apply

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        private_dns_name           = "api.example.com"
      }
      "vpce-svc-ldo-euw2-tst-002" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-002/0123456789abcdef"]
        private_dns_name           = "*.example.com"
      }
      "vpce-svc-ldo-euw2-tst-003" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-003/0123456789abcdef"]
      }
    }
  }

  assert {
    condition     = toset(keys(output.private_dns_verification_records)) == toset(["vpce-svc-ldo-euw2-tst-001", "vpce-svc-ldo-euw2-tst-002"])
    error_message = "Only a service with a private DNS name should have a record."
  }

  assert {
    condition     = output.private_dns_verification_records["vpce-svc-ldo-euw2-tst-001"].name == "_6e86v84tqgqubxbwii1m.api.example.com"
    error_message = "The record should have its full name, under the private DNS name."
  }

  assert {
    condition     = output.private_dns_verification_records["vpce-svc-ldo-euw2-tst-002"].name == "_6e86v84tqgqubxbwii1m.example.com"
    error_message = "The record of a wildcard should be under the domain, without the asterisk."
  }

  assert {
    condition     = output.private_dns_verification_records["vpce-svc-ldo-euw2-tst-001"].type == "TXT" && output.private_dns_verification_records["vpce-svc-ldo-euw2-tst-001"].ttl == 1800 && tolist(output.private_dns_verification_records["vpce-svc-ldo-euw2-tst-001"].records) == tolist(["vpce:l6p0ERxlTt45jevFwOCp"])
    error_message = "The record should be a TXT record with the value from AWS and a TTL of 1800."
  }

  assert {
    condition     = output.private_dns_name_configurations["vpce-svc-ldo-euw2-tst-001"].state == "pendingVerification"
    error_message = "The state of the verification should be in the outputs."
  }
}

run "outputs_are_keyed_by_service" {
  command = apply

  assert {
    condition     = output.service_names == { "vpce-svc-ldo-euw2-tst-001" = "com.amazonaws.vpce.eu-west-2.vpce-svc-0123456789abcdef0" } && output.ids == { "vpce-svc-ldo-euw2-tst-001" = "vpce-svc-0123456789abcdef0" }
    error_message = "service_names and ids should be keyed by the name of the service."
  }

  assert {
    condition     = output.arns["vpce-svc-ldo-euw2-tst-001"] == "arn:aws:ec2:eu-west-2:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0" && output.states["vpce-svc-ldo-euw2-tst-001"] == "Available"
    error_message = "arns and states should be keyed by the name of the service."
  }

  assert {
    condition     = output.availability_zones["vpce-svc-ldo-euw2-tst-001"] == toset(["eu-west-2a", "eu-west-2b"]) && output.base_endpoint_dns_names["vpce-svc-ldo-euw2-tst-001"] == toset(["vpce-svc-0123456789abcdef0.eu-west-2.vpce.amazonaws.com"])
    error_message = "availability_zones and base_endpoint_dns_names should be keyed by the name of the service."
  }

  assert {
    condition     = output.vpc_endpoint_services["vpce-svc-ldo-euw2-tst-001"].acceptance_required == true
    error_message = "The full resource should be in the outputs."
  }
}

run "notifications_take_every_event_unless_given" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        notifications = {
          operations = { connection_notification_arn = "arn:aws:sns:eu-west-2:111122223333:sns-ldo-euw2-tst-001" }
          requests   = { connection_notification_arn = "arn:aws:sns:eu-west-2:111122223333:sns-ldo-euw2-tst-002", connection_events = ["Connect"] }
        }
      }
    }
  }

  assert {
    condition     = aws_vpc_endpoint_connection_notification.this["vpce-svc-ldo-euw2-tst-001/operations"].connection_events == toset(["Accept", "Connect", "Delete", "Reject"])
    error_message = "A notification should be about every event unless told otherwise."
  }

  assert {
    condition     = aws_vpc_endpoint_connection_notification.this["vpce-svc-ldo-euw2-tst-001/requests"].connection_events == toset(["Connect"]) && aws_vpc_endpoint_connection_notification.this["vpce-svc-ldo-euw2-tst-001/requests"].connection_notification_arn == "arn:aws:sns:eu-west-2:111122223333:sns-ldo-euw2-tst-002"
    error_message = "The events and the topic should pass through."
  }
}

run "connections_are_accepted_by_key_and_by_id" {
  command = apply

  variables {
    accepted_connections = {
      consumer  = { vpc_endpoint_service = "vpce-svc-ldo-euw2-tst-001", vpc_endpoint_id = "vpce-0123456789abcdef0" }
      elsewhere = { vpc_endpoint_service_id = "vpce-svc-0fedcba9876543210", vpc_endpoint_id = "vpce-0fedcba9876543210" }
    }
  }

  assert {
    condition     = aws_vpc_endpoint_connection_accepter.this["consumer"].vpc_endpoint_service_id == aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].id && aws_vpc_endpoint_connection_accepter.this["consumer"].vpc_endpoint_id == "vpce-0123456789abcdef0"
    error_message = "A connection that names a service made here should be accepted on that service."
  }

  assert {
    condition     = aws_vpc_endpoint_connection_accepter.this["elsewhere"].vpc_endpoint_service_id == "vpce-svc-0fedcba9876543210"
    error_message = "A connection that gives the id of a service should be accepted on that one."
  }
}

run "an_accept_waits_two_minutes_unless_told_otherwise" {
  command = apply

  variables {
    accepted_connections = {
      consumer = { vpc_endpoint_service = "vpce-svc-ldo-euw2-tst-001", vpc_endpoint_id = "vpce-0123456789abcdef0" }
      old      = { vpc_endpoint_service = "vpce-svc-ldo-euw2-tst-001", vpc_endpoint_id = "vpce-0fedcba9876543210", accept_delay = "0s" }
    }
  }

  assert {
    condition     = time_sleep.before_accept["consumer"].create_duration == "120s"
    error_message = "An accept should wait two minutes by default, for an endpoint that AWS is still provisioning."
  }

  assert {
    condition     = time_sleep.before_accept["old"].create_duration == "0s"
    error_message = "accept_delay should be able to turn the wait off."
  }

  assert {
    condition     = aws_vpc_endpoint_connection_accepter.this["consumer"].vpc_endpoint_id == "vpce-0123456789abcdef0" && aws_vpc_endpoint_connection_accepter.this["old"].vpc_endpoint_id == "vpce-0fedcba9876543210"
    error_message = "The accepter should take the endpoint's id from the wait, so that it comes after it."
  }
}

run "connections_to_a_service_made_elsewhere_need_none_here" {
  command = plan

  variables {
    vpc_endpoint_services = {}
    accepted_connections = {
      elsewhere = { vpc_endpoint_service_id = "vpce-svc-0fedcba9876543210", vpc_endpoint_id = "vpce-0fedcba9876543210" }
    }
  }

  assert {
    condition     = length(aws_vpc_endpoint_connection_accepter.this) == 1
    error_message = "The connection should be accepted, with no warning that the module creates nothing."
  }
}

# The service, the consumer's endpoint and the acceptance in one configuration, with no cycle.
run "accept_loop_in_one_configuration" {
  command = apply

  module {
    source = "./tests/accept_loop"
  }

  assert {
    condition     = output.consumer_endpoint.service_name == output.vpc_endpoint_services["vpce-svc-ldo-euw2-tst-001"].service_name
    error_message = "The consumer's endpoint should take the name of the service."
  }

  assert {
    condition     = output.accepted_connections["consumer"].vpc_endpoint_id == output.consumer_endpoint.id && output.accepted_connections["consumer"].vpc_endpoint_service_id == output.vpc_endpoint_services["vpce-svc-ldo-euw2-tst-001"].id
    error_message = "The connection of that endpoint should be accepted on that service."
  }

  assert {
    condition     = output.records["vpce-svc-ldo-euw2-tst-001"].name == "_6e86v84tqgqubxbwii1m.api.example.com"
    error_message = "A record should take what the module says to publish, with its key known at plan."
  }
}

run "warns_when_there_are_no_services" {
  command = plan

  variables {
    vpc_endpoint_services = {}
  }

  expect_failures = [check.has_vpc_endpoint_services]
}

run "warns_when_acceptance_is_not_required" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        acceptance_required        = false
        allowed_principals         = ["arn:aws:iam::444455556666:root"]
      }
    }
  }

  assert {
    condition     = aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].acceptance_required == false
    error_message = "Acceptance should be off when it is turned off."
  }

  expect_failures = [check.acceptance_is_required]
}

run "warns_when_every_account_is_allowed" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        allowed_principals         = ["*"]
      }
    }
  }

  assert {
    condition     = aws_vpc_endpoint_service.this["vpce-svc-ldo-euw2-tst-001"].allowed_principals == toset(["*"])
    error_message = "Everybody should be allowed when that is asked for."
  }

  expect_failures = [check.principals_are_named]
}

run "warns_when_the_service_is_open_to_everyone" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        acceptance_required        = false
        allowed_principals         = ["*", "arn:aws:iam::444455556666:root"]
      }
    }
  }

  expect_failures = [check.acceptance_is_required, check.principals_are_named, check.open_to_everyone]
}

# One service with each half is not a service open to everyone.
run "two_halves_on_two_services_are_not_open_to_everyone" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        allowed_principals         = ["*"]
      }
      "vpce-svc-ldo-euw2-tst-002" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-002/0123456789abcdef"]
        acceptance_required        = false
      }
    }
  }

  expect_failures = [check.acceptance_is_required, check.principals_are_named]
}

run "refuses_a_slash_in_the_name_of_a_service" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce/svc" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_a_slash_in_the_name_of_a_notification" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        notifications              = { "all/events" = { connection_notification_arn = "arn:aws:sns:eu-west-2:111122223333:sns-ldo-euw2-tst-001" } }
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_a_service_without_a_load_balancer" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        acceptance_required = true
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_both_kinds_of_load_balancer" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        gateway_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/gwy/gwlb-ldo-euw2-tst-001/0123456789abcdef"]
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_an_application_load_balancer" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/app/alb-ldo-euw2-tst-001/0123456789abcdef"]
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_a_network_load_balancer_as_a_gateway_one" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        gateway_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_one_network_load_balancer_in_two_services" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
      }
      "vpce-svc-ldo-euw2-tst-002" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_an_account_id_as_a_principal" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        allowed_principals         = ["444455556666"]
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_an_organisation_as_a_principal" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        allowed_principals         = ["arn:aws:organizations::111122223333:organization/o-exampleorgid"]
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_a_principal_with_a_path" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        allowed_principals         = ["arn:aws:iam::444455556666:role/teams/consumer"]
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_a_private_dns_name_in_capitals" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        private_dns_name           = "API.example.com"
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_a_private_dns_name_on_gateway_load_balancers" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        gateway_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/gwy/gwlb-ldo-euw2-tst-001/0123456789abcdef"]
        private_dns_name           = "api.example.com"
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_to_verify_without_a_private_dns_name" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        verify_private_dns         = true
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_to_wait_for_a_verification_that_is_not_started" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        private_dns_name           = "api.example.com"
        wait_for_verification      = true
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_an_unknown_address_type" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        supported_ip_address_types = ["dualstack"]
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_an_availability_zone_as_a_region" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        supported_regions          = ["eu-west-2a"]
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_a_topic_that_is_not_an_arn" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        notifications              = { operations = { connection_notification_arn = "sns-ldo-euw2-tst-001" } }
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_an_unknown_event" {
  command = plan

  variables {
    vpc_endpoint_services = {
      "vpce-svc-ldo-euw2-tst-001" = {
        network_load_balancer_arns = ["arn:aws:elasticloadbalancing:eu-west-2:111122223333:loadbalancer/net/nlb-ldo-euw2-tst-001/0123456789abcdef"]
        notifications              = { operations = { connection_notification_arn = "arn:aws:sns:eu-west-2:111122223333:sns-ldo-euw2-tst-001", connection_events = ["Connected"] } }
      }
    }
  }

  expect_failures = [var.vpc_endpoint_services]
}

run "refuses_an_accepted_connection_without_a_service" {
  command = plan

  variables {
    accepted_connections = {
      consumer = { vpc_endpoint_id = "vpce-0123456789abcdef0" }
    }
  }

  expect_failures = [var.accepted_connections]
}

run "refuses_an_accepted_connection_with_two_services" {
  command = plan

  variables {
    accepted_connections = {
      consumer = { vpc_endpoint_service = "vpce-svc-ldo-euw2-tst-001", vpc_endpoint_service_id = "vpce-svc-0123456789abcdef0", vpc_endpoint_id = "vpce-0123456789abcdef0" }
    }
  }

  expect_failures = [var.accepted_connections]
}

run "refuses_an_accepted_connection_to_an_unknown_service" {
  command = plan

  variables {
    accepted_connections = {
      consumer = { vpc_endpoint_service = "vpce-svc-ldo-euw2-tst-009", vpc_endpoint_id = "vpce-0123456789abcdef0" }
    }
  }

  expect_failures = [var.accepted_connections]
}

run "refuses_a_malformed_service_id" {
  command = plan

  variables {
    accepted_connections = {
      consumer = { vpc_endpoint_service_id = "vpce-0123456789abcdef0", vpc_endpoint_id = "vpce-0123456789abcdef0" }
    }
  }

  expect_failures = [var.accepted_connections]
}

run "refuses_an_accept_delay_that_is_not_a_duration" {
  command = plan

  variables {
    accepted_connections = {
      consumer = { vpc_endpoint_service = "vpce-svc-ldo-euw2-tst-001", vpc_endpoint_id = "vpce-0123456789abcdef0", accept_delay = "2 minutes" }
    }
  }

  expect_failures = [var.accepted_connections]
}

run "refuses_a_service_id_as_an_endpoint" {
  command = plan

  variables {
    accepted_connections = {
      consumer = { vpc_endpoint_service = "vpce-svc-ldo-euw2-tst-001", vpc_endpoint_id = "vpce-svc-0123456789abcdef0" }
    }
  }

  expect_failures = [var.accepted_connections]
}
