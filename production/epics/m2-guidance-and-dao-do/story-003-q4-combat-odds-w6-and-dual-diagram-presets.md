# Story 003: Q4a Foreseen vs. Ambush/Blind Fight Odds (`W6`) & Q4b Dual Combat Formation Diagram Presets

> **Epic**: Guidance Layer & Đạo Đồ Polish (Tầng Chỉ Dẫn & Đạo Đồ)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/guidance-layer.md` (Core Rules 1, 5, 6; Formulas F3; `AC-GL-15`, `AC-GL-16`, `AC-GL-30`; Scenario Warning **W6**), `design/gdd/combat.md` (OQ `#7`, `AC-CB-64`), `design/gdd/formations.md` (Rule 9 `diagram_always`, Rule 14 Alarm Array, OQ `#8`)
**Requirement**: `TR-combat-001`, `TR-combat-002`, `TR-session-001`, `TR-sim-001`, `TR-save-004`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0001: Combat Engine in Godot`, `ADR-0002: Random Streams`, `ADR-0003: Fight-Based Power Ratings`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0011: Save Format & WorldDB Persistence`
**ADR Decision Summary**: Foreseen `24`-trial fight previews execute headless via `CombatService` (`< 50 ms`/fight, `ADR-0001`) using isolated keyed deterministic seeds (`0` `session.rng` draws, `ADR-0002`) off the main thread in `BackgroundCall` and cached in non-serialized `GameSession._read_cache` (`ADR-0006`); Ambush/Blind previews run `0` trial fights and peek stored `#44` Elo ratings in `O(1)` (`RatingService.peek_person`, `ADR-0003`); and dual Foreseen/Ambush formation diagram presets persist additively on `Character` under `SAVE_VERSION = 3` (`ADR-0011`).
**ADR Version**: `ADR-0001`: `2026-12-01`; `ADR-0002`: `2026-11-29`; `ADR-0003`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0011`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `ADR-0001` carries `HIGH` knowledge risk for Godot 4.5–4.7 GDScript runtime & headless performance (`< 50 ms`/fight; explicit `return` on typed-return overrides, typed hot loops); `ADR-0006` and `ADR-0003` carry `MEDIUM` risk for `BackgroundCall` single-job thread lifecycle and off-thread preview dispatch.

**Control Manifest Rules (this layer)**:
- Required: Route all trial fights headlessly through `CombatService.resolve()` / `FightBackend.run()` with keyed FNV-1a seeds (`RngUtils.stable_hash("odds:...")`, `0` `session.rng` draws); run Foreseen `24`-trial previews off the main thread via `BackgroundCall` and cache deep copies in non-serialized `GameSession._read_cache` keyed by `(state_revision, choice_key, preset_hash)`; peek stored ratings via `RatingService.peek_person()` with calibrated realm anchor `A_r` fallback (`0` DB writes); keep `SAVE_VERSION = 3` additive defaults for `diagram_preset_foreseen` and `diagram_preset_ambush` with idempotent legacy `c.diagram` migration.
- Forbidden: Never run trial fights on the main UI thread or for `AMBUSH`/`BLIND` effective situations; never pass stepped `sits.a` instead of `raw_sit` into `EventResolver.fight_odds()` (would corrupt Enemy Side B compilation); never bump `SAVE_VERSION` to `4` for additive preset fields; never call `RatingService.ensure()`/`refresh_person()` inside previews.
- Guardrail: Each headless trial fight `< 50 ms` (`ADR-0001`); Ambush/Blind qualitative band preview `< 0.1 ms` (`0` trial fights); main-thread UI frame time `<= 16.7 ms` (never `> 33 ms`) while Foreseen previews compute off-thread.

---

## Acceptance Criteria

*From GDD `design/gdd/guidance-layer.md` (Phase B2 — `AC-GL-15`, `AC-GL-16`, `AC-GL-30`, `W6`):*

- [x] **Foreseen `24`-Trial Off-Thread Odds, `raw_sit` Alarm Array Parity & `W6` `fight_odds(..., opts)` (`AC-GL-15a,c`, `AC-GL-30e,f`, `W6`)**: Extend `EventResolver.fight_odds(c, sheet, enemy, raw_sit = FightRequest.Situation.FORESEEN, ground_tags = [], opts = {})` (preserving 5-arg backward compatibility) so `opts` accepts `{world_seed, season_idx, preset_override, prep_offense_id, prep_defense_id, phu_bao_armed}` (**`W6`**); `Advisor.event_choice_preview()` passes **`raw_sit`** (never stepped `sits.a`) into `fight_odds()` so an active Alarm Array (`canh_gioi_tran` at home, `CaveAbode.eff_level > 0`) compiles Player Side A at `sits.a == FORESEEN` (`alarm_stepped == true`) while keeping Enemy Side B compiled strictly at `sits.b == raw_sit` (`AMBUSH` `0.7×` carried diagram); runs `odds_samples = 24` keyed deterministic trial fights (`seed_odds` keyed on `world_seed`, `season_idx`, `c.id`, `enemy.id`, `sits.a`, `sits.b`, and `preset_key` / `opts`, leaving `session.rng.state` untouched) off the main thread via `BackgroundCall` (precomputed on event activation inside the turn job or dispatched when temporary Fight Preparation overrides change `preset_hash`), caches deep copies in `GameSession._read_cache` keyed by `(state_revision, choice_key, preset_hash)`, and returns `mode == "trial_fights"`, `chance`, `ci_half_width` (`1.96 * sqrt(p*(1-p)/N)` clamped `[0, 0.50]`), `wins`, `samples: 24`, Wilson continuity bounds (`<4%`/`>96%` at `N = 24`), `sit_a`, `sit_b`, `alarm_stepped`, and `preset_used`.
- [x] **Ambush/Blind Qualitative `#44` Rating Bands & Non-Spoiler `W6` Enemy Talisman Caution (`AC-GL-15b`, `W6`)**: When effective `sits.a in {AMBUSH, BLIND}` (or when `combat_rules.json:fight_engine.enabled == false`), `Advisor.event_choice_preview()` executes **`0` trial fights** (`0` `WorldDB` writes, `0` `session.rng` draws), peeks stored `#44` ratings via `RatingService.peek_person` (calibrated `combat_rankings.json:anchors[realm]` fallback if unrated), applies `session_advisor.json:combat_preview.ambush_elo_shift (-120)` / `blind_elo_shift (-200)` and `combat_bands [0.15, 0.38, 0.62, 0.85]` into `overwhelming / favored / even / risky / deadly` with player-facing `chance == -1.0` (never exposing `%` text), AND emits a non-spoiler qualitative caution payload (`enemy_talisman_caution: bool`, `enemy_caution_key: String`, **`W6`**) whenever the enemy carries a known *Phù Bảo* or `talisman_pouch` without disclosing exact charges or trial win rates.
- [x] **Q4b Dual Foreseen vs. Ambush/Blind Formation Diagram Presets, Save Migration, `panel_payload` & Preset Alerts (`AC-GL-16`)**: `Character` persists `diagram_preset_foreseen` (`{id, level, placement, lay: bool}`) and `diagram_preset_ambush` (`{id, level, placement, lay: false}`) additively under `SAVE_VERSION = 3` (migrating legacy single-`c.diagram` saves into both slots with `lay: false` on ambush) plus `GameSession` actions to update either preset; `Diagrams.compile_for` selects `diagram_preset_foreseen` for `FORESEEN` and `diagram_preset_ambush` for `AMBUSH`/`BLIND` (or `diagram_preset_foreseen` laid at `100%` if affordable whenever the holder has `diagram_always` per `formations.md` Rule 9, falling back safely to the `#17` default line on empty/sold/over-slot/over-`reserve_cap` presets); `Diagrams.panel_payload()` and `RatingService.build_sig(p)` read `diagram_preset_foreseen` for the player (`c.diagram` for NPCs) so editing it invalidates `build_sig(p)` and triggers re-rating; and `Advisor` emits `formation_preset_unset`, `formation_preset_invalid`, and `formation_preset_fuel_short` alerts cleanly.

---

## Implementation Notes

*Derived from `ADR-0001`, `ADR-0002`, `ADR-0003`, `ADR-0006`, and `ADR-0011` Implementation Guidelines:*

- Add `combat_preview: {ambush_elo_shift: -120.0, blind_elo_shift: -200.0, combat_bands: [0.15, 0.38, 0.62, 0.85]}` to `assets/data/session_advisor.json` so all qualitative band thresholds remain 100% data-driven.
- Include `prep_offense_id`, `prep_defense_id`, and `phu_bao_armed` inside `preset_key` / `preset_hash` when computing `seed_odds` and `_read_cache` keys so toggling temporary Fight Preparation talismans or diagram overrides misses stale cached previews and produces deterministic trial odds matching real combat resolution (**W6**).
- For `W6`'s Ambush/Blind caution payload, inspect only observable/known enemy equipment/pouch state (carrying a *Phù Bảo* item or non-empty `talisman_pouch`) without reading hidden fight RNG or running simulations, returning a structured key (e.g., `"odds.caution.enemy_talisman"`) ready for the UI caution chip in Story 005.
- Precompute Foreseen event-choice previews at the end of the turn job inside `BackgroundCall` whenever a turn activates a pending combat event with effective `sits.a == FORESEEN`, and expose a read-only preview callable for `BackgroundCall` when Fight Preparation overrides change `preset_hash`.

---

## Out of Scope

*Handled by neighbouring stories or later milestones — do not implement here:*

- Story 001: Baseline `event_choice_preview` crash fix (`GL-B01`) and `CombatPower.duel` deletion (`GL-B07a`).
- Story 004: Modern non-combat Advisor alerts, `StateSnapshot.diff()` extensions, Focus Previews, and contextual onboarding hints.
- Story 005: Event Card Foreseen/Ambush UI rendering, Ambush/Blind `W6` qualitative caution chip widget, and Formation Diagram Editor dual-preset UI switcher.

---

## Files

*Planned code, data, and test files:*

- `assets/data/session_advisor.json`
- `src/gameplay/events/event_resolver.gd`
- `src/gameplay/session/advisor.gd`
- `src/gameplay/session/game_query.gd`
- `src/gameplay/session/game_session.gd`
- `src/gameplay/character/character.gd`
- `src/gameplay/crafting/diagrams.gd`
- `src/gameplay/combat/ranking/rating_service.gd`
- `tests/integration/session/q4_combat_odds_and_diagram_presets_test.gd` (new)
- `tests/unit/session/session_reads_test.gd`

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Foreseen `24`-trial off-thread odds, `raw_sit` Alarm Array parity & `W6` `opts` (`AC-GL-15a,c`, `AC-GL-30e,f`, `W6`)
  - Given: A Foundation Establishment player (`R_p = 21,500`) and rival (`R_e = 21,350`), an own-abode Alarm Array fixture (`raw_sit = AMBUSH`, active `canh_gioi_tran`), and a Fight Preparation override fixture toggling `prep_offense_id`, `prep_defense_id`, and `phu_bao_armed`
  - When: Computing `Advisor.event_choice_preview()` via `BackgroundCall` (both on event activation and after changing prep overrides) and comparing Enemy Side B compilation against real `EventResolver` resolution
  - Then: Foreseen runs exactly `24` keyed trial fights leaving `session.rng.state` and `session.to_dict()` bitwise identical; repeated reads within the same `(state_revision, choice_key, preset_hash)` hit `_read_cache`; changing `prep_offense_id`/`phu_bao_armed` changes `preset_hash` and recomputes deterministically; Alarm Array steps Side A to `FORESEEN` (`alarm_stepped == true`) while compiling Enemy Side B strictly at `AMBUSH` (`0.7×` carried diagram); and `CI_95` / Wilson floor (`<4%`/`>96%`) match F3.
  - Edge cases: `wins == 0` and `wins == 24` produce `CI_95 == 0.0` (no `NaN`) and `<4%` / `>96%` display bounds.
- **AC-2**: Ambush/Blind qualitative `#44` rating bands & `W6` non-spoiler caution (`AC-GL-15b`, `W6`)
  - Given: (a) Ambush away from home (`R_p = 21,500, R_e = 21,350 -> ΔR_eff = +30 -> E = 0.543`), (b) Blind equal rival (`ΔR_eff = -200 -> E = 0.240`), (c) unrated enemy (`-1` fallback to realm anchor), (d) `fight_engine.enabled = false`, and (e) Ambush enemy carrying a *Phù Bảo* or `talisman_pouch` vs. enemy carrying neither
  - When: Calling `Advisor.event_choice_preview()` with an instrumented `CombatService` call counter
  - Then: Trial fight count equals `0` across all 5 cases (`0` `WorldDB` writes, `0` `session.rng` draws); band keys resolve to `"even"` (`chance == -1.0`) and `"risky"` (`chance == -1.0`); unrated enemy falls back cleanly to realm anchor without calling `RatingService.ensure()`; extreme `ΔR_eff = -20,000` clamps exponent cleanly (`"deadly"`, zero overflow); and `enemy_talisman_caution == true` fires exclusively when the enemy carries a known *Phù Bảo* or `talisman_pouch`.
  - Edge cases: `BLIND` at own abode with active Alarm Array steps to `AMBUSH` (still `0` trial fights, qualitative band + `alarm_stepped == true`).
- **AC-3**: Q4b dual diagram presets, `SAVE_VERSION = 3` migration, `panel_payload` & alerts (`AC-GL-16`)
  - Given: A player setting Diagram A (`lay: true`, `fuel = 288 LT`) as `diagram_preset_foreseen` and Diagram B (`lay: false`, `fuel = 0 LT`) as `diagram_preset_ambush`, plus a legacy single-`c.diagram` save fixture, a `diagram_always` holder fixture, and an over-`reserve_cap` / low-stone (`100 LT < 288 LT`) fixture
  - When: Compiling profiles for `FORESEEN`/`AMBUSH`/`BLIND` fights, checking `Diagrams.panel_payload()` & `RatingService.build_sig(p)`, running `to_dict()` / `load_dict()`, and querying `Advisor.alerts()`
  - Then: `FORESEEN` compiles Diagram A, `AMBUSH`/`BLIND` compiles Diagram B (`0 LT` fuel, `0.7×/0.5×` share), while `diagram_always` selects Diagram A at `100%` when fuel is affordable; `panel_payload()` and `build_sig(p)` track `diagram_preset_foreseen` (and invalidate on edit) while NPCs keep `c.diagram`; save/load preserves both presets and migrates legacy saves with `lay = false` on ambush; and `Advisor` emits `formation_preset_fuel_short` / `formation_preset_invalid` / `formation_preset_unset` accurately.
  - Edge cases: Selling or unlearning an active preset falls back cleanly to the `#17` default line with zero crash.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/session/q4_combat_odds_and_diagram_presets_test.gd` — 4/4 PASSED (0 errors, 0 failures, 0 flaky, 0 skipped, 0 orphans; exit code 0)
- Regression suites verified under Godot 4.7.1 headless GdUnit4:
  - `tests/unit/session/guidance_phase_b1_test.gd` — 12/12 PASSED (0 errors, 0 failures, 0 orphans)
  - `tests/unit/session/session_reads_test.gd` — 23/23 PASSED (0 errors, 0 failures, 0 orphans)
  - `tests/unit/session/save_load_hardening_test.gd` — 9/9 PASSED (0 errors, 0 failures, 0 orphans)
  - `tests/unit/ranking/rating_service_test.gd` — 9/9 PASSED (0 errors, 0 failures, 0 orphans)
  - `tests/integration/ui/ui_frontend_rule_test.gd` — 2/2 PASSED (0 errors, 0 failures, 0 orphans)

**Status**: [x] Verified and passing under headless GdUnit4 (Godot 4.7.1)

---

## Dependencies

- Depends on: `production/epics/m2-guidance-and-dao-do/story-001-phase-b1-baseline-fixes-purity-and-lifespan-thresholds.md`
- Unlocks: `production/epics/m2-guidance-and-dao-do/story-004-structured-alerts-modern-migrations-focus-and-onboarding.md`, `production/epics/m2-guidance-and-dao-do/story-005-guidance-ui-hud-alerts-plant-plan-fight-prep-and-tooltip-gate.md`
