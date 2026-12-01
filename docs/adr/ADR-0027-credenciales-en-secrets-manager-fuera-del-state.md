# ADR-0027: Credenciales en Secrets Manager, sin valores en el state de Terraform

- **Estado:** Aceptada, con un punto pendiente
- **Fecha:** 2026-11-30
- **Decisores:** @Mariocgf
- **Tarea / PRs:** S3-03 (#37, la parte de crear los secretos), PR por abrir. La inyección en las task definitions va en S3-04

> **Pendiente de decisión:** RDS activa la rotación automática del secreto que maneja, y una task en ejecución conserva el valor con el que arrancó. Hay que verificar el período de rotación (`aws secretsmanager describe-secret --query RotationRules`) y decidir en S3-04 si se alarga o si se reinician los servicios después de cada rotación. Lo decide @Mariocgf antes de desplegar catalog.

## Contexto

- S3-03 pide los secretos en Secrets Manager, inyectados con el bloque `secrets` de la task definition, **sin texto plano en el estado**.
- El state guarda todos los atributos de cada recurso. Cifrarlo en S3 ([ADR-0005](ADR-0005-estado-remoto-s3.md)) protege el disco, pero no a quien tiene permiso de lectura. El usuario `tero-ci` es administrador ([ADR-0015](ADR-0015-credenciales-aws-ci.md)), y `terraform state pull` o `terraform show` muestran todos los valores.
- Hay dos tipos de credenciales:
  - la de Postgres (`retail_user`), que usan catalog, cart, orders y admin;
  - la de admin: `ADMIN_USERNAME`, `ADMIN_PASSWORD` y `ADMIN_JWT_SECRET`. Desde el PR #107 admin no arranca sin estos valores.
- Ya se usaba Secrets Manager como supuesto en varios ADRs de Infra, por ejemplo en el execution role de [ADR-0024](ADR-0024-logs-en-cloudwatch.md).

## Decisión

1. **Contraseña de Postgres: la maneja RDS** (`manage_master_user_password = true`, sin `password`):
   - RDS la genera y la guarda en Secrets Manager como JSON `{"username", "password"}`;
   - Terraform solo conoce el ARN, que sale por el output `rds_master_user_secret_arn`.
2. **Credenciales de admin: un solo secreto `tero-<env>/admin`** con un JSON `{"username", "password", "jwt_secret"}`:
   - Terraform crea solo el `aws_secretsmanager_secret`, **sin `aws_secretsmanager_secret_version`**;
   - el valor se carga por CLI con `put-secret-value`, con la contraseña leída con `read -s` y el JWT generado con `openssl rand`;
   - así el valor no queda ni en el state ni en el historial de la terminal.
3. **Las task definitions toman la clave del JSON** con el formato `"<arn>:password::"` o `"<arn>:jwt_secret::"`. El execution role suma `secretsmanager:GetSecretValue` solo sobre esos ARN.
4. **`recovery_window_in_days` por ambiente**:
   - `0` en dev y test, para poder destruir y recrear sin el error de nombre "programado para borrarse";
   - `7` en prod, para poder recuperar un secreto borrado por error.
5. **El secreto de admin no tiene toggle**: cuesta USD 0,40 por mes y así su ARN se mantiene estable.

## Alternativas consideradas

| Opción | A favor | En contra |
| --- | --- | --- |
| **Contraseña manejada por RDS + secreto vacío con valor por CLI (elegida)** | Ningún valor pasa por el state | El valor de admin se carga a mano en cada ambiente; la rotación de RDS hay que manejarla |
| `random_password` + `secret_version` en Terraform | Todo automatizado | La contraseña queda en texto plano en el state; no cumple S3-03 |
| SSM Parameter Store (SecureString) | Gratis en el nivel estándar; ECS también lo soporta | RDS solo integra la contraseña manejada con Secrets Manager; con Terraform el valor también terminaría en el state |
| Tres secretos separados para admin | Un valor por secreto | Triplica el costo (USD 0,40 por secreto por mes) sin beneficio; ECS ya lee claves de un JSON |
| Variables de entorno en texto plano | Simple | Los valores quedan en la task definition y en el state; no cumple S3-03 |

## Consecuencias

- **Lo bueno:** el state se puede leer sin exponer credenciales. Rotar una credencial es cargar el valor nuevo y reiniciar el servicio (`update-service --force-new-deployment`), sin tocar Terraform. Esto lo usa S4-17.
- **Lo que aceptamos:**
  - el valor de admin vive solo en AWS: si se destruye el secreto en dev o test, se pierde y hay que volver a cargarlo;
  - un servicio no se entera de una rotación hasta que se reinicia.
- **Excepción de Semgrep:** la regla `aws-secretsmanager-secret-unencrypted` pide una clave KMS propia (`kms_key_id`). Se suprime con `nosemgrep` en `infra/modules/secrets/main.tf`, con referencia a este ADR. El motivo: Secrets Manager **siempre** cifra con la clave administrada por AWS (`aws/secretsmanager`), así que el secreto no está sin cifrar. Una clave propia cuesta USD 1 por mes por ambiente, obliga a sumar permisos de `kms:Decrypt` al execution role, y la letra no la pide. El secreto que maneja RDS usa la misma clave administrada. Es un insumo para el registro de hallazgos de S4-16.
- **Qué haría cambiar esta decisión:** si hay que automatizar la carga de valores desde el pipeline. En ese caso, se cargarían desde GitHub Secrets con un paso de CLI, nunca desde Terraform.
- **Pendientes:**
  - la rotación (recuadro de arriba);
  - cargar el valor de `tero-test/admin` y `tero-prod/admin` cuando se levanten esos ambientes (S4-01).

## Uso de IA

Redactado con apoyo de Claude (Anthropic) a partir de la implementación del PR. Las decisiones las tomó y revisó @Mariocgf.
