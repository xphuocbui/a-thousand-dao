# ADR-0007: The Frontend's Own Block in Save Files

## Status
Accepted (the user's decision 2026-11-24: outliner pins "Save them"; amended 2026-11-29 for pre-job snapshot + off-main-thread write and expanded 4-key typed `"frontend"` schema aligned with `ADR-0011` Decision 5 & `save-load.md` Rules 11–12; amended 2026-12-14 for the 8-key Observer/Map `"frontend"` schema aligned with `ADR-0017`; **amended 2026-12-16 — Living World Grand-Sim v2 Addendum for `era_shift` & `great_power_shift` auto-pause toggles and default `sect_realms` Observer launch lens**).

## Date
2026-11-24

## Last Verified
2026-12-16 (Godot 4.7.1; amended for Living World Grand-Sim v2 against `production/plans/living-world-grand-sim-v2.md`, `design/gdd/dynamic-ages-and-lineages.md` `#52`, `design/gdd/observer-god-mode.md` `#50`, `design/gdd/npc-agency-and-arcs.md` `#51`, `design/gdd/sects.md` `#26`, `design/gdd/living-world-tick.md` `#28`, `tests/unit/ui/ui_outliner_test.gd`, `design/gdd/save-load.md` Rules 11–12, `design/gdd/guidance-layer.md:144` Ruling A3, `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md` Decisions 5 & 6.4 + 2026-12-14/2026-12-16 Amendments, `docs/architecture/adr-0014-world-scale-and-simulation-budget.md`, `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md`, `src/ui/greybox/map_save_coordinator.gd`, and `src/gameplay/session/game_session.gd:718-766`)

## Decision Makers
The user ("Save them", 2026-11-24, when asked whether outliner pins should survive a reload; 2026-11-29 ratifications of `save-load.md` Rules 11–12, `guidance-layer.md` Locked Ruling A3, and `ADR-0011` off-thread save & 4-key `"frontend"` schema), with the assistant drafting.

## Summary
A save file is `GameSession.to_dict()` written by the map screen. The frontend's own UI-only bookkeeping (`outliner_pins` plus Phase C focus/stop-flag convenience keys) goes beside it as one top-level key, `"frontend"`. Before launching the save job, `MapScreen` snapshots a deep copy of the `"frontend"` block on the **main thread** and passes it into the `BackgroundCall` worker job, which attaches `out["frontend"]` and runs `JSON.stringify` + `SaveStore.write()` **off the main thread** (eliminating the main-thread save hitch that previously violated `ADR-0006` Decision 6); on load, `_on_load_done` validates each key with per-field typed guards. `GameSession` never reads or writes `"frontend"`, and the save version does not change.

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.7 (installed 4.7.1) |
| **Domain** | Persistence (save files), UI |
| **Layer** | Presentation |
| **Knowledge Risk** | LOW: plain `Dictionary` and `JSON` through the existing `SaveStore`; no post-cutoff API |
| **Post-Cutoff APIs Used** | None |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | **ADR-0006** (`docs/architecture/adr-0006-game-session-facade.md`, GameSession Facade and Frontend Rule; Proposed): the frontend may not add UI-only state to `GameSession`, and multi-MB save serialization / disk I/O must run off the main thread (Decision 6). **ADR-0011** (`docs/architecture/adr-0011-save-format-and-worlddb-persistence.md`, Save Format and WorldDB Persistence; Proposed — Decisions 5 & 6.4): governs the off-main-thread `<dst>.swap` backup-swap write pipeline, full-precision compact `JSON.stringify(data, "", false, true)`, and the expanded 4-key `"frontend"` schema with per-field typed load guards. |
| **Enables** | Any later frontend-only convenience state worth keeping with a save (starting with Phase C `focus_baselines`, `once_per_bottleneck`, and `once_per_lifespan`, plus future window history or map camera), as keys in the same block |

## Context
The outliner (`design/ux/outliner.md`) pins up to 12 people, and Phase C Guidance/HUD focus checks (`design/ux/hud.md:576–588`, `design/gdd/guidance-layer.md:144` Locked Ruling A3) track per-`(focus, params)` risk baselines and once-per-bottleneck / once-per-lifespan acknowledgment flags. Pins lived only in `user://outliner_pins.cfg`, keyed by world seed and player id, so they did not travel with a save: loading an older save showed the pins as they were last set, not as they were saved, and a copied save file had none. None of these UI convenience fields are simulation state (no simulation rule or RNG draw reads them), so putting them into `GameSession` would bloat the facade against ADR-0006's aim of a narrow boundary. In addition, the original 2026-11-24 Write path attached `"frontend"` and called `SaveStore.write()` inside `_on_save_done()` on the main thread, creating a multi-MB `JSON.stringify` + disk I/O hitch that violated ADR-0006 Decision 6; the 2026-11-29 amendment moves attachment and writing into the worker job.

## Decision
*(See the `2026-12-14 Amendment` below for the extended 8-key `"frontend"` block adding four optional Observer/Map UI keys alongside the four mortal keys documented here.)*

- **Write (Amended 2026-11-29 — Off-Main-Thread Save Pipeline, `ADR-0006` D6 & `ADR-0011` D6.4).** Before launching the
  `BackgroundCall` save job, `MapScreen` **must** snapshot a deep copy of the `"frontend"` block (and sidecar display
  metadata) on the **main thread** and pass it into the worker job. Inside the worker job, after `session.to_dict()`
  returns `out`, the worker attaches `out["frontend"] = frontend_snapshot` and executes
  `JSON.stringify(out, "", false, true)` + `SaveStore.write()` (using `ADR-0011`'s `<dst>.swap` backup-swap protocol)
  + sidecar write + `_save_rows()` **off the main thread**, eliminating main-thread serialization and disk I/O hitches.
- **Expanded 4-Key Schema (Amended 2026-11-29 — Aligned with `ADR-0011` Decision 5 & `guidance-layer.md:144` Ruling A3).**
  The `"frontend"` block carries four strictly UI-only convenience keys owned exclusively by `#37` Game UI (never
  affecting simulation state or `session.rng`):
  ```json
  {
    "outliner_pins": ["<person_id>"],
    "focus_baselines": { "<focus_and_params_key>": "<risk_band>" },
    "once_per_bottleneck": false,
    "once_per_lifespan": false
  }
  ```
  - `outliner_pins` (`Array[String]`): oldest-first pinned person IDs, deduplicated and capped at `outliner_pins_max` (`12`).
  - `focus_baselines` (`Dictionary`): persisted per-`(focus, params)` risk-band baselines used by `#37` to raise `"Check focus: <reason>"`.
  - `once_per_bottleneck` (`bool`): once-per-bottleneck stop acknowledgment flag.
  - `once_per_lifespan` (`bool`): canonical persisted `<= 10%` lifespan-warning acknowledgment flag (passed into `GameSession.multi_begin()` as `params.lifespan_warn_acknowledged` and updated from `multi_step()`'s `lifespan_warn_triggered` / `lifespan_warn_reset` outputs, retiring the split-brain `GameSession.lifespan_warn_acknowledged` field per `time-and-turn.md` Rule 7).
  - On Continue-mode succession (`design/ux/hud.md:580`), `#37` clears `focus_baselines`, `once_per_bottleneck`, and `once_per_lifespan`.
- **Read & Per-Field Typed Load Guards (Amended 2026-11-29 — `save-load.md` Rule 11 & `ADR-0011` Decision 5).**
  `_load_game` (the load job) passes `d.get("frontend", null)` through untouched; `_on_load_done` validates the block
  and every key independently so malformed or partial `"frontend"` payloads never crash on the main thread or deadlock
  `GameMenu` (`_menu.set_busy(false)`):
  1. If `block` is `null` or not `Dictionary`, leave live pins in `user://outliner_pins.cfg` untouched and default `focus_baselines = {}`, `once_per_bottleneck = false`, `once_per_lifespan = false`.
  2. `outliner_pins`: `OutlinerPins.from_save(world_key, block)` checks `block.get("outliner_pins") is Array` before iterating (deduplicated, capped at `outliner_pins_max`); on missing or mistyped value, returns safely leaving live pins intact.
  3. `focus_baselines`: checks `block.get("focus_baselines") is Dictionary` (validating nested risk-band entries); defaults to `{}` if absent or mistyped.
  4. `once_per_bottleneck` and `once_per_lifespan`: each checks `is bool`; defaults to `false` if absent (e.g., pre-Phase-C saves) or mistyped, never aborting pin restore.
- **Older saves.** A save without `"frontend"` (before 2026-11-24) leaves the pins as they are in `user://outliner_pins.cfg`
  and defaults the three Phase C keys to `{}` / `false` / `false`. A 2026-11-24 save with only `{"outliner_pins": [...]}`
  restores its pins and defaults the three Phase C keys cleanly.
- **During play** `user://outliner_pins.cfg` stays the live store for pins, so pins still survive a crash between saves.
- `GameSession.load_dict` ignores unknown keys, so the block needs no save-version bump (`SAVE_VERSION = 3`, `ADR-0011`);
  any future frontend-only convenience key is added inside `"frontend"` with a typed load guard, never at the top level.

## Alternatives Considered
1. **A `GameSession` member and an Action `set_pins` (or `GameSession.lifespan_warn_acknowledged`).** Rejected: UI toggles
   would become jobs and the facade would carry UI-only convenience state no simulation rule reads (`ADR-0006`).
2. **A separate file per save (`<slot>.ui.json`).** Rejected: two files per save can drift apart or be copied singly.
3. **Keep the ConfigFile only.** Rejected by the user ("Save them").
4. **Attach `"frontend"` and run `SaveStore.write()` on the main thread after `to_dict` returns.** Superseded (2026-11-29):
   violated `ADR-0006` Decision 6 by running multi-MB `JSON.stringify` and disk I/O on the UI thread; replaced by
   main-thread pre-job snapshotting + off-main-thread attach and write (`ADR-0011` Decision 6.4).

## Consequences
- **Positive:** Pins and Phase C focus/stop-flag conveniences load with the save they were made in; zero change to
  `GameSession`, its simulation determinism/RNG, or `SAVE_VERSION`; zero main-thread save hitch (`ADR-0006` D6);
  malformed `"frontend"` keys degrade per-field without crashing or deadlocking `GameMenu`.
- **Negative:** `MapScreen` snapshots `"frontend"` before dispatching a save job and restores it on load; a second
  frontend (the Debug Terminal, `#36` OQ-5 Option A) writes saves without `"frontend"`, which loads cleanly as live pins
  untouched and Phase C flags reset to defaults.

## Validation Criteria
- `tests/unit/ui/ui_outliner_test.gd` `test_a_save_carries_the_pins_and_a_load_restores_them_adr_0007`: the block's JSON
  round trip, restore-as-saved, an older save leaving the pins, the cap and repeats.
- Milestone 0 Track 2 verification (`save-load.md` Rules 11–12, `ADR-0011`):
  - Save path snapshots `"frontend"` on the main thread pre-job and runs `out["frontend"]` attach + `JSON.stringify` +
    `SaveStore.write()` strictly inside the worker job (zero main-thread `SaveStore.write()`).
  - Unit tests verify per-field typed load guards across all 4 keys (`outliner_pins`, `focus_baselines`,
    `once_per_bottleneck`, `once_per_lifespan`): mistyped or missing keys (e.g., `outliner_pins: 123`,
    `focus_baselines: []`, `once_per_lifespan: "yes"`, or non-Dictionary `"frontend"`) never throw or deadlock
    `_menu.set_busy(false)`, and `GameSession` simulation/RNG state is unaffected.

## 2026-12-14 Amendment (Systems #50 Observer & God Mode & #51 All-Agent NPC Agency — Extends Shipped 4-Key `save["frontend"]` Block to 8 Keys & `MapSaveCoordinator` Extension)

Preserving all prior accepted decisions above verbatim, Systems `#50 Observer & God Mode` (`design/gdd/observer-god-mode.md`) and `#51 All-Agent NPC Agency, Travel & Emergent Arcs` (`design/gdd/npc-agency-and-arcs.md`) extend the shipped 4-key `save["frontend"]` block to 8 keys by adding four strictly UI-only optional Observer/Map keys (with **zero** `SAVE_VERSION` bump and **zero** `GameSession` / `WorldTicker` / `session.rng` coupling):

1. **Canonical 4 Optional Observer/Map Keys (`save["frontend"]`, aligned across `ADR-0011`, `ADR-0017`, `save-load.md`, `observer-god-mode.md`, and `design/ux/observer-and-chronicle.md`):**
   ```json
   {
     "outliner_pins": ["<person_id>"],
     "focus_baselines": { "<focus_and_params_key>": "<risk_band>" },
     "once_per_bottleneck": false,
     "once_per_lifespan": false,
     "observer_last_run_speed": "1x",
     "observer_auto_pause": {
       "preset": "story",
       "spoiler_safe_duels": true,
       "watched_npc_death": true,
       "watched_npc_duel": true,
       "world_realm_ascension_hoa_than_plus": true,
       "watched_sect_war_or_treaty": true,
       "watched_sect_succession_or_rebellion": true,
       "world_catastrophe_or_cycle": true,
       "watched_npc_arc_climax": true,
       "watched_npc_realm_breakthrough": true,
       "watched_npc_major_bond": true,
       "watched_arc_stage_advance": false,
       "world_artifact_forged_or_claimed": false,
       "world_era_change": true,
       "run_until_target_reached": true
     },
     "observer_drawer_open": false,
     "map_traveler_filter": {
       "mortal": "off",
       "observer": "watched"
     }
   }
   ```
   - **`observer_last_run_speed`** (`String` in `{"1x", "4x", "10x"}`, default `"1x"`): stores the user's preferred running clock speed. Saves **always** load paused (`speed_id = "pause"`) for safety; clicking Resume restores `observer_last_run_speed`. Never persists `"pause"`.
   - **`observer_auto_pause`** (`Dictionary`): strict 15-key allowlisted map containing:
     - **13 canonical boolean trigger keys** (verbatim from `design/gdd/observer-god-mode.md` Rule 5, default `"story"` values shown above): `watched_npc_death` (`true`), `watched_npc_duel` (`true`), `world_realm_ascension_hoa_than_plus` (`true`), `watched_sect_war_or_treaty` (`true`), `watched_sect_succession_or_rebellion` (`true`), `world_catastrophe_or_cycle` (`true`), `watched_npc_arc_climax` (`true`), `watched_npc_realm_breakthrough` (`true`), `watched_npc_major_bond` (`true`), `watched_arc_stage_advance` (`false`), `world_artifact_forged_or_claimed` (`false`), `world_era_change` (`true`), `run_until_target_reached` (`true`).
     - **2 declared non-trigger UI sub-keys**: `"preset"` (`String` in `{"quiet", "story", "everything", "custom"}`, default `"story"`) and `"spoiler_safe_duels"` (`bool`, default `true`).
     - Missing keys default from `assets/data/observer_mode.json`.
   - **`observer_drawer_open`** (`bool`, default `false`): remembers whether the God-Mode Drawer was open when saved; restored on load **only** when `session.is_sandbox_mode() == true` (forced `false` in non-sandbox modes).
   - **`map_traveler_filter`** (`Dictionary` `{mortal: String, observer: String}` where each value is in `{"off", "watched", "arc_leads", "elites"}`, defaults `{"mortal": "off", "observer": "watched"}`): persists the MapView traveler overlay filter independently per play mode so mortal runs default to `"off"` while detached Observer runs default to `"watched"`.
2. **`MapSaveCoordinator.parse_frontend_block()` & `GameSession` Static Validation Helpers (`src/ui/greybox/map_save_coordinator.gd:187-214`, `src/gameplay/session/game_session.gd:718-766`):**
   - Unifies the extended 8-key schema (extending the shipped 4-key block to 8 keys) across **both** `src/ui/greybox/map_save_coordinator.gd` (`parse_frontend_block()`) and shipped `GameSession.validate_frontend_block()` / `GameSession.clear_frontend_life_block()` (`src/gameplay/session/game_session.gd:718-766`, pure stateless `## Read-only.` static helpers — or delegating cleanly to one shared 8-key validator; NEVER storing or reading `"frontend"` in `session_persistence.gd`) so every key validates independently with per-field typed load guards:
     - `observer_last_run_speed`: checks `is String` and membership in `{"1x", "4x", "10x"}`; any other value (including `"pause"`, numbers, or `null`) degrades to `"1x"`.
     - `observer_auto_pause`: checks `is Dictionary`; copies only the 13 allowlisted boolean trigger keys (`watched_npc_death` .. `run_until_target_reached`) whose values pass `is bool`, plus the 2 declared non-trigger UI sub-keys (`"preset"` validated as `String` in `{"quiet", "story", "everything", "custom"}`, default `"story"`; `"spoiler_safe_duels"` validated as `is bool`, default `true`), discarding unknown keys and filling absent keys from `assets/data/observer_mode.json` defaults.
     - `observer_drawer_open`: checks `is bool`; defaults to `false`, and `_on_load_done` applies it only when `session.is_sandbox_mode() == true`.
     - `map_traveler_filter`: checks `is Dictionary` and validates `"mortal"` and `"observer"` entries independently against `{"off", "watched", "arc_leads", "elites"}`; absent or mistyped entries default independently to `"off"` (mortal) and `"watched"` (observer).
   - **Continue-mode succession preservation (`GameSession.clear_frontend_life_block()`):** On Continue-mode succession, `clear_frontend_life_block()` clears only the 3 life-scoped mortal keys (`focus_baselines`, `once_per_bottleneck`, `once_per_lifespan`) while preserving `outliner_pins` **and all 4 Observer/Map keys** (`observer_last_run_speed`, `observer_auto_pause`, `observer_drawer_open`, `map_traveler_filter`).
   - Legacy saves lacking the 4 Observer keys preserve the 4 mortal keys verbatim and initialize the 4 Observer keys cleanly to defaults. Malformed Observer keys never abort mortal pin restoration, throw on the main thread, or deadlock `GameMenu` (`_menu.set_busy(false)`).
3. **Strict UI-Only Isolation (Zero Simulation Read of `"frontend"`):**
   - `GameSession` instances, `WorldTicker`, `NpcAgencyEngine` (`S8.3`), and `session.rng` **never** store, read, write, or hash `save["frontend"]` for simulation logic (including `outliner_pins`, which remain presentation-only and never feed `S8.3` agency tier derivation). Shipped `GameSession.validate_frontend_block()` and `clear_frontend_life_block()` are strictly pure stateless static presentation-validation helpers never invoked by simulation ticks or `to_dict()`/`load_dict()`. On each `observer_step()` call, the UI passes a lightweight read-only copy of `observer_auto_pause` into `GameSession.observer_step(speed_id, auto_pause_prefs, run_until)` solely for post-tick pause banner filtering without storing UI preferences inside `WorldDB`.
   - Main-thread pre-job deep-copy snapshotting and off-main-thread attach + `SaveStore.write()` (`ADR-0006` D6 & `ADR-0011` D6.4) apply unchanged to all 8 keys, including Observer wall-time rolling autosaves and `divine_checkpoint_1..3` pre-intervention snapshots.
4. **Amendment Validation Criteria:**
   - Unit tests in `tests/unit/ui/` and `tests/unit/session/` verify both `MapSaveCoordinator.parse_frontend_block()` and `GameSession.validate_frontend_block()` / `clear_frontend_life_block()` across all 8 keys (including all 15 allowlisted `observer_auto_pause` sub-keys: 13 canonical boolean triggers + `"preset"` + `"spoiler_safe_duels"`): valid round-trip, legacy 4-key saves, Continue-mode succession preserving all 4 Observer keys alongside `outliner_pins`, malformed `observer_last_run_speed` (`"pause"`, `10`, `null`), unknown keys / non-bool trigger values / invalid `"preset"` / non-bool `"spoiler_safe_duels"` in `observer_auto_pause`, `observer_drawer_open: true` suppressed when `sandbox_mode == false`, partial/mistyped `map_traveler_filter`, zero impact on mortal `outliner_pins`, and zero `GameSession` / `session.rng` drift.

## 2026-12-16 Amendment (Living World Grand-Sim v2 Addendum — Smart Auto-Pause Toggles & Default Observer Launch Lens)

Preserving all prior accepted decisions and the 2026-12-14 8-key schema above verbatim, **Living World Grand-Sim v2** (`production/plans/living-world-grand-sim-v2.md`, cross-referenced with `#52` `design/gdd/dynamic-ages-and-lineages.md`, `#50` `design/gdd/observer-god-mode.md`, `#51` `design/gdd/npc-agency-and-arcs.md`, `#26` `design/gdd/sects.md`, `#28` `design/gdd/living-world-tick.md`, `ADR-0011`, `ADR-0014`, and `ADR-0017`) extends `save["frontend"]` with zero `SAVE_VERSION` bump and zero `GameSession` / `WorldTicker` / `session.rng` coupling:

1. **Additive Smart Auto-Pause Toggles (`save["frontend"].observer_auto_pause`, `15 -> 17` Allowlisted Sub-Keys):**
   - Adds two strictly UI-only boolean trigger toggles inside `save["frontend"].observer_auto_pause` (extending the strict allowlist from 15 to **17 sub-keys**: the 13 existing trigger keys + `era_shift` + `great_power_shift` + `"preset"` + `"spoiler_safe_duels"`):
     - **`era_shift`** (`bool`, default **`true`** across all presets and legacy upgrades): pauses Observer playback when the world transitions into a new Dynamic Named Age (`#52`).
     - **`great_power_shift`** (`bool`, default **`true`** in standard/`"story"` and dramatic/`"everything"` presets and legacy upgrades; **`false`** under the `"quiet"` preset): pauses Observer playback on `#1` Continental Hegemon change, Great Power promotion into Top-6, or Great Sect demotion/collapse out of Top-6 (`#52:87`, `#50:109`, `#26`).
   - **Zero Z1 Width Overhead (`0 px`):** Both toggles render strictly inside the existing Z1 Auto-Pause popover (**`0 px` extra Z1 horizontal width**), keeping the Z1 Observer `1280×720` chrome budget intact (`994 px <= 1,228 px`, leaving `234 px` free alongside the `<= 140 px` Dynamic Era Pill).
   - **Backward-Compatible Per-Field Typed Load Guards:** Both `MapSaveCoordinator.parse_frontend_block()` and static `GameSession.validate_frontend_block()` / `clear_frontend_life_block()` validate `era_shift` and `great_power_shift` independently (`is bool`):
     - Legacy `SAVE_VERSION = 3` saves omitting either key (or containing non-bool values) cleanly default `era_shift = true` and `great_power_shift = true` (or `great_power_shift = false` when `"preset" == "quiet"`) without aborting other `observer_auto_pause` or mortal keys.
     - Continue-mode succession (`clear_frontend_life_block()`) preserves both keys alongside the rest of `observer_auto_pause`.

2. **Default Observer Launch Map Lens (`sect_realms`):**
   - When launching or entering detached Observer Mode without a previously saved strategic map lens preference (fresh `new_game(start_mode = "observer")`, first Observer entry, or legacy save with unset/invalid lens), `MapView` / `MapScreen` defaults to **`sect_realms`** (Political Realms lens, `#50`/`#52`/`#26`), paired with the Z4 4-pinned Observer bar (`sect_realms | live_dramas | titans_relics | terrain`) + `64 px` `[Lenses]` popover (`legacy_ruins` + the 5 existing lenses; `10` total, hotkeys `Shift+1..0` across all modes + Z4 `[Lenses]` popover click so bare `1/2/3` stay Observer speeds and bare `0` stays Mortal camera zoom-fit, `Z4 <= 480 px` at `720p`).
   - Any optional persisted UI lens preference lives strictly inside `save["frontend"]` (never in `WorldDB` or `GameSession`), validated against the 10 allowlisted lens IDs (`sect_realms`, `live_dramas`, `titans_relics`, `legacy_ruins`, `terrain`, `development`, `goods`, `diplomatic_war`, `market_auctions`, `qi_danger`), degrading to `"sect_realms"` in Observer Mode when absent or mistyped.

3. **Grand-Sim v2 Validation Criteria:**
   - Unit tests in `tests/unit/ui/` and `tests/unit/session/` verify 17-key `observer_auto_pause` JSON round-trip, legacy 15-key and 4-key save hydration (`era_shift == true`, `great_power_shift == true`), mistyped-value fallback (`era_shift: "yes"`, `great_power_shift: 1` -> `true`), Continue-mode preservation, `0 px` extra Z1 width in `crawl_ui.gd` at `1280×720`, and default `sect_realms` Observer launch lens when saved lens is unset.

## Related
- `docs/architecture/adr-0006-game-session-facade.md` (Decision 6: off-main-thread jobs; narrow facade)
- `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md` (Decisions 5 & 6.4 + 2026-12-14 & 2026-12-16 Amendments: `"frontend"` schema, typed load guards, and off-main-thread backup-swap save execution)
- `docs/architecture/adr-0014-world-scale-and-simulation-budget.md` (2026-12-14 & 2026-12-16 Amendments)
- `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (Accepted; amended 2026-12-16 — Observer & God-Mode facade, 17-key `observer_auto_pause` catalog, and `map_lens_data` strategic lenses)
- `design/gdd/save-load.md` (Rules 11–12), `design/gdd/guidance-layer.md` (Rule 7 / Locked Ruling A3),
  `design/gdd/time-and-turn.md` (Rule 7), `design/gdd/debug-terminal.md` (OQ-5 Option A),
  `design/gdd/sects.md` (`#26`), `design/gdd/living-world-tick.md` (`#28`),
  `design/gdd/observer-god-mode.md` (`#50`), `design/gdd/npc-agency-and-arcs.md` (`#51`),
  `design/gdd/dynamic-ages-and-lineages.md` (`#52`),
  `design/ux/outliner.md`, `design/ux/hud.md`, `design/ux/observer-and-chronicle.md`,
  `production/plans/living-world-grand-sim-v2.md`
- `src/ui/greybox/map_save_coordinator.gd` (`parse_frontend_block()`), `src/gameplay/session/game_session.gd` (`validate_frontend_block()`, `clear_frontend_life_block()`)
