# Modelo de amenazas — JobRunner (J.U.A.N.)

## 1. Alcance y supuestos

JobRunner es un servicio de ejecución de jobs operado dentro de una **LAN o
VPN de confianza** (RNF-26). No está diseñado, ni se demuestra, expuesto a
Internet público. El modelo de amenazas asume:

- La red (LAN física o túnel VPN) es confiable: no se protege contra un
  atacante que ya controla esa red o la ha comprometido.
- Quien opera el servidor y los clientes es parte del mismo equipo/curso;
  no hay usuarios múltiples con distintos niveles de confianza dentro de la
  LAN autorizada.
- El sistema operativo host (permisos de archivos, usuario que corre el
  proceso) se asume correctamente configurado; JobRunner no sustituye al
  endurecimiento del SO.

## 2. Qué se protege

| Activo | Protección implementada |
|---|---|
| El servicio no acepta conexiones remotas no autorizadas | `CidrAllowlist` (ADR-009): bind nunca en `0.0.0.0` por defecto (RNF-12), lista de redes/IPs permitidas validada en `TcpListener::on_connection_ready()` **antes** de leer cualquier byte del cliente; vacía por defecto = nada permitido (RNF-13, RF-20). |
| Visibilidad de intentos de acceso no autorizados | Todo intento rechazado se registra en la bitácora con IP:puerto de origen (RF-23) — no se descarta en silencio. |
| Mensajes malformados o desproporcionados no comprometen el servicio | `FrameCodec::kMaxFrameSize` (1 MiB) cierra la conexión ante un frame que declara un tamaño mayor (RNF-14); validación del campo `"version"` del protocolo rechaza mensajes con formato incompatible (#66) antes de procesarlos. |
| Liberación de recursos al cerrar | `stop_accepting()` en ambos listeners (Unix y TCP) ante SIGINT/SIGTERM; no quedan sockets de escucha abiertos tras un cierre controlado (RNF-25). |
| Procesos hijos no heredan descriptores innecesarios | `accept4(SOCK_CLOEXEC)` en `TcpListener` evita que el fd del socket del cliente sobreviva a un `execvp()` posterior (mismo riesgo que INC-03, corregido desde el diseño en el transporte TCP). |
| La bitácora no expone configuración sensible | Revisión manual de los `logger.info/error(...)` en `src/server/main.cpp`, `request_handler.cpp` y los listeners: no se imprime ninguna contraseña, token, clave o credencial (JobRunner no maneja ninguna); lo que se registra son eventos operativos (arranque, señales, IP:puerto de clientes, rechazos, apagado). |

## 3. Qué queda explícitamente fuera de alcance

- **Cifrado en tránsito.** El protocolo TCP no usa TLS. Se asume que la
  LAN/VPN ya provee confidencialidad de la capa de red (en el caso de VPN,
  por el propio túnel); JobRunner no añade una capa adicional de cifrado.
- **Autenticación de clientes.** No hay usuario/contraseña ni token por
  cliente (se consideró y se descartó explícitamente en ADR-009 como fuera
  del alcance de RF-18–20/RNF-12–13 para este hito; queda anotado ahí como
  posible extensión futura de versión de protocolo).
- **Protección contra un atacante dentro de la red autorizada.** Si una
  máquina dentro del rango permitido por `--allow-network` está
  comprometida, puede enviar jobs como cualquier otro cliente legítimo —
  no hay control de identidad por cliente, solo por origen de red.
- **Confidencialidad del contenido de los jobs.** Los comandos, argumentos
  y salida (stdout/stderr) de un job se almacenan y transmiten en claro;
  si un job maneja datos sensibles, es responsabilidad de quien lo envía,
  no del transporte.
- **Denegación de servicio por volumen de conexiones.** Se limita el
  tamaño de un frame individual (RNF-14) y la concurrencia de jobs
  (RF-05), pero no hay limitación de tasa de conexiones TCP entrantes por
  IP; un cliente autorizado que abre conexiones en exceso no se bloquea
  automáticamente.
- **El firewall del sistema operativo** se recomienda como capa
  complementaria (documentado en ADR-009), pero JobRunner no depende de él
  para su propia seguridad — ni lo configura ni lo verifica.

## 4. Resumen

La superficie de ataque que JobRunner activamente mitiga es: conexiones
remotas desde fuera de la red autorizada, mensajes malformados/sobredimensionados,
y fugas de recursos (fds, sockets) al cerrar. Todo lo que requiere confiar
en la red (cifrado, identidad de cliente, aislamiento entre pares de la
misma LAN) queda fuera de alcance por diseño y se documenta aquí en vez de
dejarse implícito, para que la demo y la defensa individual puedan señalar
con precisión qué garantiza el sistema y qué no.
