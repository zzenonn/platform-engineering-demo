output "codebuild_role_arn" {
  description = "ARN of the CodeBuild role (plan/opa/apply)"
  value       = aws_iam_role.codebuild.arn
}

output "codepipeline_role_arn" {
  description = "ARN of the CodePipeline role"
  value       = aws_iam_role.codepipeline.arn
}

output "provisioner_role_arn" {
  description = "ARN of the pipeline-provisioner CodeBuild role"
  value       = aws_iam_role.provisioner.arn
}

output "backstage_task_role_arn" {
  description = "ARN of the Backstage ECS task role (scaffolder hand-off)"
  value       = aws_iam_role.backstage_task.arn
}
