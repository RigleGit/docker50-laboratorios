#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

ORIGEN=$PWD
TRABAJO=$(mktemp -d)

limpiar() {
  docker rmi -f dl50-15-ctx:1.0 dl50-15-ctx:2.0 >/dev/null 2>&1 || true
  rm -rf "$TRABAJO"
}
trap limpiar EXIT

fallo() { echo "$*" >&2; exit 1; }

# Se trabaja sobre una copia: el .dockerignore se añade a mitad del laboratorio.
cp Dockerfile .env saludo.txt "$TRABAJO"/
cd "$TRABAJO"

mkdir cache
dd if=/dev/zero of=cache/relleno.bin bs=1048576 count=50 2>/dev/null
echo "depuración" > debug.log

# Sin .dockerignore, todo viaja al demonio y entra en la imagen.
docker build --progress=plain -t dl50-15-ctx:1.0 . >build1.txt 2>&1
grep -Eq 'transferring context: 5[0-9]\.[0-9]+MB' build1.txt \
  || fallo "El contexto debería pesar unos 50 MB sin .dockerignore"
contenido=$(docker run --rm dl50-15-ctx:1.0)
for esperado in .env cache debug.log saludo.txt; do
  grep -qx -- "$esperado" <<<"$contenido" || fallo "Falta $esperado en /app sin .dockerignore"
done
clave=$(docker run --rm dl50-15-ctx:1.0 cat /app/.env)
grep -q 'CLAVE_API=' <<<"$clave" \
  || fallo "El .env debería haberse colado en la imagen"

# Con .dockerignore, el contexto es diminuto y la imagen no contiene lo excluido.
cp "$ORIGEN/.dockerignore" .
docker build --progress=plain -t dl50-15-ctx:2.0 . >build2.txt 2>&1
grep -Eq 'transferring context: [0-9]+B' build2.txt \
  || fallo "El contexto debería medirse en bytes con .dockerignore"
contenido=$(docker run --rm dl50-15-ctx:2.0)
for ausente in .env cache debug.log; do
  if grep -qx -- "$ausente" <<<"$contenido"; then
    fallo "$ausente no debería estar en la imagen con .dockerignore"
  fi
done
grep -qx saludo.txt <<<"$contenido" || fallo "saludo.txt debería seguir en la imagen"

echo "OK lab 15"
