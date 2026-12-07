# Observabilidad: métricas y logs de los servicios

> Este documento tiene tres partes: las **métricas** con Container Insights (S4-05, secciones 1 a 5), los **logs centralizados** en CloudWatch Logs (S3-12 y S3-13, secciones 6 a 8, más abajo en [Logs centralizados](#logs-centralizados)) y el **dashboard** de CloudWatch (S4-06, sección 9, en [Dashboard](#dashboard)).

Evidencia de la tarea **S4-05** (issue [#57](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/57)): recolectar métricas de CPU, memoria y red de los 6 microservicios desplegados en ECS. Cubre la sección 8 de la letra ("Recolectar métricas de infraestructura (CPU, memoria, red)") y la observación 6 del auditor (métricas sin recolectar).

- **Ambiente:** dev (cluster `tero-dev`, región `us-east-2`)
- **Fecha de la verificación:** 04/12/2026, entre las 21:00 y las 22:10 (hora de Uruguay, UTC-03:00)
- **Cómo se prende:** `enable_container_insights = true` en `infra/envs/dev.tfvars` (desde el [PR #143](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/143)). El módulo `infra/modules/ecs-cluster` lo traduce a la opción `containerInsights = "enabled"` del cluster. Por defecto está apagado y solo se prende en dev y prod (ADR-0018 y ADR-0035).

## Qué métricas se recolectan

Container Insights publica las métricas en el namespace `ECS/ContainerInsights`, por cluster (`ClusterName`) y por servicio (`ServiceName`). Las que pide la letra:

| Pide la letra | Métrica | Unidad |
| --- | --- | --- |
| CPU | `CpuUtilized` (usada) y `CpuReserved` (reservada) | Unidades de CPU (1024 = 1 vCPU) |
| Memoria | `MemoryUtilized` (usada) y `MemoryReserved` (reservada) | MiB (la consola dice "Megabytes", pero son MiB) |
| Red | `NetworkRxBytes` (entrada) y `NetworkTxBytes` (salida) | Bytes por segundo |

Además se publican `RunningTaskCount`, `DesiredTaskCount` y `PendingTaskCount` (cantidad de tareas, la base de las alarmas `sin-tareas` de S4-07), `DeploymentCount` y métricas de disco (`EphemeralStorage…`, `Storage…Bytes`).

Un servicio que no tiene tareas corriendo no publica métricas: por eso las alarmas `sin-tareas` tratan la falta de datos como alarma (ADR-0035).

## Verificación con el AWS CLI (CloudShell)

Los comandos se corrieron en AWS CloudShell, que usa la sesión de la consola y no necesita claves de acceso.

### 1. Container Insights está prendido en el cluster

```bash
aws ecs describe-clusters --clusters tero-dev --include SETTINGS \
  --query "clusters[0].settings" --output table
```

Resultado: `containerInsights | enabled`.

![Container Insights prendido en tero-dev](01-cloudshell-container-insights-prendido.png)

### 2. Qué métricas existen para el cluster

```bash
aws cloudwatch list-metrics --namespace ECS/ContainerInsights \
  --dimensions Name=ClusterName,Value=tero-dev \
  --query "Metrics[].MetricName" --output text | tr '\t' '\n' | sort -u
```

`tr` pasa los tabs a saltos de línea y `sort -u` saca los nombres repetidos (cada métrica aparece una vez por servicio). Están las seis de CPU, memoria y red de la tabla de arriba.

![Métricas disponibles en ECS/ContainerInsights](02-cloudshell-metricas-disponibles.png)

### 3. Llegan datos de los 6 servicios

`list-metrics` muestra métricas que recibieron datos en las últimas 2 semanas, aunque hayan dejado de llegar. Para comprobar que llegan ahora, se piden los valores de los últimos 15 minutos:

```bash
INICIO=$(date -u -d '-15 minutes' +%Y-%m-%dT%H:%M:%SZ)
FIN=$(date -u +%Y-%m-%dT%H:%M:%SZ)
for s in catalog cart orders checkout ui admin; do
  for m in CpuUtilized MemoryUtilized NetworkRxBytes; do
    v=$(aws cloudwatch get-metric-statistics --namespace ECS/ContainerInsights \
      --metric-name $m --dimensions Name=ClusterName,Value=tero-dev Name=ServiceName,Value=$s \
      --start-time $INICIO --end-time $FIN --period 300 --statistics Average \
      --query "Datapoints[-1].Average" --output text)
    echo "$s  $m  $v"
  done
done
```

Los 6 servicios devuelven valores (ninguno `None`). Todos reservan 256 unidades de CPU (0,25 vCPU) y 512 MiB de memoria (valores por defecto de `infra/modules/ecs-service`), así que los porcentajes salen de dividir por esos números:

| Servicio | CPU usada | % de lo reservado | Memoria usada | % de lo reservado | Red de entrada |
| --- | --- | --- | --- | --- | --- |
| catalog | 8,8 | ~3 % | 49 MiB | ~10 % | 10,8 B/s |
| orders | 9,3 | ~4 % | 51 MiB | ~10 % | 5,4 B/s |
| cart | 9,7 | ~4 % | 91 MiB | ~18 % | 0,8 B/s |
| checkout | 6,0 | ~2 % | 83 MiB | ~16 % | 1,2 B/s |
| ui | 8,8 | ~3 % | 70 MiB | ~14 % | 122,2 B/s |
| admin | 6,4 | ~2 % | 65 MiB | ~13 % | 62,0 B/s |

![Datos de CPU, memoria y red por servicio](03-cloudshell-datos-por-servicio.png)

## Verificación en la consola (CloudWatch → Container Insights)

### 4. Resumen del cluster

Cluster `tero-dev` con 3 % de CPU y 13 % de memoria en promedio, 6 tareas deseadas y 6 corriendo, y 6 alarmas en OK en la fila "Service": son las 6 alarmas `sin-tareas` de S4-07, una por servicio (la alarma `alb-5xx` es del ALB, no de un servicio, y no aparece en este resumen).

![Resumen de Container Insights](04-container-insights-resumen.png)

### 5. CPU, memoria y red por servicio

Vista **Performance monitoring → Services** del cluster `tero-dev`, última hora, hora local. Antes de la captura se hicieron varios pedidos en la tienda de dev: el pico de red de las 21:30 es ese tráfico, y ui es el que más sube porque es la entrada de todos los pedidos. Los valores coinciden con los del CLI: CPU con promedios de entre 2,4 % y 3,8 % y picos de hasta 4,5 %, y memoria de entre 9,7 % y 17,8 %. La consola calcula el porcentaje con la misma cuenta (usado / reservado): por ejemplo, cart usa 91 MiB de 512, que da el 17,8 % del gráfico.

![CPU, memoria y red por servicio](05-container-insights-servicios.png)

## Cómo leer los resultados

- **CPU:** casi en reposo (menos de 5 %), lo esperable en dev sin usuarios. Con los pedidos aparece un pico chico.
- **Memoria:** estable; no cambia por atender unas pocas requests. Subiría con carga sostenida o con una pérdida de memoria. Los servicios en Go (catalog y orders) son los más livianos y cart (Python) y checkout (NestJS) los más pesados, porque Python y Node cargan su intérprete (ver la comparación de imágenes de S2-15).
- **Red:** ui y admin reciben tráfico aunque nadie use la tienda, por los health checks del ALB contra `/health` (ADR-0032). Los servicios internos solo reciben tráfico cuando hay pedidos.
- **Dimensionamiento:** con picos de menos de 5 % de CPU y ~18 % de memoria, el tamaño mínimo de Fargate (256/512) alcanza de sobra en dev.

## Lo que queda afuera

- **Container Insights con observabilidad mejorada (enhanced):** agrega métricas por tarea y por contenedor. Como publica muchas más métricas, cuesta más créditos, y la letra se cumple con métricas por servicio. Por eso la consola muestra "Metrics cannot be displayed" en los cuadros de Tasks y Containers.
- **Container Health en 0:** las task definitions no tienen health check dentro del contenedor (catalog y orders usan imágenes distroless, sin shell ni `curl`). La salud se controla con el health check del ALB (ui y admin) y con las alarmas `sin-tareas` (los 6 servicios).
- **Métricas de aplicación (`/metrics` de Prometheus en cart, orders y catalog):** no se recolectan. La tarea S4-19 no se hizo y quedó como deuda O en [`docs/observaciones-auditor.md`](../observaciones-auditor.md); el motivo está en el [ADR-0037](../adr/ADR-0037-metricas-y-dashboard-de-cloudwatch.md). Container Insights no las lee.
- **Dashboard propio:** ya no queda afuera. Lo creó la tarea S4-06 (issue [#58](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/58)) con Terraform, a partir de estas métricas: módulo `infra/modules/dashboard` y [ADR-0037](../adr/ADR-0037-metricas-y-dashboard-de-cloudwatch.md). Las capturas con tráfico están en la [sección 9](#dashboard).

## Logs centralizados

Evidencia de la sección 8 de la letra (logs de todos los servicios en una plataforma única, con un formato estructurado que permita buscar y filtrar) para las tareas **S3-12** (logs a CloudWatch, [PR #121](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/121)) y **S3-13** (logs en JSON, [PR #119](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/119)). La verificación se hizo en dev al cerrar el hito S3-10, en el issue [#44](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/44), entre el 29/11 y el 05/12. Las capturas se copiaron acá desde los comentarios del issue para que queden en el repositorio.

| | |
| --- | --- |
| **Plataforma** | CloudWatch Logs, con un log group por servicio y ambiente: `/ecs/tero-<env>/<servicio>` ([ADR-0024](../adr/ADR-0024-logs-en-cloudwatch.md)). Más `/ecs/tero-<env>/init-db` (la tarea que crea las bases) y `/aws/rds/instance/tero-<env>-postgres/postgresql` (los logs de la base) |
| **Formato** | Una línea JSON por evento con un esquema común a los 6 servicios: `time` (UTC), `level` (`INFO`, `WARN` o `ERROR`), `msg` y `service`; en cada request además `method`, `path` (sin la query), `status` y `duration_ms` ([ADR-0023](../adr/ADR-0023-formato-comun-de-logs.md)). No se registran `/health`, cuerpos, cookies, headers ni IP |
| **Retención** | 7 días en dev y test, 30 días en prod (`log_retention_days` de cada `.tfvars`) |
| **Cómo se consulta** | CloudWatch → **Logs Insights** → elegir uno o varios log groups, el rango de tiempo, y correr una consulta. Como el JSON ya viene separado en campos, CloudWatch los reconoce solo y se puede filtrar y agrupar por cualquiera |

Detalle a tener en cuenta: el log group de cart es `/ecs/tero-<env>/cart` (como la carpeta y el repositorio de ECR), pero en el JSON el campo `service` dice `carts`, que es el nombre del servicio en la red.

### 6. Cada línea llega separada en campos

```
fields @timestamp, service, level, msg, method, path, status, duration_ms
| sort @timestamp desc
```

Log group `/ecs/tero-dev/catalog`, 04/12/2026 entre las 11:35 y las 11:55 (hora de Uruguay; la consola muestra la hora en UTC, 14:35 a 14:55), con catalog recién desplegado en ECS ([PR #141](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/141)). Después de navegar la tienda aparecen los `GET` a `/catalog/products` y `/catalog/tags`, todos con `200`. Cada campo sale en su propia columna: no hay texto libre que parsear ni líneas `[GIN-debug]` (catalog corre con `GIN_MODE=release`).

![Logs Insights: los logs de catalog separados en campos](06-logs-insights-campos-separados.png)

### 7. Los 6 servicios en una misma consulta

Con los 6 log groups elegidos a la vez:

```
filter msg = "request"
| stats count(*) as requests by service, method, status
| sort service asc
```

04/12/2026 alrededor de las 21:00 (hora de Uruguay; 00:00 UTC en la consola), con los 6 servicios en la imagen `675546b` ([PR #146](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/146)), después de una compra completa hecha por los tests de Newman del pipeline y otra desde la tienda (las dos órdenes aparecen en el admin). Cuenta los requests de cada servicio por método y código de estado: es la vista que permite ver de un vistazo qué servicio está devolviendo errores.

Qué se ve: los 6 servicios aparecen en la misma tabla y **no hay ningún 5xx**. Los `201` de checkout y orders son las órdenes creadas, y el `202` del `DELETE` de carts es un producto sacado del carrito. El `401` de admin es la consulta de sesión (`/auth/me`) que hace la página antes del login: es lo esperado. Los `404` de ui se investigan en la sección siguiente.

![Logs Insights: requests de los 6 servicios por método y estado](07-logs-insights-requests-por-servicio.png)

### 8. Investigar un código de estado: los 404 de ui

```
filter msg = "request" and status = 404
| stats count(*) as requests by method, path
```

Log group `/ecs/tero-dev/ui`, 04/12/2026 por la noche (hora de Uruguay). Los 404 no son fallas de la aplicación: son pedidos a rutas que Tero no tiene. Aparecen porque el ALB es público:

| Ruta | Pedidos | Quién la pide |
| --- | --- | --- |
| `GET /.env` | 2 | Bots que recorren direcciones públicas buscando archivos `.env` olvidados, con contraseñas. Tero no lo expone: el `.env` no entra en las imágenes (`.dockerignore`) y en AWS los secretos están en Secrets Manager |
| `GET /favicon.ico` | 2 | El navegador, que pide el ícono de la pestaña |
| `GET /sellers.json` | 1 | Un crawler de publicidad, que busca ese archivo estándar en cualquier sitio |
| `POST /` | 1 | Un bot que prueba enviar datos a la raíz | Este tipo de consulta es el primer paso de los procedimientos de [`docs/procedimientos-alarmas.md`](../procedimientos-alarmas.md).

![Logs Insights: los 404 de ui agrupados por ruta](08-logs-insights-404-ui.png)

### Otras consultas útiles

Errores y avisos de todos los servicios (elegir los 6 log groups):

```
filter level in ["ERROR", "WARN"]
| fields @timestamp, service, level, msg
| sort @timestamp desc
```

Requests lentos, de más de 1 segundo:

```
filter msg = "request" and duration_ms > 1000
| fields @timestamp, service, method, path, status, duration_ms
| sort duration_ms desc
```

Cantidad de requests y tiempo de respuesta (promedio y p95) por servicio:

```
filter msg = "request"
| stats count(*) as requests, avg(duration_ms) as promedio_ms, pct(duration_ms, 95) as p95_ms by service
```

## Dashboard

Evidencia de la tarea **S4-06** (issue [#58](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/58)): un dashboard de CloudWatch creado con Terraform (módulo `infra/modules/dashboard`, [ADR-0037](../adr/ADR-0037-metricas-y-dashboard-de-cloudwatch.md)). Cubre la sección 8 de la letra ("Configurar al menos 1 dashboard con métricas relevantes para la operación del sistema").

- **Ambiente:** dev (dashboard `tero-dev`, región `us-east-2`). Prod tiene el mismo dashboard (`tero-prod`); test no, porque no tiene Container Insights ([ADR-0038](../adr/ADR-0038-ambientes-test-y-prod.md)).
- **Cómo se abre:** CloudWatch → Dashboards → `tero-dev`, o el link de `terraform output dashboard_url`.
- **Fecha de la captura:** 06/12/2026 a las 21:45 (hora de Uruguay, UTC-03:00), rango de la última hora. Entre las 21:33 y las 21:37 se hicieron compras completas en la tienda de dev.

### 9. El dashboard `tero-dev` con tráfico

![Estado de las alarmas, tareas corriendo y errores 5xx](15-dashboard-alarmas-tareas-5xx.png)

- **Estado de las alarmas:** las 7 alarmas de dev en OK.
- **Tareas corriendo por servicio:** los 6 servicios con 1 tarea, salvo orders, que bajó a 0 cerca de las 21:02. **Causa: una interrupción de Fargate Spot.** AWS reclamó la capacidad y ECS lanzó una tarea nueva por su cuenta: arrancó a las 21:03:04 y el service quedó estable a las 21:03:51. La tarea vieja figura detenida con `stopCode` `SpotInterruption` ("Your Spot Task was interrupted."). Es el riesgo aceptado en el [ADR-0017](../adr/ADR-0017-capacity-providers.md): en dev y test todas las tareas corren en Spot; en prod siempre queda 1 tarea on-demand. La alarma `orders-sin-tareas` no se disparó porque el corte duró alrededor de un minuto y la alarma necesita varios períodos seguidos sin tareas (ver "Lo que aprendimos" en [`alarma-disparada.md`](alarma-disparada.md)). Cómo se investigó, en CloudShell:

  ```bash
  aws ecs describe-services --cluster tero-dev --services orders \
    --query "services[0].events[0:8].[createdAt,message]" --output table
  aws ecs list-tasks --cluster tero-dev --service-name orders --desired-status STOPPED
  aws ecs describe-tasks --cluster tero-dev --tasks <ARN completo de la tarea detenida> \
    --query "tasks[0].[stoppedAt,stopCode,stoppedReason]" --output table
  ```

- **Errores 5xx:** 0 en toda la hora, lejos del umbral de la alarma `alb-5xx` (5).

![CPU y memoria por servicio](16-dashboard-cpu-memoria.png)

- **CPU:** por debajo del 5 % de lo reservado en los 6 servicios, también durante las compras.
- **Memoria:** estable, entre el 10 % y el 18 % de lo reservado. Coincide con la sección 5: el tamaño mínimo de Fargate alcanza de sobra en dev.

![Requests por minuto y tiempo de respuesta p95 del ALB](17-dashboard-requests-p95.png)

- **Requests por minuto:** el pico de 67 a las 21:35 son las compras de prueba; los picos chicos de las 21:00 y las 21:20 son tráfico suelto.
- **Tiempo de respuesta p95:** con las compras sube hasta unos 0,06 s (el 95 % de las respuestas tardó menos de 60 ms). Los minutos sin requests no tienen valor, por eso el gráfico tiene huecos y puntos sueltos.

![Red de entrada y de salida por servicio](18-dashboard-red.png)

- **Red:** entre las 21:33 y las 21:37 suben los 6 servicios. ui es el que más sube porque es la entrada de todos los pedidos; el resto sube porque cada compra pasa por catalog, cart, checkout y orders.
