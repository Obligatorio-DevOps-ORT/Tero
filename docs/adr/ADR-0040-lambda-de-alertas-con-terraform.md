# ADR-0040: La Lambda de alertas en Terraform: módulo propio suscrito al tema de las alarmas, permisos acotados y sin mail de respaldo

- **Estado:** Aceptada
- **Fecha:** 2026-12-05
- **Decisores:** @Mariocgf
- **Tarea / PRs:** S4-09 (#61), PR #156. Crea en AWS la Lambda de [ADR-0031](ADR-0031-lambda-de-alertas-a-discord.md) y la conecta al tema de [ADR-0035](ADR-0035-alarmas-de-cloudwatch.md)

## Contexto

- **La letra (sección 7.2) pide al menos un servicio serverless** integrado con el resto de la arquitectura. El código de la Lambda ya estaba en `lambda/alertas/` (S4-08, [ADR-0031](ADR-0031-lambda-de-alertas-a-discord.md)), probado solo en local. Faltaba crearla en AWS.
- **Las alarmas ya publicaban en un tema SNS sin suscriptores.** S4-07 creó `tero-<env>-alertas` en `infra/modules/alarms` y lo expone en el output `alertas_sns_topic_arn` ([ADR-0035](ADR-0035-alarmas-de-cloudwatch.md)).
- **El ADR-0031 dejó un punto abierto para S4-09:** si se suscribe también un mail al tema como respaldo cuando falla Discord.
- **Cada push a `main` aplica dev desde el CI** (Linux), y los `apply` manuales se hacen desde un clon de Windows con WSL ([ADR-0034](ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md)). En ese clon, `core.autocrlf=true` deja los archivos con CRLF en el disco (`git ls-files --eol` mostraba `i/lf w/crlf` para `lambda/alertas/handler.py`), y en `/mnt/d` los archivos se ven con permisos 0777. Es el mismo problema que tuvo `init-db.sql` en el #144.
- **`tero-ci` es administrador** ([ADR-0015](ADR-0015-credenciales-aws-ci.md)): el pipeline puede crear el rol de IAM y la función sin cambios en sus permisos.

## Decisión

**Un módulo nuevo, `infra/modules/alertas`, que se suscribe al tema SNS de `alarms` y no sabe qué alarmas existen.** `alarms` detecta y publica; `alertas` avisa. El tema es el contrato entre los dos (publicador/suscriptor): una alarma nueva llega a Discord sin tocar la Lambda, y otro destino se suma sin tocar las alarmas.

```
modules/alarms                          modules/alertas
CloudWatch Alarm ──► SNS tero-<env>-alertas ──► Lambda tero-<env>-alertas ──► Discord
```

| Recurso | Valor | Por qué |
| --- | --- | --- |
| `data "archive_file"` | Zip con **solo** `handler.py` (`source_file`), en `infra/.terraform/alertas.zip`, con `output_file_mode = "0644"` | Las pruebas, los eventos y el README no van a AWS. `.terraform/` ya está en `.gitignore`. El modo fijo hace que el zip dé el mismo hash desde WSL y desde el CI |
| `.gitattributes` | `lambda/**/*.py text eol=lf` | Con CRLF en Windows y LF en el CI, el hash del zip cambiaría según quién aplique y Terraform actualizaría la Lambda en cada `apply` |
| `aws_secretsmanager_secret` | `tero-<env>/discord-webhook`, sin `secret_version`, con `var.secrets_recovery_window_in_days` | El valor (la URL, en texto plano) se carga por CLI y nunca pasa por el state ([ADR-0027](ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md)). Va en el módulo y no en `modules/secrets`: el secreto, el rol que lo lee y la función se crean y se borran juntos |
| `aws_cloudwatch_log_group` | `/aws/lambda/tero-<env>-alertas`, con `var.log_retention_days` y `log_group_class` por defecto | Si lo creara Lambda en la primera invocación, quedaría sin retención y fuera de Terraform ([ADR-0024](ADR-0024-logs-en-cloudwatch.md)) |
| Rol `tero-<env>-alertas-lambda` | Política propia: `logs:CreateLogStream` y `logs:PutLogEvents` sobre ese log group, y `secretsmanager:GetSecretValue` sobre ese secreto | Mínimo privilegio. `AWSLambdaBasicExecutionRole` permite crear log groups y escribir en cualquiera (`Resource: "*"`) |
| `aws_lambda_function` | `python3.12`, `handler.lambda_handler`, 15 s, 128 MB, **sin `vpc_config`**; variables `WEBHOOK_SECRET_ARN`, `AMBIENTE` y `RUNBOOK_URL`; `logging_config` con su log group | Lo que pide `lambda/alertas/README.md`. Fuera de la VPC sale a internet sin el NAT ([ADR-0010](ADR-0010-salida-internet-subredes-privadas.md)) |
| `aws_lambda_permission` | `sns.amazonaws.com`, con `source_arn` = el tema del ambiente | Sin `source_arn`, cualquier tema SNS podría invocar la función (*confused deputy*) |
| `aws_sns_topic_subscription` | Protocolo `lambda`, con `depends_on` al permiso | Que el primer mensaje no rebote por falta de permiso |

- **`RUNBOOK_URL` fija en `infra/main.tf`:** `https://github.com/Obligatorio-DevOps-ORT/Tero/blob/main/docs/procedimientos-alarmas.md` (S4-13, #151). Es el mismo procedimiento en los tres ambientes.
- **Sin mail de respaldo** (cierra el punto pendiente del ADR-0031): ver la tabla de abajo.
- **Reintentos:** los de Lambda por defecto para invocaciones asíncronas (2), sin cola de mensajes fallidos, como ya decía el ADR-0031.
- **Dos excepciones de Semgrep (`p/default`), con `nosemgrep` y la justificación al lado en `infra/modules/alertas/main.tf`:**
  - `aws-lambda-environment-unencrypted`: las variables de entorno se cifran con la clave administrada por AWS, sin KMS propia. No llevan secretos (el ARN del secreto, el ambiente y un link público): el webhook está en Secrets Manager justamente para no ponerlo acá. Es el mismo criterio que los log groups ([ADR-0024](ADR-0024-logs-en-cloudwatch.md)), los secretos ([ADR-0027](ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md)) y el tema SNS ([ADR-0035](ADR-0035-alarmas-de-cloudwatch.md)).
  - `aws-lambda-x-ray-tracing-not-active`: sin X-Ray. Activarlo pide `xray:PutTraceSegments` y `xray:PutTelemetryRecords` sobre `"*"`, porque esas acciones no se acotan por recurso, y abre un comodín en un rol de mínimo privilegio. Sin el SDK de X-Ray en el código, la traza solo mostraría la inicialización y la invocación, que ya da la línea `REPORT` del log; no mostraría cuánto tarda Secrets Manager ni cuánto tarda Discord.
- **Otros cambios:** el provider `hashicorp/archive` (`~> 2.8`, se instaló la 2.8.1) en `infra/providers.tf` y en `.terraform.lock.hcl`, y los outputs `alertas_lambda_name`, `alertas_webhook_secret_name` y `alertas_log_group_name`.

## Alternativas consideradas

**Dónde poner la Lambda**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** módulo propio que se suscribe al tema | Cada módulo tiene un dueño (Cont./Obs. y Infra) y cambia solo; el tema desacopla las alarmas del destino | Dos módulos con nombres parecidos (`alarms` y `alertas`) |
| Dentro de `modules/alarms` | Todo junto | Mezcla detectar y avisar; cambiar Discord por otro destino obliga a tocar las alarmas |

**Permisos del rol**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** política propia con los dos recursos exactos | Mínimo privilegio, se lee en un solo lugar | Una política más que mantener |
| `AWSLambdaBasicExecutionRole` + política del secreto | Lo más común en los ejemplos | Permite escribir en todos los log groups de la cuenta |

**Cómo empaquetar el código**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** `archive_file` de `handler.py` en cada `plan` | No hay que construir nada aparte; el zip sale del mismo commit que se aplica | Hay que fijar LF y los permisos para que el hash no cambie entre máquinas |
| `source_dir` con `excludes` | Sirve si el código se parte en varios archivos | Hay que acordarse de excluir cada archivo nuevo de pruebas o de ejemplo |
| Zip versionado en el repo | Hash siempre igual | Un binario en el repo que se puede desincronizar del código |
| Zip construido en el CI y subido a S3 | Lo usual con dependencias | Un paso más en el pipeline y un bucket; este código no tiene dependencias |

**Hallazgos de Semgrep en la función**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** `nosemgrep` justificado en los dos | El rol sigue sin comodines; sin costo | Dos supresiones más en el código y en el registro de hallazgos |
| KMS propia para las variables de entorno | Cumple la regla | ~USD 1 por mes por ambiente y una política más, para cifrar valores que no son secretos |
| X-Ray activo (`tracing_config { mode = "Active" }`) | Cumple la regla; trazas casi gratis (capa gratuita de 100.000 por mes) | Permisos sobre `"*"` en el rol; sin el SDK, poca información nueva |

**Mail de respaldo cuando falla Discord**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Elegida:** sin mail | Nada que confirmar ni datos personales en el repo | Si Discord está caído o se borra el webhook, el aviso se pierde después de los reintentos (ya aceptado en el ADR-0031) |
| Suscripción `email` en Terraform | Un segundo canal | El repo es público ([ADR-0004](ADR-0004-repositorio-publico-en-organizacion-propia.md)): la dirección quedaría expuesta en un `.tfvars`. Cada suscripción se confirma a mano desde el mail, en cada ambiente |
| Suscripción `email` por `-var` o por CLI | La dirección no queda en el repo | Con `-var`, el siguiente `apply` del pipeline la borra; por CLI, queda fuera de Terraform |

## Consecuencias

- **Lo bueno:** las alarmas llegan a Discord en segundos, con el link al procedimiento. Probado en dev el 2026-12-05: el `plan` dio 7 recursos a crear y nada más; `aws cloudwatch set-alarm-state` sobre `tero-dev-alb-5xx` trajo el mensaje rojo (motivo "Prueba S4-09: Lambda de alertas"), y en la evaluación siguiente CloudWatch la volvió a OK sola y llegó el verde. En los logs: `"msg": "Notificacion enviada"`, `"status": 204`, sin la URL. Con eso queda probado que CloudWatch publica en el tema, que SNS tiene permiso para invocar y que el rol alcanza para leer el secreto y escribir los logs. Un segundo `plan` dio `No changes`: el zip da el mismo hash entre una corrida y otra.
- **Lo que aceptamos:**
  - **El secreto se carga a mano en cada ambiente** después del primer `apply` (`read -s URL && aws secretsmanager put-secret-value --secret-id tero-<env>/discord-webhook --secret-string "$URL" && unset URL`). Hasta entonces, cada alarma termina en error en la Lambda. Es el mismo canal para los tres ambientes, así que es la misma URL.
  - **En dev el secreto se borra sin ventana de recuperación** (`secrets_recovery_window_in_days = 0`): al recrear dev antes de la defensa hay que volver a cargarlo, igual que `tero-dev/admin`.
  - **La primera invocación tarda unos 6 s** (5,8 s en la prueba, 88 MB de 128): en frío se suman Secrets Manager y Discord. El timeout de 15 s deja margen.
  - **Costo:** USD 0,40 por mes por secreto y ambiente. Lambda, SNS y los logs de la Lambda entran en la capa gratuita con este volumen.
- **Qué haría cambiar esta decisión:** que el código necesite dependencias (pasar a un zip construido en el CI), que el equipo cambie de destino (sumar otro suscriptor al tema) o que se pida un canal de respaldo (mail por SES o una cola de mensajes fallidos).
- **Pendientes:**
  - ~~Confirmar en el plan del CI del PR y en el deploy después del merge que la Lambda no se actualiza: así se ve que el zip da el mismo hash en el CI que en WSL.~~ Confirmado el 06/12: en el `apply` de dev de los runs CI #205 (merge del #165) y CI #211 (merge del #166), y en el `terraform plan` de dev del PR #166, `module.alertas.aws_lambda_function.this` solo aparece en `Refreshing state` y nunca como `will be updated`. El plan del #166 propone 18 cambios, todos de ECS (`6 to add, 6 to change, 6 to destroy`), y ninguno de la Lambda.
  - ~~Cargar `tero-test/discord-webhook` y `tero-prod/discord-webhook` cuando el pipeline promueva a esos ambientes (S4-03 y S4-04).~~ Confirmado el 06/12: con `set-alarm-state` sobre `tero-test-alb-5xx` y `tero-prod-alb-5xx` llegaron a Discord los avisos rojos y verdes con "Ambiente: test" y "Ambiente: prod" (capturas 19–22 en [`alarma-disparada.md`](../observabilidad/alarma-disparada.md#prueba-de-los-avisos-de-test-y-prod-0612)).
  - ~~S5-02: las capturas del mensaje rojo y del verde son la evidencia de una alarma disparada~~ Hecho: [`docs/observabilidad/alarma-disparada.md`](../observabilidad/alarma-disparada.md) (6 avisos, todos con `status 204`).

## Uso de IA

El diseño del módulo, la comparación de alternativas y la redacción de este ADR se hicieron con apoyo de Claude (Anthropic). @Mariocgf escribió el código, decidió ir sin mail de respaldo y justificar los dos hallazgos de Semgrep, corrió Semgrep en local, el `plan` y el `apply` en dev, cargó el secreto y probó la alarma con el mensaje en Discord y los logs de la Lambda.
