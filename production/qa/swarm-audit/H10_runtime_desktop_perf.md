# H10 Regression Hunter Audit — Desktop Packaging, `measure_desktop_rss.mjs`, Client/WASM Transport, Performance & Live Evidence

- **Scope:** Read-only audit of `v2/apps/desktop/**`, `v2/apps/web/src/client/**`, `v2/apps/web/src/App.tsx`, `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx`, `v2/apps/web/src/ui/hud/use_world_session.ts`, `v2/apps/web/src/ui/shell/shared_session.ts`, `v2/apps/web/src/ui/shell/ShellWindowHosts.tsx`, `v2/apps/web/src/ui/components/window_runtime.ts`, `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts`, `v2/apps/web/src/ui/hud/TopHudBar.tsx`, `production/qa/evidence/v1-vs-v2/{perf/perf_results.json,parity/parity_results.json,visuals_results.json}`, and `production/qa/v2-vs-v1-comparison-report.md`.
- **Baseline compared:** Wave 6 (`150c02276`) vs Wave 7 (`57d19570b`).
- **Rule compliance:** Codebase strictly read-only; no commits; `../my-game-oracle` untouched.
- **Note on prior `active.md` / `MEMORY.md`:** Not modified; no source/test files edited.

---

## Executive Summary of Findings

| Severity | Count | Headline Issues |
|---|---:|---|
| **P0** | 4 | (1) `measure_desktop_rss.mjs` silently exits `0` without writing `rss-report.json` via unsettled `CdpClient` WebSocket Promise + missing `child.on("exit")` draining Node 22 event loop; (2) Wave 7 **+128% Y200 tick regression** (`8.343 -> 19.029 ms`, `perf_ratchet` **FAIL** rc=100, masked in `nextest_workspace` by `if !cfg!(debug_assertions)`); (3) Wave 7 **+250.5 MiB real-GPU desktop RSS regression** (`1321.34 -> 1571.86 MiB`, **FAIL** > 1400 MiB budget, peak `fight`); (4) `HudOverlaysMount.tsx` auto-triggers `ensureSharedWorldLoaded()` during `boot_empty`, fetching/importing Y200 twice, hiding `btn-import-y200`, and spiking `boot_empty` renderer RSS to `524.82 MiB` |
| **P1** | 11 | Wave 7 800-season soaks **+27.7% to +65.3% slower**; `TTD2` decode **> 100 ms** (`106.953 / 117.98 ms`); 200-fight batch **4.7× slower** than v1 DLL; Wave 7 Web core bundle **+37.9%** gzip (`2.492 -> 3.435 MiB`); `perf_ratchet` masked by debug-mode guard; desktop `brokerSimPortOnce` drops `MessagePort` on `did-finish-load` race, `<StrictMode>` remount, and post-crash restart; `use_world_session.ts` leaves `window_runtime.ts` `viewCache`/`tooltipCache` stale after `advanceSeason`/`importY200`/`patchSettings`/`updateFrontend`/`postCommand`; `verify_packaged_release.mjs` swallows `stdout`/`stderr` on stale-report error; `ObserverClockBar` speed mapping is scrambled (`2x -> 4x`, click `4x -> 2x`); `resolveY200FixturePath()` missing bundled `resources/fixtures/y200_prestate.json` in `pack-dir.mjs`; `wasm_worker.ts` `dispose` races with in-flight `initWasm()` |
| **P2** | 10 | `measure_desktop_rss.mjs` misclassifies non-sim utility process (`--service-sandbox-type=none`) as `utility-sim` and never drains `child.stdout`; `sim-process.js`/`wasm_worker.ts` bump `revision` on read-only views/errors and leak `pending` reqId on overlapping multi-step `step()`; `use_view.ts` `errorByKey` unbounded leak; unhandled rejections on `void loadTooltip(...)` & `void windowRegistry.loadByKind(...)`; tooltip click race (`App.tsx`); `App.tsx` observer `setInterval` churn + missing concurrency guard in `advanceSeason`/`updateFrontend`/`patchSettings`; `port_protocol.ts` `cancel()` returns `ok: true` on timeout; `HudOverlaysMount.tsx` dead `ttd:toast`/`ttd:season-pause` listeners, duplicate error banner with `App.tsx`, `event_dialogue` vs `event_modal` audio cue mismatch, boolean expression in `useEffect` deps; stale `"Wave 6 Final Integration"` header in `compare_v1_v2.py` report |

---

## 1. EXACT Root Cause — `"measure_desktop_rss.mjs exited 0 without updating rss-report.json"`

### Verdict: **P0** — Unsettled `CdpClient` Promise + No `child` Exit Handler -> Silent Node 22 Event-Loop Drain (`exit 0`)

- **Path consistency verified (NOT a path mismatch):**
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs:21-25, 378` writes to `path.join(desktopRoot, "dist", "packed", "rss-report.json")`.
  - `v2/apps/desktop/scripts/verify_packaged_release.mjs:31-38` checks the exact same path `path.join(packedBase, "rss-report.json")`.
  - On disk right now: `v2/apps/desktop/dist/packed/rss-report.json` exists with `LastWriteTimeUtc = 2026-12-24T12:04:47.139Z` (`mtimeMs = 1798113887139.1729`), `ok: false`, `peakTotalMiB: 1571.86`.
- **Control-flow proof that no explicit early exit exists in `measure_desktop_rss.mjs`:**
  - `main()` has zero `return` statements and zero `process.exit(0)` calls.
  - On `!report.ok`, `measure_desktop_rss.mjs:384` calls `fs.writeFileSync(reportPath, ...)` **before** line `388` sets `process.exitCode = 1`.
  - On any thrown error/rejection, `main().catch(...)` (`measure_desktop_rss.mjs:417-420`) calls `process.exit(1)`.
- **The ONLY execution path that exits `0` without executing line `384` (`fs.writeFileSync`):**
  1. `CdpClient` (`measure_desktop_rss.mjs:115-166`):
     - `this.ready` (`120-123`) attaches `"open"` and `"error"` listeners, **no `"close"` listener** (if the socket closes before opening without firing `"error"`, `this.ready` stays pending forever).
     - After `"open"`, there is **no `"close"` listener** and **no post-open `"error"` listener** on `this.ws` to reject in-flight entries in `this.pending`.
     - `send(method, params)` (`140-147`) creates `new Promise((resolve, reject) => ...)` with **no timeout** and no `readyState` check.
  2. `main()` (`measure_desktop_rss.mjs:254-263`) spawns `Ten Thousand Daos.exe` with `stdio: ["ignore", "pipe", "pipe"]` and attaches **no `child.on("exit")` or `child.on("error")` handler**.
  3. If Electron or its CDP WebSocket closes mid-`await` (during `waitForAppReady` line `270`, `waitSelector` line `271`, `cdp.eval` lines `272/285/312/346`, or `clickTestId` lines `311/328/334/338/356/362` — e.g., target crash, navigation, process exit, or pipe break):
     - The awaited `cdp.send()` Promise **never resolves and never rejects**.
     - `main()` suspends permanently **before** line `384` (`fs.writeFileSync`) and **before** `finally` (line `392`, skipping `child` cleanup and `userDataDir` removal!).
     - Once the WebSocket and child stdio pipes close, Node.js has **zero active event-loop handles** and **silently exits with status `0`!**
     - **Live local reproduction on this machine (`node v22.19.0`):** running `await new Promise(() => {})` after a `WebSocket` closes outputs `before await` and exits with **`NODE_EXIT=0`**.
- **Secondary compounding bugs in `verify_packaged_release.mjs` & `measure_desktop_rss.mjs`:**
  - `verify_packaged_release.mjs:344-347` (**P1**): When `mtimeMs <= prevMtimeMs`, it returns `{ ok: false, freshlyMeasured, attempts, error: "stale rss-report.json" }` and **discards `res.stdout` and `res.stderr`**, hiding the last `[rss]` log line showing where the script exited.
  - `verify_packaged_release.mjs:326-331` (**P1**): Only retries on `"Execution context was destroyed"` when `res.status !== 0`; does not retry or diagnose silent `status === 0` with stale `rss-report.json`.
  - `verify_packaged_release.mjs:313-348` (**P2**): Using `mtimeMs <= prevMtimeMs` without checking a unique run token or unlinking/writing a temp file can misclassify fast/identical-mtime writes (low probability given ~7.4s sleeps, but weak contract).
  - `measure_desktop_rss.mjs:257` (**P2**): `stdio: ["ignore", "pipe", "pipe"]` attaches a listener to `child.stderr` (line `261`) but **never drains `child.stdout`**, risking a stalled OS pipe buffer if Electron writes >4–64 KB to stdout.
  - **Note:** Even after fixing the silent exit-0 bug, `verify_packaged_release.mjs:358-365` will **still fail** on the current build because `rss-report.json` measures **`peakTotalMiB: 1571.86 > 1400.0`** (`ok: false`).

### Exact Fix Instructions
1. In `measure_desktop_rss.mjs`:
   - In `CdpClient`, add a `rejectAll(err)` helper; attach `this.ws.addEventListener("close", ...)` and a post-open `"error"` listener that reject both `this.ready` (if unsettled) and every entry in `this.pending`; check `this.ws.readyState === WebSocket.OPEN` before `this.ws.send(...)`; add a per-command timeout (e.g. `30_000 ms`) inside `send()`.
   - Track `child.on("exit", (code, signal) => ...)` and `child.on("error", ...)` so any premature Electron exit immediately aborts `cdp` and rejects out of `main()` (triggering `finally` cleanup + `process.exit(1)`).
   - Change `stdio` to `["ignore", "ignore", "pipe"]` (or attach a `child.stdout.on("data", ...)` consumer).
   - Record a monotonic `runId` (or `writtenAt`) in `rss-report.json` and write atomically via `reportPath + ".tmp"` -> `fs.renameSync(...)`.
   - At the end of `main()`, verify `fs.existsSync(reportPath)` and fail loudly (`process.exitCode = 1`).
2. In `verify_packaged_release.mjs:344-347`:
   - Include truncated `stdout` and `stderr` in the stale-report return object and failure message.
   - Verify `report.runId` (or unlink/pass temp path via CLI arg `--out`) instead of relying solely on `mtimeMs <= prevMtimeMs`.

---

## 2. Performance & Evidence Audit — Wave 6 (`150c02276`) vs Wave 7 (`57d19570b`)

**Yes — Wave 7 caused major, verified performance and memory regressions across tick speed, 800-season soak wall time, real-GPU desktop RSS, and WASM/JS bundle size.**

### Summary Delta Table (`perf_results.json` & `v2-vs-v1-comparison-report.md`)

| Metric | Budget / v1 | Wave 6 (`150c02276`) | Wave 7 (`57d19570b`) | Delta (W6→W7) | Status |
|---|---:|---:|---:|---:|---|
| `perf_ratchet` Y200×40s **mean tick** | `<= 10.0 ms` (v1 `181.494 ms`) | `8.343 ms` (`ok=true`) | **`19.029 ms`** (`ok=false`, rc=100) | **+10.686 ms (+128.1%)** | **P0 FAIL** |
| `perf_ratchet` Y200×40s **p50 tick** | — | `8.068 ms` | **`18.910 ms`** | **+10.842 ms (+134.4%)** | **P0 REGR** |
| `perf_ratchet` Y200×40s **p99 / max tick** | `<= 20.0 ms` (v1 `333.68 ms`) | `14.508 ms` | **`23.354 ms`** | **+8.846 ms (+61.0%)** | **P0 FAIL** |
| `perf_ratchet` TTD2 **encode / decode** | `< 100 ms` target (v1 `2334 / 1216.9 ms`) | `64.51 / 97.42 ms` | **`82.04 / 117.98 ms`** | **+27.2% / +21.1%** | **P1 FAIL** |
| `perf_ratchet` TTD2 **size** | v1 `4.648 MiB` | `4,677,775 B` | `4,757,551 B` (`4.537 MiB`) | `+79,776 B` (+1.7%) | OK |
| `perf_ratchet` **RSS (40s live / end)** | `<= 300 MiB` at end | `283.4 / 17.8 MiB` | **`415.4 / 43.4 MiB`** | **+132.0 (+46.6%) / +25.6 MiB** | **P1 REGR** |
| `sim-cli` `import-save --ttd2-bench` **dec** | `< 100 ms` | `108.782 ms` (`false`) | **`106.953 ms`** (`false`) | `-1.829 ms` (-1.7%) | **P1 FAIL** |
| `sim-cli` `import-save --ttd2-bench` **enc** | `< 100 ms` | `72.190 ms` (`true`) | `66.395 ms` (`true`) | `-5.795 ms` (-8.0%) | OK |
| `validate-data` (88 stems) | — | `314.971 ms` | `305.642 ms` | `-9.329 ms` (-3.0%) | OK |
| 200-fight batch **serial / parallel** | v1 DLL `1.378 ms` (`pack 2.075 ms`) | `11.958 / 6.276 ms` | **`11.605 / 6.520 ms`** (200/200 match) | `-3.0% / +3.9%` (**0.21× v1**) | **P1 SLOWER** |
| 800-season soak `ratings=off` | 35/35 checks | `7.551 s` (`9.359 ms/s`, `80.9 MiB`) | **`9.995 s`** (`12.385 ms/s`, `78.9 MiB`) | **+2.444 s (+32.4%)** | **P1 REGR** |
| 800-season soak `ratings=compact` | 35/35 checks | `7.676 s` (`9.514 ms/s`, `85.9 MiB`) | **`11.601 s`** (`14.403 ms/s`, `86.2 MiB`) | **+3.925 s (+51.1%)** | **P1 REGR** |
| 800-season soak `ratings=full @ 6,000` | v1 `322.08 s` | `8.468 s` (`10.481 ms/s`, `86.0 MiB`) | **`10.810 s`** (`13.392 ms/s`, `84.9 MiB`) | **+2.342 s (+27.7%)** | **P1 REGR** |
| 800-season soak `ratings=full @ 2,400` | 35/35 checks | `7.913 s` (`9.813 ms/s`, `85.9 MiB`) | **`13.084 s`** (`16.257 ms/s`, `85.9 MiB`) | **+5.171 s (+65.3%)** | **P1 REGR** |
| **Desktop tree RSS (real GPU, peak)** | `<= 1400 MiB` (v1 `1637.93 MiB`) | `1321.34 MiB` (`dao_do`, `ok=true`) | **`1571.86 MiB`** (`fight`, `ok=false`) | **+250.52 MiB (+19.0%)** | **P0 FAIL** |
| Web core bundle **raw / gzip** | `<= 5.000 MiB` gzip | `8.471 / 2.492 MiB` | **`11.368 / 3.435 MiB`** | **+2.897 / +0.943 MiB (+37.9%)** | **P1 REGR** |
| `sim_wasm_bg` **raw / gzip** | — | `6.882 / 2.050 MiB` | **`9.380 / 2.888 MiB`** | **+2.498 / +0.838 MiB (+40.9%)** | **P1 REGR** |
| Main JS `index-*.js` **raw / gzip** | — | `1.049 / 0.284 MiB` | `1.241 / 0.333 MiB` | `+0.192 / +0.049 MiB (+17.3%)` | P2 growth |
| `cargo nextest --workspace` | v1 `458.4 s` | `41.743 s` (`240/240`) | `62.384 s` (`252/252`) | `+20.641 s` (+49.4%, +12 tests) | P2 |
| `visuals_results.json` v2 `bootMs` | — | `4980 ms` | `6137 ms` | `+1157 ms` (+23.2%) | P2 |
| Packaged `assets/` copiedBytes | — | — | `1,978,404,658 B` (`1.84 GiB`, 8,771 files) | — | P2 note |

### Per-Hook Regression Breakdown (`perf_ratchet.log` & `perf_results.json`)
Top culprits driving the `+10.686 ms/season` Y200 tick regression:
- **`S2_people`:** `0.540 -> 4.807 ms` (**+4.267 ms, +790%**) — single largest regression.
- **`S8_3_agency`:** `1.903 -> 4.813 ms` (**+2.910 ms, +153%**) — second largest regression.
- **`S4_admission`:** `0.650 -> 1.204 ms` (**+0.554 ms, +85%**).
- **`S11_prune`:** `0.634 -> 1.105 ms` (**+0.471 ms, +74%**).
- **`S6_provinces`:** `0.758 -> 1.227 ms` (**+0.469 ms, +62%**).
- **`S6_map_prod`:** `0.434 -> 0.890 ms` (**+0.456 ms, +105%**).
- **`S8b_ties`:** `0.513 -> 0.893 ms` (**+0.380 ms, +74%**).
- **`S2_spring`:** `0.175 -> 0.383 ms` (**+0.208 ms, +119%**).
- **`S7b_auctions`:** `0.434 -> 0.585 ms` (**+0.151 ms, +35%**).
- **`S7a_money`:** `1.628 -> 1.764 ms` (**+0.136 ms, +8%**).
- **`S7_economy`:** `0.268 -> 0.395 ms` (**+0.127 ms, +47%**).

### Desktop Real-GPU RSS Breakdown (`v2_desktop_rss_report` W6 → W7)
GPU: `ANGLE (AMD, AMD Radeon RX 9070 XT (0x00007550) Direct3D11 vs_5_0 ps_5_0, D3D11)`. Every single phase exceeded W6 and 4/6 phases exceeded the 1,400 MiB budget:
- `boot_empty`: `1084.44 -> 1276.06 MiB` (**+191.62 MiB** — `renderer` `285.50 -> 524.82 MiB` **+239.32 MiB**, `main` `135.71 -> 190.78 MiB`) — **directly explained by Finding #4 (`HudOverlaysMount` auto-importing Y200 at boot)!**
- `map_y200`: `1292.45 -> 1340.60 MiB` (**+48.15 MiB** — `utility-sim` `329.45 -> 350.26 MiB`, `renderer` `368.65 -> 384.37 MiB`).
- `dao_do`: `1321.34 -> 1404.72 MiB` (**+83.38 MiB** — **OVER BUDGET**).
- `fight`: `1295.23 -> 1571.86 MiB` (**+276.63 MiB** — `renderer` `289.73 -> 508.95 MiB` **+219.22 MiB**, `utility-sim` `332.91 -> 390.40 MiB` **+57.49 MiB** — **NEW PEAK, OVER BUDGET**).
- `character`: `1244.64 -> 1392.67 MiB` (**+148.03 MiB** — `utility-sim` `332.95 -> 390.42 MiB`, `renderer` `283.32 -> 350.05 MiB`, `gpu-process` `347.98 -> 381.40 MiB`).
- `sect`: `1240.02 -> 1411.01 MiB` (**+170.99 MiB** — **OVER BUDGET**).
- Note: **only one** `ttd-sim` process is actually leaking/growing (`350 -> 390.82 MiB`); the flat `47.03–47.15 MiB` row labeled `utility-sim` is a Chromium utility process (`--service-sandbox-type=none`) misclassified by `measure_desktop_rss.mjs:59` (see P2 below).

### Evidence Integrity Finding
- **P1 — `perf_ratchet` silently passes in `nextest_workspace`:** `v2/crates/sim-session/tests/perf_ratchet.rs:231` wraps all three assertions (`mean <= 10ms`, `p99 <= 20ms`, `rss <= 300MiB`) inside `if !cfg!(debug_assertions)`. So `nextest_workspace.log:296` reports `PASS [7.053s] sim-session::perf_ratchet perf_ratchet_y200_40_seasons` (`252/252`), masking the live release failure in `perf_ratchet.log` (`19.029 ms` mean / `23.354 ms` p99, rc=100).
- **P2 — Stale report heading:** `v2/tools/compare_v1_v2.py:1327` hardcodes `"# Ten Thousand Daos — Live v1 vs v2 Comparison Report (Wave 6 Final Integration)"` on Wave 7 runs (`2026-12-24T12:12:48Z`), and the generated report does not surface a prominent FAIL banner when `perf_ratchet.ok === false`, `ttd2_bench.under_100ms_decode === false`, or `rss.ok === false`.
- **Other JSONs clean:** `parity_results.json` shows `oracle-ref-v1` (`ec1fde9a9`, clean, `0` deviations), `252/252` workspace, `32/32` parallel, `EscRouter` `40,960/40,960`, `en/vi` `8,574` (`0` empty), `zh_CN` `5,012` (`0` empty). `visuals_results.json` shows v2 `0` console errors, `0` page errors, `0` WebGL warnings, `0` overflowX, `hasLegacyFightBackOverlap: false` (v1 still has `3` legacy overlapping buttons on `04_combat.png`).

---

## 3. Code Audit Findings (Client, Desktop, `App.tsx`, `HudOverlaysMount.tsx`, `use_world_session.ts`)

### P0 Findings

#### P0-1: `measure_desktop_rss.mjs` silent exit-0 hang/drain (`CdpClient` + `child`)
- **Files:** `v2/apps/desktop/scripts/measure_desktop_rss.mjs:115-166, 254-263, 384-392`; `v2/apps/desktop/scripts/verify_packaged_release.mjs:313-348`.
- **Proof & Fix:** See Section 1 above.

#### P0-2: Wave 7 Y200 tick perf ratchet FAIL (`19.029 ms` mean / `23.354 ms` p99)
- **Files:** `production/qa/evidence/v1-vs-v2/perf/perf_results.json` (`v2_perf_ratchet_y200_40s`); `production/qa/evidence/v1-vs-v2/perf/perf_ratchet.log:69`; `v2/crates/sim-session/tests/perf_ratchet.rs:231-249`.
- **Fix:** Profile Wave 7 regressions in `S2_people` (`0.540 -> 4.807 ms`, +790%) and `S8_3_agency` (`1.903 -> 4.813 ms`, +153%) plus `S4_admission`, `S11_prune`, `S6_provinces`, `S6_map_prod`, `S8b_ties` (likely per-person/per-arc `GameData` lookup/allocation or uncached JSON/string conversions introduced in Wave 7) until Y200×40s release `mean <= 10.0 ms` and `p99 <= 20.0 ms`, and verify with `cargo nextest run --release -p sim-session --test perf_ratchet`.

#### P0-3: Wave 7 Real-GPU Desktop Tree RSS FAIL (`1,571.86 MiB > 1,400 MiB`)
- **Files:** `v2/apps/desktop/dist/packed/rss-report.json`; `production/qa/evidence/v1-vs-v2/perf/perf_results.json` (`v2_desktop_rss_report`); `v2/apps/desktop/scripts/measure_desktop_rss.mjs:31-389`.
- **Root contributors:** `boot_empty` renderer spiked `+239.32 MiB` (see P0-4), `fight` renderer spiked `+219.22 MiB` (`289.73 -> 508.95 MiB`, likely Wave 7 7-flipbook VFX / textures / Fight audio+portrait buffers not released on close), and `utility-sim` rose `+57.49 MiB` (`332.91 -> 390.40 MiB` — matching `perf_ratchet` 40s RSS jump `283.4 -> 415.4 MiB`, driven by the fuller 85-stem `GameData` + story/quest caches).
- **Fix:** Fix P0-4 first, then audit Fight VFX/texture/audio disposal & texture resolution/atlas reuse on `FightScreen`/`FightScene` unmount and deduplicate/intern Wave 7 `sim-data`/`sim-story` strings/structures; re-run `measure_desktop_rss.mjs` to confirm peak `<= 1,400 MiB`.

#### P0-4: `HudOverlaysMount.tsx` auto-imports Y200 world on `boot_empty` & races `btn-import-y200`
- **Files:** `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx:134-152` -> `v2/apps/web/src/ui/components/window_runtime.ts:171-190, 226` -> `v2/apps/web/src/ui/hud/use_world_session.ts:185-189` -> `v2/apps/web/src/ui/shell/shared_session.ts:215-254` -> `v2/apps/web/src/ui/hud/TopHudBar.tsx:135, 245`.
- **Proof:** As soon as `world_summary` resolves on an **empty** host (`living_count === 0`, `summary !== null`), `HudOverlaysMount` (`135-149`) calls `fetchWindowView({ kind: "observer_dashboard" })` and `fetchWindowView({ kind: "pending_modal" })`. `fetchWindowView` calls `ensureWindowClient()` -> `binding.ensureClient()` -> `ensureSharedGameDataLoaded(); await ensureSharedWorldLoaded();`. Because `living_count === 0`, `ensureSharedWorldLoaded()` fetches the 22 MiB `y200_prestate.json` string and imports it immediately at boot — inflating `boot_empty` renderer RSS to `524.82 MiB` (+239 MiB vs W6), triggering a double import when `measure_desktop_rss.mjs:311` clicks `btn-import-y200`, and racing `TopHudBar.tsx:245` which hides `btn-import-y200` once `summary.living_count > 0`!
- **Fix:** Gate `HudOverlaysMount.tsx:135` on `summary !== null && summary.living_count > 0`, and do **not** call `ensureSharedWorldLoaded()` unconditionally from passive HUD polling (pass an optional `{ autoImportWorld: false }` or query via `session.client` directly). Also remove the boolean expression `summary !== null` from the dep array (`HudOverlaysMount.tsx:152`) by pulling `const hasWorld = summary !== null && summary.living_count > 0;`.

---

### P1 Findings

#### P1-1: Desktop `brokerSimPortOnce` drops `MessagePort` in 3 race scenarios
- **Files:** `v2/apps/desktop/src/main/index.ts:325-353, 624`; `v2/apps/desktop/src/preload/index.ts:46-52`; `v2/apps/web/src/client/electron_client.ts:44-108`; `v2/apps/web/src/main.tsx:12`.
- **Proof:**
  1. **Startup race:** `index.ts:624` invokes `brokerSimPortOnce(win)` on `did-finish-load` **before** React's passive `useEffect` in `use_world_session.ts:198` mounts `acquireElectronSimPort()` and registers `window.addEventListener("message", onMessage)`. The transferred `port2` is silently dropped, `simPortBrokered` is already `true`, and `requestSimPort()` returns `true` without re-sending -> 10s handshake timeout. (Contrast `spike-runner.ts:154`, which explicitly warned against this!)
  2. **`<StrictMode>` dev remount (`main.tsx:12`):** Mount #1 acquires and disposes `port2`; mount #2 calls `requestSimPort()`, but `simPortBrokered === true` prevents sending a new port -> permanent hang/timeout in dev mode.
  3. **Post-crash restart:** When `simProcess` exits non-zero, `index.ts:334` restarts it once and calls `brokerSimPortOnce(mainWindow)`, which posts a new `port2`. `electron_client.ts:59` already removed its `"message"` listener after the initial handshake — so the new `MessagePort` is never picked up and the renderer stays attached to the dead port.
- **Fix:** Buffer/replay `ttd:sim-port` in `preload/index.ts` (or send a new `MessageChannelMain` on `ttd:request-sim-port` only when requested, retiring the old port instead of brokering eagerly on `did-finish-load`), and keep a persistent `"ttd:sim-port"` rebind listener in `ElectronGameClient` to hot-swap `PortRpcSession` on crash-recovery (and re-run `ensureSharedGameDataLoaded`).

#### P1-2: `use_world_session.ts` & `window_runtime.ts` cache desync → stale UI panels after actions
- **Files:** `v2/apps/web/src/ui/hud/use_world_session.ts:167-170, 333-345, 371-453`; `v2/apps/web/src/ui/components/window_runtime.ts:56, 87, 294-301, 311-365`; `v2/apps/web/src/ui/shell/shared_session.ts:127-130`.
- **Proof:**
  - `window_runtime.ts`'s `useWindowQuery` keys on module-local `revisionCounter` (`line 318`), NOT on `useWorldSession`'s React `revision`.
  - `advanceSeason()` (`use_world_session.ts:446`), `importY200()` (`429`), `updateFrontend()` (`380`), `patchSettings()` (`401`) call `setRevision((r) => r + 1)` directly (bypassing even `bumpRevision()` and `clearViewCache()` in all except `importY200`), and **even `bumpRevision()` (`167-170`) never invalidates `window_runtime.ts`'s `viewCache` / `tooltipCache` / `revisionCounter`!**
  - Meanwhile, `dispatchWindowCommand()` (`window_runtime.ts:294-298`) clears `window_runtime.ts`'s `viewCache` and calls `sharedBinding?.bumpRevision()`, **but never calls `clearViewCache()`** (so `lastGoodByRequest` in `use_view.ts` keeps stale pre-action snapshots during `isBusy` or error).
  - Result: Any open panel backed by `useWindowQuery` (Character, Sect, Market, Provinces, etc.) shows **stale pre-season / pre-import / pre-settings data** after `advanceSeason`, `importY200`, `patchSettings`, `updateFrontend`, or `postCommand`.
- **Fix:** Export a `notifyWindowRuntimeRevision()` from `window_runtime.ts` (clearing `viewCache`, `tooltipCache`, incrementing `revisionCounter`, calling `emit()`). Call `bumpRevision()` (which clears `tooltipCacheRef`, calls `clearViewCache()`, calls `notifyWindowRuntimeRevision()`, and increments React `revision`) from `postCommand`, `updateFrontend`, `patchSettings`, `importY200`, and `advanceSeason`. Prevent recursion when called from `dispatchWindowCommand`.

#### P1-3: 800-season soak wall time regressed +27.7% to +65.3%
- **Files:** `production/qa/evidence/v1-vs-v2/perf/perf_results.json` (`v2_soaks_800s`); `soak_800_{off,compact,full_6000,live_2400}.json`.
- **Proof:** `off`: `7.551 -> 9.995 s` (+32.4%); `compact`: `7.676 -> 11.601 s` (+51.1%); `full_6000`: `8.468 -> 10.810 s` (+27.7%); `live_2400`: `7.913 -> 13.084 s` (+65.3%). All still pass `35/35` checks and RSS stayed flat (`78.9–86.2 MiB`).
- **Fix:** Address the shared `S2_people` / `S8_3_agency` / `S4_admission` / `S11_prune` / `S6_*` hot-path regressions from P0-2 and re-benchmark all 4 modes.

#### P1-4: `TTD2` decode exceeds 100 ms target (`106.953 ms` / `117.98 ms`)
- **Files:** `production/qa/evidence/v1-vs-v2/perf/perf_results.json` (`v2_ttd2_import.ttd2_bench`, `v2_perf_ratchet_y200_40s`).
- **Proof:** `sim-cli import-save --ttd2-bench`: `decode_ms = 106.953` (`under_100ms_decode: false`, W6 was `108.782`). `perf_ratchet`: `dec = 117.98 ms` (W6 was `97.42 ms`, **+21.1%**), `enc = 82.04 ms` (W6 was `64.51 ms`, **+27.2%**).
- **Fix:** Profile `decode_world_ttd2` / `rmp-serde` deserialization of Wave 7's added fields and avoid redundant cloning/re-indexing during restore.

#### P1-5: 200-fight batch 4.7× slower than v1 `fight_core_py.dll`
- **Files:** `production/qa/evidence/v1-vs-v2/perf/perf_results.json` (`v1_fight_dll_200`, `v2_fight_batch_200_{serial,parallel}`); `production/qa/v2-vs-v1-comparison-report.md:23`.
- **Proof:** v1 DLL warm `run_ms = 1.378 ms` (`145,180 f/s`, plus `pack_ms = 2.075 ms`, total `3.452 ms`). v2 serial `11.605 ms` / parallel `6.520 ms` (`0.21×` v1 run time; still `1.89×` slower even vs v1 pack+run). Note: 200/200 serial/parallel exact match.
- **Fix:** Verify whether `sim-cli` includes JSON parsing/build-packing inside `elapsed_ms`; profile `sim-combat` hot loop vs v1 C/Rust DLL.

#### P1-6: Web core bundle grew +37.9% gzip in Wave 7 (`2.492 -> 3.435 MiB`)
- **Files:** `production/qa/evidence/v1-vs-v2/perf/perf_results.json` (`v2_web_bundle_budget`).
- **Proof:** Still under the `5.000 MiB` budget, but `sim_wasm_bg` jumped `6.882 -> 9.380 MiB` raw (`2.050 -> 2.888 MiB` gzip, **+40.9%** gzip) and `index-*.js` grew `1.049 -> 1.241 MiB` raw (`0.284 -> 0.333 MiB` gzip). Also `v2_desktop_build_manifest` shows `napi-sim.node` is `24.63 MB`.
- **Fix:** Inspect `twiggy` / `wasm-opt -Oz` on `sim-wasm` to ensure Wave 7 didn't accidentally embed large static data or un-monomorphized bloat (`sim-data` JSON ingestion tables/derive bloat).

#### P1-7: `verify_packaged_release.mjs` discards `stdout`/`stderr` on stale-report error
- **Files:** `v2/apps/desktop/scripts/verify_packaged_release.mjs:326-348`.
- **Fix:** See Section 1.

#### P1-8: `ObserverClockBar` speed mapping is broken in `HudOverlaysMount.tsx`
- **Files:** `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx:276-282, 375-383`; `v2/apps/web/src/ui/hud/ObserverHudSuite.tsx:12`.
- **Proof:** `ObserverClockSpeed` is `"pause" | "1x" | "4x" | "10x"`, while shell `ObserverSpeed` is `"1x" | "2x" | "4x"`. `clockSpeed` maps `activeSpeed === "2x"` to `"4x"`, and `onSelectSpeed` maps clicking `"4x"` → `"2x"` and clicking `"10x"` → `"4x"`. Display and actual tick interval (`App.tsx:31-35`: `900/450/225 ms`) disagree.
- **Fix:** Align `ObserverClockSpeed` with `"1x" | "2x" | "4x"` or add `"10x"` to `SPEED_INTERVAL_MS` and map bijectively.

#### P1-9: Packaged build omits `resources/fixtures/y200_prestate.json`
- **Files:** `v2/apps/desktop/src/main/index.ts:95-110`; `v2/apps/desktop/scripts/pack-dir.mjs:238-252`; `v2/apps/desktop/electron-builder.yml:22-37`.
- **Proof:** `Test-Path v2/apps/desktop/dist/packed/win-unpacked/resources/fixtures/y200_prestate.json` returned **`False`**. Launching the packaged `.exe` without `TTD_Y200_FIXTURE` env var makes `/fixtures/y200_prestate.json` return HTTP `404` when clicking "Import Y200 World".
- **Fix:** Either stage `y200_prestate.json` into `resources/fixtures/` (if intended for packaged demo/QA) or hide the "Import Y200 World" button when packaged without the fixture.

#### P1-10: `wasm_worker.ts` `dispose` races with in-flight `initWasm()`
- **Files:** `v2/apps/web/src/client/wasm_worker.ts:47-66, 346-359`.
- **Proof:** `handleDispose` runs synchronously, checks `if (host !== null) host.free()`, resets `initPromise = null`, and calls `workerScope.close?.()`. If `ensureHostLoaded()` is awaiting `initWasm()` (`line 55`), when it resolves it instantiates `new WasmSimHost(seed)` and assigns `host = created` inside the closing worker without freeing it.
- **Fix:** Add a `let disposed = false;` flag checked before and immediately after `await initWasm()`; if `disposed`, call `created.free()` and abort.

#### P1-11: `importY200()` can run before `ensureSharedGameDataLoaded()` finishes (and swallows load errors)
- **Files:** `v2/apps/web/src/ui/hud/use_world_session.ts:214, 413-436`.
- **Proof:** `useEffect` fires `void ensureSharedGameDataLoaded().catch(() => undefined)` silently (`line 214`). `importY200()` (`413-436`) posts `import_godot_json` without awaiting `ensureSharedGameDataLoaded()`, racing initial boot data upload.
- **Fix:** `await ensureSharedGameDataLoaded()` inside `importY200()` and surface any failure in `setErrorMessage` instead of swallowing it.

---

### P2 Findings

1. **`measure_desktop_rss.mjs:59` misclassifies non-sim Chromium utility process & leaks `stdout` pipe:** Regex `'--service-sandbox-type=none|ttd-sim'` matches Chromium's flat `47 MiB` unsandboxed utility process alongside the real `ttd-sim` (`350–391 MiB`). Match `ttd-sim` explicitly (or inspect `--service-sandbox-type=none` + `node`/`serviceName`) and drain/ignore `child.stdout` (`line 257`).
2. **`sim-process.js:108-112` & `wasm_worker.ts:107-111` increment `revision` on read-only `view` queries and error replies:** Pollutes `use_view.ts`'s 128-entry `exactCache` (`use_view.ts:159`) with divergent worker revision IDs unrelated to React `revision`. Only bump `revision` on mutating commands/steps that succeed.
3. **`sim-process.js:244` & `wasm_worker.ts:227` overwrite `activeRun` on overlapping multi-step `step(steps > 1)`:** The prior run stops ticking silently without sending a cancelled reply, stranding the caller's Promise until the 30s RPC timeout. Explicitly settle the displaced run as `cancelled`.
4. **`use_view.ts:101` `errorByKey` is never cleared or bounded:** `clearViewCache()` (`94-99`) clears `exactCache`, `lastGoodByRequest`, and `slotSeq`, but never clears `errorByKey` — causing unbounded growth across revisions and sticky errors on retry after cache clear.
5. **Unhandled promise rejections & tooltip races:**
   - `App.tsx:143, 197, 323, 467, 570` and `use_shell_hotkeys.ts:141` call `void loadTooltip(...)` with no `.catch()`, while `use_world_session.ts:346-359` (`fetchTooltipDetail`) doesn't wrap `c.post` / `parseWireReply` in `try/catch`.
   - Clicking province A then B quickly lets A's slower `loadTooltip` win and call `openKeyboard(A, tip)` at B's anchor (`App.tsx:197-202, 323-328`, `use_shell_hotkeys.ts:141-146`). Add a monotonic tooltip request sequence ref.
   - `use_shell_hotkeys.ts:164-182` calls `void windowRegistry.loadByKind(...).then(...)` with no `.catch()` and no stale-key guard.
6. **Concurrency & timer churn in `use_world_session.ts` & `App.tsx`:**
   - `updateFrontend` (`371`), `patchSettings` (`391`), and `advanceSeason` (`439`) lack an `if (busy) return;` guard (unlike `importY200` line `415`). Concurrent calls can race and clear `busy` prematurely in the first `finally`.
   - `App.tsx:249-254` includes `session.busy` in the observer `setInterval` dependency array, destroying and recreating the interval on every single tick. Use a `busyRef` instead.
7. **`port_protocol.ts:316-326` `cancel()` lies with `ok: true` on timeout:** If a cancel ACK misses the 1s timeout, `cancel()` resolves `{ ok: true, cancelled: false, completedSteps: 0, elapsedMs: 0 }`. Return a typed error or distinguish timeout cleanly.
8. **`HudOverlaysMount.tsx` & `ShellWindowHosts.tsx` integration defects:**
   - `HudOverlaysMount.tsx:177-178` listens for `ttd:toast` and `ttd:season-pause`, which have **0 emitters** anywhere in `v2/apps/web/src`.
   - `HudOverlaysMount.tsx:243-251` renders `errorMessage` in `AlertRow` (`top: 58px`) while `App.tsx:396-416` simultaneously renders `hud-error` (`top: 60px`) — duplicate overlapping alerts.
   - `App.tsx:554-556` (`HudOverlaysMount.onOpenWindow`) pushes directly to `WindowHost` without checking `isHostedFullScreenKind(kind)` or `fullScreenState.wikiSuspendedFull`.
   - `ShellWindowHosts.tsx:303` checks `openedOverlay === "event_dialogue"` for `playGameSfx("event_open")`, but the registered overlay ID is `"event_modal"` (`overlay_registry.ts:47`, `EventDialogueModal.tsx:42`).
9. **`shared_session.ts:17` vs 85-stem `sim-data`:** Web WASM boot still uploads only `22` files (`SHARED_CORE_DATA_FILES`), not the full 85 active stems — verify whether WASM parity needs the remaining stems or relies on disk/embedded fallback.
10. **`compare_v1_v2.py:1327` stale report title + `perf_ratchet` debug skip:** Update header away from `"Wave 6 Final Integration"`, emit a prominent FAIL summary when `perf_ratchet.ok === false` / `under_100ms_decode === false` / `rss.ok === false`, and note `assets/` unpacked copy is `1.84 GiB` (8,771 files).
