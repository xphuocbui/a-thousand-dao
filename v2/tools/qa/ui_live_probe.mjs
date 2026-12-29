/**
 * Wave 20 live DOM, WebGL DPR & Đạo Đồ animation pre-flight probe (`IC-W20-07`).
 *
 * Usage:
 *   node v2/tools/qa/ui_live_probe.mjs --url http://127.0.0.1:4175/ \
 *     --out-dir production/qa/ui-visual-clone/v2-1080p [--dpr 1] \
 *     [--screens map,dao_do,refining] [--wait-ms 650] [--reduced-motion] \
 *     [--json-out production/qa/ui-visual-clone/v2-1080p/live_probe.json] \
 *     [--skip-y200] [--skip-nav]
 */

import fs from "node:fs";
import path from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_MANIFEST = path.join(__dirname, "ui_visual_manifest.json");
const require = createRequire(import.meta.url);

function loadPlaywright() {
  const roots = [
    path.resolve(__dirname, "../../apps/web/node_modules"),
    path.resolve(__dirname, "../../node_modules"),
    process.cwd(),
  ];
  for (const modName of ["@playwright/test", "playwright", "playwright-core"]) {
    try {
      const resolved = require.resolve(modName, { paths: roots });
      return require(resolved);
    } catch {
      // Try next candidate.
    }
  }
  throw new Error(
    "Playwright not found. Install @playwright/test under v2/apps/web or v2/.",
  );
}

/** Y200 runs need the dev import button, which a plain boot hides behind the Title Screen (T-105). */
function resolveProbeUrl(rawUrl, skipY200) {
  if (skipY200) return rawUrl;
  const u = new URL(rawUrl);
  if (!u.searchParams.has("e2e") && !u.searchParams.has("dev")) u.searchParams.set("e2e", "1");
  return u.href;
}

function parseArgs(argv) {
  const opts = {
    url: "http://127.0.0.1:4175/",
    outDir: "production/qa/ui-visual-clone/v2-1080p",
    manifest: DEFAULT_MANIFEST,
    dpr: 1,
    screens: null,
    waitMs: 650,
    reducedMotion: false,
    jsonOut: null,
    skipNav: false,
    skipY200: false,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    const next = argv[i + 1];
    if (arg === "--url" && next) {
      opts.url = next;
      i += 1;
    } else if (arg === "--out-dir" && next) {
      opts.outDir = next;
      i += 1;
    } else if (arg === "--manifest" && next) {
      opts.manifest = next;
      i += 1;
    } else if (arg === "--dpr" && next) {
      opts.dpr = Number(next);
      i += 1;
    } else if (arg === "--screens" && next) {
      opts.screens = new Set(
        next.split(",").map((s) => s.trim()).filter(Boolean),
      );
      i += 1;
    } else if (arg === "--wait-ms" && next) {
      opts.waitMs = Number(next);
      i += 1;
    } else if (arg === "--reduced-motion") {
      opts.reducedMotion = true;
    } else if (arg === "--json-out" && next) {
      opts.jsonOut = next;
      i += 1;
    } else if (arg === "--skip-nav") {
      opts.skipNav = true;
    } else if (arg === "--skip-y200") {
      opts.skipY200 = true;
    } else if (arg === "--help" || arg === "-h") {
      console.log(
        "Usage: node ui_live_probe.mjs [--url U] [--out-dir D] [--manifest M] " +
          "[--dpr N] [--screens csv] [--wait-ms MS] [--reduced-motion] " +
          "[--json-out P] [--skip-y200] [--skip-nav]",
      );
      process.exit(0);
    }
  }
  if (!Number.isFinite(opts.dpr) || opts.dpr <= 0) {
    throw new Error(`Invalid --dpr: ${opts.dpr}`);
  }
  if (!Number.isFinite(opts.waitMs) || opts.waitMs < 0) {
    throw new Error(`Invalid --wait-ms: ${opts.waitMs}`);
  }
  if (!opts.jsonOut) {
    opts.jsonOut = path.join(opts.outDir, "live_probe.json");
  }
  return opts;
}

function readManifest(manifestPath) {
  const raw = fs.readFileSync(manifestPath, "utf8");
  return JSON.parse(raw);
}

function matchesScreenFilter(entry, filterSet) {
  if (!filterSet || filterSet.size === 0) return true;
  if (filterSet.has(entry.id)) return true;
  if (entry.v2) {
    const stem = path.basename(entry.v2, path.extname(entry.v2));
    if (filterSet.has(stem)) return true;
  }
  return false;
}

async function auditImages(page, screenName, defaults) {
  const minPx = defaults.minImgSizePx ?? 16;
  const blurMin = defaults.blurRatioMin ?? 0.85;
  const maxAspect = defaults.aspectDistortionMax ?? 2.0;
  return page.evaluate(
    ({ screen, minSize, ratioMin, aspectMax }) => {
      const results = [];
      const imgs = Array.from(document.querySelectorAll("img"));
      for (const img of imgs) {
        const style = window.getComputedStyle(img);
        if (style.display === "none" || style.visibility === "hidden") continue;
        if (Number(style.opacity || "1") <= 0.01) continue;
        const rect = img.getBoundingClientRect();
        const renW = Math.round(rect.width);
        const renH = Math.round(rect.height);
        if (renW < minSize || renH < minSize) continue;
        const natW = img.naturalWidth;
        const natH = img.naturalHeight;
        const src = img.getAttribute("src") || img.currentSrc || "";
        if (!img.complete || natW === 0 || natH === 0) {
          results.push({
            screen,
            src,
            natW,
            natH,
            renW,
            renH,
            ratio: 0,
            aspectDistortion: 0,
            broken: true,
          });
          continue;
        }
        const ratioW = natW / renW;
        const ratioH = natH / renH;
        const ratio = Math.round(Math.min(ratioW, ratioH) * 100) / 100;
        const natAspect = natW / natH;
        const renAspect = renW / renH;
        const aspectDistortion =
          Math.round(Math.max(natAspect / renAspect, renAspect / natAspect) * 100) / 100;
        if (ratio < ratioMin || aspectDistortion > aspectMax) {
          results.push({
            screen,
            src,
            natW,
            natH,
            renW,
            renH,
            ratio,
            aspectDistortion,
            broken: false,
          });
        }
      }
      return results;
    },
    { screen: screenName, minSize: minPx, ratioMin: blurMin, aspectMax: maxAspect },
  );
}

async function auditCanvases(page, screenName, dprRatioMin) {
  return page.evaluate(
    ({ screen, minRatio }) => {
      const dpr = window.devicePixelRatio || 1;
      const daoStats =
        typeof window.__ttdDaoDoStats === "function"
          ? (() => {
              try {
                const s = window.__ttdDaoDoStats();
                return {
                  renderCount: s?.renderCount ?? null,
                  halosLoaded: s?.halosLoaded ?? null,
                  sheetsLoaded: s?.sheetsLoaded ?? null,
                  nodeCount: s?.nodeCount ?? null,
                };
              } catch {
                return null;
              }
            })()
          : null;
      const out = [];
      for (const canvas of Array.from(document.querySelectorAll("canvas"))) {
        const style = window.getComputedStyle(canvas);
        if (style.display === "none" || style.visibility === "hidden") continue;
        const rect = canvas.getBoundingClientRect();
        const cssW = Math.round(rect.width);
        const cssH = Math.round(rect.height);
        if (cssW < 16 || cssH < 16) continue;
        const bufW = canvas.width;
        const bufH = canvas.height;
        const effectiveDpr = Math.round((bufW / cssW) * 1000) / 1000;
        const dprRatio = Math.round((effectiveDpr / dpr) * 1000) / 1000;
        let maxTextureSize = null;
        let webglVersion = null;
        try {
          const gl =
            canvas.getContext("webgl2") || canvas.getContext("webgl");
          if (gl) {
            maxTextureSize = gl.getParameter(gl.MAX_TEXTURE_SIZE);
            webglVersion =
              typeof WebGL2RenderingContext !== "undefined" &&
              gl instanceof WebGL2RenderingContext
                ? 2
                : 1;
          }
        } catch {
          // Non-WebGL canvas or restricted context.
        }
        out.push({
          screen,
          className: String(canvas.className || ""),
          cssW,
          cssH,
          bufW,
          bufH,
          effectiveDpr,
          devicePixelRatio: dpr,
          dprRatio,
          belowNativeDpr: dprRatio < minRatio,
          webglVersion,
          maxTextureSize,
          daoStats,
        });
      }
      return out;
    },
    { screen: screenName, minRatio: dprRatioMin },
  );
}

async function auditModalChrome(page, entry, maxOverflowPx) {
  const dialogId = entry.probe?.dialogTestId;
  if (!dialogId) return null;
  return page.evaluate(
    ({ screen, testId, checkNoScroll, overflowLimit }) => {
      const el = document.querySelector(`[data-testid="${testId}"]`);
      if (!el) return { screen, testId, found: false };
      const style = window.getComputedStyle(el);
      const borderImageSource = String(style.borderImageSource || "");
      const hasFrameWindow = borderImageSource.includes("frame_window");
      const rawCheckboxCount = el.querySelectorAll('input[type="checkbox"]').length;
      const scrollHeight = el.scrollHeight;
      const clientHeight = el.clientHeight;
      const overflowOk = !checkNoScroll || scrollHeight <= clientHeight + overflowLimit;
      const backdrop = el.parentElement;
      const backdropBg = backdrop ? window.getComputedStyle(backdrop).backgroundColor : "";
      return {
        screen,
        testId,
        found: true,
        width: Math.round(el.getBoundingClientRect().width),
        height: Math.round(el.getBoundingClientRect().height),
        scrollHeight,
        clientHeight,
        overflowOk,
        hasFrameWindow,
        borderImageSource,
        rawCheckboxCount,
        backdropBg,
      };
    },
    {
      screen: entry.id,
      testId: dialogId,
      checkNoScroll: Boolean(entry.probe?.checkNoScroll),
      overflowLimit: maxOverflowPx,
    },
  );
}

async function probeDaoDoAnimation(page, waitMs, reducedMotion) {
  const readStats = () =>
    page.evaluate(() => {
      if (typeof window.__ttdDaoDoStats !== "function") return null;
      try {
        const s = window.__ttdDaoDoStats();
        return {
          renderCount: Number(s?.renderCount ?? 0),
          halosLoaded: Number(s?.halosLoaded ?? 0),
          sheetsLoaded: Number(s?.sheetsLoaded ?? 0),
        };
      } catch {
        return null;
      }
    });
  const s1 = await readStats();
  const f1 = await page.screenshot({ type: "png" });
  await page.waitForTimeout(waitMs);
  const f2 = await page.screenshot({ type: "png" });
  const s2 = await readStats();
  const identicalFrames = Buffer.compare(f1, f2) === 0;
  const renderCountDelta =
    s1 && s2 ? s2.renderCount - s1.renderCount : 0;
  const halosLoaded = s2?.halosLoaded ?? s1?.halosLoaded ?? 0;
  const sheetsLoaded = s2?.sheetsLoaded ?? s1?.sheetsLoaded ?? 0;
  const frozenWheel = identicalFrames || renderCountDelta === 0;
  return {
    waitMs,
    reducedMotion,
    frame1Bytes: f1.length,
    frame2Bytes: f2.length,
    identicalFrames,
    renderCountDelta,
    halosLoaded,
    sheetsLoaded,
    frozenWheel,
  };
}

async function isSelectorVisible(page, selector) {
  return page.evaluate((sel) => {
    const els = Array.from(document.querySelectorAll(sel));
    for (const el of els) {
      const style = window.getComputedStyle(el);
      if (style.display === "none" || style.visibility === "hidden") continue;
      if (Number(style.opacity || "1") <= 0.01) continue;
      const rect = el.getBoundingClientRect();
      if (rect.width > 0 && rect.height > 0) return true;
    }
    return false;
  }, selector);
}

async function waitForRafFrames(page, frames = 2) {
  await page.evaluate(
    (count) =>
      new Promise((resolve) => {
        let left = Math.max(1, count);
        const step = () => {
          left -= 1;
          if (left <= 0) resolve();
          else requestAnimationFrame(step);
        };
        requestAnimationFrame(step);
      }),
    frames,
  );
}

async function probeMapInteractionParity(page, outDir) {
  const prep = await page.evaluate(() => {
    const ctrl = window.__ttdMapControls;
    if (!ctrl || typeof ctrl.getInfo !== "function" || typeof ctrl.getProvinceScreenPoint !== "function") {
      return null;
    }
    const info = ctrl.getInfo();
    const vw = window.innerWidth || 1920;
    const vh = window.innerHeight || 1080;
    const cx = vw * 0.5;
    const cy = vh * 0.5;
    const maxId = Math.max(0, Number(info.provinceCount || 0));
    const candidates = [];
    for (let id = 1; id <= maxId; id += 1) {
      const pt = ctrl.getProvinceScreenPoint(id);
      if (!pt || !Number.isFinite(pt[0]) || !Number.isFinite(pt[1])) continue;
      if (pt[0] < 160 || pt[0] > vw - 160 || pt[1] < 140 || pt[1] > vh - 180) continue;
      const dist = Math.hypot(pt[0] - cx, pt[1] - cy);
      candidates.push({ id, x: pt[0], y: pt[1], dist });
    }
    candidates.sort((a, b) => a.dist - b.dist);
    return {
      vw,
      vh,
      origX: Number(info.centerTileX || 0),
      origY: Number(info.centerTileY || 0),
      origZoom: Number(info.pxPerTile || 1.5),
      candidates: candidates.slice(0, 6),
    };
  });

  if (!prep || prep.candidates.length === 0) {
    return {
      available: false,
      targetProvinceId: 0,
      hoverProvinceId: 0,
      pxPerTile: 0,
      provincesWindowOpened: false,
      lockedTooltipOpened: false,
      screenshot: null,
      screenshots: [],
    };
  }

  const target = prep.candidates[0];
  const approxTx = prep.origX + (target.x - prep.vw * 0.5) / Math.max(prep.origZoom, 0.01);
  const approxTy = prep.origY + (target.y - prep.vh * 0.5) / Math.max(prep.origZoom, 0.01);

  await page.evaluate(
    ([tx, ty]) => {
      window.__ttdMapControls?.focusTile([tx, ty], 20);
    },
    [approxTx, approxTy],
  );

  const zoomDeadline = Date.now() + 1800;
  let infoAfterZoom = null;
  while (Date.now() < zoomDeadline) {
    infoAfterZoom = await page.evaluate(() => window.__ttdMapControls?.getInfo() ?? null);
    if (infoAfterZoom && Number(infoAfterZoom.pxPerTile || 0) >= 18) break;
    await page.waitForTimeout(100);
  }
  await waitForRafFrames(page, 2);

  const hoverCandidates = await page.evaluate(
    ({ id, vw, vh }) => {
      const minX = 160;
      const maxX = Math.max(minX, vw - 300);
      const minY = 120;
      const maxY = Math.max(minY, vh - 180);
      const isCanvasAt = (x, y) => {
        if (!Number.isFinite(x) || !Number.isFinite(y)) return false;
        if (x < minX || x > maxX || y < minY || y > maxY) return false;
        return document.elementFromPoint(x, y)?.tagName === "CANVAS";
      };

      const pts = [];
      const seen = new Set();
      const pushIfCanvas = (x, y) => {
        const rx = Math.round(x);
        const ry = Math.round(y);
        const key = `${rx},${ry}`;
        if (seen.has(key)) return;
        if (!isCanvasAt(rx, ry)) return;
        seen.add(key);
        pts.push([rx, ry]);
      };

      const pt = window.__ttdMapControls?.getProvinceScreenPoint(id);
      if (pt && Number.isFinite(pt[0]) && Number.isFinite(pt[1])) {
        pushIfCanvas(pt[0], pt[1]);
      }

      const baseX = vw * 0.42;
      const baseY = vh * 0.48;
      const gridOffsets = [
        [0, 0],
        [-90, 0],
        [90, 0],
        [0, -90],
        [0, 90],
        [-120, -90],
        [120, -90],
        [-120, 90],
        [120, 90],
        [-200, 0],
        [200, 0],
        [0, -160],
        [0, 160],
      ];
      for (const [dx, dy] of gridOffsets) {
        pushIfCanvas(baseX + dx, baseY + dy);
      }
      return pts;
    },
    { id: target.id, vw: prep.vw, vh: prep.vh },
  );

  let hx = hoverCandidates.length > 0 ? hoverCandidates[0][0] : Math.round(prep.vw * 0.42);
  let hy = hoverCandidates.length > 0 ? hoverCandidates[0][1] : Math.round(prep.vh * 0.48);
  let hoverInfo = null;
  let hoverProvinceId = 0;

  for (let i = 0; i < hoverCandidates.length; i += 1) {
    const [cx, cy] = hoverCandidates[i];
    await page.mouse.move(cx, cy);
    await page.waitForTimeout(160);
    await waitForRafFrames(page, 2);
    const info = await page.evaluate(() => window.__ttdMapControls?.getInfo() ?? null);
    const pid = Number(info?.hoverProvinceId ?? 0);
    hx = cx;
    hy = cy;
    hoverInfo = info;
    hoverProvinceId = pid;
    if (pid > 0) break;
  }

  if (!hoverInfo) {
    await page.mouse.move(hx, hy);
    await page.waitForTimeout(220);
    await waitForRafFrames(page, 2);
    hoverInfo = await page.evaluate(() => window.__ttdMapControls?.getInfo() ?? null);
    hoverProvinceId = Number(hoverInfo?.hoverProvinceId ?? 0);
  }
  const pxPerTile = Math.round(Number(hoverInfo?.pxPerTile ?? 0) * 100) / 100;

  const shotName = "map_zoom_hover_prov.png";
  await page.screenshot({ path: path.join(outDir, shotName), type: "png" });
  const screenshots = [shotName];

  let provincesWindowOpened = false;
  let lockedTooltipOpened = false;
  const clickOffsets = [
    [0, 0],
    [36, 0],
    [-36, 0],
    [0, 36],
    [0, -36],
  ];
  for (let i = 0; i < clickOffsets.length; i += 1) {
    const cx = hx + clickOffsets[i][0];
    const cy = hy + clickOffsets[i][1];
    await page.mouse.click(cx, cy);
    await page
      .locator(
        '[data-testid="window-provinces"], [data-testid="window-host-drawer"][data-window-kind="provinces"], [data-testid="tooltip-locked-0"]',
      )
      .first()
      .waitFor({ state: "visible", timeout: 2000 })
      .catch(() => undefined);
    provincesWindowOpened =
      (await isSelectorVisible(page, '[data-testid="window-provinces"]')) ||
      (await isSelectorVisible(page, '[data-testid="window-host-drawer"][data-window-kind="provinces"]'));
    lockedTooltipOpened = await isSelectorVisible(page, '[data-testid="tooltip-locked-0"]');
    if (provincesWindowOpened) {
      await page.waitForTimeout(150);
      const clickShotName = "map_click_provinces.png";
      await page.screenshot({ path: path.join(outDir, clickShotName), type: "png" });
      screenshots.push(clickShotName);
    }
    if (provincesWindowOpened || lockedTooltipOpened) break;
    // Retry an offset only if a pin/place/character/abode/works window intercepted the province center.
    const interceptedByPin = await page.evaluate(() =>
      ["window-places", "window-works", "window-character", "window-abode"].some((id) => {
        const el = document.querySelector(`[data-testid="${id}"]`);
        if (!el) return false;
        const st = window.getComputedStyle(el);
        const r = el.getBoundingClientRect();
        return st.display !== "none" && st.visibility !== "hidden" && r.width > 0 && r.height > 0;
      }),
    );
    if (!interceptedByPin) break;
    await page.keyboard.press("Escape");
    await page.waitForTimeout(150);
    hx = cx;
    hy = cy;
  }

  await page.keyboard.press("Escape");
  await page.waitForTimeout(150);
  await page.evaluate(
    ([ox, oy, oz]) => {
      window.__ttdMapControls?.focusTile([ox, oy], oz);
    },
    [prep.origX, prep.origY, prep.origZoom],
  );
  const restoreDeadline = Date.now() + 1200;
  while (Date.now() < restoreDeadline) {
    const cur = await page.evaluate(() => window.__ttdMapControls?.getInfo() ?? null);
    if (cur && Math.abs(Number(cur.pxPerTile || 0) - prep.origZoom) < 0.25) break;
    await page.waitForTimeout(100);
  }
  await waitForRafFrames(page, 2);

  return {
    available: true,
    targetProvinceId: target.id,
    hoverProvinceId,
    pxPerTile,
    provincesWindowOpened,
    lockedTooltipOpened,
    screenshot: shotName,
    screenshots,
  };
}

async function probeDaoDoHoverParity(page, outDir) {
  const hasControls = await page.evaluate(
    () => typeof window.__ttdDaoDoControls === "object" && window.__ttdDaoDoControls !== null,
  );
  if (!hasControls) {
    return {
      available: false,
      notableNodeId: null,
      roadNodeId: null,
      notableCardPresent: false,
      notableTitle: "",
      notableHasMedallion: false,
      roadCardPresent: false,
      roadTitle: "",
      roadHasStatsOrGrants: false,
      genericTooltipVisible: false,
      genericBreakdownVisible: false,
      dualSurfaceDetected: false,
      screenshots: [],
    };
  }

  const resolvedIds = await page.evaluate(() => {
    const ctrl = window.__ttdDaoDoControls;
    const findFirstValid = (candidates) => {
      for (const id of candidates) {
        try {
          if (ctrl.getNodeScreenPoint(id) !== null) return id;
        } catch {
          // Ignore missing IDs.
        }
      }
      return candidates[0];
    };
    // Live dao_do_map.json: #693 = notable "Fire Start (Hỏa Khởi)", #1 = unnamed road node.
    return {
      notableId: findFirstValid([693, 694, 695, 696, 697]),
      roadId: findFirstValid([1, 2, 3, 4, 5]),
    };
  });

  const sampleHoverCard = async (nodeId, shotName) => {
    await page.evaluate((id) => {
      const ctrl = window.__ttdDaoDoControls;
      if (!ctrl) return;
      if (typeof ctrl.focusNode === "function") ctrl.focusNode(id);
      ctrl.hoverNodeById(id);
    }, nodeId);
    await page.waitForTimeout(320);
    await waitForRafFrames(page, 2);

    const dom = await page.evaluate(() => {
      const isVis = (sel) => {
        const el = document.querySelector(sel);
        if (!el) return false;
        const style = window.getComputedStyle(el);
        if (style.display === "none" || style.visibility === "hidden") return false;
        if (Number(style.opacity || "1") <= 0.01) return false;
        const rect = el.getBoundingClientRect();
        return rect.width > 0 && rect.height > 0;
      };
      const titleEl = document.querySelector('[data-testid="dao-hover-title"]');
      const statsEl = document.querySelector('[data-testid="dao-hover-stats"]');
      return {
        cardPresent: isVis('[data-testid="dao-node-hover-card"]'),
        title: (titleEl?.textContent ?? "").trim(),
        hasMedallion: isVis('[data-testid="dao-hover-medallion"]'),
        hasStatsOrGrants: isVis('[data-testid="dao-hover-stats"]') && (statsEl?.textContent ?? "").trim().length > 0,
        genericTooltipVisible: isVis('[data-testid="tooltip-card-0"]'),
        genericBreakdownVisible: isVis('[data-testid="breakdown-table"]'),
      };
    });

    await page.screenshot({ path: path.join(outDir, shotName), type: "png" });
    return dom;
  };

  const notable = await sampleHoverCard(resolvedIds.notableId, "dao_do_hover_notable.png");
  const road = await sampleHoverCard(resolvedIds.roadId, "dao_do_hover_road.png");

  await page.evaluate((id) => {
    const ctrl = window.__ttdDaoDoControls;
    if (!ctrl) return;
    if (typeof ctrl.focusNode === "function") ctrl.focusNode(id);
    ctrl.selectNodeById(id);
  }, resolvedIds.notableId);
  await page.waitForTimeout(320);
  await waitForRafFrames(page, 2);

  const clickState = await page.evaluate(() => {
    const isVis = (sel) => {
      const el = document.querySelector(sel);
      if (!el) return false;
      const style = window.getComputedStyle(el);
      if (style.display === "none" || style.visibility === "hidden") return false;
      if (Number(style.opacity || "1") <= 0.01) return false;
      const rect = el.getBoundingClientRect();
      return rect.width > 0 && rect.height > 0;
    };
    const tooltipVisible = isVis('[data-testid="tooltip-card-0"]');
    const inspectorVisible = isVis('[data-testid="dao-node-inspector"]');
    const hoverCardVisible = isVis('[data-testid="dao-node-hover-card"]');
    return {
      tooltipVisible,
      inspectorVisible,
      hoverCardVisible,
      dualSurfaceDetected:
        (tooltipVisible && inspectorVisible) || (hoverCardVisible && tooltipVisible),
    };
  });

  // Unwind pinned hover card -> planned route cleanly while staying on dao_do;
  // closeActiveChrome verifies dao_do exits completely with zero inert background left behind.
  const clearPlanBtn = page.locator('[data-testid="btn-dao-clear-plan"]');
  if (await clearPlanBtn.isVisible().catch(() => false) && await clearPlanBtn.isEnabled().catch(() => false)) {
    await clearPlanBtn.click({ timeout: 800 }).catch(() => undefined);
    await page.waitForTimeout(100);
  }
  const closeHoverBtn = page.locator('[data-testid="btn-hover-card-close"]');
  if (await closeHoverBtn.isVisible().catch(() => false)) {
    await closeHoverBtn.click({ timeout: 800 }).catch(() => undefined);
    await page.waitForTimeout(100);
  }
  for (let i = 0; i < 3; i += 1) {
    const hasSubOverlay = await page.evaluate(() => Boolean(
      document.querySelector('[data-testid="dao-node-hover-card"][data-pinned="true"], [data-testid="dao-mastery-popover"], [data-testid="way-glimpse-modal"]'),
    ));
    if (!hasSubOverlay) break;
    await page.keyboard.press("Escape");
    await page.waitForTimeout(120);
  }

  return {
    available: true,
    notableNodeId: resolvedIds.notableId,
    roadNodeId: resolvedIds.roadId,
    notableCardPresent: notable.cardPresent,
    notableTitle: notable.title,
    notableHasMedallion: notable.hasMedallion,
    roadCardPresent: road.cardPresent,
    roadTitle: road.title,
    roadHasStatsOrGrants: road.hasStatsOrGrants,
    genericTooltipVisible: notable.genericTooltipVisible || road.genericTooltipVisible,
    genericBreakdownVisible: notable.genericBreakdownVisible || road.genericBreakdownVisible,
    dualSurfaceDetected: clickState.dualSurfaceDetected,
    screenshots: ["dao_do_hover_notable.png", "dao_do_hover_road.png"],
  };
}

async function readMapAuditStats(page) {
  return page.evaluate(() => {
    if (typeof window.__ttdMapAuditStats !== "function") return null;
    try {
      const s = window.__ttdMapAuditStats();
      if (!s || typeof s !== "object") return null;
      return {
        lens: String(s.lens ?? ""),
        totalProvinces: Number(s.totalProvinces ?? 0),
        greatSectProvinces: Number(s.greatSectProvinces ?? 0),
        minorInHeldRegionCount: Number(s.minorInHeldRegionCount ?? 0),
        untintedInHeldRegionCount: Number(s.untintedInHeldRegionCount ?? 0),
        doubleBorderSegmentCount: Number(s.doubleBorderSegmentCount ?? 0),
        intraRegionDoubleBorderCount: Number(s.intraRegionDoubleBorderCount ?? 0),
        regionBorderSegmentCount: Number(s.regionBorderSegmentCount ?? 0),
        provinceBorderSegmentCount: Number(s.provinceBorderSegmentCount ?? 0),
      };
    } catch {
      return null;
    }
  });
}

async function waitForMapAuditStats(page, timeoutMs = 3000) {
  const deadline = Date.now() + timeoutMs;
  let last = null;
  while (Date.now() < deadline) {
    last = await readMapAuditStats(page);
    if (last && last.totalProvinces > 0) return last;
    await page.waitForTimeout(150);
  }
  return last;
}

async function bootLiveWorld(page, opts) {
  const boot = {
    transport: null,
    y200Imported: false,
    livingCount: null,
  };
  if (opts.skipNav && opts.skipY200) {
    await page.waitForTimeout(800);
    return boot;
  }

  const transportLoc = page.locator('[data-testid="stat-transport"]').first();
  try {
    await transportLoc.waitFor({ state: "visible", timeout: 30000 });
    const readyHandle = await page.waitForFunction(
      () => {
        const el = document.querySelector('[data-testid="stat-transport"]');
        const raw = (el?.textContent ?? "").trim();
        const lower = raw.toLowerCase();
        if (!raw || lower === "connecting" || lower === "loading" || raw === "—") {
          return false;
        }
        return raw;
      },
      null,
      { timeout: 30000 },
    );
    boot.transport = String(await readyHandle.jsonValue());
  } catch (err) {
    console.warn(`[ui_live_probe] stat-transport wait failed: ${err?.message || err}`);
  }

  if (!opts.skipY200) {
    const importBtn = page.locator('[data-testid="btn-import-y200"]').first();
    const importVisible = await importBtn.isVisible().catch(() => false);
    if (importVisible) {
      // Disabled until the game data is indexed (T-132).
      await importBtn.click({ timeout: 45000 });
      const livingHandle = await page.waitForFunction(
        () => {
          const el = document.querySelector('[data-testid="stat-living"]');
          const n = Number((el?.textContent ?? "").replace(/,/g, "").trim());
          return Number.isFinite(n) && n > 0 ? n : false;
        },
        null,
        { timeout: 45000 },
      );
      boot.y200Imported = true;
      boot.livingCount = Number(await livingHandle.jsonValue());
      await page.waitForTimeout(700);
    } else {
      const livingText = await page
        .locator('[data-testid="stat-living"]')
        .first()
        .textContent()
        .catch(() => null);
      const n = Number((livingText ?? "").replace(/,/g, "").trim());
      if (Number.isFinite(n) && n > 0) boot.livingCount = n;
    }
  }

  await dismissOverlappingBanners(page);
  return boot;
}

async function dismissOverlappingBanners(page) {
  for (const testId of ["btn-title-close", "onboarding-hint-dismiss"]) {
    const loc = page.locator(`[data-testid="${testId}"]:visible`).first();
    const vis = await loc.isVisible().catch(() => false);
    if (!vis) continue;
    try {
      await loc.click({ timeout: 1500 });
      await page.waitForTimeout(120);
    } catch {
      // Non-fatal: overlay may already be gone or non-dismissible.
    }
  }
}

async function tryClickTestId(page, testId, options = {}) {
  if (!testId) return { ok: false, reason: "trigger_not_found" };
  const selector = options.scopeSelector
    ? `${options.scopeSelector} [data-testid="${testId}"]`
    : `[data-testid="${testId}"]`;
  const loc = page.locator(`${selector}:visible`).first();
  const waitVisibleMs = options.waitVisibleMs ?? 0;
  try {
    if (waitVisibleMs > 0) {
      await loc.waitFor({ state: "visible", timeout: waitVisibleMs });
    } else if (!(await loc.isVisible())) {
      return { ok: false, reason: "trigger_not_found" };
    }
  } catch {
    return { ok: false, reason: "trigger_not_found" };
  }
  try {
    if (await loc.isDisabled()) {
      console.warn(`[ui_live_probe] click skipped (disabled) for ${testId}`);
      return { ok: false, reason: "click_failed" };
    }
    await loc.click({ timeout: options.clickTimeoutMs ?? 3000 });
    return { ok: true, reason: null };
  } catch (err) {
    console.warn(`[ui_live_probe] click failed for ${testId}: ${err?.message || err}`);
    return { ok: false, reason: "click_failed" };
  }
}

async function openWindowViaRail(page, testId) {
  let res = await tryClickTestId(page, testId);
  if (res.ok || res.reason === "click_failed") return res;

  const more = await tryClickTestId(page, "btn-rail-more");
  if (!more.ok) return more;
  await page.waitForTimeout(150);

  res = await tryClickTestId(page, testId, {
    scopeSelector: '[data-testid="rail-more-drawer"]',
    waitVisibleMs: 1500,
  });
  if (!res.ok) {
    res = await tryClickTestId(page, testId, { waitVisibleMs: 500 });
  }
  if (!res.ok) {
    await page.keyboard.press("Escape").catch(() => undefined);
    await page.waitForTimeout(120);
  }
  return res;
}

async function navigateToScreen(page, entry) {
  const probe = entry.probe;
  if (!probe || probe.type === "none") return { ok: true, reason: null };
  if (probe.type === "map_lens") {
    const loc = page.locator(`[data-testid="${probe.testId}"]:visible`).first();
    const alreadyActive =
      (await loc.isVisible().catch(() => false)) &&
      (await loc.getAttribute("aria-pressed").catch(() => null)) === "true";
    if (alreadyActive) {
      await page.waitForTimeout(probe.waitMs ?? 350);
      return { ok: true, reason: null };
    }
    let res = await tryClickTestId(page, probe.testId, {
      waitVisibleMs: 1000,
      clickTimeoutMs: 6000,
    });
    if (!res.ok && res.reason === "click_failed") {
      await dismissOverlappingBanners(page);
      res = await tryClickTestId(page, probe.testId, {
        waitVisibleMs: 1000,
        clickTimeoutMs: 6000,
      });
    }
    if (!res.ok && res.reason === "trigger_not_found") {
      let toggleRes = await tryClickTestId(page, "btn-lens-menu", { waitVisibleMs: 1500, clickTimeoutMs: 6000 });
      if (!toggleRes.ok) {
        toggleRes = await tryClickTestId(page, "btn-map-lenses-toggle", { waitVisibleMs: 1500, clickTimeoutMs: 6000 });
      }
      if (toggleRes.ok) {
        await page.waitForTimeout(150);
        const lensSlug = probe.testId.startsWith("btn-lens-")
          ? probe.testId.slice("btn-lens-".length)
          : (probe.target ?? "");
        const popScope = '[data-testid="map-lens-popover"]';
        res = await tryClickTestId(page, `lens-option-${lensSlug}`, {
          scopeSelector: popScope,
          waitVisibleMs: 1500,
          clickTimeoutMs: 6000,
        });
        if (!res.ok && probe.target && probe.target !== lensSlug) {
          res = await tryClickTestId(page, `lens-option-${probe.target}`, {
            scopeSelector: popScope,
            waitVisibleMs: 1500,
            clickTimeoutMs: 6000,
          });
        }
        if (!res.ok) {
          res = await tryClickTestId(page, probe.testId, {
            scopeSelector: popScope,
            waitVisibleMs: 1500,
            clickTimeoutMs: 6000,
          });
        }
        if (await isSelectorVisible(page, popScope)) {
          await page.keyboard.press("Escape").catch(() => undefined);
          await page.waitForTimeout(120);
        }
      }
    }
    if (res.ok) await page.waitForTimeout(probe.waitMs ?? 350);
    return res;
  }
  if (probe.type === "window" || probe.type === "dao_do") {
    const res = await openWindowViaRail(page, probe.testId);
    if (res.ok) await page.waitForTimeout(probe.waitMs ?? 350);
    return res;
  }
  if (probe.type === "fight") {
    let res = await tryClickTestId(page, probe.testId);
    if (!res.ok && probe.target === "midplay") {
      res = await openWindowViaRail(page, "btn-open-window-fight");
      if (res.ok) {
        await page.waitForTimeout(300);
        await tryClickTestId(page, "btn-run-practice-fight", { waitVisibleMs: 1200 });
      }
    } else if (!res.ok && probe.target === "autopsy") {
      const opened = await openWindowViaRail(page, "btn-open-window-fight");
      if (opened.ok) {
        await page.waitForTimeout(450);
        res = await tryClickTestId(page, probe.testId, { waitVisibleMs: 2500 });
      } else {
        res = opened;
      }
    }
    if (res.ok) await page.waitForTimeout(probe.waitMs ?? 450);
    return res;
  }
  if (probe.type === "overlay") {
    if (probe.target === "title_new_game") {
      const menuRes = await tryClickTestId(page, "btn-open-game-menu", { waitVisibleMs: 1000 });
      if (!menuRes.ok) return menuRes;
      await page.waitForTimeout(150);
    }
    const res = await tryClickTestId(page, probe.testId, { waitVisibleMs: 1500 });
    if (res.ok) await page.waitForTimeout(probe.waitMs ?? 250);
    return res;
  }
  return { ok: false, reason: "unsupported_probe_type" };
}

async function waitForVisibleImagesDecoded(page, timeoutMs = 4000) {
  await page.evaluate(async (maxWaitMs) => {
    const imgs = Array.from(document.querySelectorAll("img")).filter((img) => {
      const style = window.getComputedStyle(img);
      if (style.display === "none" || style.visibility === "hidden") return false;
      if (Number(style.opacity || "1") <= 0.01) return false;
      const rect = img.getBoundingClientRect();
      return rect.width > 0 && rect.height > 0;
    });
    const waitOne = async (img) => {
      if (!img.complete) {
        await new Promise((resolve) => {
          const done = () => {
            img.removeEventListener("load", done);
            img.removeEventListener("error", done);
            resolve();
          };
          img.addEventListener("load", done, { once: true });
          img.addEventListener("error", done, { once: true });
        });
      }
      if (img.naturalWidth > 0 && typeof img.decode === "function") {
        await img.decode().catch(() => {});
      }
    };
    await Promise.race([
      Promise.all(imgs.map((img) => waitOne(img))),
      new Promise((resolve) => setTimeout(resolve, maxWaitMs)),
    ]);
    await new Promise((resolve) =>
      requestAnimationFrame(() => requestAnimationFrame(() => resolve())),
    );
  }, timeoutMs);
}

async function waitForDaoDoSheets(page, timeoutMs = 8000) {
  const startedAt = Date.now();
  try {
    await page.waitForFunction(
      () => {
        if (typeof window.__ttdDaoDoStats !== "function") return false;
        try {
          const s = window.__ttdDaoDoStats();
          return Number(s?.sheetsLoaded ?? 0) >= 4;
        } catch {
          return false;
        }
      },
      null,
      { timeout: timeoutMs },
    );
  } catch {
    // Proceed even if fewer than 4 sheets decoded within timeout; stats record actual count.
  }
  return Date.now() - startedAt;
}

async function waitForWikiReady(page, timeoutMs = 5000) {
  try {
    await page.waitForFunction(
      () => {
        const root = document.querySelector('[data-testid="window-wiki"]');
        if (!root) return false;
        const text = root.textContent || "";
        if (text.includes("Loading live codex entries")) return false;
        const totalEl = root.querySelector('[data-testid="wiki-total"]');
        const total = Number(totalEl?.getAttribute("data-total") ?? "0");
        const grid = root.querySelector('[data-testid="wiki-entry-pill-grid"]');
        return total > 0 && grid !== null;
      },
      null,
      { timeout: timeoutMs },
    );
  } catch {
    // Non-fatal: screenshot & audit will reflect actual state if wiki stayed empty.
  }
}

async function closeActiveChrome(page, entry) {
  if (entry?.probe?.type === "dao_do") {
    const clearBtn = page.locator('[data-testid="btn-dao-clear-plan"]');
    if (await clearBtn.isVisible().catch(() => false) && await clearBtn.isEnabled().catch(() => false)) {
      await clearBtn.click({ timeout: 800 }).catch(() => undefined);
      await page.waitForTimeout(100);
    }
    for (let attempt = 0; attempt < 6; attempt += 1) {
      const stillOpen = await page.evaluate(() =>
        Boolean(document.querySelector('[data-testid="dao-do-screen"]')),
      );
      if (!stillOpen) break;
      await page.keyboard.press("Escape");
      await page.waitForTimeout(150);
    }
    const stuckOpen = await page.evaluate(() =>
      Boolean(document.querySelector('[data-testid="dao-do-screen"]')),
    );
    if (stuckOpen) {
      await tryClickTestId(page, "btn-dao-back-map", { waitVisibleMs: 1200 });
      await page.waitForTimeout(150);
      const discardBtn = page.locator('[data-testid="btn-confirm-discard-plan"]');
      if (await discardBtn.isVisible().catch(() => false)) {
        await discardBtn.click({ timeout: 800 }).catch(() => undefined);
      }
      await page
        .locator('[data-testid="dao-do-screen"]')
        .waitFor({ state: "detached", timeout: 3000 })
        .catch(() => undefined);
    }
    const remainingInert = await page.evaluate(() => document.querySelectorAll("[inert]").length).catch(() => 0);
    if (remainingInert > 0) {
      console.warn(`[ui_live_probe] dao_do close left ${remainingInert} [inert] element(s)`);
    }
    await page.waitForTimeout(150);
    return;
  }
  if (entry?.probe?.type === "fight") {
    for (let attempt = 0; attempt < 6; attempt += 1) {
      const stillOpen = await page.evaluate(() =>
        Boolean(document.querySelector('[data-testid="full-screen-host"][data-fullscreen-kind="fight"]')) ||
        document.querySelectorAll("[inert]").length > 0,
      );
      if (!stillOpen) break;
      const prepCancel = await tryClickTestId(page, "btn-prep-cancel", { waitVisibleMs: 400, clickTimeoutMs: 6000 });
      if (prepCancel.ok) {
        await page.waitForTimeout(150);
        continue;
      }
      const autopsyPanel = page.locator('[data-testid="fight-autopsy-panel"]:visible').first();
      if (await autopsyPanel.isVisible().catch(() => false)) {
        await autopsyPanel.locator("button").first().click({ timeout: 6000 }).catch(() => undefined);
        await page.waitForTimeout(150);
        continue;
      }
      let exited = await tryClickTestId(page, "btn-verdict-back-map", { waitVisibleMs: 700, clickTimeoutMs: 6000 });
      if (!exited.ok) exited = await tryClickTestId(page, "btn-fight-back-map", { waitVisibleMs: 700, clickTimeoutMs: 6000 });
      if (!exited.ok) exited = await tryClickTestId(page, "btn-fight-back", { waitVisibleMs: 500, clickTimeoutMs: 6000 });
      if (!exited.ok) {
        await page.keyboard.press("Escape").catch(() => undefined);
      }
      await page.waitForTimeout(180);
    }
    const fightHost = page.locator('[data-testid="full-screen-host"][data-fullscreen-kind="fight"]');
    for (let escAttempt = 0; escAttempt < 4; escAttempt += 1) {
      const hostVisible = await fightHost.count().catch(() => 0);
      if (hostVisible === 0) break;
      await page.keyboard.press("Escape").catch(() => undefined);
      await page.waitForTimeout(180);
    }
    await fightHost
      .waitFor({ state: "detached", timeout: 3000 })
      .catch(() => undefined);
    const remainingInert = await page.evaluate(() => document.querySelectorAll("[inert]").length).catch(() => 0);
    if (remainingInert > 0) {
      console.warn(`[ui_live_probe] fight close left ${remainingInert} [inert] element(s)`);
    }
    await page.waitForTimeout(150);
    return;
  }
  await page.keyboard.press("Escape");
  await page.waitForTimeout(150);
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const manifest = readManifest(opts.manifest);
  const defaults = manifest.defaults ?? {};
  const viewport = manifest.viewport ?? { width: 1920, height: 1080 };
  const pw = loadPlaywright();
  const chromium = pw.chromium;
  if (!chromium) throw new Error("Playwright chromium launcher unavailable.");

  fs.mkdirSync(opts.outDir, { recursive: true });
  fs.mkdirSync(path.dirname(opts.jsonOut), { recursive: true });

  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({
    viewport,
    deviceScaleFactor: opts.dpr,
    reducedMotion: opts.reducedMotion ? "reduce" : "no-preference",
  });
  const page = await context.newPage();

  const report = {
    dpr: opts.dpr,
    reducedMotion: opts.reducedMotion,
    url: opts.url,
    viewport,
    boot: null,
    canvases: [],
    blurryImgs: [],
    modalChecks: [],
    daoDoAnimation: null,
    daoDoHoverParity: null,
    mapAudit: null,
    mapInteractionParity: null,
    shots: [],
    skipped: [],
    summary: null,
  };

  try {
    await page.goto(resolveProbeUrl(opts.url, opts.skipY200), { waitUntil: "domcontentloaded", timeout: 30000 });
    report.boot = await bootLiveWorld(page, opts);

    const targets = (manifest.screens ?? []).filter((entry) =>
      matchesScreenFilter(entry, opts.screens),
    );
    for (let i = 0; i < targets.length; i += 1) {
      const entry = targets[i];
      const nextEntry = targets[i + 1] ?? null;
      const screenName = entry.v2
        ? path.basename(entry.v2, path.extname(entry.v2))
        : entry.id;
      if (!opts.skipNav) {
        const nav = await navigateToScreen(page, entry);
        if (!nav.ok) {
          report.skipped.push({ id: entry.id, reason: nav.reason ?? "trigger_not_found" });
          continue;
        }
      }
      if (entry.id === "map" || screenName === "01_map") {
        report.mapAudit = await waitForMapAuditStats(page, 3000);
      }
      let daoDoColdLoadMs = null;
      if (entry.id === "dao_do") {
        daoDoColdLoadMs = await waitForDaoDoSheets(page, 8000);
      }
      if (entry.id === "wiki") {
        await waitForWikiReady(page, 5000);
      }
      await waitForVisibleImagesDecoded(page, 4000);
      const outPath = path.join(opts.outDir, `${screenName}.png`);
      const shotBuf = await page.screenshot({ path: outPath, type: "png" });
      report.shots.push({
        name: screenName,
        id: entry.id,
        sz: shotBuf.length,
        ...(daoDoColdLoadMs !== null ? { daoDoColdLoadMs } : {}),
      });

      const imgs = await auditImages(page, screenName, defaults);
      report.blurryImgs.push(...imgs);
      const canvases = await auditCanvases(
        page,
        screenName,
        defaults.dprRatioMin ?? 0.98,
      );
      report.canvases.push(...canvases);

      if (entry.mode === "modal") {
        const mc = await auditModalChrome(
          page,
          entry,
          defaults.maxModalOverflowPx ?? 2,
        );
        if (mc) report.modalChecks.push(mc);
      }
      if (
        report.mapInteractionParity === null &&
        (entry.id === "map" ||
          entry.id === "map_campaign" ||
          entry.id === "map_sect_realms" ||
          screenName === "01_map")
      ) {
        report.mapInteractionParity = await probeMapInteractionParity(
          page,
          opts.outDir,
        );
      }
      if (entry.id === "dao_do") {
        report.daoDoAnimation = await probeDaoDoAnimation(
          page,
          opts.waitMs,
          opts.reducedMotion,
        );
        report.daoDoHoverParity = await probeDaoDoHoverParity(
          page,
          opts.outDir,
        );
      }
      const keepFightOpen =
        entry.probe?.type === "fight" &&
        entry.probe?.target === "midplay" &&
        nextEntry?.probe?.type === "fight" &&
        nextEntry?.probe?.target === "autopsy";
      if (!opts.skipNav && entry.probe?.type !== "map_lens" && !keepFightOpen) {
        await closeActiveChrome(page, entry);
      }
    }
  } finally {
    await context.close();
    await browser.close();
  }

  const mapAuditFailed = Boolean(
    report.mapAudit &&
      report.mapAudit.lens === "sect_realms" &&
      (report.mapAudit.untintedInHeldRegionCount > 0 ||
        report.mapAudit.intraRegionDoubleBorderCount > 0),
  );
  report.summary = {
    shots: report.shots.length,
    skipped: report.skipped.length,
    blurryImgs: report.blurryImgs.length,
    canvases: report.canvases.length,
    mapAudit: report.mapAudit,
    mapAuditFailed,
    mapInteractionParity: report.mapInteractionParity,
    daoDoHoverParity: report.daoDoHoverParity,
  };

  const jsonText = JSON.stringify(report, null, 2).replace(/\r\n/g, "\n") + "\n";
  fs.writeFileSync(opts.jsonOut, jsonText, "utf8");
  console.log(
    `[ui_live_probe] wrote ${opts.jsonOut} | shots=${report.shots.length} ` +
      `blurryImgs=${report.blurryImgs.length} canvases=${report.canvases.length} ` +
      `mapAuditFailed=${mapAuditFailed}`,
  );
}

main().catch((err) => {
  console.error(`[ui_live_probe] ERROR: ${err?.message || err}`);
  process.exit(1);
});
