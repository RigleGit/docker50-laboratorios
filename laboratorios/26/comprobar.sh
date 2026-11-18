#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() { echo "FALLO lab 26: $*" >&2; exit 1; }

TRABAJO=$(mktemp -d)
limpiar() {
  docker volume rm dl50-26-datos dl50-26-nuevo >/dev/null 2>&1 || true
  rm -rf "$TRABAJO" 2>/dev/null \
    || docker run --rm -v "$TRABAJO:/t" alpine:3.24.4 sh -c 'rm -rf /t/* /t/.[!.]*' >/dev/null 2>&1 || true
  rm -rf "$TRABAJO" 2>/dev/null || true
}
trap limpiar EXIT
cd "$TRABAJO"

A=alpine:3.24.4
docker volume create dl50-26-datos >/dev/null
docker run --rm -v dl50-26-datos:/datos "$A" sh -c 'echo "primera nota" > /datos/nota.txt; mkdir /datos/dir; echo segunda > /datos/dir/otra.txt'
docker run --rm -v dl50-26-datos:/datos:ro -v "$(pwd)":/copia "$A" tar czf /copia/datos.tar.gz -C /datos .

lista=$(tar tzf datos.tar.gz)
[[ "$lista" == *"./nota.txt"* && "$lista" == *"./dir/otra.txt"* ]] || fallo "el tar no contiene los archivos: $lista"

docker run --rm -v dl50-26-datos:/datos:ro "$A" cat /datos/nota.txt /datos/dir/otra.txt > original.txt

docker volume rm dl50-26-datos >/dev/null
[[ -z "$(docker volume ls --filter name=dl50-26-datos --format '{{.Name}}')" ]] || fallo "el volumen original sigue existiendo"

docker volume create dl50-26-nuevo >/dev/null
docker run --rm -v dl50-26-nuevo:/datos -v "$(pwd)":/copia:ro "$A" tar xzf /copia/datos.tar.gz -C /datos
docker run --rm -v dl50-26-nuevo:/datos:ro "$A" cat /datos/nota.txt /datos/dir/otra.txt > restaurado.txt
diff original.txt restaurado.txt || fallo "el contenido restaurado difiere"

echo "OK lab 26"
