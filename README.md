# Aprende Docker paso a paso: 50 laboratorios prácticos

En este repositorio tienes el código de los cincuenta laboratorios del libro *Aprende Docker paso a paso: 50 laboratorios prácticos*, de Rodrigo Iglesias, volumen 5 de la colección Programación práctica. Son los mismos archivos que imprime el libro, con las mismas rutas, más un script por laboratorio que comprueba que el resultado es el esperado.

```sh
git clone https://github.com/RigleGit/docker50-laboratorios.git
cd docker50-laboratorios
bash laboratorios/01/comprobar.sh
```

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

`tools/plantilla-comprobar.sh` es la plantilla documentada para escribir un `comprobar.sh` nuevo.

## Licencia

El código de este repositorio usa la licencia MIT (ver `LICENSE`). Esa licencia no se aplica al texto del libro.
