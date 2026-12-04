output "execution_role_arn" {
  description = "ARN del execution role compartido por las task definitions de ECS"
  value       = aws_iam_role.execution.arn
}
