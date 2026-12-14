# Phase 0 Gate 0.5 Independent Blind Audit — Systems #50 & #51

> **Audit Date:** 2026-12-14
> **Scope:** Complete Phase 0 package for **Ten Thousand Daos** Systems **`#50` (Observer Mode & God Mode)** and **`#51` (All-Agent Tiered NPC Agency & Emergent Arcs)** — primary GDDs, `ADR-0017` (`Proposed`) + `ADR-0007` / `ADR-0011` / `ADR-0014` amendments + `architecture.md`, `design/ux/observer-and-chronicle.md` + 8 synced UX specs, Master Implementation Plan (`production/plans/living-world-observer-god-mode.md`), `design/registry/entities.yaml`, `design/gdd/systems-index.md`, and 8 substantively amended upstream GDDs — independently verified against the live codebase (`src/`, `assets/data/`, `tests/`), Art Bible (`design/art/art-bible.md`), and pinned Godot 4.7.1 engine reference (`docs/engine-reference/godot/VERSION.md`, `docs/engine-reference/godot/modules/ui.md`).
> **Isolation Compliance:** Cold-eyes independent review; zero inspection of `design/gdd/reviews/`, `production/session-state/`, or git history.

---

## 1. Executive Verdict & Summary

**Executive Verdict:** **`READY FOR ADR-0017 ACCEPTANCE`**

Every public API contract, live `WorldDB` / `GameSession` / `SessionSuccession` / `SessionPersistence` / `MoneyLedger` / `RatingService` / `MarketAuctions` / `Talismans` / `LandQi` / `WorldTicker` / `MapScreen` / `GameMenu` invariant, Godot 4.7.1 UI/AccessKit/packed-array primitive, Art Bible §4/§7.12/§7.17 rule, `1280×720` pixel budget, `SAVE_VERSION = 3` compatibility rule, `43/43` AC mapping (`AC-OG-01..26`, `AC-NA-01..17`), and `752`-entry `entities.yaml` registry check passed live-code verification with **`0` P0 blockers** and **`0` P1 major defects**.

The 7 findings below consist strictly of **4 high-ROI P2 implementation/plumbing & cross-doc sync polish items** and **3 minor P3 naming/documentation nits** — none of which block accepting `ADR-0017` or starting Phase 1 Story 1.0.

| Severity | Count | Status |
|---|---:|---|
| **P0 (Critical / Blocker)** | **0** | Clear |
| **P1 (Major / Must Fix Before Acceptance)** | **0** | Clear |
| **P2 (Moderate / High-ROI Implementation Note or Polish)** | **4** | Track in Stories 2.0 / 3.0 & housekeeping sync |
| **P3 (Minor / Recommendation)** | **3** | Optional polish |
| **Total** | **7** | **`READY FOR ADR-0017 ACCEPTANCE`** |

---

## 2. Detailed Findings

### P0 — Critical / Blocker
*None.*

### P1 — Major / Must Fix Before ADR-0017 Acceptance
*None.*

---

### P2 — Moderate / High-ROI Implementation Notes & Polish

#### `P2-1` — `LandQi.stacked_density(..., qi_mult_divine: float = 1.0)` Sentinel Conflation on Pre-Commit `[Reset to 1.0×]` Previews
- **Files & Lines:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:172, 449`
  - `design/gdd/observer-god-mode.md:332`
  - `production/plans/living-world-observer-god-mode.md:84, 258, 435`
- **Live-Code & Data Evidence:**
  - `assets/data/map_works.json:199-206` defines `settled_density_cap = 1.8` across `settled_cap_kinds = ["village", "town", "sect_hall", "market", "city"]`.
  - Live `assets/data/world_continent.json` contains **451** places matching `settled_cap_kinds`, of which **2** already have natural `density > 1.8` (up to `2.224`), and `src/gameplay/world/map_change.gd:243-245` allows `MapChange.scar()` to push any place's `density` up to `2.4`.
  - The spec defines `LandQi.stacked_density(..., qi_mult_divine: float = 1.0)` with a fallback to `db.peek_record("places", place_id).get("qi_mult_divine", 1.0)` whenever **`qi_mult_divine == 1.0 and db != null and place_id != ""`**.
- **Concrete Impact:**
  - Post-commit `[Reset to 1.0×]` works correctly because it erases `qi_mult_divine` from `db` before recalculation. However, if the God-Mode Drawer's **Before/After preview** evaluates `LandQi.stacked_density(..., base_d, ..., db, place_id, 1.0)` *before* committing `[Reset to 1.0×]` on a currently blessed (`qi_mult_divine = 5.0` in `db`) settlement whose natural `base_d > 1.8` (either of the 2 shipped settlements or any positively scarred settlement), passing `1.0` triggers the `== 1.0` DB fallback and reads the live `5.0`, reporting `cap = maxf(1.8, base_d)` instead of the restored `1.8` cap.
- **Recommended Fix:**
  - In Story 2.0, give `LandQi.stacked_density()` (and `CultivationRules.rate_per_season()`) a negative sentinel default **`qi_mult_divine: float = -1.0`** (`if qi_mult_divine < 0.0: qi_mult_divine = LandQi.divine_mult(db.peek_record("places", place_id)) if (db != null and place_id != "") else 1.0`). That way, omitted arguments still auto-resolve from `db`, while an explicit `1.0` preview argument never falls back to the stored `db` multiplier.

---

#### `P2-2` — `WorldTickerPruning.prune_old_events()` (`L317, L330–331`) Shared Exemption Path Can Mask 10-Year `type == "npc_agency"` Pruning Post-Detach
- **Files & Lines:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:274, 494`
  - `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:427`
  - `design/gdd/living-world-tick.md:59`
  - `design/gdd/npc-agency-and-arcs.md:187`
  - `production/plans/living-world-observer-god-mode.md:310, 467, 493`
- **Live-Code Evidence:**
  - In `src/gameplay/world/world_ticker_pruning.gd:302-337`, before reaching `L328-329` (`cast_key` / `fixed`), `prune_old_events()` unconditionally exempts any event whose `people` array matches `L317` (`protected_entities.has(spid)`) or `L330-331` (`met_player`, `attitude != 0`).
  - `_collect_protected_entities()` (`world_ticker_pruning.gd:432-492`) populates `protected_entities` with `tick_met_set` (`L438-439`), **the entire `met_list` of every `prior_player`** (`L463-466`), and **every entity holding any `event_flags` scope** (`L486-491`).
- **Concrete Impact:**
  - The governing spec contract states that routine `type == "npc_agency"` events older than `npc_agency_keep_years = 10` should exempt **only** events referenced by `_collect_tie_cause_events(db)`, active `w_npc_arcs`, or `observer_watched` / `prior_player` / `divine: true` records. If Story 3.0 implements this merely by skipping `L328-329` inside the shared mortal-event loop, any NPC who appeared in a detached former player's `met_list` (potentially hundreds of NPCs) or carries `attitude != 0` / `event_flags` would still hit `L317` or `L330-331` and retain routine `npc_agency` events indefinitely.
- **Recommended Fix:**
  - In Story 3.0 (`world_ticker_pruning.gd:306-337`), branch explicitly on `str(ev.get("type", "")) == "npc_agency"` with its own tight exemption check (`protected_events.has(eid)`, active `w_npc_arcs` reference, `_is_truthy(data.get("divine", false))`, or participant record carrying `is_player` / `prior_player` / `observer_watched`) rather than inheriting `L317` (`protected_entities`) and `L330-331` (`met_player` / `attitude != 0`).

---

#### `P2-3` — `MapScreen` → `PlaceLandPlate` Payload Forwarding (`map_screen.gd:4473–4503`) & Detached Observer `density_breakdown` (`game_query.gd:928`)
- **Files & Lines:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:451`
  - `production/plans/living-world-observer-god-mode.md:84, 243, 258, 435`
- **Live-Code Evidence:**
  - `src/ui/greybox/map_screen.gd:4473-4503` assembles a fresh `payload: Dictionary` for `PlaceLandPlate` from `land_d` (`GameQuery.place_land_details()`) and `rec` (`_place_view()`), copying `payload["density"]` at `L4503` without forwarding `"density_base"` or `"qi_mult_divine"`.
  - Meanwhile, `src/gameplay/session/game_query.gd:927-956` builds `density_breakdown = {"base": p_dens, "total": p_dens, "lines": [], "cap": INF, "cap_lift": 0.0}` at `L928` and runs `LandQi.stacked_density()` **only** inside `if s.player != null:` (`L932`).
- **Concrete Impact:**
  - In detached Observer Mode (`s.player == null`) on a divinely blessed place (`qi_mult_divine != 1.0`), if `map_screen.gd:4502-4503` omits `"density_base"` and `"qi_mult_divine"` from `payload`, `PlaceLandPlate` (`place_land_plate.gd:676-685`) can only recover natural `density_base` from `density_breakdown["base"]` and blessed `density_eff` from `density_breakdown["total"]`.
- **Recommended Fix:**
  - In Story 2.0: (1) inside `GameQuery.place_land_details()` (`game_query.gd:928`), initialize `density_breakdown` before `if s.player != null:` with `"base": density_base`, `"total": p_dens`, and the explicit divine-multiplier line in `"lines"` whenever `qi_mult_divine != 1.0`, and (2) forward `payload["density_base"]` and `payload["qi_mult_divine"]` from `land_d` / `rec` in `map_screen.gd:4502-4503`.

---

#### `P2-4` — Secondary Detach Summaries in `ADR-0014:425` and `regional-economy-trade.md:615` Omit Pre-Detach Phù Bảo `sealing_job` Cancellation (`reserved_ink`)
- **Files & Lines:**
  - `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:425`
  - `design/gdd/regional-economy-trade.md:615`
  - *(Authoritative specs that DO include it: `design/gdd/observer-god-mode.md` Rules 2 & 8 / `AC-OG-03` / `AC-OG-14`, `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md`, `production/plans/living-world-observer-god-mode.md` Stories 1.1, 2.2, `R4`.)*
- **Live-Code Evidence:**
  - `src/gameplay/crafting/talismans.gd:2206-2245` (`begin_sealing` / `cancel_sealing`) deducts `ink_pb` from live `c.linh_thach` into `c.sealing_job["reserved_ink"]` with `ΔM == 0` and restores it on cancellation (`session_succession.gd:195`, `session_multi_runner.gd:2590-2651`).
- **Concrete Impact:**
  - Not a contradiction (neither `ADR-0014:425` nor `regional-economy-trade.md:615` forbids `sealing_job` cancellation, and `ADR-0017` / `#50` / Master Plan explicitly require it before `sync_player()` and Step 3's `"detach"` `MoneyLedger.transfer()`), but adding a one-clause cross-reference keeps the two secondary Detach money-flow summaries 100% aligned with `ADR-0017`.
- **Recommended Fix:**
  - During the Gate 0.5 / housekeeping doc sync, add a concise clause before `(a) reconcile_player_refunds` in `ADR-0014:425` and `regional-economy-trade.md:615` noting Pre-Detach Phù Bảo `sealing_job` cancellation (`reserved_ink` restored to live `s.player.linh_thach`, `ΔM == 0`, per `ADR-0017` & `#50` `AC-OG-03`/`14`).

---

### P3 — Minor / Recommendations

#### `P3-1` — Function Name Overlap Between Shipped `WorldTicker.duel_is_underdog` and `#51` Formula I `duel_is_underdog`
- **Files & Lines:** `design/gdd/npc-agency-and-arcs.md` (Formula I) vs. `src/gameplay/world/world_ticker.gd:1018, 1331`.
- **Evidence:** Live `WorldTicker.duel_is_underdog(winner, loser)` checks `rating_a < rating_b` (`< 0.50` win probability, granting `"humbled"`/`"renowned"` traits), whereas `#51` Formula I defines `duel_is_underdog = (winner_pre_chance < upset_chance_threshold)` (`0.35`) for Tier-2 → Tier-1 agency promotion.
- **Recommended Fix:** Name the Story 3.1 implementation helper `NpcAgencyEngine.is_upset_promotion(winner_pre_chance, cfg)` so developers never conflate the `0.50` trait rule with the `0.35` tier-promotion rule.

#### `P3-2` — `design/ux/person.md` `C5` Layout Zones (`L168`) & Focus Order (`L425`) Omission
- **Files & Lines:** `design/ux/person.md:168, 425` vs. `design/ux/person.md:197` and `design/ux/character-sheet.md:197, 230`.
- **Evidence:** `person.md:197` (`Component Inventory`) documents the contextual Observer/Sandbox C5 buttons (`[★ Watch / Unwatch]`, `[✦ Intervene]`, `[⚡ Possess]`) accurately, whereas `person.md:168` (`Layout Zones`) and `person.md:425` (`Numbered Focus Order`) list only the 4 mortal C5 buttons.
- **Recommended Fix:** Mirror the contextual Observer/Sandbox C5 group note into `person.md:168` and `person.md:425` in the next UX housekeeping pass.

#### `P3-3` — Precision Note on Remote vs. Local `CultivationRules.rate_per_season` Callers & `place_lines()`
- **Files & Lines:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:172, 449`, `design/gdd/observer-god-mode.md:332`, `production/plans/living-world-observer-god-mode.md:84, 243, 258, 435`.
- **Live-Code Evidence:** Among the three cited callers, `src/gameplay/session/game_session.gd:2420` (`_finish_arrival`) genuinely queries a remote place `dest`, whereas `src/gameplay/session/advisor.gd:1997-2001` (`progress(s)`) and `src/gameplay/session/game_query.gd:742-745` (`breakdown`) query `c.location_id` (local). Passing `place_id_override` + `qi_mult_divine` from all three is harmless and defensively uniform. Also note `GameQuery.place_lines()` (`src/gameplay/session/game_query.gd:832, 842, 864`) during the Story 1.0/2.0 `game_query.gd` migration (already covered by Story 2.0's repo-wide density grep/lint gate).
- **Recommended Fix:** No blocker; keep uniform forwarding across all three callers and ensure `game_query.gd:832, 842, 864` is updated alongside `place_land_details()`.

---

## 3. Verification Summary — Major Invariants Confirmed Clean Against Live Code

1. **Live `WorldDB`, `Character`, & `SessionPersistence` Contracts (`SAVE_VERSION = 3`):**
   - Verified exactly **22** shipped `WorldDB.TABLES` (`src/gameplay/world/world_db.gd:12-35`, including `"auctions": "c"` and `"great_projects": "x"`), with zero new tables required.
   - Verified `WorldDB._note_person()` (`world_db.gd:1696-1698`) clears `_purse_dirty[sl] = 0` without flushing `_purse_buf[sl]`, confirming the necessity and correctness of the `s.db.sync_purse(pid)` pre-write rule in `GodModeOps`.
   - Verified `Character.to_dict()` (`src/gameplay/character/character.gd:451-486`) omits exactly the **14** enumerated optional keys when `is_player == true` (`10` `Character`-owned + `4` tick-written keys pulled at `game_session.gd:648-660`), plus `old["created_by"]` preservation at `game_session.gd:664`.
   - Verified `SessionPersistence.load_dict()` (`src/gameplay/session/session_persistence.gd:43, 409, 485-486, 500-503, 548-578, 583-588, 594-611`) — including confirming `_reset_utility_talisman_toggles()` (`game_session.gd:4749`) and `_check_achievements()` (`game_session.gd:13339`) are already null-player-safe.
   - Verified `StateSnapshot.of(s)` (`src/gameplay/session/state_snapshot.gd:50-54`) requires and specifies the detached-Observer branch cleanly.

2. **`MoneyLedger` Conservation, Succession/Possession/Detach, Auctions & Sealing Escrow:**
   - Verified `MoneyLedger.season_check()` (`src/gameplay/economy/money_ledger.gd:477-489`) and `mint`/`burn` (`L261-309`, automatically updating `player_net` on `"player"` target), and confirmed `GameSession` holds no `s.money` member (validating ephemeral `MoneyLedger.new(s.db, s.player)`).
   - Verified `SessionSuccession` (`src/gameplay/session/session_succession.gd:177, 195, 200, 261, 319, 340, 346, 356, 367, 381, 670-685, 759-816, 999-1016, 1132-1153, 1788-1802`), `MarketAuctionsClearing` (`src/gameplay/economy/market_auctions_clearing.gd:297, 471, 1077-1097, 1157-1193`), `MarketAuctionsPool` (`market_auctions_pool.gd:1492`), `Market.check_par_manuals_season` (`market.gd:1024`, null/empty-safe), and `Talismans.begin_sealing` / `cancel_sealing` (`talismans.gd:2206, 2243`).

3. **Profile-Store & Meta Isolation (`Codex`, `KarmicRules`, `Achievements`):**
   - Audited **every** `Codex.can_write`, `codex.record`, `record_life`, `record_life_data`, `add_life`, `record_blueprint`, and `codex_store` reference across all of `src/` — 100% of write paths (`codex.gd:54, 62, 73, 79-83, 130-133, 163-164`, `refinery.gd:1811-1812`, `talismans.gd:1630-1631`, `game_session.gd:4306, 13154`, `beast_keeper.gd:671`, `insect_colony_keeper.gd:449`, `session_succession.gd:340`) are explicitly mapped in `ADR-0017` and Story 1.1b / 2.2.

4. **Speed-Invariant 2-Slot Rating Pipeline (`X → X + 2`) & `T-2` Auction Mirrors:**
   - Verified `RatingService.plan_season()` (`src/gameplay/combat/ranking/rating_service.gd:785-955`), `apply_batch()` (`L959-960` unconditional `snapshot_prev()` confirming the `not b.panels.is_empty() or not b.pairs.is_empty()` guard), and `SeasonBatch` (`src/gameplay/combat/ranking/season_batch.gd:512, 551, 590` `n_threads` plumbing).
   - Verified `observer_rating_stride = 4`, `observer_season_fight_budget = 6,000` (`10x`-safe `2,000–8,000`, clamp `2,000–20,000`), `plan_mirror_only_batch()` fast path, and Observer `Rank Δ` column relabeling match cleanly across `#50`, `power-rankings.md` Formula J, `time-and-turn.md` Rule 13b, `ADR-0014`, `ADR-0017`, `rankings.md`, `entities.yaml`, and Master Plan.

5. **World Data, Travel Matrix, Agency & Event-Type Mappings:**
   - Verified live `assets/data/world_continent.json` (`1,494` places, `670` routes, `36` `"lane"` sea lanes, `654` on-network hubs, `840` off-network places, `451` `settled_cap_kinds`), `assets/data/travel_rules.json` (`v_sea = 90`, `v_road = 54`, `v_wild = 18`, `flight = 135/200/290/400`), `ContinentData.trip_seasons()` (`src/gameplay/world/continent_data.gd:104-109`), `assets/data/cast_life_events.json` (`154` scenarios, shipped `2`/`1` caps), `assets/data/world_history.json` (`2,014` people, `1,011` events, `50` active + `11` fallen sects, `34` legendary items), `Ties.DAO_LU_CELIBATE_ELDER_RANKS` (`src/gameplay/relationships/ties.gd:30-38`) + `SectMembers` (`src/gameplay/sects/sect_members.gd:24-35`) composing all 9 `SENIOR_AND_CORE_RANKS`, `EvergreenWorldCycles.tick_season()` (`evergreen_world_cycles.gd:280`), `SectPolitics._war_losses()` (`sect_politics.gd:2217`), `RngUtils.stable_hash()` (`src/core/random/rng_utils.gd:108-112`), and all live `WorldTicker` / `WorldTickerS2` / `WorldTickerDemographics` / `ScriptedWorldEvents` event types and `refs`/`text_params` payloads.
   - Verified all **11** live `LandQi.stacked_density()` call sites and ran a repo-wide grep across `src/` for all `.get("density"` / `["density"]` / `land_density` reads — every gameplay and UI consumer module is accounted for in `ADR-0017` and Story 2.0.

6. **Godot 4.7.1 API, Art Bible, Accessibility, Pixel Budgets & Cross-Doc Consistency:**
   - Verified zero banned/removed APIs (`DisplayServer.AccessibilityLiveMode`, `PackedInt16Array`, `FoldableContainer.expand_mode`, `s.money.*`, `MOUSE_BEHAVIOR_DISABLED` on Drawer root) across all 18 audited docs; `TooltipLayer._hit()` / `_input()` (`src/ui/tooltip/tooltip_layer.gd:360, 429-430`) and `ui_frontend_rule_test.gd:77` verified verbatim.
   - Verified `assets/data/ui_windows.json` (12 built buttons) + `map_screen.gd:7476-7488` (`Economy E`), `assets/data/ui_hud.json` (`top_bar_height = 56`, `edge_margin = 16`, `alert_row_gap = 6`, `cartouche_overhang = 12`, `resource_box_icon_width = 48`), `map_screen.gd:1782-1785` (`Z5` at `y = 596..704 px`), `map_screen.gd:2721-2725` (`_box_power`/`_box_renown` `48 px` icon-only fold), `map_screen.gd:9074, 11248, 11297, 14557, 14567`, `game_menu.gd:798-817, 1750-1873`, and `map_save_coordinator.gd:54, 189-214, 308-319, 350-368`.
   - Verified Art Bible §4/§7.12 double focus ring (bone `#E8D9B5` outer, ink `#2B2118` inner on both wood and parchment) and §7.17/§8.7 `~30` painted `128×128` RGBA `assets/icons/ui/` icon registry (including exact filename alignment with `game-menu.md`: `badge_observer_eye.png`, `seal_sandbox.png`, `seal_thien_dao.png`).
   - Verified `43/43` ACs (`AC-OG-01..26`, `AC-NA-01..17`), all `13/13` Auto-Pause trigger keys + `2` UI prefs (`15` sub-keys), `8/8` `save["frontend"]` keys, `19/19` `meta/<slot>.json` sidecar fields, and `bash .agents/scripts/registry.sh validate` (`752` entities, `34` TRs, `52` architecture stances, `0` duplicates, `0` errors).
