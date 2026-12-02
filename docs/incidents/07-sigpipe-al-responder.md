# INC-07 — El servidor muere por SIGPIPE al responder a un cliente que ya cerró su lectura

- Fecha: 2026-12-01
- Identificador en la matriz de trazabilidad: DEF-01 (RF-22, RNF-08)
- Síntomas: en el paso 5 de `verif/scripts/tc-008.sh`, modo `cierra-lectura`, el cliente envía una solicitud completa y cierra su lado de lectura antes de recibir la respuesta. El servidor termina con código 141 y el Job que estaba en ejecución se pierde con él. Resultado: `RESULTADO TC-008: FAIL` con 38/40 comprobaciones.
- Evidencia recolectada (antes de modificar):
  - `verif/results/run-2026-12-01-01/tc-008-output.txt`: `[FAIL] cierra-lectura: el servidor sigue vivo y atiende` (`el servidor terminó (código 141)`) y `[FAIL] el Job en ejecución no se vio afectado (RF-22)`. La corrida se hizo como usuario no root sobre `c4edbfb`.
  - `verif/results/run-2026-11-04-0038/tc-008-output.txt`: el mismo fallo en una corrida anterior; el defecto no es intermitente.
  - El código 141 es 128 + 13, es decir, el proceso terminó por la señal 13 (`SIGPIPE`).
- Hipótesis:
  1. El fallo depende del entorno (root y `RLIMIT_NPROC`), como sugiere la nota de `tc-020.sh`. **Descartada:** la corrida fue como usuario normal y el fallo está en el paso 5, no en los pasos 1-3 que usan `prlimit`.
  2. El servidor recibe `SIGPIPE` al escribir en un socket cuyo otro extremo ya no lee. **Confirmada:** el modo `cierra-antes-de-leer`, donde el cliente cierra por completo, pasa, porque el servidor detecta el EOF antes de responder. En `cierra-lectura` el servidor sí intenta escribir la respuesta.
- Causa raíz: `Connection::on_writable()` ([connection.cpp](../../src/network/connection.cpp)) escribía la respuesta con `::write()`. Cuando el otro extremo ya cerró su lectura, el kernel envía `SIGPIPE` al proceso. El servidor no ignora esa señal (solo atiende `SIGINT`, `SIGTERM` y `SIGCHLD` vía `signalfd`), así que se aplica la acción por defecto, que termina todo el proceso. La rama de error que cierra la conexión nunca llegaba a ejecutarse.
- Corrección / mitigación / aceptación de riesgo: **corregido.** `Connection::on_writable()` ahora usa `::send(fd, ..., MSG_NOSIGNAL)`. El kernel devuelve `EPIPE` en lugar de enviar la señal; ese error cae en la rama existente que cierra solo esa conexión. Se eligió `MSG_NOSIGNAL` en vez de ignorar `SIGPIPE` en todo el proceso porque el cambio queda acotado a la clase que escribe en sockets y no modifica la disposición de señales que heredan los Jobs al hacer `execvp`. `Connection` solo trabaja con sockets (Unix y TCP), así que `send()` es válido en todos sus usos.
- Prueba de regresión añadida: Catch2 `"responder a un cliente que cerro su lectura cierra la conexion sin SIGPIPE"`, etiquetas `[connection][DEF-01]`, en `tests/network/connection_test.cpp`. El cliente de un `socketpair` hace `shutdown(SHUT_RD)`, envía una solicitud y la prueba verifica que la conexión se cierra sin terminar el proceso.
  - Sin la corrección, `./build/jobrunner_tests "[DEF-01]"` termina con código 141.
  - Con la corrección pasa (`verif/results/run-2026-12-01-02/def-01-regresion.txt`).
  - Verificación de sistema: `tc-008.sh` pasa 40/40 en `verif/results/run-2026-12-01-02/tc-008-output.txt`. Catch2 completo: 121/121.
- Estado: CERRADO
