output "pipeline_name" {
  description = "Name of the workload's CodePipeline"
  value       = aws_codepipeline.this.name
}

output "pipeline_arn" {
  description = "ARN of the workload's CodePipeline"
  value       = aws_codepipeline.this.arn
}
