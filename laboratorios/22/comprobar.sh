#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() { echo "FALLO lab 22: $*" >&2; exit 1; }

limpiar() {
  docker rm -f dl50-22-prueba >/dev/null 2>&1 || true
}
trap limpiar EXIT
limpiar

docker run -d --name dl50-22-prueba alpine:3.24.4 sh -c 'echo hola > /datos.txt; sleep 300' >/dev/null
for _ in $(seq 1 20); do
  salida=$(docker diff dl50-22-prueba)
  [[ "$salida" == *"A /datos.txt"* ]] && break
  sleep 1
done
[[ "$salida" == *"A /datos.txt"* ]] || fallo "docker diff no lista A /datos.txt: $salida"

docker stop -t 1 dl50-22-prueba >/dev/null
docker start dl50-22-prueba >/dev/null
[[ "$(docker exec dl50-22-prueba cat /datos.txt)" == "hola" ]] || fallo "el archivo debe sobrevivir a stop y start"

docker rm -f dl50-22-prueba >/dev/null
if docker run --rm alpine:3.24.4 cat /datos.txt >/dev/null 2>&1; then
  fallo "el archivo no debería existir en un contenedor nuevo"
fi

echo "OK lab 22"
