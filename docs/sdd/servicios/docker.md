# SDD de servicio — Docker

Compose crea una red interna, volumen de trabajos y dos servicios. El backend solo usa
el nombre DNS `gpu-service`; Supabase sigue externo. GPU usa exactamente
`nvidia/cuda:13.2.0-devel-ubuntu24.04`, `gpus: all`, capacidades `compute,utility`,
usuario 65532 y caché PyCUDA escribible en `/tmp/pycuda`. Readiness compila los kernels
y verifica contexto; health solo indica proceso activo.

El puerto GPU se publica únicamente en `127.0.0.1` para diagnóstico local; no queda
disponible para teléfonos o equipos de la LAN. El backend sí publica 8080 para la app y
accede a GPU por la red interna. La documentación OpenAPI del servicio interno está
deshabilitada; `/ready` y `/v1/jobs/**` requieren el token interno.

Entorno comprobado el 2026-11-26: Windows/Docker Desktop 28.5.1, 24 CPU asignadas,
15,5 GiB RAM, RTX 3070 8 GiB, driver 596.36, compute capability 8.6 y CUDA 13.2 dentro
del contenedor. No se documenta esto como prueba de cada kernel; la evidencia por
solicitud requiere logs y métricas correlacionadas.
