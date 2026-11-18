#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

LAB="46"
PREFIJO="dl50-${LAB}"
IMAGEN_TEST="${PREFIJO}-pruebas"
IMAGEN="${PREFIJO}-saludo:1.0"
TRABAJO=""

limpiar() {
  docker rmi -f "$IMAGEN_TEST" "$IMAGEN" >/dev/null 2>&1 || true
  [ -z "$TRABAJO" ] || rm -rf "$TRABAJO"
}
trap limpiar EXIT

fallo() { echo "FALLO lab ${LAB}: $*" >&2; exit 1; }

limpiar

# ---- COMANDOS DEL LIBRO ----
salida=$(docker build --no-cache --target test --progress=plain -t "$IMAGEN_TEST" . 2>&1) \
  || fallo "las pruebas deberían pasar: $salida"
grep -q -- "--- PASS: TestSaludo" <<<"$salida" || fallo "no aparece la prueba en la salida"

# La imagen final solo se construye si las pruebas pasan.
docker build -q -t "$IMAGEN" . >/dev/null
resultado=$(docker run --rm "$IMAGEN" Ana)
[ "$resultado" = "Hola, Ana!" ] || fallo "la imagen final respondió: $resultado"
# ---- FIN ----

# Con el código roto, la construcción de la etapa test debe fallar (sobre una copia).
TRABAJO=$(mktemp -d)
cp -R . "$TRABAJO/"
perl -pi -e 's/Hola, /Adios, /' "$TRABAJO/main.go"
if docker build --target test "$TRABAJO" >"$TRABAJO/roto.txt" 2>&1; then
  fallo "la construcción debería fallar con la prueba rota"
fi
grep -q "FAIL" "$TRABAJO/roto.txt" || fallo "la salida del fallo no menciona FAIL"

# El workflow existe y usa el mismo comando. No se ejecuta en GitHub Actions.
grep -q "docker build --target test" .github/workflows/ci.yml || fallo "ci.yml no contiene el comando"
if python3 -c "import yaml" 2>/dev/null; then
  python3 -c "import sys, yaml; yaml.safe_load(open(sys.argv[1]))" .github/workflows/ci.yml \
    || fallo "ci.yml no es YAML válido"
else
  echo "aviso: PyYAML no está instalado; no se valida la sintaxis de ci.yml" >&2
fi

echo "OK lab ${LAB}"
