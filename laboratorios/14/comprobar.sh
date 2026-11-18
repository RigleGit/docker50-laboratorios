#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

IMAGENES=(dl50-14-app:1.0 dl50-14-app:2.0)

limpiar() {
  docker rmi -f "${IMAGENES[@]}" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "$*" >&2; exit 1; }

docker build -q -t dl50-14-app:1.0 . >/dev/null
docker build -q --build-arg VERSION=2.0 -t dl50-14-app:2.0 . >/dev/null

# Sin --build-arg, ARG usa su valor por defecto.
[ "$(docker run --rm dl50-14-app:1.0 | head -n1)" = "Hola, versión 1.0" ] \
  || fallo "La imagen 1.0 debería usar el valor por defecto de VERSION"

# Con --build-arg el valor queda en la capa del RUN.
[ "$(docker run --rm dl50-14-app:2.0 | head -n1)" = "Hola, versión 2.0" ] \
  || fallo "La imagen 2.0 debería haberse construido con VERSION=2.0"

# ARG no existe al ejecutar.
[ "$(docker run --rm dl50-14-app:2.0 | tail -n1)" = "VERSION=no definida" ] \
  || fallo "VERSION no debería existir en el contenedor"

# ENV sí existe y se puede cambiar con -e.
[ "$(docker run --rm -e SALUDO=Buenas dl50-14-app:2.0 | head -n1)" = "Buenas, versión 2.0" ] \
  || fallo "-e SALUDO=Buenas debería cambiar el saludo"

# Una variable pasada con -e no cambia lo que ya se calculó al construir.
[ "$(docker run --rm -e VERSION=9.9 dl50-14-app:2.0 | tail -n1)" = "VERSION=9.9" ] \
  || fallo "-e VERSION=9.9 debería verse dentro del contenedor"

# ENV aparece en la configuración de la imagen; ARG no.
entorno=$(docker inspect -f '{{json .Config.Env}}' dl50-14-app:2.0)
grep -q 'SALUDO=Hola' <<<"$entorno" \
  || fallo "SALUDO debería figurar en Config.Env"
if grep -q 'VERSION' <<<"$entorno"; then
  fallo "VERSION no debería figurar en Config.Env"
fi

# ARG se ve en el historial de la imagen.
historial=$(docker history --no-trunc --format '{{.CreatedBy}}' dl50-14-app:2.0)
grep -q 'VERSION=2.0' <<<"$historial" \
  || fallo "VERSION=2.0 debería verse en docker history"

echo "OK lab 14"
