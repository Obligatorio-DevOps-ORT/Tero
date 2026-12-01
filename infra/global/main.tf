locals {
  # Mantener igual que local.services en infra/main.tf (log groups): si se agrega o se saca un servicio, cambiar las dos listas
  services = ["catalog", "cart", "orders", "checkout", "ui", "admin"]
}

module "ecr" {
  source = "../modules/ecr"

  repository_names = toset([for s in local.services : "tero-${s}"])
  force_delete     = true
}
