variable "name" {
  description = "Prefijo de los nombres (tero-<env>)"
  type        = string
}

variable "ambiente" {
  description = "Ambiente que muestra cada mensaje en Discord (dev, test o prod)"
  type        = string
}

variable "sns_topic_arn" {
  description = "ARN del tema SNS donde publican las alarmas (modulo alarms)"
  type        = string
}

variable "runbook_url" {
  description = "Link al procedimiento de respuesta de las alarmas (S4-13)"
  type        = string
}

variable "source_file" {
  description = "Ruta al handler.py de la Lambda"
  type        = string
}

variable "output_path" {
  description = "Donde se escribe el zip que se sube a Lambda (no se versiona)"
  type        = string
}

variable "retention_days" {
  description = "Dias que se guardan los logs de la Lambda"
  type        = number
}

variable "recovery_window_in_days" {
  description = "Dias de recuperacion del secreto del webhook si se borra (0 = borrado inmediato)"
  type        = number
}
