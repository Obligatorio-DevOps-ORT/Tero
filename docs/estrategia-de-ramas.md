# Estrategia de ramas

Diagrama del modelo de ramas de Tero (letra, sección 9.2: "Estrategia de Git (branching model) adoptada"). La decisión y sus alternativas están en [ADR-0003](adr/ADR-0003-github-flow-y-proteccion-de-main.md). Estado al 06/12/2026.

Usamos **GitHub Flow**: una sola rama de larga vida (`main`) y una rama corta por tarea del tablero, que entra a `main` solo con un PR aprobado y con los checks del CI en verde.

## 1. Forma de las ramas (ejemplo real del repositorio)

Cinco PRs de los tres integrantes, con los nombres de rama y los commits reales (mensajes resumidos), en el orden en que entraron a `main`. El #119 muestra qué pasa cuando `main` avanza mientras una rama está abierta: mientras se trabajaba en los logs entraron el #115 (Trivy) y el #117 (`Terraform plan`, que además pasó a ser un check obligatorio), así que se trajo `main` a la rama dos veces antes del merge. Lo mismo hizo el #117 con el #115.

```mermaid
gitGraph
    commit id: "Tero original"
    branch fix/quitar-puertos-db-redis
    checkout fix/quitar-puertos-db-redis
    commit id: "fix: quita puertos de Postgres y Redis"
    checkout main
    merge fix/quitar-puertos-db-redis id: "PR #90 (S1-10)"
    branch feature/s2-11-ecr
    checkout feature/s2-11-ecr
    commit id: "feat(infra): repositorios ECR"
    commit id: "chore(infra): backend en la cuenta nueva"
    checkout main
    merge feature/s2-11-ecr id: "PR #102 (S2-11)"
    branch feature/s2-08-trivy-fs
    checkout feature/s2-08-trivy-fs
    commit id: "ci: escaneo de dependencias con Trivy"
    commit id: "fix: dependencias vulnerables"
    checkout main
    branch feature/s4-18-terraform-plan
    checkout feature/s4-18-terraform-plan
    commit id: "ci: terraform plan por ambiente"
    checkout main
    branch feat/s3-13-logs-json
    checkout feat/s3-13-logs-json
    commit id: "feat: logs JSON en catalog y orders"
    checkout main
    merge feature/s2-08-trivy-fs id: "PR #115 (S2-08)"
    checkout feature/s4-18-terraform-plan
    merge main id: "trae main (#115) a S4-18"
    commit id: "ci: el plan espera a fmt y validate"
    checkout feat/s3-13-logs-json
    commit id: "feat: logs JSON en cart, ui, admin y checkout"
    merge main id: "trae main (#115) a S3-13"
    commit id: "docs: ADR-0023"
    checkout main
    merge feature/s4-18-terraform-plan id: "PR #117 (S4-18)"
    checkout feat/s3-13-logs-json
    merge main id: "trae main (#117)"
    commit id: "fix: ajustes de la revisión"
    checkout main
    merge feat/s3-13-logs-json id: "PR #119 (S3-13)"
```

## 2. Recorrido de un cambio, de la rama a producción

```mermaid
flowchart TD
    A(["Tarjeta en En curso"]) --> B["Rama desde main actualizado<br/>tipo/sNN-descripcion<br/>(ej.: feature/s2-11-ecr)"]
    B --> C["Commits<br/>tipo: descripción"]
    C --> D["Push y PR hacia main<br/>plantilla + Closes #N<br/>revisores: los otros dos"]
    D --> E{"Checks obligatorios<br/>del ruleset en verde?"}
    E -- No --> C
    E -- Sí --> F{"Revisión de alguien<br/>de otra área"}
    F -- "Pide cambios" --> C
    F -- Aprueba --> G["El autor mergea<br/>y borra la rama"]
    G --> H["Push a main:<br/>imágenes en ECR con el SHA"]
    H --> I["dev<br/>apply + Newman"]
    I --> J["test<br/>misma imagen + Newman"]
    J --> K{"Aprobación manual<br/>(otra persona)"}
    K -- Aprueba --> L["prod<br/>misma imagen + prueba de humo"]

    classDef rama fill:#fff7e0,stroke:#b7791f,color:#1a1a1a
    classDef control fill:#fde8e8,stroke:#c0392b,color:#1a1a1a
    classDef despliegue fill:#e8f1fd,stroke:#2563eb,color:#1a1a1a
    class B,C,D rama
    class E,F,K control
    class H,I,J,L despliegue
```

Un push que cambia lo que modifica el PR descarta las aprobaciones anteriores, así que después de corregir hay que volver a pedir la revisión. Traer `main` a la rama sin cambiar el diff del PR no las descarta (pasó en el #157).

## 3. Reglas

| Regla | Cómo se cumple |
| --- | --- |
| Nada entra a `main` sin PR | Ruleset `proteccion-main`, sin bypass ni para los Owners; no se permite borrar `main` ni hacer *force push* |
| Al menos 1 aprobación de alguien distinto al autor, de otra área | Ruleset + acuerdo del equipo (ADR-0003) |
| CI en verde | 15 checks obligatorios del ruleset (verificados el 06/12/2026): Gitleaks, Semgrep, SonarQube Cloud, Trivy (dependencias), el build de los 6 servicios (incluye el escaneo de la imagen con Trivy), Terraform fmt/validate y los 4 `Terraform plan` (dev, test, prod y global) |
| Ramas cortas, una por tarea | `tipo/sNN-descripcion-corta` (con el código de la tarea; las primeras ramas, como la del #90, no lo tienen), con los prefijos `feature/`, `fix/`, `docs/`, `ci/` y `chore/`; el PR lleva `Closes #N` para cerrar la tarjeta. El prefijo es el tipo del commit, salvo en las funcionalidades: la rama usa `feature/` y el commit sigue siendo `feat: …` (acordado por el equipo el 06/12/2026, ADR-0003: ya lo usaban 33 de las 42 ramas de funcionalidad). Las 9 ramas `feat/…` del historial (como `feat/s3-13-logs-json`) son anteriores al acuerdo y quedan como están |
| El autor mergea | Después de la aprobación, y borra la rama |

## 4. Por qué no hay una rama por ambiente

En GitFlow o GitLab Flow, cada ambiente suele tener su rama (`develop`, `release/*`, `pre-prod`). Acá no hace falta: la promoción la hace el pipeline con la **misma imagen** (tag = SHA del commit), de dev a test y, con aprobación, a prod ([ADR-0039](adr/ADR-0039-promocion-a-test-y-prod.md)). Así, lo que llega a prod es exactamente lo que se probó en dev y en test, sin volver a construir ni a mergear.

Volver atrás también sigue este flujo: el merge se revierte en una rama nueva (botón **Revert** del PR, o `git revert -m 1 <sha-del-merge>`), que entra por PR y el pipeline despliega como cualquier cambio. Los pasos de la promoción y del revert están en el [README, 4.1 y 4.7](../README.md#41-cómo-se-despliega-automático).

## Uso de IA

El borrador de los diagramas se armó con apoyo de Claude (Anthropic), a partir de ADR-0003 y del historial de PRs. Los nombres de rama y los PRs del ejemplo son reales; el equipo revisó el resultado.
