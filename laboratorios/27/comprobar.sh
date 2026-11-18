#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="27"
PREFIJO="dl50-${LAB}"

limpiar() {
  docker rm -f "${PREFIJO}-a" "${PREFIJO}-b" "${PREFIJO}-c" "${PREFIJO}-d" >/dev/null 2>&1 || true
  docker network rm "${PREFIJO}-red" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar

# Red por defecto: dos contenedores.
docker run -d --name "${PREFIJO}-a" busybox:1.38.0 sleep 3600 >/dev/null
docker run -d --name "${PREFIJO}-b" busybox:1.38.0 sleep 3600 >/dev/null

IP_B=$(docker inspect --format '{{.NetworkSettings.Networks.bridge.IPAddress}}' "${PREFIJO}-b")
[[ -n "$IP_B" ]] || fallo "b no tiene IP en la red bridge"

if salida=$(docker exec "${PREFIJO}-a" ping -c 1 -W 2 "${PREFIJO}-b" 2>&1); then
  fallo "el ping por nombre no debería funcionar en la red por defecto"
fi
grep -q "bad address" <<<"$salida" || fallo "esperaba 'bad address' y obtuve: $salida"
docker exec "${PREFIJO}-a" ping -c 1 -W 2 "$IP_B" >/dev/null || fallo "el ping por IP debería funcionar"

# Red propia: otros dos contenedores.
docker network create "${PREFIJO}-red" >/dev/null
docker run -d --name "${PREFIJO}-c" --network "${PREFIJO}-red" busybox:1.38.0 sleep 3600 >/dev/null
docker run -d --name "${PREFIJO}-d" --network "${PREFIJO}-red" busybox:1.38.0 sleep 3600 >/dev/null

docker exec "${PREFIJO}-c" ping -c 1 -W 2 "${PREFIJO}-d" >/dev/null || fallo "el ping por nombre debería funcionar en la red propia"

nombres=$(docker network inspect "${PREFIJO}-red" --format '{{range .Containers}}{{.Name}} {{end}}')
grep -q "${PREFIJO}-c" <<<"$nombres" || fallo "inspect no lista c"
grep -q "${PREFIJO}-d" <<<"$nombres" || fallo "inspect no lista d"

echo "OK lab ${LAB}"
