#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() {
    echo "FALLO lab 06: $*" >&2
    exit 1
}

limpiar() {
    # Solo quita los nombres propios; alpine y busybox se quedan.
    docker rmi dl50-06-miapp:1.0 dl50-06-miapp:latest >/dev/null 2>&1 || true
}
trap limpiar EXIT

id_de() {
    docker image inspect --format '{{.Id}}' "$1"
}

salida=$(docker pull alpine:3)
grep -q 'Digest: sha256:' <<<"$salida" || fallo "docker pull no muestra el digest"
salida=$(docker image ls --digests alpine)
grep -q 'sha256:' <<<"$salida" || fallo "docker image ls --digests no muestra el digest"

DIGEST=$(docker image inspect --format '{{index .RepoDigests 0}}' alpine:3)
[[ "$DIGEST" =~ ^alpine@sha256:[0-9a-f]{64}$ ]] || fallo "digest inesperado: $DIGEST"

docker pull "$DIGEST" >/dev/null
ids=$(docker image inspect --format '{{.Id}}' alpine:3 "$DIGEST")
[[ "$(wc -l <<<"$ids")" -eq 2 && "$(sort -u <<<"$ids" | wc -l)" -eq 1 ]] || fallo "el digest y el tag no son la misma imagen"

# La jerarquía de etiquetas: 3.24.4, 3.24, 3 y latest apuntan a la misma imagen.
# Los números salen de la propia imagen, así que el script no fija ningún parche.
exacta=$(docker run --rm alpine:3 cat /etc/alpine-release)
[[ "$exacta" =~ ^3\.[0-9]+\.[0-9]+$ ]] || fallo "versión de Alpine inesperada: $exacta"
menor=${exacta%.*}
docker pull "alpine:$exacta" >/dev/null
docker pull "alpine:$menor" >/dev/null
salida=$(docker pull alpine)
grep -q 'Using default tag: latest' <<<"$salida" || fallo "sin tag, docker pull debería usar latest"
ids=$(docker image inspect --format '{{.Id}}' "alpine:$exacta" "alpine:$menor" alpine:3 alpine:latest)
[[ "$(wc -l <<<"$ids")" -eq 4 && "$(sort -u <<<"$ids" | wc -l)" -eq 1 ]] || fallo "las etiquetas $exacta, $menor, 3 y latest no coinciden"

docker tag alpine:3 dl50-06-miapp:1.0
docker tag alpine:3 dl50-06-miapp
[[ "$(id_de dl50-06-miapp:1.0)" == "$(id_de alpine:3)" ]] || fallo "miapp:1.0 no apunta a alpine"
[[ "$(id_de dl50-06-miapp:latest)" == "$(id_de alpine:3)" ]] || fallo "miapp sin tag no es miapp:latest"

docker pull busybox:1 >/dev/null
docker tag busybox:1 dl50-06-miapp:latest
[[ "$(id_de dl50-06-miapp:latest)" == "$(id_de busybox:1)" ]] || fallo "latest no se ha movido a busybox"
[[ "$(id_de dl50-06-miapp:1.0)" == "$(id_de alpine:3)" ]] || fallo "miapp:1.0 se ha movido"

salida=$(docker image ls --format 'table {{.Repository}}\t{{.Tag}}\t{{.ID}}' dl50-06-miapp)
grep -q 'latest' <<<"$salida" || fallo "el listado no muestra latest"

echo "OK lab 06"
