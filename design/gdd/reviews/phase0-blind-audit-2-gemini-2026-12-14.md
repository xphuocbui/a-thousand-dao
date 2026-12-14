# Phase 0 Living World Design Package — Independent Blind Cold-Eyes Review (Gemini 4 Neon — High)

> **Date:** 2026-12-14
> **Reviewer:** Independent Blind Cold-Eyes Review Sub-Agent (Gemini 4 Neon, High)
> **Scope:** All 5 Phase 0 Tracks (`#50` Observer & God Mode, `#51` All-Agent NPC Agency & Emergent Arcs, UX Specs vs Art Bible, `ADR-0017` + Amended ADRs + `architecture.md` + Master Plan, Cross-Doc Consistency / 8 Substantive Upstream GDDs / 11 Back-Link GDDs / `entities.yaml` / `systems-index.md`), audited cold from first principles directly against live GDScript (`src/`), JSON data (`assets/data/`), `design/art/art-bible.md`, and `native/godot-cpp/gdextension/extension_api-4-7.json`.
> **Blindness Compliance:** Zero reads/listings/searches inside `design/gdd/reviews/` or `production/session-state/`; zero `git log` / `git diff` / `git show` calls.

---

## Executive Summary Table

| Track | Audit Scope | Verdict | P0 | P1 | P2 | P3 |
|---|---|---|---:|---:|---:|---:|
| **Track 1** | GDD `#50` — Observer & God Mode (`design/gdd/observer-god-mode.md`) | **CONCERNS / NEEDS REVISION** | 0 | 2 | 2 | 0 |
| **Track 2** | GDD `#51` — All-Agent NPC Agency & Emergent Arcs (`design/gdd/npc-agency-and-arcs.md`) | **CONCERNS / NEEDS REVISION** | 0 | 1 | 1 | 0 |
| **Track 3** | UX Specs (`design/ux/observer-and-chronicle.md` + `hud.md`, `character-sheet.md`, `person.md`, `province-panel.md`, `fight-screen.md`) vs `design/art/art-bible.md` | **CONCERNS / NEEDS REVISION** | 0 | 1 | 1 | 0 |
| **Track 4** | Architecture & Master Plan (`ADR-0017`, `ADR-0007` / `ADR-0011` / `ADR-0014` 2026-12-14 amendments, `architecture.md`, `production/plans/living-world-observer-god-mode.md`) | **CONCERNS / NEEDS REVISION** | 0 | 1 | 2 | 3 |
| **Track 5** | Cross-Doc Consistency, 8 Substantive + 11 Back-Link Upstream GDDs, `design/registry/entities.yaml` (`registry.sh validate`: 751 entries, 0 errors), `design/gdd/systems-index.md` | **PASS / APPROVED** *(1 P3 nit; P1-1 & P1-2 propagate 1-line syncs into `entities.yaml` & `time-and-turn.md`)* | 0 | 0 | 0 | 1 |

`P0: 0 | P1: 5 | P2: 6 | P3: 4 (Total: 15)`

### Verified Sound Foundations (Code-Confirmed)
Before detailing the open defects, the bulk of the Phase 0 package is unusually well-engineered and verified directly against the live codebase:
- **Economy & Conservation:** `MoneyLedger` (`src/gameplay/economy/money_ledger.gd:56-92, 261-309, 477-489`) matches Formula B / Formula H verbatim (`gap = (M_now - M_start) - (sum(minted) - sum(burned) - player_net)`), supports cause-keyed `mint(..., "divine")` / `burn(..., "divine")`, and `WorldMoney.settle_death` (`src/gameplay/economy/world_money.gd:2064-2068`) already routes player-heir inheritances cleanly to `MoneyLedger.PLAYER`.
- **Rating Pipeline Determinism:** Option A's 2-slot `X → X + 2` `_roll_ratings()` pipeline aligns cleanly with `game_session.gd:1538, 1636, 12874-12879`, `rating_service.gd:785-993` (`budget = 0` suppresses panels/pairs while `_MarketAuctions.plan_batch_mirrors` populates `b.mirrors`), and `market_auctions_bidding.gd:412-522`.
- **World Scale & Data Counts:** Live JSON data matches every cited count exactly — `world_continent.json` (`1,494` places, `670` routes, `654` on-network, `840` off-network, `min_density = 0.3`), `world_history.json` (`1,011` events, `50` active + `11` fallen sects, `34` legendary items, `2,014` people / `1,851` living), `cast_life_events.json` (`max_scenarios_per_season = 2`, `max_courtships_per_season = 1`, `246` featured cast, `154` scenarios), and `ui_hud.json` (`Friendly >= 30`, `top_bar_height = 56`, `compact_below = [1600, 900]`).
- **Godot 4.7.1 API Compatibility:** `native/godot-cpp/gdextension/extension_api-4-7.json` confirms `PackedFloat32Array`, `PackedInt32Array` (and correctly rejects non-existent `PackedInt16Array`), `FoldableContainer`, `Control.focus_behavior_recursive` / `mouse_behavior_recursive`, `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF=0`, `LIVE_POLITE=1`, `LIVE_ASSERTIVE=2`), `DisplayServer.accessibility_should_reduce_animation() -> int32`, and `InputEvent.DEVICE_ID_KEYBOARD = 16` / `DEVICE_ID_MOUSE = 32`.
- **Registry, Back-Links & AC Parity:** `bash .agents/scripts/registry.sh validate` passes cleanly (`751` entities, `0` duplicates, `0` unknown TRs, `0` missing paths, `0` status/layout errors); all `8` substantive upstream GDDs and all `11` bidirectional back-link GDDs are updated; all `43/43` ACs (`AC-OG-01..26`, `AC-NA-01..17`) trace 1:1 across GDDs, `ADR-0017`, and the Master Plan.
- **Art Bible & Accessibility:** Double focus ring (`#E8D9B5` outside, `#2B2118` inside), painted `128×128` RGBA `assets/icons/ui/` chrome standard (§7.17 / §8.7), cinnabar final-commit restriction (§4), `<= 2 flashes/s` rolling rate-limiter, `Space` `_input()` pre-`ui_accept` safety with non-destructive toggle pass-through, and canonical `Esc` priority ladder match `design/art/art-bible.md` and `design/ux/hud.md`.

---

## Detailed Findings

### P0 — Blockers

None.

---

### P1 — Must-Fix (Blocks Phase 0 Exit & `ADR-0017` Acceptance)

#### [P1-1] Track 2 (cross-doc: `#50`, `#51`, `ADR-0017`, `ADR-0011`, `ADR-0014`, Master Plan, `entities.yaml`) — `WorldDB.peek_record("people", pid)` Is NOT Zero-Flush; It Explicitly Flushes Deferred `_s2_age`
- **Locations:**
  - `design/gdd/npc-agency-and-arcs.md:27, 454`
  - `design/gdd/observer-god-mode.md:71, 389`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:169, 195, 226, 341, 422, 500, 518, 545, 567`
  - `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:403, 433`
  - `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:426`
  - `production/plans/living-world-observer-god-mode.md:27, 83, 139, 143, 173, 423`
  - `design/registry/entities.yaml` (`person_observer_agency_fields` notes)
- **Code Evidence:** In `src/gameplay/world/world_db.gd:1967-1994`:
  ```gdscript
  func _fetch_record(table: String, record_id: String, mark_dirty: bool) -> Dictionary:
      var tbl: Variant = _tables.get(table)
      if tbl is Dictionary:
          var rec: Variant = (tbl as Dictionary).get(record_id)
          if rec is Dictionary:
              if table == "people":
                  ...
                  if _slots_on and (mark_dirty or _any_age_dirty):
                      var sl_v: Variant = _person_slot.get(record_id)
                      if sl_v != null:
                          var sl: int = int(sl_v)
                          if _any_age_dirty:
                              sync_age_slot(sl)
                          if mark_dirty and _s2_soa_ready:
                              mark_s2_dirty_slot(sl)
              return rec as Dictionary
      return {}

  ## Read-only record lookup by id, or an empty Dictionary (flushes deferred age without dirtying SoA/colony).
  func peek_record(table: String, record_id: String) -> Dictionary:
      return _fetch_record(table, record_id, false)
  ```
- **Problem:** All seven Phase 0 artifacts mandate mutating `observer_watched` via `WorldDB.peek_record("people", pid)` specifically as a **"zero-flush write rule"** to prevent S2 deferred `_s2_age` writeback side effects, and Story 1.1b's `observer_readonly_isolation_test.gd` explicitly asserts `"toggling observer_watched via WorldDB.peek_record('people', pid) triggers zero S2 flush"`. In reality, `peek_record("people", pid)` calls `sync_age_slot(sl)` whenever `_any_age_dirty == true`, mutating `d_rec["age"] = _s2_age[sl]`, potentially setting `d_rec["aged_old"] = true`, and clearing `_s2_age_dirty[sl] = 0`. An implementer following the spec verbatim will fail the Story 1.1b zero-flush test, while modifying `peek_record()` to stop flushing ages would break shipped callers that rely on `peek_record()` returning current ages.
- **Concrete Fix:** Replace `db.peek_record("people", pid)` for `observer_watched` toggling across all affected docs with a dedicated truly non-flushing `WorldDB` accessor — either `WorldDB.set_person_flag_raw(pid: String, key: String, val: Variant)` (operating directly on `_tables["people"].get(pid)` without calling `sync_age_slot`, `mark_s2_dirty`, or `mark_hook_dirty`) or reading directly through shipped `db.table_view("people").get(pid)` (`world_db.gd:1957`). Additionally specify that `WorldTicker.sim_projection_hash(db)` hashes canonical logical ages (combining `_s2_age[sl]` when `_s2_age_dirty[sl] == 1` without mutating live dictionaries) so deferred-age flush timing never causes spurious projection-hash mismatches.

---

#### [P1-2] Track 1 (cross-doc: `time-and-turn.md`, `ADR-0017`, Master Plan) — `_pass_world_only_season()` Omits Pre-Tick `MarketAuctions.auto_resolve_open_auctions()`, `_EventStore.expire_flags()`, and `_MarketPavilion.tick_manual_leaks()`, Permanently Orphaning Already-`"open"` Auctions on Detach
- **Locations:**
  - `design/gdd/observer-god-mode.md:33, 42-46, 144-148`
  - `design/gdd/time-and-turn.md:252-258`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:97, 300-302`
  - `production/plans/living-world-observer-god-mode.md:101`
- **Code Evidence:**
  - `src/gameplay/session/game_session.gd:1471-1484`: `_MarketAuctions.auto_resolve_open_auctions(gd, db, auc_money, player, season_index(), seed_value, builds)` executes inside `_pass_season()` strictly **before** `season += 1` and `WorldTicker.tick()`.
  - `src/gameplay/session/game_session.gd:1509-1511, 1608-1611`: `_EventStore.expire_flags(db, s_idx)`, `event_engine.end_of_season_cleanup(year, season)`, and `_MarketPavilion.tick_manual_leaks(gd, db, year, season, seed_value)` execute inside `_pass_season()`, NOT inside `WorldTicker.tick()` or `SessionSuccession.advance_world_only()` (`src/gameplay/session/session_succession.gd:1788-1802`).
  - `src/gameplay/economy/market_auctions_clearing.gd:199, 254-255`: `MarketAuctions.tick_world_season()` (called inside `WorldTicker.tick()`) only transitions `"announced"` auctions with `fire_season == s_abs` to `"open"` and resolves them when `player_id == ""`. It **never** sweeps auctions that were already transitioned to `status == "open"` during a preceding mortal/possessed season.
- **Problem:** If a player in `MORTAL_PLAY` or `POSSESSED_SANDBOX` invokes Mid-Run Detach (`enter_observer_mode("detach")`) or `detach_to_observer()` during a season `T` where one or more auctions are already in `status == "open"` (`fire_season == T`), stepping the Observer Clock via `_pass_world_only_season()` (built on `SessionSuccession.advance_world_only()`) skips `auto_resolve_open_auctions()`. Those `"open"` auctions remain stuck in `status == "open"` **indefinitely**, permanently trapping all consigned items (including unique legendary artifacts) and escrowed lots outside the world economy. Likewise, world-scoped event flags never expire (`_EventStore.expire_flags`) and pavilion manual leaks freeze (`_MarketPavilion.tick_manual_leaks`).
- **Concrete Fix:** Specify the complete world-side season sequence for `GameSession._pass_world_only_season()` in `observer-god-mode.md` Rule 1, `time-and-turn.md` Rule 13b, `ADR-0017` §1.3, and Master Plan Story 1.0:
  1. **Pre-advance cleanup (before `season += 1`):** If `db.count(WorldEconomy.TABLE) > 0 and db.count(_MarketAuctions.TABLE) > 0`, call `_MarketAuctions.auto_resolve_open_auctions(gd, db, MoneyLedger.new(db, null), null, season_index(), seed_value, builds)` (note `resolve_auction_npc_only` already supports `player == null`, `market_auctions_clearing.gd:255`).
  2. **Clock rollover & world housekeeping:** Advance `(season, year)`, run `_EventStore.expire_flags(db, season_index())` and `event_engine.end_of_season_cleanup(year, season)` (skipping player-only `_yearly()` and player event prompts).
  3. **Ratings & World Tick:** Run `_roll_ratings()`, `ticker.tick(rng, year, season)`, `_MarketPavilion.tick_manual_leaks(gd, db, year, season, seed_value)` (when `LEAK_WORLD_RECORD` exists), and `_start_ratings()`.

---

#### [P1-3] Track 1 (cross-doc: `ADR-0017`, Master Plan) — `GodModeOps` Fatal Ops Targeting the Live Possessed Player (`POSSESSED_SANDBOX`) Contradict the Single Player-Death Pipeline
- **Locations:**
  - `design/gdd/observer-god-mode.md:41, 121, 126, 149, 304, 307-308`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:88, 113, 135, 142-143, 148`
  - `production/plans/living-world-observer-god-mode.md:25, 225-226`
- **Code Evidence:** `SessionSuccession.end_life()` (`src/gameplay/session/session_succession.gd:170-405`) manages live `s.player` death settlement (cancelling `sealing_job`, `_settle_player_purse()` from `s.player.linh_thach`, `GreatProjects.on_player_death`, `_release_dead_player_companions`, `InteractionService.on_player_death`, `s.quests.on_player_death`, `s.player = null`), whereas `WorldTicker.npc_death()` (`src/gameplay/world/world_ticker_demographics.gd:184-254`) settles NPC records in `WorldDB` (`WorldMoney.settle_death` reads `p["linh_thach"]`, which is excluded from `M` while `is_player == true`).
- **Problem:** `#50` Rule 2 and `ADR-0017` §1.1/§1.4 enforce a hard invariant: **`WorldTicker.npc_death()` is NEVER called on a record with `is_player == true`**. Yet `#50` Rule 8 / `AC-OG-24` and `ADR-0017` §2.2 allow `GodModeOps` to target `s.player` in `POSSESSED_SANDBOX`, while Rules 7a/7b and `ADR-0017:142-143, 148` specify that `adjust_lifespan` (dropping remaining lifespan `<= 0`), `trigger_tribulation` (on failure), and `force_duel` (on lethal loss) settle death via `WorldTicker.npc_death()` — without specifying the branch when the victim IS `s.player` (`target_id == s.player.id`). Calling `WorldTicker.npc_death()` on `s.player` corrupts `MoneyLedger` conservation, leaves `s.player` live in memory, skips player quest/sealing/abode cleanup, and fails to transition to `OBSERVER_GOD`.
- **Concrete Fix:** Add an explicit `POSSESSED_SANDBOX` self-target fatality contract across `#50` Rules 7a/7b/8, `ADR-0017` §2.2–2.3, and Master Plan Story 2.1:
  - For `adjust_lifespan` targeting `s.player.id`: if the clamped lifespan drops `<= s.player.age`, route strictly through `SessionSuccession.end_life(s, cause, "", "divine")` (never `WorldTicker.npc_death()`), which executes the single possessed-host death pipeline into `OBSERVER_GOD`.
  - For `trigger_tribulation` and `force_duel`: either route a fatal player outcome through `SessionSuccession.end_life(s, cause, killer_id, cause_key)` (after capturing the `"authoritative"` replay descriptor for `force_duel`) OR explicitly reject `s.player.id` as a target of `force_duel` / `trigger_tribulation` in `POSSESSED_SANDBOX` with a localized error (`"Detach to Observer Mode first, or resolve combat/tribulation directly in mortal play"`).

---

#### [P1-4] Track 4 (cross-doc: `#50`, `ADR-0014`, Master Plan, `entities.yaml`) — `SessionSuccession.hydrate_player_from_record()` Unconditionally Setting `new_p.linh_thach = 0` Wipes Purses in Marketless Worlds Under Shipped `_promote_heir_purse()`
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:119, 355, 506, 552`
  - `design/gdd/observer-god-mode.md:139, 237, 395`
  - `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:424`
  - `production/plans/living-world-observer-god-mode.md:237, 239`
  - `design/registry/entities.yaml` (`divine_ledger_gap` notes)
- **Code Evidence:**
  - `src/gameplay/character/character.gd:1487`: `Character.from_dict(d)` copies `c.linh_thach = _as_int(d, "linh_thach", 0)`.
  - `src/gameplay/session/session_succession.gd:751-753, 1132-1138`:
    ```gdscript
    var new_p := Character.from_dict(heir_rec.duplicate(true))
    new_p.is_player = true
    _promote_heir_purse(s, new_p, heir_id)
    ...
    static func _promote_heir_purse(s: Object, new_p: Character, heir_id: String) -> void:
        if s == null or s.db == null or new_p == null or heir_id == "":
            return
        if s.db.count(WorldEconomy.TABLE) <= 0:
            return
        s.db.sync_purse(heir_id)
        new_p.linh_thach = 0
    ```
- **Problem:** `ADR-0017:355` and Master Plan `:237` specify that the shared helper `SessionSuccession.hydrate_player_from_record(s, pid)` (called by **both** `succeed_heir()` and `possess_npc()`) sets `new_p.is_player = true`, `new_p.alive = true`, and **`new_p.linh_thach = 0`**, and then relies on the shipped `_promote_heir_purse()` pattern to transfer the purse. Because `_promote_heir_purse()` returns early on `if s.db.count(WorldEconomy.TABLE) <= 0: return`, unconditionally zeroing `new_p.linh_thach = 0` inside `hydrate_player_from_record()` silently wipes both heir and possessed NPC purses to `0` on any marketless test world or minimal unit fixture (`WorldEconomy.TABLE == 0`), regressing `succeed_heir()` as well as `possess_npc()`.
- **Concrete Fix:** Keep `hydrate_player_from_record(s, pid)` responsible only for `Character.from_dict(rec.duplicate(true))` + `new_p.is_player = true` + `new_p.alive = true`, and centralize purse handoff inside parameterized `_promote_heir_purse(s, new_p, pid, cause_transfer, cause_round)`:
  - When `s.db.count(WorldEconomy.TABLE) > 0`: zero `new_p.linh_thach = 0` and transfer `floor(npc_bal)` via `MoneyLedger.new(s.db, new_p)` + route `< 1.0` dust (`cause_round`) before `rec["is_player"] = true` (exactly as shipped `session_succession.gd:1138-1152` already does).
  - When `s.db.count(WorldEconomy.TABLE) <= 0`: sync purse, set `new_p.linh_thach = int(floor(maxf(0.0, float(rec.get("linh_thach", 0.0)))))`, and zero `rec["linh_thach"] = 0.0` so both market-enabled and marketless worlds preserve `new_p.linh_thach == floor(P)` with zero double-counting.

---

#### [P1-5] Track 3 — Auto-Docked `Z1a` Pause Pill (`y = 60..96 px`, Viewport-Centered) Collides Directly With Shipped `Z6` Panel Top (`y = 80 px`) at `1280×720`
- **Locations:**
  - `design/ux/observer-and-chronicle.md:62, 105, 403, 645, 662`
  - `design/ux/hud.md:213`
- **Code Evidence:** In `src/ui/greybox/map_screen.gd:1315-1321`:
  ```gdscript
  func _anchor_z6(c: Control) -> void:
      c.set_anchors_preset(Control.PRESET_LEFT_WIDE)
      c.anchor_right = 0.33
      c.offset_left = 16
      c.offset_top = 80
      c.offset_bottom = -134
      add_child(c)
  ```
- **Problem:** `observer-and-chronicle.md:105, 403` anchors the auto-docked `Z1a` resume pill (`[⏸ Season Paused · 11 triggers ▾] [Resume ▶]`, `36 px` tall, `~280–320 px` wide) at `y = top_bar_height + 4 = 60 px` (`y = 60..96 px`) **"centered on viewport"** (`x ≈ 490..790 px` at `1280×720`). Because `Z6` starts at `offset_left = 16`, `offset_top = 80 px` and spans `x = 16..810 px` (`794 px` wide with Drawer closed) or `x = 16..556 px` (`540 px` clamped with Drawer open), the viewport-centered `Z1a` pill physically overlaps `Z6`'s top bar across `y = 80..96 px` (`300×16 px` overlap with Drawer closed; `66×16 px` overlap even with `Z6` clamped to `540 px`)! This violates `hud.md:213` (*"`Z1a` centred in the space between `Z6`'s width and `Z2`"*) and makes `obs-02-topbar-720p-arbitration` (`observer-and-chronicle.md:645, 662`: *"Automated rect-overlap assertion == 0 across Z1, Z1a, Z2, Z3, Z4, Z6, Drawer"*) mathematically impossible as specified.
- **Concrete Fix:** Anchor the auto-docked `Z1a` resume pill **centered inside the open live-map corridor** `[Z6_right + 8, right_dock_left - 8]` (matching `hud.md:213`'s existing `Z1a` corridor rule, and staying left of the date cartouche overhang or at `y = top_bar_height + alert_row_gap = 62 px`) and compact its label to `<= 240 px` (e.g. `[⏸ 11 ▾] [▶]`) whenever the live-map corridor is `< 360 px`. At `1280×720`:
  - `Z6 (540 px) + Drawer (340 px) + Z2 slim (52 px)` → live map corridor is `x = 564..864 px` (`300 px` wide) → compact pill sits cleanly at `x = 594..834 px`, `y = 62..98 px` with **strictly `0 px` overlap** against `Z6`, `Drawer`, `Z2`, and the `Z1` date cartouche (`x >= 1022 px`).
  - `Z6 (794 px) + Drawer closed + Z2 (104 px)` → live map corridor is `x = 818..1152 px` (`334 px` wide), clamped left of the cartouche (`x <= 1014 px` = `196 px` clear width, or `y = 74..110 px` below the `12 px` cartouche overhang) → compact pill (`<= 180 px`) fits with **strictly `0 px` overlap**.

---

### P2 — Should-Fix / Improvements

#### [P2-1] Track 4 (`ADR-0017`, Master Plan Story 1.0) — Incomplete `session_persistence.gd` Null-Player Line Checklist & Reload-Mid-Stride `_start_ratings()` Guard
- **Locations:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:99`; `production/plans/living-world-observer-god-mode.md:98`
- **Code Evidence:** `src/gameplay/session/session_persistence.gd` dereferences `pid` / `raw_player_rec` / `s.player` in **7 additional lines** beyond the cited `L43, L122, L176, L248, L316-369`:
  - `L409`: `if not loaded_db.has_record("people", pid):`
  - `L485-486`: `migrate_and_sanitize_talismans(s, data, pid, load_warnings)` and `s.player = Character.from_dict(s.db.get_record("people", pid))`
  - `L500-503`: `raw_player_rec.has("has_edge")`, `s.player.has_edge`, `s.player.season_time_used`
  - `L517`: `s.player.birth_mode`
  - `L548`: `if not s.life_over and s.player.alive:`
  - `L599-606`: `"Loaded %s — %s, %s." % [s.player.name, s.gd.realm_label(s.player.realm_index, s.player.stage), s.clock_label()]`
  - Additionally, at **`L594-598`**, when an Observer save intentionally persisted `"rating_current": {}` on a non-stride season with `_rating_batch == null`, `else: s._start_ratings()` runs on load. If a between-tick God-Mode forced auction or config change occurred between save and reload, re-planning on load can perturb `_rating_batch` relative to the continuous run (`AC-OG-07`).
- **Concrete Fix:** Add `L409, L485-486, L500-518, L548, L594-606` to the Story 1.0 audit list in `ADR-0017:99` and Master Plan `:98`, and specify that in `load_dict()` when `s.is_observer_mode() and data.has("rating_current") and current_ratings_dict.is_empty()`, `s._rating_batch` remains `null` rather than calling `s._start_ratings()`.

---

#### [P2-2] Track 1 (cross-doc: `ADR-0017`, Master Plan) — Between-Tick `GodModeOps` NPC Deaths Leave Stale Living Ties Until Next Season Unless `TieTick.run()` Runs Immediately
- **Locations:** `design/gdd/observer-god-mode.md:121, 126, 308`; `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:142-143, 148`; `production/plans/living-world-observer-god-mode.md:225-226`
- **Code Evidence:** `WorldTicker.npc_death()` (`src/gameplay/world/world_ticker_demographics.gd:236-247`) calls `TieTick.enqueue(...)` but does **not** invoke `TieTick.run()`. By contrast, `SessionSuccession.end_life()` (`src/gameplay/session/session_succession.gd:319`) calls `TieTick.run(s.gd, s.db, s.season_index())` immediately so dead ties and inheritances resolve synchronously.
- **Problem:** If God Mode kills an NPC between ticks (`force_duel`, `adjust_lifespan`, `trigger_tribulation`) and the player immediately inspects survivors' ties, invokes `edit_tie` (`dao_lu` check against the deceased spouse), or triggers a follow-up op before stepping a season, stale living ties persist until next season's `S8b`.
- **Concrete Fix:** Specify that `GodModeOps` invokes `TieTick.run(s.gd, s.db, s.season_index())` immediately after any between-tick `WorldTicker.npc_death()` (mirroring `session_succession.gd:319` and `edit_tie`'s off-tick flush).

---

#### [P2-3] Track 2 (cross-doc: `entities.yaml`, `ADR-0017`, Master Plan) — Formula C `hub_cost_matrix` Divides Sea-Lane `"lane"` Routes by `v_road = 54` Instead of `v_sea = 90`
- **Locations:** `design/gdd/npc-agency-and-arcs.md:60, 197, 213`; `design/registry/entities.yaml` (`travel_seasons`); `production/plans/living-world-observer-god-mode.md:276`
- **Code Evidence:** `assets/data/world_continent.json` contains **`36` `"lane"` (sea lane)** routes (`48` trunk, `192` road, `36` lane, `394` track = `670` total). Shipped `ContinentData.trip_seasons()` (`src/gameplay/world/continent_data.gd:104-109`) divides `"lane"` edges by `travel.speed.sea` (`90` tiles/season) and `"road"`/`"trunk"`/`"track"` edges by `travel.speed.road` (`54` tiles/season).
- **Problem:** `#51` Formula C defines `hub_cost_matrix[i][j] = (sum of route.cost along shortest road path) / v_road` uniformly, making sea-lane NPC trips `1.67×` slower than `travel-map.md` Formula D and `ContinentData.trip_seasons()`.
- **Concrete Fix:** Define `hub_cost_matrix[i][j]` as the shortest-path sum of per-edge `ContinentData.trip_seasons(route, travel)` (`route.cost / (v_sea if route.kind == "lane" else v_road)`), keeping identical `~3.3 MiB` RAM and `< 30 ms` build while matching `travel-map.md` Formula D 1:1.

---

#### [P2-4] Track 1 (cross-doc: `observer-and-chronicle.md`, `ADR-0017`) — `qi_mult_divine` Reset-to-`1.0×` Floor Semantics on `place_base_density < 0.1` & Centralized `LandQi` Helper
- **Locations:** `design/gdd/observer-god-mode.md:282-297, 394`; `design/ux/observer-and-chronicle.md:475`; `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:151`
- **Code Evidence:** `src/gameplay/world/talent_place.gd:85-90` reads `var d4: float = float(place.get("density", 1.0))` directly (applying the `0.1` floor only later in `raw_i = root_i * max(q_i, 0.1)`). While all 1,494 shipped places have `density >= 0.3`, `AC-OG-13` explicitly tests `place_base_density = 0.0`.
- **Problem:** Under Formula D (`clamped_qi_density = qi_mult_divine * max(0.1, place_base_density)`), if `[Reset to 1.0×]` writes `qi_mult_divine = 1.0` instead of deleting the optional `qi_mult_divine` key, resetting a `0.0`-density place changes its `d4` from `0.0` to `0.1` instead of restoring the authored baseline.
- **Concrete Fix:** Define a single helper `LandQi.effective_base_density(place: Dictionary) -> float` (used by `TalentPlace`, `GameSession`, and `GameQuery`) returning `float(place.get("density", 1.0))` unchanged when `qi_mult_divine` is absent, and `clampf(float(place["qi_mult_divine"]), qi_mult_min, qi_mult_max) * maxf(0.1, float(place.get("density", 1.0)))` when present; specify that `[Reset to 1.0×]` erases `place["qi_mult_divine"]`.

---

#### [P2-5] Track 3 (`observer-and-chronicle.md`, `hud.md`) — Global `Enter` Step Hotkey Risk Over Unfocused `Z6`/Drawer Regions & Hardcoded `4 px` vs `alert_row_gap = 6 px`
- **Locations:** `design/ux/observer-and-chronicle.md:62, 105, 240, 253, 403`; `design/ux/hud.md:836, 1007`
- **Code Evidence:** `assets/data/ui_hud.json` defines `alert_row_gap = 6` (`top_bar_height = 56`, `cartouche_overhang = 12`). In `hud.md:837`, mortal `Enter` (End Turn) is restricted strictly to End Turn button, nothing open, or map with no place focused.
- **Problem:** (1) Keeping `Enter` → `Step (+1)` active while non-modal `Z6` windows or the God-Mode Drawer are open means clicking any non-focusable parchment area (which clears `gui_get_focus_owner()`) and pressing `Enter` unexpectedly steps a full season while reading a Biography or composing a decree. (2) `Z1a` hardcodes `top_bar_height + 4 = 60 px` instead of reading `ui_hud.json`'s `alert_row_gap = 6` (`62 px`).
- **Concrete Fix:** Keep `.` (Period) as the always-available single-step hotkey over `Z6`/Drawer, and restrict `Enter` → `Step (+1)` to when focus is on `OC2`, the map, or `null` with no `Z6`/Drawer open (matching `hud.md:837`). Anchor `Z1a` at `y = top_bar_height + alert_row_gap` (`62 px`, config-driven from `ui_hud.json`).

---

#### [P2-6] Track 4 (`production/plans/living-world-observer-god-mode.md`) — Master Plan Stories 1.4, 2.3 & 3.3 Cite Only `assets/data/l10n/` for UI Strings Instead of Tier-1 `assets/l10n/ui/{en,vi}.po`
- **Locations:** `production/plans/living-world-observer-god-mode.md:197, 264, 319, 367`
- **Code Evidence:** Live repo separates Tier-1 UI catalogs (`assets/l10n/ui/en.po`, `assets/l10n/ui/vi.po`) from Tier-2 data overlays (`assets/data/l10n/{en,vi}/`), matching `ADR-0010`, `architecture.md:115`, and `observer-and-chronicle.md:625`.
- **Concrete Fix:** List both `assets/l10n/ui/{en,vi}.po` (UI chrome, buttons, tooltips, modals, errors) and `assets/data/l10n/{en,vi}/` (data-file overlays for `observer_mode`, `npc_agency`, `npc_emergent_arcs`) explicitly in Stories 1.4, 2.3, 3.3, and 4.2.

---

### P3 — Minor Polish / Nits

#### [P3-1] Track 4 (`ADR-0017:35, 37, 469, 541`) — Upstream GDD Amendment Count Says `"7"` and Omits `#44 Power Rankings`
- **Locations:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:35, 37, 469, 541`
- **Detail:** Lists `"all 7 upstream GDDs (#1, #4, #5, #12, #28, #32, #43)"` even though `#44 Power Rankings` (`design/gdd/power-rankings.md`) was substantively amended on `2026-12-14` for Option A Observer rating cadence and is counted as the 8th substantive upstream GDD in `production/plans/living-world-observer-god-mode.md:5, 52, 64` (and listed in `ADR-0017:573`).
- **Concrete Fix:** Update `"7"` → `"8"` and add `#44` (`power-rankings.md`) at `ADR-0017:35, 37, 469, 541`.

#### [P3-2] Track 4 (`production/plans/living-world-observer-god-mode.md:18, 481`) — Registry Count Says `750` Instead of Live `751`
- **Locations:** `production/plans/living-world-observer-god-mode.md:18, 481`
- **Evidence:** `bash .agents/scripts/registry.sh validate` reports **`751`** entities (`0` errors).
- **Concrete Fix:** Update `750` → `751` at lines 18 and 481.

#### [P3-3] Track 4 (`ADR-0017:25, 27`) — Stale `NOT VERIFIED` / `NOT SOURCEABLE` Tags for Already-Verified Godot 4.7.1 APIs
- **Locations:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:25, 27`
- **Evidence:** `docs/architecture/architecture.md:20` confirms Probe #4 already verified `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF=0`, `LIVE_POLITE=1`, `LIVE_ASSERTIVE=2`), and `native/godot-cpp/gdextension/extension_api-4-7.json` confirms `DisplayServer.accessibility_should_reduce_animation() -> int32` and `PopupMenu.search_bar_enabled`.
- **Concrete Fix:** Mark symbol existence as verified via Probe #4 / `extension_api-4-7.json` and narrow the Story 2.3 probe description to runtime focus/visual/diacritic behavior.

#### [P3-4] Track 5 (`design/gdd/regional-economy-trade.md:543`) — Expanded Formula H Prose Omits `burn_possess_rounding`
- **Locations:** `design/gdd/regional-economy-trade.md:543`
- **Detail:** `observer-god-mode.md:230` and `entities.yaml` (`divine_ledger_gap`) list `"possess_rounding"` among `burned[...]` causes, while `regional-economy-trade.md:543` enumerates the older burn cause list (`burn_works .. burn_heirless`, `divine_sink`) before stating the exact `sum(burned)` equation.
- **Concrete Fix:** Add `− burn_possess_rounding` (or note `"and fractional rounding burns"`) in the expanded Formula H line at `regional-economy-trade.md:543`.

---

## Phase 0 Readiness Verdict

**HOLD**

**Rationale:** Zero `P0` architectural or mathematical blockers remain — the overall design, `MoneyLedger` conservation, Option A speed-invariant rating pipeline, Godot 4.7 API usage, Art Bible compliance, and cross-doc/registry alignment (`751` entries, `0` errors) are strong. However, **5 concrete code-verified `P1` defects** (non-zero-flush `WorldDB.peek_record("people", pid)`, orphaned `"open"` auctions in `_pass_world_only_season()`, `GodModeOps` self-target fatality contradiction in `POSSESSED_SANDBOX`, marketless purse wipe in `hydrate_player_from_record()`, and `Z1a`-over-`Z6` pixel collision at `1280×720`) violate the Gate 0.4 `0 P0 / 0 P1` exit bar and must be resolved across the Phase 0 docs before Gate 0.5 (`/architecture-decision accept ADR-0017`) and Phase 1 Story 1.0 coding begin.
