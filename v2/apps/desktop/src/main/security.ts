/**
 * Security, origin-allowlisting, permission normalization, and pre-exit save
 * quarantine helpers extracted from `index.ts`.
 */

import fs from "node:fs";
import path from "node:path";
import { app, session, type BrowserWindow } from "electron";
import type { CloudSyncReport } from "./steam-controller.js";

const LOOPBACK_HOSTS = new Set(["localhost", "127.0.0.1", "[::1]"]);
const HANDSHAKE_NONCE_RE = /^[A-Za-z0-9_.:-]{1,64}$/;

/** Parses a positive u32 Steam App ID, returning `0` when invalid or absent. */
export function parseValidSteamAppId(raw: unknown): number {
  if (typeof raw === "boolean" || raw === null || raw === undefined || raw === "") {
    return 0;
  }
  const num = typeof raw === "number" ? raw : Number(raw);
  return Number.isInteger(num) && num > 0 && num <= 0xffff_ffff ? num : 0;
}

/**
 * Resolves the effective Steam App ID across retail, smoke-exit, and dev builds:
 * - Packaged retail (`isPackaged && !isSmokeExit`): unconditionally returns `packagedAppId`
 *   (NEVER reads ambient `TTD_STEAM_APP_ID`).
 * - Unpackaged dev or `--smoke-exit`: allows `envAppId` override, falling back to `packagedAppId`.
 */
export function resolveSteamAppIdFromConfig(params: {
  isPackaged: boolean;
  isSmokeExit: boolean;
  packagedAppId: unknown;
  envAppId: unknown;
}): number {
  const packaged = parseValidSteamAppId(params.packagedAppId);
  if (params.isPackaged && !params.isSmokeExit) {
    return packaged;
  }
  const envParsed = parseValidSteamAppId(params.envAppId);
  return envParsed > 0 ? envParsed : packaged;
}

/**
 * Packaged retail builds only honor ambient `TTD_ALLOW_PACKAGED_SMOKE=1` when the app was built with
 * `pack-dir.mjs --with-smoke-fixtures`, which stamps `ttdSmokeBuild: true` into `package.json` (RC15-6-13).
 * Unpackaged dev runs are always allowed.
 */
export function isPackagedSmokeAllowed(params: {
  isPackaged: boolean;
  envAllow: unknown;
  ttdSmokeBuild: unknown;
}): boolean {
  return !params.isPackaged || (params.envAllow === "1" && params.ttdSmokeBuild === true);
}

/**
 * Main-window URL. Only a smoke-allowed run with `TTD_ALLOW_PACKAGED_SMOKE=1` boots past the Title Screen
 * (`?e2e=1`); retail binaries ignore that variable (RC15-6-13) and always open the plain app.
 */
export function resolveMainWindowAppUrl(params: Parameters<typeof isPackagedSmokeAllowed>[0]): string {
  return params.envAllow === "1" && isPackagedSmokeAllowed(params) ? "app://local/?e2e=1" : "app://local/";
}

/**
 * Resolves `TTD_DEV_SERVER_URL` strictly in unpackaged builds targeting loopback origins.
 * Always returns `null` when `app.isPackaged === true`.
 */
export function resolveDevServerUrl(): URL | null {
  if (app.isPackaged) {
    return null;
  }
  const raw = process.env["TTD_DEV_SERVER_URL"];
  if (typeof raw !== "string" || raw.length === 0) {
    return null;
  }
  try {
    const parsed = new URL(raw);
    if (
      (parsed.protocol === "http:" || parsed.protocol === "https:") &&
      LOOPBACK_HOSTS.has(parsed.hostname)
    ) {
      return parsed;
    }
    return null;
  } catch {
    return null;
  }
}

/** Returns the validated loopback dev-server origin, or `null` when packaged or unset. */
export function resolveDevOrigin(): string | null {
  return resolveDevServerUrl()?.origin ?? null;
}

/** Checks whether a navigation or IPC caller URL matches `app://local` or dev loopback origin. */
export function isAllowedNavigationUrl(targetUrl: string): boolean {
  const devOrigin = resolveDevOrigin();
  try {
    const parsed = new URL(targetUrl);
    if (parsed.protocol === "app:" && parsed.hostname === "local") {
      return true;
    }
    return devOrigin !== null && parsed.origin === devOrigin;
  } catch {
    return false;
  }
}

/** Verifies an IPC event originates from the live main window's main frame on an allowed URL. */
export function isTrustedMainFrame(
  event: Electron.IpcMainInvokeEvent | Electron.IpcMainEvent,
  mainWindow: BrowserWindow | null,
): boolean {
  if (mainWindow === null || mainWindow.isDestroyed()) {
    return false;
  }
  const mainFrame = mainWindow.webContents.mainFrame;
  if (event.sender !== mainWindow.webContents || event.senderFrame !== mainFrame) {
    return false;
  }
  if (event.senderFrame === null) {
    return false;
  }
  return isAllowedNavigationUrl(event.senderFrame.url);
}

/** Normalizes requesting origin URLs (stripping trailing slashes) before permission checks. */
export function isAllowedPermission(
  permission: string,
  rawOrigin: string,
  devOrigin: string | null,
): boolean {
  let originOk = false;
  if (rawOrigin) {
    try {
      const parsed = new URL(rawOrigin);
      originOk =
        (parsed.protocol === "app:" && parsed.hostname === "local") ||
        (devOrigin !== null && parsed.origin === devOrigin);
    } catch {
      originOk = false;
    }
  }
  return originOk && (permission === "persistent-storage" || permission === "fullscreen");
}

/**
 * Parses and validates an optional `ttd:request-sim-port` handshake nonce.
 * Accepts `undefined`, `null`, a slug string, or `{ nonce?: string }`.
 */
export function parseHandshakeNonce(
  rawArg: unknown,
): { ok: true; nonce: string | null } | { ok: false } {
  if (rawArg === undefined || rawArg === null) {
    return { ok: true, nonce: null };
  }
  let candidate: unknown = rawArg;
  if (typeof rawArg === "object" && !Array.isArray(rawArg)) {
    const rec = rawArg as Record<string, unknown>;
    candidate = rec["nonce"];
    if (candidate === undefined || candidate === null) {
      return { ok: true, nonce: null };
    }
  }
  if (typeof candidate === "string" && HANDSHAKE_NONCE_RE.test(candidate)) {
    return { ok: true, nonce: candidate };
  }
  return { ok: false };
}

/** Installs Content-Security-Policy response headers on the default Electron session. */
export function installCspHeaders(): void {
  const devOrigin = resolveDevOrigin();
  const devWsOrigin = devOrigin ? devOrigin.replace(/^http/i, "ws") : null;
  const scriptSrc = devOrigin
    ? `'self' 'wasm-unsafe-eval' 'unsafe-inline' ${devOrigin}`
    : "'self' 'wasm-unsafe-eval'";
  const connectSrc =
    devOrigin && devWsOrigin
      ? `'self' app: ${devOrigin} ${devWsOrigin}`
      : "'self' app:";
  const cspValue =
    `default-src 'self' app:; script-src ${scriptSrc}; style-src 'self' 'unsafe-inline'; ` +
    `img-src 'self' app: data:; media-src 'self' app:; font-src 'self' app:; connect-src ${connectSrc}; ` +
    "object-src 'none'; base-uri 'self'; frame-ancestors 'none'";

  session.defaultSession.webRequest.onHeadersReceived((details, callback) => {
    const responseHeaders: Record<string, string[]> = {};
    for (const [k, v] of Object.entries(details.responseHeaders ?? {})) {
      if (k.toLowerCase() !== "content-security-policy") {
        responseHeaders[k] = v;
      }
    }
    responseHeaders["Content-Security-Policy"] = [cspValue];
    callback({ responseHeaders });
  });
}

/**
 * Atomically moves rejected/corrupt `.ttd2` files (and any legacy `.meta.json` sidecar)
 * out of `savesDir` into `<userData>/saves-quarantine/` so Steam Auto-Cloud cannot upload them.
 */
export function quarantineRejectedSaves(
  savesDir: string,
  userDataDir: string,
  report: CloudSyncReport,
): string[] {
  if (report.ok) {
    return [];
  }
  const resolvedSaves = path.resolve(savesDir);
  const quarantineDir = path.join(path.resolve(userDataDir), "saves-quarantine");
  const moved: string[] = [];
  const stamp = Date.now();

  const moveOne = (baseName: string): void => {
    const src = path.resolve(resolvedSaves, baseName);
    if (!src.startsWith(resolvedSaves + path.sep) || !fs.existsSync(src)) {
      return;
    }
    const dest = path.join(quarantineDir, `${stamp}-${baseName}`);
    try {
      fs.mkdirSync(quarantineDir, { recursive: true });
      try {
        fs.renameSync(src, dest);
      } catch {
        fs.copyFileSync(src, dest);
        fs.rmSync(src, { force: true });
      }
      moved.push(dest);
    } catch (err: unknown) {
      console.error(
        `[steam-cloud] failed to quarantine '${baseName}':`,
        err instanceof Error ? err.message : String(err),
      );
    }
  };

  for (const entry of report.entries) {
    if (!entry.rejectedBlank || entry.ioError === true) {
      continue;
    }
    const baseName = path.basename(entry.fileName);
    if (baseName.length === 0 || baseName !== entry.fileName) {
      continue;
    }
    moveOne(baseName);
    if (baseName.toLowerCase().endsWith(".ttd2")) {
      moveOne(`${baseName.slice(0, -".ttd2".length)}.meta.json`);
    }
  }
  return moved;
}
