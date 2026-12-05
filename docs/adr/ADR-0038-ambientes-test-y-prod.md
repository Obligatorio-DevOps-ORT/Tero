# ADR-0038: Test y prod: test liviano, NAT fijo, primer despliegue sin imagen, cuenta en el plan pago y prod hibernado hasta la defensa

- **Estado:** Aceptada
- **Fecha:** 2026-12-04
- **Decisores:** @Mariocgf
- **Tarea / PRs:** S4-01 (#53), PR #154

## Contexto

- **Test y prod no podían correr ningún service.** En `main`, `test.tfvars` no tenía `enable_rds` ni `enable_redis` (el default es `false`) y los dos ambientes tenían `enable_nat_gateway = false`. Los services se crean con `count = var.enable_rds && var.image_tag != null ? 1 : 0` (`infra/services.tf`), y checkout pide también `enable_redis`. Sin NAT, las tasks de las subredes privadas no llegan a ECR ni a Secrets Manager.
- **El pipeline aplica con los `.tfvars`.** La promoción a test y prod (S4-03 y S4-04) es el mismo `terraform apply` que dev, con otro workspace y la misma imagen ([ADR-0034](ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md)). Lo que no esté en el archivo, un `apply` del pipeline lo apaga.
- **Un ambiente nuevo no puede arrancar con la imagen.** admin termina con código 1 si falta alguna de sus variables (`REQUIRED_ENV`, `src/admin/src/app.ts:23`), y `tero-<env>/admin` lo crea Terraform vacío ([ADR-0027](ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md)). catalog, cart y orders necesitan las bases que crea `init-db.sql`, que todavía no corrió.
- **El plan gratuito de AWS frenó a prod.** En el primer `apply` de prod, RDS rechazó la instancia dos veces:
  - con `backup_retention_period = 7`, `FreeTierRestrictionError`: "The specified backup retention period exceeds the maximum available to free tier customers". Probado también con 4 y con 2: mismo error. Con 1, el valor de dev, funciona. Era el riesgo que el [ADR-0026](ADR-0026-postgres-en-rds.md) dejaba pendiente;
  - con 1, `InstanceQuotaExceeded`: "You reached the maximum number of instances available with free plan accounts". `aws rds describe-db-instances` mostraba 2 instancias, `tero-dev-postgres` y `tero-test-postgres`. El plan gratuito admite como máximo 2.
- **Costo y fechas.** Cada ambiente prendido cuesta unos USD 3 por día (estimación de `docs/plan-infra-entrega.md`). La entrega es el 07/12 y la defensa el 16/12. El equipo quiere prod prendido para la defensa.

## Decisión

1. **Test es liviano.** `test.tfvars` prende solo lo que necesitan los services: NAT, RDS y Redis:

   ```hcl
   enable_nat_gateway   = true
   enable_rds           = true
   enable_redis         = true
   ```

   Lo demás queda en los defaults de `infra/variables.tf`, a propósito: tasks en Fargate Spot (`fargate_base = 0`), sin protección contra borrado en RDS ni en el ALB, sin snapshot final, 1 día de backups, sin snapshots de Redis, 7 días de logs y los secretos sin ventana de recuperación. Test se baja y se recrea, y nada tiene que trabar un `destroy`.

   **Container Insights sigue apagado en test**, como dice el [ADR-0018](ADR-0018-container-insights.md). La alarma "sin tareas" (`enable_sin_tareas = var.enable_container_insights`, `infra/main.tf:157`) ya funciona en dev con el mismo módulo y la misma métrica, así que repetirla en test no prueba nada nuevo, y test vive pocos días. Sin Insights, en test tampoco se crea el dashboard de S4-06 (#153).
2. **Prod suma solo el NAT** (`enable_nat_gateway = true`). Lo demás ya estaba en `prod.tfvars`: 1 task on-demand fija ([ADR-0017](ADR-0017-capacity-providers.md)), protección contra borrado, snapshot final y 7 días de backups en RDS ([ADR-0026](ADR-0026-postgres-en-rds.md)), 1 día de snapshot en Redis, protección del ALB, 30 días de logs, 7 días de recuperación del secreto y Container Insights.
3. **El NAT va fijo en los `.tfvars`, no con `-var`**, por la misma razón que en dev ([ADR-0034](ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md)): el pipeline aplica con el archivo, y un `apply` sin el flag borraría el NAT.
4. **El primer despliegue de cada ambiente sigue este orden:**
   1. `terraform workspace select <env>`, `terraform plan -var-file=envs/<env>.tfvars -out=<env>.tfplan` **sin `image_tag`**, y `terraform apply <env>.tfplan`. Se crea la base del ambiente (red, NAT, RDS, Redis, ALB, cluster, log groups, alarma de 5xx y la task de `init-db`) sin services;
   2. cargar `tero-<env>/admin` por CLI (`username`, `password` y `jwt_secret`), con la contraseña leída con `read -s` y el JWT generado con `openssl rand`, como dice el ADR-0027. El JSON se arma con `jq` desde variables de entorno y se pasa por `--secret-string file:///dev/stdin`, así la contraseña no aparece en el historial ni como argumento de ningún proceso;
   3. correr `init-db` con `eval "$(terraform output -raw init_db_run_command)"` y esperar `exitCode` 0 con `aws ecs wait tasks-stopped` y `aws ecs describe-tasks`;
   4. recién ahí, la promoción del pipeline (o un `apply` con `-var image_tag=<SHA>`).

   El plan se guarda con `-out` para que el `apply` haga exactamente lo que se revisó. `*.tfplan` se suma al `.gitignore`: el plan guardado tiene los valores de las variables y del state en texto plano, también los `sensitive`.
5. **La cuenta pasa al plan pago** (2026-12-04), con estos controles:
   - **límite de gasto mensual de USD 100**. Al alcanzarlo, AWS pausa el proyecto: los recursos dejan de correr y no se cobran, los datos se conservan y hay 90 días para reanudarlo subiendo el límite;
   - alertas por mail al 50, 75 y 90 % del límite, además del presupuesto de USD 50 del [ADR-0014](ADR-0014-cuenta-aws-propia.md);
   - **sin** los tres controles automáticos que ofrece AWS ("detener el lanzamiento de nuevos recursos", "pausar los recursos inactivos" y "detener principales factores de costo"). Se disparan días antes del límite según un pronóstico, y podrían frenar una promoción, apagar prod hibernado o cortar prod en la defensa.

   Con esto prod tiene su RDS y vuelve a los 7 días de backups.
6. **Prod se hiberna entre la entrega y la defensa.** Queda prendido hasta el 07/12. Desde ese día y hasta el 15/12:
   - `apply` de prod **sin `image_tag`** y con `-var enable_nat_gateway=false`: se borran los 6 services y el NAT;
   - `aws rds stop-db-instance` para RDS. AWS la vuelve a prender sola a los 7 días.

   Para despertarlo: `aws rds start-db-instance` y un `apply` con el NAT y el `image_tag` (o una promoción del pipeline). No hace falta volver a cargar el secreto ni correr `init-db`, porque los datos se conservan. Mientras hiberna siguen cobrando el ALB, Redis (ElastiCache no se puede detener) y el disco de RDS.

## Alternativas consideradas

**Cómo destrabar la tercera instancia de RDS**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Plan pago (elegida)** | Sin cambios de código. Los tres ambientes quedan aislados, como los diseñó el [ADR-0026](ADR-0026-postgres-en-rds.md). Prod recupera los 7 días de backups. Los créditos que quedan se siguen aplicando a las facturas | No tiene vuelta atrás: no se puede volver al plan gratuito. Lo que pase de los créditos se cobra a la tarjeta. La cuenta ya no se cierra sola al terminarse los créditos |
| Una sola instancia de RDS para test y prod | Sin costo extra | Rompe el aislamiento entre ambientes: un error en test puede tirar prod. Cambia los módulos y `init-db` a días de la entrega |
| Bajar un ambiente para hacer lugar | Sin costo extra | El pipeline promueve de dev a test y de test a prod, con RDS en los tres. Sin dev se corta el deploy de cada push y Newman; sin test, la promoción; sin prod, la defensa |
| Backups de 1 día en prod | Era el único valor que aceptaba el plan gratuito | No resolvía el límite de 2 instancias. Prod quedaba con 24 horas de recuperación |

**Prod entre la entrega (07/12) y la defensa (16/12)**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Hibernar (elegida)** | Ahorra el NAT, las tasks y el cómputo de RDS (unos USD 20 en los 8 días). Los datos, el secreto y las protecciones quedan. Despertarlo es un `apply` | Siguen cobrando el ALB, Redis y el disco de RDS. Un merge a `main` con promoción a prod lo despierta |
| Dejarlo prendido | Nada que hacer | Paga 8 días que nadie usa |
| Destruirlo y recrearlo | El menor costo | Pide un PR que apague `db_deletion_protection` y `alb_deletion_protection`. El segundo `destroy` choca con el snapshot `tero-prod-postgres-final` del primero. Hay que volver a cargar el secreto y correr `init-db` |
| Bajar los services con `desired_count = 0` ([ADR-0016](ADR-0016-computo-fargate.md)) | No borra los services | `desired_count` no está expuesto en el root (solo en `modules/ecs-service`). Hacerlo por CLI deja un drift que el próximo `apply` revierte |

**Configuración de test**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Liviano, con los defaults (elegida)** | Barato. Se baja y se recrea sin trabas | Las protecciones de prod no se prueban antes de prod |
| Igual a prod | Prueba también las protecciones | Para bajar test haría falta un PR que las apague. Más costo (una task on-demand por service, backups, logs de 30 días) |

**Primer despliegue**

| Opción | A favor | En contra |
| --- | --- | --- |
| **Base sin imagen, secreto e `init-db`, y después la imagen (elegida)** | Cada service arranca con todo lo que necesita | Cuatro pasos manuales por ambiente, una sola vez |
| `apply` con `image_tag` desde el primer momento | Un solo paso | admin termina con código 1 por el secreto vacío, y catalog, cart y orders fallan sin sus bases. ECS los reintenta en loop |

## Consecuencias

- **Lo bueno:**
  - test y prod existen y están listos para que el pipeline promueva (S4-03 y S4-04). Probado el 2026-12-04, en los dos ambientes: el `apply` sin `image_tag` creó 59 recursos (prod en dos tandas, 55 y 4, por el plan gratuito), el secreto quedó cargado (`AWSCURRENT`) e `init-db` terminó con `exitCode` 0;
  - el plan de prod se revisó atributo por atributo antes del `apply`: NAT, `base = 1` en `FARGATE`, protección contra borrado en RDS y el ALB, snapshot final, 7 días de backups, 1 día de snapshot en Redis, 7 días de recuperación del secreto, 30 días de logs y Container Insights.
- **Lo que aceptamos:**
  - **el upgrade es irreversible.** La cuenta ya no se cierra sola cuando se terminan los créditos: sigue cobrando a la tarjeta. Por eso, después de la defensa, hay que destruir los tres ambientes o cerrar la cuenta;
  - **el límite de USD 100 pausa todo, prod incluido.** Si se acerca, hay que subirlo antes de la defensa;
  - **el plan del CI muestra services que el primer `apply` no crea.** El job `terraform-plan` de `ci.yml` pasa `image_tag` con el último commit de `main`, así que el plan de test y prod de cada PR muestra lo que va a quedar después de la promoción, no el primer despliegue;
  - **las alarmas "sin tareas" aparecen recién con los services.** El módulo `alarms` las arma a partir de los services que existen (`infra/main.tf:145`); en prod, hoy solo existe la alarma de 5xx. En test no se crean, porque no tiene Container Insights;
  - **RDS y Redis van sin Multi-AZ** y en `t4g.micro`, también en prod. Si se cae la zona, prod se cae. Se acepta por costo, como en el ADR-0026;
  - **mientras prod hiberna, un merge a `main` lo despierta** si el pipeline promueve a prod. Se acuerda con el equipo no mergear entre la entrega y la defensa. Actualización (2026-12-05): con el [ADR-0039](ADR-0039-promocion-a-test-y-prod.md), la promoción a prod espera la aprobación de otro integrante, así que un merge no despierta prod si nadie la aprueba. Dev y test, en cambio, se siguen aplicando con cada merge, así que el acuerdo de no mergear entre el 07/12 y el 16/12 sigue en pie.
- **Qué haría cambiar esta decisión:**
  - que el gasto real se acerque a los USD 100 antes de la defensa: hibernar también test, o subir el límite;
  - que el equipo necesite prod andando entre el 07 y el 15 (por ejemplo, para una revisión de los docentes): no hibernarlo.
- **Pendientes:**
  - ~~la promoción a test y prod desde el pipeline (S4-03 y S4-04, nicokuro)~~: hecho, [ADR-0039](ADR-0039-promocion-a-test-y-prod.md);
  - 07/12, después de entregar: hibernar prod y bajar test y dev (dev se recrea el 16/12, `docs/plan-infra-entrega.md`);
  - 15/12: despertar prod y verificar la compra completa antes de la defensa;
  - después de la defensa: `terraform destroy` de los tres ambientes. Prod pide antes un PR que apague sus protecciones.

## Uso de IA

Redactado con apoyo de Claude (Anthropic) a partir de los `plan` y `apply` de test y prod, de los errores de RDS y de la documentación de AWS sobre los planes de la cuenta. Las decisiones las tomó y revisó @Mariocgf.
