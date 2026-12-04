output "sns_topic_arn" {
  description = "ARN del tema SNS donde publican las alarmas, para suscribir la Lambda de alertas (S4-09)"
  value       = aws_sns_topic.alertas.arn
}

output "alarm_names" {
  description = "Nombres de todas las alarmas del ambiente, para probarlas con aws cloudwatch set-alarm-state"
  value       = concat([for a in aws_cloudwatch_metric_alarm.sin_tareas : a.alarm_name], [aws_cloudwatch_metric_alarm.alb_5xx.alarm_name])
}
