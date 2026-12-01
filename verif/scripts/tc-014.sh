#!/usr/bin/env bash
# TC-014 — Plataforma, construcción reproducible y privilegios (RNF-01, RNF-02, RNF-03).
# Uso (desde la raíz): BUILD_DIR=build verif/scripts/tc-014.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-014
OUT="$RESULTS_DIR/tc-014-output.txt"
exec > >(tee "$OUT") 2>&1

REPO_ROOT="$(git rev-parse --show-toplevel)"
RESULTS_DIR="$(cd "$RESULTS_DIR" && pwd)"  # ruta absoluta: los pasos siguientes hacen cd a otro lado
CLONE_DIR=$(mktemp -d)
CLONE_SOCK="$CLONE_DIR/tc014.sock"
cleanup() { kill -9 "$CLONE_PID" 2>/dev/null; rm -rf "$CLONE_DIR"; }
trap cleanup EXIT

echo "== TC-014 run-id=$RUN_ID commit=$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null)"

echo "== Paso 1: clonar localmente (sin red, --local) en un directorio nuevo"
git clone --local --quiet "$REPO_ROOT" "$CLONE_DIR/repo"
check "el clon se creó sin errores" test -d "$CLONE_DIR/repo/.git"

echo "== Paso 2: compilar desde cero en el clon"
( cd "$CLONE_DIR/repo" && cmake -S . -B build >"$RESULTS_DIR/tc-014-cmake.log" 2>&1 \
    && cmake --build build -j4 >>"$RESULTS_DIR/tc-014-cmake.log" 2>&1 )
BUILD_RC=$?
check "el build termina sin errores (ver tc-014-cmake.log)" test "$BUILD_RC" -eq 0
check "se generó jobrunner-server" test -x "$CLONE_DIR/repo/build/jobrunner-server"
check "se generó jobrunner-cli" test -x "$CLONE_DIR/repo/build/jobrunner-cli"

echo "== Paso 3: operar sin privilegios de root"
WHOAMI=$(whoami); echo "usuario actual: $WHOAMI"
check "el script corre como usuario normal (no root)" test "$WHOAMI" != "root"
rm -f "$CLONE_SOCK"
"$CLONE_DIR/repo/build/jobrunner-server" "$CLONE_SOCK" 2 --data-dir "$CLONE_DIR/data" \
    >"$RESULTS_DIR/tc-014-clone-server.log" 2>&1 &
CLONE_PID=$!
for _ in $(seq 1 50); do [ -S "$CLONE_SOCK" ] && break; sleep 0.1; done
R=$(timeout 10 "$CLONE_DIR/repo/build/jobrunner-cli" "$CLONE_SOCK" submit echo hola)
echo "submit en el clon: $R"
check "el servidor del clon acepta un job sin privilegios elevados" rcheck "$R" "d['ok'] is True"

echo "== Paso 4: la suite de pruebas pasa igual que en el repo original"
( cd "$CLONE_DIR/repo" && ctest --test-dir build --output-on-failure >"$RESULTS_DIR/tc-014-ctest.log" 2>&1 )
check "ctest pasa en el clon (ver tc-014-ctest.log)" grep -q "100% tests passed" "$RESULTS_DIR/tc-014-ctest.log"

finish_tc TC-014 7
