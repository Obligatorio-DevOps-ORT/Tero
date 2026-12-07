# ADR-0037: Métricas por servicio con Container Insights y un dashboard de CloudWatch en Terraform

- **Estado:** Aceptada
- **Fecha:** 2026-12-04
- **Decisores:** @RominaRamon10
- **Tarea / PRs:** S4-05 (#57) y S4-06 (#58), PR #153. Se apoya en S4-07 (#143, alarmas) y S4-13 (#151, procedimientos de respuesta)

## Contexto

- La letra (sección 8) pide **recolectar métricas de infraestructura (CPU, memoria, red) o de aplicación** para los microservicios desplegados y **configurar al menos 1 dashboard** con métricas relevantes para la operación. Es la observación 6 del auditor (métricas sin recolectar).
- Container Insights ya estaba prendido en dev desde S4-07 (`enable_container_insights = true` en `dev.tfvars`, excepción del [ADR-0018](ADR-0018-container-insights.md) registrada en el [ADR-0035](ADR-0035-alarmas-de-cloudwatch.md)), porque las alarmas `sin-tareas` usan su métrica `RunningTaskCount`. Sigue apagado por defecto y en test.
- Los 6 servicios corren en ECS en dev ([ADR-0036](ADR-0036-otros-cinco-servicios-en-ecs.md)) y cada merge a `main` aplica dev automáticamente ([ADR-0034](ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md)): el dashboard se crea con el merge de este PR.
- Todos los servicios reservan el tamaño mínimo de Fargate: 256 unidades de CPU (0,25 vCPU) y 512 MiB (valores por defecto de `infra/modules/ecs-service`).
- La cuenta es Free y se cierra si se queda sin créditos ([ADR-0014](ADR-0014-cuenta-aws-propia.md)): todo lo que suma costo se mide.

## Decisión

**1. Métricas (S4-05): Container Insights en su modo estándar, sin cambios en la infraestructura.** Publica en `ECS/ContainerInsights`, por cluster y por servicio, `CpuUtilized`/`CpuReserved`, `MemoryUtilized`/`MemoryReserved` (en MiB), `NetworkRxBytes`/`NetworkTxBytes` (bytes por segundo) y los conteos de tareas. Se verificó en dev el 04/12 con el AWS CLI y la consola: la evidencia está en [`docs/observabilidad/`](../observabilidad/README.md).

**2. Dashboard (S4-06): un módulo nuevo, `infra/modules/dashboard`, con un `aws_cloudwatch_dashboard` llamado `tero-<env>`.** El cuerpo se arma con `jsonencode` a partir de variables (región, cluster, servicios, `arn_suffix` del ALB y ARN de las alarmas), así que el mismo código sirve para cualquier ambiente. Cada fila responde una pregunta de quien opera el sistema:

| Fila | Pregunta | Gráficos | Detalle |
| --- | --- | --- | --- |
| 0 | ¿Qué es esto? | Texto con el link a `docs/procedimientos-alarmas.md` | Lleva al procedimiento de S4-13 si una alarma está en rojo |
| 1 | ¿Está vivo? | Estado de las alarmas · tareas corriendo por servicio · errores 5xx | Tareas con la línea "mínimo esperado" en 1; 5xx con la misma cuenta y el mismo período (5 minutos) que la alarma `alb-5xx` y la línea del umbral en 5 |
| 2 | ¿Le alcanzan los recursos? | CPU % y memoria % por servicio | `100 * usado / reservado` con metric math, eje fijo de 0 a 100 |
| 3 | ¿Cómo lo ve el usuario? | Requests por minuto y tiempo de respuesta p95 del ALB | Todo el tráfico de la tienda y del admin entra por el ALB |
| 4 | ¿Se comunica? | Red de entrada y de salida por servicio | Bytes por segundo |

**3. Solo donde Container Insights está prendido:** `count = var.enable_container_insights ? 1 : 0` en `infra/main.tf`, con el mismo criterio que las alarmas `sin-tareas`. Hoy: dev (y prod cuando se despliegue).

**Otros cambios:**
- La lista de services de ECS pasa del bloque `module "alarms"` a `local.ecs_service_names` en `infra/main.tf`, para que la usen las alarmas y el dashboard sin repetirla. El valor no cambia: el `plan` no muestra cambios en las alarmas.
- Output nuevo `alarm_arns` en `infra/modules/alarms` (el widget de alarmas necesita los ARN, no los nombres).
- Output `dashboard_url` en `infra/outputs.tf`, con el link directo a la consola (`null` en test).

## Alternativas consideradas

**Modo de Container Insights**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** estándar (`containerInsights = "enabled"`) | Ya estaba prendido; mide por servicio, que es lo que pide la letra | No muestra métricas por tarea ni por contenedor (la consola lo indica con "Metrics cannot be displayed") |
| Observabilidad mejorada (`"enhanced"`) | Métricas por tarea y por contenedor; AWS la recomienda | Publica muchas más métricas y cuesta más créditos; con una tarea por servicio, la vista por tarea repite la del servicio |
| Métricas de aplicación con un sidecar de ADOT (`/metrics` de Prometheus) | Latencia y errores de cada servicio, no solo de la infraestructura | Un contenedor más por tarea y configuración nueva; queda para S4-19 |

**Cómo se crea el dashboard**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** Terraform (`aws_cloudwatch_dashboard`) | La letra pide toda la infraestructura como código (7.1); se revisa en un PR; se recrea igual en cada ambiente | Hay que escribir el JSON (se resuelve con `jsonencode` y `for`) |
| A mano en la consola | Rápido y visual | No queda en el repo, no se revisa y no se puede recrear; contradice el resto del proyecto |
| Dashboards automáticos de Container Insights | Ya existen, sin hacer nada | No los configuró el equipo y no muestran el ALB (requests, latencia, 5xx); sirven como evidencia de S4-05, no para cumplir S4-06 |

**Dónde va el código**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** módulo propio `infra/modules/dashboard` | Mismo estilo que `logs` y `alarms`; se reutiliza por ambiente | Un módulo más |
| Dentro del módulo `alarms` | Comparten las mismas métricas | Mezcla dos responsabilidades distintas: avisar y mirar |
| Recurso suelto en `infra/main.tf` | Menos archivos | El JSON del dashboard haría crecer mucho `main.tf` |

**Cómo mostrar CPU y memoria**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** porcentaje de lo reservado (`100 * Utilized / Reserved`) | Se entiende sin conocer las unidades de ECS; es la misma cuenta que la consola de Container Insights | Usa 2 métricas por servicio (más cerca del límite de 50) |
| Valores absolutos (unidades de CPU y MiB) | 1 métrica por servicio | "9 unidades de CPU" no dice si es mucho o poco |

## Consecuencias

- **Lo bueno:** en una sola pantalla se ve si el sistema está vivo, si le alcanzan los recursos, cómo lo ve el usuario y si se comunica. Los gráficos de tareas y de 5xx usan la misma cuenta que las alarmas de S4-07, así que cuando una alarma salta se ve en el gráfico por qué. Las métricas confirman que el tamaño mínimo de Fargate alcanza en dev: el 04/12, CPU por debajo del 5 % y memoria entre el 10 % y el 18 % de lo reservado.
- **Lo que aceptamos:**
  - **46 métricas en el dashboard**, cerca del límite de 50 del nivel gratuito (3 dashboards de hasta 50 métricas cada uno). Un gráfico nuevo puede pasarlo: está anotado en un comentario del módulo. Pasado el nivel gratuito, cada dashboard cuesta US$ 3 por mes.
  - **El costo de Container Insights en dev** ya lo había aceptado el [ADR-0035](ADR-0035-alarmas-de-cloudwatch.md): este ADR no suma métricas nuevas, solo las muestra.
  - **Sin métricas de aplicación por servicio:** la latencia y los requests son los del ALB (toda la entrada), no los de cada backend.
  - **Los gráficos de ECS quedan vacíos para un servicio sin tareas:** Container Insights no publica nada en ese caso. Para eso están las alarmas `sin-tareas` (sin datos = alarma).
- **Qué haría cambiar esta decisión:** necesitar ver qué contenedor puntual se queda sin memoria (pasar a enhanced), tráfico real en prod (sumar porcentaje de errores y latencia por servicio), o pasar a otra solución de métricas (Prometheus y Grafana).
- **Pendientes:**
  - ~~Después del merge: abrir el dashboard (`terraform output dashboard_url` o CloudWatch → Dashboards → `tero-dev`), generar tráfico y guardar la captura en `docs/observabilidad/`.~~ Hecho: capturas 15–18 en la [sección 9 del README de observabilidad](../observabilidad/README.md#dashboard).
  - Si se agrega un servicio nuevo en `infra/services.tf`, sumarlo a `local.ecs_service_names` (alarmas y dashboard).
  - Después de la defensa (16/12): al volver `enable_container_insights` a `false` en `dev.tfvars` ([ADR-0035](ADR-0035-alarmas-de-cloudwatch.md)), el dashboard de dev se borra solo.
  
- **Mejoras futuras (no se hicieron):**
  - S4-19 (#96): recolectar las métricas de `/metrics` (Prometheus) de catalog, orders y cart. **No se hizo:** necesita un sidecar de ADOT en cada tarea de esos tres servicios y pasaba el límite de 50 métricas del dashboard (hoy usa 46). La letra se cumple con las métricas de infraestructura, y la latencia y los errores por servicio se pueden sacar de los logs (`status` y `duration_ms`, [ADR-0023](ADR-0023-formato-comun-de-logs.md)). Queda como deuda O en [`docs/observaciones-auditor.md`](../observaciones-auditor.md).

## Uso de IA

La comparación de alternativas, el diseño de las filas del dashboard, el código del módulo y la redacción de este ADR se hicieron con apoyo de Claude (Anthropic). Cont./Obs. verificó en dev, con el AWS CLI en CloudShell y la consola, que Container Insights está prendido y que llegan las métricas de los 6 servicios (evidencia en `docs/observabilidad/`), y corrió `terraform fmt` y `terraform validate` sin errores.
