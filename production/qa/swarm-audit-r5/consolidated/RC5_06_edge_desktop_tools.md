# Round 5 Consolidated Root-Cause Audit — Lane RC5_06 (Edge, Desktop & Tooling)

RAW_INPUT: P0=7 P1=17 P2=22 P3=19
ROOT_CAUSES: P0=5 P1=6 P2=9 P3=9 FALSE_POSITIVES=1 DUPLICATES_MERGED=35

- **Lane Scope:** `v2/edge/**`, `v2/apps/desktop/**`, `v2/tools/**`, plus cross-boundary Desktop IPC/preload/port/error/persistence seams (`v2/apps/web/src/client/{electron_client,port_protocol,wasm_worker}.ts`, `v2/apps/web/src/vite-env.d.ts`, `v2/apps/web/src/ui/overlays/{game_menu_storage.ts,GameMenuOverlay.tsx}`, `v2/packages/bridge-types/**`).
- **Input Reports Interrogated (65 in-scope raw findings across 7 reports):**
  - Primary: `R5_N14.md` (23: P0=2, P1=6, P2=8, P3=7), `R5_H14.md` (22: P0=0, P1=4, P2=8, P3=10)
  - Cross-cutting: `R5_X04.md` (11: P0=5, P1=2, P2=3, P3=1), `R5_N17.md` (2: P1=2), `R5_H17.md` (4: P1=2, P2=1, P3=1), `R5_N06.md` (1: P1=1), `R5_N01.md` (2: P2=2)
  - Purely Web-owned seam observations (`R5-N17-P1-02`, `R5-H17-P2-6`, `R5-X04-P1-13`) verified live and routed under `## Cross-Crate Handoffs` without double-counting in `RAW_INPUT`.
- **Verification Method:** Direct line-by-line interrogation of every live source file in `v2/edge/**`, `v2/apps/desktop/**`, `v2/tools/**`, and v1 oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle\src\core\save\{save_binary_codec,save_store}.gd`); live read-only execution of `python -I v2/tools/v2_check.py --only sizes,banned,code-map,bridge-types-dist,locks --json`, `git diff -- v2/tests/sim-oracle-tests/tests/spike_s4.rs`, path/anchor/scanner/mtime Python checks. Zero `cargo`/`npm`/commits/repo mutations.

---

## Executive Summary

Interrogating all 65 raw findings against live files collapses them into **29 distinct verified root causes (5 P0, 6 P1, 9 P2, 9 P3)**, rejects **1 whole false positive** (`R5-H14-P3-06`: standalone `unsafe_code = "deny"` on FFI/WASM leaves is mandated by Blueprint §1.2) plus **4 partial false-positive sub-claims**, and merges **35 duplicates**.

**Five P0 blockers currently break Gate 4, legacy save migration, unpackaged desktop boot, crash recovery, and packaged verification:**
1. **`RC506-P0-01`:** `run_rust_mutation_gate.py` cannot catch *any* Rust mutant — RM2 and RM3 point at moved/deleted test targets, AND `RUST_ERROR_LINE_RE = (?m)^error:` misclassifies `cargo nextest`'s `error: test run failed` trailer as a compile error on all 4 Rust mutants (RM1/RM2/RM3/RM5).
2. **`RC506-P0-02`:** `export_godot_save_to_json.gd` assumes `SaveBinaryCodec.decode` returns `{"ok": true, "data": ...}`, when v1 returns the raw `Dictionary` directly (or `null`), failing 100% of valid `TTDB` saves and crashing on corrupt ones.
3. **`RC506-P0-03`:** Unpackaged Desktop relative paths from `dist/main/` are one `../` short across 4 files (`app-protocol.ts:37,60`, `steam-controller.ts:149`, `sim-process.js:58`), breaking `loadGameDataDir`, `app://assets/**`, `y200_prestate.json`, and `edge/` addon fallbacks.
4. **`RC506-P0-04`:** All compiled artifacts on disk (`dist/main`, `dist/preload`, `native/*.node`, `sim-wasm/pkg`, `web/dist`, `Ten Thousand Daos.exe`, `app.asar`, `build-manifest.json`, `rss-report.json`, `y200_prestate.ttd2`) predate Wave 11 (missing 7 split modules, 2 fuses, and carrying 7 parity failures in `y200_prestate.ttd2`).
5. **`RC506-P0-05`:** Crash-recovery coalesced handshake (`ipc-handlers.ts:131-136` + `main/index.ts:152-162`) posts `restarted: true` with the caller's `nonce`, which `electron_client.ts:92-94` discards before checking `portWaitersByNonce` (hanging 10 s against main's 15 s restart timer and leaking the `MessagePort`), while boot-time `ttd:sim-crashed` and unexpected `code === 0` exits are dropped.

---

## P0 — Critical / Release & Gate Blockers (5)

### `RC506-P0-01` — `run_rust_mutation_gate.py` unconditionally fails Gate 4 (RM2/RM3 obsolete test targets + `RUST_ERROR_LINE_RE` misclassifies `cargo nextest` failures as compile errors)
- **Merged Raw Inputs (3):** `R5-N14-P0-01`, `R5-H14-P1-01`, `R5-X04-P0-04`
- **Locations:**
  - `v2/tools/run_rust_mutation_gate.py:16-18,52,242-270,302-310,426-430`
  - Live test targets: `v2/crates/sim-world/tests/world_econ_auction_gp.rs:34`, `v2/crates/sim-story/tests/story_engine_events.rs:209`
- **True Root Cause:**
  1. **Nextest trailer misclassified as compile error (breaks RM1, RM2, RM3, RM5):** Line `52` defines `RUST_ERROR_LINE_RE = re.compile(r"(?m)^error:")`, checked inside `_is_compile_error("cargo_nextest", combined)` (`L302-310`). Whenever a Rust mutant causes a test assertion to fail, `cargo nextest` prints `error: test run failed` at column 0 on stderr. `_is_compile_error()` returns `True`, setting `test_turned_red = False` (`L429`) and `caught = False` (`L430`) even when the targeted invariant assertion genuinely catches the mutant.
  2. **RM2 wrong test binary (`L249-250`):** Invokes `--test world_econ_prune mutation_bug_5_rechecks_reserve_floor_at_settle_after_sect_clamp`. Wave 11 split `world_econ_prune.rs` and moved that test to `v2/crates/sim-world/tests/world_econ_auction_gp.rs:34`. `world_econ_prune` matches 0 tests (`nextest` exit code 4 → `baselineFailed=True`).
  3. **RM3 deleted test binary (`L266-267`):** Invokes `--test story_engine sworn_siblings_never_kill_each_other_in_arc_duels`. `v2/crates/sim-story/tests/story_engine.rs` no longer exists (split into `story_engine_events.rs` & `story_engine_stories.rs`; test lives at `story_engine_events.rs:209`). Cargo aborts with `error: no test target named 'story_engine'`.
  - *(Verified intact: all 5 mutation anchors match `count == 1` at `ledger/mod.rs:371`, `clearing_settle.rs:260`, `arcs.rs:540`, `esc_router.ts:79-100`, `save.rs:213`, and all 5 expected failure substrings match live test assertions including `spike_s4.rs:143-147` formatting `unexpected error: SaveCorrupt`.)*
- **Concrete Fix Spec:**
  1. Update `v2/tools/run_rust_mutation_gate.py:249` from `"world_econ_prune"` to `"world_econ_auction_gp"`, `L266` from `"story_engine"` to `"story_engine_events"`, and docstrings `L16-18`.
  2. Remove the overly broad `RUST_ERROR_LINE_RE = re.compile(r"(?m)^error:")` check from `_is_compile_error()` (`L52,302-310`); match explicit compile/target/linker diagnostics only (`error[E\d+]`, `error: could not compile`, `error: aborting due to`, `error: failed to compile`, `error: no test target named`, `error: no bin target named`, `linking with `) so `error: test run failed` and `error: process didn't exit successfully` are never treated as compile errors.
  3. Once fixed and verified 5/5 green, add `v2/tools/run_rust_mutation_gate.py` to `LOCKED_PATTERNS` in `v2/tools/v2_check.py:75-85` (per `RC506-P1-03`).

### `RC506-P0-02` — `export_godot_save_to_json.gd` is 100% broken on legacy `TTDB` binary saves
- **Merged Raw Inputs (1):** `R5-N14-P0-02`
- **Locations:**
  - `v2/tools/export_godot_save_to_json.gd:51-57`
  - v1 Oracle: `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\core\save\save_binary_codec.gd:177-218`, `src/core/save/save_store.gd:368-373`
- **True Root Cause:**
  `export_godot_save_to_json.gd:53-56` treats `_SaveBinaryCodec.decode(raw, _SaveStore.MAX_DECOMPRESSED_READ_BYTES)` as returning a result envelope `{"ok": bool, "data": Dictionary, "error": String}` and assigns it directly to a typed `var dec: Dictionary`. In the frozen v1 oracle (`save_binary_codec.gd:177-218`), `SaveBinaryCodec.decode(...) -> Variant` returns the **decoded save `Dictionary` directly** (no `"ok"`/`"data"` wrapper; see `save_store.gd:369-372`), or `null` on failure. Consequently:
  1. Every valid v1 `TTDB` v1/v2 save lacks an `"ok"` key, causing `bool(dec.get("ok", false))` to evaluate `false` and abort with `"TTDB decode failed: unknown"`.
  2. Every corrupt `TTDB` save returns `null`, crashing on typed assignment `var dec: Dictionary = null`.
  Because Blueprint §2.6 (LOCKED 2026-12-23) bans in-app `TTDB`/`TKV2` decoders inside `v2`, this breaks the sole legacy binary save migration path.
- **Concrete Fix Spec:**
  Replace `v2/tools/export_godot_save_to_json.gd:53-56` with:
  ```gdscript
  var dec: Variant = _SaveBinaryCodec.decode(raw, _SaveStore.MAX_DECOMPRESSED_READ_BYTES)
  if typeof(dec) != TYPE_DICTIONARY:
      return {"ok": false, "error": "TTDB decode failed (corrupt, unsupported, or exceeded 256 MiB cap)"}
  data = dec
  ```

### `RC506-P0-03` — Unpackaged Desktop relative paths from `dist/main/` are off-by-one (`../` short) across 4 files, plus packaged addon fallback traversal
- **Merged Raw Inputs (4):** `R5-N14-P1-01`, `R5-H14-P1-02`, `R5-H14-P3-01`, `R5-X04-P0-01`
- **Locations:**
  - `v2/apps/desktop/tsconfig.json:9-10` (`rootDir: "src"`, `outDir: "dist"` → compiled `__dirname` is `v2/apps/desktop/dist/main`, 5 levels below repo root, 4 levels below `v2/`)
  - `v2/apps/desktop/src/main/app-protocol.ts:37` (`../../../../assets` → missing `v2/assets`)
  - `v2/apps/desktop/src/main/app-protocol.ts:60` (`../../../tests/sim-oracle-tests/fixtures/y200_prestate.json` → missing `v2/apps/tests/...`)
  - `v2/apps/desktop/src/main/steam-controller.ts:142-155` (`L149`: `../../../edge/napi-steam/napi-steam.node` → missing `v2/apps/edge/...`; no `app.isPackaged` guard)
  - `v2/apps/desktop/src/main/sim-process.js:52-64` (`L58`: `../../../edge/napi-sim/napi-sim.node` → missing `v2/apps/edge/...`; no packaged guard)
- **True Root Cause:**
  After extracting main-process modules under `src/main/` (compiled to `dist/main/`), four unpackaged `path.resolve(__dirname, ...)` calls kept depth assumptions for `dist/` (one level shallower). Verified directly via `os.path.normpath` from `v2/apps/desktop/dist/main`: all four resolve to non-existent paths (`exists=False`). Unpackaged Electron launches fail `sim.loadGameDataDir()`, return 404 for every `app://assets/**` & `app://local/assets/**` request (portraits, audio, l10n `.po`), return `null` from `resolveY200FixturePath()` when `TTD_Y200_FIXTURE` is unset, and fail edge fallback loading if `apps/desktop/native/` is unstaged. Additionally, `resolveSteamAddonPath()` and `resolveSimAddonPath()` fall through to dev paths even in packaged builds if `resources/native/*.node` is missing. *(Verified correct: `app-protocol.ts:48` `../../../web/dist` → `v2/apps/web/dist`.)*
- **Concrete Fix Spec:**
  1. Fix the four unpackaged paths:
     - `app-protocol.ts:37`: `path.resolve(__dirname, "../../../../../assets")`
     - `app-protocol.ts:60`: `path.resolve(__dirname, "../../../../tests/sim-oracle-tests/fixtures/y200_prestate.json")`
     - `steam-controller.ts:149`: `path.resolve(__dirname, "../../../../edge/napi-steam/napi-steam.node")`
     - `sim-process.js:58`: `path.resolve(__dirname, "../../../../edge/napi-sim/napi-sim.node")`
  2. In `steam-controller.ts:142-155`, return immediately after checking `path.join(process.resourcesPath, "native", "napi-steam.node")` when `app.isPackaged` is true (never traversing outside `process.resourcesPath`); in `sim-process.js:52-64`, detect packaged `app.asar` execution (`__dirname.includes("app.asar")`) and restrict lookup strictly to `process.resourcesPath/native/napi-sim.node`.

### `RC506-P0-04` — All compiled Desktop, Native, WASM, Web, Packaged `.exe`/`app.asar`, `rss-report.json`, and `y200_prestate.ttd2` artifacts on disk are severely stale (predating Wave 11 + 7 parity failures in `y200_prestate.ttd2`)
- **Merged Raw Inputs (4):** `R5-X04-P0-03`, `R5-H14-P1-04`, `R5-N14-P2-08` *(plus stale `.ttd2` half of `R5-N06-P1-02`)*
- **Locations:**
  - `v2/apps/desktop/dist/main/` (max mtime `2026-12-25 00:20:36` vs `src/main/*` `02:51:58`)
  - `v2/apps/desktop/dist/preload/index.js` (`00:20:36` vs `src/preload/index.ts` `03:03:43`)
  - `v2/apps/desktop/native/{napi-sim,napi-steam}.node` (`2026-12-24 18:24:51` / `12:08:43`)
  - `v2/edge/sim-wasm/pkg/sim_wasm_bg.wasm` (`2026-12-24 18:55:44`) & `v2/apps/web/dist/index.html` (`2026-12-24 18:27:52`)
  - `v2/apps/desktop/dist/packed/{build-manifest.json,rss-report.json,win-unpacked/Ten Thousand Daos.exe,win-unpacked/resources/app.asar,win-unpacked/resources/fixtures/y200_prestate.ttd2}` (`2026-12-24 18:27:55–18:28:16`)
- **True Root Cause:**
  Wave 11 edited Rust crates, desktop `src/main/*`, `src/preload/index.ts`, packaging scripts, and `apps/web/src/*` without rebuilding/re-packing downstream binary and JS outputs:
  1. `dist/main/` contains only the pre-split 21,145 B `sim-process.js` and is completely **missing 7 Wave-11 split modules** (`ipc-handlers.js`, `save-slots.js`, `security.js`, `sim-control.js`, `sim-persistence.js`, `sim-protocol.js`, `smoke-runner.js`). `dist/main/app-protocol.js` still ships pre-Wave-11 code allowing `TTD_Y200_FIXTURE` in packaged mode and omitting hostname/symlink/method guards.
  2. `dist/packed/build-manifest.json` records only 3 fuses (`runAsNode`, `enableNodeCliInspectArguments`, `onlyLoadAppFromAsar`), missing `enableNodeOptionsEnvironmentVariable` and `grantFileProtocolExtraPrivileges` enforced by `verify_packaged_release.mjs:136-146`.
  3. `dist/packed/rss-report.json` uses the pre-Wave-11 schema, missing `exeBuildTime`, `displayInfo`, `seasonsTicked`, `livingAfterMenuFromEmpty`, `isRealGpu`, `renderChecks`, `peakPrivateWsTotalMiB`, `maxProcessTreePeakMiB`, and 4/10 required phases (`game_menu_from_empty`, `sect_step1`, `sect_step8`, `fight_after8`).
  4. `resources/fixtures/y200_prestate.ttd2` (`mtime` newer than `y200_prestate.json`, so preferred by `sim-control.js:123-130`) predates Wave 11 import normalizers and carries **7 parity defects** vs `y200_prestate.json`: un-normalized `provinces.buildings` arrays (705/705), un-remapped `markets[*].fields.classes[*]` keys (7/7), empty `ledger.pool_reserve_floors` (0/7), 4,941 phantom empty `npc_traits.coping` IDs, 21 raw arrays in `w_world_ledgers.eras`, 75 dead `cast_compacted` missing `level`/`tree_baseline`, and corrupted `rng_state` (see `RC506-P1-05`).
- **Concrete Fix Spec:**
  After landing code fixes (including `sim-state` compile fix from RC5_03, signed `rng_state` from `RC506-P1-05`/sim-session, and `RC506-P0-03`/`P0-05`), run a clean ordered rebuild:
  1. `node v2/apps/desktop/scripts/stage-native.mjs --release`
  2. Build `sim-wasm` (`wasm-pack` release-wasm)
  3. `pnpm --dir v2 --filter @ttd/bridge-types build` → `pnpm --dir v2 --filter web build` → `pnpm --dir v2 --filter desktop build`
  4. `pnpm --dir v2 --filter desktop pack:dir` (regenerating `app.asar`, `.exe` with 5 fuses, `build-manifest.json`, and `y200_prestate.ttd2`)
  5. `node v2/apps/desktop/scripts/smoke-packaged.mjs` → `node v2/apps/desktop/scripts/verify_packaged_release.mjs` (freshly regenerating `rss-report.json`).

### `RC506-P0-05` — Electron crash-recovery coalesced handshake deadlock (`restarted: true` + `nonce`), 10 s vs 15 s timeout mismatch, and boot-time `ttd:sim-crashed` / `code === 0` drop
- **Merged Raw Inputs (6):** `R5-X04-P0-02`, `R5-N14-P1-02`, `R5-H14-P1-03`, `R5-H14-P2-04`, `R5-N17-P1-01`, `R5-H17-P1-2` *(also covers silent `code === 0` exit aspect of `R5-N14-P2-03` & `R5-H14-P3-03`)*
- **Locations:**
  - Desktop main/preload: `v2/apps/desktop/src/main/ipc-handlers.ts:131-136`, `v2/apps/desktop/src/main/index.ts:142-164,242-258,295-305`, `v2/apps/desktop/src/preload/index.ts:112-143`
  - Web client seam: `v2/apps/web/src/client/electron_client.ts:22,92-112,165,339,354-369`, `v2/apps/web/src/ui/hud/use_world_session.ts:221-235`
- **True Root Cause:**
  Four interacting defects break crash-recovery handshakes and startup crash surfacing across the Electron main ↔ preload ↔ renderer boundary:
  1. **Coalesced port deadlock & leak:** When `ttd:request-sim-port(nonce)` arrives while `pendingRestartDelivery !== null` (crash during boot, reload, or React StrictMode Mount 2), `ipc-handlers.ts:131-136` coalesces it by saving `nonce` onto `pendingRestartDelivery` and returning `true`. When `sim-ready` fires, `flushPendingRestartPort()` (`main/index.ts:152-162`) posts `ttd:sim-port` with **`restarted: true`** and `nonce: pending.handshakeNonce`. However, `handleSharedSimPortMessage()` (`electron_client.ts:92-94`) immediately returns on `event.data["restarted"] === true` *before* checking `portWaitersByNonce.get(msgNonce)`. No `ElectronGameClient` exists yet to run `onPortRebind`, so the transferred `MessagePort` leaks unclosed and `acquireElectronSimPort()` hangs until timeout.
  2. **Timeout inversion:** Main's restart readiness timer is `15_000` ms (`main/index.ts:303`), exceeding the renderer's `DEFAULT_HANDSHAKE_TIMEOUT_MS = 10_000` ms (`electron_client.ts:22`), causing premature renderer rejection even if recovery succeeds at 11–14 s.
  3. **Silent `code === 0` unexpected exit:** In `main/index.ts:247-257`, if `simProcess` exits with `code === 0` while `!isQuitting`, `else if (pendingRestartDelivery !== null)` discards the pending port via `clearPendingRestartDelivery()` without sending `ttd:sim-crashed` (and when `pendingRestartDelivery === null`, `code === 0` neither restarts nor notifies the renderer), leaving the renderer hung.
  4. **Dropped boot-time `ttd:sim-crashed` & dead forwarder:** `preload/index.ts:127-143` registers a top-level `ipcRenderer.on("ttd:sim-crashed")` forwarding to `window.postMessage({ type: "ttd:sim-crashed" })` that has **0 listeners** in `v2/apps/web/src/**`; meanwhile `ElectronGameClient.connect()` (`electron_client.ts:354-369`) & `use_world_session.ts:230` subscribe to `window.ttdDesktop.onSimCrashed(...)` only *after* `acquireElectronSimPort()` resolves, dropping fatal double-crashes during boot until the 10 s timeout expires.
- **Concrete Fix Spec:**
  - **Desktop (`v2/apps/desktop/src/main/index.ts`, `preload/index.ts`):**
    1. In `child.on("exit")` (`index.ts:235-258`), whenever `!isQuitting` and either `code !== 0` (exhausted restarts) OR `pendingRestartDelivery !== null` (any exit code including `0` while a restart delivery is pending), always notify `targetWin.webContents.send("ttd:sim-crashed", ...)` before `clearPendingRestartDelivery()`. Treat any unexpected `code === 0` exit while `!isQuitting` identically to an unexpected crash (attempt the 1× restart or emit `ttd:sim-crashed`).
    2. Remove the dead `ipcRenderer.on(SIM_CRASHED_CHANNEL, ... window.postMessage ...)` listener at `preload/index.ts:127-143` (keep `desktopBridge.onSimCrashed`, or explicitly document and subscribe to it from `acquireElectronSimPort`).
  - **Web Client Half (see `## Cross-Crate Handoffs`):** Check `portWaitersByNonce.get(msgNonce)` before bailing on `restarted === true` in `electron_client.ts:92-112` (marking `claimedHandshakePorts.add(transferred)` and propagating `worldRestored`/`restoreError`), raise `DEFAULT_HANDSHAKE_TIMEOUT_MS` to `18_000` ms, subscribe to `onSimCrashed` inside `acquireElectronSimPort()`, and remove the ESLint-banned `as unknown as DesktopBridgeExtended` casts at `electron_client.ts:165,339`.

---

## P1 — High Severity / Persistence, Contracts & Gate Failures (6)

### `RC506-P1-01` — Desktop save persistence uses banned `SharedArrayBuffer` + main-thread blocking `Atomics.wait`, lacks `fsync` & `.bak`, and allocates before size caps
- **Merged Raw Inputs (3):** `R5-N14-P1-03`, `R5-H14-P2-01`, `R5-H14-P3-02` *(oversized base64 pre-check sub-item)*
- **Locations:**
  - `v2/apps/desktop/src/main/save-slots.ts:51-91,136-138,162`
  - `v2/apps/desktop/src/main/sim-persistence.js:1,16-53`
  - Contracts: Blueprint §2.6 (`tmp → fsync → rename + .bak (desktop)`), §3.2 (`Banned (CI): ... SharedArrayBuffer`), Wave 4 Spec §1.1, v1 `src/core/save/save_store.gd:337`
- **True Root Cause:**
  1. **Banned `SharedArrayBuffer` & main-thread stall:** Both `save-slots.ts:52-53` and `sim-persistence.js:17-18` implement `sleepSync(ms)` with `Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms)`. Blueprint §3.2 unconditionally bans `SharedArrayBuffer`, and calling `Atomics.wait` in `save-slots.ts` synchronously stalls Electron's main thread (blocking IPC, window events, and the 33 ms Steam pump for up to 160 ms per file / 320 ms per slot write).
  2. **Missing `fsync` and `.bak` rotation:** Neither `writeAtomicBytes()` (`save-slots.ts:56-91`) nor `writeAtomicFile()` (`sim-persistence.js:22-53`) calls `fsync`/`fsyncSync` on the temp fd before `rename`, nor retains a `.bak` fallback copy of the prior valid `.ttd2` save.
  3. **OOM before cap validation:** `readSaveSlot()` (`save-slots.ts:136-138`) executes `fs.readFileSync(ttd2Path)` *before* checking `raw.length > MAX_TTD2_FILE_BYTES`, and `writeSaveSlot()` (`save-slots.ts:162`) executes `Buffer.from(base64, "base64")` *before* checking `base64.length` against the 64 MiB encoded limit.
- **Concrete Fix Spec:**
  1. In `v2/apps/desktop/src/main/save-slots.ts`: convert `writeAtomicBytes` / `writeSaveSlot` to `async` `fs.promises` (`open` → `writeFile` → `sync()` → `close` → copy existing target to `${targetPath}.bak` → `rename` with `await new Promise((r) => setTimeout(r, delay))` backoff; zero `SharedArrayBuffer`/`Atomics.wait`). In `readSaveSlot()`, check `const st = fs.statSync(ttd2Path); if (st.size < 46 || st.size > MAX_TTD2_FILE_BYTES) return null;` before reading. In `writeSaveSlot()`, reject `base64.length > Math.ceil(MAX_TTD2_FILE_BYTES / 3) * 4 + 4` before `Buffer.from`.
  2. In `v2/apps/desktop/src/main/sim-persistence.js`: write via `openSync` → `writeSync` → `fsyncSync` → `closeSync`, rotate prior target to `${targetPath}.bak` before `renameSync`, and replace `SharedArrayBuffer`/`Atomics.wait` retry with an async `fs.promises` writer (or scheduled `setTimeout` retry in `utilityProcess`).

### `RC506-P1-02` — Desktop manual save-slot & Steamworks IPC unwired, `.meta.json` sidecar hides `autosave.ttd2` (violating Blueprint §2.6), and Electron `domainCode` error mismatch breaks deleting persisted slots
- **Merged Raw Inputs (6):** `R5-N14-P1-04`, `R5-X04-P0-05`, `R5-N17-P1-03`, `R5-H17-P1-1`, `R5-H17-P3-2` *(plus `autosave.ttd2` sidecar aspect of `R5-H14-P3-02`)*
- **Locations:**
  - Desktop: `v2/apps/desktop/src/main/save-slots.ts:94-195`, `v2/apps/desktop/src/main/sim-persistence.js:108-110`, `v2/apps/desktop/src/main/sim-protocol.js:228-239`, `v2/apps/desktop/src/main/ipc-handlers.ts:70-115`, `v2/apps/desktop/src/preload/index.ts:79-101,164-194`
  - Cross-crate seams: `v2/apps/web/src/vite-env.d.ts:10-18`, `v2/apps/web/src/ui/overlays/{game_menu_storage.ts,GameMenuOverlay.tsx:272,532}`, `v2/apps/web/src/client/{port_protocol.ts:48-51,142-158,wasm_worker.ts:294-303}`, `v2/crates/sim-session/src/save.rs:36-46`
- **True Root Cause:**
  1. **Disconnected Desktop IPC (0 renderer callers):** `preload/index.ts` and `ipc-handlers.ts` expose `listSaveSlots`, `readSaveSlot`, `writeSaveSlot`, `deleteSaveSlot`, `verifyCloudSaves`, `pollSteamInput`, `unlockAchievement`, and `isOverlayActive`, yet repo-wide search of `v2/apps/web/src/**` confirms **0 callers** for all 8 methods (and `vite-env.d.ts:10-18` omits all 9 methods including `quit`). Manual saves on Desktop persist strictly to browser OPFS/`localStorage` (`game_menu_storage.ts`), never reaching `userData/saves/`, so Steam Auto-Cloud and `steam_cloud_verify_and_sync()` never verify or sync player manual saves.
  2. **Sidecar contract mismatch hiding `autosave.ttd2`:** `sim-persistence.js:109` writes `userData/saves/autosave.ttd2` without a `.meta.json` sidecar, whereas `save-slots.ts:102` (`listSaveSlots`) enumerates strictly `*.meta.json` files — making crash-recovery/periodic autosaves invisible and contradicting Blueprint §2.6 (`uncompressed meta JSON (slot card — no sidecar!)`). *(Note: `sim-session/src/save.rs:36-46` `SaveMeta` currently stores `{schema_version, season, seed, label}` without `year`; adding `#[serde(default)] pub year: i32` to `SaveMeta` lets `save-slots.ts` read complete slot cards directly from `.ttd2` bytes `[46 .. 46 + meta_len]`.)*
  3. **Electron vs WASM `domainCode` wire-error loss:** `sim-protocol.js:228-239` emits `{ code: "invalid_command", domainCode: rawCode, message }`, while `wasm_worker.ts:294-303` emits `{ code: domainCode, message }`. `port_protocol.ts:48-51,148-155` drops `raw.domainCode` whenever `code === "invalid_command"`, turning Electron `slot_not_found` into `"invalid_command"` and causing `GameMenuOverlay.tsx:272` to refuse deleting prior-session save slots (and breaking `not_at_pinnacle` at `GameMenuOverlay.tsx:532`).
- **Concrete Fix Spec:**
  - **Desktop (`v2/apps/desktop/src/main/save-slots.ts`):** Rewrite `listSaveSlots()` to enumerate `*.ttd2` files, read only the 46-byte header + `[46 .. 46 + meta_len]` uncompressed JSON metadata (bounded `<= 4 MiB`), derive `slot_id` from stem, `byte_len` from `stat.size`, `is_autosave` from `slot_id === "autosave" || slot_id.startsWith("autosave_")`, and `year` from `meta.year` (falling back to parsing `"Year N"` in `meta.label` for older files). Stop writing `.meta.json` sidecars in `writeSaveSlot()` (still clean up legacy `.meta.json` on `deleteSaveSlot()`).
  - **Web & `sim-session` Halves (see `## Cross-Crate Handoffs`):** Add the 9 missing methods to `DesktopBridge` in `vite-env.d.ts`, wire `game_menu_storage.ts` to prefer `window.ttdDesktop.*SaveSlot` on Desktop (and wire Steam Input/achievement/overlay hooks), preserve `domainCode` in `port_protocol.ts` & `window_runtime.ts` (unifying `wasm_worker.ts` to `{ code: "invalid_command", domainCode }`), and add `#[serde(default)] pub year: i32` to `SaveMeta` (`sim-session/src/save.rs:36-46`).

### `RC506-P1-03` — `v2_check.py` live gate RED (`banned` 11 violations + `locks` `spike_s4.rs`) and `--ci` / `bridge-types-dist` / `gate_banned` / `LOCKED_PATTERNS` coverage gaps
- **Merged Raw Inputs (4):** `R5-N14-P1-05`, `R5-H14-P2-02`, `R5-X04-P1-01`, `R5-N01-P2-1` *(plus `bridge-types-dist` omission from `R5-H14-P3-10` & lock gap from `R5-N14-P2-05`)*
- **Locations:**
  - `v2/tools/v2_check.py:75-85,102-110,206-260,290-309,521,570-578`
  - Live failures verified by `python -I v2/tools/v2_check.py --only sizes,banned,code-map,bridge-types-dist,locks --json` (exit `1`):
    - 11 unapproved `#[allow(clippy::too_many_arguments)]` in `v2/crates/`
    - Locked file dirty: `v2/tests/sim-oracle-tests/tests/spike_s4.rs:49`
    - Stale binding doc: `v2/packages/bridge-types/{src,dist}/generated/ViewReq.{ts,d.ts}` vs `v2/crates/sim-api/src/view.rs:51-52`
- **True Root Cause:**
  1. **Live `banned` RED (11 violations in `v2/crates/`):** Wave 11 added `#[allow(clippy::too_many_arguments)]` to 11 crate functions (`sim-rules/src/text/bilingual.rs:199`, `sim-session/src/host_views.rs:34`, `sim-session/src/views/fight_compile_loadout.rs:229,577`, `sim-world/src/auctions/{bidding_lots.rs:15,house_lots.rs:16}`, `sim-world/src/demographics/s2_intake.rs:172`, `sim-world/src/economy/market_ops_quote.rs:135`, `sim-world/src/provinces/provinces_events.rs:162`, `sim-world/src/sects/members.rs:541`, `sim-world/src/ties/ties_ops_debt_feud.rs:54`), none in `APPROVED_CLIPPY_ALLOWS`. *(Refactors routed to Cross-Crate Handoffs.)*
  2. **Live `locks` RED:** Uncommitted `+..FrontendBlock::default()` edit in locked `v2/tests/sim-oracle-tests/tests/spike_s4.rs:49` without `ALLOW_LOCK_EDIT=1`.
  3. **`bridge-types-dist` omitted from `--ci` + stale `ViewReq.{ts,d.ts}`:** `gate_bridge_types_dist` (`v2_check.py:290-309`) is registered at `L521` but omitted from both `args.ci` (`L570-574`) and fast mode (`L576`), and checks only `mtime`. Meanwhile `ViewReq.{ts,d.ts}` is stale relative to `sim-api/src/view.rs:51-52` (will trip `ts-rs-drift`).
  4. **Blueprint §5.4 `--ci` omissions (`L570-574`):** `--ci` runs 11 gates and omits `cargo deny check`, `sim-cli validate-data` (88-JSON roundtrip), and schema drift verification.
  5. **Unlocked gate scripts (`L75-85`):** `LOCKED_PATTERNS` omits `v2/tools/run_rust_mutation_gate.py` (deferred per comment `L72-73`) and `v2/tools/v2_check{,_scanners,_codemap}.py`.
  6. **Static ban blind spots (`L102-110,223-260`):** `gate_banned()` omits `SharedArrayBuffer`, `nodeIntegration:\s*true`, `as\s+unknown\s+as`, `@ts-nocheck`, `#[cfg_attr(..., allow(clippy::...))]`, checks only `\bipcRenderer\.sendSync\b` instead of `\.\s*sendSync\s*\(` (`eslint.config.mjs:11-15`), scans `Cargo.toml` only for `slotmap` (omitting `deny.toml` bans `zstd*`, `openssl*`, `getrandom`, `rand`, `tsify*`, `tokio`, `chrono`), and calls `scan_rust(raw, blank_comments=True, blank_strings=False)` (`L228`), which risks false positives on Rust string literals. Live scan confirmed 2 `SharedArrayBuffer` files (`save-slots.ts`, `sim-persistence.js`) and 10 `as unknown as` occurrences in `v2/apps/web/` currently bypass `gate_banned()`.
- **Concrete Fix Spec:**
  1. Add `"bridge-types-dist"`, `"cargo-deny"`, and `"validate-data"` to `args.ci` (`v2_check.py:570-574`), and add `v2/tools/run_rust_mutation_gate.py` (post-`RC506-P0-01`) + `v2/tools/v2_check*.py` to `LOCKED_PATTERNS`.
  2. Extend `gate_banned()` to detect `SharedArrayBuffer`, `nodeIntegration\s*:\s*true`, `as\s+unknown\s+as`, `@ts-nocheck`, `\.\s*sendSync\s*\(`, `cfg_attr\([^)]*\b(?:allow|expect)\s*\(`, and `deny.toml` banned crate names in `Cargo.toml`; pass `blank_strings=True` to `scan_rust` for code-token checks (`slotmap`, `Buffer::from_external`, `HashMap`/`HashSet`, `allow`/`expect`/`ignore`).
  3. Resolve live workspace blockers via Cross-Crate Handoffs: refactor the 11 Rust functions to use parameter structs, commit `spike_s4.rs:49` under authorized `ALLOW_LOCK_EDIT=1`, and re-export + rebuild `@ttd/bridge-types` `ViewReq.{ts,d.ts}`.

### `RC506-P1-04` — `v2_check_scanners.py` blanks executable `${...}` template-literal expressions and desyncs on nested backticks
- **Merged Raw Inputs (2):** `R5-N14-P2-05`, `R5-H14-P2-08` *(plus JS `${...}` half of `R5-X04-P1-01`)*
- **Locations:** `v2/tools/v2_check_scanners.py:189-203`
- **True Root Cause:**
  `strip_js_comments_and_strings()` handles `` ` `` in the same flat quote loop as `"` and `'`, blanking everything until the next unescaped `` ` ``. Verified directly against live `strip_js_comments_and_strings`:
  - `'const s = `${ipcRenderer.sendSync("x")} and ${foo as any}`;'` → `'const s =                                                 ;'` — 100% of interpolated executable code is erased, allowing banned patterns inside `${...}` to evade `v2_check.py --only banned`.
  - `` 'const s = `a ${`b`} c`; const y = foo as any;' `` → `'const s =       b     ; const y = foo as any;'` — nested backtick `` `b` `` closes the outer template literal prematurely, flipping string/code state.
- **Concrete Fix Spec:**
  Maintain a template-literal stack (`template_brace_depths: list[int]`) in `strip_js_comments_and_strings()`: inside a template literal, blank characters until unescaped `` ` `` (pop) or `${` (push brace depth `1`, blank `${`, and resume normal JS scanning). While `template_brace_depths` is non-empty, increment on `{`, decrement on `}`, and when depth reaches `0`, resume template-text blanking until the closing `` ` `` (preserving `prev_sig`/`prev_word` accurately for regexes inside `${...}`). Add regression tests for both single and nested template literals.

### `RC506-P1-05` — `sim-cli import-save --ttd2-bench` corrupts negative signed Godot `i64` `rng_state` to `0` and exits `0` over the 100 ms budget
- **Merged Raw Inputs (1):** `R5-N06-P1-02` *(`sim-cli` signed `rng_state` half; plus `--ttd2-bench` budget exit-code half of `R5-N14-P2-04`)*
- **Locations:**
  - `v2/edge/sim-cli/src/main.rs:429,479-495`
  - Paired `sim-session` sites (routed to Cross-Crate Handoffs): `v2/crates/sim-session/src/host.rs:231`, `v2/crates/sim-session/src/save_world.rs:224`
  - Live fixture evidence: `v2/tests/sim-oracle-tests/fixtures/y200_prestate.json` (`rng_state = "-936830831940579812"`)
- **True Root Cause:**
  1. **Signed `i64` `rng_state` corruption:** Godot's `RandomNumberGenerator.state` serializes as a signed 64-bit decimal integer (negative whenever bit 63 is set — 50% of all saves, including `y200_prestate.json` at `"-936830831940579812"`). `sim-cli/src/main.rs:429` runs `imported.session.rng_state.parse::<u64>().unwrap_or(0)`, silently turning every negative `rng_state` into `0` during `--ttd2-bench`! (The identical bug in `host.rs:231` caused `pack-dir.mjs:266` to bake a reset `GodotPcg32::from_seed(11)` state into `y200_prestate.ttd2`.)
  2. **Un-gated 100 ms budget exit code:** `run_import_save()` (`main.rs:479-495`) reports `under_100ms_encode` and `under_100ms_decode` booleans inside `ttd2_bench` but always leaves top-level `"ok": true`, so `main()` (`L156`) exits `0` even when encode or decode exceeds the 100 ms Blueprint §7 hard budget.
- **Concrete Fix Spec:**
  1. Add a shared helper `parse_godot_u64(raw: &str) -> Option<u64>` (`raw.parse::<u64>().ok().or_else(|| raw.parse::<i64>().ok().map(|v| v as u64))`) and use it at `v2/edge/sim-cli/src/main.rs:429` (returning `Err` instead of `.unwrap_or(0)` when non-empty and unparseable).
  2. In `run_import_save()` (`L479-495`), add `--enforce-budget` (or set top-level `"ok"` to `encode_ms <= 100.0 && decode_ms <= 100.0` when `--ttd2-bench` is passed) so CI and `compare_v1_v2.py` fail automatically on latency regressions.

### `RC506-P1-06` — `compare_gates.py`, `verify_packaged_release.mjs`, and `measure_desktop_rss.mjs` fail to enforce required freshness, numeric RSS/soak/TTD2 ceilings, and parity completeness
- **Merged Raw Inputs (3):** `R5-N14-P1-06`, `R5-X04-P1-02`, `R5-H14-P2-06` *(plus `parity.nextest_workspace` gap from `R5-H14-P2-07` & `maxProcessTreePeakMiB` gap from `R5-N14-P3-04`)*
- **Locations:**
  - `v2/tools/compare_gates.py:39-152`
  - `v2/apps/desktop/scripts/verify_packaged_release.mjs:460-493`
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs:493`
- **True Root Cause:**
  1. **Missing `.exe` silently passes freshness:** `compare_gates.py:46-65` nests all `writtenAt`/`exeBuildTime` checks inside `if exe_path.is_file():` — if `Ten Thousand Daos.exe` is missing (or on macOS/Linux), freshness adds 0 failure reasons.
  2. **Source staleness ignored:** Both `compare_gates.py:46-71` and `verify_packaged_release.mjs:460-493` compare `rss-report.json` only against packed `win-unpacked/` files, never against max source mtime under `v2/apps/desktop/src`, `v2/apps/web/src`, `v2/crates`, or `v2/edge` — allowing an 8.5 h stale `.exe` to pass whenever `rss-report.json` is regenerated against it.
  3. **Missing numeric RSS / peak WS checks:** `validate_desktop_rss_report()` (`compare_gates.py:39-109`) never checks `peakTotalMiB <= 1400.0` or `budgetMiB <= 1400.0` directly (blindly trusting `rss_report.get("ok") is True`). Meanwhile `measure_desktop_rss.mjs:493` gates only instantaneous sampled `peakSample.totalMiB <= 1400`, leaving transient inter-sample `PeakWorkingSet64` spikes (`maxProcessTreePeakMiB`) un-gated.
  4. **Missing soak wall-time, TTD2 latency, and parity zero-pending gates:** `collect_failed_gates()` (`compare_gates.py:116-152`):
     - checks `soak.ok` (which in `soak_cmd.rs:172` reflects only the 35 correctness checks, NOT Blueprint §7 wall-time budgets `off <= 2.0 s`, `compact <= 5.0 s`, `full_6000 <= 15.0 s`);
     - never checks `v2_ttd2_import.ttd2_bench.under_100ms_{encode,decode} is True`;
     - never checks `coverage_summary_counts.v2_pending_suites == 0`, `query_map_v2_counts.pending == 0`, or `l10n_po.{en,vi}.empty_msgstr == 0`;
     - at `L151-152` (`if ws.get("ok") is False or (ws.get("failed") or 0) > 0:`), silently treats a missing/empty `parity.nextest_workspace` (`ok is None`) as PASS.
- **Concrete Fix Spec:**
  1. In `compare_gates.py:46-109`: resolve platform executable name (`win-unpacked/Ten Thousand Daos.exe` vs `linux-unpacked`/`darwin-unpacked`), append a failure reason when missing, compare packed artifacts against max source mtime across `v2/{apps/desktop/src,apps/web/src,crates,edge}`, and explicitly assert `peakTotalMiB <= 1400.0` and `budgetMiB <= 1400.0`. Mirror the source-mtime freshness check in `verify_packaged_release.mjs:460-493`.
  2. In `compare_gates.py:116-152`: enforce soak wall-time ceilings (`off <= 2.0`, `compact <= 5.0`, `full_6000 <= 15.0`), `ttd2_bench.under_100ms_encode is True` and `under_100ms_decode is True`, `v2_pending_suites == 0`, `query_map_v2_counts.pending == 0`, `l10n_po.{en,vi}.empty_msgstr == 0`, and `ws.get("ok") is not True`.
  3. In `measure_desktop_rss.mjs:493`: gate or explicitly budget `maxProcessTreePeakMiB` alongside `peakSample.totalMiB` so transient working-set spikes cannot silently breach memory limits.

---

## P2 — Medium Severity / Protocol, Lifecycle, Packaging & Tooling Defects (9)

### `RC506-P2-01` — `steam-controller.ts` callback timer fails to stop on combined JS+Rust `panicCount >= 3`, permits post-`dispose()` native calls, and leaves `status` stale
- **Merged Raw Inputs (2):** `R5-N14-P2-01`, `R5-H14-P2-03`
- **Locations:** `v2/apps/desktop/src/main/steam-controller.ts:305-393` *(also pre-release note `v2/apps/desktop/src/main/index.ts:29-33`)*
- **True Root Cause:**
  1. Inside `startPump()`'s `setInterval` `try` branch (`steam-controller.ts:318`), the circuit breaker checks only `if (lastCallbackResult?.disabled && timer !== null)`, omitting `panicCount >= STEAM_MAX_CALLBACK_PANICS` (checked at `L305` and `L323`). If JS throws once (`jsPanicCount = 1`) and Rust catches 2 panics (`res.panicCount = 2`, `res.disabled = false`), combined `panicCount` reaches `3`, yet the 33 ms interval never stops.
  2. `verifyCloudSaves`, `pollInput`, `unlockAchievement`, and `isOverlayActive` (`L338-378`) do not check `disposed` (or `!mutableStatus.available` for live-only queries) before calling into `napi-steam.node`.
  3. `dispose()` (`L379-392`) sets `disposed = true` and calls `loaded.steamShutdown()`, but never updates `mutableStatus` (`available` stays `true`, `mode` stays `"steam"`).
  *(Note: `resolveSteamAddonPath()` packaged isolation is fixed under `RC506-P0-03`; `STEAM_APP_ID = 0` at `index.ts:29-33` is expected pre-AppID and must be set to the retail Steam App ID before shipping.)*
- **Concrete Fix Spec:**
  Check `(lastCallbackResult?.disabled || panicCount >= STEAM_MAX_CALLBACK_PANICS)` at `steam-controller.ts:318`; guard `pollInput`/`unlockAchievement`/`isOverlayActive` with `if (disposed || !mutableStatus.available)` and `verifyCloudSaves` with `if (disposed)`; call `disableStatus("Steam shut down")` inside `dispose()`.

### `RC506-P2-02` — `sim-process.js` & `sim-protocol.js` transport parity & large-envelope bugs (`READ_ONLY_COMMANDS` busy-gate, `WORLD_REPLACE_COMMANDS` 5-vs-9 drift, `> 16 KiB` tail-regex hazard)
- **Merged Raw Inputs (4):** `R5-N14-P2-02`, `R5-H14-P2-05`, `R5-X04-P2-01`, `R5-H17-P2-4`
- **Locations:**
  - `v2/apps/desktop/src/main/sim-process.js:198-224`
  - `v2/apps/desktop/src/main/sim-protocol.js:13-25,49,93-197`
  - Compare: `v2/apps/web/src/client/wasm_worker.ts:118-125,254`, `v2/apps/web/src/ui/shell/session_ops.ts:22-32`, `v2/apps/web/src/client/port_protocol.ts:248-259`
- **True Root Cause:**
  1. **`READ_ONLY_COMMANDS` busy-gate divergence:** `sim-process.js:198-200` only exempts `NON_SIM_UI_COMMANDS` during an active multi-step run, rejecting `READ_ONLY_COMMANDS` (`ping`, `save_snapshot`, `replay_spectator_fight`) with `{ code: "busy" }`, whereas `wasm_worker.ts:254` permits `!isReadOnlyCommand && !isUiCommand`.
  2. **`WORLD_REPLACE_COMMANDS` 5-vs-9 drift:** `sim-protocol.js:14-20` lists only 5 commands (and its comment at `L13` falsely claims it mirrors `@ttd/bridge-types`, which exports no such constant), missing `succeed_life`, `set_observer_mode`, `end_playthrough`, `finalize_sandbox_death` present in `session_ops.ts:22-32`. Those 4 lifecycle commands fail with `busy` instead of cancelling active runs and skip immediate crash-recovery snapshots.
  3. **`> 16 KiB` tail-regex misclassification:** `PortRpcSession.post()` (`port_protocol.ts:248-259`) strips `payloadJson` and never sends `commandKind` on the wire frame. When a `> 16 KiB` command payload places `command.kind` past byte 512, `scanTailForCommandKind()` (`sim-protocol.js:93-111`) grabs the *last* match of `ANY_KIND_SLUG_RE` (`/"kind"\s*:\s*"([a-z0-9_]+)"/g`) in the last 512 bytes — susceptible to matching nested entity/payload `"kind"` strings inside `import_godot_json` or `load_game_data_files`. And if an input-bytes-only `> 16 KiB` envelope puts `"locale"` before `"kind":"command"`, both prefix and tail regexes fail, returning `{ isCommand: false, cmdKind: null }` and bypassing busy/revision/dirty/recovery guards.
- **Concrete Fix Spec:**
  1. Exempt `READ_ONLY_COMMANDS` alongside `NON_SIM_UI_COMMANDS` at `sim-process.js:200`.
  2. Add the 4 missing lifecycle commands to `WORLD_REPLACE_COMMANDS` in `sim-protocol.js:14-20` (and export one canonical 9-element `WORLD_REPLACE_COMMANDS` from `@ttd/bridge-types` for `sim-protocol.js`, `wasm_worker.ts`, and `session_ops.ts`).
  3. Pass explicit `commandKind` on `SimPortWireRequest` from `PortRpcSession.post()` (`port_protocol.ts` — Web Handoff) so `readEnvelopeMeta()` uses `hintCommandKind` directly and never relies on `ANY_KIND_SLUG_RE` tail guessing.

### `RC506-P2-03` — `sim-process.js` `recordStepCompletion` calendar drift & `sim-control.js` unconditional `y200_prestate.ttd2` shadowing without JSON fallback
- **Merged Raw Inputs (1):** `R5-N14-P2-03` *(plus `lastYear` aspect of `R5-H14-P2-05`)*
- **Locations:**
  - `v2/apps/desktop/src/main/sim-process.js:173-185`
  - `v2/apps/desktop/src/main/sim-control.js:123-155`
- **True Root Cause:**
  1. `recordStepCompletion(value)` (`sim-process.js:173-176`) never calls `syncCalendar(value.year, value.season)`: it leaves `lastYear` stale/null and sets `lastAbsSeason = lastAbsSeason !== null ? lastAbsSeason + 1 : lastSeason` (omitting `year * 4`). If `step()` runs before any `syncCalendar()`, `lastAbsSeason` becomes e.g. `2`; the subsequent `pass_season` at `year=1201, season=3` computes `computeSeasonDelta(2, 1201, 3) = 4805` seasons.
  2. `sim-control.js:123-131` unconditionally prefers hardcoded sibling `"y200_prestate.ttd2"` whenever its mtime `>= targetPath`'s mtime, even if `TTD_Y200_FIXTURE` overrides `targetPath` to a different `.json` filename in the same directory; and if `sim.loadTtd2Bytes(...)` returns `{ ok: false }`, it aborts with an error instead of falling back to `sim.importGodotJsonBytes(targetPath)`.
- **Concrete Fix Spec:**
  1. Call `syncCalendar(value.year, value.season)` inside `recordStepCompletion(value)` at `sim-process.js:173-176`.
  2. In `sim-control.js:123-155`, derive sibling `.ttd2` from `targetPath` (`path.join(path.dirname(targetPath), `${path.basename(targetPath, ".json")}.ttd2`)` only when `targetPath.endsWith(".json")`), and fall back to `sim.importGodotJsonBytes(fs.readFileSync(targetPath))` whenever `.ttd2` load returns non-ok.

### `RC506-P2-04` — Production desktop packaging unconditionally bundles 27 MiB Y200 test fixtures + `ttd:import-y200-fixture` IPC, and `electron-builder.yml` fixture path mismatches `pack-dir.mjs`
- **Merged Raw Inputs (1):** `R5-X04-P2-02` *(plus packaged fixture sub-item of `R5-N14-P3-01`; `loadGameDataDir` sub-claim refuted below)*
- **Locations:**
  - `v2/apps/desktop/scripts/pack-dir.mjs:252-289`
  - `v2/apps/desktop/electron-builder.yml:35-39`
  - `v2/apps/desktop/src/main/ipc-handlers.ts:139-169`, `v2/apps/desktop/src/main/app-protocol.ts:207-214`
- **True Root Cause:**
  1. `pack-dir.mjs:252-289` unconditionally stages 22.1 MiB `y200_prestate.json` + 5.1 MiB `y200_prestate.ttd2` into packaged `resources/fixtures/`, and both `app-protocol.ts:207-214` and `ipc-handlers.ts:139-169` expose `/fixtures/y200_prestate.json` and `ttd:import-y200-fixture` in packaged builds without a retail/smoke build gate.
  2. `electron-builder.yml:35-39` configures `extraResources` to copy `y200_prestate.ttd2` from `../../tests/sim-oracle-tests/fixtures`, where `y200_prestate.ttd2` does not exist (`pack-dir.mjs:275` writes it directly into `resources/fixtures/`).
- **Concrete Fix Spec:**
  Gate fixture staging in `pack-dir.mjs` behind an explicit `--with-smoke-fixtures` CLI flag (enabled for CI/RSS verification, omitted for Steam retail builds), reject `ttd:import-y200-fixture` & `/fixtures/y200_prestate.json` when packaged unless the fixture is intentionally present (or `TTD_ALLOW_PACKAGED_SMOKE === "1"`), and align `electron-builder.yml:35-39` to omit test fixtures in retail config.

### `RC506-P2-05` — `win-process-rss.mjs` mislabels Private Commit (`PrivateMemorySize64`/`PrivatePageCount`) as Private Working Set (`privateWsBytes`/`privateWsMiB`)
- **Merged Raw Inputs (1):** `R5-X04-P2-05`
- **Locations:**
  - `v2/apps/desktop/scripts/win-process-rss.mjs:3,16,45-53,71,84,92-105`
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs:499,527`
- **True Root Cause:**
  `win-process-rss.mjs:45,49` reads `Get-Process.PrivateMemorySize64` and `Win32_Process.PrivatePageCount` — both report Windows **Private Commit Charge** (virtual committed bytes, including paged-out pages, which can exceed physical Working Set), NOT Private Working Set (`WorkingSetPrivate`). Emitting them under `privateWsBytes` / `privateWsMiB` / `privateWsTotalMiB` / `peakPrivateWsTotalMiB` misrepresents the memory telemetry in RSS reports.
- **Concrete Fix Spec:**
  Either query real Private Working Set via `\Process(*)\Working Set - Private` / `Win32_PerfFormattedData_PerfProc_Process.WorkingSetPrivate` (matching PID via `IDProcess`), OR rename the fields honestly to `privateCommitBytes` / `privateCommitMiB` / `privateCommitTotalMiB` / `peakPrivateCommitTotalMiB` across `win-process-rss.mjs`, `measure_desktop_rss.mjs`, and `compare_gates.py`.

### `RC506-P2-06` — `sim-cli export-schemas` covers only 3 metadata wrapper schemas (0 of 88 active data DTOs)
- **Merged Raw Inputs (1):** `R5-N14-P2-04` *(`export-schemas` half)*
- **Locations:**
  - `v2/edge/sim-cli/src/main.rs:346-378`
  - `v2/schemas/{active_file_summary,game_data,w_meta_anchors}.schema.json`
- **True Root Cause:**
  `run_export_schemas()` exports only `GameData`, `WMetaAnchors`, and `ActiveFileSummary`. Direct inspection of `v2/schemas/game_data.schema.json` (110 lines, 3,028 B) confirms it defines only 4 metadata summary properties (`version`, `w_meta`, `active_file_count`, `active_files`) and zero schemas for any of the 88 active game-data JSON files under `assets/data/`.
- **Concrete Fix Spec:**
  Derive `schemars::JsonSchema` on the typed top-level data DTO structs in `sim-data` and export per-stem Draft 2020-12 JSON Schemas from `run_export_schemas()` (plus add schema-drift checking to `v2_check.py --ci`), or explicitly document the metadata-only scope as a Blueprint deviation.

### `RC506-P2-07` — `compare_preview.py` launches frozen oracle Godot without `TTD_DISABLE_DATA_CACHE=1` / isolated `user://` and captures `1280x720` WASM only
- **Merged Raw Inputs (1):** `R5-N14-P2-06`
- **Locations:** `v2/tools/compare_preview.py:137-169,365-400,673`
- **True Root Cause:**
  1. `_capture_v1_godot()` (`L156`) calls `_run(cmd, timeout=240, check=False)` with `env=None`, omitting `TTD_DISABLE_DATA_CACHE=1` and an isolated `APPDATA`/`user://` directory required by Blueprint §5.1 whenever running `../my-game-oracle`.
  2. Resolution is hardcoded to `1280x720` (`L145,150,391,673`) and v2 captures Playwright WASM only, omitting `1920x1080` and packaged Electron captures required by Wave 5 Spec §3 Lane 5B (`wave4-5-spec.md:174`).
- **Concrete Fix Spec:**
  Pass `env={**os.environ, "TTD_DISABLE_DATA_CACHE": "1", "APPDATA": str(tmp_appdata)}` (cleaning up temp `APPDATA` in `finally:`) to `_capture_v1_godot()`, add `--res` supporting both `1280x720` and `1920x1080`, and add an optional `--electron` capture target against packaged `Ten Thousand Daos.exe`.

### `RC506-P2-08` — `compare_v1_v2.py` aborts on first failing subcommand (suppressing reports) and computes apples-to-oranges 200-fight speedup
- **Merged Raw Inputs (2):** `R5-N14-P2-07`, `R5-H14-P2-07` *(200-fight timing half)*
- **Locations:**
  - `v2/tools/compare_v1_v2.py:167-187,378-445,543,562`
  - `v2/tools/compare_gates.py:307`
  - `v2/edge/sim-cli/src/fight_batch_cmd.rs:34-43` → `v2/crates/sim-session/src/soak_runner_ratings.rs:514-565`
- **True Root Cause:**
  1. `run_perf()` and `run_parity()` invoke `validate-data`, `import-save`, `fight-batch`, all 4 `soak` runs, and `test-shell-units.mjs` with `_run(..., check=True)` (default in `compare_preview.py:61`). Any non-zero exit raises `RuntimeError` immediately before `perf_results.json`, `parity_results.json`, or `write_report()` are written, defeating `collect_failed_gates()`.
  2. `_bench_v1_fight_dll()` (`compare_v1_v2.py:167-187`) caches 25 unique packed profiles into `pack_ms` and measures pure warm `fc_run_fast` in `run_ms`. `compare_gates.py:307` divides v1's `run_ms` (excluding packing) by v2's `fbp['elapsed_ms']` (`fight_batch_cmd.rs:34-43`), which times `constants_from_game_data` + **400 uncached `compile_sim_build_json` calls** + 200 fights (`soak_runner_ratings.rs:514-565`), making the reported 200-fight speedup apples-to-oranges.
- **Concrete Fix Spec:**
  1. Run all benchmark/parity subcommands with `check=False`, parse JSON stdout when present (synthesizing `{"ok": False, "returncode": proc.returncode, "stderr_tail": ...}` on failure), write JSON + Markdown reports unconditionally, and let `collect_failed_gates()` return exit code `1`.
  2. Report separate `compile_ms` and `run_ms` from `sim-cli fight-batch` (caching unique fighter builds identically to v1), and compare `run_ms` vs `run_ms` (plus `total_ms` vs `total_ms`) in `compare_gates.py:307`.

### `RC506-P2-09` — `@ttd/bridge-types` emits 141 extensionless relative imports inside a `"type": "module"` package, breaking `NodeNext` resolution for `v2/apps/desktop`
- **Merged Raw Inputs (1):** `R5-N01-P2-3`
- **Locations:**
  - `v2/packages/bridge-types/package.json:5` (`"type": "module"`)
  - `v2/packages/bridge-types/dist/generated/*.d.ts` (verified: **141 / 141** relative `import type` statements omit `.js`, e.g. `dist/generated/Command.d.ts:1-4`)
  - `v2/apps/desktop/tsconfig.json:4-5` (`"module": "NodeNext", "moduleResolution": "NodeNext"`)
- **True Root Cause:**
  Hand-written `bridge-types/src/{index,client}.ts` append `.js` extensions, whereas `ts-rs` generates extensionless relative imports (`import type { FrontendBlock } from "./FrontendBlock";`) which `tsc` copies verbatim into `dist/generated/*.d.ts`. Under `v2/apps/desktop`'s strict `NodeNext` ESM resolution, any import of a generated DTO (`Command`, `WorldSummaryView`, `SaveSlotDto`, etc.) fails `TS2834` or degrades silently to `any` under `skipLibCheck: true`. `apps/desktop` currently compiles only because it imports solely `AppInfo` and `SteamStatus` from `client.d.ts`.
- **Concrete Fix Spec:**
  Enable `ts-rs` feature `"import-esm"` in `v2/Cargo.toml` (under authorized `ALLOW_LOCK_EDIT=1`) or post-process generated imports to append `.js` during binding export, then re-export and rebuild `@ttd/bridge-types` (`Cross-Crate Handoff` with `sim-api` / `bridge-types`).

---

## P3 — Low Severity / Hardening, Edge Cases & Hygiene (9)

### `RC506-P3-01` — Defense-in-depth hardening in `app-protocol.ts`, `security.ts`, `preload/index.ts`, and `main/index.ts`
- **Merged Raw Inputs (2):** `R5-N14-P3-01`, `R5-H14-P3-03` *(plus `quarantineRejectedSaves` sidecar sub-item of `R5-H14-P3-02`)*
- **Locations:**
  - `v2/apps/desktop/src/main/app-protocol.ts:78-87`
  - `v2/apps/desktop/src/main/security.ts:124-169`
  - `v2/apps/desktop/src/preload/index.ts:13`
  - `v2/apps/desktop/src/main/index.ts:38,61,503-511`
- **True Root Cause:**
  1. `resolveSafeFile()` (`app-protocol.ts:83-86`) catches *all* `fs.realpathSync` errors identically (not only `ENOENT`), letting `ELOOP`/`EACCES` fall through to `resolved` instead of returning `403`.
  2. `quarantineRejectedSaves()` (`security.ts:124-169`) moves rejected `<slot>.ttd2` files without quarantining any legacy `<slot>.meta.json` sidecar.
  3. `preload/index.ts:13` allows `LOOPBACK_ORIGIN_RE` regardless of `app.isPackaged` (mitigated by main-process navigation guards).
  4. `main/index.ts:503-511` logs `pre-exit verification rejected 0 file(s)` when `lastCloudReport.ok === false` due to missing addon or disabled Steam rather than file rejections; and `TTD_USER_DATA_DIR` (`L61`) remains honored when packaged (intentional harness hook — consider gating under `TTD_ALLOW_PACKAGED_SMOKE` for retail).
- **Concrete Fix Spec:**
  Check `(err as NodeJS.ErrnoException)?.code === "ENOENT"` in `resolveSafeFile()` (returning `{ ok: false, status: 403 }` on other errors); quarantine matching `.meta.json` if present; distinguish `rejectedCount > 0` vs addon/disabled reason in `index.ts:503-511`.

### `RC506-P3-02` — `napi-steam` substring-only metadata JSON check & un-isolated drops in `steam_shutdown()`
- **Merged Raw Inputs (2):** `R5-N14-P3-02`, `R5-H14-P3-08`
- **Locations:**
  - `v2/edge/napi-steam/src/cloud_sync.rs:297-306`
  - `v2/edge/napi-steam/src/lib.rs:365-373`
- **True Root Cause:**
  1. `is_valid_save_meta_json()` (`cloud_sync.rs:297-306`) checks only `{...}` framing and three key substrings (`"schema_version"`, `"season"`, `"seed"`), accepting syntactically invalid JSON like `{"schema_version":bad,"season":,"seed":}`.
  2. `steam_shutdown()` (`lib.rs:365-373`) wraps dropping `overlay_cb`, calling `shutdown_input_if_initialized`, and dropping `client` in a single `catch_unwind` (unlike `clear_live_client_if_disabled` at `L201-208`), so a panic dropping `overlay_cb` skips dropping `client`.
- **Concrete Fix Spec:**
  Implement a lightweight zero-dependency structural JSON object validator (~40 LOC) in `cloud_sync.rs` verifying valid JSON syntax and required key types, and isolate each drop in `steam_shutdown()` identically to `clear_live_client_if_disabled()`.

### `RC506-P3-03` — `sim-process.js` minor fault/cancellation rough edges & `SimAddon::reset()` drops `GameData`
- **Merged Raw Inputs (2):** `R5-H14-P3-04`, `R5-H14-P3-07` *(excluding documented seed-fallback sub-claim, refuted below)*
- **Locations:**
  - `v2/apps/desktop/src/main/sim-process.js:203,231,428-441`
  - `v2/edge/napi-sim/src/lib.rs:42-59`
- **True Root Cause:**
  1. `sim-process.js:203`: `WORLD_REPLACE_COMMANDS` calls `cancelActiveRun(...)`, which writes a recovery snapshot of the *old* world right before replacing it (wasted disk I/O).
  2. `sim-process.js:231`: `rawBytes === true` scans only the first 256 B against `FAULT_PREFIX_RE` (fragile if reply field order ever shifts).
  3. `sim-process.js:428-441`: `totalSteps > 1` failure reply hardcodes `code: "sim_fault"` and omits `completedSteps` even when `run.completed > 0` seasons already committed.
  4. `napi-sim/src/lib.rs:42-59`: `SimAddon::reset()` constructs a fresh `SimHost::new(seed)` without preserving/reloading `GameData` (currently unused by `sim-process.js`, which exits `70` on poison, but hazardous if ever called).
- **Concrete Fix Spec:**
  Pass `{ skipSnapshot: true }` to `cancelActiveRun()` on `WORLD_REPLACE_COMMANDS`; include `completedSteps: run.completed` and `normalizeWireError(value)` on `totalSteps > 1` errors; either preserve `Arc<GameData>` across `SimAddon::reset()` or document/remove unused `reset()`.

### `RC506-P3-04` — Desktop packaging script edge cases (`pack-dir.mjs` macOS binary & inside-asar scan; `stage-native.mjs` silent exit 0 on missing Steam DLL)
- **Merged Raw Inputs (2):** `R5-N14-P3-04`, `R5-H14-P3-05`
- **Locations:**
  - `v2/apps/desktop/scripts/pack-dir.mjs:184-191,300-330`
  - `v2/apps/desktop/scripts/stage-native.mjs:121-124`
- **True Root Cause:**
  1. `pack-dir.mjs:184-191` expects a flat `electron` executable on `darwin` instead of `Electron.app/Contents/MacOS/Electron`, contradicting its `darwin` platform branches at `L36,44`.
  2. `pack-dir.mjs:300-330` checks `outDir` and `resourcesDir` for `steam_appid.txt`/`electron-updater` without inspecting `asar.listPackage(appAsarPath)` (caught only downstream by `verify_packaged_release.mjs:188-194`).
  3. `stage-native.mjs:121-124` logs a warning and exits `0` when `steam_api64.dll` (or platform equivalent) is not found under `build/steamworks-sys/*/out/`, risking silent reuse of a stale binary in `apps/desktop/native/`.
- **Concrete Fix Spec:**
  Handle `Electron.app` bundle naming on `darwin` (or reject unsupported `darwin` explicitly in `pack-dir.mjs`), check `asar.listPackage(appAsarPath)` for forbidden files in `pack-dir.mjs`, and exit `1` in `stage-native.mjs` when `steamLibSrc === null` unless `--allow-missing-steam-dll` is specified.

### `RC506-P3-05` — `sim-cli` minor telemetry & validation polish (`soak` `p99_ms_per_season: null`, `import-save` omits `auctions`/`ratings` roundtrip counts, `post` double-parse)
- **Merged Raw Inputs (2):** `R5-N14-P3-03`, `R5-H14-P3-09` *(excluding intentional `w_meta` anchor check, refuted below)*
- **Locations:**
  - `v2/edge/sim-cli/src/soak_cmd.rs:159,184,229,274-316`
  - `v2/edge/sim-cli/src/main.rs:241-250,471-480`
- **True Root Cause:**
  1. `soak_cmd.rs:159,184,229`: always emits `"p99_ms_per_season": null` because `sim-session::soak_runner::run_seed_soak` does not return per-season step durations.
  2. `main.rs:471-480`: `run_import_save` TTD2 roundtrip count verification checks 9 tables (`people`, `living`, `items`, `provinces`, `sects`, `places`, `regions`, `ties`, `events`) but omits `auctions` and `ratings` (reported at `L414-415`).
  3. `main.rs:241-250`: `is_step_request()` parses every stdin line with `serde_json::from_str::<Value>` before `host.post()` parses it again.
  *(Note: Windows `peak_rss_mib()` at `soak_cmd.rs:274-316` spawns `powershell` once per soak specifically to respect `#![forbid(unsafe_code)]`; acceptable overhead.)*
- **Concrete Fix Spec:**
  Add `loaded.db.auctions.len() != imported.report.auctions_count` and `loaded.db.ratings.len() != imported.report.ratings_count` to `main.rs:471-480`; fast-path `is_step_request` to skip JSON parsing when `trimmed.len() > 64 || !trimmed.contains("\"step\"")`; optionally return per-season step timings from `run_seed_soak` (`sim-session`) to populate `p99_ms_per_season`.

### `RC506-P3-06` — Desktop `main/index.ts` (610 LOC) & `main/sim-process.js` (607 LOC) slightly exceed the `<= 600` LOC Wave 4/5 target
- **Merged Raw Inputs (1):** `R5-N14-P3-05` *(excluding `.mjs`/`.py`/`.gd` exclusion in `v2_check.py`, refuted below)*
- **Locations:**
  - `v2/apps/desktop/src/main/index.ts` (610 LOC; `ipc-handlers.ts:2` & `wave4-5-spec.md:5` state `<= 600` LOC)
  - `v2/apps/desktop/src/main/sim-process.js` (607 LOC; `sim-control.js:6` states `<= 600` LOC)
- **True Root Cause:**
  Both files pass `v2_check.py --only sizes` (`<= 800` soft / `<= 1,200` hard), but Wave 11 additions pushed them 7–10 lines past the `<= 600` LOC target declared in `wave4-5-spec.md:5` and their sibling modules' headers.
- **Concrete Fix Spec:**
  Move `installCspHeaders()` (`index.ts:320-343`) into `security.ts` and move `step` scheduling helper into `sim-control.js` (or `sim-step.js`) so both sit cleanly `<= 600` LOC.

### `RC506-P3-07` — `compare_v1_v2.py` nextest summary regex fragility & fight determinism check omits `hp`/`qi`/exact `time_s`
- **Merged Raw Inputs (2):** `R5-N14-P3-06`, `R5-H14-P3-10` *(`compare_v1_v2.py:417` half)*
- **Locations:** `v2/tools/compare_v1_v2.py:289-303,415-420,521`
- **True Root Cause:**
  1. `_parse_nextest_summary()` (`L289-303`) expects `, <n> failed` immediately after `<n> passed`. When `cargo nextest` emits `4 passed (1 slow), 1 failed` or `4 passed, 1 leaky, 1 failed`, `failed` defaults to `0`, misclassifying the log-only fallback at `L521`.
  2. `L415-420` compares serial vs parallel 200-fight JSONL outputs using only `winner`, `ending`, and `abs(a["time_s"] - b["time_s"]) <= 1e-9`, omitting bit-identical checks on `time_s`, `timed_out`, `a_hp_frac`, `b_hp_frac`, `a_qi_frac`, `b_qi_frac`.
- **Concrete Fix Spec:**
  Extract `passed`, `failed`, and `skipped` via independent regex matches against the `Summary [...]` line (ignoring `(N slow)` / `N leaky`), and assert exact `a == b` across all fields of each serial vs parallel fight row at `L415-420`.

### `RC506-P3-08` — `v2_check_scanners.py` `strip_rust_cfg_test` const-generic brace-depth bug
- **Merged Raw Inputs (1):** `R5-N14-P3-07`
- **Locations:** `v2/tools/v2_check_scanners.py:277-291`
- **True Root Cause:**
  `strip_rust_cfg_test()` ends exclusion at the first balanced `{ ... }` pair after `#[cfg(test)]`. Verified directly against live `strip_rust_cfg_test`: `#[cfg(test)]\nfn f() -> [u8; { 1 + 1 }] {\n    [0; 2]\n}\n` returns `'    [0; 2]\n}'` unexcluded because `{ 1 + 1 }` inside `[...]` terminates the item prematurely.
- **Concrete Fix Spec:**
  Track bracket/paren depth (`[`, `]`, `(`, `)`) in `strip_rust_cfg_test()` so `{ ... }` pairs inside brackets/parens (`bracket_depth > 0 || paren_depth > 0`) do not set `entered_block = True` or terminate the `#[cfg(test)]` item.

### `RC506-P3-09` — `run_mutation_gate.py` v1 oracle sensitivity blind spots (`M06`, `M10`)
- **Merged Raw Inputs (1):** `R5-X04-P3-01`
- **Locations:**
  - `v2/tools/run_mutation_gate.py:323,404,642-655,691-705`
  - `v2/tools/export_combat_oracle.gd:731-735`
- **True Root Cause:**
  Verified directly in `export_combat_oracle.gd:732` and self-documented in `run_mutation_gate.py:648-654,698-704`:
  1. `M06`: `export_combat_oracle.gd:732` checks `str(um).contains("not run")` without matching the specific effect name, so vacuous messages in `bfc.unmodelled` mask mutating `build_file_compiler.gd:1013`.
  2. `M10`: `action_vectors.json` contains only refusal vectors for `crafting_refining_talismans`, leaving `_quote_gp_kiln()`'s `dan_lo` affordability branch untested.
- **Concrete Fix Spec:**
  During the next authorized oracle refresh (`ALLOW_LOCK_EDIT=1`), match the specific effect ID/name in `export_combat_oracle.gd:732` and add positive `dan_lo` kiln affordability vectors to `action_vectors.json`.

---

## Rejected False Positives (1 Whole Finding + 4 Partial Sub-Claims)

### Whole Finding Rejected (`FALSE_POSITIVES=1`)
1. **`FP-01` (`R5-H14-P3-06` — `unsafe_code = "deny"` instead of `"forbid"` on `napi-sim`, `napi-steam`, `sim-wasm`):**
   - **Proof of rejection:** `production/plans/v2-arch/ARCHITECTURE-BLUEPRINT.md:161` explicitly mandates standalone `[lints]` with `unsafe_code = "deny"` on these exact three leaf crates (*"Because `forbid` cannot be relaxed locally (`E0453`), `edge/napi-sim`, `edge/napi-steam`, and `edge/sim-wasm` omit `lints.workspace = true` and define standalone `[lints]` blocks (`unsafe_code = "deny"` with per-block `#[allow]` + `SAFETY:` comments)"*), corroborated by `v2/AGENTS.md:20-22`. Zero `unsafe` blocks exist in any of the three crates, and `sim-cli` inherits `[lints] workspace = true` + `#![forbid(unsafe_code)]`.

### Partial Sub-Claims Rejected Inside Valid Findings (Not Double-Counted in `FALSE_POSITIVES`)
1. **In `R5-X04-P2-02` (`pack-dir.mjs:266-268` calls `sim.importGodotJsonBytes(rawJson)` without calling `sim.loadGameDataDir(...)`):** Verified in `v2/crates/sim-session/src/host.rs:219-242` and `save_world.rs`: neither `import_godot_json_bytes` nor `save_snapshot` reads `self.game_data`. Omitting `loadGameDataDir` during pre-encoding is harmless (the real `y200_prestate.ttd2` bugs are stale pre-Wave-11 `napi-sim.node` + signed `rng_state` at `host.rs:231`).
2. **In `R5-N14-P3-05` & `R5-H14-P3-10` (`v2_check.py:gate_sizes` excludes `.mjs`, `.py`, `.gd`):** `v2/AGENTS.md:39` explicitly scopes LOC enforcement to `.rs`, `.ts`, `.tsx`, `.css` (and `v2_check.py:67-68` intentionally adds `v2/apps/desktop/src/*.js`); excluding `.mjs`/`.py`/`.gd` scripts matches the documented policy.
3. **In `R5-H14-P3-09` (`sim-cli validate-data` at `main.rs:289-307` hardcodes `w_meta` anchor hashes):** Those hashes (`map_version = "c0deaf04bb7f894f"`, `world_history_data_version = "8584e066640e215c"`, etc.) are intentional frozen-oracle data-parity invariants mandated by `wave4-5-spec.md:106` (`keep 88-JSON & w_meta checks green`).
4. **In `R5-H14-P3-07` (`napi-sim` / `sim-wasm` silently fall back to `20_261_223` on invalid decimal seed strings):** Explicitly documented public contract (`v2/edge/sim-wasm/src/lib.rs:43`: *"Falls back to the default seed if `seed_decimal` is omitted or invalid."*).

---

## Cross-Crate Handoffs

### A. To Web Client / Shell / Overlays Consolidation Lane (`v2/apps/web/**`)
1. **`electron_client.ts` handshake & rebind fixes (paired with `RC506-P0-05`):**
   - `v2/apps/web/src/client/electron_client.ts:92-112`: Check `portWaitersByNonce.get(msgNonce)` *before* returning on `restarted === true` (resolving the waiter, marking `claimedHandshakePorts.add(transferred)`, and surfacing `worldRestored`/`restoreError`).
   - `v2/apps/web/src/client/electron_client.ts:22`: Raise `DEFAULT_HANDSHAKE_TIMEOUT_MS` from `10_000` to `>= 18_000` ms to exceed main's `15_000` ms restart timeout (`main/index.ts:303`).
   - `v2/apps/web/src/client/electron_client.ts:154-230,354-369` & `use_world_session.ts:221-235`: Subscribe to `window.ttdDesktop.onSimCrashed` inside `acquireElectronSimPort()` so boot-time double-crashes fail fast instead of waiting for handshake timeout.
   - `v2/apps/web/src/client/electron_client.ts:165,339`: Remove ESLint-banned `as unknown as DesktopBridgeExtended` casts (`v2/eslint.config.mjs:18-22`); `DesktopBridge` in `vite-env.d.ts` already declares `requestSimPort` and `onSimCrashed`.
   - `v2/apps/web/src/client/electron_client.ts:101-118,303-328` *(pure Web seam observed in `R5-N17-P1-02`)*: When `handleSharedSimPortMessage` closes an unclaimed non-restarted port, record it in `claimedHandshakePorts` (or a `rejectedPorts` `WeakSet`) so `onPortRebind` cannot subsequently rebind the live client onto the closed port.
   - `v2/apps/web/src/client/electron_client.ts:69-75,308-316` *(pure Web seam observed in `R5-H17-P2-6`)*: Reject unexpected non-`"sim-"` string nonces in `onPortRebind` when `restarted === false` instead of bypassing staleness checks because `parseHandshakeNonceSeq` returns `null`.
2. **`port_protocol.ts`, `wasm_worker.ts`, `window_runtime.ts` wire parity (paired with `RC506-P1-02` & `RC506-P2-02`):**
   - `v2/apps/web/src/client/port_protocol.ts:48-51,142-158`: Add `readonly domainCode?: string` to `WireTransportError`; preserve `raw.domainCode` in `normalizeSimError()` even when `code === "invalid_command"`, and map unrecognized `wasm_worker.ts` domain codes to `{ code: "invalid_command", message, domainCode: code }` (matching `sim-protocol.js:228-239`).
   - `v2/apps/web/src/ui/components/window_runtime.ts:378-404` & `GameMenuOverlay.tsx:272,532`: Propagate `domainCode` on `WindowCommandResult` and match `domainCode ?? code` for `"slot_not_found"` / `"not_at_pinnacle"`.
   - `v2/apps/web/src/client/port_protocol.ts:24-30,248-259` & `shared_session.ts:228-230`: Pass explicit `commandKind` on `SimPortWireRequest` so `sim-protocol.js` and `wasm_worker.ts` never regex-sniff `> 16 KiB` payloads.
   - `v2/apps/web/src/client/wasm_worker.ts:118-124`: Sync `WORLD_REPLACE_COMMANDS` to all 9 lifecycle commands (matching `session_ops.ts:22-32`).
3. **Desktop Save Slots & Steamworks renderer wiring (paired with `RC506-P1-02`):**
   - `v2/apps/web/src/vite-env.d.ts:10-18`: Declare all 9 missing `preload/index.ts` methods (`listSaveSlots`, `readSaveSlot`, `writeSaveSlot`, `deleteSaveSlot`, `verifyCloudSaves`, `pollSteamInput`, `unlockAchievement`, `isOverlayActive`, `quit`).
   - `v2/apps/web/src/ui/overlays/game_menu_storage.ts`: Prefer `window.ttdDesktop.{list,read,write,delete}SaveSlot` when running in Electron so manual saves persist under `userData/saves/` for Steam Auto-Cloud and `autosave.ttd2` appears in Load; wire Steam Input polling / achievement unlocks / overlay pause in the desktop shell.
4. **WASM Smoke Test Selector (`R5-X04-P1-13`, invoked by `v2_check.py:534` `smoke-wasm`):**
   - `v2/apps/web/scripts/smoke_3browser_wasm.mjs:130,156,189,206`: Replace non-existent `[data-testid="overlay-tribulation"]` with `[data-testid="window-tribulation"]` (`v2/apps/web/src/ui/windows/tribulation/route.tsx:214`).
5. **Additional `as unknown as` occurrences (paired with `RC506-P1-03` `gate_banned` hardening):**
   - `v2/apps/web/src/ui/shell/session_ops.ts:76-77,84` and `v2/apps/web/tests/wave7_{audio_fades,fight_vfx}.test.ts` contain 8 more `as unknown as` casts violating `v2/eslint.config.mjs:18-22`.

### B. To Core Rust & Bridge-Types Lanes (`v2/crates/**`, `v2/packages/bridge-types/**`, `v2/tests/sim-oracle-tests/**`)
1. **11 unapproved `#[allow(clippy::too_many_arguments)]` breaking `v2_check.py --only banned` (`RC506-P1-03`):**
   - Refactor to parameter structs in: `v2/crates/sim-rules/src/text/bilingual.rs:199`, `v2/crates/sim-session/src/host_views.rs:34`, `v2/crates/sim-session/src/views/fight_compile_loadout.rs:229,577`, `v2/crates/sim-world/src/auctions/{bidding_lots.rs:15,house_lots.rs:16}`, `v2/crates/sim-world/src/demographics/s2_intake.rs:172`, `v2/crates/sim-world/src/economy/market_ops_quote.rs:135`, `v2/crates/sim-world/src/provinces/provinces_events.rs:162`, `v2/crates/sim-world/src/sects/members.rs:541`, `v2/crates/sim-world/src/ties/ties_ops_debt_feud.rs:54`.
2. **Signed `i64` `rng_state` parsing in `sim-session` (`RC506-P0-04` / `RC506-P1-05`):**
   - `v2/crates/sim-session/src/host.rs:231` and `v2/crates/sim-session/src/save_world.rs:224`: use shared `parse_godot_u64` (falling back to `parse::<i64>() as u64`) before regenerating `y200_prestate.ttd2`.
3. **`SaveMeta` `year` field for sidecar-free `TTD2` slot listing (`RC506-P1-02`):**
   - `v2/crates/sim-session/src/save.rs:36-46`: add `#[serde(default)] pub year: i32` to `SaveMeta` so Desktop `save-slots.ts` can drop `.meta.json` sidecars cleanly.
4. **Locked `spike_s4.rs` uncommitted edit (`RC506-P1-03`):**
   - Authorize and commit `v2/tests/sim-oracle-tests/tests/spike_s4.rs:49` (`+..FrontendBlock::default()`) under `ALLOW_LOCK_EDIT=1` so `v2_check.py --only locks` turns green.
5. **`sim-api` / `@ttd/bridge-types` (`RC506-P1-03`, `RC506-P2-02`, `RC506-P2-09`):**
   - Re-export `ViewReq.{ts,d.ts}` (after fixing `sim-api/src/view.rs:675-679`), enable `ts-rs` `"import-esm"` (or `.js` specifier normalization) across all 141 generated imports for `apps/desktop` `NodeNext` compatibility, and export canonical 9-element `WORLD_REPLACE_COMMANDS`.
6. **`sim-session` `soak_runner` / `run_fight_batch` telemetry (`RC506-P2-08`, `RC506-P3-05`):**
   - Split `compile_ms` vs `run_ms` (with profile caching) in `soak_runner_ratings.rs:514-565` for apples-to-apples 200-fight comparison, and optionally collect per-season step durations in `soak_runner.rs` for `p99_ms_per_season`.

---

## Verified Passing Controls (Live-Checked)

| Control | Verdict | Live Evidence |
|---|---|---|
| `win-process-rss.mjs` `PeakWorkingSetSize` KiB→bytes | **PASS** | Uses `Get-Process.PeakWorkingSet64` (bytes) primary + `([int64]$p.PeakWorkingSetSize) * 1024` fallback + per-PID & tree unit-sanity guards (`win-process-rss.mjs:43-50,72-76,96-100`). |
| `v2/edge/**` Clippy deny lints & `unsafe` | **PASS** | `napi-sim`, `napi-steam`, `sim-wasm` enforce standalone `unsafe_code = "deny"` + 7 clippy deny lints; `sim-cli` inherits workspace lints + `#![forbid(unsafe_code)]`; zero `unsafe` blocks; all 9 `sim-cli` `#[allow(...)]` attributes allowlisted in `v2_check.py:87-100`. |
| `napi-steam` DAG isolation, 14 Input actions, SHA-256 | **PASS** | Zero `sim-*` deps; 3-panic `catch_unwind` circuit breaker; `get_connected_controllers_slice` (avoids `steamworks 0.13.1` `shrink_to` bug); streaming FIPS 180-4 SHA-256 matching `save.rs` (`46 B` header, fmt `1`, `4 MiB` meta, `64 MiB` file, `256 MiB` raw). |
| `napi-sim` & `sim-wasm` boundaries | **PASS** | Synchronous `SimHost`, zero inner Rust threads, zero `Buffer::from_external`, `catch_unwind` + poison state on every export, RFC 8259 `json_escape`, `wasm32` `Once` panic hook. |
| Packaged `security.ts`, `apply-fuses.mjs`, `app-protocol.ts` | **PASS** | Packaged mode disables `TTD_DEV_SERVER_URL`, `TTD_Y200_FIXTURE`, `--spike`; enforces `app://local` main-frame IPC/navigation/permission allowlists; `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true`, `backgroundThrottling: false`, `--in-process-gpu` opt-in; RFC 9110 Range (`206`/`416`) & stream-free `HEAD`; 5 production fuses in `apply-fuses.mjs` & `verify_packaged_release.mjs`. |
| `v2_check.py --only sizes,code-map,bridge-types-dist` | **PASS** | Live run: `sizes` 790 files / 0 warn / 0 err; `code-map` in sync; `bridge-types-dist` up to date on current mtimes. |

---

## Complete Raw-to-Root-Cause Reconciliation Ledger (65 / 65 Accounted)

| Raw ID | Source | Raw Sev | Disposition | Target ID | Notes |
|---|---|---|---|---|---|
| `R5-N14-P0-01` | `R5_N14` | P0 | Root Cause | `RC506-P0-01` | RM2/RM3 targets |
| `R5-N14-P0-02` | `R5_N14` | P0 | Root Cause | `RC506-P0-02` | `export_godot_save_to_json.gd` TTDB decode |
| `R5-N14-P1-01` | `R5_N14` | P1 | Root Cause (→P0) | `RC506-P0-03` | Unpackaged `../` paths (4 sites) |
| `R5-N14-P1-02` | `R5_N14` | P1 | Root Cause (→P0) | `RC506-P0-05` | Coalesced `restarted: true` deadlock + boot crash |
| `R5-N14-P1-03` | `R5_N14` | P1 | Root Cause | `RC506-P1-01` | `SharedArrayBuffer`, `fsync`/`.bak`, OOM read |
| `R5-N14-P1-04` | `R5_N14` | P1 | Root Cause | `RC506-P1-02` | Save-slot & Steam IPC unwired + `autosave.ttd2` |
| `R5-N14-P1-05` | `R5_N14` | P1 | Root Cause | `RC506-P1-03` | `v2_check.py` banned RED + `--ci` / ban gaps |
| `R5-N14-P1-06` | `R5_N14` | P1 | Root Cause | `RC506-P1-06` | `compare_gates.py` missing perf/parity ceilings |
| `R5-N14-P2-01` | `R5_N14` | P2 | Root Cause | `RC506-P2-01` | `steam-controller.ts` post-dispose & status |
| `R5-N14-P2-02` | `R5_N14` | P2 | Root Cause | `RC506-P2-02` | `sim-protocol.js` >16 KiB + `WORLD_REPLACE_COMMANDS` |
| `R5-N14-P2-03` | `R5_N14` | P2 | Root Cause | `RC506-P2-03` | `recordStepCompletion` + `sim-control.js` (`code===0` → `P0-05`) |
| `R5-N14-P2-04` | `R5_N14` | P2 | Root Cause | `RC506-P2-06` | `export-schemas` 3/88 (`ttd2-bench` exit 0 → `P1-05`) |
| `R5-N14-P2-05` | `R5_N14` | P2 | Root Cause (→P1) | `RC506-P1-04` | JS `${...}` scanner (`mutation_gate` lock → `P1-03`) |
| `R5-N14-P2-06` | `R5_N14` | P2 | Root Cause | `RC506-P2-07` | `compare_preview.py` oracle env & resolution |
| `R5-N14-P2-07` | `R5_N14` | P2 | Root Cause | `RC506-P2-08` | `compare_v1_v2.py` crashes on first failing cmd |
| `R5-N14-P2-08` | `R5_N14` | P2 | Duplicate Merged | `RC506-P0-04` | Stale `dist/packed/{rss-report,build-manifest}.json` |
| `R5-N14-P3-01` | `R5_N14` | P3 | Root Cause | `RC506-P3-01` | Defense-in-depth (`fixtures` → `P2-04`) |
| `R5-N14-P3-02` | `R5_N14` | P3 | Root Cause | `RC506-P3-02` | `napi-steam` meta JSON & `steam_shutdown` drops |
| `R5-N14-P3-03` | `R5_N14` | P3 | Root Cause | `RC506-P3-05` | `sim-cli soak` `p99_ms_per_season: null` |
| `R5-N14-P3-04` | `R5_N14` | P3 | Root Cause | `RC506-P3-04` | `pack-dir.mjs` / `stage-native.mjs` (`maxPeak` → `P1-06`) |
| `R5-N14-P3-05` | `R5_N14` | P3 | Root Cause | `RC506-P3-06` | 610L/607L > 600L (`.mjs/.py/.gd` part refuted) |
| `R5-N14-P3-06` | `R5_N14` | P3 | Root Cause | `RC506-P3-07` | `_parse_nextest_summary` regex |
| `R5-N14-P3-07` | `R5_N14` | P3 | Root Cause | `RC506-P3-08` | `strip_rust_cfg_test` const-generic braces |
| `R5-H14-P1-01` | `R5_H14` | P1 | Duplicate Merged | `RC506-P0-01` | Enriched with `RUST_ERROR_LINE_RE` nextest bug |
| `R5-H14-P1-02` | `R5_H14` | P1 | Duplicate Merged | `RC506-P0-03` | `app-protocol.ts` unpackaged paths |
| `R5-H14-P1-03` | `R5_H14` | P1 | Duplicate Merged | `RC506-P0-05` | Coalesced `restarted: true` handshake drop |
| `R5-H14-P1-04` | `R5_H14` | P1 | Duplicate Merged | `RC506-P0-04` | Stale `dist/main`, `dist/preload`, `dist/packed` |
| `R5-H14-P2-01` | `R5_H14` | P2 | Duplicate Merged | `RC506-P1-01` | `SharedArrayBuffer` + missing `fsync`/`.bak` |
| `R5-H14-P2-02` | `R5_H14` | P2 | Duplicate Merged | `RC506-P1-03` | `v2_check.py` lock/ban/`--ci` gaps |
| `R5-H14-P2-03` | `R5_H14` | P2 | Duplicate Merged | `RC506-P2-01` | Enriched with combined JS+Rust panic timer bug |
| `R5-H14-P2-04` | `R5_H14` | P2 | Duplicate Merged | `RC506-P0-05` | Dead `postMessage` forwarder + boot crash race |
| `R5-H14-P2-05` | `R5_H14` | P2 | Duplicate Merged | `RC506-P2-02` | `sim-protocol.js` drift/tail (`lastYear` → `P2-03`) |
| `R5-H14-P2-06` | `R5_H14` | P2 | Duplicate Merged | `RC506-P1-06` | `measure_desktop_rss.mjs` ungated `maxProcessTreePeakMiB` |
| `R5-H14-P2-07` | `R5_H14` | P2 | Duplicate Merged | `RC506-P2-08` | 200-fight apples-to-oranges (`nextest_ws` → `P1-06`) |
| `R5-H14-P2-08` | `R5_H14` | P2 | Duplicate Merged | `RC506-P1-04` | JS template `${...}` blanking |
| `R5-H14-P3-01` | `R5_H14` | P3 | Duplicate Merged | `RC506-P0-03` | `steam-controller.ts:149` & `sim-process.js:58` paths |
| `R5-H14-P3-02` | `R5_H14` | P3 | Duplicate Merged | `RC506-P1-01` | Base64 cap (`autosave` → `P1-02`, quarantine → `P3-01`) |
| `R5-H14-P3-03` | `R5_H14` | P3 | Duplicate Merged | `RC506-P3-01` | Exit log & packaged env (`code===0` → `P0-05`) |
| `R5-H14-P3-04` | `R5_H14` | P3 | Root Cause | `RC506-P3-03` | `sim-process.js` minor fault/cancel gaps |
| `R5-H14-P3-05` | `R5_H14` | P3 | Duplicate Merged | `RC506-P3-04` | `pack-dir.mjs` skips inside-`app.asar` scan |
| `R5-H14-P3-06` | `R5_H14` | P3 | **False Positive** | `FP-01` | Standalone `unsafe_code = "deny"` mandated by Blueprint §1.2 |
| `R5-H14-P3-07` | `R5_H14` | P3 | Duplicate Merged | `RC506-P3-03` | `SimAddon::reset()` drops `GameData` (seed fallback refuted) |
| `R5-H14-P3-08` | `R5_H14` | P3 | Duplicate Merged | `RC506-P3-02` | `cloud_sync.rs` substring JSON validation |
| `R5-H14-P3-09` | `R5_H14` | P3 | Duplicate Merged | `RC506-P3-05` | `sim-cli` minor items (`w_meta` check refuted) |
| `R5-H14-P3-10` | `R5_H14` | P3 | Duplicate Merged | `RC506-P3-07` | Fight fields (`v2_check`/`parity` → `P1-03`/`P1-06`) |
| `R5-X04-P0-01` | `R5_X04` | P0 | Duplicate Merged | `RC506-P0-03` | Unpackaged `../` paths (4 sites) |
| `R5-X04-P0-02` | `R5_X04` | P0 | Duplicate Merged | `RC506-P0-05` | Enriched with 10 s vs 15 s timeout mismatch |
| `R5-X04-P0-03` | `R5_X04` | P0 | Root Cause | `RC506-P0-04` | All stale dist/packed/native/wasm/web artifacts |
| `R5-X04-P0-04` | `R5_X04` | P0 | Duplicate Merged | `RC506-P0-01` | `run_rust_mutation_gate.py` RM2/RM3 |
| `R5-X04-P0-05` | `R5_X04` | P0 | Duplicate Merged | `RC506-P1-02` | Save-slot IPC unwired + `domainCode` loss |
| `R5-X04-P1-01` | `R5_X04` | P1 | Duplicate Merged | `RC506-P1-03` | Live `banned` + `spike_s4.rs` lock (`${...}` → `P1-04`) |
| `R5-X04-P1-02` | `R5_X04` | P1 | Duplicate Merged | `RC506-P1-06` | Missing `.exe` & source staleness in freshness |
| `R5-X04-P2-01` | `R5_X04` | P2 | Duplicate Merged | `RC506-P2-02` | Enriched with `READ_ONLY_COMMANDS` busy-gate |
| `R5-X04-P2-02` | `R5_X04` | P2 | Root Cause | `RC506-P2-04` | 27 MiB fixtures + `electron-builder.yml` (`loadGameDataDir` refuted) |
| `R5-X04-P2-05` | `R5_X04` | P2 | Root Cause | `RC506-P2-05` | `win-process-rss.mjs` commit vs private WS label |
| `R5-X04-P3-01` | `R5_X04` | P3 | Root Cause | `RC506-P3-09` | `run_mutation_gate.py` `M06`/`M10` sensitivity |
| `R5-N17-P1-01` | `R5_N17` | P1 | Duplicate Merged | `RC506-P0-05` | Coalesced `restarted: true` + `nonce` seam |
| `R5-N17-P1-03` | `R5_N17` | P1 | Duplicate Merged | `RC506-P1-02` | `sim-protocol.js` ↔ `port_protocol.ts` `domainCode` seam |
| `R5-H17-P1-1` | `R5_H17` | P1 | Duplicate Merged | `RC506-P1-02` | `sim-protocol.js` ↔ `port_protocol.ts` `domainCode` seam |
| `R5-H17-P1-2` | `R5_H17` | P1 | Duplicate Merged | `RC506-P0-05` | Coalesced `restarted: true` + `nonce` seam |
| `R5-H17-P2-4` | `R5_H17` | P2 | Duplicate Merged | `RC506-P2-02` | `WORLD_REPLACE_COMMANDS` 5-vs-9 seam |
| `R5-H17-P3-2` | `R5_H17` | P3 | Duplicate Merged | `RC506-P1-02` | `vite-env.d.ts` missing 9 `preload/index.ts` methods |
| `R5-N06-P1-02` | `R5_N06` | P1 | Root Cause | `RC506-P1-05` | `sim-cli` signed `rng_state` (stale `.ttd2` → `P0-04`) |
| `R5-N01-P2-1` | `R5_N01` | P2 | Duplicate Merged | `RC506-P1-03` | Stale `ViewReq.{ts,d.ts}` vs `ts-rs-drift`/`bridge-types-dist` |
| `R5-N01-P2-3` | `R5_N01` | P2 | Root Cause | `RC506-P2-09` | 141 extensionless `bridge-types` imports break `apps/desktop` `NodeNext` |
