locals {
  # Mantener igual que local.services en infra/global/main.tf (repos ECR): si se agrega o se saca un servicio, cambiar las dos listas
  services = ["catalog", "cart", "orders", "checkout", "ui", "admin"]

  # Los 6 services de infra/services.tf, para las alarmas y el dashboard. Con [*], un service que no se crea
  # (count = 0, por ejemplo sin image_tag) da una lista vacia y no aparece. Si se agrega un service nuevo, sumarlo aca
  ecs_service_names = toset(concat(
    module.catalog[*].service_name,
    module.cart[*].service_name,
    module.orders[*].service_name,
    module.checkout[*].service_name,
    module.ui[*].service_name,
    module.admin[*].service_name,
  ))
}

resource "terraform_data" "env_guard" {
  lifecycle {
    precondition {
      condition     = var.env == terraform.workspace
      error_message = "El workspace '${terraform.workspace}' no coincide con el env '${var.env}'"
    }
  }
}

module "network" {
  source = "./modules/network"

  name                 = "tero-${var.env}"
  vpc_cidr             = var.vpc_cidr
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  enable_nat_gateway   = var.enable_nat_gateway
}

module "ecs_cluster" {
  source = "./modules/ecs-cluster"

  name                      = "tero-${var.env}"
  enable_container_insights = var.enable_container_insights
  fargate_base              = var.fargate_base
}

module "rds" {
  source = "./modules/rds"
  count  = var.enable_rds ? 1 : 0

  name                    = "tero-${var.env}"
  private_subnet_ids      = module.network.private_subnet_ids
  security_group_id       = module.network.rds_sg_id
  backup_retention_period = var.db_backup_retention_period
  skip_final_snapshot     = var.db_skip_final_snapshot
  deletion_protection     = var.db_deletion_protection
  log_retention_days      = var.log_retention_days
}

module "secrets" {
  source = "./modules/secrets"

  name                    = "tero-${var.env}"
  recovery_window_in_days = var.secrets_recovery_window_in_days
}

module "logs" {
  source = "./modules/logs"

  name           = "tero-${var.env}"
  services       = toset(concat(local.services, ["init-db"]))
  retention_days = var.log_retention_days
}

module "redis" {
  source = "./modules/redis"
  count  = var.enable_redis ? 1 : 0

  name                     = "tero-${var.env}"
  private_subnet_ids       = module.network.private_subnet_ids
  security_group_id        = module.network.redis_sg_id
  port                     = module.network.redis_port
  snapshot_retention_limit = var.redis_snapshot_retention_limit
}

module "alb" {
  source = "./modules/alb"

  name                = "tero-${var.env}"
  vpc_id              = module.network.vpc_id
  public_subnet_ids   = module.network.public_subnet_ids
  security_group_id   = module.network.alb_sg_id
  deletion_protection = var.alb_deletion_protection
}

module "ecs_iam" {
  source = "./modules/ecs-iam"

  name        = "tero-${var.env}"
  secret_arns = var.enable_rds ? [module.rds[0].master_user_secret_arn] : []
}

module "ecs_iam_admin" {
  source = "./modules/ecs-iam"

  name = "tero-${var.env}-admin"
  secret_arns = concat(
    var.enable_rds ? [module.rds[0].master_user_secret_arn] : [],
    [module.secrets.admin_secret_arn],
  )
}

resource "aws_ecs_task_definition" "init_db" {
  count = var.enable_rds ? 1 : 0

  family                   = "tero-${var.env}-init-db"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = module.ecs_iam.execution_role_arn

  container_definitions = jsonencode([{
    name      = "init-db"
    image     = "public.ecr.aws/docker/library/postgres:16-alpine"
    essential = true
    command   = ["sh", "-c", "printf '%s' \"$INIT_SQL\" | psql -v ON_ERROR_STOP=1"]

    environment = [
      { name = "INIT_SQL", value = file("${path.root}/../init-db.sql") },
      { name = "PGDATABASE", value = "orders" },
      { name = "PGHOST", value = module.rds[0].endpoint },
      { name = "PGPORT", value = tostring(module.rds[0].port) },
      { name = "PGSSLMODE", value = "require" },
    ]

    secrets = [
      { name = "PGPASSWORD", valueFrom = "${module.rds[0].master_user_secret_arn}:password::" },
      { name = "PGUSER", valueFrom = "${module.rds[0].master_user_secret_arn}:username::" },
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = module.logs.log_group_names["init-db"]
        awslogs-region        = var.aws_region
        awslogs-stream-prefix = "init-db"
        mode                  = "non-blocking"
        max-buffer-size       = "25m"
      }
    }
  }])
}

module "alarms" {
  source = "./modules/alarms"

  name              = "tero-${var.env}"
  services          = local.ecs_service_names
  cluster_name      = module.ecs_cluster.cluster_name
  alb_arn_suffix    = module.alb.arn_suffix
  enable_sin_tareas = var.enable_container_insights
}

module "dashboard" {
  source = "./modules/dashboard"
  # Solo donde Container Insights esta prendido (dev y prod): sin el, los graficos de ECS quedan vacios (ADR-0037)
  count = var.enable_container_insights ? 1 : 0

  name           = "tero-${var.env}"
  aws_region     = var.aws_region
  cluster_name   = module.ecs_cluster.cluster_name
  services       = local.ecs_service_names
  alb_arn_suffix = module.alb.arn_suffix
  alarm_arns     = module.alarms.alarm_arns
}

module "alertas" {
  source = "./modules/alertas"

  name          = "tero-${var.env}"
  ambiente      = var.env
  sns_topic_arn = module.alarms.sns_topic_arn
  runbook_url   = "https://github.com/Obligatorio-DevOps-ORT/Tero/blob/main/docs/procedimientos-alarmas.md"

  source_file = "${path.root}/../lambda/alertas/handler.py"
  # Dentro de .terraform/, que ya esta en .gitignore: el zip es un artefacto, no se versiona
  output_path = "${path.root}/.terraform/alertas.zip"

  retention_days          = var.log_retention_days
  recovery_window_in_days = var.secrets_recovery_window_in_days
}
