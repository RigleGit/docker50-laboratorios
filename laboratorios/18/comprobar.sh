#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="18"
BASES=(alpine slim distroless scratch)

limpiar() {
  for b in "${BASES[@]}"; do
    docker rmi -f "dl50-${LAB}-${b}:1.0" >/dev/null 2>&1 || true
  done
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar

for b in "${BASES[@]}"; do
  docker build -q --label "dl50.lab=${LAB}" -f "Dockerfile.${b}" -t "dl50-${LAB}-${b}:1.0" . >/dev/null
  salida=$(docker run --rm "dl50-${LAB}-${b}:1.0")
  [ "$salida" = "Hola desde Go" ] || fallo "${b} imprime '${salida}'"
done

tam() { docker image inspect --format '{{.Size}}' "dl50-${LAB}-$1:1.0"; }
t_scratch=$(tam scratch); t_distroless=$(tam distroless); t_alpine=$(tam alpine); t_slim=$(tam slim)
{ [ "$t_scratch" -lt "$t_distroless" ] && [ "$t_distroless" -lt "$t_alpine" ] && [ "$t_alpine" -lt "$t_slim" ]; } \
  || fallo "orden de tamaños inesperado: scratch=${t_scratch} distroless=${t_distroless} alpine=${t_alpine} slim=${t_slim}"

for b in alpine slim; do
  [ "$(docker run --rm --entrypoint sh "dl50-${LAB}-${b}:1.0" -c 'echo hola')" = "hola" ] \
    || fallo "${b} debería tener shell"
done
for b in distroless scratch; do
  if docker run --rm --entrypoint sh "dl50-${LAB}-${b}:1.0" -c 'echo hola' >/dev/null 2>&1; then
    fallo "${b} no debería tener shell"
  fi
done

echo "OK lab ${LAB}"
