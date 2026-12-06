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

## 2. Revert con PR: que `main` vuelva a coincidir

Después del rollback, `main` sigue teniendo la versión con el error. Si alguien mergea cualquier cosa, el pipeline vuelve a desplegar el último commit de `main`, con el error incluido. Por eso, enseguida:

1. Botón **Revert** en el PR mergeado de la versión con el error (o `git revert -m 1 <sha-del-merge>` en una rama nueva).
2. PR, revisión y merge, como cualquier cambio. El pipeline despliega el código anterior con un SHA nuevo y lo promueve a test y, con aprobación, a prod.

Los pasos detallados, y cómo recuperar el cambio más adelante (revirtiendo el revert), están en [Cómo revertir un despliegue](procedimientos-alarmas.md#cómo-revertir-un-despliegue).

## Límites

- **Hasta 10 merges atrás:** ECR conserva las 10 últimas imágenes de cada servicio ([ADR-0013](adr/ADR-0013-configuracion-repositorios-ecr.md)). Cuentan todos los merges, también los de documentación. Para ver qué hay:

  ```bash
  aws ecr describe-images --repository-name tero-catalog \
    --query 'sort_by(imageDetails,&imagePushedAt)[].[imageTags[0],imagePushedAt]' --output table
  ```

- **No revierte la base de datos:** si una versión cambió el esquema o los datos, volver a la imagen anterior no lo deshace. Hasta hoy ninguna versión migra esquemas.
- **No revierte cambios de infraestructura:** el Terraform que se aplica es siempre el de `main`.

## Prueba

La prueba en dev (rollback de `v1.0.0` a la versión anterior y vuelta a `v1.0.0`), con capturas, se suma a esta sección después del merge del workflow.
