output "log_group_names" {
  description = "Nombre del log group de cada servicio (servicio => nombre), lo usa el logConfiguration (awslogs-group) de cada task definition"
  value       = { for servicio, grupo in aws_cloudwatch_log_group.this : servicio => grupo.name }
}
