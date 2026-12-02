# INC-03 — Los jobs heredan los sockets del servidor

- Fecha: 2026-10-30 (cerrado el 2026-12-01)
- Síntomas: durante el cierre del servidor, un cliente nuevo se quedó esperando en lugar de recibir un rechazo. Se cortó por timeout a los 2 s (`exit=124`).
- Evidencia recolectada (antes de modificar):
  - En `/proc/<pid>/fd` de un job `sleep 3` aparecen dos sockets del servidor (`5 -> socket:[14871]` y `6 -> socket:[14872]`). Se observó antes de `403e652`.
  - Se confirmó de nuevo el 2026-12-01 con TC-030 sobre `f40d4d1`: el job `sleep 30` tenía `10 -> socket:[82356]` y `11 -> socket:[82357]` (`verif/results/run-2026-12-01-04/tc-030-fds-del-job.txt`).
- Hipótesis:
  1. El servidor no cierra el socket al apagar. **Descartada:** `stop_accepting()` lo cierra.
  2. Otro proceso mantiene abierto el socket. **Confirmada:** el job lo heredó.
- Causa raíz: [unix_socket_listener.cpp](../../src/network/unix_socket_listener.cpp) creaba el socket de escucha con `socket(AF_UNIX, SOCK_STREAM, 0)` y aceptaba con `accept4(..., SOCK_NONBLOCK)`, ambos sin `SOCK_CLOEXEC`, así que sobrevivían al `execvp`. Mientras el job siguiera vivo, el socket aceptaba conexiones que nadie atendía y el job podía leer o escribir en la conexión de otro cliente. El socket de escucha TCP ([tcp_listener.cpp](../../src/network/tcp_listener.cpp)) tenía el mismo problema; sus conexiones aceptadas ya usaban `SOCK_CLOEXEC`.
- Corrección / mitigación / aceptación de riesgo: **corregido.** Los dos sockets de escucha se crean con `SOCK_STREAM | SOCK_CLOEXEC`, y `UnixSocketListener` acepta con `accept4(..., SOCK_NONBLOCK | SOCK_CLOEXEC)`. Se eligió `SOCK_CLOEXEC` al crear cada descriptor, en lugar de cerrar descriptores en el hijo antes de `execvp`, porque evita la ventana entre `socket()` y un `fcntl()` posterior y no depende de recorrer los descriptores abiertos.
- Prueba de regresión añadida: Catch2 `[listener][INC-03][RNF-16]` en `tests/network/unix_socket_listener_test.cpp`: el socket de escucha no agrega sockets heredables y la conexión aceptada tiene `FD_CLOEXEC`. Sin la corrección, la prueba falla; con ella, pasa (`verif/results/run-2026-12-01-05/regresiones-def-03-def-04-inc-03.txt`). A nivel de sistema, TC-030 pasa 9/9 y el job ya no hereda ningún socket (`verif/results/run-2026-12-01-05/tc-030-fds-del-job.txt`).
- Estado: CERRADO
