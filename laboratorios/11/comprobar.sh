#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

IMAGEN=dl50-11-saludo:1.0
CONTENEDOR=dl50-11-web
PUERTO=18110

limpiar() {
  docker rm -f "$CONTENEDOR" >/dev/null 2>&1 || true
  docker rmi -f "$IMAGEN" >/dev/null 2>&1 || true
}
trap limpiar EXIT

docker build -t "$IMAGEN" .
docker run -d --name "$CONTENEDOR" -p "$PUERTO:80" "$IMAGEN" >/dev/null

for _ in $(seq 1 30); do
  if curl -fsS "http://localhost:$PUERTO" >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

pagina=$(curl -fsS "http://localhost:$PUERTO")
grep -q "<h1>Hola desde Docker</h1>" <<<"$pagina" \
  || { echo "La página no contiene el título esperado" >&2; exit 1; }

docker image inspect "$IMAGEN" >/dev/null \
  || { echo "No existe la imagen $IMAGEN" >&2; exit 1; }

echo "OK lab 11"
