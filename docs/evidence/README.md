# Índice de evidencias

Cada evidencia se puede relacionar con el código, la configuración, la solicitud
(`requestId`) y el resultado. No contienen secretos: las credenciales de prueba viven en
`load-tests/.users.local.json` y los CSV crudos de k6 (con URLs firmadas) en
`load-tests/results/*/raw/`, ambos ignorados por Git.

| ID | Evidencia | Estado |
|---|---|---|
| EV-GPU-02 | [68 pruebas pytest con CUDA, referencia numpy](gpu-tests-2026-12-02.txt) | Verificado 2026-12-02 |
| EV-BE-01 | [Build y pruebas JUnit del backend](backend-tests-2026-12-02.txt) | Verificado 2026-12-02 |
| EV-FL-01 | [`flutter analyze` y `flutter test`](flutter-2026-12-02.txt) | Verificado 2026-12-02 |
| EV-E2E-01 | [Validación extremo a extremo (29 verificaciones)](e2e/REPORTE.md) | 29/29 repetidos el 2026-12-04 con las siete migraciones aplicadas |
| EV-ISO-01 | Dos usuarios simultáneos sin intercambio: E2E F-08 y sonda de aislamiento en cada tarea k6 | Verificado |
| EV-SEC-01 | Permisos de propietario (F-11) y Storage/RLS directos (F-12) | Verificado (F-11 y F-12) |
| EV-LOAD-01 | [Carga, estrés y recuperación](../../load-tests/results/) (`RESULTADOS.md`, CSV, JSON, gráficas, log GPU) | Verificado 2026-12-02 |
| EV-APK-02 | [APK release reconstruida tras limpieza de dependencias](apk-2026-12-04.md) | Compilada y firma verificada; recorrido manual pendiente |
| EV-APK-01 | [Flujo completo en la APK con capturas](apk/README.md) (sesión → carga → proceso → guardado → publicación → feed) | Verificado 2026-12-03 en emulador |
| EV-RT-01 | [Likes, comentarios, publicación nueva y aviso en tiempo real](apk/README.md) (APK + segunda sesión por API) | Verificado 2026-12-03 en emulador |
| EV-REP-01 | [Informe UPS en PDF](../report/GuillenJ_SolanoA_Informe_UPSGlam.pdf) (también se entrega por AVAC; fuentes y DOCX locales) | Actualizado 2026-12-04 con URL y commit del código; faltan firmas, publicación de esta revisión y entrega en AVAC |
| EV-DEV-01 | Uso en teléfono físico: editor, resultado GPU y feed (`fotos_celular/` excluido de Git; entrega AVAC) | Fotografías 2026-12-04; IP y transporte sin registrar |

Para los casos manuales use [PLANTILLA_VALIDACION.md](PLANTILLA_VALIDACION.md): entrada,
pasos, resultado esperado/obtenido, `requestId`, métricas y capturas. Guarde las capturas
en `docs/evidence/apk/` sin datos personales reales.

Cómo regenerar:

| Evidencia | Comando |
|---|---|
| EV-GPU-02 | `docker run --rm --gpus all -e GPU_INTERNAL_TOKEN=... upsglam-gpu-tests python3 -m pytest -v` |
| EV-BE-01 | `docker build -f backend/Dockerfile -t upsglam/backend:1.0.0 .` |
| EV-FL-01 | `flutter analyze --no-fatal-infos; flutter test` |
| EV-E2E-01 | `docker run --rm -v "${PWD}:/work" -e BASE_URL=http://host.docker.internal:8080 upsglam/validation:1.0.0 python validation/e2e_validation.py` |
| EV-LOAD-01 | `powershell -ExecutionPolicy Bypass -File load-tests/run_load_tests.ps1` |
