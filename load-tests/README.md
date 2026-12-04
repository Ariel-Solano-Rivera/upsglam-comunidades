# Pruebas de carga, estrés y recuperación (k6)

Herramienta: **k6 2.4.0** en Docker (`grafana/k6:2.4.0`); no hace falta instalarlo. El plan
usa los mismos endpoints que la app móvil y mide el **procesamiento completo**: desde el
envío de la imagen hasta descargar el PNG final. Una respuesta `202` (tarea aceptada) no
cuenta como procesamiento completado.

## Escenario fijo

| Elemento | Valor | Justificación |
|---|---|---|
| Imagen | `data/escenario-192.png`, 192×192 | Tamaño de miniatura/ícono: aísla el costo del sistema sin que la subida domine. |
| Filtro | `ups_prism`, intensidad 0.75 | Es el efecto institucional que se demuestra y recorre las dos regiones del kernel. |
| Usuarios | `carga1..4@upsglam.test` | Cuentas exclusivas; una sesión por cuenta en `setup()`. |
| Sondeo | cada 1 s | Misma cadencia que la app Flutter (`waitForResult`). |

Cada iteración:
1. `POST /api/v1/processing-requests`;
2. `GET /processing-requests/{id}` hasta un estado terminal;
3. descarga del PNG por la URL firmada de Storage;
4. verificación automática:
   - firma PNG;
   - **SHA-256 igual al resultado de referencia** que `setup()` obtiene sin carga y que el analizador valida píxel a píxel contra numpy;
   - `metrics.request_id` igual a la solicitud;
   - hilos iguales al producto de bloque y grid;
5. sonda de aislamiento: otra cuenta pide la misma solicitud y debe recibir 404.

## Corridas

| Corrida | Fases | Duración |
|---|---|---|
| `load_r1` | calentamiento 1 VU 30 s (excluido) → `load_1` 2 VU → `load_2` 4 VU → `load_3` 8 VU, 60 s cada una | ≈ 5,5 min |
| `stress` | calentamiento → escalones de 45 s con 8, 16, 24 y 32 VU | ≈ 4 min |
| `recovery` | `recovery` 2 VU 60 s → `repeat_load_2` 4 VU 60 s | ≈ 3 min |
| `load_r2` | repetición completa de `load_r1` para medir consistencia | ≈ 5,5 min |
| `stress_ext` | segunda etapa de estrés: 8 → 32 VU y escalones de 45 s con 48, 64, 96 y 128 VU | ≈ 5 min |
| `recovery_ext` | 2 VU y 4 VU después del estrés extendido | ≈ 3 min |

Condiciones de finalización del estrés, definidas antes de ejecutar: se detiene si el
20 % o más de las tareas del estrés fallan, o si su p95 supera 30 s (umbrales
`abortOnFail`, evaluados desde los 120 s de prueba para disponer de al menos ~65 s de
datos del estrés). Si no se cumplen, el límite documentado del entorno es 128 VU: el
generador k6 comparte CPU con el servidor y las cuentas de carga son cuatro.

Las corridas extendidas se añaden a una carpeta existente:

```powershell
powershell -ExecutionPolicy Bypass -File load-tests/run_load_tests.ps1 -Runs stress_ext,recovery_ext -OutDir load-tests/results/<fecha>
```

Para liberar Storage después (conserva filas y métricas): `python validation/cleanup_load_storage.py`.

## Ejecución

Requisitos: servicios arriba (`docker compose up -d`), cuentas creadas
(`python validation/create_test_users.py`) e imagen `upsglam/validation:1.0.0`.

```powershell
powershell -ExecutionPolicy Bypass -File load-tests/run_load_tests.ps1
```

El script registra el hardware, ejecuta las cuatro corridas, guarda los logs del servicio y
llama a `analyze_results.py`. Para una prueba corta de 20 s: `-Runs smoke`.

## Resultados (`results/<fecha>/`)

| Archivo | Contenido |
|---|---|
| `RESULTADOS.md` | Tablas y gráficas generadas, sin interpretación manual |
| `<corrida>/summary.json` | Exportación JSON de k6 con submétricas por fase |
| `phases.csv` | Por fase/escalón: ventana, completados, errores, rechazos, mediana, p95, completados/s, tiempos GPU |
| `http_operations.csv` | Métricas HTTP por operación (crear, sondear, descargar, sonda), separadas del procesamiento |
| `tasks.csv` | Cada tarea completada unida por `requestId` con el log GPU y `gpu_metrics` |
| `failures.csv`, `comparison.csv` | Errores por código; repetición y recuperación frente al inicio |
| `gpu_kernel_log.txt` | Líneas `kernel.completed`/`job.rejected` del servicio GPU |
| `charts/*.png` | Latencia, completados/s, errores, descomposición del tiempo y línea de tiempo |
| `raw/` | CSV crudos de k6 y logs completos; **no se versionan** porque contienen URLs firmadas |

Estadísticas: los completados son tareas con PNG válido e idéntico a la referencia. Un
error es una tarea que terminó `failed`, agotó el sondeo o produjo un resultado distinto.
Un rechazo es un `QUEUE_FULL` (cola GPU llena). Las fases de estrés se separan por el
número de VU activos al completar cada tarea.
