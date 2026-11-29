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

Además hacen falta credenciales de la cuenta AWS del equipo. Cómo configurarlas se explica en la sección de despliegue.

### Para el flujo de trabajo del equipo

| Herramienta | Versión mínima | Probado con | Para qué | Verificar con |
|---|---|---|---|---|
| [GitHub CLI (gh)](https://cli.github.com/) | — | 2.103.3 | Crear PRs e issues y trabajar con el tablero desde la terminal | `gh --version` |

### Notas para Windows

- Usar **Git Bash** (viene con Git for Windows) para todos los comandos de este README. Los comandos como `cp` u `openssl` no funcionan en PowerShell ni en CMD.
- **Docker Desktop necesita WSL 2.** El instalador lo ofrece; si no, ver la [guía de Docker para Windows](https://docs.docker.com/desktop/setup/install/windows-install/).
- Docker Desktop tiene que estar **abierto** antes de correr `docker compose`. Si no, aparece el error `failed to connect to the docker API`.
- Opcional: instalar todo con winget:

  ```bash
  winget install Docker.DockerDesktop Git.Git GitHub.cli Hashicorp.Terraform Amazon.AWSCLI
  ```

## Inicio rápido

Antes de levantar los servicios, crear el archivo de variables de entorno a partir de la plantilla y completar los valores (el archivo `.env` no se sube al repo):

```bash
cp .env.example .env
```

Después, levantar los servicios:

```bash
docker compose up --build
```

| Servicio | URL                   |
|----------|-----------------------|
| Tienda   | http://localhost:8080 |
| Admin    | http://localhost:8081 |

Las credenciales del panel de administración son las que se definan en `ADMIN_USERNAME` y `ADMIN_PASSWORD` del archivo `.env`.

## Comandos útiles

```bash
# Detener los servicios
docker compose down

# Detener y eliminar volúmenes (resetear base de datos)
docker compose down -v

# Reconstruir un servicio específico
docker compose up --build <servicio>

# Ver logs de un servicio
docker compose logs -f <servicio>
```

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
        ┌─────────▼────┐ ┌───▼─────┐ ┌──▼────────┐ ┌▼──────────┐
        │   Catalog    │ │  Cart   │ │ Checkout  │ │  Orders   │
        │    :8080     │ │  :8080  │ │  :8080    │ │  :8080    │
        │  Go / Gin    │ │ Python  │ │ NestJS/TS │ │ Go / Gin  │
        └──────┬───────┘ └────┬────┘ └─────┬─────┘ └─────┬─────┘
               │              │            │  HTTP        │
               │              │            └─────────────►│
               │              │     ┌───────────────┐     │
               │              │     │    Redis 7    │◄────┤
               │              │     └───────────────┘     │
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
| **catalog**  | Go 1.24        | Gin + GORM       | Alpine Linux    | PostgreSQL        | —              |
| **cart**     | Python 3.12    | FastAPI          | Python slim     | PostgreSQL        | —              |
| **checkout** | TypeScript     | NestJS           | Node.js 22      | Redis             | —              |
| **orders**   | Go 1.24        | Gin + GORM       | Alpine Linux    | PostgreSQL        | —              |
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

### UI
| Variable                        | Descripción                  | Default               |
|---------------------------------|------------------------------|-----------------------|
| `RETAIL_UI_ENDPOINTS_CATALOG`   | URL del servicio catalog     | `http://catalog:8080` |
| `RETAIL_UI_ENDPOINTS_CARTS`     | URL del servicio cart        | `http://carts:8080`   |
| `RETAIL_UI_ENDPOINTS_CHECKOUT`  | URL del servicio checkout    | `http://checkout:8080`|
| `RETAIL_UI_ENDPOINTS_ORDERS`    | URL del servicio orders      | `http://orders:8080`  |

### Catalog / Orders / Cart
| Variable                               | Descripción           | Default          |
|----------------------------------------|-----------------------|------------------|
| `RETAIL_CATALOG_PERSISTENCE_PROVIDER`  | Tipo de persistencia  | `postgres`       |
| `RETAIL_CATALOG_PERSISTENCE_ENDPOINT`  | Host:Puerto de la DB  | `db:5432`        |
| `DB_PASSWORD`                          | Contraseña PostgreSQL | — (se define en `.env`) |

### Checkout
| Variable                                   | Descripción              | Default               |
|--------------------------------------------|--------------------------|-----------------------|
| `RETAIL_CHECKOUT_PERSISTENCE_PROVIDER`     | Tipo de persistencia     | `redis`               |
| `RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL`    | URL de Redis             | `redis://redis:6379`  |
| `RETAIL_CHECKOUT_ENDPOINTS_ORDERS`         | URL del servicio orders  | `http://orders:8080`  |

### Admin
| Variable            | Descripción                | Default                   |
|---------------------|----------------------------|---------------------------|
| `ADMIN_USERNAME`    | Usuario administrador      | — (se define en `.env`)   |
| `ADMIN_PASSWORD`    | Contraseña administrador   | — (se define en `.env`)   |
| `ADMIN_JWT_SECRET`  | Secreto para tokens JWT    | — (se define en `.env`)   |

---

## Estructura del repositorio

```
Tero/
├── .github/
│   ├── workflows/ci.yml        # Pipeline de CI: tests, análisis de seguridad, build y push a ECR
│   └── pull_request_template.md
├── docs/
│   ├── adr/                    # Decisiones de arquitectura (ADR-NNNN-nombre.md), con índice en README.md
│   ├── tablero/                # Capturas del tablero Kanban (inicio, mitad y cierre)
│   ├── pr-con-revision/        # Evidencia de un PR con revisión real
│   └── observaciones-auditor.md  # Cómo se resolvió cada observación del auditor
├── infra/                      # Infraestructura como código (Terraform)
│   ├── envs/                   # Valores por ambiente: dev.tfvars, test.tfvars, prod.tfvars
│   ├── global/                 # Recursos compartidos entre ambientes (repositorios ECR)
│   ├── modules/                # Módulos reutilizables (red, cluster ECS, ECR, …)
│   └── *.tf                    # Configuración raíz de cada ambiente (un workspace por ambiente)
├── src/
│   ├── catalog/                # Go - Catálogo de productos
│   ├── cart/                   # Python - Carrito de compras
│   ├── checkout/               # TypeScript/NestJS - Proceso de pago
│   ├── orders/                 # Go - Gestión de órdenes
│   ├── ui/                     # TypeScript/Express - Frontend
│   └── admin/                  # TypeScript/Express - Panel de administración
├── .env.example                # Plantilla de variables de entorno (copiar a .env; ver "Variables de entorno")
├── .gitignore                  # Excluye .env y el estado de Terraform
├── .gitleaks.toml              # Configuración del escaneo de secretos
├── docker-compose.yml          # Levanta los 8 contenedores en local
└── init-db.sql                 # Al iniciar PostgreSQL por primera vez: crea catalogdb y cartdb, da permisos 
                                  a retail_user y crea la tabla del carrito
```

Cada microservicio de `src/` tiene su propio `Dockerfile` (multi-stage, usuario no-root) y su `.dockerignore`.
