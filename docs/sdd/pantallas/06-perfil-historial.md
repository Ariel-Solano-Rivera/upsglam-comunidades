# SDD de pantalla — Perfil, historial y configuración

| Campo | Valor |
|---|---|
| Widget | `ProfileScreen` |
| Archivo | `lib/screens/profile_screen.dart` |
| Función | Perfil, historial GPU, URL de API y cierre de sesión |
| Estado | Parcial: perfil/historial/API conectados; validación Supabase pendiente |

La URL del backend se valida y persiste con `SharedPreferences`; para un teléfono debe
usar la IP LAN del servidor, nunca `localhost`. `GET/PATCH /api/v1/me` y
`GET /api/v1/processing-requests` ya alimentan la pantalla. Cada historial muestra
original/resultado, filtro, estado, error y tiempo GPU cuando existe, y puede filtrarse
por estado. Falta validar
edición, sesión persistente y URLs firmadas en Android real.

Consultar o actualizar el historial también sincroniza trabajos no terminales con GPU,
por lo que un timeout móvil no deja el registro congelado en `queued`.

Una solicitud `failed` o `rejected` muestra reintento. `POST
/processing-requests/{id}/retry` conserva el registro anterior y crea un `requestId`
nuevo usando una copia privada del original.

> **Actualización 0.7.0 (2026-12-01), prevalece sobre lo anterior:** la foto de perfil se cambia o quita tocándola. Sin probar.

> **Actualización 0.8.0 (2026-12-02), prevalece sobre lo anterior:** el historial muestra el
> nombre del filtro y el estado en español, filtra por «En cola o en proceso», y cada
> tarjeta abre un detalle con original, resultado, métricas GPU (o «no disponibles» si el
> kernel no se lanzó), error y acciones «Guardar en galería» y «Reintentar». El reintento
> se ignora si ya hay uno en curso para esa solicitud. Validado por API: historial y
> métricas coinciden con Supabase (E2E F-04) y el reintento crea otro `requestId` (F-07).

> **Actualización 0.9.0 (2026-12-03):** en «Mis grupos», cada foto de grupo lleva debajo
> el nombre del grupo, en una línea y recortado con «…» si no cabe; el nombre completo sigue
> en el Tooltip. Sin compilar ni probar.
