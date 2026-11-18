#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

IMG=alpine:3.24.4
CONTENEDORES=(dl50-42-ciego dl50-42-init dl50-42-trap dl50-42-falla dl50-42-bien)

limpiar() {
  docker rm -f "${CONTENEDORES[@]}" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "$*" >&2; exit 1; }

ahora() { python3 -c 'import time; print(time.time())'; }
# parar NOMBRE: para con -t 3 y deja en $SEGUNDOS lo que tardó.
parar() {
  local t0 t1
  t0=$(ahora)
  docker stop -t 3 "$1" >/dev/null
  t1=$(ahora)
  SEGUNDOS=$(python3 -c "print(round($t1 - $t0, 2))")
}
menor() { python3 -c "import sys; sys.exit(not (float('$1') < float('$2')))"; }
codigo() { docker inspect --format '{{.State.ExitCode}}' "$1"; }

limpiar

# 1. PID 1 que no gestiona SIGTERM: docker stop espera todo el plazo y manda SIGKILL.
docker run -d --name dl50-42-ciego "$IMG" sleep 300 >/dev/null
parar dl50-42-ciego
menor 2.5 "$SEGUNDOS" || fallo "sin --init, docker stop -t 3 debería tardar al menos 2,5 s y tardó $SEGUNDOS"
[ "$(codigo dl50-42-ciego)" = 137 ] || fallo "sin --init el código de salida debería ser 137"

# 2. Con --init, docker-init recibe SIGTERM y lo reenvía.
docker run -d --name dl50-42-init --init "$IMG" sleep 300 >/dev/null
parar dl50-42-init
menor "$SEGUNDOS" 2 || fallo "con --init, docker stop debería tardar menos de 2 s y tardó $SEGUNDOS"
[ "$(codigo dl50-42-init)" = 143 ] || fallo "con --init el código de salida debería ser 143"

# 3. Un PID 1 que atrapa SIGTERM sale por su cuenta y con su código.
docker run -d --name dl50-42-trap "$IMG" sh -c 'trap "exit 0" TERM; sleep 300 & wait' >/dev/null
sleep 1
parar dl50-42-trap
menor "$SEGUNDOS" 2 || fallo "con trap, docker stop debería tardar menos de 2 s y tardó $SEGUNDOS"
[ "$(codigo dl50-42-trap)" = 0 ] || fallo "con trap el código de salida debería ser 0"

# 4. --restart on-failure:3 reinicia tres veces un contenedor que falla y se rinde.
docker run -d --name dl50-42-falla --restart on-failure:3 "$IMG" sh -c 'echo intento; exit 1' >/dev/null
estado=""
for _ in $(seq 1 30); do
  estado=$(docker inspect --format '{{.State.Status}} {{.RestartCount}} {{.State.ExitCode}}' dl50-42-falla)
  [ "$estado" = "exited 3 1" ] && break
  sleep 1
done
[ "$estado" = "exited 3 1" ] || fallo "el contenedor debería quedar parado con RestartCount 3 y código 1, y está en '$estado'"
[ "$(docker inspect --format '{{.HostConfig.RestartPolicy.Name}}:{{.HostConfig.RestartPolicy.MaximumRetryCount}}' dl50-42-falla)" = "on-failure:3" ] \
  || fallo "la política debería ser on-failure:3"
[ "$(docker logs dl50-42-falla 2>&1 | grep -c '^intento$')" = 4 ] || fallo "el contenedor debería haber corrido 4 veces (1 + 3 reinicios)"

# 5. Con código 0, on-failure no reinicia.
docker run -d --name dl50-42-bien --restart on-failure:3 "$IMG" true >/dev/null
sleep 2
[ "$(docker inspect --format '{{.State.Status}} {{.RestartCount}}' dl50-42-bien)" = "exited 0" ] \
  || fallo "un contenedor que termina con 0 no debería reiniciarse"

echo "OK lab 42"
