# ADR-0025: Trivy para dependencias e imágenes, con umbral HIGH/CRITICAL con parche

- **Estado:** Aceptada
- **Fecha:** 2026-11-25 (dependencias) · 2026-11-29 (imágenes)
- **Decisores:** @nicokuro (propuesta), revisado por @Mariocgf y @RominaRamon10
- **Tarea / PRs:** S2-08 (#24), PR #115 · S3-06 (#40)

## Contexto

La letra (sección 5) pide que el pipeline analice las dependencias (SCA) y las imágenes de contenedor, y que **falle ante vulnerabilidades CRITICAL o HIGH**, salvo las que no tengan parche disponible. Hay tres condiciones que pesan en la decisión:

- **Tres lenguajes y tres gestores de paquetes:** Go (`go.sum`), Python (`requirements.txt`) y Node (`yarn.lock` en checkout, `package-lock.json` en ui y admin).
- **Las imágenes traen más que nuestras dependencias:** el sistema operativo de la imagen base (Debian o Alpine), el binario de Go compilado con su librería estándar y las herramientas que vienen con la imagen oficial de Node (`npm`, `npx`, `corepack`).
- **"Sin parche disponible" admite dos lecturas:** que no exista versión corregida, o que exista pero no la podamos aplicar. Se consultó al docente: se interpreta como **vulnerabilidades sin versión corregida** (ver el comentario en #24).

## Decisión

Usamos **Trivy** en dos modos, con el mismo criterio en los dos:

```
--scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1
```

- `--severity HIGH,CRITICAL`: el umbral que pide la letra.
- `--ignore-unfixed`: no falla por vulnerabilidades sin versión corregida, que es la interpretación que confirmó el docente.
- `--exit-code 1`: si encuentra algo, el paso falla y frena el PR o la publicación.
- Siempre con la **imagen oficial fijada** (`aquasec/trivy:0.76.2`) y con `docker run`: el mismo comando que en local y sin actions de terceros, igual que Gitleaks y Semgrep ([ADR-0022](ADR-0022-seguridad-del-pipeline.md)).

### 1. Dependencias del repo (modo `fs`, S2-08)

- Job propio, **"Dependencias vulnerables (Trivy)"**, en cada PR y en cada push a `main`. Es **check obligatorio** del ruleset.
- Escanea la raíz del repo (`trivy fs .`): lee los archivos de dependencias de los 6 servicios.
- **Primera corrida: 74 hallazgos, todos con parche** (las corridas con y sin `--ignore-unfixed` dieron lo mismo). Se resolvieron todos antes de activar el job, con un commit por servicio:

  | Servicio | Hallazgos | Críticas | Resolución |
  | --- | --- | --- | --- |
  | catalog (Go) | 29 | 3 | `pgx`, `grpc`, `otel`, `x/crypto`, `x/net`, `x/text` y `compress` actualizados. Pasa a Go 1.26 |
  | checkout (Node) | 24 | 1 | NestJS a la última 11.x y `yarn up -R` de las dependencias indirectas |
  | orders (Go) | 21 | 2 | `pgx`, `x/crypto`, `x/net` y `x/text` actualizados. Pasa a Go 1.26 |
  | ui, admin, cart | 0 | 0 | Sin cambios |

- **Go 1.24 → 1.26 en catalog y orders:** las versiones corregidas ya no compilan con Go 1.24 (`x/net` v0.62.0 pide 1.26), y Go 1.24 ya no recibe parches de seguridad, porque Go mantiene solo las dos últimas versiones.

### 2. Imágenes (modo `image`, S3-06)

- Es un paso **dentro del job de build** de cada servicio, **entre construir la imagen y publicarla**: si la imagen tiene vulnerabilidades, el job falla antes de configurar las credenciales de AWS y la imagen **nunca llega a ECR**.
- Escanea la imagen recién construida, con el SHA del commit como tag: exactamente la que se publicaría ([ADR-0019](ADR-0019-imagenes-etiquetadas-con-sha.md)).
- Corre en los PRs (frena el merge) y en `main` (frena la publicación). No suma checks al ruleset: va adentro de los 6 builds, que ya son obligatorios.
- **Primera corrida (con las imágenes de `main`):**

  | Imagen | Hallazgos | De dónde venían | Resolución |
  | --- | --- | --- | --- |
  | catalog, orders | 0 | — | Sin cambios (Go 1.26 y `distroless`) |
  | checkout, ui, admin | 10 cada una | El `npm` que trae `node:22-alpine` (`brace-expansion`, `ip-address`, `pacote`, `picomatch`, `sigstore`) | Se quitan `npm`, `npx` y `corepack` de la imagen final: las tres arrancan con `node dist/...` y no los usan |
  | carts | 4 | `libzstd1` de Debian (1) y `starlette` 0.38.6 (3) | `apt-get upgrade` en la imagen final; `fastapi` 0.115.0 → 0.165.0, `starlette` 1.10.0 y `prometheus-fastapi-instrumentator` 8.1.0 |

- **`starlette` es la razón para tener los dos modos.** Venía como dependencia indirecta de `fastapi` y no figuraba en `requirements.txt`, así que el modo `fs` no la veía. Ahora se agregó explícita, con versión fija.
- Las tres actualizaciones de cart se probaron en local: el `startup` corre con Starlette 1.x, el carrito guarda en Postgres y `/metrics` responde.

### Cómo se resuelve un hallazgo

En este orden de preferencia:

1. **Actualizar** la dependencia o la imagen base a la versión corregida.
2. **Quitar** lo que no se usa (como `npm` en las imágenes de Node).
3. **Excepción justificada**, solo si no hay otra salida: con el ID de la vulnerabilidad, el motivo y la revisión en el PR (`.trivyignore`). Hasta ahora no hizo falta ninguna.

## Alternativas consideradas

| Opción | A favor | En contra |
| --- | --- | --- |
| **Trivy con `docker run`, modos `fs` e `image`** | Una herramienta para los tres lenguajes, el sistema operativo y el binario de Go; el mismo comando en local | Baja su base de datos (~138 MB) en cada corrida |
| `aquasecurity/trivy-action` | Cache de la base de datos ya resuelto | Una action de terceros más con acceso a los secrets de AWS (ver ADR-0022) |
| Grype (y Syft) | Buena detección; dos herramientas separadas para inventario y escaneo | Otra herramienta para aprender; Trivy ya cubría todo |
| Snyk | Sugiere cómo arreglar | Pide cuenta y token; el plan gratis tiene límites de escaneos |
| Solo el escaneo de ECR (*scan on push*) | Ya está activado ([ADR-0013](ADR-0013-configuracion-repositorios-ecr.md)) | Escanea **después** de publicar: informa, pero no frena nada |
| Dependabot alerts | Gratis, avisa de vulnerabilidades nuevas | No es un check del pipeline; no mira las imágenes |
| Sin `--ignore-unfixed` | No esconde nada | El pipeline podría quedar trabado por algo que nadie puede arreglar; va contra el criterio del docente |
| Solo CRITICAL | Menos fallas | La letra pide CRITICAL y HIGH |

## Consecuencias

**Lo bueno:**

- Ninguna dependencia ni imagen con una vulnerabilidad HIGH o CRITICAL con parche puede entrar a `main` ni publicarse en ECR.
- Las 6 imágenes quedaron sin hallazgos y más chicas en superficie de ataque (sin `npm` en las de Node).
- Cada hallazgo y su resolución quedan documentados en su PR (#115 y el de S3-06): es la evidencia para el registro de hallazgos (S4-16).

**Lo que aceptamos:**

- **Un PR puede fallar por algo que no tocó:** si se publica un CVE nuevo con parche, el pipeline falla en el próximo PR aunque ese PR no tenga nada que ver. Se arregla actualizando antes de seguir: es el costo de tener el umbral en serio.
- **`--ignore-unfixed` deja pasar las vulnerabilidades sin parche.** Igual quedan a la vista en el escaneo de ECR, que no filtra.
- **El `apt-get upgrade` de cart hace que el build no sea 100% reproducible:** dos builds en días distintos pueden traer parches distintos de Debian. Se acepta porque son solo parches de seguridad de la misma versión. Desde el 01/12 lo mismo aplica a las imágenes de Node: apk upgrade en la imagen final, por CVE-2026-124709 en el OpenSSL de Alpine.
- **Cada corrida baja la base de Trivy** (~1 minuto, 7 veces por PR: el job de dependencias y los 6 builds). Si el registro de la base no responde, el paso falla y se resuelve con un re-run.
- ~~**`requirements.txt` de cart no fija las dependencias indirectas**~~: resuelto el 04/12/2026. Fija todas, con las versiones de una imagen probada. Sin el lock, un build tomó `opentelemetry-api` 1.46.0, que rompe la telemetría de `fastapi` 0.165.0, y cart devolvió 500 en todos los requests. Además, el Dockerfile instala con `pip install --no-deps` y corre `pip check`: si falta fijar una dependencia, el build falla (#147). Para agregar una dependencia nueva: se instala junto con requirements.txt en una imagen de prueba (`python:3.12-slim`, sin `--no-deps`), se corre `pip freeze` y se copian a `requirements.txt` la dependencia nueva y sus indirectas, con la versión exacta.

**Qué haría cambiar esta decisión:** que el docente exija una herramienta concreta, que la base de Trivy falle seguido (se cachearía o se usaría la action oficial), o que aparezca una vulnerabilidad sin otra salida que una excepción (se agregaría `.trivyignore` con su justificación).

## Pendientes

- ~~Fijar todas las dependencias de cart, incluidas las indirectas~~: hecho el 04/12/2026.
- ~~Sacar la excepción al age gate de checkout (npmPreapprovedPackages: ["cross-spawn@7.1.0"] en .yarnrc.yml) a partir del 06/12/2026~~: hecho el 06/12/2026. Ese día Trivy encontró CVE-2026-137197 (HIGH) en `cross-spawn` 7.1.0; se pasó a 7.1.1, que ya tenía más de 7 días, así que la excepción dejó de hacer falta.


## Mejoras futuras (no se hicieron)

- Cachear la base de datos de Trivy entre corridas.
- Guardar los reportes de Trivy como artifact, igual que el de Semgrep.
- Sacar `src/checkout/.yarn/install-state.gz` del repo y sumarlo al `.gitignore`: es un archivo local de Yarn que cambia en cada instalación (sigue versionado).

## Uso de IA

El análisis de los hallazgos, la elección de versiones y la redacción de este ADR se hicieron con apoyo de Claude (Anthropic). La decisión la tomó CI/CD. Todas las correcciones se verificaron en local: los escaneos de Trivy en los dos modos, el build de las imágenes, el arranque de los servicios con `docker compose` y una prueba funcional en la tienda.
