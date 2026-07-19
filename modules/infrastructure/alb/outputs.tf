output "load_balancer_arn" {
  description = "ARN of the application load balancer"
  value       = aws_lb.app.arn
}

output "alb_sg" {
  description = "Security group ID attached to the load balancer"
  value       = aws_security_group.elb.id
}
