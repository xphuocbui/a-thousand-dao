# Phase 0 Gate 0.5 Independent Live-Code-Verified Blind Audit — Systems #50 & #51

> **Audit Date:** 2026-12-14  
> **Auditor:** Independent Cold-Eyes Review Sub-Agent (`gemini-4-neon`)  
> **Scope:** Complete Phase 0 design, architecture, UX, upstream GDD, entity registry, and implementation plan package for **System #50** ([observer-god-mode.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/observer-god-mode.md)) and **System #51** ([npc-agency-and-arcs.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/npc-agency-and-arcs.md)) verified directly against the live codebase (`src/`, `assets/data/`, `tests/`), Art Bible ([art-bible.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/art/art-bible.md)), and pinned Godot 4.7.1 engine reference ([VERSION.md](file:///C:/Users/xphuo/IdeaProjects/my-game/docs/engine-reference/godot/VERSION.md), [ui.md](file:///C:/Users/xphuo/IdeaProjects/my-game/docs/engine-reference/godot/modules/ui.md)).  
> **Isolation Verified:** Conducted strictly cold-eyes against live files on disk with zero inspection of prior reviews, session state, or git history.

---

## 1. Executive Verdict & Summary Table

### Verdict: **`CONDITIONAL`**

The Phase 0 package for Systems `#50` and `#51` is unusually mature and well-aligned with the live codebase: **0 P0 blockers** were found across determinism, `MoneyLedger` conservation, `SAVE_VERSION = 3` compatibility, S11 compaction/pruning hygiene, Art Bible compliance, Godot 4.7.1 API validity, and 43-AC traceability. Almost every cited line number, signature, event `type`, and data-file count matched the live repository verbatim.

However, live-code verification uncovered **3 surgical P1 contract mismatches** against shipped `src/` implementations (`LandQi.stacked_density()` lacking a `place` parameter across 5/10 call sites + remote-place `CultivationRules.rate_per_season()`, `GameSession.sync_player()` unconditionally clobbering `created_by` on Possess → Detach, and `_pass_world_only_season()` omitting world-level `market.check_par_manuals_season()`). Resolving these **3 P1s** (plus the 4 high-ROI P2s) cleanly unlocks **`ADR-0017` Acceptance** and Phase 1 implementation.

| Severity | Count | Gate Disposition |
|---|---:|---|
| **P0 (Critical / Blocker)** | **0** | Clear |
| **P1 (Major / Must Fix Before Implementation)** | **3** | Fix prior to `ADR-0017` acceptance / Phase 1 kickoff |
| **P2 (Moderate / High-ROI Polish)** | **4** | Recommended fix alongside P1s in Phase 0 closeout |
| **P3 (Minor / Recommendation)** | **2** | Optional cleanup / next doc sync |
| **Total** | **9** | **`CONDITIONAL`** |

---

## 2. Detailed Findings

### P0 — Critical / Blocker

*(None — 0 P0 findings.)*

---

### P1 — Major / Must Fix Before Implementation

#### `P1-1` — `LandQi.stacked_density()` Has No `place` Parameter and 5/10 Live Call Sites Omit `(db, place_id)`, Breaking Divine Qi Settlement-Cap Lift for NPCs, Previews, & Terminal

- **Affected Package Files:**
  - [adr-0017-observer-mode-and-sandbox-interventions.md:172](file:///C:/Users/xphuo/IdeaProjects/my-game/docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md#L172)
  - [observer-god-mode.md:187-189](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/observer-god-mode.md#L187-L189)
  - [entities.yaml:4295](file:///C:/Users/xphuo/IdeaProjects/my-game/design/registry/entities.yaml#L4295)
  - [living-world-observer-god-mode.md:242-246](file:///C:/Users/xphuo/IdeaProjects/my-game/production/plans/living-world-observer-god-mode.md#L242-L246)
- **Live-Code Evidence:**
  - `ADR-0017:172` specifies: *"when `float(place.get("qi_mult_divine", 1.0)) > 1.0`, raise `cap = maxf(cap, d4_eff)` so Divine Qi Blessings up to `5.0×` genuinely empower settled cities, markets, towns, villages, and sect halls"*.
  - Shipped [land_qi.gd:193-203](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/land_qi.gd#L193-L203) does **not** accept a `place: Dictionary` parameter; its signature is:
    ```gdscript
    static func stacked_density(
        gd: GameData, c: Character, qi: Dictionary, d4: float, density_bonus: float,
        l1u_arrays: float = 0.0, power_pct: float = 0.0, db: WorldDB = null, place_id: String = ""
    ) -> Dictionary
    ```
  - Auditing all **10 live call sites** of `LandQi.stacked_density()` across `src/` shows **5 of 10 omit `db` and `place_id` completely**:
    1. [talent_place.gd:89](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/talent_place.gd#L89): `LandQi.stacked_density(gd, null, qi_v as Dictionary, d4, 0.0)`
    2. [world_ticker.gd:231](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_ticker.gd#L231): `LandQi.stacked_density(_gd, null, qi_v as Dictionary, d4, 0.0)`
    3. [game_query.gd:864](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd#L864): `LandQi.stacked_density(s.gd, s.player, qi, p_dens, sh.total(...), ...)`
    4. [game_query.gd:4066](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd#L4066): `LandQi.stacked_density(gd, c, here_p.qi, float(here_p.get("density", 1.0)), 0.0)`
    5. [terminal_views.gd:1332](file:///C:/Users/xphuo/IdeaProjects/my-game/src/debug_terminal/terminal_views.gd#L1332): `LandQi.stacked_density(s.gd, s.player, qi, float(place.density), ...)`
  - Furthermore, [cultivation_rules.gd:37-47](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/cultivation/cultivation_rules.gd#L37-L47) (`rate_per_season`) unconditionally passes `c.location_id` as `place_id` — even when remote-place callers ([game_session.gd:2420](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L2420), [advisor.gd:2000](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/advisor.gd#L2000), [game_query.gd:744](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd#L744)) preview cultivation at a *different* place `dest` / `place` / `p`.
- **Concrete Impact:** Implementing `ADR-0017:172` literally either fails to compile (`place` undefined in `stacked_density()`) or, if routed via `db.peek_record("places", place_id)`, silently leaves `settled_density_cap = 1.8` active on all 451 settled places inside `TalentPlace` (NPC cultivation), `WorldTicker._place_q_cached()`, `GameQuery:864/4066`, and `TerminalViews:1332`, while remote-place `CultivationRules.rate_per_season()` previews read `c.location_id`'s `qi_mult_divine` instead of the target place's — violating `AC-OG-13`.
- **Exact Recommended Fix:**
  1. Extend `LandQi.stacked_density(...)` with an explicit trailing optional parameter **`qi_mult_divine: float = 1.0`** (falling back to `float(db.peek_record("places", place_id).get("qi_mult_divine", 1.0))` only when `qi_mult_divine == 1.0 and db != null and place_id != ""`), and pass `LandQi.divine_mult(place)` from all 10 call sites (specifically `talent_place.gd:89`, `world_ticker.gd:231`, `game_query.gd:864, 4066`, `terminal_views.gd:1332`, and `cultivation_rules.gd:37`).
  2. Extend `CultivationRules.rate_per_season(...)` with optional `place_id_override: String = ""` and `qi_mult_divine: float = 1.0` parameters (forwarding both into `LandQi.stacked_density()`), and pass the target place's `id` and `LandQi.divine_mult(target_place)` from remote-place callers (`game_session.gd:2420`, `advisor.gd:2000`, `game_query.gd:744`).
  3. Record both signature extensions in `ADR-0017:172`, `observer-god-mode.md:187-189`, and Master Plan Story 2.0.

---

#### `P1-2` — `GameSession.sync_player()` Unconditionally Overwrites `rec["created_by"] = "player"`, Corrupting Cast/History/Worldgen Provenance Across Possession → Detach

- **Affected Package Files:**
  - [adr-0017-observer-mode-and-sandbox-interventions.md:113](file:///C:/Users/xphuo/IdeaProjects/my-game/docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md#L113)
  - [living-world-observer-god-mode.md:124](file:///C:/Users/xphuo/IdeaProjects/my-game/production/plans/living-world-observer-god-mode.md#L124)
- **Live-Code Evidence:**
  - `ADR-0017:113` explicitly instructs `sync_player()` to *"preserve `game_session.gd:664-687`'s explicit player-wins rules (`created_by`, `power`, `clan_id`, `former_sect_id`, `marital_status`, `late_spouse`, `late_dao_lu`)"*.
  - Shipped [game_session.gd:663-664](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L663-L664) unconditionally stamps:
    ```gdscript
    var rec: Dictionary = player.to_dict()
    rec["created_by"] = "player"
    ```
  - Multiple live systems inspect `created_by` on `people` records: [world_ticker_pruning.gd:153](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_ticker_pruning.gd#L153) (`str(p.get("created_by", "")) in ["cast", "history"]`), [build_generator.gd:2120, 6151](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/build/build_generator.gd#L2120), [families.gd:645, 698](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/relationships/families.gd#L645), and [terminal_views.gd:1488](file:///C:/Users/xphuo/IdeaProjects/my-game/src/debug_terminal/terminal_views.gd#L1488).
- **Concrete Impact:** Possessing any authored `"cast"`, `"history"`, or `"worldgen"` NPC in `POSSESSED_SANDBOX` permanently overwrites `people[pid]["created_by"]` to `"player"` on the first `sync_player()` call and leaves it corrupted after `detach_to_observer()`, violating non-destructive Possess → Detach provenance preservation (`AC-OG-14`).
- **Exact Recommended Fix:** Update `ADR-0017:113` and `game_session.gd:664` so `created_by` preserves any existing non-empty `old["created_by"]`:
  ```gdscript
  var prev_created: String = str(old.get("created_by", ""))
  rec["created_by"] = prev_created if prev_created != "" else "player"
  ```
  (Add a check in the Story 1.0 `sync_player()` reflection test asserting a possessed `"cast"` / `"worldgen"` NPC retains its original `created_by` across `sync_player()` + `detach_to_observer()`.)

---

#### `P1-3` — `_pass_world_only_season()` Omits World-Level `market.check_par_manuals_season()`, Allowing Reserved Cultivation Par Manuals to Disappear Permanently in Observer Mode

- **Affected Package Files:**
  - [observer-god-mode.md:62-72](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/observer-god-mode.md#L62-L72)
  - [time-and-turn.md:253-257](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/time-and-turn.md#L253-L257)
  - [adr-0017-observer-mode-and-sandbox-interventions.md:115, 376-380](file:///C:/Users/xphuo/IdeaProjects/my-game/docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md#L376-L380)
  - [living-world-observer-god-mode.md:139](file:///C:/Users/xphuo/IdeaProjects/my-game/production/plans/living-world-observer-god-mode.md#L139)
- **Live-Code Evidence:**
  - Shipped `GameSession._pass_season()` ([game_session.gd:1603-1612](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_session.gd#L1603-L1612)) executes two world-level market maintenance hooks every season:
    1. `market.check_par_manuals_season(year, season, player.sect_id, start_reg)` (`L1605`) — restocks any destroyed/missing reserved Cultivation Techniques Rule 18 par manual tracked in `w_meta["par_manual_ids"]`.
    2. `_MarketPavilion.tick_manual_leaks(gd, db, year, season, seed_value)` (`L1609`).
  - Shipped [market.gd:1024-1065](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/market.gd#L1024-L1065) already declares `check_par_manuals_season(year: int, season: int, player_sect_id: String = "", start_region_id: String = "") -> Array` with empty-string defaults and zero player dereferences.
  - While `_pass_world_only_season()` explicitly includes `_MarketPavilion.tick_manual_leaks(...)`, all four package documents omit `market.check_par_manuals_season(year, season, "", "")`.
- **Concrete Impact:** Over multi-century Observer runs (and whenever a player later Possesses an NPC in `OBSERVER_GOD`), decayed or destroyed reserved par manuals (`w_meta["par_manual_ids"]`) are never restocked, breaking Cultivation Techniques (`#9`) Rule 18 and Market (`#20`) world-invariant parity between mortal and observer worlds.
- **Exact Recommended Fix:** Add `if market != null: out.news.append_array(market.check_par_manuals_season(year, season, "", ""))` to Stage 3 of `_pass_world_only_season()` directly before `_MarketPavilion.tick_manual_leaks(...)` across `observer-god-mode.md`, `time-and-turn.md`, `ADR-0017`, and the Master Plan.

---

### P2 — Moderate / High-ROI Polish

#### `P2-1` — Player-Facing `Δ (4s)` Rankings Column Header Contradicts `observer-and-chronicle.md:34`'s Ban on `"Ns"` Season Shorthand

- **Affected Files:**
  - [observer-and-chronicle.md:34, 252](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/observer-and-chronicle.md#L34)
  - [rankings.md:5, 125, 148, 222, 302](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/rankings.md#L125)
  - [power-rankings.md:707](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/power-rankings.md#L707)
- **Evidence:** `observer-and-chronicle.md:34` mandates *"Player-facing strings, tooltips, and wireframes never expose internal terms (`S11`, `Tier 0`, `MoneyLedger`, `2s`, ...)"*, yet `observer-and-chronicle.md:252` and `rankings.md:125, 148, 222, 302` relabel the Rankings `Change` column to **`Δ (4s)`** in Observer Mode — using the exact banned `Ns` season shorthand (which also reads ambiguously as "4 seconds" in English, unlike `power-rankings.md:707`'s `"Change since last batch"`).
- **Recommended Fix:** Replace player-facing `Δ (4s)` with a localized, unambiguous column label such as **`Δ (Batch)`** or **`Rank Δ`** (localized via `ui.rankings.col_change_observer`), keeping the full `"Change since last full rating batch (4 seasons)"` explanation in the header tooltip and AccessKit name.

#### `P2-2` — `enter_observer_mode("post_death")` Leaves Initial Post-Death Rating-Batch Scheduling Unspecified

- **Affected Files:**
  - [adr-0017-observer-mode-and-sandbox-interventions.md:105, 121](file:///C:/Users/xphuo/IdeaProjects/my-game/docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md#L121)
  - [observer-god-mode.md:62-72, 198-206](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/observer-god-mode.md#L62-L72)
  - Live code: [session_succession.gd:177](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_succession.gd#L177), [session_persistence.gd:594-598](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/session_persistence.gd#L594-L598)
- **Evidence:** On mortal death at season `X`, `SessionSuccession.end_life()` (`L177`) calls `s._finish_ratings(false)`, setting both `_rating_prev = null` and `_rating_batch = null`. When `enter_observer_mode("post_death")` clears `life_over = false` and initializes `observer_rating_anchor = X`, neither `ADR-0017:121` nor `#50` states whether `enter_observer_mode("post_death")` calls `_start_ratings()` once for season `X` or leaves `_rating_batch = null`.
- **Impact:** Although `ADR-0017:105`'s `data.has("rating_current") and current_ratings_dict.is_empty()` guard cleanly prevents save/reload divergence, leaving `_rating_batch = null` on transition causes a 6-season post-death rating blackout (`X` skipped, next stride not planned until `X + 4` and not applied until `X + 6`).
- **Recommended Fix:** Explicitly specify in `ADR-0017:121` and `observer-god-mode.md` Formula C that `enter_observer_mode("post_death")` invokes `_start_ratings()` once after clearing `life_over = false` and setting `observer_rating_anchor = season_index()` (matching `new_game(start_mode = "observer")` so the anchor season `X` applies at `X + 2`).

#### `P2-3` — `Home` Hotkey (`recenter_camera_on_player()`) Has Undefined Behavior in Detached Observer Mode

- **Affected Files:**
  - [observer-and-chronicle.md:256-265](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/observer-and-chronicle.md#L256-L265)
  - Live code: [map_screen.gd:3256-3264, 11297-11300](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_screen.gd#L3256-L3264), [game_query.gd:185-187](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/session/game_query.gd#L185-L187)
- **Evidence:** Shipped `map_screen.gd:11297` binds `KEY_HOME` to `recenter_camera_on_player()`, which queries `GameQuery.here(session)` (`s.player.location_id`). Once null-guarded per `ADR-0017:108`, `Home` silently no-ops in detached Observer Mode (`player == null`) because `observer-and-chronicle.md` specifies `]` / `Shift+]` and `0` but omits `Home`.
- **Recommended Fix:** Specify in `observer-and-chronicle.md` §2.3 that in detached Observer Mode (`player == null`), `Home` recenters the map camera on the currently followed/selected Spotlight or watched NPC, falling back to `_map.zoom_fit()` when none is selected.

#### `P2-4` — Upstream `living-world-tick.md` `AC-LW-19` Trace String Omits Newly Inserted `S8.3` / `S8_natal_sync` Steps

- **Affected Files:**
  - [living-world-tick.md:84, 519](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/living-world-tick.md#L519)
  - [time-and-turn.md:242-244](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/time-and-turn.md#L242-L244)
- **Evidence:** The 2026-12-14 amendment added `S8.3` (`NpcAgencyEngine.tick_season()`) and post-`S8.3` `S8_natal_sync` (`BuildGenerator.sync_natal_pause`) to the Season Order table (`living-world-tick.md:83-85`) and `time-and-turn.md:242-244`, but `AC-LW-19` at `living-world-tick.md:519` still asserts the pre-amendment trace `... → S7 → S8 → S8b → S9 → S10 [→ S11 Spring]`.
- **Recommended Fix:** Update `AC-LW-19` (`living-world-tick.md:519`) to `... → S7 → S8 → S8.3 → S8_natal_sync → S8b → S9 → S10 [→ S11 Spring]`.

---

### P3 — Minor / Recommendation

#### `P3-1` — Stale `"20+1"` / `"20 baseline"` `WorldDB.TABLES` Count (Live `WorldDB.TABLES` Ships 22 Tables Including `"great_projects": "x"`)

- **Affected Files:**
  - [adr-0017-observer-mode-and-sandbox-interventions.md:57, 505, 515](file:///C:/Users/xphuo/IdeaProjects/my-game/docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md#L57)
  - [adr-0011-save-format-and-worlddb-persistence.md:59, 127](file:///C:/Users/xphuo/IdeaProjects/my-game/docs/architecture/adr-0011-save-format-and-worlddb-persistence.md#L59)
  - [adr-0014-world-scale-and-simulation-budget.md:60, 88, 196, 322](file:///C:/Users/xphuo/IdeaProjects/my-game/docs/architecture/adr-0014-world-scale-and-simulation-budget.md#L60)
  - [architecture.md:79](file:///C:/Users/xphuo/IdeaProjects/my-game/docs/architecture/architecture.md#L79), [save-load.md:103, 105, 216, 231, 309, 354](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/save-load.md#L231)
  - Live code: [world_db.gd:12-35](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_db.gd#L12-L35)
- **Evidence:** Live `WorldDB.TABLES` already contains **22** shipped tables (20 baseline + `"auctions": "c"` at `L33` + `"great_projects": "x"` at `L34`), whereas `ADR-0017` still states `"20+1 WorldDB tables"` (and `"from 20+1 to 24 tables"` in Alternative 3 at `L515`).
- **Recommended Fix:** Update `ADR-0017` (`L57, 505, 515`) to cite the live `22` tables (`22 → 25` in Alternative 3) and sync the stale `"20+1"` wording in `ADR-0011`/`ADR-0014`/`save-load.md` on the next doc pass.

#### `P3-2` — Off-by-One Line Reference in `character-sheet.md:230`

- **Affected File:** [character-sheet.md:197, 230](file:///C:/Users/xphuo/IdeaProjects/my-game/design/ux/character-sheet.md#L230)
- **Evidence:** `character-sheet.md:230` cites `"matching L196"` for the contextual Observer/Sandbox C5 Action Bar group, which sits at `L197` (`L196` is `C4 Reply Strip`).
- **Recommended Fix:** Change `L196` → `L197` (or refer to `C5 Action Bar` by section name to avoid line-number drift).

---

## 3. Verification Summary of Major Invariants Checked & Confirmed Clean

The following invariants were cross-checked directly against live `src/`, `assets/data/`, `tests/`, `design/art/art-bible.md`, and `docs/engine-reference/godot/` and confirmed **CLEAN**:

1. **`Character.OWNED_OPTIONAL_KEYS` Exact 14/14 Diff Match:** Verified against [character.gd:451-486](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/character/character.gd#L451-L486) — every single one of the 14 conditional `is_player == true` keys (`gp_access_toggles`, `dao_do_masteries`, `bonus_mastery_points`, `canonical_dao`, `dao_facet`, `scripted_dao`, `avatar_way_id`, `prep_choice_presets`, `stored_jade_art`, `si_chosen_tag`, `former_sect_id`, `marital_status`, `late_spouse`, `late_dao_lu`) matches `ADR-0017:112` verbatim, and `death_cause` is unconditionally present in `pd` (`character.gd:354`).
2. **`MoneyLedger` Conservation, Purse Dirty-Flush & Auction Cleanup:**
   - Verified `MoneyLedger.PLAYER == "player"` (`money_ledger.gd:27`) and exact conservation equation `gap = (now - season_start_m) - (minted - burned - player_net)` ([money_ledger.gd:477-489](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/economy/money_ledger.gd#L477-L489)).
   - Confirmed `WorldDB._note_person()` (`world_db.gd:1696-1698`) clears `_purse_dirty[sl] = 0` without flushing `_purse_buf[sl]`, validating `ADR-0017:157`'s mandatory pre-write `sync_purse(pid)` / `sync_age(pid)` contract.
   - Verified `MarketAuctionsClearing.cancel_consignment()` only supports `"announced"` (`market_auctions_clearing.gd:471`), `on_person_death()` handles both `"announced"` + `"open"` + `"claim:*"` sweep (`L1157-1193`), `reconcile_player_refunds()` (`L297`), and `refund_person_deposit()` (`market_auctions_pool.gd:1492`) — validating `ADR-0017`'s `cleanup_for_detach()` design.
   - Confirmed `SessionSuccession._promote_heir_purse()` (`session_succession.gd:1132-1153`), `_mark_prior_player()` (`L670-686`), Natal Treasure conversion (`L759-785`, `BuildGenerator.natal_seasons_eff` at `build_generator.gd:3147-3180`), and `end_playthrough()` (`L999-1016`) match `ADR-0017` line-for-line.
3. **Option A Speed- & Pause-Invariant Rating Pipeline (`X → X + 2`) & `T-2` Auction Mirrors:**
   - Verified `_roll_ratings()` / `_start_ratings()` (`game_session.gd:12829-12880`), `RatingService.plan_season()` / `apply_batch()` / `snapshot_prev()` (`rating_service.gd:785-1000`), `RatingService.worldgen()` null-player safety (`L1119`), and `SeasonBatch.results_to_dict()` / `validate_results()` full `"mirrors"` serialization (`season_batch.gd:204-305`).
   - Verified `ADR-0017:105`'s explicit reload-mid-stride guard (`data.has("rating_current") and current_ratings_dict.is_empty()` leaves `_rating_batch = null`) closes the `session_persistence.gd:594-598` reload-replan hazard.
4. **Codex, Karma & Achievement Integrity Gates:**
   - Audited all `Codex.can_write` / `CodexStore` write call sites across `src/` (`codex.gd:54, 62, 73, 79-126, 163`, `game_session.gd:4306, 13154`, `refinery.gd:1811-1812`, `talismans.gd:1630-1632`, `beast_keeper.gd:671`, `insect_colony_keeper.gd:449`, `session_succession.gd:340`) — all match `ADR-0017` & `codex-karmic-carryover.md`!
   - Audited `Achievements.check()` (`achievements.gd:90`) and `KarmicRules` / `session_succession.gd:346, 356, 367, 381` (including `stele_boons`) — all cleanly covered.
5. **13-Key Auto-Pause Event Type Catalog & Live Emitters:**
   - Audited every shipped `db.log_event()` emitter and line citation across `world_ticker.gd`, `world_ticker_s2.gd`, `world_ticker_demographics.gd`, `world_ticker_pruning.gd`, `sect_politics.gd`, `sect_members.gd`, `evergreen_world_cycles.gd`, `cast_life_engine.gd`, `scripted_world_events.gd`, `ties.gd`, `event_resolver.gd`, `quest_service.gd`, and `session_succession.gd` — 100% line-for-line match!
   - Confirmed `EvergreenWorldCycles.tick_season()` Year `< 1250` gate at `evergreen_world_cycles.gd:280` matches `ADR-0017:171`.
6. **S11 Pruning & Compaction Hygiene (`world_ticker_pruning.gd`):**
   - Verified `_has_chronicle_or_biography_event()` (`world_ticker_pruning.gd:89-111`) checks `ev_type == "biography"`, `data.has("tier")`, and `data.has("id")`, and `prune_old_events()` (`L328-329`) blanket-exempts `cast_key != ""` and `fixed == true` — confirming `#51` / `ADR-0017`'s dedicated `type: "npc_agency"` + `npc_agency_keep_years = 10` pruning contract is directly grounded in live code.
7. **Live Data Counts, Travel Speeds & Settled Cap:**
   - `assets/data/world_continent.json`: `1,494` places (`654` on-network, `840` off-network), `670` routes (`48` trunk, `192` road, `36` `"lane"` sea, `394` track) — exact match!
   - `assets/data/map_works.json`: `settled_density_cap = 1.8`, `settled_cap_kinds = [village, town, sect_hall, market, city]` = `347 + 51 + 13 + 10 + 30 = 451` places — exact match!
   - `assets/data/travel_rules.json`: `road = 54`, `sea = 90`, `wilderness = 18`, `flight = {truc_co: 135, ket_dan: 200, nguyen_anh: 290, hoa_than: 400}`, `travel_speed_floor = 0.25` — exact match!
   - `assets/data/world_history.json`: `2,014` people, `1,011` events, `50` active sects + `11` fallen sects, `34` legendary items — exact match!
   - `assets/data/cast_life_events.json`: `246` featured cast, `16` timed arrivals, `12` courtship arcs, `154` scenarios, baseline caps `2` / `1` — exact match!
8. **Godot 4.7.1 Engine APIs, Art Bible Palette, UI Layout & 43-AC Traceability:**
   - All Godot 4.7.1 APIs (`FoldableContainer`, `PopupMenu.search_bar_enabled`, `AccessibilityServer.AccessibilityLiveMode` / `LIVE_POLITE` / `LIVE_ASSERTIVE`, `DisplayServer.accessibility_should_reduce_animation() == 1`, `Control.mouse_behavior_recursive` / `focus_behavior_recursive`, `PackedInt32Array`, `PackedFloat32Array`) verified valid against `docs/engine-reference/godot/VERSION.md` & `modules/ui.md`.
   - Zero non-Art-Bible hex tokens in `design/ux/observer-and-chronicle.md` (`0` violations out of 57 Art Bible palette tokens).
   - Shipped `ui_hud.json` (`top_bar_height = 56`, `resource_box_width = 144/112`, `resource_box_icon_width = 48`, `cartouche_overhang = 12`, `alert_row_gap = 6`), `ui_windows.json` (`12` window buttons + `EconomyButton` at `map_screen.gd:7476` = `13` mortal buttons, `outliner_pins_max = 12`), `map_screen.gd` (`BAR_TOP = 16`, `compact_width = 1500`, compact Z2 `52×38` / `rail_w = 107`), `map_save_coordinator.gd`, `tooltip_layer.gd:360, 429`, and `ui_frontend_rule_test.gd:77` all match spec geometry & contracts.
   - All **43 ACs** (`AC-OG-01..26` = 26, `AC-NA-01..17` = 17) are 100% present and traced across `#50`, `#51`, `ADR-0017`, `production/plans/living-world-observer-god-mode.md`, and `design/registry/entities.yaml`.
