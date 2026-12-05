# Zip con el código de la Lambda. Solo handler.py: las pruebas, los eventos de ejemplo y el README no van a AWS
data "archive_file" "codigo" {
  type        = "zip"
  source_file = var.source_file
  output_path = var.output_path

  # Mismos permisos dentro del zip desde WSL (0777 en /mnt/d) y desde el CI (0644). Si no, el hash del zip
  # cambia segun quien aplique y Terraform actualiza la Lambda en cada apply
  output_file_mode = "0644"
}

# La URL del webhook permite escribir en el canal: es un secreto. Terraform crea la "cascara" y el valor
# (la URL, texto plano) se carga por CLI, igual que tero-<env>/admin (ADR-0027)
# Cifrado con la clave administrada por AWS (aws/secretsmanager), sin KMS propia: excepcion justificada en ADR-0027
# nosemgrep: terraform.aws.security.aws-secretsmanager-secret-unencrypted.aws-secretsmanager-secret-unencrypted
resource "aws_secretsmanager_secret" "webhook" {
  name                    = "${var.name}/discord-webhook"
  description             = "URL del webhook de Discord de la Lambda de alertas (texto plano). El valor se carga por CLI"
  recovery_window_in_days = var.recovery_window_in_days
}

# Se crea antes que la Lambda para que tenga retencion (ADR-0024). Si lo creara Lambda, los logs no vencerian nunca
# Cifrado con la clave administrada por AWS, sin KMS propia: excepcion justificada en ADR-0024
# nosemgrep: terraform.aws.security.aws-cloudwatch-log-group-unencrypted.aws-cloudwatch-log-group-unencrypted
resource "aws_cloudwatch_log_group" "this" {
  name              = "/aws/lambda/${var.name}-alertas"
  retention_in_days = var.retention_days

  tags = {
    Service = "alertas"
  }
}

data "aws_iam_policy_document" "assume_lambda" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = "${var.name}-alertas-lambda"
  description        = "Rol de la Lambda de alertas de ${var.name}: escribir sus logs y leer el webhook de Discord"
  assume_role_policy = data.aws_iam_policy_document.assume_lambda.json
}

# Minimo privilegio: en lugar de AWSLambdaBasicExecutionRole (crear y escribir en cualquier log group),
# solo su propio log group y solo su secreto
data "aws_iam_policy_document" "permisos" {
  statement {
    sid       = "EscribirSusLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.this.arn}:*"]
  }

  statement {
    sid       = "LeerElWebhook"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.webhook.arn]
  }
}

resource "aws_iam_role_policy" "permisos" {
  name   = "alertas"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.permisos.json
}

# Sin X-Ray: pediria xray:PutTraceSegments sobre "*" (X-Ray no acota por recurso) y, sin el SDK en el codigo,
# solo mostraria init e invocacion, que ya da la linea REPORT del log. Excepcion justificada en ADR-0039
# nosemgrep: terraform.aws.security.aws-lambda-x-ray-tracing-not-active.aws-lambda-x-ray-tracing-not-active
resource "aws_lambda_function" "this" {
  function_name = "${var.name}-alertas"
  description   = "Recibe las alarmas de CloudWatch por SNS y las manda a Discord (ADR-0031)"
  role          = aws_iam_role.this.arn

  runtime          = "python3.12"
  handler          = "handler.lambda_handler"
  filename         = data.archive_file.codigo.output_path
  source_code_hash = data.archive_file.codigo.output_base64sha256

  # Peor caso en frio: 8 s de Secrets Manager + 5 s de Discord (lambda/alertas/README.md)
  timeout     = 15
  memory_size = 128

  # Sin vpc_config a proposito: fuera de la VPC sale a internet sin depender del NAT (ADR-0010, ADR-0031)
  # Cifradas con la clave administrada por AWS, sin KMS propia: no llevan secretos (el webhook esta en
  # Secrets Manager). Excepcion justificada en ADR-0039
  # nosemgrep: terraform.aws.security.aws-lambda-environment-unencrypted.aws-lambda-environment-unencrypted
  environment {
    variables = {
      WEBHOOK_SECRET_ARN = aws_secretsmanager_secret.webhook.arn
      AMBIENTE           = var.ambiente
      RUNBOOK_URL        = var.runbook_url
    }
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.this.name
  }

  # Que el rol ya tenga sus permisos cuando llegue la primera alarma
  depends_on = [aws_iam_role_policy.permisos]
}

# SNS puede invocar la Lambda, pero solo desde el tema de las alarmas de este ambiente
resource "aws_lambda_permission" "sns" {
  statement_id  = "AllowSNSInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.this.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = var.sns_topic_arn
}

resource "aws_sns_topic_subscription" "lambda" {
  topic_arn = var.sns_topic_arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.this.arn

  depends_on = [aws_lambda_permission.sns]
}
