# Observabilidad: una alarma disparada a propósito y su aviso en Discord

Evidencia de la tarea **S5-02** (issue [#72](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/72)): disparar una alarma a propósito y guardar evidencia de que la Lambda notificó. Cubre la sección 7 de la letra (servicio serverless integrado con el resto de la arquitectura) y la sección 8 (alertas con su condición de disparo y su procedimiento de respuesta), y es evidencia de la observación 6 del auditor (`docs/observaciones-auditor.md`).

- **Ambiente:** dev (cluster `tero-dev`, región `us-east-2`)
- **Fecha de la prueba:** 05/12/2026, de 20:50 a 21:08, hora de Uruguay (UTC-03:00). AWS muestra la hora en UTC: hay que restarle 3 horas (23:50 UTC = 20:50 en Uruguay)
- **Quién la hizo:** @RominaRamon10, desde AWS CloudShell (usa la sesión de la consola, sin claves de acceso en la PC)

## Qué se probó

La cadena completa de alertas, de punta a punta:

```
CloudWatch Alarm ──► SNS tero-dev-alertas ──► Lambda tero-dev-alertas ──► Discord #alertas
   (S4-07)               (S4-07)                 (S4-08 código, S4-09 en AWS)
```

| Pieza | Dónde está | Decisión |
| --- | --- | --- |
| Alarmas y tema SNS | `infra/modules/alarms` | [ADR-0035](../adr/ADR-0035-alarmas-de-cloudwatch.md) |
| Código de la Lambda | `lambda/alertas/` | [ADR-0031](../adr/ADR-0031-lambda-de-alertas-a-discord.md) |
| Lambda, secreto del webhook y suscripción al tema | `infra/modules/alertas` | [ADR-0040](../adr/ADR-0040-lambda-de-alertas-con-terraform.md) |
| Procedimiento de respuesta (link "Qué hacer") | `docs/procedimientos-alarmas.md` | S4-13 |

Las dos alarmas que se dispararon:

| Alarma | Condición de disparo | Sin datos |
| --- | --- | --- |
| `tero-dev-catalog-sin-tareas` | `RunningTaskCount` (Container Insights) con mínimo menor a 1 durante 2 períodos de 60 s | Cuenta como alarma (`breaching`) |
| `tero-dev-alb-5xx` | Suma de `HTTPCode_Target_5XX_Count` y `HTTPCode_ELB_5XX_Count` del ALB mayor o igual a 5 en 5 minutos | Cuenta como OK (`notBreaching`) |

## Cómo se disparó: una caída real, no un estado forzado

Había dos opciones:

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** bajar catalog a 0 tareas en dev | Prueba también la condición de disparo (la métrica y el umbral), no solo el aviso. Con una sola acción saltan las dos alarmas | Deja la tienda de dev sin catálogo unos 10 minutos (se avisó al equipo para no mergear mientras tanto) |
| `aws cloudwatch set-alarm-state` | Rápido y no rompe nada; es lo que se usó al probar S4-09 (ADR-0040) | Fuerza el estado: no demuestra que la alarma detecte el problema |

Se eligió la caída real porque la prueba de S4-09 ya había demostrado que el aviso llega, y lo que faltaba demostrar era que **las alarmas detectan una falla de verdad**. Es seguro en dev: si alguien mergea en el medio, el `apply` del pipeline vuelve a poner `desired_count = 1` (ADR-0034).

Comandos usados:

```bash
# Bajar catalog a 0 tareas
aws ecs update-service --cluster tero-dev --service catalog --desired-count 0 \
  --query "service.desiredCount"

# (recargar la tienda varias veces: sin catalog, ui responde 5xx)

# Volver a 1 tarea y esperar a que el service quede estable
aws ecs update-service --cluster tero-dev --service catalog --desired-count 1 \
  --query "service.desiredCount"
aws ecs wait services-stable --cluster tero-dev --services catalog
```

## Línea de tiempo

Las horas salen de los eventos de ECS, del historial de las alarmas y de los logs de la Lambda (ver "Evidencia desde AWS").

| Hora (Uruguay) | Qué pasó | Fuente |
| --- | --- | --- |
| antes de 20:50 | Las 7 alarmas de dev en OK | Historial |
| **20:50:08** | ECS detiene la tarea de catalog. La tienda empieza a responder 5xx | Eventos de ECS |
| 20:51 a 20:59 | Container Insights no publica ningún dato de catalog | `RunningTaskCount` |
| **20:53:26** | `tero-dev-alb-5xx` pasa a **ALARM**. A los 6 s (20:53:32) la Lambda manda el aviso rojo | Historial y logs |
| **20:58:00** | `tero-dev-catalog-sin-tareas` pasa a **ALARM**. Aviso rojo en menos de 1 s | Historial y logs |
| 21:00 | Se vuelve a pedir 1 tarea. Container Insights publica `RunningTaskCount = 0`. Las recargas de ese minuto dan 42 errores | Métricas |
| **21:00:24** | ECS arranca la tarea nueva de catalog | Eventos de ECS |
| **21:01:11** | catalog llega a *steady state*: la tarea está lista para atender | Eventos de ECS |
| **21:02:00** | `catalog-sin-tareas` vuelve a **OK**. Aviso verde | Historial y logs |
| **21:02:26** | `alb-5xx` vuelve a **OK** (la ventana de 20:55 a 21:00 tenía solo 2 errores). Aviso verde | Historial y logs |
| **21:03:26** | `alb-5xx` vuelve a **ALARM**: la ventana se corrió un minuto e incluyó los 42 errores de las 21:00. Aviso rojo | Historial y logs |
| **21:08:26** | `alb-5xx` vuelve a **OK**: 0 errores en la ventana. Aviso verde | Historial y logs |
| 21:10 | Las 7 alarmas de dev en OK | `describe-alarms` |

Tiempos de detección:

- `alb-5xx`: **3 minutos** desde el primer error (20:50 → 20:53:26).
- `catalog-sin-tareas`: **casi 8 minutos** desde que se detuvo la tarea (20:50:08 → 20:58:00).
- Desde el cambio de estado de la alarma hasta el aviso en Discord: **menos de 1 s**, salvo el primero, que tardó 6 s porque en la primera ejecución la Lambda carga `boto3` y lee el secreto del webhook (después queda en caché).

## Evidencia en Discord

### 1. Caída de catalog: los dos avisos rojos

`alb-5xx` (20:53). El campo "Servicio" aparece vacío porque la alarma mira el ALB entero, no un servicio:

![Aviso rojo de tero-dev-alb-5xx](09-discord-alb-5xx-alarm.png)

`catalog-sin-tareas` (20:58). El motivo dice que no llegaron datos en 2 períodos y que se trataron como alarma:

![Aviso rojo de tero-dev-catalog-sin-tareas](10-discord-catalog-sin-tareas-alarm.png)

Cada aviso trae el link "Qué hacer" al [procedimiento de respuesta](../procedimientos-alarmas.md) (S4-13) y el link "Abrir en CloudWatch" a la alarma.

### 2. Recuperación: los dos avisos verdes

![Aviso verde de tero-dev-catalog-sin-tareas](11-discord-catalog-sin-tareas-ok.png)

![Aviso verde de tero-dev-alb-5xx](12-discord-alb-5xx-ok.png)

### 3. Segundo aviso de `alb-5xx` por las recargas durante el arranque

Un minuto después del verde, `alb-5xx` volvió a sonar por los 42 errores de las 21:00 (ver "Lo que aprendimos"), y a los 5 minutos volvió a OK:

![Segundo aviso rojo de tero-dev-alb-5xx](13-discord-alb-5xx-alarm-2.png)

![Segundo aviso verde de tero-dev-alb-5xx](14-discord-alb-5xx-ok-2.png)

## Evidencia desde AWS (CloudShell)

Todos los comandos usan un rango de fechas fijo, así se pueden volver a correr y dan lo mismo mientras AWS conserve los datos (los logs de la Lambda se guardan 7 días en dev). Antes de correrlos: `export AWS_PAGER=""`, para que el AWS CLI no abra las tablas largas en el paginador.

```bash
export AWS_PAGER=""
INI=2026-12-05T23:40:00Z; FIN=2026-12-06T00:15:00Z
INI_MS=$(date -d $INI +%s)000; FIN_MS=$(date -d $FIN +%s)000
```

### Eventos del service catalog

```bash
aws ecs describe-services --cluster tero-dev --services catalog \
  --query "services[0].events[:12].[createdAt,message]" --output table
```

Las filas de la prueba (la salida muestra también despliegues de otros momentos del día):

```
|  2026-12-06T00:01:11.748000+00:00 |  (service catalog) has reached a steady state.                                            |
|  2026-12-06T00:00:24.164000+00:00 |  (service catalog) has started 1 tasks: (task 7ca5ba10f9dd4fd89ec6733e95ec863e).          |
|  2026-12-05T23:50:18.052000+00:00 |  (service catalog) has reached a steady state.                                            |
|  2026-12-05T23:50:08.526000+00:00 |  (service catalog) has stopped 1 running tasks: (task 96ec0daf4c8b436eb34332f159b43e09).  |
```

Durante la prueba, `describe-services` mostraba `0 0 0` (deseadas, corriendo y pendientes).

### `RunningTaskCount` de catalog, minuto a minuto

```bash
aws cloudwatch get-metric-statistics --namespace ECS/ContainerInsights \
  --metric-name RunningTaskCount \
  --dimensions Name=ClusterName,Value=tero-dev Name=ServiceName,Value=catalog \
  --start-time $INI --end-time $FIN --period 60 --statistics Minimum \
  --query "sort_by(Datapoints,&Timestamp)[].[Timestamp,Minimum]" --output table
```

```
|  2026-12-05T23:40:00+00:00  |  1.0 |
|  2026-12-05T23:41:00+00:00  |  1.0 |
|  2026-12-05T23:42:00+00:00  |  1.0 |
|  2026-12-05T23:43:00+00:00  |  1.0 |
|  2026-12-05T23:44:00+00:00  |  1.0 |
|  2026-12-05T23:45:00+00:00  |  1.0 |
|  2026-12-05T23:46:00+00:00  |  1.0 |
|  2026-12-05T23:47:00+00:00  |  1.0 |
|  2026-12-05T23:48:00+00:00  |  1.0 |
|  2026-12-05T23:49:00+00:00  |  1.0 |
|  2026-12-05T23:50:00+00:00  |  1.0 |
|  2026-12-06T00:00:00+00:00  |  0.0 |
|  2026-12-06T00:01:00+00:00  |  1.0 |
|  2026-12-06T00:02:00+00:00  |  1.0 |
|  2026-12-06T00:03:00+00:00  |  1.0 |
|  2026-12-06T00:04:00+00:00  |  1.0 |
|  2026-12-06T00:05:00+00:00  |  1.0 |
|  2026-12-06T00:06:00+00:00  |  1.0 |
|  2026-12-06T00:07:00+00:00  |  1.0 |
|  2026-12-06T00:08:00+00:00  |  1.0 |
|  2026-12-06T00:09:00+00:00  |  1.0 |
|  2026-12-06T00:10:00+00:00  |  1.0 |
|  2026-12-06T00:11:00+00:00  |  1.0 |
|  2026-12-06T00:12:00+00:00  |  1.0 |
|  2026-12-06T00:13:00+00:00  |  1.0 |
```

De 23:51 a 23:59 no hay filas: con 0 tareas deseadas, Container Insights no publica nada para el servicio. A las 00:00 aparece un `0.0`: el service ya pedía 1 tarea pero todavía no corría ninguna.

### Historial de las dos alarmas

```bash
for a in tero-dev-catalog-sin-tareas tero-dev-alb-5xx; do
  echo "-- $a"
  aws cloudwatch describe-alarm-history --alarm-name $a --history-item-type StateUpdate \
    --start-date $INI --end-date $FIN \
    --query "AlarmHistoryItems[].[Timestamp,HistorySummary]" --output table
done
```

```
-- tero-dev-catalog-sin-tareas
|  2026-12-06T00:02:00.515000+00:00 |  Alarm updated from ALARM to OK  |
|  2026-12-05T23:58:00.517000+00:00 |  Alarm updated from OK to ALARM  |
-- tero-dev-alb-5xx
|  2026-12-06T00:08:26.162000+00:00 |  Alarm updated from ALARM to OK  |
|  2026-12-06T00:03:26.164000+00:00 |  Alarm updated from OK to ALARM  |
|  2026-12-06T00:02:26.161000+00:00 |  Alarm updated from ALARM to OK  |
|  2026-12-05T23:53:26.173000+00:00 |  Alarm updated from OK to ALARM  |
```

### Avisos enviados por la Lambda

```bash
aws logs filter-log-events --log-group-name /aws/lambda/tero-dev-alertas \
  --start-time $INI_MS --end-time $FIN_MS --filter-pattern '"Notificacion"' \
  --query "events[].message" --output text
```

```json
{"time": "2026-12-05T23:53:32.425385+00:00", "level": "INFO", "msg": "Notificacion enviada", "service": "alertas", "alarm": "tero-dev-alb-5xx", "status": 204}
{"time": "2026-12-05T23:58:00.878794+00:00", "level": "INFO", "msg": "Notificacion enviada", "service": "alertas", "alarm": "tero-dev-catalog-sin-tareas", "status": 204}
{"time": "2026-12-06T00:02:00.927603+00:00", "level": "INFO", "msg": "Notificacion enviada", "service": "alertas", "alarm": "tero-dev-catalog-sin-tareas", "status": 204}
{"time": "2026-12-06T00:02:26.444251+00:00", "level": "INFO", "msg": "Notificacion enviada", "service": "alertas", "alarm": "tero-dev-alb-5xx", "status": 204}
{"time": "2026-12-06T00:03:26.487212+00:00", "level": "INFO", "msg": "Notificacion enviada", "service": "alertas", "alarm": "tero-dev-alb-5xx", "status": 204}
{"time": "2026-12-06T00:08:26.478739+00:00", "level": "INFO", "msg": "Notificacion enviada", "service": "alertas", "alarm": "tero-dev-alb-5xx", "status": 204}
```

Un aviso por cada cambio de estado del historial (6 en total), todos con `204`, que es la respuesta de Discord cuando acepta el mensaje. La URL del webhook no aparece en ningún log: es un secreto y vive en Secrets Manager.

La línea `REPORT` de la primera invocación (filtro `REPORT` en el mismo log group):

```
REPORT RequestId: d1b58822-22cb-48dd-b1c9-f635ba708ce2    Duration: 5850.46 ms    Billed Duration: 5992 ms    Memory Size: 128 MB    Max Memory Used: 88 MB    Init Duration: 140.58 ms
```

Casi 6 s, dentro del timeout de 15 s. El arranque del entorno fue rápido (`Init Duration: 140 ms`): el tiempo es de la ejecución. En la primera invocación, `obtener_webhook_url()` importa `boto3`, abre la conexión con Secrets Manager y lee el secreto, y después se abre la conexión con Discord (ADR-0040). La URL queda guardada en `_webhook_cache`, así que las invocaciones siguientes no vuelven a leer el secreto y salieron en menos de 1 s.

### Errores 5xx del ALB, minuto a minuto

```bash
LB=$(aws elbv2 describe-load-balancers --names tero-dev-alb \
  --query "LoadBalancers[0].LoadBalancerArn" --output text | sed 's|.*:loadbalancer/||')
for m in HTTPCode_Target_5XX_Count HTTPCode_ELB_5XX_Count; do
  echo "== $m"
  aws cloudwatch get-metric-statistics --namespace AWS/ApplicationELB --metric-name $m \
    --dimensions Name=LoadBalancer,Value=$LB \
    --start-time $INI --end-time $FIN --period 60 --statistics Sum \
    --query "sort_by(Datapoints,&Timestamp)[].[Timestamp,Sum]" --output table
done
```

```
== HTTPCode_Target_5XX_Count
|  2026-12-05T23:50:00+00:00  |  14.0 |
|  2026-12-05T23:51:00+00:00  |  52.0 |
|  2026-12-05T23:52:00+00:00  |  86.0 |
|  2026-12-05T23:53:00+00:00  |  72.0 |
|  2026-12-05T23:54:00+00:00  |  60.0 |
|  2026-12-05T23:55:00+00:00  |  2.0  |
|  2026-12-06T00:00:00+00:00  |  42.0 |
== HTTPCode_ELB_5XX_Count
```

| Minuto (Uruguay) | Errores | Qué pasaba |
| --- | --- | --- |
| 20:50 a 20:54 | 14, 52, 86, 72, 60 | catalog detenido y recargas en la tienda |
| 20:55 | 2 | Últimas recargas |
| 20:56 a 20:59 | sin errores | Sin recargas |
| 21:00 | 42 | Recargas mientras la tarea nueva de catalog arrancaba |
| 21:01 en adelante | sin errores | catalog ya atiende |

`HTTPCode_ELB_5XX_Count` no tuvo datos en todo el rango: el ALB no generó errores propios, porque ui siempre tuvo tareas sanas. Todos los errores los devolvió ui al no poder llegar a catalog, que es el caso que describe el procedimiento de `alb-5xx`.

### Estado final

```bash
aws cloudwatch describe-alarms --alarm-name-prefix tero-dev \
  --query "MetricAlarms[].[AlarmName,StateValue]" --output table
```

```
|  tero-dev-admin-sin-tareas     |  OK |
|  tero-dev-alb-5xx              |  OK |
|  tero-dev-cart-sin-tareas      |  OK |
|  tero-dev-catalog-sin-tareas   |  OK |
|  tero-dev-checkout-sin-tareas  |  OK |
|  tero-dev-orders-sin-tareas    |  OK |
|  tero-dev-ui-sin-tareas        |  OK |
```

Las otras 5 alarmas `sin-tareas` no se movieron en toda la prueba: cada una vigila un solo servicio.

## Lo que aprendimos

1. **`sin-tareas` tardó casi 8 minutos, no 2.** La condición pide 2 períodos de 60 s sin tareas, y el último dato de catalog es de las 20:50. Aun así, CloudWatch no cambió el estado hasta las 20:58. La explicación más probable es que, cuando una métrica deja de llegar, CloudWatch espera un tiempo por si los datos llegan tarde antes de contar los faltantes como alarma. Para dev alcanza. Si en prod hiciera falta detectar antes, se puede comparar `RunningTaskCount` con `DesiredTaskCount` o escuchar los eventos de ECS con EventBridge, en lugar de depender de la falta de datos.
2. **"Levantado" en ECS no es lo mismo que "listo para atender".** La tarea nueva arrancó a las 21:00:24, pero el service llegó a *steady state* recién a las 21:01:11, 47 s después. Las recargas de ese minuto dieron 42 errores. Antes de probar un servicio recién levantado hay que esperar a que termine `aws ecs wait services-stable`.
3. **`alb-5xx` se evalúa cada minuto sobre los últimos 5.** Por eso puede volver a OK y sonar de nuevo un minuto después si entran errores nuevos (21:02:26 → 21:03:26). No es un error de la alarma: cada aviso corresponde a errores reales.
4. **El cuello de botella es la detección, no el aviso.** Desde que la alarma cambia de estado, SNS y la Lambda tardan menos de 1 s en llegar a Discord (6 s la primera vez, por la carga de `boto3` y la lectura del secreto, que después quedan en caché).
5. **Container Insights no publica datos de un servicio con 0 tareas deseadas.** Con 1 deseada y ninguna corriendo, publica un `0`. La alarma `sin-tareas` cubre los dos casos porque trata la falta de datos como alarma (ADR-0035).

## Cómo repetir la prueba

En dev, avisando antes al equipo para que nadie mergee mientras tanto:

1. `aws ecs update-service --cluster tero-dev --service catalog --desired-count 0`
2. Recargar la tienda unas 10 veces: a los 3 minutos llega el rojo de `alb-5xx`, y a los 8 el de `catalog-sin-tareas`.
3. `aws ecs update-service --cluster tero-dev --service catalog --desired-count 1` y `aws ecs wait services-stable --cluster tero-dev --services catalog`, sin recargar hasta que termine.
4. En unos minutos llegan los verdes. Comprobar con `aws cloudwatch describe-alarms --alarm-name-prefix tero-dev` que todo quedó en OK.

Para probar solo que el aviso llega, sin cortar nada, ver "Cómo probar una alarma sin romper nada" en el [procedimiento de respuesta](../procedimientos-alarmas.md).

## Prueba de los avisos de test y prod (06/12)

La prueba de arriba se hizo en dev. Para confirmar que la Lambda de test y la de prod también avisan, es decir, que los secretos `tero-test/discord-webhook` y `tero-prod/discord-webhook` están cargados ([ADR-0040](../adr/ADR-0040-lambda-de-alertas-con-terraform.md)), el 06/12 a las 22:20 se forzó el estado de la alarma `alb-5xx` de cada ambiente desde CloudShell, sin cortar ningún servicio (ver "Cómo probar una alarma sin romper nada" en el [procedimiento de respuesta](../procedimientos-alarmas.md)):

```bash
aws cloudwatch set-alarm-state --alarm-name tero-test-alb-5xx \
  --state-value ALARM --state-reason "Prueba manual del webhook de test (S5-04)"

aws cloudwatch set-alarm-state --alarm-name tero-prod-alb-5xx \
  --state-value ALARM --state-reason "Prueba manual del webhook de prod (S5-04)"
```

Llegaron los dos avisos rojos, con el motivo de la prueba y el ambiente correcto. Al evaluar la métrica real (0 errores 5xx), CloudWatch devolvió cada alarma a OK y llegaron los verdes: el de test a las 22:20 y el de prod a las 22:22.

| Ambiente | Aviso rojo | Aviso verde |
|---|---|---|
| test | ![Aviso rojo de tero-test-alb-5xx](19-discord-test-alb-5xx-alarm.png) | ![Aviso verde de tero-test-alb-5xx](20-discord-test-alb-5xx-ok.png) |
| prod | ![Aviso rojo de tero-prod-alb-5xx](21-discord-prod-alb-5xx-alarm.png) | ![Aviso verde de tero-prod-alb-5xx](22-discord-prod-alb-5xx-ok.png) |

Con esto, la cadena alarma → SNS → Lambda → secreto → Discord está probada en los tres ambientes.

## Uso de IA

La elección entre la caída real y el estado forzado, los comandos de diagnóstico, la lectura de las métricas y la redacción de este documento se hicieron con apoyo de Claude (Anthropic). @RominaRamon10 decidió la prueba, la corrió en dev desde CloudShell, interpretó los resultados y sacó las capturas.
