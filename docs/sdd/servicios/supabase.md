# SDD de servicio — Supabase

La migración `202611260001_initial_schema.sql` crea perfiles, comunidades, membresías,
catálogo de filtros, solicitudes, métricas, posts, comentarios y likes, con FKs, checks,
índices y triggers. Auth crea el perfil. Storage usa buckets privados `originals`,
`results` y `avatars`, organizados por UUID del propietario.

La segunda migración añade vistas de directorio/conteos, función de visibilidad,
políticas reforzadas para contenido privado y el bucket `community-assets`. RLS permite
lectura social según visibilidad/membresía, mutaciones propias y moderación acotada.
Solicitudes y métricas son privadas. Likes y comentarios se añaden a
`supabase_realtime`. Estado: migraciones reproducibles escritas, pendientes de aplicar
y probar positiva/negativamente con dos usuarios en un proyecto Supabase real.

> **Actualización 0.9.0 (2026-12-03):** `202612030001_post_notifications.sql` añade el
> aviso `post` (trigger `posts_notify` sobre `posts`, un aviso por miembro activo salvo
> quien publica) y agrega `posts` a `supabase_realtime`. Escrita; falta aplicarla en el
> proyecto real y probarla.

Flutter admite la clave pública actual `sb_publishable_...` (la variable conserva el
nombre histórico `SUPABASE_ANON_KEY`). El backend admite `sb_secret_...` solo mediante
`apikey`; si se usa una clave legacy `service_role` JWT, también envía
`Authorization: Bearer`. Ninguna clave elevada se entrega a Flutter.
