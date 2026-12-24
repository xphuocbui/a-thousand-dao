#!/usr/bin/env node
/* global process, console, WebSocket, fetch, setTimeout, clearTimeout */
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
import crypto from "node:crypto";
import fs from "node:fs";
import net from "node:net";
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
const CDP_REQUEST_TIMEOUT_MS = 30_000;
const MAX_STDIO_TAIL_CHARS = 32_768;

function resolveReportPath() {
  const outIdx = process.argv.indexOf("--out");
  if (outIdx >= 0 && typeof process.argv[outIdx + 1] === "string" && process.argv[outIdx + 1].length > 0) {
    return path.resolve(process.argv[outIdx + 1]);
  }
  return path.join(desktopRoot, "dist", "packed", "rss-report.json");
}

function appendTail(current, chunk) {
  const next = current + String(chunk);
  return next.length > MAX_STDIO_TAIL_CHARS ? next.slice(-MAX_STDIO_TAIL_CHARS) : next;
}

function pickFreePort() {
  const envPort = Number.parseInt(process.env["TTD_CDP_PORT"] ?? "", 10);
  if (Number.isInteger(envPort) && envPort > 0 && envPort <= 65535) {
    return Promise.resolve(envPort);
  }
  return new Promise((resolve, reject) => {
    const server = net.createServer();
    server.once("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const addr = server.address();
      const port = typeof addr === "object" && addr !== null ? addr.port : 0;
      server.close((err) => {
        if (err) reject(err);
        else if (port > 0) resolve(port);
        else reject(new Error("Could not allocate ephemeral CDP debug port"));
      });
    });
  });
}

function writeReportAtomic(reportPath, report) {
  fs.mkdirSync(path.dirname(reportPath), { recursive: true });
  const tmpPath = `${reportPath}.tmp`;
  fs.writeFileSync(tmpPath, JSON.stringify(report, null, 2) + "\n", "utf8");
  fs.renameSync(tmpPath, reportPath);
}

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
          elseif ($cmd -match '--utility-sub-type=node\\.mojom\\.NodeService' -or $cmd -match 'ttd-sim') { $role = "utility-sim" }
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
    this.closed = false;
    this.readySettled = false;
    this.ready = new Promise((resolve, reject) => {
      this.resolveReady = resolve;
      this.rejectReady = reject;
    });
    this.ws.addEventListener("open", () => {
      if (!this.readySettled) {
        this.readySettled = true;
        this.resolveReady();
      }
    });
    this.ws.addEventListener("error", (ev) => {
      const msg = ev?.error?.message || ev?.message || "CDP WebSocket error";
      this.rejectAll(new Error(msg));
    });
    this.ws.addEventListener("close", (ev) => {
      const code = typeof ev?.code === "number" ? ev.code : 0;
      const reason = typeof ev?.reason === "string" && ev.reason.length > 0 ? `: ${ev.reason}` : "";
      this.rejectAll(new Error(`CDP WebSocket closed (code=${code}${reason})`));
    });
    this.ws.addEventListener("message", (ev) => {
      let msg;
      try {
        msg = JSON.parse(String(ev.data));
      } catch (err) {
        this.rejectAll(new Error(`CDP invalid JSON frame: ${err instanceof Error ? err.message : String(err)}`));
        return;
      }
      if (typeof msg.id === "number" && this.pending.has(msg.id)) {
        const entry = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        clearTimeout(entry.timer);
        if (msg.error) {
          entry.reject(new Error(msg.error.message || JSON.stringify(msg.error)));
        } else {
          entry.resolve(msg.result);
        }
      }
    });
  }

  rejectAll(err) {
    this.closed = true;
    if (!this.readySettled) {
      this.readySettled = true;
      this.rejectReady(err);
    }
    for (const entry of this.pending.values()) {
      clearTimeout(entry.timer);
      entry.reject(err);
    }
    this.pending.clear();
  }

  async send(method, params = {}, timeoutMs = CDP_REQUEST_TIMEOUT_MS) {
    if (this.closed) {
      throw new Error(`CDP socket already closed before ${method}`);
    }
    await this.ready;
    if (this.closed || this.ws.readyState !== WebSocket.OPEN) {
      throw new Error(`CDP socket not open for ${method} (readyState=${this.ws.readyState})`);
    }
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        if (this.pending.has(id)) {
          this.pending.delete(id);
          reject(new Error(`CDP request ${method} timed out after ${timeoutMs}ms`));
        }
      }, timeoutMs);
      this.pending.set(id, { resolve, reject, timer });
      try {
        this.ws.send(JSON.stringify({ id, method, params }));
      } catch (err) {
        this.pending.delete(id);
        clearTimeout(timer);
        reject(err instanceof Error ? err : new Error(String(err)));
      }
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

  close(reason = "CDP client closed") {
    this.rejectAll(new Error(reason));
    try {
      this.ws.close();
    } catch {
      // Socket may already be closing or closed.
    }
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

async function openRailWindow(cdp, windowId) {
  const direct = await cdp.eval(`
    (() => {
      const el = document.querySelector(${JSON.stringify(`[data-testid="btn-open-window-${windowId}"]`)});
      if (!el) return false;
      el.click();
      return true;
    })()
  `);
  if (direct) {
    return;
  }
  await clickTestId(cdp, "btn-rail-more");
  await waitSelector(cdp, `[data-testid="btn-open-window-${windowId}"]`, 5000);
  await clickTestId(cdp, `btn-open-window-${windowId}`);
}

async function main() {
  // Default to non-zero exit until a PASS report is atomically persisted on disk.
  process.exitCode = 1;
  const reportPath = resolveReportPath();
  const runId = `${Date.now()}-${process.pid}-${crypto.randomUUID()}`;

  if (!fs.existsSync(exePath)) {
    const msg = `Packaged executable missing: ${exePath}. Run \`pnpm --dir v2 --filter desktop pack:dir\` first.`;
    writeReportAtomic(reportPath, {
      ok: false,
      runId,
      writtenAt: new Date().toISOString(),
      budgetMiB: RSS_BUDGET_MIB,
      error: msg,
      samples: [],
    });
    throw new Error(msg);
  }
  if (!fs.existsSync(y200Path)) {
    const msg = `Y200 fixture missing: ${y200Path}`;
    writeReportAtomic(reportPath, {
      ok: false,
      runId,
      writtenAt: new Date().toISOString(),
      budgetMiB: RSS_BUDGET_MIB,
      error: msg,
      samples: [],
    });
    throw new Error(msg);
  }

  const debugPort = await pickFreePort();
  const userDataDir = path.join(os.tmpdir(), `ttd-v2-rss-${process.pid}`);
  fs.mkdirSync(userDataDir, { recursive: true });

  const env = { ...process.env };
  delete env["ELECTRON_RUN_AS_NODE"];
  env["TTD_USER_DATA_DIR"] = userDataDir;
  env["TTD_Y200_FIXTURE"] = y200Path;

  console.log(`[rss] launching packaged Electron (REAL GPU, cdpPort=${debugPort}): ${exePath}`);
  const child = spawn(exePath, [`--remote-debugging-port=${debugPort}`], {
    cwd: path.dirname(exePath),
    env,
    stdio: ["ignore", "pipe", "pipe"],
  });

  let childStdout = "";
  let childStderr = "";
  child.stdout.on("data", (chunk) => {
    childStdout = appendTail(childStdout, chunk);
  });
  child.stderr.on("data", (chunk) => {
    childStderr = appendTail(childStderr, chunk);
  });

  const samples = [];
  let gpuInfo = null;
  let cdp = null;
  let reportWritten = false;
  let runError = null;
  let cleanupDone = false;

  const childExitPromise = new Promise((_resolve, reject) => {
    child.once("error", (err) => {
      if (cleanupDone) return;
      cdp?.close("Electron child process error");
      reject(new Error(`Electron process error: ${err instanceof Error ? err.message : String(err)}`));
    });
    child.once("exit", (code, signal) => {
      if (cleanupDone) return;
      cdp?.close(`Electron exited early (code=${code}, signal=${signal})`);
      reject(
        new Error(
          `Electron exited prematurely (code=${code}, signal=${signal ?? "none"})` +
            (childStderr.trim().length > 0 ? `\nstderr tail:\n${childStderr.slice(-2000)}` : ""),
        ),
      );
    });
  });

  const measureFlow = async () => {
    const target = await waitForCdpTarget(debugPort, 30000);
    cdp = new CdpClient(target.webSocketDebuggerUrl);
    await waitForAppReady(cdp, 30000);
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

    gpuInfo = await cdp.eval(`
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

    // 1. Import Y200 world save on Map only if not already loaded.
    await cdp.eval(`
      (() => {
        const living = document.querySelector('[data-testid="stat-living"]')?.textContent?.trim();
        if (living && living !== "—" && living !== "0") return false;
        const el = document.querySelector('[data-testid="btn-import-y200"]');
        if (!el) throw new Error('Missing data-testid="btn-import-y200" while world empty');
        el.click();
        return true;
      })()
    `);
    await cdp.eval(`
      (async () => {
        const end = Date.now() + 60000;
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
    await openRailWindow(cdp, "dao_do");
    await waitSelector(cdp, '[data-testid="dao-do-screen"]', 30000);
    await sleep(1500);
    record("dao_do");

    // Close Dao Do back to Map.
    await clickTestId(cdp, "btn-fullscreen-back");
    await sleep(600);

    // 3. Map -> Fight Arena P4a
    await openRailWindow(cdp, "fight");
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
    await openRailWindow(cdp, "character");
    await waitSelector(cdp, '[data-testid="window-host-drawer"]', 20000);
    await sleep(1000);
    record("character");

    // 5. Character -> Sect panel
    await openRailWindow(cdp, "sect");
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
      runId,
      writtenAt: new Date().toISOString(),
      budgetMiB: RSS_BUDGET_MIB,
      peakPhase: peakSample.phase,
      peakTotalMiB: peakSample.totalMiB,
      gpuInfo,
      samples,
    };
    writeReportAtomic(reportPath, report);
    reportWritten = true;

    if (!report.ok) {
      console.error(`[rss] FAIL: peak RSS ${peakSample.totalMiB.toFixed(2)} MiB > ${RSS_BUDGET_MIB.toFixed(2)} MiB`);
      process.exitCode = 1;
    } else {
      console.log(`[rss] PASS: peak real-GPU process-tree RSS ${peakSample.totalMiB.toFixed(2)} MiB <= ${RSS_BUDGET_MIB.toFixed(2)} MiB`);
      process.exitCode = 0;
    }
  };

  try {
    await Promise.race([measureFlow(), childExitPromise]);
  } catch (err) {
    runError = err instanceof Error ? err : new Error(String(err));
    process.exitCode = 1;
    throw runError;
  } finally {
    cleanupDone = true;
    if (!reportWritten) {
      const peakSample =
        samples.length > 0
          ? samples.reduce((best, s) => (s.totalMiB > best.totalMiB ? s : best), samples[0])
          : null;
      try {
        writeReportAtomic(reportPath, {
          ok: false,
          runId,
          writtenAt: new Date().toISOString(),
          budgetMiB: RSS_BUDGET_MIB,
          peakPhase: peakSample?.phase ?? null,
          peakTotalMiB: peakSample?.totalMiB ?? null,
          gpuInfo,
          samples,
          error: runError ? runError.message : "Measurement terminated before completion",
          stdoutTail: childStdout.slice(-2000),
          stderrTail: childStderr.slice(-2000),
        });
        reportWritten = true;
      } catch (writeErr) {
        console.error("[rss] failed writing failure report:", writeErr);
      }
    }
    if (cdp !== null) {
      cdp.close("Harness teardown");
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
    if (!fs.existsSync(reportPath)) {
      console.error(`[rss] FAIL: report missing at ${reportPath}`);
      process.exitCode = 1;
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
