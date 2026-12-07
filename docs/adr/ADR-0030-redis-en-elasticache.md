# ADR-0030: Redis en ElastiCache, un replication group de un nodo, cifrado y apagado por defecto

- **Estado:** Aceptada
- **Fecha:** 2026-12-01
- **Decisores:** @Mariocgf
- **Tarea / PRs:** S3-02 (#36), PR #135. Aporta a S4-14 (#66), que cierra el PR del ALB (S3-05) con la URL del ALB. Lo usa S3-11 (checkout)

## Contexto

- Solo checkout usa Redis. En local es un contenedor `redis:7-alpine` y checkout se conecta con `RETAIL_CHECKOUT_PERSISTENCE_PROVIDER=redis` y `RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL=redis://redis:6379` (`docker-compose.yml`).
- Lo que guarda checkout es el checkout en curso: `RedisCheckoutRepository` solo hace `set`, `get` y `del`, sin vencimiento. Si se pierde, el usuario vuelve a armar el checkout; el carrito vive en otro servicio.
- La letra marca como problema que "la base de datos y Redis están publicados en puertos de la máquina anfitriona". Los security groups ([ADR-0011](ADR-0011-security-groups.md)) ya tienen uno para Redis: el puerto 6379 solo se abre desde el SG de ECS.
- El modelo de responsabilidad compartida del teórico (T04.1) deja del lado del cliente el "cifrado de los datos / servicios (SSL/HTTPS)".
- checkout ya soporta TLS sin cambios de código: usa `ioredis`, y `checkout.module.ts` detecta el esquema `rediss://` y lo informa en el log de arranque ("Using redis persistence with TLS").
- Los laboratorios del curso no tienen un laboratorio de ElastiCache. Se toma el mismo criterio que para RDS ([ADR-0026](ADR-0026-postgres-en-rds.md)): servicio gestionado, en subredes privadas, con un toggle para no pagar mientras no se usa.

## Decisión

1. **ElastiCache para Redis OSS 7.1** en el módulo `infra/modules/redis`, con un `aws_elasticache_replication_group` de **un solo nodo**:
   - nodo `cache.t4g.micro`;
   - `num_cache_clusters = 1`, sin failover automático y sin Multi-AZ;
   - un `aws_elasticache_subnet_group` con las 2 subredes privadas y el SG `redis`.
   - Se usa el replication group y no `aws_elasticache_cluster` porque, para Redis, solo el replication group permite cifrado en reposo y en tránsito. ElastiCache cobra por hora de nodo, así que con un nodo del mismo tipo el costo es el mismo.
2. **Cifrado en reposo y en tránsito**:
   - `at_rest_encryption_enabled = true`. Con `engine = "redis"` el valor por defecto es `false`, por eso va explícito;
   - `transit_encryption_enabled = true` con `transit_encryption_mode = "required"`: el servidor rechaza las conexiones sin TLS;
   - desde la versión 7.0.5, el cifrado en tránsito se puede cambiar sin recrear el recurso.
3. **Sin `auth_token`**. El control de acceso es el SG, que solo deja entrar a lo que tenga el SG de ECS (las tasks).
4. **Toggle `enable_redis`**, con `count` en el módulo y por defecto `false`, igual que RDS:
   - `prod.tfvars` lo pone en `true`;
   - en dev se prende cuando checkout lo necesita;
   - los outputs `redis_endpoint` y `redis_url` usan `one(module.redis[*]...)` y quedan en `null` cuando está apagado.
5. **Snapshots por ambiente** con `redis_snapshot_retention_limit`: 0 (sin backups) por defecto y 1 día en prod. Es estado efímero, así que no hace falta una retención más larga ni un snapshot final.
6. **El output `redis_url` ya viene con `rediss://`** (`rediss://<host>:6379`), listo para `RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL`. Así nadie tiene que acordarse de agregar la "s" a mano.
7. **Outputs con descripción (S4-14)**: todos los outputs del root, de `infra/global` y de los módulos tienen `description`, y los nuevos de Redis también. S4-14 se cierra en el PR del ALB (S3-05), que suma el output `alb_url`.

## Alternativas consideradas

| Opción | A favor | En contra |
| --- | --- | --- |
| **Replication group de 1 nodo, cifrado (elegida)** | Cifrado en reposo y en tránsito; servicio gestionado; checkout no cambia; el mismo costo que un cluster de 1 nodo | Más argumentos para configurar; para probar con `redis-cli` hace falta `--tls` |
| `aws_elasticache_cluster` (1 nodo) | Recurso más simple | No permite cifrado: la conexión queda en texto plano dentro de la VPC |
| Redis como task de ECS | Sin servicio extra; igual que el compose | Hay que operarlo nosotros (parches, reinicios); sin TLS salvo que se configure a mano |
| Motor Valkey en lugar de Redis OSS | Compatible con el protocolo de Redis; cifrado en reposo activo por defecto | En local se usa `redis:7`; se prefiere el mismo motor en todos los ambientes |
| Agregar `auth_token` | Una segunda barrera además del SG | La contraseña tendría que ir dentro de la URL de checkout, como un secreto más que manejar y rotar |

## Consecuencias

- **Lo bueno:**
  - Redis no se puede alcanzar desde internet y el tráfico viaja cifrado;
  - prender o apagar Redis es un booleano versionado en el `.tfvars`;
  - checkout recibe la URL lista desde un output.
- **Lo que aceptamos:**
  - un solo punto de falla, sin réplica;
  - cualquier recurso con el SG de ECS puede conectarse a Redis, porque no hay AUTH (en las pruebas, un CloudShell con ese SG llegó a Redis);
  - con `enable_redis = false` se pierden los checkouts en curso de dev.
- **Qué haría cambiar esta decisión:**
  - necesidad de alta disponibilidad: subir `num_cache_clusters` a 2 y activar failover y Multi-AZ;
  - exigir autenticación: agregar `auth_token_wo`, que no queda en el state, y pasar la URL de checkout a Secrets Manager.
- **Pendientes:**
  - ~~En S3-11, checkout necesita `RETAIL_CHECKOUT_PERSISTENCE_PROVIDER=redis` y `RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL` con el valor del output `redis_url`.~~ Hecho en #144.
  - ~~Antes de desplegar checkout en dev (S3-11), poner `enable_redis = true` en `dev.tfvars`. Un `apply` sin ese valor, o el `apply` desde el pipeline (S3-19), destruye Redis.~~ Hecho en #142.
  - ~~Test queda sin Redis hasta que se levante el ambiente: en S4-01, poner `enable_redis = true` en `test.tfvars`.~~ Hecho en #154.

## Uso de IA

Redactado con apoyo de Claude (Anthropic) a partir de la implementación del PR. Las decisiones las tomó y revisó @Mariocgf.
