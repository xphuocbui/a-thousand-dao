# ADR-0006: GameSession Facade and Frontend Rule

## Status
Accepted (2026-11-29, user ruling A2, accepted together with ADR-0005; TD-ADR & godot-specialist validated 2026-11-29; Track 2 code-hardening items tracked under Implementation Notes)

## Date
2026-11-22

## Last Verified
2026-11-29 (against Godot 4.7.1 empirical Probe #1 in `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md` and ratified GDDs `#2`, `#3`, `#4`, `#5`, `#34`, `#35`, `#36`)

## Decision Makers
The user (the facade and the terminal exemption, 2026-11-13; "query module", "one job, nothing read meanwhile",
"pure peek, refresh in actions", "events in the result" and "revise all", 2026-11-22; 2026-11-29 ratifications of
`#3` OQ #6 Option B `WorldDB` UI ban, `#36` OQ-1 Option C & OQ-2 Option A permanent terminal exemption + `GameQuery`
decoupling, `#2` OQ-2 structured Breakdown caching, `#35` Q3a/A3 3-module read-only boundary, and `#4`/`#5` TurnController
& off-thread save/shutdown fixes), with the assistant drafting; reviewed by godot-specialist (one blocking issue,
resolved by decision 6) and technical-director (TD-ADR: CONCERNS; both blocking concerns resolved by decisions 1 and 7,
the rest folded in).

## Summary
Every frontend (the debug terminal, the Game UI) talks to the headless simulation through `GameSession`, but the rule
for what a shipped frontend may read existed only as a paragraph, the greybox reads around it, some "reads" write the
world, and actions now run on a worker thread that no rule covers. This ADR fixes the boundary: actions, jobs and
read-only methods on `GameSession`; every other read through a read-only query module (`GameQuery`) that returns
copies; reads that never change the world; one job at a time off the main thread with nothing read meanwhile; events
in each action's result; and the debug terminal still exempt.

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.7 (installed 4.7.1) |
| **Domain** | Core (scripting architecture; threading) |
| **Layer** | Presentation (the application facade and the Guidance reads, `docs/architecture/architecture.md` Module Ownership) |
| **Knowledge Risk** | LOW for the facade (plain `RefCounted` GDScript); MEDIUM for the threading rule: the engine reference has nothing on `Thread`, `Mutex`, `call_deferred` or signals across threads (godot-specialist grep, 2026-11-22) |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`, `breaking-changes.md`, `deprecated-apis.md`, `current-best-practices.md`, `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md` (Probe #1) |
| **Post-Cutoff APIs Used** | None (pure-JSON `GameQuery` copies use `Dictionary.duplicate(true)` / `Array.duplicate(true)`; Godot 4.5+ `duplicate_deep()` is reserved for nested `Resource` subresources and not used across the JSON-only `GameQuery` boundary) |
| **Verification Required** | (1) `RefCounted` session objects made on the main thread and used by one worker thread at a time are safe: NOT SOURCEABLE; the one-job rule is what guarantees single access. (2) A GDScript runtime error inside a job's Callable makes `BackgroundCall.finish()` return `null`: NOT SOURCEABLE; **checked 2026-11-22 on 4.7.1** (a probe script hit an invalid key inside the job: `finish()` returned `Nil`), and the frontend treats any non-Dictionary result as a failed action. (3) **RESOLVED / VERIFIED 2026-11-29 on Godot 4.7.1 (`godot-471-api-probes-2026-11-29.md`, Probe #1):** `Dictionary.duplicate(true)` and `Array.duplicate(true)` cleanly deep-copy 3-level nested JSON containers (`{a: [{b: 1, c: {d: [10, 20]}}]}`) without mutating the source (equivalent to `duplicate_deep(Resource.DEEP_DUPLICATE_NONE)`), while `duplicate_deep(deep_subresources_mode := 1)` also exists on `Dictionary`, `Array`, and `Resource` for duplicating nested `Resource` subresources (not used across the pure-JSON `GameQuery` boundary). The former `NOT SOURCEABLE` `.duplicate(true)` open risk is **retired**. |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | **ADR-0002** (random streams: one session stream; Accepted). **ADR-0003** decision 13 (the background rating batch works on its own snapshot; Accepted). **ADR-0010** (`docs/architecture/adr-0010-string-externalization.md`, `src/core/text_norm.gd` `TextNorm.fold()` replacing `src/ui/` `WorldDB.fold()` calls, plus `LocaleFormat`/`Loc`; Accepted). **ADR-0012** (`docs/architecture/adr-0012-data-driven-config-and-registry.md`, lock-free recursively frozen `GameData` shared safely across `BackgroundCall` and main UI thread; Accepted). **ADR-0013** (`docs/architecture/adr-0013-stat-sheet-and-provider-interface.md`, ephemeral `StatSheet` lifecycle and structured `Breakdown.to_dict().steps` contract; Accepted). |
| **Enables** | **ADR-0005** (`docs/architecture/adr-0005-tooltip-layer.md`, Tooltip Layer, Accepted — `TooltipLayer.busy` implements `ADR-0006` Decision 6's "nothing read during a job" guard and tooltip Callables read strictly through `StateSnapshot` / `Advisor` / `GameQuery`). **ADR-0007** (`docs/architecture/adr-0007-frontend-block-in-saves.md`, Accepted — amended 2026-11-29 for pre-job `"frontend"` snapshot + off-thread write). **ADR-0011** (`docs/architecture/adr-0011-save-format-and-worlddb-persistence.md`, Accepted — off-main-thread save/load/shutdown and pre-mutation validation). Game UI (#37) screens and windows (every window spec — person, sect, trade, abode — builds on `GameQuery`). |
| **Blocks** | The real windows of the Game UI (#37): they must not be built on direct reads. |
| **Ordering Note** | Accepted together with `ADR-0005` on 2026-11-29 (user ruling A2; mutual operational coupling — `TooltipLayer.busy` implements `ADR-0006` Decision 6 while `ADR-0005` reads strictly through `GameQuery`/`StateSnapshot`/`Advisor`, listed under `Enables` to keep the ADR dependency graph acyclic); coordinate Milestone 0 Track 2 compliance fixes (`WorldDB` UI ban, `GameQuery -> TerminalViews` removal, `TurnController` guards, off-thread save & `old.shutdown()` reaping) with `ADR-0007`, `ADR-0010`, `ADR-0011`, `ADR-0012`, and `ADR-0013`. |

## Context

### Problem Statement
`docs/architecture/architecture.md` (API Boundaries 1, Data Flow 1) says a shipped frontend uses only `GameSession`'s
methods plus `StateSnapshot` / `Advisor`, and that the debug terminal is exempt. That is no longer enough:
1. The Game UI greybox reads around it: `session.db` 29 times, `session.player` 25, `session.knowledge`,
   `session.market`, `session.items`, `session.pending_event`, `session.year`, `session.season`, and it borrows
   `TerminalViews` (survey 2026-11-22). Its tooltips run under a named exemption in ADR-0005.
2. A record from `WorldDB.get_record` is the live Dictionary, so a UI that reads it can change the world by accident;
   `Advisor.best_pill()` returns one today.
3. **Some reads write.** `player_power()` calls `sync_player()` (a `db.put`) and `RatingService.refresh_person()`
   (which creates or changes rating records), and on a stale rating runs a rating panel of fights on the caller's
   thread; `power_of_person()` writes through `refresh_person`; `StateSnapshot.take()` calls `player_power()`, and the
   greybox calls it on every refresh. So redrawing the HUD changes the world and can stall the screen, and a game
   played in the UI can drift from a headless run with the same seed (technical-director review, 2026-11-22).
4. Actions now run on a worker thread (`src/ui/turn/background_call.gd`). The architecture still says "none of them
   crosses a thread boundary today", nothing says what a frontend may do while a season resolves, and the session's
   two signals fire partway through an action.

### Constraints
- The simulation is headless and deterministic (Architecture Principle 1; TR-sim-001).
- Gameplay code is plain `RefCounted` logic, with no `Node` or autoload (Module Ownership).
- The debug terminal is not required to be refactored (user decision 2026-11-13).
- The UI must never block the game thread (`.claude/rules/ui-code.md`).

### Requirements
- One place defines what a shipped frontend may call and read, and it can be checked mechanically.
- Reads return copies and never change the world.
- Reads are headless-testable, like `StateSnapshot` and `Advisor`.
- A season resolves without freezing the screen, and nothing races it.

## Decision

**1. Reads never change the world.** A read (a `GameSession` read method, `StateSnapshot`, `Advisor`, `GameQuery`)
leaves `GameSession.to_dict()` and the session random stream's state exactly as they were. In particular the power
reads become **pure peeks**: `player_power()` and `power_of_person(id)` show the stored rating (a stale or provisional
one is marked `?`) and never sync, refresh or run a panel. The sync, `refresh_person` and the player's panel move
**inside actions**: at the end of any action that can change the player's build or realm (equip, unequip, learn,
use_item, tree_allocate, set_slot, breakthrough …) and in `_pass_season`, so they run on the job thread and the same
actions give the same world.

**2. `GameSession` has three kinds of method,** each doc comment saying which:
- **Actions** (`## Action.`), one per player action (`cultivate`, `travel`, `choose`, `buy` …) plus the ratified stepped
  multi-season turn protocol (`multi_begin`, `multi_step`, `multi_continue`, `multi_end` — `design/gdd/time-and-turn.md`
  Rules 7 & 15): return `{ok: bool, lines: Array[String], events: Array, …}`, never throw, never print; `ok: false`
  leaves state unchanged; every time-passing action goes through `_pass_season`. Transient stepped bulk handles
  (`_multi_run`, `_bulk_left`, `_bulk_share`) are released by `multi_end()` inside `to_dict()` and `shutdown()` without
  cancelling any persisted `seal_phu_bao` `sealing_job`.
- **Jobs** (`## Job.`): `new_game`, `load_dict`, `to_dict`, `shutdown`, and `run`. They do not take a single instant
  action or can be long, so they follow the one-job rule like actions. `to_dict` finishes the in-flight rating batch
  before it saves (up to about 50 s pressed back to back, ADR-0003), so saving and `old.shutdown()` teardown run off
  the main thread (Decision 6, `ADR-0007`, `ADR-0011`).
- **Read methods** (`## Read-only.`): `clock_label`, `season_index`, `has_pending_event`, `has_pending_mercy`,
  `is_life_over`, `pending_blocker` (returning `{kind, title, reason}` in strict precedence
  `life_over → perk_pick → event → mercy → none`, `time-and-turn.md` Rules 2 & 15–16), `teleport_fee`, `clue_lines`,
  `abode_lines`, `work_lines`, `array_lines`, `ratings_on`, `player_power`, `power_of_person`, `death_lines`,
  `place_density`, `tree_starts`, `talisman_available`, `local_density`, `sheet`.
  - **`StatSheet` & `Breakdown` caching discipline (Amended 2026-11-29 — `#2` OQ-2, `#35` A3, `ADR-0013`):** `sheet()`
    builds a fresh ephemeral `StatSheet` on each call (never kept across a job or shared across threads). Screens and
    tooltips **must build `StatSheet` and `Breakdown` once per refresh** (or cache structured payloads in non-serialized
    `GameSession._read_cache` keyed by monotonic `state_revision`, with zero `static var` caches on `Advisor` /
    `GameQuery`), **never per hover frame** (retiring the per-hover-frame `GameQuery.breakdown()` rebuild at
    `game_query.gd:249` in Milestone 0 Track 2).
- Methods that are neither are **internal** and a frontend never calls them: `start_event`, `meet`, `sync_player`,
  `event_context`, `migrate_tree_record`, `prune_removed_tree_nodes`. `sect_status()` was split into read method
  `sect_lines()`.

**3. `GameQuery` holds every other read.** A module beside `StateSnapshot` and `Advisor` in the `#35` Guidance layer
(`src/gameplay/session/game_query.gd`, `design/gdd/guidance-layer.md` Rule 1): static functions that take the session
and return **deep copies** built for the purpose, never a `WorldDB` record or a live service object. It is the one place
a frontend's reads meet `db`, `player` and the services, and it grows by need, screen by screen. It starts with what the
greybox reads today:

| Function | Returns |
|---|---|
| `clock(s)` | year, season, season index, label |
| `player(s)` | id, name, location_id, home_id, realm_label |
| `here(s)` | the player's place: the record's fields copied, plus region_name, holder_name, land_match, here |
| `place(s, id)` / `known_places(s)` | the same shape for one known place / every known place |
| `people_met_at(s, place_id)` | people the player has met there: id, name, realm_label, line |
| `route_seasons(s, dest_id)` | the travel time by the game's own route (TravelGrid, roads as fallback), -1 for none |
| `has_clues(s)` | whether there are clue search areas to show |
| `pending_event(s)` | a copy of the pending event (title, text, choices) or `{}` |
| `market_lines(s, place_id)` | the market's goods there as display lines (stand-in until the trade window) |
| `breakdown(s, what)` | structured `Breakdown.to_dict()` (`{label, total, steps}` with `lo`/`hi`/`bound_kind`/`clamped_side`/`pct` per `ADR-0005`/`ADR-0013`) cached per refresh — never rebuilt per hover frame |
| `level_requirement(s)` / `travel_factor(s)` | the cultivation bar's full mark; the player's travel speed factor |
| `place_lines(s, id)` / `sheet_lines(s)` | stand-in display lines removed/replaced by pure `GameQuery` data without `TerminalViews`/`TerminalIO` coupling (Decision 4) |

`StateSnapshot` and `Advisor` follow the same rules: `Advisor.best_pill()` and `Advisor.herb_ground_for()` (`GL-B05`)
return deep copies, never live `WorldDB` records. `Advisor.choice_odds()` runs keyed trial fights (their own seeded
stream, the session stream untouched) for **Foreseen** fights (off-thread via `BackgroundCall` and cached in ephemeral
`GameSession._read_cache`, `guidance-layer.md` Rule 5) and `O(1)` qualitative `#44` rating bands for Ambush/Blind fights.

**4. The frontend rule & Guidance 3-module boundary (Amended 2026-11-29 — `#3` OQ #6 Option B & `#36` OQ-2 Option A).**
- **Shipped Game UI (`src/ui/`):** Calls only Decision 2's allowlisted `GameSession` actions, jobs and read methods, and
  reads through the `#35` Guidance 3-module read-only boundary (`StateSnapshot`, `Advisor`, `GameQuery`), nothing else:
  no direct session member reads (such as `_session.life_over` or `session.db`), no `WorldDB` or service object, and
  none of the debug terminal's code (`TerminalViews`, `TerminalIO`).
- **Formal `"WorldDB"` ban in `src/ui/` (`#3` OQ #6 Option B, ratified 2026-11-29):** `tests/integration/ui/ui_frontend_rule_test.gd`
  checks every `session.<member>` in `src/ui/` against Decision 2's allowlist and **`BANNED_NAMES` must include
  `"WorldDB"`** alongside `"TerminalViews"` and `"TerminalIO"`. In Milestone 0 Track 2, all `8` shipped UI scripts
  (`19` lines / `20` call expressions: `dao_do_screen.gd`, `codex_window.gd`, `inventory_window.gd`, `news_window.gd`,
  `places_panel.gd`, `rankings_window.gd`, `relationships_window.gd`, `wiki_window.gd`) migrate off `WorldDB.fold()`
  onto neutral `src/core/text_norm.gd` (`TextNorm.fold()`, `ADR-0010`), keeping `WorldDB.fold()` only as a thin
  delegating wrapper for non-UI callers.
- **Zero reverse `GameQuery -> TerminalViews`/`TerminalIO` coupling (`#36` OQ-2 Option A & `#35` `GL-B06`, ratified
  2026-11-29):** No file in `src/gameplay/` — including the `#35` Guidance 3-module read-only boundary (`Advisor`,
  `StateSnapshot`, `GameQuery`) — may reference `src/debug_terminal/` (`TerminalViews`, `TerminalIO`, `TerminalApp`) or
  any `Node`/UI class. Milestone 0 Track 2 removes all `4` reverse calls in `src/gameplay/session/game_query.gd`
  (`lines 69, 290, 470, 1518` on current HEAD — `66, 287, 467, 1515` at `1f0a5fda`: `TerminalViews.person_line`,
  `TerminalViews.stat_block`, `TerminalViews.sheet` + `TerminalIO.new()`, and `TerminalViews.next_points_line`) by
  extracting pure data helpers into `GameQuery` / `DaoDoTree`, and guards `src/gameplay/` mechanically against terminal
  imports.

**5. The terminal exemption is permanent (Ratified 2026-11-29 — `#36` OQ-2 Option A & OQ-1 Option C).** The debug
terminal (`src/debug_terminal/`) is permanently retained as a **hybrid dev/QA + targeted headless verification and
automation tool** (`design/gdd/debug-terminal.md` OQ-1 Option C, without requiring 1:1 Game UI screen parity). Its
raw-access exemption is **permanent** (author ratification 2026-11-29, `#36` OQ-2 Option A): it may read and write
`GameSession`'s members directly and connect to session signals, and it does not set the boundary standard for the
shipped Game UI.

**6. Threading, `TurnController`, and Off-Thread Save/Teardown Compliance (Amended 2026-11-29).** A frontend runs **at
most one action or job at a time**, off the main thread (`BackgroundCall`), so the screen keeps drawing. **While it
runs, the frontend reads nothing from the session**: no read method, no Guidance read, no `StatSheet` it kept from
before; the HUD turns inert (hud.md, The turn) and the tooltip layer's `busy` guard is on (ADR-0005). A result that is
not a Dictionary is a failed action (Verification Required 2). The job's owner calls `BackgroundCall.finish()` before it
is freed (on `NOTIFICATION_PREDELETE` and the window's close request). ADR-0003's background rating batch is not a
session job: it works on its own snapshot (ADR-0003 decision 13). Milestone 0 Track 2 closes three live compliance gaps:
- **`TurnController` (`src/ui/turn/turn_controller.gd`, `design/gdd/time-and-turn.md` Rule 15):**
  1. `button_label()` **must** check `if resolving:` **first** and read **nothing** from `_session` while a job is
     running (fixing the live line-88 `_session.has_pending_event()` race).
  2. `gate()` **must** enforce every `hud.md:544-549` inhibitor in order (`resolving` → `multi_run_active` →
     `post_turn_pending` / `end_turn_cooldown` → `window_open` → `_session.is_life_over()` →
     `_session.pending_blocker()` [`perk_pick` / `event` / `mercy`] → `check_focus` → `checking_preview` → `can_do`),
     never reading mutable `_session.life_over` directly.
  3. `after_turn(result, here_id)` resets `focus_yield_pct = 100` **only** when `bool(result.get("ok", false)) == true`.
- **Off-main-thread save (`design/gdd/save-load.md` Rule 12, `ADR-0007`, `ADR-0011`):** `MapScreen` snapshots a deep
  copy of the ADR-0007 `"frontend"` block and sidecar metadata on the main thread *before* starting the save job; the
  worker job runs `session.to_dict()` + `"frontend"` attach + `JSON.stringify` + `SaveStore.write()` + sidecar write +
  `_save_rows()` off the main thread (eliminating main-thread multi-MB serialization and disk I/O hitches).
- **Off-main-thread `old.shutdown()` & thread reaping (`save-load.md` Rule 12, `ADR-0011`):** Replacing `session` on
  load or new game runs `old.shutdown()` off the main thread, tracks every pending shutdown `Thread`, reaps completed
  handles periodically in `_process()`, and joins both active `_job` (shutting down any newly returned `out.session`)
  and all remaining pending shutdown threads on `NOTIFICATION_WM_CLOSE_REQUEST` / `NOTIFICATION_PREDELETE`.

**7. Events travel in the result.** What a frontend reacts to (a breakthrough, the end of a life, later others) is in
the action's result as `events: [{kind, …}]`, and the frontend acts on it after the job ends. The session's signals
(`life_ended`, `breakthrough_succeeded`) stay for the debug terminal and tests, fire partway through the action on the
job's thread, and **a shipped frontend does not connect to them**.

### Architecture Diagram
```
 Game UI (src/ui)                                    Debug terminal (exempt)
   │  actions / jobs, one at a time (BackgroundCall)     │ anything
   │     └─ result {ok, lines, events}                   │
   │  read methods ── only while no job runs             │
   │  StateSnapshot / Advisor / GameQuery (deep copies)  │
   v                                                     v
 GameSession  (clock, player, pending event, session RNG)
   │  actions: rules + sync / rating refresh at the end
   v
 Feature systems → Core → Foundation (WorldDB, GameData …)   ← reads look here, never write
```

### Key Interfaces
```gdscript
# GameSession: actions (## Action.)
func cultivate(seasons: int) -> Dictionary          # {ok, lines, events, ...}; also travel, choose, buy, equip ...
func multi_begin(kind: String, params: Dictionary) -> Dictionary   # stepped multi-season handle (closed_door, travel, retreat_until_ripe, seal_phu_bao)
func multi_step() -> Dictionary
func multi_continue() -> Dictionary
func multi_end(opts: Dictionary = {}) -> Dictionary  # releases transient bulk handle only; keeps persisted sealing_job
# GameSession: jobs (## Job.) — one at a time, off the main thread
func new_game(seed_v: int, spec: Dictionary) -> Dictionary
func load_dict(d: Dictionary) -> Dictionary
func to_dict() -> Dictionary                        # finishes the in-flight rating batch first; off-thread with SaveStore.write()
func shutdown() -> void                             # runs off-thread on session replacement; reaped in _process() / close
# GameSession: read methods (## Read-only.) — never change to_dict() or the RNG state
func has_pending_event() -> bool
func has_pending_mercy() -> bool
func is_life_over() -> bool
func pending_blocker() -> Dictionary                # {kind, title, reason}: life_over -> perk_pick -> event -> mercy -> none
func clock_label() -> String
func player_power() -> Dictionary                   # a peek: the stored rating, "?" when stale or provisional
func sheet() -> StatSheet                           # fresh per call; build once per refresh, never per hover frame or across a job
# Signals: terminal and tests only; a shipped frontend reads result.events instead
signal life_ended(summary: Dictionary)
signal breakthrough_succeeded(realm_index: int)

# GameQuery (src/gameplay/session/game_query.gd): static, read-only, deep copies, zero TerminalViews/TerminalIO coupling
static func clock(s: GameSession) -> Dictionary
static func player(s: GameSession) -> Dictionary
static func here(s: GameSession) -> Dictionary
static func place(s: GameSession, place_id: String) -> Dictionary
static func known_places(s: GameSession) -> Array
static func people_met_at(s: GameSession, place_id: String) -> Array
static func route_seasons(s: GameSession, dest_id: String) -> float
static func has_clues(s: GameSession) -> bool
static func pending_event(s: GameSession) -> Dictionary
static func market_lines(s: GameSession, place_id: String) -> Array
static func breakdown(s: GameSession, what: String) -> Dictionary   # structured Breakdown.to_dict() (ADR-0005 / ADR-0013); cached per refresh
static func level_requirement(s: GameSession) -> float
static func travel_factor(s: GameSession) -> float
static func place_lines(s: GameSession, place_id: String) -> Array
static func sheet_lines(s: GameSession) -> Array

# GameSession: running an action for a frontend (## Job.)
func run(action: Callable) -> Dictionary            # the action's result plus events: [{kind, ...}]
func sect_lines() -> Array                          # ## Read-only. (the read half of sect_status)
```

### Implementation Guidelines
- A read (read method, `StateSnapshot`, `Advisor`, `GameQuery`) **must never** change state: `to_dict()` and the
  session RNG state are identical before and after it (`tests/unit/session/session_reads_test.gd` checks every read).
- A read **must never** run fights on the session stream or a rating panel; keyed trial fights on their own stream are
  allowed.
- Rating sync and refresh **must** happen inside actions (after a build or realm change, and in `_pass_season`).
- A shipped frontend (`src/ui/`) **must** reach the simulation only through Decision 2's allowlisted methods and the
  `#35` Guidance 3-module read-only boundary (`StateSnapshot`, `Advisor`, `GameQuery`); it **must never** name another
  session member, `WorldDB` (`"WorldDB"` enforced in `ui_frontend_rule_test.gd` `BANNED_NAMES`; text folding routes
  through `src/core/text_norm.gd` `TextNorm.fold()`, `ADR-0010`), a service object, `TerminalViews`, or `TerminalIO`.
- `GameQuery`, `StateSnapshot`, and `Advisor` **must** return deep copies (never a live `WorldDB` record or service
  object), **must** stay stateless `static func` modules (ephemeral memoization lives strictly in non-serialized
  `GameSession._read_cache` keyed by `state_revision`), and **must never** call `TerminalViews`, `TerminalIO`, or any
  `src/debug_terminal/` / `src/ui/` class.
- Frontends **must** build `StatSheet` / `Breakdown` payloads once per refresh (or read cached structured `Breakdown`
  results from `GameSession._read_cache`), **never** per hover frame (`ADR-0005`, `ADR-0013`).
- A new read a screen needs **must** be added to `GameQuery` with a unit test, not read in the screen.
- Every `GameSession` method **must** carry `## Action.`, `## Job.` or `## Read-only.`, or be internal; a method that
  both reads for the UI and acts is split.
- A frontend **must** run at most one action or job at a time and **must not** read anything from the session while
  it runs (including `TurnController.button_label()`); it **must** treat a non-Dictionary result as a failure, run
  `SaveStore.write()` and `old.shutdown()` off the main thread (`ADR-0007`, `ADR-0011`), reap finished shutdown
  threads in `_process()`, and join `_job` and all pending shutdown threads before close/free.
- A shipped frontend **must not** connect to session signals; it acts on `result.events`.
- Gameplay code (`src/gameplay/`) **must never** reference a frontend (`src/ui/`, `src/debug_terminal/`), a `Node`, or
  a scene.
- The debug terminal (`src/debug_terminal/`) is **permanently exempt** from the frontend allowlist and threading rules
  above (`#36` OQ-2 Option A, ratified 2026-11-29), except that gameplay code still never references the terminal.

## Alternatives Considered

### Alternative 1: Read methods on `GameSession` itself
- **Description**: Add every read the UI needs as a facade method (`session.known_places()`, `session.person(id)` …).
- **Pros**: One object to learn; reads sit beside the actions.
- **Cons**: The facade, already 2,000+ lines, grows by dozens of methods that are not actions; harder to test views
  alone.
- **Rejection Reason**: The Guidance layer (`StateSnapshot`, `Advisor`) already proves the pattern of read-only
  modules beside the facade; `GameQuery` follows it.

### Alternative 2: Direct reads by convention, no writes
- **Description**: Let the UI read `session.db` and `session.player` freely and ban only writes.
- **Pros**: No new code; the greybox already works this way.
- **Cons**: `get_record` returns the live Dictionary; the UI couples to the DB schema; "no writes" cannot be checked.
- **Rejection Reason**: It cannot be enforced and fails the copies requirement.

### Alternative 3: Actions on the main thread
- **Description**: Run each action on the main thread after showing "The world turns…" (the hud.md build note).
- **Pros**: No threading rule; signals arrive on the main thread.
- **Cons**: The screen freezes for the whole season: seconds, and tens of seconds with rating fights (ADR-0003).
- **Rejection Reason**: The UI must never block the game thread.

### Alternative 4: Power reads as actions
- **Description**: Keep `player_power()` as it is and class it an action, run as a job.
- **Pros**: No change to the rating code.
- **Cons**: The HUD needs a job just to show a number, and showing it still changes the world, so UI and headless
  runs still drift.
- **Rejection Reason**: Reads must not change the world (decision 1; user choice "pure peek").

### Alternative 5: Deferred signal handlers that store and wait
- **Description**: Keep the signals; the UI connects with `CONNECT_DEFERRED`, and its handlers only store the payload
  and act after `finish()`.
- **Pros**: No change to action results.
- **Cons**: Delivery order of deferred calls across threads is NOT SOURCEABLE; two channels for one fact.
- **Rejection Reason**: Events in the result are ordered with the result by construction (user choice).

## Consequences

### Positive
- One documented, mechanically checked boundary for every frontend; the terminal keeps its freedom.
- A game played in the UI gives the same world as a headless run with the same actions (reads never write).
- The UI cannot change the world by accident: it never holds a live record.
- The screen keeps drawing during a season, and nothing races the simulation.

### Negative
- Every new screen needs its reads added to `GameQuery` first.
- Copies cost allocation; screens cache large lists between turns.
- The power shown can lag a build change until the next action refreshes it (marked `?`).
- The rating refresh moves into several actions (a change to `game_session.gd`), and the greybox must be migrated.

## Risks
- **`GameQuery` becomes a dumping ground.** Mitigation: functions return data, not display text, except the named
  stand-in line functions, which are removed when their windows are designed.
- **A read slips in during a job** (a timer, a tooltip, a deferred call). Mitigation: the HUD's inert state, the
  tooltip layer's `busy` guard, and the scan test.
- **A missed refresh point** leaves the shown power stale after some build change. Mitigation: the read-only test
  plus a test per build-changing action that the rating record is refreshed by the action.
- **`Advisor.choice_odds()` is costly if run on the main thread** (24 trial fights per Foreseen option). Mitigation:
  Foreseen trial fights run off-thread in `BackgroundCall` and are cached in ephemeral non-serialized
  `GameSession._read_cache` keyed by `state_revision`, while Ambush/Blind fights use `O(1)` qualitative `#44` rating
  bands (`design/gdd/guidance-layer.md` Rules 1 & 5).

## GDD Requirements Addressed

| GDD System | Requirement | How This ADR Addresses It |
|------------|-------------|--------------------------|
| `design/ux/hud.md` (Game UI #37) | The turn: "While a season resolves" the HUD is inert and the screen keeps drawing | Decision 6 |
| `design/ux/hud.md` | Readouts, tooltips and windows show live state | Read methods and `GameQuery`, as deep copies |
| `design/gdd/power-rankings.md` | The shown power number; provisional ratings marked | `player_power()` as a peek, `?` when stale or provisional; refresh inside actions |
| `docs/architecture/architecture.md` TR-sim-001 | The same seed and actions give the same life | Decision 1 (reads never write), checked by the read-only test |
| `docs/architecture/architecture.md` API Boundaries 1 | The frontend rule and the terminal exemption | Decisions 4 and 5, checked by the allowlist scan |

## Performance Implications
- **CPU**: Copies on each read: negligible for one record, a few milliseconds for every known place (about 100 in a
  life); screens cache lists between turns. `sheet()` and structured `Breakdown` payloads are built once per refresh
  (or cached in `GameSession._read_cache`), never per hover frame. `Advisor.choice_odds()` runs Foreseen 24-trial
  fights off-thread via `BackgroundCall` and caches results per `(state_revision, choice, preset_hash)` while
  Ambush/Blind previews are `O(1)`. The HUD no longer runs rating panels, multi-MB `SaveStore.write()`, or
  `old.shutdown()` on the main thread.
- **Memory**: Short-lived copies only.
- **Load Time**: None.
- **Network**: None.

## Migration Plan
1. **Power reads first:** make `player_power()` / `power_of_person()` pure peeks; move the sync, `refresh_person` and
   the player's panel into the build-changing actions and `_pass_season`; add
   `tests/unit/session/session_reads_test.gd` (every read leaves `to_dict()` and the RNG state unchanged; watch it
   fail on today's `player_power` first).
2. **Thread safety tests:** a `BackgroundCall` test that a runtime error inside the Callable gives a non-Dictionary
   result, before any frontend relies on it.
3. Add `events` to action results (`breakthrough`, `life_ended`); mark every `GameSession` method `## Action.`,
   `## Job.` or `## Read-only.`; split `sect_status()` into `sect_lines()`; make `Advisor.best_pill()` return a copy.
4. Add `GameQuery` with the functions above and unit tests (copies checked by mutating a nested value).
5. Move the greybox (`src/ui/`) to the allowlist and Guidance reads; drop `TerminalViews` / `TerminalIO` from it; run
   saving and loading as jobs.
6. Add the allowlist scan `tests/integration/ui/ui_frontend_rule_test.gd`; watch it fail on a planted `session.db`.
7. Update ADR-0005 (its greybox exemption ends) and `docs/architecture/architecture.md` (Data Flow 1's "none of them
   crosses a thread boundary today" → decision 6; API Boundaries 1 → this ADR).

## Implementation Notes (2026-11-22; Amended 2026-11-29)
- Built (2026-11-22): the power reads are peeks (`RatingService.peek_person`); the sync, refresh and player panel run at
  the end of the build-changing actions (`_sync_and_rate`: use_item, equip, nurture, unequip, learn, set_slot,
  breakthrough, tree_allocate, tree_choose_start, choose, join_sect, promote, leave_sect); `GameSession.run(action)`
  hands back `events`; every public method carries its mark; `sect_lines()`; `Advisor.best_pill()` copies; `GameQuery`;
  the greybox migrated (`TurnController.after_turn(result, here_id)`); the allowlist scan (seen failing on a planted
  `session.db`); `tests/unit/session/session_reads_test.gd` (seen failing on the old `player_power`).
- Tracked for Milestone 0 Track 2 (2026-11-29 amendments):
  1. Add `"WorldDB"` to `tests/integration/ui/ui_frontend_rule_test.gd` `BANNED_NAMES` and migrate all `8` UI scripts
     (`19` lines / `20` expressions) off `WorldDB.fold()` onto `src/core/text_norm.gd` (`TextNorm.fold()`, `ADR-0010`).
  2. Remove all `4` reverse `GameQuery -> TerminalViews`/`TerminalIO` calls (`src/gameplay/session/game_query.gd:69,
     290, 470, 1518` — `66, 287, 467, 1515` at `1f0a5fda`, `GL-B06`) and fix `Advisor.herb_ground_for()` live-record
     leak (`GL-B05`).
  3. Add `is_life_over()`, `pending_blocker()`, `has_pending_mercy()` (allowlisted), and stepped `multi_begin` /
     `multi_step` / `multi_continue` / `multi_end`; cache `StatSheet` / structured `Breakdown` per refresh instead of
     per hover frame (`game_query.gd:249`).
  4. Fix `TurnController` compliance (`button_label()` `if resolving:` first, complete `gate()` inhibitors without
     reading `_session.life_over`, `after_turn()` resetting `focus_yield_pct` only on `ok == true`), move
     `SaveStore.write()` + sidecar write off the main thread (`ADR-0007`, `ADR-0011`), and run/reap `old.shutdown()`
     off the main thread on load, new game, and window close.
  5. Complete the UI-driven against headless replay comparison (Validation Criteria 4).

## Validation Criteria
- `tests/unit/session/session_reads_test.gd` passes (and was seen failing on the old `player_power`).
- `tests/integration/ui/ui_frontend_rule_test.gd` passes on `src/ui/` (including `"WorldDB"` in `BANNED_NAMES` and zero
  `src/gameplay/ -> src/debug_terminal/` reverse calls) and fails on a planted member or `WorldDB` read.
- `GameQuery` unit tests prove deep copies (a nested change leaves the `WorldDB` record unchanged; Godot 4.7.1
  `Dictionary.duplicate(true)` / `Array.duplicate(true)` deep-copy semantics empirically verified in Probe #1,
  2026-11-29).
- A UI-driven and a headless run of the same seed and actions give the same `to_dict()` (the greybox demo's actions
  replayed headless).
- The greybox demo passes its real-input checks at 1280×720 and 1920×1080 after the migration.

## Related
- `docs/architecture/architecture.md` (Module Ownership, Data Flow 1–2, API Boundaries 1, Required ADRs #2)
- `docs/architecture/adr-0002-random-streams.md`, `docs/architecture/adr-0003-fight-based-power-ratings.md`,
  `docs/architecture/adr-0005-tooltip-layer.md`, `docs/architecture/adr-0007-frontend-block-in-saves.md`,
  `docs/architecture/adr-0010-string-externalization.md` (`TextNorm.fold()` & `LocaleFormat`),
  `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md`,
  `docs/architecture/adr-0012-data-driven-config-and-registry.md`,
  `docs/architecture/adr-0013-stat-sheet-and-provider-interface.md`
- `design/ux/hud.md` (The turn), `design/gdd/guidance-layer.md` (3-module boundary & `GL-B01..B09`),
  `design/gdd/world-database.md` (OQ #6 Option B), `design/gdd/time-and-turn.md` (Rules 7 & 15),
  `design/gdd/save-load.md` (Rule 12), `design/gdd/debug-terminal.md` (OQ-1 Option C, OQ-2 Option A)
- `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md` (Probe #1),
  `src/ui/turn/background_call.gd`, `src/ui/turn/turn_controller.gd`, `src/gameplay/session/`
