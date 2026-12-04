env                       = "dev"
vpc_cidr                  = "10.0.0.0/16"
public_subnet_cidrs       = ["10.0.1.0/24", "10.0.2.0/24"]
private_subnet_cidrs      = ["10.0.11.0/24", "10.0.12.0/24"]
enable_nat_gateway        = false
log_retention_days        = 7
enable_rds                = true
enable_container_insights = true
