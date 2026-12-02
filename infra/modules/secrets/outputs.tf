output "admin_secret_arn" {
  description = "ARN del secreto de admin, para el bloque secrets de la task definition"
  value       = aws_secretsmanager_secret.admin.arn
}
