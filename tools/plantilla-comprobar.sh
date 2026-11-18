#!/usr/bin/env bash
# Plantilla de comprobar.sh. Copia a laboratorios/NN/comprobar.sh, cambia LAB
# y sustituye el bloque "COMANDOS DEL LIBRO" por los mismos comandos de la Solución
# (con -d, nombres con prefijo y esperas si hacen falta).
#
# Reglas (ver AGENTS.md):
#  - todo recurso creado lleva el prefijo dl50-NN-
#  - limpiar() borra solo lo propio, aunque el script falle a medias
#  - nunca `docker system prune`; usa nombres o filtros de etiqueta dl50.lab=NN
#  - fallo: mensaje en stderr y estado distinto de cero
#  - éxito: `OK lab NN` y estado 0
set -euo pipefail
cd "$(dirname "$0")"

LAB="00"                       # número del laboratorio, dos dígitos
PREFIJO="dl50-${LAB}"
PUERTO=$((18000 + 10#$LAB * 10))   # lab 04 -> 18040

limpiar() {
  # Idempotente: ignora errores si el recurso no llegó a crearse.
  docker rm -f "${PREFIJO}-web" >/dev/null 2>&1 || true
  # docker compose -p "${PREFIJO}" down -v --remove-orphans >/dev/null 2>&1 || true
  docker network rm "${PREFIJO}-red" >/dev/null 2>&1 || true
  docker volume rm "${PREFIJO}-datos" >/dev/null 2>&1 || true
  docker rmi "${PREFIJO}-app:1.0" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

# assert_eq ESPERADO OBTENIDO [DESCRIPCIÓN]
assert_eq() {
  if [[ "$1" != "$2" ]]; then
    fallo "${3:-comprobación}: esperaba '$1' y obtuve '$2'"
  fi
}

# esperar_http URL [REINTENTOS=30] [ESPERA_S=1]: reintenta hasta que responde 2xx.
esperar_http() {
  local url="$1" intentos="${2:-30}" espera="${3:-1}" i
  for ((i = 0; i < intentos; i++)); do
    if curl -fsS -o /dev/null --max-time 2 "$url" 2>/dev/null; then
      return 0
    fi
    sleep "$espera"
  done
  fallo "no responde ${url} tras ${intentos} intentos"
}

# Por si quedó algo de una ejecución anterior interrumpida.
limpiar

# ---- COMANDOS DEL LIBRO (ejemplo) ----
docker run -d --name "${PREFIJO}-web" -p "127.0.0.1:${PUERTO}:80" nginx:1.30.6-alpine >/dev/null
esperar_http "http://127.0.0.1:${PUERTO}/"
assert_eq "200" "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${PUERTO}/")" "código HTTP"
# ---- FIN ----

echo "OK lab ${LAB}"
