# ADR-0039: Promoción de la misma imagen de dev a test y a prod, con un workflow reutilizable y aprobación manual en prod

- **Estado:** Aceptada
- **Fecha:** 2026-12-05
- **Decisores:** @nicokuro (propuesta), revisado por el equipo en el PR
- **Tarea / PRs:** S4-03 (#55) y S4-04 (#56). Usa los environments de S4-02 y los ambientes del [ADR-0038](ADR-0038-ambientes-test-y-prod.md). Cierra el pendiente del [ADR-0034](ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md)

## Contexto

- **Hasta ahora cada merge a `main` llegaba solo a dev** ([ADR-0034](ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md)): `terraform apply` con la imagen del commit, verificación de que cada service corre esa imagen y la colección de Newman contra el ALB. La letra pide promover entre ambientes con un gate antes de producción.
- **Test y prod ya existen** y están listos para recibir services: NAT, RDS, Redis, el secreto de admin cargado e `init-db` corrido ([ADR-0038](ADR-0038-ambientes-test-y-prod.md)).
- **Los environments de GitHub ya estaban configurados** (S4-02): `dev` y `test` solo aceptan `main`; `prod` además exige la aprobación de un integrante (Mariocgf, RominaRamon10 o nicokuro), con *Prevent self-review* y sin *bypass* para administradores.
- **Dos observaciones de la revisión del #146** (@RominaRamon10): los tests corrían en un job aparte, fuera del `concurrency` del despliegue, así que otro merge podía aplicar una versión nueva entre el `apply` y los tests; y Newman no tenía límite de tiempo.
- **El ADR-0038 dejaba un riesgo abierto:** mientras prod hiberna (07/12 a 15/12), un merge a `main` lo despertaría si el pipeline promueve solo. Se resolvía con un acuerdo del equipo de no mergear.

## Decisión

1. **Se promueve la misma imagen, sin reconstruir.** Los tres ambientes aplican con `-var image_tag=$GITHUB_SHA`: el tag es el SHA del commit ([ADR-0019](ADR-0019-imagenes-etiquetadas-con-sha.md)) y ECR no deja pisarlo, así que test y prod reciben exactamente la imagen que se probó en dev.
2. **En cadena: dev → test → prod.** Los jobs `deploy-dev`, `deploy-test` y `deploy-prod` de `ci.yml` dependen uno del otro (`needs`). Si un ambiente falla (el `apply`, la verificación o los tests), los siguientes no corren. `deploy-dev` conserva las condiciones de antes: solo en push a `main` y después de todos los gates y builds.
3. **Un workflow reutilizable para los tres ambientes** (`.github/workflows/desplegar.yml`, `on: workflow_call`). Recibe `ambiente` (workspace de Terraform, `envs/<ambiente>.tfvars`, environment de GitHub y grupo de `concurrency`) y `tests`. Los pasos son los del despliegue a dev del ADR-0034, sin cambios: `apply`, URL del ALB y verificación de la imagen de cada service. Recibe solo los dos secrets de AWS, pasados uno por uno: con `secrets: inherit` recibiría todos los del repo (el token de SonarQube incluido), y Semgrep lo bloquea (`secrets-inherit`).
4. **Los tests corren dentro del mismo job que el despliegue**, con `timeout-minutes: 10`. El `concurrency` (`terraform-<ambiente>`, sin cancelar el que está corriendo) cubre el `apply` y los tests juntos: nadie despliega otra versión en el medio, y lo que se promueve es lo que se probó.
5. **Prod pide aprobación antes de empezar.** El job usa `environment: prod`: GitHub lo deja esperando hasta que otro integrante lo aprueba en el run. Quien mergeó no puede aprobarse a sí mismo. Sin aprobación no se aplica nada en prod.
6. **Qué se prueba en cada ambiente:**

   | Ambiente | Tests | Por qué |
   | --- | --- | --- |
   | dev | Colección completa de Newman (`tests: completos`), reporte `reporte-newman-dev` | Flujo de compra completo contra el ALB |
   | test | Ídem, reporte `reporte-newman-test` | La misma imagen en un ambiente separado, con su propia base |
   | prod | Prueba de humo (`tests: humo`): `GET /` y `GET /api/catalog/products` con reintentos | La colección crea carritos y órdenes de prueba; en prod no se quieren datos falsos |

## Alternativas consideradas

**Cómo escribir los tres despliegues**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Workflow reutilizable (elegida)** | Una sola receta: es imposible que dev y prod se desplieguen distinto sin querer, y cada arreglo se hace una vez | En el run, el nombre del job sale doble ("Promoción a test / Desplegar y probar"). Un archivo más |
| Tres jobs copiados en `ci.yml` | Todo en un archivo | Unas 300 líneas casi iguales; un arreglo hay que repetirlo tres veces |
| Matrix con los tres ambientes | Un solo job | Una matrix corre en paralelo: no sirve para una cadena donde cada ambiente espera al anterior |
| Composite action | Reutiliza los pasos | No puede declarar `environment` ni `concurrency`, que son justo lo que cambia por ambiente |

**Dónde corren los tests**

| Opción | A favor | En contra |
| --- | --- | --- |
| **En el job del despliegue (elegida)** | Quedan dentro del `concurrency`: se prueba lo que se desplegó | Si los tests fallan hay que volver a correr todo el job, `apply` incluido (un `apply` sin cambios tarda 1 a 2 minutos) |
| Job aparte, como antes | Se pueden re-correr solos | Otro merge puede aplicar entre el despliegue y los tests (observación del #146) |
| `concurrency` en todo el workflow | Serializa todo | También frenaría los PRs, que no despliegan |

**Gate antes de prod**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Aprobación del environment `prod` (elegida)** | Control humano registrado en el run (quién aprobó y cuándo). Ya estaba configurado (S4-02) | Cada merge deja un run esperando hasta que alguien lo aprueba o lo rechaza |
| Promoción automática | Sin intervención | Nada frena una versión que pasó los tests pero no se quiere en prod; despertaría prod mientras hiberna |
| Workflow manual (`workflow_dispatch`) para prod | Se elige el SHA | Se puede promover un SHA que no pasó por test; se separa de la cadena |

## Consecuencias

- **Lo bueno:**
  - cada merge a `main` llega a test sin intervención, y a prod con la aprobación de otro integrante, siempre con la imagen que pasó por dev y por test;
  - los tests prueban la versión que quedó desplegada, sin carreras con otros merges;
  - prod queda protegido por el pipeline: mientras hiberna, un merge deja la promoción a prod esperando y nadie la aprueba. Dev y test siguen dependiendo del acuerdo de no mergear entre el 07/12 y el 16/12 ([ADR-0038](ADR-0038-ambientes-test-y-prod.md)).
- **Lo que aceptamos:**
  - **un run por merge queda esperando la aprobación de prod.** Si no se aprueba, se rechaza desde el run (*Review deployments* → *Reject*). Si quedaran varios esperando, se aprueba siempre el más reciente: aprobar uno viejo desplegaría una versión anterior;
  - **un run de prod que espera mucho puede apuntar a una imagen que ya no existe:** ECR conserva las 10 últimas imágenes de cada servicio ([ADR-0013](ADR-0013-configuracion-repositorios-ecr.md)). Si se aprueba tarde, después de 10 merges, las tasks no arrancan, el circuit breaker vuelve a la versión anterior y el job falla. Por eso se aprueba el run más reciente;
  - **la promoción tarda más:** cada ambiente hace su `apply` y espera `services-stable`. Un merge pasa por dev y test en serie;
  - **test también acumula datos de prueba** de Newman, igual que dev (prefijo `postman-` y "Prueba Postman");
  - **la prueba de humo de prod no recorre el flujo de compra:** confirma que la tienda y el catálogo responden a través del ALB y que los 6 services corren la imagen nueva. El flujo completo ya se probó en test con la misma imagen;
  - **este cambio no se prueba en el PR:** los despliegues solo corren en `main`. La primera prueba real es el run del merge de este PR.
- **Qué haría cambiar esta decisión:** que los runs esperando aprobación molesten más de lo que protegen (se pasaría a promover a prod con `workflow_dispatch` desde el último SHA que pasó test), o que un test de prod sin datos falsos sea posible (un cliente de prueba que se borre solo).
- **Pendientes:**
  - ~~verificar el primer run completo después del merge: dev y test con Newman en verde, y la aprobación y la prueba de humo en prod;~~ Hecho en el run CI #177; evidencia en [`docs/promocion/`](../promocion/) (#161);
  - mientras prod hiberna (07/12 a 15/12), rechazar las promociones a prod que queden esperando.

## Uso de IA

El diseño de la cadena, el workflow reutilizable y la redacción de este ADR se hicieron con apoyo de Claude (Anthropic). La decisión la tomó CI/CD (@nicokuro) y la revisa el equipo en el PR.
