variable "env" {
  description = "Ambiente (dev, test, o prod), debe coincidir con el workspace"
  type        = string
}

variable "vpc_cidr" {
  description = "Rango de IPs de la VPC del ambiente"
  type        = string
}

variable "public_subnet_cidrs" {
  description = "CIDRs de las subredes publicas"
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "CIDRs de las subredes privadas"
  type        = list(string)
}

variable "aws_region" {
  description = "Region AWS"
  type        = string
  default     = "us-east-2"
}

variable "enable_nat_gateway" {
  description = "Crear el NAT Gateway del ambiente (cobra por hora)"
  type        = bool
  default     = false
}

variable "enable_container_insights" {
  description = "Activar Container Insights en el cluster ECS"
  type        = bool
  default     = false
}

variable "fargate_base" {
  description = "Task minimas en FARGATE on-demand, el resto va a FARGATE_SPOT"
  type        = number
  default     = 0
}

variable "db_backup_retention_period" {
  description = "Dias de backups automaticos de RDS"
  type        = number
  default     = 1
}

variable "db_skip_final_snapshot" {
  description = "No sacar snapshot final de RDS al destruir"
  type        = bool
  default     = true
}

variable "db_deletion_protection" {
  description = "Proteger RDS contra borrado"
  type        = bool
  default     = false
}

variable "enable_rds" {
  description = "Crear la instancia RDS del ambiente (cobra por hora)"
  type        = bool
  default     = false
}

variable "secrets_recovery_window_in_days" {
  description = "Dias de recuperacion de los secretos borrados (0 en dev/test)"
  type        = number
  default     = 0
}

variable "log_retention_days" {
  description = "Dias que se guardan los logs de los servicios en CloudWatch Logs"
  type        = number
}

variable "enable_redis" {
  description = "Crear Redis (ElastiCache) para checkout (cobra por hora)"
  type        = bool
  default     = false
}

variable "redis_snapshot_retention_limit" {
  description = "Dias de snapshots automaticos de Redis, 0 = sin backups"
  type        = number
  default     = 0
}

variable "alb_deletion_protection" {
  description = "Impedir que se borre el ALB. Activarlo solo en prod"
  type        = bool
  default     = false
}

variable "image_tag" {
  description = "Tag de las imagenes de ECR que despliegan los services: el SHA del commit en main (S3-07). null = no se crean, y si ya existian SE BORRAN: todo apply manual tiene que pasar -var image_tag (ADR-0034)"
  type        = string
  default     = null
}
