output "portal_url" {
  description = "Backstage portal URL (ALB DNS; https when an ACM cert is provided)"
  value       = "${var.acm_certificate_arn != "" ? "https" : "http"}://${aws_lb.this.dns_name}"
}

output "alb_dns_name" {
  description = "DNS name of the Backstage ALB"
  value       = aws_lb.this.dns_name
}

output "db_endpoint" {
  description = "RDS endpoint (host:port) for Backstage"
  value       = aws_db_instance.this.endpoint
}

output "db_secret_arn" {
  description = "Secrets Manager ARN holding the Backstage DB credentials"
  value       = aws_secretsmanager_secret.db.arn
}
