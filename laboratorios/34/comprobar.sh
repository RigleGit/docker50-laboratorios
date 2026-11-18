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
PUERTO_SCRIPT=18341

config="$(docker compose -p "${PROYECTO}" config)"
grep -q 'SALUDO: Hola desde .env' <<<"${config}" || fallo "config no usa SALUDO de .env"
grep -q 'published: "8081"' <<<"${config}" || fallo "config no usa PUERTO de .env"

# El entorno del shell gana al .env.
config="$(SALUDO=Buenas PUERTO=8082 docker compose -p "${PROYECTO}" config)"
grep -q 'SALUDO: Buenas' <<<"${config}" || fallo "el shell debería ganar en SALUDO"
grep -q 'published: "8082"' <<<"${config}" || fallo "el shell debería ganar en PUERTO"

# Sin .env: puerto por defecto y SALUDO obligatorio.
mv .env .env.bak
if salida="$(docker compose -p "${PROYECTO}" config 2>&1)"; then
  fallo "sin SALUDO config debería fallar"
fi
grep -q 'falta SALUDO' <<<"${salida}" || fallo "mensaje personalizado ausente: ${salida}"
config="$(SALUDO=Hola docker compose -p "${PROYECTO}" config)"
grep -q 'published: "8080"' <<<"${config}" || fallo "el puerto por defecto debería ser 8080"
mv .env.bak .env

# Arranque real con .env.
PUERTO="${PUERTO_SCRIPT}" docker compose -p "${PROYECTO}" up -d >/dev/null 2>&1
for ((i = 0; i < 30; i++)); do
  cuerpo="$(curl -fsS --max-time 2 http://127.0.0.1:${PUERTO_SCRIPT}/ 2>/dev/null || true)"
  [ -n "${cuerpo}" ] && break
  sleep 1
done
[ "${cuerpo}" = "Hola desde .env" ] || fallo "respuesta inesperada: '${cuerpo}'"

echo "OK lab ${LAB}"
