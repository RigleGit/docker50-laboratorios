#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="19"
IMAGEN="dl50-${LAB}-pip:1.0"
TRABAJO=$(mktemp -d)

limpiar() {
  docker rmi -f "$IMAGEN" >/dev/null 2>&1 || true
  rm -rf "$TRABAJO"
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

# Se trabaja sobre una copia para no tocar requirements.txt del laboratorio.
cp Dockerfile requirements.txt app.py "$TRABAJO"/
cd "$TRABAJO"

# Un comentario distinto en cada ejecución evita que la capa salga de una build anterior.
echo "# ejecución $RANDOM$RANDOM" >>requirements.txt

docker build -q --label "dl50.lab=${LAB}" -t "$IMAGEN" . >/dev/null
salida=$(docker run --rm "$IMAGEN")
grep -qx 'requests 2.32.5' <<<"$salida" || fallo "requests debería estar instalado"
grep -qx 'six no instalado' <<<"$salida" || fallo "six aún no debería estar instalado"

echo "six==1.17.0" >>requirements.txt
docker build --progress=plain --label "dl50.lab=${LAB}" -t "$IMAGEN" . >build2.txt 2>&1
grep -q 'Using cached requests-2.32.5' build2.txt || fallo "la segunda build debería usar la caché de pip para requests"

salida=$(docker run --rm "$IMAGEN")
grep -qx 'requests 2.32.5' <<<"$salida" || fallo "requests debería seguir instalado"
grep -qx 'six 1.17.0' <<<"$salida" || fallo "six debería estar instalado"

if docker run --rm --user root --entrypoint sh "$IMAGEN" -c 'test -e /root/.cache/pip'; then
  fallo "la caché de pip no debería estar dentro de la imagen"
fi

echo "OK lab ${LAB}"
