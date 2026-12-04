output "cluster_id" {
  description = "ID del cluster ECS"
  value       = aws_ecs_cluster.this.id
}

output "cluster_arn" {
  description = "ARN del cluster ECS, lo usan los services y las politicas IAM"
  value       = aws_ecs_cluster.this.arn
}

output "cluster_name" {
  description = "Nombre del cluster ECS, lo usa el autoscaling, las alarmas de CloudWatch y el deploy del pipeline"
  value       = aws_ecs_cluster.this.name
}

output "service_connect_namespace_arn" {
  description = "ARN del namespace de Cloud Map que usan los services con Service Connect"
  value       = aws_service_discovery_http_namespace.this.arn
}

output "default_capacity_provider_strategy" {
  description = "Estrategia de capacity providers del cluster. Los services la declaran igual para que el plan no vea la que ECS les copia del cluster"
  value       = local.default_capacity_provider_strategy
}
