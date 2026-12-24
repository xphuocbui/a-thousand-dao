# C08: sim-data, sim-api, desktop RSS and CI gate audit

- **Baseline:** every `file:line` refers to commit `57d19570b`. Paths are relative to `v2/` unless they start with `production/`, `.github/` or `src/`.
- **Working tree:** three tracked files changed after my runs at that commit: `s2_people.rs`, `tier_cadence.rs` and `soak_runner_metrics.rs` (13:23-13:25, 2026-12-24). They are not my edits and I left them alone.
- **Method:** the codebase was read only. Builds, instrumented copies and probe scripts lived in a temp folder outside the repo.
- **Labels:** "Measured" means I ran it. "Inference" means the code supports it but I did not isolate it.

## Verdict

| ID | Sev | Finding |
|---|---|---|
| F10 | **P0** | The web and desktop clients load 22 of 88 data files. New Game builds a world of 16 people instead of 5,050 |
| F2 | **P0** | Desktop peak RSS is 1,571.86 MiB against a 1,400 MiB budget; it passed in Wave 6 |
| F3 | **P0** | The Y200 tick gate is red: mean 19.03 ms (budget 10), p99 23.35 ms (budget 20). One uncached table rebuild causes most of the regression |
| F1 | P1 | RSS harness exits 0 with no report when the app or its socket closes during a command |
| F4 | P1 | TTD2 decode is 106.95 ms against 100 ms. Red since Wave 6, and no test asserts it |
| F5 | P1 | The headless RSS assertion samples memory after the world is dropped, so it checks 43 MiB instead of 415 MiB |
| F6 | P1 | The local gate skips the release perf limits, and GitHub Actions has no v2 job |
| F8 | P1 | `items_cong_phap` and `npc_relationships` load but the simulation uses hardcoded defaults |
| F9 | P1 | Live NPC ratings cover 2 people per batch with synthetic profiles; the ratings speed-up over v1 is not like for like |
| F11 | P1 | 11 player commands work in Rust but have no caller in the web client |
| F7 | none | The "9 clippy errors" do not exist at this commit |

---

## F10 (P0): shipped clients load 22 of 88 data files

**Proof**
- `apps/web/src/ui/shell/shared_session.ts:16-39` hardcodes `SHARED_CORE_DATA_FILES` (22 names). `ensureSharedGameDataLoaded` (from `:134`) fetches only those, for web and Electron alike.
- Its desktop shortcut skips loading when `data_loaded` is already true, but nothing preloads data. `edge/napi-sim/src/lib.rs` only constructs `SimHost::new(seed)`, and `apps/desktop/src` has no data-loading call.
- The packaged app does contain the data files. They are just never requested.
- `crates/sim-session/src/host_commands.rs:265-282` builds `GameData` from whatever it receives, and missing files raise no error. A failed fetch is also dropped silently (`if (!res.ok) return null`).

**Measured** with the packaged `napi-sim.node`, seed 11, the same `new_game` command, then 8 seasons:

| | 22 files (shipped) | 88 files |
|---|---:|---:|
| Living people at start | **16** | 5,050 |
| Sects | **2** | 50 |
| Provinces | **4** | 705 |
| Places | **4** | 1,494 |
| Items | **0** | 533 |
| Ties | **0** | 2,546 |
| Events in history | **0** | 1,011 |

The 22-file world names people "Wanderer 1" and "Disciple 2-4".

**Impact**
- New Game (`apps/web/src/ui/overlays/TitleNewGameModal.tsx`, which posts `new_game`) produces a stub world and still reports success.
- The default boot imports the Y200 fixture, so it looks populated, but it runs with 66 files missing. These include economy, provinces, event stories, scripted events, NPC agency, relationships, travel, items, crafting, creatures and great projects. The Wave 7 wiring for those files does nothing in the shipped client.
- `apps/web/scripts/smoke_3browser_wasm.mjs:104-126` parses the same 22-file list, so the smoke test cannot catch this.
- `WorldSummaryView.active_json_count` (`crates/sim-api/src/view.rs:243`) reports 22, but no TypeScript code reads it.
- Inference: loading all 88 files will raise desktop RSS and tick time, so F2 and F3 are probably understated for the client.

**Fix**
1. Generate the file list at build time from the `sim-data` ingest stems. Do not maintain it by hand.
2. On desktop, load from `resources/assets/data` inside `napi-sim` through a filesystem asset source, which avoids sending the JSON through the renderer.
3. In `handle_load_game_data_files`, return `data_load_failed` with the missing names unless the caller sets an explicit `partial` flag for tests.
4. Make a failed fetch throw.
5. Add a smoke assertion: `active_json_count == 88`, and New Game gives at least 5,000 living people and 50 sects.
6. Re-measure RSS, tick time and boot time afterwards.

---

## F2 (P0): desktop RSS over budget

**Recorded** in `production/qa/evidence/v1-vs-v2/perf/perf_results.json` (budget 1,400 MiB, v1 1,637.93 MiB):

| Wave 5 | Wave 6 | Wave 7 |
|---:|---:|---:|
| 1,363.85 | 1,321.34 | **1,571.86** (`ok: false`, fight screen) |

Dao Do (1,404.72) and sect (1,411.01) are also over. In my re-run of the same harness logic the peak was **1,680.23 MiB**, which is above v1.

**Where it grew**
- The renderer at boot went from 285 to 525 MiB.
- Measured: a forced garbage collection took the renderer from 523.5 to 334.5 MiB, with only 51 MiB of JS heap in use. About 190 MiB is therefore reclaimable, not live state.
- Inference, main suspect: `apps/web/src/render/map/map_binary_data.ts` (about lines 137-195 and 270-430) decompresses full-resolution elevation, coast, relief and river grids at boot. That is roughly 59 MiB of output plus intermediate copies.
- Measured: headless RSS after loading `GameData` rose from 94 to 178 MiB between Waves 6 and 7.
- `crates/sim-story/src/data_cache.rs:83-107` deep-clones scripted events, cast life, dialogue, agency and arcs that `GameData` already holds. `DaoDoGraph` is built twice (`crates/sim-session/src/host.rs`, about 113-117, and `crates/sim-session/src/ticker/mod.rs:131-135`).

**Fix**
1. Bake the map grids at display resolution during the build, or decode them one at a time in a worker and transfer the result.
2. Hold `Arc` references in the story data cache instead of clones.
3. Share one `Arc<DaoDoGraph>`.
4. Do F10 first, then re-measure.

**Method caveat:** the harness sums working sets (`apps/desktop/scripts/measure_desktop_rss.mjs:39,69,84`), so shared pages count once per process. Wave-to-wave comparison holds, but the absolute figure is high. Private bytes would be a better metric.

---

## F3 (P0): Y200 tick over budget

**Recorded** (`v2_perf_ratchet_y200_40s`), 10 ms mean and 20 ms p99 budgets:

| | Wave 5 | Wave 6 | Wave 7 |
|---|---:|---:|---:|
| Mean ms | 8.265 | 8.343 | **19.029** |
| p99 ms | 10.75 | 14.51 | **23.354** |

**Measured A/B:** 6 interleaved rounds, minimum values, LTO off, on a busy machine:

| Build | Mean ms | p99 ms | `S2_people` | `S8_3_agency` |
|---|---:|---:|---:|---:|
| Wave 6 | 11.07 | 17.21 | 0.711 | 2.77 |
| Wave 7 | 15.69 | 24.37 | 3.756 | 3.69 |
| Wave 7 without build growth | 11.74 | 17.46 | 0.677 | 3.35 |

- The regression is real: about 1.4x here, against 2.3x in the recorded run. The rest of the recorded gap is probably machine load or build profile.
- These absolute numbers do not transfer to the shipped LTO build. Even Wave 6 is over 10 ms in this setup.
- Only `S2_people` and `S8_3_agency` moved materially. The recorded rises in `S4_admission`, `S6_provinces`, `S6_map_prod`, `S7a_money`, `S8b_ties`, `S11_prune` and `S2_spring` did not reproduce.
- Wave 7 is still far faster than v1, whose recorded world tick mean is 181.5 ms.

**Root cause: about 85% of the measured regression**
- `apply_s2_build_growth` costs 3.65 ms per season for about 2 NPCs.
- `crates/sim-rules/src/dao/allocator.rs:259` calls `build_node_alloc_meta(graph)` (`allocator_meta.rs:226`) on every allocation, rebuilding metadata for all 8,066 nodes.
- `cached_cfg_and_traits` in `crates/sim-world/src/build_gen/generator.rs` (about 23-42) also clones the whole allocator config and trait table on each call, costing 0.51 ms.
- Call sites: `crates/sim-session/src/ticker/mod.rs:442-445` and `crates/sim-world/src/demographics/mod.rs:194`.

**Fix**
1. Compute the node metadata once and store it with `DaoDoGraph` (a `OnceLock` or an `Arc` built with the graph).
2. Return `Arc<(AllocatorConfig, TraitEffects)>` from the cache instead of cloning.
3. Then profile agency evaluation (`crates/sim-story/src/agency/mod.rs:209-380`), which was 2.60 ms in my split. Inference: Wave 7 began using the real `npc_agency.json` cadences, so more NPCs are evaluated.

**The uncommitted edit misses the main cause.** The `s2_people.rs` change in the working tree reworks the `run_s2_people` loop, which costs only 0.94 ms. It does not touch the metadata rebuild.

---

## F1 (P1): why the RSS harness "exited 0 without updating rss-report.json"

**Root cause** in `apps/desktop/scripts/measure_desktop_rss.mjs`
- `CdpClient` (`:119-166`) listens for `open`, `error` and `message`, but not `close`. `send()` (`:142-149`) has no timeout.
- `main()` spawns the app (`:254-263`) without an `exit` handler.
- If the app or socket closes while a command is pending, that promise never settles. Nothing keeps Node's event loop alive, so Node exits with code **0**. The report write (`:384-385`), the `finally` block and `main().catch` never run.
- `apps/desktop/scripts/verify_packaged_release.mjs:346` accepts status 0, and its freshness check (`:369-371`) then prints the reported message. That message is accurate; the harness is what fails.
- No other route was found: the script has no `process.exit(0)`, and its only early `return` (`:211`) is inside a helper.

**Reproduced twice**
1. A minimal model using the real `CdpClient` code and a server that dies: exit 0, `finally` not run.
2. A scratch copy of the harness against the real packaged app, killed at 2.5 s: exit 0, no report.

**Unknown:** what closed the app in the original failure. A crash or a closed window would do it. So could two runs sharing the fixed port 9333 (`:29`) (inference).

**Fix**
```js
// CdpClient constructor
this.closed = false;
this.ws.addEventListener("close", () => {
  this.closed = true;
  for (const { reject } of this.pending.values()) reject(new Error("CDP socket closed"));
  this.pending.clear();
});
// send(): throw if this.closed; reject after 30 s
// main(): set process.exitCode = 1 first; set it to 0 only after a PASS report is written
// main(): race the measurement against child.once("exit") and throw with code, signal and stderr
```
- Delete the old report before measuring.
- Use a free debug port instead of 9333.
- In the verifier's stale-report branch, include the stdout and stderr tails, which are currently discarded.

**This will not turn the gate green.** With the harness fixed, the verifier will fail on the real RSS overrun (F2).

**Related flake (P2):** the harness clicks `btn-import-y200`, which unmounts once the world auto-loads (`apps/web/src/ui/hud/TopHudBar.tsx:251`). A 1.5 s delay was enough to break it. Skip the click if a world is already loaded.

---

## F4 (P1): TTD2 decode over 100 ms and not enforced

- Recorded import benchmark decode: 95.24 (Wave 5), 108.78 (Wave 6), **106.95 ms** (Wave 7).
- **Not a Wave 7 regression.** My A/B minima were 107.1 (Wave 6) and 106.4 ms (Wave 7). The 97 to 118 ms jump in the recorded perf-ratchet run did not reproduce.
- Encode passes in the recorded run at 82.04 ms.
- `production/plans/v2-arch/wave4-5-spec.md:74` requires both under 100 ms, but `crates/sim-session/tests/perf_ratchet.rs` prints them without asserting.
- Still much faster than v1's recorded 1,216.9 ms load.

**Fix:** assert both limits in the release block of `perf_ratchet.rs`, then profile the decode path in `save_world.rs` (from line 111).

## F5 (P1): headless RSS assertion checks the wrong moment

- `crates/sim-session/tests/perf_ratchet.rs:163` measures **415.4 MiB** after 40 seasons (Wave 6: 283.4). The budget is 300 MiB.
- The assertion (`:242-247`) uses a sample taken at `:196`, after `drop(host)` at `:188`. It sees 43.4 MiB and passes.

**Fix:** assert `rss_after_import.max(rss_after_40s) <= 300.0`. It will fail until the data duplication in F2 is fixed.

## F6 (P1): gates that do not gate

- `perf_ratchet.rs:233` enforces limits only in release builds. The `cargo-nextest` gate runs debug, so it recorded 252/252 passing while the release run fails.
- The CI gate list in `tools/v2_check.py:1025-1041` has no release perf, bundle size, packaged RSS or soak gate.
- `.github/workflows/tests.yml` and `site-pages.yml` contain no v2 job.
- `compare_v1_v2.py:541-568` copies whatever `rss-report.json` is on disk without a freshness check, and records failures without failing.

**Fix**
1. Add a v2 workflow job running `v2_check.py --ci`.
2. Add a gate for `cargo test --release -p sim-session --test perf_ratchet`.
3. Add bundle and packaged RSS gates on a runner with a GPU.
4. Make the comparison script exit non-zero on any failed budget, and reject reports older than the build.

## F7: the 9 clippy errors are not present

- `cargo clippy --locked --workspace --all-targets --keep-going -- -D warnings` on a clean copy of `57d19570b`: **0 errors**, `sim-story` included.
- The same check on `sim-story`, `sim-world` and `sim-session` with the uncommitted edits: **0 errors**.
- `production/qa/swarm-audit/H05_sim_story.md:22-26` reached the same result independently.
- I searched `production/qa` and the session state and found no record of the original 9, so I cannot list them. There is nothing to fix.
- Two warnings remain (P2): unused workspace dependencies `rustc-hash` (`Cargo.toml:29`) and `smallvec` (`Cargo.toml:36`).

## F8 (P1): GameData fields that nothing reads

This was a name-based scan of 96 fields across the non-test code in the crates and `edge`. Treat it as a **lower bound**: a same-named field on another struct counts as a read. Lines are in `crates/sim-data/src/registry.rs`.

**Loaded, but the simulation uses hardcoded defaults (P1)**

| Field | Line | What happens instead |
|---|---:|---|
| `items_cong_phap` | 203 | Only the codex view reads it (`lifecycle_codex.rs:176`). Cultivation uses `CongPhapConfig::default()` (`sim-rules/src/cultivation/cong_phap.rs:53`) |
| `npc_relationships` | 227 | `ticker/mod.rs:97` and `god_mode/ops_world.rs:172` use `TiesConfig::default()`. The values it covers match the JSON today, but JSON edits have no effect, and the help, favour, errand, avenger and gratitude settings are absent |

**Never read, and v1 uses the data (P2)**

| Field | Line | v1 use |
|---|---:|---|
| `cast_ratings` | 171 | `src/gameplay/combat/ranking/rating_service.gd:25,2097` seeds ratings from it (see F9) |
| `land_element_means` | 173 | `src/gameplay/character/linh_can.gd:137` |
| `world_map_config` | 185 | `climate_index` in `herb_fit.gd:30` and `world_builder.gd:833` |
| `session_advisor` | 239 | `advisor.gd:225,1840` |

**Never read, other (P2)**
- `clans` (124): 9 clan templates.
- `combat_reference_fighters` (247): `sim-cli` reads the JSON separately.
- `l10n_config` (267) and `presentation` (269): the web client fetches its presentation files directly.
- `dao_prep_choices` (102): duplicates `combat_engine.prep_choices`; delete it.
- `cast_ratings_count` (166) and `history_people_count` (168): tests only.
- `active_files` (82): read through `active_file_count()`, so no action.
- `vfx_archetypes` (160): only a count in `sim-cli`.

**Fix:** add `CongPhapConfig::from_game_data` and `TiesConfig::from_game_data`, build both in `ensure_gd_caches`, and add a test that changes a JSON value and sees the behaviour change. For the rest, wire the field or stop loading it.

## F9 (P1): ratings are placeholders

- `crates/sim-session/src/ticker/gd_bridge.rs:194` caps each live batch at `panel_ids.len().min(2)`. It rates the same two lowest-ID NPCs every 4 seasons (`ticker/mod.rs:369-375`).
- Profiles come from realm and stage only (`gd_bridge.rs:203-213`), so an NPC's build does not affect their rating.
- `crates/sim-session/src/soak_runner_ratings.rs:263` caps the "full 6000" and "2400" modes at 240 synthetic profiles.
- **The recorded speed-up, 322 s in v1 against 10.8 s in v2, therefore compares different work.** Remove it from the evidence until fixed.
- P2: `edge/sim-cli/src/soak_cmd.rs:134-143` computes `p99_ms_per_season` from per-seed means, so with one seed it always equals the mean.

**Fix:** seed from `cast_ratings`, build profiles from each NPC's real loadout, rotate through the panel, and remove the 240 cap or rename the modes.

## F11 (P1): API drift

**Generated types are in sync.** I regenerated the ts-rs bindings (128 files) and found no difference.

**11 commands have a Rust handler but no caller in the web client** (`crates/sim-api/src/command.rs`). I found neither the command names nor a table-driven command dispatcher in `apps/web/src`:

| Command | Line | Command | Line |
|---|---:|---|---:|
| `SetCongPhapSlot` | 153 | `ClaimSectSuccession` | 337 |
| `MeditateHeartDemon` | 167 | `SectBuyItem` | 342 |
| `SetRetreatWakePrefs` | 174 | `SectLearnManual` | 349 |
| `AtoneSectExpulsion` | 320 | `DispatchDiscipleErrand` | 366 |
| `SectDiplomacy` | 325 | `PossessNpc` | 571 |
| `ChallengeSectHead` | 332 | | |

The "196/196 actions" claim therefore covers the host, not what a player can do.

**Fix:** add the controls to the character, sect and finder windows, plus a test that every `Command` variant has a web caller or is on an explicit host-only list.

**P2 drift**
- `SetFrontendBlock` (`command.rs:49`) duplicates `UpdateFrontend`.
- `Reply::SimFault` (`view.rs:581`) is never constructed in the Rust host; napi writes that JSON by hand.
- About 30 DTO fields are never read in TypeScript. The one that matters is `active_json_count` (F10). Others include `WorldSummaryView.dead_count`, `ProvinceRow.place_count`, `DaoDoView.build_deltas`, `FighterLookDto.healed` and `.fled`, `PendingModalView.has_pending`, `SectView.hq_place_id` and `MarketView.stash_balance_lt`.

---

## Budget scorecard

| Budget | Limit | Wave 5 | Wave 6 | Wave 7 | Result |
|---|---:|---:|---:|---:|---|
| Y200 tick mean | 10 ms | 8.27 | 8.34 | 19.03 | **FAIL** |
| Y200 tick p99 | 20 ms | 10.75 | 14.51 | 23.35 | **FAIL** |
| TTD2 decode | 100 ms | 95.24 | 108.78 | 106.95 | **FAIL** (since Wave 6) |
| TTD2 encode | 100 ms | 64.89 | 64.51 | 82.04 | PASS |
| Core bundle, gzip | 5 MiB | 2.450 | 2.492 | 3.435 | PASS (+38% on Wave 6) |
| Desktop RSS | 1,400 MiB | 1,363.85 | 1,321.34 | 1,571.86 | **FAIL** |
| Headless RSS | 300 MiB | 282.6 | 283.4 | 415.4 | **FAIL** (gate passes wrongly) |

**Gates I ran at `57d19570b`:** sizes, banned, code-map, locks, cargo-fmt, cargo-clippy, pnpm-typecheck and pnpm-lint all pass. The wasm check passes on the working tree.

**Not re-run:** the full nextest suite (252/252 is the recorded result), the 800-season soaks and the v1 benchmarks.

## Suggested fix order

1. **F10**, because it changes what every client measurement means.
2. **F3**, a small fix that recovers most of the tick regression.
3. **F1, F5 and F6**, so the gates report the truth.
4. **F2**, re-measured with all 88 files loaded.
5. **F8, F9, F11 and F4.**
