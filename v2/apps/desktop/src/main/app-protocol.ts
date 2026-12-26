/**
 * `app://` custom protocol handler, RFC 9110 Range/HEAD serving, and path resolution
 * extracted from `index.ts` to keep `index.ts` well below the 800 LOC soft cap.
 */

import fs from "node:fs";
import path from "node:path";
import { Readable } from "node:stream";
import { app, protocol } from "electron";
import { SPIKE_HTML, SPIKE_SCRIPT } from "./spike-runner.js";

const MIME_TYPES: Readonly<Record<string, string>> = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".cjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".wasm": "application/wasm",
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
};

export function resolveAssetsRoot(): string {
  if (app.isPackaged) {
    return path.join(process.resourcesPath, "assets");
  }
  return path.resolve(__dirname, "../../../../../assets");
}

export function resolveWebDistRoot(): string {
  if (app.isPackaged) {
    const insideAsar = path.join(app.getAppPath(), "web-dist");
    if (fs.existsSync(insideAsar)) {
      return insideAsar;
    }
    return path.join(process.resourcesPath, "web-dist");
  }
  return path.resolve(__dirname, "../../../web/dist");
}

export function resolveY200FixturePath(): string | null {
  if (!app.isPackaged) {
    const override = process.env["TTD_Y200_FIXTURE"];
    if (typeof override === "string" && override.length > 0 && fs.existsSync(override)) {
      return path.resolve(override);
    }
  }
  const candidate = app.isPackaged
    ? path.join(process.resourcesPath, "fixtures", "y200_prestate.json")
    : path.resolve(__dirname, "../../../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
  return fs.existsSync(candidate) ? candidate : null;
}

type SafeFileResult = { ok: true; path: string } | { ok: false; status: 400 | 403 };

function resolveSafeFile(baseDir: string, relativePath: string): SafeFileResult {
  const normalizedBase = path.resolve(baseDir);
  let decoded: string;
  try {
    decoded = decodeURIComponent(relativePath).replace(/^\/+/, "");
  } catch {
    return { ok: false, status: 400 };
  }
  const resolved = path.resolve(normalizedBase, decoded);
  if (resolved !== normalizedBase && !resolved.startsWith(normalizedBase + path.sep)) {
    return { ok: false, status: 403 };
  }
  try {
    const realBase = fs.realpathSync(normalizedBase);
    const realTarget = fs.realpathSync(resolved);
    if (realTarget !== realBase && !realTarget.startsWith(realBase + path.sep)) {
      return { ok: false, status: 403 };
    }
    return { ok: true, path: realTarget };
  } catch (err: unknown) {
    if ((err as NodeJS.ErrnoException)?.code === "ENOENT") {
      // Missing files fall through to serveFileWithRange -> 404.
      return { ok: true, path: resolved };
    }
    return { ok: false, status: 403 };
  }
}

function toWebReadableStream(stream: fs.ReadStream): ReadableStream<Uint8Array> {
  return Readable.toWeb(stream) as ReadableStream<Uint8Array>;
}

/** Serves static files with RFC 9110 Range validation (`bytes=-` -> 416) and stream-free HEAD. */
export function serveFileWithRange(request: Request, filePath: string): Response {
  if (request.method !== "GET" && request.method !== "HEAD") {
    return new Response("Method Not Allowed", {
      status: 405,
      headers: { Allow: "GET, HEAD" },
    });
  }
  let stat: fs.Stats;
  try {
    stat = fs.statSync(filePath);
  } catch {
    return new Response("Not Found", { status: 404 });
  }
  if (!stat.isFile()) {
    return new Response("Not Found", { status: 404 });
  }

  const ext = path.extname(filePath).toLowerCase();
  const contentType = MIME_TYPES[ext] ?? "application/octet-stream";
  const totalSize = stat.size;
  const rangeHeader = request.headers.get("range");

  if (rangeHeader !== null && !rangeHeader.includes(",")) {
    const match = /^bytes=(\d*)-(\d*)$/.exec(rangeHeader.trim());
    if (match === null) {
      return new Response("Range Not Satisfiable", {
        status: 416,
        headers: { "Content-Range": `bytes */${totalSize}` },
      });
    }
    const startRaw = match[1] ?? "";
    const endRaw = match[2] ?? "";
    if (startRaw === "" && endRaw === "") {
      return new Response("Range Not Satisfiable", {
        status: 416,
        headers: { "Content-Range": `bytes */${totalSize}` },
      });
    }
    let start: number;
    let end: number;

    if (startRaw === "" && endRaw !== "") {
      const suffixLength = Number.parseInt(endRaw, 10);
      if (!Number.isFinite(suffixLength) || suffixLength <= 0) {
        return new Response("Range Not Satisfiable", {
          status: 416,
          headers: { "Content-Range": `bytes */${totalSize}` },
        });
      }
      start = Math.max(totalSize - suffixLength, 0);
      end = totalSize - 1;
    } else {
      start = startRaw === "" ? 0 : Number.parseInt(startRaw, 10);
      end = endRaw === "" ? totalSize - 1 : Math.min(Number.parseInt(endRaw, 10), totalSize - 1);
    }

    if (
      !Number.isFinite(start) ||
      !Number.isFinite(end) ||
      start < 0 ||
      start > end ||
      start >= totalSize
    ) {
      return new Response("Range Not Satisfiable", {
        status: 416,
        headers: { "Content-Range": `bytes */${totalSize}` },
      });
    }

    const chunkSize = end - start + 1;
    const headers = {
      "Content-Type": contentType,
      "Accept-Ranges": "bytes",
      "Content-Range": `bytes ${start}-${end}/${totalSize}`,
      "Content-Length": String(chunkSize),
    };
    if (request.method === "HEAD") {
      return new Response(null, { status: 206, headers });
    }
    return new Response(toWebReadableStream(fs.createReadStream(filePath, { start, end })), {
      status: 206,
      headers,
    });
  }

  const headers = {
    "Content-Type": contentType,
    "Accept-Ranges": "bytes",
    "Content-Length": String(totalSize),
  };
  if (request.method === "HEAD") {
    return new Response(null, { status: 200, headers });
  }
  return new Response(toWebReadableStream(fs.createReadStream(filePath)), {
    status: 200,
    headers,
  });
}

export function registerAppProtocol(isSpikeMode: boolean): void {
  const assetsRoot = resolveAssetsRoot();
  const webDistRoot = resolveWebDistRoot();

  protocol.handle("app", (request: Request): Response => {
    let url: URL;
    try {
      url = new URL(request.url);
    } catch {
      return new Response("Bad Request", { status: 400 });
    }

    if (url.hostname !== "local" && url.hostname !== "assets") {
      return new Response("Forbidden", { status: 403 });
    }

    if (url.hostname === "local" && url.pathname === "/fixtures/y200_prestate.json") {
      const fixturePath = resolveY200FixturePath();
      if (fixturePath === null) {
        return new Response("Not Found", { status: 404 });
      }
      return serveFileWithRange(request, fixturePath);
    }

    if (url.hostname === "assets") {
      const target = resolveSafeFile(assetsRoot, url.pathname);
      if (!target.ok) {
        return new Response(target.status === 400 ? "Bad Request" : "Forbidden", {
          status: target.status,
        });
      }
      return serveFileWithRange(request, target.path);
    }

    if (url.pathname.startsWith("/assets/")) {
      const subPath = url.pathname.slice("/assets/".length);
      const webAssetTarget = resolveSafeFile(webDistRoot, url.pathname);
      if (webAssetTarget.ok) {
        try {
          if (fs.statSync(webAssetTarget.path).isFile()) {
            return serveFileWithRange(request, webAssetTarget.path);
          }
        } catch {
          // Fall through to repo assetsRoot.
        }
      }
      const target = resolveSafeFile(assetsRoot, subPath);
      if (!target.ok) {
        return new Response(target.status === 400 ? "Bad Request" : "Forbidden", {
          status: target.status,
        });
      }
      return serveFileWithRange(request, target.path);
    }

    if (isSpikeMode && url.hostname === "local") {
      if (url.pathname === "/__spike__.html" || url.pathname === "/") {
        return new Response(SPIKE_HTML, {
          status: 200,
          headers: { "Content-Type": "text/html; charset=utf-8" },
        });
      }
      if (url.pathname === "/__spike__.js") {
        return new Response(SPIKE_SCRIPT, {
          status: 200,
          headers: { "Content-Type": "text/javascript; charset=utf-8" },
        });
      }
    }

    const relPath = url.pathname === "/" ? "index.html" : url.pathname;
    const target = resolveSafeFile(webDistRoot, relPath);
    if (!target.ok) {
      return new Response(target.status === 400 ? "Bad Request" : "Forbidden", {
        status: target.status,
      });
    }
    return serveFileWithRange(request, target.path);
  });
}
