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

`baseUrl` es la única variable que cambia entre ambientes: contra dev o test se pasa la URL del ALB.

Por qué `host.docker.internal` y no `localhost`: Newman corre dentro de su propio contenedor, y ahí `localhost` es el contenedor de Newman, no tu máquina. `host.docker.internal` apunta a la máquina donde está levantado `docker compose`. El environment `local` trae `http://localhost:8080` para usar la colección desde Postman, que sí corre en tu máquina.

También se puede importar en Postman: la colección y el environment `local`.

## En el pipeline

La colección corre dentro de los jobs "Despliegue a dev" y "Promoción a test", contra el ALB de cada ambiente y después de su despliegue ([ADR-0039](../../docs/adr/ADR-0039-promocion-a-test-y-prod.md)). Tiene un límite de 10 minutos, y el reporte JUnit queda como artifact (`reporte-newman-dev` y `reporte-newman-test`). En prod no corre, porque crearía datos de prueba: ahí hay una prueba de humo que solo hace `GET`.

Cada corrida deja datos de prueba en dev y en test: un carrito por corrida (`customerId` con prefijo `postman-`) y una orden a nombre de "Prueba Postman" (`prueba@example.com`). Se reconocen por esos valores y no afectan a nadie.