# Volver a una versión anterior (rollback)

Cómo volver un ambiente a una versión que ya funcionó, sin credenciales de AWS en la PC y con las mismas verificaciones que un despliegue normal. La decisión y sus alternativas están en el [ADR-0041](adr/ADR-0041-rollback-con-un-workflow-manual.md).

## Cuándo se usa cada forma

| Situación | Qué hacer |
| --- | --- |
| La versión nueva **no arranca** | Nada: el *circuit breaker* de ECS vuelve solo a la anterior, el job falla y la versión no se promueve al siguiente ambiente |
| La versión nueva arranca pero **tiene un error en la aplicación** | 1. **Rollback** con el workflow, para frenar el problema en minutos. 2. **Revert con PR** del merge (o el arreglo), para que `main` vuelva a coincidir con lo que corre |
| El error vino de un **cambio de infraestructura** (Terraform) | Directo al **revert con PR**: el rollback solo cambia la imagen, el Terraform sigue siendo el de `main` |

## 1. Rollback con el workflow

1. **Buscar el SHA de la última versión buena.** Es el commit de `main` de un merge anterior que pasó por el pipeline. En GitHub: **Actions**, filtrar por la rama `main`, abrir el run de esa versión y copiar el SHA completo (40 caracteres). Si la versión tiene tag, también se obtiene con `git rev-list -n 1 v1.0.0`.
2. **Disparar el rollback:** **Actions** → **Rollback** → **Run workflow**:
   - *Use workflow from:* `main` (si no, el workflow falla a propósito);
   - *Ambiente a volver atrás:* `dev`, `test` o `prod`;
   - *SHA completo:* el del paso 1.
3. **Seguir el run:**
   - **"Validar la versión pedida"** comprueba el formato del SHA y que las 6 imágenes sigan en ECR. Si alguna expiró, falla en segundos, sin tocar el ambiente;
   - **"Rollback de &lt;ambiente&gt; / Desplegar y probar"** hace el `apply` con la imagen de ese SHA, verifica que los 6 services la corran y prueba: Newman en dev y test, prueba de humo en prod;
   - **en prod**, el job espera la aprobación de otro integrante (**Review deployments**), igual que en la promoción.
4. **Comprobar** en la verificación que cada línea diga `OK: <servicio> corre ...:<SHA pedido>`, y abrir la tienda (README, [4.2 Ver el ambiente](../README.md#42-ver-el-ambiente)).

En dev tarda unos 5 minutos.

**Si algo sale distinto** (observaciones de @Mariocgf en la revisión del #162):

- **La verificación da OK pero falla solo Newman:** el rollback quedó bien, pero la colección de Postman es la de `main` (la última versión). Si el merge con el error también cambió la colección, la versión anterior no pasa un test que todavía no existía. Revisar en el reporte si el que falla es un test nuevo antes de seguir.
- **El run termina en *Cancelled*:** GitHub deja un solo run esperando por ambiente (`concurrency`). Si había un despliegue en curso y llegó otro (por ejemplo, la promoción del revert), el rollback que esperaba se cancela solo. Volver a dispararlo.

## 2. Revert con PR: que `main` vuelva a coincidir

Después del rollback, `main` sigue teniendo la versión con el error. Si alguien mergea cualquier cosa, el pipeline vuelve a desplegar el último commit de `main`, con el error incluido. Por eso, enseguida:

1. Botón **Revert** en el PR mergeado de la versión con el error (o `git revert -m 1 <sha-del-merge>` en una rama nueva).
2. PR, revisión y merge, como cualquier cambio. El pipeline despliega el código anterior con un SHA nuevo y lo promueve a test y, con aprobación, a prod.

Los pasos detallados, y cómo recuperar el cambio más adelante (revirtiendo el revert), están en [Cómo revertir un despliegue](procedimientos-alarmas.md#cómo-revertir-un-despliegue).

## Límites

- **Hasta 9 merges atrás:** ECR conserva las 10 últimas imágenes de cada servicio: la que corre y las de los 9 merges anteriores ([ADR-0013](adr/ADR-0013-configuracion-repositorios-ecr.md)). Cuentan todos los merges, también los de documentación. Hasta el 06/12 cada merge subía 3 artefactos por servicio (la imagen, un índice y una attestation de provenance), así que la ventana real era de 3 o 4 merges; desde ese día el build usa `--provenance=false` y cada merge sube 1 sola imagen. Las versiones anteriores al cambio siguen ocupando 3 lugares hasta que expiran. Para ver qué hay:

  ```bash
  aws ecr describe-images --repository-name tero-catalog \
    --query 'sort_by(imageDetails,&imagePushedAt)[].[imageTags[0],imagePushedAt]' --output table
  ```

- **No revierte la base de datos:** si una versión cambió el esquema o los datos, volver a la imagen anterior no lo deshace. Hasta hoy ninguna versión migra esquemas.
- **No revierte cambios de infraestructura:** el Terraform que se aplica es siempre el de `main`.
- **Las versiones con tag `v*` se conservan siempre:** una regla de la lifecycle policy las excluye de la de los 10 ([ADR-0013](adr/ADR-0013-configuracion-repositorios-ecr.md)). `v1.0.0` (`fa4f598`) se puede usar como destino del rollback sin importar cuántos merges pasen. Para marcar una versión nueva, se agrega el tag en ECR sobre el mismo manifest de la imagen del SHA, en los 6 repos. `--image-digest` hace que ECR rechace el cambio si el manifest no es exactamente el mismo, en lugar de crear una copia:

  ```bash
  SHA=<sha-completo>; TAG=<v1.1.0>; TYPES="application/vnd.oci.image.index.v1+json application/vnd.docker.distribution.manifest.list.v2+json application/vnd.oci.image.manifest.v1+json application/vnd.docker.distribution.manifest.v2+json"
  for R in tero-catalog tero-cart tero-orders tero-checkout tero-ui tero-admin; do
    IMG=$(aws ecr batch-get-image --repository-name $R --image-ids imageTag=$SHA --accepted-media-types $TYPES --output json)
    aws ecr put-image --repository-name $R --image-tag $TAG \
      --image-manifest "$(echo "$IMG" | jq -r '.images[0].imageManifest')" \
      --image-manifest-media-type "$(echo "$IMG" | jq -r '.images[0].imageManifestMediaType')" \
      --image-digest "$(echo "$IMG" | jq -r '.images[0].imageId.imageDigest')" \
      --query image.imageId.imageDigest --output text
  done
  ```

## Prueba

Hecha en dev el 06/12/2026, con el workflow recién mergeado (PR [#162](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/162)). La versión actual era **`v1.0.0`** (`fa4f598`, el merge del #162, ya promovida a prod) y la anterior, la del merge del #161 (`7a151ea`). Se volvió dev a la anterior y después de vuelta a `v1.0.0`, con el mismo workflow.

| Paso | Run | Resultado | Capturas |
| --- | --- | --- | --- |
| Tag `v1.0.0` sobre `fa4f598` y Release con las notas de la versión | — | Tag anotado y Release publicado | [01](rollback/01-release-v1.0.0.png) |
| Rollback de dev a `7a151ea` | Rollback #1 (5 min 24 s) | Las 6 imágenes encontradas en ECR; los 6 services con `7a151eae…`; Newman 7/7 | [02](rollback/02-formulario-rollback-a-7a151ea.png), [03](rollback/03-run-rollback-a-7a151ea.png), [04](rollback/04-validacion-imagenes-ecr-7a151ea.png), [05](rollback/05-verificacion-services-7a151ea.png), [06](rollback/06-newman-rollback-7a151ea.png) |
| Vuelta de dev a `v1.0.0` | Rollback #2 (5 min 43 s) | Las 6 imágenes encontradas en ECR; los 6 services con `fa4f5984…`; Newman 7/7 | [07](rollback/07-formulario-vuelta-a-v1.0.0.png), [08](rollback/08-run-vuelta-a-v1.0.0.png), [09](rollback/09-validacion-imagenes-ecr-v1.0.0.png), [10](rollback/10-verificacion-services-v1.0.0.png), [11](rollback/11-newman-vuelta-a-v1.0.0.png) |

Qué se ve en los dos runs:

- **El Terraform fue el de `main`:** los dos runs muestran `fa4f598 main` como commit del run; solo la imagen cambió. El paso "Confirmar que se dispara desde main" queda salteado porque la condición para fallar no se cumplió.
- **La validación previa funcionó:** "Confirmar que las 6 imágenes siguen en ECR" listó las 6 imágenes del SHA pedido antes del `apply` (unos 10 s en total).
- **La verificación es la que prueba el rollback:** después del `apply`, cada service corría la imagen del SHA pedido, sin rollback del circuit breaker.
- **Newman pasó en las dos versiones:** el flujo de compra funciona tanto en `7a151ea` como en `v1.0.0`, que solo difieren en documentación y en el workflow.
- **Dev quedó otra vez en `v1.0.0`**, igual que test y prod: `main` y lo que corre coinciden, así que no hizo falta un revert.

### 1. Release `v1.0.0`

![Release v1.0.0 sobre fa4f598, con la lista de PRs](rollback/01-release-v1.0.0.png)

### 2. Rollback de dev a la versión anterior (`7a151ea`)

![Formulario de Run workflow: main, dev y el SHA de la versión anterior](rollback/02-formulario-rollback-a-7a151ea.png)

![Run Rollback #1 en verde: validación y despliegue](rollback/03-run-rollback-a-7a151ea.png)

![Las 6 imágenes de 7a151ea siguen en ECR](rollback/04-validacion-imagenes-ecr-7a151ea.png)

![Los 6 services de dev corren 7a151ea](rollback/05-verificacion-services-7a151ea.png)

![Newman 7/7 contra dev con la versión anterior](rollback/06-newman-rollback-7a151ea.png)

### 3. Vuelta de dev a `v1.0.0` (`fa4f598`)

![Formulario de Run workflow: main, dev y el SHA de v1.0.0](rollback/07-formulario-vuelta-a-v1.0.0.png)

![Run Rollback #2 en verde](rollback/08-run-vuelta-a-v1.0.0.png)

![Las 6 imágenes de v1.0.0 siguen en ECR](rollback/09-validacion-imagenes-ecr-v1.0.0.png)

![Los 6 services de dev corren v1.0.0](rollback/10-verificacion-services-v1.0.0.png)

![Newman 7/7 contra dev con v1.0.0](rollback/11-newman-vuelta-a-v1.0.0.png)
