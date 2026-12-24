"""Small HTTP service used as the workload this project secures."""
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROUTES = {
    "/": {"service": "demo-api", "message": "hello"},
    "/healthz": {"status": "ok"},
}


class Handler(BaseHTTPRequestHandler):
    server_version = "demo-api"
    sys_version = ""

    def do_GET(self):
        body = ROUTES.get(self.path)
        status = 200 if body is not None else 404
        payload = json.dumps(body or {"error": "not found"}).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)


def make_server(port):
    return ThreadingHTTPServer(("", port), Handler)


if __name__ == "__main__":
    make_server(int(os.environ.get("PORT", "8080"))).serve_forever()
