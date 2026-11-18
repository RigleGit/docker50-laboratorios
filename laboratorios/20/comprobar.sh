#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="20"
IMAGEN="dl50-${LAB}-salud:1.0"
CONTENEDOR="dl50-${LAB}-web"

limpiar() {
  docker rm -f "$CONTENEDOR" >/dev/null 2>&1 || true
  docker rmi -f "$IMAGEN" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

estado() { docker inspect --format '{{.State.Health.Status}}' "$CONTENEDOR"; }

# esperar_estado ESPERADO [REINTENTOS=30]: consulta cada segundo hasta que el estado coincide.
esperar_estado() {
  local esperado="$1" intentos="${2:-30}" i
  for ((i = 0; i < intentos; i++)); do
    [ "$(estado)" = "$esperado" ] && return 0
    sleep 1
  done
  fallo "el estado no llegó a ${esperado} (es $(estado))"
}

limpiar

docker build -q --label "dl50.lab=${LAB}" -t "$IMAGEN" . >/dev/null
docker run -d --name "$CONTENEDOR" "$IMAGEN" >/dev/null

# Nada más arrancar todavía no ha pasado ninguna comprobación.
[ "$(estado)" = "starting" ] || fallo "al arrancar el estado debería ser starting (es $(estado))"
esperar_estado healthy
ps=$(docker ps --filter "name=^${CONTENEDOR}$" --format '{{.Status}}')
grep -q '(healthy)' <<<"$ps" || fallo "docker ps debería mostrar (healthy): ${ps}"

docker exec "$CONTENEDOR" rm /usr/share/nginx/html/index.html
esperar_estado unhealthy
ps=$(docker ps --filter "name=^${CONTENEDOR}$" --format '{{.Status}}')
grep -q '(unhealthy)' <<<"$ps" || fallo "docker ps debería mostrar (unhealthy): ${ps}"

echo "OK lab ${LAB}"
