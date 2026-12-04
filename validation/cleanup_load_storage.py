"""Libera Storage después de las pruebas de carga.

Borra de los buckets `originals` y `results` los archivos de las cuentas `carga1..4`
(load-tests/.users.local.json). Las filas de `processing_requests` y `gpu_metrics` se
conservan: son la evidencia correlacionada por requestId. Las cuentas funcionales
(prueba.a/b) no se tocan.

Uso: python validation/cleanup_load_storage.py
"""

from __future__ import annotations

from common import json_request, load_env, load_users, service_headers


def main() -> None:
    env = load_env()
    base = env["SUPABASE_URL"].rstrip("/")
    headers = service_headers(env["SUPABASE_SERVICE_ROLE_KEY"])
    users = [user["user_id"] for user in load_users()["load"]]
    paths: dict[str, list[str]] = {"originals": [], "results": []}
    for user_id in users:
        offset = 0
        while True:
            result = json_request(
                "GET", f"{base}/rest/v1/processing_requests?user_id=eq.{user_id}"
                       f"&select=original_path,result_path&order=created_at&offset={offset}&limit=1000",
                headers=headers)
            rows = result.json() if result.status == 200 else []
            for row in rows:
                paths["originals"].append(row["original_path"])
                if row.get("result_path"):
                    paths["results"].append(row["result_path"])
            if len(rows) < 1000:
                break
            offset += 1000
    for bucket, items in paths.items():
        removed = 0
        for start in range(0, len(items), 100):
            batch = items[start:start + 100]
            result = json_request("DELETE", f"{base}/storage/v1/object/{bucket}", {"prefixes": batch}, headers=headers)
            if result.status == 200:
                removed += len(result.json() or [])
        print(f"{bucket}: {removed} archivos borrados de {len(items)} referencias")


if __name__ == "__main__":
    main()
