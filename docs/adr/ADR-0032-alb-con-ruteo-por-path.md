# ADR-0032: Un ALB por ambiente, con admin ruteado por path en el mismo listener

- **Estado:** Aceptada
- **Fecha:** 2026-12-01
- **Decisores:** @Mariocgf
- **Tarea / PRs:** S3-05 (#39) y S4-14 (#66), PR #139. Lo usan S3-11 (servicios ui y admin) y S3-09 (deploy)

## Contexto

- Hay dos servicios que se exponen a internet: **ui** (la tienda) y **admin** (el panel). Los dos escuchan en el 8080 y tienen `GET /health` (`src/ui/src/app.ts:32`, `src/admin/src/app.ts:170`). En local, el compose publica ui en el 8080 y admin en el 8081 (`docker-compose.yml`).
- Los security groups ([ADR-0011](ADR-0011-security-groups.md)) ya asumen un ALB: el SG `alb` abre **solo el 80** desde internet (`infra/modules/network/security_groups.tf:53`) y sale al 8080 hacia el SG `ecs`. El módulo `network` ya exporta `public_subnet_ids` y `alb_sg_id`.
- No tenemos dominio propio ni Route53: la única dirección pública es el DNS que AWS le asigna al ALB. Sin dominio no hay certificado de ACM, así que el listener es HTTP.
- Las tasks corren en Fargate con `awsvpc`, así que cada una tiene su propia IP y no hay instancias EC2 para registrar.
- **El problema es cómo llegar a admin por el mismo ALB.** El front de admin llama a rutas absolutas: `/auth/login`, `/auth/logout`, `/auth/me` (`src/admin/public/index.html:255`, `267`, `415`) y `/admin/api/*` (`290`, `339`, `360`). Una regla solo por `/admin/*` no alcanza, porque el login iría a ui.
- Lo que hace posible el ruteo por path, verificado en el código:
  - admin tiene un catch-all (`app.get('*')`, `src/admin/src/app.ts:173`) que devuelve `index.html` para cualquier ruta, así que `GET /admin` ya sirve el panel;
  - el `index.html` de admin no tiene recursos locales: CSS y JS van inline y las fuentes vienen de Google Fonts;
  - la cookie `token` no define `path` (`src/admin/src/app.ts:84`), así que vale para todo el dominio;
  - ui solo usa `/api/catalog`, `/api/carts`, `/api/checkout`, `/api/orders`, sus archivos estáticos y `/health` (`src/ui/src/app.ts:25-32`). No usa `/admin` ni `/auth`.
- Material del curso: el laboratorio *T06 › 01-ECS › 04-LoadBalancing-AutoScaling* comparte un ALB entre dos servicios de ECS con reglas por path (`/app1*`, `/app2*`), y *T05 › 02-Proyecto-WebApp › 04-Escalar* arma el ALB en Terraform (balanceador, target group y listener). El teórico T04.1 define el ALB como el balanceador de capa 7 que dirige el tráfico "en función del contenido de la solicitud".

## Decisión

1. **Un ALB por ambiente** en el módulo `infra/modules/alb`, público (`internal = false`), en las 2 subredes públicas y con el SG `alb` de `network`. El módulo no crea su propio SG: las reglas siguen en un solo lugar.
2. **Dos target groups, `ui` y `admin`**, con `for_each` sobre los nombres:
   - `target_type = "ip"`, que es lo que exige Fargate;
   - puerto 8080 y HTTP;
   - health check en `/health`, que espera un 200, cada 15 s, con 2 checks para quedar healthy y 3 para unhealthy. Con los valores por defecto del provider de Terraform (30 s y 3 checks), una task nueva tarda unos 90 s en recibir tráfico; así tarda unos 30 s;
   - `deregistration_delay = 30`: por defecto son 300 s de drenaje en cada deploy.
3. **Un listener HTTP en el 80.** Por defecto va a **ui**. Una regla con prioridad 10 manda a **admin** las rutas `["/admin", "/admin/*", "/auth/*"]`:
   - `/admin` va aparte porque `/admin/*` exige la barra: sin ese valor, `http://<dns>/admin` caería en ui y daría 404;
   - las rutas son la variable `admin_paths`, con una validación de 5 valores como máximo, que es el límite de AWS por regla.
4. **El panel queda en `http://<dns-del-alb>/admin`** y la tienda en `http://<dns-del-alb>/`. No hace falta cambiar código en ui ni en admin.
5. **`drop_invalid_header_fields = true`**: el ALB descarta requests con headers mal formados (una defensa contra *request smuggling*). No tiene costo.
6. **`deletion_protection`** se controla con `alb_deletion_protection`: `false` por defecto y `true` en `prod.tfvars`, igual que la base de datos en [ADR-0026](ADR-0026-postgres-en-rds.md).
7. **Outputs** `alb_dns_name` y `alb_target_group_arns` (un mapa `ui`/`admin`), para el bloque `load_balancer` de los servicios de ECS. Además, **`alb_url`** (`http://<dns>`) con la URL lista para abrir, que es lo que pide S4-14 (#66) con "URL del ALB". Es el mismo patrón que el output `url` del laboratorio *T05 › 04-Escalar*.
8. **El NAT sigue apagado en `dev.tfvars`**, como dice [ADR-0010](ADR-0010-salida-internet-subredes-privadas.md). Se prende con `-var enable_nat_gateway=true` cuando se prueba en dev.

## Alternativas consideradas

| Opción | A favor | En contra |
| --- | --- | --- |
| **Ruteo por path en el listener 80 (elegida)** | Un solo listener; el SG no cambia; sin cambios de código; es el patrón del laboratorio de T06 | El ALB depende de los nombres de las rutas de admin: si ui algún día usa `/auth`, chocan |
| Listener en otro puerto (8081, como el compose) | Admin queda separado de la tienda; no depende de las rutas | Un listener más y una regla nueva de entrada desde `0.0.0.0/0` en el SG `alb`: más superficie expuesta |
| Ruteo por host (`admin.<dominio>`) | La separación más limpia | Necesita un dominio y Route53, que no tenemos |
| Regla solo por `/admin/*` | La regla más simple | No funciona: el login (`/auth/*`) iría a ui |
| Un ALB por servicio | Aislamiento total | El doble de costo fijo por hora para dos servicios chicos |

## Consecuencias

- **Lo bueno:**
  - una sola URL pública por ambiente, con la tienda y el panel detrás;
  - deploys más rápidos por el drenaje corto y el health check más ágil;
  - los servicios del PR de S3-11 solo necesitan el ARN de su target group.
- **Lo que aceptamos:**
  - **solo HTTP**, que ya acepta [ADR-0011](ADR-0011-security-groups.md) hasta tener dominio. La consecuencia es que el usuario y la contraseña del login de admin viajan sin cifrar. Semgrep lo marca con `insecure-load-balancer-tls-version`, y se suprime con `nosemgrep` en el listener de `infra/modules/alb/main.tf`. SonarQube Cloud lo marca con `terraform:S5332` y se acepta ahí con un comentario que apunta a este ADR, como define el [ADR-0028](ADR-0028-calidad-con-sonarqube-cloud.md);
  - **admin queda expuesto a internet** en `/admin`. Restringirlo (por IP o con un componente delante) sigue pendiente, como dice [ADR-0011](ADR-0011-security-groups.md);
  - **sin access logs del ALB**: el laboratorio de Checkov (*T09 › 05-IaCSecurity*) lo marca como `CKV_AWS_91` y Semgrep como `aws-elb-access-logs-not-enabled`. Hace falta un bucket S3 con una policy para el servicio de ELB, y queda fuera de este PR para no agrandarlo en la semana de la entrega. Se suprime con `nosemgrep` en el `aws_lb` de `infra/modules/alb/main.tf`, y en SonarQube Cloud (`terraform:S6258`) se acepta con un comentario, igual que el anterior. Los dos casos son insumo para el registro de hallazgos de S4-16;
  - **el ALB no tiene toggle**, a diferencia de NAT, RDS y Redis. Cuesta unos USD 16 por mes por ambiente aunque no tenga tráfico, y un `apply` en test o prod también lo crea. Es la puerta de entrada del ambiente y de él dependen los servicios de ui y admin, así que el costo se controla apagando el ambiente completo (`terraform destroy` de dev entre la entrega y la defensa, S5-13). Si hiciera falta apagarlo solo, se agrega un `enable_alb` con `count`;
  - el acoplamiento entre la regla y las rutas de admin: si admin agrega una ruta absoluta nueva fuera de `/admin` o `/auth`, hay que sumarla a `admin_paths`.
- **Qué haría cambiar esta decisión:**
  - conseguir un dominio: listener 443 con certificado de ACM, redirección del 80 al 443 y, si conviene, ruteo por host para admin;
  - que ui empiece a usar `/auth` o `/admin`: pasar admin a otro puerto o a otro host.
- **Pendientes:**
  - ~~en S3-11, ui y admin usan `alb_target_group_arns["ui"]` y `["admin"]` en su bloque `load_balancer`;~~ Hecho en #144.
  - ~~cuando haya servicios corriendo en dev, poner `enable_nat_gateway = true` en `dev.tfvars`. Si no, un `apply` sin el flag destruye el NAT y las tasks nuevas no pueden bajar la imagen ni leer los secretos.~~ Hecho en #142.
- **Mejoras futuras (no se hicieron):**
  - activar los access logs del ALB en un bucket S3 y sacar el `nosemgrep` del `aws_lb`.

## Uso de IA

Redactado con apoyo de Claude (Anthropic) a partir de la implementación del PR y de los laboratorios del curso. Las decisiones las tomó y revisó @Mariocgf.
