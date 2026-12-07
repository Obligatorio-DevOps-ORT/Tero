# Tero - Aplicación de ejemplo

Tero es una tienda en línea basada en microservicios. Permite explorar un catálogo de productos por categoría, gestionar un carrito de compras, realizar el checkout y consultar órdenes. Incluye un panel de administración para gestionar productos y ver órdenes.

> Los nombres técnicos (servicios `catalog`, `carts`, `orders`, `checkout`, variables `RETAIL_*`, usuario de base de datos `retail_user`) se mantienen tal como los dejó el equipo de desarrollo original.

## Índice

- [1. Documentación del proyecto](#1-documentación-del-proyecto)
- [2. Requisitos previos](#2-requisitos-previos)
   - [2.1 Para correr Tero en local](#21-para-correr-tero-en-local)
   - [2.2 Para trabajar con la infraestructura en AWS](#22-para-trabajar-con-la-infraestructura-en-aws)
   - [2.3 Acceso a la cuenta de AWS](#23-acceso-a-la-cuenta-de-aws)
   - [2.4 Para el flujo de trabajo del equipo](#24-para-el-flujo-de-trabajo-del-equipo)
   - [2.5 Notas para Windows](#25-notas-para-windows)
- [3. Cómo levantar Tero en local](#3-cómo-levantar-tero-en-local)
   - [3.1 Clonar el repositorio](#31-clonar-el-repositorio)
   - [3.2 Crear el archivo .env](#32-crear-el-archivo-env)
   - [3.3 Abrir Docker Desktop y esperar a que el motor esté listo](#33-abrir-docker-desktop-y-esperar-a-que-el-motor-esté-listo)
   - [3.4 Construir las imágenes y levantar los servicios](#34-construir-las-imágenes-y-levantar-los-servicios)
   - [3.5 Verificar que estén los 8 contenedores](#35-verificar-que-estén-los-8-contenedores)
   - [3.6 Abrir la aplicación](#36-abrir-la-aplicación)
   - [3.7 (Opcional) Entrar a la base de datos o a Redis](#37-opcional-entrar-a-la-base-de-datos-o-a-redis)
   - [3.8 Detener los servicios](#38-detener-los-servicios)
   - [3.9 Problemas frecuentes](#39-problemas-frecuentes)
- [4. Despliegue en AWS](#4-despliegue-en-aws)
   - [4.1 Cómo se despliega (automático)](#41-cómo-se-despliega-automático)
   - [4.2 Ver el ambiente](#42-ver-el-ambiente)
   - [4.3 Logs, métricas y alertas](#43-logs-métricas-y-alertas)
   - [4.4 Preparar Terraform en la PC](#44-preparar-terraform-en-la-pc)
   - [4.5 Aplicar un cambio a mano](#45-aplicar-un-cambio-a-mano)
   - [4.6 Desplegar un ambiente desde cero](#46-desplegar-un-ambiente-desde-cero)
   - [4.7 Volver a una versión anterior](#47-volver-a-una-versión-anterior)
   - [4.8 Prender y apagar recursos](#48-prender-y-apagar-recursos)
- [5. Comandos útiles](#5-comandos-útiles)
- [6. Arquitectura de microservicios](#6-arquitectura-de-microservicios)
   - [6.1 Flujo de comunicación](#61-flujo-de-comunicación)
- [7. Tecnologías por servicio](#7-tecnologías-por-servicio)
   - [7.1 Dependencias clave](#71-dependencias-clave)
   - [7.2 Notas de build](#72-notas-de-build)
- [8. Variables de entorno](#8-variables-de-entorno)
   - [8.1 Secretos (archivo .env)](#81-secretos-archivo-env)
   - [8.2 Valores fijos (en docker-compose.yml)](#82-valores-fijos-en-docker-composeyml)
   - [8.3 En AWS: variables de los servicios](#83-en-aws-variables-de-los-servicios)
   - [8.4 En AWS: variables de la Lambda de alertas](#84-en-aws-variables-de-la-lambda-de-alertas)
   - [8.5 En AWS: valores por ambiente (.tfvars)](#85-en-aws-valores-por-ambiente-tfvars)
   - [8.6 Pipeline: secrets y variables de GitHub Actions](#86-pipeline-secrets-y-variables-de-github-actions)
- [9. Estructura del repositorio](#9-estructura-del-repositorio)

## 1. Documentación del proyecto

Este README explica cómo correr Tero en local y cómo desplegarlo y operarlo en AWS. El resto de la documentación del obligatorio está en estos archivos:

| Sección de la letra | Tema | Dónde |
|---|---|---|
| 1 | Tablero Kanban (capturas de inicio, mitad y cierre) | [`docs/tablero/`](docs/tablero/README.md) |
| 2 y 9.2 | Pipeline de CI/CD con las etapas de seguridad | [`docs/pipeline.md`](docs/pipeline.md) |
| 9.2 | Arquitectura general del sistema en AWS | [`docs/arquitectura.md`](docs/arquitectura.md) |
| 2 | Evidencia de la primera promoción de dev a test y prod | [`docs/promocion/`](docs/promocion/README.md) |
| 2 | Volver a una versión anterior (rollback) | [`docs/rollback.md`](docs/rollback.md) |
| 3 | Imágenes de contenedor y despliegue en ECS | [4. Despliegue en AWS](#4-despliegue-en-aws) y [7.2 Notas de build](#72-notas-de-build) de este README |
| 4.1 | Tests funcionales (Postman y Newman) | [`tests/postman/`](tests/postman/README.md) |
| 4.4 | Informe de análisis estático | [`docs/informe-analisis-estatico.md`](docs/informe-analisis-estatico.md) |
| 5.5 | Hallazgos de seguridad: remediaciones y excepciones | [`docs/registro-de-hallazgos.md`](docs/registro-de-hallazgos.md) |
| 6 y 9.2 | Estrategia de ramas (GitHub Flow) y recorrido de un PR | [`docs/estrategia-de-ramas.md`](docs/estrategia-de-ramas.md) |
| 6 y 9.2 | Decisiones de diseño (ADRs), con sus alternativas | [`docs/adr/`](docs/adr/README.md) |
| 6.3 | PRs con revisión entre integrantes | [`docs/pr-con-revision/`](docs/pr-con-revision/) |
| 7.2 | Servicio serverless: Lambda de alertas | [`lambda/alertas/`](lambda/alertas/README.md) |
| 8 | Métricas, dashboard y logs centralizados | [`docs/observabilidad/`](docs/observabilidad/README.md) |
| 8 | Alarmas y procedimiento de respuesta | [`docs/procedimientos-alarmas.md`](docs/procedimientos-alarmas.md) |
| 9.1 | Instrucciones de despliegue, variables de entorno y requisitos previos | Este README |
| 9.2 | Lecciones aprendidas | [`docs/lecciones-aprendidas.md`](docs/lecciones-aprendidas.md) |
| Todas | Cómo se resolvió cada observación del auditor | [`docs/observaciones-auditor.md`](docs/observaciones-auditor.md) |
| Condiciones | Uso de inteligencia artificial: herramientas y para qué se usaron | [`docs/uso-de-ia.md`](docs/uso-de-ia.md) |

## 2. Requisitos previos

Qué hace falta depende de lo que se quiera hacer. Para probar Tero en local alcanza con el primer grupo.

### 2.1 Para correr Tero en local

| Herramienta | Versión mínima | Probado con | Para qué | Verificar con |
|---|---|---|---|---|
| [Docker Desktop](https://docs.docker.com/get-docker/) (incluye Docker Compose) | Docker 24, Compose v2.20 | Docker 29.9.3, Compose v5.7.0 | Construir las imágenes y levantar los 8 contenedores | `docker --version` y `docker compose version` |
| [Git](https://git-scm.com/downloads) | — | 2.52.0 | Clonar el repositorio | `git --version` |

### 2.2 Para trabajar con la infraestructura en AWS

| Herramienta | Versión mínima | Probado con | Para qué | Verificar con |
|---|---|---|---|---|
| [Terraform](https://developer.hashicorp.com/terraform/install) | 1.17 ([ADR-0007](docs/adr/ADR-0007-version-terraform.md)) | 1.17.2 | Crear y modificar la infraestructura de `infra/` | `terraform version` |
| [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | v2 | 2.42.5 | Autenticarse contra la cuenta AWS del proyecto (región `us-east-2`) | `aws --version` |

Además hace falta acceso a la cuenta AWS del equipo: ver [2.3 Acceso a la cuenta de AWS](#23-acceso-a-la-cuenta-de-aws).

### 2.3 Acceso a la cuenta de AWS

La infraestructura está en una cuenta AWS propia del equipo, en la región `us-east-2` ([ADR-0014](docs/adr/ADR-0014-cuenta-aws-propia.md)).

1. **Acceso propio a la consola.** Infra invita a cada integrante desde **Configuración → Equipo** de la consola. Se entra con un **AWS Builder ID** personal (gratis, sin cuenta de AWS ni tarjeta), con acceso de administrador al proyecto y sin acceso a la facturación. Las invitaciones vencen a los 14 días: hay que aceptarlas a tiempo. Así no se comparte la credencial raíz de la cuenta y cada acción queda registrada a nombre de quien la hizo.
2. **AWS CloudShell** (el ícono `>_` de la barra superior de la consola) es una terminal en el navegador con el AWS CLI, `jq` y `openssl` ya instalados, que usa la sesión de la consola: no necesita claves. Alcanza para todos los comandos `aws` de este README. **Usa la región elegida arriba a la derecha de la consola, que tiene que ser Ohio (`us-east-2`)**: en otra región los comandos no encuentran los recursos de Tero.
3. **Para usar el AWS CLI o Terraform desde la PC** hacen falta, además, claves de acceso de un usuario de IAM:

   ```bash
   aws configure                 # pide Access Key ID, Secret Access Key, región (us-east-2) y formato (json)
   aws sts get-caller-identity   # muestra qué usuario está usando el CLI
   ```

   Las claves quedan en `~/.aws/credentials`, fuera del repositorio.

> ⚠️ **No usar las claves de `tero-ci`.** Son las del pipeline (están en los Secrets de GitHub), tienen permisos de administrador y no vencen ([ADR-0015](docs/adr/ADR-0015-credenciales-aws-ci.md)).

| Mensaje del AWS CLI | Causa | Solución |
|---|---|---|
| `You must specify a region` | El CLI no toma la región de Terraform | `aws configure set region us-east-2` |
| `Unable to locate credentials` | No hay claves configuradas en esta PC | `aws configure`, o usar CloudShell |

### 2.4 Para el flujo de trabajo del equipo

| Herramienta | Versión mínima | Probado con | Para qué | Verificar con |
|---|---|---|---|---|
| [GitHub CLI (gh)](https://cli.github.com/) | — | 2.103.3 | Crear PRs e issues y trabajar con el tablero desde la terminal | `gh --version` |

Cómo nombrar las ramas, abrir los PRs y quién revisa y mergea: [`docs/estrategia-de-ramas.md`](docs/estrategia-de-ramas.md) ([ADR-0003](docs/adr/ADR-0003-github-flow-y-proteccion-de-main.md)).

Para correr en local los tests funcionales (Newman) o las pruebas de la Lambda de alertas no hace falta instalar nada más: se corren con Docker. Ver [`tests/postman/README.md`](tests/postman/README.md) y [`lambda/alertas/README.md`](lambda/alertas/README.md).

### 2.5 Notas para Windows

- Usar **Git Bash** (viene con Git for Windows) para todos los comandos de este README. Comandos como `grep`, `sed` u `openssl` no están disponibles en PowerShell ni en CMD.
- **Docker Desktop necesita WSL 2.** El instalador lo ofrece; si no, ver la [guía de Docker para Windows](https://docs.docker.com/desktop/setup/install/windows-install/).
- Docker Desktop tiene que estar **abierto** antes de correr `docker compose`. Si no, aparece el error `failed to connect to the docker API`.
- Opcional: instalar todo con winget:

  ```bash
  winget install Docker.DockerDesktop Git.Git GitHub.cli Hashicorp.Terraform Amazon.AWSCLI
  ```

## 3. Cómo levantar Tero en local

Todos los comandos se corren desde la carpeta raíz del repositorio (en Windows, con Git Bash).

### 3.1 Clonar el repositorio

```bash
git clone https://github.com/Obligatorio-DevOps-ORT/Tero.git
cd Tero
```

### 3.2 Crear el archivo `.env`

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

Más detalle sobre cada variable en [8. Variables de entorno](#8-variables-de-entorno).

> **Atajo:** este bloque completa los tres secretos automáticamente sobre el `.env` recién copiado. Para ver después el usuario y la contraseña del admin: `grep ADMIN_ .env`.
>
> ```bash
> sed -i "s/^DB_PASSWORD=.*/DB_PASSWORD=$(openssl rand -hex 32)/" .env
> sed -i "s/^ADMIN_PASSWORD=.*/ADMIN_PASSWORD=$(openssl rand -hex 16)/" .env
> sed -i "s/^ADMIN_JWT_SECRET=.*/ADMIN_JWT_SECRET=$(openssl rand -hex 32)/" .env
> ```

### 3.3 Abrir Docker Desktop y esperar a que el motor esté listo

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

### 3.4 Construir las imágenes y levantar los servicios

```bash
docker compose up --build -d
```

- `--build` construye las imágenes a partir de los `Dockerfile` de `src/`.
- `-d` deja los contenedores corriendo en segundo plano y libera la terminal.

> ⏱️ La **primera vez** tarda bastante (unos 20 minutos, según la máquina y la conexión) porque descarga las imágenes base y compila los 6 servicios. Las siguientes veces usa la caché y tarda segundos.

### 3.5 Verificar que estén los 8 contenedores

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

### 3.6 Abrir la aplicación

| Servicio | URL | Acceso |
|----------|-----|--------|
| Tienda | http://localhost:8080 | Libre |
| Admin | http://localhost:8081 | Usuario y contraseña definidos en `ADMIN_USERNAME` y `ADMIN_PASSWORD` del `.env` |

Prueba rápida: en la tienda, agregar un producto al carrito y completar un pedido; en el admin, ver que el pedido aparece.

### 3.7 (Opcional) Entrar a la base de datos o a Redis

PostgreSQL y Redis **no publican puertos** en la máquina (solo son accesibles desde la red interna de Compose). Para consultarlos se entra al contenedor:

```bash
# PostgreSQL: listar las bases (tienen que aparecer orders, catalogdb y cartdb)
docker compose exec db psql -U retail_user -d orders -P pager=off -c "\l"

# PostgreSQL: abrir una consola interactiva (\q para salir)
docker compose exec db psql -U retail_user -d orders

# Redis (tiene que responder PONG)
docker compose exec redis redis-cli ping
```

### 3.8 Detener los servicios

```bash
docker compose down        # detiene y borra los contenedores; los datos se conservan
docker compose down -v     # además borra el volumen de la base: se pierden todos los datos
```

### 3.9 Problemas frecuentes

| Síntoma | Causa | Solución |
|---|---|---|
| `no configuration file provided: not found` | El comando se corrió fuera de la carpeta del repositorio | `cd` a la carpeta `Tero` y repetir |
| `failed to connect to the docker API` | Docker Desktop está cerrado | Abrir Docker Desktop, esperar a que inicie y repetir |
| Después de reiniciar la PC o Docker Desktop faltan `db`, `redis` y `ui` (`docker compose ps -a` los muestra como `Exited (255)`) y otros servicios se reinician cada pocos segundos | Docker se apagó sin `docker compose down`; esos tres servicios no tienen política de reinicio en `docker-compose.yml` | `docker compose up -d`. Para evitarlo, correr `docker compose down` antes de apagar la PC |
| `The "DB_PASSWORD" variable is not set` (u otra variable) | Falta el archivo `.env` o tiene valores vacíos | Crear o completar el `.env` ([3.2](#32-crear-el-archivo-env)) |
| `admin` se detiene o se reinicia al arrancar | Falta alguna variable `ADMIN_*` o `DB_PASSWORD` en el `.env` | Completar el `.env` y correr `docker compose up -d` |
| `password authentication failed for user "retail_user"` | Se cambió `DB_PASSWORD` después del primer arranque | `docker compose down -v` (borra los datos) y volver a levantar |
| `port is already allocated` | Otro programa usa el puerto 8080 u 8081 | Cerrar ese programa o detener el otro contenedor |
| La tienda no abre después de levantar un solo servicio | `docker compose up -d <servicio>` levanta solo ese servicio y sus dependencias | Correr `docker compose up -d` sin nombre y revisar `docker compose ps` |
| Un producto creado desde el admin no aparece en la tienda | catalog devuelve los productos de a 10 y la tienda pide solo la primera página; además el admin los crea sin categoría. Viene del proyecto original ([visto en S1-07](https://github.com/Obligatorio-DevOps-ORT/Tero/issues/7)) | No es un error de instalación: el producto está guardado. Si se borra otro, aparece |

## 4. Despliegue en AWS

Tero corre en AWS sobre **ECS Fargate**: los 6 servicios como *services* de ECS, detrás de un **Application Load Balancer** (la tienda en `/` y el admin en `/admin`), con **RDS** (PostgreSQL) y **ElastiCache** (Redis) en subredes privadas. Toda la infraestructura está en Terraform, en [`infra/`](infra/); las decisiones, con sus alternativas, están en [`docs/adr/`](docs/adr/README.md).

**Estado de los ambientes (05/12/2026):**

| Ambiente | Estado | Cómo se despliega |
|---|---|---|
| **dev** | Aplicado, con los 6 services | Solo, con cada merge a `main` |
| **test** | Aplicado, con los 6 services ([ADR-0038](docs/adr/ADR-0038-ambientes-test-y-prod.md)) | Solo, con cada merge a `main`, después de dev |
| **prod** | Aplicado, con los 6 services desde la primera promoción (05/12). **Del 07/12 al 15/12 está hibernado** para ahorrar costos: sin services ni NAT, así que su URL no responde. Se despierta antes de la defensa ([ADR-0038](docs/adr/ADR-0038-ambientes-test-y-prod.md)) | Con cada merge, después de test, con la aprobación de otro integrante |

**Entre la entrega (07/12) y la defensa (16/12) no se mergea a `main`.** La aprobación protege a prod, pero dev y test se vuelven a aplicar con cada merge, y en esas fechas se bajan para ahorrar (dev se recrea el 16/12) ([ADR-0038](docs/adr/ADR-0038-ambientes-test-y-prod.md)).

Los pasos de esta sección sirven para los tres ambientes: cambian el workspace y el archivo `envs/<ambiente>.tfvars`.

### 4.1 Cómo se despliega (automático)

Nadie despliega a mano: **cada merge a `main` despliega en dev, después en test y, con una aprobación, en prod**, siempre con la **misma imagen** ([ADR-0034](docs/adr/ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md), [ADR-0039](docs/adr/ADR-0039-promocion-a-test-y-prod.md)). El pipeline de [`.github/workflows/ci.yml`](.github/workflows/ci.yml) hace esto, en resumen (el diagrama completo, con cada etapa de seguridad, está en [`docs/pipeline.md`](docs/pipeline.md)):

```
En cada PR:     Gitleaks · Semgrep · SonarQube · Trivy · build y escaneo de las 6 imágenes · Terraform fmt, validate y plan por ambiente
                                         │
                              revisión y merge a main
                                         │
En main:        los mismos controles, salvo el plan ──► push a ECR de las imágenes ya escaneadas (tag = SHA del commit)
                ──► dev:  apply ──► verificación de cada service ──► tests con Newman
                ──► test: apply ──► verificación de cada service ──► tests con Newman
                ──► aprobación de otro integrante
                ──► prod: apply ──► verificación de cada service ──► prueba de humo
```

- **dev y test:** el `apply`, la verificación (cada service corre la imagen del commit) y la colección de Newman van en el mismo job, así nadie despliega otra versión en el medio. Si un ambiente falla, los siguientes no corren. Newman deja datos de prueba en los dos ambientes: un carrito con prefijo `postman-` y una orden a nombre de "Prueba Postman" ([`tests/postman/`](tests/postman/README.md)).
- **prod:** el job espera la aprobación (environment `prod`, sin auto-aprobación: no la puede dar quien mergeó). Después hace el `apply`, la verificación y una **prueba de humo**: un `GET` a la tienda y otro al catálogo, sin crear datos.

Para desplegar un cambio:

1. Abrir el PR y esperar los checks en verde. **Revisar el `Terraform plan (dev)`** del PR: es lo que se va a aplicar al mergear, salvo la imagen (el plan usa como `image_tag` el último commit de `main`, así que no muestra el cambio de imagen que sí hace el `apply`). Buscar `to change` o `to destroy` inesperados.
2. Con la aprobación de otro integrante, mergear.
3. En la pestaña **Actions** de GitHub, seguir la ejecución en `main`: los jobs **"Despliegue a dev / Desplegar y probar"** y **"Promoción a test / Desplegar y probar"**.
4. **Aprobar la promoción a prod** desde el run: botón **Review deployments** → `prod` → **Approve and deploy**. La aprueba un integrante que no mergeó. **Mientras prod hiberna (del 07/12 al 15/12), se rechaza** (**Reject**). Si quedaron varios runs esperando, se aprueba siempre **el más reciente**: aprobar uno viejo desplegaría una versión anterior, y si después hubo 10 merges o más, su imagen ya no está en ECR, así que las tasks no arrancarían ([ADR-0039](docs/adr/ADR-0039-promocion-a-test-y-prod.md)).
5. Cuando termina **"Promoción a prod / Desplegar y probar"**, abrir la tienda en la URL del ambiente (ver [4.2 Ver el ambiente](#42-ver-el-ambiente)).

Verificado el 05/12/2026 con el merge del #155 (run CI #177, commit `b038264`): dev y test con Newman en verde, promoción a prod aprobada por otro integrante y prueba de humo OK, en 32 min 34 s.

Si la imagen nueva no arranca, el *circuit breaker* de ECS vuelve solo a la versión anterior y el job de despliegue falla ([ADR-0033](docs/adr/ADR-0033-servicios-ecs-con-service-connect.md)): el ambiente no queda roto, y la versión no se promueve al siguiente.

### 4.2 Ver el ambiente

Estos comandos no cambian nada. Funcionan desde AWS CloudShell o desde la PC con el AWS CLI configurado (ver [2.3 Acceso a la cuenta de AWS](#23-acceso-a-la-cuenta-de-aws)). En CloudShell, la región de la consola tiene que ser Ohio (`us-east-2`). Para otro ambiente, cambiar `dev` por `test` o `prod`:

```bash
# URL del ambiente: buscar el load balancer tero-dev-alb
aws elbv2 describe-load-balancers --names tero-dev-alb --query 'LoadBalancers[0].DNSName' --output text
# → tero-dev-alb-<número>.us-east-2.elb.amazonaws.com
#   abrir http://<ese DNS> (tienda) y http://<ese DNS>/admin (panel de administración)

# Estado de los 6 services: tareas deseadas y corriendo
aws ecs describe-services --cluster tero-dev \
  --services catalog cart orders checkout ui admin \
  --query 'services[].[serviceName,desiredCount,runningCount]' --output table
# → una fila por service: nombre, tareas deseadas y tareas corriendo (todo bien: 1 y 1)
```

Si un service muestra menos tareas corriendo que deseadas, o `LoadBalancerNotFound` aparece en el primer comando, ver [`docs/procedimientos-alarmas.md`](docs/procedimientos-alarmas.md) (en el segundo caso, revisar primero la región). Verificado en dev el 05/12/2026: los 6 services con 1 tarea deseada y 1 corriendo.

Desde Terraform (con el workspace del ambiente seleccionado, ver [4.4 Preparar Terraform en la PC](#44-preparar-terraform-en-la-pc)), `terraform output` muestra todos los datos del ambiente: `alb_url`, `ecs_cluster_name`, `log_group_names`, `dashboard_url`, etc.

### 4.3 Logs, métricas y alertas

Todo está en **CloudWatch**, en la región `us-east-2`. La evidencia de que funciona, con capturas, está en [`docs/observabilidad/`](docs/observabilidad/README.md).

**Logs.** Cada servicio escribe una línea JSON por evento, con los campos `time`, `level`, `msg` y `service`, y en cada request además `method`, `path`, `status` y `duration_ms` ([ADR-0023](docs/adr/ADR-0023-formato-comun-de-logs.md)). Los 6 servicios mandan sus logs a CloudWatch Logs, cada uno a su log group `/ecs/tero-<env>/<servicio>`, por ejemplo `/ecs/tero-dev/catalog`. Se guardan 7 días en dev y test y 30 días en prod ([ADR-0024](docs/adr/ADR-0024-logs-en-cloudwatch.md)). Para buscar: **CloudWatch → Logs Insights**, elegir uno o varios log groups y correr una consulta. Por ejemplo, los errores 5xx de la última hora:

```
filter msg = "request" and status >= 500
| fields @timestamp, service, method, path, status, duration_ms
| sort @timestamp desc
```

Más consultas en [Logs centralizados](docs/observabilidad/README.md#logs-centralizados). Ojo: el log group de cart es `/ecs/tero-<env>/cart`, pero en el JSON el campo `service` dice `carts`, que es el nombre del servicio en la red.

**Métricas y dashboard.** Container Insights publica CPU, memoria y red por servicio. El dashboard **`tero-<env>`** (CloudWatch → Dashboards; link directo con `terraform output dashboard_url`) muestra en una pantalla el estado de las alarmas, las tareas corriendo, los errores 5xx, la CPU y la memoria por servicio, y los requests y el tiempo de respuesta del ALB ([ADR-0037](docs/adr/ADR-0037-metricas-y-dashboard-de-cloudwatch.md)). Existe en dev y prod; test no tiene Container Insights ([ADR-0038](docs/adr/ADR-0038-ambientes-test-y-prod.md)).

**Alarmas** ([ADR-0035](docs/adr/ADR-0035-alarmas-de-cloudwatch.md)):

| Alarma | Se dispara cuando | Dónde |
|---|---|---|
| `tero-<env>-<servicio>-sin-tareas` | Un servicio no tiene ninguna tarea corriendo durante 2 minutos | Donde está Container Insights (dev y prod) |
| `tero-<env>-alb-5xx` | Hay 5 o más errores 5xx en 5 minutos (de los servicios o del propio ALB) | Los tres ambientes |

Las dos publican en el tema SNS `tero-<env>-alertas`, también cuando vuelven a OK. Qué hacer cuando se dispara cada una: [`docs/procedimientos-alarmas.md`](docs/procedimientos-alarmas.md).

**Avisos en Discord.** La Lambda `tero-<env>-alertas` está suscrita a ese tema y manda cada cambio de estado al canal `#alertas` de Discord: en rojo cuando se dispara, en verde cuando vuelve a OK, con un link al procedimiento de respuesta ([ADR-0031](docs/adr/ADR-0031-lambda-de-alertas-a-discord.md), [ADR-0040](docs/adr/ADR-0040-lambda-de-alertas-con-terraform.md)). El código está en [`lambda/alertas/`](lambda/alertas/README.md) y sus logs en `/aws/lambda/tero-<env>-alertas`. Para probar la cadena completa sin romper nada, forzar el estado de una alarma: CloudWatch la vuelve a OK sola en la evaluación siguiente:

```bash
aws cloudwatch set-alarm-state --alarm-name tero-dev-alb-5xx \
  --state-value ALARM --state-reason "Prueba de la notificación"
```

### 4.4 Preparar Terraform en la PC

Hace falta para correr un `plan` o aplicar algo a mano. Requiere Terraform y claves de AWS de un usuario de IAM (ver [2. Requisitos previos](#2-requisitos-previos)).

> **Sin claves también se puede leer un plan.** El acceso por AWS Builder ID no da claves para la PC. Pero cada PR corre `terraform plan` en los 4 checks **`Terraform plan (dev/test/prod/global)`**: en la pestaña **Checks** del PR, abrir el job del ambiente y leer el resultado (`Plan: N to add, N to change, N to destroy`).

```bash
cd infra
terraform init                          # descarga el provider y se conecta al state en S3
terraform workspace select dev          # un workspace por ambiente: dev, test o prod (ADR-0006)
terraform plan -var-file=envs/dev.tfvars -var image_tag=$(git rev-parse origin/main)
```

- **El workspace y el `.tfvars` tienen que coincidir.** El workspace decide dónde se guarda el state; el `.tfvars`, con qué valores se crea. Si no coinciden, el `plan` falla antes de tocar AWS (`El workspace 'dev' no coincide con el env 'test'`).
- **Si cambió el bucket del state** (por ejemplo, al pasar a otra cuenta, [ADR-0014](docs/adr/ADR-0014-cuenta-aws-propia.md)), `terraform init` pide reconfigurar: correr `terraform init -reconfigure`.
- Antes del `plan`, `git fetch` para que `origin/main` sea el último commit.
- En Windows, `terraform init` agrega una línea a `infra/.terraform.lock.hcl`. No commitearla salvo que el PR trate del provider: `git restore infra/.terraform.lock.hcl` antes del `git add`.
- Los recursos compartidos (repositorios de ECR) están en otro root, [`infra/global/`](infra/global/), con su propio state y **sin** workspaces ni `.tfvars` ([ADR-0012](docs/adr/ADR-0012-repositorios-ecr-compartidos.md)).

### 4.5 Aplicar un cambio a mano

Evitarlo: todo cambio de infraestructura entra por un PR y lo aplica el pipeline. Si hace falta igual:

> ⚠️ **Todo `terraform apply` manual tiene que pasar `-var image_tag`.** Sin el tag, Terraform **borra los 6 services** ([ADR-0034](docs/adr/ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md)).

```bash
git fetch
terraform plan -var-file=envs/dev.tfvars -var image_tag=$(git rev-parse origin/main) -out=dev.tfplan
terraform apply dev.tfplan
```

Guardar el plan con `-out` hace que el `apply` haga exactamente lo que se revisó, sin volver a calcularlo. Leer el plan antes del `apply`: buscar `to change` o `to destroy` inesperados. Los `*.tfplan` están en el `.gitignore` porque guardan los valores en texto plano ([ADR-0038](docs/adr/ADR-0038-ambientes-test-y-prod.md)). El próximo merge a `main` vuelve a aplicar lo que está en el repositorio: un cambio hecho a mano (o desde la consola de AWS) que no esté en `main` se pierde.

### 4.6 Desplegar un ambiente desde cero

Para levantar un ambiente nuevo o rearmar todo en otra cuenta. Es el orden que se siguió el 04/12 para crear test y prod ([ADR-0038](docs/adr/ADR-0038-ambientes-test-y-prod.md)). En la cuenta actual, los pasos 1 a 3 ya están hechos, y los pasos 4 a 6 ya se hicieron en los tres ambientes.

**1. Bucket del state (una vez por cuenta, a mano).** Es lo único que no crea Terraform: no puede guardar su state en algo que todavía no existe ([ADR-0005](docs/adr/ADR-0005-estado-remoto-s3.md)). El de la cuenta actual es `tero-tfstate-550842784335`. En una cuenta nueva:

```bash
CUENTA=$(aws sts get-caller-identity --query Account --output text)
aws s3api create-bucket --bucket tero-tfstate-$CUENTA --region us-east-2 \
  --create-bucket-configuration LocationConstraint=us-east-2
aws s3api put-bucket-versioning --bucket tero-tfstate-$CUENTA \
  --versioning-configuration Status=Enabled
```

Después, poner ese nombre en `infra/backend.tf` y en `infra/global/backend.tf`, y correr `terraform init -reconfigure` en las dos carpetas.

**2. Repositorios de ECR (una vez por cuenta).**

```bash
cd infra/global
terraform init
terraform apply          # crea los 6 repositorios tero-<servicio>
```

**3. Secrets y variables de GitHub Actions** (una vez por repositorio): ver [8.6 Pipeline](#86-pipeline-secrets-y-variables-de-github-actions).

**4. Infraestructura base del ambiente.** El `.tfvars` del ambiente tiene que tener en `true` `enable_nat_gateway`, `enable_rds` y `enable_redis` (por PR, como cualquier cambio). Después:

```bash
cd infra
terraform init
terraform workspace select -or-create test
terraform plan -var-file=envs/test.tfvars -out=test.tfplan
terraform apply test.tfplan
```

En este procedimiento, es el **único** `apply` sin `image_tag`, porque el ambiente todavía no tiene services: crea la red, el NAT, el ALB, el cluster, la base, Redis, los log groups, las alarmas, la Lambda de alertas y los secretos vacíos (admin y webhook de Discord). RDS tarda unos 10 minutos.

**5. Cargar los secretos.** Terraform lo crea vacío para que el valor no quede en el state ([ADR-0027](docs/adr/ADR-0027-credenciales-en-secrets-manager-fuera-del-state.md)). Sin este paso admin no arranca. Correrlo en CloudShell (trae `jq` y `openssl`):

```bash
read -s -p "Contraseña del admin: " ADMIN_PASSWORD; echo
export ADMIN_PASSWORD
export JWT_SECRET=$(openssl rand -hex 32)
jq -n '{username: "admin", password: env.ADMIN_PASSWORD, jwt_secret: env.JWT_SECRET}' \
  | aws secretsmanager put-secret-value --secret-id tero-test/admin --secret-string file:///dev/stdin
unset ADMIN_PASSWORD JWT_SECRET
```

`read -s` no muestra la contraseña ni la guarda en el historial. `jq` arma el JSON desde las variables y lo pasa por la entrada estándar (`file:///dev/stdin`), así la contraseña tampoco aparece como argumento de ningún comando, donde la podría ver otro proceso de la máquina ([ADR-0038](docs/adr/ADR-0038-ambientes-test-y-prod.md)).

Lo mismo con la URL del webhook de Discord de la Lambda de alertas: Terraform crea el secreto `tero-<env>/discord-webhook` vacío y, hasta cargarlo, cada alarma termina en un error de la Lambda. Es la misma URL en los tres ambientes ([ADR-0040](docs/adr/ADR-0040-lambda-de-alertas-con-terraform.md)):

```bash
read -s -p "URL del webhook de Discord: " URL; echo
aws secretsmanager put-secret-value --secret-id tero-test/discord-webhook --secret-string "$URL"
unset URL
```

**6. Crear las bases `catalogdb` y `cartdb` (una vez por ambiente).** Lo hace `init-db.sql`, desde una tarea de ECS que corre y termina ([ADR-0026](docs/adr/ADR-0026-postgres-en-rds.md)). Terraform deja el comando armado:

```bash
TAREA=$(eval "$(terraform output -raw init_db_run_command)")
aws ecs wait tasks-stopped --cluster tero-test --tasks "$TAREA"
aws ecs describe-tasks --cluster tero-test --tasks "$TAREA" \
  --query 'tasks[0].containers[0].exitCode'      # 0 = bases creadas
```

Si da `1`, el detalle está en el log group `/ecs/tero-test/init-db`. Correrlo una segunda vez falla con `database "catalogdb" already exists`: no es un problema, las bases ya estaban.

**7. Desplegar los services.** Lo hace el pipeline en el próximo merge a `main` (en prod, con la aprobación). Para hacerlo a mano, con una imagen que ya esté en ECR (cualquier SHA de `main` que el pipeline haya publicado):

```bash
SHA=$(git rev-parse origin/main)
aws ecr describe-images --repository-name tero-catalog --image-ids imageTag=$SHA   # comprobar que existe
terraform plan -var-file=envs/test.tfvars -var image_tag=$SHA -out=test.tfplan
terraform apply test.tfplan
```

**8. Probar:** abrir la URL del ambiente (`terraform output -raw alb_url`), hacer una compra en la tienda y entrar al admin con el usuario `admin` y la contraseña del paso 5.

### 4.7 Volver a una versión anterior

| Forma | Cuándo | Cómo |
|---|---|---|
| **Automática** | La versión nueva no arranca | El *circuit breaker* de ECS vuelve solo a la anterior; el job de despliegue de ese ambiente falla y la versión no se promueve |
| **Rollback con el workflow** (primer paso) | La versión nueva arranca pero tiene un error: frenar el problema ya | **Actions** → **Rollback** → **Run workflow**, con el ambiente y el SHA de la última versión buena. Redespliega esa imagen con las mismas verificaciones y tests, sin credenciales en la PC; en prod pide aprobación. Pasos en [`docs/rollback.md`](docs/rollback.md) ([ADR-0041](docs/adr/ADR-0041-rollback-con-un-workflow-manual.md)) |
| **Revertir el merge con un PR** (siempre, después del rollback) | La versión nueva arranca pero tiene un error, o el error vino de un cambio de infraestructura | Botón **Revert** del PR mergeado en GitHub, o `git revert -m 1 <sha-del-merge>` en una rama nueva (pasos en [Cómo revertir un despliegue](docs/procedimientos-alarmas.md#cómo-revertir-un-despliegue)) → PR → merge. El pipeline despliega el código anterior con un SHA nuevo, y `main` queda igual a lo que corre |
| **Desplegar un SHA anterior desde la PC** | Solo si el pipeline no está disponible | `terraform apply -var-file=envs/dev.tfvars -var image_tag=<SHA anterior>`, con credenciales de AWS en la PC |

Después de un revert, volver a mergear la rama original **no** trae el cambio de nuevo: Git considera que esos commits ya están en `main`. Para recuperarlo, la rama del arreglo empieza revirtiendo el revert ([Cómo revertir un despliegue](docs/procedimientos-alarmas.md#cómo-revertir-un-despliegue)).

Con el rollback (y con la última forma), `main` y lo que corre en AWS quedan distintos hasta el próximo merge, que vuelve a desplegar el último commit: después hay que revertir el merge igual. Solo se puede volver a las imágenes que ECR conserva: las **10 últimas** de cada servicio ([ADR-0013](docs/adr/ADR-0013-configuracion-repositorios-ecr.md)). Para ver cuáles hay:

```bash
aws ecr describe-images --repository-name tero-catalog \
  --query 'sort_by(imageDetails,&imagePushedAt)[].[imageTags[0],imagePushedAt]' --output table
```

### 4.8 Prender y apagar recursos

El NAT, RDS, Redis y Container Insights cobran por hora (unos USD 3 por día por ambiente). La cuenta está en el plan pago, con un **límite de gasto de USD 100 por mes** y alertas por mail al 50, 75 y 90 %: si se llega al límite, AWS pausa todos los recursos, prod incluido ([ADR-0014](docs/adr/ADR-0014-cuenta-aws-propia.md), [ADR-0038](docs/adr/ADR-0038-ambientes-test-y-prod.md)). Se prenden y se apagan con los `enable_*` del `.tfvars` (ver [8.5 En AWS: valores por ambiente](#85-en-aws-valores-por-ambiente-tfvars)), **siempre con un PR**: el pipeline aplica el `.tfvars` de dev y de test en cada merge, y el de prod cuando se aprueba la promoción, así que lo que se apague a mano se vuelve a prender en el próximo despliegue.

- **Sin NAT** (`enable_nat_gateway = false`), las tareas no pueden bajar imágenes, leer secretos ni mandar logs ([ADR-0010](docs/adr/ADR-0010-salida-internet-subredes-privadas.md)).
- **Sin RDS** (`enable_rds = false`) no se crean los services, y **se borra la base con sus datos** (en dev y test no queda snapshot). En prod no se puede: la base tiene protección contra borrado. Al volver a prenderla, repetir el paso 6 de [4.6 Desplegar un ambiente desde cero](#46-desplegar-un-ambiente-desde-cero) (crear `catalogdb` y `cartdb`). El secreto de admin no se borra: no depende de `enable_rds`.
- **Sin Redis** (`enable_redis = false`) no se crea checkout.

## 5. Comandos útiles

```bash
# Reconstruir y reiniciar un servicio después de cambiar su código
docker compose up --build -d <servicio>

# Seguir los logs de un servicio (Ctrl+C para salir; el servicio sigue corriendo)
docker compose logs -f <servicio>

# Ver también los contenedores detenidos
docker compose ps -a
```

Para detener los servicios, ver [3.8 Detener los servicios](#38-detener-los-servicios).

---

## 6. Arquitectura de microservicios

Esta es la arquitectura en local (docker compose). La de AWS está en [`docs/arquitectura.md`](docs/arquitectura.md).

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

### 6.1 Flujo de comunicación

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
| Admin      | PostgreSQL | TCP       | Acceso directo a `catalogdb` y `orders`  |

---

## 7. Tecnologías por servicio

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

### 7.1 Dependencias clave

| Servicio     | Dependencias destacadas                                               |
|--------------|-----------------------------------------------------------------------|
| **catalog**  | `gin-gonic/gin`, `gorm`, `go-gorm/postgres`, OpenTelemetry           |
| **cart**     | `FastAPI`, `Uvicorn`, `Pydantic`, `psycopg2`, Prometheus client       |
| **checkout** | `NestJS`, `ioredis`, `class-validator`, OpenTelemetry                 |
| **orders**   | `gin-gonic/gin`, `gorm`, `go-gorm/postgres`, Prometheus              |
| **ui**       | `express`, `http-proxy-middleware`                                    |
| **admin**    | `express`, `pg`, `jsonwebtoken`, `cookie-parser`                      |

### 7.2 Notas de build

- **catalog se compila sin CGO**, para que el binario sea estático y la imagen pueda ser distroless. Por eso no funciona su modo de persistencia `in-memory`, que usa SQLite y necesita CGO: catalog siempre usa PostgreSQL, en local y en AWS ([ADR-0020](docs/adr/ADR-0020-imagenes-multi-stage-minimas-no-root.md)). orders no usa SQLite.
- **checkout usa el Yarn 4 del repositorio** (`.yarn/releases/`, indicado en `src/checkout/.yarnrc.yml`), con dos protecciones contra paquetes maliciosos:
  - `npmMinimalAgeGate: "7d"`: no instala versiones publicadas hace menos de 7 días. Si una dependencia nueva es demasiado reciente, Yarn la rechaza: hay que esperar o elegir una versión anterior. Una excepción se agrega en `npmPreapprovedPackages`, con un comentario que diga hasta cuándo ([ADR-0022](docs/adr/ADR-0022-seguridad-del-pipeline.md), [ADR-0025](docs/adr/ADR-0025-trivy-dependencias-e-imagenes.md));
  - `enableScripts: false`: no corre los scripts de instalación de las dependencias.
  - Si se cambian las dependencias, commitear también el `yarn.lock`: el build usa `yarn install --immutable` y falla si no coinciden.
- **cart fija todas sus dependencias en `requirements.txt`, también las indirectas.** El Dockerfile instala con `pip install --no-deps` y corre `pip check`: si falta fijar alguna, el build falla. Cómo agregar una dependencia nueva: ver [ADR-0025](docs/adr/ADR-0025-trivy-dependencias-e-imagenes.md).

---

## 8. Variables de entorno

Los servicios reciben las mismas variables en local y en AWS; lo que cambia es de dónde sale cada valor. En ningún caso hay secretos en el repositorio:

| Dónde | Valores que no son secretos | Secretos |
|---|---|---|
| **Local** (Docker Compose) | `docker-compose.yml` ([8.2](#82-valores-fijos-en-docker-composeyml)) | Archivo `.env` de cada persona ([8.1](#81-secretos-archivo-env)) |
| **AWS**, servicios de ECS | Task definitions que arma Terraform en [`infra/services.tf`](infra/services.tf) ([8.3](#83-en-aws-variables-de-los-servicios)) | AWS Secrets Manager ([8.3](#83-en-aws-variables-de-los-servicios)) |
| **AWS**, infraestructura | `infra/envs/<ambiente>.tfvars` ([8.5](#85-en-aws-valores-por-ambiente-tfvars)) | No hay: los `.tfvars` no tienen secretos |
| **Pipeline** (GitHub Actions) | Variables del repositorio ([8.6](#86-pipeline-secrets-y-variables-de-github-actions)) | Secrets del repositorio ([8.6](#86-pipeline-secrets-y-variables-de-github-actions)) |

Para correr Tero en local alcanza con los dos primeros grupos:

1. **Secretos**: los completa cada persona en un archivo `.env` (no se sube al repositorio).
2. **Valores fijos**: ya están en `docker-compose.yml` y no hace falta tocarlos para correr Tero en local.

### 8.1 Secretos (archivo `.env`)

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

### 8.2 Valores fijos (en `docker-compose.yml`)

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

### 8.3 En AWS: variables de los servicios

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
| admin | `ADMIN_USERNAME`, `ADMIN_PASSWORD`, `ADMIN_JWT_SECRET` | Bloque `secrets` | Secreto `tero-<env>/admin` (JSON con `username`, `password` y `jwt_secret`). Terraform lo crea vacío y el valor se carga por CLI (ver [4. Despliegue en AWS](#4-despliegue-en-aws)); su ARN está en el output `admin_secret_arn` |
| checkout | `RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL` | `rediss://<endpoint de ElastiCache>:6379` | Redis en ElastiCache, cifrado en tránsito (por eso `rediss`) ([ADR-0030](docs/adr/ADR-0030-redis-en-elasticache.md)); output `redis_url` |
| ui, checkout | `RETAIL_UI_ENDPOINTS_*`, `RETAIL_CHECKOUT_ENDPOINTS_ORDERS` | Iguales que en local (`http://catalog:8080`, …) | Service Connect resuelve los nombres de los servicios dentro del cluster, como lo hace Compose en local ([ADR-0033](docs/adr/ADR-0033-servicios-ecs-con-service-connect.md)) |

`GIN_MODE` (catalog y orders) y `PORT` (carts) tienen el mismo valor que en local.

### 8.4 En AWS: variables de la Lambda de alertas

La Lambda `tero-<env>-alertas` ([`lambda/alertas/`](lambda/alertas/README.md)) recibe estas variables, que arma Terraform en el módulo `infra/modules/alertas` ([ADR-0031](docs/adr/ADR-0031-lambda-de-alertas-a-discord.md), [ADR-0040](docs/adr/ADR-0040-lambda-de-alertas-con-terraform.md)):

| Variable | Para qué | Valor |
|---|---|---|
| `WEBHOOK_SECRET_ARN` | Dónde leer la URL del webhook de Discord | ARN del secreto `tero-<env>/discord-webhook` (la URL es secreta: permite publicar en el canal). El valor se carga por CLI: ver [4.6 Desplegar un ambiente desde cero](#46-desplegar-un-ambiente-desde-cero), paso 5 |
| `AMBIENTE` | Se muestra en cada mensaje | `dev`, `test` o `prod` |
| `RUNBOOK_URL` | Link "Qué hacer" de cada mensaje | `https://github.com/Obligatorio-DevOps-ORT/Tero/blob/main/docs/procedimientos-alarmas.md` (no es secreta: es un archivo público del repositorio) |
| `DISCORD_WEBHOOK_URL` | **Solo para probar en local**: la URL directa, sin Secrets Manager | No se define en AWS |

### 8.5 En AWS: valores por ambiente (`.tfvars`)

La misma configuración de Terraform crea los tres ambientes. Lo que cambia entre ellos está en [`infra/envs/`](infra/envs/) ([ADR-0009](docs/adr/ADR-0009-tfvars-por-ambiente.md)). Test es liviano: prende solo lo que necesitan los services y deja el resto en los valores por defecto, para poder bajarlo y recrearlo sin trabas; prod suma las protecciones contra borrado, los backups y Container Insights ([ADR-0038](docs/adr/ADR-0038-ambientes-test-y-prod.md)). Los valores entre paréntesis no están en el archivo: son el valor por defecto de [`infra/variables.tf`](infra/variables.tf).

| Variable | Para qué | dev | test | prod |
|---|---|---|---|---|
| `env` | Nombre del ambiente; tiene que coincidir con el workspace de Terraform | `dev` | `test` | `prod` |
| `vpc_cidr` | Rango de IPs de la VPC (uno distinto por ambiente) | `10.0.0.0/16` | `10.1.0.0/16` | `10.2.0.0/16` |
| `enable_nat_gateway` | Salida a internet de las subredes privadas. **Sin NAT, las tareas no pueden bajar las imágenes de ECR, leer Secrets Manager ni mandar logs** ([ADR-0010](docs/adr/ADR-0010-salida-internet-subredes-privadas.md)) | `true` | `true` | `true` |
| `enable_rds` | Crea la base de datos en RDS. Sin base no se crean los services | `true` | `true` | `true` |
| `enable_redis` | Crea Redis en ElastiCache. Sin Redis no se crea checkout | `true` | `true` | `true` |
| `enable_container_insights` | Métricas de CPU, memoria y red por servicio. Sin Container Insights no se crean el dashboard ni las alarmas de servicio sin tareas ([ADR-0018](docs/adr/ADR-0018-container-insights.md), [ADR-0035](docs/adr/ADR-0035-alarmas-de-cloudwatch.md), [ADR-0037](docs/adr/ADR-0037-metricas-y-dashboard-de-cloudwatch.md)) | `true` | (`false`) | `true` |
| `log_retention_days` | Días que se guardan los logs en CloudWatch ([ADR-0024](docs/adr/ADR-0024-logs-en-cloudwatch.md)) | `7` | `7` | `30` |
| `fargate_base` | Tareas que corren siempre en Fargate normal; el resto va a Fargate Spot, más barato ([ADR-0017](docs/adr/ADR-0017-capacity-providers.md)) | (`0`) | (`0`) | `1` |
| `db_backup_retention_period` | Días de backups automáticos de RDS | (`1`) | (`1`) | `7` |
| `db_deletion_protection` / `db_skip_final_snapshot` | Protegen la base contra un borrado accidental | (`false` / `true`) | (`false` / `true`) | `true` / `false` |
| `secrets_recovery_window_in_days` | Días para recuperar un secreto borrado | (`0`) | (`0`) | `7` |
| `redis_snapshot_retention_limit` | Días de snapshots de Redis | (`0`) | (`0`) | `1` |
| `alb_deletion_protection` | Impide borrar el load balancer | (`false`) | (`false`) | `true` |
| `aws_region` | Región de AWS | (`us-east-2`) | (`us-east-2`) | (`us-east-2`) |

Los `enable_*` cobran por hora: ver [4.8 Prender y apagar recursos](#48-prender-y-apagar-recursos).

`image_tag` no está en ningún `.tfvars`: es el tag de las imágenes que despliegan los services (el SHA del commit) y se pasa con `-var image_tag=<SHA>`. El pipeline lo pasa solo; **en un `terraform apply` manual hay que pasarlo siempre**, porque sin él Terraform borra los services ([ADR-0034](docs/adr/ADR-0034-despliegue-con-terraform-apply-desde-el-pipeline.md); ver [4. Despliegue en AWS](#4-despliegue-en-aws)).

### 8.6 Pipeline: secrets y variables de GitHub Actions

Se configuran en GitHub, en **Settings → Secrets and variables → Actions**. Lo secreto va en **Secrets** (GitHub lo oculta en los logs) y lo demás en **Variables**, a la vista del equipo ([ADR-0015](docs/adr/ADR-0015-credenciales-aws-ci.md)).

| Tipo | Nombre | Para qué |
|---|---|---|
| Secret | `AWS_ACCESS_KEY_ID` | Access key del usuario IAM `tero-ci` (sin acceso a la consola) |
| Secret | `AWS_SECRET_ACCESS_KEY` | Secret key de `tero-ci` |
| Secret | `SONAR_TOKEN` | Token del análisis de calidad en SonarQube Cloud ([ADR-0028](docs/adr/ADR-0028-calidad-con-sonarqube-cloud.md)) |
| Variable | `AWS_REGION` | `us-east-2` |
| Variable | `ECR_REGISTRY` | URL del registry de ECR de la cuenta. Las imágenes se publican como `${ECR_REGISTRY}/tero-<servicio>:<SHA>` ([ADR-0019](docs/adr/ADR-0019-imagenes-etiquetadas-con-sha.md)) |

Los jobs de despliegue reciben solo `AWS_ACCESS_KEY_ID` y `AWS_SECRET_ACCESS_KEY`, no el `SONAR_TOKEN` ([ADR-0039](docs/adr/ADR-0039-promocion-a-test-y-prod.md)).

Los environments `dev`, `test` y `prod` (**Settings → Environments**) los usan los jobs de despliegue de cada ambiente. Los tres solo aceptan despliegues desde `main`, y `prod` además exige la aprobación de otro integrante: los tres integrantes como *Required reviewers*, *Prevent self-review* activado y sin bypass para administradores (S4-02, [ADR-0039](docs/adr/ADR-0039-promocion-a-test-y-prod.md)).

---

## 9. Estructura del repositorio

```
Tero/
├── .github/
│   ├── workflows/ci.yml        # CI/CD: secretos, análisis estático, calidad, dependencias, build, Terraform, push a ECR y promoción dev → test → prod
│   ├── workflows/desplegar.yml # Workflow reutilizable que despliega y prueba un ambiente (lo llaman ci.yml y rollback.yml)
│   ├── workflows/rollback.yml  # Rollback manual: redespliega en un ambiente la imagen de un SHA anterior
│   └── pull_request_template.md
├── docs/
│   ├── adr/                    # Decisiones de arquitectura (ADR-NNNN-nombre.md), con índice en README.md
│   ├── tablero/                # Capturas del tablero Kanban (inicio, mitad y cierre)
│   ├── pr-con-revision/        # Evidencia de PRs con revisión real (#102 y #126)
│   ├── observabilidad/         # Evidencia de métricas (Container Insights), dashboard y logs centralizados
│   ├── promocion/              # Evidencia de la primera promoción de dev a test y prod
│   ├── rollback/               # Evidencia de la prueba del rollback (v1.0.0 → versión anterior → v1.0.0)
│   ├── arquitectura.md               # Diagramas de la arquitectura general en AWS y de las llamadas entre servicios
│   ├── estrategia-de-ramas.md        # Diagrama de la estrategia de ramas (GitHub Flow) y reglas de los PRs
│   ├── informe-analisis-estatico.md  # Resultados del análisis estático y recomendaciones
│   ├── lecciones-aprendidas.md       # Lo que aprendió cada integrante y el equipo durante el obligatorio
│   ├── observaciones-auditor.md      # Cómo se resolvió cada observación del auditor
│   ├── pipeline.md                   # Diagrama del pipeline de CI/CD con las etapas de seguridad
│   ├── procedimientos-alarmas.md     # Qué hacer cuando se dispara cada alarma, y cómo revertir un despliegue
│   ├── registro-de-hallazgos.md      # Hallazgos de seguridad: remediaciones y excepciones justificadas
│   ├── rollback.md                   # Cómo volver a una versión anterior (workflow de rollback y revert con PR)
│   └── uso-de-ia.md                  # Herramientas de IA usadas por el equipo, para qué y cómo se verificó lo generado
├── infra/                      # Infraestructura como código (Terraform)
│   ├── envs/                   # Valores por ambiente: dev.tfvars, test.tfvars, prod.tfvars
│   ├── global/                 # Recursos compartidos entre ambientes (repositorios ECR)
│   ├── modules/                # Módulos reutilizables (red, ALB, cluster y services de ECS, ECR, RDS, Redis, secretos, logs, alarmas, Lambda de alertas, dashboard)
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
│   └── postman/                # Colección de Postman con el flujo de compra (Newman la corre en el CI contra dev y test)
├── .env.example                # Plantilla de variables de entorno (copiar a .env; ver "8. Variables de entorno")
├── .gitattributes              # Fuerza fin de línea LF en init-db.sql y en el código de la Lambda (los lee Terraform)
├── .gitignore                  # Excluye .env, el estado y los planes de Terraform y los reportes locales (Semgrep, Newman)
├── .gitleaks.toml              # Configuración del escaneo de secretos
├── docker-compose.yml          # Levanta los 8 contenedores en local
├── init-db.sql                 # Crea catalogdb y cartdb, permisos y tabla del carrito (en local al primer arranque; en AWS con la task init-db)
└── sonar-project.properties    # Configuración del análisis de SonarQube Cloud
```

Cada microservicio de `src/` tiene su propio `Dockerfile` (multi-stage, usuario no-root) y su `.dockerignore`.
