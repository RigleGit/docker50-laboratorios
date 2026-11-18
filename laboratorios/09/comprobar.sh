#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() {
    echo "FALLO lab 09: $*" >&2
    exit 1
}

TMP=$(mktemp -d)
limpiar() {
    docker rm -f dl50-09-base >/dev/null 2>&1 || true
    docker rmi dl50-09-saludo:1.0 dl50-09-plano:1.0 >/dev/null 2>&1 || true
    rm -rf "$TMP"
}
trap limpiar EXIT

docker run -d --name dl50-09-base alpine:3.24.4 sleep 300 >/dev/null
docker exec dl50-09-base sh -c 'echo "hola desde un commit" > /saludo.txt'
docker commit --change 'CMD ["cat", "/saludo.txt"]' dl50-09-base dl50-09-saludo:1.0 >/dev/null

# save y load: la imagen viaja con sus capas y su configuración.
docker save -o "$TMP/saludo-save.tar" dl50-09-saludo:1.0
contenido=$(tar tf "$TMP/saludo-save.tar")
grep -qx 'manifest.json' <<<"$contenido" || fallo "el tar de save no tiene manifest.json"
docker rmi dl50-09-saludo:1.0 >/dev/null
if docker image inspect dl50-09-saludo:1.0 >/dev/null 2>&1; then
    fallo "la imagen debería haber desaparecido antes del load"
fi
salida=$(docker load -i "$TMP/saludo-save.tar")
grep -q 'Loaded image: dl50-09-saludo:1.0' <<<"$salida" || fallo "docker load no recupera la imagen"
[[ "$(docker run --rm dl50-09-saludo:1.0)" == "hola desde un commit" ]] || fallo "la imagen cargada no funciona"
[[ "$(docker image inspect --format '{{len .RootFS.Layers}}' dl50-09-saludo:1.0)" == 2 ]] || fallo "tras load debería haber 2 capas"

# export e import: solo el sistema de archivos, en una capa y sin configuración.
docker export -o "$TMP/saludo-export.tar" dl50-09-base
contenido=$(tar tf "$TMP/saludo-export.tar")
grep -qx 'saludo.txt' <<<"$contenido" || fallo "el tar de export no contiene saludo.txt"
if grep -qx 'manifest.json' <<<"$contenido"; then
    fallo "el tar de export no debería tener manifest.json"
fi
docker import "$TMP/saludo-export.tar" dl50-09-plano:1.0 >/dev/null
[[ "$(docker image inspect --format '{{len .RootFS.Layers}}' dl50-09-plano:1.0)" == 1 ]] || fallo "tras import debería haber 1 capa"
[[ "$(docker image inspect --format '{{json .Config.Cmd}}' dl50-09-plano:1.0)" == null ]] || fallo "la imagen importada no debería tener CMD"
if docker run --rm dl50-09-plano:1.0 >/dev/null 2>&1; then
    fallo "sin comando, la imagen importada no debería arrancar"
fi
[[ "$(docker run --rm dl50-09-plano:1.0 cat /saludo.txt)" == "hola desde un commit" ]] || fallo "el archivo no está en la imagen importada"

echo "OK lab 09"
