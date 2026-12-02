#!/usr/bin/env bash
# TC-031 — Código modular e interfaces y decisiones documentadas (RNF-17, RNF-18).
# Inspección automatizada; no arranca el servidor.
# Uso (desde la raíz): verif/scripts/tc-031.sh
source "$(dirname "$0")/common.sh"
TC_NAME=tc-031
OUT="$RESULTS_DIR/tc-031-output.txt"
INV="$RESULTS_DIR/tc-031-inventario.txt"
exec > >(tee "$OUT") 2>&1

MAX_LINES=500   # umbral de "archivo monolítico" acordado para este caso

echo "== TC-031 run-id=$RUN_ID commit=$(git rev-parse --short HEAD 2>/dev/null)"

echo "== Paso 1: módulos y tamaño de archivos (RNF-17)"
{ echo "módulo         archivos  líneas"
  for d in src/*/; do
      printf "%-14s %8s %7s\n" "$(basename "$d")" "$(ls "$d" | wc -l)" "$(cat "$d"* | wc -l)"
  done
  echo; echo "archivos más grandes:"; wc -l src/*/*.cpp src/*/*.hpp | sort -n | tail -6
} | tee "$INV"
MAXF=$(wc -l src/*/*.cpp src/*/*.hpp | grep -v total | sort -n | tail -1)
echo "archivo más grande: $MAXF"
check "src/ está dividido en los módulos client, common, domain, io, network, process, protocol y server" \
    bash -c "for m in client common domain io network process protocol server; do [ -d src/\$m ] || exit 1; done"
check "ningún archivo de src/ supera $MAX_LINES líneas" test "$(echo "$MAXF" | awk '{print $1}')" -le "$MAX_LINES"
check "las reglas de negocio, el transporte y la persistencia están en módulos distintos" \
    bash -c "[ -f src/domain/job_manager.cpp ] && [ -f src/network/connection.cpp ] && [ -f src/domain/sqlite_job_store.cpp ] && ! grep -q 'sqlite3_' src/domain/job_manager.cpp src/network/*.cpp"

echo "== Paso 2: interfaces públicas documentadas (RNF-18)"
SIN_DOC=""
for h in src/*/*.hpp; do
    grep -qE '^\s*(//|/\*|\*)' "$h" || SIN_DOC="$SIN_DOC $h"
done
echo "cabeceras sin comentarios:${SIN_DOC:- ninguna}"
check "toda cabecera pública (.hpp) tiene comentarios de documentación" test -z "$SIN_DOC"
check "el protocolo y los comandos están documentados (ADR-008 y manual de usuario)" \
    bash -c "[ -f docs/decisions/ADR-008-Protocolo_de_comunicacion.md ] && for c in submit status list cancel health; do grep -q \"### \\\`\$c\\\`\" docs/user-guide/USER_MANUAL.md || exit 1; done"

echo "== Paso 3: decisiones relevantes documentadas (RNF-18)"
FALTAN=""
for f in docs/decisions/ADR-00[1-9]-*.md; do
    for s in "## Contexto" "## Alternativas consideradas" "## Decisión" "## Consecuencias"; do
        grep -q "^$s" "$f" || FALTAN="$FALTAN $(basename "$f"):'$s'"
    done
done
echo "secciones faltantes en ADR:${FALTAN:- ninguna}"
check "existen ADR-001 a ADR-009" test "$(ls docs/decisions/ADR-00[1-9]-*.md | wc -l)" -eq 9
check "cada ADR tiene Contexto, Alternativas consideradas, Decisión y Consecuencias" test -z "$FALTAN"
check "existe la guía técnica (arquitectura y modelo de estados)" \
    test -f docs/technical-guide/arquitectura.md -a -f docs/technical-guide/modelo-de-estados.md

finish_tc TC-031 8
