#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="27"
PREFIJO="dl50-${LAB}"

limpiar() {
  docker rm -f "${PREFIJO}-uno" "${PREFIJO}-dos" "${PREFIJO}-tres" "${PREFIJO}-cuatro" >/dev/null 2>&1 || true
  docker network rm "${PREFIJO}-red" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar

# Red por defecto: dos contenedores.
docker run -d --name "${PREFIJO}-uno" busybox:1 sleep 3600 >/dev/null
docker run -d --name "${PREFIJO}-dos" busybox:1 sleep 3600 >/dev/null

IP_DOS=$(docker inspect --format '{{.NetworkSettings.Networks.bridge.IPAddress}}' "${PREFIJO}-dos")
[[ -n "$IP_DOS" ]] || fallo "b no tiene IP en la red bridge"

if salida=$(docker exec "${PREFIJO}-uno" ping -c 1 -W 2 "${PREFIJO}-dos" 2>&1); then
  fallo "el ping por nombre no debería funcionar en la red por defecto"
fi
grep -q "bad address" <<<"$salida" || fallo "esperaba 'bad address' y obtuve: $salida"
docker exec "${PREFIJO}-uno" ping -c 1 -W 2 "$IP_DOS" >/dev/null || fallo "el ping por IP debería funcionar"

# Red propia: otros dos contenedores.
docker network create "${PREFIJO}-red" >/dev/null
docker run -d --name "${PREFIJO}-tres" --network "${PREFIJO}-red" busybox:1 sleep 3600 >/dev/null
docker run -d --name "${PREFIJO}-cuatro" --network "${PREFIJO}-red" busybox:1 sleep 3600 >/dev/null

docker exec "${PREFIJO}-tres" ping -c 1 -W 2 "${PREFIJO}-cuatro" >/dev/null || fallo "el ping por nombre debería funcionar en la red propia"

nombres=$(docker network inspect "${PREFIJO}-red" --format '{{range .Containers}}{{.Name}} {{end}}')
grep -q "${PREFIJO}-tres" <<<"$nombres" || fallo "inspect no lista tres"
grep -q "${PREFIJO}-cuatro" <<<"$nombres" || fallo "inspect no lista cuatro"

echo "OK lab ${LAB}"
