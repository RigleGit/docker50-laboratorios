#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() { echo "FALLO lab 23: $*" >&2; exit 1; }

limpiar() {
  docker rm -f dl50-23-escritor >/dev/null 2>&1 || true
  docker volume rm dl50-23-datos >/dev/null 2>&1 || true
}
trap limpiar EXIT
limpiar

A=alpine:3.24.4
docker volume create dl50-23-datos >/dev/null
salida=$(docker volume ls --filter name=dl50-23-datos --format '{{.Name}}')
[[ "$salida" == "dl50-23-datos" ]] || fallo "docker volume ls no lista el volumen"

docker run --rm -v dl50-23-datos:/datos "$A" sh -c 'echo "hola desde el primer contenedor" > /datos/nota.txt'
salida=$(docker run --rm -v dl50-23-datos:/datos "$A" cat /datos/nota.txt)
[[ "$salida" == "hola desde el primer contenedor" ]] || fallo "el dato no sobrevive al contenedor"

salida=$(docker volume inspect --format '{{.Driver}} {{.Name}}' dl50-23-datos)
[[ "$salida" == "local dl50-23-datos" ]] || fallo "inspect inesperado: $salida"

docker run -d --name dl50-23-escritor -v dl50-23-datos:/datos "$A" \
  sh -c 'i=0; while true; do i=$((i+1)); echo "línea $i" > /datos/contador.txt; sleep 1; done' >/dev/null
primera=""
for _ in $(seq 1 20); do
  primera=$(docker run --rm -v dl50-23-datos:/datos:ro "$A" cat /datos/contador.txt 2>/dev/null || true)
  [[ -n "$primera" ]] && break
  sleep 1
done
[[ -n "$primera" ]] || fallo "el lector no ve lo que escribe el otro contenedor"
sleep 2
segunda=$(docker run --rm -v dl50-23-datos:/datos:ro "$A" cat /datos/contador.txt)
[[ "$segunda" != "$primera" ]] || fallo "el lector no ve los cambios posteriores"

if docker run --rm -v dl50-23-datos:/datos:ro "$A" sh -c 'echo x > /datos/y' 2>/dev/null; then
  fallo "escribir en un montaje ro debería fallar"
fi

if docker volume rm dl50-23-datos >/dev/null 2>&1; then
  fallo "docker volume rm no debería poder borrar un volumen en uso"
fi
docker rm -f dl50-23-escritor >/dev/null
docker volume rm dl50-23-datos >/dev/null

echo "OK lab 23"
