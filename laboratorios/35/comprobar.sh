#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="35"
PROYECTO="dl50-${LAB}"
dc() { docker compose -p "${PROYECTO}" "$@"; }

limpiar() {
  dc down -v --remove-orphans >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar

dc up -d --wait >/dev/null 2>&1
dc exec -T db psql -U postgres -c "create table notas (texto text)" -c "insert into notas values ('hola')" >/dev/null

dc down >/dev/null 2>&1
volumenes="$(docker volume ls -q --filter "label=com.docker.compose.project=${PROYECTO}")"
[ "${volumenes}" = "${PROYECTO}_datos" ] || fallo "el volumen debería sobrevivir a down: '${volumenes}'"
[ -z "$(docker network ls -q --filter "label=com.docker.compose.project=${PROYECTO}")" ] || fallo "la red debería haberse borrado"

dc up -d --wait >/dev/null 2>&1
[ "$(dc exec -T db psql -U postgres -tAc "select texto from notas")" = "hola" ] || fallo "la fila debería persistir"

dc down -v >/dev/null 2>&1
[ -z "$(docker volume ls -q --filter "label=com.docker.compose.project=${PROYECTO}")" ] || fallo "down -v debería borrar el volumen"

dc up -d --wait >/dev/null 2>&1
if dc exec -T db psql -U postgres -tAc "select texto from notas" >/dev/null 2>&1; then
  fallo "la tabla no debería existir tras down -v"
fi

echo "OK lab ${LAB}"
