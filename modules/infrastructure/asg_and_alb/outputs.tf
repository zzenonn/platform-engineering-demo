output "load_balancer_arn" {
  description = "ARN of the application load balancer"
  value       = aws_lb.app.arn
}

output "asg" {
  description = "Name of the Auto Scaling group"
  value       = aws_autoscaling_group.instances.name
}
