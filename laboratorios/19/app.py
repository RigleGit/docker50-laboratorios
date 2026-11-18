import importlib.metadata

for paquete in ("requests", "six"):
    try:
        print(paquete, importlib.metadata.version(paquete))
    except importlib.metadata.PackageNotFoundError:
        print(paquete, "no instalado")
