# Software Design Document — UPSGlam Comunidades

| Campo | Valor |
|---|---|
| Documento | SDD-001 |
| Versión | 0.9.10 |
| Estado | Integración E2E repetida el 2026-12-04 contra Supabase real y RTX 3070 (29/29); código y PDF iniciales publicados en GitHub; informe local actualizado con URL/commit, firmas y publicación de esta revisión pendientes; uso en teléfono físico fotografiado sin registro de IP; APK recompilada sin recorrido manual; falta entrega en AVAC |
| Última actualización | 2026-12-04 |
| Proyecto | UPSGlam · Plataforma móvil de imágenes con procesamiento paralelo en GPU |
| Fuente de requisitos | `guia/Proyecto_interciclo.html` |
| Responsable de mantenimiento | Equipo del proyecto |

## 1. Propósito

Este SDD describe la arquitectura actual y objetivo de UPSGlam Comunidades. Se actualiza junto con cualquier cambio relevante del sistema.

UPSGlam permite que usuarios autenticados se unan a comunidades, carguen imágenes, apliquen uno de seis efectos ejecutados mediante PyCUDA, consulten el resultado, lo publiquen y participen mediante likes y comentarios.

## 2. Estado actual frente al objetivo

### 2.1 Implementado

- Aplicación Flutter para Android.
- Identidad visual institucional: azul marino, dorado y blanco, con el logo de `logo/` como
  ícono Android (normal y adaptativo), pantalla de arranque y marca dentro de la app.
- Navegación de autenticación, inicio, exploración, creación, comunidades y perfil.
- Acceso solo con cuenta de correo de Supabase Auth; el modo invitado (cuenta anónima) se
  retiró el 2026-12-02 por decisión del equipo. La app vuelve al acceso si la sesión se
  cierra o el token no puede renovarse (`onAuthStateChange`).
- Grupos: creación sin aprobación, edición, eliminación, miembros y roles; búsqueda de personas.
- Seguidores, notificaciones y conversaciones de grupo reales (migración `202612010001`).
- Invitaciones a grupos con aceptar/rechazar y fotos de perfil, grupo y portada (migración `202612010002`).
- Inicio solo con publicaciones de grupos propios; Explorar solo con grupos ajenos; Grupos solo con los propios.
- Verificado en la APK release del emulador el 2026-12-03 (capturas en `docs/evidence/apk/`):
  aviso `post` a los miembros activos cuando alguien publica en su grupo (trigger
  `posts_notify`, migración `202612030001`, aplicada); Realtime de `likes`, `comments` y
  `posts` en el inicio y de `likes` y `comments` en la publicación abierta, con una segunda
  sesión actuando por la API (like y comentario a las 16:00:55, publicación nueva a las
  16:01:17); inicio con «UPSGlam» arriba a la izquierda, sin saludo, nombre ni fecha; acceso
  con «UPSGlam» centrado arriba; foto del grupo encima de la portada; nombre de cada grupo
  en «Mis grupos»; guardado del resultado en `Pictures/UPSGlam/`. El equipo recorrió además
  a mano la gestión de grupos, la subida de fotos y los filtros.
- `RemoteImage` usa `gaplessPlayback`, de modo
  que un refresco por Realtime (que trae URL firmadas nuevas) conserva la foto anterior hasta
  que llega la nueva en lugar de dejar el recuadro vacío. El cambio compila en el APK
  release del 2026-12-04; falta repetir la prueba visual tras instalar ese APK.
- Interfaces para feed, likes, comentarios, mensajes y actividad.
- Editor de filtros: foto arriba y tira inferior de seis filtros con miniaturas y vista previa
  calculadas por PyCUDA; un segundo toque abre la intensidad. Verificado en emulador Android
  el 2026-11-30 contra WebFlux y la RTX 3070, en modo invitado.
- Valdok, séptimo efecto adicional a los seis exigidos: YOLOv8-face localiza los rostros y un
  kernel propio compone sobre cada uno la cabeza de la mascota. Verificado en GPU por REST.
- `POST /api/v1/previews`: vista previa GPU real sin persistencia.
- Historial y métricas reales: detalle con original, resultado, estado, bloque, grid,
  hilos y tiempo de kernel; filtro "en cola o en proceso"; reintento protegido.
- Estado real del trabajo visible durante el sondeo (recibida, en cola de la GPU,
  ejecutando en la GPU); comparación lado a lado de original y resultado; guardado en la
  galería del teléfono (paquete `gal`, álbum UPSGlam); paletas del duotono.
- Validación E2E automatizada (`validation/e2e_validation.py`) contra Supabase real y la
  RTX 3070: 29 de 29 casos aprobados el 2026-12-02, después de aplicar
  `202612010002_invitations.sql` y `202612020001_protect_asset_paths.sql` en el proyecto real.
- Plan k6 de carga, estrés con parada automática, recuperación y repetición, con análisis
  reproducible (`load-tests/analyze_results.py`).
- Configuración de URL de API validada y persistida.
- 16 pruebas Flutter, `flutter analyze` sin errores (26 avisos *info* de deprecación),
  pruebas JUnit del backend y 68 pruebas del servicio GPU con CUDA.
- La imagen GPU de producción contiene el servicio y sus assets; las pruebas `pytest`
  se copian solo a la etapa `test` del Dockerfile. El contexto Docker excluye entregables,
  evidencias y resultados que no participan en la construcción.
- Catálogo SDD por pantalla y función en `docs/sdd/`.
- Servicio FastAPI/PyCUDA con cola FIFO, seis kernels propios, validación y métricas CUDA.
- Dockerfile GPU basado en `nvidia/cuda:13.2.0-devel-ubuntu24.04`; build reproducible verificado.
- Backend Spring WebFlux con JWT Supabase y contratos de perfil, social y procesamiento.
- Migración Supabase reproducible con tablas, integridad, RLS, Storage y Realtime.
- Docker Compose, `.env.example`, clientes Flutter para Auth/procesamiento y escenario k6.
- Autorización explícita de lectura social en WebFlux aun cuando usa `service_role`.
- Firma real JPEG/PNG/WEBP antes de Storage, despacho fallido persistido y reintento con
  un nuevo `requestId`.
- Gestión móvil de publicaciones propias, estado real del like y perfil dinámico.
- Arquitectura y plan/plantilla de validación publicados en GitHub; PDF iniciales del
  informe y presentación incluidos. La actualización del informe con URL y commit
  está preparada localmente y pendiente de publicación. Las
  fuentes editables, figuras intermedias, fotografías originales y plantilla docente
  conservadas solo en la copia local/AVAC.
- Informe final en el formato oficial de `formato_informe/` (GUIA-PRL-001): `docs/report/GuillenJ_SolanoA_Informe_UPSGlam.docx`
  y `.pdf` (21 páginas con tres fotos del teléfono), regenerables en la copia local con `docs/report/generar_figuras.py`,
  `docs/report/generar_informe.py` y `docs/report/exportar_pdf.ps1`. La figura de filtros usa
  salidas reales de la RTX 3070 (`POST /previews`, 2026-12-03, `requestId` en
  `docs/report/figuras/filtros/filtros_meta.json`).
- Repositorio `https://github.com/Ariel-Solano-Rivera/upsglam-comunidades`, rama `main`;
  código publicado en `38de8c41429405c0583519da06b8aae3efcc0b88` (confirmado en
  `origin/main` el 2026-12-04). El PDF local actualizado tiene 21 páginas y contiene
  esa URL y revisión; sus dos firmas siguen vacías.

### 2.2 Simulado

- Nada: sin datos reales la app muestra ceros o estados vacíos.

### 2.3 Pendiente

- Probar en la APK, con dos sesiones, invitaciones y conversaciones en tiempo real.
- Registrar IP/ruta de red y comprobación de conectividad del teléfono físico; hay fotos del uso del 2026-12-04.
- Instalar y recorrer manualmente la APK release recompilada el 2026-12-04.
- Firmar la APK release con una clave propia (`android/key.properties`) si el curso lo exige.
- Incorporar las firmas de ambos estudiantes al informe y publicar el PDF actualizado.
- Subir informe, presentación PDF y APK al AVAC.

## 3. Alcance

### 3.1 Dentro del alcance

- Cliente móvil Flutter Android.
- Autenticación y perfil.
- Comunidades y membresías como extensión del producto.
- Publicaciones de imágenes, feed cronológico, likes y comentarios.
- Seis filtros o efectos GPU propios.
- Historial, estados y métricas de procesamiento.
- Backend reactivo no bloqueante.
- Persistencia y archivos mediante Supabase.
- Despliegue reproducible de servicios propios.
- Validación funcional, carga, estrés y recuperación.

### 3.2 Fuera del alcance obligatorio

- Aplicación web como sustituto de Flutter.
- GraphQL adicional a REST.
- API Gateway independiente.
- Supabase autocontenido en Docker.
- CDN u hosting adicional.
- Servicio público permanente.
- Fallback CPU silencioso.
- Versión CPU completa de todos los filtros.
- Comparación obligatoria CPU–GPU.

## 4. Atributos de calidad

| Atributo | Objetivo de diseño |
|---|---|
| Corrección | Cada solicitud conserva usuario, imagen, filtro, parámetros y resultado correctos. |
| Aislamiento | Dos usuarios concurrentes nunca intercambian datos o resultados. |
| Seguridad | JWT verificado, RLS, autorización de propietario y secretos fuera del cliente. |
| Reproducibilidad | Código, versiones, migraciones, `.env.example`, Docker y pruebas documentadas. |
| Observabilidad | `requestId` correlacionado entre WebFlux, GPU, PostgreSQL, Storage y carga. |
| Recuperación | Un fallo no impide procesar solicitudes válidas posteriores. |
| Rendimiento | Métricas reales de extremo a extremo y tiempo GPU, sin objetivos inventados. |
| Usabilidad | Estados de carga, error, vacío, progreso y prevención de doble envío. |

## 5. Arquitectura de alto nivel

```mermaid
flowchart LR
    U[Usuario Android] --> F[Flutter APK]
    F -->|Supabase Auth| A[Supabase Auth]
    F -->|Bearer JWT + REST| B[Spring WebFlux]
    B -->|Valida JWT / datos| A
    B -->|R2DBC o API| P[(Supabase PostgreSQL)]
    B -->|Originales y resultados| S[Supabase Storage]
    B -->|REST interno por nombre de servicio| G[Servicio Python PyCUDA]
    G -->|Kernels propios| C[GPU NVIDIA / CUDA]
    G -->|resultado + métricas| B
    P -->|Realtime likes/comentarios/publicaciones/avisos| F
    T[k6 o JMeter] -->|flujo real autenticado| B
```

### 5.1 Responsabilidades

| Componente | Responsabilidad |
|---|---|
| Flutter | UX móvil, sesión, selección de archivo, parámetros, seguimiento, publicación y visualización. |
| WebFlux | Límite de confianza, autorización, orquestación, persistencia y contrato público. |
| Servicio GPU | Validación técnica, cola/capacidad, PyCUDA, artefactos y métricas reales. |
| Supabase Auth | Identidades, credenciales y emisión de JWT. |
| PostgreSQL | Perfiles, comunidades, contenido social, trabajos y métricas. |
| Storage | Originales y resultados con políticas de acceso. |
| Realtime | Eventos de likes, comentarios, publicaciones, notificaciones, membresías y mensajes; RLS decide qué recibe cada sesión. |
| Docker Compose | Reproducción y red de servicios propios con GPU. |

## 6. Decisiones de arquitectura

### ADR-001 — Backend integrador único

Spring WebFlux expone la API pública y coordina Supabase y PyCUDA. No se añade un API Gateway independiente mientras no exista una necesidad demostrada.

### ADR-002 — Procesamiento asíncrono identificable

El procesamiento se modelará como un trabajo con `requestId`. El cliente crea el trabajo y consulta su estado hasta obtener el resultado. Esto facilita cola, concurrencia, recuperación y pruebas de extremo a extremo.

### ADR-003 — Cola GPU acotada

Diseño inicial propuesto: un worker GPU por dispositivo y cola FIFO acotada. Al llegar al límite, el servicio devuelve rechazo controlado. Esta decisión debe validarse con el hardware real y actualizarse con evidencia.

### ADR-004 — Sin fallback CPU

Cuando CUDA/PyCUDA/GPU no estén disponibles, el trabajo falla con diagnóstico explícito. No se produce una imagen mediante CPU fingiendo éxito GPU.

### ADR-005 — Comunidades como agregado social

Cada publicación pertenece a su autor y a una comunidad. Las membresías y roles comunitarios se añaden al modelo requerido sin eliminar las reglas de propietario.

## 7. Diseño de la aplicación Flutter

### 7.1 Estructura actual

```text
lib/
├── core/
│   ├── app_config.dart
│   ├── app_services.dart     # configuración, sesión y cambios de Auth
│   ├── activity_center.dart  # notificaciones y conversaciones en tiempo real
│   ├── filter_editor.dart    # estado del editor, paletas y caché de vistas previas
│   ├── photo_filters.dart    # catálogo móvil, parámetros y paletas del duotono
│   └── upsglam_api.dart      # contrato WebFlux, sondeo con estados y guardado en galería
├── models/app_models.dart
├── screens/
│   ├── app_shell.dart
│   ├── auth_screen.dart
│   ├── communities_screen.dart
│   ├── community_form.dart
│   ├── conversations_screen.dart
│   ├── create_screen.dart
│   ├── discover_screen.dart
│   ├── filter_screen.dart
│   ├── group_detail_screen.dart
│   ├── home_screen.dart
│   ├── notifications_screen.dart
│   ├── post_screen.dart
│   ├── profile_screen.dart     # perfil, historial y detalle de solicitud
│   ├── share_screen.dart       # comparación original/resultado, métricas y publicación
│   └── user_screen.dart
├── theme/app_theme.dart
├── widgets/{common,people,photo_picker}.dart
└── main.dart
```

### 7.2 Evolución objetivo

Se separarán presentación, dominio e infraestructura:

```text
lib/
├── app/
├── core/
│   ├── api/
│   ├── auth/
│   ├── errors/
│   └── config/
├── features/
│   ├── auth/
│   ├── communities/
│   ├── feed/
│   ├── processing/
│   └── profile/
└── shared/
```

La integración usa `supabase_flutter`, `http`, `image_picker`, `shared_preferences`
y `gal` 3.0.1 (guardado en la galería). `AppServices` mantiene
configuración/sesión y `UpsGlamApi` concentra el contrato WebFlux. No quedan datos
simulados: sin datos reales las pantallas muestran estados vacíos.

El rango de Dart es `>=3.12.0 <4.0.0`, compatible con la imagen Flutter estable usada
para la verificación; no se emplean características exclusivas de Dart 3.13.

El toolchain Android declarado usa SDK 36, JDK 17, Android Gradle Plugin 9.1.1 y
Gradle 9.3.1. El parche de AGP satisface el mínimo exigido por Flutter 3.50.1 y mantiene
la combinación oficial de AGP 9.1; la recompilación Android posterior a este ajuste queda
pendiente de evidencia y no se presenta como verificada. El Gradle Wrapper de Android
(`gradlew`, `gradlew.bat` y `gradle-wrapper.jar`) se versiona para compilar desde un clon
limpio sin instalar Gradle globalmente. `.gitattributes` conserva LF en el script Unix y
CRLF en el lanzador Windows.

### 7.3 Rutas funcionales

| Ruta/pantalla | Estado actual | Objetivo |
|---|---|---|
| Bienvenida/acceso | Supabase con correo y contraseña; sesión persistente; solo «UPSGlam» centrado arriba | Validado por API (F-00) y en la APK del emulador (2026-12-03) |
| Inicio/feed | API y Realtime (likes, comentarios y publicaciones) conectados; arriba «UPSGlam» a la izquierda y notificaciones/conversaciones a la derecha, sin saludo ni fecha | Realtime verificado con dos sesiones en el emulador (2026-12-03); falta paginación |
| Publicación (desde cuadrícula) | Likes y comentarios en tiempo real | Verificado con dos sesiones (2026-12-03); compilar el ajuste de `gaplessPlayback` |
| Explorar | API y membresías conectadas | Validar entorno real |
| Crear → Filtros → Compartir | Galería/cámara, vista previa GPU, estado real del trabajo, comparación original/resultado, guardado en galería y publicación | Validado por API (F-01..F-09) y en la APK del emulador, con guardado en galería (2026-12-03); probar en teléfono físico |
| Comunidades | Crear y administrar grupos | Validar roles/privadas en Supabase real |
| Notificaciones | Marcar como vistas y eliminar, una o todas; incluye fotos nuevas en los grupos propios | `202612030001` aplicada; aviso de foto nueva verificado (2026-12-03) |
| Conversaciones | Chat por grupo; marcar leída y vaciar | Validar Realtime entre dos sesiones |
| Detalle de comunidad | Feed y membresía conectados; foto del grupo sobre el borde de la portada | Validar permisos reales |
| Perfil | Perfil, «Mis grupos» con nombre, historial con detalle, métricas, guardado y reintento | Historial validado por API (F-04, F-07) |
| Configuración API | Validada y persistida | Probar dispositivo físico |

La configuración API se valida y persiste localmente. No existe modo demostración. Véase
`docs/sdd/README.md` para las fichas por pantalla.

`AuthScreen` ofrece crear cuenta o ingresar con correo y contraseña. El acceso como
invitado se retiró el 2026-12-02: el proyecto real no tiene activo el proveedor anónimo y
el equipo decidió no depender de él.

### 7.4 Estados del flujo de creación

1. `idle`: sin archivo.
2. `selected`: archivo elegido, reducido a 1080 px por lado y validado; la vista previa GPU
   se recalcula al cambiar filtro o intensidad y no crea historial.
3. `submitting`: al pulsar Siguiente se crea el trabajo persistido; evita doble envío y
   bloquea la navegación hacia atrás.
4. `queued`: backend aceptó el trabajo; la foto muestra "En cola de la GPU…".
5. `processing`: la foto muestra "Ejecutando en la GPU…" (estado real del sondeo).
6. `succeeded`: comparación lado a lado de original y resultado persistido, métricas
   completas y botón para guardar en la galería.
7. `failed`: mensaje accionable y opción segura de reintento.
8. `publishing`: publicación en curso.
9. `published`: visible en comunidad/feed.

## 8. Modelo relacional objetivo

Todos los identificadores de aplicación serán UUID. Los usuarios se originan en `auth.users` de Supabase.

### 8.1 Entidades

| Tabla | Campos principales | Restricciones relevantes |
|---|---|---|
| `profiles` | `id`, `username`, `display_name`, `bio`, `avatar_path`, timestamps | `id` FK `auth.users`; username único |
| `communities` | `id`, `slug`, `name`, `description`, `category`, `visibility`, `owner_id`, timestamps | slug único; owner FK profile |
| `community_members` | `community_id`, `user_id`, `role`, `status`, `joined_at`, `chat_read_at`, `chat_cleared_at`, `invited_by` | PK compuesta; rol/status con check; `pending` es una invitación sin responder |
| `filters` | `code`, `name`, `kind`, `description`, `parameter_schema`, `enabled`, `version` | `code` PK; code+version único |
| `processing_requests` | `id`, `user_id`, `filter_code`, `original_path`, `result_path`, `parameters`, `status`, `error_code`, `error_message`, timestamps | propietario obligatorio; estados con check |
| `gpu_metrics` | `request_id`, ancho, alto, bloque XYZ, grid XYZ, hilos, `gpu_time_ms`, estado, timestamps | 1:1 con request; campos nullable si no hubo lanzamiento |
| `posts` | `id`, `author_id`, `community_id`, `processing_request_id`, `caption`, `published_at`, `updated_at` | autor, comunidad y request válidos |
| `comments` | `id`, `post_id`, `author_id`, `body`, timestamps | cuerpo no vacío; borrado autorizado |
| `likes` | `post_id`, `user_id`, `created_at` | PK compuesta evita likes duplicados |
| `follows` | `follower_id`, `followed_id`, `created_at` | PK compuesta; nadie se sigue a sí mismo |
| `notifications` | `user_id`, `actor_id`, `kind`, `post_id`, `community_id`, `read_at`, `created_at` | Las crean triggers (like, comentario, seguidor y, desde `202612030001`, publicación en un grupo: `post`) y WebFlux (membresías); like y seguidor sin duplicados |
| `community_messages` | `community_id`, `author_id`, `body`, `created_at` | Cuerpo 1..1000; lectura solo para miembros activos |

Vistas de servidor: `profile_stats` (seguidores/siguiendo) y `conversation_inbox` (último mensaje
y no leídos por miembro). Vaciar una conversación solo mueve `chat_cleared_at` de quien lo pide.

### 8.2 Índices previstos

- `posts(community_id, published_at desc)`.
- `posts(author_id, published_at desc)`.
- `comments(post_id, created_at)`.
- `processing_requests(user_id, created_at desc)`.
- `processing_requests(status, created_at)` para operación/recuperación.
- `community_members(user_id, status)`.

### 8.3 Reglas de integridad

- Un post solo puede referenciar un procesamiento exitoso del mismo autor.
- Una publicación de comunidad requiere membresía activa o permiso de administrador según política.
- Un usuario solo puede dar un like por post.
- La métrica GPU no existe o contiene `gpu_time_ms = null` si el kernel nunca fue lanzado.
- El estado `succeeded` requiere `result_path` y métricas de lanzamiento válidas.
- Las contraseñas nunca se almacenan en tablas propias.

## 9. Autorización y RLS

### 9.1 Principios

- La identidad se obtiene del JWT validado.
- El cliente no decide quién es el propietario.
- Perfiles públicos exponen solo campos permitidos.
- Originales e historial privado solo son visibles por su propietario.
- Resultados publicados heredan visibilidad de la publicación/comunidad.
- Solo autor o rol autorizado puede modificar/eliminar posts.
- Solo autor puede modificar/eliminar su comentario, salvo moderación autorizada.
- Storage debe repetir las reglas de propietario y visibilidad.

### 9.2 Roles comunitarios

- `owner`: dueño de la comunidad.
- `admin`: modera miembros y contenido.
- `member`: publica/interactúa según configuración.

El backend y RLS deben impedir elevar roles desde el cliente.

## 10. Supabase Storage

Diseño de rutas propuesto:

```text
originals/{user_id}/{request_id}/original.{ext}
results/{user_id}/{request_id}/result.{ext}
avatars/{user_id}/{version}.{ext}
communities/{community_id}/{asset_id}.{ext}
```

- Originales: privados, acceso mediante URL firmada.
- Resultados no publicados: privados.
- Resultado publicado: URL firmada o bucket público según decisión de privacidad.
- Fallos: el original de una solicitud fallida se conserva en `originals` para el
  reintento trazable; no se sube resultado. Si la inserción en PostgreSQL falla tras subir
  el original, WebFlux lo elimina. Los temporales del servicio GPU (`/data/jobs/{id}`) se
  borran por TTL (3600 s) con un barrido cada 60 s, o al descartar la vista previa.
- Nunca permitir que una ruta proporcionada por el cliente sobrescriba archivos ajenos:
  las rutas las construye WebFlux (`{userId}/{requestId}/...`, `{id}/{uuid}.ext`), al
  reemplazar una foto solo se borra el archivo anterior si está en la carpeta del propio
  recurso (`PhotoService.ownedBy`), y `202612020001` retira el UPDATE directo de las
  columnas de rutas a los clientes.

## 11. API pública WebFlux implementada

Prefijo: `/api/v1`. Todas las rutas protegidas requieren `Authorization: Bearer <JWT>`.

### 11.1 Perfil y comunidades

| Método | Ruta | Propósito |
|---|---|---|
| GET | `/me` | Usuario y perfil autenticado |
| PATCH | `/me` | Actualizar campos permitidos |
| GET | `/communities` | Buscar/listar comunidades |
| GET | `/communities/{id}` | Detalle y estado de membresía |
| POST | `/communities` | Crear grupo sin aprobación; quien lo crea es owner |
| PATCH/DELETE | `/communities/{id}` | Editar (owner/admin) o eliminar (owner) |
| GET/POST | `/communities/{id}/members` | Listar o invitar personas (owner/admin) |
| GET | `/invitations` | Invitaciones propias sin responder |
| POST/DELETE | `/invitations/{communityId}[/accept]` | Aceptar o rechazar |
| POST/DELETE | `/me/avatar`, `/communities/{id}/avatar`, `/communities/{id}/cover` | Cambiar o quitar fotos (5 MiB) |
| PATCH/DELETE | `/communities/{id}/members/{userId}` | Cambiar rol (owner) o quitar miembro |
| GET/POST | `/communities/{id}/messages` | Conversación del grupo (miembros) |
| GET | `/users?search=`, `/users/{id}`, `/users/{id}/posts`, `/users/{id}/stats` | Personas; nunca exponen correo |
| POST/DELETE | `/users/{id}/follow` | Seguir o dejar de seguir |
| GET/DELETE | `/notifications` | Listar o eliminar todas |
| POST | `/notifications/read`, `/notifications/{id}/read` | Marcar como vistas |
| DELETE | `/notifications/{id}` | Eliminar una |
| GET/DELETE | `/conversations` | Listar o vaciar todas |
| POST/DELETE | `/conversations/read`, `/conversations/{communityId}[/read]` | Marcar leídas o vaciar una |
| POST | `/communities/{id}/memberships` | Unirse a un grupo público; conserva el rol previo |
| DELETE | `/communities/{id}/memberships/me` | Salir |
| GET | `/communities/{id}/posts` | Feed cronológico de comunidad |

### 11.2 Procesamiento

| Método | Ruta | Propósito |
|---|---|---|
| GET | `/filters` | Catálogo y parámetros permitidos |
| POST | `/previews` | Vista previa GPU síncrona (PNG); no persiste. JWT, o invitado si `GUEST_PREVIEW_ENABLED=true` |
| POST | `/processing-requests` | Crear trabajo con multipart/metadata |
| GET | `/processing-requests/{id}` | Estado, errores, URLs y métricas permitidas |
| GET | `/processing-requests` | Historial del usuario |
| POST | `/processing-requests/{id}/retry` | Crear una nueva solicitud desde una fallida/rechazada |

### 11.3 Publicaciones

| Método | Ruta | Propósito |
|---|---|---|
| POST | `/posts` | Publicar resultado propio |
| GET | `/feed` | Hasta 50 publicaciones recientes de los grupos propios |
| PATCH | `/posts/{id}` | Editar publicación propia |
| DELETE | `/posts/{id}` | Eliminar publicación propia o moderada (owner/admin) |
| POST | `/posts/{id}/likes` | Dar like idempotente |
| DELETE | `/posts/{id}/likes/me` | Retirar like |
| GET | `/posts/{id}/comments` | Hasta 100 comentarios cronológicos |
| POST | `/posts/{id}/comments` | Comentar |
| DELETE | `/comments/{id}` | Eliminar comentario autorizado |

### 11.4 Respuesta de error común

```json
{
  "timestamp": "2026-11-26T15:00:00Z",
  "status": 422,
  "code": "INVALID_FILTER_PARAMETERS",
  "message": "Los parámetros no son válidos para el filtro solicitado.",
  "requestId": "uuid",
  "details": {}
}
```

Códigos implementados (detalle en `docs/API.md`): `AUTH_REQUIRED`, `FORBIDDEN`, `RESOURCE_NOT_FOUND`, `INVALID_FILE`, `IMAGE_TOO_LARGE`, `INVALID_FILTER`, `INVALID_FILTER_PARAMETERS`, `QUEUE_FULL`, `NO_FACE_DETECTED`, `FACE_MODEL_UNAVAILABLE`, `GPU_UNAVAILABLE`, `GPU_EXECUTION_FAILED`, `GPU_JOB_NOT_FOUND`, `GPU_SERVICE_ERROR`, `UPSTREAM_UNAVAILABLE`, `PROCESSING_TIMEOUT`, `PROCESSING_NOT_READY`, `RETRY_NOT_ALLOWED`, `OWNER_CANNOT_LEAVE`, `OWNER_IS_FIXED`, `MIGRATION_REQUIRED`, `SUPABASE_ERROR`, `CONFLICT` e `INTERNAL_ERROR`. El servicio GPU añade `INVALID_IDENTIFIER`, `RESULT_NOT_READY` y `STORAGE_UNAVAILABLE` en su API interna.

## 12. API interna del servicio GPU implementada

Solo accesible desde la red interna de Docker.

| Método | Ruta | Propósito |
|---|---|---|
| GET | `/health` | Proceso activo |
| GET | `/ready` | CUDA, contexto y capacidad disponibles |
| POST | `/v1/jobs` | Crear trabajo interno multipart (`requestId`, `userId`, filtro, parámetros, imagen) |
| GET | `/v1/jobs/{requestId}` | Consultar estado, métricas y marcas `created_at`/`started_at`/`finished_at` |
| GET | `/v1/jobs/{requestId}/result` | Descargar PNG terminado |
| DELETE | `/v1/jobs/{requestId}` | Descartar un trabajo terminado y sus archivos; 409 si está activo |

El backend envía `requestId`, referencia segura del original, filtro, parámetros y contexto mínimo. El servicio devuelve estado, referencia del resultado, dimensiones y métricas. No confía en un `userId` para autorización pública; esa responsabilidad pertenece a WebFlux.

## 13. Máquina de estados de procesamiento

```mermaid
stateDiagram-v2
    [*] --> accepted
    accepted --> queued
    queued --> processing
    processing --> succeeded
    accepted --> failed
    queued --> rejected
    queued --> failed
    processing --> failed
    failed --> [*]: puede originar nueva solicitud
    succeeded --> [*]
    rejected --> [*]: puede originar nueva solicitud
```

Estados persistidos: `accepted`, `queued`, `processing`, `succeeded`, `failed`, `rejected`.

- `rejected`: capacidad/límite; el kernel no se lanzó.
- `failed`: error de validación tardía, Storage, CUDA o integración.
- `succeeded`: resultado recuperable y métricas coherentes.
- Las transiciones deben ser atómicas e idempotentes cuando se repite una llamada.
- El reintento conserva el registro anterior y crea un `requestId` nuevo; no reutiliza
  un UUID conocido por el worker GPU.

## 14. Diseño de filtros GPU

La selección implementada de los tres efectos adicionales es:

| Código | Tipo | Descripción | Parámetros iniciales |
|---|---|---|---|
| `mean` | Convolución | Filtro de media para suavizado | tamaño de máscara permitido |
| `sharpen` | Convolución | Nitidez mediante kernel definido | intensidad acotada |
| `laplacian` | Convolución | Detección/realce de bordes | variante de kernel permitida |
| `ups_prism` | Composición | Marco azul UPS con filete dorado e interior con franjas azul/dorado sombreadas por luminancia | intensidad |
| `thermal` | Transformación | Mapa de color según luminancia | paleta/intensidad |
| `duotone` | Transformación | Mapeo de luminancia entre dos colores | colores autorizados/intensidad |
| `valdok` | Composición (adicional) | Cabeza de la mascota sobre cada rostro | intensidad (opacidad) |

La especificación ejecutable vive en `gpu-service/app/kernels.py`; la explicación por
función está en `docs/sdd/servicios/gpu-pycuda.md`. Reglas comunes:

- la orientación EXIF se aplica al leer la imagen, antes del kernel;
- RGB `uint8`; cálculo en `int` o `float` y saturación final `[0,255]`;
- bloque `(16,16,1)` y grid por techo; cada hilo valida `x<ancho`, `y<alto`;
- convoluciones de cruz/cuadrado replican la coordenada del borde;
- una copia host→device y una device→host con buffers separados;
- media usa radio 1 o 2; nitidez usa `centro + a(4*centro-vecinos)`;
- laplaciano usa `abs(4*centro-vecinos)*a`;
- térmico y duotono mapean luminancia; UPS Prisma compone marco, filete y franjas
  (regla exacta en `docs/sdd/servicios/gpu-pycuda.md`);
- `gpu-service/tests/reference.py` define los seis filtros en numpy (valores antes del
  recorte); las pruebas CUDA cubren entradas uniformes, no uniformes, saturación, bordes,
  1×1, región/mezcla UPS y concurrencia; la validación E2E repite la comparación por la
  API con una entrada pequeña y una imagen representativa 1024×1024.

#### Valdok y la detección de rostros

La detección es un paso auxiliar: YOLOv8n-face (ONNX Runtime, **CPU**, entrada 640×640 con
letterbox, confianza ≥ 0.35, hasta 32 rostros) entrega caja y ojos. No produce píxeles del
resultado. El encaje y la composición, que son el efecto evaluado, se hacen en
`valdok_filter` con PyCUDA. Sin rostros el trabajo termina `failed` con
`NO_FACE_DETECTED`, sin lanzar kernel ni métricas; si falta el modelo,
`FACE_MODEL_UNAVAILABLE`. No existe composición alternativa en CPU.

Variar solo el tamaño de una máscara no crea un filtro diferente.

## 15. Métricas GPU

Por solicitud se registrará:

- `filter_code` y versión;
- ancho y alto;
- `block_x`, `block_y`, `block_z`;
- `grid_x`, `grid_y`, `grid_z`;
- `threads_launched = block_x × block_y × block_z × grid_x × grid_y × grid_z`, calculado
  por `threads_launched()` con la misma tupla del lanzamiento (antes omitía z);
- tiempo del kernel o conjunto de kernels medido con eventos CUDA;
- unidad explícita, normalizada a milisegundos en persistencia;
- estado y `requestId`;
- marca de tiempo.

El tiempo GPU se mide con eventos CUDA y sincronización. No equivale al tiempo de subida,
cola, Storage, red o respuesta completa. Las copias host↔device, la espera en cola y el
tiempo del worker se registran aparte en el log `kernel.completed` para el análisis.

## 16. Concurrencia y no bloqueo

### 16.1 WebFlux

- Operaciones HTTP y acceso a datos deben usar clientes reactivos.
- No ejecutar cómputo bloqueante en el event loop.
- Si una biblioteca obligatoria bloquea, aislarla en scheduler acotado y documentarlo.
- Aplicar timeout a llamadas GPU y Supabase.
- Las respuestas en memoria de WebClient se limitan a `5 × MAX_IMAGE_BYTES`; el valor por
  defecto de 256 KiB impedía descargar casi cualquier resultado PNG.
- Reintentar solo operaciones idempotentes y fallos transitorios.
- Propagar `requestId` en encabezados y logs.

### 16.2 GPU

- Cola FIFO acotada como diseño inicial.
- Un worker por GPU hasta que pruebas demuestren otro diseño seguro.
- Artefactos y memoria identificados por `requestId`.
- Rechazo controlado `QUEUE_FULL` al exceder capacidad.
- Liberación de recursos en `finally`/context managers.
- Recuperación del worker después de fallos de una solicitud; si el contexto CUDA queda
  inutilizable, readiness pasa a 503 con `cuda.context_lost`.
- `POST /v1/jobs` síncrono (pool de hilos de FastAPI) para no bloquear el event loop.
- Barrido de TTL cada 60 s en un hilo propio.

## 17. Seguridad

- TLS cuando el tráfico salga del equipo/red local.
- JWT validado por firma (JWKS ES256 del emisor), emisor, audiencia `authenticated` y
  expiración; un `sub` ausente o no UUID responde 401 (`CurrentUser`).
- Límites de tamaño antes de almacenar/procesar.
- Verificar contenido real; no confiar en extensión o MIME del cliente.
- Nombres de archivo generados por servidor.
- Consultas parametrizadas y validación de DTO.
- CORS limitado a entornos necesarios.
- Rate limiting o capacidad controlada en procesamiento.
- Logs sin JWT, contraseñas, claves ni contenido sensible.
- Claves de servicio solo en servidor.
- `GUEST_PREVIEW_ENABLED` (por defecto `false`) abre `/previews` sin JWT. No expone datos de
  usuarios, pero permite usar la GPU a quien alcance el puerto: solo para desarrollo.
- `.env` ignorado; `.env.example` solo con nombres y valores ficticios.
- Al reemplazar fotos, WebFlux solo borra archivos dentro de la carpeta del propio recurso;
  `202612020001_protect_asset_paths.sql` retira el UPDATE directo en `profiles` y
  `communities` para que un cliente no pueda apuntar sus rutas a archivos ajenos.
- Las credenciales de cuentas de prueba viven solo en `load-tests/.users.local.json`
  (ignorado) y los CSV crudos de k6, con URLs firmadas, en `results/*/raw/` (ignorado).

## 18. Observabilidad

Formato objetivo de log estructurado (el servicio GPU usa hoy clave=valor equivalente,
ver `docs/sdd/servicios/gpu-pycuda.md`; WebFlux incluye `requestId` en el patrón):

```json
{
  "timestamp": "...",
  "level": "INFO",
  "service": "webflux|gpu-service",
  "requestId": "uuid",
  "userIdHash": "...",
  "event": "processing.succeeded",
  "durationMs": 123
}
```

Eventos mínimos: recibido, validado, almacenado, encolado, kernel iniciado, kernel finalizado, resultado almacenado, persistido, publicado, fallido y rechazado.

## 19. Docker y configuración

Servicios propios implementados:

```yaml
services:
  backend:
    # Spring Boot 3.5.8 / Java 21, puerto 8080
  gpu-service:
    # Python 3.12 + PyCUDA 2025.1.2 + ONNX Runtime 1.23.2 + CUDA 13.2, puerto 8000
```

Reglas:

- Backend usa `http://gpu-service:<puerto>`, no `localhost`.
- El host enlaza el puerto GPU solo a `127.0.0.1`; la LAN accede únicamente al backend.
- Acceso fuera de la LAN (opcional, no exigido por la guía): Cloudflare Quick Tunnel hacia
  `http://localhost:8080`; la app solo cambia la URL de la API en Configuración. Exige
  `GUEST_PREVIEW_ENABLED=false` para que ninguna ruta de `/api` quede sin JWT. Documentado
  en el README, sin probar.
- Health checks separados de readiness GPU.
- Versiones de Java, Python, CUDA y PyCUDA fijadas.
- El contenedor GPU ejecuta como UID 65532 y usa `/tmp/pycuda` para JIT sin privilegios.
- Supabase permanece externo.
- La app Flutter no se ejecuta dentro de Compose.
- `COMANDOS.md` reúne los comandos de ejecución diaria en PowerShell.
- Herramientas fuera del despliegue: `validation/Dockerfile` (Python 3.12.12, numpy 2.3.5,
  Pillow 12.0.0, matplotlib 3.10.7) y `grafana/k6:2.4.0`.

Variables previstas:

```text
SUPABASE_URL=
SUPABASE_ANON_KEY=
SUPABASE_SERVICE_ROLE_KEY=
SUPABASE_JWT_ISSUER=
SUPABASE_JWT_AUDIENCE=authenticated   # opcional
GPU_SERVICE_BASE_URL=http://gpu-service:8000
GPU_SERVICE_TIMEOUT_SECONDS=
GPU_QUEUE_CAPACITY=
GPU_RESULT_TTL_SECONDS=
MAX_IMAGE_BYTES=
MAX_IMAGE_WIDTH=
MAX_IMAGE_HEIGHT=
ALLOWED_IMAGE_FORMATS=
GUEST_PREVIEW_ENABLED=false
```

La `SERVICE_ROLE_KEY` nunca se incluye en Flutter.

## 20. Estrategia de pruebas

### 20.1 Flutter

- Widgets para acceso y navegación.
- Estados vacío/carga/error/éxito.
- Prevención de doble envío.
- Integración con API mediante dobles controlados.
- Prueba en dispositivo Android real.

### 20.2 Backend

- Unitarias de autorización, validación y mapeo.
- WebTestClient para contratos REST.
- Integración con Supabase/servicio GPU en entorno de prueba.
- Propietario frente a usuario ajeno.
- Idempotencia y recuperación.

### 20.3 GPU

- Entradas pequeñas de resultado conocido por filtro.
- Imágenes representativas.
- Bordes, dimensiones mínimas y no múltiplos del bloque.
- Parámetros inválidos y falta de GPU.
- Dos solicitudes distintas y concurrentes.
- Fallo seguido de solicitud válida.
- Verificación de región/mezcla UPS.

### 20.4 Extremo a extremo

- `validation/e2e_validation.py`: 14 grupos de casos (29 verificaciones) por la API de la
  app contra Supabase real y la GPU; registro en `docs/evidence/e2e/REPORTE.md`.
- APK → autenticación → carga → procesamiento → resultado → guardado → post → feed: el
  flujo está validado por API; la demostración final se hace en la APK.
- Likes y comentarios en tiempo real entre dos sesiones de la APK (manual).
- Historial y métricas comparados con logs GPU y `gpu_metrics` (F-04 y análisis k6).

### 20.5 Resultado de la regresión del 2026-12-02

| Suite | Resultado |
|---|---|
| `flutter analyze` | 0 errores, 0 warnings, 26 avisos *info* de deprecación de Flutter 3.50 |
| `flutter test` | 16/16 |
| Backend (Gradle en `docker build`) | 31/31 JUnit, incluidas pruebas nuevas de `PhotoService`, `CurrentUser` y `FilterCatalog` |
| GPU (`pytest` con `--gpus all`, RTX 3070) | 68/68 |
| APK release | La compilación del 2026-12-02 quedó sustituida por la recompilación del 2026-12-04 ([hash y firma](evidence/apk-2026-12-04.md)); recorrido manual pendiente |
| E2E (`validation/e2e_validation.py`) | 29/29 (con las seis migraciones aplicadas) |

### 20.6 Regresión de publicación del 2026-12-04

Tras limpiar dependencias y el contexto Docker: Flutter 16/16, análisis sin errores ni
advertencias (26 avisos informativos existentes), GPU CUDA 68/68, Compose válido y
servicios reconstruidos sanos. El E2E se repitió con las siete migraciones aplicadas:
29/29 aprobados (`docs/evidence/e2e/`). El backend se reconstruyó desde una capa
previamente verificada con 31/31 JUnit; no se modificó su código en esta limpieza.
La APK release recompilada está firmada y su hash está en `docs/evidence/apk-2026-12-04.md`.
Sigue pendiente el recorrido manual de esa compilación.

## 21. Plan de carga, estrés y recuperación

Herramienta elegida: k6 2.4.0 en Docker. Script `load-tests/upsglam.js`, orquestador
`load-tests/run_load_tests.ps1` y análisis `load-tests/analyze_results.py`; detalle en
`load-tests/README.md`.

### Escenario base

- usuario autenticado;
- imagen, resolución, filtro y parámetros fijos;
- creación del trabajo;
- sondeo/espera hasta estado terminal;
- descarga y verificación de imagen válida;
- correlación por `requestId`.

### Etapas

Imagen fija 192×192, `ups_prism` 0.75, sondeo cada 1 s, cuatro cuentas de carga con una
sesión por cuenta (`setup()`).

1. `load_r1`: calentamiento 1 VU 30 s (excluido) y carga 2/4/8 VU, 60 s por nivel.
2. `stress`: escalones de 45 s con 8, 16, 24 y 32 VU; parada automática si los errores
   llegan al 20 % o el p95 supera 30 s.
3. `recovery`: 2 VU 60 s y repetición del nivel de 4 VU tras el estrés.
4. `load_r2`: repetición completa del escenario principal.

Cada tarea se verifica automáticamente: PNG válido, SHA-256 igual al resultado de
referencia (validado píxel a píxel contra numpy), métricas con el mismo `requestId`,
hilos = producto de bloque y grid y 404 para otro usuario (aislamiento).

5. `stress_ext`: rampa 8→32 y escalones de 45 s con 32, 48, 64, 96 y 128 VU (la regla de
   parada se evalúa desde los 120 s de prueba; un primer intento se descartó y documentó).
6. `recovery_ext`: 2 y 4 VU después del estrés extendido.

### Resultados (2026-12-02, `load-tests/results/20261202-160949/`)

- 4 970 procesamientos completos medidos; 0 errores; 0 violaciones de aislamiento; 0
  resultados distintos a la referencia; 4 970 correlacionados con el log GPU y
  `gpu_metrics`.
- De 2 a 128 VU la mediana se mantuvo en 4,09–4,42 s y el p95 en 4,51–5,05 s; los
  completados/s escalaron de 0,44 a 27,93.
- Kernel `ups_prism` 192×192: mediana ~1,6 ms (0,04 % del tiempo completo); worker GPU
  13–16 ms; el resto es POST (~1,2 s), espera de sondeo (1 s), GET que finaliza (~1,5 s)
  y descarga (~0,5 s), dominados por Supabase.
- Primer límite: a 128 VU, 23 rechazos `QUEUE_FULL` (1,8 %) por ráfagas sobre la cola de
  8; la espera en cola subió a 9,4 ms de mediana.
- Recuperación: tras el primer estrés, igual al escenario inicial; tras el extendido, 2 VU
  normal y 4 VU con p95 de 7,0 s sin errores (POST/GET de Supabase más lentos; hipótesis:
  latencia externa transitoria). Repetición del escenario principal: diferencias < 6 %.

### Métricas

- mediana del tiempo completo;
- percentil 95 del tiempo completo;
- procesamientos exitosos por segundo;
- errores y rechazos;
- tareas completadas frente a aceptadas;
- tiempo GPU por solicitud;
- tiempo de cola estimado mediante marcas persistidas;
- métricas HTTP separadas.

## 22. Matriz de trazabilidad

| ID | Requisito | Diseño | Estado |
|---|---|---|---|
| R-GPU-01 | Seis filtros propios | Sección 14 | Implementados; validados contra referencia numpy en CUDA (pytest) y por la API con entradas conocidas y representativas (E2E F-01/F-02) |
| R-GPU-05 | Valdok (adicional) | Sección 14 | Kernel, detección y pruebas CUDA aprobadas; prueba en APK pendiente |
| R-GPU-02 | Efecto institucional UPS real | Sección 14 | Marco + franjas en kernel; región y regla de mezcla verificadas (pytest y E2E F-03); demostrado en la APK del emulador (2026-12-03) |
| R-GPU-03 | Bloque, grid, hilos, tiempo y estado | Sección 15 | Seis dimensiones; persistencia en Supabase verificada (F-04 y correlación k6) |
| R-GPU-04 | Error claro sin GPU, sin CPU silenciosa | ADR-004, sección 11 | Implementado |
| R-SVC-01 | REST Python PyCUDA con solicitudes aisladas | Secciones 12–13 | Implementado; aislamiento concurrente verificado (pytest y E2E F-08) |
| R-BE-01 | Integrador Spring WebFlux | Secciones 5, 11, 16 | Integrado con Supabase real y GPU (E2E 2026-12-02) |
| R-AUTH-01 | Supabase Auth y operaciones protegidas | Secciones 7–9, 17 | Validado con JWT ES256 real (F-00); invitado retirado |
| R-DB-01 | Modelo relacional e integridad | Sección 8 | Siete migraciones aplicadas en el proyecto real; las seis primeras usadas en E2E y la séptima verificada en la APK |
| R-SOC-01 | Posts, feed, likes y comentarios | Secciones 8, 11 | Validado por API (F-09..F-13); Realtime verificado en la APK del emulador con una segunda sesión por API (2026-12-03) |
| R-STORE-01 | Originales/resultados y permisos | Secciones 9–10 | URLs firmadas; lectura/escritura ajena y UPDATE directo de rutas denegados (F-12) |
| R-FL-01 | APK Flutter obligatoria | Sección 7 | APK release recompilada el 2026-12-04 con `RemoteImage` y `--dart-define` públicos; Gradle Wrapper Android versionado; falta instalarla y recorrerla |
| R-FL-02 | Carga, filtros, estado, resultado | Sección 7 | Verificado en emulador (2026-12-03); fotos de editor/resultado Valdok en teléfono (2026-12-04), sin registro de IP |
| R-FL-03 | Perfil e historial | Sección 7 | API real y reintento conectados; validación externa pendiente |
| R-DOCKER-01 | Compose, GPU y red interna | Sección 19 | Verificado de extremo a extremo con Supabase real (E2E y k6, 2026-12-02) |
| R-FUNC-01 | Flujo completo y casos inválidos | Sección 20 | 29/29 E2E repetidos y aprobados el 2026-12-04 (`docs/evidence/e2e/`) |
| R-PERF-01 | Carga, estrés y recuperación | Sección 21 | Ejecutado y analizado: 4 970 tareas, límite en la cola GPU a 128 VU (`load-tests/results/20261202-160949/`) |
| R-COM-01 | Comunidades y membresías | Secciones 8–9 | Flutter/backend/RLS conectados; validación privada pendiente |
| R-DEL-01 | Informe y presentación visibles al docente | Sección 23 | PDF iniciales de 21 y 17 páginas publicados en GitHub; PDF local del informe actualizado con URL y commit del código; faltan firmas, publicar esta revisión y subir entregables al AVAC |

## 23. Plan de implementación

### Fase 0 — Base visual

- `[x]` Flutter, identidad, navegación y datos simulados.
- `[x]` APK debug y pruebas básicas.
- `[x]` AGENTS y SDD inicial.

### Fase 1 — Datos y autenticación

- `[x]` Proyecto Supabase externo configurado; variables en `.env` (ignorado) y `.env.example`.
- `[x]` Siete migraciones con RLS, Storage y Realtime aplicadas y probadas (E2E F-04, F-12; Realtime en la APK, 2026-12-03).
- `[x]` Auth y perfil real conectados (E2E F-00 y APK).
- `N/A` Invitado retirado el 2026-12-02 (decisión del equipo); solo cuentas de correo.

### Fase 2 — Backend social

- `[x]` WebFlux y validación JWT integrados con Supabase real (E2E 29/29).
- `[x]` Comunidades, posts, feed, likes y comentarios con autorización (F-09..F-13).
- `[~]` Flutter social: feed, likes, comentarios, grupos y avisos verificados en la APK del emulador; invitaciones y chat entre dos sesiones sin probar.

### Fase 3 — GPU

- `[x]` Especificar matemáticamente los seis efectos en código/SDD.
- `[x]` Kernels y API PyCUDA validados (68 pytest con CUDA; E2E F-01..F-03).
- `[x]` Persistencia de solicitudes y métricas verificada en Supabase (F-04 y correlación k6).
- `[x]` Vista previa Flutter→WebFlux→PyCUDA verificada en emulador.
- `[x]` Procesamiento persistido de extremo a extremo (E2E y APK del emulador, 2026-12-03).

### Fase 4 — Despliegue y calidad

- `[x]` Dockerfiles, Compose y `.env.example`.
- `[x]` Gradle Wrapper de Android versionado; `android/local.properties` y secretos locales ignorados.
- `[~]` Pruebas funcionales automatizadas repetidas el 2026-12-04 (29/29) y fotos del teléfono físico; falta registrar IP/ruta y repetir recorrido del APK nuevo.
- `[x]` Carga, estrés y recuperación ejecutados y analizados (2026-12-02).

### Fase 5 — Entrega

- `[~]` APK release recompilada el 2026-12-04 con `RemoteImage`, dependencias depuradas y valores públicos de `.env` (SHA-256 `0f74bc3cbadad39c5aef95fd5ddefaf9d2d9ade5d6313d598d8f58ba2916da22`); falta recorrido manual de esta versión.
- `[~]` Informe en el formato oficial de `formato_informe/` (GUIA-PRL-001) con resultados y capturas de la APK: PDF inicial publicado en Git; DOCX local. URL y commit del código incorporados en la revisión local de 21 páginas; faltan firmas y publicar el PDF actualizado.
- `[x]` Presentación de 17 diapositivas en PDF preparada para Git en `docs/presentation/`; falta subida al AVAC.
- `[~]` Uso en teléfono físico documentado con cuatro fotografías; falta registrar ruta de red y correlación del trabajo en logs.
- `[ ]` Ensayo de demostración y defensa.

## 24. Riesgos

| Riesgo | Impacto | Mitigación |
|---|---|---|
| No disponer de GPU NVIDIA compatible | Bloquea validación central | Definir equipo servidor temprano y prueba de readiness. |
| Versiones CUDA/PyCUDA incompatibles | Fallos de contenedor | Fijar matriz de versiones y construir temprano. |
| Mezcla de resultados concurrentes | Error crítico | `requestId`, rutas aisladas y prueba con dos usuarios. |
| Bloqueo del event loop WebFlux | Degradación | Clientes reactivos, timeouts y aislamiento de bloqueo. |
| RLS incorrecto | Exposición o pérdida de datos | Pruebas positivas/negativas con dos usuarios. |
| APK con URL incorrecta | Demostración fallida | Configuración visible y prueba en la misma red. |
| Confundir tiempo HTTP con GPU | Análisis inválido | Eventos CUDA y métricas separadas. |
| SDD desactualizado | Decisiones y defensa inconsistentes | Revisión y actualización del SDD en cada cambio relevante. |

## 25. Decisiones cerradas y aspectos por validar

- Equipo de evidencia previa: RTX 3070, driver 596.36, CUDA 13.2; el equipo de la
  entrega debe volver a registrarse.
- Herramienta de carga: k6.
- Flutter: `supabase_flutter`, `http`, `image_picker`, `shared_preferences` y
  `gal`, con estado local por pantalla.
- Storage privado y URLs firmadas de una hora, también para resultados publicados.
- Límites iniciales: cola 8, 10 MiB, 4096×4096; deben evaluarse con la carga real.
- Fórmulas definitivas en sección 14 y `docs/sdd/servicios/gpu-pycuda.md`.
- Solo membresía activa publica; autor gestiona su post y owner/admin modera comentarios
  según backend/RLS.

Pendiente de evidencia: comportamiento real de privacidad, límites y roles con dos
usuarios en Supabase.

## 26. Registro de cambios del SDD

| Versión | Fecha | Cambio |
|---|---|---|
| 0.1.0 | 2026-11-26 | Línea base creada desde la guía; documenta frontend actual, arquitectura objetivo, datos, APIs, GPU, despliegue, pruebas, trazabilidad y plan. |
| 0.2.0 | 2026-11-26 | Añade SDD por pantalla/función, WebFlux, PyCUDA con seis kernels, Supabase/RLS/Storage, Docker Compose CUDA 13.2, integración Flutter parcial y plan k6; mantiene pendientes externos sin presentarlos como verificados. |
| 0.3.0 | 2026-11-30 | Refuerza privacidad social con `service_role`, vistas/RLS y assets comunitarios; añade firma real previa a Storage, finalización idempotente, reintento trazable, gestión móvil de posts y fuentes de informe/presentación/validación. No declara probados los cambios nuevos. |
| 0.3.1 | 2026-11-30 | Corrige la agrupación de `post_feed` usando la PK `pr.id` en ambas migraciones para que PostgreSQL reconozca la dependencia funcional de `result_path` y `filter_code`. |
| 0.3.2 | 2026-11-30 | Añade compatibilidad con claves Supabase actuales `sb_publishable_`/`sb_secret_` y conserva soporte para las claves legacy `anon`/`service_role`. |
| 0.3.3 | 2026-11-30 | Actualiza Android Gradle Plugin de 9.1.0 a 9.1.1 para cumplir el mínimo de Flutter 3.50.1; conserva Gradle 9.3.1 según la matriz oficial y deja el build Android pendiente de ejecución. |
| 0.3.4 | 2026-11-30 | Añade acceso invitado temporal desde autenticación; fuerza el modo demostración rotulado sin JWT, Supabase ni GPU real, y actualiza la prueba de navegación sin declararla ejecutada. |
| 0.4.0 | 2026-11-30 | Rediseño azul marino/dorado/blanco con logo propio; editor de filtros con vista previa GPU real (`/previews`), intensidad y publicación; publicaciones locales de invitado. Corrige el envío WebFlux→GPU (la parte `image` iba sin `filename` y FastAPI respondía 422), el límite de 256 KiB de WebClient y la rotación EXIF. Añade `DELETE /v1/jobs/{id}`, `GUEST_PREVIEW_ENABLED`, `run-android.ps1` y semilla con dueño automático. Verificado: pruebas Gradle, 21 pytest con CUDA, 7 pruebas Flutter y recorrido invitado en emulador. No verificado: sesión Supabase, historial y publicación persistida. |
| 0.5.0 | 2026-11-30 | Añade Valdok como séptimo efecto: YOLOv8n-face con ONNX Runtime en CPU para localizar rostros y kernel `valdok_filter` propio para componer. Nuevos errores `NO_FACE_DETECTED` y `FACE_MODEL_UNAVAILABLE`, migración `202611300002`, miniatura "Sin rostro" en Flutter. Verificado: 30 pytest con CUDA, pruebas Gradle, 8 pruebas Flutter y REST con rostro frontal, inclinado y foto sin rostro. No verificado: persistencia en Supabase ni recorrido en APK. |
| 0.5.1 | 2026-12-01 | Añade `COMANDOS.md` con los comandos de PowerShell para servicios, emulador, teléfono, filtros por REST, pruebas y APK. Solo documentación: no cambia el estado de ningún requisito. |
| 0.6.0 | 2026-12-01 | Crea y administra grupos sin aprobación, miembros/roles y búsqueda de personas; impide degradar al owner y la autounión a grupos privados; registra errores de Supabase; corrige el doble descuento del teclado. Verificado antes del resto de cambios: 51 comprobaciones REST contra un Supabase local desechable con los seis filtros en la RTX 3070, y creación/publicación en emulador. Sin compilar ni probar, a pedido del equipo: invitado anónimo, eliminación del modo demostración, seguidores, notificaciones, conversaciones y rediseño del encabezado. |
| 0.7.0 | 2026-12-01 | Agregar a alguien envía una invitación que se acepta o rechaza; fotos de perfil, grupo y portada en Storage; el feed se limita a grupos propios y Explorar a grupos ajenos; Grupos muestra los propios y permite dejarlos; Inicio sin barra de marca, historias ni emojis. Elimina la inserción directa en `community_members` desde el cliente, que permitía entrar a grupos privados. Sin compilar ni probar, a pedido del equipo. |
| 0.8.0 | 2026-12-02 | Auditoría contra la guía y cierre de brechas. GPU: efecto UPS con marco/filete y piso de luminancia, hilos con seis dimensiones, tiempos de copia y cola en logs, `INVALID_FILE` en decodificación, barrido TTL, detección de contexto perdido, 409/507 en la API interna, 68 pruebas con referencia numpy. Backend: borrado de fotos limitado a la carpeta propia, audiencia JWT, `sub` inválido → 401, `radius` entero estricto, métricas de fallos posteriores al kernel. Migración `202612020001_protect_asset_paths.sql`. Flutter: sin modo invitado, cierre por pérdida de sesión, estados reales, comparación original/resultado, guardado en galería, detalle de historial, paletas del duotono, guardas de doble envío. Validación E2E automatizada (29/29 tras aplicar las migraciones 5 y 6 en el proyecto real) y plan k6 ejecutado con análisis (4 970 tareas hasta 128 VU). Duraciones del worker con reloj monotónico (el reloj de pared de WSL 2 produjo una espera negativa en el log). APK release reconstruida. |
| 0.8.1 | 2026-12-03 | Documenta en el README y en §19 el acceso opcional fuera de la LAN mediante Cloudflare Quick Tunnel hacia el backend, con `GUEST_PREVIEW_ENABLED=false` como requisito previo. Solo documentación, sin probar: no cambia el estado de ningún requisito. |
| 0.9.0 | 2026-12-03 | Pedidos del equipo. Migración `202612030001_post_notifications.sql`: aviso `post` a los miembros activos del grupo al publicar (trigger `posts_notify`) y `posts` en Realtime. Flutter: el inicio recarga por Realtime con likes, comentarios y publicaciones (ráfagas agrupadas en 300 ms) y ya no consulta `/me`; `PostScreen` actualiza likes y comentarios en tiempo real; inicio sin saludo, nombre ni fecha; acceso con «UPSGlam» centrado arriba (`Wordmark` reemplaza a `BrandMark`) y sin el botón «Ingresar» duplicado; foto del grupo pintada encima de la portada; nombre de cada grupo en «Mis grupos». Prueba de widgets ajustada al botón «Ya tengo una cuenta». Sin compilar, sin pruebas y sin aplicar la migración, a pedido del equipo; Realtime sigue pendiente de demostrar con dos sesiones. |
| 0.9.1 | 2026-12-03 | El inicio muestra «UPSGlam» arriba a la izquierda (`Wordmark` con tamaño configurable) y los accesos a la derecha, como el feed de Instagram. APK release reconstruida con el código 0.9.x (compila; 54,2 MB) e instalada en el emulador. Sin `flutter analyze`, `flutter test` ni recorrido de las pantallas; la migración `202612030001` sigue sin aplicar. |
| 0.9.2 | 2026-12-03 | Verificación en la APK release del emulador con una segunda sesión por la API: Realtime de likes, comentarios y publicaciones, aviso `post` (migración `202612030001` aplicada), flujo completo con UPS Prisma y guardado en `Pictures/UPSGlam/`; 19 capturas en `docs/evidence/apk/`. Informe final en la plantilla UPS GUIA-PRL-001 (`docs/report/GuillenJ_SolanoA_Informe_UPSGlam.docx` y `.pdf`, 20 páginas) generado con `generar_figuras.py`, `generar_informe.py` y `exportar_pdf.ps1`; figura de filtros con salidas reales de la RTX 3070 por `POST /previews`; contribuciones repartidas de forma equitativa a pedido del equipo. `RemoteImage` con `gaplessPlayback` para que un refresco por Realtime no deje la foto en blanco: sin compilar ni probar, la APK instalada no lo incluye. Pendientes: teléfono físico, URL del repositorio y entrega. |
| 0.9.3 | 2026-12-03 | Informe adaptado al formato oficial que el equipo dejó en `formato_informe/`: `generar_informe.py` toma de ese .docx el encabezado, el pie, los márgenes (2,5/3/1,25/3 cm), los estilos y las filas del logo y del título, y arma la tabla única del formato con texto Arial de 10 pt: carrera, asignatura, número y título de la práctica, objetivo, una fila por actividad (nueve), fila vacía, resultados, conclusiones, recomendaciones y, debajo, nombre y firma de cada integrante. Las referencias pasan a la actividad 9 y se retira la fila de datos que no existe en el formato. Se elimina la plantilla derivada `docs/report/plantilla/plantilla_ups.docx`. 19 páginas; sin cambios de comportamiento del sistema. En la figura de filtros, el acercamiento de UPS Prisma se reemplaza por Valdok, procesado en la RTX 3070 con `POST /previews` sobre la foto de prueba del emulador (472×472, grid 30×30×1, 230 400 hilos, 0,335 ms; `procesar_filtros.py --valdok`). Diapositivas de la presentación (17) hechas a partir del guion; falta exportarlas a PDF. |
| 0.9.4 | 2026-12-04 | Incorpora cuatro fotos del uso en teléfono físico al índice de evidencias y tres al informe (PDF de 21 páginas), sin inferir la IP. Confirma PDF de presentación disponible. Flutter test 16/16, backend JUnit 31/31 ejecutados de nuevo, GPU pytest 68/68, Compose válido, `flutter analyze --no-fatal-infos` exitoso con 26 infos de deprecación; APK release recompilada con `--dart-define` públicos (hash en Fase 5) y firma verificada. La instalación manual de la nueva APK sigue pendiente. |
| 0.9.5 | 2026-12-04 | Prepara publicación del código: excluye informe, presentación, fotografías del teléfono y plantilla oficial mediante `.gitignore`; mantiene logos y asset Valdok; elimina enlaces rotos del README e índice público, y vuelve portables la ruta y el nombre de emulador de los comandos de PowerShell. El APK permanece en `build/` ignorado y se entrega por AVAC. |
| 0.9.6 | 2026-12-04 | Limpia publicación y compilación: conserva la consigna académica en un HTML independiente sin metadatos de sesión AVAC (exportación original solo local e ignorada), retira `cupertino_icons`, `path_provider`, el favicon sin uso y evidencias históricas sustituidas. El Dockerfile GPU copia `tests/` solo a la etapa de prueba y `.dockerignore` excluye entregables/resultados. Verificación: Flutter 16/16, análisis con 26 infos y sin errores, GPU 68/68, Compose reconstruido y sano, E2E 29/29 con siete migraciones; APK release recompilada con firma v2, hash actualizado. Backend reconstruido desde caché de la versión con 31/31 JUnit; recorrido manual de la nueva APK pendiente. |
| 0.9.7 | 2026-12-04 | Habilita en Git solo los PDF de entrega del informe (21 páginas) y la presentación (17 páginas); conserva fuera el DOCX, fuentes, figuras intermedias, plantilla y fotos originales. README e índice de evidencias enlazan los PDF. El informe local todavía muestra URL/commit pendientes y firmas vacías; debe actualizarse antes de publicarlo. |
| 0.9.8 | 2026-12-04 | Al preparar la nueva carpeta Git se detectó que `android/.gitignore` excluía los tres archivos del Gradle Wrapper. Se incluyen para compilar Android desde un clon limpio y se fijan finales de línea en `.gitattributes`. Se recuperan en la carpeta local `.env`, cuentas de prueba y entregables auxiliares desde el proyecto original; permanecen ignorados por Git salvo los PDF de entrega, aún pendientes de firmas y URL/commit. |
| 0.9.9 | 2026-12-04 | Confirma publicación de `main` en GitHub en `38de8c41429405c0583519da06b8aae3efcc0b88` y ambos PDF iniciales. Regenera el informe local con URL y commit del código; conserva 21 páginas mediante una redacción más breve en la sección de acceso. Verifica que las dos firmas siguen vacías. La revisión local del PDF aún requiere publicación, firmas y entrega en AVAC. |
| 0.9.10 | 2026-12-04 | Ajusta la documentación de entrega: las instrucciones operativas quedan solo en la copia local; README y SDD no las enlazan. Regenera el informe sin la declaración editorial de herramientas utilizadas. Sin cambios del sistema ni de sus evidencias técnicas. |
