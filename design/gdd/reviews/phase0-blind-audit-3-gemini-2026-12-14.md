# Phase 0 Blind Cold-Eyes Review — Living World Observer & God Mode + All-Agent NPC Agency

> **Date**: 2026-12-14
> **Reviewer**: Antigravity Gemini 4 Neon (High) — Independent Blind Cold-Eyes Audit
> **Audit Scope**: Tracks 1–5 (`design/gdd/observer-god-mode.md`, `design/gdd/npc-agency-and-arcs.md`, UX specs vs `design/art/art-bible.md` & `src/ui/greybox/map_screen.gd`, `ADR-0017` + `ADR-0007`/`0011`/`0014`/`architecture.md` + Master Plan, and upstream GDDs / `entities.yaml` / `systems-index.md`)
> **Verification Method**: Direct first-principles audit against shipped GDScript (`src/`), JSON data (`assets/data/`), GdUnit4 tests (`tests/`), `native/godot-cpp/gdextension/extension_api-4-7.json`, and `bash .agents/scripts/registry.sh validate`. Zero prior review artifacts or git history inspected.

---

## Executive Summary Table

*Counts reflect each finding's **primary** owning track so totals sum cleanly without double-counting; cross-track propagations are noted in the Verdicts & Cross-Track Notes column.*

| Track | Scope | P0 | P1 | P2 | P3 | Verdict | Cross-Track Notes |
|---|---|---:|---:|---:|---:|---|---|
| **Track 1** | GDD `#50` (`observer-god-mode.md`) | 0 | 3 | 0 | 0 | **CONCERNS / NEEDS REVISION** | Owns `P1-1`, `P1-2`, `P1-3`; impacted by `P2-4` |
| **Track 2** | GDD `#51` (`npc-agency-and-arcs.md`) | 0 | 0 | 1 | 0 | **PASS / APPROVED** | Owns `P2-1`; core S8.3/SoA/travel/S11 math verified clean |
| **Track 3** | UX Specs (`observer-and-chronicle.md` + 5 synced specs vs Art Bible & `map_screen.gd`) | 0 | 1 | 1 | 0 | **CONCERNS / NEEDS REVISION** | Owns `P1-4`, `P2-2`; impacted by `P1-3` (`world_eras`) |
| **Track 4** | Architecture (`ADR-0017`, `ADR-0007`/`0011`/`0014`, `architecture.md`) & Master Plan | 0 | 0 | 1 | 0 | **CONCERNS / NEEDS REVISION** | Owns `P2-3`; mirrors `P1-1`, `P1-2`, `P1-3`, `P1-4` contracts |
| **Track 5** | Cross-Doc Consistency, Upstream GDDs, `entities.yaml`, `systems-index.md` | 0 | 0 | 1 | 1 | **CONCERNS / NEEDS REVISION** | Owns `P2-4`, `P3-1`; `power-rankings.md`/`time-and-turn.md`/`entities.yaml` mirror `P1-1` |
| **Total** | **All 5 Tracks** | **0** | **4** | **4** | **1** | **HOLD** | **4 code-verified `P1` defects must be fixed before ADR-0017 acceptance** |

**Exact Finding Counts:** `P0: 0 | P1: 4 | P2: 4 | P3: 1 (Total: 9)`

---

## Detailed Findings

### P0 (Blocker)

None.

---

### P1 (Must-Fix)

#### P1-1 — `RatingService.plan_season(..., budget = 0)` + `apply_batch()` Contradiction for Non-Stride `T-2` Mirror-Only Batches & Detached Mutation Invariant

- **Primary Track:** Track 1 (`design/gdd/observer-god-mode.md`)
- **Cross-Track Impact:** Track 4 (`docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md`, `production/plans/living-world-observer-god-mode.md`), Track 5 (`design/gdd/power-rankings.md`, `design/gdd/time-and-turn.md`, `design/registry/entities.yaml`)
- **Affected Spec Locations:**
  - `design/gdd/observer-god-mode.md:63, 185, 251, 274–278, 395` (`AC-OG-07`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:191–205`
  - `design/gdd/power-rankings.md:505–541` (`Formula J`)
  - `design/gdd/time-and-turn.md:8, 258–261`
  - `production/plans/living-world-observer-god-mode.md:406, 467` (`R11`)
  - `design/registry/entities.yaml:4264–4265`
- **Code Evidence:**
  The Phase 0 specs prescribe two requirements for Option A Observer rating cadence:
  1. On non-stride ticks where an `"announced"` auction has `fire_season == abs_season + 2`, `_start_ratings()` plans a lightweight **mirror-only batch (`budget = 0`, `"m"` mirrors only — `0` panels, `0` pairs)** into `_rating_batch`, which `_roll_ratings()` applies at `X + 2`.
  2. *"In detached Observer states (`player == null`), live `ratings` table mutations occur **ONLY** inside `_roll_ratings()`."*

  Inspecting shipped `src/gameplay/combat/ranking/rating_service.gd` reveals **three direct contradictions** if `_start_ratings()` calls `plan_season(..., budget = 0)` and `_roll_ratings()` calls unmodified `apply_batch(b)`:
  1. **Unconditional `snapshot_prev()` wipes all ranking change deltas (`prev`) on every non-stride `T-2` mirror-only batch (`rating_service.gd:959–960`):**
     ```gdscript
     func apply_batch(b: SeasonBatch) -> void:
         snapshot_prev()
     ```
     When a mirror-only batch (`b.panels == []`, `b.pairs == []`, `b.mirrors != []`) applies at `X + 2`, `snapshot_prev()` overwrites `rec["prev"]` and `rec["prev_realm"]` on all ~5,000 fighters with their current values — silently erasing every leaderboard rank-change arrow (`▲`/`▼`) across the entire world even though `0` rating panels or pairs ran.
  2. **`plan_season(..., budget = 0)` mutates the live `"ratings"` table inside `_start_ratings()` (`rating_service.gd:811, 924, 1523–1531`):**
     - `L811`: `_plan()` unconditionally runs `refresh(season_key)` at entry, scanning all ~5,000 living people, computing `build_sig()`, and mutating live `WorldDB` `"ratings"` records (`state = STALE/PROVISIONAL/GONE`, `sig`, `realm`) directly inside `_start_ratings()` — **not** inside `_roll_ratings()`.
     - `L924` / `L1523–1530`: `_plan()` unconditionally calls `_kd_slice(b, kd_fighters, year, season_in_year, met)` even when `b.budget == 0`, writing the `SEASON_RECORD` (`"r_season"`) record into `"ratings"` and queuing KD/higher-realm slice work outside the zero budget check.
  3. **Non-stride overhead:** Running full `refresh(season_key)` + `build_sig()` across ~5,000 records on non-stride mirror-only ticks defeats the lightweight mirror-only assumption during `10x` fast-forward.
- **Concrete Fix:**
  1. Specify a dedicated lightweight **`RatingService.plan_mirror_only_batch(game_seed: int, season_key: int) -> SeasonBatch`** (or `mirror_only: bool = false` early-exit fast path in `plan_season()` before `refresh(season_key)` and `_kd_slice()`) for non-stride `T-2` auction ticks that constructs an empty `SeasonBatch` (`budget = 0`, `panels = []`, `pairs = []`), populates **only** `_MarketAuctions.plan_batch_mirrors(_gd, _db, b, sheet_fn)`, and hands off to workers.
  2. Specify a guard in `RatingService.apply_batch(b)` (`rating_service.gd:960`): invoke `snapshot_prev()` **only when `not b.panels.is_empty() or not b.pairs.is_empty()`** so mirror-only batches update auction `eval_cache` without wiping `prev` / `prev_realm` leaderboard deltas.
  3. Clarify the detached mutation invariant across `#50`, `ADR-0017`, `power-rankings.md`, and `entities.yaml`: state precisely that live Elo/panel/pair/mirror **application (`apply_batch`)** occurs strictly inside `_roll_ratings()` (never on Pause/load), while `plan_season()` `refresh(season_key)` executes strictly on stride ticks inside `_pass_world_only_season()` (never on non-stride ticks, Pause, or UI reads).

---

#### P1-2 — `GameSession.sync_player()` Incomplete NPC/Cast Metadata Preservation Whitelist Under `POSSESSED_SANDBOX`

- **Primary Track:** Track 1 (`design/gdd/observer-god-mode.md`)
- **Cross-Track Impact:** Track 4 (`docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md`, `production/plans/living-world-observer-god-mode.md`)
- **Affected Spec Locations:**
  - `design/gdd/observer-god-mode.md:142` (8-key whitelist) vs `design/gdd/observer-god-mode.md:402` (`AC-OG-14`, 5-key whitelist)
  - `production/plans/living-world-observer-god-mode.md:465` (`R9`: *"preserve all 8 NPC/cast fields in `sync_player()`"*)
- **Code Evidence:**
  Shipped `GameSession.sync_player()` (`src/gameplay/session/game_session.gd:663–688`) constructs `var rec: Dictionary = player.to_dict()` (`src/gameplay/character/character.gd:345–487`), unconditionally forces `rec["created_by"] = "player"` (`L664`), and copies only 9 fields from `old` (`death_year`, `cast_key`, `thien_xu_heat`, `thien_xu_heat_last_decay_year`, `clan_id`, `former_sect_id`, `marital_status`, `late_spouse`, `late_dao_lu`), then overwrites the entire record via `db.put("people", rec)`.

  Comparing `Character.to_dict()` (`character.gd:345–487`) against live NPC records constructed by `WorldBuilder` (`src/gameplay/world/world_builder.gd:399–460, 542–547, 1761–1787`) and read by `SessionSuccession._deceased_memorial()` (`src/gameplay/session/session_succession.gd:416–419`) and `WorldTickerPruning` (`src/gameplay/world/world_ticker_pruning.gd:6–40`) shows that **neither the 5-key list in `AC-OG-14` nor the 8-key list in Rule 8 preserves critical authored/worldgen NPC fields**:
  - **Missing from `AC-OG-14` (`observer-god-mode.md:402`):** omits `divine_touched`, `prior_player`, and `has_ledger_or_biography_milestone` (meaning re-possessing a prior host via *"Return to Previous Host"* or possessing a divinely edited NPC would wipe those flags if implemented to `AC-OG-14`).
  - **Missing from BOTH Rule 8 (`L142`) AND `AC-OG-14` (`L402`):** `Character.to_dict()` does **not** emit `born_year`, `visual_age_band`, `birthplace`, `family_id`, `role`, `authored_rank`, `romance_open`, `abode_slot`, `served_under`, `nickname`, `species`, or `joined_year`. Possessing any authored/cast NPC and triggering `sync_player()` (which happens immediately on possession, on every action, and on detach) **permanently strips**:
    - `born_year` and `visual_age_band` (breaking portrait age-band lookup and `session_succession.gd:416–419` memorial snapshots),
    - `family_id` and `birthplace` (breaking kin/clan and biography origin queries),
    - `role`, `authored_rank`, `romance_open`, `abode_slot`, and `served_under` (breaking cast identity and `CastLifeEngine` / courtship metadata after Detach).
- **Concrete Fix:**
  Replace the ad-hoc 5-key / 8-key whitelist across `observer-god-mode.md:142, 402`, `ADR-0017` §3.6, and Master Plan Story 1.0 / 2.2 / `R9` with a **non-clobbering carry-forward contract** in `GameSession.sync_player()`:
  1. Preserve `old["created_by"]` whenever non-empty (only defaulting `rec["created_by"] = "player"` when `old` has no `created_by`).
  2. Copy forward every key `k` from `old` where `not rec.has(k)` (deep-copying `Dictionary`/`Array` values as needed, while letting `Character.to_dict()` remain authoritative for all `Character`-owned fields).
  3. Explicitly assert preservation of `created_by`, `cast_key`, `fixed`, `fates`, `born_year`, `visual_age_band`, `birthplace`, `family_id`, `role`, `authored_rank`, `romance_open`, `agent`, `observer_watched`, `divine_touched`, `prior_player`, and `has_ledger_or_biography_milestone` across a full Possess → Action → Detach → Re-Possess round-trip in `AC-OG-14`.

---

#### P1-3 — Non-Existent `LivingEras` Class, `living_era_started` / `living_era_milestone` Event Types, and `world_history.json` `world_eras` Key

- **Primary Track:** Track 1 (`design/gdd/observer-god-mode.md`)
- **Cross-Track Impact:** Track 3 (`design/ux/observer-and-chronicle.md`), Track 4 (`production/plans/living-world-observer-god-mode.md`)
- **Affected Spec Locations:**
  - `design/gdd/observer-god-mode.md:98` (Canonical 13-Key Auto-Pause Trigger Catalog Row 12 `world_era_change`)
  - `design/ux/observer-and-chronicle.md:586` (Surface 6.1 *Era Timeline* — *"Era Jump dropdown using authored `world_eras` boundaries from `world_history.json`"*)
  - `production/plans/living-world-observer-god-mode.md:199` (Story 5.1 — *"Era Jump dropdown using authored `world_eras` boundaries from `world_history.json`"*)
- **Code & Data Evidence:**
  1. **Zero matches for `LivingEras`, `living_era_started`, or `living_era_milestone` in `src/` or `assets/data/`:**
     - `#50` (`observer-god-mode.md:98`) maps trigger #12 (`world_era_change`, enabled by default in `story` preset) to Source System **`LivingEras` / `WorldLedgers`** and Matched Event Kinds **`living_era_started`, `living_era_milestone`**.
     - The actual shipped post-1349 living-era system lives inside **`WorldTicker._tick_living_era_chronicle()`** (`src/gameplay/world/world_ticker.gd:1366–1600`, state record `world:w_living_eras`), which emits the four concrete event types **`era_dao_congress`**, **`era_apex_cultivator`**, **`era_spirit_vein_surge`**, and **`era_frontier_omen`** (each carrying `data.era_index`), while Y1204–Y1346 Act V macro world-era mutations emit `data["world_eras"]` from **`ScriptedWorldEvents`** (`src/gameplay/world/scripted_world_events.gd:687, 1910`).
     - Implementing trigger #12 against `living_era_started` / `living_era_milestone` will cause `world_era_change` auto-pause and *"Run Until… next era"* to **never fire** on live worlds.
  2. **No `world_eras` key (and no `era` event field) in `assets/data/world_history.json`:**
     - Direct inspection of `assets/data/world_history.json` confirms its 21 top-level keys are `schema_version, _doc, data_version, start_year, sects, fallen_sects, people, events, legendary_items, territory, hidden_slots, tile_secrets, legacy_tile_secrets, famous_sites, living_cast_by_realm, cast_builds, world_data_version, depth_sects, ties, beasts, clans` — **no `world_eras` key exists**, and none of the `1,011` pre-1200 events contain an `era` key (`event_keys: ['famous', 'feature', 'id', 'item', 'kind', 'people', 'place', 'region', 'secret', 'sects', 'slot', 'text_en', 'text_vi', 'tier', 'tile', 'year']`).
- **Concrete Fix:**
  1. Update Row 12 (`world_era_change`) in `design/gdd/observer-god-mode.md:98` to bind explicitly to shipped **`WorldTicker._tick_living_era_chronicle()`** (`era_dao_congress`, `era_apex_cultivator`, `era_spirit_vein_surge`, `era_frontier_omen`, plus `data.era_index`) and **`ScriptedWorldEvents`** (`data.world_eras`) / **`WorldLedgers`**.
  2. In `design/ux/observer-and-chronicle.md:586` and `production/plans/living-world-observer-god-mode.md:199` (Story 5.1 / 1.2), replace the false assumption of a pre-existing `world_history.json` `world_eras` key with an explicit deliverable: either author a compact data-driven `era_boundaries` array in `assets/data/observer_mode.json` (e.g., pre-1200 historical year spans + Y1200+ Living World eras from `world:w_living_eras` / `WorldLedgers.eras`), or add `world_eras` explicitly as a tracked schema addition in `world_history.json` with `world_data_version` rules noted.

---

#### P1-4 — `Z1a` Pause Banner / Recap Vertical Anchor (`y = 62 px`) Omits `BAR_TOP = 16 px` (`edge_margin`), Overlapping Shipped `Z1` by `10 px`

- **Primary Track:** Track 3 (`design/ux/observer-and-chronicle.md`, `design/ux/hud.md`)
- **Cross-Track Impact:** Track 4 (`production/plans/living-world-observer-god-mode.md`)
- **Affected Spec Locations:**
  - `design/ux/observer-and-chronicle.md:65, 89, 108, 406–408, 651, 668`
  - `design/ux/hud.md:213`
  - `production/plans/living-world-observer-god-mode.md:66, 198, 417, 464, 469` (`R13`)
- **Code Evidence:**
  All three documents anchor `Z1a` (Coalesced Season Pause Banner / Fast-Forward Recap) at:
  > `y = top_bar_height + alert_row_gap` (`56 + 6 = 62 px` from `assets/data/ui_hud.json`) → pill at `y = 62..98 px` (or `y = 74..110 px` below the `12 px` cartouche overhang), claiming **`0 px` overlap against `Z1`**.

  In shipped `src/ui/greybox/map_screen.gd`, `Z1` does **not** start at `y = 0` — it starts at `BAR_TOP := 16.0` (`edge_margin`):
  - `map_screen.gd:338–339`: `const BAR_TOP := 16.0` / `var _bar_h: float = 56.0`
  - `map_screen.gd:1405–1406`: `_z1.offset_top = BAR_TOP` (**`16 px`**), `_z1.offset_bottom = BAR_TOP + _bar_h` (**`72 px`**)
  - `map_screen.gd:1462`: `_cartouche.custom_minimum_size = Vector2(170, 64)` → cartouche spans **`y = 16..80 px`** (up to **`84 px`** at `cartouche_overhang = 12`)
  - `map_screen.gd:2840`: `Z6` panel `p.offset_top = BAR_TOP + _bar_h + 8` = **`80 px`** (note: `observer-and-chronicle.md:108` correctly cites `Z6 offset_top = 80`, proving `BAR_TOP = 16` is live!)
  - `map_screen.gd:14557, 14567`: shipped `_position_alert_row()` places `Z1a` at **`BAR_TOP + _bar_h + float(_cfg.get("alert_row_gap", 6))` = `16 + 56 + 6 = 78 px`** (and cartouche-cleared row at `map_screen.gd:9074`: `BAR_TOP + _bar_h + cartouche_overhang + 6 = 90 px`).

  Anchoring `Z1a` at `y = 62 px` (`62..98 px`) causes a **`10 px` vertical overlap directly on top of `Z1` (`16..72 px`)** — and `y = 74..110 px` overlaps the `80–84 px` cartouche overhang — directly failing `AC-OG-18` and the automated `rect_overlap == 0` bounding-box assertion.
- **Concrete Fix:**
  Update every `Z1a` vertical anchor formula across `design/ux/observer-and-chronicle.md`, `design/ux/hud.md:213`, and `production/plans/living-world-observer-god-mode.md` to match shipped `map_screen.gd:14557, 14567, 9074`:
  - Standard `Z1a` top: **`y = edge_margin (BAR_TOP) + top_bar_height + alert_row_gap`** = `16 + 56 + 6 = 78 px` (pill `y = 78..114 px`, `0 px` overlap vs `Z1` `16..72 px` and `Z6` `offset_top = 80` because the pill is horizontally inside `[Z6_right + 8, right_dock_left - 8]`).
  - Cartouche-cleared fallback (if needed under overhang): **`y = edge_margin + top_bar_height + cartouche_overhang + alert_row_gap`** = `16 + 56 + 12 + 6 = 90 px` (`y = 90..126 px`, matching `map_screen.gd:9074`).

---

### P2 (Should-Fix / Improvement)

#### P2-1 — `derived_floor(p)` (`#51` Formula E) Leaves Key Tier Predicates Unpinned to Code/Data

- **Primary Track:** Track 2 (`design/gdd/npc-agency-and-arcs.md`)
- **Affected Spec Locations:** `design/gdd/npc-agency-and-arcs.md:257–271` (Formula E), `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:232`
- **Evidence:**
  Formula E defines:
  - `derived_floor(p) = 0` if `(is_featured_cast OR arc_id != "" OR realm_index >= 3 OR rank_norm == "tong_chu" OR is_active_prodigy OR prior_player)`
  - `derived_floor(p) = 1` else if `(is_cast OR realm_index >= 2 OR rank_raw in SENIOR_AND_CORE_RANKS OR rating_rank <= 50 OR holds_unique_relic OR has_strong_tie OR has_strong_mortal_player_tie)`

  While `SENIOR_AND_CORE_RANKS` is cleanly pinned to `ties.gd:30–38` + `sect_members.gd:24–35` (`9` ranks), the Variable table (`L265–270`) omits exact data/code definitions for four boolean predicates:
  1. `is_featured_cast` vs `is_cast` (e.g., whether `is_featured_cast` means `p.cast_key` in `cast_life_events.json`'s `246` featured cast while `is_cast` means any `p.get("cast_key", "") != ""` of the `1,851` living authored cast — note that `1,851` people in Tier 1 at cadence `3` already contributes `~617` evaluations/season, so an accidental swap would skew the `~1,287` mean evaluations/season budget significantly).
  2. `is_active_prodigy` (which trait/root/age/realm criterion qualifies?).
  3. `has_strong_tie` and `has_strong_mortal_player_tie` (which tie kinds or strength threshold qualify, e.g., `dao_lu`/`ket_nghia`/`su_do`/`blood_feud` or `abs(strength) >= 50`?).
- **Concrete Fix:**
  Add a compact predicate definition table to `npc-agency-and-arcs.md` Formula E (and mirror in `npc_agency.json` schema notes) pinning the exact data/code predicate for each boolean so GDScript and native C++ `world_core` implementations produce bit-identical Tier 0 / Tier 1 / Tier 2 sets.

---

#### P2-2 — `design/ux/character-sheet.md` Partially Synced for Detached Observer Mode & `Biography` Contracts

- **Primary Track:** Track 3 (`design/ux/character-sheet.md`)
- **Affected Spec Locations:** `design/ux/character-sheet.md:74–76, 92, 96, 296–334, 408`
- **Evidence:**
  While `character-sheet.md` updated its header (`L5`), Navigation tree (`L45–54`), and Tabs list (`L74–76`) for `Biography` and Observer/Sandbox contextual controls, four downstream sections of the same file still reflect the pre-Observer spec:
  1. **Internal default-tab contradiction:** `L76` states `Biography` is the *"default first tab on NPC sheets in detached Observer Mode"*, whereas `L92` (Entry Table) and `L96` still state *"Default tab is Overview for the player and Interact for another person"* without the detached Observer exception (`person.md:470` states it cleanly).
  2. **`Data Requirements` (`L296–318`):** Mentions only `GameQuery.character(s, person_id)` and omits `GameQuery.biography(s, pid, opts)` and any `Biography` / Ambition-Route row from the Owning System table (`L302–318`).
  3. **`Events Fired` (`L321–334`):** Omits the contextual Observer/Sandbox `C5` signals (`[★ Watch / ★★]`, `[✦ Intervene]`, `[⚡ Possess]`) introduced in `L54` and `observer-and-chronicle.md` Surface 5.1.
  4. **Functional AC (`L408`):** Covers only 5-tab player mode (`L417` mentions `6 mortal / 5 detached Observer tabs` in a screenshot AC, but no functional `[GdUnit]` AC in `character-sheet.md` specifies the detached Observer 5-tab layout or `Biography` default).
- **Concrete Fix:**
  Sync `character-sheet.md` Entry Table (`L92, 96`), `Data Requirements` (`L296–318`), `Events Fired` (`L321–334`), and `[GdUnit]` AC (`L408`) with `person.md:469–470` and `observer-and-chronicle.md` Surface 5.1 / 6.

---

#### P2-3 — `docs/architecture/architecture.md:208–210` Omits `finalize_sandbox_death()` from the `GameSession` API Boundaries Block

- **Primary Track:** Track 4 (`docs/architecture/architecture.md`)
- **Affected Spec Locations:** `docs/architecture/architecture.md:207–210`
- **Evidence:**
  `architecture.md:208–209` lists the ADR-0017 `GameSession` Actions as:
  `enter_observer_mode, enable_sandbox_mode, observer_step, god_mode_op, possess_npc, detach_to_observer, observer_set_watch, observer_pin_replay`
  It omits **`finalize_sandbox_death()`**, which is a mandatory `## Action.` in `ADR-0017` §3.1/§3.2/Key Interfaces, `#50` Rule 2 Step B & `AC-OG-02`, and Master Plan `AC-OG-25` (`ui_frontend_rule_test.gd` facade allowlist).
- **Concrete Fix:**
  Add `finalize_sandbox_death` to `docs/architecture/architecture.md:208–209`.

---

#### P2-4 — `observer_season_fight_budget` Configurable Range Mismatch Between `#50` and `#44`

- **Primary Track:** Track 5 (`design/gdd/power-rankings.md`)
- **Cross-Track Impact:** Track 1 (`design/gdd/observer-god-mode.md`)
- **Affected Spec Locations:**
  - `design/gdd/observer-god-mode.md:265` — Range: **`1,000–60,000`** (default `6,000`)
  - `design/gdd/power-rankings.md:529` — Range: **`2,000–20,000`** (default `6,000`)
- **Evidence:**
  Both documents agree on the default (`6,000`), but specify conflicting valid data-file clamp ranges (`1,000–60,000` vs `2,000–20,000`), which can cause `DataRegistry` schema-validation tests or config validators to disagree.
- **Concrete Fix:**
  Align both docs (and `entities.yaml:9886–9900` notes) to one single canonical range — e.g., **`2,000–20,000`** (matching the 2-tick `X → X + 2` overlap ceiling) or **`1,000–60,000`** (matching `season_fight_budget`).

---

### P3 (Minor Polish / Nit)

#### P3-1 — `design/gdd/systems-index.md:5` Stale Upstream Amendment Count (`7` vs `8`, Omitting `#44`)

- **Primary Track:** Track 5 (`design/gdd/systems-index.md`)
- **Affected Spec Locations:** `design/gdd/systems-index.md:5`
- **Evidence:**
  Line 5 states `and 7 upstream GDD amendments [#1, #4, #5, #12, #28, #32, #43]`, omitting `#44` (`design/gdd/power-rankings.md`, which was substantively amended on `2026-12-14` with `Formula J`). Meanwhile `ADR-0017:35, 37, 488, 560` and `production/plans/living-world-observer-god-mode.md:5, 52, 56` all consistently report **8** upstream GDD amendments (`#1, #4, #5, #12, #28, #32, #43, #44`).
- **Concrete Fix:**
  Update `design/gdd/systems-index.md:5` to `and 8 upstream GDD amendments [#1, #4, #5, #12, #28, #32, #43, #44]`.

---

## Verified Sound Areas (Code-Audited Pass)

The following high-risk contracts were audited directly against live GDScript, JSON data, and the Godot 4.7 extension API and verified **sound** (no speculative defects raised):

- **`MoneyLedger` Conservation & Purse Flows (`money_ledger.gd:45–93, 477–489`):** Formula B / Formula H equation matches `MoneyLedger.season_check()` verbatim; ephemeral `MoneyLedger.new(s.db, s.player)` works cleanly across both market-enabled and marketless worlds (`_books()` creates `m_books` safely); between-tick delta conservation window (`gap_w`) and Possession/Detach purse handoffs (`_promote_heir_purse` before `is_player = true`; `_mark_prior_player(s, prev_id, false, true)` zeroing `old_rec["linh_thach"] = 0.0` before `"detach"` transfer) conserve `|gap_w| < 1e-5` exactly.
- **Two-Step `POSSESSED_SANDBOX` Death Pipeline (`session_succession.gd:170–452, 999–1016`):** Routing sandbox host death through `SessionSuccession.end_life()` (`is_continue = ... and not s.is_sandbox_mode()` → One-Life settlement branch, keeping dead `s.player` non-null until calling actions like `cultivate(10)` return) followed by `GameSession.finalize_sandbox_death()` avoids null-player mid-action crashes and guarantees zero `w_succession_escrow` / `CodexStore` / `AchievementStore` residue.
- **Detached World-Only Tick & Null-Player Safety (`world_ticker.gd:267–325, 1140–1328`, `market_auctions.gd:474–490`, `market_pavilion.gd:923`):** `WorldTicker.tick()`, `MarketAuctions.auto_resolve_open_auctions(..., null, ...)`, and `MarketPavilion.tick_manual_leaks(...)` all accept `player == null` / `player_id == ""` cleanly, and skipping player-only `_yearly()` inside `_pass_world_only_season()` avoids null `player.sect_id` dereferences.
- **Non-Flushing Watch Flag & S11 Pruning Hygiene (`world_db.gd:1967–1995`, `world_ticker_pruning.gd:89–111, 311–507`):** Dedicated `WorldDB.set_person_flag_raw()` correctly avoids `peek_record()`/`get_record()`'s `_fetch_record()` deferred-age flush; hash-based `agent_phase_id(pid)` decouples Formula A cadence from `person_slots_view()`; dedicated `npc_agency_keep_years = 10` overriding `cast_key`/`fixed` blanket exemption cleanly addresses the `world_ticker_pruning.gd:328–329` save-bloat trap.
- **Compact Hybrid Travel & Godot 4.7 API (`world_continent.json`, `continent_data.gd:104–109`, `travel_rules.json`, `extension_api-4-7.json`):** Verified exact counts (`1,494` places, `670` routes, `654` hub places, `840` off-network feeders, `36` `"lane"` sea routes, `v_road = 54`, `v_sea = 90`, `v_fly = [135, 200, 290, 400]`), Godot 4.7 `PackedInt32Array` / `PackedFloat32Array` (and non-existence of `PackedInt16Array`), `FoldableContainer`, `Control.focus_behavior_recursive` / `mouse_behavior_recursive` / `accessibility_live`, `AccessibilityServer.AccessibilityLiveMode`, `DisplayServer.accessibility_should_reduce_animation`, and `PopupMenu.search_bar_enabled`.
- **Canonical Enum & Data Parity:** `Ties.DAO_LU_CELIBATE_ELDER_RANKS` (`7` ranks) + `SectMembers` (`chan_truyen`, `chap_su` = `9` `SENIOR_AND_CORE_RANKS`), `SectPolitics._REL_NAMES = ["peace", "pact", "feud", "war", "truce"]`, `ui_hud.json` `Friendly >= 30`, `cast_life_events.json` (`246` featured cast, `154` scenarios, `2`/`1` baseline caps), `world_history.json` (`2,014` people, `50` active / `11` fallen sects, `34` legendary items, `1,011` events), `43/43` AC parity across `#50` (`26`) + `#51` (`17`) / `ADR-0017` / Master Plan, all `11/11` bidirectional upstream GDD back-links, and `bash .agents/scripts/registry.sh validate` (`752` entities, `34` TRs, `52` architecture stances, `0` errors).
- **Art Bible & Accessibility Compliance (`art-bible.md §§4, 7.11, 7.12, 7.17`):** Unified §7.12 double focus ring (`bone` outside `#E8D9B5`, `ink` inside `#2B2118` on both wood and parchment), §4 Cinnabar exception strictly restricted to final irreversible commits, brass `#C9A25A` banned on parchment, `<= 2 flashes/s` ceiling, and `128×128` RGBA icon contract all verify cleanly.

---

## Phase 0 Readiness Verdict

**`HOLD`**

**Rationale:** Zero `P0` architectural blockers remain — the overall Phase 0 design (detached `session_mode`, `MoneyLedger` delta conservation, two-step sandbox death pipeline, Option A 2-slot rating cadence, S8.3 hybrid travel/SoA plan-of-record, S11 `npc_agency_keep_years = 10` pruning, and `SAVE_VERSION = 3` / 8-key `frontend` schema) is well-engineered and mostly verified against live code. However, **4 concrete code-verified `P1` defects** (`P1-1` `RatingService` mirror-only `snapshot_prev()` / `refresh()` contradiction, `P1-2` `sync_player()` dropping authored NPC fields like `born_year`/`visual_age_band`/`family_id`/`birthplace`/`role`, `P1-3` non-existent `LivingEras`/`living_era_started`/`world_eras` references, and `P1-4` `Z1a` `y = 62 px` overlapping shipped `Z1` `16..72 px` by `10 px`) would directly break Phase 1–2 implementation or automated acceptance gates if left unresolved. Resolving these 4 `P1` items (plus the 4 `P2` cleanups and 1 `P3` nit) clears the package cleanly for **`ADR-0017` Acceptance** and Phase 1 kickoff.
