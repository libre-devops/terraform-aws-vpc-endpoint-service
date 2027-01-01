output "ids" {
  description = "Map of endpoint service name to id."
  value       = module.vpc_endpoint_service.ids
}

output "service_names" {
  description = "Map of endpoint service name to the name consumers connect to."
  value       = module.vpc_endpoint_service.service_names
}
