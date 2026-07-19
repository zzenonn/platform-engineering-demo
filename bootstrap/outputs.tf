output "region" {
  description = "AWS region the platform is deployed in"
  value       = var.region
}

output "artifact_bucket" {
  description = "CI/CD artifact bucket name"
  value       = module.artifacts.bucket_name
}

output "opa_policy_bucket" {
  description = "S3 bucket holding the published OPA policy bundle"
  value       = module.opa_artifacts.bucket_name
}

output "ecr_repository_url" {
  description = "ECR repository URL for the Backstage image"
  value       = module.ecr.repository_url
}

output "provisioning_requests_repo" {
  description = "CodeCommit repo Backstage publishes workload specs to (a commit triggers the pipeline factory)"
  value       = module.pipeline_provisioner.requests_repo_name
}

output "provisioning_requests_clone_url" {
  description = "HTTPS clone URL of the provisioning-requests repo"
  value       = module.pipeline_provisioner.requests_repo_clone_url_http
}

output "pipeline_factory_name" {
  description = "Name of the pipeline-factory CodePipeline"
  value       = module.pipeline_provisioner.factory_pipeline_name
}

output "backstage_task_role_arn" {
  description = "ARN of the Backstage ECS task role (scaffolder hand-off)"
  value       = module.iam.backstage_task_role_arn
}

output "portal_url" {
  description = "Backstage portal URL when deploy_backstage=true (empty otherwise / until U5)"
  value       = var.deploy_backstage ? try(module.backstage[0].portal_url, "") : ""
}
