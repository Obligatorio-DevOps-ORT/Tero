# Arquitectura general

Diagrama de la arquitectura de Tero en AWS (letra, sección 9.2), armado a partir de `infra/`. Estado al 07/12/2026.

Toda la infraestructura está en Terraform, en la cuenta propia en `us-east-2` ([ADR-0014](adr/ADR-0014-cuenta-aws-propia.md)), con dos roots:

- **`infra/global`:** lo compartido por los tres ambientes, que son los 6 repositorios de ECR ([ADR-0012](adr/ADR-0012-repositorios-ecr-compartidos.md)).
- **`infra/`:** un ambiente completo. Se aplica tres veces, una por workspace (`dev`, `test` y `prod`), cada una con su `.tfvars` ([ADR-0006](adr/ADR-0006-workspaces-por-ambiente.md), [ADR-0009](adr/ADR-0009-tfvars-por-ambiente.md)). Los tres ambientes tienen **los mismos recursos**; lo que cambia está en la [tabla de diferencias](#diferencias-entre-ambientes).

Lo único que no está en Terraform es el bucket S3 del state, cifrado y con bloqueo nativo: Terraform no puede guardar su estado en algo que todavía no creó, y la letra permite que esa sea la única pieza creada a mano ([ADR-0005](adr/ADR-0005-estado-remoto-s3.md)). Los cambios no se aplican a mano: **GitHub Actions** publica las imágenes en ECR y corre el `terraform apply` de dev, test y prod con la imagen del commit ([diagrama del pipeline](pipeline.md), [ADR-0034](adr/ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md), [ADR-0039](adr/ADR-0039-promocion-a-test-y-prod.md)).

Son dos diagramas: el primero muestra la red y los servicios de AWS de un ambiente; el segundo, qué servicio llama a cuál y dónde guarda sus datos.

## 1. Un ambiente en AWS

```mermaid
flowchart TB
    USR(["Usuario<br/>navegador"])
    DSC(["Discord<br/>canal de alertas"])

    subgraph AWS["Cuenta AWS · us-east-2"]
        direction TB

        subgraph GLB["Root infra/global · compartido por los 3 ambientes"]
            ECR[("ECR<br/>6 repositorios tero-*<br/>tag = SHA del commit<br/>y v* para las versiones")]
        end

        subgraph AMB["Root infra/ · un ambiente: dev, test o prod (workspace + .tfvars)"]
            direction TB

            subgraph VPC["VPC tero-ENV · 2 zonas de disponibilidad"]
                direction TB
                IGW["Internet Gateway"]

                subgraph PUB["Subredes públicas · AZ a y AZ b"]
                    ALB["ALB tero-ENV-alb<br/>HTTP :80"]
                    NAT["NAT Gateway<br/>uno solo, en la AZ a"]
                end

                subgraph PRIV["Subredes privadas · AZ a y AZ b"]
                    ECS["Cluster ECS tero-ENV · Fargate<br/>6 services con Service Connect<br/>catalog · cart · orders · checkout · ui · admin"]
                    RDS[("RDS Postgres 16<br/>catalogdb · cartdb · orders")]
                    RED[("ElastiCache Redis<br/>1 nodo, cifrado")]
                end
            end

            SM["Secrets Manager<br/>RDS · admin · webhook de Discord"]
            CW["CloudWatch<br/>logs · Container Insights<br/>alarmas · dashboard"]
            SNS["SNS<br/>tero-ENV-alertas"]
            LBD["Lambda tero-ENV-alertas<br/>Python 3.12, fuera de la VPC"]
        end
    end

    USR -- "HTTP :80" --> IGW
    IGW --> ALB
    ALB -- ":8080 · ui y admin" --> ECS
    ECS -- ":5432 · catalog, cart, orders y admin" --> RDS
    ECS -- ":6379 TLS · checkout" --> RED
    ECS -- "salida a internet" --> NAT
    NAT --> IGW
    ECS -. "baja las imágenes" .-> ECR
    ECS -. "credenciales al arrancar" .-> SM
    ECS -. "logs y métricas" .-> CW
    CW -- "alarma y vuelta a OK" --> SNS
    SNS --> LBD
    LBD -. "lee el webhook" .-> SM
    LBD -- "HTTPS" --> DSC

    classDef red fill:#e8f1fd,stroke:#2563eb,color:#1a1a1a
    classDef computo fill:#fff7e0,stroke:#b7791f,color:#1a1a1a
    classDef datos fill:#e9f7ef,stroke:#1e8449,color:#1a1a1a
    classDef observabilidad fill:#fde8e8,stroke:#c0392b,color:#1a1a1a
    classDef externo fill:#f2f2f2,stroke:#666666,color:#1a1a1a

    class IGW,ALB,NAT red
    class ECS computo
    class RDS,RED,ECR,SM datos
    class CW,SNS,LBD observabilidad
    class USR,DSC externo
```

En azul, la red; en amarillo, el cómputo; en verde, los datos, las imágenes y los secretos; en rojo, la observabilidad y las alertas. Las flechas punteadas son tráfico hacia servicios de AWS que no están en la VPC: no hay *VPC endpoints*, así que las tasks llegan a ECR, Secrets Manager y CloudWatch **a través del NAT** ([ADR-0010](adr/ADR-0010-salida-internet-subredes-privadas.md)).

| Parte | Qué es | Decisión |
| --- | --- | --- |
| **Red** | Una VPC por ambiente con 2 subredes públicas y 2 privadas, una por zona. Las públicas salen por el Internet Gateway; las privadas, por **un solo NAT** en la primera zona (más barato que uno por zona, a costo de que si cae esa zona las privadas se quedan sin salida) | [ADR-0008](adr/ADR-0008-modulo-de-red.md), [ADR-0010](adr/ADR-0010-salida-internet-subredes-privadas.md) |
| **Security groups** | Cuatro, con reglas entre SGs: el ALB recibe `:80` de internet y solo habla con ECS en `:8080`; ECS recibe del ALB y de sí mismo (las llamadas entre servicios); RDS (`:5432`) y Redis (`:6379`) solo aceptan conexiones de ECS | [ADR-0011](adr/ADR-0011-security-groups.md) |
| **ALB** | Público, en las subredes públicas, solo HTTP (no hay dominio para un certificado). Por defecto manda a `ui`; `/admin`, `/admin/*` y `/auth/*` van a `admin`. Los target groups chequean `GET /health` | [ADR-0032](adr/ADR-0032-alb-con-ruteo-por-path.md) |
| **ECS** | Un cluster Fargate por ambiente con los 6 services en las subredes privadas, sin IP pública, 1 task cada uno. Mezcla Fargate y Fargate Spot según el ambiente. Cada service tiene el *circuit breaker* con rollback | [ADR-0016](adr/ADR-0016-computo-fargate.md), [ADR-0017](adr/ADR-0017-capacity-providers.md), [ADR-0033](adr/ADR-0033-servicios-ecs-con-service-connect.md), [ADR-0036](adr/ADR-0036-otros-cinco-servicios-en-ecs.md) |
| **RDS** | Una instancia Postgres 16 para las tres bases, en las subredes privadas, cifrada y en una sola zona. La base `orders` la crea RDS; `catalogdb` y `cartdb`, la task `init-db` | [ADR-0026](adr/ADR-0026-postgres-en-rds.md) |
| **Redis** | ElastiCache, un *replication group* de un nodo, cifrado en reposo y en tránsito. Solo lo usa `checkout` | [ADR-0030](adr/ADR-0030-redis-en-elasticache.md) |
| **Secretos** | En Secrets Manager: la contraseña de RDS (la maneja RDS), las credenciales de admin y el webhook de Discord. Terraform crea el secreto sin el valor, así que el valor no queda en el state. ECS los inyecta como variables de entorno al arrancar la task; `admin` tiene su propio *execution role* porque es el único que lee el secreto de admin | [ADR-0027](adr/ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md), [ADR-0033](adr/ADR-0033-servicios-ecs-con-service-connect.md) |
| **ECR** | 6 repositorios compartidos por los tres ambientes, en el root `infra/global`: la misma imagen (tag = SHA) se promueve de dev a test y a prod. Se guardan las últimas 10 imágenes, y las que tienen un tag `v*` (por ejemplo `v1.0.0`) se conservan siempre, para poder volver a esas versiones con el [rollback](rollback.md) | [ADR-0012](adr/ADR-0012-repositorios-ecr-compartidos.md), [ADR-0013](adr/ADR-0013-configuracion-repositorios-ecr.md), [ADR-0039](adr/ADR-0039-promocion-a-test-y-prod.md) |
| **Logs** | Un log group por servicio y ambiente (`/ecs/tero-ENV/<servicio>`), con los logs en JSON | [ADR-0023](adr/ADR-0023-formato-comun-de-logs.md), [ADR-0024](adr/ADR-0024-logs-en-cloudwatch.md) |
| **Métricas y dashboard** | Container Insights da las métricas por servicio, y un dashboard de CloudWatch en Terraform las junta con las del ALB | [ADR-0018](adr/ADR-0018-container-insights.md), [ADR-0037](adr/ADR-0037-metricas-y-dashboard-de-cloudwatch.md) |
| **Alarmas y alertas** | Dos alarmas (un servicio sin tasks y errores 5xx en el ALB) publican en un tema SNS cuando se disparan y cuando vuelven a OK. Una Lambda suscrita al tema arma el mensaje y lo manda al canal de Discord. La Lambda está fuera de la VPC, así que sale a internet sin depender del NAT | [ADR-0031](adr/ADR-0031-lambda-de-alertas-a-discord.md), [ADR-0035](adr/ADR-0035-alarmas-de-cloudwatch.md), [ADR-0040](adr/ADR-0040-lambda-de-alertas-con-terraform.md) |

## 2. Servicios y datos

```mermaid
flowchart LR
    ALB["ALB"]

    subgraph SC["Service Connect · namespace tero-ENV · puerto 8080"]
        direction TB
        UI["ui"]
        ADM["admin"]
        CAT["catalog"]
        CRT["carts<br/><i>service cart</i>"]
        CHK["checkout"]
        ORD["orders"]
    end

    subgraph PG["RDS Postgres"]
        direction TB
        DBCAT[("catalogdb")]
        DBCRT[("cartdb")]
        DBORD[("orders")]
    end

    RED[("Redis")]

    ALB -- "por defecto" --> UI
    ALB -- "/admin, /admin/*, /auth/*" --> ADM

    UI -- "http://catalog:8080" --> CAT
    UI -- "http://carts:8080" --> CRT
    UI -- "http://checkout:8080" --> CHK
    UI -- "http://orders:8080" --> ORD
    CHK -- "http://orders:8080" --> ORD

    CAT --> DBCAT
    CRT --> DBCRT
    ORD --> DBORD
    CHK --> RED
    ADM -- "SQL directo" --> DBCAT
    ADM -- "SQL directo" --> DBORD

    classDef entrada fill:#e8f1fd,stroke:#2563eb,color:#1a1a1a
    classDef servicio fill:#fff7e0,stroke:#b7791f,color:#1a1a1a
    classDef datos fill:#e9f7ef,stroke:#1e8449,color:#1a1a1a

    class ALB entrada
    class UI,ADM,CAT,CRT,CHK,ORD servicio
    class DBCAT,DBCRT,DBORD,RED datos
```

- **Solo `ui` y `admin` reciben tráfico de afuera**, a través del ALB. Los otros cuatro solo se alcanzan desde adentro.
- **Las llamadas entre servicios usan Service Connect:** cada service se registra en el namespace del ambiente con un nombre corto, y los clientes lo llaman por `http://<nombre>:8080`. El service `cart` se registra como **`carts`**, que es el nombre que espera `ui` ([ADR-0033](adr/ADR-0033-servicios-ecs-con-service-connect.md)).
- **Los clientes se crean después de los servidores:** una task solo resuelve los nombres que existían cuando arrancó, así que Terraform crea `checkout` después de `orders`, y `ui` después de los otros cuatro ([ADR-0036](adr/ADR-0036-otros-cinco-servicios-en-ecs.md)).
- **`admin` no pasa por los otros servicios:** lee y escribe directo en `catalogdb` y `orders`, con el mismo usuario de RDS.

## Diferencias entre ambientes

Sale de `infra/envs/*.tfvars`; lo que no está en la tabla es igual en los tres.

| | dev | test | prod |
| --- | --- | --- | --- |
| **CIDR de la VPC** | `10.0.0.0/16` | `10.1.0.0/16` | `10.2.0.0/16` |
| **Tasks** | Fargate Spot | Fargate Spot | Fargate on-demand (`fargate_base = 1`) |
| **Container Insights, dashboard y alarma "sin tasks"** | Sí (excepción hasta la defensa) | No | Sí |
| **Alarma de 5xx del ALB y Lambda de alertas** | Sí | Sí | Sí |
| **Retención de logs** | 7 días | 7 días | 30 días |
| **Backups de RDS** | 1 día, sin snapshot final | 1 día, sin snapshot final | 7 días, con snapshot final y protección contra borrado |
| **Snapshots de Redis** | No | No | 1 día |
| **Protección contra borrado del ALB** | No | No | Sí |
| **Ventana para recuperar un secreto borrado** | Inmediato | Inmediato | 7 días |

Detalle de por qué test es más liviano y prod más protegido: [ADR-0017](adr/ADR-0017-capacity-providers.md), [ADR-0018](adr/ADR-0018-container-insights.md) y [ADR-0038](adr/ADR-0038-ambientes-test-y-prod.md). Prod queda **hibernado del 07/12 al 15/12** (sin el NAT ni los 6 services, y con RDS detenido) y se despierta para la defensa ([ADR-0038](adr/ADR-0038-ambientes-test-y-prod.md)).

Cómo llega una versión nueva a estos tres ambientes está en el [diagrama del pipeline](pipeline.md).
