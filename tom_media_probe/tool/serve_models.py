#!/usr/bin/env python3
"""Serves a model folder to the probe's web build, with the CORS header the
browser needs for a page on another port.

    python3 tool/serve_models.py <model folder> [port, default 8765]

The probe in the browser fetches `http://localhost:8765/<model files>` and
writes them into the engine's in-memory file system.
"""
import functools
import http.server
import sys


class Handler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Access-Control-Allow-Origin', '*')
        super().end_headers()

    def log_message(self, *args):
        pass


def main():
    folder = sys.argv[1]
    port = int(sys.argv[2]) if len(sys.argv) > 2 else 8765
    handler = functools.partial(Handler, directory=folder)
    http.server.ThreadingHTTPServer(('127.0.0.1', port), handler).serve_forever()


if __name__ == '__main__':
    main()
