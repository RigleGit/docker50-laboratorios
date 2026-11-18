#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="36"
PROYECTO="dl50-${LAB}"
dc() { docker compose -p "${PROYECTO}" "$@"; }

limpiar() {
  dc --profile debug down -v --remove-orphans >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar

# El override cambia el puerto; con -f explícito no se aplica.
config="$(dc config)"
grep -q 'published: "18360"' <<<"${config}" || fallo "config debería mostrar 18360"
if grep -q '18361' <<<"${config}"; then fallo "el override debería sustituir el puerto base"; fi
config="$(dc -f compose.yaml config)"
grep -q 'published: "18361"' <<<"${config}" || fallo "con -f compose.yaml debería verse 18361"
config="$(dc -f compose.yaml -f compose.override.yaml config)"
grep -q 'published: "18360"' <<<"${config}" || fallo "con ambos -f debería verse 18360"

# Sin perfil solo web.
dc up -d >/dev/null 2>&1
[ "$(dc ps --services)" = "web" ] || fallo "sin perfil solo debería existir web"
for ((i = 0; i < 30; i++)); do
  curl -fsS -o /dev/null --max-time 2 http://127.0.0.1:18360/ 2>/dev/null && break
  sleep 1
done
curl -fsS -o /dev/null http://127.0.0.1:18360/ || fallo "web no responde en 18360"

# Con perfil, también debug.
dc --profile debug up -d >/dev/null 2>&1
[ "$(dc ps --services | sort | tr '\n' ' ')" = "debug web " ] || fallo "con el perfil debería haber debug y web"
dc --profile debug exec -T debug wget -qO- http://web >/dev/null || fallo "debug no alcanza a web"

echo "OK lab ${LAB}"
