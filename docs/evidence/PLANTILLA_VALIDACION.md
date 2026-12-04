# Plantilla de evidencia funcional

Duplique esta tabla por caso. No incluya JWT, contraseñas, claves ni datos personales.

| Campo | Registro |
|---|---|
| ID del caso | `VF-XX` |
| Fecha y responsable | `[COMPLETAR]` |
| Versión/commit | `[COMPLETAR]` |
| Equipo | SO, CPU, RAM, GPU, driver, Docker, red |
| Entrada | Archivo, bytes, resolución, filtro y parámetros |
| Usuario/sesión | Alias no sensible A/B |
| Pasos | `[COMPLETAR]` |
| Resultado esperado | `[COMPLETAR ANTES DE EJECUTAR]` |
| Resultado obtenido | `[COMPLETAR DESPUÉS DE EJECUTAR]` |
| Estado | Pendiente / Aprobado / Fallido |
| `requestId` | `[COMPLETAR]` |
| Métricas | bloque, grid, hilos, `gpu_time_ms`, tiempo completo |
| Evidencia | rutas de capturas, logs, PNG, CSV/JSON |
| Observaciones | hechos, hipótesis y limitaciones separadas |

## Casos exigidos

| ID | Caso | Esperado resumido |
|---|---|---|
| VF-01..06 | Un caso conocido por cada filtro | PNG correcto y métrica CUDA correlacionada |
| VF-07 | UPS Prisma | franjas/regla de mezcla verificables en píxeles |
| VF-08 | Flujo APK completo | sesión→proceso→guardado→post→feed |
| VF-09 | Dos usuarios simultáneos | sin intercambio de originales/resultados |
| VF-10 | Archivo inválido | `INVALID_FILE`; siguiente solicitud válida funciona |
| VF-11 | Tamaño/resolución excedidos | rechazo claro sin métrica inventada |
| VF-12 | Filtro/parámetro inválido | 422 y código específico |
| VF-13 | Propiedad y privacidad | usuario ajeno no modifica ni descarga |
| VF-14 | Realtime | like/comentario visible en segunda sesión |
| VF-15 | Historial | imágenes, filtro, estado y métricas coherentes |
| VF-16 | Reintento | nuevo `requestId`, anterior intacto, recuperación válida |
