#!/usr/bin/env python3
"""Local JSON-RPC shim: accepts plain HTTP POSTs from gnokey on
127.0.0.1:26657 and forwards them to the Onyx RPC over HTTPS through
the egress proxy in $HTTPS_PROXY (gnokey's own TLS dial cannot use
this VM's proxy). Dev/testnet use only."""
import os
import sys
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

UPSTREAM = "https://rpc.onyx.testnets.gno.land:443"
proxy = os.environ.get("HTTPS_PROXY") or os.environ.get("https_proxy")
opener = urllib.request.build_opener(
    urllib.request.ProxyHandler({"https": proxy, "http": proxy})
)


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        body = self.rfile.read(length)
        req = urllib.request.Request(
            UPSTREAM + self.path,
            data=body,
            headers={"Content-Type": self.headers.get("Content-Type", "application/json")},
            method="POST",
        )
        try:
            with opener.open(req, timeout=30) as resp:
                data = resp.read()
                self.send_response(resp.status)
        except urllib.error.HTTPError as e:
            data = e.read()
            self.send_response(e.code)
        except Exception as e:  # upstream hiccup: return a JSON-RPC style error, stay alive
            data = ('{"jsonrpc":"2.0","id":"","error":{"code":-32000,"message":"shim upstream: %s"}}' % e).encode()
            self.send_response(502)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, fmt, *args):
        sys.stderr.write("shim: " + fmt % args + "\n")


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", 26657), Handler).serve_forever()
