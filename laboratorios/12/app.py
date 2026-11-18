from http.server import BaseHTTPRequestHandler, HTTPServer

import humanize

MENSAJE = "Hola desde Python"


class Manejador(BaseHTTPRequestHandler):
    def do_GET(self):
        cuerpo = f"{MENSAJE}: 1234567 bytes son {humanize.naturalsize(1234567)}\n"
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.end_headers()
        self.wfile.write(cuerpo.encode())


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", 8000), Manejador).serve_forever()
