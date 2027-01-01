output "availability_zones" {
  description = "Map of endpoint service name to the Availability Zones it is in."
  value       = module.vpc_endpoint_service.availability_zones
}

output "connection_states" {
  description = "Map of accepted connection to the state of its endpoint."
  value       = { for label, connection in module.vpc_endpoint_service.accepted_connections : label => connection.vpc_endpoint_state }
}

output "consumer_dns_names" {
  description = "Map of the consumer's endpoint to the name that the service answers on in the consumer's VPC."
  value       = module.vpc_endpoint.dns_names
}

output "ids" {
  description = "Map of endpoint service name to id."
  value       = module.vpc_endpoint_service.ids
}

output "service_names" {
  description = "Map of endpoint service name to the name consumers connect to."
  value       = module.vpc_endpoint_service.service_names
}
