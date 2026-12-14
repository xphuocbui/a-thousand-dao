# Independent Phase 0 Cold-Eyes Audit Report — Systems #50 (Observer Mode & God Mode) & #51 (All-Agent Tiered NPC Agency & Emergent Arcs)

> **Date:** 2026-12-14
> **Auditor:** Independent Cold-Eyes Live-Code Audit (Audit #5)
> **Scope:** Complete Phase 0 package — Primary GDDs (`#50`, `#51`), `ADR-0017` (`Proposed`), amended `ADR-0007`/`ADR-0011`/`ADR-0014`, `architecture.md`, `design/ux/observer-and-chronicle.md` + 8 synced UX specs, `production/plans/living-world-observer-god-mode.md`, `design/registry/entities.yaml`, `design/gdd/systems-index.md`, and 8 substantively amended upstream GDDs, verified strictly against live disk files in `src/`, `assets/data/`, `tests/`, `design/art/art-bible.md`, and `docs/engine-reference/godot/` (`4.7.1`).
> **Isolation Verified:** Zero access to prior review logs, `production/session-state/`, or git history.

---

## 1. Executive Verdict & Summary

**Executive Verdict:** **`NEEDS REVISION`**

The Phase 0 architecture (`ADR-0017`), Option A speed-/pause-invariant 2-slot `X -> X + 2` rating pipeline, additive `SAVE_VERSION = 3` persistence model, non-perturbing Observer guarantees, Art Bible & AccessKit discipline, and cross-document traceability across the 8 upstream GDDs, 8 synced UX specs, and `entities.yaml` are remarkably cohesive and deeply grounded in the live codebase.

However, live-code verification against `src/` and `assets/data/` uncovered **1 P0 blocker** (an active-consignment `MoneyLedger` conservation break triggered by the new `POSSESSED_SANDBOX -> detach_to_observer()` / Mid-Run Detach lifecycle) and **6 P1 findings** (Master Plan Auto-Pause event-type drift in Stories 2.1/3.1, missing live NPC metadata keys including `evergreen_prodigy` in `sync_player()`'s 19-key allowlist, 4 missed live `LandQi` density caller modules including `map_production.gd`, a double-blocked in-flight God-Mode tooltip contract, a `63 px` vertical collision between the collapsed `POSSESSED_SANDBOX` 1-col `Z2` rail and `Z5` End Turn at `1280×720`, and one omitted `GameSession.learn_blueprint()` Codex `sandbox_tainted` caller). All findings have small, surgical, low-risk fixes and should be patched before accepting `ADR-0017`.

| Severity | Count | Gate Impact |
|---|---:|---|
| **P0 (Critical / Blocker)** | **1** | Blocks `ADR-0017` acceptance (money-conservation break on Detach) |
| **P1 (Major / Must Fix Before Implementation)** | **6** | Must fix in Phase 0 specs & Master Plan before Phase 1–3 coding |
| **P2 (Moderate / High-ROI Polish)** | **3** | Resolve before Phase 1–2 implementation to avoid runtime traps |
| **P3 (Minor / Recommendation)** | **4** | Quick doc/hygiene hardening |
| **Total** | **14** | |

---

## 2. Detailed Findings

### P0 — Critical / Blocker

#### `P0-1`: `MoneyLedger` Conservation Break (`gap = +reserved_listing_fee >> 1e-5`) When Detaching With an Active Player Auction Consignment
- **Affected Specs:**
  - `design/gdd/observer-god-mode.md` (Rule 8 Detach & Formula B, L214, L256–260)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (§3.5 Detach, L136–137)
  - `docs/architecture/adr-0014-world-scale-and-simulation-budget.md` (2026-12-14 Amendment #5, L424)
  - `design/gdd/regional-economy-trade.md` (L615)
  - `production/plans/living-world-observer-god-mode.md` (Story 2.2, L266–268)
- **Live-Code Evidence:**
  - `src/gameplay/economy/market_auctions_clearing.gd:411, 431` (`consign_item()`): deducts `listing_fee` directly from `c.linh_thach` and escrows it in `lot["reserved_listing_fee"] = listing_fee` with **zero** `MoneyLedger` entries because `MoneyLedger.PLAYER` sits outside `M_world` (`src/gameplay/economy/money_ledger.gd:11`).
  - `src/gameplay/economy/market_auctions_clearing.gd:254` (`tick_world_season()`) & `src/gameplay/economy/market_auctions_pool.gd:626–628` (`auction_has_player_lot()`): once detached (`player_id == ""`), `auction_has_player_lot(auc, "")` returns `false`, so the auction clears inside `S7_economy` with `player = null`.
  - `src/gameplay/economy/market_auctions_clearing.gd:1401–1407` (`_settle_lot()`) & `src/gameplay/economy/market_auctions_pool.gd:1477–1493` (`refund_person_deposit()`): when `player == null`, `is_player_consignor` evaluates to `false`, so `_settle_lot()` calls `_Pool.refund_person_deposit(db, consignor_id, reserved_fee, null)`. Line 1492 then executes:
    ```gdscript
    p_rec["linh_thach"] = float(p_rec.get("linh_thach", 0.0)) + float(amount)
    ```
    The same direct off-ledger write also executes inside `cancel_auction()` (`market_auctions_clearing.gd:534`) if the venue sect falls while detached.
  - Additionally, if the player called `auction_enter()` mid-season and detaches while an `"open"` auction still has `live_state.leader_id == prev_id`, `auto_resolve_open_auctions(..., player = null)` inherits a live player bidding state with a null `player`.
- **Concrete Impact:** In Mortal Play, a living player can never become an NPC while holding an escrowed `reserved_listing_fee` (death always runs `MarketAuctions.on_person_death()` before `_settle_player_purse()`). Under `#50`'s new Mid-Run Detach (`MORTAL_PLAY -> OBSERVER_READONLY`) and `POSSESSED_SANDBOX -> detach_to_observer() -> OBSERVER_GOD`, detaching while holding any consigned lot transfers `player.linh_thach` (already reduced by `listing_fee`), and when the auction later settles or cancels, `refund_person_deposit()` injects `+reserved_listing_fee` directly into `M_world` without calling `MoneyLedger`. `MoneyLedger.season_check()` (`money_ledger.gd:477–489`) then reports `gap = +reserved_listing_fee >> 1e-5`, breaking Formula H / `AC-RE-07` / `AC-OG-26`.
- **Exact Recommended Fix:**
  1. Add a mandatory **Pre-Detach Auction & Escrow Cleanup** step strictly **before** Step 3 (`MoneyLedger.transfer(MoneyLedger.PLAYER, "npc:" + prev_id, float(player_lt), "detach")`) in both `enter_observer_mode("detach")` and `detach_to_observer()` across `#50` Rule 8, `ADR-0017` §3.5, `ADR-0014` #5, `regional-economy-trade.md:615`, and Story 2.2:
     - Call `MarketAuctions.reconcile_player_refunds(s.db, s.player)` (`market_auctions_clearing.gd:297`) so any pending fallen-sect refund credits live `s.player.linh_thach` first.
     - If any `"open"` auction has an active player session (`live_state` entered), auto-leave via `MarketAuctions.auction_leave(...)` (or block detach while inside an open auction hall).
     - For every `"announced"`/`"open"` auction lot with `consignor_id == prev_id` and `reserved_listing_fee > 0`, cancel/refund the consignment via `MarketAuctions.cancel_consignment(s.db, s.player, auc_id, item_id)` (or a shared pre-detach refund helper restoring `reserved_listing_fee` onto live `s.player.linh_thach` and returning consigned items to `prev_id`) strictly **before** Step 3's `MoneyLedger.transfer`.
  2. Add a Story 2.2 GdUnit regression test: `consign_item -> detach_to_observer -> advance to fire_season -> assert |season_check().gap| < 1e-5`.

---

### P1 — Major / Must Fix Before Implementation

#### `P1-1`: Master Plan Auto-Pause Event `type` Schema Drift in Stories 1.2, 2.0, 2.1, and 3.1 vs Canonical 13-Key Catalog
- **Affected Files:**
  - `production/plans/living-world-observer-god-mode.md` (Stories 1.2 L172–173, 2.0 L239, 2.1 L253 & L256, 3.1 L325 vs canonical Section 3 table L97, L101, L103)
  - Canonical references: `design/gdd/observer-god-mode.md:94–100`, `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:223–231`, `design/ux/observer-and-chronicle.md:349–357`
- **Live-Code & Spec Evidence:**
  - The canonical 13-key catalog (`observer-god-mode.md:98`, `adr-0017:228`, `living-world-observer-god-mode.md:101`) defines `watched_npc_major_bond` as matching a single NEW event type: **`type == "tie_formed"` with `data.tie_kind in {"dao_lu", "ket_nghia", "su_do", "feud"}`**.
  - However, `production/plans/living-world-observer-god-mode.md` contradicts itself inside the story breakdown:
    - **Story 2.1 (L253, L256)** and **Story 3.1 (L325)** instruct implementers to emit four **non-canonical** event `type` strings: `dao_lu_formed`, `ket_nghia_formed`, `blood_feud_sworn`, `su_do_formed`.
    - **Story 1.2 (L172)** and **Story 2.0 (L239)** label `vassal_rebellion` and `sect_founded` as "NEW" emits, whereas Section 3 (L97) and live code prove both are **already shipped** (`src/gameplay/sects/sect_politics.gd:3616` emits `"vassal_rebellion"`; `src/gameplay/world/world_ticker_pruning.gd:380` / `sect_politics.gd` emits `"sect_founded"`), and **`sect_succession`** is the actual NEW emit.
    - **Story 1.2 (L173)** omits `artifact_transferred` despite Section 3 (L103) requiring it for `legendary_artifact_changed`.
- **Concrete Impact:** Implementing Stories 2.1 and 3.1 as written causes `watched_npc_major_bond` Auto-Pause triggers to fail silently for every God-Mode and S8.3 bond/feud event, and risks missing/duplicated emits on `sect_succession` and `artifact_transferred`.
- **Exact Recommended Fix:** Align Stories 1.2, 2.0, 2.1, and 3.1 in `production/plans/living-world-observer-god-mode.md` verbatim with the canonical Section 3 table: emit `tie_formed` with `data.tie_kind in {"dao_lu", "ket_nghia", "su_do", "feud"}`, mark `vassal_rebellion`/`sect_founded` as shipped and `sect_succession` as NEW, and include `artifact_transferred` in Story 1.2.

#### `P1-2`: `GameSession.sync_player()` Explicit 19-Key Allowlist Omits 14 Live NPC-Owned Fields (Including `evergreen_prodigy`), Plus Invalid Cleared-Field Regression Example
- **Affected Files:**
  - `design/gdd/observer-god-mode.md:146`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:111–112`
  - `production/plans/living-world-observer-god-mode.md:124`
- **Live-Code Evidence:**
  - `src/gameplay/character/character.gd:345–487` (`Character.to_dict()` when `is_player == true`) does **not** serialize NPC/world-owned keys written directly onto `people` records by live world systems. Live `src/gameplay/session/game_session.gd:667–677` currently preserves `death_year`, `thien_xu_heat`, `thien_xu_heat_last_decay_year`, `clan_id`, and `cast_key`, but the proposed 19-key allowlist **omits 14 live non-`Character.to_dict()` keys**:
    1. `evergreen_prodigy`, `prodigy_wave_year`, `reputation` (`src/gameplay/world/evergreen_world_cycles.gd:2436–2438`) — **`evergreen_prodigy` directly drives `#51` Formula E (`is_active_prodigy` Tier-0 floor)**!
    2. `secret`, `secrets`, `wants`, `build_source` (`src/gameplay/world/world_builder.gd:468–476`)
    3. `authored_arrival`, `name_en` (`src/gameplay/world/cast_life_engine.gd:732, 740`)
    4. `co_parent_id` (`src/gameplay/world/world_db.gd:1703`, indexed by `_co_kids_ix` / `_co_parent_of`)
    5. `joined_season` (`src/gameplay/combat/ranking/rating_service.gd:855`)
    6. `tournament_renown`, `tournament_wins`, `tournament_champion` (`src/gameplay/world/evergreen_world_cycles.gd:1956–1958`)
  - **Secondary live-code inaccuracy in the same paragraph:** The specs cite `sealing_exhaustion_seasons (1 -> 0)`, `traits ([x] -> [])`, `tie_rows`, and `known_diagrams` as fields omitted by `Character.to_dict()` when cleared. In live `character.gd:346–450`, when `is_player == true`, all four of those ARE emitted unconditionally (`is_player == false` omits them, not `is_player == true`). For `is_player == true`, the keys actually omitted when empty/default are `gp_access_toggles`, `dao_do_masteries`, `bonus_mastery_points`, `canonical_dao`, `dao_facet`, `scripted_dao`, `avatar_way_id`, `prep_choice_presets`, `stored_jade_art`, `si_chosen_tag`, `former_sect_id`, `marital_status`, `late_spouse`, `late_dao_lu` (`character.gd:451–486`).
- **Concrete Impact:** Possessing an Evergreen Prodigy, authored cast arrival, or tournament champion and calling `sync_player()` silently strips `evergreen_prodigy` (demoting them out of `#51` Formula E Tier-0 on detach), `co_parent_id` (breaking lineage index), `name_en`, `authored_arrival`, `secret`/`wants`, and `reputation`. Furthermore, a regression test using `sealing_exhaustion_seasons` or `traits` on a live player would falsely pass even if `sync_player()` performed a broken blind copy-all!
- **Exact Recommended Fix:**
  1. Expand `NPC_METADATA_ALLOWLIST` in `observer-god-mode.md:146`, `adr-0017:112`, and `living-world-observer-god-mode.md:124` to include all 14 live NPC-owned keys above (`evergreen_prodigy`, `prodigy_wave_year`, `reputation`, `secret`, `secrets`, `wants`, `build_source`, `authored_arrival`, `name_en`, `co_parent_id`, `joined_season`, `tournament_renown`, `tournament_wins`, `tournament_champion`).
  2. Update the Story 1.1 cleared-field regression test example to clear keys that `Character.to_dict()` actually omits when `is_player == true` (e.g., `gp_access_toggles`, `dao_do_masteries`, `stored_jade_art`).

#### `P1-3`: `LandQi.effective_base_density(place)` Migration List Omits 4 Live Simulation & Map-Display Modules (`map_production.gd`, `herb_fit.gd`, `great_projects_sim.gd`/`catalog.gd`, `alive_layer.gd`/`map_view.gd`)
- **Affected Files:**
  - `design/gdd/observer-god-mode.md:309`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:175`
  - `production/plans/living-world-observer-god-mode.md:254`
- **Live-Code Evidence:**
  - Full-repo grep of `src/` against `.get("density"` and `land_density` confirms the listed 8–10 modules are accurate (`world_ticker.gd:228`, `world_sim_backend.gd:342`, `province_buildings.gd:684`, `sect_politics.gd:936`, `talent_place.gd:86`, `game_session.gd:1375,1419,2420,2873,3757,7982–8014`, `game_query.gd:744,832,927,1836,4066`, `advisor.gd:2000`, `advisor_focus.gd:302,425`, `quest_rules.gd:551`, `map_screen.gd:4503`, `place_land_plate.gd:676`), **but misses the following live callers reading raw `place.density` / `qi.land_density`**:
    1. **`src/gameplay/world/map_production.gd:202, 222, 312, 1169`** (4 core regional production / spirit-vein output reads!)
    2. **`src/gameplay/world/herb_fit.gd:137`** (`float(place.get("density", 1.0)) + l3_d`)
    3. **`src/gameplay/world/great_projects_sim.gd:316, 989, 1004, 1240`** & **`src/gameplay/world/great_projects_catalog.gd:492, 595`**
    4. **`src/gameplay/session/game_query.gd:11761`**
    5. **`src/ui/map/alive_layer.gd:2594–2605`** & **`src/ui/map/map_view.gd:3357, 3361`** (map Qi overlay display!)
    6. **`src/debug_terminal/terminal_views.gd:416, 761, 1316`** (debug terminal readouts)
- **Concrete Impact:** Invoking God-Mode `alter_place_qi` (`qi_mult_divine` `0.25×..5.0×`) scales cultivation speed and `TalentPlace`, while `MapProduction` (regional spirit-stone/ore production), `HerbFit`, `GreatProjects`, and `MapView`/`AliveLayer` Qi map overlays continue displaying and simulating unscaled base density — violating `AC-OG-13` and `AC-OG-23`.
- **Exact Recommended Fix:** Add `map_production.gd` (L202, 222, 312, 1169), `herb_fit.gd:137`, `great_projects_sim.gd` / `great_projects_catalog.gd`, `game_query.gd:11761`, `alive_layer.gd:2594–2605`, `map_view.gd:3357, 3361`, and `terminal_views.gd` to the mandatory `LandQi.effective_base_density(place)` migration checklist in `#50`, `ADR-0017`, and Story 2.1.

#### `P1-4`: God-Mode In-Flight Disabled-Hover Tooltip (`"Finishing current season…"`) Is Double-Blocked by `TooltipLayer._hit()` `busy.call()` AND `Control.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED`
- **Affected Files:**
  - `design/gdd/observer-god-mode.md:65, 314`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:25, 27, 203, 476, 548`
  - `design/ux/observer-and-chronicle.md:12, 459, 671, 684`
  - `production/plans/living-world-observer-god-mode.md:287`
- **Live-Code & Engine-Reference Evidence:**
  1. `src/ui/greybox/map_screen.gd:2559` sets `_tips.busy = _busy`. Inside `src/ui/tooltip/tooltip_layer.gd:429–432`, `_hit()` checks `if busy.call(): return {"level": -1}` **before** inspecting `get_viewport().gui_get_hovered_control()`, and `_input()` (`L360`) also skips `Q`/`F2` when `busy.call()` is true.
  2. Per `docs/engine-reference/godot/modules/ui.md:29, 85–92`, setting `Control.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED` on the Drawer root suppresses mouse hit-testing across the entire subtree, causing `get_viewport().gui_get_hovered_control()` (`tooltip_layer.gd:389, 431`) to never return any child `BaseButton`.
- **Concrete Impact:** Both mechanisms independently make the specified `"Finishing current season…"` disabled-hover tooltip (Art Bible §7.12, `observer-and-chronicle.md:459, 671`) impossible to trigger during an in-flight tick, guaranteeing a failing test/UX gate in Phase 2.
- **Exact Recommended Fix:**
  1. **Remove** `Control.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED` from the Drawer root lock pattern across `#50`, `ADR-0017`, `observer-and-chronicle.md`, and Story 2.3 (use per-button `BaseButton.disabled = true` + handler `if _busy: return` guards so hover and keyboard focus remain live).
  2. Update `ADR-0017` §3.6 & Story 2.3 so `TooltipLayer._hit()` / `_input()` permits **pure static `String` / `Dictionary` tips** (strictly never invoking `Callable` tips that could touch `GameSession`) while `busy.call() == true`, OR pair `BaseButton.disabled = true` with an inline Drawer header status banner (`"Finishing current season…"`).

#### `P1-5`: `POSSESSED_SANDBOX` 1-Column Compact `Z2` Rail Overflows Vertically Into `Z5` End Turn Block by `63 px` at `1280×720`
- **Affected Files:**
  - `design/ux/hud.md:214`
  - `design/ux/observer-and-chronicle.md:402, 653, 670`
- **Live-Code Evidence:**
  - `src/ui/greybox/map_screen.gd:8923–8931`: compact right rail places buttons at `btn_h = 38.0`, `sep = 3`, starting at `offset_top = BAR_TOP (16) + _bar_h (56) + 16 = 88.0`.
  - `src/ui/greybox/map_screen.gd:1782–1785`: `_z5` (End Turn block, visible in `POSSESSED_SANDBOX`) occupies `offset_top = -124`, `offset_bottom = -16`, `offset_left = -336`, `offset_right = -16` — at `1280×720`, **`x = 944..1264, y = 596..704 px`**.
  - In `POSSESSED_SANDBOX` when the `340 px` God-Mode Drawer opens `< 1600 px`, `hud.md:214` and `observer-and-chronicle.md:670` collapse all `14` buttons (`12` `ui_windows.json` + `Economy` + `World Legends`) into a `52 px` **1-column** slim rail (`x = 1212..1264 px`).
  - `14` stacked `38 px` buttons + `13 × 3 px` gaps = **`571 px` tall** → `y = 88..659 px`, colliding **`63 px` directly onto `_z5` (`y = 596..704 px`)** (even `13` buttons reach `618 px > 596 px` = `22 px` collision).
- **Concrete Impact:** Fails `obs-02-topbar-720p-arbitration` and `AC-OG-18` (`Automated rect-overlap assertion == 0`) whenever the God-Mode Drawer is opened in `POSSESSED_SANDBOX` at `1280×720`.
- **Exact Recommended Fix:** In `design/ux/hud.md:214` and `design/ux/observer-and-chronicle.md:402, 653, 670`, specify that in `POSSESSED_SANDBOX` `< 1600 px` when the God Drawer is open (while `Z5` is visible), the 1-col `Z2` slim rail either (a) shrinks to `32 px` button height + `2 px` separation (`14 × 32 + 13 × 2 = 474 px` → `y = 88..562 px`, `34 px` clear above `Z5` while honoring the `>= 32×32 px` hit-target floor) OR (b) wraps inside a `ScrollContainer` bounded at `y = 88..588 px` above `Z5`. Explicitly add `Z5` to the `obs-02-topbar-720p-arbitration` zero-overlap rect list.

#### `P1-6`: `GameSession.learn_blueprint()` (`game_session.gd:4306`) Omitted From Codex `sandbox_tainted` Caller List
- **Affected Files:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:120–124`
  - `production/plans/living-world-observer-god-mode.md:145`
- **Live-Code Evidence:**
  - `src/gameplay/session/game_session.gd:4296–4309` (`learn_blueprint()`) builds the `opts` dict passed to `refinery.learn_blueprint(...)`:
    ```gdscript
    {"event_waiting": false, "pending_mercy": false, "codex": codex, "codex_store": codex_store, "cheated": cheated, "year": year}
    ```
    which then calls `(codex_opt as Codex).record(..., c, cheated, year)` (`src/gameplay/crafting/refinery.gd:1811`) or `Codex.can_write(c, cheated)` (`L1812`).
  - `ADR-0017:121–123` enumerates `refinery.gd:1811–1812`, `talismans.gd:1630–1631`, `beast_keeper.gd:671`, `insect_colony_keeper.gd:449`, `game_session.gd:13154`, and `codex.gd:62,73,163`, **omitting `game_session.gd:4306`** where `opts` is constructed for `Refinery.learn_blueprint()`.
- **Concrete Impact:** Without passing `"sandbox_tainted": is_observer_mode() or is_sandbox_mode()` in `game_session.gd:4306` (and reading `bool(opts.get("sandbox_tainted", false))` in `refinery.gd:1811–1812`), `learn_blueprint()` relies solely on `cheated` rather than enforcing defense-in-depth `sandbox_tainted` gating across all Codex entry points.
- **Exact Recommended Fix:** Add `src/gameplay/session/game_session.gd:4306` (`"sandbox_tainted": is_observer_mode() or is_sandbox_mode()`) to the Codex wiring checklist in `ADR-0017:122` and Story 1.1 (`living-world-observer-god-mode.md:145`).

---

### P2 — Moderate / High-ROI Polish

#### `P2-1`: `session_persistence.gd` Additional Null-Player Crash Sites (`L43`, `L500–503`, `L600`, `L606`) Missing From `ADR-0017` / Story 1.1 Line-Level Spec
- **Affected Files:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:125–129`, `production/plans/living-world-observer-god-mode.md:146–147`.
- **Live-Code Evidence:**
  - `src/gameplay/session/session_persistence.gd:43` (`to_dict()`): `"player_id": s.player.id` crashes when `s.player == null`.
  - `src/gameplay/session/session_persistence.gd:500–503` (`load_dict()`): dereferences `s.player.has_edge` (`L501`) and `s.player.season_time_used` (`L502–503`).
  - `src/gameplay/session/session_persistence.gd:599–606` (`load_dict()`): builds `"Loaded %s — %s, %s."` using `s.player.name`, `s.player.realm_index`, `s.player.stage` (`L600`) and `s.player.tree_points` (`L606`).
  - *(Verified safe: `migrate_and_sanitize_talismans` at `L746–781` handles `pid == ""` cleanly, and `Achievements.check()` at `achievements.gd:90` already guards `s.player == null`.)*
- **Concrete Impact:** Implementers following only the `L409` / `L486` / `L598` edits named in `ADR-0017` will hit 4 immediate `Nil` dereference crashes during Observer save/load.
- **Exact Recommended Fix:** List `L43`, `L500–503`, and `L599–606` explicitly alongside `L409`, `L486`, and `L598` in `ADR-0017` §3.4 and Story 1.1, returning a detached `"Loaded Observer World — %s." % s.clock_label()` summary line when `s.player == null`.

#### `P2-2`: `SessionSuccession.end_life()` (`L177`) Drops In-Flight `T-2` Auction Mirror Batches on `POSSESSED_SANDBOX` Death & Ambiguous `observer_rating_anchor` Re-Entry Policy
- **Affected Files:** `design/gdd/observer-god-mode.md:62, 198–200`, `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:107–108, 138`, `production/plans/living-world-observer-god-mode.md:268`.
- **Live-Code Evidence:** `src/gameplay/session/session_succession.gd:177` unconditionally executes `s._finish_ratings(false)`, cancelling and dropping both `_rating_prev` and `_rating_batch`. When a `POSSESSED_SANDBOX` host dies on season `T-1`, any `T-2` auction mirror wave already sitting in `_rating_prev` (scheduled to apply at `X + 2 == T`) is discarded before `finalize_sandbox_death()` transitions to `OBSERVER_GOD`. Additionally, `ADR-0017` does not specify whether `observer_rating_anchor` is preserved or re-based on `POSSESSED_SANDBOX -> OBSERVER_GOD`.
- **Concrete Impact:** Auctions firing the season after a possessed host dies lose precomputed `T-2` mirror evals, and stride phase across Possess -> Detach/Death cycles is underspecified.
- **Exact Recommended Fix:** In `SessionSuccession.end_life()` (`L177`), when `s.is_sandbox_mode()` (continuing into `OBSERVER_GOD`), preserve in-flight auction mirrors / non-player batches rather than calling destructive `_finish_ratings(false)`. Explicitly document in `#50` Rule 4 & `ADR-0017` §3.3 that `observer_rating_anchor` is set once on initial Observer entry (or initialized to `season_index()` if absent) and preserved across subsequent Possess -> Detach/Death transitions.

#### `P2-3`: Stale 2-Arg `codex.record_life(s, cause)` Signature Cited in `ADR-0017` (Live Call Is 4-Arg) + Defensive Null Check at `session_succession.gd:679`
- **Affected Files:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:88, 93, 122`.
- **Live-Code Evidence:**
  - `src/gameplay/session/session_succession.gd:340` invokes 4-arg **`s.codex.record_life(s, cause, s.playthrough_mode, s.playthrough_id)`** (`src/gameplay/meta/codex.gd:111`), which is required for One Life `has_life_for_playthrough` anti-reload detection (`src/gameplay/meta/achievements.gd:85`). `ADR-0017:88, 93, 122` cites 2-arg `s.codex.record_life(s, cause)`.
  - `src/gameplay/session/session_succession.gd:679` (`_mark_prior_player`) reads `if s.player.id == dead_id:` without null-checking `s.player`.
- **Concrete Impact:** Implementers copying the 2-arg call risk omitting `playthrough_mode` and `playthrough_id` during `POST_DEATH_OBSERVER` finalization (`AC-CK-21`).
- **Exact Recommended Fix:** Update `ADR-0017:88, 93, 122` to cite the exact 4-arg `s.codex.record_life(s, cause, s.playthrough_mode, s.playthrough_id)` signature, and add a defensive `s.player != null` guard at `session_succession.gd:679`.

---

### P3 — Minor / Recommendations

#### `P3-1`: Minor Wording Drift in `regional-economy-trade.md:615` on `hydrate_player_from_record()` Purse Zeroing
- **Evidence:** `ADR-0017:135` and `ADR-0014:424` carefully specify that `hydrate_player_from_record()` does NOT unconditionally zero `new_p.linh_thach` (leaving `_promote_heir_purse()` to zero it on the `WorldEconomy.TABLE > 0` branch while handling `WorldEconomy.TABLE <= 0` marketless sessions cleanly). `design/gdd/regional-economy-trade.md:615` still paraphrases *"hydrate `new_p` with `new_p.is_player = true`, `new_p.alive = true`, and `new_p.linh_thach = 0`"*.
- **Fix:** Align `regional-economy-trade.md:615` wording with `ADR-0017:135` / `ADR-0014:424`.

#### `P3-2`: Pre-Existing Stale `season_fight_budget = 10,000` Reference in `ADR-0014:138` vs Live `60,000`
- **Evidence:** Live `assets/data/combat_rankings.json` sets `"season_fight_budget": 60000` (matching `ADR-0014:418`, `architecture.md:53`, `#50:271`), whereas an older paragraph at `ADR-0014:138` still cites `10,000`.
- **Fix:** Add an inline `(superseded by 60,000 under OQ3 Option A)` note at `ADR-0014:138`.

#### `P3-3`: Unclaimed Auction Claim Box Items (`"claim:<place_id>:<prev_id>"`) Orphaned on `POSSESSED_SANDBOX` Detach
- **Evidence:** `src/gameplay/economy/market_auctions_clearing.gd:1077–1097` holds player auction overflow/unsold items under `"claim:<place_id>:<player_id>"`. Detaching a possessed host leaves those items under `"claim:..."` where the detached NPC cannot retrieve them.
- **Fix:** In `detach_to_observer()`, sweep any items owned by `"claim:*:<prev_id>"` back to `prev_id` via `db.set_owner(it, prev_id)` before releasing the host.

#### `P3-4`: `tests/unit/ui/ui_frontend_rule_test.gd:77` Allowlist Parser Skips `static func` Doc Marks
- **Evidence:** `src/gameplay/session/game_session.gd:717–718, 760–761` marks `static func validate_frontend_block` and `static func clear_frontend_life_block` with `## Read-only.`, but `tests/unit/ui/ui_frontend_rule_test.gd:77` checks only `if line.begins_with("func "):`, excluding `static func` from `_allowlist()`.
- **Fix:** Extend `ui_frontend_rule_test.gd:77` to parse both `func ` and `static func ` headers (preserving strict `## Action.` / `## Job.` / `## Read-only.` enforcement).

---

## 3. Verification Summary — Major Invariants Checked & Confirmed Clean

| Audit Dimension | Live-Code & Spec Evidence Verified | Status |
|---|---|---|
| **Data File Counts & Constants** | `assets/data/combat_rankings.json` (`season_fight_budget = 60,000`), `travel_rules.json` (`road=54, wild=18, sea=90, flight=[135,200,290,400]`), `world_continent.json` (`1,494` places, `654` hubs, `840` off-network, `670` routes, `36` `"lane"` sea routes), `cast_life_events.json` (`246` featured cast, `154` scenarios, `16` arrivals, `12` courtships, `2/1` baseline caps), `world_history.json` (`2,014` people, `1,011` events, `50` living + `11` fallen sects, `34` legendary items), `ui_hud.json` (`top_bar_height=56, alert_row_gap=6, cartouche_overhang=12, friendly=30`), `ui_windows.json` (`12` shipped windows). All match specs 1:1. | **CLEAN** |
| **Option A Speed-/Pause-Invariant 2-Slot Rating Pipeline (`X -> X + 2`)** | Verified against `game_session.gd:12829–12910` (`_start_ratings`, `_roll_ratings`, `_finish_ratings`), `rating_service.gd:740–1010` (`plan_season`, `apply_batch`, `snapshot_prev`), `season_batch.gd:1–280`, and `market_auctions_bidding.gd:413–495` (`plan_batch_mirrors` has zero dependency on `RatingService.refresh()`). Mirror-only fast path + `snapshot_prev()` guard cleanly prevent `eval_cache` starvation and wiped `Δ (4s)` deltas. | **CLEAN** *(subject to P2-2 on `end_life`)* |
| **World Tick Order & S8.3 / S11 Contracts** | Verified against `world_ticker.gd:1195–1330` (exact S8 -> `S8_natal_sync` -> `S8b_ties` -> S11 sequence, `news_keep_years = 50`, `_tick_living_era_chronicle` 4 era types), `world_ticker_pruning.gd:89–111, 311–337` (confirmed why `type: "npc_agency"` + `npc_agency_keep_years = 10` avoids `_has_chronicle_or_biography_event()` bloat), `world_ticker_s2.gd:289`, `world_ticker_demographics.gd:175–253`, `tie_tick.gd:37–115`, `rng_utils.gd:108–112` (32-bit FNV-1a `stable_hash`). | **CLEAN** |
| **Zero-Mutation Read-Only Observer & Non-Perturbing `observer_watched`** | Hash-based `agent_phase_id(pid) := RngUtils.stable_hash("agency_phase:" + pid) & 0x7fffffff`, `WorldDB.set_person_flag_raw()`, exclusion of `observer_watched` from Formula E / Formula H shortlist priority, and `WorldTicker.sim_projection_hash(db)` canonical-age read + watched-only dead exclusion are internally sound and verified against `world_db.gd:210–335, 1646–1760`. | **CLEAN** |
| **Godot 4.7.1 Engine & UI API Compatibility** | Verified against `docs/engine-reference/godot/VERSION.md` and `modules/ui.md`: `PackedInt32Array` (never non-existent `PackedInt16Array`), `FoldableContainer`, `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE`, tri-state `DisplayServer.accessibility_should_reduce_animation() == 1`, `InputEvent.DEVICE_ID_*`, 4.6+ dual focus, `BackgroundCall` off-thread contract (`background_call.gd:1–77`), and `3.0 px` core + `5.0 px` halo `CanvasItem` trails. | **CLEAN** *(subject to P1-4 removing `mouse_behavior_recursive`)* |
| **Art Bible §3, §4, §7.12, §7.17 Compliance** | Verified against `design/art/art-bible.md:156–229, 450–830`: exact Rosewood `#2A1A12` / Brass `#C9A25A` / Parchment `#E3D4AE` / Ink `#2B2118` / Cinnabar `#84191B` + Bone `#E8D9B5` (`7.0:1`) tokens; double focus ring (bone outside, ink inside on both wood & parchment); zero brass-on-parchment or cinnabar-on-wood; painted `128×128` RGBA `assets/icons/ui/` icon registry (zero Unicode dingbats in runtime UI chrome); cinnabar restricted strictly to final irreversible commits. | **CLEAN** |
| **43 Acceptance Criteria (`AC-OG-01..26`, `AC-NA-01..17`) & Cross-Doc Sync** | Exact 1:1 presence of all `26` `AC-OG` + `17` `AC-NA` IDs verified across `#50`, `#51`, `ADR-0017`, and Master Plan; all 8 upstream GDDs, all 8 synced UX specs (Esc priority ladder, `Δ (4s)`, `8`-key `"frontend"`, `Biography` tab order, `Z1a` `y=78/90`, `Friendly >= 30`), `systems-index.md`, and `entities.yaml` match cleanly (excluding the specific P0/P1/P2/P3 items listed above). | **CLEAN** *(subject to P1-1, P1-5)* |
