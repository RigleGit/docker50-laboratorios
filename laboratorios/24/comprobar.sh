#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() { echo "FALLO lab 24: $*" >&2; exit 1; }

LAB=$(pwd)
TRABAJO=""
limpiar() {
  docker rm -f dl50-24-web dl50-24-ausente dl50-24-ausente2 >/dev/null 2>&1 || true
  [[ -n "$TRABAJO" ]] && rm -rf "$TRABAJO"
  rm -rf "$LAB/nohay" "$LAB/nohay2"
}
trap limpiar EXIT
limpiar

N=nginx:1.30.6-alpine
PUERTO=18240

# Se trabaja sobre una copia en un directorio temporal para no tocar html/index.html,
# siempre que Docker Desktop pueda montar esa ruta; si no, se usa la carpeta del lab.
TRABAJO=$(mktemp -d)
mkdir "$TRABAJO/html" && cp html/index.html "$TRABAJO/html/"
if docker run --rm -v "$TRABAJO/html:/m:ro" alpine:3.24.4 cat /m/index.html >/dev/null 2>&1; then
  cd "$TRABAJO"
else
  echo "AVISO: $TRABAJO no se puede montar; se usa la carpeta del laboratorio" >&2
  cp html/index.html "$TRABAJO/original.html"
  trap 'cp "$TRABAJO/original.html" "$LAB/html/index.html"; limpiar' EXIT
fi

esperar() {
  local i
  for i in $(seq 1 30); do
    curl -fsS "http://localhost:$PUERTO" >/dev/null 2>&1 && return 0
    sleep 1
  done
  fallo "nginx no responde"
}

docker run -d --name dl50-24-web -p "$PUERTO:80" -v "$(pwd)/html:/usr/share/nginx/html:ro" "$N" >/dev/null
esperar
[[ "$(curl -fsS "http://localhost:$PUERTO")" == "<h1>Versión 1</h1>" ]] || fallo "texto inicial inesperado"

echo '<h1>Versión 2</h1>' > html/index.html
[[ "$(curl -fsS "http://localhost:$PUERTO")" == "<h1>Versión 2</h1>" ]] || fallo "el cambio del host no llega al contenedor"

if docker exec dl50-24-web sh -c 'echo x > /usr/share/nginx/html/otro.html' 2>/dev/null; then
  fallo "escribir en el montaje ro debería fallar"
fi
[[ "$(docker inspect --format '{{(index .Mounts 0).RW}}' dl50-24-web)" == "false" ]] || fallo "el montaje no es de solo lectura"
docker rm -f dl50-24-web >/dev/null

# --mount es equivalente a -v.
docker run -d --name dl50-24-web -p "$PUERTO:80" \
  --mount "type=bind,source=$(pwd)/html,target=/usr/share/nginx/html,readonly" "$N" >/dev/null
esperar
[[ "$(curl -fsS "http://localhost:$PUERTO")" == "<h1>Versión 2</h1>" ]] || fallo "--mount no sirve lo mismo"
docker rm -f dl50-24-web >/dev/null

# Ruta inexistente: -v la crea, --mount falla.
# Se prueba en la carpeta del laboratorio, que sí está compartida con Docker Desktop.
docker run -d --name dl50-24-ausente -v "$LAB/nohay:/usr/share/nginx/html:ro" "$N" >/dev/null
[[ -d "$LAB/nohay" ]] || fallo "-v debería haber creado la carpeta"
if salida=$(docker run -d --name dl50-24-ausente2 --mount "type=bind,source=$LAB/nohay2,target=/usr/share/nginx/html" "$N" 2>&1); then
  fallo "--mount con ruta inexistente debería fallar"
fi
[[ "$salida" == *"bind source path does not exist"* ]] || fallo "mensaje inesperado: $salida"
[[ ! -e "$LAB/nohay2" ]] || fallo "--mount no debería crear la carpeta"

echo "OK lab 24"
