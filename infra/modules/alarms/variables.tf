variable "name" {
  description = "Prefijo del ambiente (por ejemplo tero-dev). Las alarmas quedan como <name>-<servicio>-<condicion>"
  type        = string
}

variable "services" {
  description = "Servicios ECS que tienen alarma de sin tareas"
  type        = set(string)
}

variable "cluster_name" {
  description = "Nombre del cluster ECS (dimension ClusterName de RunningTaskCount)"
  type        = string
}

variable "alb_arn_suffix" {
  description = "arn_suffix del ALB (dimension LoadBalancer de las metricas del ALB)"
  type        = string
}

variable "enable_sin_tareas" {
  description = "Crear las alarmas de sin tareas. Solo tiene sentido con Container Insights prendido, que es quien publica RunningTaskCount"
  type        = bool
  default     = false
}
