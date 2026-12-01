# Story 003: `GameSession` Wiring, Durable Milestones, Cross-System Hooks & Debug Terminal Parity

> **Epic**: Achievements (Thành Tựu) (`m2-achievements`)
> **Status**: Done
> **Layer**: Foundation
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/achievements.md` (`#32`, Rules 2–3, 5–8, 10, `AC-AC-04`, `AC-AC-06`, `AC-AC-11..AC-AC-13`, `AC-AC-17a`, `AC-B01..AC-B03`, `AC-B05..AC-B06`, `AC-B08`)
**Requirement**: `TR-ach-001`, `TR-session-001`, `TR-save-001`, `TR-save-004`, `TR-codex-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0014: World Scale, Tick Order & Simulation Budget`, `ADR-0002: Random Streams`
**ADR Decision Summary**: Injects `AchievementStore`/`Achievements` into `GameSession` so all unlock evaluation and atomic profile writes execute inside serialized session actions/lifecycle jobs and emit `newly_earned_achievements` in `ADR-0006` return payloads (`0` RNG draws, `0` per-NPC world-tick cost); persists durable `Character` & `GameSession` milestone fields under additive `SAVE_VERSION = 3` immune to S11 pruning; wires player milestone hooks across all sibling systems; and delivers Debug Terminal cheat/display parity.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: MEDIUM risk on Godot 4.7.1 (`ADR-0006`, `ADR-0011`, `ADR-0014`): `GameSession` executes off the main thread inside `BackgroundCall` (single-job ownership guarantees thread-safe `AchievementStore` writes before `out` returns); `SAVE_VERSION = 3` additive fields must normalize JSON float-parsed integer keys (e.g., `breakthrough_ages` string/float keys → `int -> float`) for JSON-normalized deep equality (`TR-save-001`); `Crypto.new().generate_random_bytes(8)` mints `playthrough_id` with `0` `session.rng` draws.

**Control Manifest Rules (this layer)**:
- Required: Keep `GameSession` as the sole evaluator of achievements (`_check_achievements()` inside `run()` and lifecycle methods returning `newly_earned_achievements` + `{"kind": "achievement"}` in `_events`); keep `SAVE_VERSION = 3` with additive idempotent load defaults and JSON-normalized deep equality; keep durable `player_milestones` / `breakthrough_ages` / `hoa_than_root_tier` / `ever_joined_sect` on `Character` immune to S11 `WorldDB.prune_events()`; evaluate achievements strictly on player actions/lifecycle with zero per-NPC work in `WorldTicker.tick()`; keep `src/gameplay/` free of `src/ui/` and `src/debug_terminal/` imports.
- Forbidden: Never bump `SAVE_VERSION` to `4` for additive milestone fields; never consume `session.rng` draws in `playthrough_id` minting or `_check_achievements()`; never reset `session.cheated = false` during Continue-mode `succeed_heir()` or `succeed_rebirth()`; never emit `GameSession` signals to UI frontends; never run achievement checks inside `WorldTicker.tick()`.
- Guardrail: Post-action `_check_achievements()` overhead stays `< 1 ms`; `SAVE_VERSION = 3` save/load stays `<= 2.0 s` p95 off-thread and `<= 25 MiB`; `WorldTicker.tick()` adds `0 ms` overhead.

---

## Acceptance Criteria

*From GDD `design/gdd/achievements.md` (Rules 2–3, 5–8, 10, `AC-AC-04`, `AC-AC-06`, `AC-AC-11..AC-AC-13`, `AC-AC-17a`), scoped to this story:*

- [x] **AC-1 (`GameSession` injection, `ADR-0006` `newly_earned_achievements` payload & zero-RNG invariance — `AC-AC-04`, `AC-AC-06`, `AC-B01`, `AC-B02`)**: `GameSession._init(game_data, llm_service, dao_do_tree = null, codex_inst = null, achievements_inst = null)` accepts `Achievements`, `AchievementStore`, or `null` (defaulting to in-memory `AchievementStore.new("")`); `GameSession.run(action)` and lifecycle methods (`new_game`, `load_dict`, `succeed_heir`, `succeed_rebirth`) automatically call `_check_achievements()` at completion, returning `"newly_earned_achievements": Array` of badge summaries (`{id, name, desc, category, one_life, requires_tribulation, life, year, age}`) and appending `{"kind": "achievement", "achievement": summary}` to `_events`; OS-entropy `playthrough_id` minting produces distinct non-empty IDs for two One Life `new_game(42, ...)` runs with identical `rng.seed`/`rng.state` so Run 1's death never taints Run 2; and `_check_achievements()` consumes `0` draws from `session.rng` with `0` per-NPC evaluation in `WorldTicker.tick()`.
- [x] **AC-2 (Durable `Character` / `GameSession` milestone fields, Continue-heir flat `heir_baselines`, `cheated` persistence & `SAVE_VERSION = 3` round-trip — `AC-AC-12`, `AC-AC-13`, `AC-B03`, `AC-B05`)**: `Character` persists deep-copied `breakthrough_ages: Dictionary` (`int -> float`, normalized on `from_dict()`), `hoa_than_root_tier: int` (snapshotted once on player-controlled `r == 4` entry, never overwritten by later root changes), `ever_joined_sect: bool` (initialized `true` whenever `sect_id != ""`, latched on `join_sect()` / sect founding / event sect join, never cleared on `leave_sect()`), and `player_milestones: Dictionary` (`milestone_id -> true`, immune to S11 `WorldDB.prune_events()`); `GameSession` persists `continue_generation: int` (default `1`), `fated_continue_generation: int` (`1` on Fated `new_game`, `0` on `tu_dinh`, incremented on Continue succession **only** when the newly active life has `birth_mode == "thien_dinh"`), and flat `heir_baselines: Dictionary` (captured inside `succeed_heir()` strictly before `_check_achievements()`, cleared on `new_game()` and `succeed_rebirth()`); `session.cheated` persists `true` across Continue `succeed_heir()` and `succeed_rebirth()`; `SAVE_VERSION = 3` save/load round-trips all fields under JSON-normalized equality; and inheriting a high-realm/high-craft/ranked/Grade-5-abode NPC heir triggers `0` Turn-0 achievement pops while later player-earned feats unlock cleanly.
- [x] **AC-3 (Cross-system player milestone writers across all live systems — `AC-AC-17a`, Ruling A2 Decision #2)**: Wire player-only (`c.is_player`) milestone writes into `GameSession` and peer services for every badge condition: breakthrough (`breakthrough_ages[r]` before `_pass_season()` and before Cap `#23` age burn, plus single-shot `hoa_than_root_tier` at `r == 4`), root change (`player_linh_can_changed`), `#10` Đạo Đồ non-start Chaos-gated node (`dao_do_chaos_opened`, verifying Turn-0 start `id == 0` does NOT trigger), `#13` full multi-piece Artifact Set equip (`equipped_full_set`, verifying 2-piece partial bonus on a 3-/4-piece set does NOT trigger), `#16` Artifact Refining (`natal_attuned` on `attune_natal`, `refined_t4_artifact` on Tier-4 forge or tier-raise), `#18` *Phù Bảo* sealing completion (`phu_bao_sealed`), `#19` Spirit Beasts & Insect Colonies (`beasts` on player tame, `natal_beast_bound` on `bind_natal_beast`, `insect_colonies` on player hatch/colony), `#20` Great Seat Auction lot win (`auction_lot_won`), `#21` real cross-realm combat win (`cross_realm_win` against `enemy.realm_index >= player.realm_index + 1`, explicitly excluding `spar`, `#44` rating sims, and Tribulation waves), `#22` Tribulation survival (`player_tribulation_survived`), `#26` Sect Head promotion or sect founding (`sect_leader_or_founded`), `#31` Legendary Quest completion (`legendary_quest_completed`), `#44` `ratings.apply_batch()` completing with player `state == RatingService.RATED` (`van_dinh_rank`), and `#46` pinned tie (`bond_companion_or_disciple` for `pin.dao_lu == true` OR `pin.su_do == player.id`, explicitly excluding becoming an NPC's disciple where `pin.su_do == npc.id`).
- [x] **AC-4 (Debug Terminal parity, `--set` cheat flag & `TerminalViews.achievements()` upgrade — `AC-AC-11`, `AC-B06`, `AC-B08`, `AC-DBG-T06`)**: `TerminalApp` injects its `achievements` into `GameSession.new(..., codex_store, achievements)` and renders `newly_earned_achievements` from action/lifecycle returns (including on `new`/`load`/succession); CLI `--set` flags `session.cheated = true` on every created or loaded session (`new`, `new quick`, `load`); bare `debug`, `debug templates`, unknown `debug` subcommands, invalid `debug item named`, and invalid `buildgen` archetypes leave `session.cheated == false`; `achievements`/`thanhtuu` works cleanly at the start menu when `session == null`; and `TerminalViews.achievements()` displays `earned / total` grouped by the `6` categories, earned `life`, `năm <year>`, and `tuổi <age>`, `[One Life]`/`[Tribulation]` tags, explicit yellow warnings for `Tự Định`, `cheated`, `death_reloaded`, `continue`, and `tribulation_enabled == false`, plus any `store.take_notice()` quarantine warning.

---

## Implementation Notes

*Derived from `ADR-0002`, `ADR-0006`, `ADR-0011`, `ADR-0014`, and `design/gdd/achievements.md` Rules 2–3, 5–8, 10:*

- In `src/gameplay/character/character.gd`:
  - Add persisted fields `breakthrough_ages: Dictionary = {}`, `hoa_than_root_tier: int = 0`, `ever_joined_sect: bool = false`, and `player_milestones: Dictionary = {}`.
  - Serialize all four with deep copies in `to_dict()` (storing `breakthrough_ages` stringified or int keys normalized back to `int -> float` in `from_dict()` so JSON-normalized round-trip equality holds cleanly).
- In `src/gameplay/session/game_session.gd`:
  - Add `var achievement_store: AchievementStore` and `var achievements: Achievements`, initialized in `_init()` mirroring `codex` / `codex_store`.
  - Add persisted playthrough fields `continue_generation: int = 1`, `fated_continue_generation: int = 0`, and `heir_baselines: Dictionary = {}` in `to_dict()` / `load_dict()` (legacy saves missing `fated_continue_generation` default to `continue_generation` if `player.birth_mode == "thien_dinh"` else `0`; keep `SAVE_VERSION = 3`).
  - Add helper `_record_milestone(milestone_id: String)` that sets `player.player_milestones[milestone_id] = true` only when `player != null and player.is_player`.
  - Capture `player.breakthrough_ages[player.realm_index] = player.age` (and `if player.realm_index == gd.realm_index("hoa_than") and player.hoa_than_root_tier == 0: player.hoa_than_root_tier = clampi(player.linh_can.base_count(), 1, 5)`) immediately when entering a new realm in both normal breakthrough and post-Tribulation survival — strictly **before** `_pass_season()` ticks age or Cap `#23` burns lifespan.
  - Capture flat `heir_baselines` inside `succeed_heir()` before calling `_check_achievements()`, using the exact keys in `achievements.md` Rule 5 (`"skill:dan_dao"`, `"skill:luyen_khi"`, `"skill:phu_luc"`, `"skill:tran_phap"`, `"skill:linh_thuc"`, `"skill:ngu_thu"`, `"max_formation_level"`, `"beasts"`, `"insect_colonies"`, `"variants"`, `"age"`, `"dao_do_nodes"`, `"dao_do_keystones"`, `"abode_grade"`, `"van_dinh_rank"`), and initialize `player.ever_joined_sect = (player.sect_id != "")`.
  - Update `succeed_heir()` and `succeed_rebirth()` to increment `continue_generation += 1`, increment `fated_continue_generation += 1` iff `player.birth_mode == "thien_dinh"`, NEVER reset `cheated = false`, and return `"newly_earned_achievements"`.
  - Add `_check_achievements() -> Array` returning formatted badge summary Dictionaries (`{id, name, desc, category, one_life, requires_tribulation, life, year, age}`), appending `{"kind": "achievement", "achievement": summary}` to `_events`, and attaching `"newly_earned_achievements"` to `run()`, `new_game()`, `load_dict()`, `succeed_heir()`, and `succeed_rebirth()`.
  - Wire sibling milestone writers at the exact call sites in `game_session.gd` (refining `custom_forge`/`named_forge`/`tier_raise`/`commission_tier_raise`/`attune_natal`, `_finish_sealing_step` for `phu_bao_sealed`, `bind_natal_beast`/`hatch_insect`/taming, auction winner settlement, combat win handler checking `not is_spar` & non-tribulation, tribulation survival, sect join/promotion/founding, legendary quest completion, `_apply_batch()` setting `van_dinh_rank` when `RATED`, Đạo Đồ node open checking `nd.gated and nd.kind != "start"`, equip checking full multi-piece Artifact Set `>= 2` pieces, and tie pin creation checking `pin.dao_lu or pin.su_do == player.id`).
- In `src/debug_terminal/terminal_app.gd` and `terminal_views.gd`:
  - Pass `achievements` into `GameSession.new(..., codex_store, achievements)` and display `newly_earned_achievements` returned by session calls (avoiding duplicate checks).
  - Upgrade `TerminalViews.achievements()` to match `achievements.md` Rule 10 (6 categories, `age`, `[One Life]`/`[Tribulation]` tags, yellow warnings for `death_reloaded`/`continue`/`tribulation_enabled == false`/`cheated`/`tu_dinh`, and `store.take_notice()`).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001–002: `meta_achievements.json` schema, `AchievementStore` atomic I/O, and `Achievements.met()` rule logic.
- Story 004: `GameQuery.achievements_view()` and synthetic 11th book in `GameQuery.codex_view()`.
- Story 005: `MapScreen` GUI toast stack, `CodexWindow` 11th tab, startup quarantine banner UI polish, and run-and-observe screenshots.

---

## Files

- `src/gameplay/character/character.gd`
- `src/gameplay/session/game_session.gd`
- `src/debug_terminal/terminal_main.gd`
- `src/debug_terminal/terminal_app.gd`
- `src/debug_terminal/terminal_views.gd`
- `tests/integration/meta/achievements_session_integration_test.gd`
- `tests/integration/meta/achievements_milestones_integration_test.gd`
- `tests/integration/meta/achievements_terminal_parity_test.gd`

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `GameSession` injection, `newly_earned_achievements` payload, OS-entropy `playthrough_id`, and zero-RNG invariance
  - Given: `GameSession` constructed with an injected temp-file `AchievementStore` and two One Life `new_game(42, ...)` sessions without custom `spec.playthrough_id`
  - When: Executing qualifying actions via `session.run(action)` and lifecycle methods (`new_game`, `load_dict`, `succeed_heir`, `succeed_rebirth`), plus killing Run 1 into `CodexStore` and saving/reloading Run 2
  - Then: Every action/lifecycle return contains `"newly_earned_achievements"` (`Array` of complete summary dicts) and appends `{"kind": "achievement"}` to `_events`, persists to the injected store, consumes `0` extra `session.rng` draws, and Run 1 & Run 2 have distinct non-empty `playthrough_id` values with identical `rng.state` so Run 2 stays `death_reloaded == false`
  - Edge cases: `GameSession.new(gd, llm)` with default `achievements_inst = null` uses in-memory `""` and performs `0` writes to `user://achievements.json`

- **AC-2**: Durable fields, Continue-heir flat `heir_baselines`, `cheated` persistence, and `SAVE_VERSION = 3` round-trip
  - Given: (a) A Continue-mode playthrough where Life 1 sets `cheated = true` and succeeds via `succeed_heir()` / `succeed_rebirth()`; (b) a clean Continue-mode playthrough succeeding via `succeed_heir()` into a Nascent Soul NPC heir already meeting `dan_dao = 6`, level-5 array, `1` beast, `2` variants, `105` Đạo Đồ nodes, Grade-5 `"claimed"` abode, `#1` *Vấn Đỉnh Bảng*, and age `310.0`; and (c) S11 `WorldDB.prune_events()` deleting old `player_breakthrough` events
  - When: Completing succession, round-tripping `to_dict()` → `load_dict()` under `SAVE_VERSION = 3`, checking Turn-0 unlocks, and then performing player-earned progress (`luyen_khi 3 → 5`, taming a beast, completing `apply_batch()` while `RATED`, breaking through to `hoa_than`)
  - Then: (a) `cheated` stays `true` in Life 2 (`0` unlocks); (b) Turn-0 `newly_earned_achievements == []`, flat `heir_baselines` and durable `Character` fields round-trip deep-equally under JSON-normalized comparison, and each post-succession player-earned feat unlocks its badge cleanly; (c) pruned events never affect `breakthrough_ages` or `player_milestones`
  - Edge cases: Legacy pre-Phase-B1 save missing `breakthrough_ages`, `hoa_than_root_tier`, `fated_continue_generation`, and `heir_baselines` loads cleanly with safe defaults

- **AC-3**: Cross-system player milestone hooks (`AC-AC-17a` + M1 hooks)
  - Given: Eligible Fated sessions exercising each system in turn (`#10` Đạo Đồ keystone/Chaos/`100` nodes, `#12` Fated Continue gen `3`, `#13` full Artifact Set, `#16` Natal attune & Tier-4 refine, `#18` *Phù Bảo* seal, `#19` beast tame / Blood-Soul bond / insect colony, `#20` auction win, `#21` cross-realm win, `#22` Tribulation survival, `#26` Sect Head / founded sect, `#31` Legendary Quest, `#44` *Vấn Đỉnh Bảng* Top 10 & `#1`, `#46` Dao Companion / master-side disciple, `#47` Grade-5 `"open"` & `"claimed"` abode)
  - When: Performing both valid triggers and negative-control non-triggers (Turn-0 Chaos start `id == 0`, 2-piece partial of 3-piece set, friendly `spar` cross-realm win, becoming an NPC's disciple `pin.su_do == npc.id`, Grade-5 rented residence, Generations 1–2 `tu_dinh` → Generation 3 `thien_dinh`)
  - Then: Every valid trigger writes its durable milestone and unlocks its exact badge once; every negative control leaves the milestone unset and unlocks `0` badges
  - Edge cases: NPCs performing equivalent feats in `WorldTicker.tick()` never write `player_milestones` or unlock player achievements

- **AC-4**: Debug Terminal `--set`, pre-validated `debug`/`buildgen`, start-menu access, and `TerminalViews.achievements()`
  - Given: `TerminalMain` / `TerminalApp` launched (a) with `--set cultivation_realms.breakthrough.chance_min=0.95`, (b) cleanly running `debug`, `debug templates`, `debug nope`, `debug item named bad_id`, and `buildgen bad_arch`, (c) running `achievements` / `thanhtuu` before starting a life (`session == null`), and (d) viewing achievements while `death_reloaded == true` or `tribulation_enabled == false`
  - When: Executing commands and inspecting rendered lines
  - Then: (a) forces `cheated == true` across `new`, `new quick`, and `load`; (b) keeps `cheated == false`; (c) prints grouped `earned / 40` cleanly with no `"No life in progress"` error; (d) renders `6` category groups, `tuổi <age>`, `[One Life]`/`[Tribulation]` tags, explicit yellow status warnings, and any `store.take_notice()` text
  - Edge cases: `store.take_notice()` prints once and clears cleanly

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/meta/achievements_session_integration_test.gd` (6/6 passed), `tests/integration/meta/achievements_milestones_integration_test.gd` (8/8 passed), and `tests/integration/meta/achievements_terminal_parity_test.gd` (3/3 passed) — all 17/17 new integration test cases passed via headless GdUnit4 (`0 errors, 0 failures, 0 orphans, exit code 0`).
- Regression: `tests/unit/meta/achievements_catalogue_and_store_test.gd` (4/4 passed), `tests/unit/meta/achievements_rules_test.gd` (5/5 passed), `tests/unit/meta/achievements_test.gd` (7/7 passed), `tests/unit/session/save_load_hardening_test.gd` (9/9 passed), and `tests/integration/ui/ui_frontend_rule_test.gd` (2/2 passed) — all 27/27 regression test cases passed via headless GdUnit4 (`0 errors, 0 failures, 0 orphans, exit code 0`).

**Status**: [x] Verified (44/44 total test cases passing across 8 suites)

---

## Dependencies

- Depends on: `production/epics/m2-achievements/story-001-achievement-catalogue-and-store-hardening.md`, `production/epics/m2-achievements/story-002-eligibility-gates-evaluators-and-heir-anti-exploit.md`
- Unlocks: `production/epics/m2-achievements/story-004-game-query-achievements-and-synthetic-codex-book.md`, `production/epics/m2-achievements/story-005-codex-achievements-tab-hud-toasts-and-quarantine-banner.md`
