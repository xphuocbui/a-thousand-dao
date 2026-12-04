# Story 007: Session Facade, Guidance Layer, Rating Pure-Peek, Debug Terminal & LLM Hardening

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Application / Core
> **Type**: Integration
> **Estimate**: L (1.0 / 1.5 / 2.5 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/guidance-layer.md`, `design/gdd/power-rankings.md`, `design/gdd/data-driven-config.md`, `design/gdd/localization.md`, `design/gdd/save-load.md`, `design/gdd/debug-terminal.md`, `design/ux/hud.md`
**Requirement**: `TR-session-001`, `TR-config-001`, `TR-l10n-001`, `TR-modifiers-001`, `TR-power-002`, `TR-realms-001`, `TR-save-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0003: Fight-Based Power Ratings`, `ADR-0006: GameSession Facade and Frontend Rule`, `ADR-0010: String Externalization, Localization, and TextNorm`, `ADR-0011: Save Format and WorldDB Persistence`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0014: World Scale, Tick Order, and Simulation Budget`
**ADR Decision Summary**: Enforces the strict read-only pure-peek contract across `RatingService`, `GameSession`, `GameQuery`, `Advisor`, and `StateSnapshot` (zero `WorldDB` mutations on reads, `"?"` on `STALE` ratings, `is_life_over()` and complete method markings on `GameSession`), removes the blocking `FileAccess` l10n bypass in `GameQuery`, caches and exposes structured `Breakdown.to_dict().steps` for UI formatting, eliminates stale-cache / wasted-preview bugs and hot-loop allocations across Guidance and Debug Terminal, and hardens `LlmClient` / `LlmService` transport timeouts, response caps, URL validation, atomic config writes, and DI seams.
**ADR Version**: `ADR-0003`: `2026-11-29`; `ADR-0006`: `2026-11-29`; `ADR-0010`: `2026-11-29`; `ADR-0011`: `2026-11-29`; `ADR-0012`: `2026-11-29`; `ADR-0013`: `2026-11-29`; `ADR-0014`: `2026-12-02`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `FileAccess.store_string()` returns `bool` in Godot 4.4+ (`breaking-changes.md`); `LlmService._save_user_config()` must route through `AtomicFileStore` rather than raw `FileAccess.open(..., WRITE)`. `GameQuery` / `Advisor` memoization lives strictly inside non-serialized `GameSession._read_cache` keyed by `state_revision` (never `static var`). Preserve `tests/integration/ui/ui_frontend_rule_test.gd` allowlist invariants when adding `## Read-only.` / `## Job.` / `## Internal:` markers to `GameSession`.

**Control Manifest Rules (this layer)**:
- Required: Every `GameSession` `## Read-only.` method, `RatingService` read (`world_fight`, `ranking`), `StateSnapshot`, `Advisor`, and `GameQuery` call must leave `WorldDB` and `session.rng` completely unchanged (`ADR-0006` D1); mark every public `GameSession` method `## Action.`, `## Job.`, `## Read-only.`, or `## Internal:` (`ADR-0006` D2); mark both `PROVISIONAL` and `STALE` ratings with `"?"` (`ADR-0006` D1); return deep copies (`duplicate(true)`) and structured `Breakdown.to_dict().steps` memoized in `GameSession._read_cache` (`ADR-0006`, `ADR-0013`); route all `assets/data/l10n/` reads through injected `Loc`, never `FileAccess` inside `src/gameplay/` (`ADR-0010`, `ADR-0012`); write `user://` configs atomically via `AtomicFileStore` (`ADR-0011`).
- Forbidden: Never call `refresh_person()` inside `RatingService.world_fight()` or `ranking()`; never open `res://assets/data/l10n/*.json` via `FileAccess` inside `GameQuery` or fall back to `s.llm.language`; never leak hardcoded English strings or uncached `Breakdown.lines()` to Game UI; never wipe `_read_cache` or recompute Foreseen trial fights on a failed `run()` (`ok: false`); never leave `HTTPClient` polling without per-iteration deadline checks, disconnect checks, and response byte caps.
- Guardrail: `GameQuery.rankings()` warm stays `< 33 ms` (baseline `27.8 ms`, dropping redundant 5,000-row scans on cache hits); `GameQuery.breakdown()` warm cache hit is `< 0.1 ms`; zero `GameSession` facade regressions in `ui_frontend_rule_test.gd`.

---

## Acceptance Criteria

*From full-codebase code review (`lane1.md`, `lane2.md`, `lane5.md`, `engine.md`) mapped to `ADR-0003`, `ADR-0006`, `ADR-0010`, `ADR-0011`, `ADR-0012`, and `ADR-0013`:*

- [x] **AC-1: Pure-Peek `RatingService` & Removal of `GameQuery` `FileAccess` L10n Bypass (`TR-session-001`, `TR-config-001`, `TR-l10n-001`, `TR-power-002`)**: `RatingService.world_fight()` (`rating_service.gd:1042`) and `RatingService.ranking()` (`L1066`) call side-effect-free `peek_person()` instead of `refresh_person()`, leaving `WorldDB` (`to_dict()`, record `"state"`, table count, `_compiled`) completely unchanged; and `GameQuery._mastery_overlay_records()` (`game_query.gd:3958-3992`) contains zero `FileAccess` reads of `assets/data/l10n/*.json` and zero `s.llm.language` fallback, routing localization cleanly through injected `Loc` (returning structured keys/fallback data when `loc == null`).
- [x] **AC-2: Cached Structured `Breakdown` & `GameSession` Facade / Revision Integrity (`TR-session-001`, `TR-modifiers-001`)**: `GameQuery.breakdown(s, what)` (`game_query.gd:1006-1022`) memoizes results inside `s._read_cache` keyed by `state_revision` and returns structured `Breakdown.to_dict().steps` (replacing hardcoded English sealing-exhaustion strings at `L1021` with structured step/metadata fields), with `GameQuery.character()` (`L2888`) and `Advisor.event_choice_preview()` (`advisor.gd:3200`) likewise exposing structured `steps`; `GameSession` exposes allowlisted `## Read-only.` `is_life_over() -> bool`, marks `STALE` ratings with `"?"` in `power_of_person()` (`game_session.gd:10005`) and `GameQuery.resources()` (`game_query.gd:1035`), carries complete `## Job.` / `## Read-only.` / `## Internal:` markers on all flagged methods, hardens `fund_building()` (`L948-969`) with `_guard_mutating()` + `sync_player()` + `_bump_state_revision()`, bumps `_bump_state_revision()` inside `sync_player()`, and preserves `_read_cache` / precomputed preview odds when `run()` returns `ok: false` (`L9675-9691`).
- [x] **AC-3: `Advisor`, `StateSnapshot`, `GameQuery` Perf & Debug Terminal Hardening (`TR-session-001`, `TR-realms-001`)**: `Advisor` bounds-checks `seed_rarity_by_realm` (`L4005,4012`) and `base_ink_by_tier` (`L4501`, derived from array size instead of hardcoded `0..4`) and returns `.duplicate(true)` from `recipe_for_tag()` (`L4525`); `StateSnapshot` guards `s.gd == null or s.db == null` in `take()` (`L199`), uses `.get()` in `diff()` (`L290-343`), and clamps `maxi(1, seasons_per_year)` in `_duration()` (`L458`); `GameQuery` eliminates per-cache-hit `db.all(RatingService.TABLE)` scanning in `rankings()` (`L3374-3380`), passes `_icon_cache(s)` in `practice_fight()` (`L4734,4742`), avoids double `power_of_person()` in `character()` (`L2891-2892`), and fixes `provinces()` shallow copy (`L1167`) & missing doc comments (`L1151,2404`); `TerminalApp`/`TerminalMain`/`TerminalViews` handle `pending_perk_offer` & `pending_way_glimpse` in modal precedence, validate float args via `_is_float_arg()`, support `--codex-file=<path>` + test-mode isolation, deduplicate redundant `s.sheet()` calls (`abode_lines`, `stat_block`, `_pick_road`, `_pick_talisman`), and iterate `s.db.living()` in `TerminalViews.rankings()`.
- [x] **AC-4: `LlmClient` & `LlmService` Transport, Security, Atomic Persistence & DI Seams (`TR-save-001`)**: `LlmClient._do_chat()` (`llm_client.gd:74-142`) enforces `timeout_sec` on every body-read poll iteration (closing trickling-response timeout bypass), checks `http.poll()` errors and disconnects before JSON parsing, enforces a hard response-body byte cap (`MAX_RESPONSE_BYTES`), and exposes an injectable HTTP transport seam; `LlmService` (`llm_service.gd:73-167`) parses endpoint host via `LlmClient.parse_url()` (accepting `localhost`, `127.0.0.1`, `::1` and rejecting spoofed URLs like `https://evil-localhost.com` or `https://attacker.com/localhost`), writes `user://llm_config.json` atomically via `AtomicFileStore`, and exposes injectable env/config-path DI seams.

---

## Implementation Notes

*Derived from `lane1.md`, `lane2.md`, `lane5.md`, and `engine.md`:*

- **`RatingService` Pure-Peek (`src/gameplay/combat/ranking/rating_service.gd:1035-1067`):**
  - Replace `refresh_person(a)` / `refresh_person(b)` in `world_fight()` (`L1042-1043`) and `refresh_person(p)` in `ranking()` (`L1066`) with `peek_person(...)` (`L509-528`). Verify existing `rating_session_test.gd` and `world_fight` determinism tests remain green while `WorldDB` table counts, record states, and `_compiled` stay untouched.
- **`GameQuery` L10n Bypass & Structured `Breakdown` (`src/gameplay/session/game_query.gd`):**
  - `_mastery_overlay_records()` / `_mastery_l10n_text()` (`L3958-3992`): delete `FileAccess.file_exists(path)` / `FileAccess.get_file_as_string(path)` and `s.llm.language` fallback. Accept optional `loc: RefCounted = null` (or resolve via `loc.resolve_data(DaoDoMastery.DATA_FILE, ...)` when provided, otherwise returning raw key/default IDs so headless callers never perform disk I/O).
  - `breakdown(s, what)` (`L1006-1022`): cache under `s._read_cache` (via `s.cache_get`/`s.cache_put`, returning `.duplicate(true)`) keyed by `"breakdown:%s" % what`; emit `b.to_dict()` (`{"total", "steps", ...}`) plus structured sealing-exhaustion step/metadata (e.g., `step_kind: "sealing_exhaustion"`, `pct`, `seasons_left` — zero hardcoded English prose). Keep `"lines"` populated only if Debug Terminal / legacy unit callers still read it, while Story 009 migrates `src/ui/` exclusively to `steps`. Update `GameQuery.character()` (`L2888`) and `Advisor.event_choice_preview()` (`advisor.gd:3200`) to include structured `steps`.
  - `resources()` (`L1029-1042`): delegate power lookup to `s.player_power()` (or `s.ratings.peek_person()` guarded by `s.ratings != null and s.ratings_on()`) so `STALE` and realm-mismatch detection match `GameSession.power_of_person()`.
  - `rankings()` (`L3374-3380`): key cache validity off `state_revision` (plus a rating-table version counter bumped in `RatingService` / `_roll_ratings` / `run_panel`) instead of iterating all ~5,000 rows of `db.all(RatingService.TABLE)` on every cache hit.
  - `practice_fight()` (`L4734, 4742`): pass `_icon_cache(s)` to `art_icon(aid)`.
  - `character()` (`L2891-2892`): capture `var pw: Dictionary = s.power_of_person(c.id)` once instead of calling it twice.
  - `provinces()` (`L1151, 1167`) & `place_lore()` (`L2404`): deep-copy with `r.duplicate(true)` and restore/add `##` doc comments.
- **`GameSession` Facade & Lifecycle (`src/gameplay/session/game_session.gd`):**
  - Add `## Read-only. True once the current life has ended.` `func is_life_over() -> bool: return life_over` near `pending_blocker()` (`L659-710`).
  - `power_of_person()` (`L9997-10006`): set `var unc: bool = str(rec.state) == RatingService.PROVISIONAL or str(rec.state) == RatingService.STALE` so `"?"` renders on both `PROVISIONAL` and `STALE` (expose `"stale": str(rec.state) == RatingService.STALE` alongside `"provisional"`). Update stale doc comments at `game_session.gd:9972-9973` and `state_snapshot.gd:5-6`.
  - Method markers (`ADR-0006` D2): add `## Job.` to `save_to_store()` (`L10121`) and `load_from_store()` (`L10133`); change `sect_status()` (`L9711`) from `## Action.` to `## Read-only.`; annotate `diagram_raise_check` (`L7195`), `sect_teach_check` (`L7246`), `diagram_check` (`L7287`), `effective_prep_choices` (`L3661`), `cache_put` (`L574`), and `start_residence` (`L2044`) with `## Read-only.` or `## Internal:` as appropriate. Verify `tests/integration/ui/ui_frontend_rule_test.gd` passes cleanly.
  - `fund_building()` (`L948-969`): replace `_guard(false)` with `_guard_mutating()`, call `sync_player()` and `_bump_state_revision()` on success.
  - `sync_player()` (`L551-564`): call `_bump_state_revision()` so direct mutators (`_debug()`, `abode_sleep()`, `take_residence()`, `multi_end()`, `talk()`, `uncover_history()`) invalidate `_read_cache`.
  - `run()` (`L9675-9691`): only call `_bump_state_revision()` and `precompute_pending_event_previews()` when `bool(out.get("ok", false))` is `true` (or when state actually changed), preserving cached Foreseen trial-fight odds on rejected actions.
  - `abode_lines()` (`L2169`): compute `var sh: StatSheet = sheet()` once instead of twice on one line.
  - Note on `WorldDB` cache eviction (`L274-293, L9810-9830, L10416-10437`): ensure `new_game()`, `load_dict()`, and `_notification(NOTIFICATION_PREDELETE)` evict the outgoing `db.get_instance_id()` via `WorldDB.evict_all_caches()` (safely inline in `PREDELETE` without calling methods on `self`, matching existing `SeasonBatch` teardown discipline).
- **`Advisor` (`src/gameplay/session/advisor.gd`) & `StateSnapshot` (`src/gameplay/session/state_snapshot.gd`):**
  - `advisor.gd:4005, 4012`: guard `seed_rarity_by_realm` length before indexing `c.realm_index` (`arr[clampi(c.realm_index, 0, arr.size() - 1)]` when non-empty).
  - `advisor.gd:4501`: guard `base_ink_by_tier` non-empty and clamp to `arr.size() - 1` instead of hardcoded `4`.
  - `advisor.gd:4525-4529`: return `(r as Dictionary).duplicate(true)` from `recipe_for_tag()`.
  - `state_snapshot.gd:199`: return `{}` if `s == null or s.gd == null or s.db == null` in `take()`.
  - `state_snapshot.gd:290-343`: replace dot-access in `diff()` with `.get()` and type guards.
  - `state_snapshot.gd:458`: guard `var spy: int = maxi(1, int(...))` in `_duration()`.
- **Debug Terminal (`src/debug_terminal/`):**
  - `terminal_app.gd:278-295`: handle `pending_perk_offer` and `pending_way_glimpse` in modal precedence (offering pick/skip commands consistent with existing event/mercy modals); `L1091`: validate `kv[1]` with `_is_float_arg()` in `_custom_character()` and report an explicit error on invalid floats; hoist `s.sheet()` outside item loops in `_pick_road()` (`L850`) and `_pick_talisman()` (`L1301`).
  - `terminal_main.gd:104-111`: accept both `--codex-file <path>` and `--codex-file=<path>`, and isolate codex path under `--demo`, `--shot-and-quit`, and `--windowed-run` matching `resolve_achievements_path()` (`L139-140`).
  - `terminal_views.gd:844`: compute `var sh := s.sheet()` once in `stat_block()`; `L383`: iterate `s.db.living()` instead of `s.db.all("people")` in `rankings()`.
- **`LlmClient` (`src/core/llm/llm_client.gd`) & `LlmService` (`src/gameplay/narrative/llm_service.gd`):**
  - `LlmClient._do_chat()` (`L74-142`): check `Time.get_ticks_msec() > deadline` unconditionally on each loop iteration; check `var perr: Error = http.poll(); if perr != OK: ...`; after the body loop, fail cleanly if status is `STATUS_CONNECTION_ERROR` or `STATUS_DISCONNECTED` (unless `has_response()` finished cleanly with `STATUS_CONNECTED`/`STATUS_DISCONNECTED` after complete `Content-Length`/chunked EOF — verify Godot `HTTPClient` completion semantics carefully); enforce `const MAX_RESPONSE_BYTES := 4 * 1024 * 1024` (configurable); inject optional `http_factory: Callable` + `clock_fn: Callable` + `sleep_fn: Callable` for deterministic unit tests.
  - `LlmService` (`L73-167`): parse `endpoint` via `LlmClient.parse_url(endpoint)` and check `host in ["localhost", "127.0.0.1", "::1"]` (stripping `[` / `]` if present); rewrite `_save_user_config()` to use `AtomicFileStore.write_text(...)`; accept optional `env_getter: Callable` and `config_path: String` in `_init()` for isolated testing.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Stories 001–006: `WorldDB` internal index/cache fixes, C++17 `fight_core`/`world_core`, `StatSheet`, `BeastKeeper`, `ItemCard`, economy/crafting/world-sim modules.
- Story 008: Terrain shader, `TerrainView`/`MapView`, `BackgroundCall`, and audio fixes.
- Story 009: `src/ui/` consumers migrating to Story 007's structured `GameQuery.breakdown()` `steps`, `HudReadouts.default_loc()`, `MapScreen.build_save_rows()`, `TooltipLayer`, and AccessKit fixes.
- Story 010: Full native rebuilds and end-to-end parity/fuzz/crawl regression gate.

---

## Files

*Expected code and test files:*

- `src/gameplay/combat/ranking/rating_service.gd` (modify — use `peek_person()` in `world_fight()` and `ranking()`)
- `src/gameplay/session/game_query.gd` (modify — remove `FileAccess` l10n read & `s.llm.language` fallback, cache structured `breakdown()`, fix `resources()` `STALE`, `character()` steps & double `power_of_person`, `rankings()` cache-hit scan, `practice_fight()` `_icon_cache`, `provinces()` deep copy & doc comments)
- `src/gameplay/session/game_session.gd` (modify — add `is_life_over()`, mark `STALE` with `"?"` in `power_of_person()`, add missing `## Job.`/`## Read-only.`/`## Internal:` markers, fix `fund_building()`, bump revision in `sync_player()`, preserve cache on failed `run()`, dedup `abode_lines()` `sheet()`, evict replaced `db` caches)
- `src/gameplay/session/advisor.gd` (modify — structured `steps` in `event_choice_preview()`, bounds guards at `L4005`/`4501`, `.duplicate(true)` in `recipe_for_tag()`)
- `src/gameplay/session/state_snapshot.gd` (modify — null `gd`/`db` guard in `take()`, `.get()` in `diff()`, `maxi(1, seasons_per_year)` in `_duration()`, stale docstring cleanup)
- `src/debug_terminal/terminal_app.gd` (modify — `pending_perk_offer` / `pending_way_glimpse` modal precedence, `_is_float_arg()` validation, hoist `s.sheet()` out of loops)
- `src/debug_terminal/terminal_main.gd` (modify — `--codex-file=<path>` syntax & test-mode isolation)
- `src/debug_terminal/terminal_views.gd` (modify — dedup `s.sheet()` in `stat_block()`, use `s.db.living()` in `rankings()`)
- `src/core/llm/llm_client.gd` (modify — per-iteration deadline check, `poll()` error/disconnect handling, `MAX_RESPONSE_BYTES` cap, injectable HTTP transport seam)
- `src/gameplay/narrative/llm_service.gd` (modify — `LlmClient.parse_url()` local-host check incl. IPv6 `[::1]`, atomic write via `AtomicFileStore`, injectable env/config DI seams)
- `tests/integration/session/session_guidance_rating_remediation_test.gd` (new — GdUnit4 integration suite covering AC-1 through AC-4)
- `tests/unit/session/session_reads_test.gd` (modify — add `STALE` `"?"` assertion and `provinces()` / `dao_ways()` pure-peek checks)
- `tests/unit/debug_terminal/terminal_hardening_test.gd` (modify — add `--codex-file=`, invalid float arg, and pending perk/way modal precedence cases)

---

## QA Test Cases

*Written by qa-lead at story creation:*

- **AC-1**: `RatingService` pure-peek & `GameQuery` l10n single-reader compliance (`TR-session-001`, `TR-config-001`, `TR-l10n-001`)
  - Given: A session with a `STALE` NPC rating record and a valid `WorldDB` snapshot, plus a mastery query invoked with and without injected `Loc`.
  - When: Calling `RatingService.world_fight(a, b, rng)` and `RatingService.ranking([0], player_id)`, and calling `GameQuery` mastery helpers with `loc = null` and `loc = injected_loc`.
  - Then: `WorldDB.to_dict()`, rating `"state"`, and `_compiled` are byte-identical before and after `world_fight()` and `ranking()`; `GameQuery` contains zero `FileAccess` references to `assets/data/l10n/` and never reads `s.llm.language`.
  - Edge cases: Fighter with no prior rating record in `RatingService.TABLE` still produces a valid deterministic `world_fight` outcome without inserting into `WorldDB`.
- **AC-2**: Cached structured `Breakdown`, `GameSession.is_life_over()`, `STALE` `"?"`, method markings & failed-`run()` cache preservation
  - Given: A live `GameSession` with a pending Foreseen combat event (precomputed odds in `_read_cache`), a `STALE` player rating, and active sealing exhaustion.
  - When: Calling `GameQuery.breakdown(s, "rate")` twice at the same `state_revision`, checking `s.is_life_over()` before/after death, calling `s.power_of_person(pid)` & `GameQuery.resources(s)`, executing `fund_building()`, calling `sync_player()`, and executing a rejected `s.run(...)` returning `ok: false`.
  - Then: Second `breakdown()` hits `_read_cache` and returns structured `steps` with zero hardcoded English exhaustion prose; `is_life_over()` returns `false` then `true`; `STALE` rating displays `"?"` in both `power_of_person()` and `GameQuery.resources()`; `fund_building()` enforces `_guard_mutating()` and bumps revision; `sync_player()` bumps revision; failed `run()` preserves `_read_cache` and does not re-run 24 trial fights; and `ui_frontend_rule_test.gd` passes with all `## Job.` / `## Read-only.` / `## Internal:` markers valid.
  - Edge cases: `s.ratings == null` or `not s.ratings_on()` in `GameQuery.resources()` returns a safe fallback without null dereference.
- **AC-3**: `Advisor`, `StateSnapshot`, `GameQuery` hot paths & Debug Terminal modal/arg safety
  - Given: Short `seed_rarity_by_realm` / `base_ink_by_tier` fixtures, a `StateSnapshot.diff()` with missing keys and `seasons_per_year = 0`, a session with `pending_perk_offer` / `pending_way_glimpse`, and `TerminalMain` invoked with `--codex-file=/tmp/c.json` and `--demo`.
  - When: Calling `Advisor` helpers, `StateSnapshot.take(null_db_session)` / `diff()` / `_duration()`, `GameQuery.rankings()` twice at constant revision, `TerminalApp._custom_character()` with `"abc"` float input, and `TerminalApp` command loop with pending perk/way modals.
  - Then: Zero out-of-bounds or null crashes; `recipe_for_tag()` mutation does not mutate `GameData`; `rankings()` cache hit does not scan `db.all(RatingService.TABLE)`; `provinces()` returns deep-copied records; invalid float input produces an error instead of `0.0`; pending perk/way offers are surfaced before normal commands; and `--codex-file=` + `--demo` isolate codex paths properly.
  - Edge cases: Empty `seed_rarity_by_realm` or `base_ink_by_tier` arrays degrade safely without crash.
- **AC-4**: `LlmClient` transport limits & `LlmService` host check / atomic persistence
  - Given: An injected mock `HTTPClient` transport returning 1-byte trickling chunks past `timeout_sec`, a chunk stream exceeding `MAX_RESPONSE_BYTES`, and a mid-body `STATUS_CONNECTION_ERROR`; plus `LlmService` tested with `http://localhost:11434`, `http://127.0.0.1:8080`, `http://[::1]:11434`, `https://evil-localhost.com`, and `https://attacker.com/localhost`.
  - When: Calling `LlmClient.post_chat()`, `LlmService._is_local()` (or public equivalent), and `LlmService._save_user_config()` with an injected config path and `AtomicFileStore` fault-injection seam.
  - Then: Trickling response times out deterministically; oversized body aborts at `MAX_RESPONSE_BYTES`; mid-body disconnect fails cleanly instead of parsing truncated JSON; only true loopback hosts (`localhost`, `127.0.0.1`, `::1`) pass local detection; and config writes use `.tmp -> .swap -> dst` atomically with zero partial writes on failure.
  - Edge cases: IPv6 literal with port (`http://[::1]:8080/v1/chat`) and uppercase host (`HTTP://LOCALHOST:11434`) both classify as local.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Automated GdUnit4 suite: `python -I tools/run-tests-balanced.py tests/integration/session/session_guidance_rating_remediation_test.gd tests/unit/session/session_reads_test.gd tests/unit/session/game_query_compliance_test.gd tests/unit/debug_terminal/terminal_hardening_test.gd tests/integration/ui/ui_frontend_rule_test.gd tests/unit/ranking/rating_session_test.gd tests/unit/core/core_and_world_native_bugfixes_test.gd` (exit code `0`, `0` failures, `0` orphans)
- Parse check on all modified `.gd` files via `godot --headless --path . -s res://.claude/scripts/godot-parse-check.gd -- <file>`

**Status**: [x] Verified via Story 010 GdUnit4, L10n CI & session fuzzing gate (2026-12-04; see `production/qa/code-review-remediation-gate.md`)

---

## Dependencies

- Depends on: None (coordinate `world_db.gd` eviction calls with Story 006 if refactored)
- Unlocks: `production/epics/code-review-remediation/story-009-ui-l10n-tooltip-caching-and-accesskit-fixes.md`, `production/epics/code-review-remediation/story-010-remediation-e2e-parity-and-regression-gate.md`
