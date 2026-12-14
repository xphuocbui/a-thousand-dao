# Coverage Improvement Campaign — Synthesized Tri-Review Plan (2026-12-14)

**Status:** Active — Wave 1 Executing  
**Date:** 2026-12-14  
**Baseline Commit:** `d603da04e`  
**Scope:** End-to-end defect remediation, high-ROI behavioral coverage, assertion hardening, and permanent cross-language anti-drift gates across GDScript gameplay/UI, C++/WASM `fight_core`, Python release/export/L10n tooling, and Compendium JS.

---

## 1. Independent 3-Provider Read-Only Tri-Review & Measured Baseline

On 2026-12-14, immediately after completing the test-suite hygiene overhaul (`e6be81aa1`, `d603da04e`), three independent read-only research reviews were conducted in parallel across distinct providers and domains:

| Reviewer | Model | Primary Audit Scope |
|---|---|---|
| **Claude** | Claude Opus 5.5 | Gameplay invariants, rollback & failure paths, save/load persistence, sect politics, loans/succession |
| **Google** | Google Gemini 4 Neon | C++/WASM combat parity, buildcraft/preflight compiler alignment, world simulation, `GameQuery` & `Advisor` projections |
| **Codex** | Codex GPT-6.3 Astra | UI/input/window routing, L10n & core helpers, Python release/export/CI tools, Compendium JS/WASM, coverage measurement |

### Measured Baseline at `d603da04e`

| Gate / Suite | Measured Baseline |
|---|---|
| **GdUnit4 Full Suite** (`python -I tools/run-tests-balanced.py --all --jobs 8`) | **401 suites / 3,468 cases** — **380.2s** full wall-clock (`0` failures, `0` errors, `0` orphans) |
| **GdUnit4 Fast Tier** (`--tier fast --jobs 8`) | **112.5s** wall-clock |
| **Python Tooling Suite** (`tests/unit/tools`) | **60 / 60 PASS** (`0` warnings) |
| **Compendium Static Site Verifier** (`verify_site.py`) | **33 / 33 PASS** |
| **UI Crawler** (`tools/qa/crawl_ui.gd`) | **714 / 714 screens PASS** (`0` text, `0` layout, `0` runtime, `0` orphan delta) |

### Cross-Provider Consensus (Where Risk Actually Hides)

All three independent reviews converged on the same structural conclusion:

> **Remaining defect risk is no longer file-level "zero-test" blind spots — it hides in asymmetric twin code paths, UI/query projections, fail-open error handling, and shallow assertions (`is Dictionary`, `> 0`, `ok == false`) that allow real regressions to pass behind a green suite.**

**Already strong (do not duplicate):**
- Core `fight_core` / `world_core` happy-path parity
- `SaveStore` atomic write fault injection & `load_dict` mutation gates
- Quest `AC-QS` lifecycles
- `TooltipChain`, `MusicPlayerWidget`, `DebugConsole`, `MapContextMenu`
- `LlmClient` transport timeouts
- `combat_library` SSOT mutations
- Generic screen-open UI crawl checks (`tools/qa/crawl_ui.gd`)

---

## 2. Concrete Live / Suspected Defects Surfaced (11 Items)

Before writing a single new test, the tri-review surfaced **11 concrete bugs and fail-open defects** slipping through the `d603da04e` green suite:

| # | Surfaced By | Severity | File & Line Citation | Defect / Failure Mode | Target Wave |
|---|---|---|---|---|---|
| **1** | Google | **P0 (Confirmed)** | `src/gameplay/session/query_talismans.gd:1331-1332` | `QueryTalismans.sealing_job()` reads `seasons_total` / `seasons_done`, which do not exist on `c.sealing_job` (`src/gameplay/crafting/talismans.gd:2219` writes `seasons_remaining`) — sealing progress freezes at `0/2`. | Wave 1 (C1-B) |
| **2** | Google | **P0 (Confirmed)** | `native/fight_core/wasm/fight_wasm_api.cpp:440-551` | `normalize_resolved_art()` drops `extra_elements` (required by `native/fight_core/src/pack_common.hpp:2540-2556`), silently breaking dual-element / `art_tag_grant` builds in Compendium WASM. | Wave 1 (C1-C) |
| **3** | Google | **P0 (Confirmed)** | `src/gameplay/combat/fight/build_preflight_analyzer.gd:188-268` | Neither applies `art_tag_grant` before `only_tag` stripping nor checks `requires.root_lacks` (both enforced in `native/fight_core/src/build_compiler.hpp:2964,5273-5345`), producing false `STRIPPED` warnings or missing padlock warnings. | Wave 1 (C1-B) |
| **4** | Claude | **P0 (Suspected)** | `src/gameplay/crafting/refinery.gd:1479,1591` | Pre-checks test fuel cost only (unlike `src/gameplay/crafting/alchemy.gd:258`, which checks `fuel + fee`); when purse `< fuel + fee`, the kiln fee is skipped or fuel is underpaid while the discount/grade bonus still applies. | Wave 1 (C1-A) |
| **5** | Claude | **P0 (Suspected)** | `src/gameplay/events/event_engine.gd:619-650` | Queued follow-ups bound to a dead `other` NPC still fire (`fill_template` stores `id_resolved`, bypassing `src/gameplay/events/event_validator.gd:289`'s `existing_id` dead-NPC check; contrast `src/gameplay/interaction/interaction_service.gd:2641`). | Wave 1 (C1-A) |
| **6** | Codex | **P0 (Reproduced)** | `tools/release/package_windows_release.py:213-245` | `run_verify_export()` fails **open** on empty or non-JSON stdout when exit code is `0` (and `[]` raises `AttributeError`), letting an invalid verify run authorize retail zip packaging. | Wave 1 (C1-D) |
| **7** | Codex | **P0 (Reproduced)** | `tools/design/map/export_continent.py:647-669` | `check_target_preserves_hand_edits()` iterates only outgoing places — deleting an entire place carrying hand-authored fields (`black_market`, etc.) bypasses the overwrite guard. | Wave 1 (C1-D) |
| **8** | Codex | **P1 (Reproduced)** | `site/planner/engine.js:1671-1743` | Share-code round trip drops `free_slot_kind` on enabled arts, changing how imported builds allocate art slots. | Wave 2 |
| **9** | Codex | **P1 (Reproduced)** | `site/planner/wasm_benchmark.js:125-423` | Second WASM allocation failure leaks the first allocation; missing cast ID silently falls back to typical opponent while still reporting `targetKind: "cast"`. | Wave 2 |
| **10** | Codex | **P1 (Reproduced)** | `site/assets/entity_tooltip.js:227-278` | Retry after a `<script>` load error attaches listeners to the already-failed script tag instead of appending a replacement, hanging future tooltip requests. | Wave 2 |
| **11** | Codex | **P1 (Reproduced)** | `tools/l10n/run_l10n_ci.py:188-264` | `check_p1_overlays()` counts empty `{}` records as 100% translated (`0` violations). | Wave 1 (C1-D) |

### Additional P0/P1 Hardening Targets Surfaced in Adjacent Paths
- **Save & Quit / Autosave Failure & Quick-Load Recovery (`src/ui/greybox/map_screen.gd:9125-9162,9476-9558`):** `autosave_and_quit` exited unconditionally even when `err != OK`, discarding unsaved progress; `_on_load_done` hid errors inside closed `GameMenu` without visible HUD feedback.
- **F1 Wiki Suspension Stranding (`src/ui/greybox/map_screen.gd:6867-6895,10397-10402`):** `_open_wiki()` hid `_full` and set `_wiki_suspended_full = true` before verifying `_open_window("wiki", ...)` succeeded (stranding the workshop invisible on busy job or reader failure).
- **Live English Auction Floor Edge Paths (`src/gameplay/economy/market_auctions_clearing.gd:732,1253`):** Missing direct tests for `auction_pass`, mid-lot `auction_leave` (`_finish_active_english_bidding`), and `_settle_lot` reserve/zero-price floor.
- **Conquest `MapChange.transfer` Missing `gd` Arg (`src/gameplay/sects/sect_politics.gd:2286-2291`):** Territory transfer call omitted `gd` parameter during sect conquest.

---

## 3. Adopted Design Rulings (Locked 2026-12-14)

Three ambiguous behaviors surfaced by Claude and Codex were explicitly decided and locked for execution:

1. **Conquest Sect Fall (`src/gameplay/sects/sect_politics.gd:2427`, `design/gdd/sects.md` / `sect-politics.md` SSOT):**
   - Follow `design/gdd/sects.md` and `sect-politics.md` SSOT: **keep surviving loyalist NPCs** on sect conquest (do not mass-purge like minor-sect collapse), **and increase their willingness to change sect or become *tán tu* over time**.
   - Alongside this in Wave 2, fix the missing `gd` argument in `MapChange.transfer` (`src/gameplay/sects/sect_politics.gd:2286-2291`) and verify `GreatProjects.on_holder_changed` conquest preservation.
2. **Failed Autosave / Save on Quit (`src/ui/greybox/map_screen.gd:9125-9162`):**
   - **Fail closed:** if saving or autosaving fails during Save & Quit (or WM-close autosave), **cancel quitting**, disarm `_quit_after_save` / `_quit_mode` / `_quitting_in_progress`, release busy state, and surface a visible error (menu status when open; HUD turn note + warning toast when closed). Never silently discard unsaved progress.
3. **Overdue Loans on Death (`src/gameplay/interaction/interaction_service.gd:2463,2565`):**
   - **Write off both `open` and `overdue` loans** when either the borrower or lender dies, clearing stale `loan_overdue` flags consistently.

---

## 4. 4-Wave Zero-Bloat Implementation Plan

**Incremental runtime budget:** `~6.0s` total across all 4 waves, with **zero new full-world generations**. Every GDScript test extends `DaoTestSuite`, calls `super()` in lifecycle overrides, uses seeded `RandomNumberGenerator`, uses `minimal_session()` / `small_game_data()` / synthetic `WorldDB` / `_make_map_screen()`, has zero bare `assert()`, and has zero ungated `print()`.

### Wave 1 — P0 Confirmed Bugs & Fail-Closed Guards (`~1.5s` incremental)

| Lane | Scope & Deliverables | Exclusive File Ownership |
|---|---|---|
| **C1-A** | Fix Refinery `fuel + fee` pre-check (#4); fix EventEngine dead-`other` follow-up guard (#5); add direct live-lot tests for `auction_pass`, mid-lot `auction_leave`, and `_settle_lot` reserve/zero-price floor. | `src/gameplay/crafting/refinery.gd`, `src/gameplay/events/event_engine.gd`, `src/gameplay/economy/market_auctions_clearing.gd`, `tests/unit/crafting/refinery_test.gd`, `tests/unit/events/event_engine_test.gd`, `tests/unit/economy/market_auctions_lifecycle_test.gd` |
| **C1-B** | Fix `QueryTalismans.sealing_job()` key mismatch (`seasons_remaining`) (#1); fix `BuildPreflightAnalyzer` `art_tag_grant` ordering & `requires.root_lacks` check (#3) with unit regression tests. | `src/gameplay/session/query_talismans.gd`, `src/gameplay/combat/fight/build_preflight_analyzer.gd`, `tests/unit/session/query_talismans_test.gd`, `tests/unit/combat/build_preflight_analyzer_test.gd` |
| **C1-C** | Fix `fight_wasm_api.cpp` `normalize_resolved_art()` dropping `extra_elements` (#2); rebuild WASM if applicable; expand `verify_wasm.cjs` from 4 → all ~55 chance-free parity fixtures + exact `fc_wasm_rate_build` parity + malformed-JSON error paths (`<0.5s` in Node). | `native/fight_core/wasm/fight_wasm_api.cpp`, `native/fight_core/wasm/verify_wasm.cjs` (+ rebuilt `site/assets/fight_core.wasm` if rebuilt) |
| **C1-D** | Fix `package_windows_release.py` fail-open stdout & `[]` crash (#6); fix `export_continent.py` deleted-place hand-edit bypass (#7); fix `run_l10n_ci.py` empty `{}` P1 overlay blind spot (#11); add unit tests in `tests/unit/tools/`. | `tools/release/package_windows_release.py`, `tools/design/map/export_continent.py`, `tools/l10n/run_l10n_ci.py`, `tests/unit/tools/test_package_windows_release.py`, `tests/unit/tools/test_qa_and_l10n_gates.py` |
| **C1-E** | Fix `map_screen.gd` failed save/autosave-on-quit cancellation (`_should_quit_after_save`, `_on_save_done`, `_on_load_done` closed-menu toast), F1/F5/F9 shortcut arbitration (`route_full_screen_shortcut`), and `_open_wiki()` suspension safety (`_open_window -> bool`); add 6 save/load recovery tests & 7 shortcut/wiki suspension tests; save this synthesized plan. | `src/ui/greybox/map_screen.gd`, `tests/unit/ui/save_ui_hardening_test.gd`, `tests/unit/ui/ui_esc_router_test.gd`, `production/plans/coverage-improvement-tri-review-2026-12-14.md` |

**Wave 1 Exit Criteria:**
- All 5 parallel lanes complete with zero file conflicts.
- Consolidated GdUnit4 run on all Wave 1 suites: **100% PASS, 0 errors, 0 orphans**.
- `tests/unit/tools/` unittest suite: **100% PASS, 0 warnings** (`>= 76` tests).
- `node native/fight_core/wasm/verify_wasm.cjs`: **100% PASS** across all chance-free parity fixtures + malformed-JSON tests.
- `run_l10n_ci.py --skip-godot` and `export_continent.py --check`: **PASS**.

---

### Wave 2 — P1 Silent Lies, Untested Subsystems & Compendium JS Tests (`~2.0s` incremental)

| Workstream | Scope & Target Ownership |
|---|---|
| **W2-A: Query Ledger Behavior** | Replace shallow `is Dictionary` assertions with behavioral + cache-invalidation tests for `QueryMarket.net_arbitrage_view()`, `QueryMarket.continental_auctions_view()`, `QueryGreatProjects.great_wonders_ledger()`, and `QueryTalismans.talisman_pouch()` (`tests/unit/session/`). |
| **W2-B: Simulation & Native Boundaries** | Tests for `MarketAuctionsBidding` T-2 `plan_batch_mirrors` / `apply_batch_mirrors`; `SessionMultiRunner` wake triggers (`heart_demon` re-arm, `open_secret_realm`, `ripe_herb`) & 7-stream upkeep parity; `ProvincesEvents` building ruination / `trusted_mod_flags` parity / yearly clamps; `FightCore` & `fight_c_api` adversarial bounds (`tests/unit/tools/test_fight_c_api.py`); `NativeFightUnpack` 28-kind contract + `to_parity_dict`. |
| **W2-C: Politics, Loans, Succession & Fuzz** | Apply Ruling #1 (`sect_politics.gd:2286-2291` missing `gd` in `MapChange.transfer`, conquest loyalist sect-change / *tán tu* drift over time, `GreatProjects.on_holder_changed` conquest preservation); apply Ruling #3 (`interaction_service.gd:2463,2565` write off both `open` and `overdue` loans on death); exact `heir_purse` vs preview & dead-heir fallback in `session_succession`; widen `tests/integration/session/session_fuzz_invariant_test.gd` (`succeed_heir`, GP-seat refining, full auction flow, barter, pledges, loans). |
| **W2-D: Compendium JS (`node:test`) & Exporters** | Fix & test defects **#8** (`site/planner/engine.js` `free_slot_kind` share-code round trip), **#9** (`site/planner/wasm_benchmark.js` alloc leak + `targetKind`), and **#10** (`site/assets/entity_tooltip.js` failed-script retry) under `tests/unit/site/` (`node:test`, `<0.25s`); add browser-vs-WASM pill parity in `tests/unit/tools/test_site_export_contracts.py` and `export_world.py` timestamp/overwrite guards in `tests/unit/tools/test_world_export_guards.py`. |

**Wave 2 Exit Criteria:**
- All Wave 2 GdUnit4 suites, `tests/unit/tools/`, `node --test tests/unit/site/`, and `verify_site.py` **100% PASS** (`0` warnings, `0` orphans).
- Rulings #1 and #3 verified end-to-end with deterministic seeded unit tests.

---

### Wave 3 — P1/P2 Interactive UI State Machines & Assertion Hardening (`~2.0s` incremental)

| Workstream | Scope & Target Ownership |
|---|---|
| **W3-A: Interactive UI State Machines** | Direct state-machine tests for `AuctionHouse` Skip-to-Starred deferred cancellation, `WindowHost` disappeared-subject Back/Forward navigation, `InventoryWindow` confirm safety across filter/search/locale switches, `DaoDoScreen` multi-tab Keep/Discard, and `FightLogView` selection preservation after filter/reuse (`tests/unit/ui/`). |
| **W3-B: Shallow Assertion Hardening** | Harden `tests/unit/persistence/save_load_hardening_test.gd` (assert base save loads before mutating + match exact rejection reason strings) and `tests/unit/economy/market_auctions_lifecycle_test.gd` (exact `seller_net` / `listing_fee` arithmetic instead of `>`/`<`). |
| **W3-C: Targeted Subsystem Edge Cases** | `CastLifeEngine.can_pair_marry()` (all 9 vetoes) & `_apply_market_shocks()` clamps; `GreatProjectsPerks` tooltip breakdown parity; `AdvisorFocus` & `QueryCompanions` edge branches; `LlmClient.parse_chat_response()` malformed payload handling; `TerminalApp._load()` failure retention. |

**Wave 3 Exit Criteria:**
- All Wave 3 GdUnit4 suites **100% PASS** (`0` orphans, zero vacuous assertions).
- `tools/qa/crawl_ui.gd` still **714/714 | 0/0/0/0**.

---

### Wave 4 — Coverage Measurement & Permanent Anti-Drift Gates (`<0.5s` incremental)

| Deliverable | Target Ownership | Purpose |
|---|---|---|
| **Dynamic `GameQuery` ADR-0006 Purity Gate** | `tests/unit/session/session_reads_test.gd` | Enumerate `GameQuery.get_script_method_list()` dynamically — closes the 18 untested `query_*.gd` methods immediately and auto-covers every future query on day one. |
| **Cross-Language Parity Matrix Static Gate** | `tests/unit/tools/test_parity_matrix_static.py` (`<0.2s`) | Cross-checks GDScript ↔ C++ ↔ Python ↔ WASM canonical enums & field sets (`LogKind`, `pack_common.hpp` vs `fight_wasm_api.cpp`, `sealing_job` keys, `BuildPreflightAnalyzer` vs `lint_compiled_builds.py`). |
| **`--changed` Selector Blind-Spot Fix** | `tools/run-tests-balanced.py:489`, `tests/unit/tools/test_run_tests_balanced.py` | Fix `--changed` selecting `0` suites on `tests/framework/`, `native/`, or `assets/data/ui_hud.json` changes and `0` integration suites on UI/L10n changes; emit explicit warning on empty selection. |
| **CI Multi-Language Coverage & Density Audit** | `.github/workflows/tests.yml`, `tools/qa/audit_test_density.py` | Separate non-blocking CI coverage jobs (`coverage.py --branch` for Python, `node:test --experimental-test-coverage` for Compendium JS, `gcovr`/`llvm-cov` for C++ `fight_core`/`world_core`) + on-demand GDScript public-method density & ignored money return-value audit (zero dev-loop overhead). |

**Wave 4 / Campaign Final Exit Criteria:**
- Full GdUnit4 suite (`python -I tools/run-tests-balanced.py --all --jobs 8`): **100% PASS** (`0` failures, `0` errors, `0` orphans), total wall-clock delta `<= +10s` over `380.2s` baseline.
- `tests/unit/tools/`: **100% PASS**, `0` warnings, including `test_suite_hygiene_static.py` and `test_parity_matrix_static.py`.
- `node --test tests/unit/site/` & `node native/fight_core/wasm/verify_wasm.cjs`: **100% PASS**.
- `verify_site.py`, `run_l10n_ci.py --skip-godot`, `export_continent.py --check`, `check_world_flags.py`, `check_event_hooks.py`, `tools/qa/crawl_ui.gd`: **100% PASS**.
