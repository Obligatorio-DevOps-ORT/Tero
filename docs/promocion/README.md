# Evidencia: primera promoción de dev a test y a prod

Primer run completo de la promoción entre ambientes (S4-03 #55 y S4-04 #56, [ADR-0039](../adr/ADR-0039-promocion-a-test-y-prod.md)): el merge del PR [#155](https://github.com/Obligatorio-DevOps-ORT/Tero/pull/155) el 05/12/2026, run **#177** del workflow CI, commit `b038264`.

La misma imagen (tag = SHA del commit) pasó por los tres ambientes en cadena, y prod se desplegó recién después de la aprobación de otro integrante:

```
gates + builds → dev (apply + verificación + Newman) → test (ídem) → aprobación → prod (apply + verificación + prueba de humo)
```

## Resultado

| Etapa | Resultado | Captura |
| --- | --- | --- |
| Run completo | **Success**. Todos los gates y builds en verde; los tres despliegues en cadena | [01](01-run-completo.png) |
| Environment `prod` | Exige la aprobación de un integrante (Mariocgf, RominaRamon10 o nicokuro), con *Prevent self-review* y sin *bypass* de administradores; solo acepta `main` | [02](02-environment-prod.png) |
| Despliegue a dev | Los 6 services con la imagen nueva y Newman **7/7** (4 requests, 7 aserciones, 0 fallas) contra el ALB de dev | [03](03-newman-dev.png) |
| Promoción a test | Primer despliegue de los services en test. Newman **7/7** contra el ALB de test | [04](04-newman-test.png) |
| Aprobación de prod | **RominaRamon10** aprobó el despliegue a prod (quien mergeó fue nicokuro), con el comentario "Primera promoción a prod del #155: dev y test en verde, Newman OK en los dos". Quedan los reportes `reporte-newman-dev` y `reporte-newman-test` como artifacts | [05](05-aprobacion-y-reportes.png) |
| Promoción a prod: verificación | Los 6 services (ui, orders, catalog, checkout, admin y cart) corren `tero-<servicio>:b038264...`, la misma imagen que dev y test | [06](06-prod-verificacion.png) |
| Promoción a prod: prueba de humo | "OK: la tienda responde" y "OK: el catálogo responde". Newman no corre en prod, para no crear datos de prueba | [07](07-prod-prueba-de-humo.png) |

El run duró 32 minutos en total, incluida la espera de la aprobación de prod. Los despliegues tardaron 5 min 15 s en dev, 2 min 30 s en test y 2 min 20 s en prod.

## Qué demuestra

- **Promoción de la misma imagen, sin reconstruir (S4-04):** el SHA de la imagen que corre en prod es el del commit que se construyó, escaneó y probó en dev y en test.
- **Gates entre ambientes (S4-03):** cada ambiente arrancó solo después de que el anterior pasara el `apply`, la verificación de las imágenes y los tests. Si algo hubiera fallado en dev o en test, prod no se tocaba.
- **Control manual antes de producción:** el job de prod esperó hasta la aprobación de otro integrante, que queda registrada en el run (quién, cuándo y con qué comentario).

## Capturas

### 1. Run completo

![Run #177 en verde, con los tres despliegues en cadena](01-run-completo.png)

### 2. Configuración del environment `prod`

![Required reviewers, Prevent self-review y solo main](02-environment-prod.png)

### 3. Newman en dev

![Newman 7/7 contra el ALB de dev](03-newman-dev.png)

### 4. Newman en test

![Newman 7/7 contra el ALB de test](04-newman-test.png)

### 5. Aprobación de prod y reportes

![Aprobación de RominaRamon10 y artifacts de Newman](05-aprobacion-y-reportes.png)

### 6. Prod: verificación de los 6 services

![Los 6 services de prod corren la imagen del commit](06-prod-verificacion.png)

### 7. Prod: prueba de humo

![La tienda y el catálogo responden](07-prod-prueba-de-humo.png)
