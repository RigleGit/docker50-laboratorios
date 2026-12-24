#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="32"
PROYECTO="dl50-${LAB}"
export COMPOSE_PROJECT_NAME="${PROYECTO}"
PUERTO=18320
PUBLICA="$(mktemp)"
dc() { docker compose -p "${PROYECTO}" -f compose.yaml -f "${PUBLICA}" "$@"; }

limpiar() {
  # dc necesita el archivo temporal: se borra después de limpiar.
  dc down -v --rmi local --remove-orphans >/dev/null 2>&1 || true
  rm -f "${PUBLICA}"
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

esperar_http() {
  local url="$1" i
  for ((i = 0; i < 40; i++)); do
    curl -fsS -o /dev/null --max-time 2 "$url" 2>/dev/null && return 0
    sleep 1
  done
  fallo "no responde ${url}"
}

limpiar
printf 'services:\n  web:\n    ports: !override\n      - "%s:5000"\n' "${PUERTO}" > "${PUBLICA}"

dc up -d --build >/dev/null 2>&1

# La primera petición puede llegar antes de que redis acepte conexiones;
# espera a que el contador responda y reinícialo a cero.
for ((i = 0; i < 40; i++)); do
  curl -fsS -o /dev/null --max-time 2 "http://127.0.0.1:${PUERTO}/" 2>/dev/null && break
  sleep 1
done
dc exec -T redis redis-cli del visitas >/dev/null

[ "$(dc ps --status running --services | sort | tr '\n' ' ')" = "redis web " ] \
  || fallo "deberían estar en marcha redis y web"

for n in 1 2 3; do
  [ "$(curl -fsS "http://127.0.0.1:${PUERTO}/")" = "Visitas: $n" ] || fallo "la petición $n debería devolver Visitas: $n"
done

registro="$(dc logs web 2>&1)"
grep -q 'GET / HTTP/1.1" 200' <<<"${registro}" || fallo "logs web sin las peticiones"

dc down >/dev/null 2>&1
[ -z "$(docker ps -aq --filter "label=com.docker.compose.project=${PROYECTO}")" ] || fallo "quedan contenedores"
[ -z "$(docker network ls -q --filter "label=com.docker.compose.project=${PROYECTO}")" ] || fallo "queda la red"

echo "OK lab ${LAB}"
