variable "name" {
  description = "Prefijo del ambiente (por ejemplo tero-dev). Los log groups quedan como /ecs/<name>/<servicio>"
  type        = string
}

variable "services" {
  description = "Servicios que tienen un log group propio"
  type        = set(string)
}

variable "retention_days" {
  description = "Dias que CloudWatch guarda los logs antes de borrarlos"
  type        = number

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365], var.retention_days)
    error_message = "retention_days tiene que ser uno de estos valores (los que acepta CloudWatch, hasta un año): 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180 o 365."
  }
}
