# RC_06: Consolidated Root-Cause Plan — Edge, Desktop & Tooling
RAW_INPUT: P0=5 P1=17 P2=28 P3=21
ROOT_CAUSES: P0=5 P1=9 P2=19 P3=10 FALSE_POSITIVES=1 DUPLICATES_MERGED=27

> **Scope:** Consolidated, code-verified root-cause audit of `v2/edge/**`, `v2/apps/desktop/**`, and `v2/tools/**` (post-Wave 10).
> **Inputs Reconciled (71 raw findings total — 100% accounted for):**
> - `production/qa/swarm-audit-r4/R4_N14.md` (all 26 items: `P0=4 P1=8 P2=8 P3=6`)
> - `production/qa/swarm-audit-r4/R4_H14.md` (all 31 items: `P0=0 P1=6 P2=13 P3=12`)
> - `production/qa/swarm-audit-r4/R4_C04.md` (all 11 edge/desktop/tooling items: `P0=0 P1=3 P2=5 P3=3`; web-only items & `bridge-types/dist` noted in Cross-Lane Handoffs)
> - `production/qa/swarm-audit-r4/R4_H17.md` (all 3 Electron/preload/sim-process items: `P0=1 P1=0 P2=2 P3=0`)
>
> **Verification Method:** Every finding was interrogated directly against live source code, v1 oracle (`C:/Users/xphuo/IdeaProjects/my-game-oracle/`), write-locked fixtures, and Electron security best practices (plus live Windows WMI `Win32_Process.PeakWorkingSetSize` unit verification on this host). Strictly read-only on source/test/data/oracle files; zero `cargo`/`npm`/`pnpm`/git commands executed.

---

## P0 Root Causes

### RC06-P0-01: `steam-controller.ts` mutates `readonly` fields on `SteamStatus` (`3× TS2540` desktop build failure)
- **Sources:** `R4_N14 P0-1`
- **Verified Locations:**
  - `v2/apps/desktop/src/main/steam-controller.ts:256-274` (`status.available`, `status.mode`, `status.reason` mutated at `L271-273`)
  - `v2/packages/bridge-types/src/client.ts:104-109` & `v2/packages/bridge-types/dist/client.d.ts:87-92` (all 4 `SteamStatus` properties are `readonly`)
  - Evidence of broken build: `v2/apps/desktop/dist/main/steam-controller.js:160-210` still holds pre-Wave-10 compiled output without `disableStatus`.
- **Root Cause:** Wave 10 added `disableStatus()` mutating a `const status: SteamStatus` object directly instead of mutating a private backing record, breaking `pnpm --dir v2 --filter desktop typecheck` and `build` with `3× TS2540`.
- **Root-Cause Fix Spec:**
  1. In `v2/apps/desktop/src/main/steam-controller.ts:256-274`, replace `const status: SteamStatus` with a private mutable backing object:
     ```ts
     const mutableStatus: {
       available: boolean;
       mode: SteamStatus["mode"];
       appId: number;
       reason: string | null;
     } = isLive
       ? { available: true, mode: "steam", appId, reason: null }
       : { available: false, mode: "offline_fallback", appId, reason: initResult.reason ?? "Steam client unavailable" };
     ```
  2. Mutate `mutableStatus` inside `disableStatus(reason)`.
  3. Expose `get status(): SteamStatus { return { ...mutableStatus }; }` on the returned `SteamController` (and mark `readonly status: SteamStatus` on `SteamController` at `L89`), ensuring callers always receive the latest status without being able to mutate internal state.
- **LOC Impact:** `steam-controller.ts` stays ~405 LOC (`<= 800`).

### RC06-P0-02: Packaged Electron app honors `TTD_DEV_SERVER_URL` without `!app.isPackaged`, with unvalidated IPC caller URL and preload port transfer origin
- **Sources:** `R4_N14 P0-4`
- **Verified Locations:**
  - `v2/apps/desktop/src/main/index.ts:743-748` (`createMainWindow` loads `process.env["TTD_DEV_SERVER_URL"]` unconditionally even when `app.isPackaged === true`)
  - `v2/apps/desktop/src/main/index.ts:129-138` (`isTrustedMainFrame` checks `sender`/`senderFrame` identity only, never validates `event.senderFrame.url`)
  - `v2/apps/desktop/src/main/index.ts:140-148` (`resolveDevOrigin` accepts non-loopback remote origins in dev)
  - `v2/apps/desktop/src/main/index.ts:327-349` (`installCspHeaders` `script-src 'self'` permits attacker origin scripts when main loads an arbitrary URL; `will-navigate` does not fire on main-initiated `win.loadURL`)
  - `v2/apps/desktop/src/preload/index.ts:48-68` (transfers live `sim-process` `MessagePort` via `window.postMessage(..., origin, [port])` to any non-null `window.location.origin`)
- **Root Cause:** Dev-server loading and IPC/preload trust boundaries were guarded inconsistently (`resolveDevOrigin()` checked `app.isPackaged`, but `createMainWindow()`, `isTrustedMainFrame()`, and `preload/index.ts` did not enforce origin allowlisting), allowing an env var (`TTD_DEV_SERVER_URL=https://evil.example/`) to load remote attacker JS into a packaged production binary with full `window.ttdDesktop` IPC and live `SimHost` `MessagePort` privileges despite `@electron/fuses`.
- **Root-Cause Fix Spec:**
  1. Extract security/origin helpers into a new **`v2/apps/desktop/src/main/security.ts`** (~150 LOC, also advancing the `index.ts` split in `RC06-P3-06`):
     - `LOOPBACK_HOSTS = new Set(["localhost", "127.0.0.1", "[::1]"])`.
     - `resolveDevServerUrl(): URL | null`: return `null` immediately when `app.isPackaged`; parse `process.env["TTD_DEV_SERVER_URL"]` via `new URL(raw)` and require `(protocol === "http:" || protocol === "https:") && LOOPBACK_HOSTS.has(parsed.hostname)`.
     - `resolveDevOrigin(): string | null`: `resolveDevServerUrl()?.origin ?? null`.
     - `isAllowedNavigationUrl(targetUrl: string): boolean`: allow `app://local/...` or (when `!app.isPackaged`) exact `resolveDevOrigin()`.
     - `isTrustedMainFrame(event, mainWindow): boolean`: require `mainWindow !== null && !mainWindow.isDestroyed() && event.sender === mainWindow.webContents && event.senderFrame === mainWindow.webContents.mainFrame && isAllowedNavigationUrl(event.senderFrame.url)`.
  2. In `createMainWindow()` (`index.ts:743-748`), call `const devUrl = resolveDevServerUrl(); void win.loadURL(devUrl !== null ? devUrl.href : "app://local/");`.
  3. In `v2/apps/desktop/src/preload/index.ts:51-54`, validate `const isAllowedPreloadOrigin = origin === "app://local" || /^https?:\/\/(localhost|127\.0\.0\.1|\[::1\])(:\d+)?$/.test(origin);` (and close `port` + abort transfer if false).
- **LOC Impact:** Moves ~90 LOC out of `index.ts` into `security.ts` (~150 LOC); `preload/index.ts` stays ~115 LOC.

### RC06-P0-03: Electron `MessagePort` handshake lacks a correlation `nonce` (React 19 `<StrictMode>` dead-port race)
- **Sources:** `R4_H17 P0-1`
- **Verified Locations:**
  - `v2/apps/web/src/main.tsx:12` (React 19 `<StrictMode>` double-invokes `useWorldSession` mount -> abort -> mount)
  - `v2/apps/web/src/client/electron_client.ts:57-79, 99-177, 212-251` (un-correlated FIFO `portWaiters.shift()` + `onPortRebind`)
  - `v2/apps/desktop/src/preload/index.ts:48-76` (`requestSimPort()` takes no `nonce`, `ttd:sim-port` carries no `nonce`)
  - `v2/apps/desktop/src/main/index.ts:287-325, 404-413` (`brokerSimPort(mainWindow, !IS_SPIKE_MODE)` mints fresh port pair per request with no `nonce`)
  - `v2/apps/desktop/src/main/sim-process.js:689-695` (immediately closes `port1_A` when `init-port` delivers `port1_B`)
- **Root Cause:** Under React 19 `<StrictMode>`, Mount 1 requests `port_A`, aborts (removing `waiter1` while `port2_A` is still in flight), and Mount 2 requests `port_B`. `sim-process.js:691-694` closes `port1_A` upon receiving `port1_B`. When `port2_A` arrives first in `handleSharedSimPortMessage`, `portWaiters.shift()` hands Mount 2 the **closed/dead `port2_A`**. When `port2_B` subsequently arrives:
  - If before `new ElectronGameClient()` registers `onPortRebind`, `port2_B` is silently dropped forever -> every RPC on `port2_A` hangs for 30 s.
  - If after `onPortRebind`, `onPortRebind` treats `port2_B` as a spurious rebind (`restarted: false`), failing startup RPCs and firing `invalidateSharedGameData()` + duplicate 85-JSON reload (`use_world_session.ts:227-263`).
- **Root-Cause Fix Spec:**
  1. **Desktop IPC & Preload (`v2/apps/desktop/src/preload/index.ts`, `v2/apps/desktop/src/main/index.ts`):**
     - Update `DesktopBridge.requestSimPort(nonce?: string): Promise<boolean>` (`nonce` optional so `spike-runner.ts:85` continues working unchanged).
     - Validate `nonce` in `ipcMain.handle("ttd:request-sim-port", (event, rawNonce: unknown) => ...)`: accept `undefined` or string `1..=64` chars matching `/^[A-Za-z0-9_.:-]{1,64}$/`.
     - Pass `handshakeNonce: string | null` into `brokerSimPort(win, force, isRestart, handshakeNonce)` and echo `nonce: handshakeNonce` in `win.webContents.postMessage("ttd:sim-port", { restarted: false, worldRestored: false, nonce: handshakeNonce }, [port2])`.
     - In `preload/index.ts:57-66`, forward `nonce: typeof info["nonce"] === "string" ? info["nonce"] : null` onto `window.postMessage`.
  2. **Renderer (`v2/apps/web/src/client/electron_client.ts` — Cross-Lane Handoff to Web Client lane):**
     - Generate a unique `nonce` per `acquireElectronSimPort()` call (`${++nextHandshakeSeq}:${crypto.randomUUID?.() ?? Date.now()}`), store in `Map<string, PortWaiter>` keyed by `nonce` (instead of FIFO array), and pass `bridge.requestSimPort(nonce)`.
     - In `handleSharedSimPortMessage`: when `typeof event.data["nonce"] === "string"`, look up strictly by `nonce`. If found, claim and resolve; if NOT found (aborted Mount 1), immediately call `transferred.close()` and add to `claimedHandshakePorts` so it can never leak or trigger `onPortRebind`.
     - In `onPortRebind`: ignore every message carrying a non-null `nonce` (only un-nonced `restarted: true` crash-recovery ports rebind an existing client).
- **LOC Impact:** +25 LOC across `index.ts` / `preload/index.ts` (absorbed by `index.ts` split in `RC06-P3-06`).

### RC06-P0-04: `run_rust_mutation_gate.py` crashes unconditionally on `RM3_sworn_sibling_lethal_guard_flip` (stale anchor)
- **Sources:** `R4_N14 P0-2`; **Duplicates merged:** `R4_H14 P1-1`, `R4_C04 P1-6` (RM3 half)
- **Verified Locations:**
  - `v2/tools/run_rust_mutation_gate.py:146-156` (searches for `"    let lethal = if req.is_nonlethal_spar || loser_is_player || sworn_protected {"`)
  - `v2/crates/sim-story/src/agency/arcs.rs:483` (refactored to `let wants_lethal = if req.is_nonlethal_spar || loser_is_player || sworn_protected {`, followed by `let lethal = wants_lethal && npc_death(...).is_ok();` at `L490`)
- **Root Cause:** `resolve_arc_duel()` in `arcs.rs` renamed local variable `lethal` -> `wants_lethal` without updating Gate 4's mutation anchor. `_replace_once()` raises `RuntimeError: RM3_sworn_sibling_lethal_guard_flip: expected exactly 1 match for anchor, found 0`, aborting the entire Gate 4 run before RM3, RM4, or RM5 execute.
- **Root-Cause Fix Spec:**
  1. In `v2/tools/run_rust_mutation_gate.py:151-152`, update both strings to:
     - Old: `"    let wants_lethal = if req.is_nonlethal_spar || loser_is_player || sworn_protected {"`
     - New: `"    let wants_lethal = if req.is_nonlethal_spar || loser_is_player || !sworn_protected {"`
  2. Verified `story_engine.rs:286` (`sworn_siblings_never_kill_each_other_in_arc_duels`) still asserts `"sworn sibling killed"`, matching `expect_failure_substr` at `L255`.
- **LOC Impact:** Net 0 LOC (`run_rust_mutation_gate.py` = 459 LOC `<= 800`).

### RC06-P0-05: Wave 10 redundant `modal_open`-before-`in_fight` swap in `esc_router.ts` broke BOTH 10,240/40,960 truth-table rows AND Gate 4 `RM4_esc_router_branch_flip`
- **Sources:** `R4_N14 P0-3`; **Duplicates merged:** `R4_H14 P1-2`, `R4_C04 P1-6` (RM4 half)
- **Verified Locations:**
  - `v2/apps/web/src/ui/shell/esc_router.ts:74-79` (checks `modal_open` before `in_fight`, reversing v1)
  - `C:/Users/xphuo/IdeaProjects/my-game-oracle/src/ui/hud/esc_router.gd:22-25` (checks `in_fight` before `modal_open`)
  - `v2/tests/sim-oracle-tests/fixtures/esc_router_truth.json` (WRITE-LOCKED 40,960-row truth table matching v1 `esc_router.gd`)
  - `v2/apps/web/scripts/test-shell-units.mjs:49-102` (asserts `mismatches === 0` across all 40,960 rows; currently fails on all **10,240** rows with `in_fight && modal_open`)
  - `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts:109-111` (ALREADY masks `inFight` with `&& !modalOpen`!)
  - `v2/tools/run_rust_mutation_gate.py:159-196` (`RM4` expects `modal_block + focus_line + tooltip_block` contiguously -> `0` matches, raising `RuntimeError`)
- **Root Cause:** Wave 10 unnecessarily swapped `modal_open` above `in_fight` inside pure `routeEsc()` even though `use_shell_hotkeys.ts:110` ALREADY passes `in_fight = fullScreenState.visible && fullScreenState.active?.kind === "fight" && !modalOpen` for Fight+Settings Escape UX. That redundant edit simultaneously:
  1. Broke `test-shell-units.mjs` on 10,240 / 40,960 rows against write-locked `esc_router_truth.json` (failing `compare_v1_v2.py --parity`), AND
  2. Split `modal_block` from `focus_line + tooltip_block`, crashing `RM4_esc_router_branch_flip` with 0 anchor matches.
  *(Critical warning: Do **NOT** apply `R4_N14 P0-3`'s workaround of adding `in_fight_block` to `RM4`'s anchor — that would mask a failing baseline test where `test-shell-units.mjs` is already red before any mutation is injected!)*
- **Root-Cause Fix Spec:**
  1. **(Coordinated Cross-Lane Fix in Web Shell — `v2/apps/web/src/ui/shell/esc_router.ts:74-79`):** Restore v1 order (`if (input.in_fight) { return "settings"; }` BEFORE `if (input.modal_open) { return "modal"; }`). Keep `use_shell_hotkeys.ts:110`'s `&& !modalOpen` so Fight+Settings Escape UX stays intact while `routeEsc()` matches 40,960 / 40,960 rows of `esc_router_truth.json` AND `RM4`'s original `modal_block + focus_line + tooltip_block` anchor matches `1/1`.
  2. **In `v2/tools/run_rust_mutation_gate.py`:** Add a baseline green check before mutating (or `--verify-baseline` enabled by default for each unique `(runner, cmd)`) so a broken unmutated baseline test fails loudly as `baselineFailed: true` instead of ever falsely reporting `CAUGHT`.
- **LOC Impact:** +25 LOC in `run_rust_mutation_gate.py` (~485 LOC `<= 800`); 0 net LOC in `esc_router.ts`.

---

## P1 Root Causes

### RC06-P1-01: `napi-steam` `.take()`s `state.client` before `clear_live_client_if_disabled()`, skipping `ISteamInput::Shutdown` and dropping FFI handles outside `catch_unwind`
- **Sources:** `R4_N14 P1-3`; **Duplicates merged:** `R4_H14 P2-2`
- **Verified Locations:**
  - `v2/edge/napi-steam/src/lib.rs:195-213` (`shutdown_input_if_initialized`, `clear_live_client_if_disabled`)
  - `v2/edge/napi-steam/src/lib.rs:218-236` (`steam_run_callbacks`), `250-270` (`steam_cloud_verify_and_sync`), `291-306` (`steam_input_poll`), `321-338` (`steam_unlock_achievement`)
- **Root Cause:** All four runtime FFI entry points move `let client = state.client.take();` out of `SteamState` before invoking `record_ffi_outcome`, and on circuit-breaker trip (`state.disabled == true`) call `clear_live_client_if_disabled(state)` while `state.client` is `None`. Consequently:
  1. `shutdown_input_if_initialized(state)` always sees `state.client == None` and never calls `c.input().shutdown()` (dead code on circuit-breaker trip).
  2. Dropping `state.overlay_cb = None` inside `clear_live_client_if_disabled` and dropping the local `client` (`SteamAPI_Shutdown`) at closure exit run **outside `catch_unwind`**, so any FFI panic during teardown aborts Electron's main process across the `#[napi]` boundary.
- **Root-Cause Fix Spec:**
  1. Restore `state.client = client;` immediately after `record_ffi_outcome` / `run_callback_with_circuit_breaker` in all four functions, BEFORE calling `if state.disabled { clear_live_client_if_disabled(state); }`.
  2. Inside `clear_live_client_if_disabled(state)` (`lib.rs:206-213`), wrap teardown in `catch_unwind(AssertUnwindSafe(...))` matching `steam_shutdown()`:
     ```rust
     fn clear_live_client_if_disabled(state: &mut SteamState) {
         if state.disabled {
             state.overlay_active.store(false, Ordering::Relaxed);
             let cb = state.overlay_cb.take();
             let _ = catch_unwind(AssertUnwindSafe(|| drop(cb)));
             shutdown_input_if_initialized(state);
             let client = state.client.take();
             let _ = catch_unwind(AssertUnwindSafe(|| drop(client)));
         }
     }
     ```
  3. Add a unit test verifying `clear_live_client_if_disabled` clears `input_initialized`, `overlay_cb`, and `client` safely when `state.disabled` flips `true`.
- **LOC Impact:** `napi-steam/src/lib.rs` stays ~475 LOC (`<= 800`).

### RC06-P1-02: Pre-exit Steam Cloud verification logs corrupt `.ttd2` files without quarantining them, and desktop manual saves bypass `userData/saves/` (OPFS-only)
- **Sources:** `R4_N14 P1-8`; **Duplicates merged:** `R4_H14 P2-3`
- **Verified Locations:**
  - `v2/apps/desktop/src/main/index.ts:788-796` (`before-quit` logs `console.error` when `!lastCloudReport.ok` and exits without removing/quarantining rejected files from `userData/saves/`)
  - `v2/edge/napi-steam/src/lib.rs:245-277` (`steam_cloud_verify_and_sync` checks `is_cloud_enabled_for_app/account` + verifies local `saves_dir`; relies on Steam Auto-Cloud rather than `ISteamRemoteStorage::file_write`)
  - `v2/apps/web/src/ui/overlays/game_menu_storage.ts:22, 108-215` (all manual saves persist to Chromium OPFS `ttd2_saves/` / `localStorage`, never to Electron `userData/saves/*.ttd2`)
- **Root Cause:** Because Steam Cloud synchronization relies on Steam Auto-Cloud sweeping `userData/saves/` upon process exit:
  1. Leaving `rejectedBlank === true` files inside `userData/saves/` after verification fails allows Steam Auto-Cloud to upload the exact blank/corrupt `.ttd2` files this check was built to block.
  2. Writing manual save slots only to Chromium OPFS means only `sim-process.js`'s `autosave.ttd2` ever enters `userData/saves/`, leaving manual slots completely unverified and un-synced by Steam Cloud on Desktop.
- **Root-Cause Fix Spec:**
  1. **Desktop Pre-Exit Quarantine (`v2/apps/desktop/src/main/security.ts` or `index.ts:788-796`):** Whenever `!lastCloudReport.ok`, iterate `lastCloudReport.entries.filter((e) => e.rejectedBlank)` and atomically move each rejected `.ttd2` out of `userData/saves/` into `path.join(app.getPath("userData"), "saves-quarantine", `${Date.now()}-${e.fileName}`)` BEFORE `finishQuit()` returns, so Steam Auto-Cloud cannot upload corrupt saves.
  2. **Desktop Save-Slot IPC Bridge (`v2/apps/desktop/src/main/index.ts`, `v2/apps/desktop/src/preload/index.ts`):** Expose `listSaveSlots()`, `readSaveSlot(slotId)`, `writeSaveSlot(slotId, base64, meta)`, and `deleteSaveSlot(slotId)` IPC handlers (strictly validating `slotId` against `/^[A-Za-z0-9_-]{1,64}$/` and writing atomic `.ttd2` + `.meta.json` under `resolveSavesDir()`).
  3. **Document Auto-Cloud Contract (`v2/edge/napi-steam/src/lib.rs:241-244`):** Explicitly document that Steam Auto-Cloud handles directory sync after `userData/saves/` verification + quarantine (no duplicate `ISteamRemoteStorage::file_write` needed unless remote-storage API mode is enabled).
  4. **Cross-Lane Handoff (Web UI):** Route `game_menu_storage.ts` to use `window.ttdDesktop.{list,read,write,delete}SaveSlot` when running in Electron, keeping OPFS/localStorage for Web builds.
- **LOC Impact:** New IPC save-slot helper (~90 LOC in `v2/apps/desktop/src/main/save-slots.ts`); keeps `index.ts` `<= 600` LOC.

### RC06-P1-03: Packaged `app-protocol.ts` honors arbitrary `TTD_Y200_FIXTURE` path (local file disclosure) AND `measure_desktop_rss.mjs` overrides it to bypass packaged `y200_prestate.ttd2`
- **Sources:** `R4_N14 P1-4`
- **Verified Locations:**
  - `v2/apps/desktop/src/main/app-protocol.ts:51-65` (`resolveY200FixturePath()` resolves `process.env["TTD_Y200_FIXTURE"]` unconditionally even when `app.isPackaged === true`, with zero directory confinement)
  - `v2/apps/desktop/src/main/app-protocol.ts:214-220` (serves resolved file verbatim at `app://local/fixtures/y200_prestate.json`)
  - `v2/apps/desktop/src/main/index.ts:414-445` (`ttd:import-y200-fixture` passes resolved path to `sim-process.js`)
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs:399` (sets `env["TTD_Y200_FIXTURE"] = y200Path` pointing to repo JSON dir, causing `sim-process.js:796-805` to miss `resources/fixtures/y200_prestate.ttd2` staged by `pack-dir.mjs:247-273`!)
- **Root Cause:** Missing `!app.isPackaged` guard on `TTD_Y200_FIXTURE` allows arbitrary local file read over `app://local/fixtures/y200_prestate.json` in packaged builds, AND simultaneously invalidates packaged RSS testing by diverting `measure_desktop_rss.mjs` away from the packaged pre-encoded `y200_prestate.ttd2` archive.
- **Root-Cause Fix Spec:**
  1. In `v2/apps/desktop/src/main/app-protocol.ts:51-65`, gate `process.env["TTD_Y200_FIXTURE"]` strictly on `if (!app.isPackaged)`:
     ```ts
     export function resolveY200FixturePath(): string | null {
       if (!app.isPackaged) {
         const override = process.env["TTD_Y200_FIXTURE"];
         if (typeof override === "string" && override.length > 0 && fs.existsSync(override)) {
           return path.resolve(override);
         }
       }
       const candidate = app.isPackaged
         ? path.join(process.resourcesPath, "fixtures", "y200_prestate.json")
         : path.resolve(__dirname, "../../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
       return fs.existsSync(candidate) ? candidate : null;
     }
     ```
  2. In `v2/apps/desktop/scripts/measure_desktop_rss.mjs:379-400`, remove `env["TTD_Y200_FIXTURE"] = y200Path;` and validate the staged packaged fixture (`path.join(path.dirname(exePath), "resources", "fixtures", "y200_prestate.json")`) instead of the repo path, so packaged RSS honestly exercises `resources/fixtures/y200_prestate.ttd2`.
- **LOC Impact:** Net -2 LOC in `app-protocol.ts` (275 LOC), -2 LOC in `measure_desktop_rss.mjs`.

### RC06-P1-04: Port-handshake deadlock when `ttd:request-sim-port` arrives while `pendingRestartDelivery !== null`
- **Sources:** `R4_N14 P1-6`; **Duplicates merged:** `R4_H14 P1-4`
- **Verified Locations:**
  - `v2/apps/desktop/src/main/index.ts:175-195` (`flushPendingRestartPort` posts `{ restarted: true, worldRestored, restoreError }`)
  - `v2/apps/desktop/src/main/index.ts:404-413` (`ttd:request-sim-port` returns `true` without brokering when `pendingRestartDelivery !== null`)
  - `v2/apps/web/src/client/electron_client.ts:62-64` (`handleSharedSimPortMessage` unconditionally ignores `event.data["restarted"] === true`)
- **Root Cause:** If `sim-process` crashes before initial renderer mount or while the renderer reloads, `pendingRestartDelivery` holds the replacement port. When `acquireElectronSimPort()` calls `ttd:request-sim-port`, main coalesces it (`return true`) and later delivers the port with `restarted: true`, which `handleSharedSimPortMessage` drops — causing a deterministic 10 s handshake timeout and an orphaned `MessagePort`.
- **Root-Cause Fix Spec (integrates cleanly with `RC06-P0-03`):**
  1. In `v2/apps/desktop/src/main/index.ts:104-110, 175-195, 404-413`: store `handshakeNonce: string | null` on `pendingRestartDelivery`. When `ttd:request-sim-port(nonce)` arrives while `pendingRestartDelivery !== null`, attach `pendingRestartDelivery.handshakeNonce = nonce` (instead of dropping it) and include `nonce: pending.handshakeNonce` in `flushPendingRestartPort`'s `ttd:sim-port` message.
  2. In `v2/apps/web/src/client/electron_client.ts:57-79` (Cross-Lane Handoff): when `event.data["nonce"]` matches an active `PortWaiter`, resolve that waiter EVEN IF `event.data["restarted"] === true` (and surface `{ restarted, worldRestored, restoreError }` on the handshake result or invoke `onReconnect` on initial connect if `restarted === true`).
- **LOC Impact:** +10 LOC in `index.ts` (within split budget).

### RC06-P1-05: `ttd:sim-crashed` is unwired in `preload/index.ts` & renderer, AND main never emits it on a post-recovery second crash
- **Sources:** `R4_N14 P1-5`; **Duplicates merged:** `R4_H14 P1-5`, `R4_C04 P1-4`
- **Verified Locations:**
  - `v2/apps/desktop/src/main/index.ts:261-281` (`else if (pendingRestartDelivery !== null)` at `L272` skips emitting `"ttd:sim-crashed"` once recovery completes and `pendingRestartDelivery` becomes `null`!)
  - `v2/apps/desktop/src/main/index.ts:317-320` (15 s timeout also sends `"ttd:sim-crashed"`)
  - `v2/apps/desktop/src/preload/index.ts:1-104` (zero `ipcRenderer.on("ttd:sim-crashed", ...)` listener; `DesktopBridge` exposes no crash callback)
  - `v2/apps/web/src/**` (zero references to `ttd:sim-crashed`)
- **Root Cause:** Two coupled omissions leave fatal `sim-process` crashes completely silent: (a) main gates `ttd:sim-crashed` emission on `pendingRestartDelivery !== null`, which is `null` during normal play after the first restart, and (b) `preload/index.ts` never forwards `"ttd:sim-crashed"` to the renderer. Every subsequent RPC hangs until the 30 s timeout on a dead `MessagePort`.
- **Root-Cause Fix Spec:**
  1. In `v2/apps/desktop/src/main/index.ts:261-281` (after applying `RC06-P2-03`'s `if (!isCurrent) return;` guard), replace `else if (pendingRestartDelivery !== null)` with:
     ```ts
     } else if (!isQuitting && code !== 0 && !IS_SPIKE_MODE) {
       const targetWin = pendingRestartDelivery?.win ?? mainWindow;
       clearPendingRestartDelivery();
       if (targetWin !== null && !targetWin.isDestroyed()) {
         targetWin.webContents.send("ttd:sim-crashed", {
           code,
           error: `sim process exited unexpectedly (code ${code})`,
         });
       }
     }
     ```
     *(Preserve `pendingRestartDelivery` cleanup in `--spike` mode as well so Spike S2's intentional 2nd crash behaves cleanly.)*
  2. In `v2/apps/desktop/src/preload/index.ts`: subscribe to `ipcRenderer.on("ttd:sim-crashed", (_ev, detail) => ...)` and forward via `window.postMessage({ type: "ttd:sim-crashed", code, error }, origin)` (using the same validated origin guard as `RC06-P0-02`), AND optionally expose `onSimCrashed(cb)` on `DesktopBridge`.
  3. **Cross-Lane Handoff (Web Client/HUD):** Subscribe to `ttd:sim-crashed` in `ElectronGameClient` to immediately invoke `this.rpc.failAll("transport_closed", detail.error)` and notify `use_world_session.ts` to show a fatal crash-recovery banner / prompt.
- **LOC Impact:** +18 LOC in `preload/index.ts` (~133 LOC `<= 800`), +6 LOC in `index.ts`.

### RC06-P1-06: `sim-process.js` 512-byte prefix scan misclassifies `> 16 KiB` envelopes with non-leading `"kind"`
- **Sources:** `R4_H14 P1-6`; **Duplicates merged:** `R4_C04 P3-5` (prefix-peek half)
- **Verified Locations:**
  - `v2/apps/desktop/src/main/sim-process.js:32-35, 127-197` (`SMALL_JSON_PARSE_LIMIT = 16 KiB`, `PREFIX_PEEK_BYTES = 512`, `COMMAND_KIND_PREFIX_RE`, `ENVELOPE_KIND_PREFIX_RE`)
  - `v2/apps/web/src/client/port_protocol.ts:246-254` (`PortRpcSession.post` strips `payloadJson` to `""` without forwarding inner `commandKind`)
- **Root Cause:** To avoid double-parsing 20–40 MiB JSON payloads (`import_godot_json`, `load_ttd2`, `load_game_data_files`), `sim-process.js` regex-peeks only the first 512 bytes when `inputBytes.byteLength > 16 KiB`. If `"json"` / `"base64_bytes"` / `"locale"` is serialized before `"kind"`, `COMMAND_KIND_PREFIX_RE` misses (`cmdKind: null`) or `ENVELOPE_KIND_PREFIX_RE` misses (`isCommand: false`), silently bypassing multi-step run cancellation (`WORLD_REPLACE_COMMANDS`), the `busy` guard, `revision` increment, `hasLoadedWorld`, and `autosave.ttd2`.
- **Root-Cause Fix Spec:**
  1. **Cross-Lane Wire Extension (`v2/apps/web/src/client/port_protocol.ts` & `v2/packages/bridge-types/src/client.ts`):** Add optional `readonly commandKind?: string` onto `CommandEnvelope` and `SimPortWireRequest` (`op: "post"`). Populate `commandKind` in `makeWireEnvelope(req, locale)` (`req.kind === "command" ? req.command.kind : undefined`) and preserve it in `PortRpcSession.post()` when stripping `payloadJson`. Zero extra JSON parse cost!
  2. **In `v2/apps/desktop/src/main/sim-protocol.js` (extracted from `sim-process.js`, `RC06-P3-06`):** Check `req.commandKind` (and `cmdObj.commandKind`) FIRST:
     ```js
     if (typeof req.commandKind === "string" && req.commandKind.length > 0) {
       return { isCommand: true, cmdKind: req.commandKind };
     }
     if (cmdObj && typeof cmdObj.commandKind === "string" && cmdObj.commandKind.length > 0) {
       return { isCommand: true, cmdKind: cmdObj.commandKind };
     }
     ```
  3. For legacy callers without `commandKind` (e.g., `spike-runner.ts` raw bytes), keep the 512-byte prefix scan AND add a bounded 512-byte tail scan (`inputBytes.subarray(Math.max(0, len - 512))`) for `"kind":"<slug>"` when the prefix scan misses on `> 16 KiB` payloads.
- **LOC Impact:** Lives in extracted `sim-protocol.js` (~120 LOC).

### RC06-P1-07: `sim-process.js` fails to set `worldDirtySinceAutosave = true` for ~65 non-season mutating commands and has a dead `cancelActiveRun()` recovery flush
- **Sources:** `R4_N14 P1-7`; **Duplicates merged:** `R4_C04 P1-5` (non-tick dirtying; see Rejected False Positives for `attempt_ascension` and `load_from_slot` interrogation)
- **Verified Locations:**
  - `v2/apps/desktop/src/main/sim-process.js:349, 418, 566, 627` (`worldDirtySinceAutosave = true` set ONLY inside `SEASON_ADVANCE_COMMANDS` and `op === "step"`)
  - `v2/apps/desktop/src/main/sim-process.js:874` (`if (hasLoadedWorld && worldDirtySinceAutosave)` skips `autosave.ttd2` on clean shutdown)
  - `v2/apps/desktop/src/main/sim-process.js:210-213` vs `570-573` (`cancelActiveRun` checks `seasonsSinceRecoverySave >= 4`, which is dead because `tick()` already resets `seasonsSinceRecoverySave = 0` at `4`!)
- **Root Cause:** Roughly 65 state-mutating commands in `sim-api::Command` (Dao Do allocations, crafting/refining, market trades, equipment, sect operations, event choices, formation edits, `succeed_life`, `possess_npc`, `attempt_ascension`, `god_mode_op`, etc.) leave `worldDirtySinceAutosave === false`. Clean exit therefore skips writing `autosave.ttd2`, silently discarding player changes made since the last season tick. Likewise, cancelling a multi-step run after 1–3 completed seasons skips flushing autosave.
- **Root-Cause Fix Spec:**
  1. In `sim-process.js` (both `rawBytes` fast path `L340-355` and normal `post` path `L401-432`), on every non-fault `isCommand` reply:
     - Mark `worldDirtySinceAutosave = true` whenever `cmdKind === null || (!READ_ONLY_COMMANDS.has(cmdKind) && !NON_SIM_UI_COMMANDS.has(cmdKind) && !WORLD_REPLACE_COMMANDS.has(cmdKind))` (also exclude `"load_game_data_files"`, which mutates static data rather than world state).
     - Note: `WORLD_REPLACE_COMMANDS` already calls `writeCrashRecoverySnapshot({ alsoWriteAutosave: true })` which resets `worldDirtySinceAutosave = false`.
  2. In `cancelActiveRun()` (`sim-process.js:210-213`), replace `if (seasonsSinceRecoverySave >= RECOVERY_SAVE_INTERVAL_SEASONS)` with:
     ```js
     if (run.completed > 0 && worldDirtySinceAutosave) {
       seasonsSinceRecoverySave = 0;
       writeCrashRecoverySnapshot({ alsoWriteAutosave: true });
     }
     ```
- **LOC Impact:** +5 LOC in `sim-process.js` (absorbed by split in `RC06-P3-06`).

### RC06-P1-08: `run_rust_mutation_gate.py` `RM5_ttd2_sha256_bypass` checks the wrong panic substring -> deterministic false-negative `MISSED`
- **Sources:** `R4_N14 P1-2`; **Duplicates merged:** `R4_H14 P1-3`
- **Verified Locations:**
  - `v2/tools/run_rust_mutation_gate.py:288` (`"expect_failure_substr": "bit-flipped body must fail checksum"`)
  - `v2/crates/sim-session/src/save.rs:95-103, 206` (LZ4 frame ends with 4-byte `EndMark = [0, 0, 0, 0]`; `RM5` bypasses `if actual_hash.as_slice() != expected_hash`)
  - `v2/tests/sim-oracle-tests/tests/spike_s4.rs:140-147` (WRITE-LOCKED: flips `flipped[last] ^= 0x01`, calls `.expect_err("bit-flipped body must fail checksum")`, then `assert!(matches!(&err, SimError::SaveCorrupt { reason } if reason.contains("SHA-256")), "unexpected error: {err:?}")`)
- **Root Cause:** Flipping the final byte of the LZ4 frame mutates the 4-byte `EndMark` from `0x0000_0000` to `0x0100_0000` (16 MiB > `BlockSize::Max256KB`). Even with SHA-256 bypassed, `lz4_flex::FrameDecoder` rejects the block with `Err(SaveCorrupt { reason: "lz4 frame decode failed: ..." })`. Therefore `.expect_err(...)` does NOT panic; line 144's `assert!` panics with `"unexpected error: SaveCorrupt { reason: \"lz4 frame decode failed: ...\" }"`, which never contains `"bit-flipped body must fail checksum"`. `has_expected` (`L342`) evaluates `False`, falsely failing Gate 4 as `MISSED` even though `spike_s4` turned red and caught the mutant.
- **Root-Cause Fix Spec:**
  1. In `v2/tools/run_rust_mutation_gate.py:288`, change `expect_failure_substr` for RM5 to accept either failure marker (e.g., support `expect_failure_any: tuple[str, ...]` or set `"expect_failure_substr": "unexpected error: SaveCorrupt"` — better: support `expect_failure_substrs: ("unexpected error: SaveCorrupt", "bit-flipped body must fail checksum")` so both LZ4-reject and silent-decode outcomes are accurately detected as caught).
  2. Do **not** touch write-locked `v2/tests/sim-oracle-tests/tests/spike_s4.rs`.
- **LOC Impact:** +6 LOC in `run_rust_mutation_gate.py`.

### RC06-P1-09: `measure_desktop_rss.mjs` divides WMI `Win32_Process.PeakWorkingSetSize` (KiB) by `1024 * 1024` -> peak tree RSS under-reported by **1,024×**
- **Sources:** `R4_N14 P1-1`
- **Verified Locations:**
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs:84, 111, 127, 135, 138, 719-722, 742, 771`
  - **Live Windows Host Verification:** `Get-CimInstance Win32_Process` on this host returned `WorkingSetSize=86,757,376` (bytes) vs `PeakWorkingSetSize=84,724` (**KiB**, `84,724 × 1024 = 86,757,376`), matching `(Get-Process).PeakWorkingSet64=91,533,312` (bytes).
- **Root Cause:** Windows WMI `Win32_Process.WorkingSetSize` is in **bytes**, whereas `Win32_Process.PeakWorkingSetSize` is in **kilobytes (KiB)** (uint32). Line 111 assigns `peakWsBytes = [int64]$p.PeakWorkingSetSize` without multiplying by `1024`, causing `peakWsMiB`, `peakWorkingSetTotalMiB`, and `maxProcessTreePeakMiB` to under-report by exactly `1,024×` (~1.37 MiB for a ~1,400 MiB tree).
- **Root-Cause Fix Spec:**
  1. In `v2/apps/desktop/scripts/win-process-rss.mjs` (extracted from `measure_desktop_rss.mjs:81-141` per `RC06-P3-06`), compute:
     ```powershell
     $gp = Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue
     $peakBytes = if ($null -ne $gp) { [int64]$gp.PeakWorkingSet64 } else { ([int64]$p.PeakWorkingSetSize) * 1024 }
     ```
     (Using `PeakWorkingSet64` avoids 32-bit KiB overflow above 4 TiB and guarantees exact byte units, with `PeakWorkingSetSize * 1024` fallback if the process exited between queries.)
  2. Assert in the harness that `peakWorkingSetTotalMiB >= totalMiB` (modulo process churn) or `peakWsMiB >= rssMiB` per surviving PID as a unit sanity guard.
- **LOC Impact:** Lives in extracted `win-process-rss.mjs` (~110 LOC).

---

## P2 Root Causes

### RC06-P2-01: `napi-steam` `cloud_sync.rs` accepts `meta_len == 0` / corrupt `SaveMeta` JSON and `raw_len == 0` as `valid_header: true`
- **Sources:** `R4_H14 P2-1`
- **Verified Locations:** `v2/edge/napi-steam/src/cloud_sync.rs:283-370` (`L321-334`), test helper `L580-592`; compare `v2/crates/sim-session/src/save.rs:211-214`.
- **Root Cause:** `inspect_save_file` checks magic, format, max bounds, non-empty compressed body, and body SHA-256, but never requires `raw_len > 0` or `meta_len >= 2` / valid UTF-8 JSON object metadata (`SaveMeta`), allowing zero-metadata or garbage-metadata saves to pass pre-cloud verification.
- **Root-Cause Fix Spec:**
  1. In `cloud_sync.rs:321-334`, require `raw_len > 0 && meta_len >= 2`.
  2. While streaming chunks covering `[46 .. 46 + meta_len)`, capture the metadata bytes (bounded by `MAX_TTD2_META_BYTES`) and verify valid UTF-8 trimmed `{...}` containing `"schema_version"`, `"season"`, and `"seed"` (keeping zero `serde_json` dependency in `napi-steam/Cargo.toml`).
  3. Update `make_valid_ttd2` in `cloud_sync.rs:580-592` to write realistic `SaveMeta` JSON and add negative unit tests for `meta_len == 0`, corrupt metadata bytes, and `raw_len == 0`.
- **LOC Impact:** `cloud_sync.rs` non-test LOC increases from 551 -> ~585 (`<= 800`).

### RC06-P2-02: `desktop/src/main/index.ts` `setPermissionCheckHandler` compares raw `requestingOrigin === "app://local"` without URL origin normalization
- **Sources:** `R4_N14 P2-3`
- **Verified Locations:** `v2/apps/desktop/src/main/index.ts:848-866` (`setPermissionCheckHandler` at `L853-855` vs `setPermissionRequestHandler` at `L856-866`).
- **Root Cause:** Chromium/Electron passes `GURL::spec()` with a trailing slash (`"app://local/"` or `"http://127.0.0.1:4173/"`) as `requestingOrigin` to `setPermissionCheckHandler`, whereas `isAllowedPermission` checks exact equality against `"app://local"` (without trailing slash). Consequently, `persistent-storage` (needed for OPFS durability) and `fullscreen` checks are silently denied.
- **Root-Cause Fix Spec:**
  1. Normalize `rawOrigin` inside `isAllowedPermission(permission, rawOrigin, devOrigin)` (in extracted `security.ts`):
     ```ts
     let normalized = "";
     try { normalized = rawOrigin ? new URL(rawOrigin).origin : ""; } catch { normalized = ""; }
     const originOk = normalized === "app://local" || (devOrigin !== null && normalized === devOrigin);
     ```
  2. In `setPermissionCheckHandler((_wc, permission, requestingOrigin, details) => ...)`, pass `requestingOrigin || details.requestingUrl || ""`.
- **LOC Impact:** Lives in `security.ts`.

### RC06-P2-03: `desktop/src/main/index.ts` `child.on("exit")` lacks `simProcess === child` guard on `pendingImportY200` rejection and crash-restart branches
- **Sources:** `R4_N14 P2-1`; **Duplicates merged:** `R4_H14 P2-6`
- **Verified Locations:** `v2/apps/desktop/src/main/index.ts:246-282` (`if (simProcess === child)` wraps only `L252-260`).
- **Root Cause:** A delayed `exit` callback from a superseded utility process still runs `L248-251` (failing in-flight `pendingImportY200` requests belonging to the live replacement child) and `L261-281` (spawning a duplicate orphaned `utilityProcess` or firing a spurious `ttd:sim-crashed` that kills the new child's `pendingRestartDelivery`).
- **Root-Cause Fix Spec:** At `index.ts:246-248`, immediately capture `const isCurrent = simProcess === child; simExitCodes.push(code); if (!isCurrent) { return; }` before touching `pendingImportY200`, `simProcessStatus`, restart spawning, or `ttd:sim-crashed`.
- **LOC Impact:** +3 LOC in `index.ts`.

### RC06-P2-04: `desktop/src/main/index.ts` `runSmokeExitCheck` ignores `simProcessStatus.error` when `addonLoaded === true`, masking native `loadGameDataDir` failures
- **Sources:** `R4_N14 P2-7`; **Duplicates merged:** `R4_H14 P3-8` (note: `H14 P3-8`'s secondary macOS `activate` & `TTD2` magic items are preserved in `RC06-P3-03`)
- **Verified Locations:** `v2/apps/desktop/src/main/index.ts:36-40, 217-224, 487-490`; `v2/apps/desktop/src/main/sim-process.js:750-759`.
- **Root Cause:** `sim-process.js:750-759` emits `dataLoaded: dataPreloaded` and `error: dataLoadError` alongside `addonLoaded: true`. `SimProcessStatus` in `index.ts` omits `dataLoaded`, and `runSmokeExitCheck` (`L487-490`) checks only `if (!simProcessStatus.addonLoaded)`, letting `--smoke-exit` pass while silently falling back to fetching 85 JSON files over HTTP (~80 MiB extra renderer RSS).
- **Root-Cause Fix Spec:**
  1. Add `dataLoaded: boolean` to `SimProcessStatus` (`index.ts:36-40`), populate it from `record["dataLoaded"] === true` at `L217-221`, and reset to `false` on exit.
  2. In `runSmokeExitCheck` (moved to `smoke-runner.ts` per `RC06-P3-06`), fail when `!simProcessStatus.addonLoaded || !simProcessStatus.dataLoaded || simProcessStatus.error !== null`.
  3. Also verify `smoke.simProcess?.dataLoaded === true && smoke.simProcess?.error === null` inside `verify_packaged_release.mjs:297-302` and `smoke-packaged.mjs:62-66`.
- **LOC Impact:** +6 LOC across `index.ts` / `smoke-runner.ts` / `verify_packaged_release.mjs`.

### RC06-P2-05: `sim-process.js` `seasonsSinceRecoverySave` `delta` under-counts multi-season `run_turn_verb` (`season` wraps `0..=3`)
- **Sources:** `R4_N14 P2-6`; **Duplicates merged:** `R4_H14 P2-4`
- **Verified Locations:**
  - `v2/apps/desktop/src/main/sim-process.js:349-354` (`rawBytes` fast path increments by `1`)
  - `v2/apps/desktop/src/main/sim-process.js:419-424` (`value.season > prevSeason ? value.season - prevSeason : 1`)
  - `v2/crates/sim-session/src/host_commands.rs:477-481` (`Reply::SeasonReport { year, season }` where `season` is `0..=3`)
- **Root Cause:** `season` is a `0..=3` season-of-year index, not an absolute season counter. Running `run_turn_verb` with `count: 4` or `count: 20` yields `value.season === prevSeason`, evaluating `delta = 1` instead of `4` or `20` and delaying crash-recovery / autosave writes by up to 4×.
- **Root-Cause Fix Spec:**
  1. Track `lastYear` (`number | null`) and `lastAbsSeason` (`number | null`) alongside `lastSeason` in `sim-process.js`.
  2. Update `lastYear` / `lastSeason` / `lastAbsSeason = year * 4 + season` on `SeasonReport`, `WorldSummary`, `import-y200`, and `loadTtd2Bytes` (once `RC06-P3-07` adds `year`/`season` to `napi-sim`). On `op === "step"` (`HudSummary` has `season` only), increment `lastAbsSeason = (lastAbsSeason ?? 0) + 1`.
  3. Compute `const delta = nextAbs !== null && prevAbs !== null && nextAbs > prevAbs ? nextAbs - prevAbs : 1;`.
  4. On `rawBytes === true` for `SEASON_ADVANCE_COMMANDS`, extract `"year"` and `"season"` from the 256-byte reply prefix regex (`/"year"\s*:\s*(-?\d+)/`, `/"season"\s*:\s*(\d+)/`) to compute the same accurate `delta` without full JSON parse.
- **LOC Impact:** +18 LOC in `sim-process.js` (within split budget).

### RC06-P2-06: `sim-process.js` `writeAtomicFile` lacks Windows `EPERM`/`EBUSY` retry/backoff and leaks `.tmp` files on rename failure
- **Sources:** `R4_H14 P2-5` (atomic write part); **Duplicates merged:** `R4_C04 P3-5` (renameSync part)
- **Verified Locations:** `v2/apps/desktop/src/main/sim-process.js:234-239`.
- **Root Cause:** On Windows, antivirus scanners and Steam Auto-Cloud briefly lock target `.ttd2` files, causing `fs.renameSync(tmp, targetPath)` to throw `EPERM` or `EBUSY`. `writeAtomicFile` does not retry and does not unlink `tmp` in a `catch` block, leaving orphaned `*.tmp` files inside `userData/saves/`.
- **Root-Cause Fix Spec:**
  1. In extracted `v2/apps/desktop/src/main/sim-persistence.js`, implement `writeAtomicFile(targetPath, raw)` with a unique suffix (`${targetPath}.${process.pid}.${Date.now()}.tmp`), a bounded 3-attempt retry loop on `EPERM`/`EBUSY`/`EACCES` (using `Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, delayMs)` for 15/45/100 ms backoff, or simple spin-free synchronous fallback if `SharedArrayBuffer` unavailable), and a `catch` block that best-effort `fs.rmSync(tmp, { force: true })` before rethrowing.
- **LOC Impact:** Lives in extracted `sim-persistence.js` (~220 LOC).

### RC06-P2-07: `WORLD_REPLACE_COMMANDS` drift across `sim-process.js`, `wasm_worker.ts`, and `session_ops.ts`
- **Sources:** `R4_H17 P2-5`
- **Verified Locations:**
  - `v2/apps/desktop/src/main/sim-process.js:17-22` (has `rollback_divine_checkpoint`, lacks `load_from_slot`)
  - `v2/apps/web/src/client/wasm_worker.ts:119-124` (has `load_from_slot`, lacks `rollback_divine_checkpoint`)
  - `v2/apps/web/src/ui/shell/session_ops.ts:43-60` (has `load_from_slot`, lacks `rollback_divine_checkpoint`)
- **Root Cause:** Three hand-maintained copies of `WORLD_REPLACE_COMMANDS` diverged during Wave 4/10. In WASM/Web, `rollback_divine_checkpoint` fails to cancel active multi-step runs or reset UI caches (`replacedWorld === false`). In Desktop, `load_from_slot` does not cancel an active run (note: `SimHost::handle_load_from_slot` currently returns `host_storage_required`, so it never falsely flips `hasLoadedWorld` on error).
- **Root-Cause Fix Spec:**
  1. Export one canonical `WORLD_REPLACE_COMMAND_KINDS = ["new_game", "import_godot_json", "load_ttd2", "load_from_slot", "rollback_divine_checkpoint"] as const` from `@ttd/bridge-types` (`v2/packages/bridge-types/src/client.ts`) and mirror the exact 5-element set in `v2/apps/desktop/src/main/sim-protocol.js` (with a unit test asserting equality against `bridge-types`).
  2. **Cross-Lane Handoff (Web Client/Shell):** Import `WORLD_REPLACE_COMMAND_KINDS` in both `wasm_worker.ts:119` and `session_ops.ts:43-60`.
- **LOC Impact:** Net -6 LOC across files.

### RC06-P2-08: `run_rust_mutation_gate.py` compile-error detector misses non-`E` rustc/macro/linker errors and contends on shared `.targets/slot-2`
- **Sources:** `R4_C04 P2-10`; **Duplicates merged:** `R4_H14 P3-10`
- **Verified Locations:** `v2/tools/run_rust_mutation_gate.py:45, 341`.
- **Root Cause:** Line 341 checks `is_compile_error = runner == "cargo_nextest" and "error[E" in combined`. Syntax errors, proc-macro errors, linker failures, and `-D` lint errors emit `error: could not compile` or `\nerror:` without an `[E####]` code, causing a broken mutant that failed to compile to be misclassified as a valid test failure. In addition, defaulting `CARGO_TARGET_DIR` to `v2/.targets/slot-2` risks Cargo lock contention when parallel sessions use `slot-2`.
- **Root-Cause Fix Spec:**
  1. Replace `L341` with a helper `_is_compile_error(runner: str, combined: str) -> bool`: for `cargo_nextest`, return `True` if any of `"error[E"`, `"error: could not compile"`, `"error: aborting due to"`, `"linking with "`, or `re.search(r"(?m)^error:", combined)` matches; for `web_test_unit`, detect `SyntaxError:` / `ERR_MODULE_NOT_FOUND`.
  2. Respect `os.environ.get("CARGO_TARGET_DIR")` before falling back to `V2_ROOT / ".targets" / "slot-mutant"` (dedicated non-contending slot, still inside gitignored `v2/.targets/`).
- **LOC Impact:** +12 LOC in `run_rust_mutation_gate.py`.

### RC06-P2-09: `measure_desktop_rss.mjs` harness accuracy & reliability bugs (WebGL2 probe leak, Map `<canvas>` fallback, TOCTOU port, missing `Log.enable`, hidden `.ttd-sr-only` rail click, unguarded blocking modals)
- **Sources:** `R4_N14 P2-5`; **Duplicates merged:** `R4_C04 P2-1` (note: see Rejected False Positives regarding `WorkingSetSize` vs `WorkingSetPrivate`)
- **Verified Locations:**
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs:49-65, 402` (`pickFreePort` closes TCP probe before Electron binds `--remote-debugging-port`)
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs:351-366` (`openRailWindow` clicks hidden `.ttd-sr-only` button rendered by `WindowIconRail.tsx:287-299` instead of opening `btn-rail-more`)
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs:441-450` (subscribes to `Runtime.enable` only, omitting `Log.enable` / `Log.entryAdded` browser/CSP/404/GPU errors)
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs:473-485` (`gpuInfo` WebGL2 probe leaks a live `WebGL2RenderingContext` without calling `WEBGL_lose_context.loseContext()`)
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs:591` (`waitCanvasMounted` falls back to `|| document.querySelector("canvas")`, matching the persistent Map canvas)
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs:678-698` (`stepOneSeason` times out without diagnosing blocking event/mercy/perk modals during the 8 live ticks)
- **Root Cause:** Multiple harness shortcuts weaken the trustworthiness of packaged real-GPU RSS runs (leaking a probe GPU context, masking screen canvas mount failures via the Map canvas, bypassing the visible `More…` drawer, missing Chromium `Log` domain errors, and racing on port allocation).
- **Root-Cause Fix Spec (alongside modular split in `RC06-P3-06`):**
  1. **WebGL2 probe (`L473-485`):** Capture vendor/renderer strings and immediately call `gl.getExtension("WEBGL_lose_context")?.loseContext(); c.width = 0; c.height = 0;`.
  2. **Canvas check (`L591`):** Remove `|| document.querySelector("canvas")` so `waitCanvasMounted` checks strictly `document.querySelector(scopeSelector + " canvas")`.
  3. **CDP `Log` domain (`L441-450`):** Send `Log.enable` and record `Log.entryAdded` entries with `entry.level === "error"` into `consoleErrors`.
  4. **Eliminate port TOCTOU (`L49-65, 402`):** Unless `TTD_CDP_PORT` is explicitly set, launch Electron with `--remote-debugging-port=0` and parse `DevTools listening on ws://127.0.0.1:(\d+)/` from `childStderr` to derive `debugPort`.
  5. **Real visible rail interaction (`L351-366`):** Check visibility (`el.offsetParent !== null && !el.closest(".ttd-sr-only")`) before direct clicking; otherwise click `btn-rail-more`, wait for `[data-testid="rail-more-drawer"] [data-testid="btn-open-window-${windowId}"]`, and click it.
  6. **Blocking modal diagnostics (`L678-698`):** Inside `stepOneSeason`'s wait loop, detect open blocking overlays (`[data-testid="overlay-event_modal"]`, `[data-testid="overlay-perk_picker"]`) and throw an explicit diagnostic error (or handle cleanly) instead of a generic 30 s timeout; also optionally record `privateWsTotalMiB` alongside conservative `totalMiB` (keeping `totalMiB <= 1,400 MiB` as the gating budget matching v1 `1,637.93 MiB`).
- **LOC Impact:** Split into `cdp-client.mjs` (~260 LOC), `win-process-rss.mjs` (~110 LOC), and `measure_desktop_rss.mjs` (~490 LOC).

### RC06-P2-10: `verify_packaged_release.mjs` & `compare_v1_v2.py` compare `report.exeBuildTime` against `app.asar`/`native/*` mtimes -> false-positive stale failures after partial restaging
- **Sources:** `R4_N14 P2-2`; **Duplicates merged:** `R4_H14 P3-6`
- **Verified Locations:**
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs:487` (`exeBuildTime = fs.statSync(exePath).mtime.toISOString()`)
  - `v2/apps/desktop/scripts/verify_packaged_release.mjs:227-236, 453-475`
  - `v2/tools/compare_v1_v2.py:551-574`
- **Root Cause:** Both verifiers compare `report.exeBuildTime` (the mtime of `Ten Thousand Daos.exe`) against `max(exe.mtime, app.asar.mtime, resources/native/*.mtime)`. Whenever `app.asar` or a native addon is restaged without touching the `.exe`, `report.exeBuildTime` stays older than `latestArtifactMs` even after a fresh `measure_desktop_rss.mjs` run, permanently flagging fresh RSS reports as stale. Additionally, `verify_packaged_release.mjs:227-236` does not fail if `build-manifest.json` is absent, and `latestArtifactMs` omits `resources/fixtures/`.
- **Root-Cause Fix Spec:**
  1. In both `verify_packaged_release.mjs:453-475` and `compare_v1_v2.py:551-574`, compare `Date.parse(report.writtenAt)` (when the RSS run actually ran) against `latestArtifactMs` (including `exePath`, `appAsarPath`, `resources/native/*`, and `resources/fixtures/*`).
  2. Separately verify `typeof report.exeBuildTime === "string" && Math.abs(Date.parse(report.exeBuildTime) - fs.statSync(exePath).mtimeMs) <= 1000` to confirm the `.exe` binary itself hasn't changed since measurement.
  3. In `verify_packaged_release.mjs:227-236`, push a failure if `manifest === null` (`missing build-manifest.json`).
- **LOC Impact:** +10 LOC in `verify_packaged_release.mjs` (~635 LOC `<= 800`), +8 LOC in `compare_gates.py`.

### RC06-P2-11: `verify_packaged_release.mjs` & `smoke-packaged.mjs` `spawnSync` timeouts leak Electron child process trees on Windows
- **Sources:** `R4_H14 P2-8`
- **Verified Locations:** `v2/apps/desktop/scripts/verify_packaged_release.mjs:264, 389`, `v2/apps/desktop/scripts/smoke-packaged.mjs:33` (and `v2/apps/desktop/scripts/spike_s1_s2.mjs:42`).
- **Root Cause:** When `spawnSync(..., { timeout })` expires on Windows, Node kills only the direct child PID (`node measure_desktop_rss.mjs` or the Electron main process), bypassing `measure_desktop_rss.mjs`'s `finally { taskkill /T /F }` and leaving Electron renderer, GPU, and utility processes orphaned.
- **Root-Cause Fix Spec:**
  1. Create **`v2/apps/desktop/scripts/spawn-with-tree-kill.mjs`** (~75 LOC) exporting `async function spawnWithTreeKill(command, args, { cwd, env, timeoutMs })`: spawns child asynchronously, buffers stdout/stderr, and on timeout executes `spawnSync("taskkill", ["/PID", String(child.pid), "/T", "/F"], { stdio: "ignore" })` on `win32` (or `SIGTERM` -> `SIGKILL` process group kill on POSIX), returning `{ status, stdout, stderr, timedOut, error }`.
  2. Replace `spawnSync` calls in `verify_packaged_release.mjs:264, 389`, `smoke-packaged.mjs:33`, and `spike_s1_s2.mjs:42` with `await spawnWithTreeKill(...)`.
- **LOC Impact:** New helper 75 LOC; `verify_packaged_release.mjs` stays `<= 650` LOC.

### RC06-P2-12: `electron-builder.yml` drifted from `pack-dir.mjs` (broken `web-dist/**/*` source path and missing `resources/fixtures/`)
- **Sources:** `R4_N14 P2-8`; **Duplicates merged:** `R4_H14 P2-7`, `R4_C04 P2-11`
- **Verified Locations:** `v2/apps/desktop/electron-builder.yml:11-38` vs `v2/apps/desktop/scripts/pack-dir.mjs:206, 247-273`.
- **Root Cause:** `electron-builder.yml` lists `- web-dist/**/*` relative to `v2/apps/desktop/` (where no `web-dist/` exists — Vite outputs to `../web/dist`) and omits `fixtures/y200_prestate.{json,ttd2}` from `extraResources`, so invoking `electron-builder` directly creates an unusable package missing both the renderer bundle and Y200 fixture.
- **Root-Cause Fix Spec:**
  1. Update `v2/apps/desktop/electron-builder.yml`:
     - Replace `- web-dist/**/*` with an explicit file mapping `{ from: "../web/dist", to: "web-dist", filter: ["**/*"] }`.
     - Add an `extraResources` entry staging `y200_prestate.json` (and pre-encoded `.ttd2` when present) from `../../tests/sim-oracle-tests/fixtures` into `fixtures`.
     - Add a header comment noting `scripts/pack-dir.mjs` is the canonical offline deterministic packager and must stay aligned with `electron-builder.yml`.
- **LOC Impact:** +10 LOC in `electron-builder.yml` (~62 LOC).

### RC06-P2-13: `compare_v1_v2.py` preview port-reuse race on `--strictPort` and missing child-liveness check in `_wait_http_ok`
- **Sources:** `R4_N14 P2-4` (also absorbs `R4_H14 P3-11`'s obsolete shadow-probe observation)
- **Verified Locations:** `v2/tools/compare_v1_v2.py:770-781, 977-1040, 1262`; `v2/apps/web/vite.config.ts:79-96` (already fixes preview `/assets/*` precedence).
- **Root Cause:** `_probe_vite_preview_shadow_bug` starts `vite preview --port {port} --strictPort`, kills it with `taskkill /F /T`, and `_capture_v2_playwright` immediately respawns `vite preview --port {port} --strictPort` on the same port without waiting for OS socket release (Windows `EADDRINUSE` flake). Worse, `_wait_http_ok` never checks `proc.poll()`, so if `vite preview` exits immediately due to a port conflict, `_wait_http_ok` either gets HTTP 200 from an unrelated server or hangs 15–25 s.
- **Root-Cause Fix Spec:**
  1. Update `_wait_http_ok(url: str, timeout_s: float = 25.0, proc: subprocess.Popen[str] | None = None)` (in extracted `compare_preview.py`) to check `if proc is not None and proc.poll() is not None: raise RuntimeError(...)` on every poll iteration.
  2. Eliminate the kill-and-respawn race: start `vite preview` ONCE (binding an ephemeral free port when `--port 0`, or the explicit `--port`), probe `{bundle_path}` against that live server, and **keep using that exact running `vite preview` process** whenever `status == 200`; only tear it down and start `_start_dist_preview_server` on a fresh port if `status == 404`.
- **LOC Impact:** Net -15 LOC inside extracted `v2/tools/compare_preview.py`.

### RC06-P2-14: `compare_v1_v2.py` `_collect_failed_gates` & `run_perf` omit critical visual, parity, soak-completeness, and real-GPU RSS checks
- **Sources:** `R4_H14 P2-12`
- **Verified Locations:** `v2/tools/compare_v1_v2.py:551-582, 1126, 1221, 1236, 1246, 1455-1495`.
- **Root Cause:** `_collect_failed_gates` ignores recorded failures in `webglWarnings`, `dao_do.escClosed`, `combat.escClosed`, `combat.hasLegacyFightBackOverlap`, per-shot `overflowX`, `esc_router_live_test.mentions_40960`, `v2_validate_data.ok`, `v2_ttd2_import.ok`, and missing keys in `v2_soaks_800s` (an empty dict passes vacuously). Similarly, `run_perf`'s `rss-report.json` validation skips `isRealGpu`, `REQUIRED_RSS_PHASES`, `livingAfterMenuFromEmpty`, `renderChecks`, `displayInfo`, and `error` enforced by `verify_packaged_release.mjs`.
- **Root-Cause Fix Spec (in extracted `v2/tools/compare_gates.py`):**
  1. In `_collect_failed_gates`:
     - **Perf:** Require `(perf.get("v2_validate_data") or {}).get("ok") is True`, `(perf.get("v2_ttd2_import") or {}).get("ok") is True`, and all 4 expected soak keys `("off", "compact", "full_6000", "live_2400")` present in `v2_soaks_800s` with `ok is True`.
     - **Parity:** Require `(parity.get("esc_router_live_test") or {}).get("mentions_40960") is True`.
     - **Visuals:** Fail on non-empty `v2.get("webglWarnings")`, any shot with `overflowX is True`, `shots["dao_do"].get("escClosed") is not True`, `shots["combat"].get("escClosed") is not False` *(note: Fight must **not** close on Esc — v1 `esc_router.gd:22-23` opens Settings instead!)*, or `shots["combat"].get("hasLegacyFightBackOverlap") is True`.
  2. In `run_perf` RSS validation (`L551-580`), enforce the same `isRealGpu`, `REQUIRED_RSS_PHASES` (all 10), `livingAfterMenuFromEmpty in ("—", "0")`, `renderChecks` (`daoDo`, `fight`, `fightAfter8`, `sect`), non-zero `displayInfo`, and absent `error` checks as `verify_packaged_release.mjs:477-527`.
- **LOC Impact:** Lives in extracted `v2/tools/compare_gates.py` (~450 LOC).

### RC06-P2-15: `oracle_diff.py` (write-locked) `evaluate_soak_bounds` silently skips missing soak metric keys **[REQUIRES `ALLOW_LOCK_EDIT=1`]**
- **Sources:** `R4_H14 P2-13`
- **Verified Locations:** `v2/tools/oracle_diff.py:300-310` (`if key not in metrics: continue` at `L307`); write-locked per `v2/AGENTS.md` §5.
- **Root Cause:** Skipping absent keys in `SOAK_CHECK_BOUNDS` allows truncated or schema-drifted soak JSON payloads (even `{}`) to pass `evaluate_soak_bounds` with zero violations.
- **Root-Cause Fix Spec (only after explicit `ALLOW_LOCK_EDIT=1` authorization):**
  1. Replace `if key not in metrics: continue` with recording a `missing_soak_metric` violation (excused only if matched by a signed `oracle_deviations.json` entry) unless the caller explicitly passes `allow_partial=True` for unit tests.
  2. Add a unit test verifying an empty `metrics={}` fails with `len(SOAK_CHECK_BOUNDS)` missing-metric violations.
- **LOC Impact:** +12 LOC in `v2/tools/oracle_diff.py` (~588 LOC).

### RC06-P2-16: `sim-cli` `run_import_save` Formula H ledger-gap check accepts `NaN`
- **Sources:** `R4_H14 P2-10`
- **Verified Locations:** `v2/edge/sim-cli/src/main.rs:377` (`if gap.abs() >= 1e-5`); compare `v2/crates/sim-session/src/save_world.rs:172` (`if !gap.is_finite() || gap.abs() >= 1e-5`).
- **Root Cause:** In IEEE-754 floating-point, `f64::NAN.abs() >= 1e-5` evaluates to `false`, allowing a `NaN` ledger conservation gap to pass `sim-cli import-save`.
- **Root-Cause Fix Spec:** Change `v2/edge/sim-cli/src/main.rs:377` to `if !gap.is_finite() || gap.abs() >= 1e-5`.
- **LOC Impact:** Net 0 LOC (`sim-cli/src/main.rs` = 472 LOC).

### RC06-P2-17: `sim-cli` `soak_cmd.rs` double-decodes `TTD2` inside timed `seed_ms`, leaves `p99_ms_per_season` null / mixes parallel contention, and runs Windows RSS PowerShell query without timeout
- **Sources:** `R4_H14 P2-9`; **Duplicates merged:** `R4_C04 P2-12`
- **Verified Locations:**
  - `v2/edge/sim-cli/src/soak_cmd.rs:147-180, 228-239, 255-268`
  - `v2/crates/sim-session/src/soak_runner_eval.rs:16-20` (`measure_ttd2_decode_s` decodes `archive` inside timed `run_seed_soak` and returns `f64::INFINITY`, then `soak_cmd.rs:235` decodes `archive` a second time!)
- **Root Cause:**
  1. `run_seed_soak` performs a wasted `decode_world_ttd2` inside `soak_cmd.rs`'s `t0 = Instant::now()` measurement window, inflating `mean_ms_per_season` and `p99_seed_mean_ms_per_season`, and then `run_one_seed` decodes it again.
  2. `run_seed_soak` returns no per-season step durations, forcing `p99_ms_per_season: null`, while parallel multi-seed execution mixes CPU/RAM contention into `mean_ms_per_season`.
  3. Windows `peak_rss_mib()` spawns `powershell` with `.output()` (no timeout) and reports process-wide multi-worker peak RSS without labeling scope.
- **Root-Cause Fix Spec:**
  1. **Cross-Lane (`sim-session`):** Remove the wasted `let _ = decode_world_ttd2(archive);` inside `soak_runner_eval.rs:19` (timing is already owned by `sim-cli`/`soak_35_checks` via `apply_checkpoint_load_timing`), and expose an optional `on_season_complete: Option<&mut dyn FnMut(u32)>` hook on `run_seed_soak` so `sim-cli` (outside deterministic `sim-session`) can record per-season `Instant` deltas and compute honest `p99_ms_per_season`!
  2. **In `v2/edge/sim-cli/src/soak_cmd.rs`:** Add a `--workers <N>` flag (defaulting to existing behavior; `--workers 1` for uncontended latency measurements), record `peak_rss_scope: if workers > 1 { "all_workers" } else { "single_worker" }`, and replace blocking `.output()` in Windows `peak_rss_mib()` with `.spawn()` + bounded 5 s `try_wait()` poll + `.kill()` on timeout.
- **LOC Impact:** +35 LOC in `soak_cmd.rs` (~330 LOC `<= 800`).

### RC06-P2-18: `sim-session` `run_fight_batch --parallel` silently drops panicked worker chunks (affects `sim-cli fight-batch --parallel`)
- **Sources:** `R4_H14 P2-11`
- **Verified Locations:** `v2/crates/sim-session/src/soak_runner_ratings.rs:549-560`; called by `v2/edge/sim-cli/src/fight_batch_cmd.rs:34`.
- **Root Cause:** `for h in handles { if let Ok(part) = h.join() { merged.extend(part); } }` silently discards any chunk whose worker thread panicked, returning `Ok(out)` with truncated fight results instead of an error.
- **Root-Cause Fix Spec (Cross-Lane Handoff to `sim-session`):**
  1. Collect `Result<Vec<FightBatchResult>, String>` from `std::thread::scope`, returning `Err("fight-batch parallel worker thread panicked".to_owned())` if any `h.join()` returns `Err(_)`.
  2. In `v2/edge/sim-cli/src/fight_batch_cmd.rs:34-37`, add a defense-in-depth assertion `if results.len() != requests.len() { return Err(...); }`.
- **LOC Impact:** +5 LOC in `soak_runner_ratings.rs`, +4 LOC in `fight_batch_cmd.rs` (65 LOC).

### RC06-P2-19: `sim-process.js` & `PortRpcSession.post` leak raw domain error codes into `SimError["code"]` union
- **Sources:** `R4_H17 P2-4`
- **Verified Locations:**
  - `v2/apps/desktop/src/main/sim-process.js:385-397` (returns `error: { code: value.error.code, message }` with domain codes like `"observer_mode"`, `"event_waiting"`, `"no_sect"`)
  - `v2/apps/web/src/client/wasm_worker.ts:238-246` (same behavior)
  - `v2/apps/web/src/client/port_protocol.ts:136-146, 277-285` (`normalizeSimError` runs on `step` only, not `post`)
  - `v2/packages/bridge-types/src/client.ts:17-20` (`SimError["code"]` is strictly `"invalid_command" | "busy" | "sim_fault" | "transport_closed" | "aborted"`)
  - **Critical Interrogation Warning:** `v2/apps/web/src/ui/components/window_runtime.ts:380-386` reads `reply.error.code` for UI error reporting; naively coercing domain codes into `"sim_fault"` would destroy domain error codes!
- **Root-Cause Fix Spec:**
  1. Extend `SimError` in `v2/packages/bridge-types/src/client.ts:17-20` with optional `readonly domainCode?: string`.
  2. In `sim-process.js:385-397` (and `wasm_worker.ts:238-246` via Cross-Lane Handoff), when `value.kind === "error"`, emit `{ code: "invalid_command", domainCode: rawDomainCode, message }` (preserving `"busy"` if `rawDomainCode === "busy"`).
  3. In `PortRpcSession.post()` (`port_protocol.ts:281`), run `normalizeSimError(res.reply.error)` while preserving `domainCode` on the returned `SimError`, and update `window_runtime.ts:384` to read `reply.error.domainCode ?? reply.error.code`.
- **LOC Impact:** +6 LOC in `sim-process.js`, +8 LOC in `port_protocol.ts` / `client.ts`.

---

## P3 Root Causes

### RC06-P3-01: `steam-controller.ts` combines JS and Rust callback panics with `Math.max` instead of summation
- **Sources:** `R4_N14 P3-3`
- **Verified Locations:** `v2/apps/desktop/src/main/steam-controller.ts:280, 294, 319`.
- **Root Cause:** Two JS callback exceptions (`jsPanicCount = 2`) plus one Rust FFI panic (`res.panicCount = 1`) total 3 errors, but `Math.max(2, 1) === 2 < STEAM_MAX_CALLBACK_PANICS (3)`, delaying circuit-breaker activation.
- **Root-Cause Fix Spec:** Replace all three `Math.max(...)` assignments with `panicCount = jsPanicCount + (lastCallbackResult?.panicCount ?? 0)`.
- **LOC Impact:** Net 0 LOC.

### RC06-P3-02: `--smoke-exit` is active in packaged builds without an explicit QA env opt-in
- **Sources:** `R4_C04 P3-4`
- **Verified Locations:** `v2/apps/desktop/src/main/index.ts:32`; callers `v2/apps/desktop/scripts/smoke-packaged.mjs:33`, `v2/apps/desktop/scripts/verify_packaged_release.mjs:264`.
- **Root Cause:** `IS_SMOKE_EXIT_MODE = process.argv.includes("--smoke-exit")` runs in packaged builds so release verifiers can invoke it, meaning a retail Steam user passing `--smoke-exit` (or a launcher flag collision) would launch offscreen and auto-exit.
- **Root-Cause Fix Spec:** Gate packaged `--smoke-exit` on `(!app.isPackaged || process.env["TTD_ALLOW_PACKAGED_SMOKE"] === "1") && process.argv.includes("--smoke-exit")`, and set `env["TTD_ALLOW_PACKAGED_SMOKE"] = "1"` in `smoke-packaged.mjs` and `verify_packaged_release.mjs`.
- **LOC Impact:** +3 LOC across 3 files.

### RC06-P3-03: `desktop/src/main/index.ts` `before-quit` lacks re-entrancy guard, `runSmokeExitCheck` flushes stdout asynchronously before `app.exit()`, plus macOS `activate` & `sim-process.js` `TTD2` magic check
- **Sources:** `R4_N14 P3-4` (plus secondary items preserved from `R4_H14 P3-8`)
- **Verified Locations:** `v2/apps/desktop/src/main/index.ts:603-612, 767-839, 841-845`; `v2/apps/desktop/src/main/sim-process.js:259`.
- **Root Cause:**
  1. While `before-quit` awaits `simProcess` exit (up to 1,500 ms), `shutdownComplete` stays `false`; a second quit event registers duplicate timers, `once("exit")` listeners, and `{ type: "shutdown" }` posts.
  2. `runSmokeExitCheck` calls async `process.stdout.write(...)` followed synchronously by `app.exit(...)`, risking truncated `TTD_SMOKE_REPORT` on non-blocking pipes (Linux/macOS).
  3. `index.ts:841-845` keeps macOS alive on `window-all-closed` without an `app.on("activate", ...)` handler to recreate `mainWindow`.
  4. `sim-process.js:259` checks `raw.length < 46` without checking the 4-byte `TTD2` magic header before overwriting `autosave.ttd2`.
- **Root-Cause Fix Spec:**
  1. Guard `before-quit` with `let shutdownStarted = false; if (shutdownStarted) { event.preventDefault(); return; } shutdownStarted = true;`.
  2. Flush `TTD_SMOKE_REPORT` via `fs.writeSync(1, ...)` before `app.exit(...)` (in extracted `smoke-runner.ts`).
  3. Add `app.on("activate", () => { if (mainWindow === null && !isQuitting) { if (simProcess === null) simProcess = spawnSimProcess(); mainWindow = createMainWindow(); } });`.
  4. In `sim-persistence.js` (`writeCrashRecoverySnapshot`), validate `raw.length >= 46 && raw.subarray(0, 4).toString("ascii") === "TTD2"`.
- **LOC Impact:** +12 LOC total (within split budget).

### RC06-P3-04: Packaging scripts hygiene drift (`pack-dir.mjs` manifest & pre-encode, `apply-fuses.mjs` macOS signature & optional fuses, `stage-native.mjs` `release-node` profile)
- **Sources:** `R4_N14 P3-5`; **Duplicates merged:** `R4_H14 P3-3`, `R4_H14 P3-4`, `R4_H14 P3-5`
- **Verified Locations:**
  - `v2/apps/desktop/scripts/pack-dir.mjs:256-282, 312-316`
  - `v2/apps/desktop/scripts/apply-fuses.mjs:27-35`
  - `v2/apps/desktop/scripts/stage-native.mjs:21, 71-74` vs `v2/Cargo.toml:69-74` (`[profile.release-node]` with `strip = "symbols"`)
- **Root Cause:**
  1. `pack-dir.mjs` records only 3 of the 5 fuses applied by `apply-fuses.mjs` into `build-manifest.json`, logs a warning instead of failing if `y200_prestate.ttd2` pre-encoding fails, does not assert `electron-updater` absence during pack, and notes `win.icon` (`signAndEditExecutable: false`).
  2. `apply-fuses.mjs` omits `resetAdHocDarwinSignature: process.platform === "darwin"` (required on Apple Silicon to prevent `SIGKILL` after binary fuse flipping) and leaves optional `EnableCookieEncryption` / `EnableEmbeddedAsarIntegrityValidation` unset.
  3. `stage-native.mjs --release` builds `--release` instead of `--profile release-node`, staging an unstripped ~26 MiB `napi-sim.node`.
- **Root-Cause Fix Spec:**
  1. In `pack-dir.mjs:312-316`, emit all 5 fuse keys (`runAsNode`, `enableNodeCliInspectArguments`, `enableNodeOptionsEnvironmentVariable`, `onlyLoadAppFromAsar`, `grantFileProtocolExtraPrivileges`), throw on `y200_prestate.ttd2` pre-encode failure unless `--allow-missing-ttd2`, and assert zero `electron-updater` entries in `package.json` / `resources/`.
  2. In `apply-fuses.mjs:28-35`, pass `resetAdHocDarwinSignature: process.platform === "darwin"` (and evaluate enabling `EnableCookieEncryption: true`; keep `EnableEmbeddedAsarIntegrityValidation` gated on signed release builds).
  3. In `stage-native.mjs:21, 71-74`, switch `--release` to `profile = "release-node"` and `cargoArgs.push("--profile", "release-node")`.
- **LOC Impact:** +10 LOC across packaging scripts (all `<= 350` LOC).

### RC06-P3-05: `v2_check.py` JS regex-literal blanking bug, missing `HashSet`/`#[expect(clippy::...)]` patterns, and `LOCKED_PATTERNS` drift
- **Sources:** `R4_N14 P3-2`; **Duplicates merged:** `R4_H14 P3-9`
- **Verified Locations:** `v2/tools/v2_check.py:61-71, 91, 95, 260-296` vs `v2/AGENTS.md` §4–§5 & `v2/clippy.toml:7`.
- **Root Cause:**
  1. `_strip_js_comments_and_strings` does not tokenize JS regex literals `/.../`, so `/['"]/` opens a phantom string that blanks subsequent source lines from `gate_banned()`.
  2. `STD_HASHMAP_RE` (`L91`) checks `HashMap` only, missing `std::collections::HashSet`.
  3. `ALLOW_CLIPPY_RE` (`L95`) matches `#[allow(...)]` only, missing Rust 1.81+ `#[expect(clippy::...)]`, as well as `#[allow(unsafe_code|warnings|dead_code)]`.
  4. `LOCKED_PATTERNS` (9 entries) exceeds `v2/AGENTS.md` §5's documented 4 paths and omits `v2/tools/run_rust_mutation_gate.py`.
- **Root-Cause Fix Spec:**
  1. In extracted `v2/tools/v2_check_scanners.py`, tokenize JS regex literals (following expression-prefix tokens `(`, `=`, `:`, `,`, `!`, `?`, `[`, `{`, `;`, `return`, `case`, operators) including `[...]` character classes.
  2. Update `STD_HASHMAP_RE` to `Hash(?:Map|Set)`, update `ALLOW_CLIPPY_RE` to `#!?\[\s*(?:allow|expect)\s*\(([^)]*)\)`, and flag unapproved `unsafe_code`/`warnings` allows in `crates/`.
  3. Sync `LOCKED_PATTERNS` with `v2/AGENTS.md` §5 (and lock `v2/tools/run_rust_mutation_gate.py` once `RC06-P0-04`, `RC06-P0-05`, `RC06-P1-08`, and `RC06-P2-08` land).
  4. Optionally add a `bridge-types-dist` staleness check to `v2_check.py` (see Cross-Lane Handoff for `R4_C04 P0-3`).
- **LOC Impact:** Absorbed by splitting `v2_check.py` (`RC06-P3-06`).

### RC06-P3-06: File-size soft-cap violations (`index.ts` 874, `sim-process.js` 884, `measure_desktop_rss.mjs` 851, `compare_v1_v2.py` 1,707, `v2_check.py` 1,151) & `SIZE_EXTS` omission of `.js`
- **Sources:** `R4_N14 P3-1`; **Duplicates merged:** `R4_H14 P3-1`, `R4_C04 P2-6` *(note: `cloud_sync.rs` 551 non-test LOC, `verify_packaged_release.mjs` 624 LOC, and `sim-api/{command,view}.rs` 694/707 LOC are NOT violations of `v2/AGENTS.md` §3's 800-LOC cap — see Rejected False Positives)*
- **Verified Locations:**
  - `v2/apps/desktop/src/main/index.ts` (**874 LOC** — active `v2_check.py --only sizes` warning)
  - `v2/apps/desktop/src/main/sim-process.js` (**884 LOC** — bypasses `SIZE_EXTS`)
  - `v2/apps/desktop/scripts/measure_desktop_rss.mjs` (**851 LOC**)
  - `v2/tools/compare_v1_v2.py` (**1,707 LOC** — exceeds even the 1,500 waiver ceiling)
  - `v2/tools/v2_check.py` (**1,151 LOC**), `v2/tools/export_inventories.py` (1,111), `v2/tools/run_mutation_gate.py` (1,021)
  - `v2/tools/v2_check.py:57` (`SIZE_EXTS = frozenset({".rs", ".ts", ".tsx", ".css"})`)
- **Root-Cause Fix Spec (Concrete Split Architecture Keeping Every File `<= 680` LOC):**
  | Monolith (Current LOC) | Target Split Modules & Est. LOC |
  |---|---|
  | `v2/apps/desktop/src/main/index.ts` (874) | `index.ts` (~520) + `security.ts` (~150) + `smoke-runner.ts` (~240) + `save-slots.ts` (~90) |
  | `v2/apps/desktop/src/main/sim-process.js` (884) | `sim-process.js` (~540) + `sim-persistence.js` (~220) + `sim-protocol.js` (~120) *(update `desktop/package.json` `build` script to copy all `src/main/sim-*.js` into `dist/main/`)* |
  | `v2/apps/desktop/scripts/measure_desktop_rss.mjs` (851) | `measure_desktop_rss.mjs` (~490) + `cdp-client.mjs` (~260) + `win-process-rss.mjs` (~110) |
  | `v2/tools/compare_v1_v2.py` (1,707) | `compare_v1_v2.py` (~680) + `compare_preview.py` (~550) + `compare_gates.py` (~450) |
  | `v2/tools/v2_check.py` (1,151) | `v2_check.py` (~620) + `v2_check_scanners.py` (~320) + `v2_check_codemap.py` (~220) |
  - Update `gate_sizes()` in `v2_check.py:57` to also enforce the 800-LOC soft cap on `.js` runtime files under `v2/apps/desktop/src/` (avoiding regressions in `sim-process.js`).

### RC06-P3-07: `napi-sim` `import_godot_json_bytes` & `load_ttd2_bytes` omit `year`/`season` from JSON reply
- **Sources:** `R4_N14 P3-6`; **Duplicates merged:** `R4_H14 P3-2`
- **Verified Locations:** `v2/edge/napi-sim/src/lib.rs:105-129, 132-155`; consumer `v2/apps/desktop/src/main/sim-process.js:845-847`.
- **Root Cause:** Both N-API import/load methods serialize only `living_count`, `province_count`, and `sect_count`, omitting `summary.year` and `summary.season`. `sim-process.js:845-847` checks `if (typeof value.season === "number")`, leaving `lastSeason` stale at `0` until the next `step`/`post`.
- **Root-Cause Fix Spec:** In `v2/edge/napi-sim/src/lib.rs:110-118` and `136-144`, include `"year":{},"season":{}` from `summary.year` and `summary.season` in both JSON replies, and update `sim-process.js:735-740` & `844-848` to sync `lastYear`, `lastSeason`, and `lastAbsSeason` from both `loadTtd2Bytes` (crash recovery) and `import-y200`.
- **LOC Impact:** +4 LOC in `napi-sim/src/lib.rs` (229 LOC).

### RC06-P3-08: `sim-cli` minor CLI edge cases (`run_post`, `--ttd2-bench`, `rate_cast_cmd`, `soak_cmd`)
- **Sources:** `R4_H14 P3-7`
- **Verified Locations:**
  - `v2/edge/sim-cli/src/main.rs:241-258` (`run_post` matches literal `r#"{"kind":"step"}"#` failing on whitespace variants and ignores stdin/stdout errors with exit `0`)
  - `v2/edge/sim-cli/src/main.rs:449-454` (`--ttd2-bench` roundtrip check compares only `living`, `provinces`, `sects` — omits `people`, `items`, `ties`, `events`, `places`, `regions`, and `loaded.db.audit()`)
  - `v2/edge/sim-cli/src/rate_cast_cmd.rs:43` (error message formats raw `{workers}` instead of `{effective_workers}`)
  - `v2/edge/sim-cli/src/soak_cmd.rs:42-47, 205-221` (does not reject `--budget 0` when `ratings != "off"`; stdout summary omits `p99_ms_per_season_note`)
- **Root-Cause Fix Spec:**
  1. In `main.rs:250`, parse lightweight JSON or detect `"kind"` == `"step"` with no `"command"`/`"view"` key; propagate stdin/stdout errors as `Result<(), String>` so `main` exits non-zero on broken I/O.
  2. In `main.rs:449-454`, run `loaded.db.audit()?` and verify `people`, `living`, `items`, `provinces`, `sects`, `places`, `regions`, `ties`, `events` counts match `imported.report`.
  3. In `rate_cast_cmd.rs:43`, format `{effective_workers}`.
  4. In `soak_cmd.rs:47, 212`, validate `if args.ratings != "off" && args.budget == 0 { return Err("--budget must be >= 1".to_owned()); }` and include `p99_ms_per_season_note` (or honest `p99_ms_per_season` once `RC06-P2-17` lands) in stdout JSON.
- **LOC Impact:** +18 LOC across `sim-cli/src/*.rs` (all `<= 490` LOC).

### RC06-P3-09: `sim-wasm/src/lib.rs` lacks a JS-visible panic report hook before `wasm32` `panic = "abort"`
- **Sources:** `R4_C04 P3-8` (edge sub-item)
- **Verified Locations:** `v2/edge/sim-wasm/src/lib.rs:1-37`; `v2/Cargo.toml:76-79` (`[profile.release-wasm]` uses `panic = "abort"`).
- **Root Cause:** Because release WASM compiles with `panic = "abort"`, any unexpected Rust panic traps with an opaque `RuntimeError: unreachable` in the browser Worker without logging the Rust panic message/location.
- **Root-Cause Fix Spec:** Install a lightweight `std::sync::Once` panic hook inside `WasmSimHost::new` calling a tiny `#[wasm_bindgen]` `extern "C"` `console.error` import (zero new crate dependencies) to emit the panic message and file:line before abort, and ensure `wasm_worker.ts` catches `WebAssembly.RuntimeError` and emits a structured `sim_fault`.
- **LOC Impact:** +18 LOC in `sim-wasm/src/lib.rs` (55 LOC).

### RC06-P3-10: Minor tooling & protocol hygiene (`audit_vfx_outside_recipes.py`, `export_godot_save_to_json.gd`, `app-protocol.ts`, unused renderer Steam wrappers)
- **Sources:** `R4_H14 P3-11` *(note: `compare_v1_v2.py` obsolete shadow probe is addressed in `RC06-P2-13`)*
- **Verified Locations:**
  - `v2/tools/audit_vfx_outside_recipes.py:371-380` (`migration_takeaway` hardcodes numeric counts like `85.8%`, `1,461 LOC`, `229 Color()` instead of interpolating computed values)
  - `v2/tools/export_godot_save_to_json.gd:103` (`DirAccess.make_dir_recursive_absolute(out_dir)` return code ignored)
  - `v2/apps/desktop/src/main/app-protocol.ts:121` (returns `416` on multi-range `Range: bytes=0-10, 20-30` headers instead of RFC 9110 §14.2 optional full `200` fallback)
  - `v2/apps/desktop/src/main/steam-controller.ts:328-365` (`pollInput`/`unlockAchievement`/`isOverlayActive` have zero callers in `v2/apps/web/src/**` outside `smoke-exit`)
- **Root-Cause Fix Spec:**
  1. Interpolate live computed variables into `migration_takeaway` in `audit_vfx_outside_recipes.py:371-380`.
  2. Check `var mk_err := DirAccess.make_dir_recursive_absolute(out_dir)` and fail with stderr + exit `1` if `mk_err != OK` in `export_godot_save_to_json.gd:103`.
  3. In `app-protocol.ts:121`, if `rangeHeader.includes(",")` (syntactically valid multi-range), fall through to `200` full response (keeping `416` for malformed single ranges like `bytes=-`).
  4. Track renderer wiring of Steam Input / Achievements / Overlay auto-pause in the Desktop Steam polish backlog (no dead-code deletion since `smoke-exit` & Blueprint §3.3 require the bridge exports).
- **LOC Impact:** +8 LOC across files.

---

## Cross-Lane Handoffs

| Handoff Target Lane | Coupled RC_06 ID(s) | Exact Files & Required Coordinated Action |
|---|---|---|
| **Web Shell / UI Lane** (`apps/web/src/ui/shell/**`) | `RC06-P0-05` | **`v2/apps/web/src/ui/shell/esc_router.ts:74-79`**: Restore `if (input.in_fight) return "settings";` BEFORE `if (input.modal_open) return "modal";` to match v1 `esc_router.gd:22-25` and write-locked `esc_router_truth.json` (40,960/40,960 PASS + unblocks Gate 4 `RM4`). Keep `use_shell_hotkeys.ts:110`'s `&& !modalOpen` guard for Fight+Settings Web UX. |
| **Web Client & HUD Lane** (`apps/web/src/client/**`, `ui/hud/**`) | `RC06-P0-03`, `RC06-P1-04`, `RC06-P1-05`, `RC06-P1-06`, `RC06-P2-07`, `RC06-P2-19`, `RC06-P3-09` | 1. **`electron_client.ts`**: Nonce-keyed `Map<string, PortWaiter>` handshake, `.close()` unmatched nonced ports, allow matching nonced `restarted: true` ports, ignore nonced ports in `onPortRebind`, and subscribe to `ttd:sim-crashed` -> `failAll("transport_closed", ...)` + fatal UI hook in `use_world_session.ts`.<br>2. **`port_protocol.ts`**: Forward `commandKind` on `op: "post"` frames; normalize `SimError["code"]` while preserving `domainCode` (and update `window_runtime.ts:384`).<br>3. **`wasm_worker.ts` & `session_ops.ts`**: Import shared `WORLD_REPLACE_COMMAND_KINDS` (adding `rollback_divine_checkpoint`); align `wasm_worker.ts` `SimError` `domainCode` and `WebAssembly.RuntimeError` `sim_fault` handling. |
| **Web Overlays / Storage Lane** (`apps/web/src/ui/overlays/**`) | `RC06-P1-02` | **`v2/apps/web/src/ui/overlays/game_menu_storage.ts`**: Route desktop manual save-slot persistence (`list`, `read`, `write`, `delete`) through `window.ttdDesktop.*SaveSlot` IPC into `userData/saves/` so Steam Auto-Cloud verifies & syncs manual slots too (retaining OPFS/localStorage for Web). |
| **`bridge-types` / Build Lane** (`v2/packages/bridge-types/**`) | `RC06-P0-01`, `RC06-P1-06`, `RC06-P2-07`, `RC06-P2-19`, `RC06-P3-05` | From `R4_C04 P0-3` (outside RC_06 raw scope, directly affects desktop consumers): Rebuild `@ttd/bridge-types` (`dist/` is stale vs `src/` on `Locale` `"en_PSEUDO"`, `FocusBaselineDto`, `OutlinerPinDto`, and 6 generated DTOs), add `commandKind?`, `domainCode?`, and `WORLD_REPLACE_COMMAND_KINDS` to `client.ts`, then pair with `v2_check.py` staleness gate (`RC06-P3-05`). |
| **Rust Simulation / `sim-session` Lane** (`v2/crates/sim-session/**`) | `RC06-P2-17`, `RC06-P2-18` | 1. **`soak_runner_ratings.rs:549-560`**: Return `Err(...)` when any parallel worker `h.join()` panics instead of silently dropping chunks.<br>2. **`soak_runner_eval.rs:16-20`**: Remove duplicate `decode_world_ttd2(archive)` inside timed `run_seed_soak` and add optional per-season timing callback for honest `p99_ms_per_season` in `sim-cli`. |

---

## Rejected False Positives

### Full False Positive Rejected (1 — counted in `FALSE_POSITIVES=1`)
- **FP-01 (`R4_H14 P3-12` — Stale on-disk `v2/apps/desktop/dist/packed/rss-report.json`):** Verified that `v2/apps/desktop/dist/packed/rss-report.json` (`2026-12-24T17:28:16.686Z`) is an untracked/gitignored pre-Wave-10 build artifact, and both `verify_packaged_release.mjs` and `compare_v1_v2.py` already reject it as stale/incomplete. Not a source-code defect (operational reminder: re-run `pack:dir` + `measure_desktop_rss.mjs` after landing `RC06-P0-01`, `RC06-P1-03`, and `RC06-P1-09`).

### Partially-False / Overstated Sub-Claims Corrected During Interrogation *(within merged real findings — not double-counted)*
1. **`R4_C04 P1-5` (`attempt_ascension` in `SEASON_ADVANCE_COMMANDS` & `load_from_slot` world replacement):**
   - Verified in `v2/crates/sim-session/src/actions/turn_cult_trib.rs:295-353` and `host_commands.rs:116-188` that `AttemptAscension` does **not** call `step_with_observer()` (unlike `AttemptBreakthrough` and `MeditateHeartDemon`), so adding it to `SEASON_ADVANCE_COMMANDS` would erroneously advance `seasonsSinceRecoverySave`. It is purely a non-season mutating command covered automatically by `RC06-P1-07`.
   - Verified in `v2/crates/sim-session/src/lifecycle.rs:133-141` that `SimHost::handle_load_from_slot` always returns `Reply::Error { code: "host_storage_required" }` (manual loads go via `load_ttd2`). Aligning `WORLD_REPLACE_COMMANDS` (`RC06-P2-07`) is still good hygiene for run cancellation.
2. **`R4_C04 P2-6` (600-LOC threshold applied to `cloud_sync.rs`, `verify_packaged_release.mjs`, `sim-api/{command,view}.rs`):**
   - `v2/AGENTS.md` §3 caps workspace files at **`<= 800` soft / `<= 1,200` hard, excluding `#[cfg(test)]`** (the `600` LOC cap applies to `v2/apps/web/src`). `napi-steam/src/cloud_sync.rs` is only **551 non-test LOC**, `verify_packaged_release.mjs` is 624 LOC, and `sim-api/{command,view}.rs` are 694/707 LOC — none violate the workspace cap. Only the genuine `> 800` LOC files (`index.ts` 874, `sim-process.js` 884, `measure_desktop_rss.mjs` 851, `compare_v1_v2.py` 1,707, `v2_check.py` 1,151) are scheduled for split in `RC06-P3-06`.
3. **`R4_N14 P0-3` / `R4_C04 P3-3` / `R4_H17 P2-1` (Premise that `esc_router.ts` needs `modal_open` before `in_fight`):**
   - Disproven by `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts:110` (`const inFight = ... && !modalOpen`) and write-locked `esc_router_truth.json` (`test-shell-units.mjs:49-102`). Adapting `RM4`'s anchor to the swapped order would cement 10,240/40,960 test failures; restoring v1 order in `esc_router.ts` fixes both truth-table parity and `RM4` without regressing Fight+Settings UX (`RC06-P0-05`).
4. **`R4_C04 P2-1` (Replacing `WorkingSetSize` tree sum with `WorkingSetPrivate`):**
   - Summing `WorkingSetSize` is intentionally conservative and matches the v1 `1,637.93 MiB` baseline comparison; replacing the gate metric would artificially lower reported RSS. Keep `totalMiB <= 1,400 MiB` as the gate and report Private WS only as a supplementary diagnostic (`RC06-P2-09`).
5. **`R4_H14 P2-12` (`combat.escClosed` polarity) & `R4_H17 P2-4` (Blind `normalizeSimError` on `post`):**
   - In `compare_v1_v2.py`, `combat.escClosed` must be asserted `False` (Escape in Fight opens Settings, never closes Fight).
   - In `PortRpcSession.post`, domain error codes must be preserved via `SimError.domainCode` rather than collapsed into `"sim_fault"`, because `window_runtime.ts:384` surfaces domain error codes to UI panels (`RC06-P2-19`).

---

## Raw Input Reconciliation Matrix (71 / 71 Exact Conservation)

| Source File | Raw ID | Disposition | Target ID |
|---|---|---|---|
| `R4_N14` | `P0-1` | Primary Root Cause | `RC06-P0-01` |
| `R4_N14` | `P0-2` | Primary Root Cause | `RC06-P0-04` |
| `R4_N14` | `P0-3` | Primary Root Cause (fix corrected) | `RC06-P0-05` |
| `R4_N14` | `P0-4` | Primary Root Cause | `RC06-P0-02` |
| `R4_N14` | `P1-1` | Primary Root Cause | `RC06-P1-09` |
| `R4_N14` | `P1-2` | Primary Root Cause | `RC06-P1-08` |
| `R4_N14` | `P1-3` | Primary Root Cause | `RC06-P1-01` |
| `R4_N14` | `P1-4` | Primary Root Cause | `RC06-P1-03` |
| `R4_N14` | `P1-5` | Primary Root Cause | `RC06-P1-05` |
| `R4_N14` | `P1-6` | Primary Root Cause | `RC06-P1-04` |
| `R4_N14` | `P1-7` | Primary Root Cause | `RC06-P1-07` |
| `R4_N14` | `P1-8` | Primary Root Cause | `RC06-P1-02` |
| `R4_N14` | `P2-1` | Primary Root Cause | `RC06-P2-03` |
| `R4_N14` | `P2-2` | Primary Root Cause | `RC06-P2-10` |
| `R4_N14` | `P2-3` | Primary Root Cause | `RC06-P2-02` |
| `R4_N14` | `P2-4` | Primary Root Cause | `RC06-P2-13` |
| `R4_N14` | `P2-5` | Primary Root Cause | `RC06-P2-09` |
| `R4_N14` | `P2-6` | Primary Root Cause | `RC06-P2-05` |
| `R4_N14` | `P2-7` | Primary Root Cause | `RC06-P2-04` |
| `R4_N14` | `P2-8` | Primary Root Cause | `RC06-P2-12` |
| `R4_N14` | `P3-1` | Primary Root Cause | `RC06-P3-06` |
| `R4_N14` | `P3-2` | Primary Root Cause | `RC06-P3-05` |
| `R4_N14` | `P3-3` | Primary Root Cause | `RC06-P3-01` |
| `R4_N14` | `P3-4` | Primary Root Cause | `RC06-P3-03` |
| `R4_N14` | `P3-5` | Primary Root Cause | `RC06-P3-04` |
| `R4_N14` | `P3-6` | Primary Root Cause | `RC06-P3-07` |
| `R4_H14` | `P1-1` | Duplicate Merged (1) | `RC06-P0-04` |
| `R4_H14` | `P1-2` | Duplicate Merged (2) | `RC06-P0-05` |
| `R4_H14` | `P1-3` | Duplicate Merged (3) | `RC06-P1-08` |
| `R4_H14` | `P1-4` | Duplicate Merged (4) | `RC06-P1-04` |
| `R4_H14` | `P1-5` | Duplicate Merged (5) | `RC06-P1-05` |
| `R4_H14` | `P1-6` | Primary Root Cause | `RC06-P1-06` |
| `R4_H14` | `P2-1` | Primary Root Cause | `RC06-P2-01` |
| `R4_H14` | `P2-2` | Duplicate Merged (6) | `RC06-P1-01` |
| `R4_H14` | `P2-3` | Duplicate Merged (7) | `RC06-P1-02` |
| `R4_H14` | `P2-4` | Duplicate Merged (8) | `RC06-P2-05` |
| `R4_H14` | `P2-5` | Primary Root Cause (`.tmp` leak; dirtying -> `P1-07`) | `RC06-P2-06` |
| `R4_H14` | `P2-6` | Duplicate Merged (9) | `RC06-P2-03` |
| `R4_H14` | `P2-7` | Duplicate Merged (10) | `RC06-P2-12` |
| `R4_H14` | `P2-8` | Primary Root Cause | `RC06-P2-11` |
| `R4_H14` | `P2-9` | Primary Root Cause | `RC06-P2-17` |
| `R4_H14` | `P2-10` | Primary Root Cause | `RC06-P2-16` |
| `R4_H14` | `P2-11` | Primary Root Cause (Cross-Lane `sim-session`) | `RC06-P2-18` |
| `R4_H14` | `P2-12` | Primary Root Cause | `RC06-P2-14` |
| `R4_H14` | `P2-13` | Primary Root Cause (`ALLOW_LOCK_EDIT=1`) | `RC06-P2-15` |
| `R4_H14` | `P3-1` | Duplicate Merged (11) | `RC06-P3-06` |
| `R4_H14` | `P3-2` | Duplicate Merged (12) | `RC06-P3-07` |
| `R4_H14` | `P3-3` | Duplicate Merged (13) | `RC06-P3-04` |
| `R4_H14` | `P3-4` | Duplicate Merged (14) | `RC06-P3-04` |
| `R4_H14` | `P3-5` | Duplicate Merged (15) | `RC06-P3-04` |
| `R4_H14` | `P3-6` | Duplicate Merged (16) | `RC06-P2-10` |
| `R4_H14` | `P3-7` | Primary Root Cause | `RC06-P3-08` |
| `R4_H14` | `P3-8` | Duplicate Merged (17; minor notes -> `P3-03`) | `RC06-P2-04` |
| `R4_H14` | `P3-9` | Duplicate Merged (18) | `RC06-P3-05` |
| `R4_H14` | `P3-10` | Duplicate Merged (19) | `RC06-P2-08` |
| `R4_H14` | `P3-11` | Primary Root Cause | `RC06-P3-10` |
| `R4_H14` | `P3-12` | False Positive (1 — gitignored build artifact) | `FP-01` |
| `R4_C04` | `P1-4` | Duplicate Merged (20) | `RC06-P1-05` |
| `R4_C04` | `P1-5` | Duplicate Merged (21; `attempt_ascension` corrected) | `RC06-P1-07` |
| `R4_C04` | `P1-6` | Duplicate Merged (22) | `RC06-P0-04` / `P0-05` |
| `R4_C04` | `P2-1` | Duplicate Merged (23; WS sum corrected) | `RC06-P2-09` |
| `R4_C04` | `P2-6` | Duplicate Merged (24; 600-LOC cap corrected) | `RC06-P3-06` |
| `R4_C04` | `P2-10` | Primary Root Cause | `RC06-P2-08` |
| `R4_C04` | `P2-11` | Duplicate Merged (25) | `RC06-P2-12` |
| `R4_C04` | `P2-12` | Duplicate Merged (26) | `RC06-P2-17` |
| `R4_C04` | `P3-4` | Primary Root Cause | `RC06-P3-02` |
| `R4_C04` | `P3-5` | Duplicate Merged (27) | `RC06-P1-06` / `P2-06` |
| `R4_C04` | `P3-8` (edge) | Primary Root Cause | `RC06-P3-09` |
| `R4_H17` | `P0-1` | Primary Root Cause | `RC06-P0-03` |
| `R4_H17` | `P2-4` | Primary Root Cause (preserve `domainCode`) | `RC06-P2-19` |
| `R4_H17` | `P2-5` | Primary Root Cause | `RC06-P2-07` |
