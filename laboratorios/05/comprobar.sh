#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() { echo "Lab 05: $*" >&2; exit 1; }
# grep sin -q: lee toda la entrada, así pipefail no ve un SIGPIPE del productor
qgrep() { grep "$@" >/dev/null; }
limpiar() {
  [ -n "${SEGUIR:-}" ] && kill "$SEGUIR" >/dev/null 2>&1 || true
  docker rm -f dl50-05-reloj dl50-05-reloj2 >/dev/null 2>&1 || true
  rm -f "${TMP:-}"
}
trap limpiar EXIT

TMP=$(mktemp)
BUCLE='i=0; while true; do i=$((i+1)); echo "Hola $NOMBRE, vuelta $i"; sleep 1; done'

docker run -d --name dl50-05-reloj -e NOMBRE=Ana alpine:3.24.4 sh -c "$BUCLE" >/dev/null

# esperar a que haya al menos tres líneas en el registro
for _ in $(seq 1 30); do
  [ "$(docker logs dl50-05-reloj 2>&1 | wc -l | tr -d ' ')" -ge 3 ] && break
  sleep 1
done
docker logs dl50-05-reloj | sed -n 1p | qgrep -x 'Hola Ana, vuelta 1' || fallo "la primera línea del registro no es la esperada"
[ "$(docker logs --tail 2 dl50-05-reloj | wc -l | tr -d ' ')" = 2 ] || fallo "--tail 2 no devuelve dos líneas"
docker logs -t --tail 1 dl50-05-reloj | qgrep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z Hola Ana, vuelta [0-9]+$' \
  || fallo "-t no añade la marca de tiempo"

# logs -f no termina solo: se deja en segundo plano y se comprueba que sigue recibiendo líneas
docker logs -f --tail 1 dl50-05-reloj >"$TMP" 2>&1 &
SEGUIR=$!
for _ in $(seq 1 15); do
  [ "$(wc -l <"$TMP" | tr -d ' ')" -ge 3 ] && break
  sleep 1
done
[ "$(wc -l <"$TMP" | tr -d ' ')" -ge 3 ] || fallo "logs -f no ha mostrado líneas nuevas"
kill "$SEGUIR"
wait "$SEGUIR" 2>/dev/null || true
SEGUIR=

# inspect con --format
[ "$(docker inspect --format '{{.State.Status}}' dl50-05-reloj)" = "running" ] || fallo "State.Status no es running"
[ "$(docker inspect --format '{{.Config.Image}}' dl50-05-reloj)" = "alpine:3.24.4" ] || fallo "Config.Image inesperada"
docker inspect --format '{{json .Config.Env}}' dl50-05-reloj | qgrep '"NOMBRE=Ana"' || fallo "falta NOMBRE=Ana en Config.Env"
docker inspect --format '{{.Config.Cmd}}' dl50-05-reloj | qgrep '^\[sh -c i=0;' || fallo "Config.Cmd inesperado"
docker inspect --format '{{.NetworkSettings.Networks.bridge.IPAddress}}' dl50-05-reloj | qgrep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' \
  || fallo "no hay dirección IP en la red bridge"
docker inspect dl50-05-reloj | qgrep '"Name": "/dl50-05-reloj"' || fallo "docker inspect sin formato no muestra el JSON esperado"

# la variable también se ve desde dentro
[ "$(docker exec dl50-05-reloj sh -c 'echo $NOMBRE')" = "Ana" ] || fallo "NOMBRE dentro del contenedor no es Ana"

# -e no cambia un contenedor existente: otro contenedor, otro valor
docker run -d --name dl50-05-reloj2 -e NOMBRE=Luis alpine:3.24.4 sh -c "$BUCLE" >/dev/null
for _ in $(seq 1 15); do
  docker logs dl50-05-reloj2 2>&1 | qgrep 'Hola Luis' && break
  sleep 1
done
docker logs dl50-05-reloj2 | qgrep '^Hola Luis, vuelta 1$' || fallo "el segundo contenedor no saluda a Luis"
docker logs dl50-05-reloj | qgrep 'Hola Luis' && fallo "el primer contenedor no debería saludar a Luis"

# los registros siguen disponibles con el contenedor parado
docker stop -t 1 dl50-05-reloj >/dev/null
docker logs dl50-05-reloj | qgrep 'Hola Ana, vuelta 1' || fallo "el registro desaparece al parar el contenedor"

echo "OK lab 05"
