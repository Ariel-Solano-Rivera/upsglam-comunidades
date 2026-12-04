"""Utilidades compartidas por la validación funcional y el análisis de carga.

Solo biblioteca estándar: lee `.env`, llama a Supabase y al backend WebFlux. Nunca imprime
claves ni tokens.
"""

from __future__ import annotations

import json
import os
import urllib.error
import urllib.request
import uuid
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
USERS_FILE = ROOT / "load-tests" / ".users.local.json"


def load_env(path: Path = ROOT / ".env") -> dict[str, str]:
    values: dict[str, str] = {}
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                key, value = line.split("=", 1)
                values[key.strip()] = value.strip().strip('"')
    # Las variables del proceso tienen prioridad (útil dentro de Docker).
    values.update({k: v for k, v in os.environ.items() if k.startswith(("SUPABASE_", "BASE_URL", "GPU_"))})
    return values


class HttpResult:
    def __init__(self, status: int, body: bytes, headers: dict[str, str]):
        self.status = status
        self.body = body
        self.headers = headers

    def json(self) -> Any:
        return json.loads(self.body.decode("utf-8")) if self.body else None

    def code(self) -> str | None:
        try:
            data = self.json()
        except (ValueError, UnicodeDecodeError):
            return None
        if not isinstance(data, dict):
            return None
        # WebFlux responde {"code": ...}; FastAPI anida el error en {"detail": {"code": ...}}.
        if isinstance(data.get("detail"), dict):
            return data["detail"].get("code")
        return data.get("code")


def request(method: str, url: str, *, headers: dict[str, str] | None = None, body: bytes | None = None,
            timeout: float = 60) -> HttpResult:
    req = urllib.request.Request(url, data=body, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as response:
            return HttpResult(response.status, response.read(), dict(response.headers))
    except urllib.error.HTTPError as error:
        return HttpResult(error.code, error.read(), dict(error.headers or {}))


def json_request(method: str, url: str, payload: Any = None, headers: dict[str, str] | None = None,
                 timeout: float = 60) -> HttpResult:
    all_headers = {"Content-Type": "application/json", "Accept": "application/json", **(headers or {})}
    body = None if payload is None else json.dumps(payload).encode()
    return request(method, url, headers=all_headers, body=body, timeout=timeout)


def multipart(fields: dict[str, str], files: dict[str, tuple[str, bytes, str]]) -> tuple[bytes, str]:
    boundary = "----upsglam" + uuid.uuid4().hex
    parts: list[bytes] = []
    for name, value in fields.items():
        parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode())
    for name, (filename, content, content_type) in files.items():
        parts.append(
            f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"; filename="{filename}"\r\n'
            f"Content-Type: {content_type}\r\n\r\n".encode() + content + b"\r\n"
        )
    parts.append(f"--{boundary}--\r\n".encode())
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def service_headers(key: str) -> dict[str, str]:
    """Las claves nuevas sb_secret_ van solo en apikey; las legacy JWT también en Authorization."""
    headers = {"apikey": key}
    if not key.startswith("sb_secret_"):
        headers["Authorization"] = f"Bearer {key}"
    return headers


def sign_in(env: dict[str, str], email: str, password: str) -> dict[str, Any]:
    result = json_request(
        "POST",
        f"{env['SUPABASE_URL'].rstrip('/')}/auth/v1/token?grant_type=password",
        {"email": email, "password": password},
        headers={"apikey": env["SUPABASE_ANON_KEY"]},
    )
    if result.status != 200:
        raise RuntimeError(f"No se pudo iniciar sesión con {email}: HTTP {result.status}")
    data = result.json()
    return {"email": email, "user_id": data["user"]["id"], "token": data["access_token"]}


def load_users() -> dict[str, list[dict[str, str]]]:
    if not USERS_FILE.exists():
        raise SystemExit(f"Falta {USERS_FILE.relative_to(ROOT)}; ejecute validation/create_test_users.py")
    return json.loads(USERS_FILE.read_text(encoding="utf-8"))
