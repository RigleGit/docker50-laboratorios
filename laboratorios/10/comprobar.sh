#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() {
    echo "FALLO lab 10: $*" >&2
    exit 1
}

limpiar() {
    docker rm -f dl50-10-base dl50-10-usa >/dev/null 2>&1 || true
    docker rmi dl50-10-relleno:1.0 >/dev/null 2>&1 || true
    # Imágenes sin nombre con nuestra etiqueta, si hubiera quedado alguna.
    docker image prune -f --filter label=dl50.lab=10 >/dev/null 2>&1 || true
}
trap limpiar EXIT

salida=$(docker system df)
grep -q '^Images' <<<"$salida" || fallo "docker system df no muestra Images"

docker run -d --label dl50.lab=10 --name dl50-10-base alpine:3.24.4 sleep 300 >/dev/null
docker exec dl50-10-base sh -c 'head -c 20000000 /dev/zero > /relleno'
docker commit --change 'LABEL dl50.lab=10' dl50-10-base dl50-10-relleno:1.0 >/dev/null
docker exec dl50-10-base sh -c 'head -c 10000000 /dev/zero > /extra'
docker commit --change 'LABEL dl50.lab=10' dl50-10-base dl50-10-relleno:1.0 >/dev/null

todas=$(docker image ls --all --filter label=dl50.lab=10 --format '{{.Repository}}:{{.Tag}}' | sort)
[[ "$todas" == $'<none>:<none>\ndl50-10-relleno:1.0' ]] || fallo "imágenes inesperadas con la etiqueta: $todas"
sin_nombre=$(docker image ls --filter dangling=true --filter label=dl50.lab=10 --format '{{.ID}}')
[[ -n "$sin_nombre" ]] || fallo "el primer commit debería haber quedado sin nombre"

# 1. Solo las imágenes sin nombre (dangling) con nuestra etiqueta.
docker image prune -f --filter label=dl50.lab=10 >/dev/null
sin_nombre=$(docker image ls --filter dangling=true --filter label=dl50.lab=10 --format '{{.ID}}')
[[ -z "$sin_nombre" ]] || fallo "image prune no ha borrado la imagen sin nombre"
etiquetadas=$(docker image ls --filter label=dl50.lab=10 --format '{{.Repository}}:{{.Tag}}')
[[ "$etiquetadas" == "dl50-10-relleno:1.0" ]] || fallo "image prune debería dejar solo relleno:1.0, hay: $etiquetadas"

# 2. Con -a, una imagen usada por un contenedor (aunque esté parado) no se borra.
docker run --name dl50-10-usa --label dl50.lab=10 dl50-10-relleno:1.0 true
docker image prune -a -f --filter label=dl50.lab=10 >/dev/null
docker image inspect dl50-10-relleno:1.0 >/dev/null 2>&1 || fallo "image prune -a ha borrado una imagen en uso"

# 3. Los contenedores parados con la etiqueta se borran; el que corre, no.
docker container prune -f --filter label=dl50.lab=10 >/dev/null
if docker container inspect dl50-10-usa >/dev/null 2>&1; then
    fallo "container prune no ha borrado el contenedor parado"
fi
[[ "$(docker container inspect --format '{{.State.Running}}' dl50-10-base)" == true ]] || fallo "container prune ha tocado el contenedor en marcha"

# 4. Ahora nadie usa relleno:1.0.
docker image prune -a -f --filter label=dl50.lab=10 >/dev/null
if docker image inspect dl50-10-relleno:1.0 >/dev/null 2>&1; then
    fallo "image prune -a debería haber borrado relleno:1.0"
fi
docker image inspect alpine:3.24.4 >/dev/null || fallo "alpine no debería haberse borrado"

echo "OK lab 10"
