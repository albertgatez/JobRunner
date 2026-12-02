# ADR-009: Seguridad y acceso remoto

| Campo          | Valor                                                                           |
| -------------- | ----------------------------------------------------------------------------------- |
| Estado         | Implementado y verificado (TC-011, TC-029, TC-030); falta la demo remota real (RNF-26) |
| Fecha          | 2026-10-28                                                                        |
| Autor          | Equipo JUAN                                                                       |
| Req. afectados | RF-18, RF-19, RF-20, RF-23, RNF-12, RNF-13, RNF-14, RNF-26                         |
| Tipo           | Seguridad                                                                         |

## Contexto

ADR-008 agrega `TcpListener` para que un cliente en otra máquina pueda enviar, consultar, listar y cancelar Jobs (RF-18) con la misma semántica que un cliente local (RF-19). Eso por sí solo no resuelve el aspecto de seguridad: exponer un socket TCP sin más lo abriría a cualquier dirección que pueda alcanzar esa interfaz de red.

Los requisitos relevantes son explícitos sobre el alcance permitido:

- RF-20: el acceso remoto debe restringirse a una **lista configurable de redes o direcciones permitidas** de la LAN/VPN.
- RNF-12: el servicio **no debe escuchar en interfaces públicas por defecto**.
- RNF-13: el acceso remoto debe limitarse a localhost, subredes privadas autorizadas o VPN configurada.
- RNF-26: la demostración remota se hace exclusivamente en la misma red privada o por VPN, **no se acepta exposición directa a Internet**, bajo ninguna circunstancia, ni siquiera temporal.

Es importante notar que estos requisitos hablan de **restricción de red** (de dónde puede venir una conexión), no de autenticación de usuario (quién es el cliente más allá de su dirección). Este ADR se limita a ese alcance; una capa de autenticación por credenciales queda fuera de lo exigido y se menciona solo como posible extensión futura.

## Alternativas consideradas

### Alternativa 1. Exponer el servicio en todas las interfaces, sin restricción

`TcpListener` escucha en `0.0.0.0` (todas las interfaces) sin ningún filtro de origen.

**Ventajas:** ninguna, es la opción más simple de implementar, pero no cumple ningún requisito de seguridad del proyecto.

**Desventajas y riesgos:** viola directamente RNF-12 (no escuchar en interfaces públicas por defecto), RNF-13 y RNF-26. Se descarta sin reservas.

### Alternativa 2. Delegar el control de acceso completamente a un firewall externo

El servidor escucha sin restricción propia; toda la seguridad de red se deja a reglas de `iptables`/`ufw`/equivalente configuradas por fuera de la aplicación.

**Ventajas:** evita escribir lógica de validación de red dentro del servidor; es un enfoque común en despliegues reales.

**Desventajas y riesgos:** no es autocontenido ni documentable dentro del propio proyecto, la evidencia de Avance 02 exige pruebas reproducibles desde un clon limpio (RNF-02), y una regla de firewall externa no viaja con el repositorio ni se verifica con los scripts de `verif/`. Tampoco permite dar un mensaje de rechazo explícito al cliente (RF-23 pide registrar solicitudes que excedan límites configurados; un firewall simplemente descarta el paquete, sin que el servidor lo sepa ni lo registre). Se descarta como mecanismo **único**, aunque se recomienda como capa complementaria (ver Decisión).

### Alternativa 3. Bind explícito + lista de redes permitidas validada por la aplicación

El servidor:

- Se enlaza (`bind`) por defecto a una dirección específica y no pública (p. ej. loopback, o una IP de una interfaz de LAN/VPN concreta), nunca a `0.0.0.0` por defecto.
- Mantiene una lista configurable de redes/direcciones permitidas (rangos CIDR), cargada desde configuración (RF-16).
- Al aceptar una conexión TCP, obtiene la IP del cliente (`getpeername()`) y la compara contra la lista; si no coincide con ninguna entrada permitida, cierra la conexión de inmediato, sin procesar ningún mensaje, y registra el intento (RF-23).

**Ventajas:**

- Cumple RF-20, RNF-12 y RNF-13 directamente y de forma autocontenida: la restricción vive en el código del proyecto, es parte de lo que se compila y se prueba desde un clon limpio.
- Permite un rechazo explícito y auditable, a diferencia de un firewall externo silencioso.
- Es consistente con el patrón ya usado para el socket Unix (`SO_PEERCRED` para obtener el origen); aquí se usa el análogo para TCP (`getpeername()`).

**Desventajas y riesgos:**

- No sustituye una buena práctica de red (un firewall del sistema operativo sigue siendo una capa de defensa razonable), pero el proyecto no debe depender únicamente de configuración externa al repositorio.
- Requiere mantener correctamente el formato de las entradas de la lista (direcciones individuales y rangos CIDR) y validarlas con cuidado para no introducir un error que permita más de lo previsto (p. ej. una comparación de prefijo mal implementada que acepte más direcciones de las documentadas).

### Alternativa 4. Autenticación por token/credenciales en cada mensaje, además del filtrado por red

Cada cliente debe enviar un token o credencial válida en cada solicitud, además de que su dirección de origen esté permitida.

**Ventajas:** añadiría una capa adicional de control de identidad, no solo de red.

**Desventajas y riesgos:** fuera del alcance explícito de RF-18..RF-20 y RNF-12..RNF-13, que hablan de restricción de red, no de autenticación de usuario. Agregar esto ahora expandiría el protocolo (ADR-008) sin que ningún requisito lo exija, y complicaría la demostración sin un beneficio exigido por la rúbrica. Se descarta para este ADR, pero se deja como una extensión futura compatible: el campo `"version"` del envelope de ADR-008 permite agregar un campo adicional de credencial en una versión futura del protocolo sin romper la ya definida.

## Decisión

Se adopta la **Alternativa 3**, complementada opcionalmente (no como sustituto) con reglas de firewall del sistema operativo durante el despliegue real:

1. **Bind no público por defecto (RNF-12).** La dirección de escucha de `TcpListener` es configurable (RF-16) y el valor por defecto nunca es `0.0.0.0`. Si no se especifica una dirección remota explícitamente, el servicio no escucha en ninguna interfaz pública.
2. **Lista configurable de redes permitidas (RF-20, RNF-13).** Un archivo o parámetro de configuración define los rangos CIDR o direcciones individuales permitidos (p. ej. `127.0.0.1/32`, `10.0.0.0/8`, o el rango asignado por la VPN del curso). Sin entradas configuradas, no se acepta ninguna conexión remota, el valor seguro por defecto es "nada permitido", nunca "todo permitido".
3. **Validación en el momento de aceptar la conexión.** `TcpListener` obtiene la IP del cliente vía `getpeername()` inmediatamente después de `accept()` y la compara contra la lista permitida **antes** de entregar el fd a `Connection`. Una dirección no permitida provoca el cierre inmediato del socket, sin llegar a leer ningún frame, y se registra el intento (IP, puerto, marca de tiempo) en la bitácora (RF-14, RF-23).
4. **Nunca exposición a Internet (RNF-26).** Esta regla es además operativa, no solo de código: la demostración y las pruebas con clientes remotos se realizan exclusivamente dentro de la misma red privada o por VPN, y así se documenta en la guía técnica. Ningún valor de configuración de este ADR debe usarse para exponer el servicio a una red pública, ni siquiera temporalmente para una prueba.
5. **Complemento recomendado, no obligatorio para la demostración académica:** un firewall del sistema operativo puede añadirse como capa adicional en un despliegue real, pero el cumplimiento de RF-20/RNF-13 en este proyecto no depende de su existencia, la aplicación valida por sí misma.

### Razones de la decisión

1. **Autocontenida y verificable.** A diferencia de la Alternativa 2, la restricción de red vive en el código del proyecto y puede probarse con un script de verificación reproducible, consistente con RNF-02.
2. **Rechazo explícito y auditable.** Cumple RF-23 de forma directa: cada intento no autorizado queda registrado, no simplemente descartado en silencio.
3. **Valor por defecto seguro.** "Nada permitido si no se configura" evita que un despliegue incompleto termine expuesto por omisión, es la lectura más estricta de RNF-12.
4. **Reutiliza un patrón ya presente en el proyecto.** El mismo concepto de "origen del cliente verificado al aceptar la conexión" que ya existe para `SO_PEERCRED` en el socket Unix se aplica aquí con `getpeername()` para TCP.

### Estado de implementación

| Elemento                                                                      | Estado             |
| -------------------------------------------------------------------------------- | ------------------- |
| `TcpListener` (prerrequisito, ver ADR-008)                                     | Implementado (entrega final) |
| Dirección de escucha configurable, sin valor por defecto público              | Implementado: `--tcp-bind`, por defecto `127.0.0.1`; verificado en TC-011 y TC-030 |
| Lista configurable de redes/direcciones permitidas (CIDR)                      | Implementado: `--allow-network`, repetible; sin entradas no se acepta ningún cliente remoto; verificado en TC-011 |
| Validación de IP del cliente al aceptar, antes de instanciar `Connection`      | Implementado (`CidrAllowlist` en `TcpListener::on_connection_ready()`); verificado en TC-011 |
| Registro en bitácora de intentos de conexión no autorizados                    | Implementado (`conexion TCP rechazada (fuera de la allowlist): tcp:<ip>:<puerto>`); verificado en TC-011 y TC-027 |
| Documentación operativa: demostración solo en red privada o VPN (RNF-26)       | Implementado: sección *Remote Access* del manual de usuario y `docs/modelo-de-amenazas.md` |
| Demostración remota real entre dos equipos de una LAN o VPN (RNF-26)           | Pendiente: TC-010 y TC-011 se ejecutaron en loopback |

> **Diferencia con la decisión original:** la lista de redes permitidas se configura con el parámetro `--allow-network`, no con un archivo de configuración (el punto 2 admitía cualquiera de las dos opciones).

## Consecuencias

### Positivas

- El acceso remoto queda restringido por diseño a lo que RF-20/RNF-13 exigen, sin depender de configuración externa al repositorio.
- Los intentos de conexión no autorizados quedan registrados, dando visibilidad operativa (RF-23, RF-24).
- El valor por defecto seguro ("nada permitido") reduce el riesgo de una exposición accidental durante el desarrollo o la demostración.
- El mecanismo reutiliza un patrón de diseño ya validado (origen de cliente verificado al aceptar), reduciendo el riesgo de introducir un enfoque nuevo no probado.

### Negativas y riesgos

- Una lista de redes permitidas mal configurada (demasiado amplia) anula la protección sin que el código lo detecte.
- Validar rangos CIDR correctamente requiere cuidado (errores de máscara de red pueden aceptar más o menos direcciones de las previstas); debe cubrirse con casos de prueba específicos, no solo revisión visual.
- Esta decisión no protege contra un atacante ya dentro de la red/VPN permitida, ese nivel de amenaza está fuera del alcance de RF-18..20/RNF-12..13, que hablan de restricción de red, no de un modelo de amenazas completo. Se documenta como limitación conocida.
- Si en el futuro se decide agregar autenticación (Alternativa 4), deberá hacerse como una nueva versión del protocolo (ADR-008) para no romper clientes existentes.

## Evidencia / prototipo

La validación deberá demostrar progresivamente:

1. Arrancar el servidor sin configurar ninguna red permitida y confirmar que ninguna conexión remota es aceptada (valor por defecto seguro).
2. Configurar una red permitida (p. ej. la subred de la VPN del curso) y confirmar que un cliente dentro de ese rango puede `submit`/`status`/`list`/`cancel` con la misma semántica que un cliente local (RF-19).
3. Intentar una conexión desde una dirección fuera de la lista permitida y confirmar el cierre inmediato, sin que se procese ningún mensaje, y el registro correspondiente en la bitácora.
4. Confirmar, inspeccionando la configuración de red del proceso (p. ej. `ss -tlnp` o equivalente), que el servicio no está escuchando en una interfaz pública cuando no se configuró explícitamente una.
5. Documentar en la guía técnica que cualquier demostración con clientes remotos se realiza únicamente dentro de la red privada o VPN del curso (RNF-26).

La evidencia se almacenará en `verif/results/<run-id>/`, siguiendo el formato acordado en ADR-003.

## Requisitos afectados

| Requisito | Relación                                                                          |
| --------- | ------------------------------------------------------------------------------------- |
| RF-18     | Habilita el acceso remoto que este ADR restringe por red.                          |
| RF-19     | La restricción de red no cambia la semántica de las operaciones para un cliente permitido. |
| RF-20     | Este ADR define explícitamente la lista configurable de redes/direcciones permitidas. |
| RF-23     | Los intentos de conexión no autorizados se rechazan y se registran.                |
| RNF-12    | El valor por defecto nunca es una interfaz pública.                                |
| RNF-13    | El acceso remoto queda limitado a localhost, subredes privadas autorizadas o VPN.  |
| RNF-14    | La validación de origen se suma a la validación de longitud/formato ya exigida para los mensajes de red. |
| RNF-26    | La demostración remota se documenta como exclusiva de red privada o VPN, nunca exposición pública. |

## Verificación

Pruebas que verifican esta decisión y sus riesgos de seguridad (RNF-34):

| Prueba | Qué verifica |
| ------ | ------------ |
| TC-011 (`verif/scripts/tc-011.sh`) | Un cliente fuera de la allowlist se rechaza y se registra; no se escucha en una interfaz pública por defecto |
| TC-029 (`verif/scripts/tc-029.sh`) | La bitácora no expone secretos ni contenido de los Jobs |
| TC-030 (`verif/scripts/tc-030.sh`) | Mínimo privilegio: sin root, sin TCP por defecto y sin descriptores del servidor heredados por los Jobs |
| `tests/network/cidr_allowlist_test.cpp`, `tests/network/tcp_listener_test.cpp`, `tests/network/unix_socket_listener_test.cpp` | Catch2: allowlist, rechazo antes de leer datos y `FD_CLOEXEC` en los sockets (`[INC-03]`) |
