# Contratos REST

## Convenciones

- API pública: `http(s)://HOST:8080/api/v1`.
- Todas las rutas públicas requieren `Authorization: Bearer <JWT Supabase>`, salvo
  `/previews` cuando `GUEST_PREVIEW_ENABLED=true` (solo desarrollo).
- `userId` nunca se acepta del cliente; se deriva de `sub` (`CurrentUser.id`). Un JWT sin
  `sub` UUID recibe 401 `AUTH_REQUIRED`, no 500.
- El JWT se valida con las claves JWKS del emisor (`SUPABASE_JWT_ISSUER`, ES256): firma,
  emisor, expiración y audiencia `authenticated` (`SUPABASE_JWT_AUDIENCE`).
- `X-Request-Id` opcional debe ser UUID; el backend siempre devuelve uno válido.
- Fechas: ISO-8601 UTC. Identificadores: UUID.
- JSON usa camelCase en DTO Java y snake_case en filas sociales provenientes de
  PostgreSQL.

Error común:

```json
{
  "timestamp": "2026-11-30T12:00:00Z",
  "status": 422,
  "code": "INVALID_FILTER_PARAMETERS",
  "message": "Mensaje seguro para el usuario.",
  "requestId": "uuid",
  "details": {}
}
```

## Perfil

### `GET /me`

Devuelve `id`, `username`, `display_name`, `bio`, `avatar_path`, `avatar_url` firmada y
timestamps.

### `PATCH /me`

```json
{"displayName":"Ana UPS","username":"ana.ups","bio":"Texto opcional"}
```

Cada campo es opcional; nombre 2..80, username `[a-z0-9._]{3,30}` y bio hasta 300.

## Comunidades

### `GET /communities?search=texto`

Lista comunidades públicas y privadas donde existe membresía activa. Incluye
`members_count`, `posts_count`, `is_joined`, `cover_url` y `avatar_url`. Máximo 100.

### `GET /communities/{id}`

Mismo objeto. Una comunidad privada ajena responde 404 para no revelar existencia.

Ambas incluyen `my_role` (`owner`, `admin`, `member` o `null`).

### `POST /communities`

```json
{"name":"Robótica","description":"","category":"Tecnología","visibility":"public"}
```

Solo `name` (3..100) es obligatorio. 201 con el grupo; no hay aprobación y quien lo crea es
owner. Categorías: Tecnología, Deportes, Salud, Arte, Gaming, Impacto y General.

### `PATCH /communities/{id}` y `DELETE /communities/{id}`

Editar: owner/admin. Eliminar: solo owner; borra también sus publicaciones. 204.

### Miembros

- `GET /communities/{id}/members`: hasta 200 con `user_id`, `role`, nombre y avatar.
- `POST /communities/{id}/members` `{"userId":"uuid"}`: owner/admin, 201. Crea una invitación
  `pending`; la persona entra al aceptar. El listado incluye `status` y, para owner/admin, las pendientes.
- `PATCH /communities/{id}/members/{userId}` `{"role":"admin|member"}`: solo owner.
- `DELETE /communities/{id}/members/{userId}`: owner/admin; solo el owner quita a un admin.
  También cancela una invitación.

### Invitaciones

- `GET /invitations`: grupo, foto e invitante de cada invitación propia sin responder.
- `POST /invitations/{communityId}/accept` y `DELETE /invitations/{communityId}`: 204.

### Fotos

Multipart con `file` (JPEG, PNG o WEBP, máximo 5 MiB). `POST` reemplaza y `DELETE` quita; devuelven
el objeto actualizado con su URL firmada.

- `/me/avatar`: foto propia.
- `/communities/{id}/avatar` y `/communities/{id}/cover`: owner/admin.

### `POST /communities/{id}/memberships`

Une a un grupo público; 201. Si ya era miembro conserva su rol. Un grupo privado responde 404.

### `DELETE /communities/{id}/memberships/me`

204. Un owner recibe 409 `OWNER_CANNOT_LEAVE`.

### Mensajes del grupo

- `GET /communities/{id}/messages`: hasta 100, del más reciente al más antiguo.
- `POST /communities/{id}/messages` `{"body":"1..1000"}`: 201. Ambos exigen membresía activa.

### `GET /communities/{id}/posts`

Hasta 50 posts cronológicos si el usuario puede ver la comunidad.

## Personas

- `GET /users?search=texto`: mínimo 2 caracteres, máximo 30. Nunca devuelve correos.
- `GET /users/{id}`, `GET /users/{id}/posts`.
- `GET /users/{id}/stats`: `followers_count`, `following_count`, `is_following`.
- `POST|DELETE /users/{id}/follow`: 204, idempotente.

## Notificaciones y conversaciones

Requieren las migraciones `202612010001` y `202612010002`; sin ellas responden 503 `MIGRATION_REQUIRED`.

- `GET /notifications`: hasta 100 con `kind` (`like`, `comment`, `follow`, `member_joined`,
  `member_added`, `post`), actor, grupo, `read_at` y `created_at`. `post` (migración
  `202612030001`) avisa a cada miembro activo que alguien publicó una foto en su grupo;
  trae `post_id` y `community_id`.
- `POST /notifications/read`, `POST /notifications/{id}/read`: marcar como vistas, 204.
- `DELETE /notifications`, `DELETE /notifications/{id}`: eliminar, 204.
- `GET /conversations`: grupos propios con `last_body`, `last_author`, `unread_count`.
- `POST /conversations/read`, `POST /conversations/{communityId}/read`: 204.
- `DELETE /conversations`, `DELETE /conversations/{communityId}`: vacía solo para quien lo pide.

## Feed y publicaciones

### `GET /feed`

Hasta 50 posts de los grupos propios. Campos principales: `id`, `author_id`, `community_id`,
`processing_request_id`, `caption`, `published_at`, `result_path`, `image_url`,
`filter_code`, autor/comunidad, `likes_count`, `comments_count` e `is_liked`.

### `POST /posts`

```json
{
  "communityId":"uuid",
  "processingRequestId":"uuid",
  "caption":"Hasta 1000 caracteres"
}
```

Requiere resultado `succeeded` propio y membresía activa. Devuelve 201.

### `PATCH /posts/{id}`

`{"caption":"Nuevo texto"}`. Solo autor. Devuelve la fila actualizada.

### `DELETE /posts/{id}`

Autor, o owner/admin del grupo; 204. Conserva procesamiento e imágenes del historial.

### Likes

- `POST /posts/{id}/likes`: idempotente, 201.
- `DELETE /posts/{id}/likes/me`: 204.

Ambas operaciones respetan visibilidad; el evento se publica por Supabase Realtime.

### Comentarios

- `GET /posts/{id}/comments`: hasta 100 en orden ascendente.
- `POST /posts/{id}/comments`: `{"body":"1..1000 caracteres"}`, 201.
- `DELETE /comments/{id}`: autor u owner/admin de comunidad, 204.

## Procesamiento

### `GET /filters`

Devuelve siete definiciones (los seis filtros exigidos y `valdok`, adicional) con `code`,
`name`, `kind`, `description` y `parameterSchema`:

| Código | Tipo | Parámetros |
|---|---|---|
| `mean` | convolution | `radius`: entero 1 o 2 (no se aceptan 1.5, `true` ni `"1"`) |
| `sharpen` | convolution | `intensity`: 0..2 |
| `laplacian` | convolution | `intensity`: 0..2 |
| `thermal` | transformation | `intensity`: 0..1 |
| `duotone` | transformation | `intensity`: 0..1; `lowColor`, `highColor`: `#RRGGBB` |
| `ups_prism` | composition | `intensity`: 0..1 (0.75 por defecto) |
| `valdok` | composition | `intensity`: 0..1; requiere un rostro visible |

### `POST /processing-requests`

`multipart/form-data`:

| Parte | Tipo | Regla |
|---|---|---|
| `file` | archivo | firma JPEG/PNG/WEBP, ≤10 MiB; GPU valida ≤4096×4096 |
| `filter` | texto | `mean`, `sharpen`, `laplacian`, `thermal`, `duotone`, `ups_prism`, `valdok` |
| `parameters` | JSON texto | solo parámetros del catálogo |

Responde 202:

```json
{
  "requestId":"uuid",
  "status":"queued",
  "filter":"ups_prism",
  "parameters":{"intensity":0.75},
  "originalUrl":"https://...firmada...",
  "resultUrl":null,
  "metrics":null,
  "errorCode":null,
  "errorMessage":null,
  "createdAt":"..."
}
```

### `GET /processing-requests/{id}`

Solo propietario (otro usuario recibe 404). Sincroniza `accepted/queued/processing` con
GPU. En `succeeded`, `resultUrl` y `metrics` están presentes:

```json
"metrics": {"request_id":"uuid","filter_code":"ups_prism","width":192,"height":192,
  "block_x":16,"block_y":16,"block_z":1,"grid_x":12,"grid_y":12,"grid_z":1,
  "threads_launched":36864,"gpu_time_ms":1.29}
```

En `failed/rejected`, `errorCode`/`errorMessage` están presentes; `metrics` es `null` si el
kernel no se lanzó, y conserva valores reales si el fallo ocurrió después del kernel.

### `GET /processing-requests`

Últimas 50 solicitudes propias con URLs firmadas y métricas persistidas.

### `POST /processing-requests/{id}/retry`

Solo `failed/rejected`. Descarga el original privado y crea una solicitud nueva; 202 con
otro `requestId`. La anterior no cambia.

## Códigos principales

| Código | HTTP típico | Significado |
|---|---:|---|
| `AUTH_REQUIRED` | 401 | JWT/token interno ausente o inválido |
| `FORBIDDEN` | 403 | usuario autenticado sin permiso |
| `RESOURCE_NOT_FOUND` | 404 | recurso inexistente o deliberadamente oculto |
| `INVALID_REQUEST` | 422 | JSON/DTO/multipart inválido |
| `INVALID_FILE` | 422 | firma o contenido no permitido |
| `IMAGE_TOO_LARGE` | 413/422 | bytes o dimensiones excedidos |
| `INVALID_FILTER` | 422 | código desconocido |
| `INVALID_FILTER_PARAMETERS` | 422 | tipo/rango/campo inválido |
| `QUEUE_FULL` | 429 | capacidad GPU agotada; la solicitud queda `rejected` |
| `NO_FACE_DETECTED` | 422 / trabajo `failed` | `valdok` sin rostros; no se lanza kernel |
| `FACE_MODEL_UNAVAILABLE` | trabajo `failed` | falta el modelo YOLOv8-face |
| `GPU_EXECUTION_FAILED` | 502 / trabajo `failed` | error CUDA durante la ejecución |
| `GPU_SERVICE_ERROR` | trabajo `failed` | no se pudo despachar al servicio GPU |
| `PROCESSING_NOT_READY` | 409 | publicar una solicitud que aún no termina con éxito |
| `PROCESSING_TIMEOUT` | 504 | la vista previa superó su tiempo de espera |
| `OWNER_CANNOT_LEAVE` / `OWNER_IS_FIXED` | 409 | el dueño no sale ni cambia de rol |
| `MIGRATION_REQUIRED` | 503 | falta aplicar una migración (invitaciones/conversaciones) |
| `CONFLICT` | 409 | recurso duplicado (slug, `requestId`) |
| `GPU_UNAVAILABLE` | 503 | CUDA/contexto no disponible |
| `GPU_JOB_NOT_FOUND` | respuesta de trabajo fallida | reinicio/pérdida del trabajo temporal |
| `RETRY_NOT_ALLOWED` | 409 | estado no reintentable |
| `UPSTREAM_UNAVAILABLE` | 502 | dependencia inaccesible |
| `SUPABASE_ERROR` | según Supabase | operación externa rechazada |
| `INTERNAL_ERROR` | 500 | error inesperado sin detalle sensible |

## API interna GPU

Base Docker: `http://gpu-service:8000`; requiere `X-Internal-Token` salvo `/health`.

- `GET /health`: proceso activo.
- `GET /ready`: GPU/contexto/cola; 503 si no está listo.
- `POST /v1/jobs`: multipart con `requestId`, `userId`, `filter`, `parameters`, `image`;
  202. Errores: 401, 422 (`INVALID_IDENTIFIER`, `INVALID_FILE`, `IMAGE_TOO_LARGE`,
  `INVALID_FILTER`, `INVALID_FILTER_PARAMETERS`), 409 `CONFLICT` (requestId repetido),
  429 `QUEUE_FULL`, 503 `GPU_UNAVAILABLE`, 507 `STORAGE_UNAVAILABLE`.
- `GET /v1/jobs/{requestId}`: estado, `metrics`, error y marcas `created_at`,
  `started_at`, `finished_at` del servicio GPU.
- `GET /v1/jobs/{requestId}/result`: PNG solo en `succeeded` (409 `RESULT_NOT_READY`).
- `DELETE /v1/jobs/{requestId}`: descarta un trabajo terminado y su carpeta; 409 si sigue
  en cola o en ejecución; 404 si no existe.

El puerto 8000 del host está ligado a `127.0.0.1`; los dispositivos móviles no deben
consumir esta API interna.

## Vista previa

### `POST /previews`

Multipart con `file`, `filter` y `parameters` (JSON opcional), igual que
`/processing-requests`. Espera al kernel y responde `200 image/png`. No escribe en
Supabase: no crea historial, archivos ni métricas persistidas, y el temporal GPU se borra.

Encabezados: `X-Gpu-Request-Id`, `X-Gpu-Time-Ms` (evento CUDA), `X-Gpu-Threads` y
`X-Image-Size`. Errores: 401 `AUTH_REQUIRED` (sin JWT y `GUEST_PREVIEW_ENABLED=false`),
413 `IMAGE_TOO_LARGE`, 422 `NO_FACE_DETECTED` (solo `valdok`), 422 `INVALID_FILE`/`INVALID_FILTER`/`INVALID_FILTER_PARAMETERS`,
429 `QUEUE_FULL`, 502 `GPU_EXECUTION_FAILED`, 503 `GPU_UNAVAILABLE`, 504 `PROCESSING_TIMEOUT`.
