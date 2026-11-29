# Deterministic Simulation Core

> **Status**: Approved — Reverse-Documented from commit `1f0a5fda`, Round 3 `/design-review` Fix Wave 3 applied `2026-11-28`, and all 4 Open Questions **Ratified 2026-11-29** (`production/session-logs/decision-log.md`)
> **Source**: `src/core/random/rng_utils.gd`, `src/core/math/breakdown.gd` (with session/stream orchestration cross-referenced in `src/gameplay/session/game_session.gd`, `src/gameplay/session/game_query.gd`, `src/gameplay/events/event_resolver.gd`, `src/gameplay/combat/fight/effect_runner.gd`, and `docs/architecture/adr-0002-random-streams.md`)
> **Date**: 2026-11-29
> **Commit**: `1f0a5fda`
> **Implements Pillar**: Pillar 2 "Every Number Is Bounded and Visible"
> **Companion Architecture**: `docs/architecture/adr-0002-random-streams.md` (Accepted 2026-11-14; Decision 4 amendment queued for Phase C Milestone 0), `docs/architecture/adr-0003-fight-based-power-ratings.md` (Accepted; Decision 4 keyed fight seeds), `docs/architecture/architecture.md` (Principles 1–2), `docs/architecture/adr-0005-tooltip-layer.md` (Proposed), `docs/architecture/adr-0006-game-session-facade.md` (Proposed)

---

## Summary

Deterministic Simulation Core (System #2, Foundation Layer) provides the two core primitives that operationalize Pillar 2 (*Every Number Is Bounded and Visible*) and headless reproducibility across Ten Thousand Daos: stateless injected-RNG sampling and hashing (`RngUtils`) and self-explaining step-by-step arithmetic (`Breakdown`). Every gameplay random draw takes an explicit seeded `RandomNumberGenerator` (or project-owned 32-bit FNV-1a keyed seed) so identical seeds and actions replay identically within the pinned engine line, while every inspected stat or rate can carry its full ordered calculation chain from base value to clamped total. Stream ownership and plumbing are governed by `docs/architecture/adr-0002-random-streams.md` and `docs/architecture/adr-0003-fight-based-power-ratings.md`; this document defines the player-facing determinism and explainability contract (Ratified 2026-11-29 — OQ-1 Option A).

> **Quick reference** — Layer: `Foundation` · Category: `Core` · Priority: `MVP` · Upstream deps: `None` · Key consumers: All gameplay, economy, combat, world, tooling, and UI systems (`TR-sim-001`, `TR-sim-002`, `TR-modifiers-001`)

---

## Overview

### Purpose

Ten Thousand Daos is a planning-driven cultivation (*tu tiên*) roguelite where players assemble multi-decade engines of spiritual roots (*linh căn*), cultivation techniques (*công pháp*), spirit herbs (*linh thảo*), alchemy (*luyện đan*), and combat builds (`design/gdd/game-concept.md`). Two guarantees make long-horizon planning and automated balancing possible:

1. **Reproducible randomness (`TR-sim-001`, `TR-sim-002`):** Running the same seed with the same decisions produces the same world, the same cultivator, the same fights, and the same outcomes across saves and headless balance sweeps on the pinned Godot 4.7 line (`4.7.1`). Keyed-stream seed derivation via project-owned `RngUtils.stable_hash` (32-bit FNV-1a over UTF-8) is strictly invariant across platforms, locales, and Godot engine upgrades; Godot's built-in `RandomPCG` (`RandomNumberGenerator`) and C++ `libm` Gaussian sampling (`randfn`) are deterministic across runs and saves on the pinned engine/platform, though not bit-frozen across future engine or `libm` upgrades.
2. **Transparent, bounded math (Pillar 2, `TR-modifiers-001`):** Every derived gameplay number — cultivation rate, vitality (*khí huyết*), spiritual power (*linh lực*), lifespan (*thọ nguyên*), spirit field (*linh điền*) plots, pill toxicity (*đan độc*) decay, etc. — must be inspectable step-by-step from its base value through every additive, multiplicative, percentage, and clamp operation.

### Scope

- **In scope (owned by System #2):**
  - Stateless random-sampling and stable-hashing primitives in `RngUtils` (`src/core/random/rng_utils.gd`).
  - Ordered, inspectable arithmetic accumulation and formatting in `Breakdown` (`src/core/math/breakdown.gd`).
  - The player- and designer-facing determinism and explainability contract tying `RngUtils`, `Breakdown`, seed reproducibility (`TR-sim-001`), zero-draw counted chances and fixed-seed sampling tests (`TR-sim-002`), and stat-provider explainability (`TR-modifiers-001`) together (Ratified 2026-11-29 — OQ-1 Option A).
- **Out of scope (owned elsewhere, referenced here):**
  - Architectural stream topology, session RNG ownership, fight-seed derivation, and global-RNG enforcement policy — owned by `docs/architecture/adr-0002-random-streams.md` (Accepted 2026-11-14) and `docs/architecture/adr-0003-fight-based-power-ratings.md` (Decision 4).
  - Save file format, slot persistence, and version migration — owned by Save/Load (`#5`, `design/gdd/save-load.md`) and `GameSession` (`src/gameplay/session/game_session.gd`).
  - Combat modifier layers (`L1–L5`), tag filtering, `dampened` operator rules, and counted-chance per-mille runtime meters — owned by Modifier System (`#40`, `design/gdd/modifiers.md`), Effects System (`#41`, `design/gdd/effects.md`), and Combat (`#21`, `design/gdd/combat.md`).
  - Tooltip layout, hover UX, proportional-font widget rendering, locale-aware UI number formatting (`design/ux/hud.md`, `HudReadouts`), and `design/ux/interaction-patterns.md` Breakdown presentation features (identity-step / small-contribution folding into `"Other (n)"`, clickable source links, 8-season sparklines, and pre-action prediction wrappers like `"after this: 12 → 15"`) — owned by Game UI (`#37`) and `docs/architecture/adr-0005-tooltip-layer.md`.
  - Debug CLI commands (`--seed`, `explain <stat>`) and headless balance sweeps — owned by Debug Terminal (`#36`, `design/gdd/debug-terminal.md`) and Balance Simulation Harness (`#33`, `design/gdd/balance-harness.md`).
  - No JSON data files in `assets/data/` are owned by System #2 (`TuningValues = 0`; all numeric literals are immutable hash, mathematical, or display-formatting constants).

### Implemented Reality vs. Ratified Intent (2026-11-29)

| Area | Implemented Reality (Observed at `1f0a5fda`) | Ratified Design Contract (Option A) | Ratification Status |
|---|---|---|---|
| **System scope** | `RngUtils` + `Breakdown` live in `src/core/`; session RNG lifecycle lives in `GameSession`; `TR-sim-002` counted-chance meters live in `EffectRunner` and `Fight`. | Defines the full player-facing determinism & explainability contract while referencing `ADR-0002` and `ADR-0003` for stream architecture. | **Ratified 2026-11-29** (OQ-1 Option A) |
| **`Breakdown` UI contract** | `Breakdown.lines()` uses monospaced `%-34s` padding and prints `"clamp [1..inf]"` for floor-only clamps; `GameQuery.breakdown()` (`game_query.gd:249`) rebuilds `lines()` per hover frame via `map_screen.gd` Callable tips while `GameQuery.character()` (`game_query.gd:874`) pre-builds static tips per refresh; `to_dict()` has 0 callers and pre-bakes `"clamp [1..inf]"` / `"(+12.0%)"` strings without raw `lo`/`hi`/`pct`; `map_screen.gd:3535` and `game_window.gd:401` call private `Breakdown._fmt`; `src/ui/hud/hud_readouts.gd` (`HudReadouts`) currently exposes only `separators()`, integer-floor `stones_text()`, delta-only `change_text()`, and `short_number()`. | Treat `Breakdown` as the canonical Pillar 2 explainability contract: retain `lines()` and public `Breakdown.fmt()` strictly for Debug Terminal/plain-text logs, extend `to_dict().steps` with structured `lo`/`hi`/`bound_kind`/`clamped_side`/`pct` metadata for localized proportional UI tooltips, migrate `map_screen.gd:3535`, `game_window.gd:401`, and Breakdown tooltips onto `LocaleFormat` (`design/gdd/localization.md` Rule 11, retiring direct UI `Breakdown._fmt` calls), and amend `ADR-0005`/`ADR-0006` (with hover caching). | **Ratified 2026-11-29** (OQ-2 Option A; UI decimal/percent formatting **closed by `#34`**) |
| **Unused helpers, RNG edge rules & test seam** | `RngUtils.chance` and `Breakdown.to_dict` have 0 callers; `weighted_index` FP fallback can pick a trailing 0-weight index (even at `u < 1.0`) and lacks pre-`maxf` `is_finite` / sum-overflow guards; `chance(0/1)` draws from `rng`; `RngUtils` rejects `ScriptedRng` via typed `RandomNumberGenerator` parameter; only `stable_hash` has direct unit tests. | Keep all 8 `RngUtils` and all `Breakdown` methods; tighten `weighted_index` fallback to last positive-weight index with pre-`maxf` finite guards; expose a deterministic unit-test seam; add direct unit tests for every method. *(Note: `chance(0/1)` zero-draw short-circuiting is already required by approved `design/gdd/effects.md:253` and Godot's inclusive `randf()`.)* | **Ratified 2026-11-29** (OQ-3 Option A) |
| **Keyed-stream seed mixing** | Production per-life keyed streams embed `game_seed` inside the hashed string (`"<domain>:<game_seed>:..."`); Accepted `ADR-0002` Decision 4 literally wrote `stable_hash(key) ^ game_seed`; `event_resolver.gd:623`, `quest_service.gd:2656`, and `npc_traits.gd:810` (`pick_choice`) omit `game_seed` on per-life rolls while `event_resolver.gd:379` and `game_query.gd:1615` omit it on previews. | Standardize on string-embedded `game_seed` for per-life keyed streams (fixed-world streams omit `game_seed`), formally amend `ADR-0002` Decision 4, fix `event_resolver.gd:623` / `quest_service.gd:2656` / `npc_traits.gd:810`, and verify preview streams (`event_resolver.gd:379`, `game_query.gd:1615`). | **Ratified 2026-11-29** (OQ-4 Option A) |

---

## Detailed Design

### Core Rules

#### Part A — Seeded Randomness & Determinism (`RngUtils` + Stream Guarantees)

1. **Explicit RNG injection (no global randomness).** Every random helper in `RngUtils` (`src/core/random/rng_utils.gd:1-82`) is a stateless `static func` accepting an explicit `rng: RandomNumberGenerator`. Gameplay and core code (`src/core/`, `src/gameplay/`) must never call:
   - Any Godot 4 `@GlobalScope` random function: `randi()`, `randf()`, `randfn()`, `randi_range()`, `randf_range()`, `seed()`, or `rand_from_seed()`;
   - Unseeded array shuffles/picks: `Array.shuffle()` or `Array.pick_random()`;
   - Unseeded generator resets: `RandomNumberGenerator.randomize()` (`.randomize()`).
   - Static lint scanners checking this ban must strip `#` comments and string literals (`"..."`, `'...'`, `"""..."""`) first so prose strings such as `"plant a seed (%d LT)"` (`src/gameplay/session/advisor.gd:582`) never produce false positives.
2. **Project-owned 32-bit FNV-1a stable hashing (and no direct modulo).** Keyed random streams must derive their integer seed via `RngUtils.stable_hash(s: String) -> int` (`src/core/random/rng_utils.gd:78-82`), never Godot's global `hash()` or `String.hash()` (`.hash()`). `stable_hash` hashes raw UTF-8 bytes with 32-bit FNV-1a and returns an unsigned 32-bit integer in `[0, 4294967295]`, guaranteeing identical seeds across platforms, locales, Vietnamese/Hán-Việt strings (with UTF-8 NFC canonicalization formalized by `TextNorm.to_nfc()` in `src/core/text_norm.gd` before `RngUtils.stable_hash()`, per `design/gdd/localization.md` Rule 13), and Godot upgrades (ADR-0002 Decision 4; pinned by `tests/unit/random/rng_utils_stable_hash_test.gd`).
   - **Direct-modulo hazard (binding for new callers):** Because the 32-bit FNV-1a prime `16777619` (`0x01000193`) is odd, bit 0 of `stable_hash(s)` equals the XOR parity of bit 0 across input bytes and has **zero high-bit avalanche** under power-of-two moduli (`% 2`, `% 4`, etc.). New keyed-stream callers **must** seed a local `RandomNumberGenerator` with `stable_hash(...)` and draw from it — never compute `stable_hash(s) % N` or `posmod(stable_hash(s), N)` directly. Existing legacy direct-modulo callers (**14 gameplay call sites across 8 files**, including `slot_pick` in `design/registry/entities.yaml:2175-2190` / `src/gameplay/world/world_builder.gd:442` and `src/gameplay/interaction/dialogue_voice.gd:229-230`, plus 1 UI site `src/ui/portraits/portrait_picker.gd:32` = **15 total**) are tracked in Edge Cases and Follow-Up Work.
   - **Key-space capacity:** 32-bit FNV-1a reaches a 50% birthday collision probability around `~77,163` distinct keys (`sqrt(2 * ln(2) * 2^32)`). High-cardinality streams needing 64-bit seeds may compose two domain-separated hashes as `(hi << 32) | lo`, following `src/gameplay/quests/quest_generator.gd:40-43`.
3. **Weighted selection (`weighted_index`, `weighted_pick`).**
   - *Baseline (`1f0a5fda`):* `weighted_index(rng, weights)` (`src/core/random/rng_utils.gd:19-30`) clamps negative weights to `0.0` via `maxf(float(w), 0.0)`. If `weights` is empty or total weight `<= 0.0`, it returns `-1` **without consuming an RNG draw**. Otherwise it draws once via `rng.randf()` and selects the first index where running `roll < 0.0`, falling back to `weights.size() - 1`. At `1f0a5fda`, `weighted_index` does not guard `INF`/`NAN` weights (on Godot 4.7.1, `maxf(NAN, 0.0) == 0.0` silently converts `NAN` weights to `0.0`) or finite sum overflow (`[1e308, 1e308]`), and its fallback can return a trailing zero-weight index even for `u < 1.0` (see Formula B and Edge Cases #1).
   - *Preconditions for `weighted_pick`:* `weighted_pick(rng, items, key = "weight")` (`src/core/random/rng_utils.gd:34-39`) requires `items` elements to be `Dictionary` instances (Godot's 2-argument `.get(key, 1.0)` fails on `Object`/`RefCounted`) and any present `key` value to be non-null numeric (`{"weight": null}` fails `float(null)`). Missing `key` defaults to `1.0`; returns `null` if `weighted_index` returns `-1`.
   - *Target contract (OQ-3 Option A):* Validate `is_finite(float(w))` **before** `maxf(float(w), 0.0)` and guard `is_finite(total)` after summing (returning `-1` with **0 RNG draws** on any non-finite weight or overflowed sum), and return the **last index `i` with `w'_i > 0.0`** on the floating-point fallback path so a zero-weight element is never picked.
4. **Uniform selection, probability checks, ranges, and clamped normal sampling.**
   - `pick(rng, items)` (`src/core/random/rng_utils.gd:43-46`) returns `null` without drawing on an empty array; otherwise selects uniformly via `rng.randi_range(0, items.size() - 1)` (1 `randi_range` call — note that when `items.size() == 1`, `randi_range(0, 0)` takes 0 underlying PCG state steps in Godot because `from == to`; see Formula H).
   - `chance(rng, p)` (`src/core/random/rng_utils.gd:50-51`):
     - *Baseline (`1f0a5fda`):* Evaluates `rng.randf() < clampf(p, 0.0, 1.0)`, consuming 1 draw even when `p <= 0.0`, `p >= 1.0`, or `p` is `NAN`. Because Godot's `RandomNumberGenerator.randf()` returns `[0.0, 1.0]` **inclusive**, exact `u = 1.0` evaluates `1.0 < 1.0 == false` even at `p >= 1.0`.
     - *Mandatory target contract (aligned with approved `design/gdd/effects.md:253`, "A chance of 0 or 1 draws nothing"):* Short-circuit `if is_nan(p) or p <= 0.0: return false` and `if p >= 1.0: return true` with **0 RNG draws**; only when `0.0 < p < 1.0` draw once via `rng.randf() < p`. (`chance` has 0 callers at `1f0a5fda`, so fixing it incurs zero seed drift.)
   - `range_f(rng, bounds)` (`src/core/random/rng_utils.gd:55-56`) returns `rng.randf_range(float(bounds[0]), float(bounds[1]))` (1 draw; see Formula H). Preconditions (unguarded at `1f0a5fda`): `bounds.size() >= 2`, finite `bounds[0] <= bounds[1]`, and finite span `bounds[1] - bounds[0]` (e.g., `[-1e308, 1e308]` overflows span to `INF`).
   - `normal_clamped(rng, mean, sd, lo, hi)` (`src/core/random/rng_utils.gd:60-61`) returns `clampf(rng.randfn(mean, sd), lo, hi)` (see Formula C). Preconditions (unguarded at `1f0a5fda`): finite arguments, `sd >= 0.0`, and `lo <= hi`. Note that Godot's Box-Muller `randfn` still advances `rng.state` even when `sd == 0.0`.
5. **Non-mutating Fisher-Yates shuffle (`shuffled`).** `shuffled(rng, items)` (`src/core/random/rng_utils.gd:65-72`) shallow-copies `items` via `items.duplicate()`, performs a downward Fisher-Yates shuffle (`i` from `size - 1` down to `1`, swapping `i` with `rng.randi_range(0, i)`), and returns the copy without mutating the caller's array (see Formula H). Consumes `max(0, items.size() - 1)` draws (`0` draws for sizes `0` and `1`).
6. **Session stream, fight seed modes, persistence invariants, keyed streams, and read-only invariance (cross-referenced to `ADR-0002`, `ADR-0003`, `ADR-0006`).**
   - **Per-life reproducibility (`TR-sim-001`):** `GameSession.new_game()` (`src/gameplay/session/game_session.gd:41, 206, 221`) seeds world generation with `seed_v`, then immediately re-seeds the play stream to `RngUtils.stable_hash("player:%d" % seed_v)` before rolling the player character so changes to world-build draw counts never shift the player's starting roll or subsequent play.
   - **Exact save/load stream resume (`TR-save-001`, `design/gdd/save-load.md` Rule 4 & `AC-SL-06b`):** `GameSession.to_dict()` / `load_dict()` (`src/gameplay/session/game_session.gd:3726, 3777-3778`) serializes `rng.seed` and `rng.state` as decimal strings (`"rng_seed"`, `"rng_state"`), never JSON numbers, preventing IEEE-754 53-bit float truncation. Three persistence invariants are mandatory:
     1. **Restore order:** `load_dict()` **must** assign `rng.seed` *before* `rng.state` (`game_session.gd:3777-3778`), because setting `RandomNumberGenerator.seed` in Godot resets `rng.state` to the seed's initial state.
     2. **Signed `int64_t` string representation:** Godot's C++ `uint64_t` PCG state surfaces in GDScript as a **signed 64-bit `int`** (`< 0` for ~50% of PRNG states when bit 63 is set). Serializing with `str(rng.state)` emits a signed decimal string (including negative integers with `|state| > 2^53`) that round-trips bit-exact through `.to_int()`. By contrast, on Godot 4.7.1 an unsigned decimal string `== 2^63` wraps to `INT64_MIN` in `.to_int()`, while larger unsigned values (e.g., `2^64 - 1`) emit an overflow error and clamp to `INT64_MAX`.
     3. **Root `"seed"` String target (synced with `design/gdd/save-load.md` Rule 4 / `AC-SL-06b`):** At `1f0a5fda`, root `"seed"` in `to_dict()` is serialized as a raw JSON number (`game_session.gd:3726`), truncating 64-bit seeds `> 2^53`. Save/Load's target contract (`design/gdd/save-load.md` Rule 4, Data & State, `AC-SL-06b`) serializes `"seed"` as a decimal `String` (`str(seed_value)`) alongside `"rng_seed"` and `"rng_state"`, while `load_dict()` accepts either a valid integer `String` (`.is_valid_int()`) or an exact JSON number for backward compatibility with `<= 2^53` saves.
   - **Fight RNG isolation — two shipped seed modes (`ADR-0002` Decision 3 + `ADR-0003` Decision 4):**
     1. **Unrated session-stream fights (`1` session draw):** When fight ratings are disabled or the opponent is not a `"people"` record, the caller draws `req.fight_seed = session.rng.randi()` (`src/gameplay/events/event_resolver.gd:332`, `src/gameplay/interaction/interaction_service.gd:830`), consuming **exactly 1** draw from `session.rng`.
     2. **Rated, tribulation, and practice keyed-seed fights (`0` session draws):** Rated event fights (`event_resolver.gd:326-330`), rated interaction duels (`interaction_service.gd:827-828`), seasonal rating panels and pair batches (`src/gameplay/combat/ranking/rating_service.gd:283, 584, 750`, `ADR-0003` Decision 4), Heavenly Tribulation (*Thiên Kiếp*) waves (`src/gameplay/tribulation/tribulation_runner.gd:173` -> `src/gameplay/tribulation/tribulation_rules.gd:180`), and read-only practice fights (`src/gameplay/session/game_query.gd:1615`) derive `req.fight_seed` from keyed `RngUtils.stable_hash(...)` and consume **0** `session.rng` draws.
     3. **Universal combat-isolation invariant:** In both modes, `Fight` (`src/gameplay/combat/fight/fight.gd:45, 71-74`) executes 100% of its internal combat rolls on its own local `RandomNumberGenerator`, so changes to internal fight draw counts never touch or shift `session.rng`.
   - **Keyed-stream seed-mixing convention (Ratified 2026-11-29 — OQ-4 Option A):**
     - Production per-life keyed streams embed `game_seed` inside the string passed to `RngUtils.stable_hash` (e.g., `"player:%d"`, `"rankp:%d:..."`, `"npc_pulse:%d:..."`, `"%s:found:..."`, and `src/gameplay/character/npc_traits.gd`'s seed-bearing trait-roll functions at lines `348, 353, 417, 437, 482, 524, 542, 556, 566, 594`), and `quest_generator.gd:40-43` builds a 64-bit seed `(hi << 32) | lo`. Fixed-world streams (`src/gameplay/economy/market.gd:190` `"%d:%s"`, `src/ui/portraits/portrait_picker.gd:32`) intentionally omit `game_seed`.
     - **Queued `ADR-0002` Decision 4 amendment:** Accepted `docs/architecture/adr-0002-random-streams.md:80-81` literally writes `stable_hash(key) ^ game_seed`. String-embedded `game_seed` is mathematically stronger (avoids XOR cancellation when keys or seeds align); formally amending `ADR-0002` Decision 4 is ratified under OQ-4 Option A and queued for Phase C Milestone 0.
     - **Audited `game_seed` omissions (separated by intent):**
       - *Per-life gameplay omissions (bugs to fix):* `src/gameplay/events/event_resolver.gd:623` (`"diagram_manual:%s:%d"`), `src/gameplay/quests/quest_service.gd:2656` (`"quest_reward:%s:%d"`), and `src/gameplay/character/npc_traits.gd:810` (`pick_choice`, `"choice:%s:%s:%d"`) omit `game_seed`, causing identical outcomes across different lives whenever character/quest/event IDs and counters/seasons match.
       - *Preview streams (confirm intent):* `event_resolver.gd:379` (`"odds:%s:%s"`, 24-fight win-odds estimate) omits `game_seed` for variance-reduced, life-invariant odds estimation; `game_query.gd:1615` (`"practice:%s:%s:%d"`) omits `game_seed` for practice-fight previews.
   - **Read-only query invariance (`ADR-0006` Decision 1):** Every read-only query (`GameQuery.*`, `StateSnapshot.take`, `Advisor.*`, `GameSession` `## Read-only.` methods) must leave both `session.rng.state` and `session.to_dict()` unchanged.
7. **Zero-draw counted chances and fixed-seed sampling tests (`TR-sim-002`).** Per `docs/architecture/tr-registry.yaml:51-57`:
   - **Counted chance (`counted_chance`):** Defined canonically in `design/registry/entities.yaml:1389-1401` and `design/gdd/effects.md:407-415, 927-946`, with two live per-mille implementations: `src/gameplay/combat/fight/effect_runner.gd:719-730` (the `"meter"` action for `playing-past-the-break`) and `src/gameplay/combat/fight/fight.gd:1278-1282` (`counted_crit` / `att.crit_meter` for *Called Blow*). A keystone-only **per-mille fixed-point probability accumulator** adds `round_half_up(max(0.0, p) * 1000)` to an integer `meter` (starting at `counted_start` in `0..999` per mille, or persisting across fights for the `playing-past-the-break` exception) at each would-be roll; whenever `meter >= 1000`, the event fires and `meter -= 1000`. It consumes **zero** draws from any `RandomNumberGenerator` and is unaffected by fortune (*khí vận*) except where a rule explicitly reads fortune into `p`. Note that both live sites clamp `p` at `0.0` via `maxf(0.0, p)` without an upper `1.0` clamp (`effect_runner.gd:724`, `fight.gd:1279`), and no shared helper exists yet in `src/core/random/` (see Edge Cases #12).
   - **Fixed-seed sampling tests:** Statistical and sampling tests that validate probabilistic mechanics must run over **explicit fixed seed lists**, never unseeded or wall-clock-seeded runs (`docs/architecture/tr-registry.yaml:54`).

#### Part B — Explainable Arithmetic (`Breakdown`)

8. **Fluent step-recording accumulator.** `Breakdown` (`src/core/math/breakdown.gd:1-93`) is a lightweight `RefCounted` value object wrapping a running `total: float`, an optional `label: String`, and an ordered `steps: Array` of step dictionaries (`{label, op, value, after}`). Every mutator (`base`, `add`, `mul`, `add_pct`, `clamp_to`) returns `self` to support fluent chaining.
9. **Sequential arithmetic semantics (`base`, `add`, `mul`).**
   - `base(step_label, value)` sets `total = value` and appends `op = "="` (`breakdown.gd:29-32`). Calling `base()` a second time on a populated `Breakdown` overwrites `total` without clearing prior `steps` (callers must invoke `base()` at most once at the start of a chain).
   - `add(step_label, value)` updates `total += value` and appends `op = "+"` (`breakdown.gd:36-39`).
   - `mul(step_label, factor)` updates `total *= factor` and appends `op = "x"` (`breakdown.gd:43-46`).
   - Operations apply strictly in call order; `Breakdown` does not reorder or group operations.
10. **Zero-elided percentage scaling (`add_pct`).** `add_pct(step_label, pct)` (`breakdown.gd:50-53`) is a no-op (no step appended, `total` unchanged) when `is_zero_approx(pct)` (`|pct| < 1e-5`). Otherwise it converts `pct` to factor `1.0 + pct / 100.0`, formats the baseline step label as `"%s (%+.1f%%)"`, and delegates to `mul()`. Because it delegates to `mul()`, consecutive `add_pct()` calls compound multiplicatively; callers wanting an additive percentage bucket must sum percentages before calling `add_pct()` once (as in `src/gameplay/cultivation/cultivation_rules.gd:47-48`).
    - *Baseline display quirk & target handling (`1f0a5fda` vs. Target):* At `1f0a5fda`, `1e-5 <= |pct| < 0.05` (e.g., `pct = 0.04`) is not elided, yet formats as `"(+0.0%)"`. Under the Target contract, `to_dict().steps` stores exact raw `"pct": float` (so Game UI formats it via `#37`'s planned general locale-aware `HudReadouts` formatter without precision loss), and plain-text `lines()` formats `"%+.2f%%"` when `0.005 <= absf(pct) < 0.05` (and `"%+.1f%%"` for `absf(pct) >= 0.05`) so two-decimal percentages such as `0.04` render `"(+0.04%)"` instead of `"(+0.0%)"` (ultra-tiny non-elided values `1e-5 <= |pct| < 0.005` still print `"(+0.00%)"` / `"(-0.00%)"` in plain text; see Formula E and Edge Cases #8).
11. **No-op-elided clamping (`clamp_to`).**
    - *Baseline (`1f0a5fda`):* `clamp_to(lo, hi, step_label = "clamp")` (`breakdown.gd:57-62`) clamps `total` via `clampf(total, lo, hi)` and appends a step (`op = "clamp"`, label `"%s [%s..%s]"`, `value = total`, `after = total`) when `not is_equal_approx(before, total)`. Because `is_equal_approx` uses a **relative** tolerance (`max(1e-5, 1e-5 * |before|)`), clamps at magnitudes `>= 10^5` can silently elide real changes (e.g., `1,000,005.0 -> 1,000,000.0` drops 5 points with **no clamp step**, violating Pillar 2 at high cultivation realms), and `before = NAN` triggers a bogus `"clamp"` step with `NAN` values. Floor-only (`hi = INF`) and ceiling-only (`lo = -INF`) clamps render raw `"clamp [lo..inf]"` and `"clamp [-inf..hi]"` strings (see Formula F and Edge Cases #7).
    - *Target contract:* Guard **before** calling `clampf`: if `is_nan(before)` or bounds fail `lo < INF and hi > -INF and lo <= hi`, early-return immediately leaving `total` unchanged (`T_{k+1} = T_before`) with **0 steps appended** (this single expression rejects `NAN` bounds, inverted `lo > hi`, and degenerate `[+INF, +INF]` / `[-INF, -INF]` intervals while preserving all valid finite, one-sided `lo = -INF` / `hi = +INF`, and `[-INF, +INF]` clamps as used in `cultivation_rules.gd:49` and `character_rules.gd:35, 74, 85`). On valid bounds, compute `total = clampf(before, lo, hi)` and append the `"clamp"` step iff `absf(before - total) > 1e-6` (fixed absolute tolerance).
12. **Human-readable text rendering (`lines`, `_fmt`), structured export (`to_dict`), and UI contract.**
    - *Baseline (`1f0a5fda`):*
      - `lines() -> PackedStringArray` (`breakdown.gd:66-80`) emits `"<label> = <_fmt(total)>"` if `label != ""`, followed by one indented line per step aligned to `%-34s` (which overflows on live >34-char labels such as `character_rules.gd:48` / `cultivation_rules.gd:40` and misaligns on proportional fonts or double-width CJK characters). For `op = "+"`, `lines()` prefixes `"+"` when `s.value >= 0.0` and `""` otherwise, relying on `_fmt(s.value)` for the minus sign; tiny negative values like `-1e-6` round to `"0"` in `_fmt` and emit a signless `"0"`.
      - `_fmt(v)` (`breakdown.gd:88-93`) formats `|v| >= 1000.0` as `%.0f`, near-integers via relative `is_equal_approx(v, roundf(v))` as `%d` (silently dropping `0.01` at `|v| >= 500`, e.g., `500.004 -> "500"`, `999.009 -> "999"`), and all other floats as `%.2f` (see Formula G). Although `_fmt` has a leading underscore and emits ungrouped English-only numbers, live Game UI code (`src/ui/greybox/map_screen.gd:3535`, `src/ui/windows/game_window.gd:401`) calls `Breakdown._fmt` directly, contradicting approved `design/ux/hud.md` (Accessibility -> Localisation: one locale-aware number formatter everywhere). At `1f0a5fda`, `src/ui/hud/hud_readouts.gd:1-86` (`HudReadouts`) exposes only `separators()`, integer-floor `stones_text()`, delta-only `change_text()`, and `short_number()`, and `GameWindow.num()` (`game_window.gd:389-390`) truncates `|v| >= 10.0` via `stones_text()` and hardcodes `.` decimals for `< 10.0` — no general locale-aware decimal/percent formatter exists yet.
      - `to_dict() -> Dictionary` (`breakdown.gd:84-85`) returns `{"label": label, "total": total, "steps": steps.duplicate(true)}`, currently with 0 callers. `GameQuery.breakdown()` (`game_query.gd:249`, invoked by `map_screen.gd`'s Callable tips `_tip_cultivation`/`_tip_lifespan`) rebuilds `{"total": b.total, "lines": Array(b.lines())}` on every hover frame, whereas `GameQuery.character()` (`game_query.gd:874`) pre-builds static breakdown dictionaries once per panel refresh. Two non-tooltip UI consumers also read `lines` directly: `src/ui/windows/character_window.gd:1236-1242` (fallback scan for `"tribulation_tempered"`) and `character_window.gd:1940-1941` (inline Lifespan breakdown rows). Today `to_dict().steps` still contains pre-baked `"clamp [1..inf]"` and `"(+12.0%)"` label strings without raw `lo`, `hi`, or `pct` fields.
    - *Canonical Pillar 2 UI target contract (Ratified 2026-11-29 — OQ-2 Option A; UI decimal/percent formatting closed by `#34` Localization):*
      1. **Plain-text boundary (`lines()` + public `Breakdown.fmt()`):** Retain `lines()` and promote `_fmt()` to public `Breakdown.fmt()` **strictly for plain-text consumers** — Debug Terminal (`design/gdd/debug-terminal.md`, `explain <stat>`), headless logs, and plain-text fallbacks — with fixed-epsilon integer detection (`absf(v - roundf(v)) <= 1e-6`), symmetric zero normalization (`fmt(-0.001) == fmt(+0.001) == "0.00"`, `fmt(-1e-6) == fmt(+1e-6) == "0"`), and an explicit `lines()` `op == "+"` sign rule (`""` when `is_nan(s.value)`, `"+"` when `s.value >= 0.0` or formatted magnitude is zero, `"-"` otherwise, applied to `fmt(absf(s.value))`).
      2. **Locale-aware Game UI formatting (`design/gdd/localization.md` Rule 11 & `design/ux/hud.md` — closed by `#34`):** `LocaleFormat` (`design/gdd/localization.md` Rule 11, fronted by `Loc`) supplies the unified general locale-aware decimal/percent formatter (honoring `en` `1,240` / `1.5` and `vi` `1.240` / `1,5` without truncating floats via `stones_text()`). Game UI callers (`src/ui/greybox/map_screen.gd:3535`, `src/ui/windows/game_window.gd:401`) and all OQ-2 Option A structured breakdown tooltips migrate onto `LocaleFormat` and **must not** call `Breakdown._fmt()` or `Breakdown.fmt()`.
      3. **Structured `to_dict().steps` metadata & precedence:** Extend `Breakdown.steps` / `to_dict()` while keeping `step.label` free of pre-baked `"[1..inf]"` or `"(+12.0%)"` suffixes:
         - `add_pct` keeps `"op": "x"` (with `value = 1.0 + pct / 100.0`) and attaches `"pct": float` (raw percentage points, e.g., `12.0`); UI detects percentage steps via `step.has("pct")` while `lines()` renders `"(%+.2f%%)"` for `0.005 <= absf(pct) < 0.05` (and `"(%+.1f%%)"` for `absf(pct) >= 0.05`; ultra-tiny `1e-5 <= |pct| < 0.005` still prints `"(+0.00%)"` / `"(-0.00%)"` in plain text) on the fly.
         - `clamp_to` emits `"op": "clamp"` plus `"lo": float`, `"hi": float`, `"bound_kind": String` (`"floor"` if `hi == INF`, `"ceil"` if `lo == -INF`, `"range"` if both are finite), and **`"clamped_side": String`** (`"floor"` if `before < lo`, `"ceil"` if `before > hi`, disambiguating which bound fired on a finite `"range"` clamp).
         - **Custom `step_label` precedence:** When `step.label == "clamp"` (the default), UI tooltips render the localized structural bound label from `bound_kind`/`clamped_side` (e.g., `tr("Minimum: %s")` / `tr("Maximum: %s")` with `HudReadouts`-formatted bound). When a caller passes a custom `step_label != "clamp"` (e.g., `"Realm cap"`), UI displays the custom `step_label` paired with the triggered bound (`lo` or `hi` per `clamped_side`) rather than replacing it with generic `"Minimum"`/`"Maximum"`.
      4. **Localization ownership boundary:** System #2 owns only **structural** breakdown metadata (`"clamp"`, `bound_kind`, `clamped_side`, raw `pct`/`lo`/`hi`) so `Breakdown` never bakes untranslatable English/`"inf"` fragments into `steps`. Converting caller-supplied interpolated English or `snake_case` `step.label` strings (e.g., `"%s base rate"`, `"cultivation_speed_pct"`, `"Linh khí density (...)"`) to translation keys or structured key/args tuples belongs to the downstream owning systems (`#7` Character Stats, `#8` Realms, `#37` Game UI / `#34` Localization).
      5. **UI tooltip presentation, accessibility & ADR amendments:** Amend `docs/architecture/adr-0005-tooltip-layer.md` and `docs/architecture/adr-0006-game-session-facade.md` so `GameQuery.breakdown` / `GameQuery.character` expose structured `steps` (with per-turn/hover caching on `game_query.gd:249`'s Callable path, and updating non-tooltip consumers `character_window.gd:1236-1242, 1940-1941`). Game UI breakdown rows render Unicode typographic operators (`×`, `→`, `−` U+2212), omit duplicating `Breakdown.label = total` when the tooltip `title`/`fact` header already displays it, enforce the 14 px detail floor and +30% Vietnamese text expansion budget (`design/ux/hud.md`), and populate a per-row AccessKit/NVDA `accessibility_name` announcing label, operator, value, and resulting total.
      - *Illustrative before/after tooltip formatting (floor-clamped `rate` with `lo = 0.0, hi = INF`):*
        - **Current (`1f0a5fda` `lines()`):** `    clamp [0..inf]                     -> 0`
        - **Target (OQ-2 Option A UI view from structured step `{label: "clamp", op: "clamp", bound_kind: "floor", clamped_side: "floor", lo: 0.0, hi: INF, value: 0.0, after: 0.0}`):** `Minimum: 0  →  0` (`Tối thiểu: 0  →  0` in `vi`, formatted via `HudReadouts`, typographic `→`, right-aligned numeric column at `>= 14 px`, no duplicate header).
    - *Modifier System `#40` follow-up (post-baseline, not implemented at `1f0a5fda`):* `design/gdd/modifiers.md` Rule 6a (`TR-modifiers-001`) defines a `dampened` operator (`value ÷ (1 + max(0, Σ D) / 100)`). Adding an optional `Breakdown.dampened(step_label, d_pct)` helper is tracked in Follow-Up Work as net-new post-baseline scope.

### Data & State

System #2 defines **no** global singletons, **no** autoloads, and **no** JSON config files.

- **`RngUtils` (`class_name RngUtils extends RefCounted`):** Completely stateless (0 instance fields, 8 `static func` methods).
- **`Breakdown` (`class_name Breakdown extends RefCounted`):** Ephemeral per-query/per-calculation value object; not persisted in save files (recomputed on demand from canonical state).
  - `label: String = ""` — display label of the quantity (e.g., `"Tu vi / season"`, `"Khí huyết (max)"`, `"Linh lực"`).
  - `total: float = 0.0` — current running total.
  - `steps: Array` — ordered array of `Dictionary` entries:
    - **Baseline (`1f0a5fda`) step shape:**
      ```gdscript
      {
          "label": String,  # Pre-formatted step label (e.g., "Realm base", "Đạo Đồ (+12.0%)", "clamp [0..inf]")
          "op": String,     # One of "=", "+", "x", "clamp"
          "value": float,   # Operand (or clamped result when op == "clamp")
          "after": float,   # Running total immediately after this step
      }
      ```
    - **Target (`OQ-2 Option A`) extended step metadata (not yet in `1f0a5fda`):**
      ```gdscript
      # Base fields stay {label, op, value, after} with raw unformatted `label`.
      # Optional semantic fields by operation:
      #   add_pct:  "op": "x", "pct": float             # Raw percentage points (e.g., 12.0); `value` = 1.0 + pct / 100.0
      #   clamp_to: "op": "clamp",
      #             "lo": float, "hi": float,           # Raw bounds (-INF / +INF valid for one-sided clamps)
      #             "bound_kind": String,               # "floor" | "ceil" | "range"
      #             "clamped_side": String              # "floor" | "ceil" (which bound actually fired)
      #   Custom `step_label != "clamp"` takes precedence over default localized "Minimum"/"Maximum" label in UI.
      ```
- **Session RNG Persistence (stored in `GameSession.to_dict()` at `src/gameplay/session/game_session.gd:3726`; synced with `design/gdd/save-load.md` Rule 4 & `AC-SL-06b`):**
  - `"seed": int` *(shipped `1f0a5fda`)* / `String` *(target)* — root life seed (`seed_value`). Stored as a JSON number at `1f0a5fda` (truncating 64-bit seeds `> 2^53`); Save/Load's target contract (`design/gdd/save-load.md` Rule 4, Data & State, `AC-SL-06b`) serializes `"seed"` as a decimal `String` and accepts either a valid integer `String` or an exact JSON number on load.
  - `"rng_seed": String` — stringified 64-bit `rng.seed`. **Must be restored before `"rng_state"`** (`game_session.gd:3777-3778`).
  - `"rng_state": String` — stringified **signed `int64_t`** `rng.state` (`< 0` for ~50% of states; restored via `.to_int()`).

### API Surface / Contracts

#### `RngUtils` (`src/core/random/rng_utils.gd`)

| Method | Signature | Draws Consumed | Return / Contract & Preconditions |
|---|---|---|---|
| `weighted_index` | `(rng: RandomNumberGenerator, weights: Array) -> int` | `0` if empty, non-finite/overflow (target), or total `<= 0`; else `1` (`randf`) | Index in `[0, weights.size() - 1]` or `-1`. Preconditions (unguarded at `1f0a5fda`): finite weights and finite total sum. Target checks `is_finite(float(w))` **before** `maxf()`, checks `is_finite(total)`, returns `-1` (0 draws) on violation, and falls back to last index with `w'_i > 0.0`. |
| `weighted_pick` | `(rng: RandomNumberGenerator, items: Array, key: String = "weight") -> Variant` | Same as `weighted_index` | Selected item or `null`; missing `key` defaults to `1.0`. Preconditions: elements must be `Dictionary` instances; present `key` values must be non-null numeric. |
| `pick` | `(rng: RandomNumberGenerator, items: Array) -> Variant` | `0` if empty; else `1` `randi_range` call (`0` PCG state steps in Godot when `items.size() == 1`, i.e., `from == to`) | Uniform element or `null` |
| `chance` | `(rng: RandomNumberGenerator, p: float) -> bool` | Baseline `1f0a5fda`: `1` (`randf`). Target (`effects.md:253`): `0` if `is_nan(p)`, `p <= 0`, or `p >= 1`; else `1` (`randf`) | `true` with probability `clampf(p, 0.0, 1.0)`; `false` for `NAN`/`<= 0.0`; `true` for `>= 1.0` |
| `range_f` | `(rng: RandomNumberGenerator, bounds: Array) -> float` | `1` (`randf_range`) | Uniform float in `[bounds[0], bounds[1]]`. Preconditions (unguarded at `1f0a5fda`): `bounds.size() >= 2`, finite `lo <= hi`, finite span `hi - lo`. |
| `normal_clamped` | `(rng: RandomNumberGenerator, mean: float, sd: float, lo: float, hi: float) -> float` | `1` (`randfn`, incl. Box-Muller draws even at `sd = 0.0`) | Gaussian sample clamped to `[lo, hi]`. Preconditions (unguarded at `1f0a5fda`): finite inputs, `sd >= 0.0`, `lo <= hi`. |
| `shuffled` | `(rng: RandomNumberGenerator, items: Array) -> Array` | `max(0, items.size() - 1)` (`randi_range`) | New shallow-copied shuffled `Array`; input unchanged |
| `stable_hash` | `(s: String) -> int` | `0` (pure) | Unsigned 32-bit FNV-1a hash over UTF-8 bytes in `[0, 4294967295]`. Seed an RNG with the result; do not use direct `% N` or `posmod(..., N)`. |

#### `Breakdown` (`src/core/math/breakdown.gd`)

| Method | Signature | Contract |
|---|---|---|
| `_init` | `(quantity_label: String = "") -> void` | Initializes `label`, `total = 0.0`, `steps = []` |
| `base` | `(step_label: String, value: float) -> Breakdown` | Sets `total = value`, appends `op = "="`, returns `self`. Call once at chain start (subsequent calls overwrite `total` without clearing `steps`). |
| `add` | `(step_label: String, value: float) -> Breakdown` | Adds `value` to `total`, appends `op = "+"`, returns `self` |
| `mul` | `(step_label: String, factor: float) -> Breakdown` | Multiplies `total` by `factor`, appends `op = "x"`, returns `self` |
| `add_pct` | `(step_label: String, pct: float) -> Breakdown` | No-op if `is_zero_approx(pct)`; else multiplies by `1.0 + pct / 100.0` with `op = "x"` (target OQ-2 Option A: keep raw `label`, store `"pct": float`, and format `%+.2f%%` in `lines()` when `0.005 <= |pct| < 0.05`; ultra-tiny `1e-5 <= |pct| < 0.005` still prints `(+0.00%)`/`(-0.00%)` in plain text) |
| `clamp_to` | `(lo: float, hi: float, step_label: String = "clamp") -> Breakdown` | Target early-return guard **before** `clampf`: if `is_nan(total)` or `not (lo < INF and hi > -INF and lo <= hi)`, leave `total` unchanged with `0` steps appended (rejects `NAN`, `lo > hi`, `[+INF, +INF]`, `[-INF, -INF]` while keeping valid `±INF` one-sided clamps); else clamp `total` to `[lo, hi]` and append `op = "clamp"` iff changed (target: fixed epsilon `1e-6`, structured `lo`/`hi`/`bound_kind`/`clamped_side`) |
| `lines` | `() -> PackedStringArray` | Renders optional header + `%-34s`-aligned plain-text step lines (Debug Terminal / logs / fallback; target: explicit `op == "+"` sign rule with `is_nan` guard) |
| `to_dict` | `() -> Dictionary` | Returns `{"label": label, "total": total, "steps": steps.duplicate(true)}` |
| `_fmt` *(private; target: public `fmt()` for plain-text only)* | `static func _fmt(v: float) -> String` | Formats ungrouped plain-text numbers for `lines()` / Debug Terminal / logs (target: public `fmt()` with fixed-epsilon `1e-6` + symmetric zero normalization). Live Game UI callers (`map_screen.gd:3535`, `game_window.gd:401`) and UI tooltips migrate to `HudReadouts` once `#37 Game UI` adds a general locale-aware decimal/percent formatter (`design/ux/hud.md`). |

---

## Formulas

System #2 defines **0** balance-tunable gameplay constants (`TuningValues = 0`). The formulas below document the exact mathematical and algorithmic primitives implemented in `src/core/random/rng_utils.gd` and `src/core/math/breakdown.gd` (alongside target bug-fix contracts where `1f0a5fda` exhibits edge defects) so downstream systems and QA can verify boundary behavior directly.

### A. 32-bit FNV-1a String Hash (`RngUtils.stable_hash`)

Source: `src/core/random/rng_utils.gd:78-82`.

```text
h_0 = 2166136261  (0x811C9DC5)
For k = 0 .. n - 1 where B = UTF8_bytes(s), n = len(B):
    h_{k+1} = ((h_k XOR B[k]) * 16777619) AND 0xFFFFFFFF
stable_hash(s) = h_n
```

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `s` | `String` | Any valid UTF-8 string (`len >= 0`) | Caller key | Domain/entity/seed key string (ASCII or multi-byte UTF-8; NFC-normalized by convention) |
| `B[k]` | `int` (byte) | `0`–`255` | `s.to_utf8_buffer()` | `k`-th UTF-8 byte of `s` |
| `h_0` | `int` (const) | `2166136261` (`0x811C9DC5`) | FNV-1a spec | 32-bit FNV offset basis |
| `P` | `int` (const) | `16777619` (`0x01000193`) | FNV-1a spec | 32-bit FNV prime (odd) |
| `M` | `int` (const) | `4294967295` (`0xFFFFFFFF`) | Bitmask | 32-bit unsigned truncation mask |

**Output Range:** `int` in `[0, 4294967295]` (`0` to `2^32 - 1`).

**Mathematical Properties & Warnings:**
- **Zero low-bit avalanche under `% 2^k`:** Because `P = 16777619` is odd, `((h_k XOR B[k]) * P) mod 2 == (h_k + B[k]) mod 2`. Thus bit 0 of `stable_hash(s)` is merely the XOR parity of bit 0 across the bytes of `s` (never mixed by higher bits), biasing direct `stable_hash(s) % 2` / `% 4` selections (relevant to `slot_pick` in `design/registry/entities.yaml:2175-2190`). Always seed a local `RandomNumberGenerator` with `stable_hash(s)` rather than taking `% N` directly.
- **Birthday bound:** 50% collision probability occurs around `sqrt(2 * ln(2) * 2^32) ≈ 77,163` keys; for wider spaces, compose two hashes `(hi << 32) | lo` (`quest_generator.gd:40-43`).

**Boundary Examples** (pinned in `tests/unit/random/rng_utils_stable_hash_test.gd:8-21`):
- Empty string `""` (`n = 0`): `2166136261` (`0x811C9DC5`).
- Single byte `"a"` (`B = [97]`): `((2166136261 XOR 97) * 16777619) & 0xFFFFFFFF = 3826002220` (`0xE40C292C`).
- Standard vector `"foobar"`: `3214735720` (`0xBF9CF968`).
- Multi-byte Vietnamese UTF-8 `"Tông môn"` (10 UTF-8 bytes, not 8 code points): `1665069007`.
- Game keys: `"variant:thien_kiep"` -> `1474574704`; `"2:Kim"` -> `3311430612`.
- Long input `"x".repeat(10000)`: `1991985157` (`0x76BB4805`, strictly in `[0, 4294967295]`).

---

### B. Weighted Sampling CDF (`RngUtils.weighted_index` & `RngUtils.weighted_pick`)

Source: `src/core/random/rng_utils.gd:19-39`.

```text
w'_i = max(float(w_i), 0.0)   for i = 0 .. n - 1
W    = sum_{i=0}^{n-1} w'_i

If n == 0 or W <= 0.0:
    return -1   (0 RNG draws; weighted_pick returns null)
Else:
    r_0     = rng.randf() * W
    r_{i+1} = r_i - w'_i
    return smallest i in [0, n - 1] such that r_{i+1} < 0.0
    fallback (if no r_{i+1} < 0.0):
        baseline (1f0a5fda):              n - 1
        target contract (OQ-3 Option A):  last i with w'_i > 0.0
                                          (with pre-maxf is_finite(float(w_i)) guard and is_finite(W) guard -> return -1, 0 draws)
```

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `weights` | `Array` of `float`/`int` | `n >= 0`; precondition: finite elements (unguarded at `1f0a5fda`) | Caller | Raw item weights; `weighted_pick` requires `Dictionary` elements with non-null numeric `item.get(key, 1.0)` |
| `w'_i` | `float` | `>= 0.0` (finite precondition) | `maxf(float(w_i), 0.0)` | Non-negative effective weight of index `i` |
| `W` | `float` | `>= 0.0` (finite precondition) | Sum of `w'_i` | Total effective weight |
| `u` | `float` | `[0.0, 1.0]` (inclusive in Godot) | `rng.randf()` | Uniform draw scaled by `W` |
| `r_i` | `float` | `<= W` | Running remainder | Remaining cumulative mass before subtracting `w'_i` |

**Output Range:** `int` in `{-1} U [0, n - 1]` (`weighted_pick`: `Variant` element of `items` or `null`).

**Boundary Examples & Observed `1f0a5fda` Degeneracies:**
- Empty array `[]` or all non-positive `[0.0, -3.5]`: `W = 0.0 <= 0.0` -> returns `-1`, **0 draws consumed**.
- Standard `[50, 30, 20]` (`W = 100.0`):
  - `u = 0.0` -> `r_0 = 0.0`; `i = 0`: `r_1 = -50.0 < 0.0` -> returns `0`.
  - `u = 0.5` -> `r_0 = 50.0`; `i = 0`: `r_1 = 0.0` (not `< 0`); `i = 1`: `r_2 = -30.0 < 0.0` -> returns `1`.
  - `u = 0.999` -> `r_0 = 99.9`; `i = 0`: `49.9`; `i = 1`: `19.9`; `i = 2`: `-0.1 < 0.0` -> returns `2`.
- Mixed negative and missing weight in `weighted_pick` (`[{"id": "a", "weight": -5}, {"id": "b"}]`): effective weights `[0.0, 1.0]`, `W = 1.0` -> picks `"b"`.
- **Trailing zero-weight bug (triggers even at `u < 1.0`):** For `[0.1, 0.2, 0.3, 0.0]` in IEEE-754 float64, `W = 0.6000000000000001`. At `u = 1.0 - 2^-53 < 1.0`, `r_0 = 0.6`, and `0.6 - 0.1 - 0.2 - 0.3 = 0.0` (not `< 0.0`), and at `u = 1.0`, `r_4 = +1.11e-16`. Current fallback returns `n - 1 = 3` (the 0-weight entry); target contract returns `2` (last positive-weight index).
- **Overflow / `INF` / `NAN` behavior (`1f0a5fda` vs. target):**
  - `[1e308, 1e308]` overflows `W = +INF`: `u = 0` yields `0 * INF = NAN`, `u > 0` yields `INF - 1e308 = INF`, so neither satisfies `< 0.0` and `1f0a5fda` picks index `1` (`n - 1`) **100% of the time**. Similarly `[INF, 10.0]` picks `10.0` (`1`).
  - On Godot 4.7.1, `maxf(NAN, 0.0) == 0.0` (not `NAN`). Consequently, at `1f0a5fda`, `weighted_index` silently zeroes `NAN` weights: `[NAN, 1.0]` yields `W = 1.0` (returning `1` with 1 draw), `[NAN]` yields `W = 0.0` (returning `-1` with 0 draws), and `[NAN, 1000.0, 0.0]` yields `W = 1000.0` (returning `1`).
  - **Mandatory validation order (target contract):** `is_finite(float(w_i))` **must** run *before* `maxf(float(w_i), 0.0)` (otherwise `maxf` silently swallows `NAN` to `0.0`), and `is_finite(W)` must be checked before drawing — returning `-1` with **0 RNG draws** on any non-finite element or overflowed sum.

---

### C. Clamped Normal Draw & Clamped Bernoulli (`RngUtils.normal_clamped`, `RngUtils.chance`)

Source: `src/core/random/rng_utils.gd:50-51, 60-61`.

```text
normal_clamped(rng, mean, sd, lo, hi) = clampf(rng.randfn(mean, sd), lo, hi)
    For finite lo <= hi: clampf(X, lo, hi) = min(max(X, lo), hi),  where X ~ N(mean, sd^2)
    (Note: when lo > hi on Godot 4.7.1, clampf(X, lo, hi) evaluates `X < lo ? lo : (X > hi ? hi : X)`,
     returning `lo` when X < lo and `hi` when X >= lo — NOT min(max(X, lo), hi) == hi.)

chance(rng, p):
    baseline (1f0a5fda):
        rng.randf() < clampf(p, 0.0, 1.0)                 (always consumes 1 draw; fails at p >= 1 if u == 1.0)
    mandatory target contract (effects.md:253):
        false                         if is_nan(p) or p <= 0.0   (0 draws)
        true                          if p >= 1.0                (0 draws)
        (rng.randf() < p)             if 0.0 < p < 1.0           (1 draw)
```

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `mean` | `float` | Finite `(-INF, +INF)` | Caller | Mean of Gaussian distribution |
| `sd` | `float` | `>= 0.0` finite (unguarded at `1f0a5fda`) | Caller | Standard deviation of Gaussian distribution |
| `lo`, `hi` | `float` | Finite `lo <= hi` (unguarded at `1f0a5fda`) | Caller | Inclusive lower and upper clamp bounds |
| `p` | `float` | `(-INF, +INF)` or `NAN`, clamped to `[0.0, 1.0]` | Caller | Requested success probability for `chance` |

**Output Range:** `normal_clamped` returns `float` in `[lo, hi]` (for finite `lo <= hi`); `chance` returns `bool`.

**Boundary Examples:**
- `normal_clamped` with `mean = 50.0, sd = 15.0, lo = 1.0, hi = 100.0`: raw `-12.4 -> 1.0`; `50.0 -> 50.0`; `134.2 -> 100.0`.
- Zero-variance `normal_clamped(rng, 120.0, 0.0, 1.0, 100.0)`: returns `100.0` (note: Godot's Box-Muller `randfn` still consumes PRNG draws at `sd = 0.0`).
- Collapsed interval `normal_clamped(rng, 50.0, 10.0, 25.0, 25.0)`: always returns `25.0`.
- `chance(rng, p)`:
  - `p = -0.25`, `0.0`, or `NAN`: returns `false` (target: 0 draws; `1f0a5fda`: 1 draw).
  - `p = 0.35`: `u = 0.349 -> true`; `u = 0.35 -> false` (strict `<`).
  - `p = 1.0` or `1.5`: target returns `true` with 0 draws; `1f0a5fda` draws `u in [0.0, 1.0]` inclusive and returns `false` on exact `u = 1.0`.

---

### D. `Breakdown` Sequential Value Accumulation (`base`, `add`, `mul`)

Source: `src/core/math/breakdown.gd:19-46`.

Let `T_k` be `Breakdown.total` after step `k`, starting at `T_0 = 0.0`.

```text
base(label, v):     T_{k+1} = v              (records op="=", value=v, after=T_{k+1})
add(label, delta):  T_{k+1} = T_k + delta    (records op="+", value=delta, after=T_{k+1})
mul(label, f):      T_{k+1} = T_k * f        (records op="x", value=f, after=T_{k+1})
```

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `T_k` | `float` | `(-INF, +INF)` | `Breakdown.total` | Running total after `k` recorded operations (`T_0 = 0.0`) |
| `v` | `float` | `(-INF, +INF)` | Caller (`base`) | Starting base quantity (overwrites `T_k`; does not clear prior `steps`) |
| `delta` | `float` | `(-INF, +INF)` | Caller (`add`) | Signed flat additive offset |
| `f` | `float` | `(-INF, +INF)` | Caller (`mul`) | Multiplicative factor |

**Output Range:** `float` in `(-INF, +INF)` (unbounded until caller invokes `clamp_to`).

**Boundary Examples:**
- Cultivation rate chain (`breakdown.gd:8-12`): `T_0 = 0.0` -> `base("Realm base", 10.0)` gives `T_1 = 10.0` -> `mul("Linh căn curve", 0.6)` gives `T_2 = 6.0` -> `add_pct("Đạo Đồ", 12.0)` gives `T_3 = 6.72`.
- Order sensitivity: `base(10.0) -> add(5.0) -> mul(2.0) = 30.0`, whereas `base(10.0) -> mul(2.0) -> add(5.0) = 25.0`.
- Zero base and zero multiplier: `base(0.0) -> mul(5.0) = 0.0`; `add(3.0) = 3.0`; `mul(0.0) = 0.0`.
- Negative additive offset: `base(10.0) -> add(-15.0) = -5.0` (rendered with `"-15"` and no double `"+-"`).
- Adding without calling `base` first: `T_0 = 0.0`, `add("Flat", 4.0)` yields `T_1 = 4.0`.

---

### E. `Breakdown` Percentage Conversion & Compounding (`add_pct`)

Source: `src/core/math/breakdown.gd:50-53`.

```text
baseline (1f0a5fda):
    If is_zero_approx(pct):
        T_{k+1} = T_k   (no-op; no step appended)
    Else:
        factor  = 1.0 + pct / 100.0
        T_{k+1} = T_k * factor
        (delegates to mul("%s (%+.1f%%)" % [step_label, pct], factor))
        (Note: is_zero_approx(NAN) is false, so pct = NAN propagates NAN and appends "(+nan%)".)

target contract (OQ-2 Option A):
    Same elision & factor math; records {label: step_label, op: "x", value: factor, after: T_{k+1}, pct: pct}
    with unpolluted step_label; plain-text lines() appends "(%+.2f%%)" for 0.005 <= |pct| < 0.05
    (else "(%+.1f%%)" for |pct| >= 0.05; ultra-tiny 1e-5 <= |pct| < 0.005 still prints "(+0.00%)"/"(-0.00%)").
```

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `pct` | `float` | `(-INF, +INF)` | Caller | Percentage change (e.g., `+12.0` for +12%, `-25.0` for -25%) |
| `factor` | `float` | `(-INF, +INF)` | `1.0 + pct / 100.0` | Equivalent multiplier passed to `mul()` |
| `CMP_EPSILON` | `float` (const) | `1e-5` (Godot `is_zero_approx`) | Godot runtime | Absolute tolerance below which `pct` is elided |

**Output Range:** `float` in `(-INF, +INF)`; `steps.size()` increases by `0` (when `|pct| < 1e-5`) or `1`.

**Boundary Examples:**
- Zero elision: `pct = 0.0` or `pct = 1e-7` -> `is_zero_approx(pct)` is `true` -> `T` unchanged, **0 steps appended**.
- Sub-0.05% display mismatch (`1f0a5fda` vs. target): `pct = 0.04` is NOT elided (`0.04 >= 1e-5`), multiplies `T` by `1.0004`, yet at `1f0a5fda` formats the label as `"Bonus (+0.0%)"`. Under the target contract, `to_dict().steps` stores exact raw `"pct": 0.04` (formatted by `#37`'s planned general locale-aware `HudReadouts` formatter in Game UI) and `lines()` formats `"%+.2f%%"` for `0.005 <= absf(pct) < 0.05` (`"Bonus (+0.04%)"`), while ultra-tiny non-elided values `1e-5 <= |pct| < 0.005` still print `"(+0.00%)"` / `"(-0.00%)"` in plain text.
- `NAN` input (`1f0a5fda`): `is_zero_approx(NAN)` evaluates `false`, so `add_pct("Bad", NAN)` is not elided; it sets `total = NAN` and appends `"Bad (+nan%)"`.
- Positive percentage: `T = 100.0`, `pct = 25.0` -> `factor = 1.25`, `T' = 125.0`, label `"Bonus (+25.0%)"`.
- Exact cancellation: `T = 100.0`, `pct = -100.0` -> `factor = 0.0`, `T' = 0.0`.
- Sign inversion (unclamped): `T = 100.0`, `pct = -150.0` -> `factor = -0.5`, `T' = -50.0` (caller must apply `clamp_to` if negatives are illegal).
- Multiplicative compounding vs. additive sum: `T = 100.0` with `add_pct("A", 20.0)` then `add_pct("B", 20.0)` yields `144.0` (2 steps), whereas summing first `add_pct("A+B", 40.0)` yields `140.0` (1 step).

---

### F. `Breakdown` Clamping & No-Op Elision (`clamp_to`)

Source: `src/core/math/breakdown.gd:57-62`.

```text
baseline (1f0a5fda):
    T_before = T_k
    T_{k+1}  = clampf(T_before, floor_val, ceil_val)
        For non-NAN floor_val <= ceil_val: T_{k+1} = min(max(T_before, floor_val), ceil_val)
        (Note: when floor_val > ceil_val on Godot 4.7.1, clampf(x, lo, hi) evaluates
         `x < lo ? lo : (x > hi ? hi : x)`, returning `lo` for x < lo and `hi` for x >= lo.)
    Record step (op="clamp", value=T_{k+1}, after=T_{k+1}):
        IFF not is_equal_approx(T_before, T_{k+1})
            (relative tolerance max(1e-5, 1e-5 * |T_before|); emits bogus step on NAN)

target contract:
    T_before = T_k
    If is_nan(T_before) or not (floor_val < INF and ceil_val > -INF and floor_val <= ceil_val):
        T_{k+1} = T_before   (early-return no-op BEFORE clampf: total unchanged, 0 steps appended;
                              rejects NAN, inverted lo > hi, [+INF, +INF], and [-INF, -INF]
                              while preserving finite, one-sided ±INF, and [-INF, +INF] clamps)
    Else:
        T_{k+1} = clampf(T_before, floor_val, ceil_val)
        Record step (op="clamp", label=step_label, value=T_{k+1}, after=T_{k+1},
                     lo=floor_val, hi=ceil_val,
                     bound_kind in {"floor", "ceil", "range"},
                     clamped_side in {"floor", "ceil"})
            IFF absf(T_before - T_{k+1}) > 1e-6   (fixed absolute epsilon)
```

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `T_before` | `float` | Finite `(-INF, +INF)` (unguarded for `NAN` at `1f0a5fda`) | `Breakdown.total` | Running total before clamping |
| `floor_val` (`lo`) | `float` | `[-INF, +INF)` with `floor_val <= ceil_val` (non-`NAN`) | Caller | Inclusive lower bound (`-INF` for ceiling-only clamps; `[+INF, +INF]` rejected) |
| `ceil_val` (`hi`) | `float` | `(-INF, +INF]` with `floor_val <= ceil_val` (non-`NAN`) | Caller | Inclusive upper bound (`+INF` for floor-only clamps; `[-INF, -INF]` rejected) |
| `step_label` | `String` | Default `"clamp"` | Caller | Prefix shown before `[lo..hi]` in baseline `lines()`; custom non-default label overrides generic `"Minimum"`/`"Maximum"` in target UI |

**Output Range:** `T_{k+1}` in `[floor_val, ceil_val]` when valid (`lo < INF and hi > -INF and lo <= hi` and `not is_nan(T_before)`), else unchanged `T_before` under target contract; `steps.size()` increases by `0` or `1`.

**Boundary Examples & Observed `1f0a5fda` Defects:**
- Below floor / above ceiling (`[1.0, 100.0]`): `-5.0 -> 1.0` (1 step, target `bound_kind = "range"`, `clamped_side = "floor"`); `140.5 -> 100.0` (1 step, target `bound_kind = "range"`, `clamped_side = "ceil"`).
- Exact boundaries / interior (`[1.0, 100.0]`): `1.0`, `50.0`, `100.0` -> **0 steps appended**.
- **High-magnitude silent elision bug (`1f0a5fda`, Pillar 2 defect):** `T_before = 1,000,005.0`, `ceil_val = 1,000,000.0`: `diff = 5.0 < tol = 10.00005` -> `is_equal_approx` returns `true` -> `total` drops by 5 points with **0 clamp step recorded**. Target contract records the clamp step because `5.0 > 1e-6`.
- **`NAN`, inverted, and degenerate infinite bounds (`1f0a5fda` vs. target):** At `1f0a5fda`, `T_before = NAN` appends a bogus `"clamp [1..100]"` step with `value = NAN, after = NAN`, and inverted `clamp_to(10.0, 1.0)` mutates `total` via `clampf`. Under the target contract, `is_nan(T_before)`, `NAN` bounds, inverted `clamp_to(10.0, 1.0)`, and degenerate `clamp_to(INF, INF)` / `clamp_to(-INF, -INF)` all early-return **before** `clampf` with `total` unchanged and `0` steps appended (preserving `total == steps[-1].after`).
- **One-sided infinity bounds:** Floor-only (`lo = 0.0, hi = INF` in `cultivation_rules.gd:49`; `lo = 1.0, hi = INF` in `character_rules.gd:35, 74`) currently appends `"clamp [0..inf]"` / `"clamp [1..inf]"`; ceiling-only (`lo = -INF, hi = 100.0`) symmetrically appends `"clamp [-inf..100]"`. Target contract (OQ-2 Option A) tags `bound_kind = "floor"` / `"ceil"` and `clamped_side = "floor"` / `"ceil"` and renders localized minimum/maximum labels via `#37`'s planned general locale-aware `HudReadouts` formatter.

---

### G. `Breakdown` Plain-Text Number Formatting (`_fmt` / `lines()`)

Source: `src/core/math/breakdown.gd:66-80, 88-93`.

> **Scope boundary (`design/ux/hud.md`):** `Breakdown.fmt()` and `Breakdown.lines()` are strictly for **plain-text** output (Debug Terminal `explain <stat>`, logs, plain-text fallback). Live Game UI readouts and structured Breakdown tooltips must format all numbers through Game UI's shared locale-aware formatter once `#37 Game UI` adds a general decimal/percent formatter to `HudReadouts` (honoring `en` `1,240` / `1.5` and `vi` `1.240` / `1,5`).

```text
baseline (1f0a5fda):
_fmt(v) =
    "%.0f" % v              if absf(v) >= 1000.0
    "%d" % int(roundf(v))   else if is_equal_approx(v, roundf(v))
    "%.2f" % v              otherwise

target contract (public plain-text Breakdown.fmt()):
    "nan" / "inf" / "-inf"  guarded explicitly (non-finite inputs)
    "%.0f" % v              if absf(v) >= 1000.0
    ri = int(roundf(v)); "0" if ri == 0 else "%d" % ri
                            else if absf(v - roundf(v)) <= 1e-6    (fixed epsilon; symmetric -0 -> "0")
    s = "%.2f" % v; "0.00" if s == "-0.00" else s
                            otherwise                              (symmetric: fmt(-0.001) == fmt(+0.001) == "0.00")

target lines() op == "+" sign rule:
    mag         = fmt(absf(s.value))
    sign_prefix = "" if is_nan(s.value) else ("+" if (s.value >= 0.0 or mag == "0" or mag == "0.00") else "-")
    emit "    %-34s %s%s  -> %s" % [s.label, sign_prefix, mag, fmt(s.after)]
```

Column padding in `lines()`: left-aligned `%-34s` with 4 leading spaces (`"    %-34s ..."`).

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `v` | `float` | `(-INF, +INF)` or `NAN` | `Breakdown.total`, `step.value`, `step.after`, `lo`, `hi` (plain-text `lines()` / Debug Terminal / logs; live UI callers `map_screen.gd:3535`, `game_window.gd:401` migrate to `HudReadouts` once `#37` adds a general decimal/percent formatter) | Numeric value to format for plain-text display |
| `T_int` | `float` (const) | `1000.0` | `breakdown.gd:89` | Magnitude threshold above which decimals are dropped (`%.0f`) |
| `eps_rel` | `float` (baseline) | `max(1e-5, 1e-5 * |v|)` | Godot `is_equal_approx` | Relative tolerance in `1f0a5fda` (causes `>= 500` precision loss) |
| `eps_abs` | `float` (target) | `1e-6` | Target contract | Fixed absolute integer-detection tolerance |
| `col_w` | `int` (const) | `34` | `breakdown.gd:73-79` | Minimum label column width in `lines()` (monospaced characters) |

**Output Range:** Non-empty `String` representation of `v` (for `lines()`: `PackedStringArray` of length `steps.size() + (1 if label != "" else 0)`).

**Boundary Examples & Observed `1f0a5fda` Defects:**
- Normal values: `1000.0 -> "1000"`; `1234.56 -> "1235"`; `-1000.4 -> "-1000"`; `999.0 -> "999"`; `6.72 -> "6.72"`; `0.0 -> "0"`.
- **`[999.995, 1000.0)` threshold jump (target fixed-epsilon `1e-6` quirk):** Under the target fixed-epsilon contract, `999.996` stays below `T_int = 1000.0`, fails `absf(v - roundf(v)) <= 1e-6`, and formats via `%.2f` as `"1000.00"`, whereas `1000.0` hits `absf(v) >= 1000.0` and formats as `"1000"`. (At baseline `1f0a5fda`, relative `is_equal_approx` swallows `[999.9901, 1000.0)` into `"1000"`, so `_fmt(999.996) == "1000"`.) Acceptable for plain-text terminal output; noted as a known target boundary quirk.
- **Relative-epsilon `.01` drop bug (`1f0a5fda`):** At `|v| >= 500.0`, `1e-5 * |v| >= 0.005`, so `500.004 -> "500"` (`diff = 0.004 < tol = 0.00500004`) and `999.009 -> "999"` (`diff = 0.009 < tol = 0.00999009`), while `999.99` misses `"1000"` by `1e-7` (`diff = 0.01 > tol = 0.0099999`) and `999.9901 -> "1000"`. Fixed-epsilon target preserves two decimals cleanly (`500.004 -> "500.00"`, `999.009 -> "999.01"`).
- **Symmetric zero normalization & `lines()` `op == "+"` sign rule (`1f0a5fda` vs. target):**
  - At `1f0a5fda`, `-0.001` formats as `"-0.00"`, while `add("Tiny", -1e-6)` hits `is_equal_approx(-1e-6, 0.0)` -> `"0"` and `lines()` omits `"+"` because `s.value < 0.0`, printing signless `"    Tiny                               0  -> ..."`.
  - Under the target contract, `fmt()` is strictly symmetric around zero: `fmt(-1e-6) == fmt(+1e-6) == "0"` and `fmt(-0.001) == fmt(+0.001) == "0.00"`; and `lines()` always emits an explicit `+` or `-` operator sign (`add("Tiny", -1e-6) -> "+0"`, `add("Tiny", -0.001) -> "+0.00"`, `add("Neg", -15.0) -> "-15"`, `add("TinyNeg", -0.006) -> "-0.01"`), eliminating both `"-0.00"` and signless `"0"` / `"0.00"`.
- **Non-finite values (`1f0a5fda`):** `INF` hits `absf(INF) >= 1000.0` -> `"inf"`; `-INF -> "-inf"`; `NAN` falls through to `"nan"`. Target guards them explicitly up front.
- **Column overflow:** Labels longer than 34 chars (e.g., `character_rules.gd:48`, `cultivation_rules.gd:40`) or containing wide CJK characters push values past column 38 in `lines()`.

---

### H. Uniform Pick, Float Range, and Fisher-Yates Shuffle (`pick`, `range_f`, `shuffled`)

Source: `src/core/random/rng_utils.gd:43-46, 55-56, 65-72`.

```text
pick(rng, items):
    If len(items) == 0:  return null                                      (0 draws)
    Else:                return items[rng.randi_range(0, len(items) - 1)] (1 draw)

range_f(rng, bounds):
    return rng.randf_range(float(bounds[0]), float(bounds[1]))            (1 draw)

shuffled(rng, items):
    out = items.duplicate()                                               (shallow copy; items unchanged)
    For i = len(out) - 1 down to 1:
        j = rng.randi_range(0, i)                                         (max(0, len(items) - 1) draws total)
        swap(out[i], out[j])
    return out
```

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `items` | `Array` | `len >= 0` | Caller | Source array for `pick` or `shuffled` |
| `bounds` | `Array` | Precondition: `len >= 2`, finite `bounds[0] <= bounds[1]`, finite `bounds[1] - bounds[0]` (unguarded at `1f0a5fda`) | Caller | Two-element `[lo, hi]` interval for `range_f` |
| `i`, `j` | `int` | `i in [1, n - 1]`, `j in [0, i]` | Fisher-Yates loop | Swap indices for downward Fisher-Yates shuffle |

**Output Range:**
- `pick`: `null` (when empty) or one element of `items`.
- `range_f`: `float` in `[bounds[0], bounds[1]]` (when `bounds[0] <= bounds[1]` and `hi - lo` is finite).
- `shuffled`: New `Array` containing a permutation of `items` (equal size and multiset of elements).

**Boundary Examples & Precondition Hazards:**
- `pick(rng, [])` -> `null` (0 draws); `pick(rng, ["only"])` -> `"only"` (1 `randi_range(0, 0)` call — note that Godot's `RandomNumberGenerator.randi_range(0, 0)` takes 0 underlying PCG state steps when `from == to`, so `rng.state` is unchanged).
- `range_f(rng, [3.5, 3.5])` -> `3.5` (1 draw); `range_f(rng, [-10.0, -2.0])` -> value in `[-10.0, -2.0]`.
- `range_f` unguarded hazards (`1f0a5fda`): `bounds = []` or `[1.0]` crashes with out-of-bounds index; `bounds = [10.0, 2.0]` performs an **inverted linear interpolation** (`from + randf() * (to - from)`, not an internal swap — values lie in `[2.0, 10.0]` in reverse order as `randf()` increases, without warning); `bounds = [-1e308, 1e308]` overflows span `hi - lo = +INF` (producing `INF` or `NAN`).
- `shuffled(rng, [])` -> `[]` (0 draws); `shuffled(rng, [42])` -> `[42]` (0 draws, distinct copy); `shuffled(rng, [1, 2, 3, 4, 5])` -> consumes exactly `4` `randi_range` draws (`0..4`, `0..3`, `0..2`, `0..1`) without mutating input.

---

## Edge Cases

### Handled in Code

- **Empty or non-positive weight lists (`weighted_index`, `weighted_pick`):** Negative weights clamp to `0.0` via `maxf(float(w), 0.0)`. Empty arrays or total weight `<= 0.0` return `-1` / `null` with 0 draws (`src/core/random/rng_utils.gd:21-24, 37-39`). Missing `"weight"` keys in `weighted_pick` default to `1.0`.
- **Floating-point loop exit in `weighted_index`:** Returns `weights.size() - 1` instead of falling off the function (`src/core/random/rng_utils.gd:30`). *(See Gap #1 below for trailing zero-weight and overflow defects.)*
- **Empty array in `pick`:** Returns `null` with 0 draws (`src/core/random/rng_utils.gd:44-45`).
- **Out-of-range probability clamping in `chance`:** Clamps `p` to `[0.0, 1.0]` (`src/core/random/rng_utils.gd:51`). *(See Gap #2 below for `0`/`1`/`NAN` draws and inclusive `randf() == 1.0`.)*
- **Non-mutating & trivial `shuffled`:** Duplicates input before shuffling; 0- and 1-element arrays execute 0 loop iterations and 0 draws (`src/core/random/rng_utils.gd:66-72`).
- **UTF-8 and long keys in `stable_hash`:** Handles empty strings, multi-byte Vietnamese UTF-8 byte sequences, and long strings (`10,000` chars) strictly within `[0, 0xFFFFFFFF]` (`src/core/random/rng_utils.gd:79-82`; pinned in `tests/unit/random/rng_utils_stable_hash_test.gd:8-21`).
- **Zero-percent and no-op-clamp elision in `Breakdown`:** `add_pct` skips `is_zero_approx(pct)` (`breakdown.gd:51-52`); `clamp_to` skips `is_equal_approx(before, total)` (`breakdown.gd:60-61`). *(See Gap #7 below for `>= 10^5` relative-epsilon bug.)*
- **Blank label, negative signs, and unknown `op` in `Breakdown.lines`:** Omits header when `label == ""` (`breakdown.gd:68-69`); avoids `"+-"` on normal negative `add` values (`breakdown.gd:75`); includes fallback `_: -> %s` branch (`breakdown.gd:78-79`). *(See Gap #8 below for `-1e-6` signless `"0"`.)*
- **Deep copy in `Breakdown.to_dict`:** Copies `steps` via `steps.duplicate(true)` (`breakdown.gd:85`).
- **64-bit signed RNG state round-trip & restore order in `GameSession`:** `to_dict()` stores `rng.seed` and `rng.state` as signed decimal strings, and `load_dict()` restores `rng.seed` *before* `rng.state` via `.to_int()` (`src/gameplay/session/game_session.gd:3726, 3777-3778`; verified in `tests/integration/tribulation/tribulation_run_test.gd:129, 149`).
- **Keyed-seed fight zero-draw isolation:** Rated event/interaction fights, rating panels, Heavenly Tribulation waves, and practice fights derive keyed seeds via `stable_hash` and leave `session.rng.state` untouched (`event_resolver.gd:326-330`, `interaction_service.gd:827-828`, `tribulation_runner.gd:173`, `game_query.gd:1615`).

### Unhandled Gaps (Observed in Code at `1f0a5fda`)

1. **`weighted_index` trailing zero-weight, overflow/`INF`/`NAN`, & `weighted_pick` preconditions (`src/core/random/rng_utils.gd:19-39`):**
   - Trailing zero-weight fallback (`return weights.size() - 1`) returns a 0-weight index not only at `u = 1.0`, but also at `u < 1.0` when IEEE-754 float64 sum rounds above sequential subtraction (e.g., `[0.1, 0.2, 0.3, 0.0]` at `u = 1 - 2^-53` leaves `r = 0.0 >= 0.0`).
   - Finite overflow `[1e308, 1e308]` makes `W = +INF` (picking `n - 1` 100% of the time); `[INF, 10.0]` picks `10.0`. On Godot 4.7.1, `maxf(NAN, 0.0) == 0.0`, so `[NAN, 1.0]` silently treats `NAN` as `0.0` (`W = 1.0`, returning `1` with 1 draw), `[NAN]` returns `-1` with 0 draws, and `[NAN, 1000.0, 0.0]` returns `1`; target `is_finite(float(w))` validation must therefore run **before** `maxf()`.
   - `weighted_pick` errors on non-`Dictionary` elements (`Object`/`RefCounted`) and crashes on `{"weight": null}`.
   - *Duplicated weighted-pick cleanup:* Four gameplay sites re-implement weighted selection outside `RngUtils`: `src/gameplay/world/world_builder.gd:1121` (`_weighted_variant`), `src/gameplay/crafting/diagrams.gd:63-83` (`manual_pick`, `if r <= 0.0` leading 0-weight bug), `src/gameplay/character/npc_traits.gd:811-817` (`pick_choice`, `if run >= u` leading 0-weight bug when `u == 0.0`), and `src/gameplay/session/game_session.gd:1190-1196` (`_gather_herbs`, `if x <= 0.0` leading 0-weight bug when `x == 0.0`).
2. **`chance(rng, p)` draws on `0`/`1`/`NAN` and fails `p >= 1.0` when `randf() == 1.0` (`src/core/random/rng_utils.gd:50-51`):** Consumes a draw at `p <= 0.0`, `p >= 1.0`, and `NAN`; Godot's inclusive `randf()` (`[0.0, 1.0]`) makes `1.0 < 1.0` evaluate `false` at `p >= 1.0`; contradicts approved `design/gdd/effects.md:253` (*"A chance of 0 or 1 draws nothing"*). Zero callers at `1f0a5fda` = zero seed drift when fixed.
3. **Unguarded bounds & span overflow in `range_f` and `normal_clamped` (`src/core/random/rng_utils.gd:55-61`):** `range_f` crashes on `bounds.size() < 2`, performs inverted linear interpolation (`from + randf() * (to - from)`) without warning on `lo > hi`, and overflows `hi - lo` on `[-1e308, 1e308]`. `normal_clamped` does not check `lo > hi` or `sd < 0.0` (on Godot 4.7.1, `clampf(x, lo, hi)` with `lo > hi` evaluates `x < lo ? lo : (x > hi ? hi : x)`, returning `lo` when `x < lo` and `hi` when `x >= lo`, diverging from `min(max(x, lo), hi)`). Note also that `randfn` Box-Muller still consumes PRNG draws when `sd = 0.0`.
4. **`ScriptedRng` & Godot 4 non-virtual C++ bind incompatibility (`src/core/random/rng_utils.gd:19, 34, 43, 50, 55, 60, 65`):** Every `RngUtils` helper types `rng: RandomNumberGenerator`. In Godot 4, `RandomNumberGenerator` methods are non-virtual C++ binds (`CALL_NATIVE_METHOD_BIND`, and overriding them in a subclass also triggers Godot 4's compile-time `native_method_override` GDScript warning/error), so neither `tests/framework/scripted_rng.gd` (a `RefCounted` double implementing only `randf`/`randfn`, missing `randi`/`randi_range`/`randf_range`) nor a `RandomNumberGenerator` subclass can intercept calls behind a typed `rng: RandomNumberGenerator` parameter. Deterministic boundary tests (e.g., `AC-SC-03`, `AC-SC-05`) require either a pure internal unit helper (`_weighted_index_from_unit(u, weights)`) or an untyped `rng: Variant` seam (matching `LinhCan` / `WorldBuilder._weighted_variant`).
5. **Direct unit test coverage gap (`tests/unit/random/`, `tests/unit/math/`):** Only `RngUtils.stable_hash` has direct unit tests (3 cases in `rng_utils_stable_hash_test.gd`). Seven of eight `RngUtils` methods and all of `Breakdown` have zero direct unit tests.
6. **Unused APIs, private UI reach-through, & missing `HudReadouts` decimal formatter (`RngUtils.chance`, `Breakdown.to_dict`, `Breakdown._fmt`, `HudReadouts`):** `chance` and `to_dict` have 0 callers; meanwhile `src/ui/greybox/map_screen.gd:3535` and `src/ui/windows/game_window.gd:401` call private ungrouped `Breakdown._fmt` directly. At `1f0a5fda`, `src/ui/hud/hud_readouts.gd:1-86` (`HudReadouts`) exposes only `separators()`, integer-floor `stones_text()`, delta-only `change_text()`, and `short_number()` (and `GameWindow.num()` at `game_window.gd:389-390` truncates `|v| >= 10.0` via `stones_text()` and hardcodes `.` decimals for `< 10.0`) — no general locale-aware decimal/percent formatter exists yet. Game UI (`#37`) must first add that formatter to `HudReadouts` (`design/ux/hud.md`) before `map_screen.gd:3535`, `game_window.gd:401`, and Breakdown tooltips migrate (avoiding float truncation via `stones_text()`).
7. **`Breakdown.clamp_to` high-magnitude silent elision, `NAN` bogus clamp, & raw `"inf"`/`"-inf"` (`src/core/math/breakdown.gd:57-62`):** Relative `is_equal_approx` silently elides real clamps at magnitudes `>= 10^5` (breaking Pillar 2 at high realms), emits a bogus clamp step on `NAN`, does not early-return before `clampf` on `is_nan(before)` or invalid bounds (`lo < INF and hi > -INF and lo <= hi` — rejecting `NAN`, `lo > hi`, `[+INF, +INF]`, and `[-INF, -INF]` while keeping valid one-sided `lo = -INF` / `hi = +INF` clamps), and formats one-sided bounds as `"clamp [0..inf]"` / `"clamp [1..inf]"` / `"clamp [-inf..hi]"`.
8. **`Breakdown._fmt` precision loss, `lines()` sign/padding defects, double `base()`, & pre-baked `to_dict()` steps (`src/core/math/breakdown.gd:29-32, 50-53, 66-93`):**
   - Relative `is_equal_approx(v, roundf(v))` in `_fmt` drops `0.01` at `|v| >= 500` (`500.004 -> "500"`, `999.009 -> "999"`); `-0.001` prints `"-0.00"` (asymmetric with `+0.001 -> "0.00"`); `add("Tiny", -1e-6)` prints signless `"0"` in `lines()`; `add_pct(0.04)` prints `"(+0.0%)"`; under the target fixed-epsilon (`1e-6`) contract, `[999.995, 1000.0)` jumps from `"1000.00"` to `"1000"` (at baseline `1f0a5fda`, `_fmt(999.996) == "1000"`).
   - Calling `base()` after prior steps resets `total` without clearing `steps`; no `from_dict()` exists.
   - `lines()` uses monospaced `%-34s` padding that overflows on live >34-char / CJK labels and misaligns in proportional-font UI tooltips.
   - `to_dict().steps` pre-bakes `"clamp [1..inf]"` and `"(+12.0%)"` into `step.label` and discards raw `lo`/`hi`/`bound_kind`/`clamped_side`/`pct`, so OQ-2 Option A requires extending step metadata, routing UI numbers through `#37`'s planned general locale-aware `HudReadouts` formatter (`design/ux/hud.md`), amending `ADR-0005`/`ADR-0006`, adding hover/turn caching on `game_query.gd:249`'s per-frame Callable tip path (`game_query.gd:874` already pre-builds static tips per refresh), and updating non-tooltip `lines` consumers (`character_window.gd:1236-1242, 1940-1941`).
9. **Godot 4.7 `Array.duplicate(true)` direct test gap (`src/core/math/breakdown.gd:85`):** `docs/architecture/architecture.md:24, 79, 289, 309` flagged `.duplicate(true)` against Godot 4.5+'s `Resource.duplicate_deep()` (which applies to `Resource`, not `Array`/`Dictionary`); `docs/architecture/adr-0006-game-session-facade.md:36` moved the nested `Array`/`Dictionary.duplicate(true)` check to `tests/unit/session/session_reads_test.gd` (passing on 4.7.1), but `Breakdown.to_dict()` still lacks a direct unit test (`AC-SC-11b`).
10. **Missing automated CI lint for `ADR-0002` Decisions 2 & 4 (`AC-SC-15a`):** Manual scan confirms 0 violations at `1f0a5fda`, but no automated CI test enforces the expanded ban list (`randi`, `randf`, `randfn`, `randi_range`, `randf_range`, `seed`, `rand_from_seed`, `.shuffle`, `.pick_random`, `.randomize`, `hash`, `.hash`) with comment/string stripping (`advisor.gd:582`).
11. **Keyed-stream `ADR-0002` mismatch, `game_seed` omissions, & FNV-1a `% N` low-bit bias:**
    - `ADR-0002` Decision 4 (`stable_hash(key) ^ game_seed`) contradicts shipped string-embedded `game_seed` convention (requires formal ADR amendment if OQ-4 Option A is confirmed).
    - **Per-life `game_seed` omissions (bugs):** `src/gameplay/events/event_resolver.gd:623` (`"diagram_manual:%s:%d"`), `src/gameplay/quests/quest_service.gd:2656` (`"quest_reward:%s:%d"`), and `src/gameplay/character/npc_traits.gd:810` (`pick_choice`, `"choice:%s:%s:%d"` — distinct from `npc_traits.gd`'s seed-bearing trait-roll functions at lines `348–594`).
    - **Preview `game_seed` omissions (confirm intent):** `src/gameplay/events/event_resolver.gd:379` (`"odds:%s:%s"`, variance-reduced win-odds preview) and `src/gameplay/session/game_query.gd:1615` (`"practice:%s:%s:%d"`, practice fight preview).
    - **Direct-modulo FNV-1a low-bit bias:** **14 gameplay call sites across 8 files** (`event_conditions.gd:348`, `dialogue_voice.gd:229-230` via `posmod`, `families.gd:110, 124`, `game_session.gd:1204`, `cave_abode.gd:90`, `map_change.gd:30`, `provinces.gd:458, 470, 473`, `world_builder.gd:442, 997, 998, 1009`), plus 1 UI site `portrait_picker.gd:32` (**15 total**), take `stable_hash(...) % N` / `posmod` directly, exposing `slot_pick` (`entities.yaml:2175-2190`, `n = 2..4`) and other even-modulus draws to zero high-bit avalanche on bit 0.
12. **No shared `counted_chance` helper (`TR-sim-002`) or `Breakdown.dampened` op (`#40 Modifiers` Rule 6a):** Per-mille `counted_chance` meters are duplicated across `src/gameplay/combat/fight/effect_runner.gd:719-730` (`"meter"` action) and `src/gameplay/combat/fight/fight.gd:1278-1282` (`counted_crit` / `att.crit_meter`), and both clamp `p` at `0.0` via `maxf(0.0, p)` without an upper `1.0` clamp (`effect_runner.gd:724`, `fight.gd:1279`). `Breakdown` has no `dampened(step_label, d_pct)` helper yet for `design/gdd/modifiers.md` Rule 6a (`TR-modifiers-001`).
13. **Root `"seed": int` 53-bit JSON precision (`src/gameplay/session/game_session.gd:3726`):** Root `"seed"` is serialized as a JSON number at `1f0a5fda` (truncating 64-bit seeds `> 2^53`); Save/Load (`design/gdd/save-load.md` Rule 4 & `AC-SL-06b`) already specifies migrating `"seed"` to decimal `String` serialization alongside `"rng_seed"` and `"rng_state"`.

---

## Dependencies

### Upstream (This System Depends On)

**None.** Deterministic Simulation Core sits in the Foundation Layer (`design/gdd/systems-index.md:63, 183`) and relies solely on Godot 4.7 built-in types (`RefCounted`, `RandomNumberGenerator`, `PackedStringArray`).

### Downstream (Systems That Depend On System #2)

Cross-checked against `design/gdd/` files on disk, `design/gdd/systems-index.md`, and live `src/` callers at commit `1f0a5fda`:

#### 1. Listed as Depending on `Sim Core` in `systems-index.md` (6 Systems — All Have GDDs)

| # | System | Hard / Soft | How It Uses System #2 | GDD Status |
|---|---|---|---|---|
| #6 | Spiritual Roots (*Linh Căn*) | Hard | Seeded root/purity/variant rolls via `RngUtils` (`character_factory.gd`) | `design/gdd/linh-can.md` (In Review) |
| #7 | Character Stats | Hard | Derived-stat `Breakdown` trees (`character_rules.gd`, `stat_sheet.gd`), talent rolls (`character_factory.gd`) | `design/gdd/character-stats.md` (In Review) |
| #8 | Realms & Bottlenecks (*Cảnh Giới*) | Hard | Cultivation rate & lifespan `Breakdown` (`cultivation_rules.gd`), breakthrough rolls | `design/gdd/canh-gioi.md` (In Review) |
| #10 | Đạo Đồ (the skill tree) | Legacy / Soft | Static v5 map loads from `assets/data/dao_do_map.json` (`ADR-0004`); retired `dao_do_generator.gd` used `stable_hash`, while live `src/gameplay/dao_do/dao_do_tree.gd` has **0** `RngUtils`/`Breakdown`/`stable_hash` calls | `design/gdd/dao-do.md` (In Review) |
| #13 | Item Database & Generation | Hard | Weighted item/material/manual generation via `RngUtils` (`item_factory.gd`) | `design/gdd/item-database.md` (In Review) |
| #27 | World Generation & History | Hard | Per-life ordinary cultivator/secret/reserve rolls (`world_builder.gd`, `world_generator.gd`) | `design/gdd/world-generation.md` (Designed) |

#### 2. Declare Hard Dependency on `Sim Core` in Their Own GDD (Missing `Sim Core` in `systems-index.md` Column — Sync Follow-Up)

| # | System | GDD Reference | How It Uses System #2 | GDD Status |
|---|---|---|---|---|
| #5 | Save/Load | `design/gdd/save-load.md` (Upstream Dependencies, Data & State) | Exact 64-bit string `rng_seed`/`rng_state` persistence (`game_session.gd`), `rng.seed`-before-`rng.state` restore invariant (`TR-save-001`) | `design/gdd/save-load.md` (Reverse-Documented) |
| #9 | Cultivation Techniques (*Công Pháp*) | `design/gdd/cong-phap.md:840` | Seeded technique rolls and mastery calculations | `design/gdd/cong-phap.md` (In Review) |
| #21 | Combat | `design/gdd/combat.md:1390` | Derived/keyed `fight_seed` RNG (`fight.gd`), deterministic combat rolls, `combat_power.gd` `Breakdown` | `design/gdd/combat.md` (Approved) |
| #22 | Heavenly Tribulation (*Thiên Kiếp*) | `design/gdd/thien-kiep.md:345` | Keyed wave seeds (`tribulation_rules.gd`, `tribulation_runner.gd`) and save/load RNG continuity | `design/gdd/thien-kiep.md` (Approved) |
| #25 | Travel & Map | `design/gdd/travel-map.md:1141` | Seeded site/clue/secret rolls (`slot_pick` via `stable_hash`) | `design/gdd/travel-map.md` (Designed) |
| #31 | Quests | `design/gdd/quests.md:642` | 64-bit keyed offer streams (`quest_generator.gd:40-43`), stage reward RNG (`quest_service.gd`) | `design/gdd/quests.md` (Approved) |
| #36 | Debug Terminal | `design/gdd/debug-terminal.md` (Dependencies, CLI & `explain` commands) | `--seed` deterministic runs, `explain <stat>` via `Breakdown.lines()` (`terminal_views.gd`) | `design/gdd/debug-terminal.md` (Reverse-Documented) |
| #39 | The Way (*Đạo*) | `design/gdd/dao.md:686` | Planned seeded rolls and breakdowns (unbuilt) | `design/gdd/dao.md` (In Review; Not Built) |

#### 3. Additional Direct Code Callers & Core Contract Consumers in `src/`

| # | System | Code Caller(s) / Contract Link | GDD / Doc Status |
|---|---|---|---|
| #4 | Time & Turn Structure | `game_session.gd` (season loop & turn-bound session RNG stream) | `design/gdd/time-and-turn.md` (Reverse-Documented) |
| #11 | Progression Edges | `progression_edges.gd` (`RngUtils`, `Breakdown`) | `design/gdd/progression-edges.md` (Approved) |
| #12 | Codex & Karmic Carryover | `karmic_rules.gd` (`RngUtils`) | `design/gdd/codex-karmic-carryover.md` (Approved) |
| #15 | Alchemy (*Luyện Đan*) | `alchemy.gd`, `src/gameplay/items/pill_effects.gd` (`Breakdown.new`) | `design/gdd/alchemy.md` (Designed) |
| #16 | Artifact Refining (*Luyện Khí*) | `refinery.gd` (`Breakdown`) | `design/gdd/artifact-refining.md` (Approved) |
| #18 | Talismans (*Phù Lục*) | `talismans.gd` (`Breakdown`) | `design/gdd/talismans.md` (Approved) |
| #19 | Spirit Beasts (*Linh Thú*) | `beast_keeper.gd` (`Breakdown`) | `design/gdd/spirit-beasts.md` (Approved) |
| #20 | Market & Spirit Stone Economy | `market.gd` (fixed-world keyed par manuals via `stable_hash`) | `design/gdd/market.md` (Approved) |
| #23 | Event Engine | `event_conditions.gd`, `event_engine.gd`, `event_resolver.gd`, `event_template_source.gd` | `design/gdd/event-engine.md` (Designed) |
| #24 | NPC Build Generation | `build_generator.gd`, `cast_builds.gd` | `design/gdd/npc-builds.md` (Approved) |
| #26 | Sects & Missions | `sect_economy.gd`, `sect_politics.gd` | `design/gdd/sects.md` (Approved) |
| #28 | Living World Tick | `world_ticker.gd` | `design/gdd/living-world-tick.md` (Designed) |
| #29 | LLM Game Master | `narrator.gd` | Parked (2026-11-15) |
| #30 | NPC Interaction & Dialogue | `dialogue_voice.gd`, `interaction_service.gd` | `design/gdd/npc-interaction-dialogue.md` (Designed) |
| #33 | Balance Simulation Harness | Headless multi-seed batch harness (`TR-sim-001`, fixed seed lists `TR-sim-002`) | `design/gdd/balance-harness.md` (Approved) |
| #34 | Localization & Hán-Việt Glossary | Rules 11 & 13: `TextNorm.to_nfc()` before `RngUtils.stable_hash()`; `LocaleFormat` retires direct UI `Breakdown._fmt` calls (`map_screen.gd:3535`, `game_window.gd:401`) | `design/gdd/localization.md` (Designed) |
| #35 | Guidance Layer | `advisor.gd`, `game_query.gd` (`GameQuery.breakdown`, `practice_fight`) | `design/gdd/guidance-layer.md` (Approved) |
| #37 | Game UI | `portrait_picker.gd`, `map_screen.gd`, `game_window.gd`, `fight_screen.gd`, `tribulation_screen.gd`, `tooltip_layer.gd` | UX specs (`design/ux/`, not a GDD) |
| #40 | Modifier System | Core Pillar 2 contract (`TR-modifiers-001` Breakdown explainability; Rule 6a `dampened` op follow-up) | `design/gdd/modifiers.md` (Approved) |
| #41 | Effects System | Core determinism contract (`TR-sim-002` `counted_chance` per-mille meter in `effect_runner.gd:719-730`; Rule 7 zero-draw `0`/`1` chance rule) | `design/gdd/effects.md` (Approved) |
| #42 | NPC Traits | `npc_traits.gd` | `design/gdd/npc-traits.md` (Approved) |
| #44 | Power Rankings | `rating_service.gd` (`rank:...`, `rankp:...`, `ADR-0003` Decision 4) | `design/gdd/power-rankings.md` (Approved) |
| #46 | NPC Relationships | `families.gd` | `design/gdd/npc-relationships.md` (Approved) |
| #47 | Cave Abode (*Động Phủ*) | `cave_abode.gd` | `design/gdd/cave-abode.md` (Approved) |
| #48 | Provinces (*Tỉnh / Châu*) | `provinces.gd`, `land_qi.gd`, `map_change.gd` | `design/gdd/provinces.md` (Approved) |

> **Note on `#17 Formations` (`design/gdd/formations.md`):** `src/gameplay/crafting/diagrams.gd` calls **neither** `RngUtils` nor `Breakdown` at `1f0a5fda`; it uses a raw `RandomNumberGenerator` with a duplicated weighted-pick (`manual_pick` at `diagrams.gd:63-83`, containing an `r <= 0.0` zero-weight bug) and custom text-line arrays. Migrating `diagrams.gd` onto `RngUtils.weighted_index` is tracked in Follow-Up Work.

---

## Acceptance Criteria

Tags: `[Logic]` gdUnit4 unit tests in `tests/unit/random/` and `tests/unit/math/`; `[Integration]` gdUnit4 integration tests in `tests/integration/`; `[UI]` retained screenshots in `production/qa/evidence/`. All tests use explicit seeded `RandomNumberGenerator` instances and fixed seed lists (no unseeded randomness or wall-clock assertions).

Acceptance criteria are partitioned cleanly into **Baseline ACs** (verifiable against `1f0a5fda` code today) and **Target / Follow-Up ACs** (queued for Phase C Milestone 0 code fixes & ADR amendments under the 2026-11-29 ratified OQ-1–OQ-4 Option A decisions).

### Part 1 — Baseline Acceptance Criteria (Verifiable Against `1f0a5fda` Code Today)

- **AC-SC-01** `[Logic]` (Rule 2, Formula A) **GIVEN** the FNV-1a reference inputs `""`, `"a"`, `"foobar"`, `"variant:thien_kiep"`, `"2:Kim"`, `"Tông môn"`, and `"x".repeat(10000)`, **WHEN** `RngUtils.stable_hash()` is called on each, **THEN** it returns `2166136261`, `3826002220`, `3214735720`, `1474574704`, `3311430612`, `1665069007`, and `1991985157` (`0x76BB4805`) respectively. *(First 6 exact values + range check verified in `tests/unit/random/rng_utils_stable_hash_test.gd`; pin exact `"x".repeat(10000)` value `1991985157`.)*
- **AC-SC-02a** `[Logic]` (Rule 3, Formula B — `weighted_index`) **GIVEN** a seeded `RandomNumberGenerator`, **WHEN** `RngUtils.weighted_index(rng, weights)` is called with `[]`, `[0.0, 0.0]`, or `[-2.0, -1.0]`, **THEN** it returns `-1` and `rng.state` is unchanged; **WHEN** called with positive weights `[50.0, 30.0, 20.0]` across 50 draws from a fixed seed, **THEN** every returned index matches a reference `ref_rng.randf() * 100.0` CDF calculation and `rng.state == ref_rng.state`; **WHEN** called with mixed negative weights `[-5.0, 10.0, -1.0]` over 50 draws, **THEN** it returns `1` every time.
- **AC-SC-02b** `[Logic]` (Rule 3, Formula B — `weighted_pick`) **GIVEN** a seeded `RandomNumberGenerator`, **WHEN** `RngUtils.weighted_pick(rng, items)` is called with `[]` or `[{"id": "a", "weight": 0.0}]`, **THEN** it returns `null` and `rng.state` is unchanged; **WHEN** called with `[{"id": "explicit", "weight": 1.0}, {"id": "default"}]` over a fixed seed list of 200 seeds, **THEN** both items are selected with counts within `[75, 125]` (observably verifying the `1.0` default weight); **WHEN** called with `[{"id": "low", "prio": 1.0}, {"id": "high", "prio": 9.0}]` and `key = "prio"` over 200 fixed seeds, **THEN** `"high"` is selected strictly more often than `"low"` and matches `weighted_index(ref_rng, [1.0, 9.0])`.
- **AC-SC-04** `[Logic]` (Rule 4, Formula H — `pick`) **GIVEN** a seeded `RandomNumberGenerator`, **WHEN** `RngUtils.pick(rng, [])` is called, **THEN** it returns `null` and `rng.state` does not change; **WHEN** called on `["a", "b", "c", "d"]` over 20 draws, **THEN** every returned element matches `items[ref_rng.randi_range(0, 3)]` from an identically seeded `ref_rng` and `rng.state == ref_rng.state` after each draw.
- **AC-SC-06a** `[Logic]` (Rule 4, Formula H — `range_f`) **GIVEN** a seeded `RandomNumberGenerator`, **WHEN** `RngUtils.range_f(rng, bounds)` is called 100 times on `[-10.0, -2.0]`, `[0.0, 5.0]`, and `[3.5, 3.5]`, **THEN** every result lies in `[bounds[0], bounds[1]]`, equals `ref_rng.randf_range(bounds[0], bounds[1])` from an identically seeded `ref_rng`, and `rng.state == ref_rng.state`.
- **AC-SC-06b** `[Logic]` (Rule 4, Formula C — `normal_clamped`) **GIVEN** a seeded `RandomNumberGenerator`, **WHEN** `RngUtils.normal_clamped(rng, mean, sd, lo, hi)` is called 100 times for `(50.0, 15.0, 1.0, 100.0)`, `(200.0, 5.0, 1.0, 100.0)` (mean above `hi`), `(-50.0, 5.0, 1.0, 100.0)` (mean below `lo`), `(120.0, 0.0, 1.0, 100.0)` (`sd = 0.0`), and `(50.0, 10.0, 25.0, 25.0)` (collapsed interval), **THEN** every result lies in `[lo, hi]` (`100.0` for `sd = 0.0` with `mean = 120.0`, `25.0` for collapsed interval) and repeats identically from the same seed.
- **AC-SC-07** `[Logic]` (Rule 5, Formula H — `shuffled`) **GIVEN** `src = [1, 2, 3, 4, 5]` and a fixed seed `42`, **WHEN** `var out = RngUtils.shuffled(rng, src)` is called, **THEN** `src` remains `[1, 2, 3, 4, 5]`, `out` is a permutation of `src` that is **not equal** to `[1, 2, 3, 4, 5]` (preventing a no-op pass), `out` reproduces identically from seed `42`, `rng.state` matches an identically seeded `ref_rng` after `4` `randi_range(0, i)` calls (`i = 4..1`), and calling `shuffled` on `[]` or `[1]` returns an equal copy without changing `rng.state`.
- **AC-SC-08** `[Logic]` (Rules 8–9, Formula D) **GIVEN** a `Breakdown.new("Tu luyện / mùa")` chain `base("Realm base", 10.0).mul("Linh căn curve", 0.6).add("Flat", 2.0)`, **WHEN** evaluated, **THEN** `total` equals `8.0` and `steps` contains 3 ordered dictionaries with exact `{label, op, value, after}` fields (`= 10.0`, `x 0.6 -> 6.0`, `+ 2.0 -> 8.0`).
- **AC-SC-09** `[Logic]` (Rule 10, Formula E) **GIVEN** a `Breakdown` with `base("Base", 100.0)`, **WHEN** `add_pct("Zero", 0.0)` and `add_pct("Tiny", 1e-7)` are called, **THEN** neither appends a step and `total` remains `100.0`; **WHEN** `add_pct("A", 20.0)` and `add_pct("B", 20.0)` are called sequentially, **THEN** `steps` gains 2 `"x"` entries labeled `"A (+20.0%)"` and `"B (+20.0%)"` and `total` equals `144.0`.
- **AC-SC-10** `[Logic]` (Rule 11, Formula F — baseline bounds) **GIVEN** a `Breakdown` with `base("Base", 50.0)`, **WHEN** `clamp_to(1.0, 100.0)` is called (interior) or called on `base("Edge", 1.0)` (exact floor) or `base("Cap", 100.0)` (exact ceiling), **THEN** `total` is unchanged and no `"clamp"` step is appended; **WHEN** `clamp_to(1.0, 100.0)` is called on `base("Neg", -5.0)` or `base("High", 140.5)`, **THEN** `total` becomes `1.0` or `100.0` respectively and exactly one `"clamp"` step is appended.
- **AC-SC-11a** `[Logic]` (Rule 12, Formula G — `lines()` formatting) **GIVEN** a `Breakdown`, **WHEN** `label == ""`, **THEN** `lines()` omits the header line; **WHEN** formatting `1234.56`, `999.0`, `6.72`, and `-15.0` via `lines()`, **THEN** they render as `"1235"`, `"999"`, `"6.72"`, and `"-15"` (no double `"+-15"`).
- **AC-SC-11b** `[Logic]` (Rule 12, Edge Case #9 — `to_dict()` deep copy) **GIVEN** a `Breakdown` with at least one step, **WHEN** `var d = b.to_dict()` is obtained and `d.steps[0].label` is mutated to `"mutated"`, **THEN** `b.steps[0].label` remains unchanged (verifying `Array.duplicate(true)` deep-copy isolation on Godot 4.7).
- **AC-SC-12** `[Integration]` (Rule 6, `TR-sim-001`) **GIVEN** two `GameSession` instances initialized with `new_game(42, spec)` and executing the concrete fixed action sequence `[cultivate(1), cultivate(1), cultivate(1)]`, **WHEN** both runs complete, **THEN** their `to_dict()` snapshots (player stats, calendar, world records, `rng_seed`, `rng_state`) are identical; **AND** verifying world-build stream isolation (`game_session.gd:221`), when two independent `GameData` instances vary `gd.world_gen().people.world_cultivators = 0` (or `80`) vs `1200` (with `world_cultivators_min = 0` so `WorldBuilder` generates extra random cultivators beyond the authored cast in `world_history.json` and consumes different numbers of RNG draws during world generation, `world_builder.gd:661`) and both call `new_game(42, spec)`, `s1.db.count("people") != s2.db.count("people")` while the rolled player character (`linh_can` roots/purities/variants, `thien_phu` base stats, `perks`) and post-creation `rng.state` are identical across both runs.
- **AC-SC-13** `[Integration]` (Rule 6, `TR-save-001`, `ADR-0002` Decision 1) **GIVEN** an active `GameSession` advanced until `rng.state < 0` and `abs(rng.state) > (1 << 53)` (verifying signed `int64_t` bit-63 high-bit state), **WHEN** saved via `to_dict()`, serialized through `JSON.stringify` / `JSON.parse_string`, and restored via `load_dict()`, **THEN** `typeof(saved.rng_seed) == TYPE_STRING` and `typeof(saved.rng_state) == TYPE_STRING`, restored `rng.seed` and `rng.state` equal the pre-save 64-bit integers bit-for-bit (proving `rng.seed` was restored before `rng.state`), and the next 20 `rng.randi()` draws match an uninterrupted session.
- **AC-SC-14** `[Integration]` (Rule 6, `ADR-0002` Decision 3 + `ADR-0003` Decision 4 — both fight seed modes)
  - **Unrated fight:** **GIVEN** an active `GameSession` with fight ratings disabled (or an unindexed opponent) and a clean zero-effect event fixture (no random follow-up effects in the event body), **WHEN** the unrated event or interaction fight resolves (`event_resolver.gd:332` or `interaction_service.gd:830`), **THEN** `session.rng.state` advances by **exactly 1** `randi()` draw regardless of how many internal rolls occur inside `Fight`.
  - **Rated / tribulation / practice keyed-seed fight:** **GIVEN** two identically initialized (or reloaded) `GameSession` instances with fight ratings enabled (or executing a Heavenly Tribulation wave via `tribulation_runner.gd:173` or `GameQuery.practice_fight(s, person_id)`), **WHEN** the fight resolves on each session, **THEN** `session.rng.state` advances by **0** draws (`session.rng.state` before == after) and both runs produce identical outcomes (identical `FightResult` from `CombatService.resolve()` for rated/tribulation fights, and identical result `Dictionary` `{ok, rows, a, b, winner, ending, seconds}` from `GameQuery.practice_fight()`).
- **AC-SC-15a** `[Integration]` (Rules 1–2, `ADR-0002` Decisions 2 & 4 — static lint) **GIVEN** all `.gd` files under `src/core/` and `src/gameplay/`, **WHEN** comments (`#...`) and string literals (`"..."`, `'...'`, `"""..."""`) are stripped and the remaining code is scanned for `@GlobalScope` RNG calls (`randi(`, `randf(`, `randfn(`, `randi_range(`, `randf_range(`, `seed(`, `rand_from_seed(`), `.shuffle(`, `.pick_random(`, `.randomize(`, global `hash(`, and `.hash(`, **THEN** zero violations exist (and `src/gameplay/session/advisor.gd:582` produces no false positive).
- **AC-SC-15b** `[Integration]` (Rule 6, `ADR-0006` Decision 1 — runtime read-only invariance) **GIVEN** an active `GameSession`, **WHEN** `GameQuery.breakdown(s, "rate")`, `GameQuery.breakdown(s, "lifespan")`, `GameQuery.breakdown(s, "unknown")`, `GameQuery.resources(s)`, `GameQuery.character(s)`, `GameQuery.practice_fight(s, npc_id)`, and `StateSnapshot.take(s)` are called, **THEN** `s.rng.state` and `s.to_dict()` are identical before and after every call. *(Partially covered in `tests/unit/session/session_reads_test.gd`.)*
- **AC-SC-16** `[Integration]` (Rule 7, `TR-sim-002` — `counted_chance` per-mille meter & fixed-seed sampling)
  - **Per-mille meter:** **GIVEN** a `Fight` whose fighter carries a `counted_chance` meter (`p = 0.30` -> `300` per mille, `counted_start = 0`) wired with no-op `then: []` and `otherwise: []` actions, **WHEN** `EffectRunner`'s `"meter"` action (`src/gameplay/combat/fight/effect_runner.gd:719-730`) executes 10 consecutive times, **THEN** it fires on calls 4, 7, and 10 (exact total `floor(0 + 10 * 0.30) = 3`), leaves `meter` at `200`, `100`, `0` immediately after each fire, and `fight.rng.state` is **strictly unchanged** across all 10 calls.
  - **Fixed-seed test suite scan:** **GIVEN** all `.gd` files under `tests/`, **WHEN** comments, string literals, and `func ` method declarations (e.g., `tests/framework/scripted_rng.gd:27, 32`) are stripped/excluded and the remaining code is scanned for unseeded `.randomize()` or `@GlobalScope` `randi(`/`randf(`/`randfn(`/`randi_range(`/`randf_range(` calls, **THEN** zero unseeded test violations exist.
- **AC-SC-18** `[Integration]` (Rule 6, `ADR-0002` Decision 4 — keyed-stream order-invariance & per-life variance) **GIVEN** pure `TribulationRules.tribulation_id(world_seed, char_id, step_id, abs_season, setup_h)` (`tribulation_rules.gd:174-175`) and instance method `session.ratings.event_fight_seed(player_id, npc_id, game_seed, season)` (`rating_service.gd:573`) queried for two **distinct** rated NPCs `npc_a != npc_b` in the same season, **WHEN** keys `K1` and `K2` are queried in order `(K1, K2)` versus `(K2, K1)` on two identically initialized sessions with `game_seed = 42`, **THEN** each key yields the identical seed in both orders and `session.rng.state` is unchanged; **WHEN** `game_seed` changes from `42` to `43`, **THEN** the derived stream seed for `K1` changes.

### Part 2 — Target / Follow-Up Acceptance Criteria (Gated on Code Fixes, ADR Amendments, or Author Confirmation)

- **AC-SC-03** `[Logic]` (Rule 3, Formula B, Edge Case #1 & #4 — *target contract; gated on `rng_utils.gd` fix & OQ-3 testable seam*) **GIVEN** a deterministic testable seam for `weighted_index` (either pure `_weighted_index_from_unit(u: float, weights: Array) -> int` or an untyped `rng: Variant` parameter — not a `RandomNumberGenerator` subclass behind a typed parameter, which Godot 4 `CALL_NATIVE_METHOD_BIND` and `native_method_override` forbid), **WHEN** evaluated on:
  1. `[10.0, 0.0]` and `[5.0, 0.0, -3.0]` at `u = 1.0`, **THEN** it returns `0` (last positive-weight index);
  2. `[0.1, 0.2, 0.3, 0.0]` at `u = 1.0 - 2^-53` (float64 subtraction remainder `0.0`), **THEN** it returns `2` and never returns index `3`;
  3. Non-finite/overflowing inputs `[1e308, 1e308]`, `[INF, 10.0]`, `[NAN, 1.0]`, and `[NAN, 1000.0, 0.0]`, **THEN** every call returns `-1` and leaves `rng.state` strictly unchanged (**0 draws consumed**, verifying pre-`maxf` `is_finite` validation and `is_finite(total)` guard).
- **AC-SC-05** `[Logic]` (Rule 4, Formula C, Edge Case #2 — *mandatory target contract aligned with approved `effects.md:253`; gated on `rng_utils.gd` fix*) **GIVEN** a seeded `RandomNumberGenerator`, **WHEN** `RngUtils.chance(rng, p)` is called with `p` in `[-0.5, 0.0, NAN]`, **THEN** it returns `false` and `rng.state` does not change (`0` draws); **WHEN** called with `p` in `[1.0, 1.5]`, **THEN** it returns `true` and `rng.state` does not change (`0` draws, immune to inclusive `randf() == 1.0`); **WHEN** called with `0.0 < p < 1.0` (e.g., `p = 0.5`) via the deterministic seam or pinned seeds, **THEN** it consumes 1 `randf()` draw and returns `true` iff `u < p` (strict `<`).
- **AC-SC-10T** `[Logic]` (Rule 11, Formula F, Edge Case #7 — *target contract; gated on `breakdown.gd` fix*) **GIVEN** a `Breakdown`, **WHEN**:
  1. `base("High", 1000005.0).clamp_to(0.0, 1000000.0)` is called, **THEN** `total == 1000000.0` and `to_dict().steps[-1]` is a `"clamp"` step with unpolluted `label == "clamp"`, `lo == 0.0`, `hi == 1000000.0`, `bound_kind == "range"`, and `clamped_side == "ceil"` (no high-magnitude relative-epsilon elision);
  2. `base("Neg", -2.0).clamp_to(0.0, INF)` is called, **THEN** `total == 0.0` and `to_dict().steps[-1]` has unpolluted `label == "clamp"`, `lo == 0.0`, `hi == INF`, `bound_kind == "floor"`, and `clamped_side == "floor"`;
  3. `base("Over", 250.0).clamp_to(-INF, 100.0, "Realm cap")` is called, **THEN** `total == 100.0` and `to_dict().steps[-1]` preserves custom `label == "Realm cap"` with `lo == -INF`, `hi == 100.0`, `bound_kind == "ceil"`, and `clamped_side == "ceil"`;
  4. `base("Bad", NAN).clamp_to(1.0, 100.0)`, inverted `base("Ok", 5.0).clamp_to(10.0, 1.0)`, or degenerate `base("Ok", 5.0).clamp_to(INF, INF)` / `clamp_to(-INF, -INF)` is called, **THEN** `total` remains strictly unchanged (`NAN` for `"Bad"`, `5.0` for `"Ok"`) and **0** `"clamp"` steps are appended (hoisted pre-`clampf` guard preserving `total == steps[-1].after`).
- **AC-SC-11T** `[Logic]` (Rule 12, Formula G, Edge Case #8 — *target contract; gated on `breakdown.gd` fix*) **GIVEN** plain-text `Breakdown.fmt()`, `lines()`, and `to_dict()`, **WHEN** formatting `500.004`, `999.009`, `-0.001`, `+0.001`, `-1e-6`, and `+1e-6` via `fmt()`, **THEN** they return `"500.00"`, `"999.01"`, `"0.00"`, `"0.00"`, `"0"`, and `"0"` respectively (fixed-epsilon `1e-6` + symmetric zero normalization, zero `"-0.00"` artifact); **WHEN** `add("Tiny", -1e-6)` and `add("Tiny2", -0.001)` are rendered in `lines()`, **THEN** both emit an explicit operator sign (`"+0"` and `"+0.00"`, never signless `"0"` or `"0.00"`), `add("Neg", -15.0)` emits `"-15"`, `add("Nan", NAN)` emits `"nan"` (never `"-nan"`), and `add_pct("Micro", 0.04)` renders `"(+0.04%)"` in `lines()` (never `"(+0.0%)"`) while `to_dict().steps[-1]` carries `"op": "x"`, raw unpolluted `"label": "Micro"`, and `"pct": 0.04`.
- **AC-SC-17** `[UI]` (Rule 12, Pillar 2 — *target contract; gated on OQ-2 Option A confirmation, `ADR-0005`/`ADR-0006` amendment, `#37 Game UI` adding a general locale-aware decimal/percent formatter to `HudReadouts` and making `TuViRate` keyboard-focusable, and UI/Breakdown implementation*) **GIVEN** a deterministic test character whose `"rate"` (`CultivationRules.rate_per_season`, `clamp_to(0.0, INF)` at `cultivation_rules.gd:49`) is forced below floor `0.0` via net `sheet.total("cultivation_speed_pct") <= -105.0` (so pre-clamp total `< 0.0`), and optionally `"health"` (`CharacterRules.khi_huyet_max`, `clamp_to(1.0, INF)` at `character_rules.gd:35`) forced below floor `1.0` via net `sheet.total("khi_huyet_pct") <= -100.0` on `CharacterWindow`, with the fixture configured so at least one displayed step or pre-clamp value is `>= 1000` (exercising locale thousands-grouping `1,240` vs `1.240`), **WHEN** the player inspects the stat tooltip in **both** `HUD` (`_tip_cultivation`) **and** `CharacterWindow` (`TuViRate` + `health`) via both pointer hover and keyboard (`Q` or `F2`), in both `en` and `vi` locales, **THEN** both tooltips:
  1. Render every contributing step from structured `to_dict().steps` metadata (`lo`, `hi`, `bound_kind`, `clamped_side`, `pct`) without duplicating `Breakdown.label = total` below the tooltip title/fact header;
  2. Format all numbers via `#37`'s general locale-aware `HudReadouts` decimal/percent formatter following the active locale (`en`: `1,240` / `1.5`; `vi`: `1.240` / `1,5` per `design/ux/hud.md`, never `Breakdown._fmt()`/`fmt()`) and render Unicode typographic operators (`×`, `→`, `−`);
  3. Display the localized floor label (e.g., `"Minimum: 0"` / `"Tối thiểu: 0"` for `"rate"`, `"Minimum: 1"` / `"Tối thiểu: 1"` for `"health"`) with zero raw `"inf"`, `"-inf"`, or unlocalized `"clamp [0..inf]"` / `"clamp [1..inf]"` strings;
  4. Meet `>= 14 px` detail text floor at `1920x1080` / 100% UI scale without clipping under `vi` (+30% expansion) and expose a non-empty per-row AccessKit/NVDA `accessibility_name`.
  - Retained screenshots (both locales): `production/qa/evidence/sim-core-breakdown-character-window-en.png`, `production/qa/evidence/sim-core-breakdown-character-window-vi.png`, `production/qa/evidence/sim-core-breakdown-hud-en.png`, and `production/qa/evidence/sim-core-breakdown-hud-vi.png`.

---

## Open Questions and Follow-Up Work

### Ratified Decisions (2026-11-29)

All four items below surfaced during reverse-documentation were **Ratified 2026-11-29** (`production/session-logs/decision-log.md`), locking **Option A** across OQ-1–OQ-4 (with OQ-2's locale-aware UI decimal/percent formatting **closed by `#34` Localization**, `design/gdd/localization.md`):

1. **GDD scope boundary vs. `ADR-0002`, `ADR-0003`, and `TR-sim-002`** — **Ratified 2026-11-29: Option A**
   - *Context:* `RngUtils` and `Breakdown` live in `src/core/`, while session RNG lifecycle (`"player:%d"` re-seeding, stringified `rng_seed`/`rng_state` save/restore) lives in `GameSession` and counted-chance per-mille meters (`TR-sim-002`) live in `EffectRunner`.
   - *Ratified decision (Option A):* Define the full player-facing determinism and explainability contract here (`RngUtils` + `Breakdown` + `TR-sim-001`–`002` + `TR-modifiers-001`), referencing `docs/architecture/adr-0002-random-streams.md` and `docs/architecture/adr-0003-fight-based-power-ratings.md` for stream architecture and ownership.
   - *Rejected alternatives:* (B) Restrict this GDD strictly to `RngUtils` + `Breakdown` module contracts only; (C) Scope this GDD to `Breakdown` only and leave all RNG rules in `ADR-0002`.

2. **Canonical `Breakdown` structured UI contract vs. terminal formatting (`ADR-0005` / `ADR-0006`)** — **Ratified 2026-11-29: Option A (UI decimal/percent formatting closed by `#34`)**
   - *Context:* `Breakdown.lines()` uses monospaced `%-34s` padding, ASCII `"x"`/`"->"`, and renders `"clamp [0..inf]"` / `"clamp [1..inf]"` / `"clamp [-inf..hi]"`. `Breakdown.to_dict()` has 0 callers and currently pre-bakes `"clamp [1..inf]"` and `"(+12.0%)"` into `step.label` without raw `lo`, `hi`, `bound_kind`, `clamped_side`, or `pct` fields. `GameQuery.breakdown()` (`game_query.gd:249`) rebuilds `lines()` per hover frame via `map_screen.gd` Callable tips (while `game_query.gd:874` pre-builds static tips per refresh and `character_window.gd:1236-1242, 1940-1941` consume `lines` outside tooltips), `map_screen.gd:3535` / `game_window.gd:401` call private ungrouped `Breakdown._fmt`, and newer systems (`interaction_rules.gd`, `diagrams.gd`) use custom `parts[]`/line arrays.
   - *Ratified decision (Option A; closed by `#34` Localization):* Treat `Breakdown` as the canonical Pillar 2 explainability contract — retain `lines()` and promote `_fmt()` to public `Breakdown.fmt()` strictly for Debug Terminal/plain-text logs; migrate Game UI numbers (`map_screen.gd:3535`, `game_window.gd:401`, and Breakdown tooltips) onto `LocaleFormat` (`design/gdd/localization.md` Rule 11, which supplies the unified general locale-aware decimal/percent formatter retiring direct UI `Breakdown._fmt` calls, alongside Rule 13's `TextNorm.to_nfc()` before `RngUtils.stable_hash()`); extend `to_dict().steps` with raw `lo`/`hi`/`bound_kind`/`clamped_side`/`pct` metadata (`add_pct` keeping `"op": "x"`, custom `step_label` taking precedence over generic `"clamp"`, and System #2 owning structural labels while `#7`/`#8`/`#37`/`#34` own caller-label localization); and amend `ADR-0005` and `ADR-0006` (including per-turn/hover caching).
   - *Rejected alternatives:* (B) Keep `Breakdown` as a lightweight flat-text helper and explicitly permit domain-specific breakdown shapes (e.g., Formula A `parts[]`); (C) Standardize on `{total, lines}` (cleaning up `"inf"`/`"clamp"` inside `lines()`) and deprecate `to_dict()`.

3. **Unused helpers, `weighted_index` edge semantics, & unit-test RNG seam** — **Ratified 2026-11-29: Option A**
   - *Context:* `RngUtils.chance` and `Breakdown.to_dict` have 0 callers; `weighted_index` can pick a trailing 0-weight index (even at `u < 1.0`) and lacks pre-`maxf` `is_finite` / sum-overflow guards; `RngUtils` types `rng: RandomNumberGenerator`, which Godot 4 `CALL_NATIVE_METHOD_BIND` (and compile-time `native_method_override`) prevents overriding with `ScriptedRng` or subclasses; only `stable_hash` has direct unit tests. *(Note: `chance(0/1)` zero-draw short-circuiting is already mandated by approved `design/gdd/effects.md:253` and Godot's inclusive `randf()`.)*
   - *Ratified decision (Option A):* Keep all 8 `RngUtils` and all `Breakdown` methods, tighten `weighted_index` fallback to the last positive-weight index with pre-`maxf` finite guards, add a deterministic testable seam (pure `_weighted_index_from_unit(u, weights)` helper or `rng: Variant` matching `WorldBuilder._weighted_variant`), and add direct unit tests for every method.
   - *Rejected alternatives:* (B) Freeze current `weighted_index` behavior verbatim and pin it with tests; (C) Remove unused `RngUtils.chance` and `Breakdown.to_dict`.

4. **Keyed-stream seed-mixing convention (`ADR-0002` Decision 4 reconciliation)** — **Ratified 2026-11-29: Option A**
   - *Context:* Accepted `ADR-0002` Decision 4 writes `stable_hash(key) ^ game_seed` for per-life keyed streams, whereas production callers (`game_session.gd:221`, `rating_service.gd:283, 584`, `event_engine.gd:658`, and `npc_traits.gd`'s seed-bearing trait-roll functions at lines `348–594`) embed `game_seed` inside the hashed string (`"<domain>:<game_seed>:..."`). Separately, per-life gameplay rolls `event_resolver.gd:623` (`"diagram_manual:%s:%d"`), `quest_service.gd:2656` (`"quest_reward:%s:%d"`), and `npc_traits.gd:810` (`pick_choice`, `"choice:%s:%s:%d"`) omit `game_seed`, while preview streams `event_resolver.gd:379` (`"odds:%s:%s"`) and `game_query.gd:1615` (`"practice:%s:%s:%d"`) also omit `game_seed`.
   - *Ratified decision (Option A):* Standardize on string-embedded `game_seed` for per-life keyed streams (fixed-world streams omit `game_seed`), formally amend `ADR-0002` Decision 4, fix `event_resolver.gd:623`, `quest_service.gd:2656`, and `npc_traits.gd:810`, and verify whether preview streams (`event_resolver.gd:379`, `game_query.gd:1615`) should stay life-invariant.
   - *Rejected alternatives:* (B) Require XOR `stable_hash(key) ^ game_seed` per `ADR-0002` literal wording; (C) Leave key construction to each caller so long as it passes through `RngUtils.stable_hash`.

### Flagged Follow-Up Work

- [x] **Author confirmation (2026-11-29):** All 4 OQs (OQ-1–OQ-4) ratified as **Option A** (`production/session-logs/decision-log.md`; OQ-2 UI decimal/percent formatting closed by `#34` `design/gdd/localization.md`).
- [ ] **Direct unit test suite (`AC-SC-01`..`AC-SC-11b`, `AC-SC-18`):** Pin exact `"x".repeat(10000) == 1991985157` in `rng_utils_stable_hash_test.gd`; add gdUnit4 unit tests covering the remaining 7 `RngUtils` methods in `tests/unit/random/` and all `Breakdown` methods (including `to_dict()` deep-copy verification on Godot 4.7) in `tests/unit/math/`.
- [ ] **Fix `RngUtils` defects (`AC-SC-03`, `AC-SC-05`):**
  - Short-circuit `RngUtils.chance(rng, p)` for `is_nan(p) or p <= 0.0` (`false`, 0 draws) and `p >= 1.0` (`true`, 0 draws), aligning with approved `design/gdd/effects.md:253` and Godot's inclusive `randf()`.
  - Tighten `weighted_index` fallback to the last positive-weight index, add pre-`maxf` `is_finite(float(w))` and `is_finite(total)` guards (`INF`/`NAN`/`[1e308, 1e308]` -> `-1`, 0 draws), and add a deterministic unit-test seam (`_weighted_index_from_unit` or `rng: Variant`).
  - *(Non-gating defensive hardening — outside Part 2 AC gate):* Guard malformed `range_f` (`bounds.size() < 2`, `lo > hi`, span overflow) and `normal_clamped` (`lo > hi`, `sd < 0.0`).
  - Clean up duplicated weighted-pick implementations in `src/gameplay/crafting/diagrams.gd:63-83` (`r <= 0.0` leading-0 bug), `src/gameplay/world/world_builder.gd:1121`, `src/gameplay/character/npc_traits.gd:811-817` (`pick_choice`, `run >= u` leading-0 bug), and `src/gameplay/session/game_session.gd:1190-1196` (`_gather_herbs`, `x <= 0.0` leading-0 bug); optionally align `tests/framework/scripted_rng.gd` with `randi`/`randi_range`/`randf_range` if a shared `Variant` RNG double is adopted.
- [ ] **Fix `Breakdown` precision, formatting, & structured UI contract (`AC-SC-10T`, `AC-SC-11T`, `AC-SC-17`):**
  - Hoist the early-return guard (`is_nan(before) or not (lo < INF and hi > -INF and lo <= hi)`) **before** `clampf` in `clamp_to` (leaving `total` unchanged with `0` steps on `NAN`, inverted `lo > hi`, `[+INF, +INF]`, or `[-INF, -INF]` while preserving `±INF` one-sided clamps), and replace relative `is_equal_approx` with fixed absolute epsilon (`absf(before - total) > 1e-6`) to close the `>= 10^5` Pillar 2 silent-elision bug.
  - Promote `Breakdown._fmt()` to public `Breakdown.fmt()` strictly for plain-text `lines()`/Debug Terminal/logs with fixed-epsilon (`1e-6`) integer detection, symmetric zero normalization (`fmt(-0.001) == fmt(+0.001) == "0.00"`, `fmt(-1e-6) == fmt(+1e-6) == "0"`), explicit `lines()` `op == "+"` sign rule (with `is_nan` guard so `NAN` emits `"nan"`, not `"-nan"`), and `%+.2f%%` fallback for `0.005 <= |pct| < 0.05` in `add_pct` (`1e-5 <= |pct| < 0.005` still prints `(+0.00%)`/`(-0.00%)` in plain text). Prerequisite in `#37 Game UI`: add a general locale-aware decimal/percent formatter to `HudReadouts` (`design/ux/hud.md`) before migrating live Game UI callers (`src/ui/greybox/map_screen.gd:3535`, `src/ui/windows/game_window.gd:401`) off `Breakdown._fmt`.
  - If OQ-2 Option A is ratified: add raw `lo`/`hi`/`bound_kind`/`clamped_side`/`pct` metadata to `Breakdown.steps`/`to_dict()` (keeping `add_pct` `"op": "x"`, custom `step_label` precedence, and structural-only localization ownership in System #2); coordinate with `#37 Game UI` to add the general locale-aware decimal/percent formatter to `HudReadouts` and change `TuViRate` (`character_window.gd:1090-1092`) from `FOCUS_NONE` (`GameWindow.line()`) to `FOCUS_ALL` + `accessibility_name` for keyboard `Q`/`F2`; replace `"clamp [0..inf]"` / `"clamp [1..inf]"` / `"clamp [-inf..hi]"` in Game UI tooltips with `HudReadouts`-formatted localized rows (`×`/`→`/`−`, no duplicate header, `>= 14 px`, AccessKit/NVDA per-row `accessibility_name`); update non-tooltip `lines` consumers (`character_window.gd:1236-1242, 1940-1941`); and amend `docs/architecture/adr-0005-tooltip-layer.md` and `docs/architecture/adr-0006-game-session-facade.md` (with hover/turn caching on `game_query.gd:249`).
  - Coordinate with `#40 Modifier System` (`design/gdd/modifiers.md` Rule 6a, `TR-modifiers-001`) on adding an optional `Breakdown.dampened(step_label, d_pct)` helper (`value ÷ (1 + max(0, d_pct) / 100)`).
- [ ] **Reconcile `ADR-0002` Decision 4 & keyed-stream audit (`OQ-4`):**
  - Formally amend `docs/architecture/adr-0002-random-streams.md` Decision 4 from `stable_hash(key) ^ game_seed` to string-embedded `game_seed` if OQ-4 Option A is confirmed.
  - Fix missing `game_seed` in per-life gameplay streams `src/gameplay/events/event_resolver.gd:623` (`"diagram_manual:%s:%d"`), `src/gameplay/quests/quest_service.gd:2656` (`"quest_reward:%s:%d"`), and `src/gameplay/character/npc_traits.gd:810` (`pick_choice`, `"choice:%s:%s:%d"`), and confirm preview-stream policy for `event_resolver.gd:379` (`"odds:%s:%s"`) and `game_query.gd:1615` (`"practice:%s:%s:%d"`).
  - Plan migration off direct `stable_hash(...) % N` / `posmod` across all **14 legacy gameplay call sites in 8 files** (`event_conditions.gd:348`, `dialogue_voice.gd:229-230`, `families.gd:110, 124`, `game_session.gd:1204`, `cave_abode.gd:90`, `map_change.gd:30`, `provinces.gd:458, 470, 473`, `world_builder.gd:442, 997, 998, 1009`, including `slot_pick` in `entities.yaml:2175-2190`; plus UI `portrait_picker.gd:32` = 15 total) onto local seeded `RandomNumberGenerator` draws to eliminate FNV-1a bit-0 modulo bias (accounting for expected seed-drift on world-gen/event/dialogue tests).
- [ ] **Track root `"seed"` String migration (`design/gdd/save-load.md` Rule 4 & `AC-SL-06b`):** Verify `GameSession.to_dict()` / `load_dict()` migrates root `"seed"` to decimal `String` serialization alongside `"rng_seed"` and `"rng_state"` (with backward-compatible numeric load) to prevent 53-bit JSON truncation on 64-bit seeds.
- [ ] **Add CI static lint for `ADR-0002` Decisions 2 & 4 (`AC-SC-15a`) & test-suite fixed-seed scan (`AC-SC-16`):** Automate comment/string-stripped scanning of `src/core/` and `src/gameplay/` for `@GlobalScope` RNG functions (`randi`, `randf`, `randfn`, `randi_range`, `randf_range`, `seed`, `rand_from_seed`), `.shuffle`, `.pick_random`, `.randomize`, `hash`, and `.hash`, and scan `tests/` for unseeded `.randomize()` / `@GlobalScope` RNG calls.
- [ ] **Sync `design/gdd/systems-index.md` dependencies (separate task):** Add `Sim Core` to the `Depends On` column for `#4`, `#5`, `#9`, `#21`, `#22`, `#25`, `#31`, `#33`, `#36`, `#39`, `#40`, `#41`; note `#10` Đạo Đồ's retired generator status; link `design/gdd/deterministic-sim-core.md` on row `#2`.
