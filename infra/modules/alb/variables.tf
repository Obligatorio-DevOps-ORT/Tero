variable "name" {
  description = "Prefijo para nombrar los recursos, ej: tero-dev"
  type        = string
}

variable "vpc_id" {
  description = "VPC donde se crean los target groups"
  type        = string
}

variable "public_subnet_ids" {
  description = "Subredes publicas donde vive el ALB, una por zona de disponibilidad"
  type        = list(string)
}

variable "security_group_id" {
  description = "SG del ALB, sale del modulo network (solo abre el 80)"
  type        = string
}

variable "app_port" {
  description = "Puerto en el que escuchan los contenedores de ui y admin"
  type        = number
  default     = 8080
}

variable "health_check_path" {
  description = "Ruta del health check de los target groups (ui y admin exponen GET /health)"
  type        = string
  default     = "/health"
}

variable "admin_paths" {
  description = "Rutas que el listener manda a admin. El resto va a ui"
  type        = list(string)
  default     = ["/admin", "/admin/*", "/auth/*"]

  validation {
    condition     = length(var.admin_paths) <= 5
    error_message = "Una regla del ALB acepta como maximo 5 valores de condicion."
  }
}

variable "deletion_protection" {
  description = "Impedir que se borre el ALB. Activarlo solo en prod"
  type        = bool
  default     = false
}
