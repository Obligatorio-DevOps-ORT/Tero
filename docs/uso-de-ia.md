# Uso de inteligencia artificial

La letra del obligatorio pide citar qué herramientas de IA generativa se usaron y en qué contexto (sección "Condiciones → Inteligencia Artificial Generativa"). Este documento reúne ese registro para todo el equipo.

**Criterio del equipo:** la IA se usó como apoyo para aprender, comparar alternativas, escribir código y documentación, y diagnosticar errores. Las decisiones se tomaron en equipo (quedan registradas en los ADRs y en los PRs), todo lo generado se revisó y se probó antes de subirlo, y cada integrante es responsable de entender y poder defender lo que entregó.

Este archivo es el resumen general. El detalle de cada decisión está en la sección "Uso de IA" de cada ADR de [`docs/adr/`](https://github.com/Obligatorio-DevOps-ORT/Tero/tree/main/docs/adr), y el índice de ADRs aclara que se redactaron con apoyo de Claude y los revisó el equipo.

## 1. Herramientas utilizadas

| Herramienta | Quién la usó | Para qué, en general |
| --- | --- | --- |
| Claude (Anthropic), en claude.ai | Romina Ramon | Planificación, explicación de conceptos y comparación de alternativas, apoyo en el código, diagnóstico de errores y redacción de la documentación |
| Claude (Anthropic) _(confirmar; sumar otras herramientas si se usaron)_ | Mario (Mariocgf) | _(completar)_ |
| Claude (Anthropic) _(confirmar; sumar otras herramientas si se usaron)_ | Nicolás (nicokuro) | _(completar)_ |

## 2. Contexto de uso por integrante

### 2.1 Romina Ramon — Contenedores, observabilidad y documentación

| Contexto de uso | Dónde | Qué hizo la IA | Qué hice yo y cómo lo verifiqué |
| --- | --- | --- | --- |
| Planificación | Propuesta de plan, lista de tareas del tablero ([S1-04](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/4)) | Ayudó a ordenar las tareas por semana y prioridad, y a contrastarlas con el Plan de Trabajo del docente | La metodología, el reparto de áreas y las prioridades se acordaron en equipo ([ADR-0002](https://github.com/Obligatorio-DevOps-ORT/Tero/blob/main/docs/adr/ADR-0002-kanban-en-github-projects.md)). Cargué las tareas en GitHub Projects con scripts de `gh` que revisé y probé |
| Explicación de conceptos y comparación de alternativas | Dockerfiles ([S2-01](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/99) a [S2-05](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/108)), nombres de los log groups ([S3-12](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/121)), destino de las alertas ([S4-08](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/136)) | Explicó buenas prácticas (multi-stage, imagen base mínima, usuario no-root) y comparó opciones con sus ventajas y desventajas | La opción la elegí yo o el equipo, y quedó justificada en el ADR ([ADR-0020](https://github.com/Obligatorio-DevOps-ORT/Tero/blob/main/docs/adr/ADR-0020-imagenes-multi-stage-minimas-no-root.md), [ADR-0024](https://github.com/Obligatorio-DevOps-ORT/Tero/blob/main/docs/adr/ADR-0024-logs-en-cloudwatch.md), [ADR-0031](https://github.com/Obligatorio-DevOps-ORT/Tero/blob/main/docs/adr/ADR-0031-lambda-de-alertas-a-discord.md)). Probé cada imagen con `docker compose`: usuario con `docker inspect`, tamaño antes y después, compra completa en la tienda y el admin |
| Generación de código | Logs en JSON de los 6 servicios ([S3-13](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/119)), módulo de log groups ([S3-12](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/121)), Lambda de alertas y sus pruebas ([S4-08](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/136)), módulos de alarmas ([S4-07](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/143)) y dashboard ([S4-05/S4-06](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/153)) | Propuso el código a partir de lo que definimos (esquema de campos de los logs, métricas y umbrales de las alarmas, filas del dashboard) | Revisé y adapté el código, y lo probé: logs con `docker compose` en los 6 servicios (pedido completo, errores 404/500, arranques fallidos y que la contraseña del admin no aparezca); la Lambda con la imagen oficial de AWS y el webhook real; el CI en verde (Semgrep, Trivy, `terraform plan`); y las alarmas disparadas en dev, con los avisos en Discord ([S5-02](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/72)). Los cambios de la revisión de los compañeros también los probé antes de mergear |
| Corrección de errores | Build de checkout (`YN0028` de Yarn 4), `nosemgrep` que no se aplicaba, huella de Windows en `.terraform.lock.hcl`, errores de red con un servicio detenido | Ayudó a interpretar mensajes de error y a proponer causas posibles | Reproduje cada error, apliqué la corrección y comprobé el resultado en local y en el CI |
| Redacción de documentación y estilo | ADRs de mi área, README ([S2-20](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/124), [S5-03](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/157)), procedimientos de alarmas ([S4-13](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/151)), diagrama de ramas ([S3-18](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/160)), descripciones de PR | Ayudó a redactar y ordenar las secciones, y a corregir el estilo | El contenido técnico sale de lo que hicimos y probamos. Seguí el README desde un clon limpio de punta a punta, contrasté los procedimientos con el código de `main` y verifiqué en CloudShell los comandos de "4.2 Ver el ambiente" |
| Apoyo en revisiones de PR | PRs de compañeros (por ejemplo [#112](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/112), [#115](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/115), [#142](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/142), [#155](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/155)) | Ayudó a entender cambios de otras áreas y a preparar preguntas para la revisión | Las pruebas las corrí yo (Semgrep y Trivy en local, `git ls-remote` para los SHA de las actions, Newman), y los comentarios de revisión los escribí a partir de esos resultados |

### 2.2 Mario (Mariocgf) — Infraestructura

_(Completar con el mismo formato de la tabla anterior.)_

### 2.3 Nicolás (nicokuro) — CI/CD

_(Completar con el mismo formato de la tabla anterior.)_

## 3. Cómo verificamos el contenido generado

- **Probar antes de subir:** ningún cambio entró a `main` sin probarse en local o en dev, y sin pasar el pipeline (Gitleaks, Semgrep, SonarQube, Trivy, Terraform y Newman).
- **Revisión entre integrantes:** todo PR lo aprobó alguien de otra área (ruleset `proteccion-main`), así que lo hecho con apoyo de IA pasó por una segunda mirada humana.
- **Contrastar con la fuente oficial:** versiones, nombres de recursos y opciones se verificaron en la documentación oficial de cada herramienta o directamente en el sistema (por ejemplo, los SHA de las actions con `git ls-remote` contra los tags oficiales).
- **Las decisiones son del equipo:** las alternativas que sugirió la IA se discutieron, y la elegida se registró con su justificación en un ADR.

## 4. Riesgos que tuvimos en cuenta

- **Alucinaciones:** la IA puede inventar opciones, versiones o comandos que no existen. Por eso todo comando se ejecutó y todo dato se verificó antes de documentarlo.
- **Privacidad y secretos:** no se compartieron con la herramienta contraseñas, claves de AWS ni la URL del webhook de Discord.
- **Comprensión propia:** usamos la IA para entender, no para reemplazar el razonamiento.
