#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

P=dl50-39

limpiar() {
  docker compose -p "$P" down -v --remove-orphans >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "$*" >&2; exit 1; }
dc() { docker compose -p "$P" "$@"; }

limpiar
dc up -d >/dev/null 2>&1

# Los dos servicios llevan las mismas opciones de seguridad.
for s in cerrado con-ping; do
  c=$(dc ps -q "$s")
  [ "$(docker inspect --format '{{.HostConfig.CapDrop}}' "$c")" = "[ALL]" ] || fallo "$s debería tener CapDrop ALL"
  [ "$(docker inspect --format '{{.HostConfig.SecurityOpt}}' "$c")" = "[no-new-privileges:true]" ] || fallo "$s debería tener no-new-privileges"
  [ "$(docker inspect --format '{{.HostConfig.ReadonlyRootfs}}' "$c")" = "true" ] || fallo "$s debería tener el sistema de archivos de solo lectura"
done
[ "$(docker inspect --format '{{.HostConfig.CapAdd}}' "$(dc ps -q con-ping)")" = "[CAP_NET_RAW]" ] || fallo "con-ping debería añadir NET_RAW"
[ "$(docker inspect --format '{{.HostConfig.CapAdd}}' "$(dc ps -q cerrado)")" = "[]" ] || fallo "cerrado no debería añadir capabilities"

# ping falla sin NET_RAW y funciona con ella.
if dc exec -T cerrado ping -c 1 127.0.0.1 >/dev/null 2>&1; then
  fallo "ping no debería funcionar sin NET_RAW"
fi
salida=$(dc exec -T cerrado ping -c 1 127.0.0.1 2>&1 || true)
grep -q 'permission denied' <<<"$salida" || fallo "ping debería decir permission denied"
dc exec -T con-ping ping -c 1 127.0.0.1 >/dev/null || fallo "ping debería funcionar con NET_RAW"

# Sistema de archivos de solo lectura, salvo el tmpfs de /tmp.
salida=$(dc exec -T cerrado touch /prueba 2>&1 || true)
grep -q 'Read-only file system' <<<"$salida" || fallo "no debería poder escribirse en /"
dc exec -T cerrado touch /tmp/prueba || fallo "debería poder escribirse en /tmp"

# Sin CAP_CHOWN, ni siquiera root puede cambiar el propietario.
salida=$(dc exec -T cerrado chown 1000 /tmp/prueba 2>&1 || true)
grep -q 'Operation not permitted' <<<"$salida" || fallo "chown debería fallar sin CAP_CHOWN"

# no-new-privileges está activo dentro del proceso.
dc exec -T cerrado grep -qx 'NoNewPrivs:[[:space:]]*1' /proc/self/status || fallo "NoNewPrivs debería valer 1"

echo "OK lab 39"
