#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="43"
PREFIJO="dl50-${LAB}"
PUERTO=$((18000 + 10#$LAB * 10))
REGISTRO="localhost:${PUERTO}"
# El libro publica alpine:3.24.4; aquí el repositorio lleva el prefijo para poder limpiarlo.
REPO="${PREFIJO}-alpine"

limpiar() {
  docker rm -f "${PREFIJO}-registro" >/dev/null 2>&1 || true
  docker rmi -f "${REGISTRO}/${REPO}:3.24.4" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar

# ---- COMANDOS DEL LIBRO ----
docker run -d --name "${PREFIJO}-registro" -p "${PUERTO}:5000" registry:3.1.2 >/dev/null

for ((i = 0; i < 30; i++)); do
  curl -fsS -o /dev/null --max-time 2 "http://${REGISTRO}/v2/" 2>/dev/null && break
  sleep 1
done
curl -fsS -o /dev/null --max-time 2 "http://${REGISTRO}/v2/" || fallo "el registro no responde"

docker tag alpine:3.24.4 "${REGISTRO}/${REPO}:3.24.4"
docker push "${REGISTRO}/${REPO}:3.24.4" >/dev/null 2>&1 || fallo "push falló"

catalogo=$(curl -fsS "http://${REGISTRO}/v2/_catalog")
grep -q "${REPO}" <<<"$catalogo" || fallo "el catálogo no lista ${REPO}: $catalogo"

etiquetas=$(curl -fsS "http://${REGISTRO}/v2/${REPO}/tags/list")
grep -q '"3.24.4"' <<<"$etiquetas" || fallo "tags/list no contiene 3.24.4: $etiquetas"

# Borra la copia local y vuelve a bajarla desde el registro.
docker rmi "${REGISTRO}/${REPO}:3.24.4" >/dev/null
locales=$(docker image ls "${REGISTRO}/${REPO}" --format '{{.Repository}}:{{.Tag}}')
[ -z "$locales" ] || fallo "la imagen sigue en local: $locales"
docker pull "${REGISTRO}/${REPO}:3.24.4" >/dev/null || fallo "pull falló"
salida=$(docker run --rm "${REGISTRO}/${REPO}:3.24.4" echo hola)
[ "$salida" = "hola" ] || fallo "la imagen bajada no ejecuta: $salida"
# ---- FIN ----

echo "OK lab ${LAB}"
