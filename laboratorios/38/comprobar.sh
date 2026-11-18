#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

P=dl50-38
CLAVE=clave-de-ejemplo-no-usar

limpiar() {
  docker compose -p "$P" down -v --remove-orphans >/dev/null 2>&1 || true
}
trap limpiar EXIT

fallo() { echo "$*" >&2; exit 1; }
dc() { docker compose -p "$P" "$@"; }

limpiar
dc up -d >/dev/null 2>&1

secreto=$(dc ps -q db-secreto)
variable=$(dc ps -q db-variable)

# Con la variable, la contraseña sale en docker inspect; con el secreto, no.
env_var=$(docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$variable")
env_sec=$(docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$secreto")
grep -qx "POSTGRES_PASSWORD=$CLAVE" <<<"$env_var" \
  || fallo "docker inspect debería mostrar la contraseña en db-variable"
completo=$(docker inspect "$secreto")
if grep -q "$CLAVE" <<<"$completo"; then fallo "docker inspect no debería contener la contraseña en db-secreto"; fi
grep -qx 'POSTGRES_PASSWORD_FILE=/run/secrets/db_password' <<<"$env_sec" \
  || fallo "db-secreto debería llevar solo la ruta del archivo"

# El secreto existe dentro del contenedor.
[ "$(dc exec -T db-secreto cat /run/secrets/db_password)" = "$CLAVE" ] \
  || fallo "/run/secrets/db_password debería contener la contraseña"

# Esperar a que Postgres acepte conexiones.
listo=0
for _ in $(seq 1 40); do
  if dc exec -T db-secreto pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1; then
    listo=1
    # pg_isready responde también durante el arranque temporal; confirma por red real.
    if dc exec -T -e PGPASSWORD="$CLAVE" db-variable psql -h db-secreto -U postgres -tAc 'select 1' >/dev/null 2>&1; then
      break
    fi
    listo=0
  fi
  sleep 1
done
[ "$listo" = 1 ] || fallo "Postgres no llegó a aceptar conexiones"

[ "$(dc exec -T -e PGPASSWORD="$CLAVE" db-variable psql -h db-secreto -U postgres -tAc 'select current_user')" = "postgres" ] \
  || fallo "psql debería conectar con la contraseña del secreto"
if dc exec -T -e PGPASSWORD=mala db-variable psql -h db-secreto -U postgres -tAc 'select 1' >/dev/null 2>&1; then
  fallo "una contraseña incorrecta no debería conectar"
fi

echo "OK lab 38"
