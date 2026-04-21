output "blueprint_metadata" {
  description = "Platform engineering metadata for this deployment"
  value = {
    blueprint   = "ecs-fargate"
    environment = var.environment
    owner       = var.owner
    cost_center = var.cost_center
    managed_by  = "platform-engineering"
  }
}
