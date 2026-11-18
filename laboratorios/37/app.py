from http.server import BaseHTTPRequestHandler, HTTPServer
from importlib.metadata import version


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        with open("mensaje.txt", encoding="utf-8") as f:
            mensaje = f.read().strip()
        cuerpo = f"{mensaje} (humanize {version('humanize')})\n".encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(cuerpo)))
        self.end_headers()
        self.wfile.write(cuerpo)


HTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
