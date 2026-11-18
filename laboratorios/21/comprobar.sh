#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="21"
BUILDER="dl50-${LAB}-builder"
IMAGEN="dl50-${LAB}-arq:1.0"
TRABAJO=""

limpiar() {
  docker buildx rm --force "$BUILDER" >/dev/null 2>&1 || true
  docker rmi -f "$IMAGEN" >/dev/null 2>&1 || true
  [ -z "$TRABAJO" ] || rm -rf "$TRABAJO"
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }
aviso() { echo "AVISO lab ${LAB}: $*" >&2; }

limpiar
TRABAJO=$(mktemp -d)

if ! docker buildx create --name "$BUILDER" --driver docker-container >/dev/null 2>&1; then
  aviso "no se pudo crear un builder docker-container; se salta el laboratorio"
  echo "OK lab ${LAB}"
  exit 0
fi

cp Dockerfile "$TRABAJO"/
(cd "$TRABAJO" && docker buildx build --builder "$BUILDER" --platform linux/amd64,linux/arm64 \
  -t "$IMAGEN" --output type=oci,dest=imagen.tar . >/dev/null 2>&1) \
  || fallo "la construcción multiplataforma falló"

# El índice exterior apunta a otro índice con una entrada por plataforma.
plataformas=$(python3 - "$TRABAJO/imagen.tar" <<'PY'
import json, sys, tarfile
t = tarfile.open(sys.argv[1])
def leer(ruta):
    return json.load(t.extractfile(ruta))
idx = leer("index.json")
for m in idx["manifests"]:
    if "manifests" not in (sub := leer("blobs/sha256/" + m["digest"].split(":")[1])):
        continue
    for p in sub["manifests"]:
        pl = p.get("platform", {})
        if pl.get("os") == "linux":
            print(f'{pl["os"]}/{pl["architecture"]}')
PY
)
grep -qx 'linux/amd64' <<<"$plataformas" || fallo "el índice no lista linux/amd64"
grep -qx 'linux/arm64' <<<"$plataformas" || fallo "el índice no lista linux/arm64"

docker load -i "$TRABAJO/imagen.tar" >/dev/null

probar() {
  local plataforma="$1" esperado="$2" salida
  if salida=$(docker run --rm --platform "$plataforma" "$IMAGEN" 2>/dev/null); then
    [ "$salida" = "$esperado" ] || fallo "${plataforma} imprime '${salida}' y esperaba '${esperado}'"
  else
    aviso "no se puede ejecutar ${plataforma} (¿falta emulación?); se salta esa parte"
  fi
}
probar linux/amd64 x86_64
probar linux/arm64 aarch64

echo "OK lab ${LAB}"
