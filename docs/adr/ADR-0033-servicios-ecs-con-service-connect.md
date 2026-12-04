# ADR-0033: Servicios de ECS con un módulo reutilizable, Service Connect y un execution role aparte para admin

- **Estado:** Aceptada, con un punto pendiente
- **Fecha:** 2026-12-03
- **Decisores:** @Mariocgf
- **Tarea / PRs:** S3-04 (#38) y la parte de S3-03 (#37) que inyecta los secretos, PR #141. Lo usan S3-11 (#45, los otros 5 servicios) y S3-09 (#43, deploy)

> **Pendiente de decisión:** quién define qué imagen corre en cada service. Hoy la define Terraform con la variable `image_tag`, y el deploy de S3-09 va a actualizar el service desde el pipeline. Si las dos cosas conviven sin acuerdo, un `apply` posterior vuelve a la imagen vieja, o **borra** el service si se corre sin `image_tag`. Lo decide quien implemente S3-09 o S3-19 (#95), antes de que el pipeline despliegue a dev. Las opciones están en "Pendientes".

## Contexto

- Es el primer servicio que corre en ECS. Ya existían el cluster con Fargate y Fargate Spot ([ADR-0016](ADR-0016-computo-fargate.md), [ADR-0017](ADR-0017-capacity-providers.md)), los log groups ([ADR-0024](ADR-0024-logs-en-cloudwatch.md)), Postgres en RDS ([ADR-0026](ADR-0026-postgres-en-rds.md)) y los secretos ([ADR-0027](ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md)). En `main` no había ningún rol de IAM ni descubrimiento de servicios. El índice de ADRs tenía "Service Connect o Cloud Map" como decisión pendiente que bloqueaba el hito S3-10.
- Los 6 servicios se parecen mucho: una imagen de ECR, el 8080, variables de entorno, algunos secretos y un log group. Solo ui y admin van detrás del ALB ([ADR-0032](ADR-0032-alb-con-ruteo-por-path.md)).
- ui llama a los demás por `http://catalog:8080`, `http://carts:8080`, `http://checkout:8080` y `http://orders:8080` (`docker-compose.yml`). En AWS esos nombres tienen que resolver sin cambiar código. El nombre de cart en la red es `carts` ([ADR-0012](ADR-0012-repositorios-ecr-compartidos.md)).
- [ADR-0014](ADR-0014-cuenta-aws-propia.md): la cuenta es propia y se pueden crear roles de IAM, pero los módulos de ECS reciben el rol como variable, para poder volver a `LabRole` sin reescribir código.
- **SSL con RDS.** catalog armaba la conexión con `sslmode=disable` fijo. El módulo `rds` no define un parameter group, así que la instancia usa el de Postgres 16 por defecto, que trae `rds.force_ssl = 1`: RDS rechaza las conexiones sin cifrar.
- **Imágenes.** El CI publica en ECR solo con push a `main`, con el SHA del commit como tag (`.github/workflows/ci.yml:5-7` y `:120`, [ADR-0019](ADR-0019-imagenes-etiquetadas-con-sha.md)). Una imagen con un cambio de código existe recién después del merge.
- La imagen de catalog es `distroless/static:nonroot` (`src/catalog/Dockerfile:23`): no tiene shell ni `curl`, así que no admite un `healthCheck` de contenedor.
- `init-db.sql` (raíz del repo) crea `catalogdb` y `cartdb` y usa `\c`, que es sintaxis de `psql`. [ADR-0026](ADR-0026-postgres-en-rds.md) define que corre una vez por ambiente, con una task de ECS que termina.
- Checklist de @RominaRamon10 en el hito S3-10 (#44): `logConfiguration` del ADR-0024 con `mode = non-blocking`, y `GIN_MODE=release` en catalog.
- Material del curso: el laboratorio *T06 › 01-ECS* (`02-Crear-Cluster-ECS` y `04-LoadBalancing-AutoScaling`) arma task definitions y services desde la consola: Fargate con `awsvpc`, 0,25 vCPU y 0,5 GB, `LabRole` como task role y execution role, y un *health check grace period* con ALB. No tiene Terraform de ECS ni trata secretos, Service Connect o tareas puntuales. El teórico *T06.1* indica desactivar los logs porque `LabRole` no tiene permisos; en esta cuenta eso no aplica.

## Decisión

1. **Módulo `infra/modules/ecs-service`**, uno por servicio, con una task definition y un service. Recibe la imagen, el puerto, la CPU y la memoria, las variables de entorno, los secretos, el execution role (y un task role opcional), el log group y un target group opcional:
   - **Fargate con `awsvpc`** en las subredes privadas, con el SG `ecs` y `assign_public_ip = false` ([ADR-0010](ADR-0010-salida-internet-subredes-privadas.md), [ADR-0011](ADR-0011-security-groups.md)). El laboratorio usa subredes públicas con IP pública; acá no;
   - **familia `tero-<env>-<servicio>`**: las task definitions son de toda la cuenta, así que sin el prefijo dev y prod escribirían revisiones en la misma familia;
   - **`environment` y `secrets` ordenados por nombre** antes del `jsonencode`, para que el JSON sea estable y un `plan` no cree revisiones nuevas sin cambios;
   - **`logConfiguration`** con `awslogs`, el log group del módulo `logs`, `awslogs-stream-prefix` = nombre del servicio, `mode = non-blocking` y `max-buffer-size = 25m`, como define el [ADR-0024](ADR-0024-logs-en-cloudwatch.md);
   - **circuit breaker con rollback**: si las tasks nuevas no arrancan, ECS corta el deploy y vuelve a la última revisión que funcionaba;
   - ~~**sin `capacity_provider_strategy`**: el service hereda la estrategia del cluster~~: cambiado en el [ADR-0036](ADR-0036-otros-cinco-servicios-en-ecs.md). El service declara la misma estrategia que el cluster, porque si no el `plan` falla después del primer `apply`;
   - **`load_balancer` y `health_check_grace_period_seconds`** (60 s) solo si llega un target group, para ui y admin;
   - **`readonlyRootFilesystem`** como variable, `false` por defecto. catalog lo pone en `true`, porque es un binario Go estático que no escribe en disco. Los demás lo activan cuando se pruebe que no escriben.
2. **Service Connect** para el descubrimiento entre servicios:
   - un **namespace HTTP de Cloud Map** por ambiente (`tero-<env>`) en el módulo `ecs-cluster`, puesto como `service_connect_defaults` del cluster;
   - cada service publica el puerto `http` con un `client_alias` igual a su nombre en la red (`discovery_name`, que por defecto es el nombre del servicio; para cart, `carts`). Así ui sigue usando `http://catalog:8080`.
3. **Dos execution roles**, con el módulo nuevo `infra/modules/ecs-iam` llamado dos veces:
   - **`tero-<env>-ecs-execution`** (`module.ecs_iam`): solo el secreto de RDS. Lo usan catalog, cart, orders, checkout, ui y la task de `init-db`;
   - **`tero-<env>-admin-ecs-execution`** (`module.ecs_iam_admin`): el secreto de RDS y `tero-<env>/admin`. Lo usa solo admin, que es el único que necesita `ADMIN_USERNAME`, `ADMIN_PASSWORD` y `ADMIN_JWT_SECRET`;
   - los dos confían solo en `ecs-tasks.amazonaws.com`, con la condición `aws:SourceAccount` de esta cuenta, contra el *confused deputy*;
   - los dos tienen la policy administrada `AmazonECSTaskExecutionRolePolicy` (ECR y CloudWatch Logs, sin `logs:CreateLogGroup`, como dice el ADR-0024);
   - una policy inline con `secretsmanager:GetSecretValue` **solo** sobre los ARN que recibe cada uno ([ADR-0027](ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md)). Si la lista queda vacía (un ambiente con `enable_rds = false`), la policy no se crea, porque una policy sin recursos es inválida. No hace falta `kms:Decrypt`: los secretos usan la clave administrada `aws/secretsmanager`;
   - el ARN llega a cada service como variable, como pide el [ADR-0014](ADR-0014-cuenta-aws-propia.md). **No hay task role**: catalog no llama a ninguna API de AWS. Los secretos los lee ECS al arrancar la task, no la aplicación.
4. **catalog** (`module "catalog"` en `infra/main.tf`):
   - `GIN_MODE=release`, `RETAIL_CATALOG_PERSISTENCE_PROVIDER=postgres`, `ENDPOINT=<host de RDS>:<puerto>` y `DB_NAME=catalogdb`;
   - `RETAIL_CATALOG_PERSISTENCE_USER` y `PASSWORD` por el bloque `secrets`, con las claves `username` y `password` del secreto que administra RDS. El usuario no se repite en texto plano;
   - se crea solo si `enable_rds = true` **y** hay `image_tag`.
5. **`sslmode` configurable en catalog**: la variable nueva `RETAIL_CATALOG_PERSISTENCE_SSLMODE` (`src/catalog/config/config.go:17`, usada en `src/catalog/repository/repository.go:36-37`). Por defecto es `disable`, así el compose local sigue igual. En ECS se pone en `require`. RDS mantiene `force_ssl`.
6. **Imagen por variable `image_tag`** (el SHA de un commit en `main`). Por defecto es `null`, y sin tag no se crea ningún service. Así el `terraform plan` del CI, que solo usa los `.tfvars`, sigue funcionando. La URL del repositorio sale de un `data "aws_ecr_repository"` sobre los 6 repos de `infra/global`.
7. **`init-db` como task definition en Terraform** (`aws_ecs_task_definition.init_db`, con `count` según `enable_rds`):
   - imagen `public.ecr.aws/docker/library/postgres:16-alpine`: la oficial, desde el mirror de AWS, porque Docker Hub limita las descargas anónimas por IP y todas las tasks salen por la IP del NAT;
   - el SQL es el mismo `init-db.sql` del compose, leído con `file()` y pasado a `psql -v ON_ERROR_STOP=1` por la entrada estándar. Si una sentencia falla, la task termina con un código distinto de 0;
   - `PGSSLMODE=require`, y usuario y contraseña desde el secreto de RDS;
   - log group propio `/ecs/tero-<env>/init-db`: se suma `init-db` a la lista del módulo `logs`, pero no a `local.services`, que tiene que coincidir con los repos de ECR;
   - el output `init_db_run_command` devuelve el `aws ecs run-task` completo, con las subredes privadas y el SG `ecs`.
8. **`enable_rds = true` en `dev.tfvars`**, como anticipaba el plan del [ADR-0026](ADR-0026-postgres-en-rds.md). Si quedara como `-var`, un `apply` sin el flag borraría la base de dev, que no tiene snapshot final. El NAT sigue apagado en `dev.tfvars` y se prende con `-var` para probar ([ADR-0010](ADR-0010-salida-internet-subredes-privadas.md)).

## Alternativas consideradas

**Descubrimiento de servicios**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Service Connect con namespace HTTP (elegida)** | Los nombres cortos del compose (`catalog`, `carts`) funcionan sin cambiar código; reintentos y métricas del proxy; sin zona de Route53 | Un contenedor proxy más en cada task, que consume parte de la CPU y la memoria |
| Cloud Map con DNS privado | Sin proxy; DNS común | Crea una zona privada de Route53 (costo mensual); los nombres serían `catalog.<namespace>`, así que habría que cambiar las URLs en ui |
| Un ALB interno | Un patrón conocido | Costo fijo por hora y reglas por servicio para algo que resuelve Service Connect |

**SSL entre catalog y RDS**

| Opción | A favor | En contra |
| --- | --- | --- |
| **`sslmode` configurable, `require` en ECS (elegida)** | El tráfico a la base va cifrado; RDS queda con su configuración segura; son 3 líneas de Go | Toca código de la aplicación; `require` cifra pero no valida el certificado |
| Parameter group con `rds.force_ssl = 0` | No toca la aplicación | Debilita la base para acomodar a la app: acepta conexiones sin cifrar de cualquier cliente dentro de la VPC |
| `verify-full` con el bundle de CA de AWS en la imagen | Además valida que el servidor es RDS | Hay que meter el certificado en la imagen y mantenerlo; no entra en el plazo |

**Execution role**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Dos: uno general y uno para admin (elegida)** | El secreto de admin (contraseña del panel y JWT secret) solo lo puede leer admin; es el mismo módulo llamado dos veces | Los servicios que no usan Postgres (checkout, ui) igual pueden leer el secreto de RDS |
| Uno compartido por ambiente | Un solo lugar | Cualquier task, por ejemplo catalog, puede leer el secreto de admin aunque no lo use |
| Uno por servicio | Mínimo privilegio estricto | 6 roles y 6 policies por ambiente; más código en la semana de la entrega |
| `LabRole` | Es lo que usa el laboratorio | No existe en esta cuenta ([ADR-0014](ADR-0014-cuenta-aws-propia.md)) y no cumple mínimo privilegio |

**Cómo correr `init-db.sql`**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Task definition en Terraform y `run-task` (elegida)** | Se puede repetir con un comando cuando se recrea el ambiente; usa el mismo archivo que el compose | Una task definition más en el código |
| Task definition armada a mano por CLI | Nada en el código | Hay que rearmarla cada vez que se recrea el ambiente |
| Conectarse desde afuera | Lo más directo | RDS no es pública y no hay bastión |

## Consecuencias

- **Lo bueno:**
  - los otros 5 servicios (S3-11) son una llamada al módulo cada uno;
  - ui puede llamar a los servicios con las mismas URLs que en local;
  - ningún secreto queda en texto plano en la task definition ni en el state;
  - `init-db` corrió en dev el 2026-12-03 (exit 0; en `/ecs/tero-dev/init-db` se ven los `CREATE DATABASE`, los `GRANT` y el `CREATE TABLE`). Eso prueba de punta a punta el execution role, la lectura del secreto, los logs en CloudWatch, el NAT y la conexión con SSL a RDS. El mismo día se confirmó que el export de logs de RDS (#126) crea el stream `tero-dev-postgres`.
- **Lo que aceptamos:**
  - **catalog no se probó en AWS antes del merge.** La imagen con el cambio de `sslmode` recién existe cuando el CI la publica desde `main`. El `apply` de catalog se hace después del merge, con `-var image_tag=<SHA>`. Si falla, va un PR de arreglo;
  - **`require` no valida el certificado de RDS.** Dentro de la VPC, con el SG de RDS abierto solo para el SG `ecs`, el riesgo de un intermediario es bajo;
  - **sin `healthCheck` de contenedor en catalog**: la imagen distroless no tiene con qué hacerlo. ECS solo sabe si el proceso sigue vivo. Si catalog no conecta a la base, termina con `fatal` (`src/catalog/main.go:67`) después de 6 intentos y ECS lo reemplaza;
  - **en el primer deploy de un service el circuit breaker no tiene a qué volver**: solo marca el deploy como fallido;
  - **`init-db.sql` no es idempotente**: una segunda corrida sobre la misma base termina con `ERROR: database "catalogdb" already exists` y exit 3. No borra nada, porque el script no tiene `DROP`. Corre una vez por base nueva;
  - **el secreto se lee al arrancar la task**: después de cada rotación de la contraseña de RDS hace falta `force-new-deployment` ([ADR-0027](ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md));
  - **el execution role general puede leer el secreto de RDS** también desde checkout y ui, que no usan Postgres;
  - **el proxy de Service Connect corre dentro de cada task** y comparte su CPU y su memoria. catalog tiene 256 CPU y 512 MB, que alcanza para el tráfico de una demo. Si responde lento, el primer ajuste es subir `cpu` a 512.
- **Qué haría cambiar esta decisión:**
  - que el equipo tenga tiempo de separar más: un execution role por servicio, con solo sus secretos;
  - que se exija validar el certificado: `verify-full` con el bundle de CA de AWS en la imagen;
  - pasar a `LabRole`: se reemplazan `module.ecs_iam.execution_role_arn` y `module.ecs_iam_admin.execution_role_arn` por el ARN de `LabRole`, sin tocar el módulo `ecs-service`.
- **Pendientes:**
  - **quién define la imagen** (el recuadro de arriba). Opciones: que el pipeline le pase `image_tag` al `terraform apply` (S3-19), o que el service ignore los cambios de `task_definition` (`lifecycle { ignore_changes }`) y el deploy de S3-09 cree las revisiones;
  - después del merge: `apply` de catalog en dev con el SHA del merge, y la verificación de logs del hito S3-10 (#44): Logs Insights, requests y captura;
  - verificar en ese `apply` que un segundo `plan` no proponga reemplazar el service por la estrategia de capacity providers heredada;
  - en S3-11: admin (Node) probablemente necesite el mismo ajuste de SSL que catalog; admin usa `module.ecs_iam_admin.execution_role_arn` y el resto `module.ecs_iam`; cart usa `discovery_name = "carts"`; ui y admin se enganchan a los target groups; `readonly_root_filesystem` se prueba en cada uno;
  - cuando haya servicios corriendo en dev, decidir si el NAT pasa a `true` en `dev.tfvars` (ver [ADR-0032](ADR-0032-alb-con-ruteo-por-path.md)).

## Uso de IA

Redactado con apoyo de Claude (Anthropic) a partir de la implementación del PR, de las pruebas en dev y de los laboratorios del curso. Las decisiones las tomó y revisó @Mariocgf.
