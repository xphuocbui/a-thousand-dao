#!/usr/bin/env node
/* global process, console, WebSocket, fetch, setTimeout */
/**
 * Real-GPU Desktop Process-Tree RSS Measurement Harness.
 *
 * Launches the unpacked packaged Electron app (`Ten Thousand Daos.exe`) with real GPU
 * (NO SwiftShader / NO `--disable-gpu`), loads `y200_prestate.json`, exercises:
 *   Map -> Dao Do -> Fight -> Character -> Sect
 * captures per-process WorkingSet MiB across the full process tree (main + renderer +
 * GPU + utilityProcess + helpers) via Windows PowerShell `Get-CimInstance Win32_Process`
 * / `Get-Process`, and asserts total tree RSS <= 1,400 MiB (vs v1 1,637.93 MiB).
 *
 * Usage: node v2/apps/desktop/scripts/measure_desktop_rss.mjs
 */
import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const desktopRoot = path.resolve(__dirname, "..");
const v2Root = path.resolve(desktopRoot, "../..");
const exePath = path.join(desktopRoot, "dist", "packed", "win-unpacked", "Ten Thousand Daos.exe");
const y200Path = path.join(v2Root, "tests", "sim-oracle-tests", "fixtures", "y200_prestate.json");

const RSS_BUDGET_MIB = 1400.0;
const DEBUG_PORT = 9333;

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function measureProcessTreeWorkingSet(rootPid) {
  if (process.platform === "win32") {
    const ps = `
      $root = ${rootPid}
      $all = Get-CimInstance Win32_Process | Select-Object ProcessId,ParentProcessId,Name,CommandLine,WorkingSetSize
      $seen = @{}
      $queue = New-Object System.Collections.Queue
      $queue.Enqueue([int]$root)
      $seen[[int]$root] = $true
      while ($queue.Count -gt 0) {
        $cur = [int]$queue.Dequeue()
        foreach ($p in $all) {
          if ([int]$p.ParentProcessId -eq $cur -and -not $seen.ContainsKey([int]$p.ProcessId)) {
            $seen[[int]$p.ProcessId] = $true
            $queue.Enqueue([int]$p.ProcessId)
          }
        }
      }
      $rows = @()
      foreach ($p in $all) {
        if ($seen.ContainsKey([int]$p.ProcessId)) {
          $role = "main"
          $cmd = [string]$p.CommandLine
          if ($cmd -match '--type=gpu-process') { $role = "gpu-process" }
          elseif ($cmd -match '--type=renderer') { $role = "renderer" }
          elseif ($cmd -match '--service-sandbox-type=none|ttd-sim') { $role = "utility-sim" }
          elseif ($cmd -match '--type=utility') { $role = "utility" }
          elseif ($cmd -match '--type=crashpad-handler') { $role = "crashpad" }
          elseif ([int]$p.ProcessId -ne $root) { $role = "child" }
          $rows += [PSCustomObject]@{
            pid = [int]$p.ProcessId
            ppid = [int]$p.ParentProcessId
            name = [string]$p.Name
            role = $role
            wsBytes = [int64]$p.WorkingSetSize
          }
        }
      }
      $rows | ConvertTo-Json -Compress
    `;
    const res = spawnSync("powershell", ["-NoProfile", "-Command", ps], {
      encoding: "utf8",
      timeout: 15000,
    });
    if (res.status !== 0 || !res.stdout.trim()) {
      throw new Error(`PowerShell process tree measurement failed: ${res.stderr || res.status}`);
    }
    const parsed = JSON.parse(res.stdout.trim());
    const rows = Array.isArray(parsed) ? parsed : [parsed];
    const totalBytes = rows.reduce((sum, r) => sum + Number(r.wsBytes || 0), 0);
    return {
      rows: rows.map((r) => ({
        pid: r.pid,
        ppid: r.ppid,
        name: r.name,
        role: r.role,
        rssMiB: Number((Number(r.wsBytes || 0) / (1024 * 1024)).toFixed(2)),
      })),
      totalMiB: Number((totalBytes / (1024 * 1024)).toFixed(2)),
    };
  }
  throw new Error(`Unsupported platform for RSS harness: ${process.platform}`);
}

async function waitForCdpTarget(port, timeoutMs) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`http://127.0.0.1:${port}/json/list`);
      if (res.ok) {
        const targets = await res.json();
        const page = targets.find((t) => t.type === "page" && typeof t.webSocketDebuggerUrl === "string");
        if (page) {
          return page;
        }
      }
    } catch {
      // Wait for Chromium remote debugging port.
    }
    await sleep(150);
  }
  throw new Error(`Timed out waiting for Electron CDP target on port ${port}`);
}

class CdpClient {
  constructor(wsUrl) {
    this.ws = new WebSocket(wsUrl);
    this.nextId = 1;
    this.pending = new Map();
    this.ready = new Promise((resolve, reject) => {
      this.ws.addEventListener("open", () => resolve());
      this.ws.addEventListener("error", (err) => reject(err));
    });
    this.ws.addEventListener("message", (ev) => {
      const msg = JSON.parse(String(ev.data));
      if (typeof msg.id === "number" && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        if (msg.error) {
          reject(new Error(msg.error.message || JSON.stringify(msg.error)));
        } else {
          resolve(msg.result);
        }
      }
    });
  }

  async send(method, params = {}) {
    await this.ready;
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }

  async eval(expression) {
    const res = await this.send("Runtime.evaluate", {
      expression,
      awaitPromise: true,
      returnByValue: true,
    });
    if (res.exceptionDetails) {
      throw new Error(`CDP eval error: ${JSON.stringify(res.exceptionDetails)}`);
    }
    return res.result?.value;
  }

  close() {
    this.ws.close();
  }
}

function isTransientContextError(err) {
  const msg = err instanceof Error ? err.message : String(err);
  return (
    msg.includes("Execution context was destroyed") ||
    msg.includes("Cannot find context with specified id") ||
    msg.includes("Inspected target navigated or closed")
  );
}

async function waitForAppReady(cdp, timeoutMs = 30000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const state = await cdp.eval(`
        ({
          url: String(window.location?.href || ""),
          readyState: String(document?.readyState || ""),
        })
      `);
      if (
        state &&
        typeof state.url === "string" &&
        state.url.startsWith("app://local/") &&
        state.readyState === "complete"
      ) {
        return state;
      }
    } catch (err) {
      if (!isTransientContextError(err)) {
        throw err;
      }
    }
    await sleep(150);
  }
  throw new Error(`Timed out waiting for app://local/ document readyState === "complete"`);
}

async function waitSelector(cdp, selector, timeoutMs = 20000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const found = await cdp.eval(`Boolean(document.querySelector(${JSON.stringify(selector)}))`);
      if (found) {
        return;
      }
    } catch (err) {
      if (!isTransientContextError(err)) {
        throw err;
      }
    }
    await sleep(120);
  }
  throw new Error(`Timed out waiting for selector: ${selector}`);
}

async function clickTestId(cdp, testId) {
  const clicked = await cdp.eval(`
    (() => {
      const el = document.querySelector(${JSON.stringify(`[data-testid="${testId}"]`)});
      if (!el) return false;
      el.click();
      return true;
    })()
  `);
  if (!clicked) {
    throw new Error(`Could not click missing data-testid="${testId}"`);
  }
}

async function main() {
  if (!fs.existsSync(exePath)) {
    throw new Error(`Packaged executable missing: ${exePath}. Run \`pnpm --dir v2 --filter desktop pack:dir\` first.`);
  }
  if (!fs.existsSync(y200Path)) {
    throw new Error(`Y200 fixture missing: ${y200Path}`);
  }

  const userDataDir = path.join(os.tmpdir(), `ttd-v2-rss-${process.pid}`);
  fs.mkdirSync(userDataDir, { recursive: true });

  const env = { ...process.env };
  delete env["ELECTRON_RUN_AS_NODE"];
  env["TTD_USER_DATA_DIR"] = userDataDir;
  env["TTD_Y200_FIXTURE"] = y200Path;

  console.log(`[rss] launching packaged Electron (REAL GPU): ${exePath}`);
  const child = spawn(exePath, [`--remote-debugging-port=${DEBUG_PORT}`], {
    cwd: path.dirname(exePath),
    env,
    stdio: ["ignore", "pipe", "pipe"],
  });

  let childStderr = "";
  child.stderr.on("data", (chunk) => {
    childStderr += String(chunk);
  });

  const samples = [];
  let cdp = null;
  try {
    const target = await waitForCdpTarget(DEBUG_PORT, 30000);
    cdp = new CdpClient(target.webSocketDebuggerUrl);
    await waitForAppReady(cdp, 30000);
    await waitSelector(cdp, '[data-testid="btn-import-y200"]', 30000);
    await cdp.eval(`
      (async () => {
        const end = Date.now() + 20000;
        while (Date.now() < end) {
          const btn = document.querySelector('[data-testid="btn-import-y200"]');
          const tr = document.querySelector('[data-testid="stat-transport"]');
          if (btn && !btn.disabled && tr && tr.textContent === "electron") return true;
          await new Promise((r) => setTimeout(r, 100));
        }
        return false;
      })()
    `);

    const gpuInfo = await cdp.eval(`
      (() => {
        const c = document.createElement("canvas");
        const gl = c.getContext("webgl2") || c.getContext("webgl");
        if (!gl) return { renderer: "none", vendor: "none" };
        const dbg = gl.getExtension("WEBGL_debug_renderer_info");
        return {
          renderer: dbg ? gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER),
          vendor: dbg ? gl.getParameter(dbg.UNMASKED_VENDOR_WEBGL) : gl.getParameter(gl.VENDOR),
        };
      })()
    `);
    console.log(`[rss] WebGL GPU: vendor="${gpuInfo.vendor}" renderer="${gpuInfo.renderer}"`);

    const record = (phase) => {
      const snap = measureProcessTreeWorkingSet(child.pid);
      samples.push({ phase, ...snap });
      console.log(
        `[rss] ${phase.padEnd(18)} total=${snap.totalMiB.toFixed(2).padStart(8)} MiB  (${snap.rows.map((r) => `${r.role}:${r.rssMiB}`).join(", ")})`,
      );
      return snap;
    };

    record("boot_empty");

    // 1. Import Y200 world save on Map.
    await clickTestId(cdp, "btn-import-y200");
    await cdp.eval(`
      (async () => {
        const end = Date.now() + 45000;
        while (Date.now() < end) {
          const living = document.querySelector('[data-testid="stat-living"]');
          if (living && living.textContent && living.textContent.trim() !== "—" && living.textContent.trim() !== "0") {
            return living.textContent.trim();
          }
          await new Promise((r) => setTimeout(r, 150));
        }
        throw new Error("Timed out waiting for Y200 import living count");
      })()
    `);
    await sleep(1200);
    record("map_y200");

    // 2. Map -> Dao Do (8,066 nodes / 8,933 edges)
    await clickTestId(cdp, "btn-open-window-dao_do");
    await waitSelector(cdp, '[data-testid="dao-do-screen"]', 30000);
    await sleep(1500);
    record("dao_do");

    // Close Dao Do back to Map.
    await clickTestId(cdp, "btn-fullscreen-back");
    await sleep(600);

    // 3. Map -> Fight Arena P4a
    await clickTestId(cdp, "btn-open-window-fight");
    await waitSelector(cdp, '[data-testid="fight-screen"]', 30000).catch(async () => {
      await waitSelector(cdp, '[data-testid="window-host-drawer"]', 10000);
    });
    await sleep(1500);
    record("fight");

    // Close Fight back to Map if full-screen.
    await cdp.eval(`
      (() => {
        const btn = document.querySelector('[data-testid="btn-fullscreen-back"]')
          || document.querySelector('[data-testid="btn-window-close"]');
        if (btn) btn.click();
      })()
    `);
    await sleep(600);

    // 4. Map -> Character panel
    await clickTestId(cdp, "btn-open-window-character");
    await waitSelector(cdp, '[data-testid="window-host-drawer"]', 20000);
    await sleep(1000);
    record("character");

    // 5. Character -> Sect panel
    await clickTestId(cdp, "btn-open-window-sect");
    await waitSelector(cdp, '[data-testid="window-host-drawer"]', 20000);
    await sleep(1000);
    record("sect");

    const peakSample = samples.reduce((best, s) => (s.totalMiB > best.totalMiB ? s : best), samples[0]);
    console.log("\n=== Peak Process-Tree Breakdown ===");
    console.log(`Phase: ${peakSample.phase}`);
    for (const row of peakSample.rows) {
      console.log(`  PID ${String(row.pid).padStart(6)}  ${row.role.padEnd(12)}  ${row.name.padEnd(24)}  ${row.rssMiB.toFixed(2).padStart(8)} MiB`);
    }
    console.log(`  TOTAL TREE RSS: ${peakSample.totalMiB.toFixed(2)} MiB  (budget <= ${RSS_BUDGET_MIB.toFixed(2)} MiB, v1 baseline 1,637.93 MiB)`);

    const report = {
      ok: peakSample.totalMiB <= RSS_BUDGET_MIB,
      budgetMiB: RSS_BUDGET_MIB,
      peakPhase: peakSample.phase,
      peakTotalMiB: peakSample.totalMiB,
      gpuInfo,
      samples,
    };
    const reportPath = path.join(desktopRoot, "dist", "packed", "rss-report.json");
    fs.writeFileSync(reportPath, JSON.stringify(report, null, 2) + "\n", "utf8");

    if (!report.ok) {
      console.error(`[rss] FAIL: peak RSS ${peakSample.totalMiB.toFixed(2)} MiB > ${RSS_BUDGET_MIB.toFixed(2)} MiB`);
      process.exitCode = 1;
    } else {
      console.log(`[rss] PASS: peak real-GPU process-tree RSS ${peakSample.totalMiB.toFixed(2)} MiB <= ${RSS_BUDGET_MIB.toFixed(2)} MiB`);
    }
  } finally {
    if (cdp !== null) {
      cdp.close();
    }
    try {
      child.kill("SIGTERM");
    } catch {
      // Already exited.
    }
    await sleep(500);
    if (child.exitCode === null && process.platform === "win32") {
      spawnSync("taskkill", ["/PID", String(child.pid), "/T", "/F"], { stdio: "ignore" });
    }
    try {
      fs.rmSync(userDataDir, { recursive: true, force: true });
    } catch {
      // Best-effort temp cleanup.
    }
    if (childStderr.trim().length > 0 && process.exitCode) {
      console.error("[rss] Electron stderr:\n" + childStderr);
    }
  }
}

main().catch((err) => {
  console.error("[rss] FAIL:", err instanceof Error ? err.stack ?? err.message : String(err));
  process.exit(1);
});
