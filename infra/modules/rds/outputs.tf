output "endpoint" {
  description = "Host de Postgres (sin puerto), para DB_HOST de los servicios"
  value       = aws_db_instance.this.address
}

output "port" {
  description = "Puerto de Postgres"
  value       = aws_db_instance.this.port
}

output "master_user_secret_arn" {
  description = "ARN del secreto (JSON username/password) que maneja RDS"
  value       = aws_db_instance.this.master_user_secret[0].secret_arn
}
