output "vpc" {
  description = "ID of the VPC created by this module"
  value       = aws_vpc.vpc.id
}

output "total_subnets" {
  description = "Total number of subnets created (public + private + db)"
  value       = local.total_subnets
}

output "db_subnet_group" {
  description = "Name of the RDS DB subnet group spanning the db subnets"
  value       = aws_db_subnet_group.db_subnets.name
}

output "db_port" {
  description = "Database port passed through from input (for downstream security groups)"
  value       = var.db_port
}

output "project_name" {
  description = "Project name passed through (for consistent downstream tagging/naming)"
  value       = var.project_name
}

output "environment" {
  description = "Environment name passed through (for consistent downstream tagging/naming)"
  value       = var.environment
}

output "public_subnets" {
  description = "IDs of the public subnets"
  value       = aws_subnet.public.*.id
}

output "private_subnets" {
  description = "IDs of the private subnets"
  value       = aws_subnet.private.*.id
}

output "db_subnets" {
  description = "IDs of the database subnets"
  value       = aws_subnet.db.*.id
}
