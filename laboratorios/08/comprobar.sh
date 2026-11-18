#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() {
    echo "FALLO lab 08: $*" >&2
    exit 1
}

limpiar() {
    docker rm -f dl50-08-base >/dev/null 2>&1 || true
    docker rmi dl50-08-saludo:1.0 >/dev/null 2>&1 || true
}
trap limpiar EXIT

docker run -d --name dl50-08-base alpine:3.24.4 sleep 300 >/dev/null
docker exec dl50-08-base sh -c 'echo "hola desde un commit" > /saludo.txt'
docker exec dl50-08-base sh -c 'mkdir /datos && echo 42 > /datos/respuesta.txt'

cambios=$(docker diff dl50-08-base)
grep -qx 'A /saludo.txt' <<<"$cambios" || fallo "docker diff no muestra /saludo.txt"
grep -qx 'A /datos/respuesta.txt' <<<"$cambios" || fallo "docker diff no muestra /datos/respuesta.txt"

docker commit -m "añade saludo y respuesta" \
    --change 'CMD ["cat", "/saludo.txt", "/datos/respuesta.txt"]' \
    dl50-08-base dl50-08-saludo:1.0 >/dev/null

salida=$(docker run --rm dl50-08-saludo:1.0)
[[ "$salida" == $'hola desde un commit\n42' ]] || fallo "salida inesperada: $salida"

historia=$(docker history dl50-08-saludo:1.0)
grep -q 'sleep 300' <<<"$historia" || fallo "la historia debería mostrar solo sleep 300"
grep -q 'añade saludo y respuesta' <<<"$historia" || fallo "falta el mensaje del commit"
if grep -qE 'echo|mkdir' <<<"$historia"; then
    fallo "la historia no debería recoger los comandos de docker exec"
fi

echo "OK lab 08"
