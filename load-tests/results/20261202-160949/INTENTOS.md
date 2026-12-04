# Corridas descartadas o repetidas (registro honesto)

## `stress_ext_intento1` y `recovery_ext_intento1` (2026-12-02 16:31–16:35)

- Plan: estrés extendido que arrancaba con **16 VU simultáneos** y subía hasta 128 VU.
- Qué pasó: al arrancar, 16 solicitudes llegaron al servicio GPU casi a la vez; la cola
  FIFO (capacidad 8) se llenó y **2 solicitudes recibieron `QUEUE_FULL`** (log
  `job.rejected`, requestId `b39667c2-daf8-4b8f-bd9a-c3962cebc14f` y
  `e3855a9a-31f8-427c-91b3-8b91ac0fa451`; WebFlux las dejó `rejected`).
- La regla de parada "errores ≥ 20 %" se evaluó cuando solo esas 2 tareas habían
  terminado (100 %), porque `delayAbortEval` (30 s) cuenta desde el inicio de la prueba y
  el estrés empezaba a los 55 s. k6 abortó con código 99 sin ninguna tarea completada:
  la parada no reflejó una degradación sostenida, sino una regla evaluada con una muestra
  insuficiente.
- `recovery_ext_intento1` (2 y 4 VU) se ejecutó después y completó 82/82 tareas sin
  errores.
- Corrección: el estrés extendido arranca con 8 VU y sube a 32 en 20 s, y la regla se
  evalúa desde los 120 s de prueba (≥ 65 s de datos del estrés). Se repitió como
  `stress_ext` y `recovery_ext`.
- Hallazgo que se conserva: **una ráfaga de más de 9 envíos simultáneos puede llenar la
  cola de 8 aunque el worker GPU tarde ~15 ms por tarea**; la capacidad de la cola, no el
  cálculo, limita la absorción de ráfagas.

En la corrida `stress` original la misma regla tenía `delayAbortEval` de 30 s; no hubo
errores, por lo que no influyó en el resultado.
