"""Preview server, v1 Godot capture, v2 Playwright capture, and contact-sheet stitching
extracted from `compare_v1_v2.py`."""
from __future__ import annotations

import http.server
import json
import mimetypes
import os
import pathlib
import re
import signal
import socket
import socketserver
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from typing import Any

from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
V2_ROOT = REPO_ROOT / "v2"
WEB_ROOT = V2_ROOT / "apps" / "web"

MATCHED_SCREENS: list[dict[str, str]] = [
    {"id": "map", "title": "Map + Rosewood HUD", "v1_target": "map", "v1_file": "01_map.png"},
    {"id": "character", "title": "Character / StatSheet", "v1_target": "character", "v1_file": "02_character.png"},
    {"id": "dao_do", "title": "Dao Do (8,066-node Constellation)", "v1_target": "dao_do", "v1_file": "03_dao_do.png"},
    {"id": "combat", "title": "Combat / Fight P4a + Formation", "v1_target": "combat", "v1_file": "04_combat.png"},
    {"id": "sect", "title": "Sect Overview & Roster", "v1_target": "sect", "v1_file": "05_sect.png"},
    {"id": "market", "title": "Local Market", "v1_target": "market", "v1_file": "06_market.png"},
    {"id": "wiki", "title": "Wiki / Dao Codex (F1)", "v1_target": "wiki", "v1_file": "07_wiki.png"},
]


def _now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _read_json(path: pathlib.Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def _write_json(path: pathlib.Path, obj: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(obj, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")


def _run(
    cmd: list[str],
    *,
    cwd: pathlib.Path | None = None,
    env: dict[str, str] | None = None,
    timeout: int | None = None,
    check: bool = True,
) -> tuple[subprocess.CompletedProcess[str], float]:
    t0 = time.perf_counter()
    proc = subprocess.run(
        cmd,
        cwd=str(cwd) if cwd else None,
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )
    elapsed_s = time.perf_counter() - t0
    if check and proc.returncode != 0:
        raise RuntimeError(
            f"Command failed (rc={proc.returncode}): {' '.join(cmd)}\n"
            f"STDOUT:\n{proc.stdout[-2500:]}\nSTDERR:\n{proc.stderr[-2500:]}"
        )
    return proc, elapsed_s


def oracle_git_status(oracle_root: pathlib.Path) -> dict[str, Any]:
    head_p, _ = _run(["git", "-C", str(oracle_root), "rev-parse", "--short", "HEAD"], check=False)
    stat_p, _ = _run(["git", "-C", str(oracle_root), "status", "--porcelain"], check=False)
    porcelain = stat_p.stdout.strip()
    return {
        "path": str(oracle_root),
        "head": head_p.stdout.strip(),
        "clean": porcelain == "",
        "porcelain": porcelain,
    }


def _pick_free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.bind(("127.0.0.1", 0))
        return int(sock.getsockname()[1])


def wait_http_ok(
    url: str,
    timeout_s: float = 25.0,
    proc: subprocess.Popen[str] | None = None,
) -> None:
    deadline = time.time() + timeout_s
    last_err = ""
    while time.time() < deadline:
        if proc is not None and proc.poll() is not None:
            stderr = ""
            if proc.stderr is not None:
                stderr = proc.stderr.read()[-1000:]
            raise RuntimeError(f"Preview server exited early (rc={proc.returncode}): {stderr}")
        try:
            with urllib.request.urlopen(url, timeout=2.0) as resp:
                if 200 <= resp.status < 400:
                    return
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            last_err = str(exc)
        time.sleep(0.25)
    raise RuntimeError(f"Timed out waiting for {url}: {last_err}")


def kill_proc_tree(proc: subprocess.Popen[str]) -> None:
    if proc.poll() is not None:
        return
    if sys.platform == "win32":
        subprocess.run(
            ["taskkill", "/F", "/T", "/PID", str(proc.pid)],
            capture_output=True,
            check=False,
        )
        try:
            proc.wait(timeout=8)
        except subprocess.TimeoutExpired:
            proc.kill()
        return
    try:
        os.killpg(os.getpgid(proc.pid), signal.SIGTERM)
    except ProcessLookupError:
        return
    try:
        proc.wait(timeout=8)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
        except ProcessLookupError:
            return
        try:
            proc.wait(timeout=8)
        except subprocess.TimeoutExpired:
            proc.kill()


def _parse_resolution(resolution: str) -> tuple[int, int]:
    m = re.fullmatch(r"(\d+)x(\d+)", resolution.strip())
    if not m:
        raise ValueError(f"Invalid resolution '{resolution}', expected WIDTHxHEIGHT (e.g. 1280x720)")
    return int(m.group(1)), int(m.group(2))


def _capture_v1_godot(
    evidence_dir: pathlib.Path,
    oracle_root: pathlib.Path,
    godot_bin: pathlib.Path,
    resolution: str = "1280x720",
) -> dict[str, Any]:
    v1_dir = evidence_dir / "v1"
    v1_dir.mkdir(parents=True, exist_ok=True)
    targets = ",".join(s["v1_target"] for s in MATCHED_SCREENS)
    log_path = v1_dir / "capture.jsonl"
    cmd = [
        str(godot_bin),
        "--windowed",
        "--resolution", resolution,
        "--path", str(oracle_root),
        "-s", "res://tools/qa/capture_screen.gd",
        "--",
        f"--targets={targets}",
        f"--res={resolution}",
        "--locale=en",
        "--seed=7",
        "--wait-frames=10",
        f"--out={v1_dir}",
        f"--log={log_path}",
    ]
    print(f"[visuals] Launching ONE batched v1 Godot capture ({resolution}): targets={targets}...")
    with tempfile.TemporaryDirectory(prefix="ttd-v1-appdata-") as tmp_appdata:
        # RC15-6-23: isolate the user-data root on every OS (APPDATA on Windows, XDG_DATA_HOME on
        # Linux, HOME/Library on macOS) so the capture never touches the developer's real saves.
        env = {
            **os.environ,
            "TTD_DISABLE_DATA_CACHE": "1",
            "APPDATA": tmp_appdata,
            "XDG_DATA_HOME": str(pathlib.Path(tmp_appdata) / "xdg-data"),
            "HOME": tmp_appdata,
        }
        proc, wall_s = _run(cmd, env=env, timeout=240, check=False)
    (v1_dir / "godot_stdout.log").write_text(proc.stdout + "\n" + proc.stderr, encoding="utf-8", newline="\n")
    if proc.returncode != 0:
        raise RuntimeError(
            f"v1 capture_screen.gd failed (rc={proc.returncode}). See {v1_dir / 'godot_stdout.log'}\n"
            f"TAIL:\n{(proc.stdout + proc.stderr)[-2000:]}"
        )

    shots: dict[str, Any] = {}
    for scr in MATCHED_SCREENS:
        p = v1_dir / scr["v1_file"]
        if not p.is_file() or p.stat().st_size == 0:
            raise RuntimeError(f"Missing or empty v1 screenshot: {p}")
        with Image.open(p) as im:
            shots[scr["id"]] = {
                "path": str(p),
                "width": im.width,
                "height": im.height,
                "bytes": p.stat().st_size,
            }

    audit_path = v1_dir / "audit-summary.json"
    audit_summary = _read_json(audit_path) if audit_path.is_file() else None
    return {
        "ok": True,
        "wall_s": round(wall_s, 3),
        "shots": shots,
        "audit_summary": audit_summary,
    }


def _start_dist_preview_server(port: int) -> tuple[socketserver.ThreadingTCPServer, threading.Thread, int]:
    """Serves built v2/apps/web/dist/ FIRST, falling back to repo assets/ and fixtures/y200_prestate.json."""
    dist_root = (WEB_ROOT / "dist").resolve()
    assets_root = (REPO_ROOT / "assets").resolve()
    y200_path = (V2_ROOT / "tests" / "sim-oracle-tests" / "fixtures" / "y200_prestate.json").resolve()
    mime_map = {
        ".html": "text/html; charset=utf-8",
        ".js": "application/javascript; charset=utf-8",
        ".mjs": "application/javascript; charset=utf-8",
        ".css": "text/css; charset=utf-8",
        ".wasm": "application/wasm",
        ".json": "application/json; charset=utf-8",
        ".png": "image/png",
        ".jpg": "image/jpeg",
        ".jpeg": "image/jpeg",
        ".webp": "image/webp",
        ".svg": "image/svg+xml",
        ".ogg": "audio/ogg",
        ".mp3": "audio/mpeg",
        ".wav": "audio/wav",
        ".ttf": "font/ttf",
        ".otf": "font/otf",
        ".woff2": "font/woff2",
    }

    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
            return

        def _send_file(self, fp: pathlib.Path, head_only: bool = False) -> None:
            size = fp.stat().st_size
            ctype = mime_map.get(fp.suffix.lower()) or mimetypes.guess_type(str(fp))[0] or "application/octet-stream"
            rng = self.headers.get("Range")
            if rng is not None and "," not in rng:
                m = re.match(r"^bytes=(\d*)-(\d*)$", rng.strip())
                start = -1
                end = -1
                if m and (m.group(1) or m.group(2)):
                    if not m.group(1) and m.group(2):
                        suffix_len = int(m.group(2))
                        if suffix_len > 0 and size > 0:
                            start = max(size - suffix_len, 0)
                            end = size - 1
                    else:
                        start = int(m.group(1))
                        end = min(int(m.group(2)), size - 1) if m.group(2) else size - 1
                if 0 <= start <= end < size:
                    length = end - start + 1
                    self.send_response(206)
                    self.send_header("Content-Type", ctype)
                    self.send_header("Accept-Ranges", "bytes")
                    self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
                    self.send_header("Content-Length", str(length))
                    self.end_headers()
                    if not head_only:
                        with fp.open("rb") as fh:
                            fh.seek(start)
                            self.wfile.write(fh.read(length))
                    return
                self.send_response(416)
                self.send_header("Content-Range", f"bytes */{size}")
                self.end_headers()
                return
            self.send_response(200)
            self.send_header("Content-Type", ctype)
            self.send_header("Accept-Ranges", "bytes")
            self.send_header("Content-Length", str(size))
            self.end_headers()
            if not head_only:
                with fp.open("rb") as fh:
                    while True:
                        chunk = fh.read(65536)
                        if not chunk:
                            break
                        self.wfile.write(chunk)

        def _handle(self, head_only: bool) -> None:
            raw_path = urllib.parse.urlsplit(self.path).path
            decoded = urllib.parse.unquote(raw_path)
            if decoded == "/fixtures/y200_prestate.json" and y200_path.is_file():
                self._send_file(y200_path, head_only=head_only)
                return
            rel = decoded.lstrip("/") or "index.html"
            cand_dist = (dist_root / rel).resolve()
            if (cand_dist == dist_root or str(cand_dist).startswith(str(dist_root) + os.sep)) and cand_dist.is_file():
                self._send_file(cand_dist, head_only=head_only)
                return
            if decoded.startswith("/assets/"):
                sub = decoded[len("/assets/"):].lstrip("/")
                cand_asset = (assets_root / sub).resolve()
                if (cand_asset == assets_root or str(cand_asset).startswith(str(assets_root) + os.sep)) and cand_asset.is_file():
                    self._send_file(cand_asset, head_only=head_only)
                    return
            if not decoded.startswith("/assets/") and (dist_root / "index.html").is_file():
                self._send_file(dist_root / "index.html", head_only=head_only)
                return
            self.send_response(404)
            self.end_headers()

        def do_GET(self) -> None:  # noqa: N802
            self._handle(head_only=False)

        def do_HEAD(self) -> None:  # noqa: N802
            self._handle(head_only=True)

    class ReusableServer(socketserver.ThreadingTCPServer):
        allow_reuse_address = True
        daemon_threads = True

    srv = ReusableServer(("127.0.0.1", port), Handler)
    bound_port = int(srv.server_address[1])
    th = threading.Thread(target=srv.serve_forever, daemon=True)
    th.start()
    return srv, th, bound_port


def _wait_cdp_ws_url(
    stderr_lines: list[str],
    timeout_s: float = 30.0,
    proc: subprocess.Popen[str] | None = None,
) -> str:
    deadline = time.time() + timeout_s
    while time.time() < deadline:
        for line in list(stderr_lines):
            m = re.search(r"DevTools listening on (ws://\S+)", line)
            if m:
                return m.group(1)
        # RC15-6-23: fail fast when Electron died instead of stalling for the full timeout.
        if proc is not None and proc.poll() is not None:
            tail = "".join(stderr_lines)[-1000:]
            raise RuntimeError(f"Electron exited early (rc={proc.returncode}): {tail}")
        time.sleep(0.1)
    raise RuntimeError("Timed out waiting for Electron DevTools WebSocket URL")


def _capture_v2_electron(
    evidence_dir: pathlib.Path,
    resolution: str = "1280x720",
) -> dict[str, Any]:
    v2_dir = evidence_dir / "v2"
    v2_dir.mkdir(parents=True, exist_ok=True)
    packed_dir = V2_ROOT / "apps" / "desktop" / "dist" / "packed"
    if sys.platform == "win32":
        exe_path = packed_dir / "win-unpacked" / "Ten Thousand Daos.exe"
    elif sys.platform == "darwin":
        app_bundle = packed_dir / "darwin-unpacked" / "Ten Thousand Daos.app"
        mac_electron = app_bundle / "Contents" / "MacOS" / "Electron"
        mac_named = app_bundle / "Contents" / "MacOS" / "Ten Thousand Daos"
        exe_path = mac_electron if mac_electron.is_file() else (mac_named if mac_named.is_file() else packed_dir / "darwin-unpacked" / "Ten Thousand Daos")
    else:
        exe_path = packed_dir / f"{sys.platform}-unpacked" / "Ten Thousand Daos"
    if not exe_path.is_file():
        raise FileNotFoundError(f"Packaged Electron executable missing: {exe_path}")
    # RC15-6-13: retail builds ignore TTD_USER_DATA_DIR, so launching one would write to the real saves.
    resources = exe_path.parent.parent / "Resources" if sys.platform == "darwin" else exe_path.parent / "resources"
    if not (resources / "fixtures" / "y200_prestate.json").is_file():
        raise FileNotFoundError(
            "Packaged build has no smoke fixtures; re-run `node scripts/pack-dir.mjs --with-smoke-fixtures`."
        )
    width, height = _parse_resolution(resolution)
    stderr_lines: list[str] = []
    with tempfile.TemporaryDirectory(prefix="ttd-v2-electron-vis-") as tmp_ud:
        env = {**os.environ, "TTD_USER_DATA_DIR": tmp_ud, "TTD_ALLOW_PACKAGED_SMOKE": "1"}
        env.pop("ELECTRON_RUN_AS_NODE", None)
        proc = subprocess.Popen(
            [str(exe_path), "--remote-debugging-port=0"],
            cwd=str(exe_path.parent),
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            start_new_session=(sys.platform != "win32"),
        )
        def _drain() -> None:
            assert proc.stderr is not None
            for ln in proc.stderr:
                stderr_lines.append(ln)
        t = threading.Thread(target=_drain, daemon=True)
        t.start()
        try:
            ws_url = _wait_cdp_ws_url(stderr_lines, timeout_s=30.0, proc=proc)
            script_path = v2_dir / "_capture_v2_electron.mjs"
            pw_entry = (WEB_ROOT / "node_modules" / "@playwright" / "test" / "index.mjs").as_uri()
            mjs = _build_capture_mjs(pw_entry, 0, v2_dir, width, height, cdp_url=ws_url)
            script_path.write_text(mjs, encoding="utf-8", newline="\n")
            pw_proc, wall_s = _run(["node", str(script_path)], cwd=WEB_ROOT, timeout=240, check=False)
            (v2_dir / "playwright_stdout.log").write_text(pw_proc.stdout + "\n" + pw_proc.stderr, encoding="utf-8", newline="\n")
            if pw_proc.returncode != 0:
                raise RuntimeError(
                    f"v2 Electron capture failed (rc={pw_proc.returncode}). See {v2_dir / 'playwright_stdout.log'}\n"
                    f"TAIL:\n{(pw_proc.stdout + pw_proc.stderr)[-2000:]}"
                )
            summary = _read_json(v2_dir / "capture_v2.json")
            summary["wall_s"] = round(wall_s, 3)
            summary["served_via"] = "packaged-electron"
            return summary
        finally:
            kill_proc_tree(proc)


def _capture_v2_playwright(
    evidence_dir: pathlib.Path, port: int, resolution: str = "1280x720"
) -> dict[str, Any]:
    width, height = _parse_resolution(resolution)
    v2_dir = evidence_dir / "v2"
    v2_dir.mkdir(parents=True, exist_ok=True)
    dist_index = WEB_ROOT / "dist" / "index.html"
    if not dist_index.is_file():
        raise FileNotFoundError(f"Built web dist missing: {dist_index}")

    listen_port = port if port > 0 else _pick_free_port()
    active_port = listen_port
    dist_html = dist_index.read_text(encoding="utf-8")
    m_bundle = re.search(r'src="(/assets/[^"]+\.js)"', dist_html)
    bundle_path = m_bundle.group(1) if m_bundle else None
    vite_js = WEB_ROOT / "node_modules" / "vite" / "bin" / "vite.js"

    server_proc: subprocess.Popen[str] | None = None
    py_server: socketserver.ThreadingTCPServer | None = None
    vite_probe: dict[str, Any] = {"checked": False}
    use_fallback = False

    try:
        if vite_js.is_file():
            server_cmd = [
                "node", str(vite_js), "preview",
                "--port", str(listen_port), "--strictPort", "--host", "127.0.0.1",
            ]
            print(f"[visuals] Starting v2 vite preview on http://127.0.0.1:{listen_port} ...")
            server_proc = subprocess.Popen(
                server_cmd,
                cwd=str(WEB_ROOT),
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                encoding="utf-8",
                errors="replace",
                start_new_session=(sys.platform != "win32"),
            )
            wait_http_ok(f"http://127.0.0.1:{listen_port}/", timeout_s=25.0, proc=server_proc)
            if bundle_path:
                try:
                    with urllib.request.urlopen(f"http://127.0.0.1:{listen_port}{bundle_path}", timeout=3.0) as resp:
                        status = resp.status
                except urllib.error.HTTPError as exc:
                    status = exc.code
                vite_probe = {
                    "checked": True,
                    "bundle_path": bundle_path,
                    "http_status": status,
                    "shadowed": status == 404,
                }
                if status == 404:
                    print(
                        f"[visuals] DETECTED vite preview shadowing bug: {bundle_path} returned HTTP 404. "
                        "Switching to dist-first preview server on a fresh ephemeral port..."
                    )
                    kill_proc_tree(server_proc)
                    server_proc = None
                    use_fallback = True
        else:
            use_fallback = True

        if use_fallback:
            py_server, _, active_port = _start_dist_preview_server(0)
            wait_http_ok(f"http://127.0.0.1:{active_port}/", timeout_s=15.0)

        script_path = v2_dir / "_capture_v2.mjs"
        pw_entry = (WEB_ROOT / "node_modules" / "@playwright" / "test" / "index.mjs").as_uri()
        mjs = _build_capture_mjs(pw_entry, active_port, v2_dir, width, height)
        script_path.write_text(mjs, encoding="utf-8", newline="\n")

        proc, wall_s = _run(["node", str(script_path)], cwd=WEB_ROOT, timeout=240, check=False)
        (v2_dir / "playwright_stdout.log").write_text(proc.stdout + "\n" + proc.stderr, encoding="utf-8", newline="\n")
        if proc.returncode != 0:
            raise RuntimeError(
                f"v2 Playwright capture failed (rc={proc.returncode}). See {v2_dir / 'playwright_stdout.log'}\n"
                f"TAIL:\n{(proc.stdout + proc.stderr)[-2000:]}"
            )
        summary = _read_json(v2_dir / "capture_v2.json")
        summary["wall_s"] = round(wall_s, 3)
        summary["vite_preview_probe"] = vite_probe
        summary["served_via"] = "dist-first-preview-fallback" if use_fallback else "vite-preview"
        return summary
    finally:
        if server_proc is not None:
            print(f"[visuals] Stopping v2 vite preview (pid={server_proc.pid})...")
            kill_proc_tree(server_proc)
        if py_server is not None:
            print(f"[visuals] Stopping dist-first preview server on port {active_port}...")
            py_server.shutdown()
            py_server.server_close()


def _build_capture_mjs(
    pw_entry: str,
    port: int,
    v2_dir: pathlib.Path,
    width: int = 1280,
    height: int = 720,
    cdp_url: str | None = None,
) -> str:
    expected_transport = "electron" if cdp_url else "wasm-worker"
    connect_js = (
        f'const cdpPort = new URL({json.dumps(cdp_url)}).port;\n'
        'const waitAppPage = async () => {\n'
        '  const deadline = Date.now() + 30000;\n'
        '  while (Date.now() < deadline) {\n'
        '    try {\n'
        '      const res = await fetch(`http://127.0.0.1:${cdpPort}/json/list`);\n'
        '      if (res.ok) {\n'
        '        const targets = await res.json();\n'
        '        if (Array.isArray(targets) && targets.some((t) => t && t.type === "page" && typeof t.url === "string" && t.url.startsWith("app://local/"))) {\n'
        '          return;\n'
        '        }\n'
        '      }\n'
        '    } catch {}\n'
        '    await new Promise((r) => setTimeout(r, 100));\n'
        '  }\n'
        '  throw new Error("Timed out waiting for Electron app://local/ CDP target");\n'
        '};\n'
        'await waitAppPage();\n'
        f'const browser = await chromium.connectOverCDP({json.dumps(cdp_url)});\n'
        f'const context = browser.contexts()[0];\n'
        'if (!context) throw new Error("Electron CDP returned no browser context");\n'
        'let page = null;\n'
        'const pageDeadline = Date.now() + 15000;\n'
        'while (Date.now() < pageDeadline) {\n'
        '  page = context.pages().find((p) => p.url().startsWith("app://local/")) ?? null;\n'
        '  if (page) break;\n'
        '  await new Promise((r) => setTimeout(r, 100));\n'
        '}\n'
        'if (!page) throw new Error("Timed out locating Electron app://local/ page");\n'
        f'await page.setViewportSize({{ width: {width}, height: {height} }});'
        if cdp_url
        else (
            'const browser = await chromium.launch({\n'
            '  headless: true,\n'
            '  args: [\n'
            '    "--headless=new",\n'
            '    "--enable-unsafe-swiftshader",\n'
            '    "--use-gl=angle",\n'
            '    "--use-angle=swiftshader-webgl",\n'
            '    "--js-flags=--expose-gc",\n'
            '  ],\n'
            '});\n'
            f'const context = await browser.newContext({{ viewport: {{ width: {width}, height: {height} }} }});\n'
            'const page = await context.newPage();'
        )
    )
    goto_js = "" if cdp_url else '  await page.goto(baseUrl, { waitUntil: "domcontentloaded" });'
    return f"""
import fs from "node:fs";
import path from "node:path";
import {{ chromium }} from "{pw_entry}";

const baseUrl = {json.dumps(cdp_url if cdp_url else f"http://127.0.0.1:{port}/?e2e=1")};
const outDir = {json.dumps(str(v2_dir))};
const summaryPath = path.join(outDir, "capture_v2.json");

const WEBGL_ERR = /webgl|three\\.webgl|shader error|gl_invalid|context lost|could not compile shader/i;
const BENIGN_PERF = /GPU stall due to ReadPixels/i;

{connect_js}

const consoleErrors = [];
const webglWarnings = [];
const pageErrors = [];
const shots = {{}};

try {{
  page.setDefaultTimeout(45000);
  page.on("console", (msg) => {{
    const text = msg.text();
    if (msg.type() === "error") consoleErrors.push(text);
    else if (msg.type() === "warning" && WEBGL_ERR.test(text) && !BENIGN_PERF.test(text)) webglWarnings.push(text);
  }});
  page.on("pageerror", (err) => pageErrors.push(err.message));

  const tBoot = Date.now();
{goto_js}
  await page.getByTestId("stat-transport").waitFor({{ state: "visible" }});
  await page.waitForFunction(() => {{
    const el = document.querySelector('[data-testid="stat-transport"]');
    return el && el.textContent && el.textContent.trim() === {json.dumps(expected_transport)};
  }}, {{ timeout: 30000 }});

  await page.getByTestId("btn-import-y200").click();
  await page.waitForFunction(() => {{
    const el = document.querySelector('[data-testid="stat-living"]');
    const n = Number((el?.textContent ?? "").replace(/,/g, "").trim());
    return Number.isFinite(n) && n > 0;
  }}, {{ timeout: 45000 }});
  await page.waitForTimeout(700);
  const bootMs = Date.now() - tBoot;

  const snap = async (id, extraMeta = {{}}) => {{
    const t0 = Date.now();
    const file = path.join(outDir, `${{id}}.png`);
    const buf = await page.screenshot({{ path: file, fullPage: false, timeout: 25000 }});
    const metrics = await page.evaluate(async (b64) => {{
      const bin = atob(b64);
      const bytes = new Uint8Array(bin.length);
      for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
      const bmp = await createImageBitmap(new Blob([bytes], {{ type: "image/png" }}));
      const c = document.createElement("canvas");
      c.width = bmp.width; c.height = bmp.height;
      const ctx = c.getContext("2d");
      ctx.drawImage(bmp, 0, 0);
      bmp.close();
      const {{ data, width, height }} = ctx.getImageData(0, 0, c.width, c.height);
      let sum = 0, sumSq = 0, n = 0;
      for (let i = 0; i < data.length; i += 64) {{
        const lum = 0.2126 * data[i] + 0.7152 * data[i+1] + 0.0722 * data[i+2];
        sum += lum; sumSq += lum * lum; n++;
      }}
      const mean = sum / Math.max(n, 1);
      const stdDev = Math.sqrt(Math.max(0, sumSq / Math.max(n, 1) - mean * mean));
      return {{ width, height, meanLum: Number(mean.toFixed(2)), stdDevLum: Number(stdDev.toFixed(2)) }};
    }}, buf.toString("base64"));
    const overflow = await page.evaluate(() => ({{
      scrollWidth: document.documentElement.scrollWidth,
      clientWidth: document.documentElement.clientWidth,
    }}));
    shots[id] = {{
      path: file,
      bytes: buf.byteLength,
      captureMs: Date.now() - t0,
      ...metrics,
      overflowX: overflow.scrollWidth > overflow.clientWidth + 1,
      ...extraMeta,
    }};
    console.log(`V2_SHOT ${{id}} -> ${{file}} (${{metrics.width}}x${{metrics.height}}, ${{buf.byteLength}} B, std=${{metrics.stdDevLum}})`);
  }};

  const openRail = async (id) => {{
    const btn = page.getByTestId(`btn-open-window-${{id}}`);
    if (await btn.isVisible().catch(() => false)) {{
      await btn.click();
      return;
    }}
    await page.getByTestId("btn-rail-more").click();
    const drawerBtn = page.locator(`[data-testid="rail-more-drawer"] [data-testid="btn-open-window-${{id}}"]`);
    await drawerBtn.waitFor({{ state: "visible", timeout: 5000 }});
    await drawerBtn.click();
  }};

  await snap("map", {{ bootMs }});
  await openRail("character");
  await page.getByTestId("character-name").waitFor({{ state: "visible", timeout: 45000 }});
  await page.waitForTimeout(400);
  await snap("character");

  await openRail("sect");
  await page.getByTestId("sect-name").waitFor({{ state: "visible", timeout: 25000 }});
  await page.waitForTimeout(400);
  const sectRows = (await page.getByTestId("sect-roster-virtual").isVisible().catch(() => false))
    ? Number((await page.getByTestId("sect-roster-virtual").getAttribute("data-total-rows")) ?? "0")
    : 0;
  await snap("sect", {{ rosterRows: sectRows }});

  await openRail("market");
  await page.getByTestId("market-name").waitFor({{ state: "visible", timeout: 25000 }});
  await page.waitForTimeout(400);
  await snap("market");

  await page.keyboard.press("F1");
  await page.waitForFunction(() => {{
    const el = document.querySelector('[data-testid="wiki-total"]');
    return el && Number((el.textContent ?? "0").replace(/,/g, "").trim()) > 0;
  }}, {{ timeout: 25000 }});
  await page.waitForTimeout(400);
  const wikiTotal = Number(((await page.getByTestId("wiki-total").textContent()) ?? "0").replace(/,/g, "").trim());
  await snap("wiki", {{ wikiTotal }});
  await page.keyboard.press("Escape");
  await page.waitForTimeout(250);

  await openRail("dao_do");
  await page.getByTestId("dao-do-screen").waitFor({{ state: "visible", timeout: 20000 }});
  await page.waitForFunction(() => {{
    const fn = window.__ttdDaoDoStats;
    if (typeof fn !== "function") return false;
    const s = fn();
    return s.mode === "main" && s.nodeCount === 8066 && s.render.mounted;
  }}, {{ timeout: 60000 }});
  let daoAtlasReady = false;
  try {{
    await page.waitForFunction(() => {{
      const s = window.__ttdDaoDoStats?.();
      return Boolean(s && s.atlasReady === true);
    }}, {{ timeout: 12000 }});
    daoAtlasReady = true;
  }} catch {{
    daoAtlasReady = false;
  }}
  if (daoAtlasReady) {{
    try {{
      await page.getByTestId("dao-loading").waitFor({{ state: "detached", timeout: 3000 }});
    }} catch {{
      // Proceed even if non-blocking corner badge remains visible.
    }}
  }}
  await page.waitForTimeout(300);
  const daoStats = await page.evaluate(() => window.__ttdDaoDoStats?.() ?? null);
  await snap("dao_do", {{ nodeCount: daoStats?.nodeCount, edgeCount: daoStats?.edgeCount, clusterCount: daoStats?.clusterCount, atlasReady: daoStats?.atlasReady ?? daoAtlasReady }});
  await page.keyboard.press("Escape");
  await page.waitForTimeout(250);
  const daoEscClosed = (await page.getByTestId("full-screen-host").count()) === 0;
  if (!daoEscClosed && (await page.getByTestId("btn-fullscreen-back").count()) > 0) {{
    await page.getByTestId("btn-fullscreen-back").click();
    await page.getByTestId("full-screen-host").waitFor({{ state: "detached", timeout: 10000 }});
  }}
  shots["dao_do"].escClosed = daoEscClosed;

  await openRail("fight");
  await page.getByTestId("fight-screen").waitFor({{ state: "visible", timeout: 20000 }});
  await page.getByTestId("fight-loading").waitFor({{ state: "detached", timeout: 60000 }});
  const fightStats = await page.waitForFunction(() => {{
    const fn = window.__ttdFightStats;
    if (typeof fn !== "function") return null;
    const s = fn();
    return s.render.mounted && s.info.durationMs > 0 ? s : null;
  }}, {{ timeout: 25000 }}).then((h) => h.jsonValue());
  const playBtn = page.getByTestId("btn-fight-play-pause");
  if (((await playBtn.textContent()) ?? "").trim() === "Pause") {{
    await playBtn.click();
  }}
  const captureMs = Math.min(fightStats.info.durationMs, Math.max(200, Math.round(fightStats.info.durationMs * 0.55)));
  await page.evaluate((ms) => window.__ttdFightControls?.setTimeMs(ms), captureMs);
  await page.getByTestId("input-fight-scrub").fill(String(captureMs));
  await page.waitForTimeout(500);
  const hasLegacyFightBackOverlap = (await page.getByTestId("btn-fight-back").count()) > 0;
  await snap("combat", {{
    shaderCount: fightStats.info.shaderCount,
    durationMs: fightStats.info.durationMs,
    captureAtMs: captureMs,
    hasLegacyFightBackOverlap,
  }});
  await page.keyboard.press("Escape");
  await page.waitForTimeout(300);
  shots["combat"].escClosed = (await page.getByTestId("full-screen-host").count()) === 0;

  const payload = {{
    ok: true,
    baseUrl,
    bootMs,
    shots,
    consoleErrors,
    webglWarnings,
    pageErrors,
  }};
  fs.writeFileSync(summaryPath, JSON.stringify(payload, null, 2) + "\\n", "utf-8");
}} finally {{
  await browser.close();
}}
"""


def _load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        REPO_ROOT / "assets" / "fonts" / "literata" / "literata_vf.ttf",
        pathlib.Path(r"C:\Windows\Fonts\segoeui.ttf"),
        pathlib.Path(r"C:\Windows\Fonts\arial.ttf"),
    ]
    for fp in candidates:
        if fp.is_file():
            try:
                return ImageFont.truetype(str(fp), size)
            except OSError:
                continue
    return ImageFont.load_default()


def _stitch_contact_sheets(
    evidence_dir: pathlib.Path,
    v1_res: dict[str, Any],
    v2_res: dict[str, Any],
    resolution: str = "1280x720",
    v2_label: str = "built dist/",
) -> list[dict[str, Any]]:
    res_label = resolution.replace("x", "×")
    header_h = 56
    footer_h = 34
    gutter = 12
    pad = 10
    bg = (22, 16, 14)
    bar_bg = (36, 24, 20)
    gilt = (182, 142, 74)
    text_main = (242, 232, 212)
    text_muted = (190, 174, 148)

    font_title = _load_font(22)
    font_label = _load_font(15)
    font_foot = _load_font(13)

    sheets: list[dict[str, Any]] = []
    for scr in MATCHED_SCREENS:
        sid = scr["id"]
        left_p = pathlib.Path(v1_res["shots"][sid]["path"])
        right_p = pathlib.Path(v2_res["shots"][sid]["path"])
        out_p = evidence_dir / f"{sid}_v1_vs_v2.png"

        with Image.open(left_p) as im_l_raw, Image.open(right_p) as im_r_raw:
            im_l = im_l_raw.convert("RGB")
            im_r = im_r_raw.convert("RGB")
            h_img = max(im_l.height, im_r.height)
            total_w = pad + im_l.width + gutter + im_r.width + pad
            total_h = header_h + h_img + footer_h

            canvas = Image.new("RGB", (total_w, total_h), bg)
            draw = ImageDraw.Draw(canvas)

            draw.rectangle([0, 0, total_w, header_h - 1], fill=bar_bg)
            draw.line([0, header_h - 1, total_w, header_h - 1], fill=gilt, width=2)
            draw.rectangle([0, header_h + h_img, total_w, total_h], fill=bar_bg)
            draw.line([0, header_h + h_img, total_w, header_h + h_img], fill=gilt, width=1)

            draw.text((pad + 6, 16), f"LEFT: v1 Godot 4.7.1 (oracle-ref-v1, {res_label})", fill=gilt, font=font_label)
            title_txt = scr["title"]
            tb = draw.textbbox((0, 0), title_txt, font=font_title)
            tw = tb[2] - tb[0]
            draw.text(((total_w - tw) // 2, 13), title_txt, fill=text_main, font=font_title)
            right_lbl = f"RIGHT: v2 Rust + WebGL/React ({v2_label}, {res_label})"
            rb = draw.textbbox((0, 0), right_lbl, font=font_label)
            draw.text((total_w - pad - 6 - (rb[2] - rb[0]), 16), right_lbl, fill=gilt, font=font_label)

            canvas.paste(im_l, (pad, header_h))
            canvas.paste(im_r, (pad + im_l.width + gutter, header_h))
            gx = pad + im_l.width + gutter // 2
            draw.line([gx, header_h, gx, header_h + h_img], fill=gilt, width=2)

            v1_kb = left_p.stat().st_size / 1024.0
            v2_kb = right_p.stat().st_size / 1024.0
            v2_std = v2_res["shots"][sid].get("stdDevLum", "?")
            foot_left = f"v1: {left_p.name} ({im_l.width}×{im_l.height}, {v1_kb:.1f} KiB)  |  seed=7, en"
            foot_right = f"v2: {right_p.name} ({im_r.width}×{im_r.height}, {v2_kb:.1f} KiB, lumσ={v2_std})  |  Y200 live, en"
            draw.text((pad + 6, header_h + h_img + 9), foot_left, fill=text_muted, font=font_foot)
            frb = draw.textbbox((0, 0), foot_right, font=font_foot)
            draw.text((total_w - pad - 6 - (frb[2] - frb[0]), header_h + h_img + 9), foot_right, fill=text_muted, font=font_foot)

            canvas.save(out_p, format="PNG", optimize=True)

        sheets.append(
            {
                "id": sid,
                "title": scr["title"],
                "path": str(out_p),
                "bytes": out_p.stat().st_size,
                "width": total_w,
                "height": total_h,
            }
        )
        print(f"[visuals] Stitched {out_p} ({total_w}x{total_h}, {out_p.stat().st_size} B)")
    return sheets


def run_visuals(
    evidence_dir: pathlib.Path,
    oracle_root: pathlib.Path,
    godot_bin: pathlib.Path,
    port: int,
    resolution: str = "1280x720",
    use_electron: bool = False,
) -> dict[str, Any]:
    _parse_resolution(resolution)
    evidence_dir.mkdir(parents=True, exist_ok=True)
    v1_res = _capture_v1_godot(evidence_dir, oracle_root, godot_bin, resolution=resolution)
    v2_res = (
        _capture_v2_electron(evidence_dir, resolution=resolution)
        if use_electron
        else _capture_v2_playwright(evidence_dir, port, resolution=resolution)
    )
    v2_label = "packaged Electron" if use_electron else "built dist/"
    sheets = _stitch_contact_sheets(evidence_dir, v1_res, v2_res, resolution=resolution, v2_label=v2_label)
    result = {
        "timestamp": _now_iso(),
        "resolution": resolution,
        "v2_target": "electron" if use_electron else "wasm",
        "v1": v1_res,
        "v2": v2_res,
        "contact_sheets": sheets,
        "oracle_git": oracle_git_status(oracle_root),
    }
    _write_json(evidence_dir / "visuals_results.json", result)
    print(f"[visuals] Saved {evidence_dir / 'visuals_results.json'}")
    return result
