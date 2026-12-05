# Tero - Aplicación de ejemplo

Tero es una tienda en línea basada en microservicios. Permite explorar un catálogo de productos por categoría, gestionar un carrito de compras, realizar el checkout y consultar órdenes. Incluye un panel de administración para gestionar productos y ver órdenes.

> Los nombres técnicos (servicios `catalog`, `carts`, `orders`, `checkout`, variables `RETAIL_*`, usuario de base de datos `retail_user`) se mantienen tal como los dejó el equipo de desarrollo original.

## Requisitos previos

Qué hace falta depende de lo que se quiera hacer. Para probar Tero en local alcanza con el primer grupo.

### Para correr Tero en local

| Herramienta | Versión mínima | Probado con | Para qué | Verificar con |
|---|---|---|---|---|
| [Docker Desktop](https://docs.docker.com/get-docker/) (incluye Docker Compose) | Docker 24, Compose v2.20 | Docker 29.9.3, Compose v5.7.0 | Construir las imágenes y levantar los 8 contenedores | `docker --version` y `docker compose version` |
| [Git](https://git-scm.com/downloads) | — | 2.52.0 | Clonar el repositorio | `git --version` |

### Para trabajar con la infraestructura en AWS

| Herramienta | Versión mínima | Probado con | Para qué | Verificar con |
|---|---|---|---|---|
| [Terraform](https://developer.hashicorp.com/terraform/install) | 1.17 ([ADR-0007](docs/adr/ADR-0007-version-terraform.md)) | 1.17.2 | Crear y modificar la infraestructura de `infra/` | `terraform version` |
| [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | v2 | 2.42.5 | Autenticarse contra la cuenta AWS del proyecto (región `us-east-2`) | `aws --version` |

Además hace falta acceso a la cuenta AWS del equipo:

#### Acceso a la cuenta de AWS

La infraestructura está en una cuenta AWS propia del equipo, en la región `us-east-2` ([ADR-0014](docs/adr/ADR-0014-cuenta-aws-propia.md)).

1. **Usuario propio en la cuenta.** Infra invita a cada integrante. Con ese usuario se entra a la consola web y a **AWS CloudShell** (el ícono `>_` de la barra superior de la consola): una terminal en el navegador con el AWS CLI ya configurado. Alcanza para todos los comandos `aws` de este README sin instalar nada.
2. **Para usar el AWS CLI o Terraform desde la PC**, además hacen falta claves de acceso de ese usuario:

   ```bash
   aws configure                 # pide Access Key ID, Secret Access Key, región (us-east-2) y formato (json)
   aws sts get-caller-identity   # muestra qué usuario está usando el CLI
   ```

   Las claves quedan en `~/.aws/credentials`, fuera del repositorio.

> ⚠️ **No usar las claves de `tero-ci`.** Son las del pipeline (están en los Secrets de GitHub), tienen permisos de administrador y no vencen ([ADR-0015](docs/adr/ADR-0015-credenciales-aws-ci.md)). Cada integrante usa su propio usuario, así cada acción queda registrada a nombre de quien la hizo.

| Mensaje del AWS CLI | Causa | Solución |
|---|---|---|
| `You must specify a region` | El CLI no toma la región de Terraform | `aws configure set region us-east-2` |
| `Unable to locate credentials` | No hay claves configuradas en esta PC | `aws configure`, o usar CloudShell |

### Para el flujo de trabajo del equipo

| Herramienta | Versión mínima | Probado con | Para qué | Verificar con |
|---|---|---|---|---|
| [GitHub CLI (gh)](https://cli.github.com/) | — | 2.103.3 | Crear PRs e issues y trabajar con el tablero desde la terminal | `gh --version` |

Para correr en local los tests funcionales (Newman) o las pruebas de la Lambda de alertas no hace falta instalar nada más: se corren con Docker. Ver [`tests/postman/README.md`](tests/postman/README.md) y [`lambda/alertas/README.md`](lambda/alertas/README.md).

### Notas para Windows

- Usar **Git Bash** (viene con Git for Windows) para todos los comandos de este README. Comandos como `grep`, `sed` u `openssl` no están disponibles en PowerShell ni en CMD.
- **Docker Desktop necesita WSL 2.** El instalador lo ofrece; si no, ver la [guía de Docker para Windows](https://docs.docker.com/desktop/setup/install/windows-install/).
- Docker Desktop tiene que estar **abierto** antes de correr `docker compose`. Si no, aparece el error `failed to connect to the docker API`.
- Opcional: instalar todo con winget:

  ```bash
  winget install Docker.DockerDesktop Git.Git GitHub.cli Hashicorp.Terraform Amazon.AWSCLI
  ```

## Cómo levantar Tero en local

Todos los comandos se corren desde la carpeta raíz del repositorio (en Windows, con Git Bash).

### 1. Clonar el repositorio

```bash
git clone https://github.com/Obligatorio-DevOps-ORT/Tero.git
cd Tero
```

### 2. Crear el archivo `.env`

Copiar la plantilla y abrirla con un editor:

```bash
cp .env.example .env
code .env        # o cualquier editor de texto, por ejemplo: notepad .env
```

Completar los valores vacíos. Para cada secreto, generar un valor aleatorio en la terminal y pegarlo justo después del `=` (sin espacios ni comillas):

| Variable | Cómo completarla |
|---|---|
| `DB_PASSWORD` | Pegar la salida de `openssl rand -hex 32` |
| `ADMIN_USERNAME` | Dejar `admin` o elegir otro usuario |
| `ADMIN_PASSWORD` | Pegar la salida de `openssl rand -hex 16` (es la contraseña para entrar al admin) |
| `ADMIN_JWT_SECRET` | Pegar la salida de `openssl rand -hex 32` (un valor distinto al de `DB_PASSWORD`) |

Guardar el archivo y comprobar que no quedó ninguna variable vacía (tiene que mostrar `0`):

```bash
grep -c "=$" .env
```

Más detalle sobre cada variable en [Variables de entorno](#variables-de-entorno).

> **Atajo:** este bloque completa los tres secretos automáticamente sobre el `.env` recién copiado. Para ver después el usuario y la contraseña del admin: `grep ADMIN_ .env`.
>
> ```bash
> sed -i "s/^DB_PASSWORD=.*/DB_PASSWORD=$(openssl rand -hex 32)/" .env
> sed -i "s/^ADMIN_PASSWORD=.*/ADMIN_PASSWORD=$(openssl rand -hex 16)/" .env
> sed -i "s/^ADMIN_JWT_SECRET=.*/ADMIN_JWT_SECRET=$(openssl rand -hex 32)/" .env
> ```

### 3. Abrir Docker Desktop y esperar a que el motor esté listo

Docker Desktop es la aplicación que ejecuta los contenedores. Tiene dos partes: la **ventana** (lo que se ve) y el **motor** (Docker Engine, que en Windows corre dentro de WSL 2). Al abrir la aplicación, el motor tarda unos segundos (a veces cerca de un minuto) en arrancar, y hasta entonces ningún comando `docker` funciona.

1. Abrir **Docker Desktop** desde el menú Inicio de Windows.
2. Esperar a que el motor esté iniciado: en la ventana de Docker Desktop, abajo a la izquierda, tiene que decir **Engine running**.
3. Comprobarlo desde Git Bash:

   ```bash
   docker info --format "{{.ServerVersion}}"
   ```

   - Si muestra un número de versión (por ejemplo `29.9.3`), el motor está listo.
   - Si muestra `failed to connect to the docker API`, el motor todavía no arrancó (o Docker Desktop está cerrado): esperar unos segundos y repetir.

> 💡 Para no tener que abrirlo cada vez: en Docker Desktop, *Settings → General → Start Docker Desktop when you sign in to your computer*.

### 4. Construir las imágenes y levantar los servicios

```bash
docker compose up --build -d
```

- `--build` construye las imágenes a partir de los `Dockerfile` de `src/`.
- `-d` deja los contenedores corriendo en segundo plano y libera la terminal.

> ⏱️ La **primera vez** tarda bastante (unos 20 minutos, según la máquina y la conexión) porque descarga las imágenes base y compila los 6 servicios. Las siguientes veces usa la caché y tarda segundos.

### 5. Verificar que estén los 8 contenedores

```bash
docker compose ps
```

Tienen que aparecer `db`, `redis`, `catalog`, `carts`, `orders`, `checkout`, `ui` y `admin`, todos con estado `Up` (y `db` con `(healthy)`).

Dos cosas a tener en cuenta:

- `docker compose ps` **solo muestra los contenedores en ejecución**: si uno se detuvo, no aparece. Para ver también los detenidos: `docker compose ps -a`.
- Si el tiempo de `Up` de un servicio vuelve a pocos segundos cada vez que se consulta, el contenedor se está **reiniciando en bucle** (por ejemplo, porque la base no está disponible). Para ver el motivo:

```bash
docker compose logs <servicio>
```

### 6. Abrir la aplicación

| Servicio | URL | Acceso |
|----------|-----|--------|
| Tienda | http://localhost:8080 | Libre |
| Admin | http://localhost:8081 | Usuario y contraseña definidos en `ADMIN_USERNAME` y `ADMIN_PASSWORD` del `.env` |

Prueba rápida: en la tienda, agregar un producto al carrito y completar un pedido; en el admin, ver que el pedido aparece.

### 7. (Opcional) Entrar a la base de datos o a Redis

PostgreSQL y Redis **no publican puertos** en la máquina (solo son accesibles desde la red interna de Compose). Para consultarlos se entra al contenedor:

```bash
# PostgreSQL: listar las bases (tienen que aparecer orders, catalogdb y cartdb)
docker compose exec db psql -U retail_user -d orders -P pager=off -c "\l"

# PostgreSQL: abrir una consola interactiva (\q para salir)
docker compose exec db psql -U retail_user -d orders

# Redis (tiene que responder PONG)
docker compose exec redis redis-cli ping
```

### 8. Detener los servicios

```bash
docker compose down        # detiene y borra los contenedores; los datos se conservan
docker compose down -v     # además borra el volumen de la base: se pierden todos los datos
```

### Problemas frecuentes

| Síntoma | Causa | Solución |
|---|---|---|
| `no configuration file provided: not found` | El comando se corrió fuera de la carpeta del repositorio | `cd` a la carpeta `Tero` y repetir |
| `failed to connect to the docker API` | Docker Desktop está cerrado | Abrir Docker Desktop, esperar a que inicie y repetir |
| Después de reiniciar la PC o Docker Desktop faltan `db`, `redis` y `ui` (`docker compose ps -a` los muestra como `Exited (255)`) y otros servicios se reinician cada pocos segundos | Docker se apagó sin `docker compose down`; esos tres servicios no tienen política de reinicio en `docker-compose.yml` | `docker compose up -d`. Para evitarlo, correr `docker compose down` antes de apagar la PC |
| `The "DB_PASSWORD" variable is not set` (u otra variable) | Falta el archivo `.env` o tiene valores vacíos | Crear o completar el `.env` (paso 2) |
| `admin` se detiene o se reinicia al arrancar | Falta alguna variable `ADMIN_*` o `DB_PASSWORD` en el `.env` | Completar el `.env` y correr `docker compose up -d` |
| `password authentication failed for user "retail_user"` | Se cambió `DB_PASSWORD` después del primer arranque | `docker compose down -v` (borra los datos) y volver a levantar |
| `port is already allocated` | Otro programa usa el puerto 8080 u 8081 | Cerrar ese programa o detener el otro contenedor |
| La tienda no abre después de levantar un solo servicio | `docker compose up -d <servicio>` levanta solo ese servicio y sus dependencias | Correr `docker compose up -d` sin nombre y revisar `docker compose ps` |
| Un producto creado desde el admin no aparece en la tienda | catalog devuelve los productos de a 10 y la tienda pide solo la primera página; además el admin los crea sin categoría. Viene del proyecto original ([visto en S1-07](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/7)) | No es un error de instalación: el producto está guardado. Si se borra otro, aparece |

## Despliegue en AWS

> 🚧 **En construcción.** Los pasos para desplegar Tero en AWS se completan al final del proyecto (tarea S5-03), cuando estén listos todos los componentes.

Mientras tanto:

- La infraestructura se define con Terraform en [`infra/`](infra/) (red, cluster de ECS, repositorios de ECR y log groups de CloudWatch), con un workspace por ambiente (dev, test y prod).
- El pipeline de [`.github/workflows/ci.yml`](.github/workflows/ci.yml) corre en cada PR: detección de secretos (Gitleaks), análisis estático (Semgrep), dependencias vulnerables (Trivy), build de las 6 imágenes y `terraform fmt`, `validate` y `plan` por ambiente. Al mergear a `main`, además sube las imágenes a ECR etiquetadas con el SHA del commit.
- Las decisiones de diseño, con sus alternativas, están en [`docs/adr/`](docs/adr/README.md).

## Comandos útiles

```bash
# Reconstruir y reiniciar un servicio después de cambiar su código
docker compose up --build -d <servicio>

# Seguir los logs de un servicio (Ctrl+C para salir; el servicio sigue corriendo)
docker compose logs -f <servicio>

# Ver también los contenedores detenidos
docker compose ps -a
```

Para detener los servicios, ver el paso 8 de [Cómo levantar Tero en local](#cómo-levantar-tero-en-local).

---

## Arquitectura de microservicios

```
          ┌──────────────────────────────────────────────────┐
          │               Usuario / Navegador                │
          └────────────────────────┬─────────────────────────┘
                                   │ HTTP
          ┌────────────────────────▼─────────────────────────┐
          │                   UI  :8080                      │
          │            Node.js 22 / Express                  │
          └───────┬──────────┬──────────┬────────────┬───────┘
                  │          │          │            │  HTTP (proxy)
        ┌─────────▼────┐ ┌───▼─────┐ ┌──▼────────┐ ┌─▼─────────┐
        │   Catalog    │ │  Cart   │ │ Checkout  │ │  Orders   │
        │    :8080     │ │  :8080  │ │  :8080    │ │  :8080    │
        │  Go / Gin    │ │ Python  │ │ NestJS/TS │ │ Go / Gin  │
        └──────┬───────┘ └────┬────┘ └──┬─────┬──┘ └──────┬────┘
               │              │         │     │  HTTP     │
               │              │         │     └──────────►│
               │              │   ┌─────▼─────────┐       │
               │              │   │   Redis 7     │       │
               │              │   └───────────────┘       │
               └──────────────┴───────────────────────────┘
                                          │
        ┌─────────────────────────────────▼──────────────────────┐
        │                      PostgreSQL 16                     │
        │          catalogdb     │    cartdb    │    orders      │
        └────────────────────────────────────────────────────────┘

          ┌──────────────────────────────────────────────────┐
          │                  Admin  :8081                    │
          │            Node.js 22 / Express                  │
          └────────────────────────┬─────────────────────────┘
                                   │ SQL directo
          ┌────────────────────────▼─────────────────────────┐
          │                  PostgreSQL 16                   │
          └──────────────────────────────────────────────────┘
```

### Flujo de comunicación

| Origen     | Destino    | Protocolo | Descripción                              |
|------------|------------|-----------|------------------------------------------|
| UI         | Catalog    | HTTP REST | Listar y consultar productos             |
| UI         | Cart       | HTTP REST | Agregar, quitar y consultar carrito      |
| UI         | Checkout   | HTTP REST | Iniciar y confirmar el proceso de pago   |
| UI         | Orders     | HTTP REST | Consultar historial de órdenes           |
| Checkout   | Orders     | HTTP REST | Crear orden al confirmar checkout        |
| Checkout   | Redis      | TCP       | Persistencia de sesión de checkout       |
| Catalog    | PostgreSQL | TCP       | Base de datos `catalogdb`                |
| Cart       | PostgreSQL | TCP       | Base de datos `cartdb`                   |
| Orders     | PostgreSQL | TCP       | Base de datos `orders`                   |
| Admin      | PostgreSQL | TCP       | Acceso directo a todas las bases         |

---

## Tecnologías por servicio

| Servicio     | Lenguaje       | Framework        | Runtime         | Persistencia      | Puerto externo |
|--------------|----------------|------------------|-----------------|-------------------|----------------|
| **ui**       | TypeScript     | Express          | Node.js 22      | —                 | 8080           |
| **catalog**  | Go 1.26        | Gin + GORM       | Distroless (static, nonroot) | PostgreSQL        | —              |
| **cart**     | Python 3.12    | FastAPI          | Python slim     | PostgreSQL        | —              |
| **checkout** | TypeScript     | NestJS           | Node.js 22      | Redis             | —              |
| **orders**   | Go 1.26        | Gin + GORM       | Distroless (static, nonroot) | PostgreSQL        | —              |
| **admin**    | TypeScript     | Express          | Node.js 22      | PostgreSQL        | 8081           |
| **db**       | —              | PostgreSQL 16    | —               | —                 | —              |
| **redis**    | —              | Redis 7          | Alpine Linux    | —                 | —              |

### Dependencias clave

| Servicio     | Dependencias destacadas                                               |
|--------------|-----------------------------------------------------------------------|
| **catalog**  | `gin-gonic/gin`, `gorm`, `go-gorm/postgres`, OpenTelemetry           |
| **cart**     | `FastAPI`, `Uvicorn`, `Pydantic`, `psycopg2`, Prometheus client       |
| **checkout** | `NestJS`, `ioredis`, `class-validator`, OpenTelemetry                 |
| **orders**   | `gin-gonic/gin`, `gorm`, `go-gorm/postgres`, Prometheus              |
| **ui**       | `express`, `http-proxy-middleware`                                    |
| **admin**    | `express`, `pg`, `jsonwebtoken`, `cookie-parser`                      |

---

## Variables de entorno

Los servicios reciben las mismas variables en local y en AWS; lo que cambia es de dónde sale cada valor. En ningún caso hay secretos en el repositorio:

| Dónde | Valores que no son secretos | Secretos |
|---|---|---|
| **Local** (Docker Compose) | `docker-compose.yml` ([2](#2-valores-fijos-en-docker-composeyml)) | Archivo `.env` de cada persona ([1](#1-secretos-archivo-env)) |
| **AWS**, servicios de ECS | Task definitions que arma Terraform en [`infra/services.tf`](infra/services.tf) ([3](#3-en-aws-variables-de-los-servicios)) | AWS Secrets Manager ([3](#3-en-aws-variables-de-los-servicios)) |
| **AWS**, infraestructura | `infra/envs/<ambiente>.tfvars` ([4](#4-en-aws-valores-por-ambiente-tfvars)) | No hay: los `.tfvars` no tienen secretos |
| **Pipeline** (GitHub Actions) | Variables del repositorio ([5](#5-pipeline-secrets-y-variables-de-github-actions)) | Secrets del repositorio ([5](#5-pipeline-secrets-y-variables-de-github-actions)) |

Para correr Tero en local alcanza con los dos primeros grupos:

1. **Secretos**: los completa cada persona en un archivo `.env` (no se sube al repositorio).
2. **Valores fijos**: ya están en `docker-compose.yml` y no hace falta tocarlos para correr Tero en local.

### 1. Secretos (archivo `.env`)

El archivo [`.env.example`](.env.example) es la plantilla. Copiarlo y completar los valores:

```bash
cp .env.example .env
```

| Variable | Para qué | La usan | Cómo generar el valor |
|---|---|---|---|
| `DB_PASSWORD` | Contraseña del usuario `retail_user` de PostgreSQL | db, catalog, carts, orders, admin | `openssl rand -hex 32` |
| `ADMIN_USERNAME` | Usuario para entrar al panel de administración | admin | Elegir uno (la plantilla trae `admin`) |
| `ADMIN_PASSWORD` | Contraseña del panel de administración | admin | `openssl rand -hex 16`, o una contraseña larga elegida por vos |
| `ADMIN_JWT_SECRET` | Clave con la que admin firma los tokens de sesión | admin | `openssl rand -hex 32` |

Ejemplo de `.env` completo (los valores son marcadores, **no usar estos**):

```dotenv
DB_PASSWORD=<valor-generado>
ADMIN_USERNAME=admin
ADMIN_PASSWORD=<contraseña-larga>
ADMIN_JWT_SECRET=<valor-generado>
```

Tener en cuenta:

- **Si falta un secreto, Tero no arranca bien:** Docker Compose avisa `The "DB_PASSWORD" variable is not set`, y admin se detiene al iniciar si falta alguna de sus variables (no tiene valores por defecto, a propósito).
- **Cambiar `DB_PASSWORD` después del primer arranque no alcanza:** PostgreSQL solo toma la contraseña cuando crea la base por primera vez. Para que use la nueva hay que borrar el volumen con `docker compose down -v` (**esto borra todos los datos**) y volver a levantar.
- Cambiar `ADMIN_JWT_SECRET` invalida las sesiones abiertas del admin: hay que volver a iniciar sesión.

### 2. Valores fijos (en `docker-compose.yml`)

Como referencia: qué recibe cada servicio. `${DB_PASSWORD}` y las variables `ADMIN_*` se toman del `.env`.

#### db (PostgreSQL)
| Variable | Valor en docker-compose.yml |
|---|---|
| `POSTGRES_USER` | `retail_user` |
| `POSTGRES_PASSWORD` | `${DB_PASSWORD}` |
| `POSTGRES_DB` | `orders` (las bases `catalogdb` y `cartdb` las crea `init-db.sql`) |

#### catalog
| Variable | Valor en docker-compose.yml |
|---|---|
| `GIN_MODE` | `release` |
| `RETAIL_CATALOG_PERSISTENCE_PROVIDER` | `postgres` |
| `RETAIL_CATALOG_PERSISTENCE_ENDPOINT` | `db:5432` |
| `RETAIL_CATALOG_PERSISTENCE_DB_NAME` | `catalogdb` |
| `RETAIL_CATALOG_PERSISTENCE_USER` | `retail_user` |
| `RETAIL_CATALOG_PERSISTENCE_PASSWORD` | `${DB_PASSWORD}` |
| `RETAIL_CATALOG_PERSISTENCE_SSLMODE` | no se define (por defecto `disable`; en ECS, `require`) |

#### carts
| Variable | Valor en docker-compose.yml |
|---|---|
| `CART_PERSISTENCE_PROVIDER` | `postgres` |
| `CART_POSTGRES_HOST` | `db` |
| `CART_POSTGRES_PORT` | `5432` |
| `CART_POSTGRES_DB` | `cartdb` |
| `CART_POSTGRES_USER` | `retail_user` |
| `CART_POSTGRES_PASSWORD` | `${DB_PASSWORD}` |
| `PORT` | `8080` |
| `PGSSLMODE` | no se define (en ECS, `require`) |

#### orders
| Variable | Valor en docker-compose.yml |
|---|---|
| `GIN_MODE` | `release` |
| `RETAIL_ORDERS_PERSISTENCE_ENDPOINT` | `db:5432` |
| `RETAIL_ORDERS_PERSISTENCE_NAME` | `orders` |
| `RETAIL_ORDERS_PERSISTENCE_USERNAME` | `retail_user` |
| `RETAIL_ORDERS_PERSISTENCE_PASSWORD` | `${DB_PASSWORD}` |
| `RETAIL_ORDERS_PERSISTENCE_SSLMODE` | no se define (por defecto `disable`; en ECS, `require`) |

#### checkout
| Variable | Valor en docker-compose.yml |
|---|---|
| `RETAIL_CHECKOUT_PERSISTENCE_PROVIDER` | `redis` |
| `RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL` | `redis://redis:6379` |
| `RETAIL_CHECKOUT_ENDPOINTS_ORDERS` | `http://orders:8080` |

#### ui
| Variable | Valor en docker-compose.yml |
|---|---|
| `RETAIL_UI_ENDPOINTS_CATALOG` | `http://catalog:8080` |
| `RETAIL_UI_ENDPOINTS_CARTS` | `http://carts:8080` |
| `RETAIL_UI_ENDPOINTS_CHECKOUT` | `http://checkout:8080` |
| `RETAIL_UI_ENDPOINTS_ORDERS` | `http://orders:8080` |

#### admin
| Variable | Valor en docker-compose.yml |
|---|---|
| `DB_HOST` | `db` |
| `DB_PORT` | `5432` |
| `DB_USER` | `retail_user` |
| `DB_PASSWORD` | `${DB_PASSWORD}` |
| `ADMIN_USERNAME` | `${ADMIN_USERNAME}` |
| `ADMIN_PASSWORD` | `${ADMIN_PASSWORD}` |
| `ADMIN_JWT_SECRET` | `${ADMIN_JWT_SECRET}` |
| `PGSSLMODE` | no se define (en ECS, `no-verify`: `pg` valida el certificado con `require`) |

Los nombres `db`, `redis`, `catalog`, etc. son los nombres de los servicios en `docker-compose.yml`: dentro de la red de Compose cada contenedor encuentra a los otros por ese nombre.

### 3. En AWS: variables de los servicios

En AWS no hay `.env`. Cada servicio de ECS recibe sus variables desde su task definition, que Terraform arma en [`infra/services.tf`](infra/services.tf) en dos bloques:

- **`environment`**: valores que no son secretos (host de la base, URLs de los otros servicios, modo SSL).
- **`secrets`**: referencias a AWS Secrets Manager. ECS lee el valor al arrancar la tarea y se lo pasa al contenedor como variable de entorno. El valor nunca pasa por el repositorio ni por el state de Terraform ([ADR-0027](docs/adr/ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md)).

Los nombres de las variables son los mismos que en local. Lo que cambia es esto:

| Servicio | Variables | Valor en AWS | De dónde sale |
|---|---|---|---|
| catalog, orders | `RETAIL_*_PERSISTENCE_ENDPOINT` | `<endpoint de RDS>:5432` | Instancia RDS ([ADR-0026](docs/adr/ADR-0026-postgres-en-rds.md)); output `rds_endpoint` |
| carts, admin | `CART_POSTGRES_HOST`, `DB_HOST` | `<endpoint de RDS>` | Ídem |
| catalog, carts, orders, admin | Usuario y contraseña de la base (`RETAIL_*_USER`/`USERNAME`, `RETAIL_*_PASSWORD`, `CART_POSTGRES_USER`, `CART_POSTGRES_PASSWORD`, `DB_USER`, `DB_PASSWORD`) | Bloque `secrets` | Secreto que crea y administra RDS (su ARN está en el output `rds_master_user_secret_arn`) |
| catalog, orders | `RETAIL_*_PERSISTENCE_SSLMODE` | `require` | RDS exige conexiones cifradas |
| carts | `PGSSLMODE` | `require` | Ídem |
| admin | `PGSSLMODE` | `no-verify` | Ídem: con `require`, la librería `pg` además valida el certificado de RDS y falla |
| admin | `ADMIN_USERNAME`, `ADMIN_PASSWORD`, `ADMIN_JWT_SECRET` | Bloque `secrets` | Secreto `tero-<env>/admin` (JSON con `username`, `password` y `jwt_secret`). Terraform lo crea vacío y el valor se carga por CLI (ver [Despliegue en AWS](#despliegue-en-aws)); su ARN está en el output `admin_secret_arn` |
| checkout | `RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL` | `rediss://<endpoint de ElastiCache>:6379` | Redis en ElastiCache, cifrado en tránsito (por eso `rediss`) ([ADR-0030](docs/adr/ADR-0030-redis-en-elasticache.md)); output `redis_url` |
| ui, checkout | `RETAIL_UI_ENDPOINTS_*`, `RETAIL_CHECKOUT_ENDPOINTS_ORDERS` | Iguales que en local (`http://catalog:8080`, …) | Service Connect resuelve los nombres de los servicios dentro del cluster, como lo hace Compose en local ([ADR-0033](docs/adr/ADR-0033-servicios-ecs-con-service-connect.md)) |

`GIN_MODE` (catalog y orders) y `PORT` (carts) tienen el mismo valor que en local.

#### Lambda de alertas

La Lambda de [`lambda/alertas/`](lambda/alertas/README.md) recibe estas variables cuando se crea en AWS ([ADR-0031](docs/adr/ADR-0031-lambda-de-alertas-a-discord.md)):

| Variable | Para qué | Valor |
|---|---|---|
| `WEBHOOK_SECRET_ARN` | Dónde leer la URL del webhook de Discord | ARN del secreto `tero-<env>/discord-webhook` (la URL es secreta: permite publicar en el canal) |
| `AMBIENTE` | Se muestra en cada mensaje | `dev`, `test` o `prod` |
| `RUNBOOK_URL` | Link "Qué hacer" de cada mensaje | URL del procedimiento de respuesta a las alarmas (no es secreta: es un archivo público del repositorio) |
| `DISCORD_WEBHOOK_URL` | **Solo para probar en local**: la URL directa, sin Secrets Manager | No se define en AWS |

### 4. En AWS: valores por ambiente (`.tfvars`)

La misma configuración de Terraform crea los tres ambientes. Lo que cambia entre ellos está en [`infra/envs/`](infra/envs/) ([ADR-0009](docs/adr/ADR-0009-tfvars-por-ambiente.md)). Los valores entre paréntesis no están en el archivo: son el valor por defecto de [`infra/variables.tf`](infra/variables.tf).

| Variable | Para qué | dev | test | prod |
|---|---|---|---|---|
| `env` | Nombre del ambiente; tiene que coincidir con el workspace de Terraform | `dev` | `test` | `prod` |
| `vpc_cidr` | Rango de IPs de la VPC (uno distinto por ambiente) | `10.0.0.0/16` | `10.1.0.0/16` | `10.2.0.0/16` |
| `enable_nat_gateway` | Salida a internet de las subredes privadas. **Sin NAT, las tareas no pueden bajar las imágenes de ECR, leer Secrets Manager ni mandar logs** ([ADR-0010](docs/adr/ADR-0010-salida-internet-subredes-privadas.md)) | `true` | (`false`) | `false` |
| `enable_rds` | Crea la base de datos en RDS. Sin base no se crean los services | `true` | (`false`) | `true` |
| `enable_redis` | Crea Redis en ElastiCache. Sin Redis no se crea checkout | `true` | (`false`) | `true` |
| `enable_container_insights` | Métricas de CPU, memoria y red por servicio ([ADR-0018](docs/adr/ADR-0018-container-insights.md), [ADR-0035](docs/adr/ADR-0035-alarmas-de-cloudwatch.md)) | `true` | (`false`) | `true` |
| `log_retention_days` | Días que se guardan los logs en CloudWatch ([ADR-0024](docs/adr/ADR-0024-logs-en-cloudwatch.md)) | `7` | `7` | `30` |
| `fargate_base` | Tareas que corren siempre en Fargate normal; el resto va a Fargate Spot, más barato ([ADR-0017](docs/adr/ADR-0017-capacity-providers.md)) | (`0`) | (`0`) | `1` |
| `db_backup_retention_period` | Días de backups automáticos de RDS | (`1`) | (`1`) | `7` |
| `db_deletion_protection` / `db_skip_final_snapshot` | Protegen la base contra un borrado accidental | (`false` / `true`) | (`false` / `true`) | `true` / `false` |
| `secrets_recovery_window_in_days` | Días para recuperar un secreto borrado | (`0`) | (`0`) | `7` |
| `redis_snapshot_retention_limit` | Días de snapshots de Redis | (`0`) | (`0`) | `1` |
| `alb_deletion_protection` | Impide borrar el load balancer | (`false`) | (`false`) | `true` |
| `aws_region` | Región de AWS | (`us-east-2`) | (`us-east-2`) | (`us-east-2`) |

Los `enable_*` cobran por hora: se prenden para trabajar o demostrar y se apagan después ([ADR-0014](docs/adr/ADR-0014-cuenta-aws-propia.md)).

`image_tag` no está en ningún `.tfvars`: es el tag de las imágenes que despliegan los services (el SHA del commit) y se pasa con `-var image_tag=<SHA>`. El pipeline lo pasa solo; **en un `terraform apply` manual hay que pasarlo siempre**, porque sin él Terraform borra los services ([ADR-0034](docs/adr/ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md); ver [Despliegue en AWS](#despliegue-en-aws)).

### 5. Pipeline: secrets y variables de GitHub Actions

Se configuran en GitHub, en **Settings → Secrets and variables → Actions**. Lo secreto va en **Secrets** (GitHub lo oculta en los logs) y lo demás en **Variables**, a la vista del equipo ([ADR-0015](docs/adr/ADR-0015-credenciales-aws-ci.md)).

| Tipo | Nombre | Para qué |
|---|---|---|
| Secret | `AWS_ACCESS_KEY_ID` | Access key del usuario IAM `tero-ci` (sin acceso a la consola) |
| Secret | `AWS_SECRET_ACCESS_KEY` | Secret key de `tero-ci` |
| Secret | `SONAR_TOKEN` | Token del análisis de calidad en SonarQube Cloud ([ADR-0028](docs/adr/ADR-0028-calidad-con-sonarqube-cloud.md)) |
| Variable | `AWS_REGION` | `us-east-2` |
| Variable | `ECR_REGISTRY` | URL del registry de ECR de la cuenta. Las imágenes se publican como `${ECR_REGISTRY}/tero-<servicio>:<SHA>` ([ADR-0019](docs/adr/ADR-0019-imagenes-etiquetadas-con-sha.md)) |

Además, el repositorio tiene los environments `dev`, `test` y `prod` (**Settings → Environments**). El job de despliegue usa `dev`.

---

## Estructura del repositorio

```
Tero/
├── .github/
│   ├── workflows/ci.yml        # CI/CD: secretos, análisis estático, calidad, dependencias, build, Terraform, push a ECR, despliegue a dev y tests con Newman
│   └── pull_request_template.md
├── docs/
│   ├── adr/                    # Decisiones de arquitectura (ADR-NNNN-nombre.md), con índice en README.md
│   ├── tablero/                # Capturas del tablero Kanban (inicio, mitad y cierre)
│   ├── pr-con-revision/        # Evidencia de PRs con revisión real
│   ├── informe-analisis-estatico.md  # Resultados del análisis estático y recomendaciones
│   ├── observaciones-auditor.md      # Cómo se resolvió cada observación del auditor
│   └── registro-de-hallazgos.md      # Hallazgos de seguridad: remediaciones y excepciones justificadas
├── infra/                      # Infraestructura como código (Terraform)
│   ├── envs/                   # Valores por ambiente: dev.tfvars, test.tfvars, prod.tfvars
│   ├── global/                 # Recursos compartidos entre ambientes (repositorios ECR)
│   ├── modules/                # Módulos reutilizables (red, ALB, cluster y services de ECS, ECR, RDS, Redis, secretos, logs, alarmas)
│   └── *.tf                    # Configuración raíz de cada ambiente (un workspace por ambiente)
├── lambda/
│   └── alertas/                # Python - Lambda que recibe las alarmas (SNS) y avisa en Discord
├── src/
│   ├── catalog/                # Go - Catálogo de productos
│   ├── cart/                   # Python - Carrito de compras
│   ├── checkout/               # TypeScript/NestJS - Proceso de pago
│   ├── orders/                 # Go - Gestión de órdenes
│   ├── ui/                     # TypeScript/Express - Frontend
│   └── admin/                  # TypeScript/Express - Panel de administración
├── tests/
│   └── postman/                # Colección de Postman con el flujo de compra (Newman la corre en el CI contra dev)
├── .env.example                # Plantilla de variables de entorno (copiar a .env; ver "Variables de entorno")
├── .gitattributes              # Fuerza fin de línea LF en init-db.sql (lo lee Terraform)
├── .gitignore                  # Excluye .env, el estado de Terraform y los reportes locales (Semgrep, Newman)
├── .gitleaks.toml              # Configuración del escaneo de secretos
├── docker-compose.yml          # Levanta los 8 contenedores en local
├── init-db.sql                 # Crea catalogdb y cartdb, permisos y tabla del carrito (en local al primer arranque; en AWS con la task init-db)
└── sonar-project.properties    # Configuración del análisis de SonarQube Cloud
```

Cada microservicio de `src/` tiene su propio `Dockerfile` (multi-stage, usuario no-root) y su `.dockerignore`.
