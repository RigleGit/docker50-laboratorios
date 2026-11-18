#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="29"
PREFIJO="dl50-${LAB}"
PUERTO_LOCAL=18290
PUERTO_TODAS=18291

limpiar() {
  docker rm -f "${PREFIJO}-local" "${PREFIJO}-todas" >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

esperar_http() {
  local url="$1" i
  for ((i = 0; i < 30; i++)); do
    if curl -fsS -o /dev/null --max-time 2 "$url" 2>/dev/null; then return 0; fi
    sleep 1
  done
  fallo "no responde ${url}"
}

# Primera IP de la LAN que no sea loopback (vacía si no hay).
ip_lan() {
  local ip=""
  if command -v ipconfig >/dev/null 2>&1; then
    ip=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || true)
  fi
  if [[ -z "$ip" ]] && command -v hostname >/dev/null 2>&1; then
    ip=$(hostname -I 2>/dev/null | tr ' ' '\n' | grep -E '^[0-9]+\.' | grep -Ev '^(127\.|172\.1[6-9]\.|172\.2[0-9]\.|172\.3[01]\.)' | head -n1 || true)
  fi
  printf '%s' "$ip"
}

limpiar

# ---- COMANDOS DEL LIBRO ----
docker run -d --name "${PREFIJO}-local" -p "127.0.0.1:${PUERTO_LOCAL}:80" nginx:1.30.6-alpine >/dev/null
docker run -d --name "${PREFIJO}-todas" -p "${PUERTO_TODAS}:80" nginx:1.30.6-alpine >/dev/null

local_puertos=$(docker port "${PREFIJO}-local")
todas_puertos=$(docker port "${PREFIJO}-todas")
grep -q "127.0.0.1:${PUERTO_LOCAL}" <<<"$local_puertos" || fallo "docker port (local): $local_puertos"
grep -q "0.0.0.0:${PUERTO_TODAS}" <<<"$todas_puertos" || fallo "docker port (todas): $todas_puertos"

# HostIp en inspect: en el publicado solo en loopback aparece 127.0.0.1.
hostip=$(docker inspect --format '{{(index .NetworkSettings.Ports "80/tcp" 0).HostIp}}' "${PREFIJO}-local")
[[ "$hostip" == "127.0.0.1" ]] || fallo "HostIp esperado 127.0.0.1, obtenido '$hostip'"

esperar_http "http://127.0.0.1:${PUERTO_LOCAL}/"
esperar_http "http://127.0.0.1:${PUERTO_TODAS}/"

# Desde la LAN: solo responde el publicado en todas las interfaces.
IP=$(ip_lan)
if [[ -z "$IP" ]]; then
  echo "AVISO lab ${LAB}: no se encontró una IP de la LAN; se salta la prueba desde la red local" >&2
else
  curl -fsS -o /dev/null --max-time 3 "http://${IP}:${PUERTO_TODAS}/" || fallo "el puerto publicado en todas las interfaces debería responder en ${IP}"
  if curl -fsS -o /dev/null --max-time 3 "http://${IP}:${PUERTO_LOCAL}/" 2>/dev/null; then
    fallo "el puerto publicado en 127.0.0.1 no debería responder en ${IP}"
  fi
fi
# ---- FIN ----

echo "OK lab ${LAB}"
