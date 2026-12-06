# ADR-0031: Lambda de alertas que notifica en Discord

- **Estado:** Aceptada
- **Fecha:** 2026-12-01
- **Decisores:** @Mariocgf, @nicokuro, @RominaRamon10
- **Tarea / PRs:** S4-08 (#60), PR #136. La creación con Terraform se hizo en S4-09 ([ADR-0040](ADR-0040-lambda-de-alertas-con-terraform.md)).

## Contexto

- La letra (sección 7.2) pide **al menos un servicio serverless** integrado con el resto de la arquitectura y con un propósito claro, y valora que esté relacionado con **seguridad u observabilidad**.
- La sección 8 pide al menos 2 alertas con condición de disparo y procedimiento de respuesta (S4-07 y S4-13), y en S5-02 hay que mostrar evidencia de que la notificación llegó.
- En la defensa, la parte "Resolver" puede empezar con una alerta disparada: conviene un canal que se pueda mostrar en vivo.
- El NAT está apagado por defecto ([ADR-0010](ADR-0010-salida-internet-subredes-privadas.md)): algo que corra dentro de la VPC no sale a internet.
- Los secretos en AWS van en Secrets Manager, sin valores en el state ([ADR-0027](ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md)).

## Decisión

**Una Lambda en Python que recibe las alarmas de CloudWatch por SNS y manda un mensaje formateado a un canal de Discord por webhook.**

```
CloudWatch Alarm → SNS → Lambda (lambda/alertas/) → webhook de Discord
```

- **Código:** `lambda/alertas/handler.py`, Python 3.12 (igual que cart), solo librería estándar + `boto3` del runtime. Sin dependencias que empaquetar ni que Trivy tenga que revisar.
- **Mensaje:** estado con color (rojo ALARM, verde OK, amarillo INSUFFICIENT_DATA), nombre y descripción de la alarma, ambiente, servicio, cambio de estado, motivo, link a la alarma en la consola y link al procedimiento de respuesta (S4-13).
- **Secreto:** la URL del webhook permite escribir en el canal, así que es un secreto. Va en `tero-<env>/discord-webhook`: Terraform crea el secreto vacío y el valor se carga por CLI, igual que el de admin. Confirmado por @Mariocgf (Infra) en la revisión del PR #136.
- **Red:** la Lambda corre **fuera de la VPC**. No habla con la base ni con los servicios, y así sale a internet sin depender del NAT.
- **Un solo canal** para los tres ambientes; cada mensaje dice el ambiente (variable `AMBIENTE`).
- **Errores:** si Discord está caído (5xx) o pide esperar (429), la Lambda termina con error y Lambda reintenta 2 veces, que es el valor por defecto cuando SNS la invoca en forma asíncrona. Ante otros rechazos de Discord (4xx, por ejemplo 404 si se borró el webhook) no se reintenta, porque no se arreglaría solo: queda una línea `ERROR` con el código en los logs, pero la invocación no cuenta en la métrica `Errors` de la Lambda. Un mensaje de SNS que no es una alarma (texto, un número, una lista) se manda como texto. Los logs van en JSON con el esquema de [ADR-0023](ADR-0023-formato-comun-de-logs.md) (`"service":"alertas"`), sin la URL del webhook.
- **Excepción de Semgrep:** la regla `dynamic-urllib-use-detected` avisa que `urllib` con una URL variable podría abrir `file://`. Se mitiga validando que la URL sea `https` y de `discord.com` o `discordapp.com` antes de usarla (`validar_url`, con pruebas), y se suprime con `nosemgrep` en esa línea, con referencia a este ADR. Es un insumo para S4-16.

## Alternativas consideradas

| Opción | A favor | En contra |
| --- | --- | --- |
| **Lambda → webhook de Discord (elegida)** | Gratis, el webhook se crea en un minuto sin aprobar ninguna app; mensajes con color; se ve en vivo en la defensa | Depende de un servicio externo; la URL es un secreto más |
| Mail directo de SNS, sin Lambda | Lo más simple | No cumple el requisito de serverless; llega el JSON crudo |
| Lambda → mail (SNS o SES) | Todo dentro de AWS, sin secreto externo | Poco visible en una demo; solo texto plano; la suscripción por mail se confirma a mano |
| Lambda → webhook de Slack | Lo más común en empresas | Hay que crear un workspace y una app; el código sería casi igual (cambia el formato del JSON) |
| WhatsApp (Business API o Twilio) | El equipo ya lo usa | Cuenta de empresa, número verificado y en general pago |
| Lambda dentro de la VPC | Más aislada | Sin NAT no llega a Discord; con NAT, cuesta por hora |

## Consecuencias

- **Lo bueno:** las alarmas llegan legibles y en segundos a un canal que ve todo el equipo, con el link a qué hacer. El secreto nunca toca el repo ni el state. El código se prueba en local sin AWS (pruebas con `unittest` y la imagen oficial de Lambda).
- **Lo que aceptamos:** si Discord está caído o se borra el webhook, la notificación se pierde después de los reintentos. Lambda y SNS entran en la capa gratuita; el secreto cuesta USD 0,40 por mes por ambiente.
- **Qué haría cambiar esta decisión:** si el equipo pasara a usar Slack (cambian `armar_mensaje`, por el formato del JSON, y `HOSTS_PERMITIDOS`, para aceptar `hooks.slack.com`), o si se pidiera no depender de servicios fuera de AWS (pasar a mail por SES).
- **Pendientes:**
  - ~~S4-09: crear la Lambda, el tema SNS, el secreto y los permisos con Terraform~~ Hecho en S4-09 ([ADR-0040](ADR-0040-lambda-de-alertas-con-terraform.md)); el tema lo creó S4-07.
  - ~~Opcional: suscribir también un mail directo al tema SNS como respaldo si falla Discord~~ Decidido en S4-09: sin mail ([ADR-0040](ADR-0040-lambda-de-alertas-con-terraform.md)).
  - ~~S4-13: reemplazar `RUNBOOK_URL` por el link al procedimiento de respuesta~~ Hecho: apunta a `docs/procedimientos-alarmas.md`.
  - ~~S5-02: captura del mensaje en Discord como evidencia~~ Hecho: los avisos rojos y verdes de una caída real de catalog en dev están en [`docs/observabilidad/alarma-disparada.md`](../observabilidad/alarma-disparada.md).

## Uso de IA

La comparación de destinos, el código, las pruebas y la redacción de este ADR se hicieron con apoyo de Claude (Anthropic). El destino (Discord) lo eligió el equipo. Cont./Obs. creó el servidor y el webhook y probó todo en local: las 9 pruebas con `python:3.12-slim`; la invocación de punta a punta con la imagen oficial de Lambda y el webhook real (mensaje rojo y verde en `#alertas`, `"status": 204` en los logs, sin la URL); y Semgrep con `p/default`, con 0 hallazgos. El hallazgo `dynamic-urllib-use-detected` se reprodujo con `--disable-nosem`, se mitigó con `validar_url` y se registró como excepción justificada en este ADR.
