// Plan de carga, estrés y recuperación de UPSGlam (k6 2.4.0).
//
// Mide el procesamiento COMPLETO tal como lo vive la app: POST de la imagen, sondeo cada
// segundo hasta un estado terminal y descarga del PNG por la URL firmada de Storage. Una
// respuesta 202 (tarea aceptada) no cuenta como procesamiento completado.
//
// Escenario fijo: load-tests/data/escenario-192.png (192x192 RGB), filtro ups_prism con
// intensidad 0.75. Se elige el efecto institucional porque es el que se demuestra y porque
// recorre las dos regiones del kernel (marco y franjas).
//
// PLAN selecciona la corrida: load | stress | recovery | smoke. RUN nombra los archivos.
import http from 'k6/http';
import { check, sleep } from 'k6';
import exec from 'k6/execution';
import encoding from 'k6/encoding';
import { Counter, Rate, Trend } from 'k6/metrics';

const completedDuration = new Trend('processing_complete_ms', true);
const pollCount = new Trend('processing_poll_count');
const completed = new Counter('processing_completed');
const rejected = new Counter('processing_rejected');
const failedTasks = new Counter('processing_failed');
const taskErrors = new Rate('processing_task_errors');
const resultMismatch = new Rate('processing_result_mismatch');
const isolationViolations = new Rate('isolation_violations');

const IMAGE = open(__ENV.IMAGE_PATH || './data/escenario-192.png', 'b');
const USERS = JSON.parse(open(__ENV.USERS_FILE || './.users.local.json')).load;
const BASE_URL = (__ENV.BASE_URL || 'http://host.docker.internal:8080').replace(/\/+$/, '');
const SUPABASE_URL = (__ENV.SUPABASE_URL || '').replace(/\/+$/, '');
const ANON_KEY = __ENV.SUPABASE_ANON_KEY;
const PLAN = __ENV.PLAN || 'load';
const RUN = __ENV.RUN || PLAN;
const OUT = __ENV.OUT_DIR || 'results';
const FILTER = 'ups_prism';
const PARAMETERS = JSON.stringify({ intensity: 0.75 });
const POLL_LIMIT = 120;
const grace = '30s';

const PLANS = {
  smoke: {
    smoke: { executor: 'constant-vus', vus: 2, duration: '20s', tags: { phase: 'smoke' } },
  },
  load: {
    warmup: { executor: 'constant-vus', vus: 1, duration: '30s', gracefulStop: grace, tags: { phase: 'warmup' } },
    load_1: { executor: 'constant-vus', vus: 2, duration: '60s', startTime: '1m05s', gracefulStop: grace, tags: { phase: 'load_1' } },
    load_2: { executor: 'constant-vus', vus: 4, duration: '60s', startTime: '2m40s', gracefulStop: grace, tags: { phase: 'load_2' } },
    load_3: { executor: 'constant-vus', vus: 8, duration: '60s', startTime: '4m15s', gracefulStop: grace, tags: { phase: 'load_3' } },
  },
  stress: {
    warmup: { executor: 'constant-vus', vus: 1, duration: '20s', gracefulStop: grace, tags: { phase: 'warmup' } },
    stress: {
      executor: 'ramping-vus',
      startVUs: 4,
      startTime: '55s',
      // Escalones de 45 s: 8, 16, 24 y 32 usuarios simultáneos.
      stages: [
        { duration: '10s', target: 8 }, { duration: '35s', target: 8 },
        { duration: '10s', target: 16 }, { duration: '35s', target: 16 },
        { duration: '10s', target: 24 }, { duration: '35s', target: 24 },
        { duration: '10s', target: 32 }, { duration: '35s', target: 32 },
      ],
      gracefulRampDown: grace,
      gracefulStop: grace,
      tags: { phase: 'stress' },
    },
  },
  // Segunda etapa de estrés: continúa desde 32 VU hasta encontrar degradación o el límite
  // documentado del entorno (128 VU), con las mismas condiciones de parada.
  stress_ext: {
    warmup: { executor: 'constant-vus', vus: 1, duration: '20s', gracefulStop: grace, tags: { phase: 'warmup' } },
    stress: {
      executor: 'ramping-vus',
      startVUs: 8,
      startTime: '55s',
      stages: [
        { duration: '20s', target: 32 }, { duration: '25s', target: 32 },
        { duration: '10s', target: 48 }, { duration: '35s', target: 48 },
        { duration: '10s', target: 64 }, { duration: '35s', target: 64 },
        { duration: '10s', target: 96 }, { duration: '35s', target: 96 },
        { duration: '10s', target: 128 }, { duration: '35s', target: 128 },
      ],
      gracefulRampDown: grace,
      gracefulStop: grace,
      tags: { phase: 'stress' },
    },
  },
  recovery: {
    recovery: { executor: 'constant-vus', vus: 2, duration: '60s', gracefulStop: grace, tags: { phase: 'recovery' } },
    repeat_load_2: {
      executor: 'constant-vus', vus: 4, duration: '60s', startTime: '1m35s', gracefulStop: grace,
      tags: { phase: 'repeat_load_2' },
    },
  },
};

const phases = Object.values(PLANS[PLAN]).map((scenario) => scenario.tags.phase);

// Umbrales por fase: además de evaluar, hacen que summary.json incluya cada submétrica.
const thresholds = {};
for (const phase of phases) {
  thresholds[`processing_complete_ms{phase:${phase}}`] = ['p(95)>=0'];
  thresholds[`processing_completed{phase:${phase}}`] = ['count>=0'];
  thresholds[`processing_rejected{phase:${phase}}`] = ['count>=0'];
  thresholds[`processing_failed{phase:${phase}}`] = ['count>=0'];
  thresholds[`processing_task_errors{phase:${phase}}`] = ['rate>=0'];
  thresholds[`http_req_duration{phase:${phase}}`] = ['p(95)>=0'];
  thresholds[`http_reqs{phase:${phase}}`] = ['count>=0'];
}
thresholds.processing_result_mismatch = ['rate==0'];
thresholds.isolation_violations = ['rate==0'];
if (PLAN === 'stress' || PLAN === 'stress_ext') {
  // Condiciones de finalización definidas antes de ejecutar: se detiene el incremento si el
  // 20 % de las tareas fallan o si el p95 del procesamiento completo supera 30 s.
  // delayAbortEval cuenta desde el inicio de la prueba: con 120 s la regla se evalúa sobre
  // al menos ~65 s de datos del estrés (el primer intento de stress_ext abortó al evaluar
  // la tasa de error con solo 2 tareas terminadas).
  thresholds['processing_task_errors{phase:stress}'] = [{ threshold: 'rate<0.20', abortOnFail: true, delayAbortEval: '120s' }];
  thresholds['processing_complete_ms{phase:stress}'] = [{ threshold: 'p(95)<30000', abortOnFail: true, delayAbortEval: '120s' }];
}

export const options = {
  discardResponseBodies: false,
  setupTimeout: '180s',
  summaryTrendStats: ['count', 'min', 'med', 'avg', 'p(90)', 'p(95)', 'max'],
  scenarios: PLANS[PLAN],
  thresholds,
};

function signIn(user) {
  const response = http.post(
    `${SUPABASE_URL}/auth/v1/token?grant_type=password`,
    JSON.stringify({ email: user.email, password: user.password }),
    { headers: { apikey: ANON_KEY, 'Content-Type': 'application/json' }, tags: { operation: 'auth' } },
  );
  if (response.status !== 200) throw new Error(`No se pudo autenticar ${user.email}: HTTP ${response.status}`);
  return { token: response.json('access_token'), userId: response.json('user.id') };
}

function hasPngSignature(bytes) {
  const signature = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  return bytes.length > signature.length && signature.every((value, index) => bytes[index] === value);
}

async function sha256(buffer) {
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', buffer));
  return Array.from(digest, (b) => b.toString(16).padStart(2, '0')).join('');
}

// Procesa una imagen completa. Devuelve el resultado o la causa del fallo.
function processOnce(session, tags) {
  const headers = { Authorization: `Bearer ${session.token}` };
  const started = Date.now();
  const create = http.post(
    `${BASE_URL}/api/v1/processing-requests`,
    { file: http.file(IMAGE, 'escenario-192.png', 'image/png'), filter: FILTER, parameters: PARAMETERS },
    { headers, tags: { ...tags, operation: 'processing_create' }, timeout: '60s' },
  );
  if (create.status === 429) return { outcome: 'rejected', code: 'QUEUE_FULL' };
  if (create.status !== 202) {
    let code = `HTTP_${create.status}`;
    try { code = create.json('code') || code; } catch (error) { /* cuerpo no JSON */ }
    return { outcome: code === 'QUEUE_FULL' ? 'rejected' : 'error', code };
  }
  const requestId = create.json('requestId');
  let terminal = null;
  let polls = 0;
  for (; polls < POLL_LIMIT && !terminal; polls += 1) {
    sleep(1); // misma cadencia que la app Flutter
    const status = http.get(`${BASE_URL}/api/v1/processing-requests/${requestId}`, {
      headers, tags: { ...tags, operation: 'processing_poll' }, timeout: '60s',
    });
    if (status.status === 200 && ['succeeded', 'failed', 'rejected'].includes(status.json('status'))) {
      terminal = status.json();
    }
  }
  if (!terminal) return { outcome: 'error', code: 'POLL_TIMEOUT', requestId };
  if (terminal.status !== 'succeeded') {
    return { outcome: terminal.status === 'rejected' ? 'rejected' : 'failed', code: terminal.errorCode, requestId };
  }
  const download = http.get(terminal.resultUrl, {
    responseType: 'binary', tags: { ...tags, operation: 'result_download' }, timeout: '60s',
  });
  const elapsed = Date.now() - started;
  return { outcome: 'succeeded', requestId, terminal, download, elapsed, polls };
}

export async function setup() {
  if (!SUPABASE_URL || !ANON_KEY || USERS.length < 2) {
    throw new Error('Configure SUPABASE_URL, SUPABASE_ANON_KEY y al menos dos cuentas de carga.');
  }
  // Una sesión por cuenta para toda la corrida: la carga mide la API, no el login.
  const sessions = USERS.map(signIn);
  // Resultado de referencia sin carga; las tareas bajo carga deben producir el mismo PNG.
  const reference = processOnce(sessions[0], { phase: 'reference' });
  if (reference.outcome !== 'succeeded' || reference.download.status !== 200) {
    throw new Error(`La solicitud de referencia no terminó: ${JSON.stringify(reference.code)}`);
  }
  const bytes = new Uint8Array(reference.download.body);
  return {
    sessions,
    referenceHash: await sha256(reference.download.body),
    referenceRequestId: reference.requestId,
    referencePng: encoding.b64encode(reference.download.body),
    referenceValid: hasPngSignature(bytes),
  };
}

export default async function (data) {
  const phase = PLANS[PLAN][exec.scenario.name].tags.phase;
  const measured = phase !== 'warmup';
  const index = (exec.vu.idInTest - 1) % data.sessions.length;
  const session = data.sessions[index];
  const other = data.sessions[(index + 1) % data.sessions.length];
  const result = processOnce(session, {});

  if (result.outcome === 'rejected') {
    if (measured) { rejected.add(1); taskErrors.add(true); }
    sleep(1);
    return;
  }
  if (result.outcome !== 'succeeded') {
    if (measured) { failedTasks.add(1, { code: String(result.code) }); taskErrors.add(true); }
    sleep(1);
    return;
  }

  const body = result.download.body;
  const bytes = body ? new Uint8Array(body) : new Uint8Array();
  const hash = body ? await sha256(body) : '';
  // El otro usuario no debe poder leer esta solicitud (aislamiento bajo carga).
  const probe = http.get(`${BASE_URL}/api/v1/processing-requests/${result.requestId}`, {
    headers: { Authorization: `Bearer ${other.token}` }, tags: { operation: 'isolation_probe' }, timeout: '60s',
    responseCallback: http.expectedStatuses(404), // 404 es la respuesta correcta, no un fallo HTTP
  });
  const metrics = result.terminal.metrics || {};
  const valid = check(result, {
    'PNG descargado de Storage': () => result.download.status === 200 && hasPngSignature(bytes),
    'igual al resultado de referencia validado': () => hash === data.referenceHash,
    'métricas GPU con el mismo requestId': () => metrics.request_id === result.requestId && metrics.gpu_time_ms >= 0,
    'hilos = producto de bloque y grid': () => metrics.threads_launched ===
      metrics.block_x * metrics.block_y * metrics.block_z * metrics.grid_x * metrics.grid_y * metrics.grid_z,
  });
  const isolated = check(probe, { 'otro usuario recibe 404': (r) => r.status === 404 });
  isolationViolations.add(!isolated);
  if (!measured) return;
  resultMismatch.add(!valid);
  taskErrors.add(!valid);
  if (valid) {
    completed.add(1);
    // request_id permite unir cada duración con sus métricas GPU y los logs del servicio.
    completedDuration.add(result.elapsed, { request_id: result.requestId });
    pollCount.add(result.polls);
  } else {
    failedTasks.add(1, { code: 'RESULT_MISMATCH' });
  }
}

export function handleSummary(data) {
  const setup = data.setup_data || {};
  const report = {
    run: RUN,
    plan: PLAN,
    scenario: { image: 'load-tests/data/escenario-192.png', size: '192x192', filter: FILTER, parameters: PARAMETERS },
    reference: { requestId: setup.referenceRequestId, sha256: setup.referenceHash, validPng: setup.referenceValid },
    phases,
    metrics: data.metrics,
    state: data.state,
  };
  const files = {};
  files[`${OUT}/${RUN}/summary.json`] = JSON.stringify(report, null, 2);
  if (setup.referencePng) files[`${OUT}/${RUN}/reference.b64`] = setup.referencePng;
  files.stdout = `\n[${RUN}] completados=${(data.metrics.processing_completed || { values: { count: 0 } }).values.count}` +
    ` rechazados=${(data.metrics.processing_rejected || { values: { count: 0 } }).values.count}` +
    ` fallidos=${(data.metrics.processing_failed || { values: { count: 0 } }).values.count}\n`;
  return files;
}
