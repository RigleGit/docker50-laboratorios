#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="44"
PREFIJO="dl50-${LAB}"
PUERTO=$((18000 + 10#$LAB * 10))
REGISTRO="localhost:${PUERTO}"
REPO="${REGISTRO}/${PREFIJO}-app"

limpiar() {
  docker rm -f "${PREFIJO}-registro" >/dev/null 2>&1 || true
  local etiqueta
  for etiqueta in 1.4.2 1.4.3 1.4 1 latest; do
    docker rmi -f "${REPO}:${etiqueta}" >/dev/null 2>&1 || true
  done
  [ -z "${DIGEST_VIEJO:-}" ] || docker rmi -f "${REPO}@${DIGEST_VIEJO}" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

digest() { docker buildx imagetools inspect "${REPO}:$1" --format '{{.Manifest.Digest}}'; }

DIGEST_VIEJO=""
limpiar

docker run -d --name "${PREFIJO}-registro" -p "${PUERTO}:5000" registry:3.1.2 >/dev/null
for ((i = 0; i < 30; i++)); do
  curl -fsS -o /dev/null --max-time 2 "http://${REGISTRO}/v2/" 2>/dev/null && break
  sleep 1
done
curl -fsS -o /dev/null --max-time 2 "http://${REGISTRO}/v2/" || fallo "el registro no responde"

# ---- COMANDOS DEL LIBRO ----
docker build -q --build-arg VERSION=1.4.2 -t "${REPO}:1.4.2" . >/dev/null
for etiqueta in 1.4 1 latest; do
  docker tag "${REPO}:1.4.2" "${REPO}:${etiqueta}"
done
for etiqueta in 1.4.2 1.4 1 latest; do
  docker push "${REPO}:${etiqueta}" >/dev/null 2>&1 || fallo "push de ${etiqueta} falló"
done

DIGEST_VIEJO=$(digest 1.4.2)
for etiqueta in 1.4 1 latest; do
  actual=$(digest "$etiqueta")
  [ "$actual" = "$DIGEST_VIEJO" ] || fallo "${etiqueta} debería tener el digest de 1.4.2"
done

# Publica 1.4.3 y mueve 1.4, 1 y latest.
docker build -q --build-arg VERSION=1.4.3 -t "${REPO}:1.4.3" . >/dev/null
for etiqueta in 1.4 1 latest; do
  docker tag "${REPO}:1.4.3" "${REPO}:${etiqueta}"
done
for etiqueta in 1.4.3 1.4 1 latest; do
  docker push "${REPO}:${etiqueta}" >/dev/null 2>&1 || fallo "push de ${etiqueta} falló"
done

DIGEST_NUEVO=$(digest 1.4.3)
[ "$DIGEST_NUEVO" != "$DIGEST_VIEJO" ] || fallo "1.4.3 debería tener otro digest"
[ "$(digest 1.4.2)" = "$DIGEST_VIEJO" ] || fallo "1.4.2 cambió de digest"
for etiqueta in 1.4 1 latest; do
  [ "$(digest "$etiqueta")" = "$DIGEST_NUEVO" ] || fallo "${etiqueta} debería apuntar a 1.4.3"
done

# Pull por digest: borra la etiqueta local y baja la versión antigua por su digest.
docker rmi "${REPO}:1.4.2" >/dev/null
docker pull "${REPO}@${DIGEST_VIEJO}" >/dev/null || fallo "pull por digest falló"
salida=$(docker run --rm "${REPO}@${DIGEST_VIEJO}")
[ "$salida" = "1.4.2" ] || fallo "el digest antiguo debería ejecutar 1.4.2 y dio: $salida"
salida=$(docker run --rm "${REPO}:1.4")
[ "$salida" = "1.4.3" ] || fallo "1.4 debería ejecutar 1.4.3 y dio: $salida"
# ---- FIN ----

echo "OK lab ${LAB}"
