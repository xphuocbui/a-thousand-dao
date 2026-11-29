# ADR-0007: The Frontend's Own Block in Save Files

## Status
Accepted (the user's decision 2026-11-24: outliner pins "Save them"; amended 2026-11-29 for pre-job snapshot + off-main-thread write and expanded 4-key typed `"frontend"` schema aligned with `ADR-0011` Decision 5 & `save-load.md` Rules 11–12).

## Date
2026-11-24

## Last Verified
2026-11-29 (Godot 4.7.1; verified against `tests/unit/ui/ui_outliner_test.gd`, `design/gdd/save-load.md` Rules 11–12, `design/gdd/guidance-layer.md:144` Ruling A3, and `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md` Decisions 5 & 6.4)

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

## Related
- `docs/architecture/adr-0006-game-session-facade.md` (Decision 6: off-main-thread jobs; narrow facade)
- `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md` (Decisions 5 & 6.4: expanded 4-key `"frontend"` schema, typed load guards, and off-main-thread backup-swap save execution)
- `design/gdd/save-load.md` (Rules 11–12), `design/gdd/guidance-layer.md` (Rule 7 / Locked Ruling A3),
  `design/gdd/time-and-turn.md` (Rule 7), `design/gdd/debug-terminal.md` (OQ-5 Option A),
  `design/ux/outliner.md`, `design/ux/hud.md`
