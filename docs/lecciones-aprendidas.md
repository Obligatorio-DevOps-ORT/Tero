# Lecciones aprendidas

Este documento cubre las lecciones aprendidas que pide la sección 9.2 de la letra (tarea S5-12, [issue #82](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/82)).

Cada integrante cuenta lo que aprendió en su área y al final están las lecciones del equipo. Cada lección sigue el mismo formato:

- **Qué pasó:** el hecho concreto, con el link al PR o issue donde se ve.
- **Qué aprendí:** la idea que nos llevamos.
- **Qué haría distinto:** lo que cambiaríamos si empezáramos de nuevo.

## Índice

1. [Romina — Contenedores, observabilidad y documentación](#1-romina--contenedores-observabilidad-y-documentación)
2. [Mario — Infraestructura](#2-mario--infraestructura)
3. [Nicolás — CI/CD y seguridad del pipeline](#3-nicolás--cicd-y-seguridad-del-pipeline)
4. [Lecciones del equipo](#4-lecciones-del-equipo)

---

## 1. Romina — Contenedores, observabilidad y documentación

### 1.1 Aprender DevOps mientras lo hacíamos

- **Qué pasó:** antes de este obligatorio nunca había trabajado con Docker, AWS, Terraform ni GitHub Actions. Tuve que aprender cada herramienta al mismo tiempo que la usaba en el proyecto. Al principio me trababa con errores simples, como correr `docker compose` fuera de la carpeta del proyecto o tener Docker Desktop cerrado. Con Terraform me costó entender que no alcanza con escribir el código: también hay que leer con atención el plan para ver qué se va a crear, cambiar o borrar antes de aplicarlo. 
- **Qué aprendí:** DevOps no es una sola herramienta sino muchas que se conectan entre sí, y cuesta ver el panorama completo hasta que no se usan juntas. Aprender haciendo es lento al principio, pero lo que se aprende resolviendo un problema real se entiende mucho mejor que leyéndolo.
- **Qué haría distinto:** dedicar las primeras semanas a hacer un ejemplo chico con cada herramienta antes de usarla en el proyecto, y anotar los errores que me aparecían y cómo los resolví, para no tener que buscarlos de nuevo.

### 1.2 Probar también qué pasa cuando algo falla

- **Qué pasó:** cuando probaba mis cambios, casi siempre revisaba que la compra funcionara de principio a fin. Un día probé el panel de administración con la base de datos apagada y vi que, en vez de mostrar un error, el panel se caía entero. Lo anotamos en el [issue #120](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/120) y lo corregí en el [PR #163](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/163): ahora muestra un error y sigue funcionando cuando la base vuelve.
- **Qué aprendí:** que algo funcione cuando todo está bien no quiere decir que esté listo. En producción las cosas fallan, y lo importante es cómo se comporta la aplicación en ese momento.
- **Qué haría distinto:** en cada prueba, además de hacer una compra, apagar a propósito alguna pieza (la base de datos o Redis) y ver qué pasa.

### 1.3 Las alertas hay que probarlas de verdad

- **Qué pasó:** armé las alarmas de CloudWatch ([PR #143](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/143)) y la Lambda que manda los avisos a Discord ([PR #136](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/136)), y las probé por separado. Pero recién cuando catalog se cayó en dev ([PR #158](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/158)) vi el recorrido completo: llegó el aviso rojo a Discord, después el verde cuando el servicio volvió, y hasta un segundo aviso rojo porque recargamos la tienda antes de que catalog terminara de arrancar.
- **Qué aprendí:** que cada parte funcione sola no asegura que funcionen juntas. Una alerta sirve si llega cuando algo se rompe, y también si avisa cuando se arregla. Además, tener escrito qué hacer ante cada alarma ([`procedimientos-alarmas.md`](procedimientos-alarmas.md)) ayudó a saber qué revisar en ese momento.
- **Qué haría distinto:** provocar una falla a propósito apenas las alertas estuvieron conectadas, y no dejarlo para la última semana.

---

## 2. Mario — Infraestructura

> **Pendiente de completar por Mario.** Usar el mismo formato que la sección 1 (Qué pasó / Qué aprendí / Qué haría distinto), con 3 lecciones y links a los PRs o issues.

## 2. Mario — Infraestructura

### 2.1 El `terraform plan` no ve los límites de la cuenta

- **Qué pasó:** en el primer despliegue de prod ([PR #154](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/154)) revisé el plan atributo por atributo y estaba todo bien. Pero el `apply` creó 55 recursos y falló en RDS por dos límites del plan gratuito de la cuenta: no acepta más de 1 día de backups (`FreeTierRestrictionError`, y prod pide 7) y permite como máximo 2 instancias de RDS, que ya ocupaban dev y test (`InstanceQuotaExceeded`). Tuvimos que pasar la cuenta al plan pago, con un límite de gasto de USD 100 y alertas, a tres días de la entrega.
- **Qué aprendí:** el `plan` compara el código con el state y valida la sintaxis, pero no le pregunta a AWS si la cuenta permite crear eso. Las cuotas y las restricciones del plan recién aparecen cuando AWS recibe el pedido, en el `apply`. Un plan sin errores no garantiza un `apply` sin errores.
- **Qué haría distinto:** revisar los límites de la cuenta (Service Quotas y las condiciones del plan gratuito) al elegir la cuenta, y hacer un primer `apply` en los tres ambientes apenas estuvo RDS, no en la última semana. El ADR-0026 ya lo anticipaba como riesgo, pero no lo probamos.

### 2.2 En Terraform, lo que no está escrito se borra

- **Qué pasó:** los services de ECS se crean solo si llega la variable `image_tag` ([ADR-0033](adr/ADR-0033-servicios-ecs-con-service-connect.md)). En la revisión del despliegue desde el pipeline ([PR #142](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/142)) señalé que un `apply` manual sin `-var image_tag=...` no deja los services como están: los **borra**. Lo mismo pasaba con todo lo que prendíamos con `-var` al probar, como `enable_rds` o el NAT: el siguiente `apply` sin el flag lo destruía. Por eso pasamos `enable_rds` a `dev.tfvars` (en dev la base no tiene snapshot final) y el NAT a los `.tfvars` de los tres ambientes ([ADR-0034](adr/ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md), [ADR-0038](adr/ADR-0038-ambientes-test-y-prod.md)).
- **Qué aprendí:** Terraform es declarativo. No recuerda lo que hice en el `apply` anterior: compara lo que dicen los archivos y las variables de este comando contra lo que hay en AWS, y lo que falta lo trata como "no tiene que existir". Lo que tiene que quedar va en los `.tfvars` versionados, y por `-var` solo lo que cambia en cada despliegue y lo pasa el pipeline.
- **Qué haría distinto:** poner cada interruptor en los `.tfvars` desde el primer día, y no aplicar a mano en un ambiente que ya despliega el pipeline. Y en cada PR que toque `infra/`, abrir el log de los jobs "Terraform plan" de los cuatro ambientes y buscar algún `destroy` antes de aprobar, porque el check queda en verde igual. Si `main` cambió mientras tanto, actualizar la rama para que el plan vuelva a correr antes del merge.

### 2.3 Apagar cosas para ahorrar crea dependencias que no se ven

- **Qué pasó:** para cuidar los créditos, el NAT Gateway quedó apagado por defecto ([PR #113](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/113), [ADR-0010](adr/ADR-0010-salida-internet-subredes-privadas.md)), igual que RDS y Redis. Cada interruptor por separado tenía sentido. Pero al preparar el primer despliegue de test y prod vi que, con lo que había en `main`, ninguno de los dos podía correr un solo service: los services necesitan RDS e `image_tag`, checkout además necesita Redis, y sin el NAT las tasks de las subredes privadas no llegan a ECR ni a Secrets Manager ([ADR-0038](adr/ADR-0038-ambientes-test-y-prod.md)).
- **Qué aprendí:** un valor por defecto "barato" no es lo mismo que uno seguro. Apagar el NAT ahorraba unos USD 33 por mes por ambiente, pero dejaba el ambiente sin poder arrancar, y eso no lo mostraba ningún error hasta que una task intentaba bajar su imagen. Las dependencias entre variables hay que escribirlas en algún lado, porque el código no las muestra.
- **Qué haría distinto:** armar al principio una tabla con qué tiene que estar prendido en cada ambiente para que la aplicación funcione, y decidir el ahorro sobre esa tabla, ambiente por ambiente, en vez de apagar todo por defecto y descubrir las dependencias al desplegar.

---

## 3. Nicolás — CI/CD y seguridad del pipeline

### 3.1 Gitleaks revisa la historia, no solo cómo queda el código

- **Qué pasó:** en el PR de la promoción a test y prod ([PR #155](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/155)), el primer commit pasaba los secrets al workflow de despliegue con `secrets: inherit`. Semgrep lo marcó y lo corregí en un commit nuevo, pero Gitleaks siguió fallando: escanea todo el historial, y el commit viejo seguía ahí. Si entraba a `main`, iba a fallar en todos los PRs que vinieran después. Tuve que reescribir la rama en un solo commit limpio (`git reset --soft` y `push --force-with-lease`).
- **Qué aprendí:** un escaneo de secretos sobre todo el historial (lo que decidimos en el [ADR-0029](adr/ADR-0029-secretos-del-historial-de-git.md)) no se arregla con un commit que corrige: lo que entra a la historia queda. Por eso hay que mirar qué se commitea antes del push, y no después. También aprendí que en una rama propia, todavía sin mergear, reescribir la historia es seguro, y que `--force-with-lease` evita pisar el trabajo de otro.
- **Qué haría distinto:** correr Gitleaks y Semgrep en local antes del primer push de cualquier cambio en los workflows, igual que hacíamos con Trivy.

### 3.2 Una dependencia sin fijar puede romper un ambiente sin que nadie toque el código

- **Qué pasó:** cart empezó a devolver 500 en todos los requests de dev, y Newman lo detectó contra el ALB. Nadie había cambiado el código de cart: un build nuevo había bajado sola la versión 1.46.0 de `opentelemetry-api`, una dependencia indirecta que no estaba fijada en `requirements.txt` y que rompía la telemetría de FastAPI. Lo diagnostiqué en local corriendo `pip` dentro del contenedor, fijé todas las dependencias con las versiones de una imagen que funcionaba ([PR #145](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/145)) y después sumé `pip install --no-deps` y `pip check`, para que el build falle si falta fijar alguna ([PR #152](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/152)).
- **Qué aprendí:** que el build sea reproducible no depende solo del Dockerfile y del tag de la imagen: también de fijar todas las dependencias, incluidas las indirectas. Y que los tests funcionales después del despliegue valen la pena: sin Newman, el error lo habría descubierto alguien usando la tienda.
- **Qué haría distinto:** fijar las dependencias de todos los servicios desde el primer Dockerfile, y correr Newman también en los PRs, contra `docker compose`, para detectar este tipo de error antes del merge y no en dev. Quedó como mejora futura ([issue #148](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/148)).

### 3.3 Verificar en el sistema real, no en lo que dice la configuración

- **Qué pasó:** la retención de ECR estaba configurada en 10 imágenes y la documentación decía que el rollback podía volver hasta 10 merges atrás. Al aplicar el cambio, Mario miró qué había realmente en ECR y encontró que cada push subía 3 artefactos por servicio (la imagen, un índice y una attestation de provenance que BuildKit agrega por defecto), y que la regla los contaba a todos: la ventana real era de 3 o 4 merges, también para la imagen que corría en prod ([PR #164](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/164)). Lo corregí con `docker build --provenance=false` ([PR #165](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/165)), y Mario sumó una regla que conserva siempre las versiones con tag `v*` ([PR #167](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/167)).
- **Qué aprendí:** una herramienta puede agregar cosas por defecto que no se ven en el workflow, y eso cambia cálculos que parecían seguros. Un dato como "10 merges" hay que comprobarlo mirando el sistema (`aws ecr describe-images`), no deducirlo de la configuración. Pasó lo mismo con el rollback: lo dimos por funcionando recién después de probarlo en dev, ida y vuelta ([`rollback.md`](rollback.md)).
- **Qué haría distinto:** después de cada cambio en el pipeline, revisar lo que efectivamente produce (las imágenes en ECR, los services en ECS), además de que el run quede en verde.

---

## 4. Lecciones del equipo

> **Para confirmar entre los tres** antes del merge: agregar, sacar o corregir lo que haga falta.

### 4.1 Coordinar por WhatsApp es rápido, pero no deja rastro

- **Qué pasó:** al final no hicimos reuniones semanales: nos coordinamos por WhatsApp cada vez que hizo falta. Fue rápido para destrabar dependencias, pero varias decisiones hubo que pasarlas a mano a GitHub después, como las respuestas de Mario en la revisión del [PR #102](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/102) y los ADRs de Infra que se unificaron en el [PR #118](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/118).
- **Qué aprendimos:** lo que no está en un issue, un PR o un ADR, para el auditor (y para nosotros dentro de un mes) no existe.
- **Qué haríamos distinto:** cerrar cada conversación de WhatsApp con un comentario en el issue o PR correspondiente.

### 4.2 Revisar el área de otro obliga a entenderla

- **Qué pasó:** cada PR lo revisó alguien de otra área, y en varias revisiones salieron mejoras reales: permisos del workflow ([PR #86](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/86)), la alerta de presupuesto y el `init -reconfigure` ([PR #102](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/102)) y la recuperación de pánicos en los logs ([PR #119](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/119)).
- **Qué aprendimos:** la revisión cruzada distribuye el conocimiento, y eso nos prepara para la defensa, donde cualquiera puede tener que explicar cualquier parte.
- **Qué haríamos distinto:** probar el cambio en la revisión siempre que se pueda (levantarlo en local, correr la herramienta), no solo leer el diff.

### 4.3 Las reglas de `main` tienen un costo que hay que planificar

- **Qué pasó:** el ruleset descarta las aprobaciones viejas y exige los checks en verde. Con PRs apilados o con `main` cambiando seguido, hubo que re-aprobar varias veces ([PR #87](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/87)) y esperar a que se mergearan otros PRs antes de poder mergear el propio.
- **Qué aprendimos:** las protecciones valen la pena porque ningún cambio llegó a `main` sin revisión ni gates, pero hacen que el orden de los merges importe.
- **Qué haríamos distinto:** acordar el orden de los merges cuando dos PRs se tocan, y preferir PRs chicos que no dependan de otros.

### 4.4 Conocer todos los servicios y elegir cuáles usar

- **Qué pasó:** AWS tiene muchísimos servicios y para cada necesidad había varias opciones. Tuvimos que entender y conectar ECR, ECS Fargate, RDS, ElastiCache, el Load Balancer, Secrets Manager, CloudWatch, SNS y Lambda, y en el pipeline sumar Gitleaks, Semgrep, Trivy, SonarQube y Newman. Varias decisiones cambiaron en el camino, como pasar de Learner Lab a una cuenta propia ([PR #102](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/102)) o la base de datos en RDS en vez de un contenedor (ADR-0026, en la carpeta [`adr/`](adr/)).
- **Qué aprendimos:** lo difícil no fue solo aprender cada servicio por separado, sino entender cómo se relacionan y cuál conviene para un proyecto como Tero. Escribir un ADR por decisión nos obligó a comparar alternativas y a dejar claro por qué elegimos cada una.
- **Qué haríamos distinto:** antes de empezar, dibujar entre los tres un diagrama con los servicios que pensábamos usar y cómo se conectan, para ver el panorama completo desde el principio.
