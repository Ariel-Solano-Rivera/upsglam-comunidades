# Diagrama de arquitectura

```mermaid
flowchart LR
  A[Flutter Android] -->|Supabase Auth| AU[Supabase Auth]
  A -->|JWT + REST| B[Spring WebFlux]
  A <-->|Realtime likes/comentarios| RT[Supabase Realtime]
  B -->|Service role solo servidor| DB[(PostgreSQL + RLS)]
  B -->|Originales/resultados privados| ST[Supabase Storage]
  B -->|X-Internal-Token / requestId| G[FastAPI PyCUDA]
  G -->|Cola FIFO, 1 worker| C[GPU NVIDIA / CUDA 13.2]
  K[k6] -->|JWT + flujo completo| B
```

La comunicación entre contenedores usa `http://gpu-service:8000`. Flutter nunca recibe
la clave `service_role`; solo usa la clave pública/anon y el JWT del usuario.
