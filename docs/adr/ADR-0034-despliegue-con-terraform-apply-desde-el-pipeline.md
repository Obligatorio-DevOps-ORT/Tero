# ADR-0034: Despliegue a dev con `terraform apply` desde el pipeline y la imagen del commit

- **Estado:** Aceptada
- **Fecha:** 2026-12-03
- **Decisores:** @nicokuro (propuesta), acordado con @Mariocgf
- **Tarea / PRs:** S3-09 (#43) y S3-19 (#95), PR #142. Tests funcionales: S3-16 (#50). Cierra el pendiente del [ADR-0033](ADR-0033-servicios-ecs-con-service-connect.md)

## Contexto

- Desde el [ADR-0033](ADR-0033-servicios-ecs-con-service-connect.md), Terraform define la imagen de cada service de ECS con la variable `image_tag`, que es el SHA de un commit en `main` ([ADR-0019](ADR-0019-imagenes-etiquetadas-con-sha.md)). Sin `image_tag`, el `count` de los services da 0: no se crean y, si ya existían, **se borran**.
- El ADR-0033 dejó pendiente quién define la imagen cuando el pipeline despliega (S3-09). Si Terraform y el pipeline la cambian cada uno por su lado, un `apply` posterior vuelve a la imagen vieja.
- El pipeline ya publica en ECR las 6 imágenes de cada push a `main`, con el SHA como tag, después de pasar Trivy. Las credenciales de `tero-ci` ya están en GitHub Secrets ([ADR-0015](ADR-0015-credenciales-aws-ci.md)) y el environment `dev` acepta solo `main` (S4-02).
- Los services corren en subredes privadas. Para bajar la imagen de ECR, leer los secretos y escribir los logs necesitan salida a internet por el NAT ([ADR-0010](ADR-0010-salida-internet-subredes-privadas.md)), que en dev estaba apagado para ahorrar.

## Decisión

**La imagen la define Terraform, y el pipeline le pasa el tag.** En cada push a `main`, el job **"Despliegue a dev"** aplica la infraestructura de dev con la imagen del commit que se acaba de publicar.

### 1. El job

- Corre solo en push a `main` y espera a todos los gates (Gitleaks, Semgrep, SonarQube Cloud, Trivy) y a los 6 builds (`needs`). Si algo falla, no se despliega, y cuando arranca, las imágenes ya están en ECR.
- `environment: dev`, que solo acepta `main` y deja el registro de cada despliegue en GitHub.
- `concurrency: terraform-dev`, sin cancelar: si llegan dos merges seguidos, el segundo espera a que termine el primero. Nunca corren dos `apply` sobre el estado de dev a la vez.
- Pasos:
  ```
  terraform init
  terraform workspace select dev
  terraform apply -auto-approve -var-file=envs/dev.tfvars -var image_tag=<SHA del commit>
  aws ecs wait services-stable --cluster <cluster> --services <service>
  ```
- El último paso espera hasta 10 minutos a que todos los services del cluster queden estables, y después **verifica que cada uno corra la imagen de este commit**. `services-stable` solo no alcanza: si la imagen nueva no arranca, el circuit breaker vuelve a la anterior ([ADR-0033](ADR-0033-servicios-ecs-con-service-connect.md)) y el service queda "estable" con la versión vieja. En ese caso el job falla y marca qué service hizo rollback. (Señalado por @Mariocgf en la revisión.)
- `terraform_wrapper: false` en `setup-terraform`, para que `terraform output -raw` devuelva el valor limpio.

### 2. NAT prendido en dev

`enable_nat_gateway = true` en `dev.tfvars` mientras dure la entrega. Como el pipeline aplica con los `.tfvars`, lo que diga ese archivo es lo que queda en AWS. Cuesta alrededor de USD 1 por día, y sin el NAT los services no arrancan.

### 3. El plan de los PRs usa la imagen desplegada

El `terraform plan` de los PRs pasa `-var image_tag=<SHA de la base del PR>`, que es el último commit de `main`, con su imagen ya publicada. Sin eso, el plan de dev mostraría en cada PR que "borra" catalog, y escondería los cambios reales.

### 4. Cómo se corre un `apply` a mano

> ⚠️ **Todo `apply` manual en un ambiente con services tiene que pasar `image_tag`.** Sin el tag, Terraform **borra** los services.

```
terraform apply -var-file=envs/dev.tfvars -var image_tag=$(git rev-parse origin/main)
```

`git rev-parse origin/main` devuelve el SHA del último commit de `main`, que es la imagen que despliega el pipeline. Antes, `git fetch` para que esté actualizado. Lo mejor igual es no aplicar a mano: con este job, cualquier cambio de infraestructura entra por un PR y se aplica al mergear.

### 5. Test y prod (S4-04)

El mismo job, con otro workspace y la **misma** imagen: se promueve el SHA que ya pasó por dev, sin reconstruir. En prod, con la aprobación manual del environment `prod` (S4-02). Implementado en el [ADR-0039](ADR-0039-promocion-a-test-y-prod.md): el despliegue pasó a un workflow reutilizable (`desplegar.yml`) y los tests de este punto 6 corren dentro del mismo job.

### 6. Tests funcionales después del despliegue (S3-16)

Después de "Despliegue a dev", el job **"Tests funcionales en dev (Newman)"** corre la colección de Postman de S3-15 contra el ALB de dev: catálogo, carrito, checkout y orden.

- La URL la pasa el job de despliegue como output (`terraform output -raw alb_url`), sin volver a inicializar Terraform.
- Newman corre con la imagen oficial fijada por digest, y el reporte JUnit queda como artifact (`reporte-newman`), incluso si los tests fallan.
- Si un test falla, el job falla: el despliegue quedó hecho, pero el pipeline marca que dev no funciona. Es la base del gate entre ambientes (S4-03): a test y prod solo se promueve un SHA que pasó estos tests.
- Cada corrida deja un carrito y una orden de prueba en dev, reconocibles por el prefijo `postman-` y el nombre "Prueba Postman" (`tests/postman/README.md`).

## Alternativas consideradas

| Opción | A favor | En contra |
| --- | --- | --- |
| **`terraform apply -var image_tag` desde el pipeline (elegida)** | Una sola fuente de verdad para la imagen. Cubre S3-09 y S3-19 a la vez. La promoción a test y prod es el mismo job. Los cambios de infraestructura también se aplican solos al mergear | Cada merge corre un `apply` completo (~1 a 2 minutos). Un `apply` manual sin tag borra los services. El NAT tiene que quedar prendido |
| `lifecycle { ignore_changes }` en el service y deploy con la CLI de AWS | El deploy no toca la infraestructura y es más rápido | Dos fuentes de verdad: el estado de Terraform queda con una imagen y AWS con otra. Hay que cambiar el módulo `ecs-service`. S3-19 queda aparte |
| Actions oficiales de ECS (`amazon-ecs-render-task-definition` y `amazon-ecs-deploy-task-definition`) | Patrón documentado por AWS | El mismo problema de dos fuentes de verdad, y dos actions de terceros más con acceso a los secrets de AWS ([ADR-0022](ADR-0022-seguridad-del-pipeline.md)) |
| Despliegue manual (`apply` con el tag desde una máquina) | Sin cambios en el pipeline | No es despliegue continuo, depende de una persona, y es justo el error que borra los services |

## Consecuencias

**Lo bueno:**

- Cada merge a `main` que pasa los gates queda desplegado en dev, con la imagen exacta que se escaneó.
- Terraform y AWS siempre coinciden. Un `plan` sin cambios significa que no hay nada distinto a lo que está en `main`.
- Un despliegue que no arranca no deja a dev roto: vuelve a la versión anterior y el job falla.
- Cada despliegue queda probado de punta a punta: si la compra falla, el pipeline lo marca. Es lo que habría detectado solo el problema de cart del 04/12, cuando una dependencia nueva (`opentelemetry-api` 1.46.0) lo dejó devolviendo 500 sin que fallara ningún build ni análisis.

**Lo que aceptamos:**

- **Un `apply` manual sin `image_tag` borra los services.** Está advertido en este ADR y en la descripción de la variable. Se mitiga aplicando siempre desde el pipeline.
- **Cada merge aplica todo**, incluidos cambios de infraestructura que vengan en el mismo PR. Por eso el `plan` de dev en el PR tiene que revisarse con el mismo cuidado que el código.
- **El NAT queda prendido en dev**, con su costo, hasta después de la defensa.
- **`tero-ci` necesita permisos para aplicar toda la infraestructura de dev**, no solo para publicar imágenes. Ya los tiene ([ADR-0015](ADR-0015-credenciales-aws-ci.md)).

**Qué haría cambiar esta decisión:** que los `apply` completos se vuelvan lentos o riesgosos (se separaría el deploy de las imágenes con `ignore_changes`), o que el costo del NAT importe más que tener dev corriendo (se agregarían VPC endpoints para ECR, Secrets Manager y CloudWatch).
- **Después de un rollback, Terraform y AWS no coinciden:** el estado tiene la task definition nueva y el service corre la anterior. El próximo `apply` vuelve a intentar desplegarla, lo que está bien si el problema ya se corrigió. (Señalado por @RominaRamon10 en la revisión.)
- **Un service que se reinicia en loop puede pasar la verificación:** corre la imagen nueva y ECS lo ve estable entre reinicios, sobre todo si no tiene target group ni health check (le pasó a orders, ver [ADR-0036](ADR-0036-otros-cinco-servicios-en-ecs.md)). Lo detectan los tests funcionales del punto 6 cuando el service participa del flujo de compra. (Señalado por @Mariocgf en la revisión.)

## Pendientes

- ~~Sumar test y prod al mismo esquema (S4-04), con aprobación manual en prod~~: hecho, [ADR-0039](ADR-0039-promocion-a-test-y-prod.md).
- Después de la defensa: apagar el NAT de dev con un PR (`enable_nat_gateway = false`).

## Uso de IA

El análisis de las opciones y la redacción de este ADR se hicieron con apoyo de Claude (Anthropic). La decisión la tomó CI/CD y se acordó con Infra en el #141. El riesgo del `apply` manual sin tag lo señaló @Mariocgf en la revisión.
