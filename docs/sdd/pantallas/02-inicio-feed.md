# SDD de pantalla — Shell, inicio y feed

| Campo | Valor |
|---|---|
| Widgets | `AppShell`, `HomeScreen` |
| Archivos | `lib/screens/app_shell.dart`, `lib/screens/home_screen.dart` |
| Función | Navegación inferior y feed cronológico |
| Estado | Implementado: API y Realtime verificados en la APK del emulador (2026-12-03) |

`AppShell` conserva cuatro secciones mediante `IndexedStack` (Crear se abre a pantalla completa) y muestra un aviso cuando
la app carece de configuración Supabase. `HomeScreen` consume `GET /api/v1/feed`,
`POST/DELETE /posts/{id}/likes` y comentarios, y se suscribe por Realtime a `likes` y
`comments` para recargar conteos. Sin configuración conserva datos etiquetados de demo.
El backend devuelve si el usuario actual dio like, URLs firmadas y autor. El menú de
una publicación propia permite editar la descripción o eliminarla; una publicación
ajena no muestra esas acciones.
La hoja de comentarios mantiene un canal Realtime filtrado por `post_id`, por lo que
inserciones/eliminaciones de otra sesión recargan el contenido abierto.

Tras publicar, `feedRevision` selecciona Inicio y recarga el feed. Las imágenes que la red no
entrega usan un sustituto institucional en lugar de un ícono roto.

Estados exigidos al completar: carga, feed vacío, datos, error/reintento y actualización
en tiempo real. Falta validar dos sesiones reales; actividad y mensajes siguen siendo
demostrativos porque no forman parte central de la guía.

> **Actualización 0.6.0 (2026-12-01), prevalece sobre lo anterior:** no existe modo demostración.
> El invitado es una cuenta anónima real de Supabase y usa las mismas operaciones que cualquiera.
> Notificaciones y conversaciones son reales y ocupan el lugar del avatar junto al saludo.

> **Actualización 0.7.0 (2026-12-01), prevalece sobre lo anterior:** sin barra de marca, historias ni emojis; solo publicaciones de los grupos propios. Sin probar.

> **Actualización 0.8.0 (2026-12-02), prevalece sobre lo anterior:** no hay modo invitado.
> El envío de comentarios se bloquea mientras uno está en curso (sin duplicados por doble
> toque). Feed, likes únicos y comentarios entre dos usuarios validados por API (E2E
> F-09/F-10); la actualización Realtime se demuestra con dos sesiones en la APK.

> **Actualización 0.9.2 (2026-12-03), prevalece sobre lo anterior:** Realtime verificado en la
> APK release del emulador con una segunda sesión actuando por la API: el like y el comentario
> llegaron sin recargar al feed y a la publicación abierta (16:00:55), y la publicación nueva
> de la otra sesión apareció con su aviso `post` (16:01:17). Capturas 10–16 en
> `docs/evidence/apk/`. En ese recorrido, la publicación abierta quedó un instante sin foto al
> refrescarse, porque cada consulta trae otra URL firmada; `RemoteImage` ahora usa
> `gaplessPlayback` y conserva la foto anterior hasta que llega la nueva. Ese ajuste está sin
> compilar ni probar.

> **Actualización 0.9.1 (2026-12-03):** la parte superior muestra «UPSGlam» a la izquierda
> (`Wordmark` de 26 px) y los accesos a notificaciones y conversaciones a la derecha, como
> el feed de Instagram. APK release reconstruida e instalada en el emulador; sin recorrer.

> **Actualización 0.9.0 (2026-12-03), prevalece sobre lo anterior:** la parte superior del
> inicio solo tiene los accesos a notificaciones y conversaciones; se retiraron el saludo
> («Hola» y el nombre), la fecha y cualquier marca. `HomeScreen` ya no consulta `/me`. Un
> canal Realtime escucha `likes` y `comments`, y otro aparte escucha `posts`. Este último
> requiere la migración `202612030001`; va separado porque Supabase rechaza el canal
> entero si una de sus tablas no está publicada, y así no se pierden los likes. Cada
> ráfaga de eventos se agrupa en una sola recarga de grupos y feed a los 300 ms. `PostScreen`, la publicación abierta desde una cuadrícula de perfil o grupo,
> ahora también escucha `likes` y `comments`: descarta los eventos de otras publicaciones
> (Supabase no filtra los borrados por columna) y vuelve a leer la publicación con
> `GET /communities/{id}/posts`. Sin compilar ni probar entre dos sesiones.
