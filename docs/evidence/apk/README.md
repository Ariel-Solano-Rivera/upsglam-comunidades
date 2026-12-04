# EV-APK-01 y EV-RT-01 — Capturas de la APK

- Fecha: 2026-12-03, 15:56–16:03 (hora mostrada por el emulador).
- Dispositivo: emulador Android (`emulator-5554`) en el mismo equipo que el servidor, con la
  APK release 0.9.1 (`build/app/outputs/flutter-apk/app-release.apk`, firma debug).
- Servidor: `docker compose` (WebFlux y `gpu-service` en la RTX 3070) y el proyecto real de Supabase.
- Cuentas: dos cuentas de prueba `@upsglam.test`. Prueba A usó la APK; Prueba B actuó por la
  misma API con su propio token, como segunda sesión. Las capturas no muestran correos ni
  contraseñas.
- Formato: JPEG de 540×1200, reducidas desde la captura original de 1080×2400.

| Archivo | Muestra |
|---|---|
| `01_bienvenida.jpg` | Bienvenida con «UPSGlam» centrado arriba |
| `02_ingreso.jpg` | Formulario de ingreso con Supabase Auth |
| `03_elegir_foto.jpg` | Nueva publicación: galería o cámara |
| `04_editor_filtros.jpg` | Editor con la tira de filtros y miniaturas calculadas en la GPU |
| `05_vista_previa_ups_prisma.jpg` | Vista previa de UPS Prisma calculada en la GPU |
| `06_intensidad.jpg` | Ajuste de la intensidad (75) |
| `07_enviando.jpg` | Estado «Enviando la imagen…» |
| `08_en_cola_gpu.jpg` | Estado «En cola de la GPU…» |
| `09_compartir_metricas.jpg` | Original y resultado lado a lado; métricas de la solicitud `8e409467-b240-42b4-afaf-8ce2b51d5b28` (721×1080, bloque 16×16×1, grid 46×68×1, 800 768 hilos, 0,160 ms) |
| `10_feed.jpg` | Feed con la publicación, 0 me gusta |
| `11_realtime_like_comentario.jpg` | Like y comentario de Prueba B recibidos sin recargar (16:00:55) |
| `12_realtime_nueva_publicacion.jpg` | Publicación nueva de Prueba B (térmico) recibida sin recargar (16:01:17) |
| `13_notificaciones.jpg` | Avisos de foto nueva, comentario, like y uniones al grupo |
| `14_grupo.jpg` | Grupo con la foto sobre la portada y sus publicaciones |
| `15_publicacion.jpg` | Publicación abierta desde la cuadrícula |
| `16_comentarios.jpg` | Comentarios recibidos de la otra sesión |
| `17_perfil_mis_grupos.jpg` | Perfil con el nombre de cada grupo |
| `18_historial.jpg` | Historial de procesamiento con métricas |
| `19_detalle_trabajo.jpg` | Detalle del trabajo y «Guardar en galería» |

El guardado en la galería creó `/sdcard/Pictures/UPSGlam/UPSGlam-8e409467-b240-42b4-afaf-8ce2b51d5b28.png`
en el emulador.

Pendiente: repetir el recorrido en un teléfono físico distinto del servidor (EV-DEV-01).
