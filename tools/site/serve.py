#!/usr/bin/env python3
"""Zero-dependency local HTTP dev server for the Cultivation World Compendium.

Serves the repository root so relative media paths (`../assets`, `../../assets`)
resolve identically to `file://` and repo-mode browsing, and redirects `/` to
`/site/index.html`.

Usage:
  python -I tools/site/serve.py
  python -I tools/site/serve.py --port 9000 --open
"""

from __future__ import annotations

import argparse
import http.server
import mimetypes
import socketserver
import sys
import webbrowser
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]

EXTRA_MIME_TYPES: dict[str, str] = {
    ".wasm": "application/wasm",
    ".js": "application/javascript; charset=utf-8",
    ".mjs": "application/javascript; charset=utf-8",
    ".webp": "image/webp",
    ".svg": "image/svg+xml",
    ".json": "application/json; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".html": "text/html; charset=utf-8",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".woff2": "font/woff2",
}


class CompendiumHandler(http.server.SimpleHTTPRequestHandler):
    """Static file handler rooted at REPO_ROOT with `/site/index.html` redirect."""

    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        **EXTRA_MIME_TYPES,
    }

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(REPO_ROOT), **kwargs)

    def do_GET(self) -> None:  # noqa: N802
        clean_path = self.path.split("?", 1)[0]
        if clean_path in ("/", "/index.html", "/site", "/site/"):
            self.send_response(302)
            self.send_header("Location", "/site/index.html")
            self.end_headers()
            return
        super().do_GET()

    def end_headers(self) -> None:
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()


class ReusableThreadingHTTPServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True


def main(argv: list[str] | None = None) -> int:
    for ext, mime in EXTRA_MIME_TYPES.items():
        mimetypes.add_type(mime, ext)

    parser = argparse.ArgumentParser(description="Serve the static compendium site locally.")
    parser.add_argument("--host", default="127.0.0.1", help="Bind address (default: 127.0.0.1).")
    parser.add_argument("--port", type=int, default=8765, help="Port number (default: 8765).")
    parser.add_argument("--open", action="store_true", help="Open /site/index.html in the default browser.")
    args = parser.parse_args(argv)

    url = f"http://{args.host}:{args.port}/site/index.html"
    try:
        httpd = ReusableThreadingHTTPServer((args.host, args.port), CompendiumHandler)
    except OSError as exc:
        print(f"ERROR: Could not bind {args.host}:{args.port}: {exc}", file=sys.stderr)
        return 1

    print(f"Serving {REPO_ROOT}")
    print(f"Compendium URL: {url}")
    print("Press Ctrl+C to stop.")

    if args.open:
        webbrowser.open(url)

    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.")
    finally:
        httpd.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
