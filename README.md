# Docker: 50 laboratorios prácticos

Repositorio local de código de **Aprende Docker paso a paso: 50 laboratorios prácticos**, de Rodrigo Iglesias (volumen 5 de «Programación práctica»).

Estado real: los cincuenta laboratorios existen y sus `comprobar.sh` pasan con `tools/verify.py` en Docker Desktop 29.9.3 (macOS, Apple silicon). No se han ejecutado en Linux ni en Windows. El manuscrito vive en [docker-libro](../docker-libro). No hay repositorio público ni remoto, y todavía no hay licencia (decisión pendiente del autor).

## Estructura

Cada laboratorio está en `laboratorios/NN/` y contiene los archivos que el lector escribe en el libro más un `comprobar.sh` que ejecuta los mismos comandos y comprueba el resultado. Los laboratorios que solo usan comandos contienen únicamente `comprobar.sh`.

## Requisitos

- Docker Engine o Docker Desktop recientes, con Compose v2 (`docker compose`) y BuildKit. Contenedores Linux.
- Los laboratorios se escribieron y se ejecutaron en Docker Desktop 4.99.0 (Docker Engine 29.9.3, aarch64), Compose v5.7.0 y Buildx v0.38.1.
- Las imágenes llevan la etiqueta de versión mayor (`alpine:3`, `nginx:1-alpine`), así que reciben parches y versiones menores sin cambiar el código; solo `trivy` y `curl` van con versión exacta porque no publican etiqueta mayor. Una salida puede mostrar un número de versión distinto del que vio el autor.
- Python 3 para `tools/verify.py` (sin dependencias) y `bash`. `curl` en el host es recomendable. `hadolint` es opcional.

## Verificar

```sh
python3 tools/verify.py            # todos los laboratorios existentes
python3 tools/verify.py 1-16       # un rango
python3 tools/verify.py 5-9 12     # varios
python3 tools/verify.py --jobs 4 --timeout 600 --clean 1-16
```

Para cada laboratorio ejecuta `comprobar.sh` desde su carpeta (300 s por defecto) y después comprueba que no quedan contenedores, redes, volúmenes ni imágenes `dl50-NN-*`. Con `--clean` borra los que queden. Si hay `compose.yaml` ejecuta `docker compose config -q` (fallo); si hay `Dockerfile` y `hadolint` está instalado, lo ejecuta como aviso. Si `hadolint` no está, lo indica y lo omite. Termina con estado distinto de cero si algo falla, o con 2 si `docker info` no responde.

Pruebas del propio verificador (no necesitan Docker):

```sh
python3 -m unittest discover -s tools/tests
```

`tools/plantilla-comprobar.sh` es la plantilla documentada para escribir un `comprobar.sh` nuevo. Las convenciones completas están en `../docker-libro/03_draft/convenciones.md`.
