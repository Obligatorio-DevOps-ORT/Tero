# Observabilidad: métricas de los servicios con Container Insights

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
- **Métricas de aplicación (`/metrics` de Prometheus en cart, orders y catalog):** las cubre la tarea S4-19; Container Insights no las recolecta.
- **Dashboard propio:** lo crea la tarea S4-06 (issue [#58](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/58)) con Terraform, a partir de estas métricas.
