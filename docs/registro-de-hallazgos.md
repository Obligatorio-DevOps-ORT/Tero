# Registro de hallazgos de seguridad

Registro de los hallazgos de las herramientas de seguridad del pipeline, con su remediación o su excepción justificada (letra, sección 5.5). Estado al 05/12/2026. Se actualiza en el mismo PR que agrega un hallazgo, una remediación o una excepción, y se revisa completo en el repaso final (S5-15).

Resoluciones: **Remediado** (se corrigió el código o la dependencia) · **Falso positivo** (la regla no aplica, marcado en el código con su justificación) · **Excepción** (riesgo aceptado, justificado en un ADR) · **Aceptado** (deuda técnica registrada, sin impacto en seguridad).

## 1. Herramientas y umbrales

Todas corren en cada PR hacia `main` y en cada push a `main`. Los jobs son checks obligatorios del ruleset `proteccion-main`: si fallan, el PR no se puede mergear.

| Herramienta | Qué analiza | Umbral (falla el pipeline si...) | Decisión |
| --- | --- | --- | --- |
| **Gitleaks** 8.30.1 | Secretos en **todo el historial** de git | Hay al menos un secreto (reglas por defecto + regla propia `password-en-config`) | [ADR-0022](adr/ADR-0022-seguridad-del-pipeline.md), [ADR-0029](adr/ADR-0029-secretos-del-historial-de-git.md) |
| **Semgrep** 1.186.0 | Código (Go, Python, TypeScript), Terraform, Dockerfiles y YAML (SAST) | Hay al menos un hallazgo, de cualquier severidad | [ADR-0022](adr/ADR-0022-seguridad-del-pipeline.md) |
| **Trivy** 0.76.2, modo `fs` | Dependencias de los 6 servicios (SCA) | Hay una vulnerabilidad HIGH o CRITICAL **con parche** | [ADR-0025](adr/ADR-0025-trivy-dependencias-e-imagenes.md) |
| **Trivy** 0.76.2, modo `image` | Cada imagen antes de publicarla en ECR (sistema operativo, binarios y dependencias) | Ídem; si falla, la imagen no se publica | [ADR-0025](adr/ADR-0025-trivy-dependencias-e-imagenes.md) |
| **SonarQube Cloud** | Calidad del código nuevo: bugs, vulnerabilidades, *code smells*, hotspots, duplicación | Falla el quality gate "Sonar way" (sin cobertura) | [ADR-0028](adr/ADR-0028-calidad-con-sonarqube-cloud.md) |

**Criterio "sin parche disponible"** (consultado con el docente, issue [#24](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/24)): Trivy usa `--ignore-unfixed`, así que no falla por vulnerabilidades que todavía no tienen versión corregida. Esas siguen visibles en el escaneo de ECR, que no filtra.

## 2. Hallazgos por herramienta

### 2.1 Gitleaks (secretos)

| Hallazgo | Dónde | Resolución | Evidencia |
| --- | --- | --- | --- |
| Contraseñas de Postgres y del admin, y secreto de los JWT, escritos en archivos del repo (observación del auditor) | `docker-compose.yml`, `README.md`, `src/admin/src/app.ts` | **Remediado:** los valores pasan a `.env` (fuera del repo) con `.env.example` vacío, y admin no arranca si faltan | PR [#88](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/88), PR [#107](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/107), [ADR-0021](adr/ADR-0021-secretos-fuera-del-repo-en-local.md) |
| Las reglas por defecto de Gitleaks no detectaban esas contraseñas | `.gitleaks.toml` | **Remediado:** regla propia `password-en-config` para contraseñas en archivos de configuración | PR [#86](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/86), [ADR-0022](adr/ADR-0022-seguridad-del-pipeline.md) |
| 7 secretos en el historial (6 contraseñas de Postgres y el `ADMIN_JWT_SECRET`), todos del commit inicial del código base (`56fd8cb`) | `docker-compose.yml` del commit inicial | **Excepción:** el commit se exceptúa en `.gitleaks.toml`. No se reescribe el historial: los valores no se usan en ningún ambiente y reescribirlo rompería los PRs y los tags de ECR | PR [#131](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/131), [ADR-0029](adr/ADR-0029-secretos-del-historial-de-git.md) |

Resultado: escaneo de todo el historial en `main` (103 commits), **0 hallazgos**.

### 2.2 Semgrep (SAST)

| Hallazgo | Dónde | Resolución | Evidencia |
| --- | --- | --- | --- |
| Actions de GitHub referenciadas por tag mutable (6) | `.github/workflows/ci.yml` | **Remediado:** todas fijadas al SHA del commit | PR [#112](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/112), [ADR-0022](adr/ADR-0022-seguridad-del-pipeline.md) |
| Yarn sin *minimal age gate* (1) | `src/checkout/.yarnrc.yml` | **Remediado:** `npmMinimalAgeGate: "7d"`, no instala versiones publicadas hace menos de 7 días | PR [#112](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/112) |
| `missing-integrity` en el favicon (2) | `src/ui/public/index.html`, `src/admin/public/index.html` | **Falso positivo:** el favicon está embebido como `data:` URI, no es un recurso externo. `nosemgrep` con la justificación al lado | PR [#112](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/112) |
| `aws-cloudwatch-log-group-unencrypted` (3) | `infra/modules/logs/main.tf`, `infra/modules/rds/main.tf`, `infra/modules/alertas/main.tf` | **Excepción:** los logs se cifran con la clave administrada por AWS; una clave KMS propia cuesta y no la pide la letra. Los logs no incluyen datos sensibles ([ADR-0023](adr/ADR-0023-formato-comun-de-logs.md)) | [ADR-0024](adr/ADR-0024-logs-en-cloudwatch.md), PRs [#121](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/121) (logs) y [#126](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/126) (RDS), [ADR-0040](adr/ADR-0040-lambda-de-alertas-con-terraform.md) (Lambda) |
| `aws-secretsmanager-secret-unencrypted` (2) | `infra/modules/secrets/main.tf`, `infra/modules/alertas/main.tf` | **Excepción:** Secrets Manager siempre cifra, con la clave administrada `aws/secretsmanager`; una clave propia suma costo y permisos sin que la pida la letra | [ADR-0027](adr/ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md), PR [#126](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/126), [ADR-0040](adr/ADR-0040-lambda-de-alertas-con-terraform.md) (Lambda) |
| `aws-elb-access-logs-not-enabled` (1) | `infra/modules/alb/main.tf` | **Excepción:** el ALB no guarda access logs: necesitan un bucket S3 propio con una policy para el servicio de ELB, fuera del alcance de S3-05. Queda como pendiente opcional | [ADR-0032](adr/ADR-0032-alb-con-ruteo-por-path.md), PR [#139](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/139) |
| `insecure-load-balancer-tls-version` (1) | `infra/modules/alb/main.tf` | **Excepción:** el listener del ALB es solo HTTP: sin dominio propio no hay certificado de ACM para HTTPS | [ADR-0011](adr/ADR-0011-security-groups.md), [ADR-0032](adr/ADR-0032-alb-con-ruteo-por-path.md), PR [#139](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/139) |
| `dynamic-urllib-use-detected` (1) | `lambda/alertas/handler.py` | **Excepción:** `urllib` con una URL variable podría abrir `file://`. La URL sale de Secrets Manager (no del usuario) y `validar_url` solo acepta `https` de `discord.com` o `discordapp.com`, con pruebas. Con `--disable-nosem` el hallazgo reaparece, así que la supresión es necesaria | [ADR-0031](adr/ADR-0031-lambda-de-alertas-a-discord.md), PR [#136](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/136) |
| `aws-lambda-environment-unencrypted` (1) | `infra/modules/alertas/main.tf` | **Excepción:** las variables de entorno de la Lambda se cifran con la clave administrada por AWS, sin KMS propia. No llevan secretos (ARN del secreto, ambiente y un link público): el webhook está en Secrets Manager | [ADR-0040](adr/ADR-0040-lambda-de-alertas-con-terraform.md), PR [#156](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/156) |
| `aws-lambda-x-ray-tracing-not-active` (1) | `infra/modules/alertas/main.tf` | **Excepción:** X-Ray pide `xray:PutTraceSegments` sobre `"*"` en el rol de mínimo privilegio y, sin el SDK en el código, solo mostraría la inicialización y la invocación, que ya da la línea `REPORT` del log | [ADR-0040](adr/ADR-0040-lambda-de-alertas-con-terraform.md), PR [#156](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/156) |

### 2.3 Trivy, dependencias (modo `fs`)

Primera corrida (S2-08): **74 hallazgos HIGH/CRITICAL, todos con parche**. Se resolvieron todos antes de activar el job.

| Servicio | Hallazgos | Críticas | Resolución | Evidencia |
| --- | --- | --- | --- | --- |
| catalog (Go) | 29 | 3 | **Remediado:** `pgx`, `grpc`, `otel`, `x/crypto`, `x/net`, `x/text` y `compress` actualizados; Go 1.24 → 1.26 | PR [#115](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/115) |
| checkout (Node) | 24 | 1 | **Remediado:** NestJS a la última 11.x y dependencias indirectas actualizadas | PR [#115](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/115) |
| orders (Go) | 21 | 2 | **Remediado:** `pgx`, `x/crypto`, `x/net` y `x/text` actualizados; Go 1.24 → 1.26 | PR [#115](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/115) |
| ui, admin, cart | 0 | 0 | — | — |
| checkout: `cross-spawn` 7.0.6, CVE-2026-137199 (publicado el 01/12) | 1 | 1 | **Remediado:** `cross-spawn` 7.1.0. Como esa versión tenía menos de 7 días, requirió una **excepción temporal** al age gate de Yarn (ver sección 3) | PR [#129](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/129) |
| checkout: `cross-spawn` 7.1.0, CVE-2026-137197 (HIGH, detectado el 06/12) | 1 | 0 | **Remediado:** `cross-spawn` 7.1.1 (publicada el 28/11: ya cumple los 7 días del age gate, así que no necesita excepción). Con este cambio se quita también la excepción de 7.1.0 | PR [#NNN](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/NNN) |

### 2.4 Trivy, imágenes (modo `image`)

| Imagen | Hallazgos | Origen | Resolución | Evidencia |
| --- | --- | --- | --- | --- |
| catalog, orders | 0 | — | — (Go 1.26 y base `distroless`) | PR [#125](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/125) |
| checkout, ui, admin | 10 cada una | El `npm` que trae `node:22-alpine` (`brace-expansion`, `ip-address`, `pacote`, `picomatch`, `sigstore`) | **Remediado:** se quitan `npm`, `npx` y `corepack` de la imagen final; los servicios arrancan con `node` | PR [#125](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/125) |
| cart | 4 | `libzstd1` de Debian (1) y `starlette` 0.38.6 (3), indirecta de `fastapi` | **Remediado:** `apt-get upgrade` en la imagen final; `fastapi` 0.165.0 y `starlette` 1.10.0 fijada | PR [#125](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/125) |
| checkout, ui, admin (01/12) | 1 cada una | CVE-2026-124709 en el OpenSSL de Alpine (HIGH) | **Remediado:** `apk upgrade` en la imagen final | PR [#129](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/129) |
| checkout (06/12) | 1 | CVE-2026-137197 en `cross-spawn` 7.1.0 (HIGH), el mismo que encontró el modo `fs` | **Remediado:** `cross-spawn` 7.1.1 | PR [#NNN](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/NNN) |

`starlette` muestra por qué hacen falta los dos modos: como dependencia indirecta no figuraba en `requirements.txt`, así que el modo `fs` no la veía; la encontró el escaneo de la imagen.

### 2.5 SonarQube Cloud (calidad)

Primer análisis de `main`: **44 issues**.

| Hallazgo | Cantidad | Resolución | Evidencia |
| --- | --- | --- | --- |
| Scripts de instalación de dependencias habilitados (npm en ui y admin, Yarn en checkout) | 5 | **Remediado:** `npm ci --ignore-scripts` y `enableScripts: false` | PR [#127](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/127) |
| Header `X-Powered-By` de Express (ui y admin) | 2 | **Remediado:** `app.disable('x-powered-by')` | PR [#127](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/127) |
| `pip install` sin `--only-binary` (cart) | 1 | **Remediado:** solo paquetes precompilados | PR [#127](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/127) |
| `parseInt` / `isNaN` globales (ui y admin) | 5 | **Remediado:** `Number.parseInt` / `Number.isNaN` | PR [#127](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/127) |
| Contexto nuevo en lugar del existente (catalog) | 1 | **Remediado:** `context.WithTimeout(ctx, ...)` | PR [#127](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/127) |
| Promesa sin manejar en el arranque (checkout) | 1 | **Remediado:** `bootstrap().catch(...)` | PR [#127](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/127) |
| Llamada a Secrets Manager sin timeout explícito en la Lambda de alertas (`python:S7618`) | 1 | **Remediado:** `connect_timeout` y `read_timeout` de 2 s, máximo 2 intentos | PR [#136](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/136) |
| URLs `http://` internas (ui) | 4 | **Excepción:** el tráfico entre servicios va sin cifrar, dentro de la red privada (subredes privadas y security groups); en AWS la URL se define por variable de entorno | Comentario en SonarQube Cloud, [ADR-0028](adr/ADR-0028-calidad-con-sonarqube-cloud.md) |
| Dependencias de cart sin lock de versiones | 1 | **Remediado (04/12/2026):** `requirements.txt` fija todas las dependencias, incluidas las indirectas. Sin el lock, `opentelemetry-api` 1.46.0 entró sola en un build y rompió cart en dev. En el PR #152 la regla (`docker:S8544`) volvió a marcar la línea del `pip install` porque cambió: **falso positivo** (ver sección 3) | [ADR-0025](adr/ADR-0025-trivy-dependencias-e-imagenes.md), PR [#152](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/152) |
| Accesibilidad de formularios (ui y admin) | 24 | **Aceptado como deuda técnica:** no afecta la seguridad (SonarQube lo clasifica como confiabilidad, severidad media); recomendación en el informe (S4-15) | Comentario en SonarQube Cloud, [ADR-0028](adr/ADR-0028-calidad-con-sonarqube-cloud.md) |
| ALB sin `access_logs` (`terraform:S6258`) y listener HTTP en texto plano (`terraform:S5332`) | 2 | **Excepción:** los mismos dos hallazgos que Semgrep en el ALB (ver 2.2) | Comentario en SonarQube Cloud, [ADR-0032](adr/ADR-0032-alb-con-ruteo-por-path.md), PR [#139](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/139) |
| Tema SNS de las alarmas sin KMS propia (`terraform:S6327`) | 1 | **Excepción:** CloudWatch no puede publicar en un tema cifrado con la clave administrada por AWS (`alias/aws/sns`); una KMS propia suma costo y una política más, y los mensajes solo llevan datos de la alarma, sin secretos | Comentario en SonarQube Cloud, [ADR-0035](adr/ADR-0035-alarmas-de-cloudwatch.md), PR [#143](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/143) |

Resultado: **15 remediados y 29 aceptados**, cada aceptado con su comentario en SonarQube Cloud. El quality gate evalúa el código nuevo: desde el #127, ningún PR puede agregar issues nuevos.

Después, en el PR [#139](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/139) (ALB), se aceptaron 2 más de Terraform, y en el PR [#143](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/143) (alarmas), 1 más; todos con su comentario.

## 3. Excepciones vigentes

Todo lo que hoy se suprime o se acepta, en un solo lugar. Cada excepción está en el código junto a su justificación y pasó por la revisión de un PR.

| Excepción | Dónde | Por qué | Hasta cuándo |
| --- | --- | --- | --- |
| Gitleaks ignora el commit inicial `56fd8cb` | `.gitleaks.toml` (`[[allowlists]]`, por commit) | Contraseñas por defecto del código base que no se usan en ningún ambiente ([ADR-0029](adr/ADR-0029-secretos-del-historial-de-git.md)) | Permanente |
| `nosemgrep` de `missing-integrity` (2) | `index.html` de ui y admin | Falso positivo: favicon embebido como `data:` URI | Permanente |
| `nosemgrep` de log groups sin KMS propia (3) | `infra/modules/logs/main.tf`, `infra/modules/rds/main.tf`, `infra/modules/alertas/main.tf` | Cifrado con la clave administrada por AWS ([ADR-0024](adr/ADR-0024-logs-en-cloudwatch.md)) | Mientras no se exija KMS propia |
| `nosemgrep` de secreto sin KMS propia (2) | `infra/modules/secrets/main.tf`, `infra/modules/alertas/main.tf` | Cifrado con `aws/secretsmanager` ([ADR-0027](adr/ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md)) | Mientras no se exija KMS propia |
| `nosemgrep` del ALB (2): sin access logs y listener HTTP | `infra/modules/alb/main.tf` | Sin bucket para los logs y sin dominio para HTTPS ([ADR-0032](adr/ADR-0032-alb-con-ruteo-por-path.md)) | Access logs: pendiente opcional. HTTP: hasta tener dominio |
| `nosemgrep` de `urllib` con URL variable (1) | `lambda/alertas/handler.py` | La URL del webhook sale de Secrets Manager y `validar_url` solo acepta `https` de Discord ([ADR-0031](adr/ADR-0031-lambda-de-alertas-a-discord.md)) | Mientras la Lambda use `urllib` |
| `nosemgrep` de la Lambda (2): variables de entorno sin KMS propia y sin X-Ray | `infra/modules/alertas/main.tf` | Las variables no llevan secretos; X-Ray pide permisos sobre `"*"` y sin el SDK casi no suma información ([ADR-0040](adr/ADR-0040-lambda-de-alertas-con-terraform.md)) | Mientras no se exija KMS propia o trazas por llamada |
| Trivy `--ignore-unfixed` | `ci.yml` (jobs de Trivy) | Criterio "sin parche disponible" confirmado por el docente ([ADR-0025](adr/ADR-0025-trivy-dependencias-e-imagenes.md)) | Permanente |
| ~~Age gate de Yarn: `cross-spawn@7.1.0` preaprobado~~ | `src/checkout/.yarnrc.yml` (`npmPreapprovedPackages`) | La versión que corrige un CVE CRITICAL tenía 2 días ([ADR-0025](adr/ADR-0025-trivy-dependencias-e-imagenes.md)) | **Quitada el 06/12/2026**, al pasar a `cross-spawn` 7.1.1 (PR [#NNN](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/NNN)) |
| 29 issues aceptados en SonarQube Cloud | Proyecto `Obligatorio-DevOps-ORT_Tero` | 24 de accesibilidad (deuda técnica), 4 excepciones de `http://` interno, 1 lock de pip, resuelto el 04/12 (ver la última fila) ([ADR-0028](adr/ADR-0028-calidad-con-sonarqube-cloud.md)) | Hasta que se resuelva la deuda |
| 2 issues aceptados en SonarQube Cloud (ALB) | Proyecto `Obligatorio-DevOps-ORT_Tero` | Los mismos dos del ALB: `terraform:S6258` y `terraform:S5332` ([ADR-0032](adr/ADR-0032-alb-con-ruteo-por-path.md)) | Access logs: pendiente opcional. HTTP: hasta tener dominio |
| 1 issue aceptado en SonarQube Cloud (SNS) | Proyecto `Obligatorio-DevOps-ORT_Tero` | Tema SNS de las alarmas sin KMS propia: `terraform:S6327` ([ADR-0035](adr/ADR-0035-alarmas-de-cloudwatch.md)) | Mientras no se exija KMS propia |
| 1 issue marcado como falso positivo en SonarQube Cloud (pip de cart) | `src/cart/Dockerfile` (`pip install`, `docker:S8544`) | `requirements.txt` fija todas las versiones, `--no-deps` no instala nada fuera de él y `pip check` corta el build si falta alguna ([ADR-0025](adr/ADR-0025-trivy-dependencias-e-imagenes.md)) | Mientras `requirements.txt` fije todas las versiones |

No hay ninguna regla desactivada para todo el repo ni ningún `.trivyignore`.

## 4. Verificación de que los gates bloquean (S5-14)

Dos PRs de prueba, cerrados sin mergear (issue [#97](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/97), con capturas):

| Prueba | Qué falló | Resultado |
| --- | --- | --- |
| PR [#133](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/133): contraseña inventada en un `.yml` | "Detección de secretos (Gitleaks)": 1 hallazgo de `password-en-config`, con el valor tapado en el log | PR bloqueado |
| PR [#134](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/134): `urllib3==1.26.4` en cart | "Dependencias vulnerables (Trivy)": 8 HIGH con parche. "Build de cart": falla el escaneo de la imagen **antes** de las credenciales de AWS, así que la imagen no se publica | PR bloqueado |

En los dos casos falló solo el check que correspondía; el resto pasó.

## 5. Pendientes

- ~~Sacar la excepción de `cross-spawn` del age gate el 06/12/2026~~: hecho al pasar a `cross-spawn` 7.1.1.
- Sumar los hallazgos que aparezcan en los PRs que siguen.
- Activar los access logs del ALB en un bucket S3 y sacar su `nosemgrep` y su aceptación en SonarQube Cloud, si queda tiempo después de S3-11 ([ADR-0032](adr/ADR-0032-alb-con-ruteo-por-path.md)).
