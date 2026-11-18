#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="30"

limpiar() {
  # Todos los contenedores del laboratorio usan --rm; esto cubre una interrupción.
  docker rm -f dl50-30-none dl50-30-host >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar

# ---- --network none ----
interfaces=$(docker run --rm --name dl50-30-none --network none busybox:1.38.0 ip -o addr | awk '{print $2}' | sort -u)
[[ "$interfaces" == "lo" ]] || fallo "con none esperaba solo lo con dirección y obtuve: $interfaces"

if docker run --rm --network none busybox:1.38.0 wget -T 3 -q -O /dev/null http://example.com 2>/dev/null; then
  fallo "con none no debería haber salida a Internet"
fi

# ---- --network host ----
sistema=$(docker info --format '{{.OperatingSystem}}')
nombre_host=$(docker run --rm --name dl50-30-host --network host busybox:1.38.0 hostname)

if [[ "$sistema" == "Docker Desktop" || "$(uname -s)" != "Linux" ]]; then
  echo "AVISO lab ${LAB}: Docker Desktop; host es la red de la máquina virtual de Docker, no la de tu sistema. Se salta la comparación de interfaces" >&2
  [[ "$nombre_host" != "$(hostname)" ]] || fallo "en Docker Desktop el hostname con host no debería ser el de tu máquina"
elif ! command -v ip >/dev/null 2>&1; then
  echo "AVISO lab ${LAB}: el host no tiene el comando ip; se salta la comparación de interfaces" >&2
else
  # Se ignoran las interfaces veth, que cambian al arrancar y parar contenedores.
  del_host=$(ip -o addr | awk '{print $2}' | grep -v '^veth' | sort -u || true)
  del_contenedor=$(docker run --rm --network host busybox:1.38.0 ip -o addr | awk '{print $2}' | grep -v '^veth' | sort -u || true)
  [[ "$del_host" == "$del_contenedor" ]] || fallo "con host esperaba las interfaces del host ($del_host) y obtuve ($del_contenedor)"
  [[ "$nombre_host" == "$(hostname)" ]] || fallo "con host el hostname debería ser el del host"
fi
# ---- FIN ----

echo "OK lab ${LAB}"
