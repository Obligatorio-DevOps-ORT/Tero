locals {
  # Mantener igual que local.services en infra/main.tf (log groups): si se agrega o se saca un servicio, cambiar las dos listas
  services = ["catalog", "cart", "orders", "checkout", "ui", "admin"]
}

module "ecr" {
  source = "../modules/ecr"

  repository_names = toset([for s in local.services : "tero-${s}"])
  force_delete     = true

  # Cada merge a main publica las 6 imagenes, aunque solo cambie documentacion. Con 10, la imagen de prod (y el
  # rollback de S4-10) aguanta 10 merges sin promover antes de que la lifecycle policy la borre (ADR-0013)
  image_retention_count = 10
}
