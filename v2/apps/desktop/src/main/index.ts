import fs from "node:fs";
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
import {
  initSteamBeforeReady,
  type CloudSyncReport,
  type SteamInputSnapshot,
} from "./steam-controller.js";

const STEAM_APP_ID = Number(process.env["TTD_STEAM_APP_ID"] ?? "0");
const MAX_SIM_RESTARTS = 1;
const ALLOW_IN_PROCESS_GPU = process.argv.includes("--in-process-gpu");
const IS_SPIKE_MODE = process.argv.includes("--spike");
const IS_SMOKE_EXIT_MODE = process.argv.includes("--smoke-exit");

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

// Blueprint §3.3 startup order: Steam before whenReady(), then Chromium switches, then single-instance lock.
const steam = initSteamBeforeReady(STEAM_APP_ID, IS_SPIKE_MODE);
app.commandLine.appendSwitch("disable-renderer-backgrounding");
// Run audio in-process so a single-window desktop game doesn't pay ~88 MiB for a duplicate AudioService process.
app.commandLine.appendSwitch("disable-features", "AudioServiceOutOfProcess");
const explicitUserData = process.env["TTD_USER_DATA_DIR"];
if (typeof explicitUserData === "string" && explicitUserData.length > 0) {
  app.setPath("userData", path.resolve(explicitUserData));
} else if (IS_SPIKE_MODE || IS_SMOKE_EXIT_MODE) {
  app.setPath("userData", path.join(os.tmpdir(), `ttd-v2-check-${process.pid}`));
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
  if (app.isPackaged) {
    const insideAsar = path.join(app.getAppPath(), "web-dist");
    if (fs.existsSync(insideAsar)) {
      return insideAsar;
    }
    return path.join(process.resourcesPath, "web-dist");
  }
  return path.resolve(__dirname, "../../../web/dist");
}

function resolveY200FixturePath(): string | null {
  const override = process.env["TTD_Y200_FIXTURE"];
  if (typeof override === "string" && override.length > 0 && fs.existsSync(override)) {
    return path.resolve(override);
  }
  const candidates = app.isPackaged
    ? [path.join(process.resourcesPath, "fixtures", "y200_prestate.json")]
    : [path.resolve(__dirname, "../../../tests/sim-oracle-tests/fixtures/y200_prestate.json")];
  for (const candidate of candidates) {
    if (fs.existsSync(candidate)) {
      return candidate;
    }
  }
  return null;
}

function resolveSavesDir(): string {
  return path.join(app.getPath("userData"), "saves");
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
  return Readable.toWeb(stream) as ReadableStream<Uint8Array>;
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

    if (url.pathname === "/fixtures/y200_prestate.json") {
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
      // Vite emits bundled JS/CSS/WASM into web-dist/assets/, while repo game assets live in resources/assets/.
      const webAssetTarget = resolveSafeFile(webDistRoot, url.pathname);
      if (webAssetTarget.ok && fs.existsSync(webAssetTarget.path)) {
        return serveFileWithRange(request, webAssetTarget.path);
      }
      const target = resolveSafeFile(assetsRoot, subPath);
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
let nextSimControlReqId = 1;
const pendingImportY200 = new Map<
  number,
  (result: { ok: boolean; error?: string }) => void
>();
const simExitCodes: number[] = [];
let simPortBrokered = false;
let isQuitting = false;
let lastCloudReport: CloudSyncReport | null = null;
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
    } else if (record["type"] === "import-y200-reply") {
      const reqId = typeof record["reqId"] === "number" ? record["reqId"] : 0;
      const resolve = pendingImportY200.get(reqId);
      if (resolve !== undefined) {
        pendingImportY200.delete(reqId);
        const res = record["result"] as { ok?: unknown; error?: unknown } | undefined;
        resolve(
          res?.ok === true
            ? { ok: true }
            : { ok: false, error: typeof res?.error === "string" ? res.error : "import failed" },
        );
      }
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
        brokerSimPort(mainWindow, true);
      }
    }
  });

  return child;
}

function brokerSimPort(win: BrowserWindow, force = false): boolean {
  if ((!force && simPortBrokered) || simProcess === null || win.isDestroyed()) {
    return simPortBrokered && simProcess !== null && !win.isDestroyed();
  }
  const { port1, port2 } = new MessageChannelMain();
  const dataDir = path.join(resolveAssetsRoot(), "data");
  const y200Path = resolveY200FixturePath();
  simProcess.postMessage({ type: "init-port", dataDir, y200Path }, [port1]);
  win.webContents.postMessage("ttd:sim-port", null, [port2]);
  simPortBrokered = true;
  return true;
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
  ipcMain.handle("ttd:steam-cloud-verify", (): CloudSyncReport => steam.verifyCloudSaves(resolveSavesDir()));
  ipcMain.handle("ttd:steam-input-poll", (): SteamInputSnapshot => steam.pollInput());
  ipcMain.handle("ttd:steam-unlock-achievement", (_event, id: unknown): boolean =>
    typeof id === "string" ? steam.unlockAchievement(id) : false,
  );
  ipcMain.handle("ttd:steam-overlay-active", (): boolean => steam.isOverlayActive());
  ipcMain.handle("ttd:request-sim-port", (event): boolean => {
    if (mainWindow === null || mainWindow.isDestroyed()) {
      return false;
    }
    if (event.sender !== mainWindow.webContents) {
      return false;
    }
    // Re-broker a fresh MessagePort outside spike mode so `<StrictMode>` remounts
    // and renderer reloads never hang on a previously consumed port.
    return brokerSimPort(mainWindow, !IS_SPIKE_MODE);
  });
  ipcMain.handle(
    "ttd:import-y200-fixture",
    (event): Promise<{ ok: boolean; error?: string }> => {
      if (mainWindow === null || mainWindow.isDestroyed() || event.sender !== mainWindow.webContents) {
        return Promise.resolve({ ok: false, error: "unauthorized caller" });
      }
      const proc = simProcess;
      const y200Path = resolveY200FixturePath();
      if (proc === null || y200Path === null) {
        return Promise.resolve({ ok: false, error: "sim process or y200 fixture unavailable" });
      }
      const reqId = nextSimControlReqId++;
      return new Promise((resolve) => {
        const timer = setTimeout(() => {
          pendingImportY200.delete(reqId);
          resolve({ ok: false, error: "import-y200 timed out" });
        }, 60_000);
        pendingImportY200.set(reqId, (res) => {
          clearTimeout(timer);
          resolve(res);
        });
        proc.postMessage({ type: "import-y200", reqId, filePath: y200Path });
      });
    },
  );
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
    await new Promise((resolve) => setTimeout(resolve, 25));
  }
}

function findFirstAudioRelativePath(assetsRoot: string): string | null {
  const audioRoot = path.join(assetsRoot, "audio");
  const stack = [audioRoot];
  while (stack.length > 0) {
    const dir = stack.pop();
    if (dir === undefined || !fs.existsSync(dir)) {
      continue;
    }
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        stack.push(full);
      } else if (entry.isFile() && /\.(ogg|mp3|wav)$/i.test(entry.name)) {
        return path.relative(audioRoot, full).split(path.sep).join("/");
      }
    }
  }
  return null;
}

async function runSmokeExitCheck(win: BrowserWindow): Promise<void> {
  const assetsRoot = resolveAssetsRoot();
  const sampleAudio = findFirstAudioRelativePath(assetsRoot);
  const failures: string[] = [];
  const consoleErrors: string[] = [];
  let probe: Record<string, unknown> = {};

  win.webContents.on("console-message", (_event, level, message) => {
    if (level >= 3) {
      consoleErrors.push(message);
    }
  });

  try {
    await waitForCondition(() => simProcessStatus.addonLoaded || simProcessStatus.error !== null, 15000);
    if (!simProcessStatus.addonLoaded) {
      failures.push(`utilityProcess failed to load napi-sim: ${simProcessStatus.error ?? "timeout"}`);
    }

    const script = `
      (async () => {
        const waitEl = async (selector, predicate, timeoutMs) => {
          const end = Date.now() + timeoutMs;
          while (Date.now() < end) {
            const el = document.querySelector(selector);
            if (el && predicate(el)) return el.textContent || "";
            await new Promise((r) => setTimeout(r, 50));
          }
          return null;
        };
        const indexRes = await fetch("app://local/");
        const indexText = await indexRes.text();
        const audioUrl = ${JSON.stringify(sampleAudio ? `app://assets/audio/${sampleAudio}` : "")};
        let audioRangeStatus = 0;
        let audioContentRange = "";
        let audioBytes = 0;
        if (audioUrl) {
          const r = await fetch(audioUrl, { headers: { Range: "bytes=0-1023" } });
          audioRangeStatus = r.status;
          audioContentRange = r.headers.get("content-range") || "";
          const buf = await r.arrayBuffer();
          audioBytes = buf.byteLength;
        }
        const fontCandidates = ["literata_vf.woff2", "literata_vf.ttf", "noto_serif_cjk_subset.otf", "noto_symbols2_subset.ttf"];
        let fontStatus = 0;
        let fontUrlChecked = "";
        for (const f of fontCandidates) {
          const fr = await fetch("app://local/fonts/" + f);
          if (fr.status === 200) {
            fontStatus = fr.status;
            fontUrlChecked = "app://local/fonts/" + f;
            break;
          }
        }
        const transportText = await waitEl('[data-testid="stat-transport"]', (el) => el.textContent === "electron", 15000);
        const simHashText = await waitEl('[data-testid="stat-sim-hash"]', (el) => (el.textContent || "").trim() !== "—" && (el.textContent || "").trim() !== "", 15000);
        const steamStatus = await window.ttdDesktop.getSteamStatus();
        const cloud = await window.ttdDesktop.verifyCloudSaves();
        const input = await window.ttdDesktop.pollSteamInput();
        const overlayActive = await window.ttdDesktop.isOverlayActive();
        const unlockOffline = await window.ttdDesktop.unlockAchievement("ACH_SMOKE_TEST");
        return {
          origin: window.location.origin,
          indexStatus: indexRes.status,
          hasRoot: indexText.includes('id="root"'),
          audioUrl,
          audioRangeStatus,
          audioContentRange,
          audioBytes,
          fontStatus,
          fontUrlChecked,
          transportText,
          simHashText,
          steamStatus,
          cloud,
          input,
          overlayActive,
          unlockOffline,
        };
      })()
    `;
    const result: unknown = await win.webContents.executeJavaScript(script, true);
    if (typeof result === "object" && result !== null) {
      probe = result as Record<string, unknown>;
    }
    if (probe["indexStatus"] !== 200 || probe["hasRoot"] !== true) {
      failures.push(`app:// index check failed: status=${String(probe["indexStatus"])} hasRoot=${String(probe["hasRoot"])}`);
    }
    if (probe["audioRangeStatus"] !== 206 || probe["audioBytes"] !== 1024) {
      failures.push(
        `app:// HTTP Range audio check failed: status=${String(probe["audioRangeStatus"])} bytes=${String(probe["audioBytes"])} range=${String(probe["audioContentRange"])}`,
      );
    }
    if (probe["fontStatus"] !== 200) {
      failures.push(`local font check failed: status=${String(probe["fontStatus"])}`);
    }
    if (probe["transportText"] !== "electron") {
      failures.push(`expected electron transport, got ${String(probe["transportText"])}`);
    }
    if (typeof probe["simHashText"] !== "string" || probe["simHashText"].length === 0) {
      failures.push("SimHost roundtrip did not populate stat-sim-hash");
    }
    if (probe["overlayActive"] !== false || probe["unlockOffline"] !== false) {
      failures.push("NullSteam offline check expected overlayActive=false and unlockOffline=false");
    }
  } catch (err: unknown) {
    failures.push(err instanceof Error ? err.stack ?? err.message : String(err));
  }

  const cloudBeforeExit = steam.verifyCloudSaves(resolveSavesDir());
  lastCloudReport = cloudBeforeExit;
  const report = {
    ok: failures.length === 0,
    isPackaged: app.isPackaged,
    appPath: app.getAppPath(),
    resourcesPath: process.resourcesPath,
    assetsRoot,
    webDistRoot: resolveWebDistRoot(),
    simProcess: simProcessStatus,
    steam: steam.getDiagnostics(),
    cloudBeforeExit,
    consoleErrors,
    probe,
    failures,
  };
  process.stdout.write(`TTD_SMOKE_REPORT:${JSON.stringify(report)}\n`);
  app.exit(failures.length === 0 ? 0 : 1);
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
      backgroundThrottling: false,
      ...(IS_SPIKE_MODE || IS_SMOKE_EXIT_MODE ? { offscreen: true } : {}),
    },
  });

  if (!IS_SPIKE_MODE && !IS_SMOKE_EXIT_MODE) {
    win.once("ready-to-show", () => {
      win.show();
    });
  }

  win.webContents.once("did-finish-load", () => {
    // Only broker eagerly for spike-runner (which listens before any await and never
    // calls `requestSimPort()`). The React app requests its port after mount.
    if (IS_SPIKE_MODE) {
      brokerSimPort(win, false);
    }
    if (IS_SMOKE_EXIT_MODE) {
      void runSmokeExitCheck(win);
    }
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
    // Pre-exit Steam Cloud SHA-256 verification prevents blank Proton/Cloud overwrites.
    if (lastCloudReport === null) {
      lastCloudReport = steam.verifyCloudSaves(resolveSavesDir());
      if (!lastCloudReport.ok) {
        console.error(
          `[steam-cloud] pre-exit verification rejected ${lastCloudReport.rejectedCount} file(s): ${lastCloudReport.reason ?? "unknown"}`,
        );
      }
    }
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
          cloudVerifiedOk: lastCloudReport.ok,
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
