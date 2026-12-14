# Regression Suite Manifest & Coverage Gap Report

> **Last Updated:** 2026-12-14 (Post-Campaign — Tri-Review Coverage Expansion Campaign Waves 1–4)
> **Mode:** Verified Full Run + Headless UI Crawl + Python/JS/WASM/Static/Parity/L10n Gates
> **Workflow / QA Level:** `modes.rigor: standard` (`project.yaml` `commands.test: python -I tools/run-tests-balanced.py --all --jobs 8`)
> **Total Test Files Inventoried:** `596` non-`.uid` files (excluding `__pycache__`) — **`405` GdUnit4 `*_test.gd` suites (`408` runner units, `3,521` `func test_*` definitions / `3,548` executed cases, `0` skipped/ignored, `0` orphan `.uid`) + `11` Python `unittest` suites (`tests/unit/tools/`) + `3` Node.js `node:test` suites (`tests/unit/site/`)**
> **Critical-Path Coverage:** `49 / 50` active catalogued systems in `design/gdd/systems-index.md` implemented & covered (`#29` LLM GM parked `2026-11-15` with mock-tested `narrator_test.gd` fallback; `#38` Audio infrastructure covered via `ui_audio_controller_test.gd`, `ui_audio_music_and_foley_test.gd`, `music_player_widget_test.gd`, and `ui_audio_dropin_and_settings_test.gd`, awaiting final `.ogg` asset drop-in for `story-004`). `0` unreferenced standalone gameplay/UI modules (`14` internal `preload()` helper submodules in `src/gameplay/` and `src/ui/` are exercised through their owning facade suites).

---

## Verified Baseline Receipts (2026-12-14 Post-Tri-Review Coverage Expansion)

| Gate | Pre-Expansion Baseline (`d603da04e`) | Post-Campaign Result (Waves 1–4) | Notes |
|---|---|---|---|
| **Full GdUnit4 Suite** (`--all --jobs 8 --record-times --prune-stale`) | `380.2s` wall (`2,991.5s` serial), `28` buckets, `3,468` cases / `404` units (`401` files), `7.87x` speedup | **`384.2s`** wall (**`+4.0s` / `+1.05%`**), **`3,005.9s`** serial, **`28` buckets**, **`3,548` cases / `408` units (`405` files)**, **`7.82x` speedup**, **28/28 PASS (`0` err, `0` fail, `0` orphans)** | Added `4` new GdUnit4 suites (`build_preflight_analyzer_test.gd`, `market_auctions_live_lot_test.gd`, `query_market_ledgers_test.gd`, `ui_auction_house_test.gd`) + dynamic 149-method `GameQuery` purity check |
| **Fast Dev Loop** (`--tier fast --jobs 8`) | `112.5s`, `2,142` cases / `246` units in `16` buckets | **`112.5s`** baseline (un-retimed separately; covered by full `--all` pass above) | Covers unit + parity suites `<= 10s` plus unrecorded unit suites |
| **Headless UI Crawl** (`tools/qa/crawl_ui.gd`) | `screens=714 text=0 layout=0 runtime=0 orphan=0 wall_ms=117476` | **`screens=714 text_findings=0 layout_findings=0 runtime_findings=0 orphan_delta=0 wall_ms=116566`** | `0` focus warnings; `0` findings after UI/MapScreen fixes |
| **Python Tools Suite** (`tests/unit/tools`, `FC_NO_AUTOBUILD=1`) | `60/60` PASS (`7` suites, `0` warnings) | **`93/93` PASS in `2.28s`** (`11` suites, `0` failures, `0` warnings) | Added `test_world_export_guards.py`, `test_fight_c_api.py`, `test_site_export_contracts.py`, `test_parity_matrix_static.py` (`5/5` in `38ms`); `test_suite_hygiene_static.py` `9/9` PASS (`0` allowlisted) |
| **Compendium JS (`node --test --experimental-test-coverage`)** | *(none)* | **`16/16` PASS in `~68ms`** (`3` suites in `tests/unit/site/`) | `planner_engine.test.cjs`, `wasm_benchmark.test.cjs`, `entity_tooltip.test.cjs`; wired into `.github/workflows/tests.yml` |
| **WASM Parity (`node native/fight_core/wasm/verify_wasm.cjs`)** | `4` fixtures | **`62/62` parity fixtures** + **`18/18` error-JSON checks in `684ms`** | `49/49` chance-free bit-exact (`tol=1e-12`, `36,079` log rows) + `13/13` chancy deterministic smoke; rebuilt `site/assets/wasm/fight_core.wasm` (`506,668 B`) via Emscripten |
| **Compendium Site & Non-Godot Gates** | `verify_site.py`: `33/33` PASS | **`verify_site.py`: `33/33` PASS (`0` failures)**; `run-tests-balanced.py --selftest`, `test_engine.py`, `parity_export.py --check --quick`, `check_event_hooks.py` (`0` orphaned), `check_world_flags.py` (`0` errors), `run_l10n_ci.py --skip-godot` (`0` violations) — **ALL PASS** | Zero open failures repo-wide (all changes currently uncommitted in working tree) |

---

## How to Run

```powershell
# Fast dev loop: unit + parity suites <= 10s (246 units / 2,142 cases, ~1m 53s)
python -I tools/run-tests-balanced.py --tier fast --jobs 8

# Filter by domain(s), changed files, previous failures, or runtime budget
python -I tools/run-tests-balanced.py --domain combat,ui --jobs 6
python -I tools/run-tests-balanced.py --changed --jobs 6
python -I tools/run-tests-balanced.py --failed-only --jobs 6
python -I tools/run-tests-balanced.py --all --max-secs 10 --jobs 8

# Full balanced GdUnit4 suite (408 units / 3,548 cases, ~6m 24s) + refresh timings
python -I tools/run-tests-balanced.py --all --jobs 8 --record-times --prune-stale

# Dry-run schedule / isolation debug / retained report outputs
python -I tools/run-tests-balanced.py --all --jobs 8 --plan
python -I tools/run-tests-balanced.py tests/unit/ui --isolate --jobs 6
python -I tools/run-tests-balanced.py --tier fast --jobs 8 --report-dir reports/ci

# Headless UI crawler
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . -s res://tools/qa/crawl_ui.gd

# Pure-Python unit, hygiene, combat-sim, parity, QA, site, JS, WASM, and L10n gates
FC_NO_AUTOBUILD=1 python -I -W default -m unittest discover -s tests/unit/tools -p "test_*.py" -v
node --test --experimental-test-coverage tests/unit/site/*.test.cjs
node native/fight_core/wasm/verify_wasm.cjs
python -I tools/site/verify_site.py
python -I tools/run-tests-balanced.py --selftest
python -I tools/qa/audit_test_density.py
python -I tools/design/combat_sim/test_engine.py
python -I tools/design/combat_sim/parity_export.py --check --quick
python -I tools/design/combat_sim/export_combat_library.py --check
python -I tools/qa/check_event_hooks.py
python -I tools/qa/check_world_flags.py
python -I tools/qa/check_player_prose_tokens.py
python -I tools/l10n/run_l10n_ci.py --skip-godot
python -I tools/l10n/lint_strings.py
python -I tools/l10n/lint_glossary.py
```

---

## 1. Test Inventory (`tests/`)

| Category | Subdirectories | File Count (non-`.uid`) | Notes |
|---|---|---:|---|
| `tests/unit/` | `29` (`balance`: 2, `beasts`: 4, `build`: 3, `character`: 13, `codex`: 5, `combat`: 20, `core`: 8, `crafting`: 17, `cultivation`: 9, `dao`: 4, `dao_do`: 6, `debug_terminal`: 2, `economy`: 14, `events`: 9, `interaction`: 5, `items`: 12, `l10n`: 10, `meta`: 4, `narrative`: 2, `quests`: 4, `ranking`: 7, `relationships`: 4, `sects`: 9, `session`: 19, `site`: 3 `.test.cjs`, `tools`: 11 `.py`, `tribulation`: 9, `ui`: 77, `world`: 58) | `350` | `336` `*_test.gd` GdUnit4 suites + `11` Python `test_*.py` suites in `tools/` + `3` Node.js `*.test.cjs` suites in `site/` (excl. `__pycache__`). Stray `random/`, `save/`, `fight/`, `audio/` dirs eliminated. |
| `tests/integration/` | `19` (`beasts`: 6, `build`: 1, `codex`: 4, `crafting`: 4, `cultivation`: 1, `dao`: 3, `dao_do`: 1, `debug_terminal`: 2 scripts, `economy`: 4, `events`: 2, `interaction`: 1, `l10n`: 4, `meta`: 3, `quests`: 2, `sects`: 1, `session`: 7, `tribulation`: 2, `ui`: 11, `world`: 9) | `68` | `66` `*_test.gd` GdUnit4 suites + `2` debug terminal scripts (`pipe_interactive.js`, `smoke_commands.txt`). Stray `integration/relationships/` eliminated. |
| `tests/parity/` | `(root)`, `compile/` (`1`), `expected/` (`62`), `fixtures/` (`62`) | `129` | `3` `*_test.gd` suites (`combat_parity_test.gd` [4 shards], `compile_parity_test.gd`, `native_compile_parity_test.gd`), `sim_defaults.json`, `compile/` config, `62` fixtures, `62` expected snapshots. |
| `tests/performance/` | `combat/` (`4`), `dao_do/` (`2`), `world/` (`8`), `probes/` (`29` across `combat/` `3`, `dao_do/` `4`, `world/` `22`), `(root)` (`README.md`) | `44` | Standalone ADR benchmarks & standing probes + `29` archived Nov-2026 one-off probes under `probes/` (excluded from `run-tests-balanced.py --all`). |
| `tests/framework/` | `(root)` | `3` | `dao_test_suite.gd`, `scripted_rng.gd`, `test_fixtures.gd` |
| `tests/` (root) | `(root)` | `2` | `README.md`, `regression-suite.md` |
| **Total** | **—** | **`596`** | **`405` `.gd` test suites (`408` GdUnit4 units / `3,521` `func test_*` / `3,548` executed cases) + `11` `.py` suites + `3` `.test.cjs` suites, `0` skipped/ignored, `0` orphan `.uid`** |

---

## 2. Registered Regression Tests by System (`design/gdd/systems-index.md`)

| System Range / Domain | Systems Covered | Key Registered Test Suites | Status |
|---|---|---|---|
| **Core & Persistence** (`#1`–`#5`) | Data-Driven Config, Sim Core, World DB, Time & Turn, Save/Load | `tests/unit/core/{data_registry,game_data,rng_utils,save_store,profile_store_hardening,core_native_and_persistence_regressions,breakdown,text_norm}_test.gd` (`8`), `tests/unit/session/{session_reads,time_and_turn_hardening,world_db_cache_eviction}_test.gd`, `tests/integration/session/{save_load_hardening,session_predelete_teardown}_test.gd`, `tests/unit/world/{world_db_hardening,world_db_index,world_db_soa,world_db_encapsulation_and_peek,world_core_native_parity,world_core_bounds_and_safety}_test.gd` | COVERED |
| **Character & Progression** (`#6`–`#12`) | Spiritual Roots, Character Stats, Realms, Công Pháp, Đạo Đồ + Cluster Mastery, Progression Edges, Codex & Karmic Carryover | `tests/unit/character/*_test.gd` (`13`), `tests/unit/cultivation/*_test.gd` (`9`), `tests/unit/dao_do/*_test.gd` (`6`), `tests/unit/codex/*_test.gd` (`5`), `tests/integration/codex/*_test.gd` (`4`), `tests/integration/cultivation/progression_edges_perk_pick_test.gd`, `tests/integration/dao_do/dao_do_side_trees_test.gd`, `tests/unit/session/succession_escrow_and_legacy_test.gd` | COVERED |
| **Economy & Crafting** (`#13`–`#20`, `#43`, `#45`) | Item DB, Spirit Herbs, Alchemy, Artifact Refining, Formations, Talismans, Spirit Beasts/Insects, Market, Regional Economy, Trade Goods | `tests/unit/items/*_test.gd` (`12`, incl. `material_bag_test.gd`), `tests/unit/crafting/*_test.gd` (`17`), `tests/unit/beasts/*_test.gd` (`4`), `tests/unit/economy/*_test.gd` (`14`, incl. `money_ledger_test.gd`, `money_and_auction_conservation_test.gd`, `market_auctions_live_lot_test.gd`), `tests/integration/crafting/*_test.gd` (`4`), `tests/integration/beasts/*_test.gd` (`6`), `tests/integration/economy/*_test.gd` (`4`) | COVERED |
| **Combat, Modifiers, Effects, Rankings, Tribulation** (`#21`, `#21a`, `#21b`, `#22`, `#40`, `#41`, `#44`) | Combat, Defence & Healing, Damage Types, Heavenly Tribulation, Modifiers, Effects, Power Rankings | `tests/unit/combat/*_test.gd` (`20`, incl. `build_preflight_analyzer_test.gd`, `fight_vfx_sfx_recipe_test.gd`, `fight_mechanisms_test.gd`), `tests/parity/{combat,compile,native_compile}_parity_test.gd` (`62` golden fixtures), `native/fight_core/wasm/verify_wasm.cjs` (`62` parity + `18` error-JSON checks), `tests/unit/ranking/*_test.gd` (`7`), `tests/unit/tribulation/*_test.gd` (`9`), `tests/integration/tribulation/*_test.gd` (`2`) | COVERED |
| **World, Sects, NPC Builds, Provinces, Abode, Great Projects** (`#24`–`#28`, `#47`–`#49`) | NPC Builds, Travel & Map, Sects, World Gen, Living World Tick (`world_ticker_pruning_test.gd`), Cave Abode, Provinces, Great Projects | `tests/unit/build/*_test.gd` (`3`), `tests/integration/build/npc_breakthrough_growth_regression_test.gd`, `tests/unit/sects/*_test.gd` (`9`), `tests/integration/sects/sect_lifecycle_integration_test.gd`, `tests/unit/world/*_test.gd` (`58`), `tests/integration/world/*_test.gd` (`9`), `tests/unit/session/{query_market_ledgers_test,session_reads_test}.gd` | COVERED |
| **Events, Interaction, Quests, Traits, Relationships** (`#23`, `#30`, `#31`, `#42`, `#46`) | Event Engine, NPC Interaction, Quests, NPC Traits, NPC Relationships | `tests/unit/events/*_test.gd` (`9`), `tests/unit/interaction/*_test.gd` (`5`), `tests/unit/quests/*_test.gd` (`4`), `tests/unit/relationships/*_test.gd` (`4`), `tests/integration/events/*_test.gd` (`2`), `tests/integration/interaction/npc_interaction_e2e_test.gd`, `tests/integration/quests/*_test.gd` (`2`) | COVERED |
| **The Way (`#39`)** | 301 Ways, Cast Dao, Track B/C Hooks, Way Trials & Slips | `tests/unit/dao/{dao_way_loader,cast_scripted_dao,dao_avatar_and_prep_choices,dao_way_respec_and_glimpse}_test.gd`, `tests/unit/combat/{fight_statuses_and_ops,fight_hooks_and_prep,fight_compiler_and_dao_regressions}_test.gd`, `tests/unit/events/{cast_dao_awakening_stories,player_dao_world_content}_test.gd`, `tests/integration/dao/{dao_way_session,dao_way_combat_and_npc,dao_world_trials_and_slips}_test.gd`, `tests/integration/ui/ui_the_way_test.gd` | COVERED |
| **Meta, Guidance, L10n, Debug Terminal, UI, Audio** (`#32`–`#38`) | Achievements, Balance Harness, Localization, Guidance, Debug Terminal, Game UI, Audio | `tests/unit/meta/*_test.gd` (`4`), `tests/unit/balance/*_test.gd` (`2`), `tests/unit/l10n/*_test.gd` (`10`), `tests/unit/debug_terminal/*_test.gd` (`2`), `tests/unit/ui/*_test.gd` (`77`, incl. `ui_auction_house_test.gd`, `ui_audio_controller_test.gd`, `ui_audio_music_and_foley_test.gd`, `music_player_widget_test.gd`), `tests/integration/meta/*_test.gd` (`3`), `tests/integration/l10n/*_test.gd` (`4`), `tests/integration/ui/*_test.gd` (`11`, incl. `ui_audio_dropin_and_settings_test.gd`) | COVERED *(except `#38` `story-004` audio drop-in)* |
| **Tooling, Compendium JS & Static CI Gates** | Balanced Runner, Hygiene Gate, Export/Release, Combat Library SSoT, C API, Cross-Language Parity Matrix, QA/L10n Scripts, Compendium JS/WASM | `tests/unit/tools/{test_suite_hygiene_static,test_run_tests_balanced,test_qa_and_l10n_gates,test_combat_library_ssot,test_export_presets_static,test_package_windows_release,test_v3_build_scoring,test_world_export_guards,test_fight_c_api,test_site_export_contracts,test_parity_matrix_static}.py` (`11`) + `tests/unit/site/{planner_engine,wasm_benchmark,entity_tooltip}.test.cjs` (`3`) | COVERED (**93/93 Python PASS** + **16/16 JS PASS**, `0` warnings) |
| **LLM Game Master (`#29`)** | Parked offline narrative generator | `tests/unit/narrative/narrator_test.gd` (mock-tested fallback) | EXEMPT (Parked `2026-11-15`) |

---

## 3. Hygiene, Framework, CI & Bug Audit

### Suite Hygiene & Framework Infrastructure (2026-12-14 Campaign)
- **Permanent CI Static Hygiene Gate:** `tests/unit/tools/test_suite_hygiene_static.py` (**9/9 PASS in `0.37s`, `0` allowlisted items**) enforces:
  1. 100% `extends DaoTestSuite` and `super()` in lifecycle overrides (`before()`, `before_test()`, `after_test()`, `after()`).
  2. Zero bare GDScript `assert(...)` calls, zero empty/stub `func test_*`, and zero unseeded `RandomNumberGenerator.new()`.
  3. Zero orphan `.gd.uid` sidecars across `tests/`.
  4. Zero campaign/sprawl filenames (`wave_*`, `phase_*`, `polish_*`, `lane_*`, `act[0-9]+_*`, `p3_fp[0-9]+`, `*_remediation_test.gd`, `*_bugfixes_test.gd`, `track_*`, `*_sprint[0-9]+_*`) and zero forbidden stray directories (`tests/unit/{random,save,fight,audio}`, `tests/integration/relationships`).
  5. `DAO_PERF_GATES` and `DAO_TEST_VERBOSE` env gating on opt-in perf checks and verbose logs.
- **Consolidation (`435 -> 401` `.gd` files):** Merged/renamed `35` campaign/wave/phase/polish/lane/remediation/bugfix sprawl suites into owning domain suites and added `tests/unit/world/world_ticker_pruning_test.gd` (`0` tests lost; `3,409 -> 3,441` `func test_*` definitions). Archived `29` historical Nov-2026 probes into `tests/performance/probes/` with `tests/performance/README.md`.
- **Shared Fixtures (`tests/framework/test_fixtures.gd` & `dao_test_suite.gd`):**
  - `game_data()` permanently frozen via `.freeze()`; added `small_game_data()` (~84 living cast + 30 extra), `clone_game_data()`, `mutable_game_data()`, `cached_small_session()`, `cached_small_world()`, `minimal_world()`, `minimal_session()`, `shared_loc()`, and `state_digest()`.
  - Decoupled world/spec setup via `GameSession.new_game_with_world()`, zero-copy `to_dict(false)`, trusted `load_dict(..., skip_validation=true)` (default `false`), and `_SNAP_CACHE_CAP = 32`.
  - `DaoTestSuite` resets root `Window` (`min_size` before `size`), `TranslationServer`, `HudReadouts.active_loc()`, `shared_loc("en")`, `UiSymbols`, `InputGuards`, tracked sessions (`track_session`), and temp dirs (`make_tmp_dir`); adds `with_locale`, `mount_control`, `find_node`, `collect_texts`, `assert_ok`, `assert_err`, `assert_dict_has`.
- **Runner & CI (`.github/workflows/tests.yml`, `tools/run-tests-balanced.py`, `project.yaml`):**
  - Added orphan defensive gate & summary visibility, float timings (`%.2f`), `MIN_BODY_SECS = 0.15`, passed-only `--record-times`, `SIGINT` active child cleanup (`pool.shutdown(wait=True, cancel_futures=True)`), `DEFAULT_MAX_PER_BUCKET = 24`, tier-split unknown cap + cold-cache fallback, wave-aligned Regime 2 packing, `--report-dir`, `--tier`, `--domain`, `--max-secs`, `--changed [ref]`, and `--failed-only`.
  - **Wave 4 Anti-Drift & Measurement Upgrades:** upgraded `tools/run-tests-balanced.py` `--changed` dependency manifest (`tests/framework/`, `native/`, `assets/data/`, integration suites + warning on 0-suite runtime diffs); added dynamic 149-method `GameQuery` `ADR-0006` purity check in `tests/unit/session/session_reads_test.gd`; added permanent `tests/unit/tools/test_parity_matrix_static.py` (`5/5` in `38ms`); added on-demand `tools/qa/audit_test_density.py` (informational density + ignored money-return audit); wired Compendium JS tests (`node --test --experimental-test-coverage tests/unit/site/*.test.cjs`) into `.github/workflows/tests.yml`.
  - CI runs `run-tests-balanced.py --all --jobs 4 --record-times --prune-stale --report-dir reports/ci` with `actions/cache@v4` on `reports/test-times.tsv`, `python -I -m unittest discover -s tests/unit/tools -p "test_*.py"`, and `node --test --experimental-test-coverage tests/unit/site/*.test.cjs`. `project.yaml` synced to `--jobs 8`.

### Real Production Bugs Surfaced & Fixed (2026-12-14)
| Source / Asset | Fix Summary | Regression Suite |
|---|---|---|
| `assets/data/vfx_recipes.json` | Synced `28` stale ward `style` fields to match their `10` painted `texture_path` silhouettes | `tests/unit/combat/fight_vfx_sfx_recipe_test.gd` |
| `src/ui/fight/fight_screen.gd` | Recursive `find_child("Art", true, false)` fallback for tribulation two-phase portrait resolution | `tests/unit/tribulation/tribulation_ui_test.gd` |
| `src/ui/windows/abode_screen.gd`, `src/ui/greybox/map_screen.gd`, `src/ui/windows/game_window.gd` | Parented `SectionJumpBar` into sticky header, registered `"abode"` in `fk in ["dao_do", "abode"]`, guarded `grab_focus()` when invisible/not-in-tree (resolved `5` `Full:abode:monument` overlaps + focus warnings) | `tools/qa/crawl_ui.gd` (`714/714`, `0` findings) + `tests/unit/ui/ui_abode_screen_test.gd` |
| `src/gameplay/economy/money_ledger.gd` | Added negative / `NaN` / `INF` / self-collect conservation guards across single and NPC-batch transfer/burn/collect helpers | `tests/unit/economy/money_ledger_test.gd` |
| `src/ui/greybox/map_save_coordinator.gd` | Added UTF-8 byte-cap `_trim_utf8_bytes` in `disambiguate_slot` | `tests/unit/ui/save_ui_hardening_test.gd` |
| `src/gameplay/crafting/refinery.gd` | GP kiln fee pre-check & accounting (`_quote_gp_kiln`) across all 5 ops (`refine`, `named_forge`, `tier_raise`, `temper_reroll`, `temper_elevate`) | `tests/unit/crafting/refinery_test.gd` |
| `src/gameplay/events/event_engine.gd` | Dead-NPC follow-up guard (`_is_followup_other_dead`, preserving opt-in `allow_dead_other`) | `tests/unit/events/event_engine_test.gd` |
| `src/gameplay/economy/market_auctions_clearing.gd` | `_settle_lot` reserve/zero-price re-check after cash clamp (reverts to unsold rather than selling for 0/below reserve) | `tests/unit/economy/market_auctions_live_lot_test.gd` |
| `src/gameplay/session/query_talismans.gd` | Fixed live `sealing_job()` reading nonexistent `seasons_total`/`seasons_done` instead of `seasons_remaining` + `_talisman_cache_key` invalidation | `tests/unit/session/query_talismans_test.gd` |
| `src/gameplay/combat/fight/build_preflight_analyzer.gd` | Applied `art_tag_grant` before `only_tag` stripping and enforced `requires.root_lacks` (parity with `build_compiler.hpp`) | `tests/unit/combat/build_preflight_analyzer_test.gd` |
| `native/fight_core/wasm/fight_wasm_api.cpp` + `site/assets/wasm/fight_core.wasm` | Forwarded `extra_elements`, pipe-key `stack_pct`, and `refused` in resolved-build normalizers; rebuilt `fight_core.wasm` (`506,668 B`) | `native/fight_core/wasm/verify_wasm.cjs` (`62/62` + `18/18`) |
| `tools/release/package_windows_release.py` | Fail-closed `run_verify_export()` rejecting empty/malformed/non-dict/missing-`ok` stdout | `tests/unit/tools/test_package_windows_release.py` |
| `tools/design/map/export_continent.py` | `check_target_preserves_hand_edits()` catches deleted places carrying hand-authored keys | `tests/unit/tools/test_qa_and_l10n_gates.py` |
| `tools/l10n/run_l10n_ci.py` | `check_p1_overlays()` rejects empty `{}` and whitespace-only P1 overlay records | `tests/unit/tools/test_qa_and_l10n_gates.py` |
| `src/ui/greybox/map_screen.gd` | Cancel quit & show visible error on failed save/autosave during quit (`_should_quit_after_save`), visible quick-load error when menu closed, and `_open_wiki()` verifying `_open_window()` before hiding workshop | `tests/unit/ui/save_ui_hardening_test.gd`, `tests/unit/ui/ui_esc_router_test.gd` |
| `src/gameplay/sects/sect_politics.gd` | Passed `gd` to `MapChange.transfer()` on conquest + implemented User Ruling #1 fallen-sect loyalist drift (`tick_fallen_loyalist_drift`) | `tests/unit/sects/` |
| `src/gameplay/interaction/interaction_service.gd` | User Ruling #3 — write off both `open` and `overdue` loans on borrower/lender death and cancel stale `loan_collection` follow-ups | `tests/unit/interaction/` |
| `src/gameplay/session/session_succession.gd` | Fixed real `succeed_heir()` `MoneyLedger` conservation leak (`-231.91` LT) caught by new fuzz test via `_promote_heir_purse()` | `tests/integration/session/session_fuzz_invariant_test.gd` |
| `src/gameplay/world/great_projects_perks.gd` | Fixed `dan_lo` `seat_craft_divider` tooltip formula mismatch (`e_arg / div` -> `l_eff(div, s_eff, r_eff)` matching live `seat_craft_bonus`) | `tests/unit/world/` |
| `site/planner/engine.js`, `site/planner/wasm_benchmark.js`, `site/assets/entity_tooltip.js` | Fixed share-code `free_slot_kind` loss, WASM alloc leaks + missing-cast `targetKind`, and tooltip `<script>` error retry hang | `tests/unit/site/{planner_engine,wasm_benchmark,entity_tooltip}.test.cjs` (`16/16`) |
| `src/ui/windows/auction_house.gd`, `src/ui/windows/window_host.gd`, `src/ui/windows/inventory_window.gd`, `src/core/llm/llm_client.gd` | Fixed `AuctionHouse` `_skip_gen` stale deferred pass, `WindowHost` `_shown_subject` vanished-subject fallback, `InventoryWindow` `_armed` scoping across filter/search/sort/locale, and `LlmClient.parse_chat_response()` strict `message`/`content` validation | `tests/unit/ui/ui_auction_house_test.gd`, `tests/unit/ui/`, `tests/unit/core/` |

*Historical bug archive (`production/qa/bugs/`): `2026-11-23-*` + `BUG-0001` through `BUG-0053` remain verified with regression coverage.*

### Resolved Post-Campaign Escalations (2026-12-14 — 0 Open Failures Repo-Wide)
- **`tests/unit/tools/test_v3_build_scoring.py:534` (`test_strict_bucket_monotonicity_across_n502`) — RESOLVED:** Fixed `duong_minh_chinh` in `assets/data/world_history.json` + `design/world/cast_builds.json` (replaced self-sabotaging `blade-sword-nest-flag` with non-unique G3 `blade-rain-calling-sword` [`phi_kiem`] + G4 Metal ring `{"base": "nhan", "grade": 4, "element": "kim"}`, upgraded `lone-branch-sword` L9→12 and `boundary-stele-array-canon` L10→12, replaced conflicting Đạo Đồ keystones `9017 Iron Covenant` and `8995 Sun That Never Sets` with `[817, 819, 827, 8994, 3891, 6706, 723]`). Rebuilt `assets/data/cast_ratings.json` via Godot 4.7.1 `tools/design/ranking/export_cast_ratings.gd --workers=0` (1,895 entries, 131,952 fights): Elo `58,560.4 → 64,593.2` (+6,032.8), `eff_vs_median` `0.8868 → 0.9782`, `v3_craft_score` `4.99 → 6.86`, `synergy_score` `9.25 → 9.80`, `v3_mimic_tier` `trap → solid`, `0` P0/P1 lint warnings, `assign_build_levels.py --check` `0` mismatches across `2,058` entries; rebuilt Compendium bundles (`site/data/characters.data.js`, `history.data.js`, `dao.data.js`, `planner.data.js`, `site_meta.js`) via `tools/site/build_site.py`.
- **`tools/design/combat_sim/fight.py` (`ResourceWarning: unclosed file`) — RESOLVED:** Wrapped `json.load(open(...))` in `_load_json()` context manager, eliminating all `ResourceWarning` output.
- **Verification Receipts:** `FC_NO_AUTOBUILD=1 python -I -W default -m unittest discover -s tests/unit/tools -p "test_*.py" -v` **60/60 PASS** (`0` failures, `0` warnings); targeted GdUnit4 (`cast_ratings_digest_and_census_gate_test.gd`, `cast_builds_test.gd`, `rating_service_test.gd`, `rating_session_test.gd`, `--jobs 4`) **30/30 PASS** (`0` err, `0` fail, `0` orphans); `python -I tools/design/combat_sim/test_engine.py` **PASS (`0` failed)**; `python -I tools/site/verify_site.py` **33/33 PASS (`0` failures)**.

---

## 4. Coverage Improvements Landed & Remaining Blind Spots

### High-ROI Coverage Added (2026-12-14)
- **Hygiene Campaign (`+32` fast GDScript tests + `+27` Python tool tests):** `SessionPersistence` fail-closed `_validate_way_glimpse` / `migrate_world_schema` / natal & talisman sanitizers; `WorldTickerPruning` (`tests/unit/world/world_ticker_pruning_test.gd`); `MoneyLedger` adversarial conservation; `MarketAuctionsClearing.reconcile_player_refunds` & `MarketBarter` rollback guards; native `world_core` & `NativeDaoDoAllocator`; `ArtOverride`, `StackMath`, `FighterCompiler`, `SectMembers` Rule 28 (`sect_politics_rule28_pavilion_enforcement_test.gd`), `SessionMultiRunner`, `SessionSuccession`, `TribulationRules`, `Families`/`Ties`, `DaoDoMastery`, `EventEngine`, `ItemStats`, `MaterialBag`, `MapSaveCoordinator`, `DebugConsoleOps`, `UiThemeAssets`; `test_run_tests_balanced.py` (`10`), `test_qa_and_l10n_gates.py` (`8`), `test_suite_hygiene_static.py` (`9`).
- **Tri-Review Coverage Expansion Campaign (Waves 1–4, plan `production/plans/coverage-improvement-tri-review-2026-12-14.md`):**
  - **`+4` new GdUnit4 unit suites (`+80` executed cases overall, `3,468 -> 3,548`):** `tests/unit/combat/build_preflight_analyzer_test.gd`, `tests/unit/economy/market_auctions_live_lot_test.gd`, `tests/unit/session/query_market_ledgers_test.gd`, `tests/unit/ui/ui_auction_house_test.gd`, plus dynamic 149-method `GameQuery` `ADR-0006` purity check in `tests/unit/session/session_reads_test.gd`, hardened `save_load_hardening_test.gd` / `market_auctions_lifecycle_test.gd` assertions, and widened `tests/integration/session/session_fuzz_invariant_test.gd`.
  - **`+4` Python tool suites (`tests/unit/tools/`, `60/60 -> 93/93` PASS):** `test_world_export_guards.py`, `test_fight_c_api.py`, `test_site_export_contracts.py`, and permanent `test_parity_matrix_static.py` (`5/5` in `38ms`).
  - **`+3` Compendium JS suites (`tests/unit/site/`, `16/16` PASS in `~68ms`):** `planner_engine.test.cjs`, `wasm_benchmark.test.cjs`, `entity_tooltip.test.cjs` (wired into `.github/workflows/tests.yml`).
  - **WASM Parity Expansion (`native/fight_core/wasm/verify_wasm.cjs`):** Expanded `4 -> 62/62` parity fixtures (`49/49` chance-free bit-exact `tol=1e-12` across `36,079` log rows + `13/13` chancy deterministic smoke) + `18/18` error-JSON checks (`684ms`).

### Remaining Blind Spots & Recommended Actions
| Priority | Area / Suggested Path | Covers | Reason / Risk |
|---|---|---|---|
| **HIGH** | Human Desktop Playtests (`production/qa/playtests/`) | Windows IME (`Telex`/`Unikey`/`EVKey`), NVDA/Narrator `LIVE_POLITE`, `16.7 ms` live frame pacing | `production/qa/playtests/` currently has **`0`** reports; headless tests cannot catch desktop IME, screen-reader, or live GPU/UI hitch regressions. |
| **HIGH** | `m3-audio-integration` `story-004` | `assets/audio/*` OGG drop-in, `4–12 s` silence gap, `4 s` fade-out transitions | Infrastructure is covered (`ui_audio_controller_test.gd`, `ui_audio_music_and_foley_test.gd`, `ui_audio_dropin_and_settings_test.gd`), but real `.ogg` assets are not yet dropped in or verified in `.pck`. |
| **MEDIUM** | `tests/performance/` (`43` scripts) & `native/fight_core/wasm/verify_wasm.cjs` | Standalone ADR perf benchmarks & WASM build parity (`62/62` + `18/18`) | Excluded from `run-tests-balanced.py --all`; run manually or in dedicated release/perf checks. |
| **LOW** | `src/gameplay/combat/fight/native/native_unpack.gd` (`NativeUnpack`) & `SessionPersistence._validate_way_glimpse` | Native unpack helper & fail-closed glimpse validator | Internal helpers exercised indirectly via `fight_backend.gd` / `fight_native_parity_test.gd` and `save_load_hardening_test.gd` rather than direct test symbol refs. |

---

## Quarantined Tests

| Test File | Function | Reason | Quarantined Since |
|---|---|---|---|
| *(none)* | — | `0` skipped or `@ignore` tests across `tests/`; `0` allowlisted items in `test_suite_hygiene_static.py` | — |
