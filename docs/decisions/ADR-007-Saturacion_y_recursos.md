# ADR-007: Saturación y manejo de recursos

| Campo          | Valor                                                                                   |
| -------------- | ------------------------------------------------------------------------------------------ |
| Estado         | Parcialmente implementado: cola, tamaño de trama y red con rechazo y registro; `max_clients` y `max_output_bytes` no implementados |
| Fecha          | 2026-10-28                                                                               |
| Autor          | Equipo JUAN                                                                               |
| Req. afectados | RF-03, RF-23, RF-25, RNF-06, RNF-07, RNF-29, RNF-33                                       |
| Tipo           | Robustez / Recursos                                                                       |

## Contexto

ADR-003 ya resuelve la parte estructural de la cola y del límite de concurrencia (`max_concurrent_jobs`, `std::deque<JobId> queue_`), pero deja explícitamente pendiente "la política de saturación y backpressure" para un ADR posterior, este es ese ADR.

El límite de concurrencia (ADR-003) acota los **procesos** activos. Pero "saturación" en Avance 02 es más amplio: la cola misma tiene una capacidad máxima (RF-25), y el sistema en general debe aplicar backpressure o rechazo explícito al llegar a sus límites de cola, memoria, descriptores o clientes (RNF-29), sin perder trabajos ya aceptados ni bloquear indefinidamente.

Parte de esto ya está implementado como resultado del trabajo sobre concurrencia (`JobManager::submit()`, Issue 26): cuando `running_count_ >= max_concurrent_jobs_` y además `queue_.size() >= max_queue_size_`, la solicitud se rechaza antes de crear el Job, con un mensaje explícito y sin bloquear. Este ADR formaliza esa decisión y extiende el análisis a los demás recursos que RNF-29 menciona y que todavía no tienen una política explícita: número de clientes conectados simultáneamente y tamaño de los buffers de stdout/stderr acumulados por Job.

## Alternativas consideradas

### Alternativa 1. Bloqueo indefinido hasta que haya cupo

Una solicitud que no puede atenderse de inmediato se queda esperando (bloqueando al cliente) hasta que se libere cupo, sin límite de cola ni rechazo.

**Ventajas:** nunca se "pierde" una solicitud por saturación, eventualmente todas entran.

**Desventajas y riesgos:** contradice RF-25 explícitamente ("sin bloquear indefinidamente"). Con un cliente que nunca se desconecta, el servidor acumularía solicitudes sin límite, arriesgando memoria y descriptores sin ninguna cota (RNF-29). Se descarta.

### Alternativa 2. Backpressure implícito (dejar de leer del socket del cliente)

Al saturarse, el servidor simplemente deja de leer del socket del cliente que envió la solicitud (sin rechazar explícitamente), confiando en que el cliente note la falta de respuesta y reintente más tarde.

**Ventajas:** evita construir un mensaje de error específico; es un patrón común en protocolos de streaming.

**Desventajas y riesgos:** no cumple RF-25 ("rechazar... de forma explícita"): el cliente no recibe ninguna indicación clara de que su solicitud fue rechazada por saturación, solo una conexión que no avanza, desde el cliente, de un servidor colgado o de un error de red. Dificulta además dar un mensaje útil (RF-02) y registrar el evento (RF-23). Se descarta como mecanismo principal, aunque el servidor de todas formas no debe bloquear su hilo único por un cliente lento (ya resuelto por el diseño no bloqueante de `Connection`, ADR-003).

### Alternativa 3. Rechazo explícito con límites configurables (cola + clientes + buffers)

Mantener el rechazo explícito ya implementado para la cola, y extenderlo con límites configurables adicionales:

- Capacidad máxima de la cola (`max_queue_size`, ya implementado).
- Número máximo de clientes conectados simultáneamente.
- Tamaño máximo acumulado de `stdout_data`/`stderr_data` por Job, para acotar el crecimiento de memoria de un Job de muy larga duración con salida abundante.

Cada límite se verifica en el punto correspondiente (al aceptar una conexión, al recibir una solicitud, al acumular salida de un Job) y, al excederse, la solicitud u operación se rechaza con un mensaje explícito y se registra en la bitácora (RF-23).

**Ventajas:**

- Es la continuación directa de lo que ya está implementado para la cola, no introduce un mecanismo nuevo, solo lo generaliza a los demás recursos que RNF-29 menciona.
- Cada rechazo es explícito, con mensaje y registro, cumpliendo RF-02, RF-23 y RF-25 de forma uniforme.
- No requiere bloquear nada: cada verificación es una comparación simple antes de aceptar, consistente con el modelo de un solo hilo sin operaciones bloqueantes (ADR-003).

**Desventajas y riesgos:**

- Agrega varios parámetros de configuración más (clientes máximos, tamaño máximo de buffer de salida) que deben documentarse junto a `max_concurrent_jobs`/`max_queue_size` (RF-16).
- Truncar `stdout_data`/`stderr_data` al llegar al límite implica decidir qué pasa con el Job: ¿se marca con una advertencia?, ¿se corta la salida y se avisa al cliente? Esta decisión de detalle queda documentada como pendiente de definir en la implementación (ver Consecuencias).

### Alternativa 4 Límite dinámico/adaptativo según memoria disponible del sistema

En vez de límites fijos configurados, el servidor mediría memoria/descriptores disponibles en tiempo real y ajustaría sus límites dinámicamente.

**Ventajas:** en teoría se adapta mejor a la carga real de la máquina.

**Desventajas y riesgos:** complejidad significativamente mayor (requiere sondear recursos del sistema continuamente), comportamiento menos predecible y más difícil de verificar de forma reproducible (contradice la exigencia de evidencia reproducible, RNF-02). No se justifica para el alcance académico del proyecto. Se descarta.

## Decisión

Se adopta la **Alternativa 3**, generalizando el rechazo explícito ya implementado para la cola a los demás recursos mencionados por RNF-29:

1. **Cola de Jobs** (ya implementado, Issue 26/ADR-003): `max_queue_size` configurable; al llegar al límite con todo el cupo de concurrencia ocupado, `submit()` rechaza la solicitud sin crear el Job, con mensaje explícito y registro en bitácora.
2. **Clientes conectados simultáneamente**: se define un límite configurable `max_clients` (propuesto: 50 por defecto, ajustable). Al llegar al límite, el listener (`UnixSocketListener`/futuro `TcpListener`, ADR-008) rechaza nuevas conexiones aceptándolas y cerrándolas de inmediato con un mensaje de error, o directamente no las acepta (`accept()` se posterga), y se registra el evento.
3. **Buffers de salida por Job**: se define un límite configurable `max_output_bytes` por Job (propuesto: 10 MiB por defecto) sobre la suma de `stdout_data` + `stderr_data`. Al alcanzarlo, el Job deja de acumular salida nueva pero **no se cancela ni se marca como fallido** solo por esto, se registra en la bitácora que la salida fue truncada, y el estado final (`exit_code`/`exit_signal`) sigue dependiendo únicamente de la terminación real del proceso.

En todos los casos: ningún límite bloquea el hilo único del event loop (ADR-003), ningún Job ya aceptado se pierde por un rechazo posterior, y cada rechazo es explícito (respuesta de error al cliente) y auditable (registro en bitácora, RF-14/RF-23).

### Razones de la decisión

1. **Continuidad con lo ya implementado.** El rechazo de cola llena ya sigue este patrón; generalizarlo evita introducir un mecanismo de backpressure distinto para cada recurso.
2. **Cumple RNF-29 de forma explícita y verificable**, en contraste con la Alternativa 2 (backpressure silencioso), que deja al cliente sin información clara.
3. **No compromete la regla de "un solo hilo sin bloqueos"** de ADR-003: cada verificación es una comparación de contador, no una espera.
4. **Acota la memoria de un Job de larga duración** sin necesidad de cancelarlo, distingue claramente "demasiada salida acumulada" de "Job con error", que son problemas distintos.

### Estado de implementación

| Elemento                                                                      | Estado             |
| -------------------------------------------------------------------------------- | ------------------- |
| Rechazo explícito por cola llena (`max_queue_size`)                            | Implementado (Hito 2); verificado en TC-016 y TC-027 |
| Registro en bitácora del rechazo por cola llena                                | Implementado (Hito 2); verificado en TC-027 |
| Rechazo y registro de tramas mayores a 1 MiB                                   | Implementado (entrega final, DEF-03); verificado en TC-012 y TC-027 |
| Rechazo y registro de conexiones TCP fuera de la red permitida                 | Implementado (entrega final, ADR-009); verificado en TC-011 y TC-027 |
| Resumen de salud administrativo (RF-24: activos, en cola, errores recientes)  | Implementado (entrega final); verificado en TC-013 |
| Límite configurable de clientes conectados simultáneamente (`max_clients`)     | No implementado |
| Rechazo explícito y registro al exceder `max_clients`                          | No implementado |
| Límite configurable de salida acumulada por Job (`max_output_bytes`)           | No implementado |
| Truncado de salida con registro, sin afectar el estado final del Job          | No implementado |

> **Revisión contra TC-016 y TC-024 (entrega final):** TC-016 verifica el rechazo explícito por cola llena (RF-25, RNF-29). TC-024 verifica que, bajo carga (200 Jobs y 400 conexiones abiertas y cerradas de golpe), el servidor vuelve a sus descriptores iniciales, no deja procesos y su memoria se estabiliza (RNF-33). Ninguno de los dos cubre `max_clients` ni `max_output_bytes`, porque no existen.
>
> **Riesgo aceptado para esta entrega:** sin `max_clients`, un cliente autorizado puede abrir muchas conexiones; el número queda limitado por el máximo de descriptores del proceso, y el acceso remoto solo se permite desde redes autorizadas (ADR-009, `docs/modelo-de-amenazas.md` §3). Sin `max_output_bytes`, un Job con salida muy grande la acumula completa en memoria y en la base, y su `list` puede superar el límite de 1 MiB por mensaje (limitación documentada en el manual de usuario). Implementar cualquiera de los dos límites después del candidato de entrega requiere un Change Request (regla de alcance del documento 6).

## Consecuencias

### Positivas

- Ningún recurso crece sin límite: cola, clientes y salida acumulada quedan todos acotados por configuración explícita.
- El cliente siempre recibe una razón clara cuando una solicitud se rechaza por saturación, en vez de una conexión que simplemente no avanza.
- La bitácora permite diagnosticar, después del hecho, cuántas solicitudes se rechazaron y por qué límite. Insumo directo para RF-24 (resumen de salud) y para la evidencia de pruebas de carga (RNF-33).
- El diseño no agrega sincronización ni bloqueos nuevos; se apoya en los mismos contadores simples que ya usa ADR-003.

### Negativas y riesgos

- Más parámetros de configuración que el equipo debe documentar y mantener consistentes entre sí (p. ej. `max_clients` demasiado bajo podría rechazar clientes legítimos durante una demostración con varios integrantes conectados a la vez).
- Truncar la salida de un Job sin marcarlo como fallido puede ocultar información relevante al usuario si no se comunica con claridad en la respuesta de `status`, debe documentarse en la guía de usuario que la salida pudo ser truncada.
- Un límite de clientes mal calibrado durante la demostración de concurrencia (RNF-04, al menos 3 Jobs simultáneos) podría interferir con la prueba si los clientes de verificación cuentan contra ese límite, debe verificarse que el límite propuesto (50) sea holgado para los escenarios de prueba documentados.

## Evidencia / prototipo

La validación deberá demostrar progresivamente:

1. Confirmar (ya cubierto por la evidencia de Issue 26, `verif/results/run-2026-10-27-issue26/`) que la cola llena rechaza explícitamente sin perder Jobs ya aceptados.
2. Conectar clientes hasta alcanzar `max_clients` y confirmar que la siguiente conexión se rechaza explícitamente, sin afectar a los clientes ya conectados.
3. Generar salida continua en un Job hasta superar `max_output_bytes` y confirmar que el Job sigue corriendo y terminando normalmente, con la salida truncada y el evento registrado en bitácora.
4. Prueba de estrés combinada (varios clientes, cola llena, Jobs de salida abundante) confirmando que memoria, descriptores y procesos se liberan correctamente al concluir (RNF-33).

La evidencia se almacenará en `verif/results/<run-id>/`, siguiendo el formato acordado en ADR-003.

## Requisitos afectados

| Requisito | Relación                                                                           |
| --------- | ------------------------------------------------------------------------------------- |
| RF-03     | La cola, con capacidad máxima, sigue siendo el mecanismo para Jobs sin capacidad inmediata. |
| RF-23     | Toda solicitud que exceda un límite configurado se rechaza y se registra.          |
| RF-25     | Generaliza el rechazo explícito por saturación ya implementado para la cola.      |
| RNF-06    | El límite de salida por Job evita que un solo Job agote la capacidad de almacenamiento de metadatos/resultados. |
| RNF-07    | La cola sigue sin iniciar más procesos que el límite de concurrencia (sin cambios respecto a ADR-003). |
| RNF-29    | Define explícitamente backpressure/rechazo para cola, clientes y buffers de salida. |
| RNF-33    | Las pruebas de estrés deben confirmar liberación de recursos bajo los límites definidos aquí. |

## Verificación

Pruebas que verifican esta decisión y sus riesgos de saturación (RNF-34):

| Prueba | Qué verifica |
| ------ | ------------ |
| TC-016 (`verif/scripts/tc-016.sh`) | Con la cola llena, la siguiente solicitud se rechaza sin crear el Job |
| TC-024 (`verif/scripts/tc-024.sh`) | Bajo carga, el servidor libera descriptores, procesos y memoria |
| TC-027 (`verif/scripts/tc-027.sh`) | Las solicitudes que exceden un límite se rechazan y se registran |
| `tests/test_concurrency_queue.cpp` | Catch2 `[queue]`: límite de concurrencia y rechazo por cola llena (`[RF-25]`) |
