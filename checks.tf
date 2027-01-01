# check blocks run after every plan and apply and emit a warning (without blocking) when an
# invariant is violated. They are the place to enforce module-wide consistency.

# The module does nothing without an endpoint service, or a connection to one made elsewhere.
check "has_vpc_endpoint_services" {
  assert {
    condition     = length(var.vpc_endpoint_services) + length(var.accepted_connections) > 0
    error_message = "No vpc_endpoint_services and no accepted_connections were supplied, so this module creates nothing."
  }
}

# With it off, naming a principal is the same as letting it in.
check "acceptance_is_required" {
  assert {
    condition     = alltrue([for service in values(var.vpc_endpoint_services) : service.acceptance_required])
    error_message = "A service has acceptance_required = false, so every connection from an allowed principal is accepted by itself. Fine when allowed_principals names only accounts you trust."
  }
}

# The name of the service is then all it takes to ask for a connection.
check "principals_are_named" {
  assert {
    condition     = alltrue([for service in values(var.vpc_endpoint_services) : !contains(service.allowed_principals, "*")])
    error_message = "A service has \"*\" in allowed_principals, so any AWS account can ask to connect to it. Name the accounts, roles or users that should."
  }
}

# Both of the above at once. An internal load balancer does not help: this is a way to it from outside.
check "open_to_everyone" {
  assert {
    condition     = alltrue([for service in values(var.vpc_endpoint_services) : service.acceptance_required || !contains(service.allowed_principals, "*")])
    error_message = "A service has \"*\" in allowed_principals and acceptance_required = false, so any AWS account can connect to it with no approval, and its load balancer is public."
  }
}
