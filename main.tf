# Endpoint services keyed by name: the provider side of AWS PrivateLink. A service made from its load
# balancers lets nobody connect until a principal is named, and carries no traffic for a connection
# until it is accepted. Each default can be changed for a service.

locals {
  notifications = merge([
    for service_name, service in var.vpc_endpoint_services : {
      for name, notification in service.notifications : "${service_name}/${name}" => merge(notification, { service = service_name })
    }
  ]...)
}

resource "aws_vpc_endpoint_service" "this" {
  for_each = var.vpc_endpoint_services

  region = var.region
  tags   = merge(var.tags, { Name = each.key }, each.value.tags)

  network_load_balancer_arns = length(each.value.network_load_balancer_arns) > 0 ? each.value.network_load_balancer_arns : null
  gateway_load_balancer_arns = length(each.value.gateway_load_balancer_arns) > 0 ? each.value.gateway_load_balancer_arns : null

  # An empty list is sent as it is. The provider takes null to mean the principals that are there already,
  # so the last one could never be taken off.
  acceptance_required = each.value.acceptance_required
  allowed_principals  = each.value.allowed_principals

  private_dns_name           = each.value.private_dns_name
  supported_ip_address_types = each.value.supported_ip_address_types
  supported_regions          = each.value.supported_regions

  timeouts {
    create = each.value.timeouts.create
    update = each.value.timeouts.update
    delete = each.value.timeouts.delete
  }
}

resource "aws_vpc_endpoint_service_private_dns_verification" "this" {
  for_each = { for name, service in var.vpc_endpoint_services : name => service if service.verify_private_dns }

  region = var.region

  service_id            = aws_vpc_endpoint_service.this[each.key].id
  wait_for_verification = each.value.wait_for_verification

  timeouts {
    create = each.value.verification_timeouts.create
  }

  # Another name has to be verified as well, and the id of the service stays the same.
  lifecycle {
    replace_triggered_by = [aws_vpc_endpoint_service.this[each.key].private_dns_name]
  }
}

resource "aws_vpc_endpoint_connection_notification" "this" {
  for_each = local.notifications

  region = var.region

  vpc_endpoint_service_id     = aws_vpc_endpoint_service.this[each.value.service].id
  connection_notification_arn = each.value.connection_notification_arn
  connection_events           = each.value.connection_events
}

# Nothing that a consumer reads from this module depends on this resource, so the consumer's endpoint can
# take its service name from here and hand its id back in the same configuration.
# AWS refuses to accept an endpoint that it is still provisioning, and the provider does not see the
# refusal: it waits 20 minutes for a connection that nobody accepted. So each accept waits first, which
# is what saves an endpoint made in the same apply. An accept_delay of "0s" is no wait.
resource "time_sleep" "before_accept" {
  for_each = var.accepted_connections

  create_duration = each.value.accept_delay

  triggers = {
    vpc_endpoint_id = each.value.vpc_endpoint_id
  }
}

resource "aws_vpc_endpoint_connection_accepter" "this" {
  for_each = var.accepted_connections

  region = var.region

  vpc_endpoint_service_id = each.value.vpc_endpoint_service != null ? aws_vpc_endpoint_service.this[each.value.vpc_endpoint_service].id : each.value.vpc_endpoint_service_id
  vpc_endpoint_id         = time_sleep.before_accept[each.key].triggers["vpc_endpoint_id"]
}
