# SDD de función — Pruebas y evidencias

Capas previstas: widgets Flutter; unitarias/WebTestClient en backend; validación y
kernels en Python; flujo con dos usuarios; y k6. `load-tests/upsglam.js` autentica,
crea un trabajo real, sondea hasta terminal, descarga el PNG y verifica el `requestId`
de métricas. Separa operaciones HTTP de `processing_complete_ms`.

El plan incluye calentamiento, 2/4/8 VU, estrés 8/12/16 VU y recuperación a 2 VU. Son
valores iniciales, no objetivos de rendimiento. Los resultados no se incluyen hasta
ejecutarlos contra Supabase/WebFlux/PyCUDA reales; deben exportarse a CSV/JSON y
repetirse bajo condiciones equivalentes.

Se añadieron casos fuente para privacidad social con un cliente `service_role` y para
retención de temporales GPU. No se registran como aprobados hasta que el equipo ejecute
la regresión posterior a los cambios del 2026-11-30. El procedimiento manual y formato
de evidencia están en `docs/VALIDACION_FINAL.md` y
`docs/evidence/PLANTILLA_VALIDACION.md`.
