# AGENTS.md — UPSGlam Comunidades

## Propósito

Este archivo es el manual operativo obligatorio para cualquier persona o agente que modifique el repositorio. El objetivo del proyecto es entregar **UPSGlam**, una aplicación móvil Flutter de imágenes y comunidades, integrada con Spring WebFlux, Supabase y un servicio PyCUDA que ejecuta filtros propios en una GPU NVIDIA.

La consigna académica extraída de AVAC está en `guia/Proyecto_interciclo.html`; conserva el
contenido de la tarea sin los metadatos de sesión del portal. La exportación completa se
guarda solo en una copia local ignorada por Git. Este documento traduce la guía a reglas de
trabajo y una lista de cumplimiento verificable.

## Documentos que se deben leer antes de modificar el proyecto

1. `AGENTS.md` — reglas, alcance y lista maestra.
2. `docs/SDD.md` — Software Design Document y estado real de la arquitectura.
3. `README.md` — instrucciones de ejecución para usuarios del repositorio.
4. `guia/Proyecto_interciclo.html` — consigna académica original.

Si existe una contradicción, la guía académica tiene prioridad sobre el SDD y el código. Se debe corregir el SDD en el mismo cambio.

## Regla obligatoria: el SDD siempre debe mantenerse actualizado

`docs/SDD.md` es parte del producto, no documentación opcional.

Todo cambio que afecte comportamiento, arquitectura o ejecución **DEBE actualizar el SDD en el mismo commit o conjunto de cambios**. Esto incluye:

- nuevas pantallas, rutas o estados de Flutter;
- cambios en contratos REST, DTO, códigos de error o autenticación;
- tablas, columnas, relaciones, índices, migraciones, RLS o Storage;
- filtros, parámetros, kernels, tratamiento de bordes o cálculos GPU;
- estados y política de la cola de procesamiento;
- Dockerfiles, servicios, redes, puertos, volúmenes o variables de entorno;
- dependencias y versiones relevantes;
- decisiones de seguridad, permisos o privacidad;
- pruebas funcionales, de integración, carga, estrés o recuperación;
- límites de archivos, resoluciones, capacidad o concurrencia;
- cambios en el estado de implementación de cualquier requisito.

Antes de considerar una tarea terminada:

1. Actualizar las secciones afectadas de `docs/SDD.md`.
2. Actualizar `Estado actual`, `Matriz de trazabilidad` y `Plan de implementación` cuando corresponda.
3. Cambiar `Última actualización` y añadir una entrada al `Registro de cambios del SDD`.
4. No documentar como implementado algo que solo esté diseñado o simulado.
5. Si el código contradice el SDD, corregir ambos antes de cerrar la tarea.

Una tarea que cambia el sistema y no actualiza el SDD está incompleta.

## Convención de estado

- `[x]` Implementado y verificable.
- `[~]` Parcial, simulado o solo diseñado.
- `[ ]` Pendiente.
- `N/A` No exigido por la guía.

Nunca cambiar `[ ]` o `[~]` a `[x]` sin evidencia reproducible.

## Estado resumido actual

- `[x]` Proyecto Flutter Android creado y compilable.
- `[x]` Identidad visual y navegación móvil centradas en comunidades.
- `[x]` App navegable de autenticación, feed, grupos, creación, perfil e historial, sin datos de ejemplo.
- `[x]` Pruebas de widgets y análisis estático del frontend.
- `[x]` APK debug del prototipo.
- `[x]` Vista previa de los seis filtros por WebFlux→PyCUDA verificada desde el emulador.
- `[x]` Seis kernels PyCUDA validados contra referencia numpy en CUDA (68 pytest) y por la API (E2E F-01..F-03).
- `[x]` Métricas e historial persistidos y verificados en Supabase real (E2E F-04, correlación k6).
- `[~]` Seguidores, notificaciones, conversaciones, invitaciones y fotos implementados; las siete migraciones aplicadas; Realtime de likes, comentarios, publicaciones y avisos verificado en la APK del emulador (2026-12-03); invitaciones y chat entre dos sesiones sin probar; modo invitado retirado.
- `[x]` Supabase Auth, PostgreSQL y Storage integrados con el proyecto real (JWT ES256, E2E 2026-12-02).
- `[x]` Backend WebFlux integrado con Supabase y GPU; pruebas JUnit aprobadas.
- `[x]` Servicio PyCUDA, cola y siete kernels ejecutados en RTX 3070 con validación funcional.
- `[x]` Docker Compose con GPU y Supabase real verificado de extremo a extremo.
- `[x]` Validación E2E automatizada (29/29) y plan k6 de carga, estrés y recuperación ejecutado.
- `[~]` Informe PDF en el formato oficial de `formato_informe/` con capturas de la APK y contribuciones (`docs/report/`);
  URL y commit registrados; faltan las firmas y la entrega en AVAC.

## Reglas técnicas innegociables de la guía

- La aplicación cliente debe ser **Flutter móvil** y debe entregarse una APK Android. Una web no la sustituye.
- El backend integrador debe usar **Java con Spring WebFlux**.
- La autenticación debe usar **Supabase Auth**.
- La persistencia relacional debe usar **PostgreSQL de Supabase**.
- Las imágenes deben almacenarse en **Supabase Storage**.
- El procesamiento evaluado debe ejecutarse mediante **kernels propios con PyCUDA**.
- No se puede sustituir silenciosamente la GPU por CPU cuando CUDA no esté disponible.
- El despliegue de servicios propios debe usar **Dockerfiles y Docker Compose**.
- El backend debe comunicarse con PyCUDA usando el nombre del servicio Docker, nunca `localhost` entre contenedores.
- Supabase es externo; no es necesario contenerizarlo.
- No guardar secretos reales en el repositorio, el APK, capturas o datos de prueba.
- Likes y comentarios deben actualizarse en tiempo real en la versión integrada.
- Las métricas aceptadas deben provenir de mediciones reales; no inventar tiempos GPU, hilos o estados.

## Lista maestra de trabajo según la guía

### A. Aplicación Flutter

- `[x]` Proyecto móvil Android y navegación principal.
- `[x]` Pantallas visuales de registro, inicio y cierre de sesión.
- `[x]` Perfil, edición visual e historial simulado.
- `[x]` Selección visual de imagen y uno de seis efectos.
- `[x]` Configuración visual de parámetros permitidos.
- `[x]` Estado visual de procesamiento y prevención de doble envío en el prototipo.
- `[x]` Comparación visual entre original y vista previa.
- `[x]` Flujo visual de publicación en una comunidad.
- `[x]` Feed cronológico, likes y comentarios simulados.
- `[x]` Configuración visual de URL de API.
- `[x]` Experiencia adicional de comunidades, membresías, búsqueda y descubrimiento.
- `[~]` Crear y administrar grupos, miembros y roles; creación/membresía validadas en Supabase real (E2E F-09); invitaciones aplicadas, flujo en la APK sin probar.
- `[x]` Registro, inicio, cierre y sesión persistente con Supabase Auth; validado por API (F-00); la app vuelve al acceso si se pierde la sesión.
- `[x]` Obtener y actualizar el perfil real (`/me` validado en F-00).
- `[x]` Elegir fotos reales de la galería y validarlas; verificado en emulador (captura con cámara pendiente).
- `[x]` Editor con tira de filtros, miniaturas GPU e intensidad.
- `[x]` Enviar la imagen y parámetros al backend WebFlux (contrato validado por E2E).
- `[x]` Consultar y mostrar el estado real (recibida / en cola / ejecutando) durante el sondeo.
- `[x]` Manejar errores reales y timeout controlado (códigos validados en E2E F-05/F-07).
- `[x]` Mostrar original y resultado lado a lado y guardarlo en la galería (`gal`); verificado en el emulador (`docs/evidence/apk/`).
- `[x]` CRUD de publicaciones propias con autorización (E2E F-09, F-11, F-13).
- `[x]` Feed, likes y comentarios validados por API (F-09/F-10) y en tiempo real en la APK con una segunda sesión (2026-12-03, capturas 10–16).
- `[x]` Aviso de foto nueva a los miembros del grupo y fotos nuevas en el feed por Realtime; migración `202612030001` aplicada y verificada en la APK (2026-12-03).
- `[x]` Historial con original, resultado, filtro, estado, métricas y reintento (F-04, F-07).
- `[~]` APK release reconstruida el 2026-12-04 con `RemoteImage` y valores públicos de `.env`; falta instalarla y recorrerla de nuevo; firma propia opcional.

### B. Seis filtros o efectos PyCUDA

- `[x]` Filtro de media mediante kernel propio, ejecutado en RTX 3070.
- `[x]` Filtro de nitidez mediante kernel propio, ejecutado en RTX 3070.
- `[x]` Filtro laplaciano mediante kernel propio, ejecutado en RTX 3070.
- `[x]` Efecto térmico adicional mediante kernel propio, ejecutado en RTX 3070.
- `[x]` Efecto duotono adicional mediante kernel propio, ejecutado en RTX 3070.
- `[x]` Efecto institucional UPS Prisma que transforma píxeles, ejecutado en RTX 3070.
- `[x]` Valdok (séptimo, adicional): YOLOv8-face en CPU localiza rostros y un kernel propio compone; persistencia pendiente.
- `[x]` Ejecutar las seis transformaciones realmente en GPU con métricas CUDA por solicitud.
- `[x]` Documentar operación, parámetros y coeficientes de cada filtro.
- `[x]` Documentar resultado esperado y tratamiento de bordes.
- `[x]` Identificar convoluciones frente a transformaciones/composiciones.
- `[x]` Explicar bloques, hilos, grid, límites de acceso y tipos numéricos.
- `[x]` Explicar memoria de host/dispositivo y transferencias.
- `[~]` Kernels propios documentados; el equipo debe declarar/comparar cualquier origen en prácticas previas.
- `[x]` Efecto UPS con marco/filete institucional y franjas visibles en fotos oscuras; región y mezcla verificadas.
- `[x]` Usar bibliotecas de imagen solo para lectura, conversión y escritura.

El efecto UPS no puede limitarse a dibujar un logotipo en la interfaz. Debe transformar o componer píxeles mediante uno o más kernels propios.

### C. Servicio REST de procesamiento GPU

- `[x]` Crear servicio Python con PyCUDA.
- `[x]` Endpoint para recibir imagen, filtro y parámetros.
- `[x]` Identificador único por solicitud.
- `[x]` Estados separados por solicitud y recuperación del resultado.
- `[x]` Descartar temporales de vistas previas al terminar.
- `[x]` Aislamiento por UUID/directorio verificado con dos usuarios simultáneos (pytest, E2E F-08 y sonda k6).
- `[x]` Registrar filtro, ancho, alto, bloque y grid.
- `[x]` Calcular todos los hilos lanzados con todas las dimensiones usadas.
- `[x]` Medir tiempo GPU con eventos CUDA y sincronización, indicando unidades.
- `[x]` Registrar estado y causa de error.
- `[x]` En fallos previos al kernel, usar métricas no disponibles; nunca inventarlas.
- `[x]` Validar firma/formato real, dimensiones, tamaño y parámetros.
- `[x]` Definir límites acordes al hardware y mensajes claros.
- `[x]` Implementar política documentada de solicitudes simultáneas.
- `[x]` Gestionar contexto CUDA, asignación/liberación de memoria y errores.
- `[x]` Diagnóstico explícito cuando no exista GPU compatible.
- `[x]` No implementar fallback silencioso a CPU.

### D. Backend Java Spring WebFlux

- `[x]` Backend integrador reactivo integrado con Supabase real y la GPU.
- `[x]` Validación JWT de Supabase (JWKS ES256, emisor, audiencia `authenticated`, `sub` UUID) con emisor real.
- `[x]` Coordinación Flutter–Supabase–GPU validada por la API de la app.
- `[x]` Perfil asociado al usuario de Supabase Auth.
- `[x]` CRUD de publicaciones propias con autorización (F-09, F-11, F-13).
- `[x]` Feed cronológico (F-09).
- `[x]` Likes únicos y comentarios entre dos usuarios (F-10).
- `[x]` Actualización en tiempo real conectada en Flutter/Supabase y verificada con dos sesiones (2026-12-03).
- `[x]` Integración GPU correlacionada por `requestId` (BD, logs y k6).
- `[x]` Persistencia de historial y métricas (F-04).
- `[x]` Consulta de perfil e historial.
- `[x]` WebClient reactivo y flujo no bloqueante, ejercitado bajo carga.
- `N/A` No se incorporaron bibliotecas bloqueantes en el backend.
- `[~]` Timeouts, finalización idempotente, reintento trazable y errores implementados; prueba pendiente.
- `[x]` Documentar endpoints, campos, respuestas y errores.
- `N/A` GraphQL adicional no es obligatorio.
- `N/A` API Gateway independiente es opcional.

### E. Supabase PostgreSQL, Auth y tiempo real

- `[x]` Proyecto y variables configurados sin publicar credenciales (`.env` ignorado).
- `[x]` Supabase Auth para registro, inicio, cierre y usuario actual.
- `[x]` Tabla de perfiles aplicada y usada.
- `[x]` Tablas de comunidades y membresías aplicadas y usadas.
- `[x]` Publicaciones con vínculo comunidad/propietario aplicadas y usadas.
- `[x]` Comentarios y likes con integridad (like único verificado).
- `[x]` Catálogo de filtros (siete) en la base.
- `[x]` Historial/solicitudes de procesamiento persistidos.
- `[x]` Métricas GPU por solicitud persistidas (check de hilos).
- `[x]` PK, FK, índices, unicidad y checks aplicados (siete migraciones en el proyecto real).
- `[x]` Migración SQL reproducible con tablas, relaciones, checks, índices, RLS, Storage y Realtime.
- `[x]` RLS probado con dos usuarios (F-12): lectura ajena vacía y UPDATE directo de rutas denegado (403).
- `[x]` Permisos de propiedad/moderación con pruebas negativas (F-11).
- `[x]` Realtime de likes, comentarios, publicaciones y avisos verificado en la APK con una segunda sesión (2026-12-03).
- `[x]` Diagrama del modelo relacional actualizado.

### F. Supabase Storage

- `[x]` Bucket/rutas para originales (`originals/{usuario}/{requestId}/`).
- `[x]` Bucket/rutas para resultados (`results/{usuario}/{requestId}/`).
- `[x]` Referencias persistidas y verificadas (F-04).
- `[x]` URLs firmadas de 1 h usadas por la app y k6; expiración no probada explícitamente.
- `[x]` Lectura y subida a carpetas ajenas rechazadas (F-12); borrado de fotos limitado a la carpeta propia.
- `[x]` Original fallido se conserva para reintento; temporales GPU con TTL y barrido cada 60 s.
- `N/A` CDN u hosting adicional no son obligatorios.

### G. Docker y reproducibilidad

- `[x]` Dockerfile del backend WebFlux con build y pruebas.
- `[x]` Dockerfile PyCUDA con CUDA 13.2 y versiones fijadas.
- `[x]` `docker-compose.yml` para servicios propios.
- `[x]` Red, puertos, dependencias y health/readiness checks.
- `[x]` Exponer GPU NVIDIA al contenedor PyCUDA, verificado en RTX 3070.
- `[x]` Comunicación backend → GPU por nombre `gpu-service`.
- `[x]` `.env.example` sin credenciales reales.
- `[x]` Documentar CPU, RAM, SO, GPU, driver, CUDA, Python, PyCUDA, Java y Docker.
- `[x]` README reproducible: configuración, construcción, ejecución y pruebas.
- `[~]` Uso en teléfono físico fotografiado (`fotos_celular/`, 2026-12-04); ruta/IP y prueba de conectividad no registradas.
- `[~]` Instrucciones verificadas en este equipo (README, COMANDOS, validation, load-tests); falta probar desde una copia limpia.
- `N/A` No es obligatorio mantener servicio público ni pagar hosting.

### H. Validación funcional

Cada caso debe registrar entrada, pasos, resultado esperado, resultado obtenido y evidencia.

- `[x]` Probar los seis filtros con entradas pequeñas conocidas (pytest y E2E F-01).
- `[x]` Probar imágenes representativas y valores antes del recorte (F-02, referencia numpy).
- `[x]` Verificar región y regla de mezcla del efecto UPS (F-03).
- `[x]` Demostrar kernels propios lanzados mediante PyCUDA con registros correlacionados (`kernel.completed` por `requestId`).
- `[x]` Flujo completo validado por la API de la app y en la APK del emulador (2026-12-03, `docs/evidence/apk/`).
- `[x]` Dos usuarios y seis imágenes simultáneas sin intercambio de resultados (F-08).
- `[x]` Archivo inválido (F-05a).
- `[x]` Imagen sobre límites de bytes y dimensiones (F-05b, F-05f).
- `[x]` Filtro desconocido (F-05c).
- `[x]` Parámetros no permitidos (F-05d, F-05e).
- `[x]` Permisos de publicaciones e imágenes (F-11 y F-12 aprobados).
- `[x]` Likes/comentarios entre dos usuarios por API (F-10) y en tiempo real en la APK (2026-12-03).
- `[x]` Historial y métricas coherentes con logs GPU y Supabase (F-04, correlación k6).
- `[x]` Fallo seguido de solicitud válida (F-06, F-07).
- `N/A` No se exige una implementación CPU completa de los filtros.

### I. Carga, estrés y recuperación

- `[x]` k6 elegido y script reproducible implementado.
- `[x]` Script usa endpoints, autenticación y PyCUDA reales; ejecutado el 2026-12-02.
- `[x]` El script mide hasta descargar el resultado terminal; aceptar una tarea no cuenta como completarla.
- `[x]` Escenario fijo y justificado de imagen 192×192 (`load-tests/data/escenario-192.png`), UPS Prisma e intensidad 0.75.
- `[x]` Calentamiento separado de las mediciones mediante escenario etiquetado.
- `[x]` Tres niveles crecientes (2/4/8 VU, 60 s cada uno) ejecutados dos veces.
- `[x]` Duración documentada por nivel.
- `[x]` Estrés progresivo 8→128 VU con condiciones de parada; límite observado en la cola GPU a 128 VU.
- `[x]` Recuperación a 2 y 4 VU tras cada estrés.
- `[x]` Repetición completa del escenario principal con diferencias comentadas (< 6 %).
- `[x]` Mediana del tiempo de procesamiento completo.
- `[x]` Percentil 95 del tiempo completo.
- `[x]` Procesamientos exitosos por segundo.
- `[x]` Cantidad/porcentaje de errores y rechazos.
- `[x]` Número de solicitudes y ventana medida.
- `[x]` Separar métricas HTTP de métricas por procesamiento completo.
- `[x]` Verificar automáticamente solicitud propia, estado terminal y firma PNG válida.
- `[x]` Correlacionar métricas GPU por identificador.
- `[x]` Documentar hardware, red y ubicación del generador de carga (`environment.json`, informe §7 y §9).
- `[x]` Exportación CSV/JSON, gráficas y log GPU correlacionado generados.
- `[x]` Distinguir hechos medidos, hipótesis y limitaciones (informe §9.3).
- `N/A` No existe mínimo obligatorio de usuarios, throughput o latencia.
- `N/A` No se exige comparación CPU–GPU.
- `N/A` No es obligatorio provocar una caída.

### J. Entregables finales

- `[x]` Código publicado en `https://github.com/Ariel-Solano-Rivera/upsglam-comunidades` (rama `main`, commit `38de8c41429405c0583519da06b8aae3efcc0b88`, verificado contra `origin/main` el 2026-12-04).
- `[x]` Dockerfiles y Docker Compose.
- `[x]` Dependencias con versiones y `.env.example`.
- `[x]` README final reproducible.
- `[x]` Diagrama relacional y SQL/migraciones.
- `[~]` APK release reconstruida con el ajuste de `RemoteImage`; falta comprobación manual del nuevo artefacto y subida al AVAC.
- `[~]` Informe en el formato oficial (`formato_informe/`) con resultados, capturas y contribuciones (`docs/report/GuillenJ_SolanoA_Informe_UPSGlam.pdf`); URL y commit registrados localmente; faltan firmas, nuevo commit/push del PDF y entrega en AVAC.
- `[x]` Plan/script de carga ejecutable y dato fijo de prueba documentado.
- `[x]` Resultados CSV/JSON, informes, gráficas y logs correlacionados (`load-tests/results/20261202-160949/`).
- `[x]` Evidencias automáticas y capturas de la APK (`docs/evidence/`, `docs/evidence/apk/`).
- `[x]` Guion y presentación de 17 diapositivas en PDF guardados en `docs/presentation/`.
- `[~]` Demostración desde APK con efecto UPS e interacción entre usuarios: recorrido registrado en el emulador; falta la demostración en vivo.
- `[~]` Sección de acceso del informe con URL y commit del código; falta publicar el PDF actualizado y firmarlo.
- `[ ]` Informe, presentación y APK subidos al AVAC.
- `[x]` Contribuciones con reparto equitativo pedido por el equipo (`docs/report/CONTRIBUCIONES.md`); corregir si el reparto real difiere.

## Arquitectura objetivo y estructura esperada

La arquitectura detallada vive en `docs/SDD.md`. La estructura objetivo es:

```text
/
├── android/                 # plataforma Android de Flutter
├── lib/                     # aplicación Flutter
├── test/                    # pruebas Flutter
├── backend/                 # Spring WebFlux
├── gpu-service/             # API Python, PyCUDA y kernels
├── supabase/
│   ├── migrations/          # SQL versionado
│   └── seed/                # datos de demostración no sensibles
├── load-tests/              # k6/JMeter, datos y documentación
├── docs/
│   ├── SDD.md               # diseño vivo obligatorio
│   ├── diagrams/            # arquitectura y modelo relacional
│   ├── evidence/            # índice de evidencias, no secretos
│   └── report/              # fuentes del informe
├── docker-compose.yml
├── .env.example
└── README.md
```

No crear carpetas vacías solo para aparentar avance. Crear cada módulo cuando tenga contenido útil y actualizar el SDD.

## Reglas de implementación

### Flutter

- Mantener Material 3, accesibilidad, estados de carga/error/vacío y diseño móvil.
- Separar UI, estado, modelos y clientes de infraestructura.
- Sustituir datos simulados gradualmente; no mezclar respuestas ficticias con producción sin etiqueta visible.
- Impedir dobles envíos mientras una solicitud está en curso.
- No incluir claves de servicio de Supabase ni secretos de servidor en Flutter.

### Backend y API

- Usar DTO explícitos y validación de entrada.
- Toda operación protegida deriva el usuario del token, no de un `userId` confiado del cliente.
- Incluir/correlacionar `requestId` en backend, GPU, base de datos y logs.
- Aplicar autorización de propietario en modificación y eliminación.
- Los errores deben seguir el contrato definido en el SDD.

### GPU

- Kernels propios, límites explícitos e indexación segura.
- Medir GPU con eventos CUDA después de sincronizar.
- Liberar memoria y contexto correctamente incluso ante fallos.
- Mantener artefactos por solicitud separados.
- Si no existe GPU, devolver error diagnosticable; jamás simular éxito.

### Datos y seguridad

- Migraciones inmutables una vez compartidas; corregir con nuevas migraciones.
- RLS activado y probado para datos expuestos a clientes.
- Likes únicos por usuario/publicación.
- Membresías únicas por usuario/comunidad.
- No almacenar contraseñas fuera de Supabase Auth.
- No registrar tokens, contraseñas o claves.

## Verificación y definición de terminado

Ejecutar solo los comandos aplicables al cambio. Una integración final debe ejecutar todos:

```bash
flutter analyze
flutter test
flutter build apk --release
./gradlew test
pytest
docker compose config
docker compose up --build
```

Además:

- pruebas funcionales con dos usuarios;
- prueba de un error y posterior recuperación;
- prueba de los seis filtros;
- verificación de logs y métricas correlacionadas;
- prueba de acceso desde dispositivo Android distinto del servidor;
- plan de carga, estrés y recuperación.

Una tarea solo está terminada si:

1. El comportamiento solicitado funciona.
2. Las pruebas relevantes pasan.
3. No se introducen secretos.
4. Los errores se manejan de forma visible.
5. El SDD está actualizado.
6. La lista maestra refleja el estado real.
7. README o `.env.example` se actualizan si cambió la ejecución.

## Evidencias y honestidad técnica

- No presentar prototipos visuales como integración real.
- No presentar una tarea aceptada como procesamiento terminado.
- No presentar tiempo total HTTP como tiempo de kernel.
- No presentar estimaciones como mediciones.
- No presentar disponibilidad de una GPU como prueba del uso del kernel.
- No ocultar errores ni sustituir silenciosamente tecnologías obligatorias.
- Cada evidencia debe poder relacionarse con código, configuración, solicitud y resultado.

## Alcance de comunidades

La guía describe una plataforma social general. Este repositorio la especializa en comunidades como ASUS Fútbol, FEUPS Computación o FEUPS Odontología. Esta extensión debe preservar todos los requisitos originales.

Las publicaciones pertenecen a un usuario y a una comunidad. La autorización debe contemplar propietario, membresía y rol comunitario. El SDD y el modelo relacional deben mantenerse coherentes con esta extensión.
