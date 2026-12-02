# CHANGELOG — J.U.A.N. (JobRunner)

Notas de cada versión etiquetada. El formato sigue [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/). Las etiquetas del repositorio usan el formato `RELEASE_V_XX`.

---

## [RELEASE_V_03] — Entrega final — 2026-12-01

Versión candidata a aceptación final. Agrega la operación remota dentro de una LAN o VPN, completa la verificación de todos los requisitos y corrige los defectos encontrados durante la verificación.

### Agregado

- **Operación remota por TCP** (RF-18, RF-19): `--tcp-port` y `--tcp-bind` en el servidor; el cliente acepta `host:puerto` además de la ruta del socket Unix. Las operaciones son idénticas por ambos transportes (ADR-008).
- **Restricción de acceso por red** (RF-20, RNF-12, RNF-13): `--allow-network` con direcciones o rangos IPv4 (CIDR). Sin entradas no se acepta ningún cliente remoto; el origen se valida antes de leer datos y los rechazos se registran (ADR-009).
- **Resumen de salud** (RF-24): comando `health` con trabajos en ejecución, en cola y fallos recientes.
- **Versión del protocolo** (RNF-32): toda solicitud debe llevar `"version": 1`; las incompatibles se rechazan explícitamente.
- **Modelo de amenazas** (`docs/modelo-de-amenazas.md`, RNF-16) y ADR-007 a ADR-009 (saturación, protocolo y seguridad).
- **Casos de verificación TC-004 a TC-008 y TC-010 a TC-034** con sus scripts, y la matriz de trazabilidad con los 64 requisitos (RF-01 a RF-30, RNF-01 a RNF-34).
- **Pruebas Catch2** de red, protocolo, manejador de solicitudes y lanzador de procesos: 126 en total.
- **CR-01** con análisis de impacto (`docs/change-requests/`) y entradas nuevas en el registro de uso de IA.

### Corregido

| ID | Problema | Corrección |
|---|---|---|
| DEF-01 / INC-07 | El servidor moría por `SIGPIPE` al responder a un cliente que había cerrado su lectura | `send(..., MSG_NOSIGNAL)` en `Connection` |
| DEF-02 | Un trabajo terminado por señal guardaba `exit_code` = `-1` en lugar de omitirlo | `exit_code` solo se guarda si el proceso salió normalmente |
| DEF-03 | Una trama de más de 1 MiB se rechazaba sin registrarse en la bitácora | El rechazo se registra con el origen del cliente |
| DEF-04 | Las cancelaciones no quedaban en la bitácora | `job cancelado por solicitud` con el id del trabajo |
| DEF-05 | Cinco ADR no citaban la prueba que verifica la decisión | Sección `## Verificación` en ADR-004, 005, 007, 008 y 009 |
| INC-03 | Los trabajos heredaban sockets del servidor | `SOCK_CLOEXEC` en los sockets de escucha y en las conexiones Unix |

Cada corrección tiene una prueba de regresión que falla sin ella.

### Cambiado

- `README.md` y `docs/user-guide/USER_MANUAL.md` describen la operación local y remota, la compilación con CMake, el comando `health` y qué registra la bitácora.
- `verif/README.md` se eliminó; las instrucciones de prueba están en el `README.md` y en la matriz.

### Verificación

Corrida `verif/results/run-2026-12-01-05/`, repetida sobre `main` en `424027f`:

- Compilación desde cero con `-Wall -Wextra -Wpedantic`: 0 advertencias.
- Catch2: 126/126.
- TC-001 a TC-034: todos PASS.
- Demo remota con dos espacios de red aislados que simulan dos equipos de una LAN (`verif/results/run-2026-12-01-netns/`): operación por TCP desde la IP permitida y rechazo registrado desde una IP no permitida (RNF-26).
- Demo con un tercero usando solo la guía (TC-015, paso 3; RNF-23), confirmada por el equipo sin registro almacenado.
- Matriz: 64 de 64 requisitos en PASS, 0 FAIL.

### Limitaciones conocidas

- Sin cifrado ni autenticación de clientes: el acceso remoto depende de una LAN o VPN de confianza y de la lista de redes permitidas.
- Sin archivo de configuración; la capacidad de la cola (10) y el plazo de cancelación (5 s) son fijos.
- Solo IPv4 para TCP.
- La bitácora usa hora local sin zona horaria; las respuestas usan UTC.
- La respuesta de `list` incluye la salida completa de cada trabajo y puede superar el límite de 1 MiB con salidas grandes.

---

## [RELEASE_V_02] — Hito 2: núcleo local con persistencia y recuperación — 2026-10-30

### Agregado

- **Límite de concurrencia configurable y cola FIFO** de hasta 10 trabajos, con rechazo explícito cuando está llena (RF-03, RF-05, RF-25; ADR-003).
- **Persistencia en SQLite** (`--data-dir`, `--reset-db`) con bloqueo de instancia única (RF-12; ADR-004).
- **Recuperación al arrancar**: los trabajos en cola se reencolan, los interrumpidos pasan a `FAILED` y los restos verificados se terminan (RF-13, RNF-10; ADR-005).
- **Escalamiento de cancelación** de `SIGTERM` a `SIGKILL` tras 5 s, dirigido al grupo de procesos (RF-30; ADR-006).
- **Cierre controlado** sin procesos huérfanos (RF-15, RNF-25).
- Manejo de fallos al crear el proceso de un trabajo (RF-29).
- ADR-004 a ADR-006, registro de incidentes INC-01 a INC-06 y caso TC-009.

### Corregido

- Trabajos huérfanos al apagar el servidor (INC-02).

---

## [RELEASE_V_01.1] — 2026-10-03

### Corregido

- Error de compilación tras un conflicto de fusión: se restituyó la función `to_iso8601()`.

---

## [RELEASE_V_01] — Avance 1: MVP local — 2026-10-02

### Agregado

- Servidor y cliente comunicados por socket Unix con mensajes JSON delimitados por longitud.
- Envío de trabajos con identificador único, ejecución en procesos separados y estados `QUEUED`, `RUNNING`, `SUCCEEDED`, `FAILED` y `CANCELED` (RF-01, RF-02, RF-06).
- Captura separada de stdout y stderr, código de salida y tiempos (RF-07, RF-11).
- Consulta, listado con filtro y cancelación de trabajos (RF-08, RF-09, RF-10).
- Detección de solicitudes duplicadas (RF-27).
- ADR-001 a ADR-003, manual de usuario, matriz de trazabilidad inicial y casos TC-001 a TC-003.

### Corregido

- La cancelación solo funcionaba del lado del cliente: se desbloquean las señales en el hijo antes de `exec` (issue #20).

[RELEASE_V_03]: https://github.com/albertgatez/JobRunner/compare/RELEASE_V_02...main
[RELEASE_V_02]: https://github.com/albertgatez/JobRunner/compare/RELEASE_V_01.1...RELEASE_V_02
[RELEASE_V_01.1]: https://github.com/albertgatez/JobRunner/compare/RELEASE_V_01...RELEASE_V_01.1
[RELEASE_V_01]: https://github.com/albertgatez/JobRunner/releases/tag/RELEASE_V_01
