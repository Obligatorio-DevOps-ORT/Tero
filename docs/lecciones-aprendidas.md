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

<!--
Ideas que salieron del repaso, por si sirven (borrar este comentario al completar):
- Los límites del plan gratuito de RDS no aparecen en el `terraform plan`, recién en el `apply` (#154).
- Un `apply` manual sin `-var image_tag=...` borra los services (ADR-0033, ADR-0034).
- Con el NAT apagado, ECS no puede bajar imágenes de ECR ni leer Secrets Manager (#113, ADR-0010).
- Pasar de Learner Lab a una cuenta propia (#102, ADR-0014).
-->

### 2.1 _Título de la lección_

- **Qué pasó:**
- **Qué aprendí:**
- **Qué haría distinto:**

### 2.2 _Título de la lección_

- **Qué pasó:**
- **Qué aprendí:**
- **Qué haría distinto:**

### 2.3 _Título de la lección_

- **Qué pasó:**
- **Qué aprendí:**
- **Qué haría distinto:**

---

## 3. Nicolás — CI/CD y seguridad del pipeline

> **Pendiente de completar por Nicolás.** Usar el mismo formato que la sección 1 (Qué pasó / Qué aprendí / Qué haría distinto), con 3 lecciones y links a los PRs o issues.

<!--
Ideas que salieron del repaso, por si sirven (borrar este comentario al completar):
- Gitleaks revisa todo el historial del PR, no solo el resultado final: hubo que reescribir la rama (#155).
- El 500 de cart en dev por una dependencia indirecta sin fijar (#145, #152).
- Un CVE nuevo rompe Trivy en todos los PRs aunque el código no cambie (#159).
- Un check nuevo se suma al ruleset recién cuando está en `main`; si no, los PRs quedan en "Expected".
-->

### 3.1 _Título de la lección_

- **Qué pasó:**
- **Qué aprendí:**
- **Qué haría distinto:**

### 3.2 _Título de la lección_

- **Qué pasó:**
- **Qué aprendí:**
- **Qué haría distinto:**

### 3.3 _Título de la lección_

- **Qué pasó:**
- **Qué aprendí:**
- **Qué haría distinto:**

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
