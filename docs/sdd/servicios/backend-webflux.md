# SDD de servicio — Spring WebFlux

Spring Boot 3.5.8/Java 21 implementa un resource server JWT y clientes WebClient
reactivos para Supabase y `http://gpu-service:8000`. No confía en `userId` del cliente:
usa el `sub` del JWT. `X-Request-Id` se valida o genera y se devuelve al cliente.

Funciones implementadas: perfil; comunidades/membresías; publicaciones propias; feed;
likes; comentarios; catálogo de filtros; creación, consulta e historial de procesamiento;
Storage privado y persistencia de métricas. Operaciones externas tienen timeout. El
servicio usa `SERVICE_ROLE_KEY` solo en servidor y aplica autorización explícita antes
de mutaciones privilegiadas; RLS protege accesos directos de clientes.

Como `SERVICE_ROLE_KEY` omite RLS, el backend también filtra lectura de comunidades,
feed, likes y comentarios por visibilidad o membresía antes de firmar URLs. Valida la
firma JPEG/PNG/WEBP antes de subir originales. Un despacho GPU fallido persiste
`failed/rejected`; el reintento crea una solicitud nueva. La subida del resultado es
idempotente para poder continuar después de un fallo parcial.

Estado: código implementado; la línea base anterior tuvo build/pruebas, pero los cambios
de seguridad y recuperación de 2026-11-30 requieren regresión e integración contra un
proyecto Supabase real. Los errores usan `timestamp`, `status`, `code`, `message`,
`requestId` y `details`.
La misma forma JSON se aplica a JWT ausente/inválido (401) y acceso denegado (403), con
`WWW-Authenticate: Bearer` en el primer caso.

`POST /api/v1/previews` ejecuta un kernel sin persistir, espera el estado terminal, devuelve
el PNG con métricas y descarta el temporal. Sin JWT solo responde con
`GUEST_PREVIEW_ENABLED=true`. `GpuClientTest` cubre el envío multipart con `filename` y la
descarga de resultados mayores a 256 KiB.

Las consultas PostgREST se construyen como parámetros URI separados; términos de
búsqueda, operadores, relaciones y orden no se concatenan como una única variable URL.
El backend valida al arrancar URLs, límites, orígenes y un token GPU no vacío de al
menos 32 caracteres; una configuración insegura falla de forma visible.
