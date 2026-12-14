# Phase 0 Independent Cold-Eyes Live-Code Audit — Systems `#50` & `#51`

- **Audit Date:** 2026-12-14
- **Auditor:** Independent Cold-Eyes Review Sub-Agent (`gemini-4-neon`)
- **Scope:** Complete Phase 0 package for *Ten Thousand Daos* Systems **`#50` (Observer Mode & God Mode)** and **`#51` (All-Agent Tiered NPC Agency & Emergent Arcs)** — primary GDDs, `ADR-0017` (`Proposed`), amended `ADR-0007` / `ADR-0011` / `ADR-0014`, `architecture.md`, `observer-and-chronicle.md` + 8 synced UX specs, Master Implementation Plan, `entities.yaml`, `systems-index.md`, and 8 amended upstream GDDs — verified directly against live `src/`, `assets/data/`, `tests/`, `design/art/art-bible.md`, and pinned Godot 4.7.1 (`docs/engine-reference/godot/VERSION.md`, `modules/ui.md`, `native/godot-cpp/gdextension/extension_api-4-7.json`).
- **Isolation Confirmed:** Zero reads or searches in `design/gdd/reviews/`, `production/session-state/`, or git history.

---

## 1. Executive Verdict & Summary Table

### Executive Verdict: **`CONDITIONAL`**

The Phase 0 package is remarkably mature, tightly cross-referenced, and mathematically sound. **Zero P0 blockers** were found across determinism, `MoneyLedger` conservation, `SAVE_VERSION = 3` backward compatibility, `T-2` auction mirror timing, `S8.3` tiered agency math, Art Bible palette/focus-ring compliance, or Godot 4.7.1 engine APIs.

Acceptance of `ADR-0017` and Phase 1 kickoff are **conditional on resolving 3 concrete P1 spec-to-code implementation gaps** uncovered directly in the live GDScript codebase (each quick to patch cleanly in the docs/plan before Story 1.0 begins):
1. **`P1-1`**: `GameQuery.known_places()` (`L193–245`) and `GameQuery._place_view()` (`L7857–7887`) are omitted from the `qi_mult_divine` DTO projection list, `PlaceLandPlate` (`L676`) conflates `density_base` with `density`, and `MapView` (`L4597`) reads `rec["qi"]["density"]`.
2. **`P1-2`**: `GameMenu.mode_badge()` (`L798–817`) and `_add_mode_badge()` (`L1785–1814`) — plus `MapSaveCoordinator.build_save_request()` / `execute_save_job()` — are omitted from the save-row spec targets, causing Observer/Sandbox save rows (and screen-reader labels) to misrender as active mortal `[One Life]` / `[Continue]` badges.
3. **`P1-3`**: `SeasonBatch` (`L512, 551, 590`) hardcodes `n_threads = 0 if threaded else 1` into `FightBackend.run_*_batch()`, with no `batch_threads` plumbing specified to realize the mandated `max(1, OS.get_processor_count() - 2)` Observer worker cap.

| Severity | Count |
|---|---:|
| **P0 (Critical / Blocker)** | **0** |
| **P1 (Major / Must Fix Before Implementation)** | **3** |
| **P2 (Moderate / High-ROI Polish)** | **5** |
| **P3 (Minor / Recommendation)** | **2** |
| **Total** | **10** |

---

## 2. Detailed Findings

### P0 — Critical / Blocker
*None (0 findings).*

---

### P1 — Major / Must Fix Before Implementation

#### `P1-1`: `GameQuery.known_places()` and `_place_view()` omitted from `qi_mult_divine` DTO projection list; `PlaceLandPlate` overwrites `density_base` and `MapView` reads `rec["qi"]["density"]`
- **Affected Package Files & Lines:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:172`
  - `design/gdd/observer-god-mode.md:143, 432`
  - `production/plans/living-world-observer-god-mode.md:243, 258, 435`
- **Live-Code Evidence:**
  - `src/gameplay/session/game_query.gd:193–245` (`known_places()`): copies each world place with `var v: Dictionary = p.duplicate(true)` (`L230`) without projecting `density_base`, `density` (`LandQi.effective_base_density(p)`), or `qi_mult_divine`. Yet `game_query.gd:11755–11761` (`for raw_p in known_places(s): var qi_v = float(pd.get("density", ...))`), `src/ui/map/alive_layer.gd:2592–2606`, and `src/ui/map/map_view.gd:3353–3362` all consume DTOs produced by `known_places()`.
  - `src/gameplay/session/game_query.gd:7857–7887` (`_place_view()`, backing `GameQuery.place()` and `GameQuery.here()`): likewise returns `var v: Dictionary = p.duplicate(true)` (`L7858`) without projecting `density_base` / `density` / `qi_mult_divine`. *(Note also `L7865–7866`: `LandQi.land_match_total(s.player, ...)` and `str(s.player.location_id)` lack a `s.player != null` guard even though `L7876` in the same function guards `s.player != null`.)*
  - `ADR-0017:172` and the Master Plan (`L258, 435`) enumerate `game_query.gd:744,832,927,1836,4066,11761` as the `GameQuery` migration lines, omitting both `known_places()` (`L230`) and `_place_view()` (`L7858`).
  - `src/ui/windows/place_land_plate.gd:674–677`:
    ```gdscript
    if place.has("density"):
        norm["has_density"] = true
        norm["density_base"] = float(place.get("density", 1.0))
        norm["density_eff"] = float(norm["density_base"])
    ```
    Even if `GameQuery` projects both `density_base` (natural base) and `density` (blessed effective base), `PlaceLandPlate` unconditionally overwrites `norm["density_base"]` with `place["density"]` whenever `density_breakdown` is absent.
  - `src/ui/map/map_view.gd:4596–4599` (place hover tooltip): reads `float((rec.get("qi") as Dictionary).get("density", 0.0))` rather than `rec.get("density", ...)`, and is omitted from the UI consumer list (`map_screen.gd:4503`, `place_land_plate.gd:676`, `alive_layer.gd:2594–2605`, `map_view.gd:3357,3361`).
- **Concrete Impact:** Migrating only the listed `game_query.gd` lines leaves map lenses (`game_query.gd:11761`), map essence rendering (`alive_layer.gd`, `map_view.gd:3357`), place panels (`map_screen.gd:4503`), and hover tooltips (`map_view.gd:4597`) displaying unblessed natural density after `divine_bless_qi`, while `place_land_plate.gd:676` mislabels blessed `density` as natural `density_base` — violating the `ADR-0006` UI DTO boundary in `AC-OG-13`.
- **Recommended Fix:**
  1. Add `game_query.gd:230` (`known_places`) and `game_query.gd:7858` (`_place_view`, plus `L7865–7866` null-player guard) to the `ADR-0017` §2.3 / Story 2.0 `GameQuery` DTO projection list, projecting `v["density_base"] = float(p.get("density", 1.0))`, `v["density"] = LandQi.effective_base_density(p)`, and optional `v["qi_mult_divine"]`.
  2. Update `src/ui/windows/place_land_plate.gd:676` to set `norm["density_base"] = float(place.get("density_base", place.get("density", 1.0)))` and `norm["density_eff"] = float(place.get("density", norm["density_base"]))`.
  3. Add `src/ui/map/map_view.gd:4597` to the UI DTO consumer checklist so place hover tooltips read `float(rec.get("density", (rec.get("qi") as Dictionary).get("density", 0.0)))`.

---

#### `P1-2`: `GameMenu.mode_badge()` and `_add_mode_badge()` omitted from Observer/Sandbox save-row specs, misrendering Observer & Sandbox slots as mortal `[One Life]` / `[Continue]` badges
- **Affected Package Files & Lines:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:106`
  - `design/ux/game-menu.md:149–150, 223, 231`
  - `production/plans/living-world-observer-god-mode.md:440` (`AC-OG-18`, Stories 1.0 & 1.4)
- **Live-Code Evidence:**
  - `src/ui/windows/game_menu.gd:798–817` (`mode_badge(s, loc_override)`): branches only on `STATUS_ENDED` (`L812`) and `STATUS_SUCCESSION` (`L814`), falling through at `L816` to `ui.menu.mode_badge.active` (`[One Life]` / `[Continue]`) for `playthrough_status == "observer"` and ignoring `sandbox_mode: bool`.
  - `src/ui/windows/game_menu.gd:1785–1814` (`_add_mode_badge()`): chooses badge color and tooltip strictly on `mode == MODE_CONTINUE` vs `MODE_ONE_LIFE`.
  - `src/ui/windows/game_menu.gd:1870–1873` (`_row_a11y_name()`): constructs the AccessKit screen-reader label directly from `mode_badge(s, _loc())`.
  - Meanwhile, `ADR-0017:106`, `game-menu.md:223`, and `living-world-observer-god-mode.md:440` name only `GameMenu.format_save_row_realm()` / `_save_realm_index()` (`game_menu.gd:1750, 1825`) and `MapSaveCoordinator.build_save_rows()` (`map_save_coordinator.gd:54`), without naming `GameMenu.mode_badge()` / `_add_mode_badge()`, or `MapSaveCoordinator.build_save_request()` (`L308–319`) and `execute_save_job()` (`L350–368`) where the 19-field sidecar (`seed`, `sandbox_mode`, and observer `realm_index: -1, stage: -1`) is actually constructed.
- **Concrete Impact:** Observer and Sandbox save rows will display contradictory mortal `[One Life]` / `[Continue]` text badges (and read mortal tooltips/a11y names to screen readers) alongside the new `Observer` / `Sandbox` painted icons, violating `AC-OG-18`, `AC-SL-03b`, and accessibility parity.
- **Recommended Fix:** Explicitly add `GameMenu.mode_badge()` (`L798–817`), `GameMenu._add_mode_badge()` (`L1785–1814`), `MapSaveCoordinator.build_save_request()` (`L308–319`), and `MapSaveCoordinator.execute_save_job()` (`L350–368`) to `ADR-0017` §1.3 item 2, `design/ux/game-menu.md`, and Story 1.0 / 1.4, locking the exact localized badge + tooltip + AccessKit strings for `playthrough_status == "observer"` (`Observer` / `Observer · Sandbox`) and `playthrough_status == "active" + sandbox_mode == true` (`<Mode> · Sandbox`).

---

#### `P1-3`: `SeasonBatch` hardcodes `n_threads = 0` into `FightBackend.run_*_batch()` — missing `batch_threads` plumbing for the mandated Observer `cores - 2` thread cap
- **Affected Package Files & Lines:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:209`
  - `design/gdd/observer-god-mode.md` (Formula C / Operational Thread Cap)
  - `design/gdd/power-rankings.md` (Rule 13 / Formula J)
  - `production/plans/living-world-observer-god-mode.md` (Story 1.3 & `AC-OG-25`)
- **Live-Code Evidence:**
  - `assets/data/combat_rating_workers.json` ships `"rating_workers": 0` (in-process native C++17 `std::thread` batching).
  - `src/gameplay/combat/fight/native/fight_backend.gd:283–454`: `run_pairs_batch`, `run_panels_batch`, and `run_mirrors_batch` all accept `threads: int = 0` (where `0` lets C++ spawn threads up to full hardware concurrency).
  - `src/gameplay/combat/ranking/season_batch.gd:512, 551, 590`: all three native batch dispatchers (`_run_panels_native`, `_run_pairs_native`, `_run_mirrors_native`) hardcode:
    ```gdscript
    var n_threads: int = 0 if threaded else 1
    ```
  - `SeasonBatch` has no `batch_threads` field, and `RatingService.plan_season()` (`rating_service.gd:785–955`) passes no thread-cap argument into `SeasonBatch`.
- **Concrete Impact:** Without plumbing a `batch_threads: int = 0` cap from `RatingService` into `SeasonBatch` (`L512, 551, 590`), the mandated `max(1, OS.get_processor_count() - 2)` Observer thread cap in `ADR-0017:209` is unimplemented at runtime — causing native `FightCore` to oversubscribe all CPU cores alongside the UI main thread and `BackgroundCall` `WorldTicker` thread during `10x` playback, directly risking `WorldTicker` p99 jitter and the `AC-OG-25` throughput gate on 4–6 core machines.
- **Recommended Fix:** Specify adding `var batch_threads: int = 0` on `SeasonBatch` (updating `season_batch.gd:512, 551, 590` to `var n_threads: int = (batch_threads if batch_threads > 0 else 0) if threaded else 1`) and populating `b.batch_threads = maxi(1, OS.get_processor_count() - 2)` inside `RatingService.plan_season()` / `plan_mirror_only_batch()` when invoked in Observer Mode (`player == null`). Add this contract to `ADR-0017` §3.3, `power-rankings.md` Formula J, and Story 1.3.

---

### P2 — Moderate / High-ROI Polish

#### `P2-1`: `StateSnapshot.of(s)` hardcodes `playthrough_status = "ended"` and `life_over = true` when `s.player == null`
- **Affected Package Files & Lines:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:109`, `production/plans/living-world-observer-god-mode.md` (Story 1.0)
- **Live-Code Evidence:** `src/gameplay/session/state_snapshot.gd:50–54`:
  ```gdscript
  if s == null or s.player == null or s.gd == null or s.db == null:
      return _build_of(true, false, 0.0, KarmicRules.STATUS_ENDED, true, ...)
  ```
  *(Note: `StateSnapshot.take(s)` at `L210–212` cleanly returns `{}` when `s.player == null`.)*
- **Concrete Impact:** Although `StateSnapshot.of()` currently has callers only in `tests/integration/beasts/session_actions_and_game_query_test.gd:827,870`, any UI window or test calling `StateSnapshot.of(s)` in detached Observer Mode will receive contradictory `playthrough_status == "ended"` and `life_over == true` instead of `"observer"` and `false`.
- **Recommended Fix:** In Story 1.0, branch `StateSnapshot.of(s)` (`state_snapshot.gd:51–54`) when `s != null and s.player == null and s.is_observer_mode()` to pass `s.playthrough_status` (`"observer"`) and `false` (`life_over`) to `_build_of(...)`.

---

#### `P2-2`: `meta/<slot>.json` sidecar `seed` field type (`int|String`) risks 64-bit JSON float64 precision loss
- **Affected Package Files & Lines:** `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:275`, `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:106`, `design/gdd/save-load.md:184`, `design/gdd/observer-god-mode.md:114`, `design/ux/game-menu.md:223`
- **Live-Code Evidence:** `src/gameplay/session/session_persistence.gd:38` writes `"seed": str(s.seed_value)` as a `String` specifically because Godot's `JSON` parser parses numbers as `float64` (losing integer precision past `2^53`; see `DataRegistry.is_json_int` at `src/core/data/data_registry.gd:17–25` and `save-load.md` `AC-SL-06b`). Meanwhile `ADR-0011:275` specifies `"seed": int|String`, and other docs omit the concrete type.
- **Concrete Impact:** Writing large 64-bit seeds as raw JSON numbers into `meta/<slot>.json` would display a rounded/corrupted seed in `GameMenu` Save/Load rows compared to the actual save file.
- **Recommended Fix:** Lock `meta/<slot>.json` `"seed"` to write `str(out.get("seed", ""))` (`String`) in `MapSaveCoordinator.execute_save_job()`, while `MapSaveCoordinator.build_save_rows()` accepts `String` (and coerces any legacy exact JSON integer via `str(int(v))`).

---

#### `P2-3`: `Codex.record_life_data()` lacks defensive sandbox/observer guard parity with `Codex.record_life()`
- **Affected Package Files & Lines:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:93`, `design/gdd/codex-karmic-carryover.md:200–201`
- **Live-Code Evidence:** `src/gameplay/meta/codex.gd:130–133`:
  ```gdscript
  func record_life_data(life_rec: Dictionary) -> Dictionary:
      var rec: Dictionary = life_rec.duplicate(true)
      store.add_life(rec)
      return rec
  ```
  Unlike `record_life()` (`codex.gd:79–126`, explicitly guarded in `ADR-0017:93`), `record_life_data()` writes unconditionally to `CodexStore.lives`. (Currently zero `src/` callers, so no live leak today.)
- **Concrete Impact:** Any future caller invoking `record_life_data()` with a sandbox or observer life record would bypass the `AC-OG-05` profile isolation guarantee.
- **Recommended Fix:** Add a defensive guard in `Codex.record_life_data()` returning `{}` without calling `store.add_life()` when `bool(life_rec.get("sandbox_mode", false)) or str(life_rec.get("mode", "")) == "observer" or str(life_rec.get("playthrough_status", "")) == "observer"`.

---

#### `P2-4`: Clarify `GameSession.sync_player()` (`L648–660`) DB-pull exception for the 4 tick-owned keys inside `Character.OWNED_OPTIONAL_KEYS`
- **Affected Package Files & Lines:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:111–114`, `production/plans/living-world-observer-god-mode.md:279, 436`
- **Live-Code Evidence:** `src/gameplay/character/character.gd:451–486` conditionally omits 14 optional keys when `is_player == true`, including `former_sect_id`, `marital_status`, `late_spouse`, `late_dao_lu` (`L479–486`). However, `src/gameplay/session/game_session.gd:648–660` intentionally pulls those exact 4 fields from `old` (`WorldDB`) back onto `player` *before* calling `player.to_dict()` so tick-written sect collapse and widowhood updates are never erased by `sync_player()`.
- **Concrete Impact:** An implementer reading *"cleared optional `Character` fields stay cleared across `sync_player()`"* alongside all 14 keys in `OWNED_OPTIONAL_KEYS` could accidentally delete `game_session.gd:648–660` (breaking widowhood/sect-collapse sync) or write a failing test attempting to clear `marital_status` via `sync_player()`.
- **Recommended Fix:** Add a one-sentence clarification in `ADR-0017` §1.3 item 7 and Story 1.0 explicitly preserving `game_session.gd:648–660`'s pre-`to_dict()` DB-pull for those 4 tick-written fields while asserting clear-stays-cleared behavior for the remaining 10 `Character`-owned optional keys (`gp_access_toggles`, `dao_do_masteries`, `bonus_mastery_points`, `canonical_dao`, `dao_facet`, `scripted_dao`, `avatar_way_id`, `prep_choice_presets`, `stored_jade_art`, `si_chosen_tag`).

---

#### `P2-5`: Explicit signature & early-cutoff split for `WorldTickerPruning.prune_old_events()` (`npc_agency_keep_years = 10`)
- **Affected Package Files & Lines:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:301`, `design/gdd/living-world-tick.md:59`, `production/plans/living-world-observer-god-mode.md:310`
- **Live-Code Evidence:** `src/gameplay/world/world_ticker_pruning.gd:271–298` accepts a single `keep_years: int` (`50`, passed at `src/gameplay/world/world_ticker.gd:1313`) and executes `if int(ev.get("year", year)) >= cutoff_year: continue` at `L292` *before* checking `ev.get("type", "")`.
- **Concrete Impact:** Without adding an optional trailing `npc_agency_keep_years: int = 10` parameter to `prune_old_events()` and branching `L292` on `ev_type == "npc_agency"` (using `agency_cutoff_year = year - npc_agency_keep_years`), `npc_agency` events aged 10–49 years would be skipped at `L292` before ever reaching the `cast_key`/`fixed` bypass at `L328–329`.
- **Recommended Fix:** Note the trailing optional `npc_agency_keep_years: int = 10` parameter on `WorldTickerPruning.prune_old_events()` (fed from `world_ticker.gd:1309–1318`) and the `L292` per-type cutoff check in `ADR-0017` §6.3 and Story 3.0.

---

### P3 — Minor / Recommendation

#### `P3-1`: Godot 4.7.1 API probe pre-confirmation (`FoldableContainer`, `PopupMenu`, `AccessibilityServer`, `DisplayServer`)
- **Live-Code Evidence:** Verified directly against `native/godot-cpp/gdextension/extension_api-4-7.json`:
  - `FoldableContainer` ships `folded` and `title` (no `expand_mode` property).
  - `PopupMenu` ships `search_bar_enabled`, `search_bar_fuzzy_search_enabled`, and `search_bar_min_item_count`, though it performs raw string matching without `TextNorm.fold()` Vietnamese diacritic folding — confirming Story 2.3's preference for `PopupPanel + LineEdit + TextNorm.fold()` for VI/EN search parity.
  - `Control.mouse_behavior_recursive`, `DisplayServer.accessibility_should_reduce_animation()`, and `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF`, `LIVE_POLITE`, `LIVE_ASSERTIVE`) all exist verbatim.
- **Recommendation:** Record this confirmation in Story 2.3's pre-implementation API probe checklist so the team skips guessing on `PopupMenu.search_bar_enabled` and goes straight to `PopupPanel + LineEdit + TextNorm.fold()`.

---

#### `P3-2`: Add an explicit `Menu ("observer")` row to `design/ux/game-menu.md`'s States & Variants table
- **Affected Package Files & Lines:** `design/ux/game-menu.md:177–194`
- **Observation:** `game-menu.md` thoroughly specifies Observer Mode save naming (`L148`), 19-field sidecar metadata (`L223, 231`), and row badges (`L149–150`), but the States & Variants table (`L177–181`) lists only `Menu ("active")` and `Menu ("ended")`.
- **Recommendation:** Add a 1-line `Menu ("observer")` row confirming `[Save game]` and `[Save and quit]` remain enabled in detached Observer states (`OBSERVER_READONLY`, `POST_DEATH_OBSERVER`, `OBSERVER_GOD`), while `[New Game]` appears only in `"ended"` mode.

---

## 3. Verification Summary — Major Invariants Confirmed Clean

All major architectural, simulation, persistence, economic, and UX invariants below were verified directly against live code, data, Art Bible, and Godot 4.7.1 APIs and confirmed **clean**:

1. **Money Conservation (`MoneyLedger`, `src/gameplay/economy/money_ledger.gd:56–93, 261–310, 396–496`):**
   - Exact equation `gap = (now - season_start_m) - (minted - burned - player_net)` verified at `L477–489`.
   - Consignment deposit (`market_auctions_clearing.gd:411–412`) deducts `listing_fee` strictly player-side (`0` `MoneyLedger` call), so refunding `reserved_listing_fee` onto `s.player.linh_thach` via `cleanup_for_detach()` *before* `_mark_prior_player(s, prev_id, false, true)` + `MoneyLedger.transfer(PLAYER, "npc:" + prev_id, ...)` preserves exact `gap_w == 0.0`.
   - `WorldDB._note_person()` (`world_db.gd:1696–1698`) confirmed to clear `_purse_dirty[sl] = 0` on `put()` without flushing `_purse_buf[sl]`, validating `ADR-0017`'s mandatory pre-write `s.db.sync_purse(pid)` / `sync_age(pid)` contract.
   - `WorldDB._note_person()` (`L1728–1731`) confirmed to update/clear `_player_id` on `put("people", rec)` when `is_player` flips, matching `money_in_world()`'s exclusion of `is_player` (`money_ledger.gd:424, 444`).
   - Parameterizing `SessionSuccession._promote_heir_purse()` (`session_succession.gd:1132–1153`) with trailing defaults `cause_transfer = "succession", cause_round = "succession_rounding"` is 100% backward-compatible with heir succession and cleanly handles `< 1.0` fractional dust before flipping `rec["is_player"] = true`.
2. **Detached `GameSession`, Persistence & `SAVE_VERSION = 3` (`session_persistence.gd`, `game_session.gd`, `session_succession.gd`):**
   - Every single one of the 13 `s.player.*` dereferences in `session_persistence.gd` (`L43, 501–503, 517, 548–555, 578, 600, 606`) plus `L122, 176, 248, 316–369, 409, 485–486, 583–588, 594–598` is accounted for in `ADR-0017` §1.3 item 1.
   - `DataRegistry.is_json_int(-1)` (`data_registry.gd:17–25`) accepts negative integers (`-1` for detached Observer `realm_index` / `stage`).
   - `SessionSuccession.end_life()` (`L170–405`), `end_playthrough()` (`L999–1016`), `_settle_held_estate_standard()` (`L1227–1246`), `_mark_prior_player()` (`L670–686`), `succeed_heir()` (`L691–840`), and `advance_world_only()` (`L1788–1803`) match every line reference and lifecycle contract in `ADR-0017` & `#50`.
   - `Character.OWNED_OPTIONAL_KEYS` matches all 14 conditional keys at `src/gameplay/character/character.gd:451–486` verbatim.
3. **2-Slot Rating Pipeline (`X -> X + 2`) & `T-2` Auction Mirrors (`rating_service.gd`, `season_batch.gd`, `market_auctions_clearing.gd`):**
   - `SeasonBatch.results_to_dict()` / `validate_results()` / `from_results()` (`season_batch.gd:204–365`) already serialize, validate, and restore `mirrors` (`m` wave) cleanly, so mirror-only batches survive save/reload mid-stride!
   - `MarketAuctions.tick_world_season` (`market_auctions_clearing.gd:254`) resolves opening auctions immediately when `player_id == ""` *after* `_roll_ratings()` applies the `T-2` batch (`X -> X + 2`), and `MarketAuctions.auto_resolve_open_auctions` (`market_auctions.gd:474`, `market_auctions_clearing.gd:264`) matches the exact 7-argument signature `(gd, db, money, player, s_abs, _game_seed, builds)` cited in `ADR-0017` / `#50` / `time-and-turn.md`.
   - `RatingService.plan_season()` (`L819–823, 954`) already null-guards `player`, and `RatingService.apply_batch()` (`L959–992`) confirms why guarding `snapshot_prev()` (`L960`) on `not b.panels.is_empty() or not b.pairs.is_empty()` is exact and sufficient.
4. **`Codex` / `Achievements` / `KarmicRules` Isolation:**
   - All 4 direct `Codex.can_write` call sites (`codex.gd:62, 73`, `refinery.gd:1812`, `talismans.gd:1631`) and all forwarding sites (`codex.gd:163–164`, `game_session.gd:4304–4306, 13154`, `beast_keeper.gd:671`, `insect_colony_keeper.gd:449`) verified exhaustively via repo-wide grep.
   - `KarmicRules.karma_earned()` (`karmic_rules.gd:31–60`), `fresh_achievement_karma()` (`L75–173`), `Achievements.check()` (`achievements.gd:89–112`), and `session_succession.gd:340, 346, 356, 367, 381` all match verbatim.
5. **World Scale, `WorldTicker` Order, `LandQi` Callers & Canonical 13-Key Auto-Pause Catalog:**
   - `WorldDB.TABLES` has 22 tables (`world_db.gd:14–36`), `world_continent.json` has `1,494` places (`654` on-network, `840` off-network), `670` routes (`48` trunk, `192` road, `394` track, `36` sea lanes `"lane"`), `world_history.json` has `1,011` events, `50` active + `11` fallen sects, `34` legendary items, `2,014` people, `cast_life_events.json` has `246` featured cast and `154` scenarios, and `map_works.json` has `settled_density_cap = 1.8` — every single number in `#50`, `#51`, `ADR-0017`, `ADR-0014`, and `entities.yaml` matches live data 1:1.
   - `WorldTicker.tick()` step order (`S8 → S8_natal_sync → S8b_ties → S9 → S10 → S11`, `world_ticker.gd:1199–1325`) matches `ADR-0017` and `living-world-tick.md` verbatim.
   - All 11 live `LandQi.stacked_density()` call sites (`terminal_views.gd:1332`, `cultivation_rules.gd:37`, `game_query.gd:864, 944, 4066`, `game_session.gd:3757, 7986, 8010`, `great_projects_sim.gd:1000`, `talent_place.gd:89`, `world_ticker.gd:231`) and all 3 remote-place `CultivationRules.rate_per_season()` callers (`game_session.gd:2420`, `advisor.gd:2000`, `game_query.gd:743–744`) verified exact.
   - All 13 Auto-Pause trigger catalog shipped event `type` strings and line numbers across `world_ticker*.gd`, `sect_politics.gd`, `sect_members.gd`, `evergreen_world_cycles.gd`, `cast_life_engine.gd`, `scripted_world_events.gd`, `ties.gd`, `quest_service.gd`, and `event_resolver.gd` verified 100% accurate.
   - `EvergreenWorldCycles.tick_season()` (`evergreen_world_cycles.gd:280`), `SectPolitics.set_diplomatic_state` / `open_scripted_war` / `close_scripted_war` (`sect_politics.gd:1524–1710`), `Ties.DAO_LU_MIN_AGE` / `DAO_LU_VOW_BLOCKS` / `DAO_LU_CELIBATE_ELDER_RANKS` / `set_master` (`ties.gd:28–38, 596`), `SectMembers` rank table (`sect_members.gd:24–35`), `ContinentData.trip_seasons()` (`continent_data.gd:104`), and `RngUtils.stable_hash()` (`rng_utils.gd:108`, 32-bit FNV-1a) all verified exact.
6. **Art Bible, Keybindings, Layout Geometry & Test Harness Compliance:**
   - All 13 hex palette tokens in `design/ux/observer-and-chronicle.md` (`#1E2227`, `#2A1A12`, `#2B2118`, `#40291B`, `#5E4316`, `#6E4600`, `#84191B`, `#C9A25A`, `#D8C7A0`, `#E0A040`, `#E3D4AE`, `#E88A78`, `#E8D9B5`) are verbatim Art Bible tokens; unified focus ring (`bone` outer / `ink` inner, `art-bible.md:575`) matches across all UX specs.
   - Keybindings (`O`, `L`, `G`, `.`, `]`, `Shift+]`, `1..4`, `Space`, modifier-guarded to protect `Ctrl+L` at `map_screen.gd:11248`) have **zero collisions** with shipped `ui_windows.json` (`C,I,R,S,V,J,K,N,P,D,A,X`) or `map_screen.gd:7595–7599` (`F,B,E,M,T`).
   - Layout coordinates (`ui_hud.json`, `ui_windows.json`, `map_screen.gd:1417–1418, 1782–1785, 2704–2726, 7476–7488, 8513, 8919–8992, 9074, 14557, 14567`) and `TooltipLayer._hit()` / `_input()` (`tooltip_layer.gd:360, 429–432`) and `ui_frontend_rule_test.gd:77` (`func ` allowlist check) all verified verbatim.
   - All 43 acceptance criteria (`AC-OG-01..26`, `AC-NA-01..17`) and 46 `2026-12-14` `entities.yaml` entries align across primary GDDs, ADRs, UX specs, upstream GDDs, and the Master Plan.
