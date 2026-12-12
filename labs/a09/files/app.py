#!/usr/bin/env python3
"""Tiny chained HTTP service for lab A-09: answers "<NAME> ok", or calls UPSTREAM and answers
"<NAME> -> <upstream answer>". Forwards the tracing headers so Jaeger shows one trace per request.
Deliberately logs nothing ("the application logs show nothing useful")."""
import os
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

NAME = os.environ["NAME"]
UPSTREAM = os.environ.get("UPSTREAM", "")
TRACE_HEADERS = ["x-request-id", "traceparent", "tracestate", "x-b3-traceid", "x-b3-spanid",
                 "x-b3-parentspanid", "x-b3-sampled", "x-b3-flags", "b3"]


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if not UPSTREAM:
            return self.reply(200, "%s ok" % NAME)
        headers = {h: self.headers[h] for h in TRACE_HEADERS if self.headers.get(h)}
        try:
            with urllib.request.urlopen(urllib.request.Request(UPSTREAM, headers=headers), timeout=5) as r:
                return self.reply(200, "%s -> %s" % (NAME, r.read().decode().strip()))
        except urllib.error.HTTPError as e:
            return self.reply(502, "%s: upstream error %d" % (NAME, e.code))
        except Exception:
            return self.reply(502, "%s: upstream error" % NAME)

    def reply(self, code, body):
        body = (body + "\n").encode()
        self.send_response(code)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


ThreadingHTTPServer(("", 8080), Handler).serve_forever()
