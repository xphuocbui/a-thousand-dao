RAW_INPUT: P0=0 P1=18 P2=21 P3=13
ROOT_CAUSES: P0=0 P1=10 P2=13 P3=10 FALSE_POSITIVES=3 DUPLICATES_MERGED=16

# Round 6 Consolidated Root-Cause Audit — Lane `RC6_06` (Edge, Desktop & Tooling)

- **Lane Scope:** `v2/edge/**` (`sim-cli`, `sim-wasm`, `napi-sim`, `napi-steam`), `v2/apps/desktop/**` (`src/main/**`, `src/preload/**`, `scripts/**`, `package.json`, `electron-builder.yml`, `tsconfig.json`), and `v2/tools/**`.
- **Cross-Boundary Routing Rule:** Web-owned files (`v2/apps/web/src/client/{electron_client.ts,port_protocol.ts,port_protocol_helpers.ts}`, `v2/apps/web/src/ui/overlays/{game_menu_storage.ts,GameMenuOverlay.tsx}`, `use_world_session.ts`, `shared_session.ts`) are verified live and routed to `## Cross-Crate Handoffs` for **`RC6_08`**. `@ttd/bridge-types` build output (`v2/packages/bridge-types/dist/generated/*.d.ts`) is routed to **`RC6_01`**. `SaveMeta` / `soak_runner` / `sim-data` schemas are coordinated with **`RC6_05`** and **`RC6_02`**.
- **Ownership Breakdown (Exact Conservation Check):**
  - **Lane `RC6_06`-Owned (`RC606-*`):** `27` root causes (`P0=0, P1=7, P2=13, P3=7`)
  - **Cross-Crate Handoffs (`XCR-*`):** `6` root causes (`P0=0, P1=3, P2=0, P3=3` — `5` → `RC6_08`, `1` → `RC6_01`)
  - **Conservation Check:** `33 ROOT_CAUSES (27 RC606 + 6 XCR) + 3 FALSE_POSITIVES + 16 DUPLICATES_MERGED = 52 RAW_INPUT (0 + 18 + 21 + 13)` — `0` dropped, `0` double-counted.
- **Inputs Interrogated (7 Round-6 reports, 52 in-scope raw findings):**
  - **Primary (all findings included):** `R6_N14.md` (`12`: `0/4/7/1`), `R6_H14.md` (`30`: `0/8/12/10`)
  - **Cross-cutting edge/desktop/tool/boundary slices:** `R6_X04.md` (`4`: `0/4/0/0` — `P1-01, P1-02, P1-03, P1-13`), `R6_N17.md` (`2`: `0/1/1/0` — `P1-02, P2-06`), `R6_H17.md` (`3`: `0/1/1/1` — `F-02, F-14, F-27`), `R6_N06.md` (`0` direct edge/desktop/tool findings; all 10 live in `sim-state`/`sim-session` → `RC6_03`/`RC6_05`), `R6_N01.md` (`1`: `0/0/0/1` — `R6-N01-15`)
  - *Filtered purely Web-WASM items (not double-counted in `RAW_INPUT`, owned solely by `RC6_08`):* `R6_N17:P1-07` / `R6_H17:F-13` (`wasm_worker.ts` `handleStep` vs already-correct `sim-control.js`), `R6_N17:P3-04` (`wasm_worker_helpers.ts` vs already-correct `sim-protocol.js`).
- **Verification Mode:** Strictly READ-ONLY against live `v2/**`, installed `v2/node_modules/.pnpm/node_modules/@electron/fuses/dist/index.js`, and `production/plans/v2-arch/ARCHITECTURE-BLUEPRINT.md`. Zero `cargo`/`npm`/`pnpm`/`git` commands executed.

---

## 1. Regression vs. Pre-Existing Split (Per Severity)

Baseline: `HEAD` (`7e97463e8`, Wave 8 checkpoint) vs. live Post-Wave-12 working tree.

| Severity | Total Root Causes | Total `[REGRESSION]` | Total `[PRE-EXISTING]` | `RC6_06`-Owned `[REG / PRE]` | Cross-Crate `XCR` `[REG / PRE]` |
|---|---:|---:|---:|---:|---:|
| **P0** | `0` | `0` | `0` | `0 / 0` | `0 / 0` |
| **P1** | `10` | `7` | `3` | `4 / 3` (`7`) | `3 / 0` (`3`) |
| **P2** | `13` | `6` | `7` | `6 / 7` (`13`) | `0 / 0` (`0`) |
| **P3** | `10` | `1` | `9` | `1 / 6` (`7`) | `0 / 3` (`3`) |
| **Total** | **`33`** | **`14`** | **`19`** | **`11 / 16` (`27`)** | **`3 / 3` (`6`)** |

---

## 2. Executive Summary & Top Blockers

All five Round-5 P0 blockers (`run_rust_mutation_gate.py`, `export_godot_save_to_json.gd`, unpackaged `../` depth, stale packaged builds, and coalesced `restarted: true` deadlock) were fixed in Wave 12 — **zero P0 blockers remain in Lane `RC6_06`**.

However, **7 Lane-owned P1 root causes** (`4` post-Wave-8 regressions, `3` pre-existing) and **3 Web-routed P1 desktop-boundary regressions** (`XCR-P1-01..03` → `RC6_08`) remain:

1. **`RC606-P1-01` `[REGRESSION]`:** `v2/tools/compare_gates.py:106` uses `packed_dir.resolve().parents[2]` (`v2/apps` instead of `v2/`), permanently disabling v2 source-tree staleness checks (`_max_source_mtime()` always returns `0.0`).
2. **`RC606-P1-02` `[REGRESSION]`:** `sim-control.js:211-217` calls `process.exit(0)` immediately after `flushAutosaveIfDirty()`, killing `writeAtomicFile()`'s deferred Windows `setTimeout(15/45/100 ms)` rename retries — silently dropping shutdown `autosave.ttd2` updates and leaking `.tmp` files into Steam Auto-Cloud `userData/saves/`.
3. **`RC606-P1-03` `[PRE-EXISTING]`:** `napi-steam/src/lib.rs:251-285` returns an empty `disabled_report()` without scanning `saves_dir` when Steam's 3-panic circuit breaker trips (`state.disabled`) or `remote_storage()` panics — skipping `index.ts:478-485` pre-exit quarantine while out-of-process Steam Auto-Cloud still uploads corrupt `.ttd2` files.
4. **`RC606-P1-04` `[REGRESSION]`:** Manual Desktop save slots display `Y0` after app restart because `SaveMeta` (`sim-session/src/save.rs:38-47`) lacks `year` and `save-slots.ts:16` `YEAR_LABEL_RE` (`/\bYear\s+(-?\d+)\b/i`) only matches `autosave.ttd2` labels.
5. **`RC606-P1-05` `[REGRESSION]`:** `save-slots.ts:9,35-55,210-285` permits all 22 Win32 DOS reserved stems (`CON`..`LPT9`), overwrites valid saves/backups with unverified corrupt base64/`TTD2` buffers (no `format`/`metaLen`/`rawLen`/JSON/LZ4/SHA-256 checks), skips `Number.isFinite`, and omits `try/catch` around `fs.readdirSync`.
6. **`RC606-P1-06` `[PRE-EXISTING]`:** `cancelActiveRun()` (`sim-process.js:144-160`) synchronously encodes a full `TTD2` snapshot and performs two blocking `fsyncSync` atomic writes *before* posting the `cancel` ack, blowing Blueprint §3.2's `<= 10–20 ms` cancel latency target.
7. **`RC606-P1-07` `[PRE-EXISTING]`:** `oracle_diff.py:299-325` `evaluate_soak_bounds()` skips missing keys (`{}` passes all 35 soak checks) and conflates `bool` with `int` (`False == 0`, `True <= 1` pass).
8. **`XCR-P1-01..03` `[REGRESSION]` (→ `RC6_08`):** `electron_client.ts` double-binds claimed/closed `restarted: true` ports, drops coalesced `SimReconnectInfo`, leaves RPCs hanging on `onSimCrashed`; `game_menu_storage.ts` silently falls through to stale OPFS/`localStorage` and masks Desktop delete failures.

---

## 3. Lane `RC6_06`-Owned Root Causes (`v2/edge/**`, `v2/apps/desktop/**`, `v2/tools/**`)

### P1 — High Severity (7: 4 `[REGRESSION]`, 3 `[PRE-EXISTING]`)

#### `RC606-P1-01` `[REGRESSION]` — `compare_gates.py` off-by-one `parents[2]` permanently disables v2 source-tree staleness check
- **Merged Raw Inputs (1):** `R6_N14:F1`
- **Locations:** `v2/tools/compare_gates.py:80-95,106,127-132` (caller: `v2/tools/compare_v1_v2.py:41,516`)
- **Verified Root Cause:**
  `compare_v1_v2.py:41` sets `DESKTOP_PACKED_DIR = V2_ROOT / "apps" / "desktop" / "dist" / "packed"`. `compare_gates.py:106` computes `v2_root = packed_dir.resolve().parents[2]`, which resolves to `v2/apps` (`parents[0]=dist`, `parents[1]=desktop`, `parents[2]=apps`, **`parents[3]=v2`**). `_max_source_mtime(v2_root)` checks `v2_root / "apps/desktop/src"`, `v2_root / "apps/web/src"`, `v2_root / "crates"`, `v2_root / "edge"` — none exist under `v2/apps`, so it unconditionally returns `0.0` and lines `129-132` are dead code. Contrast `verify_packaged_release.mjs:558`, which correctly uses `path.resolve(desktopRoot, "../..")` (`v2/`).
- **Concrete Fix Spec:**
  Resolve `v2_root = packed_dir.resolve().parents[3] if len(packed_dir.resolve().parents) >= 4 else None` (or anchor directly via `pathlib.Path(__file__).resolve().parents[1]`), and append a failure reason whenever `v2_root is None`, `not (v2_root / "Cargo.toml").is_file()`, or `max_src_mtime <= 0.0`. (Pair with `RC606-P3-06` to add `packages/bridge-types/src`, `apps/desktop/scripts`, and `assets/data`.)

#### `RC606-P1-02` `[REGRESSION]` — Clean-shutdown `process.exit(0)` kills deferred Windows rename retries, dropping `autosave.ttd2` and leaking `.tmp` files into `userData/saves/`
- **Merged Raw Inputs (3):** `R6_N14:F2`, `R6_H14:P1-5`, `R6_X04:P1-02` *(note: `R6_X04` cited stale lines `245-251`; live shutdown handler is `sim-control.js:211-217`)*
- **Locations:** `v2/apps/desktop/src/main/sim-control.js:211-217`, `v2/apps/desktop/src/main/sim-persistence.js:56-98,120-154`, `v2/apps/desktop/src/main/sim-process.js:128-141,452-456`
- **Verified Root Cause:**
  On clean quit, `index.ts:510-531` sends `{ type: "shutdown" }` to `sim-process.js` with a `1,500 ms` grace timeout. `sim-control.js:211-217` calls `ctx.flushAutosaveIfDirty()` and synchronously executes `process.exit(0)`. Inside `writeAtomicFile()` (`sim-persistence.js:77-98`), any transient Windows lock (`EPERM`/`EBUSY`/`EACCES` from AV/indexer/Steam Cloud) schedules `scheduleRenameRetry()` via `setTimeout(15/45/100 ms)` and returns without throwing. Consequently:
  1. `saveRecoverySnapshot()` returns `true` and `sim-process.js:140` clears `worldDirtySinceAutosave = false` before rename succeeds (and never restores `true` if all 3 retries fail).
  2. `process.exit(0)` kills the timer immediately, losing the shutdown `autosave.ttd2` update and leaving an orphan `autosave.ttd2.<pid>.<ts>.<seq>.tmp` inside `userData/saves/` (the Steam Auto-Cloud folder).
  3. During live play, `scheduleRenameRetry()` lacks a per-`targetPath` monotonic generation guard, so an older delayed retry can overwrite a newer snapshot that already renamed cleanly.
- **Concrete Fix Spec:**
  1. Track a per-`targetPath` monotonic generation map (`latestGenByTarget`) and active pending retry `Promise`/`Timer` registry in `sim-persistence.js`. Newer writes supersede older pending timers (clearing them and unlinking stale `.tmp` files); final retry failure invokes `onFailed(targetPath, err)` so `sim-process.js` restores `worldDirtySinceAutosave = true`.
  2. Clear `worldDirtySinceAutosave = false` only when the `autosave.ttd2` rename succeeds (inside `onSaved`).
  3. Export `flushPendingAtomicWrites(maxWaitMs)` from `sim-persistence.js` and make the `msg.type === "shutdown"` branch in `sim-control.js:211-217` `async`, awaiting `flushPendingAtomicWrites(1000)` (inside main's `1,500 ms` grace window; retries sum to `160 ms`) before calling `process.exit(0)`.

#### `RC606-P1-03` `[PRE-EXISTING]` — `steam_cloud_verify_and_sync()` skips local `.ttd2` verification and pre-exit quarantine whenever Steam's circuit breaker is tripped or `remote_storage()` panics
- **Merged Raw Inputs (1):** `R6_N14:F3`
- **Locations:** `v2/edge/napi-steam/src/lib.rs:251-285`, `v2/edge/napi-steam/src/cloud_sync.rs:560-571`, `v2/apps/desktop/src/main/index.ts:473-496`
- **Verified Root Cause:**
  Blueprint §3.3 requires verifying `.ttd2` SHA-256 hashes before exit to prevent blank/corrupt Proton/Steam Auto-Cloud uploads; Steam Auto-Cloud runs out-of-process in the Steam client after app exit even if in-process `steamworks::Client` was disabled after 3 callback panics. In `napi-steam/src/lib.rs:251-285`, when `state.disabled == true` (`L253`) or `c.remote_storage()` panics (`L274`), `status` is `Err(reason)` and `L283` returns `cloud_sync::disabled_report(&saves_dir, reason)` (`verified_count: 0, rejected_count: 0, entries: Vec::new()`) without calling `cloud_sync::verify_saves_dir()` (pure Rust FS + SHA-256, zero Steamworks FFI). In `index.ts:478-485`, `quarantineRejectedSaves()` runs only when `lastCloudReport.rejectedCount > 0` and iterates `report.entries` — both empty in `disabled_report()`.
- **Concrete Fix Spec:**
  In `v2/edge/napi-steam/src/lib.rs:251-285`, always execute `let mut report = cloud_sync::verify_saves_dir(&saves_dir, offline, cloud_enabled);` even on `Err(disabled_reason)` (`offline = true, cloud_enabled = false`). Keep all scanned `entries`, `verified_count`, `rejected_count`, and `manifest_sha256`; set `report.ok = false` on `Err(disabled_reason)` and preserve file-rejection `reason` (or append `disabled_reason`), ensuring `index.ts:478-485` always quarantines every `rejected_blank` save before exit.

#### `RC606-P1-04` `[REGRESSION]` — Manual Desktop save slots lose cultivation `year` (display `Y0`) on app restart
- **Merged Raw Inputs (3):** `R6_H14:P1-3` (P1), `R6_X04:P1-03` (P1), `R6_N14:F5` (P2)
- **Locations:** `v2/apps/desktop/src/main/save-slots.ts:16,174-187`, `v2/edge/sim-cli/src/main.rs:449-454` (cross-crate contract with `RC6_05`: `v2/crates/sim-session/src/{save.rs:38-47,lifecycle.rs:130-140,host_io.rs:140-147}`, `RC6_08`: `GameMenuOverlay.tsx:153`)
- **Verified Root Cause:**
  Wave 12 removed `.meta.json` sidecars in `save-slots.ts` to obey Blueprint §2.6 (header-only slot cards), so `writeSaveSlot()` (`save-slots.ts:254-285`) writes only `.ttd2` bytes. However, `SaveMeta` (`save.rs:38-47`) serializes only `{ schema_version, season, seed, label }` with **no `year` field**. `GameMenuOverlay.tsx:153` sends `label = rawLabel || slotId` (e.g. `"slot_1"` or custom EN/VI/ZH text), and `lifecycle.rs:131`'s empty-label fallback is `"{clean_slot}: Y{year} S{season}"`. On restart, `readTtd2EmbeddedMeta()` (`save-slots.ts:174-184`) finds `rec["year"] === undefined` and runs `YEAR_LABEL_RE = /\bYear\s+(-?\d+)\b/i` (`L16`), which matches ONLY `autosave.ttd2` (`"Year X Season Y"` from `host_io.rs:144`) — returning `year: 0` for 100% of manual Desktop saves.
- **Concrete Fix Spec:**
  1. *(Coordinated with `RC6_05`)* Add `#[serde(default)] pub year: i32` to `SaveMeta` in `v2/crates/sim-session/src/save.rs:38-47` and populate `year: host.year` in `lifecycle.rs:135` and `host_io.rs:141`.
  2. *(`RC6_06`)* Populate `year` in `v2/edge/sim-cli/src/main.rs:449-454`; broaden `YEAR_LABEL_RE` in `v2/apps/desktop/src/main/save-slots.ts:16` to `/\b(?:Year\s+|Y)(-?\d+)\b/i` for legacy v1 header compatibility; verify `v2/edge/napi-steam/src/meta_json.rs` accepts optional signed integer `year` (already accepted via `ValKind::Other` when signed, keep compatible with `i32`).

#### `RC606-P1-05` `[REGRESSION]` — `save-slots.ts` accepts unverified/corrupt `TTD2` writes (overwriting valid slots & `.bak`), allows 22 DOS reserved stems, skips `Number.isFinite`, and lacks `try/catch` in `listSaveSlots()`
- **Merged Raw Inputs (3):** `R6_H14:P1-4` (P1), `R6_N14:F7` (P2, Desktop half), `R6_H14:P2-9` (P2)
- **Locations:** `v2/apps/desktop/src/main/save-slots.ts:9,35-55,210-285`
- **Verified Root Cause:**
  1. `writeSaveSlot()` (`L254-285`) decodes base64 via permissive `Buffer.from(base64, "base64")` (silently stripping non-base64 chars) and verifies only length `[46, 64 MiB]` + `"TTD2"` magic (`L272-278`). A corrupt 46-byte `"TTD2" + 42*\0` payload overwrites a healthy manual save inside `userData/saves/`, and the next write copies the corrupted file over `.bak`. `readSaveSlot()` (`L233-252`) similarly returns arbitrary `46..64 MiB` blobs without checking magic/header.
  2. `SLOT_ID_RE = /^[A-Za-z0-9_-]{1,64}$/` (`L9,35-37`) permits all 22 Win32 DOS reserved stems (`CON`, `PRN`, `AUX`, `NUL`, `COM1`–`COM9`, `LPT1`–`LPT9`), violating Blueprint §2.1 `TextNorm` rules.
  3. `isValidSlotMeta()` (`L39-55`) omits `Number.isFinite(...)` checks on `year`, `season`, `byte_len`, `schema_version`.
  4. `listSaveSlots()` (`L210-227`) invokes `fs.readdirSync(savesDir, { withFileTypes: true })` outside `try/catch`, throwing unhandled IPC errors if `savesDir` is a non-directory or unreadable.
- **Concrete Fix Spec:**
  1. Add case-insensitive `DOS_RESERVED_STEMS` (`CON`, `PRN`, `AUX`, `NUL`, `COM1`..`COM9`, `LPT1`..`LPT9`) rejection inside `isValidSlotId()`.
  2. Require `Number.isFinite(...)` (and non-negative bounds for `season`/`byte_len`/`schema_version`) in `isValidSlotMeta()`.
  3. Add a shared `validateTtd2ArchiveBuffer(raw: Buffer)` helper (using `node:crypto`) verifying: strict base64 regex (`/^[A-Za-z0-9+/]+={0,2}$/` with `length % 4 === 0`), `format === 1`, `2 <= metaLen <= 4 MiB`, `1 <= rawLen <= 256 MiB`, `46 + metaLen < raw.length`, valid UTF-8 meta JSON (`schema_version`, `season`, `seed`, `label`), LZ4 Frame magic `[0x04, 0x22, 0x4D, 0x18]` at `raw[46 + metaLen..50 + metaLen]`, and `SHA-256(body).equals(raw.subarray(14, 46))`. Enforce it in `writeSaveSlot()`, check magic/header in `readSaveSlot()`, and skip overwriting `.bak` if existing `targetPath` fails validation.
  4. Wrap `fs.readdirSync` in `listSaveSlots()` in `try/catch` returning `[]`.

#### `RC606-P1-06` `[PRE-EXISTING]` — `cancelActiveRun()` performs two synchronous `fsyncSync` `TTD2` writes before replying `cancel`
- **Merged Raw Inputs (1):** `R6_H14:P1-6`
- **Locations:** `v2/apps/desktop/src/main/sim-process.js:144-160,360-377`, `v2/apps/desktop/src/main/sim-persistence.js:120-154`
- **Verified Root Cause:**
  When `req.op === "cancel"` (`sim-process.js:360-377`) cancels a multi-step run with `run.completed > 0 && worldDirtySinceAutosave`, `cancelActiveRun()` (`L155-158`) synchronously executes `writeCrashRecoverySnapshot({ alsoWriteAutosave: true })` **before** posting `{ op: "step", cancelled: true }` and `{ op: "cancel", elapsedMs }`. That runs `sim.post(save_snapshot)` (MessagePack + LZ4 + base64 + JSON), parses JSON, decodes base64, and performs **two** synchronous `openSync` + `writeSync` + `fsyncSync` + `copyFileSync` + `renameSync` sequences (`crash-recovery.ttd2` and `autosave.ttd2`), violating Blueprint §3.2's `<= 10–20 ms` cancel latency target on Y200/Y1400 saves.
- **Concrete Fix Spec:**
  In `cancelActiveRun()`, mark `run.cancelled = true`, clear `run.timer`, and immediately post the `{ op: "step", cancelled: true }` frame (so `req.op === "cancel"` replies in `< 5 ms`). Schedule a coalesced deferred `setTimeout(..., 0)` recovery/autosave snapshot after the ack (cancelled if another step/world-replace starts first, and flushed synchronously/awaited during `shutdown` via `RC606-P1-02`).

#### `RC606-P1-07` `[PRE-EXISTING]` — `oracle_diff.py` `evaluate_soak_bounds()` silently skips missing metrics and conflates `bool` with `int`
- **Merged Raw Inputs (1):** `R6_H14:P1-7`
- **Locations:** `v2/tools/oracle_diff.py:299-325` *(write-locked in `v2_check.py:76` — requires explicit `ALLOW_LOCK_EDIT=1`)*
- **Verified Root Cause:**
  Line `307` (`if key not in metrics: continue`) skips any absent metric with zero violations, so an empty `{}` object passes all 35 `SOAK_CHECK_BOUNDS`. Lines `313-319` compare `val` without rejecting `isinstance(val, bool)` (`False == 0` passes all `== 0` checks; `True <= 1` passes `<= 1` checks), non-`(int, float)` types, or non-finite floats (`math.isnan`/`math.isinf`).
- **Concrete Fix Spec:**
  Under explicit `ALLOW_LOCK_EDIT=1` approval, record a `missing_soak_metric` violation for every key in `SOAK_CHECK_BOUNDS` absent from `metrics` (unless an explicit `allow_partial: bool = False` opt-in is passed), and record an `invalid_soak_metric_type` violation whenever `isinstance(val, bool) or not isinstance(val, (int, float)) or not math.isfinite(float(val))` before evaluating bounds.

---

### P2 — Medium Severity (13: 6 `[REGRESSION]`, 7 `[PRE-EXISTING]`)

#### `RC606-P2-01` `[REGRESSION]` — Steam Cloud `TTD2` validator (`meta_json.rs` & `cloud_sync.rs`) accepts unloadable metadata (`missing/invalid label`, `> u32::MAX`, duplicates) and non-LZ4 bodies
- **Merged Raw Inputs (2):** `R6_N14:F6`, `R6_H14:P2-4`
- **Locations:** `v2/edge/napi-steam/src/meta_json.rs:90-128,185-215`, `v2/edge/napi-steam/src/cloud_sync.rs:337-382,405` (oracle: `v2/crates/sim-session/src/save.rs:38-47,102-115,219-222`)
- **Verified Root Cause:**
  1. `SaveMeta` (`save.rs:38-47`) requires `label: String` (no `#[serde(default)]`) and `u32` bounds on `schema_version`/`season`. `meta_json.rs:204-214` omits `label` entirely, does not bound `ValKind::UInt` to `<= u32::MAX` (nor check `schema_version >= 1`), and allows duplicate keys when the last occurrence matches type.
  2. `cloud_sync.rs:337-382` never checks the first 4 bytes of the compressed body against LZ4 Frame magic `[0x04, 0x22, 0x4D, 0x18]` (`save.rs:102`), so a zero-filled body with matching SHA-256 passes `valid_header: true`.
  3. `cloud_sync.rs:405` returns `ok: true` when `saves_dir.trim().is_empty()` or when `saves_dir` is a dangling symlink (`!dir_path.exists()`). *(Note: an absent non-empty `saves_dir` on clean first run remains a valid no-op per `cloud_verify_missing_dir_is_safe_noop`, and `.bak` files are valid atomic backups; only empty `saves_dir`, dangling symlinks via `fs::symlink_metadata`, and orphaned `*.tmp` files should be flagged.)*
- **Concrete Fix Spec:**
  First split `Sha256` out of `cloud_sync.rs` (currently `777` LOC) into `sha256.rs` (`RC606-P2-04` watchlist). In `meta_json.rs`, require `label: ValKind::Str`, parse `schema_version` (`== 1`) and `season` as `u32`, reject duplicate top-level keys, and continue accepting optional signed `year: i32`. In `cloud_sync.rs`, capture the first 4 bytes of the body stream and assert `[0x04, 0x22, 0x4D, 0x18]` (updating test fixtures in `cloud_sync.rs:621-720` to prepend the LZ4 magic), fail closed on `saves_dir.trim().is_empty()` or dangling symlink, and warn/report stale `*.tmp` files.

#### `RC606-P2-02` `[REGRESSION]` — Stale `crash-recovery.ttd2` (and `.bak`) never cleared on startup, and `.bak` left behind on clean quit
- **Merged Raw Inputs (2):** `R6_N14:F8` (P2), `R6_H14:P3-1` (P3)
- **Locations:** `v2/apps/desktop/src/main/index.ts:78-80,465-472,590`
- **Verified Root Cause:**
  `index.ts:465-472` removes `crash-recovery.ttd2` only in `finishQuit()` and never removes `crash-recovery.ttd2.bak`. On an unclean prior exit (OS kill, power loss, main crash), `crash-recovery.ttd2` persists into the next app launch (`index.ts:590` calls `spawnSimProcess()` without clearing it). If `sim-process.js` crashes early in the new session before overwriting it (e.g. on Title screen), `sim-control.js:54-75` loads the prior session's world and falsely reports `worldRestored: true`.
- **Concrete Fix Spec:**
  Add `cleanupCrashRecoveryFiles()` deleting both `resolveCrashRecoveryPath()` and `${resolveCrashRecoveryPath()}.bak` (`fs.rmSync(..., { force: true })`), and call it both in `app.whenReady()` before `spawnSimProcess()` (`L590`) and inside `finishQuit()` (`L466`). Cross-session recovery stays on `userData/saves/autosave.ttd2`.

#### `RC606-P2-03` `[REGRESSION]` — Wire command classification tables omit `possess_npc`, `choose_tribulation_reward`, and `abode_op` (`formation_build`)
- **Merged Raw Inputs (2):** `R6_N14:F9` (P2), `R6_N17:P2-06` (P2; web `use_world_session.ts` queue race half noted under `RC6_08`)
- **Locations:** `v2/apps/desktop/src/main/sim-protocol.js:13-30`, `v2/apps/desktop/src/main/sim-process.js:260-275,320-335` (paired with `RC6_08` `v2/apps/web/src/client/port_protocol_helpers.ts:16-26`; oracles: `sim-session/src/lifecycle.rs:353-418`, `host_commands.rs:146-168,276-318`)
- **Verified Root Cause:**
  1. `Command::PossessNpc` (`lifecycle.rs:353-418`) switches active player (`Holder::Player`), clears all pending modals, and flips `observer_mode = false`, yet is absent from `WORLD_REPLACE_COMMANDS` in both `sim-protocol.js:13-23` and `port_protocol_helpers.ts:16-26`. Issuing `possess_npc` during a multi-step observer run fails with `busy`, skips writing a crash-recovery/autosave snapshot, and skips web `resetWorldCaches()`.
  2. `Command::ChooseTribulationReward` (`host_commands.rs:276-318`) and `Command::AbodeOp { op: "formation_build", .. }` (`host_commands.rs:146-168`) both advance 1 idle season via `step_with_observer()` and return `Reply::ActionAck` (without `year`/`season`), yet both are omitted from `SEASON_ADVANCE_COMMANDS` (`sim-protocol.js:24-29`), under-counting `seasonsSinceRecoverySave`.
- **Concrete Fix Spec:**
  Add `"possess_npc"` to `WORLD_REPLACE_COMMANDS` in `sim-protocol.js` (and coordinate `port_protocol_helpers.ts` with `RC6_08` — or export the canonical list from `@ttd/bridge-types`). Add `"choose_tribulation_reward"` to `SEASON_ADVANCE_COMMANDS` in `sim-protocol.js`, detect `cmdKind === "abode_op"` with `op === "formation_build"` (or track `action === "abode_op"` / `nextAbs > prevAbs`) in `sim-process.js` so `seasonsSinceRecoverySave` increments accurately.

#### `RC606-P2-04` `[REGRESSION]` — Desktop verification scripts exceed `<= 600` TS/JS LOC cap (`707` & `696` LOC) and `v2_check.py` `gate_sizes()` skips `.mjs`/`.cjs`
- **Merged Raw Inputs (2):** `R6_N14:F10`, `R6_H14:P2-1` *(plus LOC headroom portion of `R6_H14:P3-10`)*
- **Locations:** `v2/apps/desktop/scripts/measure_desktop_rss.mjs` (`707` LOC), `v2/apps/desktop/scripts/verify_packaged_release.mjs` (`696` LOC), `v2/tools/v2_check.py:47-48,66-67,181-210` *(write-locked: requires `ALLOW_LOCK_EDIT=1`)*
- **Verified Root Cause:**
  `measure_desktop_rss.mjs` grew from `643` (`HEAD`) to `707` LOC; `verify_packaged_release.mjs` grew from `519` (`HEAD`) to `696` LOC. `v2_check.py:66-67,189` restricts `gate_sizes()` to `SIZE_EXTS = {".rs", ".ts", ".tsx", ".css"}` + `v2/apps/desktop/src/*.js` against `800/1200`, skipping `.mjs`/`.cjs` completely and ignoring active tight caps (`<= 780` Rust / `<= 600` TS/JS/MJS). Additionally, `cloud_sync.rs` (`777` total) and `index.ts` (`593`) have critical headroom (`3` and `7` lines).
- **Concrete Fix Spec:**
  1. Split modal-resolution and season-stepping loops out of `measure_desktop_rss.mjs` into `v2/apps/desktop/scripts/rss-flow-helpers.mjs` (both `<= 520` LOC).
  2. Split RSS freshness/schema validation out of `verify_packaged_release.mjs` into `v2/apps/desktop/scripts/release-rss-check.mjs` (both `<= 520` LOC).
  3. Under `ALLOW_LOCK_EDIT=1`, include `.mjs`/`.cjs` under `v2/apps/` in `v2_check.py` `gate_sizes()` and align warnings/caps with the active `<= 780` Rust / `<= 600` TS/JS/MJS standard (plus advisory warnings on oversized `v2/tools/*.{py,gd}`).

#### `RC606-P2-05` `[REGRESSION]` — `compare_preview.py --electron` leaves Electron `stdout` undrained and races CDP `BrowserWindow` target creation
- **Merged Raw Inputs (1):** `R6_N14:F11`
- **Locations:** `v2/tools/compare_preview.py:333-380,488-509`
- **Verified Root Cause:**
  `_capture_v2_electron()` (`L349-364`) spawns Electron with `stdout=subprocess.PIPE, stderr=subprocess.PIPE`, drains only `proc.stderr`, and never reads `proc.stdout` (Windows pipe-buffer hang risk). Once `DevTools listening on ws://...` prints on stderr, `_build_capture_mjs` runs `connectOverCDP(ws_url)` and immediately executes `const page = context.pages()[0] ?? await context.newPage();` with `goto_js = ""`. If Electron's `BrowserWindow` hasn't registered yet, Playwright creates a blank `about:blank` page and times out 45 s waiting for `[data-testid="stat-transport"]`.
- **Concrete Fix Spec:**
  Pass `stdout=subprocess.DEVNULL` (or drain `proc.stdout` on a daemon thread), poll `http://127.0.0.1:<port>/json/list` until a `type === "page"` target matching `app://local/` exists (mirroring `measure_desktop_rss.mjs:180-195`), and select the `app://local/` page from `context.pages()` instead of calling `context.newPage()`.

#### `RC606-P2-06` `[PRE-EXISTING]` — Five `v2/tools/*.py` scripts omit `newline="\n"` across 12 `write_text()` calls, emitting CRLF on Windows
- **Merged Raw Inputs (1):** `R6_H14:P2-2`
- **Locations (all 12 verified live):**
  - `v2/tools/audit_vfx_outside_recipes.py:390`
  - `v2/tools/compare_gates.py:488` *(also missing trailing `\n`)*
  - `v2/tools/compare_preview.py:51,176,370,372,455,458`
  - `v2/tools/compare_v1_v2.py:489,510,631`
  - `v2/tools/export_soak_envelope.py:351`
- **Verified Root Cause:**
  Python's `Path.write_text(..., encoding="utf-8")` translates `\n` to `\r\n` on Windows unless `newline="\n"` is passed, violating `.gitattributes` `v2/** text eol=lf` and diverging from the 6 other `v2/tools/*.py` writers that already specify `newline="\n"`.
- **Concrete Fix Spec:**
  Add `newline="\n"` to all 12 `write_text()` calls above (and append `"\n"` in `compare_gates.py:488`).

#### `RC606-P2-07` `[PRE-EXISTING]` — Function-wide `#[allow(clippy::disallowed_types, clippy::disallowed_methods)]` masks unrelated lints in `sim-cli` and `v2_check.py` skips `STD_HASH_TYPE_RE` in `v2/edge/`
- **Merged Raw Inputs (1):** `R6_H14:P2-3` *(partial sub-claim corrected: `rate_cast_cmd.rs:24` & `fight_batch_cmd.rs:32` DO use disallowed type `std::time::Instant` per `v2/clippy.toml:8`; only `read_optional_json` at `soak_cmd.rs:260` has an unused `disallowed_types`)*
- **Locations:** `v2/edge/sim-cli/src/{soak_cmd.rs:36,239,260,273,main.rs:362,400,rate_cast_cmd.rs:12,fight_batch_cmd.rs:10}`, `v2/tools/v2_check.py:85-97,249,262`
- **Verified Root Cause:**
  All 10 `#[allow]` attributes are allowlisted in `APPROVED_CLIPPY_ALLOWS` (zero unapproved), but 4 span entire 58–202 LOC functions (`run_soak_cmd`, `run_import_save`, `run_rate_cast_cmd`, `run_fight_batch_cmd`), silently suppressing accidental `HashMap`/`HashSet`/`RefCell`/`f64::powf`/`sort_unstable` inside those bodies. `soak_cmd.rs:260` (`read_optional_json`) suppresses `disallowed_types` despite using zero disallowed types. Meanwhile `v2_check.py:249` applies `STD_HASH_TYPE_RE` only to `v2/crates/`, skipping `v2/edge/`.
- **Concrete Fix Spec:**
  Narrow every `#[allow]` in `sim-cli` to the exact helper/statement calling `std::fs`, `Instant`, `SystemTime`, or `std::thread`; drop `disallowed_types` on `read_optional_json`; extend `STD_HASH_TYPE_RE` in `v2_check.py:249` to `in_crates or in_edge` (under `ALLOW_LOCK_EDIT=1`).

#### `RC606-P2-08` `[PRE-EXISTING]` — `TTD_USER_DATA_DIR` redirects `userData` and `saves/` unconditionally in packaged retail builds
- **Merged Raw Inputs (1):** `R6_H14:P2-5`
- **Locations:** `v2/apps/desktop/src/main/index.ts:62-64`
- **Verified Root Cause:**
  Unlike `TTD_DEV_SERVER_URL` (`security.ts:19`), `TTD_Y200_FIXTURE` (`app-protocol.ts:51`), and `--smoke-exit` (`index.ts:36-40`), `TTD_USER_DATA_DIR` has no `!app.isPackaged || process.env["TTD_ALLOW_PACKAGED_SMOKE"] === "1"` guard. Any ambient environment variable silently redirects retail saves, crash recovery, and Steam Auto-Cloud verification.
- **Concrete Fix Spec:**
  Gate `index.ts:62-64` on `if (!app.isPackaged || process.env["TTD_ALLOW_PACKAGED_SMOKE"] === "1")`. Keep `TTD_ALLOW_PACKAGED_SMOKE=1` in `measure_desktop_rss.mjs:121` and `compare_preview.py:346` so packaged test harnesses continue working.

#### `RC606-P2-09` `[PRE-EXISTING]` — Packaged retail launch skips `steamRestartAppIfNecessary()` when `TTD_STEAM_APP_ID` is unset
- **Merged Raw Inputs (1):** `R6_H14:P2-6`
- **Locations:** `v2/apps/desktop/src/main/index.ts:29-34,58`, `v2/apps/desktop/src/main/steam-controller.ts:234-252`
- **Verified Root Cause:**
  `STEAM_APP_ID` defaults to `0` unless `TTD_STEAM_APP_ID` is in the environment. When `appId === 0`, `steam-controller.ts:234` skips `steamRestartAppIfNecessary(appId)` and calls `steamInit(undefined)` (`Client::init()`, which requires banned `steam_appid.txt` or Steam-injected env), bypassing Blueprint §3.3's retail startup contract (`restart_app_if_necessary(APP_ID)` → `Client::init_app`).
- **Concrete Fix Spec:**
  Resolve the retail Steam App ID from a packaged build-time config field (e.g. `package.json` `ttdSteamAppId`, defaulting to `0` only in local unpackaged / `IS_SMOKE_EXIT_MODE` / pre-assignment builds; disallow `TTD_STEAM_APP_ID` override in packaged retail when a non-zero retail ID is embedded).

#### `RC606-P2-10` `[REGRESSION]` — `sim-control.js` emits `sim-ready` and attaches `port` (or falls through on `import-y200`) after `SimAddon` poisoning
- **Merged Raw Inputs (1):** `R6_H14:P2-7`
- **Locations:** `v2/apps/desktop/src/main/sim-control.js:40-49,64-100,132-177`
- **Verified Root Cause:**
  When `loadGameDataDir()` (`L40`) or `loadTtd2Bytes()` (`L60,134`) returns a poisoned `sim_fault`, `maybeRestartIfPoisoned()` schedules `process.exit(70)` in 25 ms (`sim-process.js:120-125`). However, `init-port` still emits `sim-ready` with `addonLoaded: true` (`L76-85`, releasing `pendingRestartDelivery`) and calls `ctx.attachPort(event.ports[0])` (`L100`) — handing main a doomed port — and `import-y200` (`L168-174`) still invokes `sim.importGodotJsonBytes(...)` on the poisoned `SimAddon`.
- **Concrete Fix Spec:**
  Import `isPoisonedFault` from `./sim-persistence.js` in `sim-control.js`; return immediately on poisoned faults inside `init-port` (closing `event.ports[0]` without emitting `sim-ready`) and inside `import-y200` (replying `{ ok: false, error: ... }` without falling through to `importGodotJsonBytes`) so main restarts cleanly on exit code `70`.

#### `RC606-P2-11` `[PRE-EXISTING]` — Base64 IPC for manual save slots amplifies transient memory ~4× per save
- **Merged Raw Inputs (1):** `R6_H14:P2-8`
- **Locations:** `v2/apps/desktop/src/main/ipc-handlers.ts:100-115`, `v2/apps/desktop/src/main/save-slots.ts:254-275`, `v2/apps/desktop/src/preload/index.ts:144-150` (paired with `RC6_08` `game_menu_storage.ts:185-205`)
- **Verified Root Cause:**
  Manual saves up to `64 MiB` become ~`85 MiB` base64 strings held simultaneously across Rust `encode_base64`, `sim-process.js`, renderer JS, Electron IPC structured clone, and `Buffer.from(base64, "base64")` in main (~`40–50 MiB` spike on Y1400 saves; ~`250–340 MiB` worst case against the `1,400 MiB` desktop RSS ceiling).
- **Concrete Fix Spec:**
  Accept `Uint8Array | Buffer | string` (preferring binary `Uint8Array` over `ttd:save-slot-write`/`ttd:save-slot-read`) or route manual Desktop slot writes directly through `sim-process.js` via a typed control message without base64 round-tripping through the renderer.

#### `RC606-P2-12` `[PRE-EXISTING]` — `sim-cli soak` emits `p99_ms_per_season: null`; `export-schemas` exports only 3 metadata wrapper schemas
- **Merged Raw Inputs (1):** `R6_H14:P2-10`
- **Locations:** `v2/edge/sim-cli/src/soak_cmd.rs:190-191,228-229`, `v2/edge/sim-cli/src/main.rs:362-398` (cross-crate deps: `sim-session/src/soak_runner.rs` `RC6_05`, `sim-data` `RC6_02`)
- **Verified Root Cause:**
  `soak_cmd.rs` emits `"p99_ms_per_season": Value::Null` because `sim_session::soak_runner::run_seed_soak` exposes per-seed totals only (`p99_seed_mean_ms_per_season` is reported instead). `run_export_schemas()` emits only 3 metadata wrapper schemas (`GameData`, `WMetaAnchors`, `ActiveFileSummary`, tagged `scope: "metadata_wrappers_only"`) instead of per-stem schemas for all 88 active JSON files (Blueprint §1.1/§6).
- **Concrete Fix Spec:**
  *(Requires `RC6_05` + `RC6_02` upstream)* Expose per-season tick durations from `run_seed_soak` to compute true `p99_ms_per_season` in `soak_cmd.rs`; derive `schemars::JsonSchema` on typed per-stem `sim-data` structs and export all 88 stem schemas in `run_export_schemas()`.

#### `RC606-P2-13` `[PRE-EXISTING]` — `v2_check.py` `gate_banned()` omits Blueprint §3.2/§3.3 static bans and LF enforcement
- **Merged Raw Inputs (1):** `R6_H14:P2-12`
- **Locations:** `v2/tools/v2_check.py:100-120,214-292` *(write-locked: requires `ALLOW_LOCK_EDIT=1`)*
- **Verified Root Cause:**
  `gate_banned()` omits static checks for Blueprint §3.2/§3.3 banned patterns (`navigator.getGamepads`, `@electron/remote`, `electron-updater`, `steam_appid.txt`) and does not detect `\r` (CRLF / bare CR) bytes in tracked `v2/**` text files.
- **Concrete Fix Spec:**
  Under `ALLOW_LOCK_EDIT=1`, add code-scanned checks for `navigator\.getGamepads`, `@electron/remote`, `electron-updater`, and `steam_appid\.txt` (with explicit allowlist for packager/verifier scripts), plus a `0`-CR byte check across `v2/**` source/config files.

---

### P3 — Low Severity / Polish (7: 1 `[REGRESSION]`, 6 `[PRE-EXISTING]`)

#### `RC606-P3-01` `[REGRESSION]` — `verify_packaged_release.mjs` omits `steam_appid.txt` scan inside `app.asar`, and macOS `.app` bundle layout/paths diverge across 6 scripts
- **Merged Raw Inputs (1):** `R6_N14:F12` *(note: `R6_X04:P1-13` claiming `@electron/fuses` breaks on `Contents/MacOS/Electron` is rejected as `FP-01`)*
- **Locations:** `v2/apps/desktop/scripts/{pack-dir.mjs:176-221,314-336,verify_packaged_release.mjs:32-37,220-238,smoke-packaged.mjs:19-21,measure_desktop_rss.mjs:36}`, `v2/tools/{compare_gates.py:64-73,compare_preview.py:338-340}`
- **Verified Root Cause:**
  1. `verify_packaged_release.mjs:223-238` scans `asar.listPackage(appAsarPath)` only for `electron-updater`, omitting `steam_appid.txt` inside `app.asar` (unlike `pack-dir.mjs:324-326`), so an `electron-builder`-packed `app.asar` containing `steam_appid.txt` would pass verification.
  2. On macOS (`darwin`), `pack-dir.mjs:179-195` skips `default_app.asar` only under top-level `resources/`, NOT inside `Electron.app/Contents/Resources/default_app.asar`, causing `pack-dir.mjs:336` to fail on macOS; `pack-dir.mjs:214-218` keeps binary `Ten Thousand Daos.app/Contents/MacOS/Electron` while recording `manifest.executable = "Ten Thousand Daos"`; `verify_packaged_release.mjs:32-37`, `smoke-packaged.mjs:19-21`, and `compare_preview.py:338-340` look for flat `darwin-unpacked/Ten Thousand Daos` + `darwin-unpacked/resources/app.asar`; `compare_gates.py:65-67` looks for `Contents/MacOS/Ten Thousand Daos`; `measure_desktop_rss.mjs:36` hardcodes `win-unpacked/Ten Thousand Daos.exe`.
- **Concrete Fix Spec:**
  Add `asarSteamAppIdHits` check inside `inspectPackageHygiene()` (`verify_packaged_release.mjs:225`). On `darwin`, filter `default_app.asar` inside `Electron.app/Contents/Resources/` in `pack-dir.mjs` (and pass `destApp` to `applyProductionFuses` for consistency with `afterPack`), and align macOS `.app` bundle/executable/resources path resolution via one shared helper across `pack-dir.mjs`, `verify_packaged_release.mjs`, `smoke-packaged.mjs`, `measure_desktop_rss.mjs`, `compare_preview.py`, and `compare_gates.py`.

#### `RC606-P3-02` `[PRE-EXISTING]` — `rawBytes` fast-path regex scans arbitrary reply prefixes for `year`/`season`; `"crash-recovery-saved"` message unhandled
- **Merged Raw Inputs (1):** `R6_H14:P3-2`
- **Locations:** `v2/apps/desktop/src/main/sim-process.js:136,256-259`, `v2/apps/desktop/src/main/sim-protocol.js:52-53,229-236`, `v2/apps/desktop/src/main/index.ts:171-209`
- **Verified Root Cause:**
  `extractReplyYearSeasonFromPrefix(head)` runs `/"year"\s*:\s*(-?\d+)/` against any non-fault `rawBytes === true` command reply (can match inside string payloads like `pong.nonce`), and `sim-process.js:136` posts `{ type: "crash-recovery-saved" }` which `index.ts:171-209` ignores.
- **Concrete Fix Spec:**
  Gate `extractReplyYearSeasonFromPrefix(head)` on `/"kind"\s*:\s*"(world_summary|hud_summary)"/.test(head)` and either handle or remove the dead `"crash-recovery-saved"` control message.

#### `RC606-P3-03` `[PRE-EXISTING]` — `napi-steam` holds `STEAM_STATE` mutex across FFI calls and conflates `input.init(true) == false` with `offline: true`
- **Merged Raw Inputs (1):** `R6_H14:P3-3`
- **Locations:** `v2/edge/napi-steam/src/lib.rs:220-235,251-285,289-336`, `v2/edge/napi-steam/src/input_actions.rs:104-109`
- **Verified Root Cause:**
  `with_state()` holds the global `Mutex` across `run_callbacks()` and other Steamworks FFI calls (currently deadlock-free because `GameOverlayActivated` only updates `Arc<AtomicBool>`, but a latent re-entrancy hazard). In `input_actions::poll_live()`, `input.init(true) == false` returns `offline_snapshot()` (`offline: true`) even when Steam is online.
- **Concrete Fix Spec:**
  Release `STEAM_STATE` while invoking `run_callbacks()` (guarded by an in-flight flag), and return `SteamInputSnapshot { active: false, offline: false, ... }` when `input.init(true)` fails on a live Steam client.

#### `RC606-P3-04` `[PRE-EXISTING]` — `sim-cli` `is_step_request` 64-byte cap rejects whitespace-padded step lines; Windows `peak_rss_mib()` spawns `powershell`
- **Merged Raw Inputs (1):** `R6_H14:P3-5`
- **Locations:** `v2/edge/sim-cli/src/main.rs:241-252`, `v2/edge/sim-cli/src/soak_cmd.rs:274-319`
- **Verified Root Cause:**
  `is_step_request` returns `false` if `trimmed.len() > 64`, misrouting whitespace-padded `{"kind":"step"}` JSONL lines to `host.post()`. On Windows, `peak_rss_mib()` spawns `powershell.exe` (slow/brittle in restricted shells).
- **Concrete Fix Spec:**
  Remove the 64-byte cutoff in `is_step_request` (keep quick `trimmed.contains("\"step\"") && !trimmed.contains("\"command\"") && !trimmed.contains("\"view\"")` pre-filter before `serde_json::from_str`), and keep/document the Windows RSS fallback cleanly.

#### `RC606-P3-05` `[PRE-EXISTING]` — Minor Electron defense-in-depth hardening omissions (`security.ts`, `preload/index.ts`, `app-protocol.ts`)
- **Merged Raw Inputs (1):** `R6_H14:P3-6`
- **Locations:** `v2/apps/desktop/src/main/security.ts:132-135`, `v2/apps/desktop/src/preload/index.ts:6,13,179-181`, `v2/apps/desktop/src/main/app-protocol.ts:214-219`
- **Verified Root Cause:**
  Prod CSP omits `object-src 'none'; base-uri 'self'; frame-ancestors 'none'`; `preload/index.ts` accepts any loopback port and exposes `reportSpikeResult` in retail (benign because main guards `will-navigate` and `ctx.isSpikeMode`); `app-protocol.ts:214` matches `/fixtures/y200_prestate.json` on both `app://local` and `app://assets`.
- **Concrete Fix Spec:**
  Append `object-src 'none'; base-uri 'self'; frame-ancestors 'none'` to CSP in `security.ts:132-134`, restrict `/fixtures/y200_prestate.json` to `url.hostname === "local"` in `app-protocol.ts:214`, and optionally tighten preload loopback origin / spike bridge exposure.

#### `RC606-P3-06` `[PRE-EXISTING]` — Source freshness scanners omit `packages/bridge-types/src`, `apps/desktop/scripts`, and `assets/data`
- **Merged Raw Inputs (1):** `R6_H14:P3-8` *(sub-claim claiming `TTD_ALLOW_PACKAGED_SMOKE=1` in `measure_desktop_rss.mjs:121` is unused is refuted — it is required once `RC606-P2-08` gates `TTD_USER_DATA_DIR`)*
- **Locations:** `v2/apps/desktop/scripts/verify_packaged_release.mjs:137`, `v2/tools/compare_gates.py:82`
- **Verified Root Cause:**
  Both freshness scanners walk only `["apps/desktop/src", "apps/web/src", "crates", "edge"]`, missing edits to `packages/bridge-types/src`, `apps/desktop/scripts`, and `assets/data` when running `--reuse-rss-report` or `compare_v1_v2.py`.
- **Concrete Fix Spec:**
  Include `packages/bridge-types/src`, `apps/desktop/scripts`, and `assets/data` (or `v2/../assets/data`) in both freshness scanners (`verify_packaged_release.mjs:137` and `compare_gates.py:82`).

#### `RC606-P3-07` `[PRE-EXISTING]` — `compare_v1_v2.py` hardcodes Windows Godot path, leaves 7 `_run()` calls untimed, and uses brittle `"40960"` substring check
- **Merged Raw Inputs (1):** `R6_H14:P3-9`
- **Locations:** `v2/tools/compare_v1_v2.py:43,412-448,524,577,596-599`
- **Verified Root Cause:**
  `DEFAULT_GODOT_BIN` hardcodes `C:\Godot\Godot_v4.7.1-stable_win64_console.exe`; 7 `_run()` invocations (`validate-data`, `import-save`, `fight-batch` ×2, `check_bundle_budget.mjs`, parity `validate-data`, `test-shell-units.mjs`) omit `timeout=`; `esc_pass` checks `"40960" in sh_proc.stdout or "40,960" in sh_proc.stdout`.
- **Concrete Fix Spec:**
  Resolve Godot via `os.environ.get("GODOT")` / `shutil.which` with Win64 fallback, pass explicit `timeout=` on all `_run()` calls, and match a structured pass line (e.g. `re.search(r"PASS.*40,?960/40,?960", sh_proc.stdout)`).

---

## 4. Cross-Crate Handoffs (`XCR-*`, Routed Out of `RC6_06`)

### A. Routed to Lane `RC6_08` (Web Client / Shell / Overlays — 5 Root Causes: 3 P1, 2 P3)

#### `XCR-P1-01` `[REGRESSION]` (→ `RC6_08`) — `electron_client.ts` coalesced crash-recovery port handoff double-binds claimed/closed `restarted: true` ports, drops `SimReconnectInfo`, leaks unmatched ports, and clobbers recovery status
- **Merged Raw Inputs (6):** `R6_N14:F4` (P1), `R6_H14:P1-1` (P1), `R6_H14:P1-2` (P1), `R6_N17:P1-02` (P1), `R6_H17:F-02` (P1), `R6_H17:F-14` (P2)
- **Locations:** `v2/apps/web/src/client/electron_client.ts:97-127,330-364,398-403`, `v2/apps/web/src/ui/hud/use_world_session.ts:199-287`, `v2/apps/web/src/ui/shell/shared_session.ts:457-466,524-532` (paired with Desktop `ipc-handlers.ts:135-141`, `index.ts:143-163`)
- **Verified Root Cause & Fix Contract for `RC6_08`:**
  1. `onPortRebind` (`electron_client.ts:333`) checks `claimedHandshakePorts.has(nextPort)` only inside `if (!restarted)`. When main coalesces `ttd:request-sim-port(nonce)` onto `pendingRestartDelivery` (`restarted: true, nonce`), `handleSharedSimPortMessage` claims (or closes, if superseded at `L105`) `transferred`, then any live `ElectronGameClient` binds a second `PortRpcSession` to the same/closed port! **Fix:** Check `if (claimedHandshakePorts.has(nextPort)) return;` unconditionally *before* `if (!restarted)`, ignore `restarted: true` frames whose `msgNonce` belongs to `portWaitersByNonce`, and add `claimedHandshakePorts.add(nextPort)` when `onPortRebind` adopts a port. Track active client count so unmatched `restarted: true` ports with zero mounted clients are closed (or buffered) instead of leaked (`L123`).
  2. `ElectronGameClient.connect()` (`L398-403`) deletes `handshakeReconnectMeta.get(port)` and invokes `options?.onReconnect?.(meta)` before `use_world_session.ts:214` registers `c.setOnReconnect(...)`, permanently discarding `worldRestored`/`restoreError`. **Fix:** Retain unconsumed `pendingInitialReconnectMeta` on `ElectronGameClient` and flush once on first non-null `setOnReconnect(cb)` (and/or pass `onReconnect` in `createGameClient` options).
  3. `shared_session.ts:458,525` throws bare `new Error(loadReply.error.message)` (stripping `.code`), and `use_world_session.ts:250-252,282-284` ignores only `"simulation port rebound"`, not `"simulation utility process restarted"`. **Fix:** Preserve `.code` on thrown transport errors and ignore `code === "transport_closed"` / `"simulation utility process restarted"` during reconnect.

#### `XCR-P1-02` `[REGRESSION]` (→ `RC6_08`) — `electron_client.ts` `onSimCrashed` leaves in-flight RPCs hanging and subsequent calls posting to a dead `MessagePort`
- **Merged Raw Inputs (1):** `R6_X04:P1-01` *(note: `R6_X04` cited lines `328-334`; live handler is `electron_client.ts:369-375`)*
- **Locations:** `v2/apps/web/src/client/electron_client.ts:369-375` (paired with Desktop `index.ts:249-256,294-301`)
- **Verified Root Cause & Fix Contract for `RC6_08`:**
  When main exhausts `MAX_SIM_RESTARTS` (`1`) or hits its 15 s restart timeout and emits `ttd:sim-crashed`, `electron_client.ts:369-375` invokes `this.onSimCrashed?.(info)` without closing `this.rpc` or setting `this.clientDisposed = true`. In-flight RPCs hang until timeout (or forever if `timeoutMs: 0`) and future calls keep posting to a dead port. **Fix:** Set `this.clientDisposed = true`, remove `onPortRebind`, call `this.rpc.failAll("transport_closed", info.error)` and `this.rpc.closeImmediately()`, then invoke `this.onSimCrashed?.(info)`.

#### `XCR-P1-03` `[REGRESSION]` (→ `RC6_08`) — `game_menu_storage.ts` silently falls through from Desktop IPC to OPFS/`localStorage` and masks native delete failures
- **Merged Raw Inputs (1):** `R6_H14:P1-8` *(paired with Web half of `R6_N14:F7`)*
- **Locations:** `v2/apps/web/src/ui/overlays/game_menu_storage.ts:105-128,270-299,304-312`, `v2/apps/web/src/ui/overlays/GameMenuOverlay.tsx:285-291` (paired with Desktop `ipc-handlers.ts:94-118`, `save-slots.ts`)
- **Verified Root Cause & Fix Contract for `RC6_08`:**
  When `window.ttdDesktop` native save-slot IPC is present: (1) `listPersistedSlots()` (`L108-127`) catches IPC errors and falls through to OPFS/`localStorage`; (2) `readOpfsSlot()` (`L271-280`) falls through to stale OPFS/`localStorage` whenever `desktop.readSaveSlot(slotId)` returns `null` (resurrecting deleted or Steam-Cloud-quarantined saves!); (3) `deleteOpfsSlot()` (`L304-312`) discards `desktop.deleteSaveSlot()`'s `false` return and exceptions, so `GameMenuOverlay.tsx:285-291` displays `"Deleted <slot>."` on failure. **Fix:** Treat Desktop IPC as strictly authoritative (return `[]` / `null` / error on IPC result without browser fallback), and return `{ ok: boolean; error: string | null }` from `deleteOpfsSlot()` so `GameMenuOverlay.tsx` surfaces native delete errors.

#### `XCR-P3-01` `[PRE-EXISTING]` (→ `RC6_08` + `RC6_01`/`RC6_05`) — Manual save slot `byte_len` unit mismatch (`raw_len` vs compressed `.ttd2` size)
- **Merged Raw Inputs (1):** `R6_H14:P3-7`
- **Locations:** `v2/apps/web/src/ui/overlays/GameMenuOverlay.tsx:161` (oracles: `v2/apps/desktop/src/main/save-slots.ts:192`, `v2/crates/sim-session/src/lifecycle.rs:159`)
- **Verified Root Cause & Fix Contract:** `GameMenuOverlay.tsx:161` sets `meta.byte_len = reply.raw_len` (uncompressed MessagePack size), while `save-slots.ts:192` and `lifecycle.rs:159` report compressed `.ttd2` archive bytes, making slot sizes jump down after reload/restart. **Fix:** Compute decoded archive byte length from `reply.ttd2_base64` (exact: `Math.floor((b64.length * 3) / 4) - (b64.endsWith("==") ? 2 : b64.endsWith("=") ? 1 : 0)`) or emit `archive_len` on `Reply::SaveSnapshot`.

#### `XCR-P3-02` `[PRE-EXISTING]` (→ `RC6_08`) — `port_protocol.ts` loose `isWireResponse()` guard & `electron_client.ts` permissive `origin === "null"`
- **Merged Raw Inputs (2):** `R6_H14:P3-10` (Web half), `R6_H17:F-27` (origin check half; `use_view.ts` double-keying is `RC6_08`-only)
- **Locations:** `v2/apps/web/src/client/port_protocol.ts:160-175`, `v2/apps/web/src/client/electron_client.ts:73-78`
- **Verified Root Cause & Fix Contract for `RC6_08`:** Tighten `isWireResponse()` to require `Number.isInteger(reqId) && reqId > 0` plus per-`op` payload checks; fail closed in `electron_client.ts:77` `isAllowedOrigin()` when `winOrigin === "null"` or `winOrigin.length === 0` (matching `v2/apps/desktop/src/preload/index.ts:8-16`).

#### Companion `RC6_08` Coordination Pointers (Paired With `RC606-P2-03` & `RC606-P2-11`)
- Add `"possess_npc"` to `WORLD_REPLACE_COMMANDS` in `v2/apps/web/src/client/port_protocol_helpers.ts:16-26` (paired with `RC606-P2-03`, plus `use_world_session.ts` mutation queue serialization from `R6_N17:P2-06`/`R6_H17:F-07`).
- When `RC606-P2-11` upgrades `ttd:save-slot-{write,read}` to binary `Uint8Array`, update `game_menu_storage.ts` & `vite-env.d.ts` in lockstep.

### B. Routed to Lane `RC6_01` (`@ttd/bridge-types` — 1 Root Cause: 1 P3)

#### `XCR-P3-03` `[PRE-EXISTING]` (→ `RC6_01`) — `bridge-types/dist/generated/*.d.ts` emits 147 extensionless relative imports incompatible with `apps/desktop` `NodeNext`
- **Merged Raw Inputs (1):** `R6_N01:15`
- **Locations:** `v2/packages/bridge-types/package.json` (`"type": "module"`), `v2/packages/bridge-types/dist/generated/*.d.ts` (consumer: `v2/apps/desktop/tsconfig.json` `"moduleResolution": "NodeNext"`)
- **Verified Root Cause & Fix Contract for `RC6_01`:** `ts-rs` emits extensionless `./AbodePlotDto` relative imports in `dist/generated/*.d.ts`. Currently masked in `apps/desktop` only because Desktop imports only `AppInfo` and `SteamStatus` from `./client.js`. **Fix:** Enable `ts-rs` ESM `.js` import specifiers (or rewrite `./<Ident>` → `./<Ident>.js` in the `bridge-types` sync/build step) and verify `apps/desktop` typechecks cleanly when importing `WireReply` / `Command`.

---

## 5. Rejected False Positives (`3`) & Corrected Sub-Claims

| ID | Raw Input | Raw Sev | Verdict & Live Proof |
|---|---|---|---|
| **`FP-01`** | `R6_X04:P1-13` | P1 | **REJECTED FALSE POSITIVE.** Claimed `pack-dir.mjs:218,314` breaks `@electron/fuses` / macOS ad-hoc `codesign` by passing `Ten Thousand Daos.app/Contents/MacOS/Electron` instead of `Ten Thousand Daos.app`. **Live proof in installed `v2/node_modules/.pnpm/node_modules/@electron/fuses/dist/index.js:54-61,136-151`:** (1) `pathToFuseFile(p)` explicitly checks `if (p.includes('.app')) return path.resolve(p, '..', '..', 'Frameworks', 'Electron Framework.framework', 'Electron Framework')`, resolving to the exact same Mach-O framework binary as `p.endsWith('.app')`; (2) `flipFuses` checks `if (fuseConfig.resetAdHocDarwinSignature && p.includes('.app'))` and derives `pathToApp = `${p.split('.app')[0]}.app`` before invoking `codesign --sign - --force ... --deep <pathToApp>`. *(The real macOS packaging defects — `default_app.asar` copy filter & bundle path divergence across verifiers — are tracked under `RC606-P3-01`.)* |
| **`FP-02`** | `R6_H14:P3-4` | P3 | **REJECTED FALSE POSITIVE.** Claimed `v2/edge/sim-wasm/Cargo.toml:15-16` should switch from standalone `unsafe_code = "deny"` to `[lints] workspace = true` (`forbid`). **Live proof in `ARCHITECTURE-BLUEPRINT.md:161`, `v2/Cargo.toml:18,48`, and `v2/edge/sim-wasm/src/lib.rs:7-11,33,38`:** Blueprint §1.2 explicitly mandates standalone `unsafe_code = "deny"` on `edge/{napi-sim,napi-steam,sim-wasm}` because `#[wasm_bindgen]` (under Rust 2024 edition) expands to `#[allow(unsafe_code)]` FFI glue, which fails `cargo check -p sim-wasm --target wasm32-unknown-unknown` with `E0453` under outer `forbid(unsafe_code)`. *(Already adjudicated `FP-01` in Round 5 `RC5_06`.)* |
| **`FP-03`** | `R6_H14:P2-11` | P2 | **REJECTED FALSE POSITIVE.** Claimed `napi-sim/src/lib.rs:25-29,41-46` and `sim-wasm/src/lib.rs:46-49` silently substitute `20_261_223` on malformed `seed_decimal`. **Live proof in `v2/edge/sim-wasm/src/lib.rs:41-49`, `v2/crates/sim-session/src/host.rs:102`, and `v2/apps/desktop/src/main/sim-process.js:84-90`:** Explicitly documented public contract (*"Falls back to the default seed if `seed_decimal` is omitted or invalid."*). `20_261_223` is only the pre-world `SimHost::default()` placeholder seed (user worldgen seeds travel in typed `Command::NewGame`), and throwing on malformed `TTD_SIM_SEED` env would break `sim-process.js` boot. *(Already adjudicated refuted in Round 5 `RC5_06:442`.)* |

**Refuted Partial Sub-Claims (kept inside valid parent root causes without double-counting FP):**
1. **`R6_H14:P2-3` (`RC606-P2-07`):** Claimed `run_rate_cast_cmd` and `run_fight_batch_cmd` carry unused `clippy::disallowed_types` — **FALSE**; `v2/clippy.toml:8` bans `std::time::Instant` under `disallowed-types`, and both functions call `std::time::Instant::now()`. Only `read_optional_json` (`soak_cmd.rs:260`) has an unused `disallowed_types`.
2. **`R6_H14:P3-8` (`RC606-P3-06`):** Recommended deleting `env["TTD_ALLOW_PACKAGED_SMOKE"] = "1"` from `measure_desktop_rss.mjs:121` — **FALSE**; both `measure_desktop_rss.mjs:121` and `compare_preview.py:346` require `TTD_ALLOW_PACKAGED_SMOKE=1` once `RC606-P2-08` gates `TTD_USER_DATA_DIR` in packaged mode.
3. **`R6_H14:P2-4` (`RC606-P2-01`):** Claimed `!dir_path.exists()` returning `ok: true` in `cloud_sync.rs:405` is always invalid — **NUANCED**; an absent non-empty `saves/` dir on clean first launch is an intentional no-op (`cloud_verify_missing_dir_is_safe_noop`, `cloud_sync.rs:766`); only empty `saves_dir` or a dangling symlink should fail closed, and `.bak` backups are valid.

---

## 6. Cross-Worker Swarm Interface Contract Table

| Contract Surface | Producer / Authority | Consumer(s) | Exact Wire / File / Behavioral Invariant | Lock / Sequencing Rule | Linked IDs |
|---|---|---|---|---|---|
| **`SaveMeta.year` & `TTD2` Slot Card** | `RC6_05` (`sim-session/src/{save,lifecycle,host_io}.rs`) + `RC6_06` (`sim-cli/src/main.rs`) | `RC6_06` (`desktop/src/main/save-slots.ts`, `napi-steam/src/meta_json.rs`), `RC6_08` (`GameMenuOverlay.tsx`) | `SaveMeta` adds `#[serde(default)] pub year: i32` (backward-compatible with existing `.ttd2`). `meta_json.rs` requires `schema_version` (`u32 == 1`), `season` (`u32`), `seed` (`String`), `label` (`String`), accepts optional signed `year` (`i32`), rejects duplicates. `save-slots.ts` reads `rec.year` first, falling back to `/\b(?:Year\s+|Y)(-?\d+)\b/i`. `byte_len` is compressed `.ttd2` archive bytes everywhere. | `RC6_05` lands `SaveMeta.year` BEFORE `RC6_06` tightens `save-slots.ts` tests; `napi-steam/src/meta_json.rs` stays backward-compatible for `year` omission. | `RC606-P1-04`, `RC606-P2-01`, `XCR-P3-01` |
| **Native Save-Slot IPC Authority & Validation** | `RC6_06` (`desktop/src/main/{save-slots.ts,ipc-handlers.ts}`, `preload/index.ts`) | `RC6_08` (`web/src/ui/overlays/{game_menu_storage.ts,GameMenuOverlay.tsx}`) | `isValidSlotId` rejects 22 Win32 DOS reserved stems (`CON`..`LPT9`, case-insensitive). `writeSaveSlot` verifies strict base64, `format===1`, bounds, UTF-8 meta JSON, LZ4 magic `[0x04,0x22,0x4D,0x18]`, and body SHA-256 before atomic rename; never backs up invalid `targetPath` over valid `.bak`. When `window.ttdDesktop` save-slot methods exist, `game_menu_storage.ts` treats Desktop FS as strictly authoritative (zero OPFS/`localStorage` fallback on `null`/error) and surfaces `deleteSaveSlot` `false`/errors. | `RC6_06` & `RC6_08` can edit disjoint files in parallel; coordinate binary `Uint8Array` upgrade (`RC606-P2-11`) in a single paired PR touching `preload/index.ts`, `ipc-handlers.ts`, `save-slots.ts`, `vite-env.d.ts`, `game_menu_storage.ts`. | `RC606-P1-05`, `RC606-P2-11`, `XCR-P1-03` |
| **`writeAtomicFile` Shutdown Drain & Non-Blocking `cancelActiveRun`** | `RC6_06` (`desktop/src/main/{sim-persistence.js,sim-control.js,sim-process.js,index.ts}`) | `RC6_06` (`index.ts` `before-quit` 1,500 ms timer) & `RC6_08` (`PortRpcSession.cancel()`) | Per-`targetPath` generation counter prevents stale retry overwrite; `worldDirtySinceAutosave` clears only inside `onSaved` and resets `true` on final failure. `msg.type === "shutdown"` awaits `flushPendingAtomicWrites(1000)` before `process.exit(0)`. `cancelActiveRun()` posts `{ op: "step", cancelled: true }` & `{ op: "cancel" }` in `< 20 ms`, deferring snapshot to coalesced `setTimeout(0)` (sync/awaited only on shutdown). `index.ts` deletes both `crash-recovery.ttd2` and `.bak` on startup and clean quit. | Strictly inside `RC6_06`; extract `sim-broker.ts` from `index.ts` (`593` LOC) first. | `RC606-P1-02`, `RC606-P1-06`, `RC606-P2-02`, `RC606-P2-10` |
| **`ttd:sim-port` & `ttd:sim-crashed` Crash-Recovery Handshake** | `RC6_06` (`desktop/src/main/{index.ts,ipc-handlers.ts}`, `preload/index.ts`) | `RC6_08` (`web/src/client/electron_client.ts`, `use_world_session.ts`, `shared_session.ts`) | Main coalesces `ttd:request-sim-port(nonce)` during restart onto `pendingRestartDelivery` and emits `{ type: "ttd:sim-port", restarted: true, worldRestored, restoreError, nonce }` + `[port]`. `electron_client.ts` MUST check `claimedHandshakePorts.has(nextPort)` unconditionally before `if (!restarted)`, buffer unconsumed `handshakeReconnectMeta` until first `setOnReconnect(cb)`, close unmatched restart ports when zero clients are mounted, preserve `.code` on thrown load errors, and immediately `failAll("transport_closed")` + `closeImmediately()` on `ttd:sim-crashed`. | Disjoint ownership (`RC6_06` keeps main contract stable + fixes poisoned `sim-control.js` early return; `RC6_08` fixes `electron_client.ts`/`use_world_session.ts`/`shared_session.ts`). | `XCR-P1-01`, `XCR-P1-02`, `XCR-P3-02`, `RC606-P2-10` |
| **Wire Command Classification Tables** | `RC6_05` (`sim-session/src/{lifecycle,host_commands}.rs`) | `RC6_06` (`desktop/src/main/{sim-protocol.js,sim-process.js}`), `RC6_08` (`web/src/client/port_protocol_helpers.ts`) | `WORLD_REPLACE_COMMANDS` contains 10 commands (adding `"possess_npc"` to both `sim-protocol.js` and `port_protocol_helpers.ts`). `SEASON_ADVANCE_COMMANDS` includes `"choose_tribulation_reward"` plus `abode_op` (`op === "formation_build"`), incrementing `seasonsSinceRecoverySave` and marking dirty. | Lockstep 1-line addition in `RC6_06` (`sim-protocol.js`) and `RC6_08` (`port_protocol_helpers.ts`); verify parity in `test-shell-units.mjs`. | `RC606-P2-03` |
| **`napi-steam` Fallback Quarantine & `TTD2` Verification** | `RC6_06` (`edge/napi-steam/src/{lib.rs,cloud_sync.rs,meta_json.rs}`) | `RC6_06` (`desktop/src/main/{index.ts,security.ts,steam-controller.ts}`) | `steam_cloud_verify_and_sync()` ALWAYS runs `verify_saves_dir()` even when `state.disabled == true` or `remote_storage()` panics, preserving `entries`/`rejected_count` so `index.ts:478-485` always quarantines corrupt saves before Steam Auto-Cloud exits. `cloud_sync.rs` checks LZ4 magic `[0x04,0x22,0x4D,0x18]` and fails closed on blank `saves_dir` / dangling symlinks. | Extract `sha256.rs` from `cloud_sync.rs` (`777` LOC) first; rebuild & re-stage `napi-steam.node` after edit. | `RC606-P1-03`, `RC606-P2-01`, `RC606-P3-03` |
| **`pack-dir` macOS `.app` Bundle, `default_app.asar` & `@electron/fuses`** | `RC6_06` (`desktop/scripts/{pack-dir.mjs,apply-fuses.mjs}`) | `RC6_06` (`desktop/scripts/{verify_packaged_release.mjs,smoke-packaged.mjs,measure_desktop_rss.mjs}`, `tools/{compare_gates.py,compare_preview.py}`) | On `darwin`: strip `Electron.app/Contents/Resources/default_app.asar`; pass `destApp` (`Ten Thousand Daos.app`) to `applyProductionFuses` (consistent with `afterPack`, though `@electron/fuses` accepts both); resolve `Contents/MacOS/{Ten Thousand Daos,Electron}` and `Contents/Resources/app.asar` consistently across all 6 scripts; scan `app.asar` for `steam_appid.txt` inside `verify_packaged_release.mjs`. | Purely `RC6_06`; add shared `packed-paths.mjs` helper alongside `<= 600` LOC splits. | `RC606-P3-01` *(and `FP-01` proof)* |
| **`compare_gates.py` `parents[3]` & Packaged Env/LOC Scripts** | `RC6_06` (`tools/{compare_gates.py,compare_preview.py,v2_check.py}`, `desktop/scripts/{measure_desktop_rss.mjs,verify_packaged_release.mjs}`, `desktop/src/main/index.ts`) | CI / Gate 4 & `compare_v1_v2.py` | `compare_gates.py:106` uses `parents[3]` (`v2/`) and scans `packages/bridge-types/src`, `apps/desktop/scripts`, `assets/data`. `index.ts:62` gates `TTD_USER_DATA_DIR` on `!app.isPackaged \|\| TTD_ALLOW_PACKAGED_SMOKE === "1"` (kept set by `measure_desktop_rss.mjs:121` & `compare_preview.py:346`). `measure_desktop_rss.mjs` (`707`) and `verify_packaged_release.mjs` (`696`) split `<= 550` LOC each; `v2_check.py` `gate_sizes()` enforces `.mjs`/`.cjs` & tight caps. | `v2/tools/{v2_check.py,oracle_diff.py}` are in `LOCKED_PATTERNS` — requires explicit `ALLOW_LOCK_EDIT=1` barrier commit. | `RC606-P1-01`, `RC606-P1-07`, `RC606-P2-04`, `RC606-P2-05`, `RC606-P2-06`, `RC606-P2-08`, `RC606-P2-13`, `RC606-P3-06` |
| **`@ttd/bridge-types` `NodeNext` `.d.ts` Specifiers** | `RC6_01` (`packages/bridge-types/**`) | `RC6_06` (`apps/desktop/tsconfig.json`) | All `dist/generated/*.d.ts` relative imports include `.js` extensions (`"./AbodePlotDto.js"`) under `"type": "module"` + `"moduleResolution": "NodeNext"`. | `RC6_01` regenerates `bridge-types`; `RC6_06` verifies `pnpm --filter desktop typecheck`. | `XCR-P3-03` |
| **`sim-cli` Soak `p99` & 88-Stem Schemas** | `RC6_05` (`sim-session/src/soak_runner.rs`) + `RC6_02` (`sim-data`) | `RC6_06` (`edge/sim-cli/src/{soak_cmd.rs,main.rs}`) | `run_seed_soak` exposes per-season durations for real `p99_ms_per_season`; `sim-data` derives `schemars::JsonSchema` on per-stem structs for `sim-cli export-schemas`. | Deferred until `RC6_05`/`RC6_02` export upstream types. | `RC606-P2-12` |

---

## 7. Mandatory Regression Test Specs (Every P0 & P1 Root Cause — 10 / 10)

> Every P1 fix MUST ship with the matching automated regression test below proving red-before-fix and green-after-fix.

### 1. `RC606-P1-01` — `compare_gates.py` `parents[3]` Source Staleness Detection (`RC6_06`)
- **Test File:** `v2/tools/tests/test_compare_gates.py` (or `python -I -m unittest` test module under `v2/tools/`)
- **Test Case:** `test_validate_desktop_rss_report_detects_stale_source_under_v2_root`
- **Setup & Stimulus:** Build a temp tree mirroring `tmp/v2/{Cargo.toml,crates/sim-core/src/lib.rs,apps/desktop/dist/packed/win-unpacked/Ten Thousand Daos.exe}` where `exe_mtime = T`, `rss_report.writtenAt = T + 5s`, `rss_report.exeBuildTime = T`, and `crates/sim-core/src/lib.rs` has `mtime = T + 120s` (newer than `.exe` and `writtenAt`).
- **Pre-Fix Failure:** `packed_dir.resolve().parents[2]` points at `tmp/v2/apps`, `_max_source_mtime` returns `0.0`, and `validate_desktop_rss_report()` falsely returns `(True, [])`.
- **Post-Fix Assertion:** `ok is False` and `"packaged executable predates v2 source files"` is in `reasons`; also assert that a malformed `packed_dir` lacking `Cargo.toml` fails closed rather than silently skipping staleness.

### 2. `RC606-P1-02` — `writeAtomicFile` Shutdown Drain & Stale Retry Generation Guard (`RC6_06`)
- **Test File:** `v2/apps/desktop/scripts/test-desktop-persistence.mjs` (invoked by `node` unit suite)
- **Test Cases:**
  1. `shutdown_awaits_deferred_windows_rename_retry_before_exit`: Mock `fs.renameSync` to throw `{ code: "EBUSY" }` on the first two attempts and succeed on the third (`15 + 45 = 60 ms`). Invoke `writeAtomicFile()` + `await flushPendingAtomicWrites(1000)` simulating `msg.type === "shutdown"`. Assert `autosave.ttd2` contains the new bytes, zero `*.tmp` files remain in `savesDir`, and `onSaved` fired before shutdown resolves.
  2. `newer_write_supersedes_older_pending_retry`: Trigger write #1 (`"OLD"`) hitting `EBUSY`, immediately follow with write #2 (`"NEW"`) succeeding cleanly, then let timers drain (`200 ms`). Assert final file equals `"NEW"`, write #1's `.tmp` is unlinked, and no stale overwrite occurred.
  3. `exhausted_retries_restore_dirty_flag`: Mock `EBUSY` on all 4 attempts; assert `onFailed` callback triggers and `worldDirtySinceAutosave` returns to `true` with zero orphan `.tmp` files.

### 3. `RC606-P1-03` — `napi-steam` Local `.ttd2` Verification & Quarantine After Circuit-Breaker Trip (`RC6_06`)
- **Test File:** `v2/edge/napi-steam/src/lib.rs` (`#[cfg(test)]`) + `v2/apps/desktop/scripts/test-desktop-persistence.mjs`
- **Test Case:** `cloud_verify_still_scans_and_flags_corrupt_saves_when_steam_disabled`
- **Setup & Stimulus:** Create a temp `saves_dir` with 1 valid `.ttd2` and 1 zero-filled `blank.ttd2`. Trip `SteamState.disabled = true` (`callback_panics = 3`) and call `steam_cloud_verify_and_sync(dir)` (or helper taking `disabled_reason: Option<&str>`).
- **Pre-Fix Failure:** Returns `disabled_report()` with `verified_count == 0, rejected_count == 0, entries.is_empty()`, so `quarantineRejectedSaves()` moves `0` files.
- **Post-Fix Assertion:** `report.ok == false`, `report.verified_count == 1`, `report.rejected_count == 1`, `entries` contains `blank.ttd2` with `rejected_blank == true`, and passing `report` to `quarantineRejectedSaves()` moves `blank.ttd2` into `saves-quarantine/`.

### 4. `RC606-P1-04` — Manual Save Slot `SaveMeta.year` Round-Trip Across Desktop Restart (`RC6_05` + `RC6_06`)
- **Test Files:** `v2/crates/sim-session/tests/save_meta_year.rs` (`RC6_05`) & `v2/apps/desktop/scripts/test-desktop-persistence.mjs` (`RC6_06`)
- **Test Cases:**
  1. `save_to_slot_embeds_year_in_ttd2_header_for_custom_labels`: Save a Y1247 S2 world to `slot_1` with custom label `"Kim Đan Đột Phá"` (no `"Year"` substring) and empty label (`"slot_2"`). Decode raw header JSON from both `.ttd2` archives and assert `meta.year == 1247`, `meta.season == 2`, and `decode_world_ttd2()` succeeds on both new (`year` present) and legacy (`year` omitted) archives.
  2. `listSaveSlots_returns_saved_year_without_sidecar`: Write the archive via `writeSaveSlot()`, confirm zero `.meta.json` exists, call `listSaveSlots(dir)`, and assert `slot.year === 1247` (not `0`); also assert legacy v1 archive with label `"slot_1: Y1203 S1"` and no `year` key parses `year === 1203`.

### 5. `RC606-P1-05` — `save-slots.ts` Rejects Corrupt `TTD2`, 22 DOS Reserved Stems, Non-Finite Meta, and Unreadable `savesDir` (`RC6_06`)
- **Test File:** `v2/apps/desktop/scripts/test-desktop-persistence.mjs`
- **Test Cases:**
  1. `writeSaveSlot_rejects_corrupt_ttd2_and_preserves_existing_slot_and_bak`: Seed valid `slot_1.ttd2` + `slot_1.ttd2.bak`. Call `writeSaveSlot()` with: (a) invalid base64 `"TTD2!!!"`, (b) 46-byte `"TTD2" + 42*\0`, (c) bit-flipped compressed body (SHA-256 mismatch), (d) valid SHA-256 over non-LZ4 bytes, (e) corrupt meta JSON. Assert every call returns `{ ok: false }` and `slot_1.ttd2` + `slot_1.ttd2.bak` remain byte-identical.
  2. `save_slots_reject_all_22_dos_reserved_stems`: Loop over all 22 stems (`CON`, `PRN`, `AUX`, `NUL`, `COM1..9`, `LPT1..9`, mixed case) and assert `writeSaveSlot`, `readSaveSlot`, `deleteSaveSlot` reject all 22 without touching disk.
  3. `writeSaveSlot_rejects_non_finite_meta_and_listSaveSlots_handles_file_path`: Pass `year: Number.NaN` / `season: Infinity` → `{ ok: false }`; pass a regular file path as `savesDir` to `listSaveSlots()` → returns `[]` without throwing.

### 6. `RC606-P1-06` — `cancelActiveRun()` Acks Within `<= 20 ms` Without Synchronous `fsyncSync` Blocking (`RC6_06`)
- **Test File:** `v2/apps/desktop/scripts/test-desktop-persistence.mjs`
- **Test Case:** `cancel_op_replies_before_deferred_recovery_snapshot_writes`
- **Setup & Stimulus:** Start a multi-step run (`steps: 20`) with a mocked `saveRecoverySnapshot` that records timestamp + artificial `80 ms` synchronous cost. After 2 steps complete (`worldDirtySinceAutosave = true`), send `{ op: "cancel", reqId }`.
- **Pre-Fix Failure:** `cancel` reply arrives after `>= 80 ms` (`elapsedMs >= 80`), strictly after `saveRecoverySnapshot` ran synchronously.
- **Post-Fix Assertion:** Both `{ op: "step", cancelled: true }` and `{ op: "cancel", reply: { ok: true, cancelled: true } }` arrive with `elapsedMs < 20` *before* `saveRecoverySnapshot` executes on the next `setTimeout(0)` turn, and the deferred snapshot still lands cleanly afterward.

### 7. `RC606-P1-07` — `oracle_diff.py` `evaluate_soak_bounds()` Rejects Missing Keys & Booleans (`RC6_06`)
- **Test File:** `v2/tools/tests/test_oracle_diff.py`
- **Test Cases:**
  1. `test_evaluate_soak_bounds_empty_dict_fails_all_35_checks`: Call `evaluate_soak_bounds({}, [])` and assert `len(unexpected) == len(SOAK_CHECK_BOUNDS)` (`35`) with `kind == "missing_soak_metric"`.
  2. `test_evaluate_soak_bounds_rejects_bool_none_nan_string`: Pass a full 35-key dict with `pool_below_2s_dips: False`, `top50_max_war_decl_per_pair: True`, `money_gap_max_abs: float("nan")`, `ht_turnover_events: None`; assert 4 `invalid_soak_metric_type` violations and `0` false passes.

### 8. `XCR-P1-01` — `electron_client.ts` Coalesced Crash-Recovery Port Handoff & Reconnect Metadata (`RC6_08`)
- **Test File:** `v2/apps/web/tests/electron_client_reconnect.test.ts` (Vitest / Node unit test)
- **Test Cases:**
  1. `coalesced_restarted_port_cannot_be_double_bound_by_existing_client`: Mount Client A, trigger `acquireElectronSimPort()` (waiter `sim-2`), dispatch `{ type: "ttd:sim-port", restarted: true, worldRestored: true, nonce: "sim-2" }` with `[port]`. Assert ONLY the waiter receives `port`, Client A's `onPortRebind` ignores `port`, and superseded waiter ports closed at `L105` are never adopted by Client A.
  2. `connect_buffers_handshake_reconnect_meta_until_setOnReconnect`: Resolve `ElectronGameClient.connect()` via a coalesced `restarted: true, worldRestored: false, restoreError: "corrupt"` frame with no `options.onReconnect`, then call `client.setOnReconnect(spy)`. Assert `spy` is invoked once immediately with `{ restarted: true, worldRestored: false, restoreError: "corrupt" }`.
  3. `restart_during_data_load_does_not_clobber_recovery_status`: Fail `ensureSharedGameDataLoaded()` with `{ code: "transport_closed", message: "simulation utility process restarted" }` and assert `use_world_session` catch handler suppresses stale `"Data load failed"` clobber.

### 9. `XCR-P1-02` — `electron_client.ts` `onSimCrashed` Fails In-Flight RPCs & Disposes Dead Port (`RC6_08`)
- **Test File:** `v2/apps/web/tests/electron_client_reconnect.test.ts`
- **Test Case:** `onSimCrashed_immediately_fails_inflight_rpcs_and_marks_disposed`
- **Setup & Stimulus:** Start an unacknowledged `client.post(cmd, { timeoutMs: 0 })` and `client.step({ timeoutMs: 0 })`, then invoke the `ttd:sim-crashed` callback with `{ code: 137, error: "sim exited" }`.
- **Pre-Fix Failure:** Both promises stay pending forever and `client.isDisposed === false`.
- **Post-Fix Assertion:** Both promises resolve promptly (`< 50 ms`) with `{ ok: false, error: { code: "transport_closed", ... } }`, `client.isDisposed === true`, and subsequent `client.post()` returns `transport_closed` without touching the dead port.

### 10. `XCR-P1-03` — `game_menu_storage.ts` Strict Desktop Authority & Surfaced Delete Failures (`RC6_08`)
- **Test File:** `v2/apps/web/tests/game_menu_storage.test.ts`
- **Test Cases:**
  1. `readOpfsSlot_on_desktop_never_resurrects_localStorage_when_native_returns_null`: Seed `localStorage["ttd2_save_payload_v1:slot_1"] = "STALE"`, mock `window.ttdDesktop.readSaveSlot` returning `Promise.resolve(null)`. Assert `await readOpfsSlot("slot_1") === null`.
  2. `listPersistedSlots_on_desktop_never_falls_through_on_ipc_error`: Seed `localStorage` slot index, mock `window.ttdDesktop.listSaveSlots` rejecting, assert no `localStorage` slots leak into result.
  3. `deleteOpfsSlot_surfaces_native_false_and_throw`: Mock `window.ttdDesktop.deleteSaveSlot` returning `false` (and separately rejecting); assert `deleteOpfsSlot("slot_1")` returns `{ ok: false, error: ... }` so `GameMenuOverlay` does not show `"Deleted slot_1."`.

---

## 8. Tight-LOC Split Watchlist (`<= 780` Rust / `<= 600` TS/JS/MJS)

All line counts verified live on disk (`0` CRLF / `0` bare CR across all 59 scoped text files).

### A. Over Cap — Mandatory Split Required (`2` files)
| File | Live LOC | Cap | Overage | Required Split Target |
|---|---:|---:|---:|---|
| `v2/apps/desktop/scripts/measure_desktop_rss.mjs` | **707** | 600 | **+107** | Extract modal resolution & season-stepping flow into `v2/apps/desktop/scripts/rss-flow-helpers.mjs` (~180 LOC) + shared `packed-paths.mjs` |
| `v2/apps/desktop/scripts/verify_packaged_release.mjs` | **696** | 600 | **+96** | Extract `runOrReadRss()` & freshness validation into `v2/apps/desktop/scripts/release-rss-check.mjs` (~240 LOC) + shared `packed-paths.mjs` |

### B. Critical Headroom (`<= 25` lines) — Split BEFORE Adding Any Code (`2` files)
| File | Live LOC | Cap | Headroom | Recommended Pre-Edit Split |
|---|---:|---:|---:|---|
| `v2/edge/napi-steam/src/cloud_sync.rs` | **777** (`577` non-test) | 780 | **3** | Extract pure-Rust `Sha256` (~165 LOC) into `v2/edge/napi-steam/src/sha256.rs` before `RC606-P2-01` |
| `v2/apps/desktop/src/main/index.ts` | **593** | 600 | **7** | Extract `spawnSimProcess`, `brokerSimPort`, `flushPendingRestartPort`, `clearPendingRestartDelivery` (~160 LOC) into `v2/apps/desktop/src/main/sim-broker.ts` before `RC606-P2-02`/`P2-08`/`P2-09` |

### C. Watchlist (`>= 65%` of cap — Avoid Growing In-Place)
| File | Live LOC | Cap | Headroom | Owner |
|---|---:|---:|---:|---|
| `v2/apps/web/src/client/port_protocol.ts` | 538 | 600 | 62 | `RC6_08` |
| `v2/edge/sim-cli/src/main.rs` | 529 | 780 | 251 | `RC6_06` |
| `v2/edge/napi-steam/src/lib.rs` | 484 | 780 | 296 | `RC6_06` |
| `v2/apps/desktop/src/main/sim-process.js` | 472 | 600 | 128 | `RC6_06` |
| `v2/apps/web/src/client/electron_client.ts` | 466 | 600 | 134 | `RC6_08` |
| `v2/apps/desktop/src/main/steam-controller.ts` | 428 | 600 | 172 | `RC6_06` |
| `v2/apps/web/src/ui/overlays/game_menu_storage.ts` | 407 | 600 | 193 | `RC6_08` |
| `v2/apps/desktop/src/main/sim-control.js` | 404 | 600 | 196 | `RC6_06` |
| `v2/apps/desktop/scripts/pack-dir.mjs` | 399 | 600 | 201 | `RC6_06` |

### D. Advisory Tooling Watchlist (`v2/tools/*.{py,gd}` — Outside Rust/TS/JS Hard Caps)
`export_inventories.py` (`1,111`), `export_combat_oracle.gd` (`1,091`), `run_mutation_gate.py` (`1,021`, write-locked), `export_action_vectors.gd` (`888`), `compare_preview.py` (`840`), `compare_v1_v2.py` (`795`), `export_primitives_oracle.gd` (`743`), `v2_check.py` (`663`, write-locked).

---

## 9. Verified Clean Controls (Live-Checked)

| Control | Verdict | Live Evidence |
|---|---|---|
| LF line endings (`0` CR) on disk | **PASS** | `0` `\r` bytes across all `v2/edge/**`, `v2/apps/desktop/**`, `v2/tools/**`, and the 6 Web client/storage boundary files (59 files verified). |
| Rust `clippy.toml` & `#[allow]` hygiene in `v2/edge/**` | **PASS** | Zero `unsafe`, zero unapproved `#[allow]`/`#[expect]`, zero prod `unwrap`/`expect`/`panic!`/`println!`/`dbg!`/`Buffer::from_external`; all 10 `sim-cli` allows match `APPROVED_CLIPPY_ALLOWS`. |
| ESLint banned syntax in `v2/apps/desktop/**` | **PASS** | Zero `as any`, `as unknown as`, `.sendSync(`, `@ts-ignore`, `@ts-nocheck`, `SharedArrayBuffer`, `nodeIntegration: true`, `sandbox: false`, `contextIsolation: false`. |
| Electron fuses & `app://` security | **PASS** | `apply-fuses.mjs` sets all 5 production fuses; `security.ts` enforces prod CSP `script-src 'self' 'wasm-unsafe-eval'`; `app-protocol.ts` validates `decodeURIComponent`, `path.resolve`, `fs.realpathSync`, RFC 9110 Range `206`/`416`, and stream-free `HEAD`. |

---

## 10. Complete Raw-to-Root-Cause Reconciliation Ledger (`52 / 52` Accounted)

| # | Raw ID | Source | Raw Sev | Disposition | Target ID | Owner | Tag | Notes |
|---:|---|---|---|---|---|---|---|---|
| 1 | `R6_N14:F1` | `R6_N14` | P1 | Root Cause | `RC606-P1-01` | `RC6_06` | `[REGRESSION]` | `compare_gates.py:106` `parents[2]` off-by-one |
| 2 | `R6_N14:F2` | `R6_N14` | P1 | Root Cause | `RC606-P1-02` | `RC6_06` | `[REGRESSION]` | Shutdown `process.exit(0)` kills rename retry |
| 3 | `R6_N14:F3` | `R6_N14` | P1 | Root Cause | `RC606-P1-03` | `RC6_06` | `[PRE-EXISTING]` | `napi-steam` skips verify/quarantine when disabled |
| 4 | `R6_N14:F4` | `R6_N14` | P1 | Root Cause (Handoff) | `XCR-P1-01` | `RC6_08` | `[REGRESSION]` | `electron_client.ts` double-bind + dropped meta |
| 5 | `R6_N14:F5` | `R6_N14` | P2 | Duplicate Merged | `RC606-P1-04` | `RC6_06`/`RC6_05` | `[REGRESSION]` | Elevated to P1 w/ `H14:P1-3` & `X04:P1-03` (`year: 0`) |
| 6 | `R6_N14:F6` | `R6_N14` | P2 | Root Cause | `RC606-P2-01` | `RC6_06` | `[REGRESSION]` | `meta_json.rs` missing `label`/`u32` + LZ4 magic |
| 7 | `R6_N14:F7` | `R6_N14` | P2 | Duplicate Merged | `RC606-P1-05` | `RC6_06` | `[REGRESSION]` | Desktop half (`save-slots.ts`); web half in `XCR-P1-03` |
| 8 | `R6_N14:F8` | `R6_N14` | P2 | Root Cause | `RC606-P2-02` | `RC6_06` | `[REGRESSION]` | Stale `crash-recovery.ttd2` not cleared at boot |
| 9 | `R6_N14:F9` | `R6_N14` | P2 | Root Cause | `RC606-P2-03` | `RC6_06`/`RC6_08` | `[REGRESSION]` | Missing `possess_npc`/`choose_tribulation_reward`/`formation_build` |
| 10 | `R6_N14:F10` | `R6_N14` | P2 | Root Cause | `RC606-P2-04` | `RC6_06` | `[REGRESSION]` | `707`/`696` LOC scripts + `v2_check.py` `.mjs` gap |
| 11 | `R6_N14:F11` | `R6_N14` | P2 | Root Cause | `RC606-P2-05` | `RC6_06` | `[REGRESSION]` | `compare_preview.py --electron` stdout + CDP race |
| 12 | `R6_N14:F12` | `R6_N14` | P3 | Root Cause | `RC606-P3-01` | `RC6_06` | `[REGRESSION]` | `app.asar` `steam_appid.txt` + macOS `.app` paths & `default_app.asar` |
| 13 | `R6_H14:P1-1` | `R6_H14` | P1 | Duplicate Merged | `XCR-P1-01` | `RC6_08` | `[REGRESSION]` | Dual `MessagePort` claim on `restarted: true` |
| 14 | `R6_H14:P1-2` | `R6_H14` | P1 | Duplicate Merged | `XCR-P1-01` | `RC6_08` | `[REGRESSION]` | Coalesced `SimReconnectInfo` dropped in `connect()` |
| 15 | `R6_H14:P1-3` | `R6_H14` | P1 | Root Cause | `RC606-P1-04` | `RC6_06`/`RC6_05` | `[REGRESSION]` | Header-only `listSaveSlots()` returns `year: 0` |
| 16 | `R6_H14:P1-4` | `R6_H14` | P1 | Root Cause | `RC606-P1-05` | `RC6_06` | `[REGRESSION]` | `writeSaveSlot()` accepts unverified/corrupt `TTD2` |
| 17 | `R6_H14:P1-5` | `R6_H14` | P1 | Duplicate Merged | `RC606-P1-02` | `RC6_06` | `[REGRESSION]` | `writeAtomicFile` retry killed by `process.exit(0)` |
| 18 | `R6_H14:P1-6` | `R6_H14` | P1 | Root Cause | `RC606-P1-06` | `RC6_06` | `[PRE-EXISTING]` | `cancelActiveRun()` 2× sync `fsyncSync` before ack |
| 19 | `R6_H14:P1-7` | `R6_H14` | P1 | Root Cause | `RC606-P1-07` | `RC6_06` | `[PRE-EXISTING]` | `oracle_diff.py` skips missing keys & bool==int |
| 20 | `R6_H14:P1-8` | `R6_H14` | P1 | Root Cause (Handoff) | `XCR-P1-03` | `RC6_08` | `[REGRESSION]` | `game_menu_storage.ts` OPFS fallback & delete mask |
| 21 | `R6_H14:P2-1` | `R6_H14` | P2 | Duplicate Merged | `RC606-P2-04` | `RC6_06` | `[REGRESSION]` | `measure_desktop_rss`/`verify_packaged_release` LOC |
| 22 | `R6_H14:P2-2` | `R6_H14` | P2 | Root Cause | `RC606-P2-06` | `RC6_06` | `[PRE-EXISTING]` | 5 `v2/tools/*.py` omit `newline="\n"` (12 sites) |
| 23 | `R6_H14:P2-3` | `R6_H14` | P2 | Root Cause | `RC606-P2-07` | `RC6_06` | `[PRE-EXISTING]` | Broad `#[allow]` in `sim-cli` (`Instant` sub-claim corrected) |
| 24 | `R6_H14:P2-4` | `R6_H14` | P2 | Duplicate Merged | `RC606-P2-01` | `RC6_06` | `[REGRESSION]` | `cloud_sync.rs` / `meta_json.rs` validation gaps |
| 25 | `R6_H14:P2-5` | `R6_H14` | P2 | Root Cause | `RC606-P2-08` | `RC6_06` | `[PRE-EXISTING]` | `TTD_USER_DATA_DIR` ungated in retail builds |
| 26 | `R6_H14:P2-6` | `R6_H14` | P2 | Root Cause | `RC606-P2-09` | `RC6_06` | `[PRE-EXISTING]` | Packaged launch skips `steamRestartAppIfNecessary` |
| 27 | `R6_H14:P2-7` | `R6_H14` | P2 | Root Cause | `RC606-P2-10` | `RC6_06` | `[REGRESSION]` | `sim-control.js` emits `sim-ready` / falls through poisoned |
| 28 | `R6_H14:P2-8` | `R6_H14` | P2 | Root Cause | `RC606-P2-11` | `RC6_06`/`RC6_08` | `[PRE-EXISTING]` | Base64 save-slot IPC ~4× transient memory spike |
| 29 | `R6_H14:P2-9` | `R6_H14` | P2 | Duplicate Merged | `RC606-P1-05` | `RC6_06` | `[REGRESSION]` | DOS reserved stems, `Number.isFinite`, `readdirSync` |
| 30 | `R6_H14:P2-10` | `R6_H14` | P2 | Root Cause | `RC606-P2-12` | `RC6_06` | `[PRE-EXISTING]` | `soak` `p99: null` & `export-schemas` 3/88 wrappers |
| 31 | `R6_H14:P2-11` | `R6_H14` | P2 | **False Positive** | `FP-03` | — | — | Documented `SimHost::default()` seed fallback contract |
| 32 | `R6_H14:P2-12` | `R6_H14` | P2 | Root Cause | `RC606-P2-13` | `RC6_06` | `[PRE-EXISTING]` | `v2_check.py` `gate_banned()` missing §3.3 bans + LF |
| 33 | `R6_H14:P3-1` | `R6_H14` | P3 | Duplicate Merged | `RC606-P2-02` | `RC6_06` | `[REGRESSION]` | `finishQuit()` leaves `crash-recovery.ttd2.bak` |
| 34 | `R6_H14:P3-2` | `R6_H14` | P3 | Root Cause | `RC606-P3-02` | `RC6_06` | `[PRE-EXISTING]` | `rawBytes` prefix regex & dead `crash-recovery-saved` |
| 35 | `R6_H14:P3-3` | `R6_H14` | P3 | Root Cause | `RC606-P3-03` | `RC6_06` | `[PRE-EXISTING]` | `STEAM_STATE` mutex across FFI + `input.init` offline |
| 36 | `R6_H14:P3-4` | `R6_H14` | P3 | **False Positive** | `FP-02` | — | — | Blueprint §1.2:161 mandates `unsafe_code = "deny"` on `sim-wasm` |
| 37 | `R6_H14:P3-5` | `R6_H14` | P3 | Root Cause | `RC606-P3-04` | `RC6_06` | `[PRE-EXISTING]` | `sim-cli` 64-byte `is_step_request` & `powershell` RSS |
| 38 | `R6_H14:P3-6` | `R6_H14` | P3 | Root Cause | `RC606-P3-05` | `RC6_06` | `[PRE-EXISTING]` | Minor CSP / preload / `app-protocol` hardening |
| 39 | `R6_H14:P3-7` | `R6_H14` | P3 | Root Cause (Handoff) | `XCR-P3-01` | `RC6_08` | `[PRE-EXISTING]` | `GameMenuOverlay` `raw_len` vs `.ttd2` `byte_len` |
| 40 | `R6_H14:P3-8` | `R6_H14` | P3 | Root Cause | `RC606-P3-06` | `RC6_06` | `[PRE-EXISTING]` | Freshness scanner dirs (`TTD_ALLOW_PACKAGED_SMOKE` refuted) |
| 41 | `R6_H14:P3-9` | `R6_H14` | P3 | Root Cause | `RC606-P3-07` | `RC6_06` | `[PRE-EXISTING]` | `compare_v1_v2.py` Godot path, untimed `_run`, `"40960"` |
| 42 | `R6_H14:P3-10` | `R6_H14` | P3 | Root Cause (Handoff) | `XCR-P3-02` | `RC6_08` | `[PRE-EXISTING]` | `isWireResponse()` guard (LOC headroom in `RC606-P2-04`) |
| 43 | `R6_X04:P1-01` | `R6_X04` | P1 | Root Cause (Handoff) | `XCR-P1-02` | `RC6_08` | `[REGRESSION]` | `electron_client.ts` `onSimCrashed` hangs in-flight RPCs |
| 44 | `R6_X04:P1-02` | `R6_X04` | P1 | Duplicate Merged | `RC606-P1-02` | `RC6_06` | `[REGRESSION]` | Shutdown `writeAtomicFile` race (`sim-control.js:211-217`) |
| 45 | `R6_X04:P1-03` | `R6_X04` | P1 | Duplicate Merged | `RC606-P1-04` | `RC6_06`/`RC6_05` | `[REGRESSION]` | Manual save slots display `Y0` on Desktop restart |
| 46 | `R6_X04:P1-13` | `R6_X04` | P1 | **False Positive** | `FP-01` | — | — | `@electron/fuses/dist/index.js:54-61,136-151` handles `Contents/MacOS/Electron` |
| 47 | `R6_N17:P1-02` | `R6_N17` | P1 | Duplicate Merged | `XCR-P1-01` | `RC6_08` | `[REGRESSION]` | Crash-recovery port handoff + stale `.catch()` clobber |
| 48 | `R6_N17:P2-06` | `R6_N17` | P2 | Duplicate Merged | `RC606-P2-03` | `RC6_06`/`RC6_08` | `[REGRESSION]` | `possess_npc` missing in `sim-protocol.js` & `port_protocol_helpers.ts` |
| 49 | `R6_H17:F-02` | `R6_H17` | P1 | Duplicate Merged | `XCR-P1-01` | `RC6_08` | `[REGRESSION]` | Startup coalesced `SimReconnectInfo` dropped |
| 50 | `R6_H17:F-14` | `R6_H17` | P2 | Duplicate Merged | `XCR-P1-01` | `RC6_08` | `[REGRESSION]` | Unmatched restart port leak + `onPortRebind` steal |
| 51 | `R6_H17:F-27` | `R6_H17` | P3 | Duplicate Merged | `XCR-P3-02` | `RC6_08` | `[PRE-EXISTING]` | `electron_client.ts:77` `winOrigin === "null"` origin guard |
| 52 | `R6_N01:15` | `R6_N01` | P3 | Root Cause (Handoff) | `XCR-P3-03` | `RC6_01` | `[PRE-EXISTING]` | `bridge-types/dist/generated/*.d.ts` `NodeNext` `.js` imports |
