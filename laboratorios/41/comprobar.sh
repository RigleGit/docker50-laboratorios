#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

IMAGEN=dl50-41-app:1.0
CACHE=dl50-41-cache
TRIVY=aquasec/trivy:0.76.2
TMP=$(mktemp -d)

limpiar() {
  docker rmi -f "$IMAGEN" >/dev/null 2>&1 || true
  docker volume rm "$CACHE" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap limpiar EXIT

fallo() { echo "$*" >&2; exit 1; }

trivy() {
  docker run --rm -v "$CACHE":/root/.cache/ -v "$TMP":/work:ro "$TRIVY" "$@"
}

docker build -q -t "$IMAGEN" . >/dev/null
docker save -o "$TMP/app.tar" "$IMAGEN"
docker volume create --label dl50.lab=41 "$CACHE" >/dev/null

# La primera ejecución descarga la base de vulnerabilidades. Sin red, se salta.
codigo=0
trivy image --quiet --scanners vuln --input /work/app.tar --format json >"$TMP/informe.json" 2>"$TMP/error.txt" || codigo=$?
if [ "$codigo" != 0 ]; then
  if grep -qiE 'database|download|dial|lookup|timeout|no such host|TOOMANYREQUESTS|connection' "$TMP/error.txt"; then
    echo "AVISO lab 41: no se pudo descargar la base de vulnerabilidades de Trivy (sin red o límite de peticiones); se salta el escaneo." >&2
    echo "OK lab 41"
    exit 0
  fi
  cat "$TMP/error.txt" >&2
  fallo "trivy falló con estado $codigo"
fi

# El informe es JSON válido, con la imagen escaneada. No se comprueba el número de vulnerabilidades.
python3 -m json.tool "$TMP/informe.json" >/dev/null || fallo "el informe no es JSON válido"
python3 -I - "$TMP/informe.json" <<'PY' || fallo "el informe no describe la imagen escaneada"
import json, sys
d = json.load(open(sys.argv[1]))
assert "SchemaVersion" in d
assert d["Metadata"]["RepoTags"] == ["dl50-41-app:1.0"]
assert d["Metadata"]["OS"]["Family"] == "alpine"
PY

# Salida en tabla y --exit-code: el resultado depende del día, solo se comprueba que el estado es 0 o 1.
codigo=0
trivy image --quiet --scanners vuln --input /work/app.tar --severity CRITICAL --exit-code 1 >/dev/null 2>&1 || codigo=$?
case "$codigo" in 0|1) ;; *) fallo "--exit-code 1 debería devolver 0 o 1 y devolvió $codigo" ;; esac

tabla=$(trivy image --quiet --scanners vuln --input /work/app.tar 2>&1)
grep -q 'alpine 3.24.4' <<<"$tabla" || fallo "la tabla debería nombrar alpine 3.24.4"

# La caché quedó en el volumen.
[ "$(docker run --rm -v "$CACHE":/c busybox:1.38.0 ls /c)" = "trivy" ] || fallo "la caché de Trivy debería estar en el volumen"

echo "OK lab 41"
