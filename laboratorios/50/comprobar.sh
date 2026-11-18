#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

export COMPOSE_PROJECT_NAME=dl50-50
fallo() { echo "FALLO lab 50: $*" >&2; exit 1; }

extra=""
limpiar() {
  docker compose down -v --rmi local --remove-orphans >/dev/null 2>&1 || true
  docker rmi dl50-50-api:1.0 >/dev/null 2>&1 || true
  rm -f "$extra"
}
trap limpiar EXIT
limpiar

# El libro llama tablon-api:1.0 a la imagen; aquí lleva el prefijo del laboratorio.
extra=$(mktemp)
printf 'services:\n  api:\n    image: dl50-50-api:1.0\n' > "$extra"
# El libro publica el proxy en el 8080; aquí en el 18500, también por override.
cfg=$(docker compose config)
grep -q 'published: "8080"' <<<"$cfg" || fallo "compose.yaml debería publicar el 8080"
printf '  proxy:\n    ports: !override\n      - "18500:8080"\n' >> "$extra"
export COMPOSE_FILE="compose.yaml:$extra"

docker compose config -q || fallo "docker compose config debería validar"
docker compose up -d --build --wait >/dev/null

for i in $(seq 1 30); do
  curl -fsS -o /dev/null --max-time 2 http://127.0.0.1:18500/ && break
  sleep 1
done
html=$(curl -fsS http://127.0.0.1:18500/)
grep -q '<h1>Notas</h1>' <<<"$html" || fallo "/ debería devolver el HTML"
curl -fsS -X POST -H 'Content-Type: application/json' \
  -d '{"texto":"producción"}' http://127.0.0.1:18500/api/notas >/dev/null
lista=$(curl -fsS http://127.0.0.1:18500/api/notas)
grep -q '"texto":"producción"' <<<"$lista" || fallo "/api/notas debería devolver la nota"

puertos=$(docker compose ps --format '{{.Service}} {{.Ports}}')
grep -q '^proxy .*18500->8080' <<<"$puertos" || fallo "el proxy debería publicar 18500"
if grep -E '^(web|api|db) .*->' <<<"$puertos" >/dev/null; then fallo "solo el proxy debería publicar puertos"; fi
if curl -fsS --max-time 2 http://127.0.0.1:8080/api/notas >/dev/null 2>&1; then fallo "la API no debería ser accesible desde el host"; fi

estado=$(docker compose ps --format '{{.Service}} {{.Health}}')
for s in proxy web api db; do
  grep -qx "$s healthy" <<<"$estado" || fallo "$s debería estar healthy"
done

for s in proxy web api db; do
  c=dl50-50-$s-1
  [ "$(docker inspect -f '{{.HostConfig.ReadonlyRootfs}}' "$c")" = "true" ] || fallo "$s debería ser read_only"
  [ "$(docker inspect -f '{{.HostConfig.CapDrop}}' "$c")" = "[ALL]" ] || fallo "$s debería soltar todas las capacidades"
  [ "$(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$c")" = "unless-stopped" ] || fallo "$s debería reiniciarse"
  [ "$(docker inspect -f '{{.HostConfig.Memory}}' "$c")" -gt 0 ] || fallo "$s debería tener límite de memoria"
  [ "$(docker inspect -f '{{.HostConfig.NanoCpus}}' "$c")" -gt 0 ] || fallo "$s debería tener límite de CPU"
  [ "$(docker inspect -f '{{index .HostConfig.LogConfig.Config "max-size"}}' "$c")" = "10m" ] || fallo "$s debería rotar logs"
  imagen=$(docker inspect -f '{{.Config.Image}}' "$c")
  if grep -q ':latest$' <<<"$imagen" || ! grep -q ':' <<<"$imagen"; then fallo "$s usa una imagen sin tag fijado ($imagen)"; fi
  usuario=$(docker exec "$c" id -u 2>/dev/null || docker inspect -f '{{.Config.User}}' "$c")
  [ "$usuario" != "0" ] && [ "$usuario" != "root" ] && [ -n "$usuario" ] || fallo "$s corre como root"
done

# La contraseña no aparece como variable de entorno
entorno=$(docker inspect -f '{{.Config.Env}}' dl50-50-db-1)
if grep -q 'secreto-de-ejemplo' <<<"$entorno"; then fallo "la contraseña no debería estar en el entorno"; fi

# Con read_only, el volumen sigue siendo escribible: la nota sobrevive a un reinicio de db
docker compose restart db >/dev/null
for i in $(seq 1 30); do
  lista=$(curl -fsS --max-time 2 http://127.0.0.1:18500/api/notas 2>/dev/null) && break
  sleep 1
done
grep -q '"texto":"producción"' <<<"$lista" || fallo "la nota debería sobrevivir al reinicio de db"

echo "OK lab 50"
