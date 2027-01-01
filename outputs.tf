output "accepted_connections" {
  description = "Map of accepted connection label to the full accepter resource. Take an endpoint's id from here to wait until its connection is accepted."
  value       = aws_vpc_endpoint_connection_accepter.this
}

output "arns" {
  description = "Map of endpoint service name to ARN."
  value       = { for name, service in aws_vpc_endpoint_service.this : name => service.arn }
}

output "availability_zones" {
  description = "Map of endpoint service name to the Availability Zones it is in, which are those of its load balancers. A consumer's subnets have to be in some of them."
  value       = { for name, service in aws_vpc_endpoint_service.this : name => service.availability_zones }
}

output "base_endpoint_dns_names" {
  description = "Map of endpoint service name to the DNS names that the names of its endpoints end with."
  value       = { for name, service in aws_vpc_endpoint_service.this : name => service.base_endpoint_dns_names }
}

output "ids" {
  description = "Map of endpoint service name to id."
  value       = { for name, service in aws_vpc_endpoint_service.this : name => service.id }
}

output "private_dns_name_configurations" {
  description = "Map of endpoint service name to the verification of its private DNS name, for the services that have one: name, type and value of the record, and state, which is pendingVerification, verified or failed."
  value       = { for name, service in aws_vpc_endpoint_service.this : name => one(service.private_dns_name_configuration) if var.vpc_endpoint_services[name].private_dns_name != null }
}

output "private_dns_verification_records" {
  description = "Map of endpoint service name to the TXT record that verifies its private DNS name, for the services that have one. It goes in the public zone of the domain, and is what a zone's records take in libre-devops/route53-zone/aws."
  value = {
    for name, service in aws_vpc_endpoint_service.this : name => {
      # AWS gives the first label only. The record of *.example.com belongs to example.com.
      name    = join(".", concat(service.private_dns_name_configuration[*].name, [trimprefix(var.vpc_endpoint_services[name].private_dns_name, "*.")]))
      type    = "TXT"
      ttl     = 1800
      records = service.private_dns_name_configuration[*].value
    } if var.vpc_endpoint_services[name].private_dns_name != null
  }
}

output "service_names" {
  description = "Map of endpoint service name to the name consumers connect to, such as com.amazonaws.vpce.eu-west-2.vpce-svc-0123456789abcdef0: what libre-devops/vpc-endpoint/aws takes as service_name."
  value       = { for name, service in aws_vpc_endpoint_service.this : name => service.service_name }
}

output "states" {
  description = "Map of endpoint service name to its state when Terraform last read it, such as Available."
  value       = { for name, service in aws_vpc_endpoint_service.this : name => service.state }
}

output "vpc_endpoint_services" {
  description = "Map of endpoint service name to the full endpoint service resource."
  value       = aws_vpc_endpoint_service.this
}
