#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() { echo "Lab 02: $*" >&2; exit 1; }
# grep sin -q: lee toda la entrada, así pipefail no ve un SIGPIPE del productor
qgrep() { grep "$@" >/dev/null; }
limpiar() { docker rm -f dl50-02-mini >/dev/null 2>&1 || true; }
trap limpiar EXIT

# El libro usa `docker run -it --name mini alpine:3.24.4 sh`. Un script no tiene
# terminal, así que aquí se arranca el mismo contenedor con -dit: la shell sigue
# siendo `sh` y el proceso 1, pero queda en segundo plano. Dentro del contenedor
# se trabaja con `docker exec` sin -it.
docker run -dit --name dl50-02-mini alpine:3.24.4 sh >/dev/null

# docker ps lo lista en ejecución, con la imagen y el comando sh
docker ps --filter name=dl50-02-mini --format '{{.Image}} {{.Command}} {{.Status}}' | qgrep '^alpine:3.24.4 "sh" Up' \
  || fallo "docker ps no muestra el contenedor en ejecución"

# dentro: el proceso 1 es sh, y solo se ven los procesos del contenedor
docker exec dl50-02-mini ps | awk '$1 == 1 && $4 == "sh"' | qgrep . || fallo "el proceso 1 no es sh"
total=$(docker exec dl50-02-mini ps | tail -n +2 | wc -l | tr -d ' ')
[ "$total" -le 3 ] || fallo "se ven demasiados procesos dentro: $total"

# el hostname es el identificador corto del contenedor
host=$(docker exec dl50-02-mini hostname)
id=$(docker ps --filter name=dl50-02-mini --format '{{.ID}}')
[ "$host" = "$id" ] || fallo "el hostname ($host) no coincide con el ID ($id)"

# la imagen es Alpine 3.24.4
docker exec dl50-02-mini cat /etc/os-release | qgrep '^VERSION_ID=3.24.4$' || fallo "la imagen no es Alpine 3.24.4"

# un archivo creado con exec vive en el contenedor y se lee desde otro exec
docker exec dl50-02-mini sh -c 'echo hola > /tmp/nota.txt'
[ "$(docker exec dl50-02-mini cat /tmp/nota.txt)" = "hola" ] || fallo "no se lee /tmp/nota.txt"

# al salir de la shell el contenedor termina; en el script, docker stop hace lo mismo
docker stop dl50-02-mini >/dev/null
docker ps -a --filter name=dl50-02-mini --format '{{.Status}}' | qgrep '^Exited' || fallo "el contenedor no ha terminado"
if docker ps --filter name=dl50-02-mini --format '{{.Names}}' | qgrep .; then
  fallo "sigue apareciendo en docker ps"
fi

echo "OK lab 02"
