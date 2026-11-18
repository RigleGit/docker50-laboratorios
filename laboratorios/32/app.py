import os
import socket
from http.server import BaseHTTPRequestHandler, HTTPServer

REDIS_HOST = os.environ.get("REDIS_HOST", "redis")
REDIS_PORT = 6379


def incrementar(clave):
    """Ejecuta INCR clave en Redis con el protocolo RESP y devuelve el valor."""
    pedido = f"*2\r\n$4\r\nINCR\r\n${len(clave)}\r\n{clave}\r\n".encode()
    with socket.create_connection((REDIS_HOST, REDIS_PORT), timeout=2) as conexion:
        conexion.sendall(pedido)
        respuesta = conexion.makefile("rb").readline()
    if not respuesta.startswith(b":"):
        raise OSError(f"respuesta inesperada de Redis: {respuesta!r}")
    return int(respuesta[1:])


class Manejador(BaseHTTPRequestHandler):
    def do_GET(self):
        try:
            visitas = incrementar("visitas")
            codigo, cuerpo = 200, f"Visitas: {visitas}\n"
        except OSError as error:
            codigo, cuerpo = 503, f"Sin Redis: {error}\n"
        self.send_response(codigo)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.end_headers()
        self.wfile.write(cuerpo.encode())


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", 5000), Manejador).serve_forever()
