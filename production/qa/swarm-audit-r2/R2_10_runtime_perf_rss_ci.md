# R2-10: live runtime, perf ratchet, desktop RSS, packaged release, WASM and CI

- **Dates:** 2026-12-24 and 25. Read-only audit of the uncommitted Wave 8 tree on top of `57d19570b`.
- **Checks:** every fix claimed by F8 and the Integration Closer, against `H10_runtime_desktop_perf.md` and `C08_opus_med_data_desktop_ci.md`.
- **Paths:** relative to `v2/`. `ui/`, `client/`, `render/` and `App.tsx` are under `apps/web/src/`.

## Verdict: FAIL (1 P0, 6 P1)

| Budget | Target | Measured | Result |
|---|---|---|---|
| Desktop RSS, shipped report (no season played) | <= 1,400 MiB | 1,371.64 | Pass, but it skips play |
| Desktop RSS after 1 season | <= 1,400 | **1,428.97** | **FAIL** |
| Desktop RSS after 8 seasons | <= 1,400 | **1,491.23** | **FAIL** |
| Y200 tick, mean | <= 10 ms | 10.95 to 20.39 (5 runs, current source) | **FAIL 5/5** |
| Y200 tick, p99 | <= 20 ms | 14.7 to 28.8 | Fail 2/5 |
| TTD2 decode | <= 100 ms | 102.2 to 130.1 | **FAIL 5/5, not asserted** |
| Headless RSS while the world is live | <= 300 MiB | 434 to 435 | **FAIL, not asserted** |
| CI gates | green | all 11 pass when run one by one | Pass, but none checks a budget |

## P0

### P0-1. Desktop RSS passes only because the harness never plays a season

**Proof.** I ran the shipped packed exe (RX 9070 XT, D3D11, DPR 2.52, 1272x670 window, 2544x1340 canvas) with the same harness, plus presses of Next Season. The six official phases came out within about 45 MiB of the shipped report, and all were lower. MiB:

| Phase | Total | main | gpu | renderer | sim |
|---|---|---|---|---|---|
| boot_empty | 1,128 | 192 | 251 | 422 | 217 |
| map_y200 | 1,301 | 136 | 379 | 347 | 391 |
| dao_do | 1,295 | 169 | 391 | 283 | 405 |
| fight | 1,289 | 129 | 412 | 297 | 404 |
| character | 1,335 | 149 | 414 | 320 | 404 |
| sect (official peak) | 1,351 | 143 | 419 | 337 | 405 |
| **sect, after 1 season** | **1,429** | 132 | 429 | 349 | **472** |
| **sect, after 8 seasons** | **1,491** | 140 | 420 | **398** | **486** |
| dao_do, after 8 | 1,423 | 142 | 382 | 351 | 500 |
| fight, after 8 | 1,428 | 134 | 388 | 359 | 501 |

A second Electron utility process adds a constant 47 MiB. Opening the game menu from an empty boot also peaked at **1,433 MiB** (P1-2).

**Harness gap:** `apps/desktop/scripts/measure_desktop_rss.mjs:482-549` records six phases and never clicks `btn-next-season`.

**Cause in the sim.** I put memory readings into a temp copy of the workspace. The first tick adds 75 MiB, almost all in `WorldTickerRuntime::ensure_gd_caches` (`crates/sim-session/src/ticker/mod.rs:141`):

| Allocation | MiB |
|---|---|
| `warm_combat_env(gd)`, `ticker/mod.rs:190` | **57.6** |
| Eager `DaoWayCatalog`, `ticker/mod.rs:172` | 13.5 |
| Second `DaoDoGraph` and `MasteryIndex`, `ticker/mod.rs:165-170` | 1.9 |
| Everything else in the first season | 2.0 |

- The compiled combat library measured alone is 55.0 MiB. A `clone()` of it adds only 25.5 MiB, so about 30 MiB is probably spare capacity or heap left over from compiling.
- `views/fight.rs:137,149` calls `clear_combat_env_cache()` after each fight to save about 60 MiB. Once the ticker holds the `Arc`, this frees nothing. It empties the shared cache, so the next fight compiles a **second** copy (read from code).
- `get_or_compile_combat_env` (`views/fight_compile.rs:99-102`) deep-clones the library in `actions/turn_cult_trib.rs:43` and `god_mode/ops_npc.rs:440`.
- The renderer grows another 61 MiB over 8 seasons. I did not find the cause.

**Fix**
1. In `compile_library`, shrink every `Vec` and map before returning, or build into scratch and move out compact copies. Target 25 to 30 MiB.
2. Delete both `clear_combat_env_cache()` calls. Keep one owner. Make the two deep-clone callers use `get_or_compile_combat_env_arc`.
3. In `attach_game_data` (`host.rs:157`), give the ticker the host's `Arc` graph and mastery index. Build the Way catalogue once, on first use, and share it with `host_commands.rs:121-132`.
4. These save about 45 MiB at most. **That covers the 1-season overrun (29 MiB) but not the 8-season one (91 MiB).** Take a renderer heap snapshot at season 0 and season 8 to find the other 61 MiB.
5. Add phases to the harness: `sect_step1`, `sect_step8`, `fight_after8`, `game_menu_from_empty`. Write DPR, canvas size and exe build time into the report.

**Sharpness.** The canvas DPR is capped at 2.0 (`render/webgl_host.ts:62`). At 2.52 the map has 63% of the physical pixels and is scaled up 1.26x, and MSAA is off at 1.5 and above. The comment "razor-sharp" (`:73`) is not true on this display. Some art is also reduced: Dao Do sheets to 0.28x, `paper_hi` to half. I read this from code and did not compare images, so **"no blurry art" is not proven here**.

## P1

### P1-1. The map and HUD blank out on every season and every setting change (new in Wave 8)

**Proof, live in Chromium with Vietnamese set.** This repeated in 4 of 4 seasons, and 4 bad frames were painted in total:

```
 9781 ["vi","Xuân, năm 1202","5,112",import button hidden]
10083 ["en","—","—",import button SHOWN]
10096 ["vi","—","—",import button SHOWN]
10107 ["vi","Hạ, năm 1202","4,592",import button hidden]
```

- **Cause:** `bumpRevision` (`ui/hud/use_world_session.ts:173-178`) calls `clearViewCache()`, which also clears `lastGoodByRequest` (`client/use_view.ts:110-116`). That map exists to prevent this flash.
- **Effects from code:** settings fall back to `DEFAULT_SETTINGS` (`:291`), so mute, volume and reduced motion are briefly reset through the `App.tsx` settings effect. The map gets `setSnapshot(null)` (`App.tsx:128-130`). Setting changes call the same `bumpRevision` (`:475`).
- **Hidden by the smoke test:** it sleeps 100 ms before reading (`smoke_3browser_wasm.mjs:541`).
- **Fix:** add `invalidateViewCache()` that clears only `exactCache` and `errorByKey`, and call it from `bumpRevision`. Keep the full clear for New Game, Load and Import. Assert in the smoke test that `stat-year-season` never becomes `—`.

### P1-2. Opening any window at `boot_empty` still imports the Y200 world

**Proof, live on the packed exe:** opening the game menu took living from `0` to `5,112` in 744 ms with no import click. In the browser with a 12 s fixture delay, the title screen's New Game button did not appear for 11.6 s, because it was waiting for a world the player did not ask for.

- **Cause:** only `HudOverlaysMount.tsx` was fixed. `ensureWindowClient()` defaults to `autoImportWorld: true` (`ui/components/window_runtime.ts:187-220`), and `useWindowQuery`, `dispatchWindowCommand` and `fetchWindowTooltip` all use the default. That covers `GameMenuOverlay.tsx:137-143` and `TitleNewGameModal.tsx:123`. `dao_do/dao_data_client.ts:267` and `fight/game_data_loader.ts:76` import directly.
- On Electron this path fetches the JSON fixture through the renderer (`ui/shell/shared_session.ts:380-392`), not the direct TTD2 path.
- **Fix:** make `false` the default. Only the Import button and dev or test routes should pass `true`. Windows with no world should show their empty state.

### P1-3. The perf ratchet fails on current source

I built `perf_ratchet` fresh in release from the current tree and ran it 5 times:

| Run | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Mean ms | 11.87 | 20.39 | 16.86 | 11.83 | 10.95 |
| p99 ms | 18.9 | 28.8 | 24.0 | 14.7 | 16.7 |
| Decode ms | 102.2 | 118.7 | 130.1 | 106.5 | 103.7 |

- **Control:** machine load varied, so I alternated the Wave 6 and Wave 8 binaries. Best of 4: Wave 6 9.31 ms, Wave 8 10.36 ms. Wave 6 originally recorded 8.343 ms.
- **Reading:** the Wave 7 regression (19 ms) is mostly fixed, so the caches do help. Wave 8 is still about 11% slower than Wave 6. On an idle machine I estimate about 9.3 ms, which is inside the budget but with little room. No Wave 8 run of mine showed it under 10.
- **Biggest hooks:** `S8_3_agency` 3.60 ms, `S2_people` 1.93, `S11_prune` 1.05, `S8b_ties` 0.98, `S6_provinces` 0.96.
- **Fix:** start with `S8_3_agency`. Have the gate take the best of 3 runs, so noise does not decide it.

### P1-4. Two budgets still have no working assertion (C08 F4 and F5, not fixed)

- `crates/sim-session/tests/perf_ratchet.rs:188,196,242-247` samples RSS **after** `drop(host)`. It checks about 119 MiB while the live value is 434 to 435.
- Decode over 100 ms prints but never fails (`:233-248`). It was over in all 5 runs above.
- **Fix:** assert `rss_after_import.max(rss_after_40s)` and `dec_ms <= 100.0`. Both will go red until fixed.

### P1-5. CI does not run any budget (C08 F6, not fixed)

- The `--ci` list (`tools/v2_check.py:1022-1035`) has no release perf, bundle, desktop RSS or browser smoke gate. The debug nextest run skips the ms limits (`perf_ratchet.rs:233`), so it reports `perf_ratchet` as PASS.
- `.github/workflows/` has no v2 job.
- `tools/compare_v1_v2.py:541-542` accepts any `rss-report.json` without checking its age. Line 1356 still prints "Wave 6 Final Integration".
- **Fix:** add a `perf-release` gate to `--ci`, and `bundle`, `smoke` and `desktop-rss` gates for release. Add a v2 workflow job. Reject an RSS report older than the packed exe.

### P1-6. A sim crash loses the player's world and then reports success

- When the sim process exits, main restarts it (`apps/desktop/src/main/index.ts:348-362`). `onReconnect` (`use_world_session.ts:219-240`) reloads only the static data, then shows "Reconnected". The new host has no world.
- I found no code in v2 that writes an autosave, only code that labels slots named `autosave`.
- From code only; I did not crash the app.
- **Fix:** keep the last TTD2 snapshot in main, taken every season or every N seasons, and reload it before reporting success. If there is none, show a blocking "world lost, load a save" message.

## P2

| # | Finding | Fix |
|---|---|---|
| 1 | `sim-process.js:111` bumps `revision` on read-only views and errors; `:262` and `:333` bump before checking the reply. `wasm_worker.ts:127-153` does not. | Bump only after a successful command or step |
| 2 | `sim-process.js:254` overwrites `activeRun` with no reply to the old run, unlike `wasm_worker.ts:254-273`. `init-port` (`:391-435`) swaps ports without cancelling the run. No UI caller uses multi-step runs today. | Copy the worker's supersede block and cancel in `init-port` |
| 3 | `ObserverClockBar` (`HudOverlaysMount.tsx:289-302, 427-435`): shell `2x` shows as `1x`, and `10x` runs at the 4x interval (225 ms). Choosing 10x from 1x can be reset by the effect at `:290` (from code). | Add real `2x` and `10x` to `ObserverSpeed` |
| 4 | `updateFrontend` and `patchSettings` silently drop calls while busy (`use_world_session.ts:439, 464`). | Queue the latest value |
| 5 | `useView` callers pass an inline `decode`, which is in the effect deps (`use_view.ts:189`). A render during a request aborts and resends it. | Hold `decode` in a ref |
| 6 | Imports pending in main are not rejected when the sim exits (`index.ts:302, 433-443`), so they wait for the 60 s timeout. | Reject them all in the exit handler |
| 7 | `province_topo_sig` hashes the number of neighbours, not their ids (`provinces_season.rs:221`), in a process-wide cache. | Hash the ids |
| 8 | `verify_packaged_release.mjs --reuse-rss-report` does not compare the report with the build. The harness fight phase accepts any drawer (`measure_desktop_rss.mjs:523-525`). | Check build time; require `fight-screen` |
| 9 | Still open from H10: observer timer depends on `session.busy` (`App.tsx:248-254`), tooltip click race, `ttd:toast` and `ttd:season-pause` listeners with no sender, duplicate error banner. | As in H10 |
| 10 | StrictMode dev remount can load data twice (from code). Production is not affected. | Ignore a rebind to the same port |

**For the sim-world owner:** the first season after the Y200 import drops living from 5,112 to 4,592 (10%) in both the browser and `sim-cli`. The older slot-0 build drops to 4,544. I did not check whether v1 does the same.

## Fix-by-fix status

| Claimed fix | Status |
|---|---|
| RSS harness no longer exits 0 with no report | **Fixed** (`measure_desktop_rss.mjs:162-269, 420-436, 581-637`) |
| Verifier shows output and checks `runId` | **Fixed** |
| Real-GPU RSS <= 1,400 | **Not fixed in play** (P0-1) |
| Tick <= 10 ms | **Mostly recovered, gate still red** (P1-3) |
| Decode <= 100 ms | **Not fixed** (P1-3, P1-4) |
| Lazy `way_catalog` | **Undone by the first tick** (P0-1) |
| `HudOverlaysMount` does not import at `boot_empty` | **Fixed there only** (P1-2) |
| Cache invalidation is consistent | **Consistent, but it now blanks the HUD** (P1-1) |
| `sim-process.js` mirrors `wasm_worker.ts` | **Not done** (P2-1, P2-2) |
| `ObserverClockBar` speeds | **Partly fixed** (P2-3) |
| `brokerSimPort` restart and StrictMode | **Port fixed**; the world is lost (P1-6) |
| Bounded `errorByKey`, cancel timeout, WASM dispose race | **Fixed** |
| Y200 fixture and TTD2 in the package | **Fixed** |
| All data files loaded by the web client | **Fixed** (85-file list, failed fetches throw) |
| CI gates budgets | **Not fixed** (P1-5) |

## Checks run

| Check | Result |
|---|---|
| sizes, banned, code-map, locks, cargo-fmt | PASS (11 size warnings) |
| cargo-clippy `-D warnings`, wasm-check | PASS |
| cargo-nextest (debug) | 264/264 PASS |
| pnpm typecheck, eslint | PASS |
| ts-rs drift | PASS, no differences |
| `smoke_3browser_wasm.mjs` | Chromium PASS with matching hashes. **Firefox and WebKit skipped, not installed** |

I ran the gates one by one, using temp output folders, not through `v2_check.py --ci`.

**Suspected, then cleared by a live test**
- The 12-entry view cache does not break ledger paging: 20 pages, 0 bad frames.
- A late Y200 import does not overwrite a New Game started from the title screen, because that button waits for the import.
- Dragging the first settings slider kept its final value in 3 of 3 tries.

## Limits

- The packed app and web dist (18:27) are older than the last Rust edits (18:47 and 18:50). **Repack and re-measure before sign-off.** The fresh ratchet runs and memory-cause numbers use the current source.
- RSS after play is one run per phase. I did not go past 8 seasons, so I can't say whether it levels off.
- Other programs were running during perf tests. Trust the control comparison more than any single number.

## Fix order

1. P1-1, small and visible every turn.
2. P0-1, steps 1 to 3, then the renderer snapshot.
3. P1-2, which also removes the 1,433 MiB menu peak.
4. P1-4 and P1-5, so the budgets can fail.
5. P1-3 and P1-6.
