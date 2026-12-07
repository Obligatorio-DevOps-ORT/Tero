# Registro de decisiones de arquitectura (ADRs)

Un ADR (*Architecture Decision Record*) documenta **una** decisión importante: qué problema había, qué se decidió, qué otras opciones había y qué consecuencias aceptamos. La letra del obligatorio (sección 9) pide documentar las decisiones de diseño más relevantes, y en la defensa el auditor pregunta "¿por qué lo resolvieron así y qué pasaría si cambiaran las condiciones?". Cada ADR intenta responder exactamente esa pregunta.

Todos los archivos siguen el mismo patrón: `ADR-` + número correlativo de 4 cifras + nombre corto (por ejemplo, `ADR-0010-salida-internet-subredes-privadas.md`). Dentro de cada ADR figura la tarea del tablero de la que salió.

Un ADR con estado **"Aceptada, con un punto pendiente"** tiene la decisión principal tomada e implementada, pero una parte sin confirmar. Esa parte está marcada al principio del ADR con un recuadro **"Pendiente de decisión"**, que se borra cuando se confirma.

## Índice

### Gestión y código

| ADR | Decisión | Estado |
| --- | --- | --- |
| [ADR-0001](ADR-0001-registrar-decisiones-con-adrs.md) | Registrar las decisiones con ADRs | Aceptada |
| [ADR-0002](ADR-0002-kanban-en-github-projects.md) | Kanban con límites WIP en GitHub Projects | Aceptada |
| [ADR-0003](ADR-0003-github-flow-y-proteccion-de-main.md) | GitHub Flow, PRs con revisión y protección de `main` | Aceptada |
| [ADR-0004](ADR-0004-repositorio-publico-en-organizacion-propia.md) | Repositorio público en una organización propia | Aceptada |
| [ADR-0042](ADR-0042-herramientas-elegidas.md) | Herramientas elegidas para el repositorio, el pipeline, la seguridad y las pruebas (resumen por categoría del Plan de Trabajo) | Aceptada |

### Infraestructura (Terraform y AWS)

| ADR | Decisión | Estado |
| --- | --- | --- |
| [ADR-0005](ADR-0005-estado-remoto-s3.md) | Estado remoto de Terraform en S3, cifrado y con bloqueo nativo | Aceptada |
| [ADR-0006](ADR-0006-workspaces-por-ambiente.md) | Un estado por ambiente con workspaces y guard de ambiente | Aceptada |
| [ADR-0007](ADR-0007-version-terraform.md) | Versión mínima de Terraform 1.17 | Aceptada |
| [ADR-0008](ADR-0008-modulo-de-red.md) | Módulo de red propio, con subredes públicas y privadas en 2 zonas | Aceptada |
| [ADR-0009](ADR-0009-tfvars-por-ambiente.md) | Valores por ambiente con `.tfvars`, combinados con workspaces | Aceptada |
| [ADR-0010](ADR-0010-salida-internet-subredes-privadas.md) | Un NAT Gateway por ambiente, apagado por defecto | Aceptada |
| [ADR-0011](ADR-0011-security-groups.md) | Cuatro security groups con reglas entre SGs | Aceptada |
| [ADR-0012](ADR-0012-repositorios-ecr-compartidos.md) | Repositorios ECR compartidos en un root separado | Aceptada |
| [ADR-0013](ADR-0013-configuracion-repositorios-ecr.md) | Configuración de ECR: tags inmutables, escaneo y retención | Aceptada |
| [ADR-0014](ADR-0014-cuenta-aws-propia.md) | Cuenta AWS propia en `us-east-2` en lugar del Learner Lab | Aceptada |
| [ADR-0015](ADR-0015-credenciales-aws-ci.md) | Credenciales del CI: un usuario IAM `tero-ci` con claves de acceso y permisos de administrador | Aceptada |
| [ADR-0016](ADR-0016-computo-fargate.md) | Cómputo del cluster ECS con Fargate | Aceptada |
| [ADR-0017](ADR-0017-capacity-providers.md) | Fargate Spot en dev y test; en prod, 1 task on-demand fija | Aceptada |
| [ADR-0018](ADR-0018-container-insights.md) | Container Insights activado solo en prod (excepción en dev hasta la defensa) | Aceptada |
| [ADR-0026](ADR-0026-postgres-en-rds.md) | Postgres en RDS, una instancia para las tres bases, apagada por defecto | Aceptada |
| [ADR-0027](ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md) | Credenciales en Secrets Manager, sin valores en el state | Aceptada |
| [ADR-0030](ADR-0030-redis-en-elasticache.md) | Redis en ElastiCache, un replication group de un nodo, cifrado y apagado por defecto | Aceptada |
| [ADR-0032](ADR-0032-alb-con-ruteo-por-path.md) | Un ALB por ambiente, con admin ruteado por path en el mismo listener | Aceptada |
| [ADR-0033](ADR-0033-servicios-ecs-con-service-connect.md) | Servicios de ECS con un módulo reutilizable, Service Connect y un execution role aparte para admin | Aceptada |
| [ADR-0036](ADR-0036-otros-cinco-servicios-en-ecs.md) | Los otros 5 servicios en ECS: SSL según el driver, estrategia de capacity providers declarada y clientes de Service Connect después de los servidores | Aceptada |
| [ADR-0038](ADR-0038-ambientes-test-y-prod.md) | Test y prod: test liviano, NAT fijo, primer despliegue sin imagen, cuenta en el plan pago y prod hibernado hasta la defensa | Aceptada |
| [ADR-0040](ADR-0040-lambda-de-alertas-con-terraform.md) | La Lambda de alertas en Terraform: módulo propio suscrito al tema de las alarmas, permisos acotados y sin mail de respaldo | Aceptada |

### CI/CD, contenedores y seguridad

| ADR | Decisión | Estado |
| --- | --- | --- |
| [ADR-0019](ADR-0019-imagenes-etiquetadas-con-sha.md) | Imágenes etiquetadas con el SHA del commit, publicadas solo desde `main` | Aceptada |
| [ADR-0020](ADR-0020-imagenes-multi-stage-minimas-no-root.md) | Imágenes multi-stage, base mínima según el lenguaje y usuario no-root | Aceptada |
| [ADR-0021](ADR-0021-secretos-fuera-del-repo-en-local.md) | Secretos fuera del repo, *fail fast* y sin puertos de datos en local | Aceptada |
| [ADR-0022](ADR-0022-seguridad-del-pipeline.md) | Seguridad del pipeline: Gitleaks, Semgrep y actions fijadas a SHA | Aceptada |
| [ADR-0023](ADR-0023-formato-comun-de-logs.md) | Logs en JSON con un esquema común en los 6 servicios | Aceptada |
| [ADR-0024](ADR-0024-logs-en-cloudwatch.md) | Logs en CloudWatch Logs con un log group por servicio y ambiente | Aceptada |
| [ADR-0025](ADR-0025-trivy-dependencias-e-imagenes.md) | Trivy para dependencias e imágenes, con umbral HIGH/CRITICAL con parche | Aceptada |
| [ADR-0028](ADR-0028-calidad-con-sonarqube-cloud.md) | Calidad de código con SonarQube Cloud y el quality gate "Sonar way", sin cobertura | Aceptada |
| [ADR-0029](ADR-0029-secretos-del-historial-de-git.md) | Secretos del historial: excepción documentada del commit inicial y escaneo de todo el historial | Aceptada |
| [ADR-0031](ADR-0031-lambda-de-alertas-a-discord.md) | Lambda de alertas: CloudWatch → SNS → Lambda → Discord, con el webhook en Secrets Manager | Aceptada |
| [ADR-0034](ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md) | Despliegue a dev con `terraform apply` desde el pipeline y la imagen del commit | Aceptada |
| [ADR-0035](ADR-0035-alarmas-de-cloudwatch.md) | Dos alarmas de CloudWatch (servicio sin tareas y 5xx del ALB) que avisan por un tema SNS | Aceptada |
| [ADR-0037](ADR-0037-metricas-y-dashboard-de-cloudwatch.md) | Métricas por servicio con Container Insights y un dashboard de CloudWatch en Terraform | Aceptada |
| [ADR-0039](ADR-0039-promocion-a-test-y-prod.md) | Promoción de la misma imagen de dev a test y a prod, con un workflow reutilizable y aprobación manual en prod | Aceptada |
| [ADR-0041](ADR-0041-rollback-con-un-workflow-manual.md) | Rollback con un workflow manual que redespliega la imagen de un SHA anterior, seguido de un revert con PR | Aceptada |

### Decisiones pendientes (se documentan cuando se tomen)

**Puntos pendientes dentro de ADRs ya aceptados:** ninguno al 06/12 (el acceso del equipo a la consola de AWS, ADR-0014, se resolvió el 04/12).

**Se pueden decidir más adelante:**

- Acceso al admin: restricción por IP o API Gateway (ADR-0011).
- Permisos del admin sobre las tres bases (mínimo privilegio).
- Imágenes base fijadas por digest y cómo se actualizan (ver [ADR-0020](ADR-0020-imagenes-multi-stage-minimas-no-root.md)).
- Métricas de aplicación de `/metrics` (Prometheus) con un sidecar de ADOT (ver [ADR-0037](ADR-0037-metricas-y-dashboard-de-cloudwatch.md)).

No escribimos ADRs para estas cuatro: quedan como decisiones abiertas y figuran como deudas Q (acceso al admin), E (permisos), H (digest) y O (métricas) en [`docs/observaciones-auditor.md`](../observaciones-auditor.md).

## Cómo agregar un ADR

1. Copiá [plantilla.md](plantilla.md) con el número siguiente y un nombre corto: `ADR-0025-base-de-datos-rds-elasticache.md`. Poné la tarea del tablero en el campo **Tarea / PRs**.
2. Completalo y sumalo al índice de arriba.
3. Abrilo por PR como cualquier otro cambio, con los otros dos como reviewers. La discusión del PR es parte de la decisión.

Reglas:

- **Un ADR no se edita para cambiar la decisión.** Si la decisión cambia, se escribe uno nuevo que la reemplaza y en el viejo solo se cambia el estado a "Reemplazada por …". Así queda la historia de por qué cambiamos de idea, que es justo lo que el auditor puede preguntar.
- Se pueden corregir errores de redacción, agregar datos o referencias sin escribir uno nuevo.
- Estados posibles: **Propuesta** (en discusión), **Aceptada**, **Aceptada, con un punto pendiente**, **Rechazada**, **Reemplazada por …**.
- Cuando se confirma un punto pendiente, se completa en el mismo ADR (no es cambiar la decisión, es cerrar lo que el ADR dejaba abierto): se borra el recuadro, se pasa el estado a **Aceptada** y se actualiza el índice.

## Uso de IA

Estos ADRs se redactaron con apoyo de Claude (Anthropic), a partir de la propuesta de plan, los PRs y los documentos del equipo. El contenido fue revisado por el equipo.
