/**
 * Packaged `--smoke-exit` verification and `--spike` report finalization
 * extracted from `index.ts`.
 */

import fs from "node:fs";
import path from "node:path";
import { app, type BrowserWindow } from "electron";
import { resolveAssetsRoot, resolveWebDistRoot } from "./app-protocol.js";
import { quarantineRejectedSaves } from "./security.js";
import type { CloudSyncReport, SteamController } from "./steam-controller.js";

export interface SimProcessStatus {
  addonLoaded: boolean;
  dataLoaded: boolean;
  addonPath: string | null;
  error: string | null;
}

export async function waitForCondition(check: () => boolean, maxWaitMs: number): Promise<void> {
  const deadline = Date.now() + maxWaitMs;
  while (!check() && Date.now() < deadline) {
    await new Promise((resolve) => setTimeout(resolve, 25));
  }
}

function writeLineSync(line: string): void {
  try {
    fs.writeSync(1, `${line}\n`);
  } catch {
    process.stdout.write(`${line}\n`);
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

export interface SmokeExitContext {
  win: BrowserWindow;
  steam: SteamController;
  savesDir: string;
  userDataDir: string;
  smokeConsoleErrors: string[];
  getSimStatus: () => SimProcessStatus;
  setLastCloudReport: (report: CloudSyncReport) => void;
  shutdownForExit: () => void;
}

/** Runs end-to-end packaged smoke checks, flushes report synchronously, and exits. */
export async function runSmokeExitCheck(ctx: SmokeExitContext): Promise<void> {
  const assetsRoot = resolveAssetsRoot();
  const sampleAudio = findFirstAudioRelativePath(assetsRoot);
  const failures: string[] = [];
  let probe: Record<string, unknown> = {};

  try {
    await waitForCondition(() => {
      const st = ctx.getSimStatus();
      return (st.addonLoaded && st.dataLoaded) || st.error !== null;
    }, 15_000);
    const simStatus = ctx.getSimStatus();
    if (!simStatus.addonLoaded || !simStatus.dataLoaded || simStatus.error !== null) {
      failures.push(
        `utilityProcess native init failed: addonLoaded=${String(simStatus.addonLoaded)} ` +
          `dataLoaded=${String(simStatus.dataLoaded)} error=${simStatus.error ?? "none"}`,
      );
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
    const result: unknown = await ctx.win.webContents.executeJavaScript(script, true);
    if (typeof result === "object" && result !== null) {
      probe = result as Record<string, unknown>;
    }
    if (probe["indexStatus"] !== 200 || probe["hasRoot"] !== true) {
      failures.push(
        `app:// index check failed: status=${String(probe["indexStatus"])} hasRoot=${String(probe["hasRoot"])}`,
      );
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
    failures.push(err instanceof Error ? (err.stack ?? err.message) : String(err));
  }

  const consoleErrors = [...ctx.smokeConsoleErrors];
  if (consoleErrors.length > 0) {
    failures.push(`renderer console error(s): ${consoleErrors.slice(0, 5).join(" | ")}`);
  }

  const cloudBeforeExit = ctx.steam.verifyCloudSaves(ctx.savesDir);
  if (!cloudBeforeExit.ok) {
    quarantineRejectedSaves(ctx.savesDir, ctx.userDataDir, cloudBeforeExit);
  }
  ctx.setLastCloudReport(cloudBeforeExit);
  const report = {
    ok: failures.length === 0,
    isPackaged: app.isPackaged,
    appPath: app.getAppPath(),
    resourcesPath: process.resourcesPath,
    assetsRoot,
    webDistRoot: resolveWebDistRoot(),
    simProcess: ctx.getSimStatus(),
    steam: ctx.steam.getDiagnostics(),
    cloudBeforeExit,
    consoleErrors,
    probe,
    failures,
  };
  writeLineSync(`TTD_SMOKE_REPORT:${JSON.stringify(report)}`);
  ctx.shutdownForExit();
  app.exit(failures.length === 0 ? 0 : 1);
}

export interface SpikeFinalizeContext {
  payload: unknown;
  steam: SteamController;
  getSimExitCodes: () => number[];
  getSimRestartCount: () => number;
  isSimAlive: () => boolean;
  getSimStatus: () => SimProcessStatus;
  getLastReadySimStatus: () => SimProcessStatus;
}

/** Finalizes `--spike` diagnostics JSON and triggers clean `app.quit()`. */
export async function finalizeSpikeReport(ctx: SpikeFinalizeContext): Promise<void> {
  const base =
    typeof ctx.payload === "object" && ctx.payload !== null
      ? (ctx.payload as Record<string, unknown>)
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
    await waitForCondition(() => ctx.getSimExitCodes().length >= 2 && !ctx.isSimAlive(), 2000);
  }
  if (ctx.steam.getDiagnostics().callbacksRanCount < 3) {
    await waitForCondition(() => ctx.steam.getDiagnostics().callbacksRanCount >= 3, 500);
  }

  const enrichedS2 =
    s2Base !== null && crashBase !== null
      ? {
          ...s2Base,
          crashRecovery: {
            ...crashBase,
            restartCount: ctx.getSimRestartCount(),
            exitCodes: [...ctx.getSimExitCodes()],
            processAliveAfterSecondCrash: ctx.isSimAlive(),
          },
        }
      : s2Base;

  const report = {
    ...base,
    ...(enrichedS2 !== null ? { s2: enrichedS2 } : {}),
    s1: ctx.steam.getDiagnostics(),
    simProcess: {
      ...ctx.getLastReadySimStatus(),
      aliveAtReport: ctx.isSimAlive(),
      lastExitError: ctx.getSimStatus().error,
    },
  };
  writeLineSync(`TTD_SPIKE_REPORT:${JSON.stringify(report)}`);
  app.quit();
}
