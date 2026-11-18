#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="31"
PREFIJO="dl50-${LAB}"
PUERTO=$((18000 + 10#$LAB * 10))
FRONT="${PREFIJO}-front"
BACK="${PREFIJO}-back"

limpiar() {
  docker rm -f "${PREFIJO}-api" "${PREFIJO}-proxy" "${PREFIJO}-cliente" >/dev/null 2>&1 || true
  docker network rm "$FRONT" "$BACK" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar

# ---- COMANDOS DEL LIBRO ----
docker network create "$FRONT" >/dev/null
docker network create "$BACK" >/dev/null

# Los alias hacen que los nombres cortos del libro (api, proxy) funcionen con el prefijo.
docker run -d --name "${PREFIJO}-api" --network "$BACK" --network-alias api \
  busybox:1.38.0 sh -c 'mkdir -p /www && echo "respuesta del api" > /www/index.html && httpd -f -p 80 -h /www' >/dev/null

docker run -d --name "${PREFIJO}-proxy" --network "$BACK" -p "${PUERTO}:80" \
  -v "$PWD/default.conf:/etc/nginx/conf.d/default.conf:ro" nginx:1.30.6-alpine >/dev/null
docker network connect --alias proxy "$FRONT" "${PREFIJO}-proxy"

# Desde el host, a través del proxy.
respuesta=""
for ((i = 0; i < 30; i++)); do
  if respuesta=$(curl -fsS --max-time 2 "http://localhost:${PUERTO}" 2>/dev/null); then break; fi
  sleep 1
done
[[ "$respuesta" == "respuesta del api" ]] || fallo "el proxy no devolvió la respuesta del api: '$respuesta'"

# Cliente en front: ve al proxy, no al api.
cliente=(docker run --rm --name "${PREFIJO}-cliente" --network "$FRONT" busybox:1.38.0)
[[ "$("${cliente[@]}" wget -T 3 -q -O- http://proxy)" == "respuesta del api" ]] || fallo "el cliente no llega al api a través del proxy"
if "${cliente[@]}" nslookup api >/dev/null 2>&1; then fallo "el cliente en front no debería resolver api"; fi
if "${cliente[@]}" wget -T 3 -q -O- http://api >/dev/null 2>&1; then fallo "el cliente en front no debería llegar a api"; fi

# El api solo está en back; el proxy en las dos.
redes_api=$(docker inspect --format '{{range $nombre, $red := .NetworkSettings.Networks}}{{$nombre}} {{end}}' "${PREFIJO}-api")
[[ "$redes_api" == "$BACK " ]] || fallo "el api debería estar solo en back y está en: $redes_api"
redes_proxy=$(docker inspect --format '{{range $nombre, $red := .NetworkSettings.Networks}}{{$nombre}} {{end}}' "${PREFIJO}-proxy")
[[ " $redes_proxy" == *" $BACK "* && " $redes_proxy" == *" $FRONT "* ]] || fallo "el proxy debería estar en back y front y está en: $redes_proxy"

# Ni siquiera por IP llega el cliente al api.
ip_api=$(docker inspect --format '{{(index .NetworkSettings.Networks "'"$BACK"'").IPAddress}}' "${PREFIJO}-api")
if "${cliente[@]}" wget -T 3 -q -O- "http://${ip_api}" >/dev/null 2>&1; then fallo "el cliente no debería llegar a ${ip_api}"; fi
# ---- FIN ----

echo "OK lab ${LAB}"
