output "vpc_id" {
  description = "ID de la VPC del ambiente"
  value       = module.network.vpc_id
}

output "public_subnet_ids" {
  description = "IDs de las subredes publicas"
  value       = module.network.public_subnet_ids
}

output "private_subnet_ids" {
  description = "IDs de las subredes privadas"
  value       = module.network.private_subnet_ids
}

output "nat_public_ip" {
  description = "IP publica de salida de las subredes privadas (null si el NAT esta apagado)"
  value       = module.network.nat_public_ip
}

output "ecs_cluster_name" {
  description = "Nombre del cluster ECS del ambiente"
  value       = module.ecs_cluster.cluster_name
}

output "ecs_cluster_arn" {
  description = "ARN del cluster ECS del ambiente"
  value       = module.ecs_cluster.cluster_arn
}

output "log_group_names" {
  description = "Log group de CloudWatch de cada servicio (servicio => nombre), para el awslogs-group de las task definitions"
  value       = module.logs.log_group_names
}

output "redis_endpoint" {
  description = "Host de Redis para checkout (null si enable_redis = false)"
  value       = one(module.redis[*].endpoint)
}

output "redis_url" {
  description = "URL rediss:// para RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL de checkout (null si enable_redis = false)"
  value       = one(module.redis[*].url)
}
