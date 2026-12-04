# SDD de pantalla — Comunidades

| Campo | Valor |
|---|---|
| Widgets | `CommunitiesScreen`, `GroupDetailScreen` |
| Archivos | `lib/screens/communities_screen.dart`, `lib/screens/group_detail_screen.dart` |
| Función | Membresías, detalle, publicaciones y roles |
| Estado | Parcial: Flutter/backend/RLS conectados; integración externa pendiente |

Contratos conectados: listado/detalle, `POST /memberships`, `DELETE /memberships/me` y feed de
comunidad. Los roles son `owner`, `admin`, `member`; solo una membresía activa permite
publicar. El cliente nunca envía un rol para elevar privilegios. Pendiente: probar dos
usuarios, comunidad privada y moderación.

> **Actualización 0.7.0 (2026-12-01), prevalece sobre lo anterior:** muestra solo los grupos propios y permite dejarlos; agregar a alguien envía una invitación; foto y portada editables. Sin probar.

> **Actualización 0.9.0 (2026-12-03), prevalece sobre lo anterior:** en `GroupDetailScreen`
> la foto del grupo se pinta encima del borde inferior de la portada. Antes estaba en el
> sliver siguiente, desplazada con `Transform.translate`, y la barra fija la tapaba porque
> se pinta sobre el contenido que la sigue. Ahora la foto y los botones (conversación,
> administrar/unirme/dejar) forman parte del fondo de la `SliverAppBar`: portada de 190 px
> más una franja blanca de 50 px por la que sobresale la foto. Publicar una foto avisa a los
> demás miembros activos (aviso `post`, migración `202612030001`). Sin compilar ni probar.
