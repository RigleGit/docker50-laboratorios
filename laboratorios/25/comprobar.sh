#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() { echo "FALLO lab 25: $*" >&2; exit 1; }

limpiar() {
  docker rm -f dl50-25-solo dl50-25-web >/dev/null 2>&1 || true
}
trap limpiar EXIT
limpiar

A=alpine:3.24.4
N=nginx:1.30.6-alpine
PUERTO=18250

salida=$(docker run --rm --read-only "$A" touch /x 2>&1 || true)
[[ "$salida" == *"Read-only file system"* ]] || fallo "touch /x debería fallar: $salida"

docker run -d --name dl50-25-solo --read-only --tmpfs /tmp "$A" sleep 300 >/dev/null
docker exec dl50-25-solo sh -c 'echo dato > /tmp/dato'
[[ "$(docker exec dl50-25-solo cat /tmp/dato)" == "dato" ]] || fallo "/tmp debería ser escribible"
if docker exec dl50-25-solo touch /x 2>/dev/null; then fallo "/ debería ser de solo lectura"; fi
[[ "$(docker inspect --format '{{.HostConfig.ReadonlyRootfs}}' dl50-25-solo)" == "true" ]] || fallo "ReadonlyRootfs"
docker stop -t 1 dl50-25-solo >/dev/null
docker start dl50-25-solo >/dev/null
if docker exec dl50-25-solo cat /tmp/dato >/dev/null 2>&1; then fallo "el tmpfs debería vaciarse al parar"; fi
docker rm -f dl50-25-solo >/dev/null

# nginx sin tmpfs no arranca.
docker run -d --name dl50-25-web --read-only "$N" >/dev/null
for _ in $(seq 1 20); do
  estado=$(docker inspect --format '{{.State.Status}}' dl50-25-web)
  [[ "$estado" == "exited" ]] && break
  sleep 1
done
[[ "$estado" == "exited" ]] || fallo "nginx --read-only sin tmpfs debería salir"
salida=$(docker logs dl50-25-web 2>&1)
[[ "$salida" == *"Read-only file system"* ]] || fallo "falta el error de solo lectura en los logs"
docker rm -f dl50-25-web >/dev/null

docker run -d --name dl50-25-web --read-only --tmpfs /var/cache/nginx --tmpfs /run -p "$PUERTO:80" "$N" >/dev/null
codigo=""
for _ in $(seq 1 30); do
  codigo=$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:$PUERTO" || true)
  [[ "$codigo" == "200" ]] && break
  sleep 1
done
[[ "$codigo" == "200" ]] || fallo "nginx debería responder 200, respondió $codigo"
[[ "$(docker inspect --format '{{.HostConfig.ReadonlyRootfs}}' dl50-25-web)" == "true" ]] || fallo "ReadonlyRootfs"

echo "OK lab 25"
