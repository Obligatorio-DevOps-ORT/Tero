# ADR-0041: Rollback con un workflow manual que redespliega la imagen de un SHA anterior, seguido de un revert con PR

- **Estado:** Aceptada
- **Fecha:** 2026-12-06
- **Decisores:** @nicokuro (propuesta), acordado con @RominaRamon10 y @Mariocgf
- **Tarea / PRs:** S4-10 (#62). Reutiliza el despliegue del [ADR-0039](ADR-0039-promocion-a-test-y-prod.md)

## Contexto

- **El circuit breaker de ECS ya cubre una versión que no arranca:** vuelve solo a la anterior y el job de despliegue falla ([ADR-0033](ADR-0033-servicios-ecs-con-service-connect.md)). Falta el caso más común: la versión arranca, pasa los tests y el error aparece después.
- **Para ese caso había dos caminos (README, 4.7), los dos con un problema:**
  - **revertir el merge con un PR:** pasa por revisión, build y la promoción completa, más de 30 minutos. Con un error en prod es mucho;
  - **`terraform apply -var image_tag=<SHA anterior>` desde una PC:** necesita credenciales de AWS en la máquina de quien lo corre (no todos las tienen) y es un cambio fuera del pipeline, sin registro.
- **La defensa lo pide en vivo:** la parte "Hacer" (10 minutos) da como primer ejemplo "volver a una versión anterior", y el auditor elige quién lo ejecuta.
- **Las imágenes ya están en ECR:** cada merge publica las 6 con el SHA como tag, inmutable ([ADR-0019](ADR-0019-imagenes-etiquetadas-con-sha.md)). ECR conserva las 10 últimas de cada servicio ([ADR-0013](ADR-0013-configuracion-repositorios-ecr.md)).

## Decisión

1. **Un workflow nuevo, `.github/workflows/rollback.yml`, que se dispara a mano** (`workflow_dispatch`): Actions → Rollback → **Run workflow**, con dos datos: el ambiente (dev, test o prod) y el SHA completo del commit de `main` al que se vuelve.
2. **Valida antes de tocar nada** (job "Validar la versión pedida"):
   - que se haya disparado desde `main`;
   - que el SHA tenga 40 caracteres hexadecimales;
   - que las 6 imágenes de ese SHA sigan en ECR (`aws ecr describe-images`). Si falta alguna, falla en segundos y no a mitad del despliegue.
3. **Reutiliza `desplegar.yml`**, el mismo despliegue de la promoción, con un input nuevo, `image_tag`. Si no se pasa, se usa el SHA del commit, como hasta ahora; la promoción no cambia. Así el rollback hereda todo:
   - el `apply` con `envs/<ambiente>.tfvars`;
   - la verificación de que cada service corre la imagen pedida (y no hizo rollback del circuit breaker);
   - Newman en dev y test, y la prueba de humo en prod;
   - el mismo `concurrency` por ambiente, así no choca con un despliegue en curso;
   - en prod, la aprobación de otro integrante (environment `prod`).
4. **El Terraform es el de `main`; solo la imagen es la anterior.** El workflow hace checkout del commit de `main` desde el que se dispara. Si hiciera checkout del SHA viejo, aplicaría también su Terraform y podría borrar infraestructura nueva (observación de @RominaRamon10).
5. **Los inputs pasan por `env:`**, nunca dentro de un `run:`, para que no se puedan inyectar comandos (Semgrep lo marca).
6. **En un incidente son dos pasos:**
   1. `rollback.yml` a la última versión buena: frena el problema en minutos;
   2. revertir el merge con un PR (o mergear el arreglo): `main` vuelve a coincidir con lo que corre. Sin este paso, el próximo merge de cualquiera vuelve a desplegar el último commit de `main`, el que tiene el error.

   Si el problema fue un cambio de infraestructura, se va directo al revert con PR: el rollback solo cambia la imagen.

## Alternativas consideradas

| Opción | A favor | En contra |
| --- | --- | --- |
| **Workflow manual + revert con PR (elegida)** | Unos 5 minutos en dev, sin credenciales en ninguna PC; queda registrado quién lo pidió, con qué SHA y, en prod, quién aprobó. Mismas verificaciones que un despliegue normal | `main` y lo que corre quedan distintos hasta el revert. Solo vuelve hasta 9 merges atrás. No sirve para cambios de infraestructura |
| Solo revert con PR | `main` siempre igual a lo que corre; sirve también para infraestructura | Más de 30 minutos y necesita a otro integrante para revisar, con el error en producción mientras tanto |
| `terraform apply` con un SHA anterior desde una PC | Rápido | Credenciales de AWS en la PC; sin registro ni verificación; quien no tiene credenciales no puede hacerlo |
| Volver a correr el despliegue de un run viejo (*Re-run jobs*) | Ya existe, sin código nuevo | Re-ejecuta también los jobs que dependen de él, y aplica el Terraform de ese commit viejo |
| Rollback de la task definition en ECS (consola o CLI) | Muy rápido | Fuera de Terraform: el próximo `apply` lo revierte (drift) y necesita credenciales |

## Consecuencias

- **Lo bueno:**
  - cualquiera de los tres integrantes puede volver atrás en minutos desde GitHub, también en la defensa;
  - el rollback pasa por las mismas verificaciones que un despliegue, así que se sabe que la versión anterior quedó corriendo y funciona;
  - en prod sigue haciendo falta la aprobación de otro integrante.
- **Lo que aceptamos:**
  - **solo vuelve hasta 9 merges atrás**, por la retención de ECR (10 imágenes: la que corre y las 9 anteriores). Cuentan todos los merges, también los de documentación: cada uno publica las 6 imágenes. Al aplicar la retención, @Mariocgf encontró que cada push subía 3 artefactos (índice, imagen y attestation de provenance de BuildKit) y que la regla de ECR los cuenta a todos: con 10, la ventana real era de 3 o 4 merges. Desde el 06/12, el build del CI usa `--provenance=false` y cada merge sube 1 sola imagen por servicio. Las versiones con tag `v*` (como `v1.0.0`) quedan fuera de ese límite: una regla de la lifecycle policy las conserva siempre ([ADR-0013](ADR-0013-configuracion-repositorios-ecr.md));
  - **no revierte cambios de base de datos:** si una versión nueva cambió el esquema o los datos, volver a la imagen anterior no los deshace. Hasta hoy ninguna versión migra esquemas: las bases las crea `init-db` una sola vez ([ADR-0038](ADR-0038-ambientes-test-y-prod.md));
  - **`main` y lo que corre quedan distintos** hasta el revert o el arreglo: el rollback es una parada de emergencia, no la solución.
- **Qué haría cambiar esta decisión:** que las versiones empiecen a migrar el esquema de las bases (haría falta una migración de vuelta junto con el rollback), o que se necesite volver más de 9 merges atrás (subir la retención de ECR).
- **Pendientes:**
  - ~~probar el rollback en dev y documentarlo con capturas en [`docs/rollback.md`](../rollback.md)~~ Hecho el 06/12/2026: `v1.0.0` → versión del #161 → `v1.0.0`, con los 6 services verificados y Newman 7/7 en los dos runs ([`docs/rollback.md`](../rollback.md#prueba));
  - ~~subir la retención de ECR a 10 imágenes, si Infra lo aplica en `infra/global`~~ Hecho: 10 imágenes en `infra/global` (ver el [ADR-0013](ADR-0013-configuracion-repositorios-ecr.md)).

## Uso de IA

El diseño del workflow y la redacción de este ADR se hicieron con apoyo de Claude (Anthropic). La propuesta es de CI/CD (@nicokuro); @RominaRamon10 sumó en la discusión el checkout de `main`, la validación del SHA y de las imágenes en ECR, los inputs por `env:` y la nota sobre la base de datos. El equipo la acordó antes de implementarla.
