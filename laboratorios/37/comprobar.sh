#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="37"
PROYECTO="dl50-${LAB}"
PUERTO=18370
ORIGEN="$PWD"
TMP="$(mktemp -d)"
WPID=""
dc() { docker compose -p "${PROYECTO}" -f compose.yaml -f "${TMP}/publica.yaml" "$@"; }

limpiar() {
  if [ -n "${WPID}" ]; then
    pkill -P "${WPID}" >/dev/null 2>&1 || true
    kill "${WPID}" >/dev/null 2>&1 || true
    wait "${WPID}" >/dev/null 2>&1 || true
  fi
  (cd "${TMP}" && docker compose -p "${PROYECTO}" -f compose.yaml down -v --rmi local --remove-orphans >/dev/null 2>&1) || true
  rm -rf "${TMP}"
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

# watch modifica archivos: se trabaja en una copia temporal.
cp "${ORIGEN}"/{app.py,mensaje.txt,requirements.txt,Dockerfile,compose.yaml} "${TMP}/"
printf 'services:\n  web:\n    ports: !override\n      - "%s:8000"\n' "${PUERTO}" > "${TMP}/publica.yaml"
cd "${TMP}"

pedir() { curl -fsS --max-time 2 "http://127.0.0.1:${PUERTO}/" 2>/dev/null || true; }

# esperar_respuesta PATRÓN SEGUNDOS
esperar_respuesta() {
  local patron="$1" max="$2" i r
  for ((i = 0; i < max; i++)); do
    r="$(pedir)"
    if grep -q "${patron}" <<<"${r}"; then return 0; fi
    sleep 1
  done
  fallo "no apareció '${patron}' en ${max} s; última respuesta: '${r}'"
}

dc watch >"${TMP}/watch.log" 2>&1 &
WPID=$!

esperar_respuesta "Hola desde el contenedor (humanize 4.15.0)" 90
id1="$(dc ps -q web)"

# sync: el texto cambia sin recrear el contenedor.
echo "Hola editado" > mensaje.txt
esperar_respuesta "Hola editado (humanize 4.15.0)" 15
[ "$(dc ps -q web)" = "${id1}" ] || fallo "sync no debería recrear el contenedor"

# sync+restart: mismo contenedor, proceso nuevo.
sed -i.bak 's/(humanize /(paquete humanize /' app.py && rm -f app.py.bak
esperar_respuesta "Hola editado (paquete humanize 4.15.0)" 20
[ "$(dc ps -q web)" = "${id1}" ] || fallo "sync+restart no debería recrear el contenedor"

# rebuild: nueva imagen, contenedor nuevo.
sed -i.bak 's/4.15.0/4.14.0/' requirements.txt && rm -f requirements.txt.bak
esperar_respuesta "humanize 4.14.0" 90
[ "$(dc ps -q web)" != "${id1}" ] || fallo "rebuild debería recrear el contenedor"

echo "OK lab ${LAB}"
