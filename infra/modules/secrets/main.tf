# Cifrado con la clave administrada por AWS (aws/secretsmanager), sin KMS propia: excepcion justificada en ADR-0027
# nosemgrep: terraform.aws.security.aws-secretsmanager-secret-unencrypted.aws-secretsmanager-secret-unencrypted
resource "aws_secretsmanager_secret" "admin" {
  name                    = "${var.name}/admin"
  description             = "Credenciales de admin (JSON: username, password, jwt_secret). El valor se carga por CLI"
  recovery_window_in_days = var.recovery_window_in_days
}
