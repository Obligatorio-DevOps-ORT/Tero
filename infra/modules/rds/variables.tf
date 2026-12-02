variable "name" {
  description = "Prefijo de nombres (tero-<env>)"
  type        = string
}

variable "private_subnet_ids" {
  description = "Subredes privadas donde vive RDS"
  type        = list(string)
}

variable "security_group_id" {
  description = "Security group de RDS"
  type        = string
}

variable "instance_class" {
  description = "Tamaño de la instancia"
  type        = string
  default     = "db.t4g.micro"
}

variable "allocated_storage" {
  description = "Disco en GB"
  type        = number
  default     = 20
}

variable "backup_retention_period" {
  description = "Dias de backups automaticos, 0 = sin backups"
  type        = number
  default     = 1
}

variable "skip_final_snapshot" {
  description = "No sacar snapshot al destruir - true en dev y test"
  type        = bool
  default     = true
}

variable "deletion_protection" {
  description = "Impedir el borrado de la instancia - true en prod"
  type        = bool
  default     = false
}

variable "log_retention_days" {
  description = "Dias que se guardan los logs de Postgres en CloudWatch Logs"
  type        = number
}
