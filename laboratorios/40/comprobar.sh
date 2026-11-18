#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

IMG=python:3.14.10-slim
CONTENEDORES=(dl50-40-oom dl50-40-cpu)

limpiar() {
  docker rm -f "${CONTENEDORES[@]}" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "$*" >&2; exit 1; }

limpiar

# Reserva 200 MiB con un límite de 64 MiB: el núcleo mata el proceso.
codigo=0
docker run --name dl50-40-oom --memory 64m "$IMG" \
  python -c "x = b'x' * (200 * 1024 * 1024); print('reservado', len(x))" >/dev/null 2>&1 || codigo=$?
[ "$codigo" = 137 ] || fallo "docker run debería devolver 137 y devolvió $codigo"
[ "$(docker inspect --format '{{.State.OOMKilled}} {{.State.ExitCode}}' dl50-40-oom)" = "true 137" ] \
  || fallo "el contenedor debería figurar como OOMKilled con código 137"
[ "$(docker inspect --format '{{.HostConfig.Memory}}' dl50-40-oom)" = "67108864" ] \
  || fallo "HostConfig.Memory debería valer 67108864"

# Con una reserva que cabe, el contenedor termina bien.
salida=$(docker run --rm --memory 64m "$IMG" python -c "x = b'x' * (20 * 1024 * 1024); print('reservado', len(x))")
[ "$salida" = "reservado 20971520" ] || fallo "20 MiB deberían caber en 64 MiB"

# Límite de CPU: se refleja en HostConfig y en docker stats.
docker run -d --name dl50-40-cpu --memory 64m --cpus 0.5 "$IMG" python -c "while True: pass" >/dev/null
[ "$(docker inspect --format '{{.HostConfig.NanoCpus}}' dl50-40-cpu)" = "500000000" ] \
  || fallo "HostConfig.NanoCpus debería valer 500000000"

cpu=""
for _ in $(seq 1 10); do
  sleep 1
  cpu=$(docker stats --no-stream --format '{{.CPUPerc}}' dl50-40-cpu)
  cpu=${cpu%\%}
  # Espera a una medida que no sea 0.00 (la primera puede salir vacía).
  awk -v c="$cpu" 'BEGIN { exit !(c + 0 > 5) }' && break
done
awk -v c="$cpu" 'BEGIN { exit !(c + 0 > 5 && c + 0 < 80) }' \
  || fallo "con --cpus 0.5 el uso de CPU debería quedar entre 5% y 80%, y fue '$cpu'"
limite=$(docker stats --no-stream --format '{{.MemUsage}}' dl50-40-cpu)
grep -q '/ 64MiB' <<<"$limite" || fallo "docker stats debería mostrar un límite de 64MiB, y mostró '$limite'"

echo "OK lab 40"
