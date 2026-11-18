#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="36"
PROYECTO="dl50-${LAB}"
PUERTO=18360
PUBLICA="$(mktemp)"
dc() { docker compose -p "${PROYECTO}" "$@"; }
# Arranque real con el puerto del script, sin tocar los archivos del lector.
dp() { dc -f compose.yaml -f compose.override.yaml -f "${PUBLICA}" "$@"; }

limpiar() {
  rm -f "${PUBLICA}"
  dc --profile debug down -v --remove-orphans >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar
printf 'services:\n  web:\n    ports: !override\n      - "%s:80"\n' "${PUERTO}" > "${PUBLICA}"

# El override cambia el puerto; con -f explícito no se aplica.
config="$(dc config)"
grep -q 'published: "8080"' <<<"${config}" || fallo "config debería mostrar 8080"
if grep -q '8081' <<<"${config}"; then fallo "el override debería sustituir el puerto base"; fi
config="$(dc -f compose.yaml config)"
grep -q 'published: "8081"' <<<"${config}" || fallo "con -f compose.yaml debería verse 8081"
config="$(dc -f compose.yaml -f compose.override.yaml config)"
grep -q 'published: "8080"' <<<"${config}" || fallo "con ambos -f debería verse 8080"

# Sin perfil solo web.
dp up -d >/dev/null 2>&1
[ "$(dp ps --services)" = "web" ] || fallo "sin perfil solo debería existir web"
for ((i = 0; i < 30; i++)); do
  curl -fsS -o /dev/null --max-time 2 http://127.0.0.1:${PUERTO}/ 2>/dev/null && break
  sleep 1
done
curl -fsS -o /dev/null http://127.0.0.1:${PUERTO}/ || fallo "web no responde en ${PUERTO}"

# Con perfil, también debug.
dp --profile debug up -d >/dev/null 2>&1
[ "$(dp ps --services | sort | tr '\n' ' ')" = "debug web " ] || fallo "con el perfil debería haber debug y web"
dp --profile debug exec -T debug wget -qO- http://web >/dev/null || fallo "debug no alcanza a web"

echo "OK lab ${LAB}"
