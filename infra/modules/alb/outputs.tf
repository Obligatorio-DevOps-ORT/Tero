output "dns_name" {
  description = "DNS publico del ALB: la tienda en http://<dns> y admin en http://<dns>/admin"
  value       = aws_lb.this.dns_name
}

output "target_group_arns" {
  description = "ARN de cada target group (ui, admin), para el bloque load_balancer de los servicios ECS"
  value       = { for k, tg in aws_lb_target_group.this : k => tg.arn }
}

output "arn_suffix" {
  description = "Sufijo del ARN del ALB (app/<nombre>/<id>), es la dimension LoadBalancer que usan las alarmas de CloudWatch"
  value       = aws_lb.this.arn_suffix
}
