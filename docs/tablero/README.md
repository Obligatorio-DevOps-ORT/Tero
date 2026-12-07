# Evolución del tablero Kanban

Evidencia del punto 1.2 de la letra: estado del tablero en tres momentos del proyecto (inicio, mitad y cierre).

- **Tablero:** GitHub Projects "Tareas Obligatorio DevOps" (proyecto #2 de la organización `Obligatorio-DevOps-ORT`).
- **Metodología:** Kanban con límites WIP ([ADR-0002](../adr/ADR-0002-kanban-en-github-projects.md)).
- **Columnas:** Backlog → Por hacer (tareas de la semana) → En curso (WIP 6) → En revisión (WIP 3) → Hecho.
- **Cuándo una tarjeta pasa a Hecho:** cuando su PR está aprobado por alguien de otra área y mergeado (con `Closes #N` la issue se cierra sola). Las tareas sin código pasan a Hecho cuando otro integrante las verifica.
- **Vistas que se capturan en cada momento:** tablero (Backlog), tabla "Plan por semana" (una captura por semana) e Insights (gráfico *Burn up*). Siempre son las mismas, para poder comparar. En el cierre se suma una captura del grupo "No Semana", que no existía en los dos primeros momentos.

## Resumen

| Momento | Tarea | Fecha | Total | Backlog | Por hacer | En curso | En revisión | Hecho |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Inicio | S1-05 ([PR #84](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/84)) | 07/11/2026 | 83 | 80 | 0 | 1 / 6 | 0 / 3 | 2 |
| Mitad | S3-14 ([PR #114](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/114)) | 23/11/2026 | 90 | 56 | 3 | 4 / 6 | 1 / 3 | 26 |
| Cierre | S5-10 ([issue #80](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/80)) | 07/12/2026 | 96 | 6 | 1 | 2 / 6 | 0 / 3 | 87 |

Al cierre, las 87 tarjetas de Hecho incluyen S4-19, que se cerró como *not planned* (ver "Lo que no se hizo, y por qué").

### Tareas por semana del plan

| Semana | Fechas | Tareas al inicio | Tareas a la mitad | Hechas a la mitad | Tareas al cierre | Hechas al cierre |
| --- | --- | --- | --- | --- | --- | --- |
| S1 — Base común | 04–10/11 | 16 | 16 | 11 | 16 | 16 |
| S2 — Piezas sueltas funcionando | 11–17/11 | 18 | 22 | 14 | 22 | 22 |
| S3 — Un servicio en Dev de punta a punta | 18–24/11 | 18 | 19 | 1 | 19 | 19 |
| S4 — Los tres ambientes | 25/11–01/12 | 18 | 18 | 0 | 20 | 20 |
| S5 — Cierre y defensa | 02–07/12 | 13 | 15 | 0 | 15 | 7 |
| Sin semana | — | 0 | 0 | 0 | 4 | 3 |
| **Total** | | **83** | **90** | **26** | **96** | **87** |

## Inicio → mitad (07/11 → 23/11)

### Qué se completó (de 2 a 26 tareas en Hecho)

- **Base del repositorio y del trabajo en equipo (S1):** repo público en la organización, tablero, branch protection en `main` con los checks del CI obligatorios, secretos de `docker-compose.yml` movidos a `.env`, puertos de Postgres y Redis cerrados, `admin/admin` fuera del README.
- **Contenerización (S2):** Dockerfiles multi-stage con usuario no-root para los 6 servicios y `.dockerignore`. Las 6 imágenes pasan de 2,83 GB a 276 MB comprimidas (−90 %).
- **CI (S1/S2/S3):** workflow con Gitleaks y build de los 6 servicios (matrix), plantilla de PR y publicación de las imágenes en ECR con el SHA del commit como tag (S3-07).
- **Infraestructura como código (S1/S2):** backend remoto del estado en S3, módulo de red (VPC y subredes), `.tfvars` por ambiente y repositorios de ECR.
- **Documentación y gestión:** primer PR documentado con revisión real (S2-17) y matriz de observaciones del auditor (S2-19).

### Cambios en el alcance (de 83 a 90 tareas)

El tablero no quedó fijo: se ajustó cuando apareció trabajo nuevo. El salto se ve en el gráfico de Insights entre el 11 y el 12/11.

- **11/11 — S2-21 (#89):** quitar los valores por defecto de los secretos en `admin/src/app.ts`. Se detectó mientras se sacaban los secretos del repo (S1-09).
- **12/11 — 6 tareas nuevas del Plan de Trabajo del docente:** S2-19 (matriz del auditor), S2-20 (README base), S3-19 (`terraform apply` desde el pipeline), S4-19 (métricas de `/metrics`), S5-14 (probar que los quality gates bloquean) y S5-15 (repaso final contra la rúbrica).
- **12/11 — ajustes a tareas existentes por el mismo plan:**
  - S4-18 (`terraform fmt`, `validate` y `plan` en el pipeline) pasó de la semana 4 a la 2, y de prioridad Baja a Alta.
  - Se cambió el título de S5-03.
  - Se agregaron notas a S1-02, S3-04 y S5-04.

### Lo que muestra el tablero a la mitad

- **Se respetan los límites WIP:** En curso 4/6 y En revisión 1/3.
- **Por hacer se usa para la semana:** S1-02, S2-20 y S4-18 son las tareas elegidas para empezar a continuación.
- **Atrasos visibles:**
  - De la semana 1 siguen abiertas S1-01, S1-02, S1-08, S1-15 (en curso) y S1-16.
  - De la semana 2 siguen abiertas:
    - S2-06 (SonarCloud), S2-08 (Trivy) y S2-16 (secretos en el historial), en Backlog.
    - S2-10 (VPC) y S2-12 (cluster ECS), en curso.
    - S2-07 (Semgrep), en revisión.
- **Riesgo para la semana 3:** el hito S3-10 (catalog desplegado en Dev de punta a punta) depende de S2-10 y S2-12 de Infra, que todavía están en curso. Por eso casi toda la semana 3 sigue en Backlog.

## Mitad → cierre (23/11 → 07/12)

### Qué se completó (de 26 a 87 tareas en Hecho)

- **Se pusieron al día las semanas 1 y 2:** las 16 tareas de S1 y las 22 de S2 están en Hecho. Los atrasos que se veían a la mitad (VPC, cluster ECS, SonarCloud, Trivy, secretos del historial, ADRs) se cerraron.
- **Despliegue en la nube (S3):** RDS PostgreSQL, Redis en ElastiCache, Secrets Manager, ALB y los 6 servicios en ECS Fargate con Service Connect. El hito S3-10 (catalog en Dev de punta a punta) se cumplió, así que el riesgo de la mitad no se concretó. Los logs pasaron a JSON y van a CloudWatch Logs. Las pruebas de Postman corren con Newman contra Dev en el pipeline.
- **Los tres ambientes (S4):** Test y Prod levantados con sus `.tfvars`. Quality gates entre ambientes y promoción de la misma imagen dev → test → prod, con aprobación manual para Prod. Container Insights, dashboard de CloudWatch, alarmas, y la Lambda que avisa en Discord. Rollback probado en Dev: se volvió a una imagen anterior y después a la versión etiquetada `v1.0.0`. Rotación de una credencial. Diagramas de arquitectura y del pipeline, e informe de análisis estático con el registro de hallazgos.
- **Cierre (S5):** evidencia de una alarma real notificada en Discord (S5-02), README completo (S5-03), ADRs al día (S5-04), uso de IA (S5-05), lecciones aprendidas (S5-12), prueba de que los quality gates bloquean (S5-14) y matriz final del auditor (S5-15).

En el gráfico de Insights se ve que el ritmo no fue parejo. Al 30/11 había 40 tareas en Hecho, y al 07/12 hay 87: casi la mitad del proyecto se cerró en la última semana. La causa es que las tareas de S3 y S4 dependían de la infraestructura base (red, cluster ECS, base de datos). Cuando esa base estuvo lista, las demás tareas se pudieron hacer en paralelo.

### Cambios en el alcance (de 90 a 96 tareas)

Las 6 tareas nuevas son trabajo que apareció durante el proyecto (errores, vulnerabilidades y mantenimiento del pipeline), no funcionalidades nuevas:

- **27/11 — S4-20 (#120):** el admin se caía cuando la base de datos no respondía. Se encontró al pasar los logs a JSON (S3-13) y se corrigió en el PR #163.
- **29/11 — S4-21 (#122):** mantenimiento del pipeline (Gitleaks fijado, reporte de Semgrep y versiones de las actions).
- **Grupo "No Semana" (4 tareas):** son vulnerabilidades y fallas que el pipeline encontró a partir de fines de noviembre. No eran parte del plan original, por eso no tienen semana asignada.
  - #128 y #130: CVE de `cross-spawn` y OpenSSL de Alpine, y la excepción del age gate de Yarn. Se resolvieron en los PRs #129 y #159.
  - #147: instalar cart sin dependencias implícitas y verificar el lock (PR #152). Salió del error 500 de cart en Dev por una dependencia indirecta.
  - #148: correr Newman contra `docker compose` en los PRs, antes del merge. Queda en Backlog como mejora futura.

### Lo que no se hizo, y por qué

- **S4-19 (métricas `/metrics` con Prometheus):** se cerró como *not planned* (en la captura de S4 tiene el ícono tachado). Se priorizaron las alarmas, el dashboard y la Lambda, que la letra pide. Quedó registrada como deuda conocida en la [matriz del auditor](../observaciones-auditor.md).
- **#148:** mejora del pipeline que queda en Backlog. Hoy los tests de Newman corren contra Dev y Test después de cada despliegue (S3-16 y S4-04).

### Lo que muestra el tablero al cierre

- **Las semanas 1 a 4 están cerradas:** 77 de 77 tareas en Hecho. 76 se hicieron, y S4-19 se cerró como *not planned*.
- **Se respetan los límites WIP:** En curso 2/6 y En revisión 0/3. No quedan tarjetas esperando revisión.
- **Lo que está en curso es la propia entrega:** S5-09 (PDF y `.zip`) y S5-10 (esta captura). S5-11 (subir la entrega a Gestión) está en Por hacer porque es el último paso.
- **El Backlog que queda está planificado para después de la entrega:** S5-01 y S5-06 a S5-08 son la preparación de la defensa (rotación entre áreas y simulacros "Hacer", "Resolver" y "Explicar"). S5-13 es apagar los recursos de AWS después de entregar, sin borrar lo que se muestra en la defensa.

### Cómo nos coordinamos

La reunión semanal de S1-16 se fijó, pero en la práctica el equipo se coordinó por WhatsApp cada vez que hizo falta: para acordar decisiones, ordenar dependencias entre tareas y resolver problemas. Es rápido, pero no deja rastro. Por eso las decisiones importantes se pasaron a GitHub como ADRs, comentarios en los PRs y notas en las tarjetas del tablero (ver [ADR-0002](../adr/ADR-0002-kanban-en-github-projects.md)).

## Capturas

### Tablero

En el cierre, las columnas Backlog y Hecho tienen más tarjetas de las que entran en pantalla. Los contadores de cada columna muestran el total, y el detalle de cada tarea está en las capturas del plan por semana.

| Inicio (07/11) | Mitad (23/11) | Cierre (07/12) |
| --- | --- | --- |
| ![Tablero al inicio](captura-07-11-2026-tablero-inicio.png) | ![Tablero a la mitad](captura-23-11-2026-tablero-mitad.png) | ![Tablero al cierre](captura-07-12-2026-tablero-cierre.png) |

### Insights (Burn up)

En la captura de la mitad el rango va del 4/11 al 23/11; en la del cierre, del 4/11 al 7/12, con el filtro `is:issue` (96 tareas). La línea verde de arriba marca el total de tareas: cada escalón es un cambio de alcance. El área verde son las tareas abiertas y la violeta, las completadas. La línea punteada gris de abajo son las tareas cerradas como *not planned* (S4-19).

| Inicio (07/11) | Mitad (23/11) | Cierre (07/12) |
| --- | --- | --- |
| ![Insights al inicio](captura-07-11-2026-insights-inicio.png) | ![Insights a la mitad](captura-23-11-2026-insights-mitad.png) | ![Insights al cierre](captura-07-12-2026-insights-cierre.png) |

### Plan por semana

| Semana | Inicio (07/11) | Mitad (23/11) | Cierre (07/12) |
| --- | --- | --- | --- |
| S1 | ![S1 al inicio](captura-07-11-2026-tabla-S1.png) | ![S1 a la mitad](captura-23-11-2026-tabla-S1.png) | ![S1 al cierre](captura-07-12-2026-tabla-S1.png) |
| S2 | ![S2 al inicio](captura-07-11-2026-tabla-S2.png) | ![S2 a la mitad](captura-23-11-2026-tabla-S2.png) | ![S2 al cierre](captura-07-12-2026-tabla-S2.png) |
| S3 | ![S3 al inicio](captura-07-11-2026-tabla-S3.png) | ![S3 a la mitad](captura-23-11-2026-tabla-S3.png) | ![S3 al cierre](captura-07-12-2026-tabla-S3.png) |
| S4 | ![S4 al inicio](captura-07-11-2026-tabla-S4.png) | ![S4 a la mitad](captura-23-11-2026-tabla-S4.png) | ![S4 al cierre](captura-07-12-2026-tabla-S4.png) |
| S5 | ![S5 al inicio](captura-07-11-2026-tabla-S5.png) | ![S5 a la mitad](captura-23-11-2026-tabla-S5.png) | ![S5 al cierre](captura-07-12-2026-tabla-S5.png) |

### Sin semana (solo al cierre)

![Tareas sin semana al cierre](captura-07-12-2026-tabla-sin-semana.png)
