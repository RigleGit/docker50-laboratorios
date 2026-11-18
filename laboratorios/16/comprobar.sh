#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

IMAGEN=dl50-16-sinroot:1.0

limpiar() {
  docker rmi -f "$IMAGEN" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "$*" >&2; exit 1; }

docker build -q -t "$IMAGEN" . >/dev/null

salida=$(docker run --rm "$IMAGEN")
grep -q '^Usuario: app (uid [0-9]*)$' <<<"$salida" || fallo "El contenedor debería ejecutarse como app"
grep -qx 'Directorio: /app' <<<"$salida" || fallo "El directorio de trabajo debería ser /app"
grep -qx 'No puedo escribir en /etc' <<<"$salida" || fallo "app no debería poder escribir en /etc"

salida=$(docker run --rm --user root "$IMAGEN")
grep -qx 'Usuario: root (uid 0)' <<<"$salida" || fallo "--user root debería ejecutar como root"
grep -qx 'He podido escribir en /etc' <<<"$salida" || fallo "root debería poder escribir en /etc"

[ "$(docker inspect -f '{{.Config.User}} {{.Config.WorkingDir}}' "$IMAGEN")" = "app /app" ] \
  || fallo "inspect debería mostrar el usuario y el directorio de trabajo"

[ "$(docker inspect -f '{{index .Config.Labels "dl50.lab"}}' "$IMAGEN")" = "16" ] \
  || fallo "La etiqueta dl50.lab debería valer 16"

filtradas=$(docker images --filter label=dl50.lab=16 --format '{{.Repository}}:{{.Tag}}')
grep -qx "$IMAGEN" <<<"$filtradas" \
  || fallo "El filtro por etiqueta debería encontrar la imagen"

listado=$(docker run --rm "$IMAGEN" ls -l hola.sh)
[ "$(awk '{print $3}' <<<"$listado")" = "app" ] \
  || fallo "hola.sh debería pertenecer a app"

echo "OK lab 16"
