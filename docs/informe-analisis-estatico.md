# Informe de análisis estático

Informe de resultados, hallazgos y recomendaciones del análisis estático de Tero (letra, sección 4.4). Estado al 02/12/2026. El detalle de cada hallazgo y su resolución está en el [registro de hallazgos](registro-de-hallazgos.md).

## Herramientas

El código se analiza en cada PR y en cada push a `main` con dos herramientas que se complementan:

- **SonarQube Cloud**, para la **calidad**: bugs, vulnerabilidades, *code smells*, security hotspots y duplicación. Tiene un quality gate, "Sonar way", que evalúa el código nuevo de cada PR ([ADR-0028](adr/ADR-0028-calidad-con-sonarqube-cloud.md)).
- **Semgrep**, para la **seguridad** del código, la infraestructura (Terraform) y los Dockerfiles, con umbral de cero hallazgos ([ADR-0022](adr/ADR-0022-seguridad-del-pipeline.md)).

Las dos son checks obligatorios: un PR que no las pasa no se puede mergear. Las completan Gitleaks (secretos) y Trivy (dependencias e imágenes), que no son análisis estático del código pero corren en el mismo pipeline.

## Resultados

- **Semgrep** encontró 9 hallazgos en su primera corrida: 7 se corrigieron (actions fijadas a SHA y *age gate* de Yarn) y 2 eran falsos positivos (favicon embebido). Después se sumaron excepciones justificadas, cada una con su ADR (por ejemplo, cifrado con claves administradas por AWS en lugar de claves KMS propias); la lista vigente está en el registro de hallazgos. Hoy da **0 hallazgos**.
- **SonarQube Cloud** encontró **44 issues** en el primer análisis de `main`. Se corrigieron **15**: scripts de instalación de dependencias habilitados, el header `X-Powered-By` de Express, `pip` sin paquetes precompilados, un contexto de Go mal reutilizado, una promesa sin manejar y funciones globales de JavaScript. Se aceptaron **29**, cada uno con su comentario en SonarQube Cloud: 24 de accesibilidad como deuda técnica, 4 excepciones (URLs `http://` internas, dentro de la red privada) y 1 que ya estaba registrado como pendiente (dependencias de cart sin lock).
- El quality gate dio **Passed**, con 0 issues nuevos y 0 % de duplicación en el código nuevo. La cobertura se excluye a propósito del quality gate (`sonar.coverage.exclusions`), porque Tero no tiene tests unitarios: el testing de la letra (4.1) es funcional, con Postman/Newman.

## Hallazgos principales

1. **Las dos herramientas encuentran cosas distintas.** Cuando Sonar se sumó, Semgrep ya daba 0 hallazgos, y aun así Sonar encontró 13 issues de seguridad. El más relevante: npm y Yarn ejecutaban los scripts de instalación de las dependencias durante el build, así que una dependencia comprometida podía correr código en la imagen. Usar una sola herramienta habría dejado eso sin ver.
2. **La mayoría de los problemas de seguridad estaban en la configuración, no en la lógica.** Lo que se corrigió fueron opciones de build (`npm ci`, `pip install`), de Express y de las actions del pipeline. En el caso de `pip`, el riesgo era el mismo que con npm y Yarn: sin `--only-binary`, pip podía compilar una dependencia desde el código fuente y ejecutar su `setup.py` durante el build. Ningún hallazgo apuntaba a un error en la lógica de negocio de los servicios.
3. **La deuda que queda es de accesibilidad.** Los 24 issues aceptados vienen de 12 campos de formulario (5 en admin y 7 en ui), con 2 issues cada uno: el campo no tiene un `<label>` asociado (falta el `id` o el `for`). SonarQube los clasifica como confiabilidad, de severidad media. No afectan la seguridad, pero un lector de pantalla no puede decir qué es cada campo. El esfuerzo estimado por SonarQube es de 2 horas. Quedó como deuda porque es código de la aplicación y no de la plataforma, y se priorizó el alcance DevOps del obligatorio.

## Recomendaciones

1. **Resolver la deuda de accesibilidad** de los formularios de ui y admin: darle un `id` a cada campo y asociarlo a su `<label>` con `for`. Son 12 campos, un cambio chico y repetitivo que SonarQube Cloud marca línea por línea.
2. **Agregar tests unitarios** a los servicios con más lógica (checkout y orders) y medir la cobertura en el pipeline. Con eso se puede quitar `sonar.coverage.exclusions` y sumar la condición de cobertura al quality gate.
3. **Fijar todas las dependencias de cart**, incluidas las indirectas (por ejemplo, con `pip-compile`), para que el build sea reproducible y el análisis de dependencias vea todo.
4. **Revisar periódicamente las excepciones vigentes** del registro de hallazgos, en particular las de claves KMS si la auditoría pasa a exigir claves propias.
5. **Reemplazar el `SONAR_TOKEN` personal** por un token de la organización, para que el análisis no dependa de la cuenta de un integrante.
