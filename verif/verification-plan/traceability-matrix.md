# Matriz de trazabilidad — JobRunner

---

## 1. Propósito

Esta matriz relaciona los requisitos funcionales y no funcionales de JobRunner con los métodos de verificación, casos de prueba, evidencias y resultados.

La trazabilidad sigue la relación:

```text
Requisito
    ↓
Método de verificación
    ↓
Caso(s) de verificación
    ↓
Evidencia
    ↓
Resultado
```

La matriz debe mantenerse actualizada durante el desarrollo y utilizarse como referencia para determinar la cobertura de verificación del proyecto.

### Corrida de referencia

| Campo | Valor |
| ----- | ----- |
| Run ID | `run-2026-12-01-02` |
| Commit evaluado | Código de `7ac6255` (correcciones de DEF-01 y DEF-02), probado antes del commit sobre `c4edbfb` |
| Fecha | 2026-12-01 |
| Entorno | Ubuntu en WSL2, usuario sin privilegios de root, CMake + GCC (C++20) |
| Pruebas Catch2 | 121/121 PASS (`unit-tests-all.txt`), incluida la regresión `[DEF-01]` |
| Casos de sistema | TC-001 a TC-023 ejecutados; todos PASS (TC-015 parcial: falta la demo del paso 3) |
| Corrida complementaria | `run-2026-12-01-03` (commit `6e6e49a`, mismo código que `7ac6255`): TC-008 y TC-020 tras ajustar las tramas inválidas de `tc-008.sh`; ambos PASS |
| Regresión completa con correcciones | `run-2026-12-01-05` (commit `f40d4d1` + correcciones de DEF-03, DEF-04, DEF-05 e INC-03): build limpio sin advertencias, Catch2 126/126 y TC-001 a TC-034 PASS (TC-015 parcial: falta la demo del paso 3) |
| Corrida de casos nuevos | `run-2026-12-01-04` (commit `f40d4d1`, mismo código que `7ac6255`): TC-024 a TC-034. PASS: TC-024, 025, 028, 029, 031, 032 y 033. FAIL: TC-026 (DEF-04), TC-027 (DEF-03), TC-030 (INC-03) y TC-034 (DEF-05) |
| Corrida anterior | `run-2026-12-01-01` (`c4edbfb` sin corrección): igual, salvo TC-008 FAIL 38/40 por DEF-01 |

Salvo que se indique otra cosa, la evidencia de TC-001 a TC-023 está en `verif/results/run-2026-12-01-02/` y la de TC-024 a TC-034 en `verif/results/run-2026-12-01-04/`, con archivos `tc-0XX-*` por caso.

---

## 2. Métodos de verificación


| Código    | Método       | Descripción                                                                                |
| ---------- | ------------- | ------------------------------------------------------------------------------------------- |
| TEST       | Prueba        | El requisito se verifica mediante una ejecución controlada del sistema.                    |
| ANALYSIS   | Análisis     | El requisito se verifica mediante análisis técnico, mediciones o revisión de resultados. |
| INSPECTION | Inspección   | El requisito se verifica mediante revisión de código, configuración o documentación.    |
| DEMO       | Demostración | El requisito se demuestra mediante una ejecución observable del sistema.                   |

---

## 3. Resultados posibles


| Resultado | Significado                                                                 |
| --------- | --------------------------------------------------------------------------- |
| PASS      | El requisito fue verificado satisfactoriamente.                             |
| FAIL      | La verificación se ejecutó pero el resultado no cumple el requisito.      |
| BLOCKED   | La verificación no pudo ejecutarse por una dependencia o problema externo. |
| Pendiente | El caso aún no existe o no se ha ejecutado; no cuenta como verificado.     |

---

## 4. Requisitos funcionales

Mínimo cubrir los **requisitos funcionales** obligatorios (RF-01 - RF-24).

### 4.1 Gestión de trabajos

| Req ID | Descripción breve                                                                 | Prioridad | Método | Caso(s)        | Evidencia                                   | Resultado | Defecto/Excepción |
| ------ | --------------------------------------------------------------------------------- | --------- | ------ | -------------- | ------------------------------------------- | --------- | ----------------- |
| RF-01  | Aceptar comando/programa y argumentos y devolver un ID único de Job               | Alta      | TEST   | TC-001         | `verif/results/run-2026-12-01-02/tc-001-*`  | PASS      | —                 |
| RF-02  | Validar solicitudes vacías, malformadas o no autorizadas y devolver mensaje útil | Alta      | TEST   | TC-001         | `verif/results/run-2026-12-01-02/tc-001-*`  | PASS      | —                 |
| RF-03  | Encolar Jobs cuando no existe capacidad inmediata de ejecución                    | Alta      | TEST   | TC-002         | `verif/results/run-2026-12-01-02/tc-002-*`  | PASS      | —                 |
| RF-04 | Ejecutar Jobs en procesos independientes sin bloquear nuevas solicitudes | Alta | TEST | TC-025 | `verif/results/run-2026-12-01-04/tc-025-*` | PASS | 8/8: tres Jobs en procesos y grupos propios; con los cupos llenos, `submit`/`status`/`list`/`health` responden en menos de 10 ms. |
| RF-05  | Respetar el límite configurable de Jobs simultáneos                              | Alta      | TEST   | TC-002         | `verif/results/run-2026-12-01-02/tc-002-*`  | PASS      | —                 |

### 4.2 Ciclo de vida y control

| Req ID | Descripción breve                                                         | Prioridad | Método | Caso(s)        | Evidencia                                                  | Resultado | Defecto/Excepción |
| ------ | ------------------------------------------------------------------------- | --------- | ------ | -------------- | ---------------------------------------------------------- | --------- | ----------------- |
| RF-06  | Mantener estados QUEUED, RUNNING, SUCCEEDED, FAILED y CANCELED            | Alta      | TEST   | TC-003         | `verif/results/run-2026-12-01-02/tc-003-*`                 | PASS      | —                 |
| RF-07  | Registrar tiempos de recepción, inicio, finalización y código de salida  | Alta      | TEST   | TC-003, TC-006 | `verif/results/run-2026-12-01-02/{tc-003-*,tc-006-*}`      | PASS      | DEF-02 corregido: un Job terminado por señal ya no guarda `exit_code` = -1. |
| RF-08  | Consultar estado y metadata de un Job por ID                              | Alta      | TEST   | TC-004         | `verif/results/run-2026-12-01-02/tc-004-*`                 | PASS      | —                 |
| RF-09  | Listar Jobs y filtrar por estado                                          | Alta      | TEST   | TC-004         | `verif/results/run-2026-12-01-02/tc-004-*`                 | PASS      | —                 |
| RF-10  | Cancelar Jobs en estado QUEUED o RUNNING y reflejar el resultado          | Alta      | TEST   | TC-005         | `verif/results/run-2026-12-01-02/tc-005-*`                 | PASS      | —                 |

### 4.3 Salida, persistencia y recuperación

| Req ID | Descripción breve                                                             | Prioridad | Método | Caso(s) | Evidencia                                  | Resultado | Defecto/Excepción |
| ------ | ----------------------------------------------------------------------------- | --------- | ------ | ------- | ------------------------------------------ | --------- | ----------------- |
| RF-11  | Capturar stdout y stderr por separado y permitir consultarlos                 | Alta      | TEST   | TC-006  | `verif/results/run-2026-12-01-02/tc-006-*` | PASS      | —                 |
| RF-12  | Conservar metadata y resultados mínimos después de reiniciar el servicio      | Alta      | TEST   | TC-007  | `verif/results/run-2026-12-01-02/tc-007-*` | PASS      | —                 |
| RF-13  | Recuperar el estado persistido y marcar coherentemente los Jobs interrumpidos | Alta      | TEST   | TC-007  | `verif/results/run-2026-12-01-02/tc-007-*` | PASS      | —                 |
| RF-14 | Registrar eventos y errores operativos con timestamp y Job ID | Alta | TEST | TC-026 | `verif/results/run-2026-12-01-05/tc-026-*` | PASS | DEF-04 corregido: la cancelación se registra con el id del Job (8/8). Antes FAIL en `run-2026-12-01-04`. |

### 4.4 Operación y configuración

| Req ID | Descripción breve                                                                            | Prioridad | Método | Caso(s) | Evidencia                                  | Resultado | Defecto/Excepción |
| ------ | -------------------------------------------------------------------------------------------- | --------- | ------ | ------- | ------------------------------------------ | --------- | ----------------- |
| RF-15  | Iniciar y detener el servicio de forma controlada, sin aceptar Jobs nuevos durante el cierre | Alta      | TEST   | TC-009  | `verif/results/run-2026-12-01-02/tc-009-*` | PASS      | El rechazo de envíos durante el cierre también se cubre en Catch2 `[TC-009]`. |
| RF-16  | Configurar directorio de datos, límite de concurrencia, interfaz y puerto                   | Alta      | TEST   | TC-013  | `verif/results/run-2026-12-01-02/tc-013-*` | PASS      | —                 |
| RF-17  | Proporcionar ayuda CLI y códigos de salida apropiados                                       | Media     | TEST   | TC-015  | `verif/results/run-2026-12-01-02/tc-015-*` | PASS      | Pasos 1-2 de TC-015 (ayuda y códigos de salida). |

### 4.5 Acceso remoto y privado

| Req ID | Descripción breve                                                               | Prioridad | Método          | Caso(s)                         | Evidencia                                                         | Resultado | Defecto/Excepción |
| ------ | ------------------------------------------------------------------------------- | --------- | --------------- | ------------------------------- | ----------------------------------------------------------------- | --------- | ----------------- |
| RF-18  | Permitir operación remota mediante protocolo documentado                        | Alta      | TEST / DEMO     | TC-010                          | `verif/results/run-2026-12-01-02/tc-010-*`                        | PASS      | Verificado por TCP en `127.0.0.1`; la demo en LAN/VPN real se registra en RNF-26. |
| RF-19  | Mantener la misma semántica entre operación local y remota                      | Alta      | TEST            | TC-010                          | `verif/results/run-2026-12-01-02/tc-010-*`                        | PASS      | —                 |
| RF-20  | Restringir acceso remoto a las redes/direcciones LAN/VPN configuradas           | Crítica   | TEST / ANALYSIS | TC-011                          | `verif/results/run-2026-12-01-02/tc-011-*`                        | PASS      | —                 |
| RF-21  | Delimitar mensajes, identificar errores y tolerar lecturas/escrituras parciales | Alta      | TEST            | TC-012                          | `verif/results/run-2026-12-01-02/tc-012-*`                        | PASS      | —                 |
| RF-22  | Mantener el servicio y los Jobs ante la desconexión del cliente                 | Alta      | TEST            | TC-012, TC-019, TC-008 (paso 5) | `verif/results/run-2026-12-01-02/{tc-012-*,tc-019-*}`, `run-2026-12-01-03/tc-008-*`    | PASS      | DEF-01 corregido: el modo `cierra-lectura` de TC-008 ya no tumba el servidor. |

### 4.6 Administración mínima

| Req ID | Descripción breve                                                                | Prioridad | Método | Caso(s) | Evidencia                                  | Resultado | Defecto/Excepción |
| ------ | -------------------------------------------------------------------------------- | --------- | ------ | ------- | ------------------------------------------ | --------- | ----------------- |
| RF-23 | Rechazar y registrar solicitudes que excedan los límites configurados | Alta | TEST | TC-027 | `verif/results/run-2026-12-01-05/tc-027-*` | PASS | DEF-03 corregido: la trama de más de 1 MiB se rechaza y se registra con el origen (7/7). Antes FAIL en `run-2026-12-01-04`. |
| RF-24  | Proporcionar resumen de salud (activo, en ejecución, en cola, errores recientes) | Media     | TEST   | TC-013  | `verif/results/run-2026-12-01-02/tc-013-*` | PASS      | También Catch2 `[handler][health]`. |

### 4.7 Casos límite y concurrencia (RF-25 – RF-30)

| Req ID | Descripción breve                                                                      | Prioridad | Método | Caso(s) | Evidencia                                  | Resultado | Defecto/Excepción |
| ------ | -------------------------------------------------------------------------------------- | --------- | ------ | ------- | ------------------------------------------ | --------- | ----------------- |
| RF-25  | Rechazar explícitamente nuevos Jobs cuando la cola esté llena                          | Alta      | TEST   | TC-016  | `verif/results/run-2026-12-01-02/tc-016-*` | PASS      | También Catch2 `[queue][RF-25]`. |
| RF-26  | Mantener estado coherente ante dos cancelaciones concurrentes del mismo Job            | Alta      | TEST   | TC-017  | `verif/results/run-2026-12-01-02/tc-017-*` | PASS      | También Catch2 `[cancel][TC-017][RF-26]`. |
| RF-27  | Manejar solicitudes duplicadas o reenviadas sin estados contradictorios                | Alta      | TEST   | TC-018  | `verif/results/run-2026-12-01-02/tc-018-*` | PASS      | También Catch2 `[submit][TC-018]`. |
| RF-28  | Mantener estado coherente si el cliente se desconecta durante una solicitud            | Alta      | TEST   | TC-019  | `verif/results/run-2026-12-01-02/tc-019-*` | PASS      | —                 |
| RF-29  | Detectar terminación inesperada del hijo, liberar recursos y registrar estado terminal | Alta      | TEST   | TC-020  | `verif/results/run-2026-12-01-02/tc-020-*` | PASS      | TC-020 confirma el paso 4 de `tc-008.sh`; pasos 1-4 de TC-008 también PASS. |
| RF-30  | Aplicar política de escalamiento si un Job no termina tras la cancelación normal       | Alta      | TEST   | TC-021  | `verif/results/run-2026-12-01-02/tc-021-*` | PASS      | —                 |

---

## 5. Requisitos no funcionales

Mínimo cubrir los **requisitos no funcionales** obligatorios (RNF-01 - RNF-26).

### 5.1 Plataforma, construcción y capacidad

| Req ID | Descripción breve                                                 | Prioridad | Método            | Caso(s) | Evidencia                                   | Resultado | Defecto/Excepción |
| ------ | ----------------------------------------------------------------- | --------- | ----------------- | ------- | ------------------------------------------- | --------- | ----------------- |
| RNF-01 | Compilar y ejecutar en la distribución Linux declarada            | Alta      | TEST              | TC-014  | `verif/results/run-2026-12-01-02/tc-014-*`  | PASS      | Ubuntu (WSL2). |
| RNF-02 | Construcción reproducible desde un clon limpio                    | Alta      | TEST / INSPECTION | TC-014  | `verif/results/run-2026-12-01-02/tc-014-*`  | PASS      | En WSL2 requiere `TMPDIR` en el mismo sistema de archivos que el repo (ver TC-014). |
| RNF-03 | Operar normalmente sin privilegios de root                        | Alta      | TEST              | TC-014  | `verif/results/run-2026-12-01-02/tc-014-*`  | PASS      | —                 |
| RNF-04 | Mantener al menos 3 Jobs simultáneos con límite configurado en 3  | Alta      | TEST              | TC-002  | `verif/results/run-2026-12-01-02/tc-002-*`  | PASS      | —                 |
| RNF-05 | Consultar estado en ≤ 1 s con 100 Jobs almacenados                | Media     | TEST              | TC-004  | `verif/results/run-2026-12-01-02/tc-004-*`  | PASS      | Tiempos en `tc-004-tiempos.txt`. |
| RNF-06 | Soportar al menos 500 registros de Jobs sin pérdida de metadata | Alta | TEST | TC-028 | `verif/results/run-2026-12-01-04/tc-028-*` | PASS | 5/5: 500 Jobs reales sin pérdida de metadatos tras reiniciar; también Catch2 `[sqlite][RNF-06]`. |
| RNF-07 | No iniciar más procesos que el límite de concurrencia             | Alta      | TEST              | TC-002  | `verif/results/run-2026-12-01-02/tc-002-*`  | PASS      | —                 |

### 5.2 Confiabilidad y seguridad

| Req ID | Descripción breve                                                      | Prioridad | Método                | Caso(s)        | Evidencia                                              | Resultado | Defecto/Excepción |
| ------ | ---------------------------------------------------------------------- | --------- | --------------------- | -------------- | ------------------------------------------------------ | --------- | ----------------- |
| RNF-08 | Una solicitud inválida o una desconexión no termina el servicio        | Alta      | TEST                  | TC-008, TC-012 | `verif/results/run-2026-12-01-03/tc-008-*`, `run-2026-12-01-02/tc-012-*`  | PASS      | DEF-01 corregido; TC-008 40/40. Desde `run-2026-12-01-03`, las tramas inválidas de TC-008 llevan `version` y se rechazan por el campo inválido (issue #69). |
| RNF-09 | La terminación anormal de un Job no afecta a otros Jobs                | Crítica   | TEST                  | TC-008         | `verif/results/run-2026-12-01-03/tc-008-*`             | PASS      | TC-008 completo PASS (40/40). |
| RNF-10 | Tras reinicio, no reportar RUNNING un proceso que ya no se controla    | Alta      | TEST                  | TC-007         | `verif/results/run-2026-12-01-02/tc-007-*`             | PASS      | —                 |
| RNF-11 | Evitar archivos persistentes parcialmente actualizados                 | Alta      | TEST / INSPECTION     | TC-007         | `verif/results/run-2026-12-01-02/tc-007-*`             | PASS      | `integrity_check` tras `kill -9` (paso 3). |
| RNF-12 | No escuchar en interfaces públicas por defecto                         | Crítica   | INSPECTION / TEST     | TC-011         | `verif/results/run-2026-12-01-02/tc-011-*`             | PASS      | —                 |
| RNF-13 | Limitar acceso remoto a localhost, subredes privadas autorizadas o VPN | Crítica   | TEST                  | TC-011         | `verif/results/run-2026-12-01-02/tc-011-*`             | PASS      | —                 |
| RNF-14 | Validar longitud y formato de todos los mensajes de red                | Alta      | TEST                  | TC-012         | `verif/results/run-2026-12-01-02/tc-012-*`, `run-2026-12-01-03/tc-008-*`             | PASS      | TC-008 paso 5: JSON malformado, `op` desconocida e `id`/`args` con tipo incorrecto se rechazan con mensaje propio; trama > 1 MiB cierra la conexión. También Catch2 `[codec]` y `[handler][invalid]`. |
| RNF-15 | No exponer secretos ni configuración sensible en los registros | Alta | INSPECTION / TEST | TC-029 | `verif/results/run-2026-12-01-04/tc-029-*` | PASS | 6/6: argumentos, salidas, entorno y solicitudes con secretos no aparecen en la bitácora; inspección de las 24 llamadas al logger. |
| RNF-16 | Aplicar mínimo privilegio y documentar el modelo de amenazas básico | Alta | ANALYSIS / INSPECTION | TC-030 | `verif/results/run-2026-12-01-05/tc-030-*` | PASS | INC-03 corregido: los Jobs ya no heredan sockets del servidor (9/9). Antes FAIL en `run-2026-12-01-04`. |

### 5.3 Mantenibilidad y calidad

| Req ID | Descripción breve                                                    | Prioridad | Método            | Caso(s) | Evidencia                          | Resultado | Defecto/Excepción |
| ------ | -------------------------------------------------------------------- | --------- | ----------------- | ------- | ---------------------------------- | --------- | ----------------- |
| RNF-17 | Código modular, con responsabilidades identificables y sin monolitos | Alta | INSPECTION | TC-031 | `verif/results/run-2026-12-01-04/tc-031-*` | PASS | 8/8: 8 módulos; el archivo más grande tiene 394 líneas. |
| RNF-18 | Documentar interfaces públicas y decisiones relevantes | Alta | INSPECTION | TC-031 | `verif/results/run-2026-12-01-04/tc-031-*` | PASS | 8/8: cabeceras comentadas, ADR-001 a ADR-009 completos, protocolo y comandos en el manual. |
| RNF-19 | Compilar sin advertencias nuevas bajo las opciones acordadas | Alta | TEST / INSPECTION | TC-032 | `verif/results/run-2026-12-01-04/tc-032-*` | PASS | 4/4: build desde cero con `-Wall -Wextra -Wpedantic -Werror`, 0 advertencias. |
| RNF-20 | Ejecutar las pruebas automatizadas con un único comando documentado | Alta | TEST | TC-033 | `verif/results/run-2026-12-01-04/tc-033-*` | PASS | 4/4: `ctest --test-dir build --output-on-failure` (documentado en el README) da 121/121. |

### 5.4 Observabilidad y usabilidad

| Req ID | Descripción breve                                                    | Prioridad | Método            | Caso(s) | Evidencia                                  | Resultado | Defecto/Excepción |
| ------ | -------------------------------------------------------------------- | --------- | ----------------- | ------- | ------------------------------------------ | --------- | ----------------- |
| RNF-21 | Errores con operación, causa y acción sugerida cuando sea posible    | Media     | TEST / INSPECTION | TC-015  | `verif/results/run-2026-12-01-02/tc-015-*` | PASS      | Paso 2 de TC-015. |
| RNF-22 | La bitácora permite correlacionar una solicitud con su Job | Alta | TEST | TC-026 | `verif/results/run-2026-12-01-05/tc-026-*` | PASS | DEF-04 corregido: una solicitud `cancel` queda en la bitácora con su Job (8/8). Antes FAIL en `run-2026-12-01-04`. |
| RNF-23 | Un tercero instala, inicia, envía y consulta un Job solo con la guía | Alta      | DEMO              | TC-015  | Demo confirmada por el equipo; sin registro almacenado en el repositorio. Pasos 1-2 de TC-015: `verif/results/run-2026-12-01-02/tc-015-*` | PASS | Paso 3 de TC-015: un tercero del equipo, ajeno al código de #64-71, compiló y operó el sistema usando solo `README.md` y `--help`. Los pasos 1-2 (ayuda y mensajes de error) están automatizados. |

### 5.5 Calidad de red

| Req ID | Descripción breve                                                        | Prioridad | Método            | Caso(s)        | Evidencia                                              | Resultado | Defecto/Excepción |
| ------ | ------------------------------------------------------------------------ | --------- | ----------------- | -------------- | ------------------------------------------------------ | --------- | ----------------- |
| RNF-24 | Tolerar mensajes fragmentados y múltiples solicitudes secuenciales       | Alta      | TEST              | TC-012         | `verif/results/run-2026-12-01-02/tc-012-*`             | PASS      | También Catch2 `[connection]`. |
| RNF-25 | Liberar sockets y procesos hijos al cerrar                               | Alta      | TEST              | TC-009         | `verif/results/run-2026-12-01-02/tc-009-*`             | PASS      | —                 |
| RNF-26 | Demostración remota solo en red privada o VPN, sin exposición a Internet | Crítica   | INSPECTION / DEMO | TC-010, TC-011 | `verif/results/run-2026-12-01-02/{tc-010-*,tc-011-*}`, `verif/results/run-2026-12-01-netns/` | PASS | TC-010 y TC-011 PASS en loopback, más demo con dos espacios de red aislados (`10.99.0.1/24` servidor y `10.99.0.2/24` cliente, unidos por un enlace veth) que simulan dos equipos de la misma LAN: `submit`, `status`, `health` y `cancel` por TCP a través de la allowlist; un cliente en `10.99.0.3` (fuera de la allowlist) es rechazado y registrado; el servidor no escucha en `127.0.0.1`. Script: `verif/scripts/demo-rnf26-netns.sh`. |

### 5.6 Consistencia, recuperación y presión de carga

| Req ID | Descripción breve                                                                    | Prioridad | Método                | Caso(s)        | Evidencia                                             | Resultado | Defecto/Excepción |
| ------ | ------------------------------------------------------------------------------------ | --------- | --------------------- | -------------- | ----------------------------------------------------- | --------- | ----------------- |
| RNF-27 | Transiciones de estado consistentes ante solicitudes concurrentes                    | Alta      | TEST                  | TC-017         | `verif/results/run-2026-12-01-02/tc-017-*`            | PASS      | —                 |
| RNF-28 | Actualizaciones persistentes atómicas o recuperables                                 | Alta      | TEST / ANALYSIS       | TC-022         | `verif/results/run-2026-12-01-02/tc-022-*`            | PASS      | También Catch2 `[sqlite][TC-022]`. |
| RNF-29 | Backpressure o rechazo explícito al alcanzar límites (cola, memoria, fds, clientes)  | Alta      | TEST                  | TC-016         | `verif/results/run-2026-12-01-02/tc-016-*`            | PASS      | Cubre el límite de cola. No hay límite de conexiones por cliente (ver `docs/modelo-de-amenazas.md` §3). |
| RNF-30 | No dejar procesos huérfanos tras un cierre o falla                                   | Alta      | TEST                  | TC-009, TC-020 | `verif/results/run-2026-12-01-02/{tc-009-*,tc-020-*}` | PASS      | —                 |
| RNF-31 | Recuperación que distingue pendientes, terminados e interrumpidos                    | Alta      | TEST                  | TC-007, TC-022 | `verif/results/run-2026-12-01-02/{tc-007-*,tc-022-*}` | PASS      | —                 |
| RNF-32 | Versión de protocolo y rechazo explícito de mensajes incompatibles                   | Alta      | TEST                  | TC-023         | `verif/results/run-2026-12-01-02/tc-023-*`            | PASS      | —                 |
| RNF-33 | Pruebas de estrés que demuestren liberación de memoria, procesos, archivos y sockets | Alta | TEST / ANALYSIS | TC-024 | `verif/results/run-2026-12-01-04/tc-024-*` | PASS | 11/11: tras dos lotes de 100 Jobs y 200 conexiones, descriptores iguales al inicio (11), sin hijos ni zombies, +628 KiB entre lotes. |
| RNF-34 | Decisiones de seguridad, consistencia o recuperación con análisis de riesgo y prueba | Alta | INSPECTION / ANALYSIS | TC-034 | `verif/results/run-2026-12-01-05/tc-034-*` | PASS | DEF-05 corregido: los 7 ADR de seguridad, consistencia o recuperación citan sus pruebas (4/4). Antes FAIL en `run-2026-12-01-04`. |

---

## 6. Defectos

| ID | Descripción | Requisitos afectados | Evidencia | Estado |
| -- | ----------- | -------------------- | --------- | ------ |
| DEF-01 | Si un cliente cierra su lado de lectura antes de recibir la respuesta, el servidor muere por SIGPIPE (código 141) y el Job en ejecución se ve afectado. `Connection` escribía con `::write()` sin `MSG_NOSIGNAL` y el proceso no ignora SIGPIPE. Ya aparecía en `run-2026-11-04-0038`. | RF-22, RNF-08 | Antes: `verif/results/run-2026-12-01-01/tc-008-output.txt` (FAIL). Después: `verif/results/run-2026-12-01-02/tc-008-output.txt` (PASS) | **Corregido** en `run-2026-12-01-02`: `Connection::on_writable()` usa `send(..., MSG_NOSIGNAL)`; EPIPE solo cierra esa conexión. Regresión Catch2 `[connection][DEF-01]` (`def-01-regresion.txt`). TC-008 pasa 40/40. Registrado como [INC-07](../../docs/incidents/07-sigpipe-al-responder.md). Corrección en `7ac6255`. |
| DEF-02 | Un Job terminado por una señal guardaba `exit_code` = `-1` (marcador interno del lanzador), aunque el manual y el modelo del Job (`src/domain/job.hpp`) indican que `exit_code` es `null` si no hubo salida normal. Detectado en TC-006, paso 6. | RF-07 | Antes: `verif/results/run-2026-12-01-01/tc-006-output.txt` (`exit_code` = `-1`). Después: `verif/results/run-2026-12-01-02/tc-006-output.txt` (comprobación 18 en `[OK]`) | **Corregido**: `JobManager::on_child_exit()` guarda `exit_code` solo si no hubo señal. Prueba Catch2 en `tests/test_job_manager.cpp`. Corrección en `7ac6255`. |
| DEF-03 | Una trama que declara más de 1 MiB se rechaza cerrando la conexión, pero el rechazo no queda en la bitácora: `Connection::on_readable()` atrapa la excepción de `FrameCodec` y cierra sin registrar. | RF-23 | `verif/results/run-2026-12-01-04/tc-027-output.txt` | **Corregido** en `run-2026-12-01-05`: `Connection` avisa el motivo del rechazo y `main.cpp` lo registra con el origen. Regresión Catch2 `[connection][DEF-03]`; TC-027 pasa 7/7. |
| DEF-04 | Una cancelación pedida por el usuario no queda en la bitácora: `JobManager::cancel()` no escribe nada, así que un Job cancelado en cola no deja ninguna línea y uno en ejecución solo deja `job finalizado (codigo -1)`. | RF-14, RNF-22 | `verif/results/run-2026-12-01-04/tc-026-output.txt` | **Corregido** en `run-2026-12-01-05`: `JobManager::cancel()` registra la cancelación de Jobs en cola y en ejecución. Regresión Catch2 `[cancel][DEF-04]`; TC-026 pasa 8/8. |
| DEF-05 | ADR-004, ADR-005, ADR-007, ADR-008 y ADR-009 documentan riesgos pero no citan la prueba que verifica la decisión. | RNF-34 | `verif/results/run-2026-12-01-04/tc-034-analisis.txt` | **Corregido** en `run-2026-12-01-05`: sección `## Verificación` en ADR-004, 005, 007, 008 y 009. TC-034 pasa 4/4. |
| INC-03 | Los Jobs heredan el socket de escucha Unix y las conexiones Unix aceptadas, creados sin `SOCK_CLOEXEC` (el socket de escucha TCP tampoco lo usa). Registrado en `docs/incidents/03-sockets-heredados-por-jobs.md`. | RNF-16 | `verif/results/run-2026-12-01-04/tc-030-fds-del-job.txt` | **Corregido y CERRADO** en `run-2026-12-01-05`: `SOCK_CLOEXEC` en ambos sockets de escucha y en `accept4()` de `UnixSocketListener`. Regresión Catch2 `[listener][INC-03]`; TC-030 pasa 9/9. |

---

## 7. Casos agregados en la entrega final

TC-024 a TC-034 se crearon y ejecutaron en `run-2026-12-01-04`; tras las correcciones, todos pasan en `run-2026-12-01-05`. TC-024 está definido en el Plan de Verificación; TC-025 a TC-034 son nuevos y deben agregarse al Plan.

| Caso | Requisitos | Resultado |
| ---- | ---------- | --------- |
| TC-024 | RNF-33 | PASS |
| TC-025 | RF-04 | PASS |
| TC-026 | RF-14, RNF-22 | PASS (antes FAIL por DEF-04, corregido) |
| TC-027 | RF-23 | PASS (antes FAIL por DEF-03, corregido) |
| TC-028 | RNF-06 | PASS |
| TC-029 | RNF-15 | PASS |
| TC-030 | RNF-16 | PASS (antes FAIL por INC-03, corregido) |
| TC-031 | RNF-17, RNF-18 | PASS |
| TC-032 | RNF-19 | PASS |
| TC-033 | RNF-20 | PASS |
| TC-034 | RNF-34 | PASS (antes FAIL por DEF-05, corregido) |

---- | ---------- |
| TC-024 | RNF-33 |
| TC-025 | RF-04 |
| TC-026 | RF-14, RNF-22 |
| TC-027 | RF-23 |
| TC-028 | RNF-06 |
| TC-029 | RNF-15 |
| TC-030 | RNF-16 |
| TC-031 | RNF-17, RNF-18 |
| TC-032 | RNF-19 |
| TC-033 | RNF-20 |
| TC-034 | RNF-34 |

---

## 8. Regla para actualizar la matriz

Cada vez que se modifique un requisito, caso de verificación o decisión técnica se deberá revisar esta matriz.

Si se agrega un requisito:

```text
Nuevo requisito
      ↓
Agregar fila
      ↓
Asignar método
      ↓
Crear/asignar TC
      ↓
Definir evidencia
      ↓
Ejecutar verificación
      ↓
Registrar PASS/FAIL/BLOCKED
```

Si se modifica un requisito existente, se deberá verificar si sus casos de prueba y evidencias siguen siendo válidos.

Los cambios de alcance deberán quedar registrados mediante el mecanismo de Change Request correspondiente.

---

## 9. Resumen de cobertura

| Categoría      | Total requisitos | Con caso asignado | Con caso existente y ejecutado | PASS   | FAIL  | Pendiente | Verificado (PASS) |
| -------------- | ---------------: | ----------------: | -----------------------------: | -----: | ----: | --------: | ----------------: |
| Funcionales    |               30 |                30 |                             30 |     30 |     0 |         0 |              100% |
| No funcionales |               34 |                34 |                             34 |     34 |     0 |         0 |              100% |
| **Total**      |           **64** |            **64** |                         **64** | **64** | **0** |     **0** |          **100%** |

> "Verificado" solo cuenta los requisitos con resultado PASS. La regresión completa `run-2026-12-01-05` pasa TC-001 a TC-034 con las correcciones de DEF-03, DEF-04, DEF-05 e INC-03. RNF-26 pasa con la demo de dos espacios de red (`run-2026-12-01-netns`). RNF-23 pasa con la demo con un tercero confirmada por el equipo, de la que no se guardó registro en el repositorio. Los 64 requisitos (30 RF + 34 RNF) están en PASS.

---

## 10. Criterios de aceptación de la matriz

Antes de la entrega final se deberá verificar:

- [x]  Todos los RF obligatorios tienen al menos un método de verificación.
- [x]  Todos los RNF obligatorios tienen al menos un método de verificación.
- [x]  Todos los requisitos tienen al menos un caso asociado.
- [ ]  Todos los casos tienen evidencia almacenada. *(la demo del paso 3 de TC-015 no tiene registro guardado; los pasos 1-2 sí)*
- [x]  Los resultados `FAIL` tienen un defecto o excepción asociado. *(no hay FAIL; DEF-01 a DEF-05 e INC-03 corregidos)*
- [x]  Los resultados `BLOCKED` tienen una justificación. *(no hay BLOCKED)*
- [x]  No existen requisitos obligatorios sin trazabilidad.
- [x]  No existen casos de verificación sin requisitos asociados.
- [x]  Las evidencias corresponden a la versión/commit evaluado. *(`c4edbfb` + correcciones DEF-01 y DEF-02, `run-2026-12-01-02`; actualizar el hash al hacer commit)*
- [ ]  Los resultados finales fueron revisados. *(falta revisión por un segundo integrante)*
- [x]  Los casos críticos tienen evidencia reproducible. *(RNF-26: `verif/scripts/demo-rnf26-netns.sh`)*
- [ ]  La matriz coincide con la versión final de RF/RNF.
