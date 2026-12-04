variable "name_prefix" {
  description = "Prefijo del ambiente (tero-<env>) para la familia de la task definition"
  type        = string
}

variable "service_name" {
  description = "Nombre del servicio: nombre del service de ECS, del contenedor y prefijo de los log streams"
  type        = string
}

variable "discovery_name" {
  description = "Nombre con el que los otros servicios lo llaman por Service Connect (null = service_name). cart usa carts (ADR-0012)"
  type        = string
  default     = null
}

variable "image" {
  description = "URI completa de la imagen (repositorio de ECR:tag del SHA)"
  type        = string
}

variable "container_port" {
  description = "Puerto en el que escucha el contenedor"
  type        = number
  default     = 8080
}

variable "cpu" {
  description = "CPU de la task en unidades de Fargate (256 = 0,25 vCPU)"
  type        = number
  default     = 256
}

variable "memory" {
  description = "Memoria de la task en MiB, tiene que ser compatible con cpu en Fargate"
  type        = number
  default     = 512
}

variable "desired_count" {
  description = "Cantidad de tasks. 0 apaga el service sin borrarlo (ADR-0014)"
  type        = number
  default     = 1
}

variable "environment" {
  description = "Variables de entorno en texto plano (nada sensible)"
  type        = map(string)
  default     = {}
}

variable "secrets" {
  description = "Variables que vienen de Secrets Manager: nombre => ARN con la clave (<arn>:<clave>::)"
  type        = map(string)
  default     = {}
}

variable "readonly_root_filesystem" {
  description = "Montar el filesystem del contenedor como solo lectura. Activarlo en los servicios que no escriben en disco"
  type        = bool
  default     = false
}

variable "execution_role_arn" {
  description = "Execution role: bajar la imagen, escribir logs y leer los secretos (ADR-0014: llega como variable)"
  type        = string
}

variable "task_role_arn" {
  description = "Task role para que la app llame a AWS (null si no lo necesita)"
  type        = string
  default     = null
}

variable "cluster_arn" {
  description = "ARN del cluster ECS"
  type        = string
}

variable "subnet_ids" {
  description = "Subredes privadas donde corren las tasks"
  type        = list(string)
}

variable "security_group_ids" {
  description = "Security groups de las tasks (el SG ecs compartido, ADR-0011)"
  type        = list(string)
}

variable "log_group_name" {
  description = "Log group de CloudWatch creado por el modulo logs (ADR-0024)"
  type        = string
}

variable "aws_region" {
  description = "Region del log group, para awslogs-region"
  type        = string
}

variable "service_connect_namespace_arn" {
  description = "ARN del namespace de Cloud Map para Service Connect"
  type        = string
}

variable "target_group_arn" {
  description = "Target group del ALB (null si el servicio no se expone por el ALB)"
  type        = string
  default     = null
}

variable "health_check_grace_period_seconds" {
  description = "Segundos que el ALB espera antes de evaluar el health check de una task nueva (solo con target group)"
  type        = number
  default     = 60
}

variable "capacity_provider_strategy" {
  description = "Estrategia de capacity providers del service: la del cluster (output default_capacity_provider_strategy de ecs-cluster)"
  type = list(object({
    capacity_provider = string
    base              = number
    weight            = number
  }))
}
