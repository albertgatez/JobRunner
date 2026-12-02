# CR-01 — Renombrar los comandos del CLI a la "nomenclatura Juan"

- Fecha: 2026-12-01 (propuesta original: issue #35, 2026-10-03)
- Solicitante: equipo (issue #35). [Confirmar si el cliente lo pidió o lo aprobó como Change Request formal]
- Contexto y motivación:
  - El issue #35 propone, "para mayor originalidad", cambiar el nombre de los comandos por nombres temáticos: `JuanMuerto` (Job muerto), `JuanLazado` (obtener información de un Job), `JuanEstablo` (poner en espera un Job), `JuanCorriendo` (iniciar un Job), "y más ejemplos según la imaginación del usuario".
  - Hoy el CLI y el protocolo usan `submit`, `status`, `list`, `cancel` y `health` (ADR-008), y toda la documentación y las pruebas los usan.
  - La propuesta no es un cambio de nombre uno a uno:
    - No define nombre para `list`, `health` ni `submit` (`JuanCorriendo`, "iniciar", podría ser `submit` o reanudar un Job).
    - `JuanEstablo` ("poner en espera") es una **operación nueva**: el sistema no tiene pausa ni un estado de espera manual.
    - "Según la imaginación del usuario" no se puede especificar ni verificar.

- Impacto en requisitos (RF/RNF):

  | Requisito | Impacto |
  |---|---|
  | RF-17 (ayuda y códigos de salida) | La ayuda (`jobrunner-cli` sin argumentos) y los mensajes de uso cambian |
  | RF-19 (misma semántica local y remota) | Sin impacto si solo cambia el CLI; si cambian los `op` del protocolo, todo cliente remoto debe actualizarse a la vez |
  | RNF-21 (errores que indican la operación) | Los mensajes deberían usar el nombre nuevo; un nombre no descriptivo hace menos clara la operación que falló |
  | RNF-23 (un tercero usa el sistema solo con la guía) | **Riesgo alto**: un nombre como `JuanLazado` no dice qué hace; la demo con un tercero, aún pendiente, se volvería más difícil |
  | RNF-32 (versión del protocolo) | Si cambian los `op`, es un cambio incompatible: requiere `"version": 2` y mantener la versión 1 o romper clientes |
  | RF-06 (cinco estados) | `JuanEstablo` exigiría un estado nuevo (p. ej. `PAUSED`) fuera de la línea base |

- Impacto en arquitectura/ADR:
  - Solo alias en el CLI: `src/client/main.cpp` (5 ramas de comando). Sin cambio de ADR.
  - Renombrar el protocolo: además `src/server/request_handler.cpp` (5 operaciones), ADR-008 (nueva versión del protocolo y política de compatibilidad).
  - Agregar pausa: `JobManager`, `ProcessLauncher` (`SIGSTOP`/`SIGCONT`), modelo de estados, persistencia (`state` en SQLite), recuperación (¿qué pasa con un Job pausado tras un reinicio?), ADR-003, ADR-005 y ADR-006.

- Impacto en estimación/cronograma:

  | Alcance | Esfuerzo estimado |
  |---|---|
  | Alias opcionales en el CLI (mantener los nombres actuales) | 2-4 h, más documentación y volver a correr la regresión (~10 min automatizados) |
  | Renombrar los `op` del protocolo con versión 2 compatible | 1-2 días: código, ADR-008, 25 de 35 scripts y 3 archivos de pruebas Catch2 que usan los comandos |
  | Operación de pausa (`JuanEstablo`) | Varios días: requisito nuevo, ADR, estados, persistencia, recuperación y casos de prueba nuevos |

  El proyecto está en candidato de entrega. El documento *6. Hitos y Revisiones Técnicas* (Regla de alcance) indica que no se incorporan funciones nuevas después del candidato de entrega salvo para corregir incumplimientos.

- Impacto en riesgos:
  - Romper los 34 casos de verificación y la evidencia ya reunida justo antes de la aceptación.
  - Clientes remotos incompatibles si se cambia el protocolo sin versión nueva.
  - Peor usabilidad (RNF-21, RNF-23) con nombres que no describen la operación.
  - Ampliación de alcance no controlada por la parte abierta de la propuesta ("según la imaginación del usuario").

- Impacto en plan de verificación (casos):
  - Solo alias: agregar un caso que compruebe que cada alias equivale a su comando (mismo `op`, misma respuesta) y actualizar TC-015 (ayuda).
  - Renombrar el protocolo: revisar 27 TC, 25 scripts, `tests/server/request_handler_test.cpp` y TC-023 (compatibilidad de versión).
  - Pausa: casos nuevos de transición, persistencia y recuperación de un Job pausado.

- Decisión de aceptación: **RECHAZADO para la versión final** (propuesta; pendiente de aprobación).
  - Razón: es una función nueva después del candidato de entrega, no corrige ningún incumplimiento, y su versión completa amplía el alcance (operación de pausa) y pone en riesgo RNF-23.
  - Alternativa para una versión posterior: alias opcionales **solo en el CLI**, con una tabla cerrada de nombres, manteniendo los nombres actuales y sin tocar el protocolo. La pausa, si se quiere, debe entrar como requisito nuevo con su propio CR.
  - Al aprobarse, cerrar el issue #35 con referencia a este CR.
- Aprobado por: [Pendiente — equipo / cliente]
