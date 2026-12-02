# ADR-008: Protocolo de comunicación

| Campo          | Valor                                                                                 |
| -------------- | ---------------------------------------------------------------------------------------- |
| Estado         | Implementado y verificado (framing, JSON, transporte Unix y TCP, versionado; TC-010, TC-012, TC-019, TC-023) |
| Fecha          | 2026-10-28                                                                             |
| Autor          | Equipo JUAN                                                                             |
| Req. afectados | RF-18, RF-19, RF-21, RF-22, RNF-14, RNF-24, RNF-32                                      |
| Tipo           | Protocolo / Red                                                                         |

## Contexto

El servidor ya expone un protocolo funcional sobre un socket Unix local (`AF_UNIX`):

- **Framing:** `FrameCodec` usa un prefijo de longitud de 4 bytes (big-endian) seguido del payload. El decodificador acumula bytes en un buffer y solo extrae un frame cuando está completo (`try_extract_frame()`), lo que ya tolera lecturas y escrituras parciales (RF-21, RNF-24).
- **Payload:** JSON (vía `nlohmann::json`), traducido a llamadas de `JobManager` por `RequestHandler`, que nunca ve el formato de framing ni expone JSON hacia el dominio.
- **Transporte:** únicamente `UnixSocketListener`, local a la máquina. El propio comentario de ese archivo ya anticipa que en Hito 3 un `TcpListener` con la misma forma (`AcceptCallback`) agregaría acceso remoto por LAN/VPN sin que `Connection`, el protocolo o `JobManager` cambien.

Lo que Avance 02 exige y todavía no está resuelto:

- Acceso remoto real (RF-18): hoy solo hay transporte local.
- Un cliente remoto necesita la misma semántica que uno local (RF-19): el framing y el payload ya son independientes del transporte, así que esto depende solo de agregar el transporte TCP correctamente.
- Versionado de protocolo explícito (RNF-32): hoy ningún mensaje declara una versión; un cliente con un formato distinto simplemente fallaría al parsear JSON, sin un rechazo explícito y diagnosticable.

Este ADR decide los cuatro puntos que Santiago identificó: transporte (TCP + protocolo propio vs. otros enfoques), codificación de payload (JSON vs. binario), framing (por longitud vs. delimitadores) y versionado/mensajes parciales.

## Alternativas consideradas

### Transporte: TCP + protocolo propio vs. HTTP vs. gRPC

**HTTP (REST):** cada operación (submit/status/list/cancel) como un endpoint HTTP.

- Ventajas: herramientas estándar (`curl`), semántica conocida.
- Desventajas: agrega una capa de framing (HTTP headers, keep-alive, chunking) redundante con lo que `FrameCodec` ya resuelve; requiere una librería HTTP adicional; el modelo de petición/respuesta de HTTP no es la forma más directa de representar un socket persistente con streaming de stdout/stderr en tiempo real si eso se quisiera agregar después.

**gRPC/Protobuf:** esquema binario fuertemente tipado con generación de código.

- Ventajas: tipado estricto, eficiencia de codificación.
- Desventajas: dependencia pesada para el alcance académico del proyecto; los mensajes binarios son más difíciles de inspeccionar manualmente durante la verificación (los scripts de `verif/` ya asumen poder leer el payload); no aporta un beneficio claro frente a JSON a la escala de este sistema (RNF-06: cientos de registros, no millones).

**TCP + protocolo propio (el ya implementado):** socket de flujo (`AF_UNIX` hoy, `AF_INET`/`AF_INET6` en Hito 3) con framing y payload propios.

- Ventajas: ya implementado y probado para el caso local; mínima dependencia adicional; el mismo `FrameCodec`/`Connection`/`RequestHandler` sirven sin cambios para el transporte remoto, solo cambia el listener (`TcpListener` en vez de `UnixSocketListener`).
- Desventajas: el equipo es responsable de la robustez del framing (ya resuelta) y de la seguridad de acceso (ADR-009), en vez de delegarlas a una librería madura.

### Codificación de payload: JSON vs. binario

**JSON (ya implementado):**

- Ventajas: legible para depuración y para los scripts de verificación en `verif/scripts/`; ya integrado en el proyecto (`nlohmann::json`); suficientemente eficiente a la escala de RNF-05/RNF-06.
- Desventajas: más pesado por byte que un formato binario; no es un problema real a esta escala.

**Binario (struct propio o Protobuf):**

- Ventajas: más compacto y rápido de parsear.
- Desventajas: dificulta la inspección manual durante pruebas y demostración; requiere definir y versionar un esquema binario a mano si no se usa Protobuf, lo cual duplica el trabajo que RNF-32 ya exige resolver para el versionado del protocolo en sí.

### Framing: por longitud vs. delimitadores

**Por longitud (ya implementado, `FrameCodec`):** 4 bytes de longitud + payload exacto.

- Ventajas: no depende de que el payload no contenga un carácter delimitador (un JSON con un salto de línea embebido en una cadena, por ejemplo, no rompe nada); permite saber de antemano cuántos bytes faltan para completar el frame, lo que simplifica la lectura no bloqueante parcial (RF-21, RNF-24).

**Por delimitador (p. ej. NDJSON, un JSON por línea terminada en `\n`):**

- Ventajas: más simple de depurar a simple vista con herramientas de línea de comandos (`nc`, `cat`).
- Desventajas: requiere "escapar" o garantizar que el payload nunca contenga el delimitador sin escapar, un riesgo real con JSON si no se serializa con cuidado; la lectura parcial es más frágil (hay que buscar el delimitador en cada fragmento recibido en vez de simplemente contar bytes).

### Versionado y mensajes parciales

**Mensajes parciales:** ya resueltos por el framing por longitud (`FrameCodec::feed()`/`try_extract_frame()`); no se reconsidera aquí.

**Versionado. Sin campo de versión (alternativa descartada):** un cliente con un formato de mensaje distinto simplemente produce un error de parseo JSON genérico o, peor, un campo ausente que el servidor interpreta con un valor por defecto incorrecto. No cumple RNF-32 ("rechazar mensajes incompatibles de forma explícita").

**Versionado. Campo `version` en el envelope de cada mensaje (elegida):** cada request/response incluye un campo `"version"` entero. El servidor valida ese campo antes de procesar el resto del mensaje y, si no coincide con una versión soportada, responde con un error explícito de versión incompatible sin intentar interpretar el resto del payload.

## Decisión

Se mantiene lo ya implementado: **TCP (sobre Unix socket local hoy, extendido a `AF_INET`/`AF_INET6` en Hito 3) con protocolo propio, payload JSON y framing por longitud** y se agrega **versionado explícito** para cumplir RNF-32:

1. **Transporte:** se agrega `TcpListener`, con la misma interfaz (`AcceptCallback`) que `UnixSocketListener`, de modo que `Connection`, `FrameCodec` y `RequestHandler` no cambian. El origen del cliente (`client_origin`, usado para la ventana de duplicados RF-27 y para la bitácora) pasa de `"pid:<pid>"` (vía `SO_PEERCRED`, solo válido en `AF_UNIX`) a `"tcp:<ip>:<puerto>"` (vía `getpeername()`) cuando la conexión llega por `TcpListener`, tiene el mismo concepto, formato adaptado al transporte.
2. **Payload:** se mantiene JSON.
3. **Framing:** se mantiene el framing por longitud de `FrameCodec`, sin cambios.
4. **Versionado:** se agrega un campo `"version"` (entero) en el envelope de cada mensaje de solicitud y de respuesta. El valor actual es `1`. Antes de interpretar el resto del mensaje, `RequestHandler::handle()` valida ese campo: si está ausente o no corresponde a una versión soportada por el servidor, responde con un error explícito (`{"ok": false, "error": "version de protocolo no soportada"}`) sin intentar procesar el resto de la solicitud, y registra el intento en la bitácora.

### Razones de la decisión

1. **No se descarta nada que ya funciona.** El framing por longitud y JSON ya cumplen RF-21/RNF-24 y están probados; cambiar de enfoque solo para "usar algo más estándar" no aporta valor al alcance del proyecto.
2. **El transporte remoto es un cambio aislado.** Gracias a que `UnixSocketListener` ya expone la forma que un `TcpListener` debe replicar, agregar RF-18 no requiere tocar el protocolo ni el dominio, solo el listener y el origen del cliente.
3. **El versionado explícito es la pieza que realmente falta.** RNF-32 exige rechazo explícito de mensajes incompatibles; sin un campo de versión, el servidor no tiene ninguna base para distinguir "versión vieja del cliente" de "mensaje corrupto".
4. **JSON sigue siendo la opción correcta a esta escala.** Los beneficios de un formato binario (Protobuf/gRPC) no compensan la complejidad adicional para un sistema con las cargas de RNF-05/RNF-06.

### Estado de implementación

| Elemento                                                             | Estado              |
| ----------------------------------------------------------------------- | -------------------- |
| Framing por longitud (`FrameCodec`), tolerante a lecturas/escrituras parciales | Implementado (Hito 1) |
| Payload JSON, traducido por `RequestHandler`                          | Implementado (Hito 1) |
| Transporte local (`UnixSocketListener`)                               | Implementado (Hito 1) |
| `TcpListener` (transporte remoto, misma interfaz de `AcceptCallback`) | Implementado (entrega final); verificado en TC-010 |
| Origen de cliente `"tcp:<ip>:<puerto>"` para conexiones TCP           | Implementado: se obtiene de la dirección que devuelve `accept4()`, equivalente a `getpeername()` |
| Campo `"version"` en el envelope de request/response                 | Implementado (entrega final); verificado en TC-023 |
| Rechazo explícito de versión incompatible, con registro en bitácora  | Implementado (entrega final); verificado en TC-023 y TC-026 |
| Registro del rechazo de tramas mayores a 1 MiB                        | Implementado (entrega final, DEF-03); verificado en TC-027 |

> **Diferencias con la decisión original:** el transporte TCP solo acepta IPv4 (`AF_INET`); `AF_INET6` no se implementó. El mensaje de versión incompatible es `"version de protocolo no soportada (se espera 1)"`.

## Consecuencias

### Positivas

- Agregar acceso remoto (RF-18) no obliga a rediseñar el protocolo ni el dominio, es por diseño, un cambio localizado al listener.
- El versionado explícito da un camino claro para evolucionar el protocolo más adelante sin romper clientes existentes silenciosamente.
- JSON y el framing por longitud siguen siendo fáciles de inspeccionar durante la verificación manual y con los scripts de `verif/`.

### Negativas y riesgos

- El cambio de `client_origin` (de `"pid:<pid>"` a `"tcp:<ip>:<puerto>"`) debe mantenerse consistente en la bitácora y en la ventana de duplicados (RF-27); si el formato no se documenta claramente, los registros mezclados de clientes locales y remotos pueden confundirse en la revisión.
- Un cliente antiguo sin el campo `"version"` debe recibir un error explícito y comprensible, no un fallo de parseo genérico, debe probarse específicamente ese caso.
- JSON sigue siendo más pesado que un formato binario; si en el futuro la carga creciera significativamente más allá de lo que RNF-05/06 exigen, esta decisión debería revisarse.

## Evidencia / prototipo

La validación deberá demostrar progresivamente:

1. Confirmar que un mensaje fragmentado en múltiples lecturas del socket se reconstruye correctamente (ya cubierto por el diseño de `FrameCodec`, pero debe tener un caso de prueba explícito si no lo tiene aún).
2. Enviar un mensaje con un campo `"version"` no soportado y confirmar que el servidor responde con el error explícito sin intentar ejecutar la operación solicitada.
3. Enviar un mensaje sin el campo `"version"` y confirmar el mismo rechazo explícito.
4. Una vez implementado `TcpListener`: conectar un cliente remoto (otra máquina en la misma red privada o VPN, ver ADR-009) y confirmar que `submit`/`status`/`list`/`cancel` tienen la misma semántica que un cliente local (RF-19).
5. Confirmar que `client_origin` para conexiones TCP se registra de forma legible y distinguible en la bitácora.

La evidencia se almacenará en `verif/results/<run-id>/`, siguiendo el formato acordado en ADR-003.

## Requisitos afectados

| Requisito | Relación                                                                         |
| --------- | ------------------------------------------------------------------------------------ |
| RF-18     | El transporte TCP (Hito 3) es lo que habilita el acceso remoto documentado.        |
| RF-19     | El protocolo (framing + JSON) es idéntico para clientes locales y remotos; solo cambia el transporte. |
| RF-21     | El framing por longitud ya delimita mensajes y tolera lecturas/escrituras parciales. |
| RF-22     | El manejo de desconexiones de `Connection` no depende del transporte subyacente.    |
| RNF-14    | `FrameCodec::kMaxFrameSize` ya valida la longitud declarada de cada mensaje.        |
| RNF-24    | El protocolo ya funciona con mensajes fragmentados y solicitudes secuenciales.      |
| RNF-32    | Este ADR define explícitamente el campo de versión y el rechazo de incompatibilidades. |

## Verificación

Pruebas que verifican esta decisión y sus riesgos (RNF-34):

| Prueba | Qué verifica |
| ------ | ------------ |
| TC-010 (`verif/scripts/tc-010.sh`) | El mismo protocolo funciona por socket Unix y por TCP con los mismos resultados |
| TC-012 (`verif/scripts/tc-012.sh`) | Mensajes fragmentados, tramas mayores a 1 MiB y desconexiones a medias |
| TC-019 (`verif/scripts/tc-019.sh`) | Una desconexión después de `submit` no afecta al Job |
| TC-023 (`verif/scripts/tc-023.sh`) | Las solicitudes sin `version` o con otra versión se rechazan explícitamente |
| `tests/protocol/frame_codec_test.cpp`, `tests/network/connection_test.cpp` | Catch2 `[codec]` y `[connection]`, incluidas las regresiones `[DEF-01]` y `[DEF-03]` |

Riesgo adicional: el protocolo no cifra ni autentica. Se mitiga con la restricción por red de ADR-009 y queda documentado en `docs/modelo-de-amenazas.md`.
