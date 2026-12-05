# Tests funcionales (Postman / Newman)

Colección **Tero** con el flujo de compra completo, a través de `ui` (la misma entrada que el ALB en AWS):

| Request | Qué valida |
| --- | --- |
| Ver catálogo | `GET /api/catalog/products` responde 200 con al menos un producto |
| Agregar al carrito | `POST /api/carts/{customerId}/items` responde 201 con el producto agregado |
| Cargar datos del pedido | `POST /api/checkout/{customerId}/update` responde 201 |
| Confirmar pedido | `POST /api/checkout/{customerId}/submit` responde 201 con la orden y el producto |

Cada corrida usa un `customerId` nuevo y toma el primer producto del catálogo, así no depende de datos fijos.

## Correr en local

Con la app levantada (`docker compose up -d`), desde la raíz del repo:

```
docker run --rm -v "$PWD/tests/postman:/etc/newman" postman/newman:6.1.3-alpine \
  run tero.postman_collection.json -e local.postman_environment.json \
  --env-var baseUrl=http://host.docker.internal:8080
```

En Git Bash de Windows: anteponer `MSYS_NO_PATHCONV=1` y usar `$(pwd -W)` en lugar de `$PWD`.

`baseUrl` es la única variable que cambia entre ambientes: contra Dev se pasa la URL del ALB.

También se puede importar en Postman: la colección y el environment `local`.

## En el pipeline

El job "Tests funcionales en dev (Newman)" corre la colección contra el ALB de dev después de cada despliegue (ADR-0034), y guarda el reporte JUnit como artifact (`reporte-newman`).

Cada corrida deja datos de prueba en dev: un carrito por corrida (`customerId` con prefijo `postman-`) y una orden a nombre de "Prueba Postman" (`prueba@example.com`). Se reconocen por esos valores y no afectan a nadie.