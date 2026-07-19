output "vpc_id" {
  description = "The ID of the VPC"
  value       = module.network.vpc
}

output "eks_cluster_id" {
  description = "The ID of the EKS cluster"
  value       = aws_eks_cluster.cluster.cluster_id
}

output "kube_node_role_arn" {
  description = "The ARN of the IAM role for the EKS node group"
  value       = aws_iam_role.node_role.arn
}

output "kube_node_role_name" {
  description = "The ARN of the IAM role for the EKS node group"
  value       = aws_iam_role.node_role.name
}

output "eks_cluster_name" {
  description = "The name of the EKS cluster"
  value       = aws_eks_cluster.cluster.name
}

output "endpoint" {
  description = "The endpoint for the EKS cluster"
  value       = aws_eks_cluster.cluster.endpoint
}

output "kubeconfig-certificate-authority-data" {
  description = "The certificate authority data for the EKS cluster kubeconfig"
  value       = aws_eks_cluster.cluster.certificate_authority[0].data
}

output "region" {
  description = "The AWS region where resources are deployed"
  value       = var.region
}

output "oidc_provider_arn" {
  description = "The ARN of the OIDC provider for IRSA"
  value       = aws_iam_openid_connect_provider.oidc.arn
}

output "oidc_provider_url" {
  description = "The URL of the OIDC provider for IRSA"
  value       = aws_iam_openid_connect_provider.oidc.url
}

output "blueprint_metadata" {
  description = "Platform engineering metadata for this deployment"
  value = {
    blueprint   = "eks-auto"
    environment = var.environment
    owner       = var.owner
    cost_center = var.cost_center
    managed_by  = "platform-engineering"
  }
}
