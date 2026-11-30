resource "aws_secretsmanager_secret" "admin" {
  name                    = "${var.name}/admin"
  description             = "Credenciales de admin (JSON: username, password, jwt_secret). El valor se carga por CLI"
  recovery_window_in_days = var.recovery_window_in_days
}
