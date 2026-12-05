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

output "rds_endpoint" {
  description = "Host de Postgres del ambiente (null si enable_rds es false)"
  value       = one(module.rds[*].endpoint)
}

output "rds_master_user_secret_arn" {
  description = "ARN del secreto con las credenciales de Postgres (null si enable_rds es false)"
  value       = one(module.rds[*].master_user_secret_arn)
}

output "admin_secret_arn" {
  description = "ARN del secreto con las credenciales de admin"
  value       = module.secrets.admin_secret_arn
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

output "alb_dns_name" {
  description = "DNS publico del ALB: la tienda en http://<dns> y admin en http://<dns>/admin"
  value       = module.alb.dns_name
}

output "alb_target_group_arns" {
  description = "ARN de cada target group (ui, admin), para el bloque load_balancer de los servicios ECS"
  value       = module.alb.target_group_arns
}

output "alb_url" {
  description = "URL publica del ambiente: la tienda en esta URL y admin en <url>/admin"
  value       = "http://${module.alb.dns_name}"
}

output "catalog_service_name" {
  description = "Nombre del service de catalog en ECS (null si no se creo), para el update-service del deploy"
  value       = one(module.catalog[*].service_name)
}

output "init_db_run_command" {
  description = "Comando para correr init-db.sql una vez en el ambiente (null si enable_rds es false). Requiere el NAT prendido"
  value       = var.enable_rds ? "aws ecs run-task --region ${var.aws_region} --cluster ${module.ecs_cluster.cluster_name} --task-definition ${aws_ecs_task_definition.init_db[0].family} --network-configuration 'awsvpcConfiguration={subnets=[${join(",", module.network.private_subnet_ids)}],securityGroups=[${module.network.ecs_sg_id}],assignPublicIp=DISABLED}' --query 'tasks[0].taskArn' --output text" : null
}

output "alertas_sns_topic_arn" {
  description = "ARN del tema SNS de las alarmas, para suscribir la Lambda de alertas (S4-09)"
  value       = module.alarms.sns_topic_arn
}

output "dashboard_url" {
  description = "Link al dashboard de CloudWatch del ambiente (null donde Container Insights esta apagado, como en test)"
  value       = one(module.dashboard[*].url)
}

output "alertas_lambda_name" {
  description = "Nombre de la Lambda de alertas que manda las alarmas a Discord (S4-09)"
  value       = module.alertas.function_name
}

output "alertas_webhook_secret_name" {
  description = "Secreto donde se carga por CLI la URL del webhook de Discord de la Lambda de alertas"
  value       = module.alertas.webhook_secret_name
}

output "alertas_log_group_name" {
  description = "Log group de la Lambda de alertas"
  value       = module.alertas.log_group_name
}
