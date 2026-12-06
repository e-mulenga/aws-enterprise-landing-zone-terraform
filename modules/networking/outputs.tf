output "region" {
  description = "Region this VPC was deployed to."
  value       = data.aws_region.current.name
}

output "vpc_id" {
  description = "VPC ID."
  value       = module.vpc.vpc_id
}

output "vpc_cidr_block" {
  description = "VPC CIDR block."
  value       = module.vpc.vpc_cidr_block
}

output "azs" {
  description = "Availability Zones used."
  value       = local.azs
}

output "public_subnet_ids" {
  description = "Public subnet IDs."
  value       = module.vpc.public_subnets
}

output "private_subnet_ids" {
  description = "Private subnet IDs."
  value       = module.vpc.private_subnets
}

output "database_subnet_ids" {
  description = "Database subnet IDs."
  value       = module.vpc.database_subnets
}

output "database_subnet_group_name" {
  description = "Database subnet group name."
  value       = module.vpc.database_subnet_group_name
}

output "nat_public_ips" {
  description = "NAT gateway Elastic IPs (useful for partner allow-lists)."
  value       = module.vpc.nat_public_ips
}

output "default_security_group_id" {
  description = "Default security group ID."
  value       = module.vpc.default_security_group_id
}

output "security_group_id" {
  value = module.vpc.default_security_group_id
}

output "vpc_cidr" {
  description = "VPC CIDR block (same value as vpc_cidr_block)."
  value       = module.vpc.vpc_cidr_block
}

output "private_route_table_ids" {
  description = "Private route table IDs."
  value       = module.vpc.private_route_table_ids
}

output "public_route_table_ids" {
  description = "Public route table IDs."
  value       = module.vpc.public_route_table_ids
}

output "database_route_table_ids" {
  description = "Database route table IDs."

  value = module.vpc.database_route_table_ids
}

output "gateway_endpoint_ids" {

  description = "Gateway endpoint IDs by service."

  value = {
    for k, v in aws_vpc_endpoint.gateway :
    k => v.id
  }
}

output "gateway_endpoint_services" {

  value = {
    for k, v in aws_vpc_endpoint.gateway :
    k => {
      id           = v.id
      service_name = v.service_name
    }
  }
}
