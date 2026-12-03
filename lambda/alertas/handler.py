"""Lambda de alertas de Tero (S4-08).

Recibe las alarmas de CloudWatch a traves de un tema SNS y manda un mensaje
formateado a un canal de Discord por webhook.

Flujo: CloudWatch Alarm -> SNS -> esta Lambda -> webhook de Discord

Variables de entorno:
  WEBHOOK_SECRET_ARN   ARN (o nombre) del secreto de Secrets Manager con la URL
                       del webhook. Es la que se usa en AWS.
  DISCORD_WEBHOOK_URL  Solo para probar en local: si esta definida, se usa en
                       lugar del secreto. En AWS NO se configura.
  AMBIENTE             dev, test o prod (lo pone Terraform).
  RUNBOOK_URL          Link al procedimiento de respuesta de las alarmas (S4-13).

Solo usa la libreria estandar de Python, mas boto3, que ya viene incluido en el
runtime de Lambda. No hace falta empaquetar dependencias.
"""

import json
import os
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone

SERVICIO = "alertas"

# Color de la barra lateral del mensaje en Discord, segun el estado de la alarma
COLORES = {
    "ALARM": 0xE74C3C,              # rojo
    "OK": 0x2ECC71,                 # verde
    "INSUFFICIENT_DATA": 0xF1C40F,  # amarillo
}
EMOJIS = {"ALARM": "🔴", "OK": "🟢", "INSUFFICIENT_DATA": "🟡"}

# Discord bloquea el User-Agent por defecto de Python (error 1010), por eso
# mandamos uno propio.
USER_AGENT = "tero-alertas (https://github.com/Obligatorio-DevOps-ORT/Tero, 1.0)"

# La URL se guarda aca despues de leerla la primera vez, para no llamar a
# Secrets Manager en cada invocacion mientras la Lambda siga "caliente".
_webhook_cache = None


def log(level, msg, **campos):
    """Escribe una linea JSON con el esquema comun de ADR-0023."""
    linea = {
        "time": datetime.now(timezone.utc).isoformat(),
        "level": level,
        "msg": msg,
        "service": SERVICIO,
    }
    linea.update(campos)
    print(json.dumps(linea, ensure_ascii=False))


def obtener_webhook_url():
    """Devuelve la URL del webhook. Nunca la escribe en los logs."""
    global _webhook_cache
    if _webhook_cache:
        return _webhook_cache

    url_local = os.environ.get("DISCORD_WEBHOOK_URL")
    if url_local:
        _webhook_cache = url_local
        return _webhook_cache

    arn = os.environ.get("WEBHOOK_SECRET_ARN")
    if not arn:
        raise RuntimeError("Falta la variable WEBHOOK_SECRET_ARN")

    # Se importan aca para poder probar el formateo sin boto3
    import boto3
    from botocore.config import Config

    # Timeouts explicitos: los de boto3 por defecto son de 60 s, mas que el
    # timeout de la Lambda. Peor caso: 2 intentos x (2 s + 2 s) = 8 s.
    config = Config(connect_timeout=2, read_timeout=2, retries={"total_max_attempts": 2})
    cliente = boto3.client("secretsmanager", config=config)
    _webhook_cache = cliente.get_secret_value(SecretId=arn)["SecretString"].strip()
    return _webhook_cache


def region_de(alarma):
    """Saca la region (us-east-2) del ARN de la alarma."""
    partes = alarma.get("AlarmArn", "").split(":")
    if len(partes) > 3 and partes[3]:
        return partes[3]
    return os.environ.get("AWS_REGION", "us-east-2")


def servicio_de(alarma):
    """Busca el servicio en las dimensiones de la metrica (ServiceName en ECS)."""
    dimensiones = alarma.get("Trigger", {}).get("Dimensions", [])
    for d in dimensiones:
        if d.get("name") in ("ServiceName", "LogGroupName", "LoadBalancer"):
            return d.get("value")
    return "-"


def recortar(texto, maximo):
    """Discord rechaza el mensaje si un campo supera su limite de caracteres."""
    texto = str(texto)
    return texto if len(texto) <= maximo else texto[: maximo - 1] + "…"


def armar_mensaje(alarma):
    """Convierte el JSON de la alarma en el mensaje (embed) de Discord."""
    estado = alarma.get("NewStateValue", "DESCONOCIDO")
    nombre = alarma.get("AlarmName", "alarma-sin-nombre")
    region = region_de(alarma)
    ambiente = os.environ.get("AMBIENTE", "-")

    link_alarma = (
        f"https://{region}.console.aws.amazon.com/cloudwatch/home"
        f"?region={region}#alarmsV2:alarm/{urllib.parse.quote(nombre)}"
    )

    campos = [
        {"name": "Ambiente", "value": ambiente, "inline": True},
        {"name": "Servicio", "value": recortar(servicio_de(alarma), 1024), "inline": True},
        {"name": "Estado", "value": f"{alarma.get('OldStateValue', '?')} → {estado}", "inline": True},
        {"name": "Motivo", "value": recortar(alarma.get("NewStateReason", "-"), 1024)},
        {"name": "Ver la alarma", "value": f"[Abrir en CloudWatch]({link_alarma})"},
    ]
    runbook = os.environ.get("RUNBOOK_URL")
    if runbook:
        campos.append({"name": "Qué hacer", "value": f"[Procedimiento de respuesta]({runbook})"})

    embed = {
        "title": recortar(f"{EMOJIS.get(estado, '⚪')} {estado} · {nombre}", 256),
        "description": recortar(alarma.get("AlarmDescription") or "Sin descripción", 4096),
        "color": COLORES.get(estado, 0x95A5A6),
        "fields": campos,
        "footer": {"text": f"Tero · CloudWatch · {region}"},
    }
    cambio = alarma.get("StateChangeTime")
    if cambio:
        embed["timestamp"] = cambio
    return {"username": "Alertas Tero", "embeds": [embed]}


def armar_mensaje_texto(texto):
    """Para mensajes de SNS que no son una alarma (por ejemplo, una prueba)."""
    return {"username": "Alertas Tero", "content": recortar(texto, 2000)}


HOSTS_PERMITIDOS = ("discord.com", "discordapp.com")


def validar_url(url):
    """Solo se aceptan URLs https de Discord: evita que un valor mal cargado en el
    secreto haga que urllib abra un archivo local (file://) u otro sitio."""
    partes = urllib.parse.urlparse(url)
    if partes.scheme != "https" or partes.hostname not in HOSTS_PERMITIDOS:
        raise ValueError("La URL del webhook no es una URL https de Discord")
    return url


def enviar_a_discord(payload):
    datos = json.dumps(payload).encode("utf-8")
    pedido = urllib.request.Request(
        validar_url(obtener_webhook_url()),
        data=datos,
        headers={"Content-Type": "application/json", "User-Agent": USER_AGENT},
        method="POST",
    )
    # La URL ya paso por validar_url (solo https y hosts de Discord): ver ADR-0031
    # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected
    with urllib.request.urlopen(pedido, timeout=5) as respuesta:
        return respuesta.status


# Codigos de Discord en los que vale la pena reintentar: limite de envios (429)
# y errores del propio Discord (5xx). Un 4xx (por ejemplo 404 si se borro el
# webhook) no se arregla reintentando.
def es_reintentable(status):
    return status == 429 or status >= 500


def lambda_handler(event, context):
    """Punto de entrada. SNS puede mandar uno o mas registros."""
    enviados = 0
    for registro in event.get("Records", []):
        mensaje = registro.get("Sns", {}).get("Message", "")
        try:
            alarma = json.loads(mensaje)
        except json.JSONDecodeError:
            alarma = None

        # Solo es una alarma si el JSON es un objeto con AlarmName; cualquier
        # otra cosa (texto, un numero, una lista) se manda como texto.
        if isinstance(alarma, dict) and "AlarmName" in alarma:
            payload = armar_mensaje(alarma)
            nombre = alarma["AlarmName"]
        else:
            payload = armar_mensaje_texto(mensaje)
            nombre = "-"

        try:
            status = enviar_a_discord(payload)
        except urllib.error.HTTPError as e:
            if es_reintentable(e.code):
                # Se relanza para que Lambda reintente (SNS invoca en forma asincrona)
                log("ERROR", "Discord no esta disponible, se reintenta", alarm=nombre, status=e.code)
                raise
            log("ERROR", "Discord rechazo el mensaje, no se reintenta", alarm=nombre, status=e.code)
            continue
        except urllib.error.URLError as e:
            log("ERROR", "No se pudo conectar con Discord", alarm=nombre, error=str(e.reason))
            raise

        log("INFO", "Notificacion enviada", alarm=nombre, status=status)
        enviados += 1

    return {"enviados": enviados}
