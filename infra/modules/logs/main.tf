# Cifrado con la clave administrada por AWS, sin KMS propia: excepcion justificada en ADR-0024
# nosemgrep: terraform.aws.security.aws-cloudwatch-log-group-unencrypted.aws-cloudwatch-log-group-unencrypted

resource "aws_cloudwatch_log_group" "this" {
  for_each = var.services

  name              = "/ecs/${var.name}/${each.key}"
  retention_in_days = var.retention_days

  # STANDARD (y no INFREQUENT_ACCESS) porque los filtros de metrica para las alarmas solo funcionan en esta clase
  log_group_class = "STANDARD"

  tags = {
    Service = each.key
  }
}
