# Both sides in one configuration, with nothing known until apply: the load balancer, the topic, the
# service, the consumer's endpoint that takes the service's name, and the acceptance that takes the
# endpoint's id. Were an output of the service to depend on the accepter, this would be a cycle and
# Terraform would refuse it. The providers are declared here so that the mocked ones are passed down.
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0, < 7.0.0"
    }

    time = {
      source  = "hashicorp/time"
      version = ">= 0.9.0, < 1.0.0"
    }
  }
}

resource "aws_lb" "this" {
  name               = "nlb-ldo-euw2-tst-001"
  load_balancer_type = "network"
  internal           = true
  subnets            = ["subnet-0123456789abcdef0"]
}

resource "aws_sns_topic" "this" {
  name              = "sns-ldo-euw2-tst-001"
  kms_master_key_id = "alias/kms-ldo-euw2-tst-001"
}

module "vpc_endpoint_service" {
  source = "../../"

  vpc_endpoint_services = {
    "vpce-svc-ldo-euw2-tst-001" = {
      network_load_balancer_arns = [aws_lb.this.arn]
      allowed_principals         = ["arn:aws:iam::111122223333:root"]
      private_dns_name           = "api.example.com"
      notifications              = { operations = { connection_notification_arn = aws_sns_topic.this.arn } }
    }
  }

  accepted_connections = {
    consumer = {
      vpc_endpoint_service = "vpce-svc-ldo-euw2-tst-001"
      vpc_endpoint_id      = aws_vpc_endpoint.this.id
    }
  }
}

resource "aws_vpc_endpoint" "this" {
  vpc_id             = "vpc-0123456789abcdef0"
  vpc_endpoint_type  = "Interface"
  service_name       = module.vpc_endpoint_service.service_names["vpce-svc-ldo-euw2-tst-001"]
  subnet_ids         = ["subnet-0123456789abcdef0"]
  security_group_ids = ["sg-0123456789abcdef0"]
}

# A for_each needs its keys at plan, and these are known then even though the record is not.
resource "aws_route53_record" "this" {
  for_each = module.vpc_endpoint_service.private_dns_verification_records

  zone_id = "Z0123456789ABCDEFGHIJ"
  name    = each.value.name
  type    = each.value.type
  ttl     = each.value.ttl
  records = each.value.records
}

output "accepted_connections" {
  description = "The module's accepted_connections output."
  value       = module.vpc_endpoint_service.accepted_connections
}

output "consumer_endpoint" {
  description = "The consumer's endpoint."
  value       = aws_vpc_endpoint.this
}

output "records" {
  description = "The DNS records made from the module's private_dns_verification_records output."
  value       = aws_route53_record.this
}

output "vpc_endpoint_services" {
  description = "The module's vpc_endpoint_services output."
  value       = module.vpc_endpoint_service.vpc_endpoint_services
}
