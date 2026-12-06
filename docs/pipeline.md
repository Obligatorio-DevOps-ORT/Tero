# Pipeline de CI/CD

Diagrama del pipeline de Tero (`.github/workflows/ci.yml`) con sus etapas de seguridad (letra, secciones 2, 4, 5 y 7). Estado al 05/12/2026.

El pipeline corre en dos momentos:

- **En cada PR hacia `main`:** los gates de seguridad y calidad, los 6 builds con su escaneo de imagen y el `terraform plan` de cada ambiente. Son checks obligatorios del ruleset `proteccion-main`: si uno falla, el PR no se puede mergear.
- **En cada push a `main` (un merge):** lo mismo salvo el `terraform plan`, y además se publican las imágenes en ECR y la misma imagen se promueve por los tres ambientes: dev y test con los tests funcionales, y prod con la aprobación de otro integrante y una prueba de humo ([ADR-0039](adr/ADR-0039-promocion-a-test-y-prod.md)).

```mermaid
flowchart LR
    TRIG(["PR hacia main<br/>o push a main"])

    subgraph GATES["Gates de seguridad y calidad"]
        direction TB
        GL["Gitleaks<br/>secretos en todo el historial"]
        SG["Semgrep<br/>análisis estático (SAST)"]
        SQ["SonarQube Cloud<br/>quality gate"]
        TV["Trivy fs<br/>dependencias vulnerables"]
    end

    subgraph BUILD["Build × 6 servicios"]
        direction TB
        DB["docker build"] --> TI["Trivy image<br/>escaneo de la imagen"]
        TI --> ECR["Publicar en ECR<br/>tag = SHA del commit<br/><i>solo en main</i>"]
    end

    subgraph IAC["Infraestructura como código"]
        direction TB
        TF["Terraform<br/>fmt y validate"] --> TP["Terraform plan<br/>global, dev, test, prod<br/><i>solo en PRs</i>"]
    end

    DEV["Despliegue a dev<br/>terraform apply con la imagen<br/>+ verificación de cada service<br/>+ Newman: flujo de compra"]
    TEST["Promoción a test<br/>misma imagen<br/>+ verificación + Newman"]
    APR{{"Aprobación de<br/>otro integrante<br/>(environment prod)"}}
    PROD["Promoción a prod<br/>misma imagen<br/>+ verificación + prueba de humo"]

    TRIG --> GATES
    TRIG --> BUILD
    TRIG --> IAC

    GATES -- "solo en main" --> DEV
    BUILD -- "solo en main" --> DEV
    IAC -- "solo en main" --> DEV
    DEV --> TEST
    TEST --> APR
    APR --> PROD

    classDef seguridad fill:#fde8e8,stroke:#c0392b,color:#1a1a1a
    classDef despliegue fill:#e8f1fd,stroke:#2563eb,color:#1a1a1a
    classDef aprobacion fill:#e9f7ef,stroke:#1e8449,color:#1a1a1a
    classDef disparador fill:#fff7e0,stroke:#b7791f,color:#1a1a1a

    class GL,SG,SQ,TV,TI seguridad
    class DEV,TEST,PROD despliegue
    class APR aprobacion
    class TRIG disparador
```

En rojo, las etapas de seguridad; en azul, el despliegue y los tests de cada ambiente; en verde, la aprobación manual antes de prod. Los tres despliegues usan el mismo workflow reutilizable (`.github/workflows/desplegar.yml`), y si uno falla la promoción se corta ahí.

## Etapas

| Etapa | Qué frena | Cuándo corre | Decisión |
| --- | --- | --- | --- |
| **Gitleaks** | Cualquier secreto en el historial de git (reglas por defecto y la regla propia `password-en-config`) | PR y `main` | [ADR-0022](adr/ADR-0022-seguridad-del-pipeline.md), [ADR-0029](adr/ADR-0029-secretos-del-historial-de-git.md) |
| **Semgrep** | Cualquier hallazgo de seguridad en el código, Terraform y Dockerfiles | PR y `main` | [ADR-0022](adr/ADR-0022-seguridad-del-pipeline.md) |
| **SonarQube Cloud** | Código nuevo con bugs, vulnerabilidades, *code smells* o duplicación sobre los umbrales | PR y `main` | [ADR-0028](adr/ADR-0028-calidad-con-sonarqube-cloud.md) |
| **Trivy fs** | Dependencias con vulnerabilidades HIGH o CRITICAL con parche | PR y `main` | [ADR-0025](adr/ADR-0025-trivy-dependencias-e-imagenes.md) |
| **Build y Trivy image** | Una imagen que no compila o que trae vulnerabilidades HIGH o CRITICAL con parche. Si falla, la imagen **no se publica** | PR y `main` | [ADR-0020](adr/ADR-0020-imagenes-multi-stage-minimas-no-root.md), [ADR-0025](adr/ADR-0025-trivy-dependencias-e-imagenes.md) |
| **Publicar en ECR** | — (publica la imagen escaneada, con el SHA del commit como tag). El build corre en paralelo con los gates, así que en `main` la imagen se publica aunque un gate falle en esa corrida; lo que no corre es el despliegue. Para evitarlo habría que agregar `needs` al build, a costo de un pipeline más lento | Solo `main` | [ADR-0019](adr/ADR-0019-imagenes-etiquetadas-con-sha.md) |
| **Terraform fmt, validate y plan** | Terraform mal formateado o inválido; el plan muestra en el PR qué cambia en cada ambiente | fmt y validate en PR y `main`; plan solo en PR | [ADR-0034](adr/ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md) |
| **Despliegue a dev** | Arranca solo si pasaron todos los gates y los builds. Falla si algún service no queda corriendo la imagen nueva (rollback del circuit breaker) o si falla el flujo de compra en Newman (catálogo, carrito, checkout y orden), que corre en el mismo job | Solo `main` | [ADR-0034](adr/ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md), [ADR-0039](adr/ADR-0039-promocion-a-test-y-prod.md) |
| **Promoción a test** | La misma imagen, solo si dev pasó. Mismas verificaciones y la misma colección de Newman | Solo `main`, después de dev | [ADR-0039](adr/ADR-0039-promocion-a-test-y-prod.md) |
| **Promoción a prod** | Espera la aprobación de otro integrante (environment `prod`, sin auto-aprobación). La misma imagen, solo si test pasó; verificación de cada service y prueba de humo (la tienda y el catálogo responden), sin crear datos de prueba | Solo `main`, después de test | [ADR-0039](adr/ADR-0039-promocion-a-test-y-prod.md) |

## Cómo se protege el pipeline

- **Actions de terceros fijadas a SHA** y herramientas con `docker run` de imágenes oficiales: Gitleaks, Semgrep y Trivy fijadas a versión, y Newman por digest ([ADR-0022](adr/ADR-0022-seguridad-del-pipeline.md)). Pasar todas a digest está pendiente ([ADR-0020](adr/ADR-0020-imagenes-multi-stage-minimas-no-root.md)).
- **Las credenciales de AWS solo las ven** los jobs que las necesitan: la publicación en ECR, el `terraform plan` y el despliegue. Los gates no tienen acceso ([ADR-0015](adr/ADR-0015-credenciales-aws-ci.md)).
- **`permissions: contents: read`** para todo el workflow.
- **Environments de GitHub:** `dev` y `test` solo aceptan `main`; `prod` además exige la aprobación de otro integrante, sin auto-aprobación ni *bypass* de administradores (S4-02).
- **Un solo `terraform apply` a la vez** sobre el estado de cada ambiente (`concurrency`), con los tests dentro del mismo job: se prueba lo que quedó desplegado.

## Promoción y rollback

- **Evidencia de la primera promoción** de dev a test y prod (run #177, con la aprobación y la prueba de humo): [`docs/promocion/`](promocion/README.md).
- **Volver a una versión anterior:** un workflow aparte, `.github/workflows/rollback.yml`, que se dispara a mano con el ambiente y el SHA, valida que las imágenes sigan en ECR y redespliega esa versión con el mismo `desplegar.yml` ([`docs/rollback.md`](rollback.md), [ADR-0041](adr/ADR-0041-rollback-con-un-workflow-manual.md)).

El detalle de los hallazgos de cada herramienta y sus resoluciones está en el [registro de hallazgos](registro-de-hallazgos.md).
