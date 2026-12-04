# Validación funcional automatizada

Herramientas que prueban la solución integrada por la misma API que usa la APK: Supabase
Auth real, Spring WebFlux, Supabase PostgreSQL/Storage y PyCUDA en la GPU. No forman parte
del despliegue; se ejecutan en la imagen `upsglam/validation:1.0.0` (Python 3.12, numpy,
Pillow y matplotlib fijados en `requirements.txt`).

## Requisitos

1. `.env` completo (incluye `SUPABASE_SERVICE_ROLE_KEY`, solo se usa en el equipo local).
2. Migraciones aplicadas y `docker compose up --build -d` con el backend en el puerto 8080.

## 1. Cuentas de prueba

```powershell
python validation/create_test_users.py
```

Crea o actualiza `prueba.a@upsglam.test`, `prueba.b@upsglam.test` y
`carga1..4@upsglam.test` mediante la API admin de Supabase, con correo confirmado y
contraseñas aleatorias. Las credenciales quedan solo en `load-tests/.users.local.json`,
ignorado por Git. Solo usa la biblioteca estándar de Python.

## 2. Validación extremo a extremo

```powershell
docker build -f validation/Dockerfile -t upsglam/validation:1.0.0 .
docker run --rm -v "${PWD}:/work" -e BASE_URL=http://host.docker.internal:8080 `
  upsglam/validation:1.0.0 python validation/e2e_validation.py
```

Genera `docs/evidence/e2e/REPORTE.md` (entrada, pasos, esperado, obtenido, evidencia),
`report.json` y miniaturas de los resultados. Casos:

| ID | Qué comprueba |
|---|---|
| F-00 | Sesión Supabase, `/me` propio y 401 sin JWT o con JWT falso |
| F-01 | Seis filtros con una entrada pequeña conocida, comparada antes del recorte con `gpu-service/tests/reference.py` |
| F-02 | Seis filtros sobre una imagen representativa 1024×1024 |
| F-03 | Región afectada y regla de mezcla del efecto UPS |
| F-04 | Historial del usuario y filas `processing_requests`/`gpu_metrics` en Supabase |
| F-05 | Archivo no imagen, 11 MiB, 5000×8 px, filtro desconocido y parámetros inválidos |
| F-06 | Continuidad del servicio después de las entradas inválidas |
| F-07 | Fallo provocado (Valdok sin rostro), métricas `null`, reintento con nuevo `requestId` y recuperación |
| F-08 | Dos usuarios con seis solicitudes simultáneas: cada uno recibe su resultado; lectura cruzada 404 |
| F-09 | Publicación en una comunidad y consulta del feed por otro usuario |
| F-10 | Likes únicos y comentarios entre dos sesiones |
| F-11 | Permisos de propietario sobre posts, comentarios y solicitudes |
| F-12 | Storage y RLS consultados directamente con el JWT de otro usuario |
| F-13 | Eliminación de la publicación propia |

La actualización en tiempo real (Realtime) se valida en la APK con dos teléfonos o un
teléfono y el emulador; este script verifica los datos que Realtime propaga.

## 3. Correlación con los logs

```powershell
docker compose logs --no-color gpu-service | Select-String "kernel.completed"
```

Cada línea contiene `requestId`, tamaño, bloque, grid, hilos y `gpuTimeMs`; los mismos
valores aparecen en la respuesta de la API y en la tabla `gpu_metrics`.
