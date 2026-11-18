#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() { echo "Lab 01: $*" >&2; exit 1; }
# grep sin -q: lee toda la entrada, así pipefail no ve un SIGPIPE del productor
qgrep() { grep "$@" >/dev/null; }
limpiar() { docker rm -f dl50-01-hola >/dev/null 2>&1 || true; }
trap limpiar EXIT

# docker version: cliente y servidor responden y la versión se puede pedir con --format
docker version >/dev/null || fallo "docker version falla: ¿está el demonio en marcha?"
cliente=$(docker version --format '{{.Client.Version}}')
servidor=$(docker version --format '{{.Server.Version}}')
[ -n "$cliente" ] && [ -n "$servidor" ] || fallo "docker version no devuelve versiones"

# docker run hello-world (con nombre para poder borrarlo después)
salida=$(docker run --name dl50-01-hola hello-world)
echo "$salida" | qgrep "Hello from Docker!" || fallo "hello-world no muestra el saludo"
echo "$salida" | qgrep "The Docker daemon pulled the \"hello-world\" image" || fallo "falta el paso del demonio"

# el contenedor ha terminado con código 0 y sigue listado en docker ps -a
estado=$(docker ps -a --filter name=dl50-01-hola --format '{{.Status}}')
case "$estado" in
  "Exited (0)"*) ;;
  *) fallo "estado inesperado: $estado" ;;
esac

# no está en docker ps (solo en ejecución)
if docker ps --filter name=dl50-01-hola --format '{{.Names}}' | qgrep .; then
  fallo "el contenedor no debería seguir en marcha"
fi

echo "OK lab 01"
