#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

export COMPOSE_PROJECT_NAME=dl50-47
fallo() { echo "FALLO lab 47: $*" >&2; exit 1; }

extra=""
limpiar() {
  docker compose down -v --rmi local --remove-orphans >/dev/null 2>&1 || true
  rm -f "$extra"
}
trap limpiar EXIT
limpiar

# El libro publica en el 8080; aquí se publica en el 18470 con un override temporal, sin tocar compose.yaml.
cfg=$(docker compose config)
grep -q 'published: "8080"' <<<"$cfg" || fallo "compose.yaml debería publicar el 8080"
extra=$(mktemp)
printf 'services:\n  web:\n    ports: !override\n      - "18470:80"\n' > "$extra"
export COMPOSE_FILE="compose.yaml:$extra"

docker compose up -d --build --wait >/dev/null

estado=$(docker compose ps --format '{{.Service}} {{.Health}}')
grep -qx 'api healthy' <<<"$estado" || fallo "api debería estar healthy"
grep -qx 'db healthy' <<<"$estado" || fallo "db debería estar healthy"

puertos=$(docker compose ps --format '{{.Service}} {{.Ports}}')
grep -q '^web .*18470->80' <<<"$puertos" || fallo "web debería publicar 18470"
if grep -E '^(api|db) .*->' <<<"$puertos" >/dev/null; then fallo "api y db no deberían publicar puertos"; fi

for i in $(seq 1 30); do
  curl -fsS -o /dev/null --max-time 2 http://127.0.0.1:18470/ && break
  sleep 1
done
html=$(curl -fsS http://127.0.0.1:18470/)
grep -q '<h1>Notas</h1>' <<<"$html" || fallo "la web debería servir index.html"

docker compose exec -T web wget -qO- --header='Content-Type: application/json' \
  --post-data='{"texto":"primera nota"}' http://api:8080/api/notas >/dev/null
lista=$(docker compose exec -T web wget -qO- http://api:8080/api/notas)
grep -q '"texto":"primera nota"' <<<"$lista" || fallo "GET debería devolver la nota"

docker compose restart api >/dev/null
for i in $(seq 1 30); do
  lista=$(docker compose exec -T web wget -qO- http://api:8080/api/notas 2>/dev/null) && break
  sleep 1
done
grep -q '"texto":"primera nota"' <<<"$lista" || fallo "la nota debería sobrevivir al reinicio"

echo "OK lab 47"
