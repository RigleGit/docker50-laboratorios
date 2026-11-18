#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="45"
PREFIJO="dl50-${LAB}"
PUERTO=$((18000 + 10#$LAB * 10))
CONTENEDOR="${PREFIJO}-web"
TRABAJO=$(mktemp -d)

limpiar() {
  docker rm -f "$CONTENEDOR" >/dev/null 2>&1 || true
  rm -rf "$TRABAJO"
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar
TRABAJO=$(mktemp -d)

# ---- COMANDOS DEL LIBRO ----
INICIO=$(date +%s)
docker run -d --name "$CONTENEDOR" -p "${PUERTO}:80" nginx:1.30.6-alpine >/dev/null
for ((i = 0; i < 30; i++)); do
  curl -fsS -o /dev/null --max-time 2 "http://localhost:${PUERTO}/" 2>/dev/null && break
  sleep 1
done
curl -fsS -o /dev/null --max-time 2 "http://localhost:${PUERTO}/" || fallo "nginx no responde"
docker stop "$CONTENEDOR" >/dev/null
docker start "$CONTENEDOR" >/dev/null
sleep 1

# Eventos del pasado: --until 0s hace que el comando termine en vez de quedarse esperando.
eventos=$(docker events --since "$INICIO" --until 0s --filter "container=$CONTENEDOR" \
  --filter event=start --filter event=die --format '{{.Action}} {{.Actor.Attributes.name}}')
[ "$(grep -c "^start $CONTENEDOR$" <<<"$eventos")" -eq 2 ] || fallo "faltan eventos start: $eventos"
grep -q "^die $CONTENEDOR$" <<<"$eventos" || fallo "falta el evento die: $eventos"

# Recursos en una sola lectura.
stats=$(docker stats --no-stream --format '{{.Name}} {{.CPUPerc}} {{.MemUsage}}' "$CONTENEDOR")
grep -q "^${CONTENEDOR} " <<<"$stats" || fallo "docker stats no muestra el contenedor: $stats"

version=$(docker exec "$CONTENEDOR" nginx -v 2>&1)
grep -q "nginx/1.30.6" <<<"$version" || fallo "nginx -v inesperado: $version"

docker cp "$CONTENEDOR:/etc/nginx/nginx.conf" "$TRABAJO/nginx.conf"
grep -q "worker_processes" "$TRABAJO/nginx.conf" || fallo "nginx.conf no contiene worker_processes"

# Contenedor auxiliar que comparte la red del primero: allí nginx escucha en localhost:80.
codigo=$(docker run --rm --network "container:$CONTENEDOR" curlimages/curl:8.23.0 \
  -s -o /dev/null -w '%{http_code}' http://localhost:80)
[ "$codigo" = "200" ] || fallo "el auxiliar no alcanza localhost:80, código: $codigo"
# ---- FIN ----

echo "OK lab ${LAB}"
