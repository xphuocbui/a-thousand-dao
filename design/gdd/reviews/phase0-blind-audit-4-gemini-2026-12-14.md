# Phase 0 Blind Audit #4 — Systems #50 (Observer & God Mode) and #51 (All-Agent Tiered NPC Agency & Emergent Arcs)

- **Audit Date:** 2026-12-14
- **Auditor:** Independent Review Sub-Agent (cold-eyes, live-code-verified)
- **Scope Audited:**
  - Primary GDDs: `design/gdd/observer-god-mode.md` (`#50`), `design/gdd/npc-agency-and-arcs.md` (`#51`)
  - Architecture & ADRs: `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (`Proposed`), `docs/architecture/adr-0007-frontend-block-in-saves.md`, `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md`, `docs/architecture/adr-0014-world-scale-and-simulation-budget.md`, `docs/architecture/architecture.md`
  - UX Specs & Art Bible: `design/ux/observer-and-chronicle.md`, `design/ux/hud.md`, `design/ux/character-sheet.md`, `design/ux/person.md`, `design/ux/province-panel.md`, `design/ux/fight-screen.md`, `design/ux/game-menu.md`, `design/ux/outliner.md`, `design/art/art-bible.md`
  - Master Plan, Registry & Index: `production/plans/living-world-observer-god-mode.md`, `design/registry/entities.yaml`, `design/gdd/systems-index.md`
  - Substantively Amended Upstream GDDs: `design/gdd/living-world-tick.md`, `design/gdd/power-rankings.md`, `design/gdd/time-and-turn.md`, `design/gdd/save-load.md`, `design/gdd/regional-economy-trade.md`, `design/gdd/achievements.md`, `design/gdd/codex-karmic-carryover.md`, `design/gdd/game-concept.md`
  - Live Codebase & Engine Pin: `src/`, `assets/data/`, `tests/unit/ui/ui_frontend_rule_test.gd`, `docs/engine-reference/godot/{VERSION,breaking-changes,deprecated-apis,current-best-practices}.md`

---

## 1. Executive Verdict & Summary

**Executive Verdict:** **`NEEDS REVISION`** *(before accepting `ADR-0017`)*

The architectural core of the Phase 0 package is strong: Option A speed- and pause-invariant determinism, the 2-slot `X → X + 2` rating/auction-mirror pipeline, `SAVE_VERSION = 3` backward compatibility, `WorldDB.set_person_flag_raw` zero-age-flush watching, compact `~3.3 MiB` hybrid travel routing, Godot 4.7 API compliance, and `43/43` AC traceability (`AC-OG-01..26`, `AC-NA-01..17`) all hold up against the live codebase.

However, cold-eyes verification against shipped GDScript files surfaced **2 P0 blockers** and **5 P1 must-fix defects** that will cause real runtime bugs, silent `MoneyLedger` conservation breaks, broken Formula E parity, ignored `qi_mult_divine` edits, dead forced crises before Year 1250, broken `POST_DEATH_OBSERVER` loads, or missing `MapKnowledge` on Possession if `ADR-0017` is accepted as-is. All 7 P0/P1 findings are localized, concrete spec-to-code contracts that can be closed cleanly in a single targeted revision pass prior to Gate 0.5 acceptance.

| Severity | Count | IDs |
|---|---:|---|
| **P0 (Critical / Blocker)** | **2** | `P0-1`, `P0-2` |
| **P1 (Major / Must Fix Before Implementation)** | **5** | `P1-1`, `P1-2`, `P1-3`, `P1-4`, `P1-5` |
| **P2 (Moderate / High-ROI Polish)** | **4** | `P2-1`, `P2-2`, `P2-3`, `P2-4` |
| **P3 (Minor / Recommendation)** | **3** | `P3-1`, `P3-2`, `P3-3` |
| **Total** | **14** | `P0-1..2`, `P1-1..5`, `P2-1..4`, `P3-1..3` |

---

## 2. Detailed Findings

### P0 — Critical / Blocker

#### `P0-1` — Direct Contradiction & Non-Existent Live-Code Schema in `#51` Formula E Predicates vs. `ADR-0017` and Shipped `WorldDB` / `Ties` / `traits.json`
- **Locations:**
  - `design/gdd/npc-agency-and-arcs.md:32, 272–279, 373, 381`
  - Contradicts `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:233–238`
- **Live-Code Evidence:**
  1. **`is_active_prodigy` (`npc-agency-and-arcs.md:277`):** Defines `float(p.get("age", 999.0)) < 80.0 and (int(p.get("realm_index", 0)) >= 2 or int(p.get("root_quality", 0)) >= 4 or "prodigy" in p.get("traits", []))`.
     - `root_quality` does **not** exist on `people` records or `Character` (roots are stored in `linh_can: {elements, purities, variants}`).
     - NPC traits live in `npc_traits: Dictionary`, **not** `traits: Array`.
     - `"prodigy"` does **not** exist among any of the `176` trait IDs in `assets/data/traits.json`.
     - Meanwhile, `ADR-0017:236` defines `is_active_prodigy` completely differently as `bool(p.get("evergreen_prodigy", false))` (verified at `src/gameplay/world/evergreen_world_cycles.gd:2436`) OR `p.id` in an active `prodigy_wave` cycle's `prodigy_ids` inside `world:w_evergreen_cycles.active_cycles` (verified at `evergreen_world_cycles.gd:2505`).
  2. **`has_strong_tie` (`npc-agency-and-arcs.md:32, 278`):** Defines `any tie t in db.ties_of(pid) with kind in {"dao_lu", "ket_nghia", "su_do", "blood_feud"} or abs(float(t.get("strength", 0.0))) >= 50.0`.
     - In live `src/gameplay/relationships/ties.gd:7–14`, tie records have **no** top-level `kind` or `strength` fields and no `"blood_feud"` key; they use `{pin: {kin, ket_nghia, dao_lu, companion, su_do}, feud: {holder_id: ...}, soft: {kind: "friend"|"rival"|"enmity", s: 0..10000}, debt}`.
     - `ADR-0017:237` matches the live schema (`db.ties_of_any(p.id)`, `pin.dao_lu`, `pin.ket_nghia`, `pin.su_do`, non-empty `feud`, live `soft` `rival`/`enmity` with decayed strength `> 0`), directly contradicting `#51:278`.
  3. **`has_strong_mortal_player_tie` (`npc-agency-and-arcs.md:279`):** Uses the same fictional `kind` schema and fictional `attitude_to_player >= 50`, whereas live `people` records store `attitude` (`src/gameplay/world/world_ticker_pruning.gd:156, 331`), `ADR-0017:238` uses `attitude >= 30` (matching shipped `assets/data/ui_hud.json` `"friendly"` band `[30, "friendly"]`) plus `companion`/`kin`, and `#51:390` itself uses `attitude >= 30` (contradicting `#51:279` inside the same file).
  4. **`is_featured_cast` (`npc-agency-and-arcs.md:275`):** References fictional `cast_life_events.featured_cast_set` (the actual JSON key in `assets/data/cast_life_events.json` is `featured_cast`, `246` entries) and omits timed arrivals (`world:w_cast_life.arrived_featured`), whereas `ADR-0017:234` correctly binds to `CastLifeEngine._featured_roster(doc, st)` (`src/gameplay/world/cast_life_engine.gd:489`).
  5. **Formula K (`npc-agency-and-arcs.md:373, 381`):** References `root_quality_bonus` without mapping it to shipped `linh_can` / `TalentPlace.root_factor(gd, p)` (`src/gameplay/world/talent_place.gd:225`).
- **Concrete Impact:** Unresolvable contradiction between the `#51` GDD and `ADR-0017` on the exact boolean predicates that partition all ~5,000+ cultivators into Tier 0/1/2 and must match bit-identically across GDScript and native C++ `world_core`. Implementing `#51`'s table evaluates `false` for all root/trait/tie checks against real `WorldDB` data and breaks GDScript/C++ determinism.
- **Recommended Fix:** Replace `design/gdd/npc-agency-and-arcs.md:32, 272–279` verbatim with `ADR-0017:234–238`'s live-code-verified predicates (`CastLifeEngine._featured_roster(doc, st)`, `evergreen_prodigy` / `prodigy_wave`, `db.ties_of_any` + `pin`/`feud`/`soft`, and `attitude >= 30` + `companion`/`kin`), and define `root_quality_bonus` in Formula K (`#51:373, 381`) from shipped `linh_can` (`TalentPlace.root_factor(gd, p)`).

---

#### `P0-2` — Silent `MoneyLedger` Conservation Break Risk in `GodModeOps` Person Writes Missing Mandatory `WorldDB.sync_purse(pid)` Before `WorldDB.put("people", rec)`
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:145–155, 168–173`
  - `design/gdd/observer-god-mode.md:118–138`
  - `production/plans/living-world-observer-god-mode.md:230–245`
- **Live-Code Evidence:**
  - In `src/gameplay/world/world_db.gd:1696–1698`, `_note_person()` (invoked on every `WorldDB.put("people", record)` at `L1672`) unconditionally executes:
    ```gdscript
    _slot_recs[sl] = record
    _slot_ids[sl] = rid
    _purse_dirty[sl] = 0
    ```
    **without** flushing `_purse_buf[sl]` onto `record["linh_thach"]`.
  - Shipped live callers (`src/gameplay/world/world_ticker_demographics.gd:204, 224, 284` in `npc_death` / `grant`, and `src/gameplay/session/session_succession.gd:1135` in `_promote_heir_purse`) MUST call `db.sync_purse(pid)` strictly **before** calling `db.put("people", rec)`.
  - `ADR-0017` specifies `s.db.sync_purse(pid)` only inside `possess_npc()` (`ADR-0017:127–128`), and omits any `sync_purse(pid)` (or `sync_age(pid)` before `age` reads/edits) invariant across all `GodModeOps` Section 2 person mutators (cultivation/realm, lifespan, traits, items, relocation, sect changes).
- **Concrete Impact:** Executing any non-purse `GodModeOps` edit (e.g., granting a trait, bumping realm, relocating, adjusting lifespan) on an NPC whose seasonal earnings are still deferred in `_purse_buf[sl]` (`_purse_dirty[sl] == 1`) clears `_purse_dirty[sl] = 0` while leaving stale `linh_thach` on the record — silently erasing stones from `M` and failing `MoneyLedger.season_check()` (`|gap| >= 1e-5`, breaking `AC-OG-10` and `#43` Formula H).
- **Recommended Fix:** Add an explicit pre-write contract to `ADR-0017` §2.2 / §2.4, `observer-god-mode.md` Rule 7, and Master Plan Story 2.0/2.1: every `GodModeOps` mutator MUST invoke `s.db.sync_purse(pid)` (and `s.db.sync_age(pid)` when reading/editing `age`) strictly before mutating any `people` record and calling `s.db.put("people", rec)`. Require a unit test in `tests/unit/session/god_mode_ops_test.gd` exercising non-purse edits immediately after `WorldMoney.season()` leaves `_purse_dirty[sl] == 1` and asserting `|gap_w| < 1e-5` and next-tick `|gap| < 1e-5`.

---

### P1 — Major / Must Fix Before Implementation

#### `P1-1` — Incomplete `possess_npc()` Session Initialization vs. Shipped `SessionSuccession.succeed_heir()` (`MapKnowledge`, `home_id`, Market/Residence, Build/Diagram Bootstrap)
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:115, 118, 119, 120–132`
  - `design/gdd/observer-god-mode.md:148–160`
  - `production/plans/living-world-observer-god-mode.md:247–256`
- **Live-Code Evidence:**
  - Compare shipped `SessionSuccession.succeed_heir()` (`src/gameplay/session/session_succession.gd:786–816`) and `GameSession.new_game()` (`src/gameplay/session/game_session.gd:430–442`) against `ADR-0017:120–129`:
    1. **`home_id` fallback (`session_succession.gd:786–787`):** `if new_p.home_id == "": new_p.home_id = new_p.location_id`. Generated NPCs commonly lack `home_id`; without this fallback, `game_session.gd:1446` (`db.get_record("places", player.home_id)`) and `L1604` return `{}`.
    2. **`s.knowledge` initialization (`session_succession.gd:808, 953`):** `s.knowledge = MapKnowledge.start(s.gd, s.db, s.player) if s.db.has_record("world", "w_meta") else null`. In an Observer-born world (`new_game(start_mode="observer")`), `s.knowledge` is `null`; after Detach-then-Possess, `s.knowledge` still belongs to the previous host. Whenever `s.knowledge == null`, `game_session.gd:1369` (`_bill_residence()`), `L1445–1453` (`CaveAbode.season`, `CaveAbode.fade_left`, `MapWorks.upkeep`, `GreatProjects.bill_player_own_ground_upkeep`, `_sect_residence()`), and fog-of-war are **all silently skipped**.
    3. **Residence & local market/pavilion (`session_succession.gd:812, 815–816`):** `s.start_residence()` and `if s.market != null: s._ensure_market_and_pavilion(s.player.location_id)`.
    4. **Starter diagram / Đạo Đồ origin (`session_succession.gd:798–801`):** `if s.player.known_diagrams.is_empty(): s._teach_starter_diagram()` and `if s.player.tree_nodes.is_empty(): s._choose_start("")` (or `BuildGenerator.ensure_build`).
    5. **Transient session state reset:** clearing stale `season_time_used`, `pending_*`, and calling `s._reset_utility_talisman_toggles()` on Possess, and nulling `s.knowledge = null` on Detach / `POST_DEATH_OBSERVER` / `finalize_sandbox_death()`.
- **Concrete Impact:** Possessing an NPC in an Observer-born world silently disables residence rent, abode/works/great-project upkeep, and map knowledge; possessing an NPC after a prior mortal life leaks the previous character's fog-of-war and leaves `home_id == ""` or uninitialized local market state.
- **Recommended Fix:** Add all five lifecycle steps explicitly to `ADR-0017:124–129` (`possess_npc()`), null `s.knowledge = null` on all detached transitions (`L115, 118, 119, 132`), and add an integration assertion in Story 2.2 (`possession_and_detach_test.gd`) starting from `new_game(start_mode="observer")` → `possess_npc()` and verifying `s.knowledge != null`, `s.player.home_id != ""`, and active upkeep/market queries.

---

#### `P1-2` — `LandQi.effective_base_density(place)` / `qi_mult_divine` Read-Path Spec Misses 20+ Live `place["density"]` / `place.qi.land_density` Callers
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:158`
  - `design/gdd/observer-god-mode.md:134, 294–304, 401` (`AC-OG-13`)
  - `production/plans/living-world-observer-god-mode.md:221` (Story 2.0 touches only `land_qi.gd` and `talent_place.gd`)
- **Live-Code Evidence:**
  - `LandQi.stacked_density(gd, c, qi, d4, ...)` (`src/gameplay/world/land_qi.gd:185`) receives `d4: float` as an explicit scalar argument — **not** `place: Dictionary`.
  - Direct grep of `"density"` / `.density` across `src/` shows **8 gameplay/simulation/UI modules** reading raw `place.get("density", 1.0)` or `place.get("qi", {}).get("land_density", place.get("density", 1.0))` directly:
    - `src/gameplay/world/world_ticker.gd:228` (`_place_q_cached`)
    - `src/gameplay/world/world_sim_backend.gd:342` (economic/herb-site native packing reads `p.get("qi", {}).get("land_density", p.get("density", 1.0))`)
    - `src/gameplay/world/province_buildings.gd:684`
    - `src/gameplay/sects/sect_politics.gd:936`
    - `src/gameplay/session/game_session.gd:1375, 1419, 2420, 2873, 3757, 7982, 7990, 8006, 8014` (`place_density`, `local_density`, `_pass_season` cultivation/travel, herb gathering)
    - `src/gameplay/session/game_query.gd:744, 832, 927, 1836, 4066`
    - `src/gameplay/session/advisor.gd:2000`, `src/gameplay/session/advisor_focus.gd:302, 425`, `src/gameplay/quests/quest_rules.gd:551`
    - `src/ui/greybox/map_screen.gd:4503`, `src/ui/windows/place_land_plate.gd:676`
- **Concrete Impact:** Updating only `land_qi.gd` and `talent_place.gd` leaves `WorldTicker._place_q_cached`, player cultivation (`_pass_season` / `local_density`), `WorldSimBackend` economic/herb yields, `ProvinceBuildings`, `Advisor`, `GameQuery`, and `PlaceLandPlate` completely blind to `qi_mult_divine` — violating `AC-OG-13` ("reflected across cultivation/tick/UI reads").
- **Recommended Fix:** Enumerate the full caller migration list in `ADR-0017:158` and Master Plan Story 2.0 so every gameplay/query/UI density reader routes through `LandQi.effective_base_density(place)` (for both `place["density"]` and `place.qi.land_density` fallback sites) before calling `LandQi.stacked_density(...)`, and add a regression check in `AC-OG-13` verifying `GameSession.local_density()`, `TalentPlace.place_q()`, `WorldTicker._place_q_cached()`, and `GameQuery` all reflect `qi_mult_divine` and reset cleanly to `1.0×`.

---

#### `P1-3` — `EvergreenWorldCycles.tick_season()` Year `< 1250` Early-Return & Conditional Pruning Block Forced God-Mode Crises
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:157, 403`
  - `design/gdd/observer-god-mode.md:133`
  - `production/plans/living-world-observer-god-mode.md:219, 236`
- **Live-Code Evidence:**
  - `src/gameplay/world/evergreen_world_cycles.gd:280`:
    ```gdscript
    if db == null or gd == null or season < 0 or season > 3 or year < _min_start_year(gd):
        return []
    ```
    where `_min_start_year(gd)` is `1250`.
  - Additionally, in non-Spring seasons (`evergreen_world_cycles.gd:288–329`) and idle Spring seasons (`L349–351`), `_prune_expired_active_cycles` executes only when a tournament settles or a pending auction fires (`dirty_ns` / `trn_idle_eid != ""`).
- **Concrete Impact:** Because every fresh game and Observer session begins at **Year 1200 Spring**, invoking `GodModeOps` → `EvergreenWorldCycles.force_cycle()` in Years `1200–1249` writes an active cycle / override into `world:w_evergreen_cycles`, **but `tick_season()` exits immediately on line 280 for up to 50 simulated years** — forced tournaments never settle, forced Grand Auctions never fire, and forced active cycles (`prodigy_wave`, `beast_tide`, `spirit_vein_surge`) never tick or expire until Year `1250`.
- **Recommended Fix:** Specify in `ADR-0017:157, 403`, `observer-god-mode.md` Rule 7c, and Master Plan Story 2.0 that `EvergreenWorldCycles.tick_season()` MUST: (a) process active forced cycles, pending auctions, and open tournaments regardless of `year < _min_start_year(gd)` (gating only *unforced natural cycle triggers* on `year >= _min_start_year(gd)`), and (b) unconditionally run `_prune_expired_active_cycles` whenever `active_cycles` is non-empty. Add a Year-1200 forced-cycle fire/settle/expiry test to Story 2.0.

---

#### `P1-4` — `SectPolitics.set_relation()` Duplicates Shipped `SectPolitics.set_diplomatic_state()` and Omits `"war"` Record Lifecycle Coordination
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:159, 399`
  - `design/gdd/observer-god-mode.md:135`
  - `production/plans/living-world-observer-god-mode.md:218`
- **Live-Code Evidence:**
  - `src/gameplay/sects/sect_politics.gd` **already ships** three public diplomatic mutators:
    - `set_diplomatic_state(db, sid_a, sid_b, rel, attitude_delta, grudge_delta, truce_seasons) -> bool` (`L1524–1589`), handling `["peace", "pact", "feud", "truce"]` with an explicit `if not at_war:` guard;
    - `open_scripted_war(db, attacker_sid, defender_sid, goal, year, season_i) -> Dictionary` (`L1594–1660`), creating a `world:w_wars` war record and updating `sa.wars`/`sd.wars`/`relation`/`truce`/`grudge`/`attitude`;
    - `close_scripted_war(db, sid_a, sid_b, end_rel, truce_seasons) -> bool` (`L1664–1710`), cleanly closing `world:w_wars` records and running `_end_war`.
  - `ADR-0017:159, 399` proposes a *new* `SectPolitics.set_relation(db, gd, a_sid, b_sid, rel, abs_season)` over all 5 values `["peace", "pact", "feud", "war", "truce"]` without reconciling it against shipped `set_diplomatic_state()` or specifying war-record creation/closure on transitions into/out of `"war"`.
- **Concrete Impact:** Setting `relation[other] = "war"` or overwriting `"war"` to `"peace"` directly without `open_scripted_war()` / `close_scripted_war()` desynchronizes `world:w_wars`, `sect.wars`, `sect.relation`, and `WorldLedgers.record_war()`, risking ghost wars or crashes during `SectPolitics._resolve_wars()`.
- **Recommended Fix:** Define `SectPolitics.set_relation()` in `ADR-0017:159, 399` and Master Plan Story 2.0 explicitly as a canonical facade delegating to the three shipped primitives: `rel == "war"` → `open_scripted_war(...)`; currently `at_war` and `rel != "war"` → `close_scripted_war(db, a_sid, b_sid, rel, truce_seasons)` (+ `set_diplomatic_state` if attitude/grudge floors apply); otherwise → `set_diplomatic_state(...)`, plus `WorldLedgers.record_war()` archival.

---

#### `P1-5` — `OBSERVER_*` Prefix-Glob Defect Across `save-load.md` and Master Plan Excludes `POST_DEATH_OBSERVER`
- **Locations:**
  - `design/gdd/save-load.md:12, 168, 215, 225, 249, 281, 404, 523`
  - `production/plans/living-world-observer-god-mode.md:133`
- **Live-Doc Evidence:**
  - The canonical 5-state `session_mode` enum (`observer-god-mode.md:35`, `ADR-0017:58`, `entities.yaml:130`) is `{MORTAL_PLAY, POST_DEATH_OBSERVER, OBSERVER_READONLY, OBSERVER_GOD, POSSESSED_SANDBOX}`.
  - The three detached modes mapping to `playthrough_status == "observer"` are `{OBSERVER_READONLY, OBSERVER_GOD, POST_DEATH_OBSERVER}` (`entities.yaml:9624`, `ADR-0017:59`).
  - `save-load.md:168` (normative pre-mutation validator contract), `L281` (Load Pipeline), six additional lines in `save-load.md`, and `production/plans/living-world-observer-god-mode.md:133` specify `session_mode` in `OBSERVER_*` → `"observer"`. **`POST_DEATH_OBSERVER` does not start with `OBSERVER_`.**
- **Concrete Impact:** Implementing `session_mode.begins_with("OBSERVER_")` from `save-load.md:168` or Story 1.1b fails closed on every `POST_DEATH_OBSERVER` save, breaking save/load persistence for *"Keep Watching World"* (`AC-OG-02`, `AC-OG-17`).
- **Recommended Fix:** Replace every `OBSERVER_*` shorthand in `design/gdd/save-load.md` (all 8 lines) and `production/plans/living-world-observer-god-mode.md:133` with the explicit set `{OBSERVER_READONLY, OBSERVER_GOD, POST_DEATH_OBSERVER}`.

---

### P2 — Moderate / High-ROI Polish

#### `P2-1` — `KarmicRules.fresh_achievement_karma(...)` Return-Type Mismatch (`Dictionary` vs. `int 0`) in `#50` Rule 3, `AC-OG-05`, and Master Plan
- **Locations:**
  - `design/gdd/observer-god-mode.md:56, 393` (`AC-OG-05`)
  - `production/plans/living-world-observer-god-mode.md:252`
- **Live-Code Evidence:**
  - `src/gameplay/meta/karmic_rules.gd:75–86` returns a **`Dictionary`** `{"karma": 0, "breakdown": {}, "newly_credited": []}`, **not** `int 0`.
  - Both `KarmicRules.karma_earned(...)` (`L12`) and `fresh_achievement_karma(...)` (`L75`) accept `cheated: bool` rather than `session`; callers in `src/gameplay/session/session_succession.gd:346, 367` pass `s.cheated`, which must be updated to `s.cheated or s.is_sandbox_mode() or s.is_observer_mode()`.
- **Concrete Impact:** Direct GDScript comparison `KarmicRules.fresh_achievement_karma(...) == 0` evaluates `false` (`Dictionary != int`), making `AC-OG-05`'s literal assertion untestable without adjustment.
- **Recommended Fix:** Update `observer-god-mode.md:56, 393` (`AC-OG-05`) and Master Plan Story 2.2 to assert `int(KarmicRules.fresh_achievement_karma(...).get("karma", 0)) == 0`, and explicitly list `session_succession.gd:346, 367` as the caller-side gate site.

---

#### `P2-2` — `design/ux/game-menu.md` Missing `playthrough_status == "observer"` Load Routing & Null-Player Save-Name / Badge Contract
- **Locations:**
  - `design/ux/game-menu.md:69–73, 108–109`
- **Live-Doc Evidence:**
  - While `game-menu.md` synced the 8-key `"frontend"` block (`L10, 69, 220–231`), its post-load routing list (`L69–73`) enumerates only `"succession"`, `"ended"`, `"perk_pick"`, and default live `MapScreen`, omitting `playthrough_status == "observer"` (which must restore `MapScreen` strictly **paused** with `observer_last_run_speed` queued for Resume and `observer_drawer_open` closed unless `sandbox_mode == true`).
  - Furthermore, `L108` defines the Save page default filename only as `"Lâm Phong, Spring Year 1200"` (reading `player.name`) with no detached `player == null` default filename and no `"Observer"` / `"Sandbox"` / `"Divine Checkpoint"` slot badge spec for Save/Load rows.
- **Concrete Impact:** Risk of null `player.name` crash when opening `GameMenu` → Save in detached Observer Mode, and underspecified load-row badges for Observer / Sandbox / Quick-Branch saves.
- **Recommended Fix:** Add `playthrough_status == "observer"` routing to `game-menu.md:69–73` (always loads paused, applies `observer_last_run_speed` on Resume, gates `observer_drawer_open` on `sandbox_mode`), and define the detached default save filename (e.g., `"Observer, Spring Year 1200"`) and `Observer` / `Sandbox` badges at `game-menu.md:108–109`.

---

#### `P2-3` — Art Bible §4 Parchment Contrast Violation on Map-Layer `Traveler Badge` Brass Rim
- **Locations:**
  - `design/ux/observer-and-chronicle.md:604`
  - Against `design/art/art-bible.md:194, 198, 209`
- **Live-Doc Evidence:**
  - `observer-and-chronicle.md:604` specifies `Traveler Badge` as *"a dark carved disc (`#1E2227`, `18–24` layout px visible diameter) with brass rim (`#C9A25A`)"*.
  - `design/art/art-bible.md:209` explicitly **bans brass (`#C9A25A`) directly on parchment (`#E3D4AE`)** (`1.5:1` contrast vs. `>= 3:1` non-text minimum at `L198`; use gilt `#5E4316`), and `L194` notes the world map itself never uses brass.
- **Concrete Impact:** At far paper-map zoom (`#E3D4AE` parchment), a `#C9A25A` outer rim blends into the land beneath it and fails the `>= 3:1` non-text contrast requirement.
- **Recommended Fix:** Update `observer-and-chronicle.md:604` to wrap the `Traveler Badge` with a `1–1.5 px` iron-gall ink (`#2B2118`) outer contour around the `#1E2227` disc (keeping `#C9A25A` as an *inner* ring against `#1E2227`, or using `#5E4316` gilt on far paper zoom), guaranteeing `>= 3:1` contrast against both paper map and painted relief.

---

#### `P2-4` — Marketless-World Asymmetry Between `possess_npc()` and `detach_to_observer()` / `enter_observer_mode("detach")`
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:119, 127–128, 132`
  - `design/gdd/observer-god-mode.md:155–160`
- **Live-Code Evidence:**
  - `possess_npc()` (`ADR-0017:127–128`) explicitly splits `s.db.count(WorldEconomy.TABLE) > 0` (using `MoneyLedger`) vs. `<= 0` (assigning `new_p.linh_thach` and zeroing `rec["linh_thach"]` directly without creating `"m_books"`).
  - By contrast, Step 3 of Detach (`ADR-0017:119, 132`) unconditionally invokes `MoneyLedger.new(s.db, s.player).transfer(MoneyLedger.PLAYER, "npc:" + prev_id, float(player_lt), "detach")` even when `s.db.count(WorldEconomy.TABLE) <= 0`. In `src/gameplay/economy/money_ledger.gd:149–175`, `transfer()` calls `open_season()` and inserts `"m_books"` into `WorldDB`'s `"money"` table.
- **Concrete Impact:** A Detach → Possess round-trip inside a marketless minimal unit fixture unexpectedly mutates `db.tables["money"]` on Detach while skipping it on Possess.
- **Recommended Fix:** Add the symmetric `if s.db.count(WorldEconomy.TABLE) > 0:` branch to Step 3 of Detach (`ADR-0017:119, 132`): use `MoneyLedger.transfer(...)` when market-enabled, and directly set `old_rec["linh_thach"] = float(player_lt)` + `s.player.linh_thach = 0` when marketless (`<= 0`).

---

### P3 — Minor / Recommendation

#### `P3-1` — Stale Unchecked `ADR-0007` Follow-Up Note in `design/gdd/save-load.md`
- **Locations:** `design/gdd/save-load.md:192, 492`
- **Evidence:** Both lines still state that `ADR-0007` requires a Write-path / 8-key amendment (`- [ ] Amend ADR-0007...`), even though `docs/architecture/adr-0007-frontend-block-in-saves.md` already contains the completed 2026-12-14 amendment.
- **Recommended Fix:** Mark `save-load.md:492` `[x]` (completed 2026-12-14) and update the parenthetical at `L192`.

#### `P3-2` — `entities.yaml:3847` Machine-Readable Expression Retains Prose Shorthand `s.ruleset == 'fated'`
- **Locations:** `design/registry/entities.yaml:3847`
- **Evidence:** `achievements.md:10, 308, 545` clarified that `GameSession` declares no `ruleset` field (`s.player.birth_mode == "thien_dinh"` is the live field), while `entities.yaml:3847`'s `expression:` still contains `s.ruleset == 'fated'` (relegating the real field to `notes:` at `L3848`).
- **Recommended Fix:** Replace `s.ruleset == 'fated'` in `entities.yaml:3847` with `(s.player != null) and (s.player.birth_mode == 'thien_dinh')`.

#### `P3-3` — Ambiguous `World Legends Lg` Caption vs. `L` Hotkey in `design/ux/hud.md`
- **Locations:** `design/ux/hud.md:214` vs. `design/ux/hud.md:835`
- **Evidence:** `hud.md:214` writes `(plus World Legends Lg)` in the Z2 column while `hud.md:835` and `observer-and-chronicle.md` bind `L` to World Legends.
- **Recommended Fix:** Clarify `World Legends (button "Lg", hotkey L)` at `design/ux/hud.md:214`.

---

## 3. Verification Summary — Major Invariants Checked & Confirmed Clean

The following live-code, persistence, determinism, scale, UX, and engine invariants were explicitly verified against disk and confirmed **clean**:

1. **Continent Graph, Travel Speeds & Authored Data Counts (1:1 Exact Match):**
   - `assets/data/world_continent.json`: `1,494` places, `670` routes (`48` trunk, `192` road, `36` lane, `394` track), `654` on-network hubs, `840` off-network places, `map_version = "c0deaf04bb7f894f"`.
   - `src/gameplay/world/continent_data.gd:104–109` (`trip_seasons`) & `assets/data/travel_rules.json`: `sea = 90` (`"lane"`), `road = 54` (`"trunk"`/`"road"`/`"track"`), `wilderness = 18`, flight `[135, 200, 290, 400]`, `travel_speed_floor = 0.25`.
   - `assets/data/world_history.json`: `1,011` events, `2,014` people, `50` sects, `34` `legendary_items`. `assets/data/cast_life_events.json`: `246` `featured_cast`, `154` `scenarios`, `max_scenarios_per_season = 2`, `max_courtships_per_season = 1`.
2. **Option A Speed- & Pause-Invariant 2-Slot Rating Pipeline (`X → X + 2`) & `T-2` Auction Mirrors:**
   - Verified `src/gameplay/combat/ranking/rating_service.gd:785–860, 959–1000, 1115–1156`: `worldgen()` is already null-safe for `player == null`; `plan_season()` / `_plan()` runs `refresh(season_key)` at `L811` (confirming `plan_mirror_only_batch` early-exit requirement); `apply_batch()` calls `snapshot_prev()` unconditionally at `L960` (confirming `ADR-0017`'s `not b.panels.is_empty() or not b.pairs.is_empty()` guard is exact and necessary).
   - Verified `src/gameplay/economy/market_auctions_bidding.gd:413–525` (`plan_batch_mirrors` / `apply_batch_mirrors`) and `market_auctions_clearing.gd:264–309` (`auto_resolve_open_auctions`): cleanly null-safe when `player == null` and independent of `RatingService.refresh()`.
3. **`WorldDB` Deferred `_s2_age` Flushing & Zero-Flush Watch Design:**
   - Verified `src/gameplay/world/world_db.gd:1967–1995`: both `get_record()` and `peek_record()` call `_fetch_record()`, which flushes deferred `_s2_age` via `sync_age_slot(sl)`. `ADR-0017:239`'s requirement for `WorldDB.set_person_flag_raw()` mutating `_tables["people"].get(pid)` directly (avoiding `get_record`/`peek_record`/`put`) and `sim_projection_hash(db)` reading `_s2_age[sl]` non-mutatingly is 100% accurate.
   - Verified `world_db.gd:1727–1731`: `_note_person` clears `_player_id = ""` automatically when `is_player` flips to `false`.
4. **`MoneyLedger` Equation, Ephemeral Instantiation & `SessionSuccession` Primitives:**
   - Verified `src/gameplay/economy/money_ledger.gd:477–489`: exact `gap = (M_now - M_start) - (sum(minted) - sum(burned) - player_net)` (`|gap| < 1e-5`), `PLAYER = "player"`, `BOOKS = "m_books"`, cause-keyed `mint`/`burn`/`transfer`; `GameSession` holds no `s.money` field.
   - Verified `src/gameplay/session/session_succession.gd`: `_mark_prior_player` (`L670–685`), `_record_prior_player` (`L1774–1785`), `end_playthrough` cleanup helpers (`L1006–1010`), `_promote_heir_purse` (`L1132–1153`), `advance_world_only` (`L1788–1802`), `end_life` (`L200–405`, `codex.record_life` at `L340`).
   - Verified `src/gameplay/world/world_ticker_demographics.gd:132–253, 1269–1341`: `npc_death()` and `log_event()` operate cleanly when `in_tick == false` and `player == null` (handling auction cleanup, `sync_purse`, `WorldMoney.settle_death`, `mark_dead`, beast release, `TieTick.enqueue`, `items_on_death`, and `_succeed_leader`).
5. **S11 Pruning & Event Header Safety:**
   - Verified `src/gameplay/world/world_ticker_pruning.gd:6–40, 89–111, 270–395`: `_is_protected_event_header` protects `data.has("tier")` / `data.has("id")`, confirming `#51`'s rule that routine `type == "npc_agency"` events must omit `data.tier` / `data.id` and use dedicated `npc_agency_keep_years = 10` regardless of `cast_key` / `fixed` (shipped `L328–329` exempts them under `news_keep_years = 50`).
6. **`SAVE_VERSION = 3`, `ADR-0006` Facade Allowlist & `ADR-0007` 8-Key `"frontend"` Block:**
   - Verified `src/gameplay/session/game_session.gd:718–766` (`validate_frontend_block` / `clear_frontend_life_block`), `src/ui/greybox/map_save_coordinator.gd:118–122, 189–214`, `src/gameplay/session/session_persistence.gd`, and `tests/unit/ui/ui_frontend_rule_test.gd:1–90` (`BANNED_NAMES` contains `"WorldDB"`, dynamic `## Action.` / `## Job.` / `## Read-only.` scan).
   - Verified `src/gameplay/world/market_pavilion.gd:21, 923` (`LEAK_WORLD_RECORD = "w_manual_leaks"`, `tick_manual_leaks`), `src/core/random/rng_utils.gd:108–112` (`stable_hash`), and `src/gameplay/world/world_ticker.gd:1391–1615` (`_tick_living_era_chronicle`).
7. **Godot 4.7.1 API Compliance, HUD Layout Coordinates & Full AC Coverage:**
   - Verified against `docs/engine-reference/godot/{VERSION,breaking-changes,deprecated-apis,current-best-practices}.md`: `AccessibilityServer.AccessibilityLiveMode` (never `DisplayServer`), `FoldableContainer` (4.5+), `focus_behavior_recursive` (4.5+), Dual-Focus hygiene (4.6+), widened `3.0 px` / `5.0 px` `CanvasItem` travel trails for 4.7 non-AA lines, `InputEvent.DEVICE_ID_MOUSE` / `DEVICE_ID_KEYBOARD` awareness, zero deprecated APIs.
   - Verified `src/ui/greybox/map_screen.gd` layout constants (`BAR_TOP = 16.0`, `_bar_h = 56`, `alert_row_gap = 6`, `cartouche_overhang = 12`) match `observer-and-chronicle.md` & `hud.md` Z1a coordinates (`78 px` / `90 px` fallback, `1,194 px <= 1,248 px` `POSSESSED_SANDBOX` fit at `1280×720`) and Esc priority ladder (`hud.md:849–855` matches `observer-and-chronicle.md` verbatim).
   - Verified `43/43` ACs (`AC-OG-01..26`, `AC-NA-01..17`) present and cross-mapped across `#50`, `#51`, `ADR-0017`, and `production/plans/living-world-observer-god-mode.md`, with `0` missing IDs and consistent `qi_mult_divine` bounds `[0.25, 5.0]` across all docs and `entities.yaml`.
