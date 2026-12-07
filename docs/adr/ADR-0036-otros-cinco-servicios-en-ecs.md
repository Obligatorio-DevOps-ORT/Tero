# ADR-0036: Los otros 5 servicios en ECS: SSL hacia RDS según el driver, estrategia de capacity providers declarada y clientes de Service Connect después de los servidores

- **Estado:** Aceptada
- **Fecha:** 2026-12-04
- **Decisores:** @Mariocgf
- **Tarea / PRs:** S3-11 (#45) y el cierre del hito S3-10 (#44), PR #144

## Contexto

- El [ADR-0033](ADR-0033-servicios-ecs-con-service-connect.md) dejó el módulo `ecs-service`, Service Connect, los dos execution roles y catalog en el código. catalog se aplicó en dev el 2026-12-04, después del merge del #141, con la imagen de ese merge. Faltaban cart, orders, checkout, ui y admin.
- **RDS exige SSL.** El módulo `rds` no define un parameter group, así que la instancia usa el de Postgres 16 por defecto (`rds.force_ssl = 1`). Se confirmó en dev el 2026-12-04: orders, con la imagen de `main` que todavía tenía `sslmode=disable` fijo, falló con `no pg_hba.conf entry ... no encryption`.
- **Cada servicio usa un driver distinto, y `require` no significa lo mismo en todos:**
  - catalog y orders: gorm con pgx (`src/orders/go.mod`). Siguen a libpq: `require` cifra pero no valida el certificado. orders tenía `sslmode=disable` fijo en `buildDSN` (`src/orders/main.go`);
  - cart: `psycopg2-binary` 2.9.9 (`src/cart/requirements.txt:5`), que trae su propia libpq. No pasa `sslmode` (`src/cart/app/postgres_service.py:10-16`), así que lo toma de `PGSSLMODE`;
  - admin: `pg` 8.23.1 (`src/admin/package-lock.json`). Los `Pool` no pasan `ssl` (`src/admin/src/app.ts:44-45`), así que `pg` lee `PGSSLMODE`. En `pg`, `require` se convierte en `ssl: true`, que **valida el certificado** contra las CAs que trae Node. La CA de RDS es privada de AWS (por eso AWS distribuye su propio bundle de certificados), así que se espera que `require` falle; no se probó en dev. `no-verify` se convierte en `{ rejectUnauthorized: false }`: cifra sin validar (`lib/connection-parameters.js` de `pg` 8.23.1).
- **El plan fallaba después del primer `apply` de catalog**, con `force_new_deployment should be true when capacity_provider_strategy is being updated`. El service no declaraba estrategia, ECS le copió la del cluster al crearlo (`aws ecs describe-services` devolvió `FARGATE` con base 0 y peso 0, y `FARGATE_SPOT` con base 0 y peso 1), y el provider intentaba sacarla. `terraform state show` no la mostraba: aparece recién en el refresh.
- **Service Connect y el orden de creación.** Después del `apply`, ui devolvía 504 en `/api/carts/*`, con `ENOTFOUND` hacia `http://carts:8080` en sus logs, mientras catalog respondía bien. La task de ui arrancó a las 14:21:10 (UTC) y la de cart a las 14:21:15, en el mismo `apply`. La documentación de AWS (*Service Connect considerations*) lo explica: "You must redeploy existing services before the applications can resolve new endpoints". Cada task se queda con los endpoints que existían cuando arrancó.
- **"Running" no es "sano".** orders sin SSL se reiniciaba cada ~30 s (6 intentos de 5 s, `src/orders/main.go:70-80`), pero `describe-services` mostraba `running = 1` y el deploy `COMPLETED`. Un service sin target group ni `healthCheck` de contenedor cuenta como sano mientras el proceso corre.
- checkout ya manejaba `rediss://` (`src/checkout/src/checkout/checkout.module.ts`) y usa la misma URL para leer si no hay reader (`:42-44`). Redis en dev estaba apagado (`enable_redis` por defecto en `false`).

## Decisión

1. **Cinco llamadas al módulo `ecs-service`** en un archivo nuevo, `infra/services.tf`, junto con catalog y el `data "aws_ecr_repository"`, que se mueven desde `main.tf`. `main.tf` queda con la infraestructura base y la task de `init-db`. Cambiar de archivo no cambia las direcciones (`module.catalog[0]`), así que el state no se toca y no hace falta `moved`.

   | Servicio | Nombre en Service Connect | Execution role | Target group | SSL hacia RDS | Se crea si |
   | --- | --- | --- | --- | --- | --- |
   | cart | `carts` | general | no | `PGSSLMODE=require` | `enable_rds` y `image_tag` |
   | orders | `orders` | general | no | `RETAIL_ORDERS_PERSISTENCE_SSLMODE=require` | `enable_rds` y `image_tag` |
   | checkout | `checkout` | general | no | no usa Postgres | `enable_rds`, `enable_redis` e `image_tag` |
   | ui | `ui` | general | `ui` | no usa Postgres | `enable_rds` y `image_tag` |
   | admin | `admin` | admin | `admin` | `PGSSLMODE=no-verify` | `enable_rds` y `image_tag` |

   - las variables salen del `docker-compose.yml`, con el endpoint de RDS en lugar de `db:5432` y la URL de Redis del output `module.redis[0].url` (`rediss://`, [ADR-0030](ADR-0030-redis-en-elasticache.md));
   - usuario y contraseña de Postgres por el bloque `secrets`, desde el secreto que administra RDS, también en admin (`DB_USER`), aunque en el compose sea texto. Los `ADMIN_*` salen de `tero-<env>/admin` con las claves `username`, `password` y `jwt_secret` ([ADR-0027](ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md));
   - ui recibe los 4 endpoints explícitos, aunque coinciden con los defaults de `src/ui/src/app.ts:16-19`. ui y admin se registran en el namespace aunque nadie los llame: no molesta y evita un modo "solo cliente" en el módulo.
2. **`sslmode` configurable en orders**, igual que catalog: `RETAIL_ORDERS_PERSISTENCE_SSLMODE`, por defecto `disable` (el compose local sigue igual) y `require` en ECS.
3. **admin con `PGSSLMODE=no-verify`**, sin tocar código. Es el mismo nivel que los otros: cifrado sin validar el certificado.
4. **La estrategia de capacity providers se declara en el service**, con una sola definición. El módulo `ecs-cluster` la arma en `local.default_capacity_provider_strategy` (`FARGATE` con `base = var.fargate_base` y peso 0, `FARGATE_SPOT` con peso 1), la usa como default del cluster y la exporta en el output `default_capacity_provider_strategy`. `ecs-service` la recibe en la variable obligatoria `capacity_provider_strategy`. Es un `local` y no el atributo del recurso para que el valor se conozca en el `plan` de un ambiente nuevo. Esto cambia el punto 1 del ADR-0033 ("sin `capacity_provider_strategy`").
5. **Los clientes de Service Connect se crean después de los servidores**, con `depends_on`: checkout después de orders, y ui después de catalog, cart, orders y checkout. En el código no hay ninguna referencia entre ellos (los endpoints son strings), así que sin `depends_on` Terraform los crea en paralelo. admin no lo necesita: va directo a RDS.
6. **`enable_redis = true` en `dev.tfvars`**, por la misma razón que `enable_rds` en el [ADR-0033](ADR-0033-servicios-ecs-con-service-connect.md): si fuera un `-var`, un `apply` sin el flag borraría Redis.
7. **`readonly_root_filesystem = true` en orders**, que usa la misma imagen final que catalog (`distroless/static-debian12:nonroot`, `src/orders/Dockerfile:23`). En cart, checkout, ui y admin queda en `false` (el default del módulo) hasta probar que no escriben en disco.

## Alternativas consideradas

**SSL entre admin y RDS**

| Opción | A favor | En contra |
| --- | --- | --- |
| **`PGSSLMODE=no-verify` (elegida)** | Sin cambios de código ni de imagen; el mismo nivel que catalog, orders y cart | No valida que el servidor sea RDS |
| `PGSSLMODE=require` y el bundle de CA de RDS en la imagen, con `NODE_EXTRA_CA_CERTS` | Valida el certificado | Cambia el Dockerfile de admin; admin quedaría distinto de los otros 3; la imagen recién existe después del merge |
| `PGSSLMODE=require` solo | Parece lo obvio | En `pg`, `require` valida el certificado y la CA de RDS no está en la lista de Node: se espera que falle (no se probó) |

**Estrategia de capacity providers en el service**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Declararla con el output del cluster (elegida)** | Una sola definición; el código dice lo que corre; el `plan` da "No changes" | Toca los módulos `ecs-cluster` y `ecs-service` |
| Repetir los valores en `ecs-service` | Menos cambios | Dos lugares con la misma regla: si se desalinean, vuelve el error |
| `lifecycle { ignore_changes = [capacity_provider_strategy] }` | Una línea | El código dice "sin estrategia" y AWS tiene otra; esconde la configuración |
| `launch_type = "FARGATE"` | Simple | Reemplaza el service y pierde Fargate Spot ([ADR-0017](ADR-0017-capacity-providers.md)) |

**Dónde escribir los services**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Un archivo `services.tf`, una llamada por servicio (elegida)** | Sin riesgo para el state; cada bloque se lee solo | Se repiten unas 8 líneas comunes por servicio |
| Un solo `module "services"` con `for_each` sobre un mapa | Sin repetición; agregar un servicio es una entrada | Hace falta `moved` desde `module.catalog[0]`; `one()` para cuando RDS o Redis están apagados; el ahorro es de un 30 a 40 % de líneas |

**Orden de Service Connect**

| Opción | A favor | En contra |
| --- | --- | --- |
| **`depends_on` en los clientes (elegida)** | Funciona al recrear un ambiente (dev el 16/12, test y prod en S4-01) | checkout espera a orders y ui espera a los otros 4: el `apply` de un ambiente nuevo tarda más |
| Redesplegar a mano los clientes después del `apply` | Sin código | Hay que acordarse cada vez que se crea un ambiente |

## Consecuencias

- **Lo bueno:**
  - 5 de los 6 servicios corren en dev; ui y admin, detrás del ALB. Probado el 2026-12-04: la tienda lista el catálogo y el carrito funciona (después de redesplegar ui); admin hace login y da de alta, edita y borra productos contra RDS; cart conecta a RDS con SSL al arrancar. checkout guarda y lee el checkout en Redis con TLS: `POST /checkout/<id>/update` respondió 201 (escribe en Redis) y el `submit` leyó el checkout de Redis antes de llamar a orders, sin `error de conexión con Redis`. El log de arranque (`Using redis persistence with TLS`) no alcanzaba para probarlo, porque el cliente de Redis se crea con el primer request (`src/checkout/src/checkout/repositories/RedisCheckoutRepository.ts`). El `submit` terminó en 503 de orders, que estaba en 0 tasks: checkout resolvió `orders` por Service Connect;
  - un `plan` después del `apply` da "No changes", también en el service de catalog que ya existía.
- **Lo que aceptamos:**
  - **orders no se probó en AWS antes del merge**: la imagen con el `sslmode` configurable existe recién cuando el CI la publica desde `main`. Con la imagen anterior orders se reiniciaba en loop, así que se bajó a 0 tasks (`aws ecs update-service --desired-count 0`) hasta el `apply` con el SHA del merge. Mientras tanto no se pueden confirmar compras, y el `plan` muestra ese drift (`desired_count` de 0 a 1);
  - **ningún servicio valida el certificado de RDS**. Dentro de la VPC, con el SG de RDS abierto solo para el SG `ecs`, el riesgo es bajo;
  - **"running" no es "sano"** en los services sin target group (catalog, cart, orders, checkout). `aws ecs wait services-stable` puede terminar bien con un service que se reinicia en loop. catalog y orders son distroless y no admiten un `healthCheck` de contenedor;
  - **un servicio nuevo en el namespace obliga a redesplegar sus clientes**. El deploy por SHA ([ADR-0019](ADR-0019-imagenes-etiquetadas-con-sha.md)) crea una task definition nueva en cada service, así que en un deploy normal todas las tasks se reemplazan;
  - **checkout y ui usan el execution role general**, que puede leer el secreto de RDS aunque no usen Postgres (ya aceptado en el ADR-0033);
  - **admin se cae con un error de base de datos** (#120): sin la tabla `orders` (orders nunca migró), la pantalla de órdenes tira el proceso y el ALB devuelve 503 hasta que ECS lo levanta. Queda resuelto en la práctica cuando orders migra, ~~pero el bug sigue abierto en #120~~. Corregido en S4-20 (#120): admin responde 500 y sigue funcionando.
- **Qué haría cambiar esta decisión:**
  - que se exija validar el certificado: `verify-full` en los drivers de Go y Python, y `require` con el bundle de CA en admin;
  - que se agreguen más servicios: ahí conviene pasar a `for_each`.
- **Pendientes:**
  - **Hecho (2026-12-04): la verificación después del merge.** Dev se despliega desde el pipeline en cada push a `main` (#142), y cart volvió a funcionar con las dependencias fijadas en #145. Con la imagen `675546b`, Newman (#146) hizo la compra completa (catálogo, carrito, checkout y orden, con `201`), la orden aparece en admin y en #44 está la consulta de Logs Insights sobre los 6 log groups, con los requests de orders (en cart, el campo `service` dice `carts`). La captura de catalog ya estaba en #44 desde antes del merge;
  - **Hecho:** el PR de alarmas (S4-07, #143) se mergeó después que este y suma los 6 services a la alarma de "sin tareas" (`module.alarms`, en `infra/main.tf`).

- **Mejoras futuras (no se hicieron):**
  - probar `readonly_root_filesystem` en cart, checkout, ui y admin (hoy solo lo tienen catalog y orders).

## Uso de IA

Redactado con apoyo de Claude (Anthropic) a partir de la implementación del PR, de las pruebas en dev y de la documentación de AWS y de `node-postgres`. Las decisiones las tomó y revisó @Mariocgf.
