#!/bin/sh
echo "Usuario: $(id -un) (uid $(id -u))"
echo "Directorio: $(pwd)"
if touch /etc/prueba 2>/dev/null; then
  echo "He podido escribir en /etc"
else
  echo "No puedo escribir en /etc"
fi
