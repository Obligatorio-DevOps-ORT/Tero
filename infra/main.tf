locals {
  # Mantener igual que local.services en infra/global/main.tf (repos ECR): si se agrega o se saca un servicio, cambiar las dos listas
  services = ["catalog", "cart", "orders", "checkout", "ui", "admin"]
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

data "aws_ecr_repository" "this" {
  for_each = toset(local.services)

  name = "tero-${each.key}"
}

module "catalog" {
  source = "./modules/ecs-service"
  count  = var.enable_rds && var.image_tag != null ? 1 : 0

  name_prefix              = "tero-${var.env}"
  service_name             = "catalog"
  image                    = "${data.aws_ecr_repository.this["catalog"].repository_url}:${var.image_tag}"
  readonly_root_filesystem = true

  environment = {
    GIN_MODE                            = "release"
    RETAIL_CATALOG_PERSISTENCE_PROVIDER = "postgres"
    RETAIL_CATALOG_PERSISTENCE_ENDPOINT = "${module.rds[0].endpoint}:${module.rds[0].port}"
    RETAIL_CATALOG_PERSISTENCE_DB_NAME  = "catalogdb"
    RETAIL_CATALOG_PERSISTENCE_SSLMODE  = "require"
  }

  secrets = {
    RETAIL_CATALOG_PERSISTENCE_USER     = "${module.rds[0].master_user_secret_arn}:username::"
    RETAIL_CATALOG_PERSISTENCE_PASSWORD = "${module.rds[0].master_user_secret_arn}:password::"
  }

  execution_role_arn            = module.ecs_iam.execution_role_arn
  cluster_arn                   = module.ecs_cluster.cluster_arn
  service_connect_namespace_arn = module.ecs_cluster.service_connect_namespace_arn
  subnet_ids                    = module.network.private_subnet_ids
  security_group_ids            = [module.network.ecs_sg_id]
  log_group_name                = module.logs.log_group_names["catalog"]
  aws_region                    = var.aws_region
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
  # Solo los servicios que existen en ECS: una alarma de un servicio no desplegado queda en ALARM para siempre.
  # En S3-11, sumar los otros 5 (por ejemplo concat(module.catalog[*].service_name, module.cart[*].service_name, ...))
  services          = toset(module.catalog[*].service_name)
  cluster_name      = module.ecs_cluster.cluster_name
  alb_arn_suffix    = module.alb.arn_suffix
  enable_sin_tareas = var.enable_container_insights
}
