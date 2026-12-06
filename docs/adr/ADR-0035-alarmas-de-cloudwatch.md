# ADR-0035: Dos alarmas de CloudWatch (servicio sin tareas y 5xx del ALB) que avisan por un tema SNS

- **Estado:** Aceptada
- **Fecha:** 2026-12-04
- **Decisores:** @RominaRamon10, @Mariocgf
- **Tarea / PRs:** S4-07 (#59), PR #143. Lo usan S4-09 (suscripción de la Lambda), S4-13 (procedimientos de respuesta) y S5-02 (evidencia de una alarma disparada)

## Contexto

- La letra (sección 8) pide **al menos 2 alertas** que cubran disponibilidad, rendimiento, seguridad y/o uso de recursos, **cada una con su condición de disparo** y un procedimiento básico de respuesta.
- La Lambda de alertas de S4-08 ([ADR-0031](ADR-0031-lambda-de-alertas-a-discord.md)) recibe las alarmas a través de **SNS** y arma el mensaje de Discord con el nombre de la alarma, su `alarm_description` (texto principal) y la dimensión `ServiceName` de la métrica (campo "Servicio").
- Con S3-11 (#144, [ADR-0036](ADR-0036-otros-cinco-servicios-en-ecs.md)) los 6 servicios corren en ECS en dev, cada uno solo cuando hay `image_tag` ([ADR-0033](ADR-0033-servicios-ecs-con-service-connect.md)). Desde el #142 ([ADR-0034](ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md)), cada merge a `main` aplica dev automáticamente: las alarmas se crean con el merge de este PR.
- Container Insights estaba activado **solo en prod** ([ADR-0018](ADR-0018-container-insights.md)), pero prod no está desplegado: **dev** es el ambiente de la entrega y de la defensa.
- Hay un solo ALB por ambiente, con ui y admin detrás ([ADR-0032](ADR-0032-alb-con-ruteo-por-path.md)).

## Decisión

Un módulo nuevo, `infra/modules/alarms`, con:

**1. Tema SNS `tero-<env>-alertas`**, donde publican las dos alarmas. Lo crea S4-07, y S4-09 le suscribe la Lambda con el output `alertas_sns_topic_arn`. Va **sin KMS propia** (ver alternativas).

**2. Alarma `tero-<env>-<servicio>-sin-tareas` (disponibilidad)**

| Parámetro | Valor | Por qué |
| --- | --- | --- |
| Métrica | `ECS/ContainerInsights` · `RunningTaskCount` (dimensiones `ClusterName`, `ServiceName`) | Mide exactamente la condición: cuántas tareas corren |
| Condición | Mínimo < 1 durante 2 períodos de 60 s | Dos minutos evitan avisos por un hueco de un solo dato |
| Sin datos | `breaching` (cuenta como alarma) | Un servicio sin tareas **deja de publicar** la métrica en vez de publicar 0 |
| Servicios | Los 6 de `infra/services.tf`: `toset(concat(module.catalog[*].service_name, …, module.admin[*].service_name))` | Con `[*]`, un service que no se crea da una lista vacía: una alarma de un servicio que no existe quedaría en ALARM para siempre y llenaría Discord |
| Se crea si | `enable_container_insights = true` | Sin Container Insights la métrica no existe |

**3. Alarma `tero-<env>-alb-5xx` (errores)**

| Parámetro | Valor | Por qué |
| --- | --- | --- |
| Métrica | Metric math: `FILL(app, 0) + FILL(alb, 0)`, con `app` = `HTTPCode_Target_5XX_Count` y `alb` = `HTTPCode_ELB_5XX_Count` (suma en 300 s) | Cubre los 5xx de la aplicación y los que genera el ALB (502/503 cuando no hay tareas sanas) |
| Condición | Total ≥ 5 en 5 minutos | Con el poco tráfico de dev, un conteo es más estable y más fácil de explicar que un porcentaje |
| Sin datos | `notBreaching` (cuenta como OK) | El ALB no publica estas métricas cuando no hay errores |

**En las dos alarmas:** `alarm_description` con una frase (es el texto principal del mensaje en Discord), y `alarm_actions` y `ok_actions` apuntando al tema, para que también llegue el aviso verde cuando se resuelve.

**Otros cambios:** output `arn_suffix` en `infra/modules/alb` (es la dimensión `LoadBalancer` de las métricas del ALB) y `enable_container_insights = true` en `infra/envs/dev.tfvars`, registrado como excepción en ADR-0018.

## Alternativas consideradas

**Cómo detectar "servicio sin tareas"**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** `RunningTaskCount` de Container Insights | Métrica exacta, cubre los 6 servicios, trae `ServiceName` para Discord | Necesita Container Insights (costo) |
| `HealthyHostCount` del target group del ALB | Gratis | Solo cubre ui y admin: catalog, cart, orders y checkout no pasan por el ALB |
| `CPUUtilization` de `AWS/ECS` con "sin datos = alarma" | Gratis, cubre los 6 | Indirecto: deduce que no hay tareas porque no llegan datos de CPU |

**Qué 5xx contar**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** suma de Target 5XX + ELB 5XX con metric math | Ve los errores de la aplicación y los del ALB | Si ui se queda sin tareas, saltan dos alarmas por el mismo incidente |
| Solo `HTTPCode_Target_5XX_Count` | Más simple | No ve los 502/503 que devuelve el ALB cuando no hay tareas sanas (sugerencia de Infra en el #59) |
| Porcentaje de 5xx sobre `RequestCount` | Mejor con mucho tráfico real | Con poco tráfico, 1 error sobre 2 pedidos da 50% y dispara por nada |

**Cifrado del tema SNS**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** sin KMS propia | Simple y sin costo; los mensajes solo llevan datos de la alarma, sin secretos | SonarQube Cloud lo marca (`terraform:S6327`) |
| Clave administrada por AWS (`alias/aws/sns`) | Gratis | **No funciona:** CloudWatch no puede publicar en un tema cifrado con esa clave, porque su política no se puede modificar |
| KMS propia con política para `cloudwatch.amazonaws.com` | Cifrado real | ~US$ 1 por mes por ambiente y una política más; si queda mal, las alarmas no publican y no se ve ningún error |

**Dónde prender Container Insights para dev**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** `enable_container_insights = true` en `dev.tfvars` | Queda en el código; cuando dev se vuelve a levantar antes de la defensa, vuelve solo | Gasta mientras haya tareas corriendo |
| Con `-var` al hacer `apply` | Nada queda en el repo | Un `apply` sin el flag lo apaga y las alarmas "sin tareas" desaparecen sin aviso |
| Dejarlo solo en prod | Sin costo en dev | Prod no está desplegado: las alarmas nunca se verían funcionar |

## Consecuencias

- **Lo bueno:** las dos alarmas cubren disponibilidad y errores, se prueban solas (el tema lo crea este módulo) y desbloquean S4-09. El mismo Container Insights sirve para S4-05 y S4-06.  Además, puede detectar un riesgo que acepta el [ADR-0036](ADR-0036-otros-cinco-servicios-en-ecs.md): un servicio sin target group que se reinicia en loop pasa `services-stable`, pero queda momentos con 0 tareas, y el mínimo por minuto de `RunningTaskCount` lo ve.
- **Lo que aceptamos:**
  - **Costo de Container Insights en dev:** como techo, unos US$ 1,60 por día con los 6 servicios (163 métricas × US$ 0,30 por mes, prorrateado por hora). Solo se cobra mientras hay tareas mandando datos.
  - **Dos alarmas por un mismo incidente:** si ui o admin se quedan sin tareas, saltan `<servicio>-sin-tareas` y `alb-5xx`. El procedimiento de S4-13 indica empezar por la de "sin tareas".
  - **En Discord, la alarma de 5xx muestra "Servicio: -":** las alarmas con metric math no traen dimensiones.
  - **El issue `terraform:S6327` de SonarQube Cloud se aceptó con su comentario**, y está registrado en `docs/registro-de-hallazgos.md`. Semgrep (`p/default`) no tiene esa regla.
  - **Umbrales pensados para el tráfico de dev.** Con tráfico real habría que revisarlos.
- **Qué haría cambiar esta decisión:** tráfico real en prod (pasar a porcentaje de 5xx), la exigencia de cifrar todo con KMS propia, o pasar a otra solución de métricas (Prometheus y Grafana).
- **Pendientes:**
  - Si se agrega un servicio nuevo en `infra/services.tf`, sumarlo a `local.ecs_service_names` en `infra/main.tf` (desde S4-06 la lista está ahí y la comparten las alarmas y el dashboard, [ADR-0037](ADR-0037-metricas-y-dashboard-de-cloudwatch.md)).
  - ~~S4-09: suscribir la Lambda al tema~~ Hecho en S4-09 ([ADR-0040](ADR-0040-lambda-de-alertas-con-terraform.md)).
  - ~~S4-13: un procedimiento de respuesta por alarma (`RUNBOOK_URL` de la Lambda)~~ Hecho: `docs/procedimientos-alarmas.md`.
  - ~~S5-02: disparar una alarma con `aws cloudwatch set-alarm-state` y guardar la evidencia~~ Hecho con una caída real en lugar de `set-alarm-state`: catalog a 0 tareas en dev disparó `catalog-sin-tareas` y `alb-5xx` ([`docs/observabilidad/alarma-disparada.md`](../observabilidad/alarma-disparada.md)). `sin-tareas` tardó casi 8 minutos en detectar, no 2: ver "Lo que aprendimos" en ese documento.
  - Después de la defensa (16/12): volver `enable_container_insights` a `false` en `dev.tfvars` o eliminar dev (ADR-0018).
  - Mejoras posibles: filtro de métrica sobre `level = "ERROR"` en los log groups, memoria de ElastiCache (`DatabaseMemoryUsagePercentage`) y 401 en `/auth/login` como señal de seguridad.

## Uso de IA

La comparación de métricas y opciones, el código del módulo y la redacción de este ADR se hicieron con apoyo de Claude (Anthropic). Los nombres de los servicios, quién crea el tema SNS, el output del ALB y Container Insights en dev se confirmaron con Infra en el #59; la suma con metric math de los 5xx fue sugerencia de Infra. Cont./Obs. verificó `terraform validate`, Semgrep con `p/default` (0 hallazgos) y los checks del PR, incluido el quality gate de SonarQube Cloud con el issue aceptado.
