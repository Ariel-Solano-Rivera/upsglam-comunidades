"""Crea cuentas exclusivas de prueba en Supabase Auth con la API admin.

Las contraseñas son aleatorias y solo se guardan en load-tests/.users.local.json, que está
ignorado por Git. Si la cuenta ya existe, se le asigna una contraseña nueva para que el
archivo local siempre sea válido. Nunca imprime claves ni contraseñas.

Uso (desde la raíz):  python validation/create_test_users.py
"""

from __future__ import annotations

import json
import secrets

from common import ROOT, USERS_FILE, json_request, load_env, service_headers

FUNCTIONAL = ["prueba.a@upsglam.test", "prueba.b@upsglam.test"]
LOAD = [f"carga{i}@upsglam.test" for i in range(1, 5)]


def admin_url(env: dict[str, str], suffix: str = "") -> str:
    return f"{env['SUPABASE_URL'].rstrip('/')}/auth/v1/admin/users{suffix}"


def existing_users(env: dict[str, str]) -> dict[str, str]:
    found: dict[str, str] = {}
    for page in range(1, 20):
        result = json_request("GET", admin_url(env, f"?page={page}&per_page=200"),
                              headers=service_headers(env["SUPABASE_SERVICE_ROLE_KEY"]))
        if result.status != 200:
            raise SystemExit(f"La API admin respondió HTTP {result.status}; revise SUPABASE_SERVICE_ROLE_KEY")
        users = result.json().get("users", [])
        found.update({u["email"]: u["id"] for u in users if u.get("email")})
        if len(users) < 200:
            break
    return found


def ensure(env: dict[str, str], email: str, display_name: str, known: dict[str, str]) -> dict[str, str]:
    password = secrets.token_urlsafe(24)
    headers = service_headers(env["SUPABASE_SERVICE_ROLE_KEY"])
    if email in known:
        result = json_request("PUT", admin_url(env, f"/{known[email]}"),
                              {"password": password, "email_confirm": True}, headers=headers)
        action = "actualizada"
    else:
        result = json_request("POST", admin_url(env), {
            "email": email,
            "password": password,
            "email_confirm": True,
            "user_metadata": {"display_name": display_name},
        }, headers=headers)
        action = "creada"
    if result.status not in (200, 201):
        raise SystemExit(f"No se pudo preparar {email}: HTTP {result.status} {result.body[:200]!r}")
    user_id = result.json()["id"]
    print(f"cuenta {action}: {email} ({user_id})")
    return {"email": email, "password": password, "user_id": user_id}


def main() -> None:
    env = load_env()
    known = existing_users(env)
    data = {
        "functional": [ensure(env, e, f"Prueba {e[7].upper()}", known) for e in FUNCTIONAL],
        "load": [ensure(env, e, f"Carga {e[5]}", known) for e in LOAD],
    }
    USERS_FILE.write_text(json.dumps(data, indent=2), encoding="utf-8")
    print(f"credenciales guardadas en {USERS_FILE.relative_to(ROOT)} (ignorado por Git)")


if __name__ == "__main__":
    main()
