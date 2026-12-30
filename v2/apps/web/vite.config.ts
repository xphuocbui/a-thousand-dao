import fs from "node:fs";
import type { IncomingMessage, ServerResponse } from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";
import react from "@vitejs/plugin-react";
import { defineConfig, type Plugin } from "vite";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const DIST_ASSETS_ROOT = path.resolve(__dirname, "dist/assets");
const REPO_ASSETS_ROOT = path.resolve(__dirname, "../../../assets");
const Y200_FIXTURE_PATH = path.resolve(
  __dirname,
  "../../tests/sim-oracle-tests/fixtures/y200_prestate.json",
);

const ASSET_MIME_TYPES: Readonly<Record<string, string>> = {
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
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
  ".bin": "application/octet-stream",
};

/** Cache-Control policy for `/assets/*` (1h in dev for fast reloads, 1y immutable in preview). */
export function resolveAssetCacheControl(isPreview: boolean): string {
  return isPreview ? "public, max-age=31536000, immutable" : "public, max-age=3600";
}

function isConditionalCacheFresh(req: IncomingMessage, etag: string, mtimeMs: number): boolean {
  const inmHeader = req.headers["if-none-match"];
  const inm = Array.isArray(inmHeader) ? inmHeader[0] : inmHeader;
  if (typeof inm === "string" && inm.trim().length > 0) {
    const tokens = inm.split(",").map((s) => s.trim());
    if (tokens.includes("*") || tokens.includes(etag)) {
      return true;
    }
  }
  const imsHeader = req.headers["if-modified-since"];
  const ims = Array.isArray(imsHeader) ? imsHeader[0] : imsHeader;
  if (typeof ims === "string" && ims.trim().length > 0) {
    const parsedMs = Date.parse(ims);
    const fileSecMs = Math.floor(mtimeMs / 1000) * 1000;
    if (Number.isFinite(parsedMs) && parsedMs >= fileSecMs) {
      return true;
    }
  }
  return false;
}

/**
 * Serves the repository's top-level `assets/` folder at `/assets/*` in dev/preview
 * without duplicating assets, supporting HTTP Range for streamed audio plus
 * `Cache-Control`, `Last-Modified`, `ETag`, and conditional `304 Not Modified`.
 * Under `vite preview`, built bundle files in `dist/assets/` always win first so
 * hashed JS/CSS/WASM chunks are never shadowed with 404s.
 */
export function serveRepoAssetsPlugin(): Plugin {
  const createMiddleware =
    (isPreview: boolean) =>
    (req: IncomingMessage, res: ServerResponse, next: () => void): void => {
      const rawUrl = req.url ?? "";
      const pathname = rawUrl.split("?")[0] ?? "";
      if (pathname === "/fixtures/y200_prestate.json") {
        let fixtureStat: fs.Stats;
        try {
          fixtureStat = fs.statSync(Y200_FIXTURE_PATH);
        } catch {
          res.statusCode = 404;
          res.end("Not Found");
          return;
        }
        if (!fixtureStat.isFile()) {
          res.statusCode = 404;
          res.end("Not Found");
          return;
        }
        res.setHeader("Content-Type", "application/json; charset=utf-8");
        res.setHeader("Content-Length", fixtureStat.size);
        res.statusCode = 200;
        fs.createReadStream(Y200_FIXTURE_PATH).pipe(res);
        return;
      }
      if (!pathname.startsWith("/assets/")) {
        next();
        return;
      }
      let decoded: string;
      try {
        decoded = decodeURIComponent(pathname.slice("/assets/".length));
      } catch {
        res.statusCode = 400;
        res.end("Bad Request");
        return;
      }

      if (isPreview) {
        const distCandidate = path.resolve(DIST_ASSETS_ROOT, decoded);
        if (
          distCandidate !== DIST_ASSETS_ROOT &&
          !distCandidate.startsWith(DIST_ASSETS_ROOT + path.sep)
        ) {
          res.statusCode = 403;
          res.end("Forbidden");
          return;
        }
        try {
          if (fs.statSync(distCandidate).isFile()) {
            next();
            return;
          }
        } catch {
          // Not a built bundle asset — fall back to repository assets/.
        }
      }

      const filePath = path.resolve(REPO_ASSETS_ROOT, decoded);
      if (filePath !== REPO_ASSETS_ROOT && !filePath.startsWith(REPO_ASSETS_ROOT + path.sep)) {
        res.statusCode = 403;
        res.end("Forbidden");
        return;
      }

      let stat: fs.Stats;
      try {
        stat = fs.statSync(filePath);
      } catch {
        res.statusCode = 404;
        res.end("Not Found");
        return;
      }
      if (!stat.isFile()) {
        res.statusCode = 404;
        res.end("Not Found");
        return;
      }

      const ext = path.extname(filePath).toLowerCase();
      const etag = `W/"${stat.size}-${Math.trunc(stat.mtimeMs)}"`;
      const lastModified = stat.mtime.toUTCString();
      res.setHeader("Content-Type", ASSET_MIME_TYPES[ext] ?? "application/octet-stream");
      res.setHeader("Accept-Ranges", "bytes");
      res.setHeader("Cache-Control", resolveAssetCacheControl(isPreview));
      res.setHeader("Last-Modified", lastModified);
      res.setHeader("ETag", etag);

      const rangeHeader = req.headers["range"];
      const rangeValue = Array.isArray(rangeHeader) ? rangeHeader[0] : rangeHeader;
      const method = (req.method ?? "GET").toUpperCase();
      if (
        typeof rangeValue !== "string" &&
        (method === "GET" || method === "HEAD") &&
        isConditionalCacheFresh(req, etag, stat.mtimeMs)
      ) {
        res.statusCode = 304;
        res.end();
        return;
      }
      if (typeof rangeValue === "string") {
        const match = /^bytes=(\d*)-(\d*)$/.exec(rangeValue.trim());
        if (match === null) {
          res.statusCode = 416;
          res.setHeader("Content-Range", `bytes */${stat.size}`);
          res.end("Range Not Satisfiable");
          return;
        }
        const startRaw = match[1] ?? "";
        const endRaw = match[2] ?? "";
        const start = startRaw === "" ? 0 : Number.parseInt(startRaw, 10);
        const end =
          endRaw === "" ? stat.size - 1 : Math.min(Number.parseInt(endRaw, 10), stat.size - 1);
        if (
          !Number.isFinite(start) ||
          !Number.isFinite(end) ||
          start < 0 ||
          start > end ||
          start >= stat.size
        ) {
          res.statusCode = 416;
          res.setHeader("Content-Range", `bytes */${stat.size}`);
          res.end("Range Not Satisfiable");
          return;
        }
        res.statusCode = 206;
        res.setHeader("Content-Range", `bytes ${start}-${end}/${stat.size}`);
        res.setHeader("Content-Length", end - start + 1);
        if (method === "HEAD") {
          res.end();
          return;
        }
        fs.createReadStream(filePath, { start, end }).pipe(res);
        return;
      }

      res.statusCode = 200;
      res.setHeader("Content-Length", stat.size);
      if (method === "HEAD") {
        res.end();
        return;
      }
      fs.createReadStream(filePath).pipe(res);
    };

  return {
    name: "ttd-serve-repo-assets",
    configureServer(server) {
      server.middlewares.use(createMiddleware(false));
    },
    configurePreviewServer(server) {
      server.middlewares.use(createMiddleware(true));
    },
  };
}

export default defineConfig({
  plugins: [react(), serveRepoAssetsPlugin()],
  worker: {
    format: "es",
  },
  server: {
    host: "127.0.0.1",
    port: 4173,
    strictPort: true,
    fs: {
      allow: [path.resolve(__dirname, "../.."), REPO_ASSETS_ROOT],
    },
  },
  preview: {
    host: "127.0.0.1",
    port: 4173,
    strictPort: true,
  },
  build: {
    outDir: "dist",
    emptyOutDir: true,
    chunkSizeWarningLimit: 650,
    rolldownOptions: {
      output: {
        codeSplitting: {
          includeDependenciesRecursively: false,
          groups: [
            {
              name: "vendor-three",
              test: /[\\/]node_modules[\\/]three[\\/]/,
              priority: 60,
            },
            {
              name: "vendor-react",
              test: /[\\/]node_modules[\\/](react|react-dom|scheduler|@tanstack)[\\/]/,
              priority: 55,
            },
            {
              name: "render-fight",
              test: /[\\/]src[\\/]render[\\/]fight[\\/](?!living[\\/]fighter_registry)/,
              priority: 50,
            },
            {
              name: "render-daodo",
              test: /[\\/]src[\\/]render[\\/]dao_do[\\/]/,
              priority: 50,
            },
            {
              name: "render-map",
              test: /[\\/]src[\\/]render[\\/](?:map[\\/](?!map_noise_baked)|webgl_host|webgl_context|resource_scope|spike_scene)/,
              priority: 45,
            },
            {
              name: "audio-l10n",
              test: /[\\/]src[\\/](?:l10n[\\/]|client[\\/](?!worker_respawn|wasm_worker_client|create_client)|ui[\\/]input[\\/]|audio[\\/](?!MusicPlayerWidget|music_popover_dismiss|index\.ts))/,
              priority: 40,
            },
            {
              name: "ui-overlays",
              test: /[\\/]src[\\/](?:ui[\\/]settings[\\/](?!settings_helpers)|ui[\\/]shell[\\/]overlay_registry|ui[\\/]overlays[\\/](?!modal_focus|game_menu_storage|observer_auto_pause_presets|hud_overlays_helpers|hud_advisor_alerts|observer_hud_projections|focus_comparison_helpers))/,
              priority: 30,
            },
            {
              name: "ui-observer",
              test: /[\\/]src[\\/]ui[\\/]hud[\\/](?:Observer(?:HudSuite|WatchlistPopover|RefillSection|SpotlightStrip|WorldPulseDock|ClockBar)|observer_(?:watchlist_tabs|watchlist_autopause|live_data|clock_menu|clock_run_until|era_helpers)|BirthIntoEraModal)/,
              priority: 28,
            },
            {
              name: "ui-hud",
              test: /[\\/]src[\\/](?:client[\\/](?:worker_respawn|wasm_worker_client|create_client)|ui[\\/]hud[\\/](?!use_shell_hotkeys)|ui[\\/](?:components|tooltip|outliner|turn)[\\/]|ui[\\/]windows[\\/]succession[\\/](?:SuccessionEpitaphPlaque|succession_helpers)|ui[\\/]settings[\\/]settings_helpers|ui[\\/]overlays[\\/](?:modal_focus|game_menu_storage|observer_auto_pause_presets|hud_overlays_helpers|hud_advisor_alerts|observer_hud_projections|focus_comparison_helpers)|ui[\\/]shell[\\/](?!ShellWindowHosts|overlay_registry|shell_nav_effects)|audio[\\/](?:MusicPlayerWidget|music_popover_dismiss|index\.ts))/,
              priority: 25,
            },
          ],
        },
      },
    },
  },
});
