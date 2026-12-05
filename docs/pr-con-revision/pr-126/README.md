# Evidencia: PR con revisión entre integrantes (PR #126)

Evidencia para la sección 6.3 de la letra del obligatorio: colaboración mediante
Pull Requests con revisiones de código entre integrantes. Tarea S3-17 (#51). Es el
segundo PR documentado; el primero es el [#102](../pr-102/README.md).

## Datos del PR

| Campo | Valor |
| --- | --- |
| PR | [#126 – feat(infra): RDS Postgres y credenciales en Secrets Manager sin valores en el state (S3-01, S3-03)](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/126) |
| Tareas | S3-01 (#35) y S3-03 (#37), con `Refs`: se cierran en S3-04 |
| Autor | @Mariocgf (Infra) |
| Revisores | @RominaRamon10 (Cont./Obs.) y @nicokuro (CI/CD) |
| Rama | `feature/s3-01-rds` → `main` (8 commits, 14 archivos) |
| Checks | 14 en verde, después de traer `main` con el arreglo de CVE del #129 |
| Resultado | Cambios pedidos por Romina, corregidos por el autor, aprobado por Romina y mergeado el 01/12/2026 (commit `924cdf2`) |

Los dos revisores son de áreas distintas a la del autor. A diferencia del #102,
acá la revisión **frenó el merge** ("Changes requested") hasta que el autor
corrigió lo bloqueante.

## Qué propuso el autor

Un módulo `infra/modules/rds` con Postgres 16 en RDS (`db.t4g.micro`, 20 GB
cifrados, sin acceso público, en las subredes privadas), apagado por defecto con
un toggle `enable_rds`, como el NAT. La contraseña la genera y la guarda RDS en
Secrets Manager (`manage_master_user_password`): Terraform solo conoce el ARN y
**la contraseña no queda en el state**. El secreto del admin se crea sin valor y
se carga por CLI. También exporta los logs de Postgres a CloudWatch (lo que
resuelve un hallazgo de Semgrep) y agrega los ADR-0026 (RDS) y ADR-0027
(credenciales fuera del state). Lo probó con `apply` en dev, con la evidencia en
la descripción, y lo apagó después.

## Qué se discutió en la revisión

**@RominaRamon10 (Cont./Obs.)** destacó el arreglo de Semgrep (exportar los logs
en vez de suprimir la regla) y pidió cambios (**Changes requested**):

- **Bloqueante, prod sin protección:** `prod.tfvars` no definía
  `db_deletion_protection = true` ni `db_skip_final_snapshot = false`, así que prod
  heredaba los valores por defecto: se podía borrar sin snapshot, al revés de lo
  que decía el ADR-0026. Con snapshot final, el módulo necesitaba además
  `final_snapshot_identifier`, o el `destroy` fallaría.
- La descripción decía `enable_rds = true` en test, pero `test.tfvars` no lo tenía.
- "Cómo probarlo" mostraba capturas anteriores al último commit, y faltaba la de
  `terraform state show ... | grep -iE 'password|secret'`, la prueba central de S3-03.
- Propuso pasar #35 a `Refs` y cerrarlo en S3-04, junto con `init-db.sql`.
- Nit: los ADRs decían "PR por abrir" en lugar de #126.

**@nicokuro (CI/CD)** revisó el código y confirmó lo bloqueante de Romina y lo de
`test.tfvars`. Sumó:

- **Rotación de la contraseña** (para S3-04, no bloqueante): RDS la rota cada 7
  días, pero ECS inyecta los secretos solo al arrancar una task. Después de una
  rotación, las tasks que ya corren fallarían al abrir conexiones nuevas. Pidió
  decidir entre forzar un nuevo despliegue o cambiar el período de rotación, y
  propuso usarla como ensayo real para S4-17.
- Nits: typos en `modules/rds/variables.tf` y líneas en blanco de más en
  `infra/main.tf`.

## Respuestas del autor

Mario contestó punto por punto en el PR y subió un commit de correcciones
(`96af2d0`, 01/12/2026):

- **Prod protegido:** `prod.tfvars` define `db_deletion_protection = true`,
  `db_skip_final_snapshot = false` y `db_backup_retention_period = 7`, y el módulo
  arma `final_snapshot_identifier` solo cuando hace falta. Lo verificó con `plan`
  en el workspace de prod, sin aplicar.
- **Test:** cambió la decisión: test queda sin RDS hasta S4-01, para no pagarla sin
  usarla. Está en los pendientes del ADR-0026.
- **#35** pasó a `Refs`, para cerrarse en S3-04 junto con `init-db.sql`.
- **Capturas** actualizadas en la descripción, incluida la de `state show`.
- **Rotación:** verificada en dev (cada 7 días) y decidida en el ADR-0027
  (decisión 6): se mantiene y se fuerza un nuevo despliegue
  (`force-new-deployment`) después de cada rotación. La usa como ensayo de S4-17.
- **Nits** corregidos.

Antes del merge, el PR trajo `main` para sumar el arreglo de dos CVE nuevos
(#129), que hacían fallar los checks de todos los PRs.

## Aprobación

@RominaRamon10 revisó el último commit y aprobó: prod protegido, test documentado
como pendiente de S4-01, `Refs #35`, la evidencia de `state show` y la decisión de
rotación del ADR-0027 bien argumentada, con los checks en verde. Dejó dos
comentarios no bloqueantes: anotar en el ADR-0026 el nombre fijo del snapshot
final que marcó @nicokuro, y acordarse de cerrar #35 y #37 en S3-04.

## Qué salió de la revisión

- **Prod protegido contra borrados** (deletion protection, snapshot final y 7 días
  de backups), que no estaba en la primera versión del PR.
- **La decisión sobre la rotación de la contraseña**, documentada en el ADR-0027
  con sus alternativas, y que sirve de ensayo para S4-17.
- **La prueba central de S3-03** (la contraseña no está en el state) agregada a la
  evidencia.
- **El nombre fijo del snapshot final**, anotado en el ADR-0026 en el #135.
- **El cierre de #35 y #37** en S3-04 (#141).

## Capturas

### 1. Encabezado, revisores y qué cambia
![Encabezado del PR #126](01-encabezado-y-que-cambia-2026-11-30.png)

### 2. Cómo lo probó el autor
![Cómo probarlo](02-como-probarlo-2026-11-30.png)

### 3. Evidencia del autor
![Evidencia del autor](03-evidencia-del-autor-2026-11-30.png)

### 4. Revisión de Romina (cambios pedidos)
![Revisión de Romina](04-revision-romina-cambios-pedidos-2026-11-30.png)

### 5. Revisión de Nicolás
![Revisión de Nicolás](05-revision-nicolas-2026-11-30.png)

### 6. Respuesta del autor y commit de correcciones
![Respuesta del autor](06-respuesta-autor-2026-12-01.png)

### 7. Aprobación de Romina y merge
![Aprobación y merge](07-aprobacion-y-merge-2026-12-01.png)
