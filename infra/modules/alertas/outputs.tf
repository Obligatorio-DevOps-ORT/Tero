output "function_name" {
  description = "Nombre de la Lambda de alertas"
  value       = aws_lambda_function.this.function_name
}

output "webhook_secret_name" {
  description = "Nombre del secreto donde se carga la URL del webhook de Discord por CLI"
  value       = aws_secretsmanager_secret.webhook.name
}

output "log_group_name" {
  description = "Log group de la Lambda, para seguirla con aws logs tail"
  value       = aws_cloudwatch_log_group.this.name
}
