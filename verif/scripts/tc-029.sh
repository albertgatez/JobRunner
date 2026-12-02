#!/usr/bin/env bash
# TC-029 — La bitácora no expone secretos ni configuración sensible (RNF-15).
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-029.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-029; SOCK="/tmp/jobrunner-tc029.sock"
TCP_PORT=19029
OUT="$RESULTS_DIR/tc-029-output.txt"
LOG="$RESULTS_DIR/tc-029-server.log"
exec > >(tee "$OUT") 2>&1

DATA_DIR=$(mktemp -d)
cleanup() { kill -9 "$SERVER_PID" 2>/dev/null; rm -rf "$DATA_DIR"; rm -f "$SOCK"; }
trap cleanup EXIT

# Valores marcados que NO deben aparecer en la bitácora.
S_ARG="hunter2-tc029"; S_OUT="token-salida-tc029"; S_ENV="secreto-entorno-tc029"; S_REQ="clave-solicitud-tc029"

echo "== TC-029 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"
echo "== Paso 1: servidor con TCP y una variable de entorno secreta"
rm -f "$SOCK"
JOBRUNNER_SECRET="$S_ENV" "$SERVER_BIN" "$SOCK" 2 --data-dir "$DATA_DIR" \
    --tcp-port "$TCP_PORT" --tcp-bind 127.0.0.1 --allow-network 127.0.0.1 >"$LOG" 2>&1 &
SERVER_PID=$!
for _ in $(seq 1 50); do [ -S "$SOCK" ] && break; sleep 0.1; done

echo "== Paso 2: Jobs y solicitudes que llevan datos sensibles"
A=$(submit_id echo "password=$S_ARG")
B=$(submit_id sh -c "echo $S_OUT; echo $S_OUT >&2; exit 1")
C=$(submit_id sh -c 'echo $JOBRUNNER_SECRET')
R=$(raw_frame "{\"op\":\"submit\",\"command\":\"echo\",\"password\":\"$S_REQ\",\"version\":7}"); echo "solicitud rechazada: $R"
timeout 5 "$CLI_BIN" "127.0.0.1:$TCP_PORT" submit echo "token=$S_ARG" >/dev/null
for id in $A $B $C; do wait_terminal "$id" 5; done
sleep 0.3
kill "$SERVER_PID"; wait "$SERVER_PID" 2>/dev/null
echo "--- bitácora ---"; cat "$LOG"; echo "----------------"

echo "== Paso 3: la bitácora no contiene ninguno de los valores sensibles"
check "no aparece el secreto pasado como argumento" bash -c "! grep -q '$S_ARG' '$LOG'"
check "no aparece la salida (stdout/stderr) de los Jobs" bash -c "! grep -q '$S_OUT' '$LOG'"
check "no aparece la variable de entorno secreta" bash -c "! grep -q '$S_ENV' '$LOG'"
check "no aparece el contenido de una solicitud rechazada" bash -c "! grep -q '$S_REQ' '$LOG'"
check "la bitácora sí registra la actividad (no está vacía)" grep -q "job=$A job recibido: echo" "$LOG"

echo "== Paso 4: inspección de las llamadas al logger en src/"
grep -rn "logger_\?\.\(info\|error\)(" src >"$RESULTS_DIR/tc-029-llamadas-logger.txt"
echo "llamadas al logger: $(wc -l <"$RESULTS_DIR/tc-029-llamadas-logger.txt") (ver tc-029-llamadas-logger.txt)"
check "ninguna llamada al logger incluye argumentos, salida o entorno de un Job" \
    bash -c "! grep -E 'args|stdout|stderr|getenv|environ' '$RESULTS_DIR/tc-029-llamadas-logger.txt' | grep -q ."

finish_tc TC-029 6
