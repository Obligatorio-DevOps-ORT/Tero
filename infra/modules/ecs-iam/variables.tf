variable "name" {
  description = "Prefijo de los roles (tero-<env>)"
  type        = string
}

variable "secret_arns" {
  description = "ARN de los secretos que las tasks pueden leer al arrancar (bloque secrets de la task definition). Vacio = sin policy de secretos"
  type        = list(string)
  default     = []
}
