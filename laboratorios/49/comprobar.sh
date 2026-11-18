#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

export COMPOSE_PROJECT_NAME=dl50-49
fallo() { echo "FALLO lab 49: $*" >&2; exit 1; }

extra=""
limpiar() {
  docker compose down -v --rmi local --remove-orphans >/dev/null 2>&1 || true
  rm -f copia.sql "$extra"
}
trap limpiar EXIT
limpiar

filas() {
  docker compose exec -T db psql -U notas -d notas -Atc 'SELECT count(*) FROM notas'
}

# El libro publica en el 8080; aquí se publica en el 18490 con un override temporal, sin tocar compose.yaml.
cfg=$(docker compose config)
grep -q 'published: "8080"' <<<"$cfg" || fallo "compose.yaml debería publicar el 8080"
extra=$(mktemp)
printf 'services:\n  proxy:\n    ports: !override\n      - "18490:80"\n' > "$extra"
export COMPOSE_FILE="compose.yaml:$extra"

docker compose up -d --build --wait >/dev/null

[ "$(filas)" = "3" ] || fallo "tras el primer arranque debería haber 3 filas"

for i in $(seq 1 30); do
  curl -fsS -o /dev/null --max-time 2 http://127.0.0.1:18490/ && break
  sleep 1
done
curl -fsS -X POST -H 'Content-Type: application/json' \
  -d '{"texto":"cuarta"}' http://127.0.0.1:18490/api/notas >/dev/null
curl -fsS -X POST -H 'Content-Type: application/json' \
  -d '{"texto":"quinta"}' http://127.0.0.1:18490/api/notas >/dev/null
[ "$(filas)" = "5" ] || fallo "debería haber 5 filas"

docker compose exec -T db pg_dump -U notas -d notas --clean --if-exists > copia.sql
[ -s copia.sql ] || fallo "copia.sql no debería estar vacío"
grep -q 'CREATE TABLE public.notas' copia.sql || fallo "la copia debería contener CREATE TABLE"

# Los scripts de initdb solo corren con el volumen vacío
docker compose exec -T db psql -U notas -d notas -c 'DELETE FROM notas' >/dev/null
docker compose restart db >/dev/null
for i in $(seq 1 30); do
  n=$(filas 2>/dev/null) && break
  sleep 1
done
[ "$n" = "0" ] || fallo "un reinicio no debería volver a cargar los datos iniciales"

# Volumen nuevo: initdb vuelve a correr y la copia lo deja en 5
docker compose down -v >/dev/null
docker compose up -d --wait db >/dev/null
[ "$(filas)" = "3" ] || fallo "el volumen nuevo debería arrancar con los datos iniciales"
docker compose exec -T db psql -U notas -d notas -q < copia.sql >/dev/null
[ "$(filas)" = "5" ] || fallo "tras restaurar debería haber 5 filas"
textos=$(docker compose exec -T db psql -U notas -d notas -Atc 'SELECT texto FROM notas ORDER BY id')
grep -qx 'quinta' <<<"$textos" || fallo "debería estar la nota quinta"

echo "OK lab 49"
