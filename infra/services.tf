# Services de ECS: una llamada al módulo ecs-service por servicio (S3-04, S3-11).
# Sin image_tag no se crea ninguno, y si ya existían se borran (ADR-0033).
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
  capacity_provider_strategy    = module.ecs_cluster.default_capacity_provider_strategy
}

module "cart" {
  source = "./modules/ecs-service"
  count  = var.enable_rds && var.image_tag != null ? 1 : 0

  name_prefix    = "tero-${var.env}"
  service_name   = "cart"
  discovery_name = "carts"
  image          = "${data.aws_ecr_repository.this["cart"].repository_url}:${var.image_tag}"

  environment = {
    CART_PERSISTENCE_PROVIDER = "postgres"
    CART_POSTGRES_HOST        = module.rds[0].endpoint
    CART_POSTGRES_PORT        = "${module.rds[0].port}"
    CART_POSTGRES_DB          = "cartdb"
    PORT                      = "8080"
    PGSSLMODE                 = "require"
  }

  secrets = {
    CART_POSTGRES_USER     = "${module.rds[0].master_user_secret_arn}:username::"
    CART_POSTGRES_PASSWORD = "${module.rds[0].master_user_secret_arn}:password::"
  }

  execution_role_arn            = module.ecs_iam.execution_role_arn
  cluster_arn                   = module.ecs_cluster.cluster_arn
  service_connect_namespace_arn = module.ecs_cluster.service_connect_namespace_arn
  subnet_ids                    = module.network.private_subnet_ids
  security_group_ids            = [module.network.ecs_sg_id]
  log_group_name                = module.logs.log_group_names["cart"]
  aws_region                    = var.aws_region
  capacity_provider_strategy    = module.ecs_cluster.default_capacity_provider_strategy
}

module "orders" {
  source = "./modules/ecs-service"
  count  = var.enable_rds && var.image_tag != null ? 1 : 0

  name_prefix              = "tero-${var.env}"
  service_name             = "orders"
  image                    = "${data.aws_ecr_repository.this["orders"].repository_url}:${var.image_tag}"
  readonly_root_filesystem = true

  environment = {
    GIN_MODE                           = "release"
    RETAIL_ORDERS_PERSISTENCE_ENDPOINT = "${module.rds[0].endpoint}:${module.rds[0].port}"
    RETAIL_ORDERS_PERSISTENCE_NAME     = "orders"
    RETAIL_ORDERS_PERSISTENCE_SSLMODE  = "require"
  }

  secrets = {
    RETAIL_ORDERS_PERSISTENCE_USERNAME = "${module.rds[0].master_user_secret_arn}:username::"
    RETAIL_ORDERS_PERSISTENCE_PASSWORD = "${module.rds[0].master_user_secret_arn}:password::"
  }

  execution_role_arn            = module.ecs_iam.execution_role_arn
  cluster_arn                   = module.ecs_cluster.cluster_arn
  service_connect_namespace_arn = module.ecs_cluster.service_connect_namespace_arn
  subnet_ids                    = module.network.private_subnet_ids
  security_group_ids            = [module.network.ecs_sg_id]
  log_group_name                = module.logs.log_group_names["orders"]
  aws_region                    = var.aws_region
  capacity_provider_strategy    = module.ecs_cluster.default_capacity_provider_strategy
}

module "checkout" {
  source     = "./modules/ecs-service"
  count      = var.enable_rds && var.enable_redis && var.image_tag != null ? 1 : 0
  # checkout llama a orders por Service Connect: orders se crea primero, porque una
  # task solo resuelve los endpoints que existían cuando arrancó
  depends_on = [module.orders]

  name_prefix  = "tero-${var.env}"
  service_name = "checkout"
  image        = "${data.aws_ecr_repository.this["checkout"].repository_url}:${var.image_tag}"

  environment = {
    RETAIL_CHECKOUT_PERSISTENCE_PROVIDER  = "redis"
    RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL = module.redis[0].url
    RETAIL_CHECKOUT_ENDPOINTS_ORDERS      = "http://orders:8080"
  }

  execution_role_arn            = module.ecs_iam.execution_role_arn
  cluster_arn                   = module.ecs_cluster.cluster_arn
  service_connect_namespace_arn = module.ecs_cluster.service_connect_namespace_arn
  subnet_ids                    = module.network.private_subnet_ids
  security_group_ids            = [module.network.ecs_sg_id]
  log_group_name                = module.logs.log_group_names["checkout"]
  aws_region                    = var.aws_region
  capacity_provider_strategy    = module.ecs_cluster.default_capacity_provider_strategy
}

module "ui" {
  source     = "./modules/ecs-service"
  count      = var.enable_rds && var.image_tag != null ? 1 : 0
  # ui llama a los otros 4 por Service Connect: se crea al final, porque una task solo
  # resuelve los endpoints que existían cuando arrancó (los clientes después de los servidores)
  depends_on = [module.catalog, module.cart, module.orders, module.checkout]

  name_prefix  = "tero-${var.env}"
  service_name = "ui"
  image        = "${data.aws_ecr_repository.this["ui"].repository_url}:${var.image_tag}"

  environment = {
    RETAIL_UI_ENDPOINTS_CATALOG  = "http://catalog:8080"
    RETAIL_UI_ENDPOINTS_CARTS    = "http://carts:8080"
    RETAIL_UI_ENDPOINTS_CHECKOUT = "http://checkout:8080"
    RETAIL_UI_ENDPOINTS_ORDERS   = "http://orders:8080"
  }

  target_group_arn = module.alb.target_group_arns["ui"]

  execution_role_arn            = module.ecs_iam.execution_role_arn
  cluster_arn                   = module.ecs_cluster.cluster_arn
  service_connect_namespace_arn = module.ecs_cluster.service_connect_namespace_arn
  subnet_ids                    = module.network.private_subnet_ids
  security_group_ids            = [module.network.ecs_sg_id]
  log_group_name                = module.logs.log_group_names["ui"]
  aws_region                    = var.aws_region
  capacity_provider_strategy    = module.ecs_cluster.default_capacity_provider_strategy
}

module "admin" {
  source = "./modules/ecs-service"
  count  = var.enable_rds && var.image_tag != null ? 1 : 0

  name_prefix  = "tero-${var.env}"
  service_name = "admin"
  image        = "${data.aws_ecr_repository.this["admin"].repository_url}:${var.image_tag}"

  environment = {
    DB_HOST   = module.rds[0].endpoint
    DB_PORT   = "${module.rds[0].port}"
    PGSSLMODE = "no-verify"
  }

  secrets = {
    DB_USER          = "${module.rds[0].master_user_secret_arn}:username::"
    DB_PASSWORD      = "${module.rds[0].master_user_secret_arn}:password::"
    ADMIN_USERNAME   = "${module.secrets.admin_secret_arn}:username::"
    ADMIN_PASSWORD   = "${module.secrets.admin_secret_arn}:password::"
    ADMIN_JWT_SECRET = "${module.secrets.admin_secret_arn}:jwt_secret::"
  }

  target_group_arn = module.alb.target_group_arns["admin"]

  execution_role_arn            = module.ecs_iam_admin.execution_role_arn
  cluster_arn                   = module.ecs_cluster.cluster_arn
  service_connect_namespace_arn = module.ecs_cluster.service_connect_namespace_arn
  subnet_ids                    = module.network.private_subnet_ids
  security_group_ids            = [module.network.ecs_sg_id]
  log_group_name                = module.logs.log_group_names["admin"]
  aws_region                    = var.aws_region
  capacity_provider_strategy    = module.ecs_cluster.default_capacity_provider_strategy
}
