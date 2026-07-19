output "repository_url" {
  description = "URL of the ECR repository (for docker push / ECS image reference)"
  value       = aws_ecr_repository.backstage.repository_url
}

output "repository_arn" {
  description = "ARN of the ECR repository"
  value       = aws_ecr_repository.backstage.arn
}
