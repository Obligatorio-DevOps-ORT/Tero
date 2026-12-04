output "service_name" {
  description = "Nombre del service de ECS, lo usa el deploy del pipeline (update-service)"
  value       = aws_ecs_service.this.name
}

output "task_definition_arn" {
  description = "ARN de la revision de la task definition que creo Terraform"
  value       = aws_ecs_task_definition.this.arn
}
