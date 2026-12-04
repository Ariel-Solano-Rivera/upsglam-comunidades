# SDD de pantalla — Crear, filtrar y compartir

| Campo | Valor |
|---|---|
| Widgets | `CreateScreen`, `FilterScreen`, `ShareScreen` |
| Archivos | `lib/screens/create_screen.dart`, `filter_screen.dart`, `share_screen.dart`, `lib/core/filter_editor.dart`, `photo_filters.dart` |
| Función | Elegir foto, aplicar un filtro GPU, ajustar intensidad, publicar y guardar |
| Estado | Verificado en emulador como invitado; sesión Supabase pendiente |

1. **Crear**: pantalla completa abierta desde la barra inferior. Galería o cámara, hasta
   10 MB; la foto se reduce a 1080 px por lado para que la vista previa y el resultado
   definitivo tengan la misma resolución.
2. **Filtros**: foto arriba y tira inferior con Normal, los seis filtros y Valdok (que muestra "Sin rostro" si
   la foto no tiene caras; los demás siguen disponibles). Cada miniatura es
   un resultado real de `POST /previews`. Tocar un filtro pide la vista previa grande; un
   segundo toque abre la intensidad (media es discreta: radio 1 o 2). Mantener pulsada la
   foto muestra el original. Las combinaciones ya calculadas se reutilizan y las respuestas
   atrasadas se descartan.
3. **Siguiente**: con sesión crea el trabajo persistido (`POST /processing-requests`) y
   espera su estado terminal; repetir el mismo filtro reutiliza ese trabajo. Como invitado
   continúa con la vista previa. Requiere un filtro: cada post referencia un procesamiento.
4. **Compartir**: descripción, métricas medidas, guardado y comunidad. Con sesión permite
   unirse a una comunidad ahí mismo y llama `POST /posts`; como invitado guarda el post en
   `DemoPosts` (memoria, rotulado "solo en este teléfono"). Al terminar vuelve al feed.

Si la GPU no responde se muestra el error con Reintentar, las miniaturas quedan atenuadas y
se conserva la foto original: nunca se imita el filtro en el teléfono.

Pruebas: `test/filter_editor_test.dart`. Pendiente: flujo con sesión real, captura con
cámara y dispositivo físico.

> **Actualización 0.6.0 (2026-12-01), prevalece sobre lo anterior:** no existe modo demostración.
> El invitado es una cuenta anónima real de Supabase y usa las mismas operaciones que cualquiera.

> **Actualización 0.8.0 (2026-12-02), prevalece sobre lo anterior:** no hay modo invitado
> ni `DemoPosts`. Al pulsar Siguiente la foto muestra el estado real que devuelve el
> sondeo: «Enviando la imagen», «En cola de la GPU», «Ejecutando en la GPU». Compartir
> muestra el original y el resultado persistido lado a lado (con la vista previa mientras
> carga), las métricas completas (tamaño, bloque, grid, hilos, tiempo de kernel y
> `requestId`) y un botón que descarga el PNG por su URL firmada y lo guarda en la galería
> (paquete `gal`, álbum UPSGlam), bloqueado mientras guarda. El duotono permite elegir una
> de cinco paletas al ajustar la intensidad. Pruebas: 16 en `flutter test`; flujo validado
> por API (E2E F-01..F-09). Pendiente: recorrido en teléfono físico.
