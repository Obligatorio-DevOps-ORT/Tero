variable "name" {
  description = "Prefijo del ambiente (por ejemplo tero-dev). Es también el nombre del dashboard"
  type        = string
}

variable "aws_region" {
  description = "Región de las métricas. Cada gráfico del dashboard la necesita para saber dónde buscarlas"
  type        = string
}

variable "cluster_name" {
  description = "Nombre del cluster ECS (dimensión ClusterName de las métricas de Container Insights)"
  type        = string
}

variable "services" {
  description = "Servicios ECS que aparecen en los gráficos, una línea por servicio"
  type        = set(string)
}

variable "alb_arn_suffix" {
  description = "arn_suffix del ALB (dimensión LoadBalancer de las métricas del ALB)"
  type        = string
}

variable "alarm_arns" {
  description = "ARN de las alarmas que muestra el widget de estado de alarmas (S4-07)"
  type        = list(string)
}

variable "runbook_url" {
  description = "Link a los procedimientos de respuesta de cada alarma (S4-13)"
  type        = string
  default     = "https://github.com/Obligatorio-DevOps-ORT/Tero/blob/main/docs/procedimientos-alarmas.md"
}
