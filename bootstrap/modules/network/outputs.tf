output "vpc_id" {
  description = "ID of the platform VPC"
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "IDs of the public subnets (ALB, NAT)"
  value       = [for s in aws_subnet.public : s.id]
}

output "private_subnet_ids" {
  description = "IDs of the private subnets (CodeBuild, ECS, RDS)"
  value       = [for s in aws_subnet.private : s.id]
}
