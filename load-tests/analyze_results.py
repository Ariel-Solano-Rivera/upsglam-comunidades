"""Análisis reproducible de las corridas k6 de UPSGlam.

Entrada: carpeta load-tests/results/<fecha>/ creada por run_load_tests.ps1 (summary.json por
corrida, CSV crudos de k6 y logs del servicio). Salida, en la misma carpeta:
  phases.csv          una fila por fase/escalón: ventana, completados, errores, rechazos,
                      mediana/p95 del procesamiento completo, completados/s y tiempos GPU
  http_operations.csv métricas HTTP por operación (separadas del procesamiento completo)
  tasks.csv           una fila por procesamiento completado, unida por requestId con el log
                      del servicio GPU y con la tabla gpu_metrics de Supabase
  failures.csv        errores y rechazos por código
  comparison.csv      repetición del escenario principal y recuperación frente al inicio
  RESULTADOS.md       tablas y gráficas generadas (sin interpretación manual)
  charts/*.png

Solo se usan valores medidos; una fase sin datos queda vacía, nunca estimada.
Uso: python load-tests/analyze_results.py load-tests/results/<fecha>
"""

from __future__ import annotations

import base64
import csv
import io
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path
from urllib.parse import parse_qs

import matplotlib.pyplot as plt
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "validation"))
sys.path.insert(0, str(ROOT / "gpu-service" / "tests"))
from common import json_request, load_env, service_headers  # noqa: E402
import reference as ref  # noqa: E402

# Paleta categórica de referencia (dataviz): azul, naranja, aqua; textos y rejilla neutros.
BLUE, ORANGE, AQUA = "#257de0", "#f47230", "#00b894"
TEXT, MUTED, GRID = "#191919", "#666666", "#e6e6e6"
RUN_LABEL = {"smoke": "Smoke", "load_r1": "Carga (1.ª)", "stress": "Estrés", "recovery": "Recuperación",
             "load_r2": "Carga (2.ª)", "stress_ext": "Estrés extendido", "recovery_ext": "Recuperación (2.ª)"}
PHASE_VUS = {"smoke": 2, "load_1": 2, "load_2": 4, "load_3": 8, "recovery": 2, "repeat_load_2": 4}
STRESS_LEVELS = (8, 16, 24, 32, 48, 64, 96, 128)
KERNEL_LINE = re.compile(
    r"kernel\.completed requestId=(?P<rid>[0-9a-f-]{36}) user=\S+ filter=(?P<filter>\S+) width=(?P<w>\d+) "
    r"height=(?P<h>\d+) block=(?P<block>\S+) grid=(?P<grid>\S+) threads=(?P<threads>\d+) gpuTimeMs=(?P<gpu>[\d.]+) "
    r"h2dMs=(?P<h2d>[\d.]+) d2hMs=(?P<d2h>[\d.]+) queueWaitMs=(?P<queue>-?[\d.]+) workerMs=(?P<worker>-?[\d.]+)")


def pct(values: list[float], q: float) -> float | None:
    return float(np.percentile(values, q)) if values else None


def fmt(value: float | None, digits: int = 1) -> str:
    return "—" if value is None else f"{value:,.{digits}f}".replace(",", " ")


# --------------------------------------------------------------------------- lectura
def read_run(folder: Path, run: str) -> dict:
    rows = []
    with (folder / "raw" / f"{run}.csv").open(newline="", encoding="utf-8") as handle:
        for row in csv.DictReader(handle):
            tags = {k: v[0] for k, v in parse_qs(row.get("extra_tags") or "").items()}
            rows.append({
                "metric": row["metric_name"], "t": int(float(row["timestamp"])), "value": float(row["metric_value"]),
                "scenario": row.get("scenario") or "", "status": row.get("status") or "", "tags": tags,
            })
    summary = json.loads((folder / run / "summary.json").read_text(encoding="utf-8"))
    return {"rows": rows, "summary": summary}


def gpu_log(folder: Path) -> dict[str, dict]:
    entries: dict[str, dict] = {}
    rejected = 0
    path = folder / "raw" / "services.log"
    if not path.exists():
        return {}
    lines = []
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        match = KERNEL_LINE.search(line)
        if match:
            g = match.groupdict()
            entries[g["rid"]] = {
                "filter": g["filter"], "width": int(g["w"]), "height": int(g["h"]), "block": g["block"],
                "grid": g["grid"], "threads": int(g["threads"]), "gpu_ms": float(g["gpu"]), "h2d_ms": float(g["h2d"]),
                "d2h_ms": float(g["d2h"]), "queue_wait_ms": float(g["queue"]), "worker_ms": float(g["worker"]),
            }
            lines.append(line.split("|", 1)[-1].strip())
        elif "job.rejected" in line:
            rejected += 1
            lines.append(line.split("|", 1)[-1].strip())
    # Extracto entregable: solo líneas del worker GPU (requestId, hash de usuario y métricas).
    (folder / "gpu_kernel_log.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    entries["__rejected__"] = {"count": rejected}
    return entries


def persisted_metrics(request_ids: list[str]) -> dict[str, dict]:
    env = load_env()
    if not env.get("SUPABASE_SERVICE_ROLE_KEY"):
        return {}
    found: dict[str, dict] = {}
    for start in range(0, len(request_ids), 80):
        chunk = ",".join(request_ids[start:start + 80])
        result = json_request(
            "GET",
            f"{env['SUPABASE_URL'].rstrip('/')}/rest/v1/gpu_metrics?request_id=in.({chunk})"
            "&select=request_id,gpu_time_ms,threads_launched,width,height",
            headers=service_headers(env["SUPABASE_SERVICE_ROLE_KEY"]))
        if result.status == 200:
            found.update({row["request_id"]: row for row in result.json()})
    return found


# --------------------------------------------------------------------------- análisis
def stress_level(vus: int) -> int:
    return next(level for level in STRESS_LEVELS if vus <= level) if vus <= STRESS_LEVELS[-1] else STRESS_LEVELS[-1]


def segment(run: str, data: dict) -> tuple[dict[str, list[dict]], dict[str, float]]:
    """Agrupa filas por fase medida. El estrés se divide por escalón de VU activos.

    Devuelve también, para cada escalón de estrés, el tiempo durante el cual el número de
    VU activos perteneció a ese escalón (muestras `vus` de k6, una por segundo); es la
    ventana correcta para calcular completados/s de cada nivel."""
    rows = [r for r in data["rows"] if r["tags"].get("phase") not in (None, "warmup", "reference")]
    vus_timeline = sorted((r["t"], int(r["value"])) for r in data["rows"] if r["metric"] == "vus")
    times = [t for t, _ in vus_timeline]

    def phase_of(row: dict) -> str:
        phase = row["tags"]["phase"]
        if phase != "stress" or not vus_timeline:
            return phase
        index = max(0, np.searchsorted(times, row["t"], side="right") - 1)
        return f"stress@{stress_level(vus_timeline[index][1])}"

    groups: dict[str, list[dict]] = defaultdict(list)
    for row in rows:
        groups[phase_of(row)].append(row)
    windows: dict[str, float] = defaultdict(float)
    stress_times = [r["t"] for r in rows if r["tags"].get("phase") == "stress"]
    if stress_times:
        first, last = min(stress_times), max(stress_times)
        for (t0, v0), (t1, _) in zip(vus_timeline, vus_timeline[1:]):
            if v0 > 0 and first <= t0 <= last:
                windows[f"stress@{stress_level(v0)}"] += (min(t1, last) - t0) / 1000
    # Un escalón que duró menos de 10 s es parte de una rampa, no un nivel sostenido.
    for phase in [p for p in list(groups) if p.startswith("stress@") and p != "stress@rampa"]:
        if windows.get(phase, 0) < 10:
            groups["stress@rampa"] += groups.pop(phase)
            windows["stress@rampa"] = windows.get("stress@rampa", 0) + windows.pop(phase, 0)
    return groups, dict(windows)


def analyze_group(rows: list[dict], gpu: dict[str, dict], persisted: dict[str, dict],
                  window_override: float | None = None) -> dict:
    complete = [(r["value"], r["tags"].get("request_id")) for r in rows if r["metric"] == "processing_complete_ms"]
    failed = Counter(r["tags"].get("code", "?") for r in rows if r["metric"] == "processing_failed")
    rejected = sum(r["value"] for r in rows if r["metric"] == "processing_rejected")
    stamps = [r["t"] for r in rows if r["metric"] == "http_reqs"]
    if window_override is not None:
        window_s = window_override if window_override >= 1 else None
    else:
        window_s = (max(stamps) - min(stamps)) / 1000 if len(stamps) > 1 else None
    durations = [value for value, _ in complete]
    joined = [(value, gpu.get(rid)) for value, rid in complete if rid in gpu]
    tasks = []
    for value, rid in complete:
        entry = gpu.get(rid) or {}
        stored = persisted.get(rid)
        tasks.append({
            "request_id": rid, "complete_ms": value, **{k: entry.get(k) for k in
                                                         ("gpu_ms", "h2d_ms", "d2h_ms", "queue_wait_ms", "worker_ms")},
            # None = sin línea en el log o sin fila en la base (no se puede comparar).
            "persisted": None if stored is None or not entry else abs(stored["gpu_time_ms"] - entry["gpu_ms"]) < 5e-4,
        })
    n_done, n_failed = len(durations), sum(failed.values())
    total = n_done + n_failed + rejected
    means = {}
    if joined:
        means = {
            "complete": float(np.mean([v for v, _ in joined])),
            "queue": float(np.mean([g["queue_wait_ms"] for _, g in joined])),
            "worker": float(np.mean([g["worker_ms"] for _, g in joined])),
        }
        means["rest"] = means["complete"] - means["queue"] - means["worker"]
    return {
        "window_s": window_s, "completed": n_done, "failed": n_failed, "rejected": int(rejected),
        "failed_codes": dict(failed), "error_pct": 100 * (n_failed + rejected) / total if total else None,
        "throughput": n_done / window_s if window_s else None,
        "med": pct(durations, 50), "p95": pct(durations, 95), "mean": float(np.mean(durations)) if durations else None,
        "max": max(durations) if durations else None,
        "gpu_med": pct([g["gpu_ms"] for _, g in joined], 50), "gpu_p95": pct([g["gpu_ms"] for _, g in joined], 95),
        "queue_med": pct([g["queue_wait_ms"] for _, g in joined], 50),
        "worker_med": pct([g["worker_ms"] for _, g in joined], 50),
        "h2d_med": pct([g["h2d_ms"] for _, g in joined], 50), "d2h_med": pct([g["d2h_ms"] for _, g in joined], 50),
        "correlated": len(joined), "means": means, "tasks": tasks,
        "http_requests": len(stamps),
    }


def http_operations(rows: list[dict]) -> dict[str, dict]:
    durations: dict[str, list[float]] = defaultdict(list)
    failures: Counter = Counter()
    statuses: dict[str, Counter] = defaultdict(Counter)
    for r in rows:
        operation = r["tags"].get("operation")
        if not operation:
            continue
        if r["metric"] == "http_req_duration":
            durations[operation].append(r["value"])
            statuses[operation][r["status"]] += 1
        elif r["metric"] == "http_req_failed" and r["value"] >= 1:
            failures[operation] += 1
    return {op: {"requests": len(v), "mean": float(np.mean(v)) if v else None, "med": pct(v, 50),
                 "p95": pct(v, 95), "failed": failures[op],
                 "status": dict(statuses[op])} for op, v in durations.items()}


def validate_reference(folder: Path, runs: list[str]) -> dict:
    image = Image.open(ROOT / "load-tests" / "data" / "escenario-192.png").convert("RGB")
    expected = ref.to_u8(ref.ups_prism(np.asarray(image), 0.75)).astype(int)
    report = {}
    for run in runs:
        path = folder / run / "reference.b64"
        if not path.exists():
            report[run] = {"valid": False, "reason": "sin referencia"}
            continue
        png = base64.b64decode(path.read_text())
        result = np.asarray(Image.open(io.BytesIO(png)).convert("RGB")).astype(int)
        diff = int(np.abs(result - expected).max()) if result.shape == expected.shape else None
        summary = json.loads((folder / run / "summary.json").read_text(encoding="utf-8"))
        report[run] = {"valid": diff is not None and diff <= 1, "max_diff": diff,
                       "sha256": summary["reference"]["sha256"], "requestId": summary["reference"]["requestId"]}
    return report


# --------------------------------------------------------------------------- gráficas
def style(ax, title: str, ylabel: str) -> None:
    ax.set_title(title, loc="left", fontsize=11, color=TEXT, fontweight="bold")
    ax.set_ylabel(ylabel, color=MUTED, fontsize=9)
    ax.grid(axis="y", color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    for side in ("top", "right"):
        ax.spines[side].set_visible(False)
    for side in ("left", "bottom"):
        ax.spines[side].set_color(GRID)
    ax.tick_params(colors=MUTED, labelsize=8)


def bar_labels(ax, bars, values, digits=1) -> None:
    for bar, value in zip(bars, values):
        if value is not None:
            ax.annotate(fmt(value, digits), (bar.get_x() + bar.get_width() / 2, bar.get_height()),
                        xytext=(0, 2), textcoords="offset points", ha="center", va="bottom", fontsize=7, color=TEXT)


SHORT_RUN = {"smoke": "Smoke", "load_r1": "Carga 1", "stress": "Estrés", "recovery": "Recup. 1",
             "load_r2": "Carga 2", "stress_ext": "Estrés ext.", "recovery_ext": "Recup. 2"}
YELLOW = "#f2a600"


def short_label(r: dict) -> str:
    extra = " rep." if r["phase"] == "repeat_load_2" else ""
    vus = "rampa" if r["vus"] == "rampa" else f"{r['vus']} VU"
    return f"{SHORT_RUN[r['run']]}\n{vus}{extra}"


def headroom(ax, values) -> None:
    top = max([v for v in values if v is not None] or [1])
    ax.set_ylim(0, top * 1.22)


def charts(folder: Path, table: list[dict], timelines: dict[str, list[tuple[float, float, str]]]) -> list[str]:
    out = folder / "charts"
    out.mkdir(exist_ok=True)
    labels = [short_label(r) for r in table]
    x = np.arange(len(table))
    width = max(12, 0.62 * len(table) + 3)
    files = []

    def finish(fig, ax, name: str, legend: bool = False) -> None:
        ax.set_xticks(x, labels, fontsize=7)
        if legend:
            ax.legend(frameon=False, fontsize=8, ncol=3, loc="upper left")
        fig.tight_layout()
        fig.savefig(out / name, dpi=160)
        files.append(f"charts/{name}")
        plt.close(fig)

    fig, ax = plt.subplots(figsize=(width, 4.2))
    med = [None if r["med"] is None else r["med"] / 1000 for r in table]
    p95 = [None if r["p95"] is None else r["p95"] / 1000 for r in table]
    b1 = ax.bar(x - 0.2, [v or 0 for v in med], 0.38, color=BLUE, label="Mediana", edgecolor="white", linewidth=1)
    b2 = ax.bar(x + 0.2, [v or 0 for v in p95], 0.38, color=ORANGE, label="Percentil 95", edgecolor="white",
                linewidth=1)
    bar_labels(ax, b1, med, 2)
    bar_labels(ax, b2, p95, 2)
    style(ax, "Tiempo del procesamiento completo (envío → PNG descargado)", "segundos")
    headroom(ax, p95)
    finish(fig, ax, "latencia_por_fase.png", legend=True)

    fig, ax = plt.subplots(figsize=(width, 3.8))
    values = [r["throughput"] for r in table]
    bars = ax.bar(x, [v or 0 for v in values], 0.6, color=BLUE, edgecolor="white", linewidth=1)
    bar_labels(ax, bars, values, 2)
    style(ax, "Procesamientos exitosos por segundo", "completados / s")
    headroom(ax, values)
    finish(fig, ax, "throughput_por_fase.png")

    fig, ax = plt.subplots(figsize=(width, 3.8))
    failed = [r["failed"] for r in table]
    rejected = [r["rejected"] for r in table]
    ax.bar(x, failed, 0.6, color=ORANGE, label="Errores", edgecolor="white", linewidth=1)
    ax.bar(x, rejected, 0.6, bottom=failed, color=AQUA, label="Rechazos (cola llena)", edgecolor="white", linewidth=1)
    for i, r in enumerate(table):
        ax.annotate(f"{fmt(r['error_pct'], 1)} %", (i, failed[i] + rejected[i]), xytext=(0, 2),
                    textcoords="offset points", ha="center", fontsize=7, color=TEXT)
    style(ax, "Errores y rechazos por fase (etiqueta: % de tareas)", "tareas")
    headroom(ax, [f + j for f, j in zip(failed, rejected)] + [1])
    finish(fig, ax, "errores_por_fase.png", legend=True)

    # Descomposición por etapa del flujo (promedios). El trabajo GPU ocurre dentro de la
    # espera del sondeo, por eso se anota como texto y no como segmento sumable.
    fig, ax = plt.subplots(figsize=(11, 0.42 * len(table) + 1.6))
    y = np.arange(len(table))[::-1]
    segments = [("create", "POST: firma, Storage, fila y despacho", BLUE),
                ("wait", "Espera del sondeo (1 s por consulta)", ORANGE),
                ("poll", "GET que finaliza: resultado a Storage, métricas, URLs", AQUA),
                ("download", "Descarga del PNG firmado", YELLOW)]
    left = np.zeros(len(table))
    for key, label, color in segments:
        values = np.array([r["parts"].get(key, 0) / 1000 for r in table])
        ax.barh(y, values, 0.62, left=left, color=color, label=label, edgecolor="white", linewidth=1)
        left += values
    for yi, r, total in zip(y, table, left):
        gpu = r["means"].get("worker")
        queue = r["means"].get("queue")
        if gpu is not None:
            kernel = r["gpu_med"] or 0
            ax.text(total + 0.05, yi, f"worker GPU {gpu:.0f} ms (kernel {kernel:.1f}) · cola {queue:.1f} ms",
                    va="center", fontsize=7, color=MUTED)
    ax.set_yticks(y, [label.replace("\n", " · ") for label in labels], fontsize=7)
    ax.set_xlim(0, max(left) * 1.5)
    ax.set_title("Descomposición del tiempo completo por etapa (promedios)", loc="left", fontsize=11,
                 color=TEXT, fontweight="bold")
    ax.set_xlabel("segundos", color=MUTED, fontsize=9)
    ax.grid(axis="x", color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    for side in ("top", "right"):
        ax.spines[side].set_visible(False)
    for side in ("left", "bottom"):
        ax.spines[side].set_color(GRID)
    ax.tick_params(colors=MUTED, labelsize=7)
    ax.legend(frameon=False, fontsize=7, ncol=2, loc="lower right")
    fig.tight_layout()
    fig.savefig(out / "descomposicion_tiempo.png", dpi=160)
    files.append("charts/descomposicion_tiempo.png")
    plt.close(fig)

    runs = [run for run in RUN_LABEL if run in timelines and timelines[run]]
    fig, axes = plt.subplots(len(runs), 1, figsize=(12, 2.4 * len(runs)), sharey=True)
    axes = np.atleast_1d(axes)
    for ax, run in zip(axes, runs):
        points = sorted(timelines[run])
        t0 = points[0][0]
        ax.scatter([(t - t0) / 1000 for t, _, _ in points], [v / 1000 for _, v, _ in points], s=9, color=BLUE,
                   edgecolors="white", linewidths=0.4)
        # Bandas por tramos contiguos de la misma fase, en orden temporal.
        segments_t: list[list] = []
        for t, _, phase in points:
            if segments_t and segments_t[-1][0] == phase:
                segments_t[-1][2] = t
            else:
                segments_t.append([phase, t, t])
        for index, (phase, start, end) in enumerate(segments_t):
            a, b = (start - t0) / 1000, (end - t0) / 1000
            ax.axvspan(a, b, color="#f2f2f2" if index % 2 == 0 else "#e9eef7", zorder=0)
            if b - a >= 8:
                ax.text((a + b) / 2, 0.98, phase.replace("stress@", "") + (" VU" if "@" in phase else ""),
                        transform=ax.get_xaxis_transform(), ha="center", va="top", fontsize=7, color=MUTED)
        style(ax, f"{RUN_LABEL[run]}: tiempo completo de cada tarea", "s")
    axes[-1].set_xlabel("segundos desde la primera tarea medida de la corrida", color=MUTED, fontsize=9)
    fig.tight_layout()
    fig.savefig(out / "linea_de_tiempo.png", dpi=160)
    files.append("charts/linea_de_tiempo.png")
    plt.close(fig)
    return files


# --------------------------------------------------------------------------- principal
def main(folder: Path) -> None:
    runs = [run for run in RUN_LABEL if (folder / run / "summary.json").exists()]
    data = {run: read_run(folder, run) for run in runs}
    gpu = gpu_log(folder)
    queue_rejections = gpu.pop("__rejected__", {}).get("count", 0)
    all_ids = [r["tags"]["request_id"] for d in data.values() for r in d["rows"]
               if r["metric"] == "processing_complete_ms" and r["tags"].get("request_id")]
    persisted = persisted_metrics(all_ids)

    table, task_rows, failure_rows, http_rows = [], [], [], []
    timelines: dict[str, list[tuple[float, float, str]]] = {}
    for run in runs:
        groups, windows = segment(run, data[run])
        def level(p: str) -> int:
            tail = p.split("@")[1] if "@" in p else ""
            return int(tail) if tail.isdigit() else 0
        order = sorted(groups, key=lambda p: (p.startswith("stress@"), level(p), p))
        if run in ("recovery", "recovery_ext"):
            order = [p for p in ("recovery", "repeat_load_2") if p in groups]
        timelines[run] = []
        for phase in order:
            result = analyze_group(groups[phase], gpu, persisted,
                                   windows.get(phase, 0) if phase.startswith("stress@") else None)
            if phase == "stress@rampa":
                vus = "rampa"
            else:
                vus = int(phase.split("@")[1]) if phase.startswith("stress@") else PHASE_VUS.get(phase, 0)
            ops = http_operations(groups[phase])
            polls = [r["value"] for r in groups[phase] if r["metric"] == "processing_poll_count"]
            polls_mean = float(np.mean(polls)) if polls else 0.0
            parts = {
                "create": (ops.get("processing_create") or {}).get("mean") or 0,
                "wait": polls_mean * 1000,
                "poll": polls_mean * ((ops.get("processing_poll") or {}).get("mean") or 0),
                "download": (ops.get("result_download") or {}).get("mean") or 0,
                "polls": polls_mean,
            }
            table.append({"run": run, "phase": phase, "vus": vus, "parts": parts, **result})
            for task in result["tasks"]:
                task_rows.append({"run": run, "phase": phase, **task})
            for code, count in result["failed_codes"].items():
                failure_rows.append({"run": run, "phase": phase, "code": code, "count": count})
            if result["rejected"]:
                failure_rows.append({"run": run, "phase": phase, "code": "QUEUE_FULL", "count": result["rejected"]})
            for op, values in http_operations(groups[phase]).items():
                http_rows.append({"run": run, "phase": phase, "operation": op, **values})
            timelines[run] += [(r["t"], r["value"], phase) for r in groups[phase] if r["metric"] == "processing_complete_ms"]

    def write_csv(name: str, rows: list[dict], fields: list[str]) -> None:
        with (folder / name).open("w", newline="", encoding="utf-8") as handle:
            writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
            writer.writeheader()
            writer.writerows(rows)

    phase_fields = ["run", "phase", "vus", "window_s", "http_requests", "completed", "failed", "rejected", "error_pct",
                    "throughput", "med", "p95", "mean", "max", "gpu_med", "gpu_p95", "h2d_med", "d2h_med",
                    "queue_med", "worker_med", "correlated"]
    write_csv("phases.csv", table, phase_fields)
    write_csv("tasks.csv", task_rows, ["run", "phase", "request_id", "complete_ms", "gpu_ms", "h2d_ms", "d2h_ms",
                                       "queue_wait_ms", "worker_ms", "persisted"])
    write_csv("failures.csv", failure_rows, ["run", "phase", "code", "count"])
    for row in http_rows:
        row["status"] = json.dumps(row["status"])
    write_csv("http_operations.csv", http_rows, ["run", "phase", "operation", "requests", "med", "p95", "failed",
                                                 "status"])

    by_key = {(r["run"], r["phase"]): r for r in table}
    comparisons = []
    for base, other in [(("load_r1", "load_1"), ("load_r2", "load_1")), (("load_r1", "load_2"), ("load_r2", "load_2")),
                        (("load_r1", "load_3"), ("load_r2", "load_3")), (("load_r1", "load_1"), ("recovery", "recovery")),
                        (("load_r1", "load_2"), ("recovery", "repeat_load_2")),
                        (("load_r1", "load_1"), ("recovery_ext", "recovery")),
                        (("load_r1", "load_2"), ("recovery_ext", "repeat_load_2"))]:
        a, b = by_key.get(base), by_key.get(other)
        if not a or not b:
            continue
        def delta(key):
            return None if a[key] in (None, 0) or b[key] is None else 100 * (b[key] - a[key]) / a[key]
        comparisons.append({"base": "/".join(base), "comparada": "/".join(other), "med_base": a["med"],
                            "med_comparada": b["med"], "delta_med_pct": delta("med"), "p95_base": a["p95"],
                            "p95_comparada": b["p95"], "delta_p95_pct": delta("p95"), "thr_base": a["throughput"],
                            "thr_comparada": b["throughput"], "delta_thr_pct": delta("throughput"),
                            "err_base": a["error_pct"], "err_comparada": b["error_pct"]})
    write_csv("comparison.csv", comparisons, list(comparisons[0]) if comparisons else ["base"])

    reference = validate_reference(folder, runs)
    persisted_ok = sum(1 for t in task_rows if t["persisted"] is True)
    persisted_bad = sum(1 for t in task_rows if t["persisted"] is False)
    persisted_missing = sum(1 for t in task_rows if t["persisted"] is None)
    figures = charts(folder, table, timelines)
    summaries = {run: data[run]["summary"] for run in runs}
    env = json.loads((folder / "environment.json").read_text(encoding="utf-8-sig")) \
        if (folder / "environment.json").exists() else {}

    md = ["# Resultados de carga, estrés y recuperación (generado)", "",
          "Generado por `load-tests/analyze_results.py` a partir de los CSV/JSON de k6 y del log del servicio GPU.",
          "Los tiempos son de **procesamiento completo**: desde el envío de la imagen hasta descargar el PNG final "
          "(incluye sondeo cada 1 s, como la app). Las métricas HTTP se reportan aparte.", "",
          "## Entorno", ""]
    md += [f"- **{k}**: {v}" for k, v in env.items()]
    md += ["", "## Escenario fijo", "",
           "- Imagen `load-tests/data/escenario-192.png` (192×192), filtro `ups_prism`, intensidad 0.75.",
           "- Cada iteración: POST `/api/v1/processing-requests` → sondeo `GET /processing-requests/{id}` cada 1 s →"
           " descarga del PNG por URL firmada → verificación SHA-256 contra la referencia → sonda de aislamiento.",
           "- Calentamiento excluido de las estadísticas (fase `warmup`).",
           "- Estrés: escalones de 45 s con 8, 16, 24 y 32 VU; parada si errores ≥ 20 % o p95 ≥ 30 s.", "",
           "## Resultado de referencia validado", "",
           "| Corrida | requestId | SHA-256 | Diferencia máx. vs. referencia numpy | Válido |", "|---|---|---|---|---|"]
    for run, item in reference.items():
        md.append(f"| {run} | {item.get('requestId', '—')} | `{(item.get('sha256') or '')[:16]}…` | "
                  f"{item.get('max_diff', '—')} | {'sí' if item['valid'] else 'no'} |")
    md += ["", "## Procesamiento completo por fase", "",
           "| Corrida | Fase | VU | Ventana (s) | Completados | Errores | Rechazos | Error % | Completados/s | "
           "Mediana (ms) | p95 (ms) | Kernel GPU mediana (ms) | Cola GPU mediana (ms) | Worker mediana (ms) |",
           "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for r in table:
        md.append(f"| {RUN_LABEL[r['run']]} | {r['phase']} | {r['vus']} | {fmt(r['window_s'])} | {r['completed']} | "
                  f"{r['failed']} | {r['rejected']} | {fmt(r['error_pct'])} | {fmt(r['throughput'], 2)} | "
                  f"{fmt(r['med'], 0)} | {fmt(r['p95'], 0)} | {fmt(r['gpu_med'], 3)} | {fmt(r['queue_med'], 1)} | "
                  f"{fmt(r['worker_med'], 1)} |")
    md += ["", "## Descomposición del tiempo completo por etapa (promedios, ms)", "",
           "El trabajo GPU (cola + worker) ocurre mientras la app espera el siguiente sondeo; no se suma aparte.",
           "", "| Corrida | Fase | VU | Completo | POST | Espera de sondeo | GET que finaliza | Descarga | "
           "Sondeos/tarea | Cola GPU | Worker GPU | Kernel (mediana) | Kernel / completo |",
           "|---|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for r in table:
        parts, means = r["parts"], r["means"]
        share = None if not means or not r["gpu_med"] else 100 * r["gpu_med"] / means["complete"]
        md.append(f"| {RUN_LABEL[r['run']]} | {r['phase']} | {r['vus']} | {fmt(means.get('complete'), 0)} | "
                  f"{fmt(parts['create'], 0)} | {fmt(parts['wait'], 0)} | {fmt(parts['poll'], 0)} | "
                  f"{fmt(parts['download'], 0)} | {fmt(parts['polls'], 2)} | {fmt(means.get('queue'), 1)} | "
                  f"{fmt(means.get('worker'), 1)} | {fmt(r['gpu_med'], 3)} | {fmt(share, 3)} % |")
    md += ["", "## Métricas HTTP por operación (no son procesamientos)", "",
           "| Corrida | Fase | Operación | Peticiones | Mediana (ms) | p95 (ms) | Fallidas | Estados |",
           "|---|---|---|---|---|---|---|---|"]
    for r in http_rows:
        md.append(f"| {r['run']} | {r['phase']} | {r['operation']} | {r['requests']} | {fmt(r['med'], 0)} | "
                  f"{fmt(r['p95'], 0)} | {r['failed']} | `{r['status']}` |")
    md += ["", "## Errores y rechazos por código", "", "| Corrida | Fase | Código | Cantidad |", "|---|---|---|---|"]
    md += [f"| {r['run']} | {r['phase']} | {r['code']} | {r['count']} |" for r in failure_rows] or ["| — | — | — | 0 |"]
    md += ["", "## Repetición y recuperación frente al escenario inicial", "",
           "| Base | Comparada | Mediana base→comp. (ms) | Δ mediana | p95 base→comp. (ms) | Δ p95 | Completados/s base→comp. | Δ |",
           "|---|---|---|---|---|---|---|---|"]
    for c in comparisons:
        md.append(f"| {c['base']} | {c['comparada']} | {fmt(c['med_base'], 0)} → {fmt(c['med_comparada'], 0)} | "
                  f"{fmt(c['delta_med_pct'])} % | {fmt(c['p95_base'], 0)} → {fmt(c['p95_comparada'], 0)} | "
                  f"{fmt(c['delta_p95_pct'])} % | {fmt(c['thr_base'], 2)} → {fmt(c['thr_comparada'], 2)} | "
                  f"{fmt(c['delta_thr_pct'])} % |")
    total_tasks = len(task_rows)
    correlated = sum(1 for t in task_rows if t["gpu_ms"] is not None)
    md += ["", "## Correlación por requestId", "",
           f"- Procesamientos completados medidos: **{total_tasks}**; con línea `kernel.completed` en el log GPU: "
           f"**{correlated}**.",
           f"- `gpu_metrics` en Supabase igual al log (±0.0005 ms): **{persisted_ok}**; distintos: **{persisted_bad}**; "
           f"no encontrados: **{persisted_missing}**.",
           f"- Rechazos `QUEUE_FULL` registrados por el servicio GPU: **{queue_rejections}**.",
           "- Detalle por tarea en `tasks.csv`; extracto del log en `gpu_kernel_log.txt`.", "",
           "## Umbrales y aislamiento (k6)", ""]
    for run, summary in summaries.items():
        metrics = summary["metrics"]
        iso = metrics.get("isolation_violations", {}).get("values", {})
        mis = metrics.get("processing_result_mismatch", {}).get("values", {})
        crossed = [name for name, m in metrics.items() if m.get("thresholds") and
                   any(not t.get("ok", True) for t in m["thresholds"].values())]
        md.append(f"- **{RUN_LABEL[run]}**: violaciones de aislamiento={iso.get('rate', '—')}, "
                  f"resultados distintos a la referencia={mis.get('rate', '—')}, umbrales cruzados={crossed or 'ninguno'}")
    md += ["", "## Gráficas", ""] + [f"![{Path(f).stem}]({f})" for f in figures] + [""]
    (folder / "RESULTADOS.md").write_text("\n".join(md), encoding="utf-8")
    print(f"{len(table)} fases analizadas; {total_tasks} tareas; correlacionadas {correlated}; "
          f"persistidas iguales {persisted_ok} -> {folder / 'RESULTADOS.md'}")


if __name__ == "__main__":
    main(Path(sys.argv[1]) if len(sys.argv) > 1 else sorted((ROOT / "load-tests" / "results").glob("2*"))[-1])
