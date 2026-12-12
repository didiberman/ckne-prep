#!/usr/bin/env python3
"""The external invoicing API (runs in network namespace "api" as 172.18.250.10:8000).
Its firewall only accepts the approved source IP 172.18.250.42."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

APPROVED = "172.18.250.42"


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        src = self.client_address[0]
        if src == APPROVED:
            code, body = 200, "Access granted\n"
        else:
            code, body = 403, "Access denied: %s is not the approved source IP\n" % src
        self.send_response(code)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body.encode())


ThreadingHTTPServer(("172.18.250.10", 8000), Handler).serve_forever()
