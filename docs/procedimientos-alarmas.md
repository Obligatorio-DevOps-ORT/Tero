# Procedimientos de respuesta a las alarmas

Este documento explica qué hacer cuando llega una alerta al canal `#alertas` de Discord.
Cada mensaje de alerta trae un link **"Qué hacer"** que apunta a esta página
(variable `RUNBOOK_URL` de la Lambda, ver [ADR-0031](adr/ADR-0031-lambda-de-alertas-a-discord.md) y `lambda/alertas/`).
El link aparece solo si la Lambda tiene cargada esa variable, que se configura al crearla con Terraform (S4-09).

Las alarmas están definidas en Terraform, en `infra/modules/alarms` (S4-07, [ADR-0035](adr/ADR-0035-alarmas-de-cloudwatch.md)).
Todas notifican al tema SNS `tero-<env>-alertas`, tanto cuando se disparan (mensaje **ALARM**, rojo)
como cuando se recuperan (mensaje **OK**, verde).
Al crear las alarmas (por ejemplo, al levantar un ambiente) llega un mensaje **OK** por cada una:
es el aviso de que empezaron a vigilar y todo está bien, no hay nada que resolver.

| Alarma | Qué vigila | Se dispara cuando |
| --- | --- | --- |
| [`tero-<env>-<servicio>-sin-tareas`](#sin-tareas) | Disponibilidad de cada servicio | El servicio tiene menos de 1 tarea corriendo durante 2 minutos (sin datos también cuenta como ALARM) |
| [`tero-<env>-alb-5xx`](#alb-5xx) | Errores de servidor que ve el usuario | 5 o más respuestas 5xx (de la aplicación o del ALB) en 5 minutos |

## Antes de empezar (para cualquier alarma)

1. **Mirar el ambiente en el nombre de la alarma** (`dev`, `test` o `prod`). En `prod` se avisa al equipo antes de tocar nada.
2. **Mirar si llegaron otras alertas al mismo tiempo.** Por ejemplo, un servicio sin tareas suele generar también 5xx en el ALB: en ese caso se empieza por la de `sin-tareas`, que es la causa.
3. **Revisar si hubo un despliegue reciente**: la pestaña *Actions* del repo (job "Despliegue a dev") o el último merge a `main`. Si la alerta empezó justo después, lo más probable es que el cambio sea la causa.
4. Avisar en `#alertas` que alguien la está mirando (por ejemplo, responder al mensaje con 👀), para no investigar dos personas lo mismo.

Comandos comunes (con las credenciales de AWS configuradas, región `us-east-2`):

```bash
# Si el AWS CLI no tiene región configurada (error "You must specify a region")
aws configure set region us-east-2

# Estado actual de las alarmas del ambiente
aws cloudwatch describe-alarms --alarm-name-prefix tero-dev- \
  --query "MetricAlarms[].{Alarma:AlarmName,Estado:StateValue,Motivo:StateReason}" --output table

# Datos de la infraestructura del ambiente (el cluster se llama tero-<env>, por ejemplo tero-dev)
cd infra && terraform output
```

---

## sin-tareas

**Alarma:** `tero-<env>-<servicio>-sin-tareas` (hay una por servicio: catalog, cart, orders, checkout, ui y admin).
Solo existe en los ambientes con Container Insights prendido (dev y prod; en test no hay), porque es quien publica la métrica ([ADR-0018](adr/ADR-0018-container-insights.md), [ADR-0035](adr/ADR-0035-alarmas-de-cloudwatch.md)).

### Qué significa

El service de ECS de ese microservicio no tiene ninguna tarea corriendo. Para el usuario,
la parte de la tienda que depende de ese servicio no funciona (por ejemplo, sin `catalog` no se ven productos;
sin `checkout` no se puede comprar).

Métrica: `RunningTaskCount` de Container Insights, menor a 1 durante 2 minutos.
Si la métrica deja de llegar, la alarma también se dispara: que no haya datos se trata como "no hay tareas".

### Primeros pasos de diagnóstico

1. **Ver el estado del service y sus eventos** (los eventos dicen por qué ECS no logra mantener la tarea):

   ```bash
   aws ecs describe-services --cluster tero-dev --services <servicio> \
     --query "services[0].{Deseadas:desiredCount,Corriendo:runningCount,Pendientes:pendingCount,Eventos:events[:5].message}"
   ```

2. **Ver por qué se detuvo la última tarea:**

   ```bash
   aws ecs list-tasks --cluster tero-dev --service-name <servicio> --desired-status STOPPED
   aws ecs describe-tasks --cluster tero-dev --tasks <task-arn> \
     --query "tasks[0].{Motivo:stoppedReason,Contenedor:containers[0].reason,Salida:containers[0].exitCode}"
   ```

3. **Leer los logs del servicio** (log group `/ecs/tero-<env>/<servicio>`, ADR-0024). Los logs están en JSON (ADR-0023), así que se pueden filtrar por nivel:

   ```bash
   aws logs tail /ecs/tero-dev/<servicio> --since 30m --filter-pattern '{ $.level = "ERROR" }'
   ```

### Causas conocidas y cómo se resuelven

| Lo que se ve | Causa probable | Qué hacer |
| --- | --- | --- |
| `desiredCount` es 0 | Alguien apagó el service a propósito (0 lo apaga sin borrarlo) | Confirmar con el equipo si fue intencional; si no, volver a subirlo a 1 con `aws ecs update-service --cluster tero-dev --service <servicio> --desired-count 1` |
| Un despliegue nuevo no arranca | La imagen nueva falla al iniciar | El circuit breaker corta el despliegue y vuelve solo a la versión anterior ([ADR-0033](adr/ADR-0033-servicios-ecs-con-service-connect.md)); el job "Despliegue a dev" falla y dice qué service hizo rollback ([ADR-0034](adr/ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md)). Corregir el código con un PR nuevo, o revertir el merge (ver [Cómo revertir un despliegue](#cómo-revertir-un-despliegue)). En el primer despliegue de un service no hay versión anterior a la que volver |
| `CannotPullContainerError` | La imagen con ese tag no está en ECR (retención, ver ADR-0013) o falta permiso | Comprobar en ECR que exista la imagen con el SHA desplegado. Si no está, la forma segura es que el pipeline publique una nueva: un merge a `main` construye la imagen y la despliega. Un `apply` manual con otro SHA tiene los mismos riesgos que en "Empezó después de un despliegue" (alb-5xx) |
| `ResourceInitializationError` al leer secretos | La tarea no puede leer Secrets Manager | Revisar que el secreto exista y que el rol de ejecución tenga permiso |
| La tarea arranca y se cae enseguida, en loop | Error de la aplicación al iniciar (por ejemplo, cart no reintenta la conexión a Postgres) | Leer los logs; comprobar que RDS esté disponible; si el problema vino con un despliegue, ver "Un despliegue nuevo no arranca" y "Cómo revertir un despliegue" |
| `stoppedReason` dice que la tarea Spot fue interrumpida (dev y test) | AWS recuperó la capacidad de Fargate Spot (ADR-0017) | Normalmente ECS lanza otra tarea solo; esperar unos minutos. Si se repite seguido, considerar Fargate común |
| Solo ui o admin: el target group los marca *unhealthy* | No responden `200` en `GET /health` (el ALB prueba cada 15 s y los saca después de 3 fallos) | Revisar los logs y el target group en la consola (EC2 → Target groups → `tero-<env>-ui` o `-admin` → Targets) |

Para forzar que ECS vuelva a lanzar las tareas después de corregir la causa:

```bash
aws ecs update-service --cluster tero-dev --service <servicio> --force-new-deployment
```

### Cuándo se cierra

Cuando llega a `#alertas` el mensaje **OK** (verde) de la misma alarma: el service volvió a tener al menos una tarea corriendo.
Después, anotar en el hilo del mensaje la causa y qué se hizo.

---

## alb-5xx

**Alarma:** `tero-<env>-alb-5xx`

### Qué significa

Los usuarios están recibiendo errores de servidor. La alarma suma dos métricas del ALB:

- `HTTPCode_Target_5XX_Count`: errores 5xx que devolvió **la aplicación** (ui o admin).
- `HTTPCode_ELB_5XX_Count`: errores que generó **el propio ALB**, típicamente `502` o `503` cuando no hay ninguna tarea sana detrás.

Se dispara con 5 o más errores en 5 minutos. Si no hay tráfico (no hay datos), la alarma queda en OK.

### Primeros pasos de diagnóstico

1. **¿Hay además una alarma `sin-tareas`?** Si sí, ir primero a [esa sección](#sin-tareas): los 5xx son la consecuencia.
2. **Ver cuál de las dos métricas subió** (consola de CloudWatch → la alarma → gráfico, o):

   ```bash
   aws cloudwatch get-metric-statistics --namespace AWS/ApplicationELB \
     --metric-name HTTPCode_ELB_5XX_Count --dimensions Name=LoadBalancer,Value=$ARN_SUFFIX \
     --start-time $(date -u -d '-30 min' +%FT%TZ) --end-time $(date -u +%FT%TZ) \
     --period 60 --statistics Sum
   ```

   (Repetir con `HTTPCode_Target_5XX_Count`.) `$ARN_SUFFIX` es la parte del ARN del ALB que va después de `loadbalancer/`; se obtiene así:

   ```bash
   ARN_SUFFIX=$(aws elbv2 describe-load-balancers --names tero-dev-alb \
     --query "LoadBalancers[0].LoadBalancerArn" --output text | sed 's#.*:loadbalancer/##')
   ```

   Es más fácil mirarlo en la consola: CloudWatch → Alarmas → `tero-<env>-alb-5xx` muestra el gráfico con la suma.

   - Si subió **ELB 5xx** → el ALB no tiene a quién mandarle el tráfico: revisar los target groups (targets *unhealthy*) y las tareas de ui y admin.
   - Si subió **Target 5xx** → la aplicación responde con error: seguir con los logs.

3. **Buscar los errores en los logs** con CloudWatch Logs Insights (las rutas `/admin`, `/admin/*` y `/auth/*` van a admin y el resto a ui), eligiendo los log groups `/ecs/tero-<env>/ui`, `/ecs/tero-<env>/admin` y los servicios internos (un 5xx en ui muchas veces viene de catalog, cart, orders o checkout):

   ```
   fields @timestamp, service, level, msg, status, path
   | filter level = "ERROR" or status >= 500
   | sort @timestamp desc
   | limit 50
   ```

   Ojo: el log group de cart es `/ecs/tero-<env>/cart`, pero dentro del JSON el campo es `"service":"carts"` ([ADR-0024](adr/ADR-0024-logs-en-cloudwatch.md)).

### Causas conocidas y cómo se resuelven

| Lo que se ve | Causa probable | Qué hacer |
| --- | --- | --- |
| ELB 5xx (`502`/`503`), targets *unhealthy* | ui o admin sin tareas sanas | Seguir el procedimiento de [sin-tareas](#sin-tareas) |
| Target 5xx con errores de conexión a la base | RDS no disponible o credenciales incorrectas | Revisar el estado de RDS en la consola y el secreto de la base (en admin, el log lo muestra como `"msg":"error en un request"` con la causa)|
| Target 5xx en el checkout | Redis (ElastiCache) no responde o está lleno (las claves no vencen, ver ADR-0030) | Revisar el estado y la memoria de ElastiCache |
| Empezó después de un despliegue | Error en el código nuevo que no impide arrancar (el circuit breaker no lo detecta, porque las tareas siguen corriendo) | Abrir un PR con `git revert` del merge que trajo el error: `main` vuelve al código bueno y el pipeline lo despliega como cualquier cambio ([ADR-0034](adr/ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md)). Ver [Cómo revertir un despliegue](#cómo-revertir-un-despliegue) más abajo. Solo en una urgencia, mientras tanto: `terraform apply` manual con `-var image_tag=<SHA anterior>`, sin que haya un despliegue del pipeline corriendo; el error vuelve con el próximo merge si no se hace el revert |

### Cuándo se cierra

Cuando llega el mensaje **OK** (verde) de `tero-<env>-alb-5xx`: en los últimos 5 minutos hubo menos de 5 errores.
Conviene abrir la tienda y hacer una compra de prueba para confirmar que el usuario ya no ve errores,
y dejar en el hilo del mensaje la causa y qué se hizo.

---

## Cómo revertir un despliegue

Si un merge a `main` trajo un error, se deshace con un commit nuevo que revierte ese merge, por un PR como cualquier cambio:

```bash
git switch main
git pull
git switch -c revert/<descripcion-corta>
git log --merges --oneline -5          # buscar el SHA del merge que trajo el error
git revert -m 1 <sha-del-merge>
git push -u origin revert/<descripcion-corta>
```

`-m 1` indica que se conserva el lado de `main` (el primer padre del merge) y se deshace lo que trajo la rama.
Al mergear el PR, el pipeline despliega `main` sin el cambio. Después, el arreglo va en un PR nuevo, en una rama creada desde `main`.
Ojo: Git considera que los commits revertidos ya están en `main`, así que volver a mergear la rama original no los trae de nuevo. Para recuperar el cambio original, la rama del arreglo empieza revirtiendo el revert (`git revert <sha-del-revert>`) y después suma la corrección.

---

## Cómo probar una alarma sin romper nada

Para comprobar que la notificación llega a Discord (y que el link de este documento funciona) se puede forzar el estado de una alarma:

```bash
aws cloudwatch set-alarm-state --alarm-name tero-dev-alb-5xx \
  --state-value ALARM --state-reason "Prueba manual del procedimiento"
```

CloudWatch la vuelve a evaluar en el siguiente período y, si la métrica está bien, vuelve sola a OK (llega el mensaje verde).
