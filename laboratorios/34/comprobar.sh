#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="34"
PROYECTO="dl50-${LAB}"

limpiar() {
  [ -f .env.bak ] && mv .env.bak .env
  docker compose -p "${PROYECTO}" down -v --remove-orphans >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar
unset PUERTO SALUDO

config="$(docker compose -p "${PROYECTO}" config)"
grep -q 'SALUDO: Hola desde .env' <<<"${config}" || fallo "config no usa SALUDO de .env"
grep -q 'published: "18341"' <<<"${config}" || fallo "config no usa PUERTO de .env"

# El entorno del shell gana al .env.
config="$(SALUDO=Buenas PUERTO=18342 docker compose -p "${PROYECTO}" config)"
grep -q 'SALUDO: Buenas' <<<"${config}" || fallo "el shell debería ganar en SALUDO"
grep -q 'published: "18342"' <<<"${config}" || fallo "el shell debería ganar en PUERTO"

# Sin .env: puerto por defecto y SALUDO obligatorio.
mv .env .env.bak
if salida="$(docker compose -p "${PROYECTO}" config 2>&1)"; then
  fallo "sin SALUDO config debería fallar"
fi
grep -q 'falta SALUDO' <<<"${salida}" || fallo "mensaje personalizado ausente: ${salida}"
config="$(SALUDO=Hola docker compose -p "${PROYECTO}" config)"
grep -q 'published: "18340"' <<<"${config}" || fallo "el puerto por defecto debería ser 18340"
mv .env.bak .env

# Arranque real con .env.
docker compose -p "${PROYECTO}" up -d >/dev/null 2>&1
for ((i = 0; i < 30; i++)); do
  cuerpo="$(curl -fsS --max-time 2 http://127.0.0.1:18341/ 2>/dev/null || true)"
  [ -n "${cuerpo}" ] && break
  sleep 1
done
[ "${cuerpo}" = "Hola desde .env" ] || fallo "respuesta inesperada: '${cuerpo}'"

echo "OK lab ${LAB}"
