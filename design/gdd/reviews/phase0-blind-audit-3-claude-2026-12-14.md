# Phase 0 Blind Cold-Eyes Audit #3 — Living World (Observer & God Mode #50, NPC Agency & Arcs #51)

> **Reviewer**: Claude Opus 5.5 (High), independent blind review sub-agent
> **Date**: 2026-12-14
> **Blindness**: No file under `design/gdd/reviews/` or `production/session-state/` was read, listed or searched; no `git log` / `git diff` / `git show` was run. Every claim below was checked against the live working tree: `src/`, `assets/data/`, `tests/`, `design/art/art-bible.md` and `native/godot-cpp/gdextension/extension_api-4-7.json`.
> **Scope**: GDD #50 `design/gdd/observer-god-mode.md`; GDD #51 `design/gdd/npc-agency-and-arcs.md`; `design/ux/observer-and-chronicle.md` and the Observer/Agency sections of `hud.md`, `character-sheet.md`, `person.md`, `province-panel.md` and `fight-screen.md`; ADR-0017 (Proposed); the 2026-12-14 amendments to ADR-0007, ADR-0011, ADR-0014 and `architecture.md`; `production/plans/living-world-observer-god-mode.md`; cross-doc consistency (upstream GDDs, back-links, `entities.yaml`, `systems-index.md`).
> **Shipped vs to-be-built rule**: New files the package says Phase 1 will create are not findings. These include `observer_mode.json`, `npc_agency.json`, `npc_emergent_arcs.json`, `NpcAgencyEngine`, `GodModeOps` and `WorldDB.set_person_flag_raw`. Only drift between the docs and shipped code, or between the docs themselves, is a finding.
> **Verdict rule**: Any P0 means **HOLD**. A P1 on an ADR-0017 interface or signature also means **HOLD**, because the ADR is the Phase 1 implementation contract. Otherwise the verdict is **READY FOR ADR-0017 ACCEPTANCE**.

---

## Executive Summary

| # | Track | Verdict | P0 | P1 | P2 | P3 |
|---|---|---|---|---|---|---|
| 1 | GDD #50 `observer-god-mode.md` | CONCERNS / NEEDS REVISION | 0 | 0 | 1 | 1 |
| 2 | GDD #51 `npc-agency-and-arcs.md` | PASS / APPROVED (nit only) | 0 | 0 | 0 | 1 |
| 3 | UX (`observer-and-chronicle.md` + 5 amended specs) | PASS / APPROVED | 0 | 0 | 0 | 0 |
| 4 | Architecture (ADR-0017, amendments, plan) | CONCERNS / NEEDS REVISION | 0 | 0 | 1 | 0 |
| 5 | Cross-doc consistency | CONCERNS / NEEDS REVISION | 0 | 0 | 1 | 0 |
| | **Total** | | **0** | **0** | **3** | **2** |

**P0: 0 | P1: 0 | P2: 3 | P3: 2 (Total: 5)**

Overall, the package is unusually well grounded. Every shipped line number I checked was accurate (about 40 citations across `session_succession.gd`, `game_session.gd`, `session_persistence.gd`, `world_ticker*.gd`, `world_db.gd`, `money_ledger.gd` and `codex.gd`). All formulas re-derive, and every data count matches the shipped JSON. No finding changes a contract, schema or formula that Phase 1 code would implement incorrectly.

**Why the cross-doc items sit below P1.** The orchestrator's P1 bar includes "cross-doc inconsistency". I placed each such item lower only where the binding contract is already unambiguous and correct:
- **P2-1:** a default-literal slip in an ADR signature whose only effect is a telemetry cause label.
- **P2-2:** stale docs that are not the implementation contract. ADR-0007 is authoritative, and the control manifest is regenerated at Gate 0.5 before coding.
- **P3-1:** a GDD wording shorthand. ADR-0007 and ADR-0017 define the 8-key block exactly.

---

## P0 — Blocker

None.

---

## P1 — Must-Fix before Phase 1 coding

None.

---

## P2 — Should-Fix

### P2-1 (Track 4): ADR-0017's `_promote_heir_purse` defaults rename the shipped heir-succession ledger causes

**Doc side**
- `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:367` (Key Interfaces):
  ```
  static func _promote_heir_purse(s: GameSession, new_p: Character, pid: String,
      cause_transfer: String = "heir", cause_round: String = "heir_rounding") -> void
  ```
- `:123` says the ADR *"Reuses shipped `SessionSuccession._promote_heir_purse()` (`session_succession.gd:1132-1153`), parameterized"*. Possession always passes `"possess"` / `"possess_rounding"` explicitly (`:126`, `:348`, `:439`, `:525`, `:571`), so the defaults apply only to the existing heir caller.

**Code side**
- The only shipped caller is `src/gameplay/session/session_succession.gd:753`, `_promote_heir_purse(s, new_p, heir_id)` (3 args, so it would take the new defaults).
- The shipped body books `"succession"` (`:1146`) and `"succession_rounding"` (`:1149`, `:1152`).
- No code, test, tool or data file reads these cause strings; a grep for `succession_rounding` over `src tests tools assets/data` hits only those two lines. They surface only as `m_books` mint/burn-by-cause tallies.

**Impact**
- Implemented literally, heir succession would start booking under `"heir"` / `"heir_rounding"`. Conservation is unaffected (`gap == 0` either way).
- The by-cause tallies in `m_books` live in world data, so old saves would carry `succession*` keys and new heirs would book under `heir*`, splitting the series.
- A second, smaller behaviour change rides along, also undocumented. The ADR's new marketless branch (`:127`) would run on the heir path too: it re-floors `new_p.linh_thach` and zeroes `rec["linh_thach"]`. The shipped heir path returns early when marketless (`:1135-1136`).

**Fix**
1. In ADR-0017 `:367`, set the defaults to `cause_transfer = "succession", cause_round = "succession_rounding"`. That is the one-line change.
2. Either note that the marketless branch now also applies to heir succession, as an accepted change, or add one plan-§8 regression row: heir succession books under `"succession"` with `gap == 0` (market world), and `new_p.linh_thach == floor(P)` with no double count (marketless).

### P2-2 (Track 5): Three docs outside the sync lists still describe a 4-key `"frontend"` save block

**Doc side (stale)**
- `design/ux/game-menu.md:15`: *"`ADR-0007` (4-key `"frontend"` save block)"*
- `design/ux/game-menu.md:69`: *"restores the typed 4-key `"frontend"` block"*
- `design/ux/game-menu.md:220`: *"Snapshot a deep copy of the **4-key `"frontend"` block** (`{"outliner_pins"…, "focus_baselines"…, "once_per_bottleneck"…, "once_per_lifespa…`"* (only the 4 mortal keys are listed)
- `design/ux/game-menu.md:231`: *"4-key `"frontend"` save block"*
- `design/ux/outliner.md:188`: *"snapshots a deep copy … of the 4-key `"frontend"` block"*
- `docs/architecture/control-manifest.md:162`: *"Snapshot a deep copy of the 4-key `"frontend"` block (`outliner_pins`, `focus_baselines`, `once_per_bot…`"*

**Authoritative side**
- The ADR-0007 amendment (`docs/architecture/adr-0007-frontend-block-in-saves.md:104`) defines an **8-key** block: the 4 mortal keys plus `observer_auto_pause` (15 sub-keys), `observer_speed`, the watch/scope keys and so on.

**Code side**
- Shipped `game_session.gd:718-766` (`validate_frontend_block` / `clear_frontend_life_block`) handles only the 4 mortal keys, as expected before Phase 1.

**Impact**
- A Phase 1 programmer working from `game-menu.md` §Save/Load or the control manifest would snapshot and restore only 4 keys, so the observer auto-pause, speed and watch settings would be lost on every save/load.
- `game-menu.md` and `outliner.md` are not in the plan's Gate 0.2/0.3 doc-sync lists. The control manifest is regenerated at Gate 0.5, but the two UX specs would stay stale.

**Fix**
- Change the wording in `game-menu.md` (4 sites) and `outliner.md:188` to *"8-key `"frontend"` block (4 mortal + 4 observer keys; ADR-0007 2026-12-14 amendment)"*.
- Add both files to the plan's Gate 0.2 sync list.
- Confirm that `/create-control-manifest` at Gate 0.5 rewrites `control-manifest.md:162`.

### P2-3 (Track 1): Observer rating sample density drops about 40× with no acceptance criterion on ladder quality

**Doc side**
- `design/gdd/power-rankings.md:7`, `:129`, `:211` and GDD #50 (Formula C / Rule 6) set the Observer cadence: a full batch only on stride ticks (`observer_rating_stride = 4`), capped at `observer_season_fight_budget = 6,000`.
- The stated rationale is wall time only: *"`~250 ms` on 8 workers, fitting inside the `X → X + 2` 2-tick overlap window so `10x` sustains `~5.0–7.5 seasons/s`"*.

**Code/data side**
- `assets/data/combat_rankings.json` `season_fight_budget = 60000` per season in Mortal Play.
- Observer gives 6,000 fights per 4 seasons, which is 1,500 per season or 1/40 of the mortal density. Over a 5,000-cultivator world that is about 0.3 fights per cultivator per season, against about 12 in Mortal Play.

**Impact**
- These ratings feed GDD #51's Tier-1 promotion predicate (`rating_rank <= 50`), auction valuation, Legends and the Rankings ladder that Observer players watch most.
- No AC in #50, #51 or the plan's §8 matrix checks that the ladder stays accurate or fresh at that density. One example would be a fast-rising NPC entering the top 50 within N strides. The 6,000 budget may be correct, but it is justified only by performance, not by ranking quality.

**Fix**

Add one integration or benchmark AC (#50, mirrored in plan §8). Run a seeded world for 40 Observer seasons and compare `rating_rank` against a mortal-density reference run. Assert a top-50 overlap of at least K (for example 45/50) and a maximum rank lag for the top 50 of at most M strides. Alternatively, record in #50 Formula C that the reduced accuracy is an accepted trade-off, with its bound.

---

## P3 — Nit

### P3-1 (Track 1): GDD #50 says "4-key `save["frontend"]`" where the block now has 8 keys

- `design/gdd/observer-god-mode.md:331` (Dependencies) and `:375` (Cross-References): *"4-key `save["frontend"]` in `MapSaveCoordinator`"*.
- The intent is "the 4 observer keys", but ADR-0007 (amendment, `:104`), ADR-0017 §6.2 and the plan all speak of the **8-key** block. Read cold, this conflicts with the save contract.
- **Fix:** *"4 observer keys added to the 8-key `save["frontend"]` block"*.

### P3-2 (Track 2): The routing-cache key cites a `data_version` field that `world_continent.json` does not have

- GDD #51 Formula C (`design/gdd/npc-agency-and-arcs.md:59`, `:192`, `:213`), AC-NA-04 and ADR-0017 §5.3 key the GDScript hybrid-routing cache (the 654×654 `PackedFloat32Array` plus next-hop table) on `world_continent.json` `map_version`/`data_version`.
- `assets/data/world_continent.json` has `map_version` (`c0deaf04bb7f894f`) and **no** `data_version` key.
- **Fix:** key on `map_version` alone (or `map_version` plus a hash of `travel_rules.json`, since the speeds feed edge weights), and drop the `data_version` mention.

---

## Observations (not counted, no defect proven)

- **Post-death `_mark_prior_player` step wording.** `observer-god-mode.md:43` calls `_mark_prior_player(s, prev_id, clear_containers)` with 3 args and does not list the `s.player = null` step. ADR-0017 `:115` writes `(…, clear_containers, false)` and nulls the player. The two are equivalent: the ADR's own signature (`:368`) defaults `zero_purse = false`, and the GDD's state table (`:164`) shows `null` for `POST_DEATH_OBSERVER`. Copying the explicit step into Rule 2 would still help readers.
- **Watched-duel determinism.** AC-OG-07/08 and AC-NA-01 assert `sim_projection_hash` parity for pin/watch toggles. None asserts parity when a *watched* NPC fights and spectator `replay_descriptors` capture (`FighterCompiler` snapshot) runs inside the tick. I did not prove that capture touches any cache, so this is only a suggested extra test row.
- **Save-size headroom.** The #51 byte table (21.65 → 24.52 MiB) re-adds correctly. It assumes the core baseline grows only 21.21 → 21.95 MiB by Y1400, which is projected rather than measured. With about 0.5 MiB left under the 25 MiB cap, AC-NA-12 (CI gate) is the right guard; keep it blocking.
- **`record_life` shorthand.** The docs write `s.codex.record_life(s, cause)`, while the shipped signature is `record_life(s, cause, mode_override, pid_override)` (`codex.gd:~79`). The defaults make the 2-arg call valid, so this is not a defect.

---

## Verification performed (PASS, for the record)

**Economy conservation (ADR-0017 §2.4, #50 Formula A)**
- Traced `MoneyLedger` (`money_ledger.gd`): `transfer` floors on player legs, `mint`/`burn` keep books, `season_check` is at `:477-489`, and `m_books` always exists (`world_builder.gd:144` `open_season()`).
- `gap = (M_now − M_start) − (Σminted − Σburned − player_net)` holds for possess (both flip orders), detach (`zero_purse`), and sandbox death via `_settle_player_purse` (`:1087`), which zeroes the purse in every branch.

**Session pipeline**
- Shipped `end_life` (`:170`; `TieTick.run` `:319`, `codex.record_life` `:339`, karma `:346/356/367/381`), `_mark_prior_player` (`:670`) → `_record_prior_player` (`:685`, `:1774`), `end_playthrough` (`:999-1016`) and `advance_world_only` (`:1788-1801`, no rating calls) all match the ADR's Phase A/B split.
- `_maybe_periodic_autosave` / `_start_rolling_autosave` skip when `_is_ended_playthrough()`, so the sandbox-death save window is closed.

**Ratings**
- `_pass_season` order is `auto_resolve_open_auctions` (`:1473`) → `season += 1` → `_roll_ratings` (`:1538`) → `ticker.tick` (`:1544`) → `_start_ratings` (`:1636`). The `:12830` guard and the 2-slot `_rating_batch`/`_rating_prev` lag (`:12874`, `:12884`) are as the docs describe.
- `session_persistence.gd:592-598` restores the batches; ADR-0011/0014/0017 consistently forbid `_start_ratings()` on observer load. ADR-0017 `:437` lists this under **Never**, consistent with `:102` and `:198`.
- `plan_batch_mirrors` targets `fire == batch.season + 2` (T-2 mirrors).

**World tick and pruning**
- The S8 sub-step order in `world_ticker.gd` leaves a clean S8.3 slot before `S8_natal_sync` → `S8b_ties`.
- `world_ticker_pruning.gd` `_has_chronicle_or_biography_event` (`:89-111`, exempts `data.tier`/`data.id`), the `cast_key`/`fixed` exemption and `_collect_tie_cause_events` (`:396`) match ADR-0014's `npc_agency` pruning carve-out.

**Persistence schema**
- `w_observer_state` field lists match between ADR-0011 (`:387-396`) and ADR-0017 (`:199`, `:251`).
- `rating_cursor = {observer_rating_anchor, planned_season, pending_season, applied_season}` is identical in both ADRs. ADR-0014 `:422` agrees on persisting `planned_season` and the anchor.
- `save-load.md:12` and `architecture.md:266` name `world:w_observer_state` as an optional record and defer its fields to the ADRs (no field list of their own, no contradiction).
- `playthrough_status` has the same 4 values in `save-load.md:168`, ADR-0011 and `entities.yaml`.
- The 15 `observer_auto_pause` sub-keys (13 triggers + `preset` + `spoiler_safe_duels`) match the #50 trigger table defaults.

**Shipped APIs confirmed**
- `RngUtils.stable_hash`, `ContinentData.trip_seasons(route, travel, travel_speed_pct)`, `LandQi.stacked_density` (`:193`), `TalentPlace.invalidate_place_q` (`:71`), `Ties.set_master` (`:596`), `DAO_LU_MIN_AGE`, `DAO_LU_VOW_BLOCKS`, `DAO_LU_CELIBATE_ELDER_RANKS` (7 + 2 from `sect_members.gd` = 9, as cited).
- `SectPolitics.open/close_scripted_war`, `RatingService.world_fight`, `CombatPower.duel`, `BuildGenerator.sync_natal_pause`, `KarmicRules.heir_candidates`, `MAX_NPC_ITEMS = 64`.
- `WorldDB.sync_age_slot`, `mark_s2_dirty_slot`, `register_cache_evictor`, `person_slots_view`.
- `game_session.gd` `sync_player` (`:640-692`, hard-sets `created_by`).

**Data counts**
- `world_continent.json`: 1,494 places, 670 routes (394/192/48/36), 654 on-network places.
- `travel_rules.json`: road 54, wilderness 18, sea 90, flight 135/200/290/400, floor 0.25.
- `world_history.json`: 50 sects (11 fallen), 2,014 people, 1,011 events, 34 legendary items.
- `cast_life_events.json`: 246 featured cast, 154 scenarios, max 2 scenarios / 1 courtship.
- `traits.json`: 151 traits.
- `ui_hud.json`: top bar 56, alert gap 6, edge 16, Friendly band 30.
- `ui_windows.json`: width share 0.62.

**Formulas re-derived**
- #50 A–D.
- #51:
  - A: 1,287 evaluations.
  - B: max 85; the worked example gives 6.0.
  - C: 2.5→3, 4 seasons, 13→−1, flight 2→3.
  - D: 0.322 / 0.65 / 0.018→0.02.
  - E, F (max 6.0), G (Little's law ≈ 4.4 closures/season), H, K.
  - Byte table: 21.65 / 22.50 / 22.94 / 23.46 / 24.52 MiB.

**UX**
- Every `observer-and-chronicle.md` pixel budget row (`:99-110`) was recomputed and is exact: 786, 1194, 914/334, 404/844, 808/440, 948/300, 1588/300, banner 691/780, pill x 594–834, modal x 370–910 and 690–1230.
- `hud.md:767` mortal top bar = 1,142 px (812 + 40 + 170 + 72 + 48).
- The Esc ladder (§2.4) matches `hud.md:846-855` verbatim, and the hotkeys (O, L, G, Space, `.`, 1/2/3, `]`) match `hud.md:835`.
- The art bible checks pass: §7.17 (every chrome glyph maps to a painted 128×128 icon in the shorthand registry), §7.12 (cinnabar only on final irreversible commit in the `character-sheet.md` C5, `province-panel.md` P2, Drawer and modal), and §7.15 (reduced motion, ≤ 3 flashes/s).
- `character-sheet.md` and `person.md` agree on 6 tabs in Mortal Play/`POSSESSED_SANDBOX` versus 5 detached (Interact omitted, Biography default).
- **Shipped `MapScreen` input (`src/ui/greybox/map_screen.gd`, 17,314 lines) has no hotkey collisions.**
  - Data-driven window letters come from `ui_windows.json` `window_buttons` (C I R S V J K N P D A X) plus code fallbacks F B E M T (`_window_for_key`, `:7586`).
  - `O` already belongs to the Outliner (`_attach_hotkey_badge(_z2_outliner_btn, "O")`, `:7536`), and the specs extend it to the Observer Watchlist.
  - `L` is bound only as `Ctrl+L` (load, `:11095`, `:11248`). `G`, `.`, `1`/`2`/`3` and `]` are unbound.
  - `Space` is today the multi-stepper pause toggle, gated on `_multi_active and _is_map_clear_for_hotkeys()` (`:11283`), which is compatible with the spec's Observer pause/resume.
  - Esc routes through `EscRouter.pick(` (`:11373`), the hook the Observer priority ladder extends.
  - I did not trace the full Esc priority chain line by line.
- `fight-screen.md` Spectator Replay and retention (32 + 8 pinned) match ADR-0017.
- Every Godot 4.7 API cited exists in `extension_api-4-7.json`: `FoldableContainer`, `focus_behavior_recursive`, `mouse_behavior_recursive`, `DEVICE_ID_MOUSE`/`KEYBOARD`, `accessibility_should_reduce_animation`, `search_bar_enabled`, `AccessibilityLiveMode.LIVE_ASSERTIVE`.

**Registry and index**
- `bash .agents/scripts/registry.sh validate` reported 752 entities, 34 tr, 52 architecture, 108 epics, and 0 duplicate / tr_unknown / path_missing / status / layout errors. It made no writes.
- Spot values match: `observer_season_fight_budget` 6000, `observer_rating_stride` 4, `p_arc_fatal` [0, 0.65], `artifact_provenance_max_entries` 32.
- `systems-index.md` rows #50 (`:104`) and #51 (`:105`) are present.

**Codex/achievements gates**
- `achievements.md:10` gates `Achievements.check()` on `not s.cheated and not s.is_sandbox_mode() and not s.is_observer_mode()`. Shipped `achievements.gd:90` gates on `s.cheated` alone; that gap is a Phase 1 change the doc records, not drift.
- `codex-karmic-carryover.md:9`, `:55`, `:88-90` agree with #50 on these points:
  - Codex/karma isolation when `observer_mode` or `sandbox_mode` is set.
  - Post-death *Keep Watching World* finalizes the mortal `Lives` entry once.
  - The death pipeline already writes that entry (`end_life` → `codex.record_life`, `session_succession.gd:339`), and `enter_observer_mode("post_death")` adds no new writes (ADR-0017 **Never** list).

**Back-links**
- All 19 upstream GDDs link to #50.
- All except `achievements.md` and `codex-karmic-carryover.md` (which have no #51 dependency) link to #51.
- #50 and #51 link back to each upstream doc.

**Acceptance-criteria traceability**
- The plan's §8 matrix has exactly 43 rows (26 AC-OG + 17 AC-NA), with no duplicates. Every ID appears in its GDD, ADR-0017 and the plan.
- Constants agree across all docs: autosave 600 s, `run_until_max_seasons` 40, `npc_agency_keep_years` 10, `max_banner_rows` 8, ≥ 4.5 seasons/s, S8.3 ≤ 15 ms, demote 80, `arc_target` 70, `intervention_log` 128.

---

## Phase 0 Readiness Verdict

**READY FOR ADR-0017 ACCEPTANCE**

There are no P0 or P1 findings. Under the stated rule, ADR-0017 may move from Proposed to Accepted. The cheapest moment to fold in the one-line `_promote_heir_purse` default fix (P2-1) is the acceptance edit itself. P2-2 belongs in the plan's Gate 0.2 doc-sync list, and P2-3 needs one benchmark AC (or an explicit accepted trade-off) before the Observer ratings story closes. The two P3s are wording fixes.
