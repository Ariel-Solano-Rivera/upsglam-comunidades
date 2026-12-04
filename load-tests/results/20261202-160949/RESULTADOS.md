# Resultados de carga, estrés y recuperación (generado)

Generado por `load-tests/analyze_results.py` a partir de los CSV/JSON de k6 y del log del servicio GPU.
Los tiempos son de **procesamiento completo**: desde el envío de la imagen hasta descargar el PNG final (incluye sondeo cada 1 s, como la app). Las métricas HTTP se reportan aparte.

## Entorno

- **started_utc**: 2026-12-02T21:09:49.5633140Z
- **cpu**: 12th Gen Intel(R) Core(TM) i9-12900K
- **cpu_cores**: 16
- **cpu_logical**: 24
- **ram_gib**: 31.7
- **os**: Microsoft Windows 11 Pro 10.0.26200
- **gpu**: NVIDIA GeForce RTX 3070, 596.36, 8192 MiB
- **docker**: 28.5.1
- **k6**: k6 v2.4.0 (commit/dd9395906d, go1.27.3, linux/amd64)
- **base_url**: http://host.docker.internal:8080
- **generator_location**: Mismo equipo que el servidor (contenedor k6 -> host.docker.internal -> backend publicado en 8080)
- **supabase**: Proyecto Supabase externo, acceso por Internet desde backend y k6
- **runs**: ['load_r1', 'stress', 'recovery', 'load_r2']

## Escenario fijo

- Imagen `load-tests/data/escenario-192.png` (192×192), filtro `ups_prism`, intensidad 0.75.
- Cada iteración: POST `/api/v1/processing-requests` → sondeo `GET /processing-requests/{id}` cada 1 s → descarga del PNG por URL firmada → verificación SHA-256 contra la referencia → sonda de aislamiento.
- Calentamiento excluido de las estadísticas (fase `warmup`).
- Estrés: escalones de 45 s con 8, 16, 24 y 32 VU; parada si errores ≥ 20 % o p95 ≥ 30 s.

## Resultado de referencia validado

| Corrida | requestId | SHA-256 | Diferencia máx. vs. referencia numpy | Válido |
|---|---|---|---|---|
| load_r1 | 1e25f3f7-e91c-433a-a04e-9b1c398e0436 | `417d58c957ef8e7b…` | 0 | sí |
| stress | f5c83d58-d3da-413f-a405-0d3ffb5f9787 | `417d58c957ef8e7b…` | 0 | sí |
| recovery | 91e3089c-4591-4350-a7fa-d9974fb67aca | `417d58c957ef8e7b…` | 0 | sí |
| load_r2 | d2a6b0be-4629-4449-8fd5-1fd024b178d9 | `417d58c957ef8e7b…` | 0 | sí |
| stress_ext | ec02e80d-bc40-4e71-a07d-30c42184b621 | `417d58c957ef8e7b…` | 0 | sí |
| recovery_ext | c1afa6b8-5714-424b-82c4-6d53d4125cb9 | `417d58c957ef8e7b…` | 0 | sí |

## Procesamiento completo por fase

| Corrida | Fase | VU | Ventana (s) | Completados | Errores | Rechazos | Error % | Completados/s | Mediana (ms) | p95 (ms) | Kernel GPU mediana (ms) | Cola GPU mediana (ms) | Worker mediana (ms) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Carga (1.ª) | load_1 | 2 | 58.6 | 26 | 0 | 0 | 0.0 | 0.44 | 4 422 | 4 823 | 2.136 | 0.2 | 15.7 |
| Carga (1.ª) | load_2 | 4 | 63.0 | 56 | 0 | 0 | 0.0 | 0.89 | 4 312 | 5 046 | 1.509 | 0.2 | 13.0 |
| Carga (1.ª) | load_3 | 8 | 63.1 | 111 | 0 | 0 | 0.0 | 1.76 | 4 320 | 4 869 | 1.590 | 0.2 | 13.6 |
| Estrés | stress@8 | 8 | 46.0 | 80 | 0 | 0 | 0.0 | 1.74 | 4 289 | 4 809 | 1.651 | 0.3 | 14.4 |
| Estrés | stress@16 | 16 | 45.0 | 150 | 0 | 0 | 0.0 | 3.33 | 4 188 | 4 684 | 1.641 | 0.3 | 14.2 |
| Estrés | stress@24 | 24 | 46.0 | 250 | 0 | 0 | 0.0 | 5.44 | 4 140 | 4 628 | 1.595 | 0.4 | 13.6 |
| Estrés | stress@32 | 32 | 45.0 | 316 | 0 | 0 | 0.0 | 7.02 | 4 094 | 4 509 | 1.602 | 0.5 | 13.8 |
| Recuperación | recovery | 2 | 62.2 | 28 | 0 | 0 | 0.0 | 0.45 | 4 176 | 4 832 | 1.633 | 0.7 | 15.7 |
| Recuperación | repeat_load_2 | 4 | 60.7 | 56 | 0 | 0 | 0.0 | 0.92 | 4 212 | 4 569 | 1.655 | 0.7 | 14.9 |
| Carga (2.ª) | load_1 | 2 | 61.5 | 28 | 0 | 0 | 0.0 | 0.46 | 4 207 | 4 845 | 1.533 | 0.7 | 15.1 |
| Carga (2.ª) | load_2 | 4 | 62.6 | 56 | 0 | 0 | 0.0 | 0.89 | 4 176 | 4 780 | 1.627 | 0.7 | 15.1 |
| Carga (2.ª) | load_3 | 8 | 61.6 | 111 | 0 | 0 | 0.0 | 1.80 | 4 198 | 4 868 | 1.610 | 0.9 | 14.7 |
| Estrés extendido | stress@rampa | rampa | 13.0 | 45 | 0 | 0 | 0.0 | 3.46 | 4 500 | 4 955 | 1.607 | 0.2 | 13.3 |
| Estrés extendido | stress@32 | 32 | 32.0 | 240 | 0 | 0 | 0.0 | 7.50 | 4 178 | 4 592 | 1.611 | 0.3 | 13.4 |
| Estrés extendido | stress@48 | 48 | 45.0 | 470 | 0 | 0 | 0.0 | 10.44 | 4 112 | 4 566 | 1.594 | 0.4 | 13.2 |
| Estrés extendido | stress@64 | 64 | 46.0 | 651 | 0 | 0 | 0.0 | 14.15 | 4 129 | 4 560 | 1.606 | 0.6 | 14.0 |
| Estrés extendido | stress@96 | 96 | 46.0 | 963 | 0 | 0 | 0.0 | 20.94 | 4 143 | 4 599 | 1.612 | 1.0 | 14.2 |
| Estrés extendido | stress@128 | 128 | 45.0 | 1257 | 0 | 23 | 1.8 | 27.93 | 4 165 | 4 637 | 1.613 | 9.4 | 14.6 |
| Recuperación (2.ª) | recovery | 2 | 61.6 | 28 | 0 | 0 | 0.0 | 0.45 | 4 216 | 4 600 | 1.586 | 2.3 | 15.3 |
| Recuperación (2.ª) | repeat_load_2 | 4 | 61.9 | 48 | 0 | 0 | 0.0 | 0.77 | 4 666 | 7 019 | 1.601 | 2.3 | 15.6 |

## Descomposición del tiempo completo por etapa (promedios, ms)

El trabajo GPU (cola + worker) ocurre mientras la app espera el siguiente sondeo; no se suma aparte.

| Corrida | Fase | VU | Completo | POST | Espera de sondeo | GET que finaliza | Descarga | Sondeos/tarea | Cola GPU | Worker GPU | Kernel (mediana) | Kernel / completo |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Carga (1.ª) | load_1 | 2 | 4 387 | 1 227 | 1 000 | 1 673 | 473 | 1.00 | 0.5 | 15.9 | 2.136 | 0.049 % |
| Carga (1.ª) | load_2 | 4 | 4 362 | 1 262 | 1 000 | 1 593 | 494 | 1.00 | 0.5 | 13.0 | 1.509 | 0.035 % |
| Carga (1.ª) | load_3 | 8 | 4 326 | 1 242 | 1 000 | 1 592 | 489 | 1.00 | 3.9 | 14.0 | 1.590 | 0.037 % |
| Estrés | stress@8 | 8 | 4 338 | 1 256 | 1 000 | 1 542 | 536 | 1.00 | 0.8 | 14.7 | 1.651 | 0.038 % |
| Estrés | stress@16 | 16 | 4 239 | 1 226 | 1 000 | 1 501 | 504 | 1.00 | 1.4 | 14.1 | 1.641 | 0.039 % |
| Estrés | stress@24 | 24 | 4 164 | 1 205 | 1 000 | 1 467 | 484 | 1.00 | 1.6 | 14.1 | 1.595 | 0.038 % |
| Estrés | stress@32 | 32 | 4 103 | 1 193 | 1 000 | 1 414 | 491 | 1.00 | 3.9 | 14.3 | 1.602 | 0.039 % |
| Recuperación | recovery | 2 | 4 268 | 1 222 | 1 000 | 1 549 | 483 | 1.00 | 1.2 | 15.7 | 1.633 | 0.038 % |
| Recuperación | repeat_load_2 | 4 | 4 217 | 1 183 | 1 000 | 1 536 | 491 | 1.00 | 1.6 | 15.3 | 1.655 | 0.039 % |
| Carga (2.ª) | load_1 | 2 | 4 264 | 1 213 | 1 000 | 1 537 | 500 | 1.00 | 0.8 | 15.2 | 1.533 | 0.036 % |
| Carga (2.ª) | load_2 | 4 | 4 221 | 1 161 | 1 000 | 1 525 | 521 | 1.00 | 2.2 | 15.4 | 1.627 | 0.039 % |
| Carga (2.ª) | load_3 | 8 | 4 251 | 1 222 | 1 000 | 1 529 | 495 | 1.00 | 4.1 | 15.0 | 1.610 | 0.038 % |
| Estrés extendido | stress@rampa | rampa | 4 449 | 1 299 | 1 000 | 1 565 | 500 | 1.00 | 5.7 | 13.8 | 1.607 | 0.036 % |
| Estrés extendido | stress@32 | 32 | 4 170 | 1 229 | 1 000 | 1 462 | 492 | 1.00 | 2.9 | 13.7 | 1.611 | 0.039 % |
| Estrés extendido | stress@48 | 48 | 4 131 | 1 207 | 1 000 | 1 448 | 467 | 1.00 | 3.1 | 13.5 | 1.594 | 0.039 % |
| Estrés extendido | stress@64 | 64 | 4 143 | 1 216 | 1 000 | 1 448 | 478 | 1.00 | 4.0 | 14.3 | 1.606 | 0.039 % |
| Estrés extendido | stress@96 | 96 | 4 161 | 1 218 | 1 000 | 1 449 | 481 | 1.00 | 8.9 | 14.5 | 1.612 | 0.039 % |
| Estrés extendido | stress@128 | 128 | 4 180 | 1 228 | 1 000 | 1 458 | 487 | 1.00 | 20.3 | 15.1 | 1.613 | 0.039 % |
| Recuperación (2.ª) | recovery | 2 | 4 195 | 1 182 | 1 000 | 1 472 | 528 | 1.00 | 2.3 | 15.9 | 1.586 | 0.038 % |
| Recuperación (2.ª) | repeat_load_2 | 4 | 4 867 | 1 417 | 1 000 | 1 916 | 525 | 1.00 | 4.5 | 15.8 | 1.601 | 0.033 % |

## Métricas HTTP por operación (no son procesamientos)

| Corrida | Fase | Operación | Peticiones | Mediana (ms) | p95 (ms) | Fallidas | Estados |
|---|---|---|---|---|---|---|---|
| load_r1 | load_1 | processing_create | 26 | 1 178 | 1 553 | 0 | `{"202": 26}` |
| load_r1 | load_1 | processing_poll | 26 | 1 679 | 1 857 | 0 | `{"200": 26}` |
| load_r1 | load_1 | result_download | 26 | 517 | 617 | 0 | `{"200": 26}` |
| load_r1 | load_1 | isolation_probe | 26 | 227 | 282 | 0 | `{"404": 26}` |
| load_r1 | load_2 | processing_create | 56 | 1 208 | 1 713 | 0 | `{"202": 56}` |
| load_r1 | load_2 | processing_poll | 56 | 1 578 | 1 860 | 0 | `{"200": 56}` |
| load_r1 | load_2 | result_download | 56 | 529 | 613 | 0 | `{"200": 56}` |
| load_r1 | load_2 | isolation_probe | 56 | 218 | 267 | 0 | `{"404": 56}` |
| load_r1 | load_3 | processing_create | 111 | 1 209 | 1 552 | 0 | `{"202": 111}` |
| load_r1 | load_3 | processing_poll | 111 | 1 565 | 2 089 | 0 | `{"200": 111}` |
| load_r1 | load_3 | result_download | 111 | 515 | 648 | 0 | `{"200": 111}` |
| load_r1 | load_3 | isolation_probe | 111 | 217 | 395 | 0 | `{"404": 111}` |
| stress | stress@8 | processing_create | 75 | 1 256 | 1 488 | 0 | `{"202": 75}` |
| stress | stress@8 | processing_poll | 77 | 1 553 | 1 782 | 0 | `{"200": 77}` |
| stress | stress@8 | result_download | 78 | 542 | 679 | 0 | `{"200": 78}` |
| stress | stress@8 | isolation_probe | 80 | 217 | 319 | 0 | `{"404": 80}` |
| stress | stress@16 | processing_create | 159 | 1 230 | 1 464 | 0 | `{"202": 159}` |
| stress | stress@16 | processing_poll | 150 | 1 474 | 1 792 | 0 | `{"200": 150}` |
| stress | stress@16 | result_download | 150 | 533 | 656 | 0 | `{"200": 150}` |
| stress | stress@16 | isolation_probe | 150 | 213 | 371 | 0 | `{"404": 150}` |
| stress | stress@24 | processing_poll | 247 | 1 443 | 1 776 | 0 | `{"200": 247}` |
| stress | stress@24 | processing_create | 244 | 1 197 | 1 471 | 0 | `{"202": 244}` |
| stress | stress@24 | result_download | 251 | 520 | 640 | 0 | `{"200": 251}` |
| stress | stress@24 | isolation_probe | 250 | 209 | 372 | 0 | `{"404": 250}` |
| stress | stress@32 | result_download | 317 | 528 | 637 | 0 | `{"200": 317}` |
| stress | stress@32 | isolation_probe | 316 | 203 | 372 | 0 | `{"404": 316}` |
| stress | stress@32 | processing_create | 318 | 1 185 | 1 429 | 0 | `{"202": 318}` |
| stress | stress@32 | processing_poll | 322 | 1 402 | 1 657 | 0 | `{"200": 322}` |
| recovery | recovery | processing_create | 28 | 1 219 | 1 481 | 0 | `{"202": 28}` |
| recovery | recovery | processing_poll | 28 | 1 514 | 1 819 | 0 | `{"200": 28}` |
| recovery | recovery | result_download | 28 | 471 | 673 | 0 | `{"200": 28}` |
| recovery | recovery | isolation_probe | 28 | 224 | 282 | 0 | `{"404": 28}` |
| recovery | repeat_load_2 | processing_create | 56 | 1 150 | 1 397 | 0 | `{"202": 56}` |
| recovery | repeat_load_2 | processing_poll | 56 | 1 530 | 1 764 | 0 | `{"200": 56}` |
| recovery | repeat_load_2 | result_download | 56 | 524 | 626 | 0 | `{"200": 56}` |
| recovery | repeat_load_2 | isolation_probe | 56 | 209 | 252 | 0 | `{"404": 56}` |
| load_r2 | load_1 | processing_create | 28 | 1 153 | 1 554 | 0 | `{"202": 28}` |
| load_r2 | load_1 | processing_poll | 28 | 1 515 | 1 824 | 0 | `{"200": 28}` |
| load_r2 | load_1 | result_download | 28 | 523 | 608 | 0 | `{"200": 28}` |
| load_r2 | load_1 | isolation_probe | 28 | 208 | 230 | 0 | `{"404": 28}` |
| load_r2 | load_2 | processing_create | 56 | 1 115 | 1 368 | 0 | `{"202": 56}` |
| load_r2 | load_2 | processing_poll | 56 | 1 513 | 1 916 | 0 | `{"200": 56}` |
| load_r2 | load_2 | result_download | 56 | 530 | 872 | 0 | `{"200": 56}` |
| load_r2 | load_2 | isolation_probe | 56 | 213 | 257 | 0 | `{"404": 56}` |
| load_r2 | load_3 | processing_create | 111 | 1 171 | 1 624 | 0 | `{"202": 111}` |
| load_r2 | load_3 | processing_poll | 111 | 1 479 | 1 876 | 0 | `{"200": 111}` |
| load_r2 | load_3 | result_download | 111 | 539 | 671 | 0 | `{"200": 111}` |
| load_r2 | load_3 | isolation_probe | 111 | 210 | 268 | 0 | `{"404": 111}` |
| stress_ext | stress@rampa | processing_create | 56 | 1 286 | 1 572 | 0 | `{"202": 56}` |
| stress_ext | stress@rampa | isolation_probe | 45 | 223 | 382 | 0 | `{"404": 45}` |
| stress_ext | stress@rampa | result_download | 46 | 531 | 656 | 0 | `{"200": 46}` |
| stress_ext | stress@rampa | processing_poll | 47 | 1 579 | 1 803 | 0 | `{"200": 47}` |
| stress_ext | stress@32 | result_download | 232 | 521 | 640 | 0 | `{"200": 232}` |
| stress_ext | stress@32 | isolation_probe | 240 | 211 | 380 | 0 | `{"404": 240}` |
| stress_ext | stress@32 | processing_poll | 224 | 1 447 | 1 756 | 0 | `{"200": 224}` |
| stress_ext | stress@32 | processing_create | 222 | 1 223 | 1 469 | 0 | `{"202": 222}` |
| stress_ext | stress@48 | result_download | 470 | 465 | 635 | 0 | `{"200": 470}` |
| stress_ext | stress@48 | isolation_probe | 470 | 209 | 380 | 0 | `{"404": 470}` |
| stress_ext | stress@48 | processing_poll | 468 | 1 424 | 1 739 | 0 | `{"200": 468}` |
| stress_ext | stress@48 | processing_create | 481 | 1 207 | 1 431 | 0 | `{"202": 481}` |
| stress_ext | stress@64 | processing_create | 649 | 1 213 | 1 485 | 0 | `{"202": 649}` |
| stress_ext | stress@64 | processing_poll | 669 | 1 427 | 1 726 | 0 | `{"200": 669}` |
| stress_ext | stress@64 | result_download | 661 | 506 | 646 | 0 | `{"200": 661}` |
| stress_ext | stress@64 | isolation_probe | 651 | 213 | 381 | 0 | `{"404": 651}` |
| stress_ext | stress@96 | processing_poll | 962 | 1 426 | 1 733 | 0 | `{"200": 962}` |
| stress_ext | stress@96 | result_download | 959 | 518 | 637 | 0 | `{"200": 959}` |
| stress_ext | stress@96 | processing_create | 961 | 1 209 | 1 489 | 0 | `{"202": 961}` |
| stress_ext | stress@96 | isolation_probe | 963 | 210 | 381 | 0 | `{"404": 963}` |
| stress_ext | stress@128 | result_download | 1258 | 523 | 644 | 0 | `{"200": 1258}` |
| stress_ext | stress@128 | processing_poll | 1256 | 1 437 | 1 770 | 0 | `{"200": 1256}` |
| stress_ext | stress@128 | processing_create | 1280 | 1 216 | 1 480 | 23 | `{"202": 1257, "429": 23}` |
| stress_ext | stress@128 | isolation_probe | 1257 | 208 | 379 | 0 | `{"404": 1257}` |
| recovery_ext | recovery | processing_create | 28 | 1 159 | 1 336 | 0 | `{"202": 28}` |
| recovery_ext | recovery | processing_poll | 28 | 1 433 | 1 695 | 0 | `{"200": 28}` |
| recovery_ext | recovery | result_download | 28 | 569 | 637 | 0 | `{"200": 28}` |
| recovery_ext | recovery | isolation_probe | 28 | 219 | 247 | 0 | `{"404": 28}` |
| recovery_ext | repeat_load_2 | processing_create | 48 | 1 369 | 1 827 | 0 | `{"202": 48}` |
| recovery_ext | repeat_load_2 | processing_poll | 48 | 1 714 | 3 778 | 0 | `{"200": 48}` |
| recovery_ext | repeat_load_2 | result_download | 48 | 542 | 646 | 0 | `{"200": 48}` |
| recovery_ext | repeat_load_2 | isolation_probe | 48 | 255 | 501 | 0 | `{"404": 48}` |

## Errores y rechazos por código

| Corrida | Fase | Código | Cantidad |
|---|---|---|---|
| stress_ext | stress@128 | QUEUE_FULL | 23 |

## Repetición y recuperación frente al escenario inicial

| Base | Comparada | Mediana base→comp. (ms) | Δ mediana | p95 base→comp. (ms) | Δ p95 | Completados/s base→comp. | Δ |
|---|---|---|---|---|---|---|---|
| load_r1/load_1 | load_r2/load_1 | 4 422 → 4 207 | -4.9 % | 4 823 → 4 845 | 0.5 % | 0.44 → 0.46 | 2.6 % |
| load_r1/load_2 | load_r2/load_2 | 4 312 → 4 176 | -3.2 % | 5 046 → 4 780 | -5.3 % | 0.89 → 0.89 | 0.5 % |
| load_r1/load_3 | load_r2/load_3 | 4 320 → 4 198 | -2.8 % | 4 869 → 4 868 | -0.0 % | 1.76 → 1.80 | 2.5 % |
| load_r1/load_1 | recovery/recovery | 4 422 → 4 176 | -5.6 % | 4 823 → 4 832 | 0.2 % | 0.44 → 0.45 | 1.5 % |
| load_r1/load_2 | recovery/repeat_load_2 | 4 312 → 4 212 | -2.3 % | 5 046 → 4 569 | -9.4 % | 0.89 → 0.92 | 3.7 % |
| load_r1/load_1 | recovery_ext/recovery | 4 422 → 4 216 | -4.6 % | 4 823 → 4 600 | -4.6 % | 0.44 → 0.45 | 2.5 % |
| load_r1/load_2 | recovery_ext/repeat_load_2 | 4 312 → 4 666 | 8.2 % | 5 046 → 7 019 | 39.1 % | 0.89 → 0.77 | -12.9 % |

## Correlación por requestId

- Procesamientos completados medidos: **4970**; con línea `kernel.completed` en el log GPU: **4970**.
- `gpu_metrics` en Supabase igual al log (±0.0005 ms): **4970**; distintos: **0**; no encontrados: **0**.
- Rechazos `QUEUE_FULL` registrados por el servicio GPU: **25**.
- Detalle por tarea en `tasks.csv`; extracto del log en `gpu_kernel_log.txt`.

## Umbrales y aislamiento (k6)

- **Carga (1.ª)**: violaciones de aislamiento=0, resultados distintos a la referencia=0, umbrales cruzados=ninguno
- **Estrés**: violaciones de aislamiento=0, resultados distintos a la referencia=0, umbrales cruzados=ninguno
- **Recuperación**: violaciones de aislamiento=0, resultados distintos a la referencia=0, umbrales cruzados=ninguno
- **Carga (2.ª)**: violaciones de aislamiento=0, resultados distintos a la referencia=0, umbrales cruzados=ninguno
- **Estrés extendido**: violaciones de aislamiento=0, resultados distintos a la referencia=0, umbrales cruzados=ninguno
- **Recuperación (2.ª)**: violaciones de aislamiento=0, resultados distintos a la referencia=0, umbrales cruzados=ninguno

## Gráficas

![latencia_por_fase](charts/latencia_por_fase.png)
![throughput_por_fase](charts/throughput_por_fase.png)
![errores_por_fase](charts/errores_por_fase.png)
![descomposicion_tiempo](charts/descomposicion_tiempo.png)
![linea_de_tiempo](charts/linea_de_tiempo.png)
