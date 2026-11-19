# Instrucciones del proyecto

Contrato completo: `../docker-libro/03_draft/convenciones.md`. Si algo choca, manda ese documento; avisa del conflicto.

- Sigue las instrucciones globales de RTK. Español de España, tuteo.
- Cada laboratorio vive en `laboratorios/NN/` (`01`-`50`). Los archivos del lector se imprimen en el libro; `comprobar.sh` no. Los laboratorios solo de comandos contienen únicamente `comprobar.sh`.
- `comprobar.sh`: `#!/usr/bin/env bash`, `set -euo pipefail`, `cd "$(dirname "$0")"`, y termina con `echo "OK lab NN"`. Parte de `tools/plantilla-comprobar.sh`.
- Prefijo `dl50-NN-` en contenedores, imágenes, redes, volúmenes y proyecto de Compose (`-p dl50-NN`).
- `trap limpiar EXIT` borra solo lo que crea el laboratorio. Nunca `docker system prune` ni borrados sin prefijo; en el laboratorio de limpieza, filtros por etiqueta `dl50.lab=NN`.
- Imágenes con la etiqueta de versión mayor de la tabla de convenciones (`alpine:3`, `nginx:1-alpine`). Nada de `latest`, salvo `hello-world` o cuando el laboratorio explique `latest`. `comprobar.sh` no comprueba números de parche. Si necesitas otra imagen, comprueba el tag con `docker manifest inspect` y añádela a la tabla.
- Esperas con bucle de reintentos y tiempo máximo, no `sleep` largo fijo. Puertos `18000 + NN*10`.
- Compose v2 (`docker compose`), nunca `docker-compose`.
- Los comandos de `comprobar.sh` deben coincidir con los del libro. Nunca inventes resultados ni laboratorios terminados.
- Comprueba con `python3 tools/verify.py N` y `python3 -m unittest discover -s tools/tests`.
- Remoto público: `origin` (RigleGit/docker50-laboratorios). Commits con la identidad noreply de GitHub. Haz push solo con instrucción del usuario.
