# ADR-0042: Herramientas elegidas para el repositorio, el pipeline, la seguridad y las pruebas

- **Estado:** Aceptada
- **Fecha:** 2026-12-06 (resume decisiones tomadas entre el 2026-11-04 y el 2026-12-05)
- **Decisores:** @RominaRamon10 (redacción), con las decisiones de @Mariocgf y @nicokuro en los ADRs enlazados; revisado por el equipo en el PR
- **Tarea / PRs:** S5-04 (#74), ajuste del 12/11 en la tarjeta: "sumar un ADR con la justificación de las herramientas elegidas, que el Plan de Trabajo pide investigar y seleccionar"

## Contexto

- El **Plan de Trabajo del docente** (semana 1, punto 3, "Investigación y selección de herramientas") pide elegir una herramienta para cada una de estas categorías, con opciones sugeridas: gestión de repositorios Git (GitHub, GitLab, Bitbucket), CI/CD (GitHub Actions, GitLab CI/CD, Jenkins, CircleCI), análisis de código estático (SonarQube, ESLint, Semgrep), SAST (Semgrep, Bandit, GoSec, NodeJsScan, SonarQube), SCA (Trivy filesystem, Snyk, OWASP Dependency-Check), escaneo de imágenes (Trivy image, Anchore Grype, Clair), detector de secretos (git-secrets, detect-secrets, TruffleHog, Gitleaks) y testing (Postman/Newman, REST-assured, Pact, Selenium, k6, JMeter, Locust).
- La mayoría de esas elecciones ya están justificadas, con sus alternativas, en el ADR de la tarea donde se implementó. Faltaba un lugar que las reuniera y dos justificaciones que no estaban escritas en ningún ADR: **la herramienta de CI/CD** y **la de testing**.
- **Restricciones que pesaron en todas las elecciones:** 3 personas y 5 semanas; costo cero o casi cero (cuenta de AWS propia con presupuesto chico, [ADR-0014](ADR-0014-cuenta-aws-propia.md)); tres lenguajes en la aplicación (Go, Python y TypeScript) más Terraform y Dockerfiles; un repositorio público en GitHub ([ADR-0004](ADR-0004-repositorio-publico-en-organizacion-propia.md)); y lo que se practicó en los laboratorios del curso (GitHub Actions, Trivy, SonarCloud y Gitleaks en el Ejercicio Integrador y en el lab T03).

## Decisión

### Resumen: una herramienta por categoría

| Categoría (Plan de Trabajo) | Herramienta elegida | Alternativas descartadas | Dónde está la justificación |
| --- | --- | --- | --- |
| Gestión de repositorios Git | **GitHub**: repo público en la organización `Obligatorio-DevOps-ORT`, con GitHub Flow y ruleset sobre `main` | GitLab, Bitbucket; fork privado | Esta sección (abajo), [ADR-0003](ADR-0003-github-flow-y-proteccion-de-main.md) y [ADR-0004](ADR-0004-repositorio-publico-en-organizacion-propia.md) |
| Gestión del trabajo | **GitHub Projects** (Kanban con límites WIP) | Jira, Trello; Scrum | [ADR-0002](ADR-0002-kanban-en-github-projects.md) |
| CI/CD | **GitHub Actions** | GitLab CI/CD, Jenkins, CircleCI | Esta sección (abajo), y el diseño del pipeline en [ADR-0034](ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md) y [ADR-0039](ADR-0039-promocion-a-test-y-prod.md) |
| Análisis de código estático (calidad) | **SonarQube Cloud**, quality gate "Sonar way" | ESLint y linters por lenguaje; solo Semgrep | [ADR-0028](ADR-0028-calidad-con-sonarqube-cloud.md) |
| SAST | **Semgrep** (`p/default`) | Bandit, GoSec y eslint-plugin-security por separado; CodeQL; solo SonarQube | [ADR-0022](ADR-0022-seguridad-del-pipeline.md) |
| SCA (dependencias) | **Trivy, modo `fs`** | Snyk, OWASP Dependency-Check, Dependabot alerts | [ADR-0025](ADR-0025-trivy-dependencias-e-imagenes.md) |
| Escaneo de imágenes | **Trivy, modo `image`**, antes de publicar en ECR | Anchore Grype, Clair; solo el *scan on push* de ECR | [ADR-0025](ADR-0025-trivy-dependencias-e-imagenes.md) |
| Detector de secretos | **Gitleaks**, sobre todo el historial | TruffleHog, git-secrets, detect-secrets; solo el *secret scanning* de GitHub | [ADR-0022](ADR-0022-seguridad-del-pipeline.md) y [ADR-0029](ADR-0029-secretos-del-historial-de-git.md) |
| Testing | **Postman/Newman** (pruebas funcionales y de integración entre microservicios) | REST-assured, Pact, Selenium, k6, JMeter, Locust | Esta sección (abajo) |

Las herramientas que la letra fija (Terraform para la infraestructura) y las de la nube elegida (ECR, ECS Fargate, CloudWatch, Lambda) tienen sus propios ADRs en el [índice](README.md).

**Un criterio común a las herramientas de seguridad:** Gitleaks, Semgrep y Trivy corren con su **imagen oficial fijada a una versión** y `docker run`, con el mismo comando en local y en el CI, sin actions de terceros que vean los secrets de AWS ([ADR-0022](ADR-0022-seguridad-del-pipeline.md)). SonarQube Cloud es la excepción, por los motivos que explica el [ADR-0028](ADR-0028-calidad-con-sonarqube-cloud.md).

### Gestión de repositorios: GitHub

- El repositorio original de Tero está en GitHub, y se copió con todo su historial a la organización del equipo ([ADR-0004](ADR-0004-repositorio-publico-en-organizacion-propia.md)).
- Con el repo público, la protección de ramas (ruleset `proteccion-main`), los Environments con aprobación manual y el análisis de SonarQube Cloud no tienen costo.
- El tablero (GitHub Projects), los PRs, los checks del pipeline y los issues quedan en un mismo lugar: de la tarjeta se llega al PR, del PR al commit y del commit al run que lo desplegó.
- Es la plataforma que usamos en los laboratorios del curso.

### CI/CD: GitHub Actions

- Los workflows están en el mismo repositorio (`.github/workflows/`), en YAML, y se revisan por PR como cualquier otro cambio. La letra (2.3) pide un pipeline definido como código y reproducible.
- **Los checks de cada job se pueden exigir en el ruleset de `main`** (15 checks obligatorios, ver [`estrategia-de-ramas.md`](../estrategia-de-ramas.md)): un PR no se puede mergear si falla Gitleaks, Semgrep, Trivy, SonarQube, el build o Terraform.
- **Los Environments (`dev`, `test`, `prod`) dan la aprobación manual de prod sin herramientas extra**, con *Prevent self-review* ([ADR-0039](ADR-0039-promocion-a-test-y-prod.md)). Es el quality gate entre ambientes que pide la letra (2.2).
- Los **workflows reutilizables** permiten usar el mismo despliegue en los tres ambientes (`desplegar.yml`) y para el rollback ([ADR-0041](ADR-0041-rollback-con-un-workflow-manual.md)).
- En repos públicos, los minutos de los runners que ofrece GitHub no tienen costo, y no hay un servidor propio que instalar, actualizar ni proteger.
- Las credenciales de AWS se guardan como secrets del repositorio ([ADR-0015](ADR-0015-credenciales-aws-ci.md)).

### Testing: Postman/Newman

- La letra (4.1) pide al menos un tipo de testing: funcional o de integración entre microservicios, o de carga. Elegimos **funcional y de integración**, porque la pregunta más importante para Tero es si una compra recorre bien los 5 servicios que intervienen.
- La colección (`tests/postman/`) recorre el flujo de compra completo a través de `ui`, la misma entrada que el ALB: ver el catálogo, agregar al carrito, cargar los datos del pedido y confirmarlo, con 7 aserciones. Cada request pasa por `ui` y llega a catalog, cart, checkout y orders, así que la colección prueba la integración entre microservicios y no solo cada API por separado.
- **Newman** corre la misma colección por línea de comandos, con su imagen oficial fijada por digest, dentro de los jobs de despliegue de dev y test ([ADR-0039](ADR-0039-promocion-a-test-y-prod.md)). Si falla, la imagen no se promueve al ambiente siguiente. El reporte JUnit queda como artifact.
- La misma colección se abre en Postman (una interfaz gráfica, para cualquiera del equipo) y se corre en local contra `docker compose`. Solo cambia la variable `baseUrl`.
- No hace falta agregar un lenguaje nuevo al repositorio ni modificar el código de los servicios.

## Alternativas consideradas

Las alternativas del análisis estático, SAST, SCA, escaneo de imágenes y secretos están en los ADRs de la tabla de arriba. Acá van las de las tres categorías que no tenían su propio ADR.

### Gestión de repositorios

| Opción | A favor | En contra |
| --- | --- | --- |
| **GitHub (elegida)** | Ahí está el repositorio original; ruleset, Environments y SonarQube Cloud sin costo con el repo público; tablero, PRs y pipeline en el mismo lugar; lo usamos en los labs | El pipeline y el tablero quedan atados a una plataforma |
| GitLab | Repositorio, CI/CD, registry y tablero integrados en un mismo producto | Había que migrar el repositorio y el equipo no lo había usado en el curso |
| Bitbucket | Se integra con Jira | Habría que migrar; nuestro tablero no es Jira ([ADR-0002](ADR-0002-kanban-en-github-projects.md)); no lo usamos en el curso |

### CI/CD

| Opción | A favor | En contra |
| --- | --- | --- |
| **GitHub Actions (elegida)** | En el mismo repo y revisado por PR; checks exigibles en el ruleset; Environments con aprobación manual; workflows reutilizables; sin servidor propio; sin costo de minutos en repos públicos; lo practicamos en el lab T03 | Atado a GitHub; las actions de terceros son un riesgo (mitigado fijándolas por SHA, [ADR-0022](ADR-0022-seguridad-del-pipeline.md)) |
| GitLab CI/CD | Muy completo, con environments y aprobaciones | Solo tiene sentido con el repositorio en GitLab; habría que migrar o mantener un espejo |
| Jenkins | Muy flexible, con miles de plugins; se usa mucho en la industria | Hay que instalar, actualizar y proteger un servidor (y pagar una instancia que esté prendida); los plugins también son una superficie de ataque; demasiado trabajo de mantenimiento para 3 personas y 5 semanas |
| CircleCI | Rápido y simple de configurar | Un servicio y una cuenta más, con los secrets de AWS copiados fuera de GitHub; el plan gratuito tiene límites de uso; los checks se integran igual, pero no los Environments de GitHub |

### Testing

| Opción | A favor | En contra |
| --- | --- | --- |
| **Postman/Newman (elegida)** | Prueba el flujo de compra completo a través de los 5 servicios; misma colección en Postman, en local y en el pipeline; sin código nuevo en los servicios; reporte JUnit | No mide rendimiento; las corridas dejan datos de prueba en dev y test (reconocibles por el prefijo `postman-`) |
| REST-assured | Tests de API muy expresivos | Es una librería de Java: agrega un cuarto lenguaje y su build al repositorio |
| Pact (pruebas de contrato) | Detecta cuándo un servicio rompe lo que espera el otro, sin levantar todo el sistema | Hay que escribir contratos en cada servicio consumidor y proveedor, en tres lenguajes; mucho trabajo para "un par de tests" (letra 4.1) |
| Selenium | Prueba la interfaz como un usuario, en un navegador | Lento y frágil ante cambios de la interfaz; necesita un navegador en el runner; la UI de Tero no es lo que se está cambiando |
| k6, JMeter o Locust (carga) | Miden tiempo de respuesta y capacidad bajo carga | No validan que la compra funcione; con 1 tarea por servicio en Fargate Spot, los resultados en dev no dicen mucho de prod; generar carga contra la cuenta propia tiene costo |

## Consecuencias

- **Lo bueno:**
  - Cada categoría que pide el Plan de Trabajo tiene una herramienta integrada al pipeline, con un criterio que puede frenar un PR o una promoción.
  - Con dos herramientas (Semgrep y Trivy) se cubren SAST, SCA y escaneo de imágenes para los tres lenguajes, Terraform y Dockerfiles, en lugar de una herramienta por lenguaje.
  - Todo está en GitHub: el auditor puede seguir una tarea desde la tarjeta hasta el run que la desplegó.
- **Lo que aceptamos:**
  - **Dependencia de GitHub:** el pipeline, el tablero, los Environments y los checks dependen de la plataforma. Cambiar a GitLab implicaría reescribir los workflows y el tablero.
  - **Servicios externos:** SonarQube Cloud y el registro de reglas de Semgrep tienen que estar disponibles para que el pipeline pase. Si no responden, el job falla aunque el código esté bien, y se resuelve con un re-run ([ADR-0022](ADR-0022-seguridad-del-pipeline.md), [ADR-0028](ADR-0028-calidad-con-sonarqube-cloud.md)).
  - **Sin pruebas de carga:** no sabemos cuánto tráfico aguanta cada servicio. El dashboard muestra que con el uso de dev sobran recursos ([ADR-0037](ADR-0037-metricas-y-dashboard-de-cloudwatch.md)), pero eso no reemplaza una prueba de carga.
- **Qué haría cambiar esta decisión:**
  - Pasar el repositorio a privado: los Environments y el ruleset en una organización privada dependen del plan de GitHub, y los minutos de los runners pasan a contarse.
  - Tráfico real en prod: sumar una prueba de carga con k6 (scripts en JavaScript, corre con `docker run` como el resto) antes de promover a prod.
  - Un servicio que exponga una API pública para terceros: sumar pruebas de contrato (Pact).
- **Pendientes:** ninguno.

## Uso de IA

La comparación de alternativas y la redacción de este ADR se hicieron con apoyo de Claude (Anthropic), a partir de la letra, el Plan de Trabajo, la propuesta de plan del equipo y los ADRs enlazados. Se revisó que cada herramienta y cada justificación coincidan con lo que está en el repositorio y en el pipeline.
