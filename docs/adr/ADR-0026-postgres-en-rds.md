# ADR-0026: Postgres en RDS, una sola instancia para las tres bases, apagada por defecto

- **Estado:** Aceptada
- **Fecha:** 2026-11-30
- **Decisores:** @Mariocgf
- **Tarea / PRs:** S3-01 (#35), PR #126. Lo usan S3-04 (catalog) y S3-11 (cart, orders, admin)

## Contexto

- catalog, cart, orders y admin usan Postgres. En local hay **un solo** contenedor `postgres:16` con tres bases: `orders`, que la crea `POSTGRES_DB`, y `catalogdb` y `cartdb`, que las crea `init-db.sql`. Las cuatro aplicaciones usan el usuario `retail_user`.
- La letra pide que los datos no tengan acceso público. Los security groups ([ADR-0011](ADR-0011-security-groups.md)) ya asumen RDS: el puerto 5432 solo se abre desde el SG de ECS.
- La cuenta es propia y tiene créditos limitados ([ADR-0014](ADR-0014-cuenta-aws-propia.md)). RDS cobra por hora mientras está prendida, se use o no.
- El laboratorio del curso (T04, 04-RDS) crea la instancia por consola con el template Free Tier, sin Multi-AZ y sin acceso público. Se toma ese mismo criterio y se pasa a Terraform.

## Decisión

1. **RDS para PostgreSQL 16**, en el módulo `infra/modules/rds`:
   - una sola instancia `db.t4g.micro` (Graviton, la clase más chica);
   - disco `gp3` de 20 GB (el mínimo), cifrado;
   - sin Multi-AZ;
   - `publicly_accessible = false`, en un *DB subnet group* con las 2 subredes privadas y el SG `rds`.
2. **Una instancia con las tres bases**, igual que en local:
   - `db_name = "orders"` y `username = "retail_user"`;
   - `catalogdb` y `cartdb` se crean una sola vez con `init-db.sql`, desde una task de ECS que corre y termina (se hace en S3-04, cuando ya hay NAT y task definition).
3. **Toggle `enable_rds`**, con `count` en el módulo y por defecto `false`, igual que el NAT ([ADR-0010](ADR-0010-salida-internet-subredes-privadas.md)):
   - `prod.tfvars` lo pone en `true`;
   - en dev se prende cuando los servicios lo necesitan;
   - los outputs usan `one(module.rds[*]...)` y quedan en `null` cuando está apagado.
4. **Protección por ambiente**, con variables del root:
   - dev y test: `skip_final_snapshot = true`, `deletion_protection = false` y `backup_retention_period = 1`;
   - prod: `deletion_protection = true`, snapshot final (`tero-prod-postgres-final`) y `backup_retention_period = 7`, para poder volver a cualquier punto de la última semana. Los backups no se cobran mientras no superen el tamaño del disco (20 GB).
5. **Logs de Postgres en CloudWatch Logs** (`enabled_cloudwatch_logs_exports = ["postgresql"]`):
   - el log group `/aws/rds/instance/tero-<env>-postgres/postgresql` lo crea Terraform dentro del módulo `rds`, con la misma retención que los servicios (`log_retention_days`, [ADR-0024](ADR-0024-logs-en-cloudwatch.md));
   - si lo creara RDS, quedaría sin retención y los logs se guardarían para siempre. Por eso la instancia lleva `depends_on` al log group;
   - va en el módulo `rds` y no en `modules/logs` porque vive y muere con la instancia: con `enable_rds = false` se borra también;
   - surgió del hallazgo de Semgrep `aws-db-instance-no-logging`. Se corrigió en lugar de suprimirlo: los errores de la base quedan en la misma plataforma que los de los servicios y el volumen es bajo;
   - el log group usa la clave administrada por AWS, con la misma excepción `nosemgrep` que el ADR-0024.

## Alternativas consideradas

| Opción | A favor | En contra |
| --- | --- | --- |
| **RDS, 1 instancia micro (elegida)** | Servicio gestionado (backups, parches, cifrado); refleja el compose; es lo que asumen los SGs | Cobra por hora (aprox. USD 0,016/h más el disco); tarda unos 10 minutos en crearse |
| Postgres como task de ECS | Sin servicio extra; arranca rápido | En Fargate el disco es efímero: hay que montar EFS para no perder datos; sin backups gestionados |
| Una instancia RDS por servicio | Aislamiento total entre servicios | Triplica el costo sin beneficio para el obligatorio |
| Aurora Serverless v2 | Escala solo | Más cara en el mínimo y más compleja para este tamaño |
| Destruir con `terraform destroy -target` en lugar de un toggle | No suma variables | Es imperativo y no queda en el código; un `destroy` sin `-target` se lleva todo el ambiente |

## Consecuencias

- **Lo bueno:** la base no se puede alcanzar desde internet; los backups y el cifrado vienen gestionados; prender y apagar la base es un booleano versionado en el `.tfvars`.
- **Lo que aceptamos:**
  - un solo punto de falla sin Multi-AZ;
  - las 4 aplicaciones comparten instancia y usuario (sin mínimo privilegio entre bases);
  - con `enable_rds = false` se pierden los datos de dev.
- **Qué haría cambiar esta decisión:** necesidad de alta disponibilidad real (Multi-AZ en prod) o de aislar datos entre servicios (un usuario por base).
- **Pendientes:**
  - **Hecho (S3-04):** `enable_rds = true` en `dev.tfvars`. Un `apply` sin ese valor, o el `apply` desde el pipeline (S3-19), destruye la base.
  - **Hecho:** `init-db.sql` corrido una vez por ambiente: dev el 2026-12-03, test y prod el 2026-12-04 (S4-01, [ADR-0037](ADR-0037-ambientes-test-y-prod.md)).
  - **Hecho (S4-01):** `enable_rds = true` en `test.tfvars`.
  - **Confirmado en el primer `apply` de prod (S4-01, 2026-12-04): el plan gratuito no aceptaba 7 días.** RDS respondió `FreeTierRestrictionError` con 7, 4 y 2 días, y solo aceptaba 1. Además, el plan gratuito admite como máximo 2 instancias de RDS, y dev y test ya las ocupaban. En lugar de bajar el valor, la cuenta pasó al plan pago ([ADR-0037](ADR-0037-ambientes-test-y-prod.md)), y prod quedó con los 7 días de esta decisión.
  - El snapshot final de prod tiene nombre fijo (`tero-prod-postgres-final`). Si prod se destruye, se recrea y se vuelve a destruir, el segundo `destroy` falla porque ese snapshot ya existe. Antes de ese segundo `destroy`, borrar el snapshot viejo (o copiarlo con otro nombre si hay que conservarlo).

## Uso de IA

Redactado con apoyo de Claude (Anthropic) a partir de la implementación del PR. Las decisiones las tomó y revisó @Mariocgf.
