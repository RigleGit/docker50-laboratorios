#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

IMAGEN=dl50-12-hola:1.0
CONTENEDOR=dl50-12-app
PUERTO=18120
TRABAJO=$(mktemp -d)

limpiar() {
  docker rm -f "$CONTENEDOR" >/dev/null 2>&1 || true
  docker rmi -f "$IMAGEN" >/dev/null 2>&1 || true
  rm -rf "$TRABAJO"
}
trap limpiar EXIT

# Se trabaja sobre una copia para no tocar los archivos del laboratorio.
cp Dockerfile app.py requirements.txt "$TRABAJO"/
cd "$TRABAJO"

# Devuelve 0 si el paso de la salida de build que contiene $1 aparece como CACHED.
paso_en_cache() {
  local salida=$1 paso=$2 numero
  numero=$(grep -E "^#[0-9]+ \[[0-9]+/[0-9]+\] $paso" "$salida" | head -n1 | sed -E 's/^#([0-9]+) .*/\1/')
  [ -n "$numero" ] && grep -q "^#$numero CACHED" "$salida"
}

# 1. Primera construcción: ningún paso viene de la caché.
docker build --no-cache --progress=plain -t "$IMAGEN" . >build1.txt 2>&1
if paso_en_cache build1.txt "RUN pip install"; then
  echo "La primera construcción no debería usar caché en pip install" >&2
  exit 1
fi

# 2. Cambia solo el código: pip install y COPY requirements.txt salen de la caché.
# El sufijo aleatorio evita que una ejecución anterior deje esa capa en la caché.
NUEVO="Hola otra vez $RANDOM"
sed "s/Hola desde Python/$NUEVO/" app.py >app.nuevo && mv app.nuevo app.py
docker build --progress=plain -t "$IMAGEN" . >build2.txt 2>&1
paso_en_cache build2.txt "RUN pip install" \
  || { echo "pip install debería salir de la caché tras cambiar solo app.py" >&2; exit 1; }
paso_en_cache build2.txt "COPY requirements.txt" \
  || { echo "COPY requirements.txt debería salir de la caché" >&2; exit 1; }
if paso_en_cache build2.txt "COPY app.py"; then
  echo "COPY app.py no debería salir de la caché" >&2
  exit 1
fi

# 3. Cambia una dependencia: pip install se vuelve a ejecutar.
echo "# cambio $RANDOM" >>requirements.txt
docker build --progress=plain -t "$IMAGEN" . >build3.txt 2>&1
if paso_en_cache build3.txt "RUN pip install"; then
  echo "pip install no debería salir de la caché tras cambiar requirements.txt" >&2
  exit 1
fi

# 4. El contenedor responde con el texto nuevo.
docker run -d --name "$CONTENEDOR" -p "$PUERTO:8000" "$IMAGEN" >/dev/null
for _ in $(seq 1 30); do
  if curl -fsS "http://localhost:$PUERTO" >/dev/null 2>&1; then
    break
  fi
  sleep 1
done
respuesta=$(curl -fsS "http://localhost:$PUERTO")
grep -q "$NUEVO: 1234567 bytes son 1.2 MB" <<<"$respuesta" \
  || { echo "Respuesta inesperada del contenedor" >&2; exit 1; }

echo "OK lab 12"
