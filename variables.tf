variable "accepted_connections" {
  description = <<-EOT
    Connections to accept, keyed by a label of your own. vpc_endpoint_id is the consumer's endpoint, by
    reference, or by its id when it is in another account. The service is exactly one of these:
    - vpc_endpoint_service, the key of one of vpc_endpoint_services.
    - vpc_endpoint_service_id, the id of a service made elsewhere.

    It is a variable of its own so that one configuration can hold both sides: the consumer's endpoint
    takes its service_name from this module, and its id comes back here.

    accept_delay is how long to wait before the accept, as a number and ms, s, m or h. AWS refuses an
    endpoint that it is still provisioning, and the provider then waits 20 minutes for nothing. "0s"
    is no wait, for an endpoint that was made some minutes ago.
  EOT
  type = map(object({
    vpc_endpoint_service    = optional(string)
    vpc_endpoint_service_id = optional(string)
    vpc_endpoint_id         = string
    accept_delay            = optional(string, "120s")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for connection in values(var.accepted_connections) : (connection.vpc_endpoint_service != null) != (connection.vpc_endpoint_service_id != null)])
    error_message = "Each accepted connection needs exactly one of vpc_endpoint_service, the key of a service made here, and vpc_endpoint_service_id, the id of one made elsewhere."
  }

  validation {
    condition     = alltrue([for connection in values(var.accepted_connections) : connection.vpc_endpoint_service == null ? true : contains(keys(var.vpc_endpoint_services), connection.vpc_endpoint_service)])
    error_message = "The vpc_endpoint_service of an accepted connection must be the key of one of vpc_endpoint_services. For a service made elsewhere, give its id in vpc_endpoint_service_id."
  }

  validation {
    condition     = alltrue([for connection in values(var.accepted_connections) : connection.vpc_endpoint_service_id == null ? true : can(regex("^vpce-svc-[0-9a-f]+$", connection.vpc_endpoint_service_id))])
    error_message = "vpc_endpoint_service_id must be the id of an endpoint service, such as vpce-svc-0123456789abcdef0."
  }

  validation {
    condition     = alltrue([for connection in values(var.accepted_connections) : can(regex("^vpce-[0-9a-f]+$", connection.vpc_endpoint_id))])
    error_message = "vpc_endpoint_id must be the id of a VPC endpoint, such as vpce-0123456789abcdef0."
  }

  validation {
    condition     = alltrue([for connection in values(var.accepted_connections) : can(regex("^[0-9]+(\\.[0-9]+)?(ms|s|m|h)$", connection.accept_delay))])
    error_message = "accept_delay must be a number and a unit of ms, s, m or h, such as 120s or 2m. Use 0s for no wait."
  }
}

variable "region" {
  description = "Region to create the endpoint services in, which has to be the Region of their load balancers. Unset means the provider's region."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags to apply to the endpoint services. Each one also gets a Name tag, which is its own name. Nothing else that this module makes takes tags."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "vpc_endpoint_services" {
  description = <<-EOT
    Endpoint services to create, keyed by name, which becomes the Name tag. Each one takes the ARNs of
    its load balancers, by reference, in exactly one of these:
    - network_load_balancer_arns, for consumers with an interface endpoint. A Network Load Balancer is
      in one endpoint service only.
    - gateway_load_balancer_arns, for consumers with a Gateway Load Balancer endpoint.

    Secure defaults, each of which can be changed for a service:
    - acceptance_required = true, so a connection carries nothing until it is accepted, in
      accepted_connections or by hand. False accepts every connection by itself.
    - allowed_principals = [], so nobody can connect until somebody is named.

    PRINCIPALS: an account (arn:aws:iam::111122223333:root, which is every principal in it), a role
    (arn:aws:iam::111122223333:role/name) or a user (arn:aws:iam::111122223333:user/name). An ARN with a
    path in it is not taken. "*" is every principal of every account. The list is the whole of it: a
    principal that was added some other way is taken off at the next apply.

    PRIVATE DNS: private_dns_name is a name of your own, in lowercase, that consumers can reach the
    service by. Your domain's public DNS has to hold the record in the private_dns_verification_records
    output first. Once it does, verify_private_dns = true starts the check, and wait_for_verification =
    true makes the apply wait for its result. Only a service on Network Load Balancers takes one.

    NOTIFICATIONS: notifications is a map keyed by a name of your own with no slash in it.
    connection_notification_arn is an SNS topic whose policy lets vpce.amazonaws.com publish to it.
    connection_events is all four events unless given: Connect, Accept, Reject and Delete.

    supported_ip_address_types is ipv4, ipv6 or both. supported_regions is every Region that consumers
    may connect from, the service's own one included. Both are left to AWS unless given. tags are added
    to the module's tags. timeouts sets the timeouts of a service and verification_timeouts that of the
    DNS check; each key left unset uses the provider's default.
  EOT
  type = map(object({
    network_load_balancer_arns = optional(set(string), [])
    gateway_load_balancer_arns = optional(set(string), [])

    acceptance_required = optional(bool, true)
    allowed_principals  = optional(set(string), [])

    private_dns_name      = optional(string)
    verify_private_dns    = optional(bool, false)
    wait_for_verification = optional(bool)

    supported_ip_address_types = optional(set(string))
    supported_regions          = optional(set(string))

    notifications = optional(map(object({
      connection_notification_arn = string
      connection_events           = optional(set(string), ["Accept", "Connect", "Delete", "Reject"])
    })), {})

    tags = optional(map(string), {})

    timeouts = optional(object({
      create = optional(string)
      update = optional(string)
      delete = optional(string)
    }), {})
    verification_timeouts = optional(object({
      create = optional(string)
    }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue(flatten([
      for name, service in var.vpc_endpoint_services : [for key in concat([name], keys(service.notifications)) : key != "" && !strcontains(key, "/")]
    ]))
    error_message = "The name of a service or a notification must not be empty or have a slash in it."
  }

  validation {
    condition     = alltrue([for service in values(var.vpc_endpoint_services) : (length(service.network_load_balancer_arns) > 0) != (length(service.gateway_load_balancer_arns) > 0)])
    error_message = "Each service needs at least one load balancer, in network_load_balancer_arns or in gateway_load_balancer_arns, and not in both."
  }

  validation {
    condition     = alltrue(flatten([for service in values(var.vpc_endpoint_services) : [for arn in service.network_load_balancer_arns : can(regex("^arn:[a-z0-9-]+:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/net/[^/]+/[^/]+$", arn))]]))
    error_message = "network_load_balancer_arns must be ARNs of Network Load Balancers, which have loadbalancer/net/ in them. An Application Load Balancer cannot be behind an endpoint service: put a Network Load Balancer in front of it."
  }

  validation {
    condition     = alltrue(flatten([for service in values(var.vpc_endpoint_services) : [for arn in service.gateway_load_balancer_arns : can(regex("^arn:[a-z0-9-]+:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/gwy/[^/]+/[^/]+$", arn))]]))
    error_message = "gateway_load_balancer_arns must be ARNs of Gateway Load Balancers, which have loadbalancer/gwy/ in them."
  }

  validation {
    condition = (
      length(distinct(flatten([for service in values(var.vpc_endpoint_services) : tolist(service.network_load_balancer_arns)]))) ==
      length(flatten([for service in values(var.vpc_endpoint_services) : tolist(service.network_load_balancer_arns)]))
    )
    error_message = "A Network Load Balancer can be in one endpoint service only, and two of these services have the same one."
  }

  validation {
    condition     = alltrue(flatten([for service in values(var.vpc_endpoint_services) : [for principal in service.allowed_principals : can(regex("^(\\*|arn:[a-z0-9-]+:iam::[0-9]{12}:(root|(role|user)/[\\w+=,.@-]+))$", principal))]]))
    error_message = "allowed_principals takes the ARN of an account (arn:aws:iam::111122223333:root), a role (arn:aws:iam::111122223333:role/name) or a user (arn:aws:iam::111122223333:user/name), or \"*\" for everybody. An ARN with a path in it is not taken."
  }

  validation {
    condition     = alltrue([for service in values(var.vpc_endpoint_services) : service.private_dns_name == null ? true : length(service.private_dns_name) <= 255 && can(regex("^(\\*\\.)?([a-z0-9_-]{1,63}\\.)+[a-z0-9-]{1,63}$", service.private_dns_name))])
    error_message = "private_dns_name must be a domain name in lowercase with at least one dot and none at the end, such as api.example.com or *.example.com."
  }

  validation {
    condition     = alltrue([for service in values(var.vpc_endpoint_services) : service.private_dns_name == null || length(service.gateway_load_balancer_arns) == 0])
    error_message = "A service on Gateway Load Balancers takes no private_dns_name."
  }

  validation {
    condition     = alltrue([for service in values(var.vpc_endpoint_services) : !service.verify_private_dns || service.private_dns_name != null])
    error_message = "verify_private_dns = true needs a private_dns_name to verify."
  }

  validation {
    condition     = alltrue([for service in values(var.vpc_endpoint_services) : service.wait_for_verification == null ? true : !service.wait_for_verification || service.verify_private_dns])
    error_message = "wait_for_verification = true needs verify_private_dns = true, which starts the verification."
  }

  validation {
    condition     = alltrue([for service in values(var.vpc_endpoint_services) : service.supported_ip_address_types == null ? true : length(service.supported_ip_address_types) > 0 && length(setsubtract(service.supported_ip_address_types, ["ipv4", "ipv6"])) == 0])
    error_message = "supported_ip_address_types must be ipv4, ipv6 or both. Leave it out for AWS's own choice."
  }

  validation {
    condition     = alltrue([for service in values(var.vpc_endpoint_services) : service.supported_regions == null ? true : length(service.supported_regions) > 0 && alltrue([for region in service.supported_regions : can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", region))])])
    error_message = "supported_regions must be codes of Regions, such as eu-west-2, with at least one among them. Leave it out for the service's own Region."
  }

  validation {
    condition     = alltrue(flatten([for service in values(var.vpc_endpoint_services) : [for notification in values(service.notifications) : can(regex("^arn:[a-z0-9-]+:sns:[a-z0-9-]+:[0-9]{12}:.+$", notification.connection_notification_arn))]]))
    error_message = "connection_notification_arn must be the ARN of an Amazon SNS topic, such as arn:aws:sns:eu-west-2:111122223333:topic."
  }

  validation {
    condition     = alltrue(flatten([for service in values(var.vpc_endpoint_services) : [for notification in values(service.notifications) : length(notification.connection_events) > 0 && length(setsubtract(notification.connection_events, ["Accept", "Connect", "Delete", "Reject"])) == 0]]))
    error_message = "connection_events must be one or more of Connect, Accept, Reject and Delete, written like that."
  }
}
