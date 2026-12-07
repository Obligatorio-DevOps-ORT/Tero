resource "aws_ecr_repository" "this" {
  for_each = var.repository_names

  name                 = each.value
  image_tag_mutability = "IMMUTABLE"
  force_delete         = var.force_delete

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = {
    Name = each.value
  }
}

resource "aws_ecr_lifecycle_policy" "this" {
  for_each = aws_ecr_repository.this

  repository = each.value.name

  policy = jsonencode({
    rules = [
      {
        # ECR no tiene una accion "conservar": solo borra. Esta regla selecciona las imagenes con un
        # tag de version (v1.0.0, v1.1.0...) y la regla 2 ya no las puede borrar, porque una imagen
        # seleccionada por una regla de mas prioridad queda fuera de las de menos prioridad.
        # Nunca vamos a tener 100 versiones: en la practica no borra nada (ADR-0013).
        # Los SHA son hexadecimales: ninguno empieza con "v"
        rulePriority = 1
        description  = "Conservar las versiones (tags v*)"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["v"]
          countType     = "imageCountMoreThan"
          countNumber   = 100
        }
        action = {
          type = "expire"
        }
      },
      {
        # La regla con tagStatus "any" tiene que tener el rulePriority mas alto, que es la prioridad mas baja
        # (la ultima que se evalua)
        rulePriority = 2
        description  = "Guardar solo las ultimas ${var.image_retention_count} imagenes"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = var.image_retention_count
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}
