/* global process, console */
/**
 * Shared RSS sampling, modal-resolution, and season-stepping helpers extracted from
 * `measure_desktop_rss.mjs` so both files stay <= 520 LOC.
 */
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { clickTestId, sleep } from "./cdp-client.mjs";
import { measureProcessTreeWorkingSet } from "./win-process-rss.mjs";

export const RSS_BUDGET_MIB = 1400.0;
export const SEASONS_TO_TICK = 8;
export const MAX_STDIO_TAIL_CHARS = 32_768;
export const SOFTWARE_GPU_RE = /swiftshader|basic render driver|llvmpipe|software|^none$|^unknown$/i;

export function appendTail(current, chunk) {
  const next = current + String(chunk);
  return next.length > MAX_STDIO_TAIL_CHARS ? next.slice(-MAX_STDIO_TAIL_CHARS) : next;
}

export function writeReportAtomic(reportPath, report) {
  fs.mkdirSync(path.dirname(reportPath), { recursive: true });
  const tmpPath = `${reportPath}.${process.pid}.${crypto.randomUUID()}.tmp`;
  fs.writeFileSync(tmpPath, JSON.stringify(report, null, 2) + "\n", "utf8");
  fs.renameSync(tmpPath, reportPath);
}

export function readExplicitCdpPort() {
  const envPort = Number.parseInt(process.env["TTD_CDP_PORT"] ?? "", 10);
  if (Number.isInteger(envPort) && envPort > 0 && envPort <= 65535) {
    return envPort;
  }
  return null;
}

export async function waitCanvasMounted(cdp, scopeSelector, statsExpr, timeoutMs = 30_000) {
  const ok = await cdp.eval(`
    (async () => {
      const end = Date.now() + ${timeoutMs};
      while (Date.now() < end) {
        const c = document.querySelector(${JSON.stringify(scopeSelector + " canvas")});
        const hasCanvas = Boolean(c && c.width > 0 && c.height > 0);
        const ready = Boolean(${statsExpr});
        if (hasCanvas && ready) return true;
        await new Promise((r) => setTimeout(r, 120));
      }
      return false;
    })()
  `);
  return ok === true;
}

export async function recordRssSample(cdp, rootPid, samples, phase) {
  const snap = measureProcessTreeWorkingSet(rootPid);
  let jsHeapMiB = null;
  try {
    const perf = await cdp.send("Performance.getMetrics");
    const used = perf?.metrics?.find((m) => m.name === "JSHeapUsedSize")?.value;
    const total = perf?.metrics?.find((m) => m.name === "JSHeapTotalSize")?.value;
    if (typeof used === "number" && typeof total === "number") {
      jsHeapMiB = {
        used: Number((used / (1024 * 1024)).toFixed(2)),
        total: Number((total / (1024 * 1024)).toFixed(2)),
      };
    }
  } catch {
    // Optional diagnostic metric.
  }
  samples.push({ phase, jsHeapMiB, ...snap });
  console.log(
    `[rss] ${phase.padEnd(22)} total=${snap.totalMiB.toFixed(2).padStart(8)} MiB  commit=${snap.privateCommitTotalMiB.toFixed(2).padStart(8)} MiB  (${snap.rows.map((r) => `${r.role}:${r.rssMiB}`).join(", ")})` +
      (jsHeapMiB ? `  jsHeap=${jsHeapMiB.used}/${jsHeapMiB.total}` : ""),
  );
  return snap;
}

const MAX_MODAL_RESOLUTIONS_PER_SEASON = 8;

export async function resolveBlockingModalIfOpen(cdp) {
  const modalState = await cdp.eval(`
    (async () => {
      const findModal = () =>
        document.querySelector('[data-testid="overlay-event_modal"]') ||
        document.querySelector('[data-testid="overlay-perk_picker"]');
      const initial = findModal();
      if (!initial) return { found: false };
      const modalId = initial.getAttribute("data-testid") || "unknown";
      const pickButton = (modal) => {
        if (modal.getAttribute("data-testid") === "overlay-event_modal") {
          const direct = modal.querySelector([
            '[data-testid^="btn-event-choice-"]:not([disabled])',
            '[data-testid^="btn-mercy-"]:not([disabled])',
            '[data-testid="event-payload-perk"] button:not([disabled])',
          ].join(", "));
          if (direct) return direct;
          const eventPayload = modal.querySelector('[data-testid="event-payload-event"]');
          if (eventPayload && !eventPayload.querySelector('[data-testid^="btn-event-choice-"]')) {
            const closeEmpty = eventPayload.querySelector('button:not([disabled])');
            if (closeEmpty) return closeEmpty;
          }
          return modal.querySelector('[data-testid="btn-event-close"]:not([disabled])');
        }
        return (
          modal.querySelector('[data-testid="btn-perk-claim"]:not([disabled])') ||
          modal.querySelector('[data-testid^="perk-offer-"] button:not([disabled])') ||
          modal.querySelector('[data-testid="btn-close-perk_picker"]:not([disabled])')
        );
      };
      const end = Date.now() + 10000;
      while (Date.now() < end) {
        const cur = findModal();
        if (!cur) return { found: true, modalId, closed: true, clicked: false };
        const btn = pickButton(cur);
        if (btn && !btn.disabled) {
          const label = (btn.getAttribute("data-testid") || btn.textContent || "").trim().slice(0, 80);
          btn.click();
          const closeEnd = Date.now() + 10000;
          while (Date.now() < closeEnd) {
            if (!document.querySelector('[data-testid="' + modalId + '"]')) {
              return { found: true, modalId, closed: true, clicked: true, label };
            }
            await new Promise((r) => setTimeout(r, 80));
          }
          return { found: true, modalId, closed: false, clicked: true, label };
        }
        await new Promise((r) => setTimeout(r, 80));
      }
      const preview = (findModal()?.textContent || "").replace(/\\s+/g, " ").trim().slice(0, 200);
      return { found: true, modalId, closed: false, clicked: false, preview };
    })()
  `);
  if (!modalState?.found) return false;
  if (!modalState.closed) {
    throw new Error(
      `Unable to resolve open ${modalState.modalId} (clicked=${modalState.clicked}): ${modalState.preview ?? modalState.label ?? ""}`,
    );
  }
  console.log(
    `[rss] resolved ${modalState.modalId}${modalState.label ? ` via "${modalState.label}"` : " (auto-closed)"}`,
  );
  await sleep(150);
  return true;
}

export async function stepOneSeasonWithModals(cdp) {
  const before = await cdp.eval(
    `document.querySelector('[data-testid="stat-year-season"]')?.textContent?.trim() ?? ""`,
  );
  let advanced = false;
  for (let attempt = 0; attempt <= MAX_MODAL_RESOLUTIONS_PER_SEASON; attempt += 1) {
    const curYs = await cdp.eval(
      `document.querySelector('[data-testid="stat-year-season"]')?.textContent?.trim() ?? ""`,
    );
    if (await resolveBlockingModalIfOpen(cdp)) {
      continue;
    }
    if (curYs !== "" && curYs !== before) {
      advanced = true;
      break;
    }
    await clickTestId(cdp, "btn-next-season");
    const outcome = await cdp.eval(`
      (async () => {
        const end = Date.now() + 30000;
        while (Date.now() < end) {
          if (
            document.querySelector('[data-testid="overlay-event_modal"]') ||
            document.querySelector('[data-testid="overlay-perk_picker"]')
          ) {
            return { status: "modal" };
          }
          const btn = document.querySelector('[data-testid="btn-next-season"]');
          const ys = document.querySelector('[data-testid="stat-year-season"]')?.textContent?.trim() ?? "";
          if (btn && !btn.disabled && ys !== "" && ys !== ${JSON.stringify(before)}) {
            return { status: "advanced", ys };
          }
          await new Promise((r) => setTimeout(r, 80));
        }
        return { status: "timeout" };
      })()
    `);
    if (outcome?.status === "modal") {
      await resolveBlockingModalIfOpen(cdp);
      continue;
    }
    if (outcome?.status === "advanced") {
      advanced = true;
      break;
    }
    throw new Error("Timed out advancing live season from " + before);
  }
  if (!advanced) {
    throw new Error(
      `Exceeded ${MAX_MODAL_RESOLUTIONS_PER_SEASON} blocking modals advancing from ${before}`,
    );
  }
  await sleep(300);
  await resolveBlockingModalIfOpen(cdp);
}

export async function waitElectronReadyAndProbeGpu(cdp) {
  await cdp.eval(`
    (async () => {
      const end = Date.now() + 30000;
      while (Date.now() < end) {
        const tr = document.querySelector('[data-testid="stat-transport"]');
        const btn = document.querySelector('[data-testid="btn-import-y200"]');
        const living = document.querySelector('[data-testid="stat-living"]')?.textContent?.trim();
        const hasWorld = Boolean(living && living !== "—" && living !== "0");
        if (tr && tr.textContent === "electron" && ((btn && !btn.disabled) || hasWorld)) {
          return true;
        }
        await new Promise((r) => setTimeout(r, 100));
      }
      throw new Error("Timed out waiting for Electron transport and import button");
    })()
  `);
  const gpuInfo = await cdp.eval(`
    (() => {
      const c = document.createElement("canvas");
      const gl = c.getContext("webgl2") || c.getContext("webgl");
      if (!gl) return { renderer: "none", vendor: "none" };
      const dbg = gl.getExtension("WEBGL_debug_renderer_info");
      const info = {
        renderer: dbg ? gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER),
        vendor: dbg ? gl.getParameter(dbg.UNMASKED_VENDOR_WEBGL) : gl.getParameter(gl.VENDOR),
      };
      gl.getExtension("WEBGL_lose_context")?.loseContext();
      c.width = 0;
      c.height = 0;
      return info;
    })()
  `);
  await cdp.send("Performance.enable").catch(() => undefined);
  const displayInfo = await cdp.eval(`
    (() => {
      const c = document.querySelector("canvas");
      return {
        dpr: window.devicePixelRatio || 1,
        innerWidth: window.innerWidth,
        innerHeight: window.innerHeight,
        canvasWidth: c ? c.width : 0,
        canvasHeight: c ? c.height : 0,
        canvasCssWidth: c ? Math.round(c.getBoundingClientRect().width) : 0,
        canvasCssHeight: c ? Math.round(c.getBoundingClientRect().height) : 0,
      };
    })()
  `);
  return { gpuInfo, displayInfo };
}
