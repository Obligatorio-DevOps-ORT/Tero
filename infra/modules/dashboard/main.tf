# Dashboard de operación de un ambiente (S4-06). Cada fila responde una pregunta:
#   1. ¿Está vivo?               -> estado de las alarmas, tareas corriendo, errores 5xx
#   2. ¿Le alcanzan los recursos? -> CPU y memoria en % de lo reservado
#   3. ¿Cómo lo ve el usuario?   -> requests y latencia del ALB
#   4. ¿Se comunica?             -> red de entrada y de salida
# Usa 46 métricas: el nivel gratuito cubre 3 dashboards de hasta 50 métricas cada uno.
# Si se agrega un gráfico, revisar que no pase de 50 (ADR-0037)

locals {
  servicios = sort(tolist(var.services))
  ci        = "ECS/ContainerInsights"
  alb       = "AWS/ApplicationELB"

  # Porcentaje de lo reservado para cada servicio: una expresión visible (100 * usado / reservado)
  # y las dos métricas que usa, ocultas. concat([], ...) evita un error si la lista de servicios está vacía
  cpu_pct = concat([], [for i, s in local.servicios : [
    [{ expression = "100 * cpuu${i} / cpur${i}", label = s, id = "cpu${i}" }],
    [local.ci, "CpuUtilized", "ClusterName", var.cluster_name, "ServiceName", s, { id = "cpuu${i}", visible = false }],
    [local.ci, "CpuReserved", "ClusterName", var.cluster_name, "ServiceName", s, { id = "cpur${i}", visible = false }],
  ]]...)

  mem_pct = concat([], [for i, s in local.servicios : [
    [{ expression = "100 * memu${i} / memr${i}", label = s, id = "mem${i}" }],
    [local.ci, "MemoryUtilized", "ClusterName", var.cluster_name, "ServiceName", s, { id = "memu${i}", visible = false }],
    [local.ci, "MemoryReserved", "ClusterName", var.cluster_name, "ServiceName", s, { id = "memr${i}", visible = false }],
  ]]...)

  # Una métrica de Container Insights por servicio, con el nombre del servicio como etiqueta
  por_servicio = { for m in ["RunningTaskCount", "NetworkRxBytes", "NetworkTxBytes"] : m => [
    for s in local.servicios : [local.ci, m, "ClusterName", var.cluster_name, "ServiceName", s, { label = s }]
  ] }

  # Propiedades que se repiten en todos los gráficos de métricas
  grafico = {
    region  = var.aws_region
    view    = "timeSeries"
    stacked = false
    period  = 60
  }
}

resource "aws_cloudwatch_dashboard" "this" {
  dashboard_name = var.name

  dashboard_body = jsonencode({
    widgets = [
      # Fila 0: qué es este dashboard
      {
        type = "text", x = 0, y = 0, width = 24, height = 2
        properties = {
          markdown = "## Tero (${var.name}): estado de los servicios\nCada fila responde una pregunta: ¿está vivo? · ¿le alcanzan los recursos? · ¿cómo lo ve el usuario? · ¿se comunica? Si una alarma está en rojo, seguir el [procedimiento de respuesta](${var.runbook_url})."
        }
      },

      # Fila 1: ¿está vivo?
      {
        type = "alarm", x = 0, y = 2, width = 8, height = 6
        properties = {
          title  = "Estado de las alarmas"
          alarms = var.alarm_arns
          sortBy = "stateUpdatedTimestamp"
        }
      },
      {
        type = "metric", x = 8, y = 2, width = 8, height = 6
        properties = merge(local.grafico, {
          title   = "Tareas corriendo por servicio"
          stat    = "Minimum"
          metrics = local.por_servicio["RunningTaskCount"]
          yAxis   = { left = { min = 0, showUnits = false, label = "Tareas" } }
          # Mismo criterio que las alarmas sin-tareas (S4-07): menos de 1 es alarma
          annotations = { horizontal = [{ value = 1, label = "Mínimo esperado" }] }
        })
      },
      {
        type = "metric", x = 16, y = 2, width = 8, height = 6
        properties = merge(local.grafico, {
          title = "Errores 5xx (aplicación + ALB) cada 5 minutos"
          stat  = "Sum"
          # Mismo cálculo y período que la alarma alb-5xx (S4-07), para que el gráfico y la alarma coincidan
          period = 300
          metrics = [
            [{ expression = "FILL(app, 0) + FILL(alb, 0)", label = "Errores 5xx", id = "total" }],
            [local.alb, "HTTPCode_Target_5XX_Count", "LoadBalancer", var.alb_arn_suffix, { id = "app", visible = false }],
            [local.alb, "HTTPCode_ELB_5XX_Count", "LoadBalancer", var.alb_arn_suffix, { id = "alb", visible = false }],
          ]
          yAxis       = { left = { min = 0, showUnits = false } }
          annotations = { horizontal = [{ value = 5, label = "Umbral de la alarma alb-5xx" }] }
        })
      },

      # Fila 2: ¿le alcanzan los recursos?
      {
        type = "metric", x = 0, y = 8, width = 12, height = 6
        properties = merge(local.grafico, {
          title   = "CPU usada (% de lo reservado)"
          stat    = "Average"
          metrics = local.cpu_pct
          yAxis   = { left = { min = 0, max = 100, showUnits = false, label = "%" } }
        })
      },
      {
        type = "metric", x = 12, y = 8, width = 12, height = 6
        properties = merge(local.grafico, {
          title   = "Memoria usada (% de lo reservado)"
          stat    = "Average"
          metrics = local.mem_pct
          yAxis   = { left = { min = 0, max = 100, showUnits = false, label = "%" } }
        })
      },

      # Fila 3: ¿cómo lo ve el usuario? (todo el tráfico de la tienda y el admin entra por el ALB)
      {
        type = "metric", x = 0, y = 14, width = 12, height = 6
        properties = merge(local.grafico, {
          title   = "Requests por minuto (ALB)"
          stat    = "Sum"
          metrics = [[local.alb, "RequestCount", "LoadBalancer", var.alb_arn_suffix, { label = "Requests" }]]
          yAxis   = { left = { min = 0, showUnits = false } }
        })
      },
      {
        type = "metric", x = 12, y = 14, width = 12, height = 6
        properties = merge(local.grafico, {
          title = "Tiempo de respuesta p95 (ALB, segundos)"
          # p95: el 95 % de las requests tardó esto o menos. El promedio escondería a los usuarios lentos
          stat    = "p95"
          metrics = [[local.alb, "TargetResponseTime", "LoadBalancer", var.alb_arn_suffix, { label = "p95" }]]
          yAxis   = { left = { min = 0, showUnits = false, label = "Segundos" } }
        })
      },

      # Fila 4: ¿se comunica?
      {
        type = "metric", x = 0, y = 20, width = 12, height = 6
        properties = merge(local.grafico, {
          title   = "Red de entrada por servicio (bytes por segundo)"
          stat    = "Average"
          metrics = local.por_servicio["NetworkRxBytes"]
          yAxis   = { left = { min = 0, showUnits = false } }
        })
      },
      {
        type = "metric", x = 12, y = 20, width = 12, height = 6
        properties = merge(local.grafico, {
          title   = "Red de salida por servicio (bytes por segundo)"
          stat    = "Average"
          metrics = local.por_servicio["NetworkTxBytes"]
          yAxis   = { left = { min = 0, showUnits = false } }
        })
      },
    ]
  })
}
