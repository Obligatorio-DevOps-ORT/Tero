# ADR-0029: Secretos del historial de git: excepción documentada del commit inicial y escaneo de todo el historial

- **Estado:** Aceptada
- **Fecha:** 2026-12-01
- **Decisores:** @nicokuro (propuesta), acordado con @Mariocgf y @RominaRamon10
- **Tarea / PRs:** S2-16 (#32), PR #131

## Contexto

La letra (sección 5) pide **cero secretos en el repositorio** y un detector de secretos que falle el build. Gitleaks está en el pipeline desde S1-11 ([ADR-0022](ADR-0022-seguridad-del-pipeline.md)), pero escaneaba **solo los commits nuevos** de cada PR, porque el historial ya traía secretos y un escaneo completo fallaba siempre.

El escaneo de **todo el historial** (96 commits) con la configuración del repo dio **7 hallazgos**:

| Hallazgo | Archivo | Commit |
| --- | --- | --- |
| Contraseña de Postgres (6: `db`, catalog, cart, orders y admin) | `docker-compose.yml` | `56fd8cb` |
| Secreto de los JWT del admin (`ADMIN_JWT_SECRET`) | `docker-compose.yml` | `56fd8cb` |

Lo que se verificó:

- **Todos vienen del commit inicial** (`56fd8cb`, "chore: initial commit"), es decir, del código base que se copió con todo su historial ([ADR-0004](ADR-0004-repositorio-publico-en-organizacion-propia.md)). Ningún commit del equipo agregó un secreto.
- **Los mismos valores estaban en `README.md` y como valores por defecto en `src/admin/src/app.ts`.** Gitleaks no los marca, porque sus reglas no aplican a esos archivos, pero salen del mismo commit: `git log -S` confirma que los valores entraron solo en `56fd8cb`. Los commits posteriores que los mencionan son los que los quitaron (S1-09, S1-10 y S2-21, [ADR-0021](ADR-0021-secretos-fuera-del-repo-en-local.md)).
- **El código actual está limpio:** el compose lee `${DB_PASSWORD}`, `${ADMIN_PASSWORD}` y `${ADMIN_JWT_SECRET}`, el `.env.example` deja los valores vacíos y el admin no arranca si faltan.
- **Esos valores no se usan en ningún ambiente.** En local, cada uno define los suyos en `.env`. En AWS, la contraseña de RDS la genera AWS y la del admin se guarda en Secrets Manager ([ADR-0026](ADR-0026-postgres-en-rds.md) y [ADR-0027](ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md)).

## Decisión

**No se reescribe el historial.** El commit inicial se exceptúa en la configuración de Gitleaks, con su justificación, y el pipeline pasa a escanear **todo el historial** en cada corrida.

### 1. Excepción por commit en `.gitleaks.toml`

```toml
[[allowlists]]
description = "Commit inicial del código base, con contraseñas por defecto que ya no se usan (ADR-0029)"
commits = ["56fd8cbb2705aaf5ffec832b8a5c692e68ef28e8"]
```

- La excepción es **por commit**, no por archivo ni por regla. Ignora solamente lo que se agregó en ese commit: si alguien vuelve a escribir una contraseña en `docker-compose.yml`, Gitleaks la detecta igual.
- Al estar en el archivo de configuración, la excepción queda **versionada** y cualquier cambio pasa por la revisión de un PR.

### 2. Escaneo de todo el historial en el pipeline

- Se quita el paso que armaba el rango de commits del PR. El job "Detección de secretos (Gitleaks)" ahora corre `gitleaks git` sobre **todo el historial**, en cada PR y en cada push a `main`.
- Así, el pipeline verifica en cada corrida que el repositorio tiene **cero secretos**, no solo que el PR no agrega uno.
- Gitleaks toma solo el `.gitleaks.toml` de la raíz, así que no hace falta `--config`.
- Usa `--log-opts="HEAD"`: por defecto Gitleaks escanea **todas las ramas**, y el checkout con `fetch-depth: 0` las baja. Sin esta opción, un secreto en la rama de otro PR haría fallar a todos los PRs. Con `HEAD` revisa solo el historial del commit que se prueba, incluidos los commits del propio PR.

### 3. Verificación

- Escaneo completo con la excepción: **96 commits, 0 hallazgos**.
- Prueba de que la excepción no tapa secretos nuevos: un commit de prueba con una contraseña en un `.yml` dio **1 hallazgo**.

## Alternativas consideradas

| Opción | A favor | En contra |
| --- | --- | --- |
| **Excepción por commit y escaneo de todo el historial (elegida)** | No toca el historial; la excepción es visible, revisada y acotada a un commit; el pipeline verifica "cero secretos" en cada corrida | Los valores siguen en el historial público (ya no se usan en ningún ambiente) |
| Reescribir el historial (`git filter-repo`) | Los valores desaparecen del repo | Cambian los SHA de todos los commits: se rompen los PRs abiertos, las imágenes de ECR quedan etiquetadas con commits que ya no existen ([ADR-0019](ADR-0019-imagenes-etiquetadas-con-sha.md)), todos tienen que volver a clonar y hay que desactivar la protección de `main` para el *force push*. Y no vuelve secretos a los valores: siguen en el repo original y en cualquier clon |
| Baseline de Gitleaks (`--baseline-path`) | Ignora solo los 7 hallazgos conocidos | Es un JSON generado, menos legible que una regla comentada; hay que regenerarlo si cambian las reglas |
| Excepción documentada sin cambiar el pipeline | Nada que tocar | El pipeline seguiría sin verificar el historial completo |

## Consecuencias

**Lo bueno:**

- El repositorio queda con **cero secretos** según el detector, con una única excepción justificada.
- El pipeline lo verifica en cada corrida, y el workflow es más simple (un paso menos).
- La decisión cierra lo que el ADR-0022 dejó pendiente ("Gitleaks no revisa el historial viejo").

**Lo que aceptamos:**

- **Los valores por defecto siguen en el historial público.** Lo que corresponde con un secreto filtrado es dejar de usarlo, y eso ya está hecho: no se usan en ningún ambiente y no se pueden reutilizar ([ADR-0004](ADR-0004-repositorio-publico-en-organizacion-propia.md)).
- **El escaneo tarda un poco más** a medida que crece el historial: hoy son unos segundos.
- **Si aparece un hallazgo viejo** que no se vio (por ejemplo, al sumar una regla nueva), fallaría en un PR que no lo agregó. Se analiza y, si corresponde, se suma otra excepción con su justificación.

**Qué haría cambiar esta decisión:** que el docente exija que los valores desaparezcan del historial (habría que reescribirlo, coordinando con los PRs abiertos y las imágenes de ECR), o que alguno de esos valores vuelva a usarse en algún ambiente.

## Pendientes

- ~~Registrar los 7 hallazgos y su resolución en el registro de hallazgos (S4-16).~~ Hecho en #137.

## Mejoras futuras (no se hicieron)

- Activar el *secret scanning* y la *push protection* de GitHub como capa extra (igual que en el [ADR-0022](ADR-0022-seguridad-del-pipeline.md)).

## Uso de IA

El análisis de los hallazgos, las alternativas y la redacción de este ADR se hicieron con apoyo de Claude (Anthropic). La propuesta es de CI/CD. El escaneo completo y la prueba de la excepción se verificaron en local con la misma imagen de Gitleaks del pipeline.
