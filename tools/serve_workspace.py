#!/usr/bin/env python3
"""Local integrated server: Flutter + /api + /admin on one origin. Not a production proxy."""

import argparse
import http.client
import os
import signal
import subprocess
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
HOP = {
    "connection",
    "keep-alive",
    "proxy-authenticate",
    "proxy-authorization",
    "te",
    "trailers",
    "transfer-encoding",
    "upgrade",
}


def read_env(path):
    return dict(
        line.split("=", 1)
        for line in path.read_text().splitlines()
        if line and not line.startswith("#") and "=" in line
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=3000)
    parser.add_argument("--backend-port", type=int, default=9000)
    args = parser.parse_args()
    env = {**os.environ, **read_env(ROOT / "backend/.env.local")}
    preview = os.getenv("CODEX_PREVIEW_HOST", "")
    allowed = ["127.0.0.1", "localhost"]
    if preview:
        allowed.append(preview)
    env["DJANGO_ALLOWED_HOSTS"] = ",".join(allowed)
    env["TRUST_HTTPS_PROXY"] = "true"
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    backend = subprocess.Popen(
        [
            str(ROOT / "backend/.venv/bin/gunicorn"),
            "config.wsgi:application",
            f"--bind=127.0.0.1:{args.backend_port}",
            "--workers=2",
            "--timeout=30",
            "--access-logfile=/dev/null",
        ],
        cwd=ROOT / "backend",
        env=env,
    )

    class Handler(SimpleHTTPRequestHandler):
        def __init__(self, *a, **kw):
            super().__init__(*a, directory=str(ROOT / "build/web"), **kw)

        def log_message(self, *args):
            pass  # Never log URLs, bodies, cookies or tokens.

        def list_directory(self, path):
            self.send_error(403)
            return None

        def proxy(self):
            try:
                length = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                self.send_error(400)
                return
            if length < 0 or length > 262144 or self.headers.get("Transfer-Encoding"):
                self.send_error(413)
                return
            body = self.rfile.read(length) if length else None
            headers = {
                k: v
                for k, v in self.headers.items()
                if k.lower() not in HOP and not k.lower().startswith("x-forwarded-")
            }
            host = self.headers.get("Host", "").split(":")[0]
            headers["X-Forwarded-Proto"] = "https" if preview and host == preview else "http"
            conn = http.client.HTTPConnection("127.0.0.1", args.backend_port, timeout=35)
            try:
                conn.request(self.command, self.path, body, headers)
                response = conn.getresponse()
                data = response.read()
                self.send_response(response.status)
                for key, value in response.getheaders():
                    if key.lower() not in HOP and key.lower() not in {
                        "content-length",
                        "server",
                        "date",
                    }:
                        self.send_header(key, value)
                self.send_header(
                    "Content-Length",
                    response.getheader("Content-Length", "0")
                    if self.command == "HEAD"
                    else str(len(data)),
                )
                self.end_headers()
                if self.command != "HEAD":
                    self.wfile.write(data)
            except (OSError, http.client.HTTPException):
                self.send_error(502, "Backend unavailable")
            finally:
                conn.close()

        def do_GET(self):
            if self.path.startswith(("/api/", "/admin/", "/static/", "/health/")):
                self.proxy()
            else:
                path = urlsplit(self.path).path
                if not Path(self.translate_path(path)).exists() and not Path(path).suffix:
                    self.path = "/index.html"
                super().do_GET()

        def do_HEAD(self):
            if self.path.startswith(("/api/", "/admin/", "/static/", "/health/")):
                self.proxy()
            else:
                super().do_HEAD()

        def do_POST(self):
            self.proxy() if self.path.startswith(("/api/", "/admin/")) else self.send_error(405)

        do_PUT = do_POST
        do_PATCH = do_POST
        do_DELETE = do_POST

    server = ThreadingHTTPServer(("0.0.0.0", args.port), Handler)
    signal.signal(signal.SIGTERM, lambda *_: (_ for _ in ()).throw(KeyboardInterrupt()))
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
        backend.terminate()
        try:
            backend.wait(timeout=10)
        except subprocess.TimeoutExpired:
            backend.kill()
            backend.wait()


if __name__ == "__main__":
    main()
