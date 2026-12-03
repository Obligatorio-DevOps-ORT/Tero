# Lambda de alertas (S4-08)

Recibe las alarmas de CloudWatch y manda un mensaje formateado a un canal de Discord.

```
CloudWatch Alarm  →  SNS (tema)  →  Lambda (este código)  →  webhook de Discord
   detecta            reparte        formatea                  quién lo lee
```

La decisión y sus alternativas están en [ADR-0031](../../docs/adr/ADR-0031-lambda-de-alertas-a-discord.md).

## Archivos

| Archivo | Qué es |
| --- | --- |
| `handler.py` | El código de la Lambda. Punto de entrada: `handler.lambda_handler` |
| `eventos/alarma-ALARM.json` | Evento de ejemplo: así llega una alarma que se dispara (SNS envuelve el JSON de CloudWatch) |
| `eventos/alarma-OK.json` | El mismo evento cuando la alarma vuelve a OK |
| `test_handler.py` | Pruebas del formateo y de la validación de la URL, sin red ni AWS |

Solo usa la librería estándar de Python y `boto3`, que ya viene en el runtime de Lambda: no hay `requirements.txt` ni dependencias que empaquetar.

## El mensaje

- Título con el estado y el nombre de la alarma, en **rojo** (ALARM), **verde** (OK) o **amarillo** (INSUFFICIENT_DATA).
- Campos: ambiente, servicio, cambio de estado (`OK → ALARM`), motivo, link a la alarma en la consola y link al procedimiento de respuesta (S4-13).
- Si llega por SNS un mensaje que no es una alarma, lo manda como texto.

## Probar en local (Git Bash en Windows)

Desde la raíz del repo. `MSYS_NO_PATHCONV=1` y `pwd -W` evitan que Git Bash cambie las rutas que van para Docker.

**1. Pruebas, sin Discord ni AWS** (`-B` evita que Python deje una carpeta `__pycache__` en el repo):

```bash
MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W)/lambda/alertas:/app" -w /app \
  python:3.12-slim python -B -m unittest -v
```

**2. De punta a punta, con la imagen oficial de Lambda y el webhook real:**

La imagen `public.ecr.aws/lambda/python:3.12` trae el mismo runtime que AWS (con `boto3`) y un emulador que permite invocar la función con `curl`.

```bash
# Pegar la URL del webhook y Enter (no se ve en pantalla ni queda en el historial)
read -s DISCORD_WEBHOOK_URL && export DISCORD_WEBHOOK_URL

MSYS_NO_PATHCONV=1 docker run --rm -d --name lambda-alertas -p 9000:8080 \
  -e DISCORD_WEBHOOK_URL -e AMBIENTE=dev \
  -e RUNBOOK_URL=https://github.com/Obligatorio-DevOps-ORT/Tero/tree/main/docs \
  -v "$(pwd -W)/lambda/alertas:/var/task:ro" \
  public.ecr.aws/lambda/python:3.12 handler.lambda_handler

curl -s -X POST http://localhost:9000/2015-03-31/functions/function/invocations \
  -d @lambda/alertas/eventos/alarma-ALARM.json     # → {"enviados": 1} y mensaje rojo en Discord
curl -s -X POST http://localhost:9000/2015-03-31/functions/function/invocations \
  -d @lambda/alertas/eventos/alarma-OK.json        # → mensaje verde

docker logs lambda-alertas      # una línea JSON por envío (esquema de ADR-0023)
docker stop lambda-alertas
unset DISCORD_WEBHOOK_URL
```

`DISCORD_WEBHOOK_URL` es **solo para local**. En AWS la URL se lee de Secrets Manager.

## Lo que necesita S4-09 (crear la Lambda con Terraform)

| Qué | Valor |
| --- | --- |
| Runtime / handler | `python3.12` / `handler.lambda_handler` |
| Código | Zip de `lambda/alertas/` con `archive_file` (excluir `test_handler.py` y `eventos/`) |
| Red | **Sin `vpc_config`**: fuera de la VPC sale a internet sin el NAT (ADR-0010) |
| Timeout / memoria | 15 s / 128 MB (peor caso en frío: 8 s de Secrets Manager + 5 s de Discord) |
| Variables de entorno | `WEBHOOK_SECRET_ARN`, `AMBIENTE = var.env`, `RUNBOOK_URL` |
| Secreto | `tero-<env>/discord-webhook`: Terraform crea el secreto **vacío** y el valor (la URL, texto plano) se carga por CLI, igual que `tero-<env>/admin` (ADR-0027) |
| Permisos del rol | `AWSLambdaBasicExecutionRole` (logs) + `secretsmanager:GetSecretValue` solo sobre ese ARN |
| Disparador | `aws_sns_topic_subscription` (protocolo `lambda`) + `aws_lambda_permission` para `sns.amazonaws.com` |
| Alarmas (S4-07) | `alarm_actions` y `ok_actions` apuntando al tema SNS, para avisar también cuando se resuelve |
| Nombres de alarmas | Sugerido: `tero-<env>-<servicio>-<condición>`, con `alarm_description` en una frase |

Carga del valor del secreto, sin que la URL quede en el historial:

```bash
read -s URL && aws secretsmanager put-secret-value \
  --secret-id tero-dev/discord-webhook --secret-string "$URL" && unset URL
```

Prueba en AWS, una vez creada: `aws cloudwatch set-alarm-state --alarm-name <alarma> --state-value ALARM --state-reason "Prueba S5-02"`.
