# Phase 0 Gate 0.5 Independent Cold-Eyes Blind Audit — Systems `#50` & `#51`

> **Audit Date:** 2026-12-14  
> **Scope:** Complete Phase 0 artifact package for *Ten Thousand Daos* Systems **`#50` (Observer Mode & God Mode)** and **`#51` (All-Agent Tiered NPC Agency & Emergent Arcs)** — Primary GDDs (`2`), Architecture & ADRs (`5`), UX Specs (`9`), Master Plan (`1`), Entity Registry (`1`), Systems Index (`1`), and Substantively Amended Upstream GDDs (`8`) — audited strictly cold-eyes against the live codebase (`src/`, `assets/data/`, `tests/`), Art Bible (`design/art/art-bible.md`), and pinned Godot 4.7.1 engine reference (`docs/engine-reference/godot/VERSION.md`, `modules/ui.md`).  
> **Isolation Compliance:** Strictly blind; zero reads/searches inside `design/gdd/reviews/` or `production/session-state/`, zero `git` history inspection, zero edits to any file outside this report.

---

## 1. Executive Verdict & Severity Summary

### Executive Verdict: **`CONDITIONAL`**

The Phase 0 Gate 0.5 package is **exceptionally well-engineered, deeply live-code-grounded, and cross-document consistent** across all 25+ artifacts, 43 ACs (`AC-OG-01..26`, `AC-NA-01..17`), 752 entity-registry entries, Art Bible tokens, and Godot 4.7.1 engine primitives. **Zero P0 blockers** were found.

However, live-code verification uncovered **2 surgical P1 contract gaps** against shipped GDScript files (`src/gameplay/crafting/talismans.gd`, `src/gameplay/session/session_multi_runner.gd`, `src/gameplay/world/world_ticker.gd`, `src/gameplay/world/world_ticker_demographics.gd`, and `src/gameplay/sects/sect_politics.gd`) that should be patched in `ADR-0017`, `observer-god-mode.md`, and the Master Plan **before accepting `ADR-0017` and starting Phase 1**, alongside **2 high-ROI P2 implementation notes** and **2 minor P3 polish items**.

| Severity | Count | Status vs. Gate 0.5 |
|---|---:|---|
| **P0 (Critical / Blocker)** | **0** | Clear |
| **P1 (Major / Must Fix Before `ADR-0017` Acceptance)** | **2** | Patch `P1-1` & `P1-2` prior to accepting `ADR-0017` |
| **P2 (Moderate / High-ROI Implementation Note)** | **2** | Address in Story 1.1 / 2.0 / 2.2 |
| **P3 (Minor / Recommendation)** | **2** | Optional cleanup |
| **Total** | **6** | **`CONDITIONAL`** |

---

## 2. Detailed Findings

### P0 — Critical / Blocker

*None (`0`).*

---

### P1 — Major (Must Fix Before `ADR-0017` Acceptance)

#### `P1-1`: Active Persisted Phù Bảo `sealing_job` Escrow & `reserved: true` Items Omitted from Detach Contract (`enter_observer_mode("detach")` / `detach_to_observer()`)

- **Affected Docs:**
  - `design/gdd/observer-god-mode.md` (Rule 2 mid-run detach, Rule 8 detach sequence, `AC-OG-02`, `AC-OG-14`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (§1.4 Detach sequence, §3.2 Pre-Detach Auction, Escrow & Claim Box Cleanup)
  - `production/plans/living-world-observer-god-mode.md` (Stories 1.1 & 2.2, Risk `R4`)
- **Live-Code Evidence:**
  - `src/gameplay/crafting/talismans.gd:2206–2228` (`begin_sealing()`): moves `ink_pb` spirit stones directly out of `c.linh_thach` into persisted `c.sealing_job["reserved_ink"]` with **zero `MoneyLedger` burn** (`ΔM == 0`), and splits/flags required materials in `WorldDB` as `reserved: true, reserved_reason: "talisman_sealing"` (`talismans.gd:2430–2434`).
  - `src/gameplay/session/session_multi_runner.gd:2656–2668` (`release_transient_multi_run()` / `multi_end()`): stopping or pausing a multi-season sealing run releases only transient `_multi_run` and **preserves persisted `player.sealing_job`** across turns and save/load.
  - `src/gameplay/session/game_session.gd:815–842` (`pending_blocker()`): checks only `is_life_over`, `pending_perk_offer`, `pending_way_glimpse`, `pending_event`, and `pending_mercy` — it does **not** check `player.sealing_job`.
  - `src/gameplay/session/session_succession.gd:195` & `src/gameplay/session/session_multi_runner.gd:2626–2651` (`cancel_sealing_job_on_death()`): on player death, `SessionSuccession.end_life()` explicitly cancels any active `sealing_job` strictly **before** `_settle_player_purse()` and `WorldDB.items_on_death()` so `reserved_ink` is restored to `player.linh_thach` (`ΔM == 0`) and `reserved_items` are unflagged/re-merged.
  - `src/gameplay/world/world_ticker_demographics.gd:184–253` (`npc_death()`): handles `MarketAuctions.on_person_death` (`L203`), `WorldMoney.settle_death` (`L209`), and `WorldDB.items_on_death` (`L249`), and **never** cancels `sealing_job` or unflags `reserved_reason: "talisman_sealing"` items.
  - `src/gameplay/crafting/talismans.gd:2476–2523` (`sanitize_orphaned_sealing()`, called at `session_persistence.gd:781`): only restores stray ink and unflags sealing-reserved items when `rec["sealing_job"] == null`; a persisted `Dictionary` `sealing_job` on a detached NPC is treated as active and left untouched on reload.
- **Concrete Impact:**
  - Because `pending_blocker().kind == "none"` when a player pauses a multi-season Phù Bảo sealing job, Detach (`enter_observer_mode("detach")` / `detach_to_observer()`) succeeds while `player.sealing_job` holds escrowed `reserved_ink` and `reserved: true` materials.
  - Step 3 transfers only `player.linh_thach` (`prev_purse`, missing `reserved_ink`) into `"npc:" + prev_id`. The detached NPC enters the living world carrying dead player-only `sealing_job` state and permanently locked `reserved: true, reserved_reason: "talisman_sealing"` inventory materials (untradeable, unstackable, unconsignable).
  - When that detached NPC later dies in `WorldTicker.npc_death()`, `reserved_ink` (potentially tens of thousands of spirit stones at Core Formation / Nascent Soul) is permanently lost from the NPC's estate/inheritance and world circulation, and `WorldDB.items_on_death()` transfers or drops those materials onto heirs/killers/places still flagged `reserved: true, reserved_reason: "talisman_sealing"`.
- **Exact Recommended Fix:**
  - Extend Pre-Detach Cleanup in `observer-god-mode.md` (Rules 2 & 8, `AC-OG-14`), `adr-0017-observer-mode-and-sandbox-interventions.md` (§1.4 & §3.2), and `production/plans/living-world-observer-god-mode.md` (Stories 1.1 & 2.2, `R4`) to require **Pre-Detach `sealing_job` Cancellation** strictly **before** Step 1 (`sync_player()`) and Step 3 (`prev_purse` snapshot & transfer): if `s.player.sealing_job is Dictionary`, invoke `SessionMultiRunner._cancel_sealing_job_internal(s, "detach")` (or `s.talismans.cancel_sealing(s.player)` + `sync_player()`, mirroring `session_succession.gd:195` / `session_multi_runner.gd:2590–2651`) to atomically restore `reserved_ink` to `s.player.linh_thach` (`ΔM == 0`), unflag and re-merge `reserved_items` (`reserved: false`), and clear `s.player.sealing_job = null` before purse handoff. Add a GdUnit assertion in `AC-OG-14` verifying detach with an active `sealing_job` restores `reserved_ink` into the detached NPC's purse and unflags all `reserved_items` with `|gap_w| < 1e-5`.

---

#### `P1-2`: Normative `watched_npc_death` Auto-Pause Trigger Contract (`ADR-0017` §3.4 Row 1) Has Both a `tick_duel_kill` Winner False Positive and a Silent `SectPolitics._war_losses` Missed Death Path

- **Affected Docs:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (§3.4 Canonical 13-Key Trigger Table, Row 1 `watched_npc_death`, `L222`)
  - `design/gdd/observer-god-mode.md` (Rule 5 Auto-Pause trigger catalog, `AC-OG-07`, `AC-OG-19`)
  - `production/plans/living-world-observer-god-mode.md` (§4 Canonical 13-Key Trigger Table, Story 1.3)
- **Live-Code Evidence:**
  1. **False positive on duel winner:** `src/gameplay/world/world_ticker.gd:1032–1045` logs `"tick_duel_kill"` via `npc_death(..., "tick_duel_kill", {"a": winner.id, "b": loser.id, "place": place})`. In `src/gameplay/world/world_ticker_demographics.gd:1275–1293`, `log_event()` appends **both** `refs["a"]` (`winner.id`) and `refs["b"]` (`loser.id`) into `ev["people"]` (`[winner.id, loser.id]`). Unlike Rows 3 & 8 (which specify exact `realm_index` payload extractors), `ADR-0017:222` lists `tick_duel_kill` with no deceased-participant filter. Matching `watched_npc_death` on `ev.type == "tick_duel_kill"` and `watched_pid in ev.people` therefore **falsely fires Priority-1 `watched_npc_death` whenever a `★★` watched NPC WINS a fatal world duel** (and `game_session.gd:13060–13061` uses the exact same `{"a": killer, "b": victim}` schema).
  2. **Silent miss on sect-war deaths:** `src/gameplay/sects/sect_politics.gd:2217–2265` (`_war_losses()`) kills non-cast sect members (`not p.has("cast_key")`, `L2287`) during sect wars directly via `p["alive"] = false; db.mark_dead(pid); p["death_cause"] = "Tử trận"; p["death_year"] = year; last_war_dead_recs.append(p)` and **`return []`** — emitting **zero `WorldDB` event** containing the deceased NPC's `pid`. (Shipped `quest_service.gd:945, 2482` and `event_resolver.gd:1085` also call `db.mark_dead()` without logging `"tick_death"`.) Consequently, an event-table-only `watched_npc_death` matcher silently fails to pause (and fails to migrate the NPC into `memorials` if driven solely by event matching) when a `★★` watched non-cast sect member dies in a sect war.
- **Concrete Impact:**
  - Implementing `ADR-0017` §3.4 Row 1 as written produces a visible player-facing bug in Story 1.3 (`watched_npc_death` firing when a watched champion slays a rival) AND silently drops war deaths of watched sect members without auto-pausing.
- **Exact Recommended Fix:**
  - Update `ADR-0017` §3.4 Row 1 (`L222`), `observer-god-mode.md` Rule 5, and Master Plan §4 / Story 1.3 with two explicit contract rules:
    1. **Deceased-actor filter:** `watched_npc_death` matches an event ONLY for a `★★` watched `pid` that is actually the deceased subject (`not bool(db.peek_record("people", watched_pid).get("alive", true))`, and specifically `refs.b` / `loser_id` for `tick_duel_kill`, never `refs.a` / `winner_id`; the winner still matches Row 2 `watched_npc_duel`).
    2. **Post-tick watchlist liveness sweep (`<= 32` entries):** At the end of `observer_step()`, sweep living `watchlist_npcs` against `db.peek_record("people", pid).get("alive", true)`; any watched NPC that transitioned `alive: true → false` during the tick automatically moves from `watchlist_npcs` to `memorials` (retaining `observer_watched = true`), and if `star_level == 2` and no per-NPC death event already matched for that `pid` (e.g., `SectPolitics._war_losses`), emit a deterministic Priority-1 `watched_npc_death` pause row backed by the record's `death_cause` / `death_year` (keyed by `"war_death:%s:%d" % [pid, abs_season]`).

---

### P2 — Moderate (High-ROI Implementation Notes & Defensive Hardening)

#### `P2-1`: Unclaimed `pending_tribulation_reward` Not Blocked or Cleared on Detach / Possess / `finalize_sandbox_death()`

- **Affected Docs:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (§1.4 Detach / Possess / Split Sandbox Death)
  - `production/plans/living-world-observer-god-mode.md` (Stories 1.1 & 2.2)
- **Live-Code Evidence:**
  - `src/gameplay/session/game_session.gd:165, 815–842, 8585–8608, 8787`: surviving a Heavenly Tribulation populates `pending_tribulation_reward` (`{"step_id", "choices", "buff"}`), which is **not** checked by `pending_blocker()` (`L815–842`). Calling `claim_tribulation_reward(choice_idx)` (`L8585–8608`) materializes the reward item directly onto the current `player.id` (`L8598`).
  - `src/gameplay/session/session_succession.gd:288–294` clears `pending_event`, `pending_meta`, `pending_mercy`, `pending_perk_offer`, `pending_perk_context`, and `pending_way_glimpse` on death, but does not clear `pending_tribulation_reward`.
- **Concrete Impact:** If a player survives a tribulation in `MORTAL_PLAY` or `POSSESSED_SANDBOX`, leaves the reward unclaimed, detaches, and later possesses a different NPC, Host B can claim Host A's high-tier tribulation reward item.
- **Exact Recommended Fix:** In Stories 1.1 & 2.2, either block Detach while `not s.pending_tribulation_reward.is_empty()` or explicitly clear `s.pending_tribulation_reward = {}` during `enter_observer_mode("detach")` / `detach_to_observer()`, `possess_npc()`, and `finalize_sandbox_death()`.

---

#### `P2-2`: `PlaceLandPlate` `density_breakdown["base"]` Overwrite Trap Under `qi_mult_divine`

- **Affected Docs:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (§2.3c `L172`, §4 `L448`)
  - `production/plans/living-world-observer-god-mode.md` (Story 2.0 `L243, L249`)
- **Live-Code Evidence:**
  - `src/gameplay/session/game_query.gd:927–956` (`place_land_details()`): computes `p_dens` at `L927` and assigns `density_breakdown["base"] = p_dens` at `L928` and `L956`.
  - `src/ui/windows/place_land_plate.gd:674–685`: first reads `place["density"]` into `norm["density_base"]` (`L676`), and then unconditionally executes `if bd.has("base"): norm["density_base"] = float(bd["base"])` (`L682–683`) whenever `density_breakdown` is present.
- **Concrete Impact:** `ADR-0017:172` and Story 2.0 instruct routing `game_query.gd:927` through `LandQi.effective_base_density(p)` while updating `place_land_plate.gd:676` to preserve natural `norm["density_base"]` vs. blessed `norm["density_eff"]`. If `game_query.gd:928, 956` still writes the blessed `p_dens` into `density_breakdown["base"]`, then `place_land_plate.gd:682–683` immediately overwrites `norm["density_base"]` with the blessed value, erasing the natural base density display.
- **Exact Recommended Fix:** In Story 2.0 (`game_query.gd:927–956` & `place_land_plate.gd:674–685`), project natural `density_base = float(p.get("density", float(qi.get("land_density", 1.0))))` and blessed `density = LandQi.effective_base_density(p)` onto `place_land_details()`, keep `density_breakdown["base"]` equal to natural `density_base` (with an explicit divine multiplier breakdown line when `qi_mult_divine != 1.0`), and guard `place_land_plate.gd:682–683` with `if not place.has("density_base") and bd.has("base"):`.

---

### P3 — Minor (Recommendations)

#### `P3-1`: Residual Retired `16 px` Font-Floor Wording in `design/ux/game-menu.md:272`

- **Location:** `design/ux/game-menu.md:272`
- **Observation:** States *"Body text meets the **`16 px` floor** (`14 px` tooltip detail) at `100 %`"*, whereas `design/art/art-bible.md` §7.11 and `design/ux/hud.md:825` explicitly retired the hard `14/16 px` floor on 2026-12-01 in favor of the Art Bible §7.11 type scale (`11–28 px` at `100%`, body typically `14–16 px`, governed by `>= 4.5:1` contrast and `75–150%` `UiScale`).
- **Recommendation:** Update `design/ux/game-menu.md:272` to reference the Art Bible §7.11 type scale matching `hud.md:825` and `observer-and-chronicle.md`.

#### `P3-2`: Dual Config-Location Reference for `npc_agency_keep_years` in `design/gdd/living-world-tick.md:359`

- **Location:** `design/gdd/living-world-tick.md:359` vs. `design/gdd/npc-agency-and-arcs.md` & `design/registry/entities.yaml:10030–10043`
- **Observation:** `living-world-tick.md:359` lists `npc_agency_keep_years` under `data file (npc_agency.json / tick.npc_agency_keep_years)`, while `#51` places its tuning knobs in `assets/data/npc_agency.json`.
- **Recommendation:** Name `assets/data/npc_agency.json` as the single canonical source (with `world_generation.json` `tick.npc_agency_keep_years` only as an optional fallback if desired) so Story 3.0 has one unambiguous config path.

---

## 3. Verification Summary of Major Invariants Checked & Confirmed Clean

| Audit Area | Live Code & Reference Files Checked | Result |
|---|---|---|
| **Save Compatibility (`SAVE_VERSION = 3`) & `WorldDB.TABLES`** | `world_db.gd:12–35` (`22` shipped tables), `session_persistence.gd:6–128, 149–612, 746–787`, `map_save_coordinator.gd:50–225, 289–372` (`17` shipped sidecar fields + `seed` + `sandbox_mode` = `19` exact), `ADR-0007`, `ADR-0011`, `save-load.md`, `game-menu.md`, `outliner.md` | **CLEAN** — Zero new tables, zero version bump, every `session_persistence.gd` null-player line (`L43, 122, 176, 248, 316–369, 409, 485–486, 500–518, 548–578, 583–588, 594–606`) accurately identified; `_wire()` (`game_session.gd:522–554`), `_reset_utility_talisman_toggles()` (`L4749–4764`), `_check_achievements()` (`L13340`), and `migrate_and_sanitize_talismans()` (`session_persistence.gd:746–787`) verified null-player safe. |
| **`Character.OWNED_OPTIONAL_KEYS` & `sync_player()`** | `character.gd:451–486` (exact `14` conditional keys: 4 tick-written + 10 `Character`-owned), `game_session.gd:641–691` | **CLEAN** — Exact 1:1 match between live `Character.to_dict()` and `ADR-0017` / `#50` / Master Plan Story 1.0 contract. |
| **Money Conservation (`MoneyLedger`) & Purse Handoffs** | `money_ledger.gd:415–495` (`gap = (M_now - M_start) - (minted - burned - player_net)`), `world_db.gd:210–221, 306–321, 1685–1720` (`_note_person` clearing `_purse_dirty[sl] = 0`), `session_succession.gd:670–686, 755–800, 1130–1155`, `market_auctions_clearing.gd:297–309, 465–485, 1157–1194`, `market_auctions_pool.gd:1477–1493` | **CLEAN** *(except `P1-1` `sealing_job` on Detach)* — Exact equation, ephemeral `MoneyLedger.new(s.db, s.player)`, `sync_purse`/`sync_age` pre-write contract, `cancel_consignment` `"announced"`-only guard (`L471`), `cleanup_for_detach` sharing `on_person_death` (`L1157–1193`), and Natal anchor↔counter conversion (`session_succession.gd:759–785`) all verified against live code. |
| **Profile Isolation (`CodexStore` / `AchievementStore` / `KarmicRules`)** | `codex.gd:50–175` (static 2-arg `can_write`), `achievements.gd:80–120`, `refinery.gd:1811–1812`, `talismans.gd:1630–1631`, `beast_keeper.gd:671`, `insect_colony_keeper.gd:449`, `game_session.gd:4304–4305, 13149–13156`, `session_succession.gd:340` (`4`-arg `record_life`), `achievements.md`, `codex-karmic-carryover.md` | **CLEAN** — All 4 `Codex.can_write` call sites and `record_life` 4-arg signature match live code verbatim; zero profile writes possible in `OBSERVER_*` or `POSSESSED_SANDBOX`. |
| **Option A Rating Cadence (`X → X + 2`) & `T-2` Auction Mirrors** | `game_session.gd:12829–12880`, `rating_service.gd:509–560, 785–996, 1523`, `season_batch.gd:505–600` (`n_threads = 0 if threaded else 1` at `L512, 551, 590`), `session_succession.gd:170–315` (`L177` in-flight mirror preservation, `is_continue` branch), `power-rankings.md`, `time-and-turn.md`, `design/ux/rankings.md` | **CLEAN** — Every-season `_roll_ratings()`, `plan_mirror_only_batch`, `snapshot_prev()` guard at `rating_service.gd:959–960`, `batch_threads` cap, and `Rank Δ` relabel verified 1:1 across all docs and live code. |
| **Divine Land-Qi (`qi_mult_divine`) & All-Caller Coverage** | `land_qi.gd:190–248`, `cultivation_rules.gd:10–55`, `talent_place.gd:71–95`, `world_sim_backend.gd:13–164, 342`, `map_works.json` (`settled_density_cap = 1.8`), full repo scan of all `11` `LandQi.stacked_density()` sites, all `12` `CultivationRules.rate_per_season()` sites, and every raw `density` / `land_density` read across `src/` | **CLEAN** *(with `P2-2` note for `PlaceLandPlate` `density_breakdown["base"]`)* — All 11 `stacked_density` sites, all remote `rate_per_season` sites, `WorldSimBackend` geo cache invalidation, and `map_view.gd:4597` hover tooltip match live code verbatim. |
| **World Scale, Hybrid Travel Routing, S8.3 Tick Order & S11 Hygiene** | `world_continent.json` (`1,494` places, `670` routes, `654` hubs, `36` sea lanes, `20` regions), `world_history.json` (`2,014` people, `1,011` events, `50` active + `11` fallen sects, `34` legendary items), `travel_rules.json` (`v_road=54, v_sea=90, v_wild=18, v_fly=135/200/290/400`), `cast_life_events.json` (shipped `2/1` caps), `continent_data.gd:104–110` (`trip_seasons`), `rng_utils.gd:108–137` (`stable_hash`), `world_ticker.gd:275–1328` (`S1–S11` trace order, `S8_natal_sync`, `S8b_ties`, `news_keep_years = 50`), `world_ticker_s2.gd`, `world_ticker_demographics.gd`, `world_ticker_pruning.gd:1–507` (`L271–338`), `evergreen_world_cycles.gd:270–360` (`L280`, `L349`) | **CLEAN** — Every world count, speed constant, memory calculation (`~3.3 MiB` transient matrix using valid Godot 4.7 `PackedFloat32Array` + `PackedInt32Array`), tick step order, and `EvergreenWorldCycles` pre-1250 gate matches shipped code and data verbatim. |
| **Godot 4.7.1 Engine APIs, Art Bible & UX Layout Budgets** | `docs/engine-reference/godot/VERSION.md` & `modules/ui.md`, `design/art/art-bible.md` (§§1–4, 6, 7.10–7.20, 8.1–8.8), `assets/data/ui_hud.json`, `ui_windows.json`, `map_screen.gd:1410–1430, 2700–2735, 8505–8525, 8915–8995, 9065–9085, 14550–14580`, `tooltip_layer.gd:350–445`, `game_menu.gd:790–825, 1745–1885`, `tests/unit/ui/ui_frontend_rule_test.gd:60–100`, `observer-and-chronicle.md`, and all 8 synced UX specs | **CLEAN** *(with `P3-1` legacy wording nit in `game-menu.md:272`)* — All 13 hex colors in `observer-and-chronicle.md` are verified Art Bible tokens; `AccessibilityServer.LIVE_POLITE`, `FoldableContainer`, `BaseButton.disabled`, `PackedInt32Array` (zero `PackedInt16Array`), `Z1` `1280×720` compact fold math (`~1,136–1,156 px <= 1,228 px`), `Z1a` `y = 78 px` (`90 px` cartouche fallback), `Z2` slim-rail `32 px` button + `2 px` gap (`y = 88..562 px`, `34 px` clear above `Z5`), and 9-step `Esc` priority ladder match verbatim across `hud.md`, `observer-and-chronicle.md`, and live `map_screen.gd`. |
| **Entity Registry (`entities.yaml`) & Systems Index** | `design/registry/entities.yaml` (`752` entities, `0` duplicate names, `0` broken `source`/`referenced_by` paths, all `46` entries touching `#50`/`#51` audited), `design/gdd/systems-index.md` (`53` catalogued systems including `#50` & `#51`), all 8 amended upstream GDDs | **CLEAN** *(with `P3-2` config-path note in `living-world-tick.md:359`)* — Zero stale `18 canonical` / `s.money` / `PackedInt16Array` / `23rd table` / 2-arg `record_life` leftovers across all 25 documents. |
