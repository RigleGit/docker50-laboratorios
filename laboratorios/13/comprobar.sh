#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

CMD_IMG=dl50-13-cmd:1.0
EP_IMG=dl50-13-entrypoint:1.0
SH_IMG=dl50-13-shell:1.0

limpiar() {
  docker rmi -f "$CMD_IMG" "$EP_IMG" "$SH_IMG" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "$*" >&2; exit 1; }

docker build -q -f Dockerfile.cmd -t "$CMD_IMG" . >/dev/null
docker build -q -f Dockerfile.entrypoint -t "$EP_IMG" . >/dev/null
docker build -q -f Dockerfile.shell -t "$SH_IMG" . >/dev/null

# Forma exec: no hay shell, así que $HOSTNAME no se expande.
[ "$(docker run --rm "$CMD_IMG")" = 'hola desde $HOSTNAME' ] \
  || fallo "La forma exec debería imprimir \$HOSTNAME sin expandir"

# Argumentos al ejecutar sustituyen a CMD.
[ "$(docker run --rm "$CMD_IMG" echo adiós)" = "adiós" ] \
  || fallo "Los argumentos de docker run deberían sustituir a CMD"

# Forma shell: el shell expande la variable (el nombre del host es el ID corto).
salida=$(docker run --rm "$SH_IMG")
[[ "$salida" =~ ^hola\ desde\ [0-9a-f]{12}$ ]] \
  || fallo "La forma shell debería expandir \$HOSTNAME, y salió: $salida"

# Y se guarda envuelta en /bin/sh -c.
[ "$(docker inspect -f '{{json .Config.Cmd}}' "$SH_IMG")" = '["/bin/sh","-c","echo \"hola desde $HOSTNAME\""]' ] \
  || fallo "La forma shell debería guardarse como /bin/sh -c"

# ENTRYPOINT + CMD: el CMD aporta el argumento por defecto.
[ "$(docker run --rm "$EP_IMG")" = "hola, mundo" ] \
  || fallo "ENTRYPOINT con CMD por defecto debería imprimir 'hola, mundo'"

# Los argumentos de docker run sustituyen solo al CMD.
[ "$(docker run --rm "$EP_IMG" Docker)" = "hola, Docker" ] \
  || fallo "Los argumentos deberían añadirse tras el ENTRYPOINT"

# --entrypoint cambia la parte fija.
[ "$(docker run --rm --entrypoint echo "$EP_IMG" sin entrypoint)" = "sin entrypoint" ] \
  || fallo "--entrypoint debería sustituir al ENTRYPOINT"

echo "OK lab 13"
