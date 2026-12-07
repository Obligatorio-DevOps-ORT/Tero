# ADR-0024: Logs de los servicios en CloudWatch Logs, con un log group por servicio y ambiente

- **Estado:** Aceptada
- **Fecha:** 2026-11-29
- **Decisores:** @RominaRamon10, @Mariocgf (confirmó nombres, `logConfiguration` y execution role en el PR #121)
- **Tarea / PRs:** S3-12 (#46), PR #121 (revisado por @nicokuro y @Mariocgf). Lo usa S3-04 (task definitions de ECS)

## Contexto

- La letra (sección 8) pide "centralizar los logs de todos los servicios en una plataforma única, con formato estructurado que permita búsquedas y filtros". El formato ya está resuelto: desde [ADR-0023](ADR-0023-formato-comun-de-logs.md) los 6 servicios escriben una línea JSON por evento en stdout. Falta la plataforma.
- En Fargate las tasks son efímeras. Si una task se cae y ECS la reemplaza, lo que escribió en stdout se pierde con ella, salvo que los logs salgan del contenedor mientras corre.
- El resto de la observabilidad va a CloudWatch: Container Insights ([ADR-0018](ADR-0018-container-insights.md)), el dashboard (S4-06), las alarmas (S4-07) y la Lambda de alertas (S4-08).
- Los tres ambientes comparten una cuenta AWS ([ADR-0014](ADR-0014-cuenta-aws-propia.md)), cada uno en su workspace ([ADR-0006](ADR-0006-workspaces-por-ambiente.md)). Los nombres tienen que distinguir el ambiente.
- Créditos limitados: en CloudWatch Logs se paga sobre todo por GB ingerido (aprox. USD 0,50/GB) y, en menor medida, por GB guardado por mes (aprox. USD 0,03/GB).

## Decisión

1. **Driver `awslogs` en cada task definition.** ECS envía a CloudWatch Logs todo lo que el contenedor escribe en stdout y stderr. No se cambia el código de los servicios ni se agregan contenedores.
2. **Los log groups los crea Terraform**, con el módulo `infra/modules/logs`: uno por servicio y por ambiente, con `for_each` sobre un `set(string)` (mismo criterio que los repos ECR en [ADR-0012](ADR-0012-repositorios-ecr-compartidos.md)). Nombre: **`/ecs/tero-<env>/<servicio>`**.
   - `/ecs/` sigue la convención de CloudWatch, que organiza los log groups como rutas (`/aws/lambda/...`, `/aws/ecs/containerinsights/...`).
   - `tero-<env>` es el mismo prefijo de ambiente que usa el resto de `infra/` (`tero-dev`, `tero-dev-vpc`, `tero-dev-ecs-sg`).
   - `<servicio>` sale de la misma lista que `infra/global`: `catalog`, `cart`, `orders`, `checkout`, `ui` y `admin`.
   - Ejemplos: `/ecs/tero-dev/catalog`, `/ecs/tero-prod/cart`.
3. **Retención por ambiente desde los `.tfvars`**, con la variable `log_retention_days` sin valor por defecto, para que cada ambiente esté obligado a definirla: **dev 7 días, test 7 días, prod 30 días**. El módulo valida que el valor sea uno de los que acepta CloudWatch (1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180 o 365), para que un error falle en el `plan` y no en el `apply`.
4. **Clase `STANDARD`**, declarada explícitamente en el módulo.
5. **Output `log_group_names`**: un mapa servicio → nombre del log group (por ejemplo, `catalog = "/ecs/tero-dev/catalog"`), para usar en las task definitions.
6. **Opciones del `logConfiguration`**, que se aplican en S3-04 (ejemplo para catalog):

   ```hcl
   logConfiguration = {
     logDriver = "awslogs"
     options = {
       "awslogs-group"         = module.logs.log_group_names["catalog"]
       "awslogs-region"        = var.aws_region
       "awslogs-stream-prefix" = "catalog"
       "mode"                  = "non-blocking"
       "max-buffer-size"       = "25m"
     }
   }
   ```

   - Sin `awslogs-create-group`: el log group ya existe porque lo crea Terraform.
   - Cada task escribe en su propio stream: `catalog/<nombre-del-contenedor>/<id-de-la-task>`.
   - El módulo de servicios de ECS recibe el nombre del log group como variable, desde `module.logs.log_group_names["<servicio>"]`. Al usar el output, Terraform crea el log group antes que la task definition.
   - El *execution role* de las tasks lleva la política administrada `AmazonECSTaskExecutionRolePolicy`, que permite `logs:CreateLogStream` y `logs:PutLogEvents` pero **no** `logs:CreateLogGroup`: por eso los log groups tienen que existir antes y no se usa `awslogs-create-group`. Para los secretos de S3-03 se le suma una política inline con `secretsmanager:GetSecretValue` sobre los ARN de los secretos, que la administrada no incluye.

## Alternativas consideradas

### Cómo enviar los logs

| Opción | A favor | En contra |
| --- | --- | --- |
| **Driver `awslogs` (elegida)** | Viene incluido en ECS: unas líneas en la task definition, sin contenedores ni costo extra | Un solo destino (CloudWatch) y sin transformar los logs en el camino |
| FireLens (Fluent Bit como sidecar) | Permite varios destinos y filtrar o transformar los logs | Un contenedor más por task (CPU, memoria, configuración) para algo que no necesitamos |
| SDK de CloudWatch dentro de cada servicio | Control total desde el código | Ata la aplicación a AWS y obliga a cambiar 6 servicios en 4 lenguajes |
| Loki/Grafana u otra plataforma | Herramientas muy usadas | Otra plataforma para levantar y mantener; las alarmas y el dashboard ya van a CloudWatch |

### Quién crea los log groups

| Opción | A favor | En contra |
| --- | --- | --- |
| **Terraform (elegida)** | Queda en el código, como pide la letra (sección 7), con retención definida y se borra con `terraform destroy` | Hay que coordinar los nombres con las task definitions |
| ECS al arrancar (`awslogs-create-group = true`) | Cero código | Queda fuera de Terraform, con retención "nunca expira" (se acumula y se cobra para siempre), y el rol necesita además `logs:CreateLogGroup` |

### Cuántos log groups y cómo se llaman

| Opción | A favor | En contra |
| --- | --- | --- |
| **Uno por servicio y ambiente, `/ecs/tero-<env>/<servicio>` (elegida)** | Filtros de métrica y alarmas por servicio (S4-07); ambientes separados; mismo estilo que los log groups que crea AWS | Las barras difieren del estilo con guiones del resto de `infra/` |
| Uno por servicio y ambiente, `tero-<env>-<servicio>` | Idéntico al estilo de nombres de `infra/` | En la lista de CloudWatch queda mezclado con los grupos de AWS, que usan rutas |
| Un solo log group por ambiente | Menos recursos | Mezcla los 6 servicios: no se puede dar una retención distinta a cada uno y las alarmas por servicio quedan más complicadas |

### Retención

| Opción | A favor | En contra |
| --- | --- | --- |
| **Por ambiente desde los `.tfvars` (elegida)** | Prod guarda más que dev y test sin gastar donde casi no se mira; mismo patrón que [ADR-0018](ADR-0018-container-insights.md) | En dev y test solo hay una semana de historia |
| La misma en los tres ambientes | Más simple | O gasta de más en dev y test, o guarda de menos en prod |
| Sin retención ("nunca expira") | Nunca se pierde nada | El almacenamiento crece y se cobra sin límite |

### Modo de entrega (`mode`)

| Opción | A favor | En contra |
| --- | --- | --- |
| **`non-blocking` con buffer de 25 MB (elegida)** | Si CloudWatch no responde, el servicio sigue atendiendo | Si el buffer se llena, se pierden líneas de log |
| `blocking` | No se pierde ninguna línea | Si CloudWatch no responde, el servicio puede quedar trabado al escribir un log |

Lo declaramos explícito para no depender del valor por defecto.

### Clase y cifrado

| Opción | A favor | En contra |
| --- | --- | --- |
| **`STANDARD`, cifrado por defecto de CloudWatch (elegida)** | Admite filtros de métrica, que necesitan las alarmas de S4-07; los logs ya se guardan cifrados con una clave administrada por AWS | Más caro de ingerir que Infrequent Access |
| `INFREQUENT_ACCESS` | Ingesta más barata | No admite filtros de métrica ni alarmas sobre los logs |
| Clave KMS propia | Control de la clave y de quién la usa | Costo mensual por clave y permisos extra en el rol de las tasks; no lo pide la letra |

## Consecuencias

- **Lo bueno:**
  - Los logs sobreviven a las tasks y quedan centralizados por servicio y ambiente, con búsquedas en **Logs Insights**, que reconoce los campos del JSON de [ADR-0023](ADR-0023-formato-comun-de-logs.md). Por ejemplo: `fields @timestamp, service, msg | filter level = "ERROR" | sort @timestamp desc`.
  - Toda la configuración está en Terraform, con valores por ambiente en los `.tfvars`.
  - Deja la base para las alarmas con filtros de métrica sobre `level = "ERROR"` o `duration_ms` (S4-07) y para el dashboard (S4-06).
- **Lo que aceptamos:**
  - Con `non-blocking` se pueden perder líneas si CloudWatch no responde por un rato. Preferimos que la tienda siga vendiendo.
  - En dev y test hay solo 7 días de logs.
  - **Excepción de Semgrep:** la regla `aws-cloudwatch-log-group-unencrypted` pide una clave KMS propia. Se suprime con `nosemgrep` en `infra/modules/logs/main.tf`, con referencia a este ADR: los logs ya se guardan cifrados con la clave administrada por AWS y, por [ADR-0023](ADR-0023-formato-comun-de-logs.md), no incluyen body, cookies, headers, IP ni valores de las consultas. Es un insumo para el registro de hallazgos de S4-16.
  - **Sin NAT no llegan los logs.** Las tasks corren en subredes privadas y necesitan salida a internet para llegar a CloudWatch Logs. Con el NAT apagado ([ADR-0010](ADR-0010-salida-internet-subredes-privadas.md)) tampoco pueden bajar la imagen de ECR, así que el NAT se prende antes de desplegar.
  - **`cart` y `carts`:** el log group se llama `/ecs/tero-<env>/cart`, como el repo ECR, pero dentro del JSON el campo es `"service":"carts"`, como el nombre del servicio en la red ([ADR-0012](ADR-0012-repositorios-ecr-compartidos.md)). En Logs Insights se puede filtrar por cualquiera de los dos. En `infra/` la clave es `cart` en todos lados (ECR, log group y servicio de ECS); solo el nombre de Service Connect es `carts`, porque es el que llama ui (`http://carts:8080`).
- **Qué haría cambiar esta decisión:**
  - Mandar los logs a más de un destino o transformarlos antes de guardarlos → FireLens.
  - Que el costo de ingesta pese frente a los créditos → bajar el volumen de logs o pasar a `INFREQUENT_ACCESS` los servicios que no tengan alarmas.
  - Que la auditoría pida guardar más tiempo o con una clave propia → subir `log_retention_days` en prod o agregar KMS.
- **Pendientes:**
  - ~~S3-04: `logConfiguration` de cada task definition con estos valores, y `GIN_MODE=release` en catalog y orders para que Gin no escriba líneas `[GIN-debug]` en texto.~~ Hecho en #141.
  - ~~Después del primer despliegue en dev (S3-10): verificar que lleguen los logs de los 6 servicios con la consulta de Logs Insights de arriba y guardar una captura como evidencia. Quedó anotado en el issue de S3-10 (#44).~~ Hecho en #44; capturas 06–08 en [`docs/observabilidad/`](../observabilidad/README.md) (#157).

## Uso de IA

El análisis de opciones, el módulo de Terraform y la redacción de este ADR se hicieron con apoyo de Claude (Anthropic). Las decisiones las tomó Cont./Obs., entre ellas el formato de nombres `/ecs/tero-<env>/<servicio>`, elegido después de compararlo con el estilo `tero-<env>-<servicio>` del resto de `infra/`. Los cambios los aplicó y probó Cont./Obs.: `terraform fmt` y `terraform validate` en local, y en el PR los `Terraform plan`: `global` sin cambios, dev con los 6 log groups a crear, y test y prod con esos mismos 6 log groups más la red y el cluster, porque esos ambientes todavía no están aplicados. En ninguno hay recursos a modificar ni a destruir. 
El hallazgo de Semgrep (`aws-cloudwatch-log-group-unencrypted`) se reprodujo, se analizó y se registró como excepción justificada en este mismo ADR.
