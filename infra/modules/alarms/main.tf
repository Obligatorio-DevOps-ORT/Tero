# Sin KMS propia: CloudWatch no puede publicar en un tema cifrado con la clave administrada por AWS (alias/aws/sns)
# y los mensajes no llevan secretos. Issue terraform:S6327 aceptado en SonarQube Cloud, ver ADR-0035
# y docs/registro-de-hallazgos.md
resource "aws_sns_topic" "alertas" {
  name = "${var.name}-alertas"
}

# Disponibilidad: un servicio se quedo sin tareas corriendo
resource "aws_cloudwatch_metric_alarm" "sin_tareas" {
  for_each = var.enable_sin_tareas ? var.services : toset([])

  alarm_name        = "${var.name}-${each.key}-sin-tareas"
  alarm_description = "El servicio ${each.key} no tiene ninguna tarea corriendo en ECS: la parte de la tienda que depende de él no responde."

  namespace   = "ECS/ContainerInsights"
  metric_name = "RunningTaskCount"
  dimensions = {
    ClusterName = var.cluster_name
    # Tiene que ser igual al nombre del servicio en ECS (S3-04). Pendiente de confirmar con Infra
    ServiceName = each.key
  }

  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 2
  comparison_operator = "LessThanThreshold"
  threshold           = 1

  # Un servicio sin tareas deja de publicar la metrica: que no lleguen datos tambien es alarma
  treat_missing_data = "breaching"

  alarm_actions = [aws_sns_topic.alertas.arn]
  ok_actions    = [aws_sns_topic.alertas.arn]

  tags = {
    Service = each.key
  }
}

# Errores: la tienda o el admin responden 5xx, los devuelva la aplicacion o el propio ALB
resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name        = "${var.name}-alb-5xx"
  alarm_description = "La tienda o el admin respondieron 5 o más errores 5xx en 5 minutos (de la aplicación o del propio ALB, por ejemplo 502/503 sin tareas sanas)."

  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  threshold           = 5

  # El ALB no publica estas metricas cuando no hay errores: que no lleguen datos es buena señal
  treat_missing_data = "notBreaching"

  # Suma de las dos metricas. FILL(x, 0) completa con 0 los minutos sin datos, si no la suma da vacio
  metric_query {
    id          = "total"
    expression  = "FILL(app, 0) + FILL(alb, 0)"
    label       = "Errores 5xx (aplicacion + ALB)"
    return_data = true
  }

  metric_query {
    id = "app"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_Target_5XX_Count"
      dimensions  = { LoadBalancer = var.alb_arn_suffix }
      stat        = "Sum"
      period      = 300
    }
  }

  metric_query {
    id = "alb"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_ELB_5XX_Count"
      dimensions  = { LoadBalancer = var.alb_arn_suffix }
      stat        = "Sum"
      period      = 300
    }
  }

  alarm_actions = [aws_sns_topic.alertas.arn]
  ok_actions    = [aws_sns_topic.alertas.arn]
}
