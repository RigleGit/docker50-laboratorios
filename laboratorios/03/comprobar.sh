#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() { echo "Lab 03: $*" >&2; exit 1; }
# grep sin -q: lee toda la entrada, así pipefail no ve un SIGPIPE del productor
qgrep() { grep "$@" >/dev/null; }
limpiar() { docker rm -f dl50-03-tarea dl50-03-espera dl50-03-efimero >/dev/null 2>&1 || true; }
trap limpiar EXIT

estado() { docker ps -a --filter "name=^$1\$" --format '{{.Status}}'; }

# crear: el contenedor existe pero no se ha ejecutado
docker create --name dl50-03-tarea alpine:3.24.4 sh -c 'echo hola desde el contenedor; exit 3' >/dev/null
[ "$(estado dl50-03-tarea)" = "Created" ] || fallo "tras create el estado debería ser Created"

# arrancar con -a: muestra la salida y espera a que termine
salida=$(docker start -a dl50-03-tarea || true)
[ "$salida" = "hola desde el contenedor" ] || fallo "salida inesperada: $salida"
[ "$(docker inspect --format '{{.State.ExitCode}}' dl50-03-tarea)" = "3" ] || fallo "el código de salida no es 3"
estado dl50-03-tarea | qgrep '^Exited (3)' || fallo "docker ps -a no muestra Exited (3)"
docker rm dl50-03-tarea >/dev/null
[ -z "$(estado dl50-03-tarea)" ] || fallo "docker rm no ha borrado el contenedor"

# un contenedor que sigue en marcha, parado con docker stop (sleep es el proceso 1
# y no atiende SIGTERM, así que acaba con SIGKILL: código 137)
docker run -d --name dl50-03-espera alpine:3.24.4 sleep 300 >/dev/null
estado dl50-03-espera | qgrep '^Up' || fallo "el contenedor debería estar Up"
docker stop dl50-03-espera >/dev/null
[ "$(docker inspect --format '{{.State.Status}} {{.State.ExitCode}}' dl50-03-espera)" = "exited 137" ] \
  || fallo "tras stop debería quedar exited 137"

# un contenedor parado se puede volver a arrancar
docker start dl50-03-espera >/dev/null
estado dl50-03-espera | qgrep '^Up' || fallo "tras start debería estar Up otra vez"
docker stop -t 1 dl50-03-espera >/dev/null
docker rm dl50-03-espera >/dev/null

# --rm: el contenedor se borra solo al terminar
[ "$(docker run --rm --name dl50-03-efimero alpine:3.24.4 echo hola)" = "hola" ] || fallo "--rm: salida inesperada"
[ -z "$(estado dl50-03-efimero)" ] || fallo "--rm no ha borrado el contenedor"

# docker run devuelve el código de salida del contenedor
codigo=0
docker run --rm alpine:3.24.4 sh -c 'exit 5' || codigo=$?
[ "$codigo" = "5" ] || fallo "docker run debería devolver 5, devolvió $codigo"

echo "OK lab 03"
