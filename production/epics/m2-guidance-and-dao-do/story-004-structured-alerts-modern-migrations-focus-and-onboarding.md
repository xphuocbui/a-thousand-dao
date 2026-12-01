# Story 004: Structured Alerts Schema, Modern System Migrations, Extended `StateSnapshot`, Focus Previews & Onboarding Engine

> **Epic**: Guidance Layer & Đạo Đồ Polish (Tầng Chỉ Dẫn & Đạo Đồ)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/guidance-layer.md` (Core Rules 2, 3, 7, 8, 9, 10; Formulas F1, F4, F5, F7; `AC-GL-12`, `AC-GL-17` through `AC-GL-24`, `AC-GL-29`)
**Requirement**: `TR-session-001`, `TR-sim-001`, `TR-save-004`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0007: Frontend's Own Block in Save Files`, `ADR-0002: Random Streams`, `ADR-0003: Fight-Based Power Ratings`, `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: `Advisor`, `StateSnapshot`, and `GameQuery.focus_previews()` stay stateless pure-peek read facades returning deep copies memoized ephemerally in `GameSession._read_cache` (`ADR-0006`) with `0` `session.rng` draws (`ADR-0002`) and `O(1)` `#44` qualitative `band_fight_odds(E_qual)` peeks (`ADR-0003`); focus risk baselines and `once_per_bottleneck`/`once_per_lifespan` stop flags live strictly in `#37`'s validated 4-key `"frontend"` save block cleared on succession (`ADR-0007`, `ADR-0011`); and contextual onboarding hints persist exclusively in `PlayerSettings` (`user://settings.cfg`) outside save slots (`ADR-0011`).
**ADR Version**: `ADR-0006`: `2026-11-29`; `ADR-0007`: `2026-11-29`; `ADR-0002`: `2026-11-29`; `ADR-0003`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0013`: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Plain `RefCounted` GDScript (`Dictionary.duplicate(true)`, `ConfigFile` in `PlayerSettings`) is LOW-risk on Godot 4.7.1 (`godot-471-api-probes-2026-11-29.md` Probe #1); `ADR-0006`/`ADR-0011` carry `MEDIUM` risk for pre-job `"frontend"` save snapshotting before off-thread `BackgroundCall` writes.

**Control Manifest Rules (this layer)**:
- Required: Emit structured localizable keys (`title_key`, `body_key`, `params`, `label_key`) alongside `#33`/`#36` backward-compatible fallback text (ready for M3 `.po` lookup without introducing M3 translation dependencies in M2); store `focus_baselines`, `once_per_bottleneck`, and `once_per_lifespan` strictly inside `"frontend"` (`ADR-0007`) and validate every key independently on load with safe fallbacks; keep `PlayerSettings` (`user://settings.cfg`) isolated via `path == ""` in-memory mode during tests; add `advisor_min_ehp_ratio: 1.25` to `assets/data/combat_rules.json` (data-driven, never hardcoded).
- Forbidden: Never store UI-only onboarding hints or focus baselines inside `GameSession.to_dict()` or `WorldDB`; never trigger Ambush/Blind trial fights inside `focus_previews()`; never scan Tier-1 markets for banned breakthrough pills/main herbs or call retired v1 `beasts.feed_cost()`; never escalate Grade-1 Cave Abode unpaid upkeep with zero upkept works into a Z5 `Check focus` stop.
- Guardrail: `GameQuery.focus_previews(s)` executes in `< 1 ms` using `O(1)` qualitative `band_fight_odds(E_qual)` and `_read_cache`; `autoplay.gd` passes a 20-year smoke run with zero regressions.

---

## Acceptance Criteria

*From GDD `design/gdd/guidance-layer.md` (Phases B2–B4 — `AC-GL-12`, `AC-GL-17` through `AC-GL-24`, `AC-GL-29`):*

- [x] **Canonical 13-Key Alert Schema, F1 Z1a Folding & Modern Cross-System Migrations (`AC-GL-12`, `AC-GL-17`, `AC-GL-18`, `AC-GL-19`, `AC-GL-20`, `AC-GL-29`)**: Every entry returned by `Advisor.alerts(s)` and `Advisor.goals(s)` carries all 13 canonical keys (`id, kind, group, severity, title_key, body_key, params, icon_key, target_window, target_subject, snoozable, escalate_seasons, cli_command`) plus backward-compatible `text`/`command`/`action` (`autoplay.gd` passes 20-year smoke); F1 deterministic sort (`blocking -> warning -> opportunity`, `urgent -> warn -> goal -> tip`, registration order) and Z1a overflow folding (`+N !` blocking vs `+N` non-blocking, safe at `slot_cap = 0`) match exact F1 arithmetic; and `Advisor` covers all modern approved systems: **`#20` Market** (deletes banned Tier-1 breakthrough pill/herb scans; adds `auction_soon:<place>`, `auction_open:<place>`, `claim_box:<place>`; passes regional `place_id` in `market_price_estimate`), **`#19` Spirit Beasts/Insects** (`swarm_overload`, `beast_injured`, `beast_unfed`, `beast_advance`, `colony_evolve`; zero v1 `feed_cost`), **`#11` Edges** (`breakthrough_odds(s, {use_talisman, burn_life})`, `co_duyen_nudge`), **`#22` Tribulation** (`tribulation_ready` without wave-draw leak, `tribulation_escape_art`), **`#7` Stats** (`AC-CS-50` `pill_toxicity_cut` honoring `dan_doc_no_penalty`, `talent_pill_refused`, strict `> 20.0` `pre_ns_tam_ma`), **`#21` Combat** (`assets/data/combat_rules.json:advisor_min_ehp_ratio = 1.25`, `combat_low_zero_qi_ehp`), **`#39` The Way** (safe no-op/stub wiring when `#39` data is absent until M3), **`#47` Cave Abode** (`rec.unpaid`, Grade-1 non-drop/non-escalation rule, `abode_work_fading`, `abode_raise_pending`, `top_grade` clamp, `MapWorks`, Cap `#14`), **`#16`/`#18`** (`natal_unattuned` excluding `0/0` jewellery, refining/talisman hints), and **`#26` Sects** (`sect_duty`, `sect_threat:<id>`).
- [x] **Extended `StateSnapshot` & Structured Flicker-Free `diff(..., mode = "turn")` (`AC-GL-21`)**: `StateSnapshot.take(s)` adds `player_id`, `player_name`/`name`, `playthrough_status`, `power`/`power_rated`/`power_provisional`/`power_label_key`, `sect_id`/`sect_contribution`/`sect_standing`, `abode_grade`/`abode_unpaid_seasons`/`abode_dormant_count`, `beasts_count`/`beasts_injured`/`colonies_count`, and additive `skill_labels` (resolved from `character_stat_labels.json`, never rendering raw `"dan_dao"`) while strictly preserving `skills` as `Dictionary[String, int]`; `StateSnapshot.diff(a, b, gd, mode = "turn")` emits all 8 canonical keys (`key, from, to, delta, label_key, params, tone, text`) with display-rounded anti-flicker (`roundi`), `"age_burn"` iff `abs(Δage_extra) >= 0.05` (silent on routine `+0.25 y` aging), sect/abode/beast/skill-label entries, 3-arg default `mode = "turn"`, and `mode = "action"` filtering to toast-worthy player-action deltas (suppressing `"time"` so HUD Z1 arrows stay frozen on free actions).
- [x] **Deterministic Focus Previews, 5-Tier Risk Bands, Unified `ADR-0007` `"frontend"` Baselines & Z5 Escalation (`AC-GL-22`, `AC-GL-23`)**: `GameQuery.focus_previews(s)` / `Advisor.focus_preview(s, focus, params)` returns `_read_cache`-memoized, deterministic previews for all legal focuses (`Cultivate`, `Explore`, `Mission`, `Travel`, `ClosedDoor`, `Brew`, `Refine`, `Talisman`, `Breakthrough`, `RetreatUntilRipe`) scaled by `focus_yield_share`, with zero hidden-secret route leakage and 5-tier Risk Band (`none / low / medium / high / can_kill` combining `band_danger`, `band_encounter`, `O(1)` qualitative `#44` `band_fight_odds(E_qual)`, and `band_lethal` checking `tam_ma_after_fail >= 90.0` or `age + focus_years >= L_cap`); validates and round-trips the unified `ADR-0007` 4-key `"frontend"` save block (`outliner_pins`, `focus_baselines`, `once_per_bottleneck`, `once_per_lifespan`, cleared on Continue-mode succession, with zero split-brain `GameSession.lifespan_warn_acknowledged` field); and evaluates Z5 `Check focus` escalation (`reminder_escalate_seasons = 2` for cost-growing unmuted alerts vs. never escalating `escalate_seasons == 0` or Grade-1 abode with zero upkept works).
- [x] **Q3b Contextual Onboarding Hints Engine in `PlayerSettings` & Registered `wiki:*` Targets (`AC-GL-24`)**: Persists `new_player_hints` under `[player]` (defined in `ui_windows.json`) and `new_player_hints_user_override`, `hint_dismissed`, `hint_shown` under `[onboarding]` in `PlayerSettings` (`user://settings.cfg`, honoring `path == ""` in-memory test isolation, zero writes to `GameSession.to_dict()` or `session.rng`), resolving `hints_enabled` to `true` on Life 1 (`codex.lives_completed == 0`) and `false` automatically on Life 2+ unless manually overridden, with `[Reset Seen Hints]`; implements all 8 canonical first-use triggers (`hint_tooltip_pin`, `hint_first_focus_turn`, `hint_first_bottleneck`, `hint_first_plant_brew`, `hint_first_dao_do_point`, `hint_first_fight_formation`, `hint_first_market_auction`, `hint_first_abode`) enforcing `<= 1` `hint_shown` increment per distinct `(season_idx, screen_open)` (ignoring non-open redraws) and permanent retirement on taught action / `[Got it]` / `hint_max_shows = 3`; and registers all 8 `wiki:*` targets (`wiki:tooltips`..`wiki:cave_abode`) in `WikiData` (`assets/data/ui_terms.json`) with zero dead links and zero forced tutorial or rigged roots.

---

## Implementation Notes

*Derived from `ADR-0006`, `ADR-0007`, `ADR-0002`, `ADR-0003`, `ADR-0011`, and `ADR-0013` Implementation Guidelines:*

- Add `reminder_escalate_seasons: 2`, `risk_bands: {enc_low: 0.10, enc_med: 0.30, enc_high: 0.55, can_kill_min_chance: 0.01}`, and `onboarding: {hint_max_shows: 3}` to `assets/data/session_advisor.json`, and add `advisor_min_ehp_ratio: 1.25` to `assets/data/combat_rules.json`.
- For `#39` The Way hooks (`dao_glimpse_unused`, `dao_node_marginal`, `dao_node_dead_end`), implement safe read-only guard checks returning no-op / empty when `#39` Way data is absent so M2 incurs zero missing-data errors while remaining ready for M3 (`m3-the-way-alpha`).
- Keep `StateSnapshot.take(s).skills` strictly `Dictionary[String, int]` (exact backward compatibility for `#36` Debug Terminal and existing tests) and put human-readable label keys in the sibling `skill_labels: Dictionary`.
- Confirm all 8 `wiki:*` entries exist in `assets/data/ui_terms.json` and resolve cleanly in `WikiData` (`src/ui/windows/wiki_data.gd`), emitting structured key/fallback strings ready for M3 localization without importing or creating M3 `.po` catalogs in M2.

---

## Out of Scope

*Handled by neighbouring stories or later milestones — do not implement here:*

- Story 001–003: Phase B1 defect fixes, full Plant Plan / `retreat_until_ripe()`, and Q4 combat odds / dual diagram presets.
- Story 005: Visual HUD Z1a alert row widgets, snooze/mute UI controls, Z5 `Check focus` banner/Focus Comparison UI, onboarding footer widget, and retained screenshots.
- M3 (`m3-localization`, `m3-the-way-alpha`): `.po` string translation catalogs, `Loc`/`LocaleFormat` integration, `en_PSEUDO` tests, and live `#39` The Way graph data.

---

## Files

*Planned code, data, and test files:*

- `assets/data/session_advisor.json`
- `assets/data/combat_rules.json`
- `assets/data/ui_terms.json`
- `assets/data/ui_windows.json`
- `src/gameplay/session/advisor.gd`
- `src/gameplay/session/state_snapshot.gd`
- `src/gameplay/session/game_query.gd`
- `src/gameplay/session/game_session.gd`
- `src/ui/settings/player_settings.gd`
- `src/ui/windows/wiki_data.gd`
- `tests/unit/session/guidance_alerts_and_snapshot_test.gd` (new)
- `tests/unit/session/guidance_focus_and_onboarding_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: Canonical 13-key alert schema, F1 folding & modern system migrations (`AC-GL-12`, `AC-GL-17..20`, `AC-GL-29`)
  - Given: Fixtures covering blocking/warning/opportunity alerts, F1 folding cases (`slot_cap = 8` with `|B|=1, |N|=9`; `slot_cap = 4` with `|B|=5, |N|=3`; `slot_cap = 0` with `|B|=2, |N|=3`), `#20` auctions/claim boxes/regional `market_price_estimate`, `#19` overload/injured/unfed/advance/evolve, `#11` `breakthrough_odds({use_talisman: false, burn_life: true})` & `co_duyen_nudge`, `#22` slotted `"escape"` art, `#7` `AC-CS-50` (`tam_ma = 9` warns vs `8` silent, `dan_doc_no_penalty`, talent refusal), `#21` ward-only (`1.03×`) vs body-cultivator (`3.47×`) zero-qi eHP, `#47` Grade `>= 2` unpaid vs Grade `1` unpaid with 0 works + `top_grade` clamp, `#16` `natal_unattuned`, and `#26` hostile/embargo sect
  - When: Calling `Advisor.alerts(s)`, `Advisor.goals(s)`, `Advisor.breakthrough_odds()`, `Advisor.market_price_estimate()`, and running a 20-year `autoplay.gd` smoke check
  - Then: Every alert has all 13 canonical keys + 3 compat aliases; F1 slot counts match exact expected outputs (`shown_B`, `N_b`, `rem`, `shown_N`, `N_nb`); every modern system alert triggers/suppresses at exact documented thresholds; zero Tier-1 breakthrough pill/herb recommendations or v1 `feed_cost` calls exist; `#39` absent data produces clean no-op; and `autoplay.gd` smoke completes with zero errors.
  - Edge cases: `L_cap` / missing sect / empty inventory return clean alert arrays with zero null dereference.
- **AC-2**: Extended `StateSnapshot` & structured flicker-free `diff(..., mode)` (`AC-GL-21`)
  - Given: A turn burning `12.0` years via Cap `#23` (`80.0 -> 92.25` in `1` season), `+15` sect contribution, `-1` abode grade, `+1` injured beast, and `dan_dao` `0 -> 1`, plus a normal `1`-season turn (`+0.25 y` age, `+0.3` sub-integer `tu_vi`) and a 0-season free action
  - When: Running `StateSnapshot.take(s)` and `StateSnapshot.diff(before, after, gd)` / `diff(before, after, gd, "action")`
  - Then: `snap.skills["dan_dao"]` is `int(1)` while `snap.skill_labels["dan_dao"]` holds the label key; `diff()` emits all 8 canonical keys including `"age_burn"` (`+12.0 y`), `"sect_contribution"`, `"abode_grade"`, `"beasts_injured"`, and localized skill label; routine `+0.25 y` emits no `"age_burn"`; sub-integer `tu_vi` emits no flicker; and `mode = "action"` omits `"time"` while preserving toast-worthy deltas.
  - Edge cases: 3-arg `StateSnapshot.diff(a, b, gd)` defaults cleanly to `mode = "turn"`.
- **AC-3**: Focus Previews, 5-tier Risk Bands, `ADR-0007` `"frontend"` save block & Z5 escalation (`AC-GL-22`, `AC-GL-23`)
  - Given: A player with `focus_yield_share = 0.75`, a route with/without an undiscovered secret tile, known foes across all 5 `#44` qualitative `E_qual` bands, breakthrough fixtures at `tam_ma = 95` (`tam_ma_after_fail >= 90`) vs `tam_ma_after_fail = 80 < 90`, closed-door exceeding lifespan, `"frontend"` save/load + Continue-mode succession fixtures, and 2-season ignored `abode_upkeep_unpaid` (Grade 2 vs Grade 1 with 0 works) + idle `tree` alerts
  - When: Calling `GameQuery.focus_previews(s)`, round-tripping `"frontend"` through save/load and succession, and evaluating Z5 escalation
  - Then: Previews scale by `0.75`, are byte-identical on repeat and with/without undiscovered secret tiles (`0` RNG draws, `0` trial fights); Risk Bands classify `none/low/medium/high/can_kill` accurately (`tam_ma_after_fail = 80` is NOT `"can_kill"`); `"frontend"` round-trips cleanly and clears `focus_baselines`, `once_per_bottleneck`, and `once_per_lifespan` on succession; and `abode_upkeep_unpaid` (Grade 2) escalates at season 2 while Grade 1 (0 works) and `tree` never escalate.
  - Edge cases: Corrupted/missing keys inside `"frontend"` fall back independently per key without crashing load.
- **AC-4**: Q3b Contextual Onboarding Hints in `PlayerSettings` & `wiki:*` targets (`AC-GL-24`)
  - Given: An in-memory `PlayerSettings` (`path == ""`) with `codex.lives_completed == 0` (Life 1) vs. `>= 1` (Life 2+), plus all 8 first-use trigger states and `WikiData`
  - When: Triggering each hint, simulating 3 rapid tooltip hovers within one `(season_idx, screen_open)`, pinning a tooltip / clicking `[Got it]`, reaching `hint_max_shows = 3` across distinct opens, clicking `[Reset Seen Hints]`, and switching to Life 2 with/without manual override
  - Then: Life 1 enables hints (`new_game()` remains unrigged); rapid hovers within one `(season_idx, screen_open)` increment `hint_shown` only to `1`; taught action / `[Got it]` / 3 distinct views retire the hint; `[Reset Seen Hints]` restores eligibility; Life 2 defaults `hints_enabled == false` unless overridden; all 8 `wiki:*` targets resolve in `WikiData`; and `session.to_dict()` / `session.rng.state` remain bitwise untouched.
  - Edge cases: Non-open UI refreshes never increment `screen_open` or burn hint views.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/session/guidance_alerts_and_snapshot_test.gd` and `tests/unit/session/guidance_focus_and_onboarding_test.gd` — must exist and pass under GdUnit4

**Status**: [x] Passed — Godot 4.7.1 headless GdUnit4 (`python -I tools/run-tests-balanced.py --jobs 4`): **79/79 cases passed across 8 suites** (`0` errors, `0` failures, `0` orphans, exit code `0`):
- `tests/unit/session/guidance_alerts_and_snapshot_test.gd` (new): **8/8 PASS** (includes 20-year `autoplay.gd` smoke check)
- `tests/unit/session/guidance_focus_and_onboarding_test.gd` (new): **4/4 PASS** (`GameQuery.focus_previews()` measured `uncached=1.823 ms`, `cached=0.046 ms` with active continent `travel_dest_id` route)
- `tests/unit/session/guidance_phase_b1_test.gd`: **12/12 PASS**
- `tests/unit/session/session_reads_test.gd`: **23/23 PASS**
- `tests/unit/session/advisor_goals_test.gd`: **12/12 PASS**
- `tests/unit/session/save_load_hardening_test.gd`: **9/9 PASS**
- `tests/integration/ui/ui_frontend_rule_test.gd`: **2/2 PASS**
- `tests/unit/ui/ui_wiki_test.gd`: **9/9 PASS**

---

## Dependencies

- Depends on: `production/epics/m2-guidance-and-dao-do/story-001-phase-b1-baseline-fixes-purity-and-lifespan-thresholds.md`, `production/epics/m2-guidance-and-dao-do/story-003-q4-combat-odds-w6-and-dual-diagram-presets.md`
- Unlocks: `production/epics/m2-guidance-and-dao-do/story-005-guidance-ui-hud-alerts-plant-plan-fight-prep-and-tooltip-gate.md`
