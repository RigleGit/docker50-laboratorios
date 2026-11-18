#!/usr/bin/env python3
"""Ejecuta el comprobar.sh de cada laboratorio y comprueba que no deja recursos.

Uso:
    python3 tools/verify.py                 # todos los laboratorios existentes
    python3 tools/verify.py 1-16            # un rango
    python3 tools/verify.py 3               # uno solo
    python3 tools/verify.py 5-9 12          # varios
    python3 tools/verify.py --jobs 4 --clean 1-16

Para cada laboratorio NN: ejecuta `bash comprobar.sh` desde su carpeta con
tiempo máximo y después busca contenedores, redes, volúmenes e imágenes cuyo
nombre empiece por `dl50-NN-` (o del proyecto de Compose `dl50-NN`).
Si queda alguno, el laboratorio falla; con --clean se borran.
"""
import argparse
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_TIMEOUT = 300
MAX_LAB = 99


def parse_ranges(args, available=None):
    """Convierte ['1-3', '7'] en [1, 2, 3, 7]. Sin args, devuelve `available`."""
    if not args:
        return sorted(available or [])
    labs = set()
    for arg in args:
        m = re.fullmatch(r"(\d{1,2})(?:-(\d{1,2}))?", arg.strip())
        if not m:
            raise ValueError(f"Rango no válido: {arg!r} (usa 3, 1-16 o 5-9)")
        a = int(m.group(1))
        b = int(m.group(2)) if m.group(2) else a
        if a < 1 or b > MAX_LAB or a > b:
            raise ValueError(f"Rango fuera de límites: {arg!r}")
        labs.update(range(a, b + 1))
    return sorted(labs)


def find_labs(root):
    """Números de los laboratorios que existen en root/laboratorios/NN."""
    base = Path(root) / "laboratorios"
    if not base.is_dir():
        return []
    return sorted(int(p.name) for p in base.iterdir()
                  if p.is_dir() and re.fullmatch(r"\d{2}", p.name))


def prefix_regex(n):
    return re.compile(rf"^dl50-{n:02d}(?:[-_].*)?$")


def docker_lines(*args):
    res = subprocess.run(["docker", *args], capture_output=True, text=True)
    if res.returncode:
        raise RuntimeError(f"docker {' '.join(args)}: {res.stderr.strip()}")
    return [l for l in res.stdout.splitlines() if l.strip()]


def leftover_resources(n):
    """Devuelve [(tipo, nombre)] de recursos de Docker que pertenecen al lab n."""
    rx = prefix_regex(n)
    found = []
    for kind, args in (
        ("contenedor", ["ps", "-a", "--format", "{{.Names}}"]),
        ("red", ["network", "ls", "--format", "{{.Name}}"]),
        ("volumen", ["volume", "ls", "--format", "{{.Name}}"]),
        ("imagen", ["image", "ls", "--format", "{{.Repository}}:{{.Tag}}"]),
    ):
        for name in docker_lines(*args):
            repo = name.rsplit(":", 1)[0] if kind == "imagen" else name
            if rx.match(repo):
                found.append((kind, name))
    # Recursos de un proyecto de Compose con otro nombre de recurso
    label = f"label=com.docker.compose.project=dl50-{n:02d}"
    for kind, args in (
        ("contenedor", ["ps", "-a", "--filter", label, "--format", "{{.Names}}"]),
        ("red", ["network", "ls", "--filter", label, "--format", "{{.Name}}"]),
        ("volumen", ["volume", "ls", "--filter", label, "--format", "{{.Name}}"]),
    ):
        for name in docker_lines(*args):
            if (kind, name) not in found:
                found.append((kind, name))
    return found


def clean_resources(resources):
    cmds = {"contenedor": ["rm", "-f"], "red": ["network", "rm"],
            "volumen": ["volume", "rm", "-f"], "imagen": ["image", "rm", "-f"]}
    order = ["contenedor", "red", "volumen", "imagen"]
    for kind in order:
        for k, name in resources:
            if k == kind:
                subprocess.run(["docker", *cmds[k], name], capture_output=True, text=True)


def tail(text, lines=25):
    parts = (text or "").rstrip().splitlines()
    return "\n".join(parts[-lines:])


def run_tool(cmd, cwd, timeout=60):
    try:
        res = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return 1, "tiempo agotado"
    return res.returncode, (res.stdout + res.stderr)


def check_lab(root, n, timeout, clean):
    """Comprueba un laboratorio. Devuelve (n, ok, mensajes)."""
    folder = Path(root) / "laboratorios" / f"{n:02d}"
    msgs, ok = [], True
    if not folder.is_dir():
        return n, False, [f"no existe {folder}"]
    script = folder / "comprobar.sh"
    if not script.is_file():
        return n, False, ["falta comprobar.sh"]

    if (folder / "Dockerfile").is_file():
        if shutil.which("hadolint"):
            code, out = run_tool(["hadolint", "Dockerfile"], folder)
            if code:
                msgs.append("aviso hadolint:\n" + tail(out))
        else:
            msgs.append("aviso: hadolint no está instalado; se omite el análisis del Dockerfile")
    for name in ("compose.yaml", "compose.yml"):
        if (folder / name).is_file():
            code, out = run_tool(["docker", "compose", "-f", name, "config", "-q"], folder)
            if code:
                ok = False
                msgs.append(f"docker compose config falla en {name}:\n" + tail(out))

    try:
        res = subprocess.run(["bash", "comprobar.sh"], cwd=folder, capture_output=True,
                             text=True, timeout=timeout)
        if res.returncode:
            ok = False
            msgs.append(f"comprobar.sh terminó con estado {res.returncode}:\n"
                        + tail(res.stdout + res.stderr))
        elif f"OK lab {n:02d}" not in res.stdout:
            ok = False
            msgs.append(f"comprobar.sh no imprimió 'OK lab {n:02d}':\n" + tail(res.stdout + res.stderr))
    except subprocess.TimeoutExpired as exc:
        ok = False
        out = exc.stdout.decode() if isinstance(exc.stdout, bytes) else (exc.stdout or "")
        msgs.append(f"comprobar.sh superó {timeout} s:\n" + tail(out))

    try:
        left = leftover_resources(n)
    except RuntimeError as exc:
        return n, False, msgs + [f"no se pudo comprobar los recursos: {exc}"]
    if left:
        ok = False
        msgs.append("quedan recursos dl50-%02d-*:\n" % n
                    + "\n".join(f"  {k}: {v}" for k, v in left))
        if clean:
            clean_resources(left)
            msgs.append("--clean: recursos borrados")
    return n, ok, msgs


def docker_available():
    try:
        res = subprocess.run(["docker", "info"], capture_output=True, text=True, timeout=30)
    except (FileNotFoundError, subprocess.TimeoutExpired):
        return False
    return res.returncode == 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("rangos", nargs="*", help="laboratorios: 3, 1-16, 5-9 12 (sin argumentos, todos)")
    ap.add_argument("--timeout", type=int, default=DEFAULT_TIMEOUT,
                    help="segundos máximos por comprobar.sh (300)")
    ap.add_argument("--jobs", type=int, default=1, help="laboratorios en paralelo (1)")
    ap.add_argument("--clean", action="store_true", help="borra los recursos dl50-NN-* que queden")
    ap.add_argument("--root", default=str(ROOT), help="raíz del repositorio (para pruebas)")
    args = ap.parse_args(argv)

    if args.jobs < 1:
        ap.error("--jobs debe ser al menos 1")
    root = Path(args.root)
    existing = find_labs(root)
    try:
        labs = parse_ranges(args.rangos, existing)
    except ValueError as exc:
        ap.error(str(exc))
    if not labs:
        print("No hay laboratorios que comprobar.")
        return 1

    if not docker_available():
        print("ERROR: `docker info` no responde. Arranca Docker Engine o Docker Desktop "
              "y vuelve a intentarlo.", file=sys.stderr)
        return 2

    results = {}

    def work(n):
        return check_lab(root, n, args.timeout, args.clean)

    if args.jobs == 1:
        for n in labs:
            r = work(n)
            results[n] = r
            report(r)
    else:
        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            for r in pool.map(work, labs):
                results[r[0]] = r
                report(r)

    bad = [n for n, (_, ok, _) in results.items() if not ok]
    good = len(results) - len(bad)
    print(f"\nResumen: {good} OK, {len(bad)} FALLO")
    if bad:
        print("Fallan: " + ", ".join(f"{n:02d}" for n in sorted(bad)))
        return 1
    return 0


def report(result):
    n, ok, msgs = result
    print(f"{'OK   ' if ok else 'FALLO'} laboratorio {n:02d}")
    for m in msgs:
        print("    " + m.replace("\n", "\n    "))
    sys.stdout.flush()


if __name__ == "__main__":
    sys.exit(main())
