"""Local server for the music review page.

Serves prototypes/audio/ (so /flow/x.mp3 and /review/index.html both work, with HTTP Range
support so seeking is smooth) and a tiny JSON store at /api/store/<name> that keeps your
verdicts and the audio analysis in prototypes/audio/review/data/<name>.json.

Run:  python prototypes/audio/review/serve.py --open     (or double-click start-review.cmd)
      python prototypes/audio/review/serve.py --check    list new/unregistered mp3s and missing art or scores
Page: http://127.0.0.1:8765/review/    Standard library only. Binds to localhost.
"""
import json
import mimetypes
import os
import re
import sys
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)            # prototypes/audio
DATA = os.path.join(HERE, "data")
ARGS = [a for a in sys.argv[1:] if not a.startswith("--")]
PORT = int(ARGS[0]) if ARGS else 8765
URL = f"http://127.0.0.1:{PORT}/review/"
NAME_RE = re.compile(r"^[a-z0-9_-]{1,40}$")


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=ROOT, **kwargs)

    def log_message(self, fmt, *args):  # quiet
        pass

    # ---- JSON store -------------------------------------------------------
    def _store_path(self):
        m = re.match(r"^/api/store/([^/?]+)", self.path)
        if not m or not NAME_RE.match(m.group(1)):
            return None
        return os.path.join(DATA, m.group(1) + ".json")

    def _json(self, code, payload):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    # ---- cover-art upload (used when grabbing art from the Gemini page) -------
    ART_ORIGINS = ("https://gemini.google.com",)

    def _cors(self):
        origin = self.headers.get("Origin", "")
        if origin in self.ART_ORIGINS:
            self.send_header("Access-Control-Allow-Origin", origin)
            self.send_header("Access-Control-Allow-Methods", "POST, OPTIONS")
            self.send_header("Access-Control-Allow-Headers", "Content-Type")
            self.send_header("Access-Control-Allow-Private-Network", "true")

    def do_OPTIONS(self):
        self.send_response(204)
        self._cors()
        self.end_headers()

    def _art_upload(self):
        m = re.match(r"^/api/art/([a-z0-9_-]{1,60})\.jpg$", self.path)
        if not m:
            return False
        length = int(self.headers.get("Content-Length", 0))
        data = self.rfile.read(length)
        if not data.startswith(b"\xff\xd8") or length > 5_000_000:
            body = b'{"error":"not a jpeg"}'
            self.send_response(400)
        else:
            os.makedirs(os.path.join(ROOT, "art"), exist_ok=True)
            with open(os.path.join(ROOT, "art", m.group(1) + ".jpg"), "wb") as f:
                f.write(data)
            body = b'{"ok":true}'
            self.send_response(200)
        self._cors()
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
        return True

    def do_POST(self):
        if self._art_upload():
            return
        path = self._store_path()
        if not path:
            return self._json(404, {"error": "bad store name"})
        length = int(self.headers.get("Content-Length", 0))
        try:
            payload = json.loads(self.rfile.read(length) or b"{}")
        except ValueError:
            return self._json(400, {"error": "invalid json"})
        os.makedirs(DATA, exist_ok=True)
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(payload, f, indent=1, ensure_ascii=False)
        os.replace(tmp, path)
        self._json(200, {"ok": True})

    do_PUT = do_POST

    # ---- static files with Range ------------------------------------------
    def do_GET(self):
        if self.path.startswith("/api/store/"):
            path = self._store_path()
            if not path:
                return self._json(404, {"error": "bad store name"})
            if not os.path.isfile(path):
                return self._json(200, {})
            with open(path, "r", encoding="utf-8") as f:
                return self._json(200, json.load(f))
        if self.path in ("/", ""):
            self.send_response(302)
            self.send_header("Location", "/review/")
            self.end_headers()
            return
        self._serve_file()

    def _serve_file(self):
        p = self.translate_path(self.path.split("?")[0])
        if os.path.isdir(p):
            p = os.path.join(p, "index.html")
        if not os.path.isfile(p):
            return self.send_error(404)
        size = os.path.getsize(p)
        ctype = mimetypes.guess_type(p)[0] or "application/octet-stream"
        start, end, status = 0, size - 1, 200
        rng = self.headers.get("Range")
        if rng:
            m = re.match(r"bytes=(\d*)-(\d*)", rng)
            if m:
                s, e = m.groups()
                if s == "" and e != "":
                    start = max(0, size - int(e))
                else:
                    start = int(s or 0)
                    end = min(int(e), size - 1) if e else size - 1
                status = 206
        if start > end or start >= size:
            self.send_response(416)
            self.send_header("Content-Range", f"bytes */{size}")
            self.end_headers()
            return
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(end - start + 1))
        if status == 206:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        if p.endswith((".html", ".json")):
            self.send_header("Cache-Control", "no-store")
        self.end_headers()
        try:
            with open(p, "rb") as f:
                f.seek(start)
                remaining = end - start + 1
                while remaining > 0:
                    chunk = f.read(min(65536, remaining))
                    if not chunk:
                        break
                    self.wfile.write(chunk)
                    remaining -= len(chunk)
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
            pass


def check():
    """Report what is missing for the review page (new mp3s, art, judge scores)."""
    tracks = json.load(open(os.path.join(HERE, "tracks.json"), encoding="utf-8"))
    registered = {t["file"] for t in tracks}
    on_disk = set()
    for sub in ("gemini", "flow", "elevenlabs"):
        d = os.path.join(ROOT, sub)
        if os.path.isdir(d):
            on_disk |= {f"{sub}/{f}" for f in os.listdir(d) if f.lower().endswith(".mp3")}
    def load(name):
        p = os.path.join(DATA, name + ".json")
        return json.load(open(p, encoding="utf-8")) if os.path.isfile(p) else {}
    analysis, scores = load("analysis_v2"), load("scores")
    new = sorted(on_disk - registered)
    gone = sorted(registered - on_disk)
    no_art = [t["file"] for t in tracks if not os.path.isfile(os.path.join(ROOT, "art", os.path.basename(t["file"])[:-4] + ".jpg"))]
    no_ai = [t["id"] for t in tracks if "gemini_overall" not in scores.get(t["id"], {})]
    print(f"{len(tracks)} tracks registered, {len(on_disk)} mp3 files on disk")
    print("mp3 not in tracks.json (add an entry):", new or "none")
    print("tracks.json entries without an mp3:", gone or "none")
    print("tracks without cover art:", no_art or "none")
    print("tracks without Gemini scores:", no_ai or "none")
    print("tracks not yet analysed in the browser (done automatically on page load):", [t["id"] for t in tracks if t["id"] not in analysis] or "none")


if __name__ == "__main__":
    if "--check" in sys.argv:
        check()
        sys.exit(0)
    os.makedirs(DATA, exist_ok=True)
    try:
        ThreadingHTTPServer.allow_reuse_address = False   # on Windows reuse would let a 2nd copy bind the same port
        srv = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    except OSError:
        print(f"Port {PORT} is busy: the review server is probably already running at {URL}")
        if "--open" in sys.argv:
            import webbrowser
            webbrowser.open(URL)
        sys.exit(0)
    print(f"Music review page: {URL}   (Ctrl+C to stop)")
    if "--open" in sys.argv:
        import threading
        import webbrowser
        threading.Timer(0.8, lambda: webbrowser.open(URL)).start()
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass