variable "name" {
  description = "Prefijo de nombres (tero-<env>)"
  type        = string
}

variable "recovery_window_in_days" {
  description = "Dias antes del borrado definitivo (0 = inmediato, para dev/test)"
  type        = number
  default     = 0
}
