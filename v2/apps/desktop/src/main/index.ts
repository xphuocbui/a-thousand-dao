import fs from "node:fs";
import { createRequire } from "node:module";
import os from "node:os";
import path from "node:path";
import { Readable } from "node:stream";
import {
  app,
  BrowserWindow,
  ipcMain,
  MessageChannelMain,
  protocol,
  session,
  utilityProcess,
  type UtilityProcess,
} from "electron";
import type { AppInfo, SteamStatus } from "@ttd/bridge-types";
import { SPIKE_HTML, SPIKE_SCRIPT } from "./spike-runner.js";

const STEAM_APP_ID = Number(process.env["TTD_STEAM_APP_ID"] ?? "0");
const STEAM_CALLBACK_INTERVAL_MS = 33;
const STEAM_MAX_CALLBACK_PANICS = 3;
const MAX_SIM_RESTARTS = 1;
const ALLOW_IN_PROCESS_GPU = process.argv.includes("--in-process-gpu");
const IS_SPIKE_MODE = process.argv.includes("--spike");

interface SteamInitResult {
  initialized: boolean;
  offline: boolean;
  reason?: string | null;
}

interface SteamCallbackResult {
  active: boolean;
  disabled: boolean;
  panicCount: number;
}

/** Minimal typed surface matching `v2/edge/napi-steam` exports. */
interface NativeSteamAddon {
  steamRestartAppIfNecessary: (appId: number) => boolean;
  steamInit: (appId?: number | null) => SteamInitResult;
  steamRunCallbacks: () => SteamCallbackResult;
  steamShutdown: () => void;
}

interface SteamDiagnostics {
  addonPath: string | null;
  loadedBeforeReady: boolean;
  restartExportPresent: boolean;
  restartCheckInvoked: boolean;
  initReturnedCleanly: boolean;
  initResult: SteamInitResult | null;
  callbacksRanCleanly: boolean;
  callbacksRanCount: number;
  lastCallbackResult: SteamCallbackResult | null;
}

interface SteamController {
  status: SteamStatus;
  startPump: () => void;
  dispose: () => void;
  wasShutdownCalled: () => boolean;
  getDiagnostics: () => SteamDiagnostics;
}

interface SimProcessStatus {
  addonLoaded: boolean;
  addonPath: string | null;
  error: string | null;
}

/** Register `app://` before `app.whenReady()` so `<audio>` streaming and fetch work with Range requests. */
protocol.registerSchemesAsPrivileged([
  {
    scheme: "app",
    privileges: {
      standard: true,
      secure: true,
      supportFetchAPI: true,
      stream: true,
      corsEnabled: true,
    },
  },
]);

function isNativeSteamAddon(candidate: unknown): candidate is NativeSteamAddon {
  if (typeof candidate !== "object" || candidate === null) {
    return false;
  }
  const hasRestart =
    "steamRestartAppIfNecessary" in candidate &&
    typeof candidate.steamRestartAppIfNecessary === "function";
  const hasInit = "steamInit" in candidate && typeof candidate.steamInit === "function";
  const hasRun =
    "steamRunCallbacks" in candidate && typeof candidate.steamRunCallbacks === "function";
  const hasShutdown =
    "steamShutdown" in candidate && typeof candidate.steamShutdown === "function";
  return hasRestart && hasInit && hasRun && hasShutdown;
}

function resolveSteamAddonPath(): string | null {
  const candidates = [
    path.join(process.resourcesPath ?? "", "native", "napi-steam.node"),
    path.resolve(__dirname, "../../native/napi-steam.node"),
    path.resolve(__dirname, "../../../edge/napi-steam/napi-steam.node"),
  ];
  for (const candidate of candidates) {
    if (candidate.length > 0 && fs.existsSync(candidate)) {
      return candidate;
    }
  }
  return null;
}

function initSteamBeforeReady(): SteamController {
  const loadedBeforeReady = !app.isReady();
  const addonPath = resolveSteamAddonPath();
  let shutdownCalled = false;

  const emptyDiag = (reason: string): SteamController => ({
    status: {
      available: false,
      mode: "offline_fallback",
      appId: STEAM_APP_ID,
      reason,
    },
    startPump: () => {},
    dispose: () => {
      shutdownCalled = true;
    },
    wasShutdownCalled: () => shutdownCalled,
    getDiagnostics: () => ({
      addonPath,
      loadedBeforeReady,
      restartExportPresent: false,
      restartCheckInvoked: false,
      initReturnedCleanly: false,
      initResult: null,
      callbacksRanCleanly: false,
      callbacksRanCount: 0,
      lastCallbackResult: null,
    }),
  });

  if (addonPath === null) {
    return emptyDiag("napi-steam addon not present");
  }

  let loaded: unknown;
  try {
    // Load native addon synchronously before app.whenReady() per Blueprint §3.3.
    const nodeRequire = createRequire(__filename);
    loaded = nodeRequire(addonPath);
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : String(err);
    return emptyDiag(`addon load failed: ${message}`);
  }

  if (!isNativeSteamAddon(loaded)) {
    return emptyDiag(
      "addon missing steamRestartAppIfNecessary/steamInit/steamRunCallbacks/steamShutdown exports",
    );
  }

  let restartCheckInvoked = false;
  if (STEAM_APP_ID > 0) {
    restartCheckInvoked = true;
    try {
      if (loaded.steamRestartAppIfNecessary(STEAM_APP_ID)) {
        app.exit(0);
      }
    } catch {
      // Continue into steamInit below when Steam client is absent.
    }
  }

  let initResult: SteamInitResult;
  try {
    initResult = loaded.steamInit(STEAM_APP_ID > 0 ? STEAM_APP_ID : undefined);
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : String(err);
    return emptyDiag(`steamInit threw: ${message}`);
  }

  let timer: ReturnType<typeof setInterval> | null = null;
  let panicCount = 0;
  let disposed = false;
  let callbacksRanCount = 0;
  let lastCallbackResult: SteamCallbackResult | null = null;
  let callbacksRanCleanly = false;

  const isLive = initResult.initialized && !initResult.offline;
  const status: SteamStatus = isLive
    ? {
        available: true,
        mode: "steam",
        appId: STEAM_APP_ID,
        reason: null,
      }
    : {
        available: false,
        mode: "offline_fallback",
        appId: STEAM_APP_ID,
        reason: initResult.reason ?? "Steam client unavailable",
      };

  const runCallbacksOnce = (): void => {
    const res = loaded.steamRunCallbacks();
    lastCallbackResult = res;
    callbacksRanCount += 1;
    callbacksRanCleanly = !res.disabled && res.panicCount === 0;
    panicCount = res.panicCount;
  };

  return {
    status,
    startPump: () => {
      if (timer !== null || disposed) {
        return;
      }
      // Run one synchronous callback pass immediately so offline fallback is verified cleanly.
      try {
        runCallbacksOnce();
      } catch (err: unknown) {
        panicCount += 1;
        callbacksRanCleanly = false;
        console.error("[steam] initial callback error:", err);
      }
      if (!isLive && !IS_SPIKE_MODE) {
        return;
      }
      timer = setInterval(() => {
        if (disposed) {
          return;
        }
        try {
          runCallbacksOnce();
          if (lastCallbackResult?.disabled && timer !== null) {
            clearInterval(timer);
            timer = null;
            console.error("[steam] disabled for session after repeated callback errors");
          }
        } catch (err: unknown) {
          panicCount += 1;
          callbacksRanCleanly = false;
          console.error("[steam] callback error:", err);
          if (panicCount >= STEAM_MAX_CALLBACK_PANICS && timer !== null) {
            clearInterval(timer);
            timer = null;
            console.error("[steam] disabled for session after repeated callback errors");
          }
        }
      }, STEAM_CALLBACK_INTERVAL_MS);
    },
    dispose: () => {
      if (disposed) {
        return;
      }
      disposed = true;
      if (timer !== null) {
        clearInterval(timer);
        timer = null;
      }
      try {
        loaded.steamShutdown();
        shutdownCalled = true;
      } catch (err: unknown) {
        console.error("[steam] shutdown error:", err);
      }
    },
    wasShutdownCalled: () => shutdownCalled,
    getDiagnostics: () => ({
      addonPath,
      loadedBeforeReady,
      restartExportPresent: true,
      restartCheckInvoked,
      initReturnedCleanly: true,
      initResult,
      callbacksRanCleanly,
      callbacksRanCount,
      lastCallbackResult,
    }),
  };
}

// Blueprint §3.3 startup order: Steam before whenReady(), then Chromium switches, then single-instance lock.
const steam = initSteamBeforeReady();
app.commandLine.appendSwitch("disable-renderer-backgrounding");
if (IS_SPIKE_MODE) {
  app.setPath("userData", path.join(os.tmpdir(), `ttd-v2-spike-${process.pid}`));
}
// `--in-process-gpu` is strictly opt-in and never enabled by default.
if (ALLOW_IN_PROCESS_GPU) {
  app.commandLine.appendSwitch("in-process-gpu");
}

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

function resolveAssetsRoot(): string {
  if (app.isPackaged) {
    return path.join(process.resourcesPath, "assets");
  }
  return path.resolve(__dirname, "../../../../assets");
}

function resolveWebDistRoot(): string {
  return path.resolve(__dirname, "../../../web/dist");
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
  return { ok: true, path: resolved };
}

function toWebReadableStream(stream: fs.ReadStream): ReadableStream<Uint8Array> {
  const webStream = Readable.toWeb(stream);
  return webStream as ReadableStream<Uint8Array>;
}

function serveFileWithRange(request: Request, filePath: string): Response {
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

  if (rangeHeader !== null) {
    const match = /^bytes=(\d*)-(\d*)$/.exec(rangeHeader.trim());
    if (match === null) {
      return new Response("Range Not Satisfiable", {
        status: 416,
        headers: { "Content-Range": `bytes */${totalSize}` },
      });
    }
    const startRaw = match[1] ?? "";
    const endRaw = match[2] ?? "";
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
    const nodeStream = fs.createReadStream(filePath, { start, end });
    return new Response(toWebReadableStream(nodeStream), {
      status: 206,
      headers: {
        "Content-Type": contentType,
        "Accept-Ranges": "bytes",
        "Content-Range": `bytes ${start}-${end}/${totalSize}`,
        "Content-Length": String(chunkSize),
      },
    });
  }

  const nodeStream = fs.createReadStream(filePath);
  return new Response(toWebReadableStream(nodeStream), {
    status: 200,
    headers: {
      "Content-Type": contentType,
      "Accept-Ranges": "bytes",
      "Content-Length": String(totalSize),
    },
  });
}

function registerAppProtocol(): void {
  const assetsRoot = resolveAssetsRoot();
  const webDistRoot = resolveWebDistRoot();

  protocol.handle("app", (request: Request): Response => {
    let url: URL;
    try {
      url = new URL(request.url);
    } catch {
      return new Response("Bad Request", { status: 400 });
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
      const target = resolveSafeFile(assetsRoot, url.pathname.slice("/assets/".length));
      if (!target.ok) {
        return new Response(target.status === 400 ? "Bad Request" : "Forbidden", {
          status: target.status,
        });
      }
      return serveFileWithRange(request, target.path);
    }

    if (IS_SPIKE_MODE && url.hostname === "local") {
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

let mainWindow: BrowserWindow | null = null;
let simProcess: UtilityProcess | null = null;
let simRestartCount = 0;
const simExitCodes: number[] = [];
let simPortBrokered = false;
let isQuitting = false;
let simProcessStatus: SimProcessStatus = {
  addonLoaded: false,
  addonPath: null,
  error: null,
};

function spawnSimProcess(): UtilityProcess {
  const scriptPath = path.join(__dirname, "sim-process.js");
  const child = utilityProcess.fork(scriptPath, IS_SPIKE_MODE ? ["--allow-test-crash"] : [], {
    serviceName: "ttd-sim",
  });

  child.on("message", (msg: unknown) => {
    if (typeof msg !== "object" || msg === null) {
      return;
    }
    const record = msg as Record<string, unknown>;
    if (record["type"] === "sim-ready") {
      simProcessStatus = {
        addonLoaded: record["addonLoaded"] === true,
        addonPath: typeof record["addonPath"] === "string" ? record["addonPath"] : null,
        error: typeof record["error"] === "string" ? record["error"] : null,
      };
    }
  });

  child.on("exit", (code) => {
    simExitCodes.push(code);
    if (simProcess === child) {
      simProcess = null;
      simPortBrokered = false;
    }
    if (!isQuitting && code !== 0 && simRestartCount < MAX_SIM_RESTARTS) {
      simRestartCount += 1;
      console.error(`[sim] utilityProcess exited with code ${code}; restarting once`);
      simProcess = spawnSimProcess();
      if (mainWindow !== null && !mainWindow.isDestroyed()) {
        brokerSimPortOnce(mainWindow);
      }
    }
  });

  return child;
}

function brokerSimPortOnce(win: BrowserWindow): void {
  if (simPortBrokered || simProcess === null || win.isDestroyed()) {
    return;
  }
  const { port1, port2 } = new MessageChannelMain();
  simProcess.postMessage({ type: "init-port" }, [port1]);
  win.webContents.postMessage("ttd:sim-port", null, [port2]);
  simPortBrokered = true;
}

function installCspHeaders(): void {
  session.defaultSession.webRequest.onHeadersReceived((details, callback) => {
    const responseHeaders = {
      ...details.responseHeaders,
      "Content-Security-Policy": [
        "default-src 'self' app:; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' app: data:; media-src 'self' app:; font-src 'self' app:; connect-src 'self' app:",
      ],
    };
    callback({ responseHeaders });
  });
}

function registerIpcHandlers(): void {
  ipcMain.handle("ttd:steam-status", (): SteamStatus => steam.status);
  ipcMain.handle(
    "ttd:app-info",
    (): AppInfo => ({
      name: app.getName(),
      version: app.getVersion(),
      platform: process.platform,
      isPackaged: app.isPackaged,
      inProcessGpu: ALLOW_IN_PROCESS_GPU,
    }),
  );
  ipcMain.handle("ttd:request-sim-port", (event): boolean => {
    if (mainWindow === null || mainWindow.isDestroyed()) {
      return false;
    }
    if (event.sender !== mainWindow.webContents) {
      return false;
    }
    brokerSimPortOnce(mainWindow);
    return simPortBrokered;
  });
  ipcMain.on("ttd:spike-result", (_event, payload: unknown): void => {
    if (!IS_SPIKE_MODE) {
      return;
    }
    void finalizeSpikeReport(payload);
  });
}

async function waitForCondition(check: () => boolean, maxWaitMs: number): Promise<void> {
  const deadline = Date.now() + maxWaitMs;
  while (!check() && Date.now() < deadline) {
    await new Promise((resolve) => setTimeout(resolve, 20));
  }
}

async function finalizeSpikeReport(payload: unknown): Promise<void> {
  const base =
    typeof payload === "object" && payload !== null
      ? (payload as Record<string, unknown>)
      : { ok: false, error: "invalid spike payload" };
  const s2Base =
    typeof base["s2"] === "object" && base["s2"] !== null
      ? (base["s2"] as Record<string, unknown>)
      : null;
  const crashBase =
    s2Base !== null &&
    typeof s2Base["crashRecovery"] === "object" &&
    s2Base["crashRecovery"] !== null
      ? (s2Base["crashRecovery"] as Record<string, unknown>)
      : null;

  if (crashBase !== null && crashBase["awaitSecondExit"] === true) {
    await waitForCondition(() => simExitCodes.length >= 2 && simProcess === null, 2000);
  }
  if (steam.getDiagnostics().callbacksRanCount < 3) {
    await waitForCondition(() => steam.getDiagnostics().callbacksRanCount >= 3, 500);
  }

  const enrichedS2 =
    s2Base !== null && crashBase !== null
      ? {
          ...s2Base,
          crashRecovery: {
            ...crashBase,
            restartCount: simRestartCount,
            exitCodes: [...simExitCodes],
            processAliveAfterSecondCrash: simProcess !== null,
          },
        }
      : s2Base;

  const report = {
    ...base,
    ...(enrichedS2 !== null ? { s2: enrichedS2 } : {}),
    s1: steam.getDiagnostics(),
    simProcess: simProcessStatus,
  };
  process.stdout.write(`TTD_SPIKE_REPORT:${JSON.stringify(report)}\n`);
  app.quit();
}

function createMainWindow(): BrowserWindow {
  const preloadPath = path.resolve(__dirname, "../preload/index.js");
  const win = new BrowserWindow({
    width: 1280,
    height: 720,
    backgroundColor: "#2A1A12",
    show: false,
    webPreferences: {
      preload: preloadPath,
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
      ...(IS_SPIKE_MODE ? { offscreen: true } : {}),
    },
  });

  if (!IS_SPIKE_MODE) {
    win.once("ready-to-show", () => {
      win.show();
    });
  }

  win.webContents.once("did-finish-load", () => {
    brokerSimPortOnce(win);
  });

  win.on("closed", () => {
    if (mainWindow === win) {
      mainWindow = null;
      simPortBrokered = false;
    }
  });

  if (IS_SPIKE_MODE) {
    void win.loadURL("app://local/__spike__.html");
    return win;
  }

  const devServerUrl = process.env["TTD_DEV_SERVER_URL"];
  if (typeof devServerUrl === "string" && devServerUrl.length > 0) {
    void win.loadURL(devServerUrl);
  } else {
    void win.loadURL("app://local/");
  }

  return win;
}

const gotSingleInstanceLock = app.requestSingleInstanceLock();
if (!gotSingleInstanceLock) {
  steam.dispose();
  app.quit();
} else {
  app.on("second-instance", () => {
    if (mainWindow !== null && !mainWindow.isDestroyed()) {
      if (mainWindow.isMinimized()) {
        mainWindow.restore();
      }
      mainWindow.focus();
    }
  });

  app.on("before-quit", () => {
    isQuitting = true;
    if (simProcess !== null) {
      try {
        simProcess.postMessage({ type: "shutdown" });
        simProcess.kill();
      } catch {
        // Process already exited.
      }
      simProcess = null;
    }
    steam.dispose();
    if (IS_SPIKE_MODE) {
      process.stdout.write(
        `TTD_SPIKE_SHUTDOWN:${JSON.stringify({
          steamShutdownCalled: steam.wasShutdownCalled(),
          addonPath: steam.getDiagnostics().addonPath,
        })}\n`,
      );
    }
  });

  app.on("window-all-closed", () => {
    if (process.platform !== "darwin") {
      app.quit();
    }
  });

  void app.whenReady().then(() => {
    registerAppProtocol();
    installCspHeaders();
    registerIpcHandlers();
    steam.startPump();
    simProcess = spawnSimProcess();
    mainWindow = createMainWindow();
  });
}
