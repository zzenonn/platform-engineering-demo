output "bastion_id" {
  description = "EC2 instance ID of the bastion host"
  value       = aws_instance.bastion.id
}

# output "db_endpoint" {
#   value = aws_db_instance.db.endpoint
# }

output "ssm_role" {
  description = "ARN of the IAM role attached to the bastion (SSM access)"
  value       = aws_iam_role.ssm_role.arn
}

output "bastion_security_group_id" {
  description = "Security group ID of the bastion host"
  value       = aws_security_group.bastion.id
}
