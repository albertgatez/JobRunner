# J.U.A.N.

## Propósito

**Job Utility for Administration of Nodes (J.U.A.N.)** es un software basado en Linux para ejecutar, monitorear, controlar y manejar trabajos local o remotamente sobre redes privadas, LAN o VPN. Soporta concurrencia, IPC, persistencia, recuperación, manejo de recursos, cancelación y comunicación por red.

## Miembros del equipo

- Alberto de Jesús Carlos Muro
- Daniel León Knight
- Fernando de Jesús Arreola Reyes
- Santiago De Alba Anaya

## Estado del proyecto

**Entrega final — Operación local y remota con persistencia y recuperación**

El servidor (`jobrunner-server`) y el cliente de línea de comandos (`jobrunner-cli`) se comunican por un socket Unix local y, de forma opcional, por TCP dentro de una LAN o VPN. Con esta versión es posible:

- Enviar un trabajo y obtener un identificador único; las solicitudes duplicadas del mismo cliente dentro de 3 segundos reutilizan el mismo trabajo.
- Ejecutarlo como un proceso separado, respetando un límite configurable de trabajos activos (3 por defecto) y una cola FIFO de hasta 10; con la cola llena, la solicitud se rechaza de forma explícita.
- Consultar su estado, sus tiempos, su código de salida y su salida estándar y de error por separado.
- Listar los trabajos, con filtro por estado, y consultar un resumen de salud del servicio (`health`).
- Cancelar un trabajo, con escalamiento de `SIGTERM` a `SIGKILL` si el proceso no termina en 5 segundos.
- Persistir el historial en SQLite y recuperarlo tras un reinicio o una caída: los trabajos en cola se reencolan y los que corrían se marcan como interrumpidos.
- Operar de forma remota por TCP, solo desde las redes autorizadas con `--allow-network`; por defecto el acceso remoto está desactivado.
- Registrar en la bitácora los eventos de cada trabajo y las solicitudes rechazadas, sin exponer argumentos ni salidas.
- Cerrar el servidor sin dejar procesos de trabajo vivos.
- Manejar solicitudes inválidas, mensajes demasiado grandes y desconexiones de clientes sin terminar el servicio.

Los cambios de cada versión están en el [CHANGELOG](CHANGELOG.md). Las limitaciones conocidas (sin cifrado ni autenticación de clientes, sin archivo de configuración) están en la sección *Limitations* del [manual de usuario](docs/user-guide/USER_MANUAL.md) y en el [modelo de amenazas](docs/modelo-de-amenazas.md).

## Construcción

**Requisitos:** Linux, un compilador compatible con C++20 (`g++` o `clang++`), CMake 3.14 o superior y las cabeceras de SQLite 3 (Fedora: `sqlite-devel`, Debian/Ubuntu: `libsqlite3-dev`). La primera compilación necesita internet: CMake descarga Catch2 y nlohmann/json, y SQLite si sus cabeceras no están instaladas. No se necesitan privilegios de root.

Desde la raíz del repositorio:

```bash
cmake -S . -B build
cmake --build build -j
```

## Ejecución

```bash
./build/jobrunner-server                                       # terminal 1 (socket /tmp/jobrunner.sock, base en ./data/jobrunner.db)
./build/jobrunner-cli /tmp/jobrunner.sock submit echo hola     # terminal 2
./build/jobrunner-cli /tmp/jobrunner.sock status 1
./build/jobrunner-cli /tmp/jobrunner.sock health
```

Acceso remoto desde otra máquina de la misma LAN o VPN (por ejemplo, servidor en `192.168.1.10`):

```bash
./build/jobrunner-server /tmp/jobrunner.sock 3 --tcp-port 9000 --tcp-bind 192.168.1.10 --allow-network 192.168.1.0/24
./build/jobrunner-cli 192.168.1.10:9000 list                   # en la máquina cliente
```

### Cómo correrlo en red, en general

1. Identifica la IP de la interfaz de red del servidor (`ip -4 addr show`) y el rango o IP de los clientes que deben poder conectarse.
2. Arranca el servidor con esa IP y el rango permitido:

   ```bash
   ./build/jobrunner-server /tmp/jobrunner.sock 3 \
       --tcp-port <PUERTO> --tcp-bind <IP-DEL-SERVIDOR> --allow-network <RED-PERMITIDA>/<PREFIJO>
   ```

   `--allow-network` acepta una IP sola (`/32` implícito) o un rango CIDR, y se puede repetir para permitir varias redes. Sin ninguna, el acceso remoto queda deshabilitado por defecto (RNF-12/RNF-13).
3. Desde cada cliente, usa `host:puerto` en vez de la ruta del socket:

   ```bash
   ./build/jobrunner-cli <IP-DEL-SERVIDOR>:<PUERTO> submit echo hola
   ```

4. Si el cliente y el servidor están en redes distintas (LAN separadas, VPN), asegúrate de que la ruta o VPN entre ambas ya esté activa antes de este paso: JobRunner no la crea ni la gestiona.
5. Nunca expongas el puerto a Internet directamente: `--allow-network` filtra por origen, pero no reemplaza un firewall ni cifra el tráfico (ver limitaciones en [docs/modelo-de-amenazas.md](docs/modelo-de-amenazas.md)).

Para probarlo sin dos equipos, `verif/scripts/demo-rnf26-netns.sh` crea dos espacios de red aislados en la misma máquina, sin root, y repite la demo de RNF-26 (instrucciones de uso al inicio del script).

Opciones del servidor: `--data-dir DIR`, `--reset-db`, `--tcp-port`, `--tcp-bind` y `--allow-network`; ver `./build/jobrunner-server --help`. Todos los comandos (`submit`, `status`, `list`, `cancel`, `health`), los estados del trabajo y los códigos de salida del cliente están en el [manual de usuario](docs/user-guide/USER_MANUAL.md).

## Pruebas

Las pruebas automáticas (Catch2) se ejecutan con un solo comando:

```bash
ctest --test-dir build --output-on-failure
```

Los casos de prueba contra el servidor real (TC-001 a TC-034) se ejecutan uno por uno, desde la raíz y como usuario normal:

```bash
BUILD_DIR=build RUN_ID=run-$(date +%F)-01 bash verif/scripts/tc-001.sh
```

Cada script termina con `RESULTADO TC-0XX: PASS` o `FAIL` y guarda su evidencia en `verif/results/<run-id>/`. En WSL2, `tc-014.sh` necesita `TMPDIR` en el mismo sistema de archivos que el repositorio (por ejemplo, `TMPDIR=$HOME/.tmp-verif`).

Los casos están en [verif/test-cases/](verif/test-cases/) y el estado de cada requisito en la [matriz de trazabilidad](verif/verification-plan/traceability-matrix.md).

## Documentación

| Documento | Contenido |
|---|---|
| [Manual de usuario](docs/user-guide/USER_MANUAL.md) | Instalación, uso local y remoto, comandos, bitácora y solución de problemas |
| [Guía técnica](docs/technical-guide/) | Arquitectura y modelo de estados |
| [Decisiones (ADR)](docs/decisions/) | ADR-001 a ADR-009, con la verificación de cada decisión |
| [Modelo de amenazas](docs/modelo-de-amenazas.md) | Qué se protege y qué queda fuera de alcance |
| [Incidentes](docs/incidents/) | Registro de incidentes INC-01 a INC-07 |
| [Solicitudes de cambio](docs/change-requests/) | Change Requests con su análisis de impacto |
| [Uso de IA](docs/ai-usage/) | Registro de uso de IA y su revisión |
| [Plan de verificación](Indicaciones/5._Plan_de_Verificacion,_Validacion_y_Aceptacion.md) | Métodos, casos y criterios de aceptación |
| [Matriz de trazabilidad](verif/verification-plan/traceability-matrix.md) | Requisitos, casos, evidencia, resultados y defectos |
| [CHANGELOG](CHANGELOG.md) | Notas de cada versión |
