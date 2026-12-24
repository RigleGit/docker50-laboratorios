#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

fallo() {
    echo "FALLO lab 07: $*" >&2
    exit 1
}

# Solo lee imágenes: no crea nada, no hay nada que limpiar.
docker pull alpine:3 >/dev/null
docker pull nginx:1-alpine >/dev/null

historia=$(docker history alpine:3)
grep -q 'alpine-minirootfs' <<<"$historia" || fallo "docker history de alpine no muestra el rootfs"
historia=$(docker history nginx:1-alpine)
grep -q 'NGINX_VERSION=' <<<"$historia" || fallo "docker history de nginx no muestra NGINX_VERSION"

cuentas=$(docker image inspect --format '{{len .RootFS.Layers}}' alpine:3 nginx:1-alpine)
n_alpine=$(sed -n 1p <<<"$cuentas")
n_nginx=$(sed -n 2p <<<"$cuentas")
[[ "$n_alpine" == 1 ]] || fallo "alpine debería tener 1 capa y tiene $n_alpine"
(( n_nginx > n_alpine )) || fallo "nginx debería tener más capas que alpine"

# Cada fila de docker history con tamaño distinto de 0B es una capa.
con_tamano=$(docker history --format '{{.Size}}' nginx:1-alpine | grep -vcx '0B' || true)
[[ "$con_tamano" == "$n_nginx" ]] || fallo "filas con tamaño ($con_tamano) y capas ($n_nginx) no coinciden"

# Cuando sale una Alpine nueva, alpine:3 avanza antes que nginx y durante un tiempo
# no comparten capa. Se compara con la Alpine exacta sobre la que está hecha nginx.
base=$(docker run --rm --entrypoint cat nginx:1-alpine /etc/alpine-release)
[[ "$base" =~ ^3\.[0-9]+\.[0-9]+$ ]] || fallo "versión de Alpine inesperada en nginx: $base"
docker pull "alpine:$base" >/dev/null
capas_alpine=$(docker image inspect --format '{{range .RootFS.Layers}}{{println .}}{{end}}' "alpine:$base")
capas_nginx=$(docker image inspect --format '{{range .RootFS.Layers}}{{println .}}{{end}}' nginx:1-alpine)
capa_alpine=$(sed -n 1p <<<"$capas_alpine")
[[ "$capa_alpine" == sha256:* ]] || fallo "capa con formato inesperado: $capa_alpine"
[[ "$(sed -n 1p <<<"$capas_nginx")" == "$capa_alpine" ]] || fallo "alpine y nginx no comparten la primera capa"
grep -qxF "$capa_alpine" <<<"$capas_nginx" || fallo "la capa de alpine no aparece en la lista de nginx"

echo "OK lab 07"
