/* global process, fetch, setTimeout, clearTimeout, document */
/**
 * Shared helpers for `smoke_3browser_wasm.mjs`:
 * bundle budget probe, dynamic `.targets/slot-*` `sim-cli` discovery,
 * native reference replay with `event_waiting` blocker resolution,
 * `vite preview` lifecycle, asset probe, and `dist/` fallback server.
 */
import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import readline from "node:readline";
import path from "node:path";
import { URL, fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
export const webRoot = path.resolve(__dirname, "..");
export const v2Root = path.resolve(webRoot, "../..");
export const repoRoot = path.resolve(v2Root, "..");
export const distDir = path.join(webRoot, "dist");
export const y200Path = path.join(v2Root, "tests", "sim-oracle-tests", "fixtures", "y200_prestate.json");
const bundleBudgetScript = path.join(__dirname, "check_bundle_budget.mjs");
const sharedSessionPath = path.join(webRoot, "src", "ui", "shell", "shared_session.ts");
const sharedL10nOverlaysPath = path.join(webRoot, "src", "ui", "shell", "shared_l10n_overlays.ts");
const dataDir = path.join(repoRoot, "assets", "data");

export const PREVIEW_PORT = 4176;
export const PREVIEW_URL = `http://127.0.0.1:${PREVIEW_PORT}`;
export const SEASONS_TO_STEP = 4;
export const MAX_EVENT_BLOCKERS_PER_SEASON = 8;
export const EXPECTED_ACTIVE_DATA_FILES = 85;
export const EXPECTED_TIER2_L10N_FILES = 35;

const SEASON_NAMES = ["Spring", "Summer", "Autumn", "Winter"];
const EXCLUDED_DATA = new Set(["services_llm.json", "events_prompts.json", "combat_rating_workers.json"]);
const BLOCKER_CODE_RE = /^(?:event_waiting|mercy_waiting|perk_waiting|glimpse_waiting|tribulation_reward_waiting|life_over)$/i;
const ASSET_MIME_TYPES = {
  ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8", ".json": "application/json; charset=utf-8", ".wasm": "application/wasm",
  ".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp", ".svg": "image/svg+xml",
  ".ogg": "audio/ogg", ".mp3": "audio/mpeg", ".wav": "audio/wav", ".ttf": "font/ttf", ".otf": "font/otf", ".woff2": "font/woff2",
};

export const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export function formatYearSeason(year, season) {
  return `${SEASON_NAMES[((Math.trunc(season) % 4) + 4) % 4] ?? "Spring"}, year ${year}`;
}

export function runBundleBudget() {
  const res = spawnSync(process.execPath, [bundleBudgetScript], { cwd: webRoot, encoding: "utf8", timeout: 60_000 });
  const m = /Core Total:\s+raw=([\d.]+) MiB\s+gzip=([\d.]+) MiB\s+budget=([\d.]+) MiB/.exec(res.stdout ?? "");
  const coreRawMiB = m ? Number.parseFloat(m[1]) : null;
  const coreGzipMiB = m ? Number.parseFloat(m[2]) : null;
  const budgetMiB = m ? Number.parseFloat(m[3]) : 20.0;
  return {
    ok: res.status === 0 && coreGzipMiB !== null && coreGzipMiB <= budgetMiB,
    exitCode: res.status,
    coreRawMiB,
    coreGzipMiB,
    budgetMiB,
    stderr: res.status === 0 ? "" : (res.stderr ?? "").trim(),
  };
}

const RUST_SCAN_SKIP = new Set([".targets", "target", "node_modules", "dist", "pkg", "__pycache__"]);

export function maxRustCompileInputMtimeMs(baseV2Root, edgeMember) {
  let latest = 0;
  const consider = (fp) => {
    if (fs.existsSync(fp) && fs.statSync(fp).isFile()) {
      latest = Math.max(latest, fs.statSync(fp).mtimeMs);
    }
  };
  consider(path.join(baseV2Root, "Cargo.toml"));
  consider(path.join(baseV2Root, "Cargo.lock"));
  consider(path.join(path.dirname(baseV2Root), "assets", "portraits", "portraits.json"));

  const members = [];
  const cratesDir = path.join(baseV2Root, "crates");
  if (fs.existsSync(cratesDir)) {
    for (const ent of fs.readdirSync(cratesDir, { withFileTypes: true })) {
      if (ent.isDirectory() && !RUST_SCAN_SKIP.has(ent.name)) {
        members.push(path.join(cratesDir, ent.name));
      }
    }
  }
  const edgeDir = path.join(baseV2Root, "edge", edgeMember);
  if (fs.existsSync(edgeDir)) {
    members.push(edgeDir);
  }

  const walkSrc = (dir) => {
    if (!fs.existsSync(dir)) return;
    for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
      if (ent.isDirectory()) {
        if (!RUST_SCAN_SKIP.has(ent.name)) walkSrc(path.join(dir, ent.name));
      } else if (ent.isFile() && (ent.name.endsWith(".rs") || ent.name.endsWith(".toml"))) {
        latest = Math.max(latest, fs.statSync(path.join(dir, ent.name)).mtimeMs);
      }
    }
  };

  for (const member of members) {
    consider(path.join(member, "Cargo.toml"));
    consider(path.join(member, "build.rs"));
    walkSrc(path.join(member, "src"));
  }
  return latest;
}

export function findSimCliPath() {
  const exe = process.platform === "win32" ? "sim-cli.exe" : "sim-cli";
  const candidates = [];
  if (process.env["CARGO_TARGET_DIR"]) {
    const raw = process.env["CARGO_TARGET_DIR"];
    const base = path.isAbsolute(raw) ? raw : path.resolve(repoRoot, raw);
    candidates.push(path.join(base, "release", exe), path.join(base, "debug", exe));
  }
  candidates.push(path.join(v2Root, "target", "release", exe), path.join(v2Root, "target", "debug", exe));
  const targetsDir = path.join(v2Root, ".targets");
  if (fs.existsSync(targetsDir)) {
    const slots = fs
      .readdirSync(targetsDir, { withFileTypes: true })
      .filter((d) => d.isDirectory() && d.name.startsWith("slot-"))
      .map((d) => {
        const slotDir = path.join(targetsDir, d.name);
        let mtimeMs = 0;
        for (const sub of ["release", "debug"]) {
          const bin = path.join(slotDir, sub, exe);
          if (fs.existsSync(bin)) {
            mtimeMs = Math.max(mtimeMs, fs.statSync(bin).mtimeMs);
          }
        }
        return { name: d.name, mtimeMs };
      })
      .sort((a, b) => b.mtimeMs - a.mtimeMs || a.name.localeCompare(b.name, undefined, { numeric: true }));
    for (const slot of slots) {
      candidates.push(path.join(targetsDir, slot.name, "release", exe), path.join(targetsDir, slot.name, "debug", exe));
    }
  }
  const existing = candidates.filter((c) => fs.existsSync(c));
  if (existing.length === 0) {
    throw new Error("Could not locate sim-cli in CARGO_TARGET_DIR, v2/target, or any v2/.targets/slot-* directory");
  }
  const maxSrcMs = maxRustCompileInputMtimeMs(v2Root, "sim-cli");
  const fresh = existing.find((c) => fs.statSync(c).mtimeMs + 1000 >= maxSrcMs);
  if (fresh) return fresh;
  throw new Error(
    `All discovered sim-cli binaries are stale relative to Rust sources (newest checked: ${existing[0]}). ` +
      "Rebuild with `cargo build --manifest-path v2/Cargo.toml -p sim-cli` before running smoke.",
  );
}

function parseJsonManifest(filePath, constName, expectedCount) {
  const src = fs.readFileSync(filePath, "utf8");
  const match = new RegExp(`export const ${constName}\\s*=\\s*\\[([\\s\\S]*?)\\]\\s*as const`).exec(src);
  if (!match) throw new Error(`Could not parse ${constName} from ${filePath}`);
  const names = [...match[1].matchAll(/"([^"]+\.json)"/g)].map((m) => m[1]);
  if (names.length !== expectedCount) throw new Error(`Expected ${expectedCount} entries in ${constName}, got ${names.length}`);
  return names;
}

export function loadCoreDataFiles() {
  const coreNames = parseJsonManifest(sharedSessionPath, "SHARED_CORE_DATA_FILES", EXPECTED_ACTIVE_DATA_FILES);
  for (const excluded of EXCLUDED_DATA) {
    if (coreNames.includes(excluded)) throw new Error(`Excluded file ${excluded} in SHARED_CORE_DATA_FILES`);
  }
  const l10nNames = parseJsonManifest(sharedL10nOverlaysPath, "SHARED_TIER2_L10N_FILES", EXPECTED_TIER2_L10N_FILES);
  const names = [...coreNames, ...l10nNames];
  const files = {};
  for (const name of names) {
    const fp = path.join(dataDir, name);
    if (!fs.existsSync(fp)) throw new Error(`Missing data/l10n file: ${fp}`);
    files[name] = fs.readFileSync(fp, "utf8");
  }
  return { names, files };
}

function runSimCliPost(simCliPath, reqObjects) {
  const reqs = reqObjects.map((obj) => JSON.stringify(obj));
  const res = spawnSync(simCliPath, ["post"], {
    cwd: v2Root,
    input: `${reqs.join("\n")}\n`,
    encoding: "utf8",
    maxBuffer: 256 * 1024 * 1024,
    timeout: 180_000,
  });
  if (res.error || res.status !== 0) {
    throw new Error(`sim-cli post failed (status=${res.status}): ${res.error?.message ?? res.stderr ?? ""}`);
  }
  const lines = (res.stdout ?? "").split(/\r?\n/).map((l) => l.trim()).filter((l) => l.length > 0);
  if (lines.length !== reqs.length) {
    throw new Error(`sim-cli post returned ${lines.length} replies, expected ${reqs.length}`);
  }
  return lines.map((line) => JSON.parse(line));
}

function createSimCliSession(simCliPath) {
  const child = spawn(simCliPath, ["post"], {
    cwd: v2Root,
    stdio: ["pipe", "pipe", "pipe"],
  });
  let stderr = "";
  let closed = false;
  let closeError = null;
  const waiters = [];

  const rejectAll = (err) => {
    while (waiters.length > 0) {
      waiters.shift().reject(err);
    }
  };

  child.stderr.on("data", (chunk) => {
    stderr += String(chunk);
  });
  child.on("error", (err) => {
    closed = true;
    closeError = err;
    rejectAll(new Error(`sim-cli post error: ${err.message}`));
  });
  child.on("close", (code) => {
    closed = true;
    if (waiters.length > 0) {
      rejectAll(new Error(`sim-cli post exited unexpectedly (status=${code}): ${stderr.trim()}`));
    }
  });

  const rl = readline.createInterface({ input: child.stdout, crlfDelay: Infinity });
  rl.on("line", (line) => {
    const trimmed = line.trim();
    if (trimmed.length === 0) return;
    const waiter = waiters.shift();
    if (!waiter) return;
    try {
      waiter.resolve(JSON.parse(trimmed));
    } catch (err) {
      waiter.reject(new Error(`sim-cli post returned invalid JSON: ${err.message}`));
    }
  });

  return {
    send(reqObj, timeoutMs = 180_000) {
      if (closed) {
        return Promise.reject(closeError ?? new Error(`sim-cli post already closed: ${stderr.trim()}`));
      }
      return new Promise((resolve, reject) => {
        const timer = setTimeout(() => {
          const timeoutErr = new Error(`sim-cli post timed out after ${timeoutMs}ms`);
          closed = true;
          closeError = timeoutErr;
          rl.close();
          rejectAll(timeoutErr);
          void stopProcessTree(child);
        }, timeoutMs);
        const entry = {
          resolve: (val) => {
            clearTimeout(timer);
            resolve(val);
          },
          reject: (err) => {
            clearTimeout(timer);
            reject(err);
          },
        };
        waiters.push(entry);
        child.stdin.write(`${JSON.stringify(reqObj)}\n`);
      });
    },
    async close() {
      rl.close();
      if (!closed) {
        try {
          child.stdin.end();
        } catch {
          // Ignore broken pipe during shutdown.
        }
        await stopProcessTree(child);
      }
    },
  };
}

const isFault = (r) => r?.kind === "error" || r?.kind === "sim_fault";
const toSummary = (p) => ({
  year: p.year,
  season: p.season,
  yearSeason: formatYearSeason(p.year, p.season),
  livingCount: p.living_count,
  livingText: Number(p.living_count).toLocaleString("en-US"),
  provinceCount: p.province_count,
  provincesText: Number(p.province_count).toLocaleString("en-US"),
  sectCount: p.sect_count,
  sectsText: Number(p.sect_count).toLocaleString("en-US"),
  ledgerGapText: typeof p.money_ledger_gap === "number" ? p.money_ledger_gap.toExponential(1) : "0.0e+0",
  simHash: String(p.sim_hash),
  dataLoaded: p.data_loaded,
  activeJsonCount: p.active_json_count,
});

function isBlockerError(reply) {
  if (!reply || reply.kind !== "error") return false;
  const code = String(reply.error?.code ?? reply.code ?? reply.error_code ?? "").trim();
  const message = String(reply.error?.message ?? reply.message ?? "").trim();
  return BLOCKER_CODE_RE.test(code) || BLOCKER_CODE_RE.test(message);
}

export function buildBlockerResolution(modalReply) {
  const payload = modalReply?.payload;
  if (!payload || typeof payload !== "object") return null;
  if (payload.kind === "event") {
    const choices = Array.isArray(payload.choices) ? payload.choices : [];
    const idx = choices.findIndex((c) => c && !c.disabled);
    if (idx < 0) return null;
    const rawId = String(choices[idx].choice_id ?? "").trim();
    const command = { kind: "resolve_event_choice", event_id: payload.event_id, choice_id: rawId || `choice_${idx}` };
    return { kind: "command", command, locale: "en" };
  }
  if (payload.kind === "mercy") {
    const action = Array.isArray(payload.options) && payload.options[0] ? payload.options[0] : "spare";
    return { kind: "command", command: { kind: "choose_mercy", fight_id: payload.fight_id, action }, locale: "en" };
  }
  if (payload.kind === "perk_picker") {
    const offers = Array.isArray(payload.offers) ? payload.offers : [];
    const valid = offers.find((o) => o && typeof o.perk_id === "string" && !/^perk_\d+$/.test(o.perk_id));
    if (!valid) return null;
    return { kind: "command", command: { kind: "commit_perk", perk_id: valid.perk_id }, locale: "en" };
  }
  if (payload.kind === "way_glimpse" || payload.kind === "glimpse_waiting") {
    const offers = Array.isArray(payload.offers) ? payload.offers : [];
    const slotIdx = offers.findIndex((o) => o && typeof o.way_id === "string" && o.way_id.trim().length > 0);
    if (slotIdx < 0 && !(typeof payload.way_id === "string" && payload.way_id.trim().length > 0)) return null;
    return { kind: "command", command: { kind: "way_glimpse", slot_index: slotIdx >= 0 ? slotIdx : 0 }, locale: "en" };
  }
  if (payload.kind === "tribulation_reward" || payload.kind === "tribulation_reward_waiting") {
    const rewards = Array.isArray(payload.rewards) ? payload.rewards : [];
    const picked = rewards.find((r) => r && typeof r.reward_id === "string" && r.reward_id.trim().length > 0) ?? rewards[0];
    const rewardId = typeof picked?.reward_id === "string" ? picked.reward_id.trim() : "";
    if (!rewardId) return null;
    return { kind: "command", command: { kind: "choose_tribulation_reward", reward_id: rewardId }, locale: "en" };
  }
  return null;
}

export function computeNewGameReference(simCliPath, coreFiles) {
  const [loadReply, ngReply, sum] = runSimCliPost(simCliPath, [
    { kind: "command", command: { kind: "load_game_data_files", files: coreFiles }, locale: "en" },
    {
      kind: "command",
      command: { kind: "new_game", seed: "11", name: "Smoke Test", origin_id: "", root_id: "", observer_start: false, storyteller_preset: "" },
      locale: "en",
    },
    { kind: "view", view: { kind: "world_summary" }, locale: "en" },
  ]);
  if (isFault(loadReply)) throw new Error(`sim-cli load_game_data_files failed: ${JSON.stringify(loadReply)}`);
  if (isFault(ngReply)) throw new Error(`sim-cli new_game failed: ${JSON.stringify(ngReply)}`);
  if (sum.kind !== "world_summary") throw new Error(`Unexpected new_game summary: ${JSON.stringify(sum)}`);
  if (sum.active_json_count < EXPECTED_ACTIVE_DATA_FILES) {
    throw new Error(`new_game active_json_count expected >= ${EXPECTED_ACTIVE_DATA_FILES}, got ${sum.active_json_count}`);
  }
  if (sum.living_count < 5000 || sum.sect_count < 50 || sum.province_count < 705) {
    throw new Error(`new_game stub world: living=${sum.living_count} sects=${sum.sect_count} provinces=${sum.province_count}`);
  }
  return {
    activeJsonCount: sum.active_json_count,
    livingCount: sum.living_count,
    sectCount: sum.sect_count,
    provinceCount: sum.province_count,
    placeCount: sum.place_count,
  };
}

export async function computeNativeReference(simCliPath, coreFiles, y200Text) {
  const session = createSimCliSession(simCliPath);
  const sumReq = { kind: "view", view: { kind: "world_summary" }, locale: "en" };
  const modalReq = { kind: "view", view: { kind: "pending_modal" }, locale: "en" };
  const turnCmd = { kind: "command", command: { kind: "run_turn_verb", verb: { kind: "cultivate" }, count: 1, target_id: null }, locale: "en" };
  try {
    const loadReply = await session.send({ kind: "command", command: { kind: "load_game_data_files", files: coreFiles }, locale: "en" });
    if (isFault(loadReply)) throw new Error(`sim-cli load_game_data_files failed: ${JSON.stringify(loadReply)}`);
    const importReply = await session.send({ kind: "command", command: { kind: "import_godot_json", json: y200Text }, locale: "en" });
    if (isFault(importReply)) throw new Error(`sim-cli import_godot_json failed: ${JSON.stringify(importReply)}`);
    const initSum = await session.send(sumReq);
    if (isFault(initSum)) throw new Error(`sim-cli init summary failed: ${JSON.stringify(initSum)}`);
    const initial = toSummary(initSum);
    if (initial.activeJsonCount < EXPECTED_ACTIVE_DATA_FILES) {
      throw new Error(`Native Y200 active_json_count expected >= ${EXPECTED_ACTIVE_DATA_FILES}, got ${initial.activeJsonCount}`);
    }
    if (initial.livingCount < 5000) {
      throw new Error(`Native Y200 living_count expected >= 5000, got ${initial.livingCount}`);
    }
    const parsed = JSON.parse(y200Text);
    const rawPeople = parsed?.db?.tables?.people ?? parsed?.people;
    const peopleArr = Array.isArray(rawPeople)
      ? rawPeople
      : rawPeople && typeof rawPeople === "object"
        ? Object.values(rawPeople)
        : null;
    if (peopleArr === null) {
      throw new Error("Native Y200 fixture missing people table (`db.tables.people` or `people`)");
    }
    const fixtureLiving = peopleArr.filter((p) => p && p.alive !== false).length;
    if (fixtureLiving <= 0 || initial.livingCount !== fixtureLiving) {
      throw new Error(`Native Y200 living_count expected ${fixtureLiving} (from fixture), got ${initial.livingCount}`);
    }

    const seasons = [];
    let blockersResolved = 0;
    for (let step = 0; step < SEASONS_TO_STEP; step += 1) {
      let advanced = false;
      for (let attempt = 0; attempt <= MAX_EVENT_BLOCKERS_PER_SEASON; attempt += 1) {
        const turnReply = await session.send(turnCmd);
        if (isBlockerError(turnReply)) {
          const modalReply = await session.send(modalReq);
          const resolveCmd = buildBlockerResolution(modalReply);
          if (!resolveCmd) throw new Error(`Season ${step + 1} unresolvable blocker: ${JSON.stringify(modalReply)}`);
          const resReply = await session.send(resolveCmd);
          if (isFault(resReply)) throw new Error(`Season ${step + 1} blocker resolve failed: ${JSON.stringify(resReply)}`);
          blockersResolved += 1;
          continue;
        }
        if (isFault(turnReply)) throw new Error(`sim-cli error at season ${step + 1}: ${JSON.stringify(turnReply)}`);
        const sumReply = await session.send(sumReq);
        if (sumReply.kind !== "world_summary") throw new Error(`Unexpected summary at season ${step + 1}: ${JSON.stringify(sumReply)}`);
        seasons.push(toSummary(sumReply));
        advanced = true;
        break;
      }
      if (!advanced) throw new Error(`Season ${step + 1} exceeded ${MAX_EVENT_BLOCKERS_PER_SEASON} event_waiting blockers`);
    }
    return { simCliPath, initial, seasons, blockersResolved };
  } finally {
    await session.close();
  }
}

export function startVitePreview() {
  const viteBin = path.join(webRoot, "node_modules", "vite", "bin", "vite.js");
  if (!fs.existsSync(viteBin)) throw new Error(`Missing vite CLI entry at ${viteBin}`);
  const child = spawn(
    process.execPath,
    [viteBin, "preview", "--host", "127.0.0.1", "--port", String(PREVIEW_PORT), "--strictPort"],
    { cwd: webRoot, stdio: ["ignore", "pipe", "pipe"] },
  );
  let output = "";
  child.stdout.on("data", (c) => { output += String(c); });
  child.stderr.on("data", (c) => { output += String(c); });
  return { child, getOutput: () => output };
}

export async function waitForServer(url, timeoutMs) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      if ((await fetch(url)).ok) return;
    } catch {
      // Wait for socket.
    }
    await sleep(150);
  }
  throw new Error(`Timed out waiting for vite preview at ${url}`);
}

export async function stopProcessTree(child) {
  if (!child || child.exitCode !== null) return;
  try { child.kill("SIGTERM"); } catch { /* Already exited. */ }
  const deadline = Date.now() + 2000;
  while (child.exitCode === null && Date.now() < deadline) await sleep(100);
  if (child.exitCode === null && process.platform === "win32" && child.pid) {
    spawnSync("taskkill", ["/PID", String(child.pid), "/T", "/F"], { stdio: "ignore" });
  }
}

export async function probeVitePreviewBundleAssets() {
  const indexRes = await fetch(PREVIEW_URL);
  if (!indexRes.ok) {
    return { ok: false, indexStatus: indexRes.status, failedAsset: "/", assetStatus: indexRes.status, rootCause: `vite preview returned HTTP ${indexRes.status} for /` };
  }
  const html = await indexRes.text();
  const checked = [];
  for (const [, ref] of html.matchAll(/(?:src|href)="((?:\.?\/)?assets\/[^"]+)"/g)) {
    const assetUrl = new URL(ref, `${PREVIEW_URL}/`).href;
    const r = await fetch(assetUrl);
    checked.push({ asset: ref, status: r.status });
    if (!r.ok) {
      const rootCause = `vite preview returned HTTP ${r.status} for built asset ${ref} despite DIST_ASSETS_ROOT lookup in v2/apps/web/vite.config.ts; verify dist/assets/ matches index.html`;
      return { ok: false, indexStatus: indexRes.status, failedAsset: ref, assetStatus: r.status, checked, rootCause };
    }
  }
  return { ok: true, indexStatus: indexRes.status, checked };
}

/**
 * Pure HTTP `Range: bytes=...` parser enforcing RFC 9110 (`bytes=-` and `bytes=-0` -> `416`, `RC8C-P3-06`).
 */
export function parseByteRangeHeader(rangeHeader, size) {
  if (typeof rangeHeader !== "string" || !rangeHeader.trim().startsWith("bytes=")) return null;
  const trimmed = rangeHeader.trim();
  const m = /^bytes=(\d*)-(\d*)$/.exec(trimmed);
  if (!m) return { status: 416 };
  const startStr = m[1] ?? "";
  const endStr = m[2] ?? "";
  if (startStr === "" && endStr === "") return { status: 416 };
  let start = startStr === "" ? NaN : Number.parseInt(startStr, 10);
  let end = endStr === "" ? NaN : Number.parseInt(endStr, 10);
  if (Number.isNaN(start) && !Number.isNaN(end)) {
    if (end <= 0 || size <= 0) return { status: 416 };
    start = Math.max(0, size - end);
    end = size - 1;
  } else {
    if (Number.isNaN(start)) return { status: 416 };
    if (Number.isNaN(end) || end >= size) end = size - 1;
  }
  if (size <= 0 || start < 0 || start > end || start >= size) return { status: 416 };
  return { status: 206, start, end };
}

/**
 * Shared blocking-modal DOM inspector/resolver used inside `page.evaluate` (`RC8C-P1-09`).
 * Handles standard events, mercy, perk, `event-payload-way-glimpse`, `event-payload-tribulation-reward`,
 * `event-payload-life-over`, `overlay-perk_picker`, and `window-tribulation`.
 */
export function resolveBlockingModalInDoc(root) {
  const doc = root ?? document;
  const clickIfReady = (el, kind) => {
    if (el && typeof el.click === "function" && !el.disabled) {
      el.click();
      return { present: true, kind, clicked: true };
    }
    return null;
  };
  const eventModal = doc.querySelector('[data-testid="overlay-event_modal"]');
  const eventBackdrop = doc.querySelector('[data-testid="overlay-event_modal-backdrop"]');
  if (eventModal || eventBackdrop) {
    if (eventModal) {
      const lifeOver = eventModal.querySelector('[data-testid="event-payload-life-over"]');
      if (lifeOver) return clickIfReady(lifeOver.querySelector("button:not([disabled])"), "life_over") ?? { present: true, kind: "life_over", clicked: false };
      const directSelector = [
        '[data-testid^="btn-event-choice-"]:not([disabled])',
        '[data-testid^="btn-mercy-"]:not([disabled])',
        '[data-testid="event-payload-perk"] button:not([disabled])',
        '[data-testid="event-payload-way-glimpse"] button:not([disabled])',
        '[data-testid="event-payload-tribulation-reward"] button:not([disabled])',
      ].join(", ");
      const directHit = clickIfReady(eventModal.querySelector(directSelector), "event");
      if (directHit) return directHit;
      const eventPayload = eventModal.querySelector('[data-testid="event-payload-event"]');
      if (eventPayload && !eventPayload.querySelector('[data-testid^="btn-event-choice-"]')) {
        const hit = clickIfReady(eventPayload.querySelector("button:not([disabled])") ?? eventModal.querySelector('[data-testid="btn-event-close"]:not([disabled])'), "event");
        if (hit) return hit;
      }
      const emptyNone = eventModal.querySelector(".ttd-parchment-window > section:not([data-testid])");
      if (emptyNone) {
        const hit = clickIfReady(eventModal.querySelector('[data-testid="btn-event-close"]:not([disabled])') ?? emptyNone.querySelector("button:not([disabled])"), "event");
        if (hit) return hit;
      }
    }
    return { present: true, kind: "event", clicked: false };
  }
  const perkOverlay = doc.querySelector('[data-testid="overlay-perk_picker"]');
  if (perkOverlay) {
    const btn =
      perkOverlay.querySelector('[data-testid^="btn-perk-claim-"]:not([disabled])') ??
      perkOverlay.querySelector('[data-testid="btn-perk-claim"]:not([disabled])') ??
      perkOverlay.querySelector('[data-testid^="perk-offer-"] button:not([disabled])') ??
      perkOverlay.querySelector('button:not([disabled]):not([data-testid="btn-perk-menu"]):not([data-testid="btn-close-perk_picker"])') ??
      (perkOverlay.querySelector('[data-testid="perk-empty-state"]') ? perkOverlay.querySelector('[data-testid="btn-close-perk_picker"]:not([disabled])') : null);
    return clickIfReady(btn, "perk") ?? { present: true, kind: "perk", clicked: false };
  }
  const glimpseModal = doc.querySelector('[data-testid="way-glimpse-modal"]');
  if (glimpseModal) {
    const btn =
      glimpseModal.querySelector('button[data-testid^="btn-modal-glimpse-"]:not([disabled])') ??
      glimpseModal.querySelector('button[data-testid^="btn-glimpse-"]:not([disabled])') ??
      glimpseModal.querySelector('[data-testid="btn-modal-decline-glimpse"]:not([disabled])');
    return clickIfReady(btn, "way_glimpse") ?? { present: true, kind: "way_glimpse", clicked: false };
  }
  const daoHost = doc.querySelector('[data-testid="full-screen-host"][data-fullscreen-kind="dao_do"]');
  if (daoHost) {
    const btn =
      daoHost.querySelector('button[data-testid^="btn-glimpse-"]:not([disabled])') ??
      daoHost.querySelector('[data-testid="btn-fullscreen-back"]:not([disabled])');
    return clickIfReady(btn, "dao_do") ?? { present: true, kind: "dao_do", clicked: false };
  }
  const tribHost = doc.querySelector('[data-testid="full-screen-host"][data-fullscreen-kind="tribulation"], [data-testid="window-tribulation"]');
  if (tribHost) {
    const tribBtn =
      tribHost.querySelector('[data-testid="btn-tribulation-confirm-commit"]:not([disabled])') ??
      tribHost.querySelector('[data-testid="btn-tribulation-claim-reward"]:not([disabled])') ??
      tribHost.querySelector('[data-testid="btn-tribulation-attempt"]:not([disabled])');
    return clickIfReady(tribBtn, "tribulation") ?? { present: true, kind: "tribulation", clicked: false };
  }
  return { present: false, kind: null, clicked: false };
}

function resolveFallbackPath(pathname) {
  if (pathname === "/fixtures/y200_prestate.json") return y200Path;
  const distCandidate = path.resolve(distDir, (pathname === "/" ? "index.html" : pathname).replace(/^\/+/, ""));
  if ((distCandidate === distDir || distCandidate.startsWith(distDir + path.sep)) && fs.existsSync(distCandidate) && fs.statSync(distCandidate).isFile()) {
    return distCandidate;
  }
  if (pathname.startsWith("/assets/")) {
    const assetsRoot = path.join(repoRoot, "assets");
    const assetCandidate = path.resolve(assetsRoot, pathname.slice("/assets/".length).replace(/^\/+/, ""));
    if ((assetCandidate === assetsRoot || assetCandidate.startsWith(assetsRoot + path.sep)) && fs.existsSync(assetCandidate) && fs.statSync(assetCandidate).isFile()) {
      return assetCandidate;
    }
  }
  return null;
}

export function startDistFallbackServer() {
  const server = http.createServer((req, res) => {
    const method = (req.method ?? "GET").toUpperCase();
    if (method !== "GET" && method !== "HEAD") {
      res.writeHead(405, { Allow: "GET, HEAD" });
      res.end("Method Not Allowed");
      return;
    }
    let pathname;
    try { pathname = decodeURIComponent((req.url ?? "/").split("?")[0] ?? "/"); } catch { res.writeHead(400); res.end("Bad Request"); return; }
    const filePath = resolveFallbackPath(pathname);
    if (!filePath) { res.writeHead(404); res.end("Not Found"); return; }
    const ext = path.extname(filePath).toLowerCase();
    const size = fs.statSync(filePath).size;
    const contentType = ASSET_MIME_TYPES[ext] ?? "application/octet-stream";
    const parsedRange = parseByteRangeHeader(req.headers.range, size);
    if (parsedRange !== null) {
      if (parsedRange.status === 416) {
        res.writeHead(416, { "Content-Range": `bytes */${size}` });
        res.end();
        return;
      }
      const { start, end } = parsedRange;
      res.writeHead(206, {
        "Content-Type": contentType,
        "Accept-Ranges": "bytes",
        "Content-Range": `bytes ${start}-${end}/${size}`,
        "Content-Length": end - start + 1,
      });
      if (method === "HEAD") { res.end(); return; }
      fs.createReadStream(filePath, { start, end }).pipe(res);
      return;
    }
    res.writeHead(200, { "Content-Type": contentType, "Accept-Ranges": "bytes", "Content-Length": size });
    if (method === "HEAD") { res.end(); return; }
    fs.createReadStream(filePath).pipe(res);
  });
  return new Promise((resolve, reject) => { server.once("error", reject); server.listen(PREVIEW_PORT, "127.0.0.1", () => resolve(server)); });
}
