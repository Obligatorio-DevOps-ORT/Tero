# ADR-0028: Calidad de código con SonarQube Cloud y el quality gate "Sonar way", sin cobertura

- **Estado:** Aceptada
- **Fecha:** 2026-12-01
- **Decisores:** @nicokuro (propuesta), acordado con @Mariocgf y @RominaRamon10
- **Tarea / PRs:** S2-06 (#22), PR #127

## Contexto

La letra (sección 4) pide integrar una herramienta de análisis de código estático **en el pipeline de CI** (4.2), definir **umbrales de calidad** que actúen como quality gate, por ejemplo "coverage mínimo, número máximo de code smells, etc." (4.3), y un informe con los hallazgos (4.4). Hay cuatro condiciones que pesan en la decisión:

- **Semgrep ya cubre la seguridad del código** ([ADR-0022](ADR-0022-seguridad-del-pipeline.md)), pero no mide calidad: *code smells*, duplicación ni deuda técnica.
- **Tero no tiene tests unitarios.** El testing que pide la letra (4.1) es funcional o de carga, y lo hacemos con Postman/Newman contra la API desplegada (S3-15/16). Esos tests no miden cobertura de código, así que cualquier mínimo de cobertura daría siempre 0%.
- **Los planes de SonarQube Cloud.** Los quality gates propios son de los planes pagos. La organización quedó en una prueba de 14 días del plan Team, que vence alrededor del 15/12. El plan gratis para proyectos open source exige una licencia que el repo no tiene.
- **La fecha de la defensa no está definida** y podría ser después del 15/12.

## Decisión

Usamos **SonarQube Cloud** (antes SonarCloud), con el análisis corriendo **desde el pipeline** y el quality gate por defecto, **"Sonar way"**, con la cobertura excluida del cálculo.

### 1. Organización y proyecto

- Organización `obligatorio-devops-ort`, proyecto `Obligatorio-DevOps-ORT_Tero`. Repo público.
- La app de SonarQube Cloud tiene acceso **solo al repo `Tero`**, no a toda la organización de GitHub, y el auto-import de repos está desactivado.
- **Análisis automático desactivado:** no puede convivir con el análisis desde el pipeline, y la letra pide la herramienta "en el pipeline de CI".

### 2. El job en el pipeline

Job **"Calidad de código (SonarQube Cloud)"**, en cada PR y en cada push a `main`:

- **`SonarSource/sonarqube-scan-action`**, la action oficial, **fijada a SHA** (v8.5.1). Detecta sola si es un PR o un push, y verifica la firma del scanner que descarga.
- **`-Dsonar.qualitygate.wait=true`:** el scanner espera el resultado del quality gate y **el job falla si el gate falla**. Sin esto, el job pasaría siempre en verde.
- **`fetch-depth: 0`:** Sonar usa el historial de git para saber qué líneas son nuevas, y el gate evalúa el código nuevo.
- **`actions/setup-python` con Python 3.12** (fijada a SHA, v7.1.0): para analizar las dependencias de cart, Sonar corre `pip install` con el Python del runner. Con la 3.14 que trae por defecto, `psycopg2-binary` y `pydantic-core` no tienen versión precompilada y el análisis de cart fallaba.
- El job **solo recibe `SONAR_TOKEN`**. No tiene acceso a las claves de AWS.

**Por qué una action y no `docker run`** (a diferencia de Gitleaks, Semgrep y Trivy): para asociar el análisis al PR, el scanner lee variables de GitHub Actions y el archivo del evento, que dentro de un contenedor no están. Además, la imagen corre con otro usuario y git rechaza la carpeta montada ("dubious ownership"). El criterio del ADR-0022 era que una action de terceros no viera los secrets de AWS, y eso se cumple: es un job aparte y la action está fijada a SHA.

### 3. Configuración (`sonar-project.properties`)

- `sonar.sources=.`, sin dependencias descargadas, código compilado ni imágenes (`node_modules`, `dist`, `.yarn`, `*.png`, `*.jpg`).
- `sonar.python.version=3.12`, la versión de cart.
- **`sonar.coverage.exclusions=**/*`:** ningún archivo cuenta para la cobertura, así que no hay "líneas a cubrir" y la condición de cobertura no se evalúa. El motivo está escrito en el mismo archivo.

### 4. El quality gate: "Sonar way" sin cobertura

"Sonar way" viene incluido en todos los planes, así que no depende de la prueba del plan Team. Evalúa el **código nuevo** de cada PR:

| Condición | Umbral | Estado |
| --- | --- | --- |
| Sin bugs nuevos | Reliability rating **A** | Activa |
| Sin vulnerabilidades nuevas | Security rating **A** | Activa |
| Deuda técnica limitada (*code smells*) | Maintainability rating **A** | Activa |
| Security hotspots revisados | **100%** | Activa |
| Duplicación | ≤ **3%** | Activa |
| Cobertura | ≥ 80% | **No aplica** (cobertura excluida) |

Es lo que pide la letra en 4.3: un máximo de *code smells* (rating A), y además bugs, vulnerabilidades y duplicación. La cobertura queda como dato informativo, justificada por la falta de tests unitarios.

### 5. Primer análisis y resolución de hallazgos

El primer análisis de `main` encontró **44 issues**:

| Hallazgos | Cantidad | Resolución |
| --- | --- | --- |
| Scripts de instalación habilitados (npm en ui y admin, Yarn en checkout) | 5 | **Arreglado:** `npm ci --ignore-scripts` y `enableScripts: false` |
| `X-Powered-By` de Express (ui y admin) | 2 | **Arreglado:** `app.disable('x-powered-by')` |
| pip sin `--only-binary` (cart) | 1 | **Arreglado:** `pip install --only-binary :all:` |
| `parseInt` / `isNaN` sin `Number.` (ui y admin) | 5 | **Arreglado** |
| Contexto nuevo en lugar del existente (catalog) | 1 | **Arreglado:** `context.WithTimeout(ctx, ...)` |
| Promesa sin manejar en el arranque (checkout) | 1 | **Arreglado:** `bootstrap().catch(...)` |
| URLs `http://` internas (ui) | 4 | **Excepción:** el tráfico entre servicios va sin cifrar, dentro de la red privada; en producción la URL se define por variable de entorno |
| Dependencias de cart sin lock | 1 | **Aceptado:** ya es un pendiente del [ADR-0025](ADR-0025-trivy-dependencias-e-imagenes.md) |
| Accesibilidad de formularios (ui y admin) | 24 | **Aceptado como deuda técnica:** no afecta la seguridad (SonarQube lo clasifica como confiabilidad); va al informe con su recomendación |

**15 arreglados y 29 aceptados**, cada aceptado con su comentario en SonarQube Cloud. Con los arreglos, el análisis del PR dio **0 issues nuevos** y el quality gate **PASSED**.

## Alternativas consideradas

| Opción | A favor | En contra |
| --- | --- | --- |
| **SonarQube Cloud desde el pipeline, "Sonar way" sin cobertura** | Mide calidad (no solo seguridad); el gate ya cubre bugs, vulnerabilidades, *code smells* y duplicación; no depende del plan | No mide cobertura; un servicio externo más |
| Análisis automático de SonarQube Cloud | Cero configuración | Corre por fuera del pipeline (la letra lo pide en el CI); no da cobertura ni un check controlado por nosotros |
| Quality gate propio con la prueba del plan Team | Umbrales a medida | La prueba vence ~15/12: si la defensa es después, el gate cambiaría solo y el pipeline fallaría |
| Plan gratis open source | Gate propio, permanente y gratis | Exige agregar una licencia al repo; Tero viene de un proyecto de terceros y es una decisión aparte |
| Umbrales controlados desde el pipeline (consultando la API de Sonar) | No depende del plan | Más código para mantener; "Sonar way" ya controla lo mismo |
| Escribir tests unitarios para cumplir un mínimo de cobertura | Cobertura real | No lo pide la letra (4.1 pide testing funcional o de carga) y no estaba planificado |
| Solo Semgrep, o linters por lenguaje (ESLint, etc.) | Ya integrado / más livianos | Semgrep no mide calidad ni duplicación; con linters habría un umbral por lenguaje |

## Consecuencias

**Lo bueno:**

- Ningún PR puede agregar bugs, vulnerabilidades o *code smells* nuevos, ni código duplicado por encima del 3%.
- Los hallazgos complementan a las otras herramientas: Semgrep daba 0 en seguridad y Sonar encontró 13, porque usan reglas distintas (por ejemplo, los scripts de instalación de npm). Esa comparación va al informe (S4-15).
- El gate no depende de ningún plan pago ni de fechas de prueba.

**Lo que aceptamos:**

- **No se mide la cobertura.** Si en el futuro se agregan tests unitarios, hay que sacar `sonar.coverage.exclusions` y generar el reporte de cobertura en el pipeline.
- **El gate evalúa solo el código nuevo.** La deuda existente (los 29 aceptados) no bloquea, pero el código nuevo tiene que cumplir. La deuda no crece.
- **`SONAR_TOKEN` es un token personal de @nicokuro.** Si se revoca o esa cuenta pierde acceso, el job falla hasta que alguien cargue otro.
- **Depende de que SonarQube Cloud esté disponible.** Si no responde, el job falla aunque el código esté bien; se resuelve con un re-run.
- **El análisis de dependencias de Sonar se superpone con Trivy** y usa otro criterio (todas las severidades, dependencias de desarrollo incluidas). El umbral que manda es el de Trivy ([ADR-0025](ADR-0025-trivy-dependencias-e-imagenes.md)); lo de Sonar queda como dato para el informe.

**Qué haría cambiar esta decisión:** que el docente exija cobertura mínima (habría que escribir tests unitarios), que se adopte una licencia open source (se podría pasar al plan OSS y armar un gate propio), o que "Sonar way" cambie sus condiciones.

## Pendientes

- ~~Después del merge del #127: sumar "Calidad de código (SonarQube Cloud)" a los checks obligatorios del ruleset.~~ Hecho: es uno de los checks obligatorios de `proteccion-main`.
- ~~Informe de análisis estático (S4-15) y registro de hallazgos (S4-16), con la deuda de accesibilidad y su recomendación.~~ Hecho en #138 ([`docs/informe-analisis-estatico.md`](../informe-analisis-estatico.md)) y #137 ([`docs/registro-de-hallazgos.md`](../registro-de-hallazgos.md)).

## Mejoras futuras (no se hicieron)

- Reemplazar el token personal de SonarQube por uno de la organización.

## Uso de IA

El análisis de opciones, la revisión de los hallazgos contra el código y la redacción de este ADR se hicieron con apoyo de Claude (Anthropic). La decisión la tomó CI/CD y se acordó con el grupo. Cada arreglo se probó en local (build de la imagen, arranque del servicio y prueba funcional en la tienda y el admin) y el quality gate se verificó en el análisis del PR.
