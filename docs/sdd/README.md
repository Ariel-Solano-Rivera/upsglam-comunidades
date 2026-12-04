# Catálogo SDD por pantalla y función

Este directorio complementa `docs/SDD.md`. El documento maestro conserva arquitectura,
decisiones y trazabilidad; estas fichas describen unidades concretas que deben revisarse
cuando cambia una ventana, contrato o función.

## Pantallas Flutter

| Ficha | Código | Estado |
|---|---|---|
| [Acceso y registro](pantallas/01-autenticacion.md) | `lib/screens/auth_screen.dart` | Integración Supabase condicionada por configuración |
| [Shell e inicio](pantallas/02-inicio-feed.md) | `app_shell.dart`, `home_screen.dart` | API, Realtime y gestión propia conectados; E2E pendiente |
| [Explorar](pantallas/03-explorar.md) | `discover_screen.dart` | API y membresías conectadas; prueba externa pendiente |
| [Crear/procesar](pantallas/04-crear-procesar.md) | `create_screen.dart` | Selector/API/sondeo/guardado/publicación implementados; E2E pendiente |
| [Comunidades](pantallas/05-comunidades.md) | `communities_screen.dart`, `group_detail_screen.dart` | API, privacidad y membresías conectadas; prueba externa pendiente |
| Notificaciones | `notifications_screen.dart`, `activity_center.dart` | Vistas/eliminar implementado; sin probar |
| Conversaciones | `conversations_screen.dart` | Chat por grupo implementado; sin probar |
| [Perfil e historial](pantallas/06-perfil-historial.md) | `profile_screen.dart` | Perfil, historial, reintento y URL conectados; prueba externa pendiente |

## Servicios y funciones

| Ficha | Implementación |
|---|---|
| [Backend WebFlux](servicios/backend-webflux.md) | `backend/` |
| [Procesamiento GPU](servicios/gpu-pycuda.md) | `gpu-service/` |
| [Supabase y seguridad](servicios/supabase.md) | `supabase/` |
| [Docker y operación](servicios/docker.md) | `docker-compose.yml`, Dockerfiles |
| [Pruebas](servicios/pruebas.md) | `test/`, `backend/src/test`, `gpu-service/tests`, `load-tests/` |

## Plantilla obligatoria

Una nueva pantalla o función debe documentar: propósito, archivo/ruta, entradas y salidas,
estados, dependencias, errores visibles, seguridad, evidencia de pruebas y estado honesto.
El cambio también debe actualizar la trazabilidad y el registro de `docs/SDD.md`.
