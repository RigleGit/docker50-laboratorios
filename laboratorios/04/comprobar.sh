#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

# El libro publica en el puerto 8080 (y 8081); aquí se usan 18040 y 18041
# para no chocar con nada que el lector tenga abierto.
PUERTO=18040
PUERTO2=18041

fallo() { echo "Lab 04: $*" >&2; exit 1; }
# grep sin -q: lee toda la entrada, así pipefail no ve un SIGPIPE del productor
qgrep() { grep "$@" >/dev/null; }
limpiar() { docker rm -f dl50-04-web dl50-04-web2 >/dev/null 2>&1 || true; }
trap limpiar EXIT

docker run -d --name dl50-04-web -p "$PUERTO":80 nginx:1.30.6-alpine >/dev/null

# esperar a que nginx responda (máximo unos 30 s)
listo=0
for _ in $(seq 1 30); do
  if curl -fs "http://localhost:$PUERTO" >/dev/null 2>&1; then listo=1; break; fi
  sleep 1
done
[ "$listo" = 1 ] || fallo "nginx no responde en el puerto $PUERTO"

curl -s "http://localhost:$PUERTO" | qgrep '<h1>Welcome to nginx!</h1>' || fallo "la página de bienvenida no coincide"
curl -sI "http://localhost:$PUERTO" | sed -n 1p | qgrep '200 OK' || fallo "curl -I no devuelve 200"
curl -sI "http://localhost:$PUERTO" | qgrep -i '^Server: nginx/1.30.6' || fallo "la cabecera Server no es nginx/1.30.6"

# docker port y docker ps enseñan la publicación
docker port dl50-04-web | qgrep "^80/tcp -> 0.0.0.0:$PUERTO\$" || fallo "docker port no muestra el puerto $PUERTO"
docker ps --filter name=dl50-04-web --format '{{.Ports}}' | qgrep "0.0.0.0:$PUERTO->80/tcp" || fallo "docker ps no muestra $PUERTO->80/tcp"

# un puerto del host sin publicar rechaza la conexión
if curl -s "http://localhost:$((PUERTO + 5))" >/dev/null 2>&1; then
  fallo "el puerto $((PUERTO + 5)) no debería responder"
fi

# puerto ocupado: segundo contenedor con el mismo puerto falla con 125
codigo=0
error=$(docker run -d --name dl50-04-web2 -p "$PUERTO":80 nginx:1.30.6-alpine 2>&1 >/dev/null) || codigo=$?
[ "$codigo" = 125 ] || fallo "el segundo run debería terminar con 125, terminó con $codigo"
echo "$error" | qgrep "port is already allocated" || fallo "mensaje inesperado: $error"
# el contenedor fallido queda en estado Created
docker ps -a --filter name=dl50-04-web2 --format '{{.Status}}' | qgrep '^Created' || fallo "el contenedor fallido debería estar Created"

# solución: borrarlo y repetir con otro puerto
docker rm dl50-04-web2 >/dev/null
docker run -d --name dl50-04-web2 -p "$PUERTO2":80 nginx:1.30.6-alpine >/dev/null
listo=0
for _ in $(seq 1 30); do
  if curl -fs "http://localhost:$PUERTO2" >/dev/null 2>&1; then listo=1; break; fi
  sleep 1
done
[ "$listo" = 1 ] || fallo "el segundo nginx no responde en el puerto $PUERTO2"

echo "OK lab 04"
