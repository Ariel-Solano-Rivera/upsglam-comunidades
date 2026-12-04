# Validación funcional extremo a extremo (generada)

- Inicio: 2026-12-04T20:25:13.070713+00:00  ·  Fin: 2026-12-04T20:27:12.291689+00:00
- API: `http://host.docker.internal:8080/api/v1` (WebFlux) con Supabase Auth/PostgreSQL/Storage reales y PyCUDA en GPU
- Resultado: **29 aprobados, 0 fallidos**
- Generado por `validation/e2e_validation.py`; no editar a mano. Datos crudos en `report.json`.

| ID | Caso | Entrada | Esperado | Obtenido | Resultado |
|---|---|---|---|---|---|
| F-00 | Autenticación Supabase y perfil | Cuentas A y B (Supabase Auth) | Perfil propio para cada usuario; 401 AUTH_REQUIRED sin sesión | /me A=200, B=200; sin token=401, token falso=401 | APROBADO |
| F-01-mean | Filtro mean: entrada pequeña conocida | PNG 20x12 de bajo contraste (100..140, semilla 7), parámetros {'radius': 2} | succeeded; \|GPU − referencia\| ≤ 1 en todos los píxeles; referencia dentro de [0,255] | diferencia máx 0; referencia en rango=True; 20x12, bloque 16x16x1, grid 2x1x1, hilos 512, kernel 2.8006 ms | APROBADO |
| F-01-sharpen | Filtro sharpen: entrada pequeña conocida | PNG 20x12 de bajo contraste (100..140, semilla 7), parámetros {'intensity': 0.5} | succeeded; \|GPU − referencia\| ≤ 1 en todos los píxeles; referencia dentro de [0,255] | diferencia máx 0; referencia en rango=True; 20x12, bloque 16x16x1, grid 2x1x1, hilos 512, kernel 0.2212 ms | APROBADO |
| F-01-laplacian | Filtro laplacian: entrada pequeña conocida | PNG 20x12 de bajo contraste (100..140, semilla 7), parámetros {'intensity': 1.0} | succeeded; \|GPU − referencia\| ≤ 1 en todos los píxeles; referencia dentro de [0,255] | diferencia máx 0; referencia en rango=True; 20x12, bloque 16x16x1, grid 2x1x1, hilos 512, kernel 0.1249 ms | APROBADO |
| F-01-thermal | Filtro thermal: entrada pequeña conocida | PNG 20x12 de bajo contraste (100..140, semilla 7), parámetros {'intensity': 0.8} | succeeded; \|GPU − referencia\| ≤ 1 en todos los píxeles; referencia dentro de [0,255] | diferencia máx 0; referencia en rango=True; 20x12, bloque 16x16x1, grid 2x1x1, hilos 512, kernel 0.1137 ms | APROBADO |
| F-01-duotone | Filtro duotone: entrada pequeña conocida | PNG 20x12 de bajo contraste (100..140, semilla 7), parámetros {'intensity': 0.7, 'lowColor': '#001F54', 'highColor': '#FFC629'} | succeeded; \|GPU − referencia\| ≤ 1 en todos los píxeles; referencia dentro de [0,255] | diferencia máx 0; referencia en rango=True; 20x12, bloque 16x16x1, grid 2x1x1, hilos 512, kernel 0.2243 ms | APROBADO |
| F-01-ups_prism | Filtro ups_prism: entrada pequeña conocida | PNG 20x12 de bajo contraste (100..140, semilla 7), parámetros {'intensity': 0.75} | succeeded; \|GPU − referencia\| ≤ 1 en todos los píxeles; referencia dentro de [0,255] | diferencia máx 0; referencia en rango=True; 20x12, bloque 16x16x1, grid 2x1x1, hilos 512, kernel 0.2222 ms | APROBADO |
| F-02-mean | Filtro mean: imagen representativa | logo/logo.png convertido a RGB 1024x1024, parámetros {'radius': 2} | succeeded; diferencia ≤ 1; métricas coherentes con el tamaño | diferencia máx 0; 1024x1024, bloque 16x16x1, grid 64x64x1, hilos 1048576, kernel 0.8510 ms | APROBADO |
| F-02-sharpen | Filtro sharpen: imagen representativa | logo/logo.png convertido a RGB 1024x1024, parámetros {'intensity': 0.5} | succeeded; diferencia ≤ 1; métricas coherentes con el tamaño | diferencia máx 0; 1024x1024, bloque 16x16x1, grid 64x64x1, hilos 1048576, kernel 4.7088 ms | APROBADO |
| F-02-laplacian | Filtro laplacian: imagen representativa | logo/logo.png convertido a RGB 1024x1024, parámetros {'intensity': 1.0} | succeeded; diferencia ≤ 1; métricas coherentes con el tamaño | diferencia máx 0; 1024x1024, bloque 16x16x1, grid 64x64x1, hilos 1048576, kernel 0.1661 ms | APROBADO |
| F-02-thermal | Filtro thermal: imagen representativa | logo/logo.png convertido a RGB 1024x1024, parámetros {'intensity': 0.8} | succeeded; diferencia ≤ 1; métricas coherentes con el tamaño | diferencia máx 1; 1024x1024, bloque 16x16x1, grid 64x64x1, hilos 1048576, kernel 0.5777 ms | APROBADO |
| F-02-duotone | Filtro duotone: imagen representativa | logo/logo.png convertido a RGB 1024x1024, parámetros {'intensity': 0.7, 'lowColor': '#001F54', 'highColor': '#FFC629'} | succeeded; diferencia ≤ 1; métricas coherentes con el tamaño | diferencia máx 1; 1024x1024, bloque 16x16x1, grid 64x64x1, hilos 1048576, kernel 1.9444 ms | APROBADO |
| F-02-ups_prism | Filtro ups_prism: imagen representativa | logo/logo.png convertido a RGB 1024x1024, parámetros {'intensity': 0.75} | succeeded; diferencia ≤ 1; métricas coherentes con el tamaño | diferencia máx 0; 1024x1024, bloque 16x16x1, grid 64x64x1, hilos 1048576, kernel 16.1510 ms | APROBADO |
| F-03 | Efecto UPS: región afectada y regla de mezcla | Resultado UPS Prisma de la imagen representativa (a=0.75) | Cada región coincide con la regla (tolerancia 1) | banda 51px, filete 17px; marco=12.8% de píxeles, interior=81.1%; diferencias marco=0, filete=0, interior=0 | APROBADO |
| F-04 | Historial y métricas persistidas | Solicitudes creadas por A en F-01/F-02 | Cada requestId de A figura en su historial con filtro/estado/URLs y su fila gpu_metrics coincide | 12 solicitudes revisadas; 0 inconsistencias | APROBADO |
| F-05a | Archivo no válido | Texto plano con extensión .png | Rechazo controlado con código INVALID_FILE y servicio disponible | HTTP 422 INVALID_FILE | APROBADO |
| F-05b | Imagen que supera el límite de tamaño | 11 MiB (límite 10 MiB) | Rechazo controlado con código IMAGE_TOO_LARGE y servicio disponible | HTTP 413 IMAGE_TOO_LARGE | APROBADO |
| F-05c | Filtro desconocido | filter=sepia | Rechazo controlado con código INVALID_FILTER y servicio disponible | HTTP 422 INVALID_FILTER | APROBADO |
| F-05d | Parámetros no permitidos | mean radius=1.5; sharpen intensity=9 | Rechazo controlado con código INVALID_FILTER_PARAMETERS y servicio disponible | HTTP 422 INVALID_FILTER_PARAMETERS | APROBADO |
| F-05e | Parámetro fuera de rango | sharpen intensity=9 | Rechazo controlado con código INVALID_FILTER_PARAMETERS y servicio disponible | HTTP 422 INVALID_FILTER_PARAMETERS | APROBADO |
| F-05f | Imagen sobre límite de dimensiones | PNG 5000x8 (límite 4096x4096) | Rechazo IMAGE_TOO_LARGE sin lanzar kernel ni inventar métricas | HTTP 422 IMAGE_TOO_LARGE | APROBADO |
| F-06 | Continuidad tras entradas inválidas | PNG 20x12 válido, ups_prism 0.75 | succeeded: el servicio sigue atendiendo | succeeded | APROBADO |
| F-07 | Fallo provocado y recuperación | Valdok sobre una imagen sin rostros; luego media válida | El fallo queda registrado sin métricas inventadas; el reintento crea otro requestId; la siguiente solicitud válida termina succeeded | fallida=failed/NO_FACE_DETECTED métricas=None; reintento HTTP 202 nuevo id=True; siguiente=succeeded | APROBADO |
| F-08 | Aislamiento con solicitudes simultáneas | A: PNG 48x40 media r=2; B: PNG 40x56 UPS 0.9; 3 c/u | Cada usuario recibe su propio resultado; acceso cruzado 404 | 6/6 resultados correctos; lecturas cruzadas B→A=[404, 404, 404] | APROBADO |
| F-09 | Publicar resultado y consultar el feed | Resultado UPS de A; comunidad pública de prueba | La publicación aparece en el feed de B con la imagen procesada y el autor A | unirse HTTP 201; post HTTP 201; visible en feed de B=True | APROBADO |
| F-10 | Likes y comentarios entre dos sesiones | Post de A del caso F-09 | likes_count=1 (like único por usuario); A ve el comentario de B | likes HTTP 201/201; likes_count=1; comentarios=2 | APROBADO |
| F-11 | Permisos sobre publicaciones, comentarios y solicitudes | Post, comentario y solicitudes de A; sesión de B | B recibe 403/404 en todo; A puede editar su post | B: {'editar post ajeno': 404, 'eliminar post ajeno': 403, 'borrar comentario ajeno': 403, 'leer solicitud ajena': 404, 'reintentar solicitud ajena': 404}; A edita: 200 | APROBADO |
| F-12 | Permisos de Storage y RLS directos | JWT de B contra Supabase (sin pasar por WebFlux) | Todo se rechaza o devuelve vacío; las rutas de Storage solo las escribe WebFlux | {'leer original ajeno': 400, 'subir a carpeta ajena': 400, 'listar solicitudes ajenas': '200 filas=0', 'editar post ajeno (PostgREST)': '200 filas=0', 'avatar_path directo (migración 202612020001)': 403} | APROBADO |
| F-13 | Eliminar publicación propia | Post de A | 204 y el post ya no aparece | DELETE HTTP 204; ausente del feed=True | APROBADO |

## Pasos y evidencia por caso

### F-00 — Autenticación Supabase y perfil
1. Iniciar sesión con correo/contraseña
2. GET /me con el JWT
3. GET /me sin JWT y con JWT falso

Evidencia: `{"usuarioA": "a08803d9-34d7-49fe-93e9-72c75c4ea225", "usuarioB": "ae2865b5-ad96-4927-9d0d-60d6a89fa029"}`

### F-01-mean — Filtro mean: entrada pequeña conocida
1. POST /processing-requests
2. Sondeo hasta estado terminal
3. Descarga del PNG por URL firmada
4. Comparación con la referencia numpy antes del recorte

Evidencia: `{"requestId": "937b9a7a-b87e-4815-8f64-70ddc9e17f54", "sha256": "132f0bfaf48f5b9dcf862cdb7d0577874d214f1899d97e7a5f7c676b8b1dd8b9", "referencia_min": 108.0, "referencia_max": 125.0}`

### F-01-sharpen — Filtro sharpen: entrada pequeña conocida
1. POST /processing-requests
2. Sondeo hasta estado terminal
3. Descarga del PNG por URL firmada
4. Comparación con la referencia numpy antes del recorte

Evidencia: `{"requestId": "053a1457-e496-4d56-947d-922eb09c89f6", "sha256": "07a9db1f745f106f98f28dc5093460b782b3fb5e8a39fa9374fa8ae1b08eccfe", "referencia_min": 44.0, "referencia_max": 197.0}`

### F-01-laplacian — Filtro laplacian: entrada pequeña conocida
1. POST /processing-requests
2. Sondeo hasta estado terminal
3. Descarga del PNG por URL firmada
4. Comparación con la referencia numpy antes del recorte

Evidencia: `{"requestId": "552006f1-db93-4af3-bd8d-3a87b1361832", "sha256": "28eb1615f122f6c367fb03184853fd4cdcd9a26f79a88c9a7b93b2e1ca770d26", "referencia_min": 0.0, "referencia_max": 119.0}`

### F-01-thermal — Filtro thermal: entrada pequeña conocida
1. POST /processing-requests
2. Sondeo hasta estado terminal
3. Descarga del PNG por URL firmada
4. Comparación con la referencia numpy antes del recorte

Evidencia: `{"requestId": "70eba20f-e91a-4ebf-ab55-d1a479839d7a", "sha256": "48819a0f85cb8f7d07dea018ced0f27601bafd39c7e7402c651bf27c87a34c9a", "referencia_min": 40.599998474121094, "referencia_max": 232.0}`

### F-01-duotone — Filtro duotone: entrada pequeña conocida
1. POST /processing-requests
2. Sondeo hasta estado terminal
3. Descarga del PNG por URL firmada
4. Comparación con la referencia numpy antes del recorte

Evidencia: `{"requestId": "41fab893-1770-451f-861e-f5e4aa4140fd", "sha256": "549860b8f448d6d3d428ee0843a30d788ab369ca801474b0c406178a0680e08f", "referencia_min": 72.85953521728516, "referencia_max": 136.20343017578125}`

### F-01-ups_prism — Filtro ups_prism: entrada pequeña conocida
1. POST /processing-requests
2. Sondeo hasta estado terminal
3. Descarga del PNG por URL firmada
4. Comparación con la referencia numpy antes del recorte

Evidencia: `{"requestId": "71f141d2-d5da-44ae-a4c4-960e87a9da08", "sha256": "0c64f00eb54e6b3b81bfb53de13df98402e06815020a1bf725f42b55ef9f73ad", "referencia_min": 25.0, "referencia_max": 226.0}`

### F-02-mean — Filtro mean: imagen representativa
1. Procesar por la API
2. Descargar resultado
3. Comparar con la referencia numpy recortada

Evidencia: `{"requestId": "c3e60242-263a-42bc-a51d-7bd84abfca7d", "miniatura": "docs/evidence/e2e/img/representativa_mean.png"}`

![F-02-mean](img/representativa_mean.png)

### F-02-sharpen — Filtro sharpen: imagen representativa
1. Procesar por la API
2. Descargar resultado
3. Comparar con la referencia numpy recortada

Evidencia: `{"requestId": "ba33140c-320c-422c-899c-e48e60030e1f", "miniatura": "docs/evidence/e2e/img/representativa_sharpen.png"}`

![F-02-sharpen](img/representativa_sharpen.png)

### F-02-laplacian — Filtro laplacian: imagen representativa
1. Procesar por la API
2. Descargar resultado
3. Comparar con la referencia numpy recortada

Evidencia: `{"requestId": "adc8dd87-45a5-4f07-a2fa-10bda58d732e", "miniatura": "docs/evidence/e2e/img/representativa_laplacian.png"}`

![F-02-laplacian](img/representativa_laplacian.png)

### F-02-thermal — Filtro thermal: imagen representativa
1. Procesar por la API
2. Descargar resultado
3. Comparar con la referencia numpy recortada

Evidencia: `{"requestId": "f1b3d6af-17c9-4d8d-a8c2-5ad37f7a0de1", "miniatura": "docs/evidence/e2e/img/representativa_thermal.png"}`

![F-02-thermal](img/representativa_thermal.png)

### F-02-duotone — Filtro duotone: imagen representativa
1. Procesar por la API
2. Descargar resultado
3. Comparar con la referencia numpy recortada

Evidencia: `{"requestId": "5e565208-0771-487b-bbf5-0fb333d3c265", "miniatura": "docs/evidence/e2e/img/representativa_duotone.png"}`

![F-02-duotone](img/representativa_duotone.png)

### F-02-ups_prism — Filtro ups_prism: imagen representativa
1. Procesar por la API
2. Descargar resultado
3. Comparar con la referencia numpy recortada

Evidencia: `{"requestId": "6a5a8092-583d-4d6e-a2b1-7b7c3469e099", "miniatura": "docs/evidence/e2e/img/representativa_ups_prism.png"}`

![F-02-ups_prism](img/representativa_ups_prism.png)

### F-03 — Efecto UPS: región afectada y regla de mezcla
1. Calcular banda=max(2,min(w,h)/20) y filete=max(1,banda/3)
2. Verificar marco azul, filete dorado e interior con franjas
3. Comprobar salida = entrada·(1−a) + color·a por región

Evidencia: `{"requestId": "6a5a8092-583d-4d6e-a2b1-7b7c3469e099"}`

### F-04 — Historial y métricas persistidas
1. GET /processing-requests (A)
2. Consultar processing_requests y gpu_metrics en Supabase
3. Comparar usuario, filtro, rutas, estado y métricas

Evidencia: `{"inconsistencias": []}`

### F-05a — Archivo no válido
1. POST /processing-requests con la entrada inválida

Evidencia: `{"http": 422, "codigo": "INVALID_FILE"}`

### F-05b — Imagen que supera el límite de tamaño
1. POST /processing-requests con la entrada inválida

Evidencia: `{"http": 413, "codigo": "IMAGE_TOO_LARGE"}`

### F-05c — Filtro desconocido
1. POST /processing-requests con la entrada inválida

Evidencia: `{"http": 422, "codigo": "INVALID_FILTER"}`

### F-05d — Parámetros no permitidos
1. POST /processing-requests con la entrada inválida

Evidencia: `{"http": 422, "codigo": "INVALID_FILTER_PARAMETERS"}`

### F-05e — Parámetro fuera de rango
1. POST /processing-requests con la entrada inválida

Evidencia: `{"http": 422, "codigo": "INVALID_FILTER_PARAMETERS"}`

### F-05f — Imagen sobre límite de dimensiones
1. POST /processing-requests
2. Sondeo del estado

Evidencia: `{}`

### F-06 — Continuidad tras entradas inválidas
1. Procesar una solicitud válida inmediatamente después de F-05

Evidencia: `{"requestId": "94953afd-9e2f-4e22-82af-b4f84a74980f"}`

### F-07 — Fallo provocado y recuperación
1. Procesar valdok sin rostro
2. Verificar failed NO_FACE_DETECTED y métricas nulas
3. Reintentar por /retry (nuevo requestId)
4. Procesar una solicitud válida

Evidencia: `{"fallida": "569a70ce-6b67-4343-83ab-a21a57baa0e2", "reintento": "0e9ec055-57f5-4fb1-95d9-f2da7398ea87", "valida": "1788d2f0-32f4-4fa4-a6dd-e77db8ae54e1"}`

### F-08 — Aislamiento con solicitudes simultáneas
1. Enviar las 6 solicitudes en paralelo desde dos sesiones
2. Esperar y descargar cada resultado
3. Comparar cada resultado con la referencia de su propia imagen
4. Intentar leer la solicitud del otro usuario

Evidencia: `{"requestIds": ["684258c3-0be1-402a-8ecc-91201e54d810", "edc5770d-d29b-41f2-be59-e0e8a8ac83b6", "d14b1a29-4de9-4ab9-92fe-1443efc06770", "814d34f1-11df-49c8-9e5c-fe276f8cef23", "a9782ffc-de2d-4dcd-a32e-7e8c09e0d7dc", "d720a366-906d-4d31-86aa-e020014af474"], "problemas": []}`

### F-09 — Publicar resultado y consultar el feed
1. A crea o reutiliza la comunidad pública
2. B se une
3. A publica su resultado
4. B consulta /feed

Evidencia: `{"post": "ae5f8d71-023b-4c54-873b-48afb7b792af", "comunidad": "df7fc5ca-dc2f-4843-833a-0760e9c18c2a", "requestId": "97c04ca4-ee07-493b-b634-fe0ee5ecebd4", "campos_feed": ["author_avatar_path", "author_avatar_url", "author_display_name", "author_id", "author_username", "caption", "comments_count", "community_id", "community_name", "community_slug", "community_visibility", "filter_code", "id", "image_url", "is_liked", "likes_count", "processing_request_id", "published_at", "result_path", "updated_at"]}`

### F-10 — Likes y comentarios entre dos sesiones
1. B da like dos veces
2. B comenta
3. A consulta el feed y los comentarios

Evidencia: `{"post": "ae5f8d71-023b-4c54-873b-48afb7b792af"}`

### F-11 — Permisos sobre publicaciones, comentarios y solicitudes
1. B intenta editar y eliminar el post de A
2. B intenta borrar el comentario de A
3. B intenta leer y reintentar una solicitud de A
4. A edita su propio post

Evidencia: `{"post": "ae5f8d71-023b-4c54-873b-48afb7b792af"}`

### F-12 — Permisos de Storage y RLS directos
1. B lee el original de A en Storage
2. B sube un archivo a la carpeta de A
3. B consulta processing_requests de A por PostgREST
4. B cambia el caption del post de A por PostgREST
5. A cambia su avatar_path directamente por PostgREST

Evidencia: `{"avatar_bloqueado": true}`

### F-13 — Eliminar publicación propia
1. A elimina su post
2. B consulta el feed

Evidencia: `{}`
