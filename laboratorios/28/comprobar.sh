#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="28"
PREFIJO="dl50-${LAB}"
PUERTO=$((18000 + 10#$LAB * 10))
IMAGEN="${PREFIJO}-visitas:1.0"

limpiar() {
  docker rm -f "${PREFIJO}-web" "${PREFIJO}-redis" >/dev/null 2>&1 || true
  docker network rm "${PREFIJO}-red" >/dev/null 2>&1 || true
  docker rmi "$IMAGEN" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

# Espera a que Redis conteste y a que la app escuche en el 5000. La conexión se
# abre dentro del contenedor y sin petición HTTP, para no sumar visitas
# (el puerto publicado en el host siempre acepta conexiones, aunque la app no esté).
esperar_app() {
  local i
  for ((i = 0; i < 30; i++)); do
    if [[ "$(docker exec "${PREFIJO}-redis" redis-cli ping 2>/dev/null)" == "PONG" ]] \
      && docker exec "${PREFIJO}-web" python -c \
        "import socket; socket.create_connection(('127.0.0.1', 5000), timeout=1)" 2>/dev/null; then
      return 0
    fi
    sleep 1
  done
  fallo "la app no responde tras 30 intentos"
}

limpiar

# ---- COMANDOS DEL LIBRO ----
docker network create "${PREFIJO}-red" >/dev/null
# El alias hace que la app encuentre a Redis con el nombre "redis", como en el libro.
docker run -d --name "${PREFIJO}-redis" --network "${PREFIJO}-red" --network-alias redis \
  redis:8.8.4-alpine >/dev/null
salida=$(docker build --label dl50.lab=28 -t "$IMAGEN" . 2>&1) || { echo "$salida" >&2; fallo "docker build"; }
docker run -d --name "${PREFIJO}-web" --network "${PREFIJO}-red" -p "${PUERTO}:5000" "$IMAGEN" >/dev/null

esperar_app
for n in 1 2 3; do
  obtenido=$(curl -fsS "http://localhost:${PUERTO}")
  [[ "$obtenido" == "Visitas: ${n}" ]] || fallo "esperaba 'Visitas: ${n}' y obtuve '${obtenido}'"
done

# Redis no publica puertos en el host.
[[ -z "$(docker port "${PREFIJO}-redis")" ]] || fallo "Redis no debería publicar puertos"
puertos=$(docker port "${PREFIJO}-web")
grep -q "${PUERTO}" <<<"$puertos" || fallo "la app debería publicar ${PUERTO}"

# Reiniciar solo la app: el contador sigue.
docker restart "${PREFIJO}-web" >/dev/null
esperar_app
obtenido=$(curl -fsS "http://localhost:${PUERTO}")
[[ "$obtenido" == "Visitas: 4" ]] || fallo "tras reiniciar esperaba 'Visitas: 4' y obtuve '${obtenido}'"

# Sin Redis la app responde 503.
docker stop "${PREFIJO}-redis" >/dev/null
codigo=$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:${PUERTO}")
[[ "$codigo" == "503" ]] || fallo "sin Redis esperaba 503 y obtuve $codigo"
# ---- FIN ----

echo "OK lab ${LAB}"
