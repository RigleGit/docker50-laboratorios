#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="33"
PROYECTO="dl50-${LAB}"

limpiar() {
  docker compose -p "${PROYECTO}" down -v --rmi local --remove-orphans >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar

# Con service_healthy: el cliente espera a db y termina con 1.
salida="$(docker compose -p "${PROYECTO}" up --attach cliente --exit-code-from cliente 2>&1)" \
  || fallo "con service_healthy el cliente debería terminar con estado 0: ${salida}"
grep -q '^cliente-1  | 1$' <<<"${salida}" || fallo "el cliente no imprimió 1: ${salida}"
grep -q 'dl50-33-db-1 Healthy' <<<"${salida}" || fallo "no se esperó a que db estuviera healthy"
docker compose -p "${PROYECTO}" down -v >/dev/null 2>&1

# Con depends_on simple: el cliente arranca en cuanto db existe y falla.
if salida="$(docker compose -p "${PROYECTO}" -f compose.sin-espera.yaml up --attach cliente --exit-code-from cliente 2>&1)"; then
  fallo "sin condición el cliente debería fallar"
fi
grep -q 'Connection refused' <<<"${salida}" || fallo "esperaba 'Connection refused': ${salida}"

echo "OK lab ${LAB}"
