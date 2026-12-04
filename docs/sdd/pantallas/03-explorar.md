# SDD de pantalla — Explorar

| Campo | Valor |
|---|---|
| Widget | `DiscoverScreen` |
| Archivo | `lib/screens/discover_screen.dart` |
| Función | Buscar y descubrir comunidades |
| Estado | Parcial: API/membresías conectadas; validación Supabase pendiente |

Contrato: `GET /api/v1/communities?search=`. Una tarjeta abre el detalle y
debe conservar visibilidad/membresía. La búsqueda no puede interpolar operadores de
PostgREST; el backend sanea el término. Ingreso/salida usa endpoints protegidos y
revierte la UI si hay error. Pendientes: paginación y comunidad privada.

> **Actualización 0.7.0 (2026-12-01), prevalece sobre lo anterior:** solo muestra grupos a los que la persona no pertenece, además de la búsqueda de personas. Sin probar.
