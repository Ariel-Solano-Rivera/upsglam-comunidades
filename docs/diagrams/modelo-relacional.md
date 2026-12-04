# Modelo relacional

Estado: corresponde a las siete migraciones de `supabase/migrations/` (2026-12-03). Las
contraseñas y credenciales viven solo en `auth.users` (Supabase Auth); `profiles` se crea
por trigger al registrarse cada usuario.

```mermaid
erDiagram
  AUTH_USERS ||--|| PROFILES : "trigger on_auth_user_created"
  PROFILES ||--o{ COMMUNITIES : "posee (owner_id)"
  PROFILES ||--o{ COMMUNITY_MEMBERS : "integra"
  COMMUNITIES ||--o{ COMMUNITY_MEMBERS : "tiene"
  PROFILES |o--o{ COMMUNITY_MEMBERS : "invita (invited_by)"
  PROFILES ||--o{ PROCESSING_REQUESTS : "solicita"
  FILTERS ||--o{ PROCESSING_REQUESTS : "aplica"
  FILTERS ||--o{ GPU_METRICS : "filter_code"
  PROCESSING_REQUESTS ||--o| GPU_METRICS : "mide (1:1)"
  PROCESSING_REQUESTS ||--o| POSTS : "publica (único)"
  PROFILES ||--o{ POSTS : "crea"
  COMMUNITIES ||--o{ POSTS : "contiene"
  POSTS ||--o{ COMMENTS : "recibe"
  PROFILES ||--o{ COMMENTS : "escribe"
  POSTS ||--o{ LIKES : "recibe"
  PROFILES ||--o{ LIKES : "otorga"
  PROFILES ||--o{ FOLLOWS : "sigue / es seguido"
  PROFILES ||--o{ NOTIFICATIONS : "recibe / provoca"
  COMMUNITIES ||--o{ COMMUNITY_MESSAGES : "conversación"
  PROFILES ||--o{ COMMUNITY_MESSAGES : "escribe"

  PROFILES {
    uuid id PK "FK auth.users"
    text username UK "^[a-z0-9._]{3,30}$"
    text display_name "2..80"
    text bio "<=300"
    text avatar_path "bucket avatars; solo WebFlux"
  }
  COMMUNITIES {
    uuid id PK
    text slug UK
    text name "3..100"
    text category
    text visibility "public | private"
    uuid owner_id FK
    text avatar_path
    text cover_path
  }
  COMMUNITY_MEMBERS {
    uuid community_id PK,FK
    uuid user_id PK,FK
    text role "owner | admin | member"
    text status "pending | active | blocked"
    uuid invited_by FK
    timestamptz chat_read_at
    timestamptz chat_cleared_at
  }
  FILTERS {
    text code PK "mean, sharpen, laplacian, thermal, duotone, ups_prism, valdok"
    text kind "convolution | transformation | composition"
    jsonb parameter_schema
    int version
    bool enabled
  }
  PROCESSING_REQUESTS {
    uuid id PK "requestId"
    uuid user_id FK
    text filter_code FK
    text original_path "originals/{user}/{request}/original.ext"
    text result_path "results/{user}/{request}/result.png"
    jsonb parameters
    text status "accepted|queued|processing|succeeded|failed|rejected"
    text error_code
    timestamptz created_at
    timestamptz started_at
    timestamptz completed_at
  }
  GPU_METRICS {
    uuid request_id PK,FK
    text filter_code FK
    int width
    int height
    int block_x
    int block_y
    int block_z
    int grid_x
    int grid_y
    int grid_z
    bigint threads_launched "= producto de las seis dimensiones"
    float gpu_time_ms "eventos CUDA, solo kernel"
  }
  POSTS {
    uuid id PK
    uuid author_id FK
    uuid community_id FK
    uuid processing_request_id FK,UK
    text caption "<=1000"
    timestamptz published_at
  }
  COMMENTS {
    uuid id PK
    uuid post_id FK
    uuid author_id FK
    text body "1..1000"
  }
  LIKES {
    uuid post_id PK,FK
    uuid user_id PK,FK
  }
  FOLLOWS {
    uuid follower_id PK,FK
    uuid followed_id PK,FK
  }
  NOTIFICATIONS {
    uuid id PK
    uuid user_id FK
    uuid actor_id FK
    text kind
    uuid post_id FK
    uuid community_id FK
    timestamptz read_at
  }
  COMMUNITY_MESSAGES {
    uuid id PK
    uuid community_id FK
    uuid author_id FK
    text body "1..1000"
  }
```

## Claves, restricciones e integridad

- Identificadores UUID salvo `filters.code`. PK compuestas: `community_members
  (community_id,user_id)` (membresía única), `likes (post_id,user_id)` (un like por
  usuario y publicación) y `follows (follower_id,followed_id)` (sin seguirse a sí mismo).
- `gpu_metrics.request_id` es PK y FK: relación 1:1 opcional con la solicitud. No existe
  fila si el kernel nunca se lanzó. `check (threads_launched = block_x·block_y·block_z·
  grid_x·grid_y·grid_z)` impide guardar hilos mal calculados.
- `processing_requests`: `status='succeeded'` exige `result_path` y `completed_at`;
  `failed`/`rejected` exigen `error_code`.
- `posts.processing_request_id` es único y un trigger solo acepta una solicitud exitosa
  del mismo autor con membresía activa en la comunidad.
- Índices: `posts(community_id, published_at desc)`, `posts(author_id, published_at
  desc)`, `comments(post_id, created_at)`, `processing_requests(user_id, created_at
  desc)`, `processing_requests(status, created_at)`, `community_members(user_id, status)`.
- Vistas `security_invoker`: `post_feed`, `community_directory`, `profile_stats`,
  `conversation_inbox`.

## Permisos

- RLS activado en las 12 tablas. Los clientes (`authenticated`) solo leen lo permitido;
  las escrituras pasan por WebFlux con `service_role`, que repite la autorización de
  propietario, membresía y rol.
- `202612010002_invitations.sql` retira el `INSERT` directo en `community_members`.
- `202612020001_protect_asset_paths.sql` retira el `UPDATE` directo en `profiles` y
  `communities`: las rutas de Storage solo las escribe WebFlux, después de subir el
  archivo a la carpeta del propio recurso.
- Storage: buckets privados `originals`, `results`, `avatars` y `community-assets` con
  políticas por carpeta de propietario; el acceso se entrega con URLs firmadas de 1 hora.
- Realtime publica `likes`, `comments`, `notifications`, `community_messages` y
  `community_members`; `202612030001_post_notifications.sql` agrega `posts`.
- `202612030001_post_notifications.sql` añade el tipo de aviso `post` y el trigger
  `posts_notify`: cada publicación nueva avisa a los miembros activos del grupo, salvo a
  quien publica.
