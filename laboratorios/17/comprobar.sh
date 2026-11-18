#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="17"
IMAGEN="dl50-${LAB}-multi:1.0"
CONTENEDOR="dl50-${LAB}-web"
PUERTO=$((18000 + 10#$LAB * 10))

limpiar() {
  docker rm -f "$CONTENEDOR" >/dev/null 2>&1 || true
  docker rmi -f "$IMAGEN" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar

docker build -q --label "dl50.lab=${LAB}" -t "$IMAGEN" . >/dev/null
docker run -d --name "$CONTENEDOR" -p "127.0.0.1:${PUERTO}:8080" "$IMAGEN" >/dev/null

respuesta=""
for ((i = 0; i < 30; i++)); do
  if respuesta=$(curl -fsS --max-time 2 "http://127.0.0.1:${PUERTO}/" 2>/dev/null); then
    break
  fi
  sleep 1
done
[ "$respuesta" = "Hola desde Go" ] || fallo "respuesta inesperada: '${respuesta}'"

tam=$(docker image inspect --format '{{.Size}}' "$IMAGEN")
[ "$tam" -lt 20000000 ] || fallo "la imagen pesa ${tam} bytes, esperaba menos de 20 MB"

if docker run --rm --entrypoint go "$IMAGEN" version >/dev/null 2>&1; then
  fallo "la imagen final no debería contener el compilador"
fi

usuario=$(docker inspect --format '{{.Config.User}}' "$IMAGEN")
case "$usuario" in
  nonroot | 65532 | 65532:65532) ;;
  *) fallo "usuario inesperado: '${usuario}'" ;;
esac

echo "OK lab ${LAB}"
