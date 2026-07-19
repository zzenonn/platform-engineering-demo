output "requests_repo_name" {
  description = "CodeCommit repo Backstage publishes workload specs to (a commit triggers the factory)"
  value       = aws_codecommit_repository.requests.repository_name
}

output "requests_repo_clone_url_http" {
  description = "HTTPS clone URL of the provisioning-requests repo"
  value       = aws_codecommit_repository.requests.clone_url_http
}

output "factory_pipeline_name" {
  description = "Name of the pipeline-factory CodePipeline"
  value       = aws_codepipeline.factory.name
}
