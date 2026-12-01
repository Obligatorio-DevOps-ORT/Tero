variable "name" {
  description = "Prefijo de nombres (tero-<env>)"
  type        = string
}

variable "private_subnet_ids" {
  description = "Subredes privadas donde vive Redis"
  type        = list(string)
}

variable "security_group_id" {
  description = "Security group de Redis"
  type        = string
}

variable "node_type" {
  description = "Tamaño del nodo"
  type        = string
  default     = "cache.t4g.micro"
}

variable "engine_version" {
  description = "Version de Redis OSS (7.x pide mayor.menor)"
  type        = string
  default     = "7.1"
}

variable "port" {
  description = "Puerto de Redis, tiene que coincidir con redis_port del modulo network"
  type        = number
  default     = 6379
}

variable "snapshot_retention_limit" {
  description = "Dias de snapshots automaticos, 0 = sin backups"
  type        = number
  default     = 0
}
