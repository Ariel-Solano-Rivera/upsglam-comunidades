"""Validación funcional extremo a extremo contra WebFlux, Supabase real y la GPU.

Usa la misma API REST que la APK (Supabase Auth + /api/v1). Cada caso registra entrada,
pasos, resultado esperado, resultado obtenido y evidencia (requestId, códigos, hashes) en
docs/evidence/e2e/. Las imágenes de resultado se comparan contra la referencia numpy de
gpu-service/tests/reference.py, independiente de CUDA.

Ejecutar dentro de la imagen de validación (ver validation/README.md):
    python validation/e2e_validation.py
"""

from __future__ import annotations

import concurrent.futures
import hashlib
import io
import json
import os
import sys
import time
import traceback
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable

import numpy as np
from PIL import Image

from common import ROOT, HttpResult, json_request, load_env, load_users, multipart, request, service_headers, sign_in

sys.path.insert(0, str(ROOT / "gpu-service" / "tests"))
import reference as ref  # noqa: E402

ENV = load_env()
API = os.environ.get("BASE_URL", "http://host.docker.internal:8080").rstrip("/") + "/api/v1"
SUPABASE = ENV["SUPABASE_URL"].rstrip("/")
OUT = ROOT / "docs" / "evidence" / "e2e"
IMG = OUT / "img"
PARAMS = {
    "mean": {"radius": 2},
    "sharpen": {"intensity": 0.5},
    "laplacian": {"intensity": 1.0},
    "thermal": {"intensity": 0.8},
    "duotone": {"intensity": 0.7, "lowColor": "#001F54", "highColor": "#FFC629"},
    "ups_prism": {"intensity": 0.75},
}
COMMUNITY_NAME = "Pruebas automatizadas UPSGlam"


# --------------------------------------------------------------------------- registro
class Report:
    def __init__(self) -> None:
        self.cases: list[dict[str, Any]] = []
        self.request_ids: dict[str, list[str]] = {}

    def add(self, case_id: str, title: str, entrada: str, pasos: list[str], esperado: str,
            obtenido: str, ok: bool, evidencia: dict[str, Any] | None = None) -> None:
        status = "APROBADO" if ok else "FALLIDO"
        print(f"[{status}] {case_id} {title}: {obtenido}")
        self.cases.append({
            "id": case_id, "titulo": title, "entrada": entrada, "pasos": pasos, "esperado": esperado,
            "obtenido": obtenido, "resultado": status, "evidencia": evidencia or {},
        })

    def track(self, group: str, request_id: str) -> None:
        self.request_ids.setdefault(group, []).append(request_id)


REPORT = Report()


def guarded(case_id: str, title: str, entrada: str, pasos: list[str], esperado: str):
    """Ejecuta un caso; una excepción se registra como fallo sin detener la validación."""
    def decorator(fn: Callable[[], tuple[str, bool, dict[str, Any]]]):
        try:
            obtenido, ok, evidencia = fn()
        except Exception as error:  # noqa: BLE001 - se documenta el fallo real
            obtenido, ok, evidencia = f"Excepción: {error}", False, {"traza": traceback.format_exc()[-1500:]}
        REPORT.add(case_id, title, entrada, pasos, esperado, obtenido, ok, evidencia)
        return fn
    return decorator


# --------------------------------------------------------------------------- utilidades
def png_bytes(pixels: np.ndarray) -> bytes:
    buffer = io.BytesIO()
    Image.fromarray(pixels.astype(np.uint8), mode="RGB").save(buffer, format="PNG")
    return buffer.getvalue()


def decode(png: bytes) -> np.ndarray:
    return np.asarray(Image.open(io.BytesIO(png)).convert("RGB"))


def textured(height: int, width: int, low: int, high: int, seed: int) -> np.ndarray:
    return np.random.default_rng(seed).integers(low, high + 1, size=(height, width, 3), dtype=np.uint8)


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


class Session:
    def __init__(self, label: str, account: dict[str, str]):
        data = sign_in(ENV, account["email"], account["password"])
        self.label = label
        self.email = account["email"]
        self.user_id = data["user_id"]
        self.token = data["token"]

    @property
    def auth(self) -> dict[str, str]:
        return {"Authorization": f"Bearer {self.token}"}

    def api(self, method: str, path: str, payload: Any = None) -> HttpResult:
        return json_request(method, API + path, payload, headers=self.auth)

    def submit(self, content: bytes, filter_code: str, parameters: dict | None, filename="foto.png",
               content_type="image/png") -> HttpResult:
        fields = {"filter": filter_code}
        if parameters is not None:
            fields["parameters"] = json.dumps(parameters)
        body, ctype = multipart(fields, {"file": (filename, content, content_type)})
        return request("POST", API + "/processing-requests", headers={**self.auth, "Content-Type": ctype},
                       body=body, timeout=90)

    def wait(self, request_id: str, timeout: float = 120) -> dict[str, Any]:
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            result = self.api("GET", f"/processing-requests/{request_id}")
            if result.status == 200 and result.json()["status"] in ("succeeded", "failed", "rejected"):
                return result.json()
            time.sleep(0.5)
        raise TimeoutError(f"{request_id} no terminó en {timeout} s")

    def process(self, content: bytes, filter_code: str, parameters: dict, group: str) -> tuple[dict, bytes | None]:
        created = self.submit(content, filter_code, parameters)
        if created.status != 202:
            raise RuntimeError(f"HTTP {created.status} {created.code()}")
        request_id = created.json()["requestId"]
        REPORT.track(group, request_id)
        job = self.wait(request_id)
        result = None
        if job["status"] == "succeeded":
            download = request("GET", job["resultUrl"], timeout=60)
            result = download.body if download.status == 200 else None
        return job, result


def metrics_ok(job: dict[str, Any], width: int, height: int) -> tuple[bool, str]:
    m = job.get("metrics") or {}
    grid = (-(-width // 16), -(-height // 16), 1)
    product = m.get("block_x", 0) * m.get("block_y", 0) * m.get("block_z", 0) * m.get("grid_x", 0) \
        * m.get("grid_y", 0) * m.get("grid_z", 0)
    checks = [
        m.get("request_id") == job["requestId"],
        (m.get("width"), m.get("height")) == (width, height),
        (m.get("block_x"), m.get("block_y"), m.get("block_z")) == (16, 16, 1),
        (m.get("grid_x"), m.get("grid_y"), m.get("grid_z")) == grid,
        m.get("threads_launched") == product,
        isinstance(m.get("gpu_time_ms"), (int, float)) and m["gpu_time_ms"] > 0,
    ]
    detail = (f"{width}x{height}, bloque 16x16x1, grid {grid[0]}x{grid[1]}x1, hilos {m.get('threads_launched')}, "
              f"kernel {m.get('gpu_time_ms', 0):.4f} ms")
    return all(checks), detail


def compare(result_png: bytes, expected: np.ndarray) -> int:
    return int(np.abs(decode(result_png).astype(np.int32) - expected.astype(np.int32)).max())


def save_thumb(name: str, png: bytes, side: int = 256) -> str:
    image = Image.open(io.BytesIO(png)).convert("RGB")
    image.thumbnail((side, side))
    path = IMG / f"{name}.png"
    image.save(path)
    return str(path.relative_to(ROOT)).replace("\\", "/")


# --------------------------------------------------------------------------- casos
def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    IMG.mkdir(parents=True, exist_ok=True)
    users = load_users()["functional"]
    a, b = Session("A", users[0]), Session("B", users[1])
    started = datetime.now(timezone.utc)
    ctx: dict[str, Any] = {}

    @guarded("F-00", "Autenticación Supabase y perfil", "Cuentas A y B (Supabase Auth)",
             ["Iniciar sesión con correo/contraseña", "GET /me con el JWT", "GET /me sin JWT y con JWT falso"],
             "Perfil propio para cada usuario; 401 AUTH_REQUIRED sin sesión")
    def _auth():
        me_a, me_b = a.api("GET", "/me"), b.api("GET", "/me")
        anonymous = json_request("GET", API + "/me")
        forged = json_request("GET", API + "/me", headers={"Authorization": "Bearer eyJhbGciOiJIUzI1NiJ9.e30.x"})
        ok = (me_a.status == me_b.status == 200 and me_a.json()["id"] == a.user_id
              and me_b.json()["id"] == b.user_id and anonymous.status == forged.status == 401
              and anonymous.code() == "AUTH_REQUIRED")
        return (f"/me A={me_a.status}, B={me_b.status}; sin token={anonymous.status}, token falso={forged.status}",
                ok, {"usuarioA": a.user_id, "usuarioB": b.user_id})

    # ---- seis filtros con entrada pequeña conocida (antes del recorte)
    small = textured(12, 20, 100, 140, seed=7)
    for code, params in PARAMS.items():
        @guarded(f"F-01-{code}", f"Filtro {code}: entrada pequeña conocida",
                 f"PNG 20x12 de bajo contraste (100..140, semilla 7), parámetros {params}",
                 ["POST /processing-requests", "Sondeo hasta estado terminal", "Descarga del PNG por URL firmada",
                  "Comparación con la referencia numpy antes del recorte"],
                 "succeeded; |GPU − referencia| ≤ 1 en todos los píxeles; referencia dentro de [0,255]")
        def _small(code=code, params=params):
            expected = ref.reference(code, small, params)
            in_range = bool(expected.min() >= 0 and expected.max() <= 255)
            job, png = a.process(png_bytes(small), code, params, "filtros")
            if job["status"] != "succeeded" or png is None:
                return f"{job['status']} {job.get('errorCode')}", False, {"requestId": job["requestId"]}
            diff = compare(png, np.trunc(expected))
            good_metrics, detail = metrics_ok(job, 20, 12)
            return (f"diferencia máx {diff}; referencia en rango={in_range}; {detail}",
                    diff <= 1 and in_range and good_metrics,
                    {"requestId": job["requestId"], "sha256": sha(png),
                     "referencia_min": float(expected.min()), "referencia_max": float(expected.max())})

    # ---- imagen representativa (logo 1024x1024) con los seis filtros
    logo = Image.open(ROOT / "logo" / "logo.png").convert("RGB")
    logo_pixels = np.asarray(logo)
    logo_png = png_bytes(logo_pixels)
    ctx["ups_job"] = None
    for code, params in PARAMS.items():
        @guarded(f"F-02-{code}", f"Filtro {code}: imagen representativa",
                 f"logo/logo.png convertido a RGB {logo.width}x{logo.height}, parámetros {params}",
                 ["Procesar por la API", "Descargar resultado", "Comparar con la referencia numpy recortada"],
                 "succeeded; diferencia ≤ 1; métricas coherentes con el tamaño")
        def _representative(code=code, params=params):
            job, png = a.process(logo_png, code, params, "representativas")
            if job["status"] != "succeeded" or png is None:
                return f"{job['status']} {job.get('errorCode')}", False, {"requestId": job["requestId"]}
            diff = compare(png, ref.to_u8(ref.reference(code, logo_pixels, params)))
            good_metrics, detail = metrics_ok(job, logo.width, logo.height)
            if code == "ups_prism":
                ctx["ups_job"], ctx["ups_png"] = job, png
            return (f"diferencia máx {diff}; {detail}", diff <= 1 and good_metrics,
                    {"requestId": job["requestId"], "miniatura": save_thumb(f"representativa_{code}", png)})

    @guarded("F-03", "Efecto UPS: región afectada y regla de mezcla",
             "Resultado UPS Prisma de la imagen representativa (a=0.75)",
             ["Calcular banda=max(2,min(w,h)/20) y filete=max(1,banda/3)",
              "Verificar marco azul, filete dorado e interior con franjas",
              "Comprobar salida = entrada·(1−a) + color·a por región"],
             "Cada región coincide con la regla (tolerancia 1)")
    def _ups_region():
        job, png = ctx.get("ups_job"), ctx.get("ups_png")
        if not job:
            return "sin resultado UPS previo", False, {}
        out = decode(png).astype(int)
        h, w, _ = logo_pixels.shape
        blue_frame, gold_rule, interior = ref.ups_regions(w, h)
        a_ = 0.75
        src = logo_pixels.astype(np.float32)
        frame_exp = ref.to_u8(src * (1 - a_) + ref.BLUE * a_).astype(int)
        gold_exp = ref.to_u8(src * (1 - a_) + ref.GOLD * a_).astype(int)
        full_exp = ref.to_u8(ref.ups_prism(logo_pixels, a_)).astype(int)
        d_frame = int(np.abs(out[blue_frame] - frame_exp[blue_frame]).max())
        d_gold = int(np.abs(out[gold_rule] - gold_exp[gold_rule]).max())
        d_interior = int(np.abs(out[interior] - full_exp[interior]).max())
        band = max(2, min(w, h) // 20)
        return (f"banda {band}px, filete {max(1, band // 3)}px; marco={blue_frame.mean():.1%} de píxeles, "
                f"interior={interior.mean():.1%}; diferencias marco={d_frame}, filete={d_gold}, interior={d_interior}",
                max(d_frame, d_gold, d_interior) <= 1, {"requestId": job["requestId"]})

    # ---- historial y métricas persistidas en Supabase
    @guarded("F-04", "Historial y métricas persistidas", "Solicitudes creadas por A en F-01/F-02",
             ["GET /processing-requests (A)", "Consultar processing_requests y gpu_metrics en Supabase",
              "Comparar usuario, filtro, rutas, estado y métricas"],
             "Cada requestId de A figura en su historial con filtro/estado/URLs y su fila gpu_metrics coincide")
    def _history():
        history = a.api("GET", "/processing-requests").json()
        by_id = {item["requestId"]: item for item in history}
        ids = REPORT.request_ids.get("filtros", []) + REPORT.request_ids.get("representativas", [])
        problems = []
        for rid in ids:
            item = by_id.get(rid)
            row = json_request("GET", f"{SUPABASE}/rest/v1/processing_requests?id=eq.{rid}&select=*",
                               headers=service_headers(ENV["SUPABASE_SERVICE_ROLE_KEY"])).json()
            metric = json_request("GET", f"{SUPABASE}/rest/v1/gpu_metrics?request_id=eq.{rid}&select=*",
                                  headers=service_headers(ENV["SUPABASE_SERVICE_ROLE_KEY"])).json()
            if not item or not row or not metric:
                problems.append(f"{rid}: falta historial/fila/métrica")
                continue
            row, metric = row[0], metric[0]
            if row["user_id"] != a.user_id or row["status"] != "succeeded" or not row["result_path"] \
                    or not row["original_path"].startswith(f"{a.user_id}/{rid}/"):
                problems.append(f"{rid}: fila inconsistente")
            if abs(metric["gpu_time_ms"] - item["metrics"]["gpu_time_ms"]) > 1e-9 or not item.get("originalUrl") \
                    or not item.get("resultUrl") or item["filter"] != row["filter_code"]:
                problems.append(f"{rid}: historial no coincide con la base")
        return (f"{len(ids)} solicitudes revisadas; {len(problems)} inconsistencias", not problems and bool(ids),
                {"inconsistencias": problems[:10]})

    # ---- entradas inválidas y continuidad
    def invalid_case(case_id, title, entrada, make, expected_codes):
        @guarded(case_id, title, entrada, ["POST /processing-requests con la entrada inválida"],
                 f"Rechazo controlado con código {' o '.join(expected_codes)} y servicio disponible")
        def _case():
            result = make()
            code = result.code()
            ok = result.status in (400, 413, 422) and code in expected_codes
            return f"HTTP {result.status} {code}", ok, {"http": result.status, "codigo": code}

    invalid_case("F-05a", "Archivo no válido", "Texto plano con extensión .png",
                 lambda: a.submit(b"esto no es una imagen", "mean", {"radius": 1}, "falso.png"), ["INVALID_FILE"])
    big = os.urandom(11 * 1024 * 1024)
    invalid_case("F-05b", "Imagen que supera el límite de tamaño", "11 MiB (límite 10 MiB)",
                 lambda: a.submit(b"\x89PNG\r\n\x1a\n" + big, "mean", {"radius": 1}), ["IMAGE_TOO_LARGE"])
    invalid_case("F-05c", "Filtro desconocido", "filter=sepia",
                 lambda: a.submit(png_bytes(small), "sepia", {}), ["INVALID_FILTER"])
    invalid_case("F-05d", "Parámetros no permitidos", "mean radius=1.5; sharpen intensity=9",
                 lambda: a.submit(png_bytes(small), "mean", {"radius": 1.5}), ["INVALID_FILTER_PARAMETERS"])
    invalid_case("F-05e", "Parámetro fuera de rango", "sharpen intensity=9",
                 lambda: a.submit(png_bytes(small), "sharpen", {"intensity": 9}), ["INVALID_FILTER_PARAMETERS"])

    @guarded("F-05f", "Imagen sobre límite de dimensiones", "PNG 5000x8 (límite 4096x4096)",
             ["POST /processing-requests", "Sondeo del estado"],
             "Rechazo IMAGE_TOO_LARGE sin lanzar kernel ni inventar métricas")
    def _dims():
        result = a.submit(png_bytes(np.zeros((8, 5000, 3), np.uint8)), "mean", {"radius": 1})
        if result.status == 202:
            job = a.wait(result.json()["requestId"])
            REPORT.track("invalidas", job["requestId"])
            ok = job["status"] in ("failed", "rejected") and job.get("errorCode") == "IMAGE_TOO_LARGE" \
                and not job.get("metrics")
            return f"aceptada y luego {job['status']} {job.get('errorCode')}; métricas={job.get('metrics')}", ok, \
                {"requestId": job["requestId"]}
        return f"HTTP {result.status} {result.code()}", result.code() == "IMAGE_TOO_LARGE", {}

    @guarded("F-06", "Continuidad tras entradas inválidas", "PNG 20x12 válido, ups_prism 0.75",
             ["Procesar una solicitud válida inmediatamente después de F-05"],
             "succeeded: el servicio sigue atendiendo")
    def _continuity():
        job, png = a.process(png_bytes(small), "ups_prism", {"intensity": 0.75}, "recuperacion")
        return f"{job['status']}", job["status"] == "succeeded" and png is not None, {"requestId": job["requestId"]}

    # ---- fallo y recuperación (fallo previo al kernel, métricas no disponibles)
    @guarded("F-07", "Fallo provocado y recuperación", "Valdok sobre una imagen sin rostros; luego media válida",
             ["Procesar valdok sin rostro", "Verificar failed NO_FACE_DETECTED y métricas nulas",
              "Reintentar por /retry (nuevo requestId)", "Procesar una solicitud válida"],
             "El fallo queda registrado sin métricas inventadas; el reintento crea otro requestId; la siguiente "
             "solicitud válida termina succeeded")
    def _recovery():
        failed, _ = a.process(png_bytes(np.full((64, 64, 3), 120, np.uint8)), "valdok", {"intensity": 1.0},
                              "recuperacion")
        retry = a.api("POST", f"/processing-requests/{failed['requestId']}/retry")
        retry_id = retry.json().get("requestId") if retry.status == 202 else None
        if retry_id:
            REPORT.track("recuperacion", retry_id)
            a.wait(retry_id)
        ok_job, png = a.process(png_bytes(small), "mean", {"radius": 1}, "recuperacion")
        ok = (failed["status"] == "failed" and failed.get("errorCode") == "NO_FACE_DETECTED"
              and not failed.get("metrics") and retry_id not in (None, failed["requestId"])
              and ok_job["status"] == "succeeded")
        return (f"fallida={failed['status']}/{failed.get('errorCode')} métricas={failed.get('metrics')}; "
                f"reintento HTTP {retry.status} nuevo id={bool(retry_id)}; siguiente={ok_job['status']}", ok,
                {"fallida": failed["requestId"], "reintento": retry_id, "valida": ok_job["requestId"]})

    # ---- aislamiento concurrente entre dos usuarios
    @guarded("F-08", "Aislamiento con solicitudes simultáneas", "A: PNG 48x40 media r=2; B: PNG 40x56 UPS 0.9; 3 c/u",
             ["Enviar las 6 solicitudes en paralelo desde dos sesiones", "Esperar y descargar cada resultado",
              "Comparar cada resultado con la referencia de su propia imagen",
              "Intentar leer la solicitud del otro usuario"],
             "Cada usuario recibe su propio resultado; acceso cruzado 404")
    def _isolation():
        img_a, img_b = textured(40, 48, 0, 255, 31), textured(56, 40, 0, 255, 32)
        exp_a = ref.to_u8(ref.mean(img_a, 2))
        exp_b = ref.to_u8(ref.ups_prism(img_b, 0.9))
        tasks = [(a, img_a, "mean", {"radius": 2}, exp_a)] * 3 + [(b, img_b, "ups_prism", {"intensity": 0.9}, exp_b)] * 3
        with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
            futures = [pool.submit(s.process, png_bytes(img), f, p, f"aislamiento_{s.label}") for s, img, f, p, _ in tasks]
            outcomes = [future.result() for future in futures]
        problems = []
        for (session, _, _, _, expected), (job, png) in zip(tasks, outcomes):
            if job["status"] != "succeeded" or png is None or compare(png, expected) > 1:
                problems.append(f"{session.label}:{job['requestId']}")
        cross = [b.api("GET", f"/processing-requests/{job['requestId']}").status
                 for (session, *_), (job, _) in zip(tasks, outcomes) if session is a]
        ok = not problems and all(code == 404 for code in cross)
        return (f"{6 - len(problems)}/6 resultados correctos; lecturas cruzadas B→A={cross}", ok,
                {"requestIds": [job["requestId"] for job, _ in outcomes], "problemas": problems})

    # ---- comunidad, publicación, feed, likes y comentarios
    @guarded("F-09", "Publicar resultado y consultar el feed", "Resultado UPS de A; comunidad pública de prueba",
             ["A crea o reutiliza la comunidad pública", "B se une", "A publica su resultado", "B consulta /feed"],
             "La publicación aparece en el feed de B con la imagen procesada y el autor A")
    def _publish():
        listed = a.api("GET", f"/communities?search={COMMUNITY_NAME.replace(' ', '%20')}").json()
        community = next((c for c in listed if c["name"] == COMMUNITY_NAME), None)
        if community is None:
            created = a.api("POST", "/communities", {"name": COMMUNITY_NAME, "description":
                            "Comunidad creada por validation/e2e_validation.py", "category": "Tecnología",
                            "visibility": "public"})
            if created.status != 201:
                return f"crear comunidad HTTP {created.status} {created.code()}", False, {}
            community = created.json()
        ctx["community"] = community["id"]
        joined = b.api("POST", f"/communities/{community['id']}/memberships")
        job, _ = a.process(png_bytes(small), "ups_prism", {"intensity": 0.75}, "publicacion")
        post = a.api("POST", "/posts", {"communityId": community["id"], "processingRequestId": job["requestId"],
                                         "caption": "Validación automática"})
        if post.status != 201:
            return f"publicar HTTP {post.status} {post.code()}", False, {}
        ctx["post"] = post.json()["id"]
        feed_b = b.api("GET", "/feed").json()
        seen = next((p for p in feed_b if p["id"] == ctx["post"]), None)
        ok = seen is not None and seen.get("author_id") == a.user_id and bool(seen.get("image_url") or
                                                                               seen.get("result_url"))
        return (f"unirse HTTP {joined.status}; post HTTP {post.status}; visible en feed de B={seen is not None}",
                ok, {"post": ctx["post"], "comunidad": community["id"], "requestId": job["requestId"],
                     "campos_feed": sorted(seen.keys()) if seen else []})

    @guarded("F-10", "Likes y comentarios entre dos sesiones", "Post de A del caso F-09",
             ["B da like dos veces", "B comenta", "A consulta el feed y los comentarios"],
             "likes_count=1 (like único por usuario); A ve el comentario de B")
    def _social():
        post = ctx["post"]
        first, second = b.api("POST", f"/posts/{post}/likes"), b.api("POST", f"/posts/{post}/likes")
        comment = b.api("POST", f"/posts/{post}/comments", {"body": "Comentario de B"})
        ctx["comment_b"] = comment.json().get("id") if comment.status == 201 else None
        own = a.api("POST", f"/posts/{post}/comments", {"body": "Comentario de A"})
        ctx["comment_a"] = own.json().get("id") if own.status == 201 else None
        seen = next(p for p in a.api("GET", "/feed").json() if p["id"] == post)
        comments = a.api("GET", f"/posts/{post}/comments").json()
        ok = (first.status in (200, 201, 204) and second.status in (200, 201, 204) and seen["likes_count"] == 1
              and any(c.get("body") == "Comentario de B" for c in comments))
        return (f"likes HTTP {first.status}/{second.status}; likes_count={seen['likes_count']}; "
                f"comentarios={len(comments)}", ok, {"post": post})

    @guarded("F-11", "Permisos sobre publicaciones, comentarios y solicitudes",
             "Post, comentario y solicitudes de A; sesión de B",
             ["B intenta editar y eliminar el post de A", "B intenta borrar el comentario de A",
              "B intenta leer y reintentar una solicitud de A", "A edita su propio post"],
             "B recibe 403/404 en todo; A puede editar su post")
    def _permissions():
        post = ctx["post"]
        rid = REPORT.request_ids["publicacion"][0]
        attempts = {
            "editar post ajeno": b.api("PATCH", f"/posts/{post}", {"caption": "hackeado"}).status,
            "eliminar post ajeno": b.api("DELETE", f"/posts/{post}").status,
            "borrar comentario ajeno": b.api("DELETE", f"/comments/{ctx['comment_a']}").status,
            "leer solicitud ajena": b.api("GET", f"/processing-requests/{rid}").status,
            "reintentar solicitud ajena": b.api("POST", f"/processing-requests/{rid}/retry").status,
        }
        own_edit = a.api("PATCH", f"/posts/{post}", {"caption": "Editado por su autor"})
        still = next(p for p in a.api("GET", "/feed").json() if p["id"] == post)
        ok = all(code in (403, 404) for code in attempts.values()) and own_edit.status == 200 \
            and still["caption"] == "Editado por su autor"
        return f"B: {attempts}; A edita: {own_edit.status}", ok, {"post": post}

    @guarded("F-12", "Permisos de Storage y RLS directos", "JWT de B contra Supabase (sin pasar por WebFlux)",
             ["B lee el original de A en Storage", "B sube un archivo a la carpeta de A",
              "B consulta processing_requests de A por PostgREST", "B cambia el caption del post de A por PostgREST",
              "A cambia su avatar_path directamente por PostgREST"],
             "Todo se rechaza o devuelve vacío; las rutas de Storage solo las escribe WebFlux")
    def _storage():
        rid = REPORT.request_ids["publicacion"][0]
        row = json_request("GET", f"{SUPABASE}/rest/v1/processing_requests?id=eq.{rid}&select=original_path",
                           headers=service_headers(ENV["SUPABASE_SERVICE_ROLE_KEY"])).json()[0]
        anon = {"apikey": ENV["SUPABASE_ANON_KEY"]}
        read = request("GET", f"{SUPABASE}/storage/v1/object/authenticated/originals/{row['original_path']}",
                       headers={**anon, **b.auth})
        upload = request("POST", f"{SUPABASE}/storage/v1/object/originals/{a.user_id}/intruso.png",
                         headers={**anon, **b.auth, "Content-Type": "image/png"}, body=png_bytes(small))
        rows = json_request("GET", f"{SUPABASE}/rest/v1/processing_requests?user_id=eq.{a.user_id}&select=id",
                            headers={**anon, **b.auth})
        patch = json_request("PATCH", f"{SUPABASE}/rest/v1/posts?id=eq.{ctx['post']}", {"caption": "RLS roto"},
                             headers={**anon, **b.auth, "Prefer": "return=representation"})
        avatar = json_request("PATCH", f"{SUPABASE}/rest/v1/profiles?id=eq.{a.user_id}",
                              {"avatar_path": f"{b.user_id}/foto.png"},
                              headers={**anon, **a.auth, "Prefer": "return=representation"})
        avatar_blocked = avatar.status in (401, 403) or (avatar.status == 200 and avatar.json() == [])
        if not avatar_blocked:  # deja la cuenta de prueba como estaba
            json_request("PATCH", f"{SUPABASE}/rest/v1/profiles?id=eq.{a.user_id}", {"avatar_path": None},
                         headers=service_headers(ENV["SUPABASE_SERVICE_ROLE_KEY"]))
        results = {
            "leer original ajeno": read.status,
            "subir a carpeta ajena": upload.status,
            "listar solicitudes ajenas": f"{rows.status} filas={len(rows.json() or []) if rows.status == 200 else '-'}",
            "editar post ajeno (PostgREST)": f"{patch.status} filas={len(patch.json() or []) if patch.status == 200 else '-'}",
            "avatar_path directo (migración 202612020001)": avatar.status,
        }
        ok = (read.status != 200 and upload.status not in (200, 201)
              and rows.status == 200 and rows.json() == []
              and (patch.status in (401, 403) or (patch.status == 200 and patch.json() == []))
              and avatar_blocked)
        return str(results), ok, {"avatar_bloqueado": avatar_blocked}

    @guarded("F-13", "Eliminar publicación propia", "Post de A", ["A elimina su post", "B consulta el feed"],
             "204 y el post ya no aparece")
    def _delete():
        deleted = a.api("DELETE", f"/posts/{ctx['post']}")
        gone = all(p["id"] != ctx["post"] for p in b.api("GET", "/feed").json())
        return f"DELETE HTTP {deleted.status}; ausente del feed={gone}", deleted.status == 204 and gone, {}

    finished = datetime.now(timezone.utc)
    summary = {
        "inicio": started.isoformat(), "fin": finished.isoformat(), "api": API,
        "aprobados": sum(c["resultado"] == "APROBADO" for c in REPORT.cases),
        "fallidos": sum(c["resultado"] == "FALLIDO" for c in REPORT.cases),
        "casos": REPORT.cases, "requestIds": REPORT.request_ids,
    }
    (OUT / "report.json").write_text(json.dumps(summary, indent=2, ensure_ascii=False), encoding="utf-8")
    write_markdown(summary)
    print(f"\n{summary['aprobados']} aprobados, {summary['fallidos']} fallidos -> docs/evidence/e2e/")


def write_markdown(summary: dict[str, Any]) -> None:
    lines = [
        "# Validación funcional extremo a extremo (generada)",
        "",
        f"- Inicio: {summary['inicio']}  ·  Fin: {summary['fin']}",
        f"- API: `{summary['api']}` (WebFlux) con Supabase Auth/PostgreSQL/Storage reales y PyCUDA en GPU",
        f"- Resultado: **{summary['aprobados']} aprobados, {summary['fallidos']} fallidos**",
        "- Generado por `validation/e2e_validation.py`; no editar a mano. Datos crudos en `report.json`.",
        "",
        "| ID | Caso | Entrada | Esperado | Obtenido | Resultado |",
        "|---|---|---|---|---|---|",
    ]
    for case in summary["casos"]:
        cells = [case["id"], case["titulo"], case["entrada"], case["esperado"], case["obtenido"], case["resultado"]]
        lines.append("| " + " | ".join(str(c).replace("|", "\\|").replace("\n", " ") for c in cells) + " |")
    lines += ["", "## Pasos y evidencia por caso", ""]
    for case in summary["casos"]:
        lines.append(f"### {case['id']} — {case['titulo']}")
        lines += [f"{i}. {step}" for i, step in enumerate(case["pasos"], 1)]
        evidence = {k: v for k, v in case["evidencia"].items() if k != "traza"}
        lines += ["", f"Evidencia: `{json.dumps(evidence, ensure_ascii=False)}`", ""]
        if "miniatura" in case["evidencia"]:
            lines += [f"![{case['id']}](img/{Path(case['evidencia']['miniatura']).name})", ""]
    (OUT / "REPORTE.md").write_text("\n".join(lines), encoding="utf-8")


if __name__ == "__main__":
    main()
