#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

export COMPOSE_PROJECT_NAME=dl50-48
fallo() { echo "FALLO lab 48: $*" >&2; exit 1; }

extra=""
limpiar() {
  docker compose down -v --rmi local --remove-orphans >/dev/null 2>&1 || true
  rm -f "$extra"
}
trap limpiar EXIT
limpiar

# El libro publica en el 8080; aquí se publica en el 18480 con un override temporal, sin tocar compose.yaml.
cfg=$(docker compose config)
grep -q 'published: "8080"' <<<"$cfg" || fallo "compose.yaml debería publicar el 8080"
extra=$(mktemp)
printf 'services:\n  proxy:\n    ports: !override\n      - "18480:80"\n' > "$extra"
export COMPOSE_FILE="compose.yaml:$extra"

docker compose up -d --build --wait >/dev/null

for i in $(seq 1 30); do
  curl -fsS -o /dev/null --max-time 2 http://127.0.0.1:18480/ && break
  sleep 1
done
html=$(curl -fsS http://127.0.0.1:18480/)
grep -q '<h1>Notas</h1>' <<<"$html" || fallo "/ debería devolver el HTML"

curl -fsS -X POST -H 'Content-Type: application/json' \
  -d '{"texto":"desde el proxy"}' http://127.0.0.1:18480/api/notas >/dev/null
lista=$(curl -fsS http://127.0.0.1:18480/api/notas)
grep -q '"texto":"desde el proxy"' <<<"$lista" || fallo "/api/notas debería devolver la nota"

# Un solo puerto publicado en todo el proyecto
puertos=$(docker compose ps --format '{{.Service}} {{.Ports}}')
grep -q '^proxy .*18480->80' <<<"$puertos" || fallo "el proxy debería publicar 18480"
if grep -E '^(web|api|db) .*->' <<<"$puertos" >/dev/null; then fallo "solo el proxy debería publicar puertos"; fi
publicados=$(docker ps --filter label=com.docker.compose.project=dl50-48 --format '{{.Ports}}' | grep -o '0.0.0.0:[0-9]*' | sort -u | wc -l | tr -d ' ')
[ "$publicados" = "1" ] || fallo "debería haber un único puerto publicado, hay $publicados"

# Acceso directo a la API desde el host
if curl -fsS --max-time 2 http://127.0.0.1:8080/api/notas >/dev/null 2>&1; then fallo "la API no debería ser accesible desde el host"; fi

# La red trasera es interna: el contenedor db no sale a Internet
[ "$(docker network inspect dl50-48_trasera --format '{{.Internal}}')" = "true" ] || fallo "trasera debería ser interna"
if docker compose exec -T web wget -qO- -T 2 http://db:5432 >/dev/null 2>&1; then fallo "web no debería alcanzar db"; fi

echo "OK lab 48"
