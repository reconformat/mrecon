# Copyright (c) 2026 CAE Tech Limited
# SPDX-License-Identifier: MIT
"""A local HTTP server for the URL source tests.

Serves the files under ROOT. Under /range/ it honours single-range Range headers (206, or 416
past the end); under /norange/ it ignores Range and sends the whole file (200), as some servers
do. Prints the port it listens on, then serves until killed.

    python tests/http_server.py ROOT [PORT]
"""
import http.server
import os
import re
import sys

ROOT = os.path.abspath(sys.argv[1])
RANGE = re.compile(r"^bytes=(\d+)-(\d*)$")


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        mode, _, name = self.path.lstrip("/").partition("/")
        path = os.path.abspath(os.path.join(ROOT, name))
        if mode not in ("range", "norange") or not path.startswith(ROOT) or not os.path.isfile(path):
            self.send_error(404)
            return
        with open(path, "rb") as f:
            data = f.read()
        match = RANGE.match(self.headers.get("Range", "")) if mode == "range" else None
        if match:
            start = int(match.group(1))
            end = min(int(match.group(2)) if match.group(2) else len(data) - 1, len(data) - 1)
            if start >= len(data):
                self.send_response(416)
                self.send_header("Content-Range", "bytes */%d" % len(data))
                self.send_header("Content-Length", "0")
                self.end_headers()
                return
            body = data[start:end + 1]
            self.send_response(206)
            self.send_header("Content-Range", "bytes %d-%d/%d" % (start, end, len(data)))
        else:
            body = data
            self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Accept-Ranges", "bytes" if mode == "range" else "none")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[2]) if len(sys.argv) > 2 else 0), Handler)
print(server.server_address[1], flush=True)
server.serve_forever()
