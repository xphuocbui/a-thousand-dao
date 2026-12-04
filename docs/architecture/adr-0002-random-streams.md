# ADR-0002: Random Streams

## Status
Accepted (2026-11-14, by the user, with the project-owned hash). Drafted overnight 2026-11-14 by the assistant.
Amended 2026-11-29: Decision 4 reconciled to string-embedded `game_seed` and no direct `stable_hash % N` (`#2` OQ-4, ratified 2026-11-29); Decision 6 added for `TR-sim-002` counted-chance zero-draw and fixed-seed sampling test invariants.
Amended 2026-12-04: Track 2 remediation completed for the 3 missing-`game_seed` per-life streams and Formula F8 Option A migration (`market_auctions.gd` `RngUtils.keyed_index("auc_sched:%s" % place_id, m)` aligned with `design/gdd/market.md`).

## Date
2026-11-14

## Last Verified
2026-12-04 (Godot 4.7.1; verified against `design/gdd/deterministic-sim-core.md`, `design/gdd/effects.md`, `design/gdd/market.md`, `src/core/random/rng_utils.gd`, `src/gameplay/events/event_resolver.gd:1171`, `src/gameplay/quests/quest_service.gd:2705`, `src/gameplay/character/npc_traits.gd:1623`, and `src/gameplay/economy/market_auctions.gd:158-167`)

## Decision Makers
The user (accepted 2026-11-14), with the assistant drafting. Required ADR 3 of architecture.md ("Random-stream
policy"), needed before ADR-0001 step 4 wires fights into the session.

## Summary
Every random draw in gameplay comes from a seeded `RandomNumberGenerator` passed in by its caller, never from Godot's
global random functions. One session stream drives a life; anything whose draws must not depend on what happened
before it uses a keyed stream seeded from a stable key, and a fight takes exactly one draw from the session stream
as its own seed. This records what the code already does and makes it binding.

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.7 (4.7.1 installed) |
| **Domain** | Core (scripting) |
| **Knowledge Risk** | LOW for `RandomNumberGenerator` (unchanged since 4.0 in the engine reference); `hash()` is no longer used for keyed streams (see Risks) |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`, `breaking-changes.md` (no RNG changes listed for 4.4-4.7) |
| **Post-Cutoff APIs Used** | None |
| **Verification Required** | (1) A save and reload resumes the session stream exactly (already a save/load AC; `rng.seed` restored before `rng.state`, signed `int64_t` decimal strings, see `ADR-0011`). (2) Keyed streams use `RngUtils.stable_hash` (pinned by `tests/unit/random/rng_utils_stable_hash_test.gd`), not `hash()`: done. (3) Track 2 P0 verification: `RngUtils.chance(0.0)` / `chance(1.0)` / `NAN` consume 0 draws; the 3 missing-`game_seed` per-life sites and legacy `stable_hash % N` callers are remediated. |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | ADR-0001 (fights take a seed from their caller) |
| **Enables** | ADR-0001 step 4 (`CombatService` draws a fight seed from the session stream) |
| **Blocks** | Nothing new; it constrains every system that draws |
| **Ordering Note** | Write before any new system adds its own randomness |

## Context

### Problem Statement
Pillar 2 and TR-sim-001 require that the same seed and the same actions give the same life, and the balance harness and
every parity test depend on it. Fights (ADR-0001) make many draws whose number depends on the fight; if they drew from
the session stream directly, any rule change inside a fight would shift every later event of the life.

### Current State
A survey of `src/` (2026-11-14) found no global random calls (`randi()`, `randf()`, `randomize()`, `Array.shuffle()`,
`pick_random()`); every draw goes through a `RandomNumberGenerator` instance:
- `GameSession.rng`: the session stream, seeded at `new_game`, saved as `rng_seed` and `rng_state` strings, restored by
  `load_dict`; passed to world generation, the world tick, events, cultivation and crafting.
- Keyed streams: `Market` seeds a local generator with `hash("<par>:<element>")`; `DaoDoGenerator` seeds one with the
  config seed and one per variant with `hash("variant:" + id) ^ seed`.
- `Fight` (ADR-0001) seeds its own generator from the request's seed.

### Constraints
- Determinism per seed (TR-sim-001); saves must resume the same stream (TR-save-001).
- Tests use fixed seeds and scripted generators (`ScriptedRng`), so every draw site must take its generator as an
  argument (coding standards: dependency injection).

### Requirements
- A fight's internal draws must not shift the session stream by a variable amount.
- Values that must not depend on call order (a market's base prices, map variants) must be reproducible from a key.
- The LLM is not deterministic: its outputs that matter are stored, not regenerated (Quests already does this).

## Decision
1. **The session stream.** `GameSession` owns one `RandomNumberGenerator` for a life. It is seeded at `new_game` from the
   game seed and saved and restored with its state (as strings, so no float rounding). Systems receive it as an
   argument; none keeps a reference to it.
2. **No global random.** Gameplay code (`src/gameplay`, `src/core`) never calls Godot's global random functions,
   including `randomize()`, `Array.shuffle()` and `Array.pick_random()`. Frontends (the debug terminal) may use their own
   generators for presentation only.
3. **Derived seeds for self-contained runs.** A run that makes a variable number of draws on its own state (a fight)
   takes exactly one draw from the session stream as its seed (`fight_seed = session_rng.randi()`) and draws only from
   its own generator. Its internal changes never move the session stream.
4. **Keyed streams for order-free values** *(amended 2026-11-29 — `#2` Deterministic Simulation Core OQ-4, ratified 2026-11-29)*:
   A value that must be the same whenever and however often it is asked for is drawn from a generator seeded from a
   stable key, created where it is used. The key's hash is `RngUtils.stable_hash` (32-bit FNV-1a over UTF-8, NFC-normalized
   via `TextNorm.to_nfc()` when player/localized text is involved), never Godot's `hash()`.
   - **String-embedded `game_seed` convention (standard):** Values that differ per life embed `game_seed` directly inside
     the hashed key string — `RngUtils.stable_hash("<domain>:<game_seed>:<entity_keys>")` (e.g., `"player:<game_seed>"`,
     ADR-0003's `"rank:<game seed>:<season>:<id a>:<id b>"`, and `design/gdd/npc-builds.md`'s `"<seed>:cast_fate:<key>"`).
     Embedding `game_seed` in the key string provides stronger bit avalanche across the full hash and avoids XOR cancellation
     when keys or seeds align. The original literal XOR phrasing (`stable_hash(key) ^ game_seed`) is retained **only** as
     legacy-compatible where already frozen (e.g., `dao_do_tree.json`'s pinned `variant_seed_keys` / existing frozen streams);
     all new per-life keyed streams MUST use string-embedded `game_seed`. Values that are the same in every game (the fixed
     world: the market's par manuals, the Đạo Đồ, cast baseline rolls) use the key alone or the content's own seed.
   - **No direct `stable_hash(s) % N` (modulo-bias rule):** Because 32-bit FNV-1a's prime (`16777619`, odd) gives bit 0
     zero high-bit avalanche under power-of-two moduli (`% 2`, `% 4`, etc.), new keyed-stream callers MUST seed a local
     `RandomNumberGenerator` with `RngUtils.stable_hash(...)` and draw from it — never compute `stable_hash(s) % N` or
     `posmod(stable_hash(s), N)` directly. High-cardinality streams needing 64-bit seeds may compose two domain-separated
     hashes as `(hi << 32) | lo` (`quest_generator.gd:40-43`).
   - **Track 2 P0 remediation backlog (verified at baseline `1f0a5fda`):**
     1. *Missing `game_seed` on 3 per-life streams:* `src/gameplay/events/event_resolver.gd:623` (`"diagram_manual:%s:%d"`),
        `src/gameplay/quests/quest_service.gd:2656` (`"quest_reward:%s:%d"`), and `src/gameplay/character/npc_traits.gd:810`
        (`pick_choice`, `"choice:%s:%s:%d"`) currently omit `game_seed` and must embed `game_seed` in Phase C Milestone 0
        Track 2. *(Read-only preview streams `event_resolver.gd:379` `"odds:..."` and `game_query.gd:1615` `"practice:..."`
        omit `game_seed` by preview design and are audited separately.)*
     2. *Legacy direct-modulo cleanup:* 14 gameplay call sites across 8 files (including `slot_pick` in
        `src/gameplay/world/world_builder.gd:442` and `src/gameplay/interaction/dialogue_voice.gd:229-230`, plus 1 UI site
        `src/ui/portraits/portrait_picker.gd:32`) are tracked for migration onto seeded local `RandomNumberGenerator` draws
        with intentional seed re-baselining.
     - *2026-12-04 Remediation Sync:* Item (1) is resolved (`event_resolver.gd:1171`, `quest_service.gd:2705`, and
       `npc_traits.gd:1623` now embed `game_seed`), `dialogue_voice.gd:449` uses `RngUtils.keyed_index()`, and **Formula F8 Option A**
       migrated `market_auctions.gd:158-167` (`is_scheduled_season` / `next_fire_season`), `market_auctions_clearing.gd:60`,
       `market_auctions_pool.gd:442`, and `design/gdd/market.md:163` from `posmod(S_abs + RngUtils.stable_hash(place_id), 16)`
       to `posmod(S_abs + RngUtils.keyed_index("auc_sched:%s" % place_id, m), m)` (no frozen power-of-two modulo exception).
       Remaining legacy `%` sites in `world_builder.gd` and `portrait_picker.gd:32` stay documented in the backlog.
5. **Stored, not regenerated.** Nondeterministic outputs (LLM text and plans) that later play depends on are stored in
   the save.
6. **Zero-draw counted chances, zero-draw degenerate probability checks, and fixed-seed sampling tests (`TR-sim-002`, added 2026-11-29).**
   - **`RngUtils.chance` zero-draw invariant:** `RngUtils.chance(rng, p)` MUST short-circuit without advancing `rng` (**0**
     draws consumed) when `is_nan(p)` or `p <= 0.0` (returns `false`) or when `p >= 1.0` (returns `true`). Only strictly
     interior probabilities `0.0 < p < 1.0` consume 1 draw via `rng.randf() < p` (aligned with `design/gdd/effects.md:253`
     and Godot's inclusive `randf()` `[0.0, 1.0]`).
   - **Counted-chance accumulators (`counted_chance`, `TR-sim-002`):** Keystone per-mille fixed-point probability accumulators
     (`design/gdd/effects.md:407-415, 927-946`; live in `src/gameplay/combat/fight/effect_runner.gd:719-730` `"meter"` and
     `src/gameplay/combat/fight/fight.gd:1278-1282` `counted_crit` / `att.crit_meter`) advance by
     `round_half_up(max(0.0, p) * 1000)` per would-be roll, firing and subtracting `1000` whenever `meter >= 1000`. They
     consume **0** draws from any `RandomNumberGenerator` and never shift either the fight stream or the session stream.
   - **Fixed-seed sampling tests (`TR-sim-002`):** Statistical and sampling tests validating probabilistic mechanics MUST run
     over explicit fixed seed lists, never unseeded or wall-clock-seeded runs (`docs/architecture/tr-registry.yaml:54`).

### Architecture Diagram
```
new_game(seed) ──► session rng ──► world gen, tick, events, cultivation, crafts (passed as an argument)
                        │
                        └─ randi() ──► fight_seed ──► Fight's own rng (any number of draws)
"<domain>:<game_seed>:<entity_keys>" ──► stable_hash ──► local keyed rng (no direct % N)
counted_chance / chance(0|1|NAN)     ──► 0 RNG draws (deterministic per-mille meter or short-circuit)
```

### Key Interfaces
```gdscript
# The caller derives the seed; the fight never sees the session stream.
var request := FightRequest.new()
request.fight_seed = session.rng.randi()  # `seed` would shadow GDScript's seed()
```

### Implementation Guidelines
- A function that draws takes a `RandomNumberGenerator` parameter; tests pass a seeded or scripted one.
- A run with its own generator takes one draw from its caller for its seed, never more (or 0 session draws when using a keyed fight seed per ADR-0003 Decision 4).
- Keyed streams use `RngUtils.stable_hash` with string-embedded `game_seed` (`"<domain>:<game_seed>:<entity_keys>"`) when the value should differ between lives, and always seed a local `RandomNumberGenerator` rather than using direct `stable_hash(...) % N`.
- `RngUtils.chance(rng, p)` short-circuits with 0 draws for `p <= 0.0`, `p >= 1.0`, and `NAN`; counted-chance meters consume 0 RNG draws; sampling tests iterate over explicit fixed seed lists.
- A review rejects a global random call in `src/gameplay` or `src/core` (a lint can grep for them, stripping comments and string literals first).

## Alternatives Considered

### Alternative 1: Everything on the session stream
- **Description**: Fights and every other system draw from the session stream directly.
- **Pros**: One stream, nothing to derive.
- **Cons**: A change to any fight rule shifts every later draw of the life, so old seeds and regression baselines break
  with every combat change.
- **Rejection Reason**: Combat changes often; lives must stay comparable across them.

### Alternative 2: A named stream per system
- **Description**: World, events, crafts and fights each keep their own saved stream.
- **Pros**: Each system's draws are isolated from the others.
- **Cons**: More state to save; seeding several streams from one seed needs its own derivation; no current need.
- **Rejection Reason**: Derived seeds give fights the isolation they need; other systems can follow if one needs it.

## Consequences

### Positive
- Fights can change without moving the rest of a life; replays and regression baselines stay meaningful.
- Order-free values stay stable however the code that asks for them evolves.

### Negative
- One more rule to check in review (no global random).

### Neutral
- Original 2026-11-14 decisions codified existing practice; the 2026-11-29 amendment adds targeted Phase C Milestone 0 Track 2 P0 hardening (see Migration Plan step 4: zero-draw `RngUtils.chance(0.0/1.0/NAN)`, embedding `game_seed` in the 3 missing per-life keyed streams, and migrating legacy `stable_hash % N` callers onto seeded local RNGs).

## Risks
- **`hash(String)` stability (resolved).** The engine reference does not say whether Godot's `hash()` is stable across
  engine versions or platforms (NOT SOURCEABLE). Keyed streams now use `RngUtils.stable_hash`, pinned to the published
  FNV-1a vectors. The Đạo Đồ's eight variant keys are pinned in `dao_do_tree.json` (`variant_seed_keys`, the
  values `hash()` gave in 4.7.1), so the fixed map did not change; switching its hash moved the variant plan and the
  generator then lost hidden clusters on the fixed seed (it skips a cluster that finds no host on about 28% of seeds,
  under either hash). The market's par manuals changed once (no saves existed).
- **A system that keeps the session generator** (a back-reference) could draw at unexpected times. Mitigation: pass it
  as an argument only.

## GDD Requirements Addressed

| GDD System | Requirement | How This ADR Addresses It |
|------------|-------------|--------------------------|
| All (`TR-sim-001`), `deterministic-sim-core.md` | The same seed and actions give the same life | One saved session stream; no global random; string-embedded `game_seed` keyed streams (decisions 1, 2, 4) |
| `effects.md`, `deterministic-sim-core.md` (`TR-sim-002`) | A counted chance consumes no random draw; sampling tests use fixed seed lists | Zero-draw `RngUtils.chance(0.0/1.0/NAN)` short-circuit, zero-draw per-mille `counted_chance` accumulators, and mandatory fixed seed lists for sampling tests (decision 6) |
| `combat.md`, ADR-0001 | A fight is seeded by its caller and does not touch the session | Derived fight seed (decision 3) |
| `quests.md` (`TR-quests-001`) | A stored quest brief is fixed | Stored, not regenerated (decision 5) |
| `canh-gioi.md`, `linh-can.md` and others (`TR-save-001`) | Save/load round trips | The stream is saved and restored with its state (`rng.seed` before `rng.state`, signed `int64_t` decimal strings; coordinated with ADR-0011) |

## Performance Implications
None measurable: one `randi()` per fight; keyed streams are created where needed.

## Migration Plan
1. Accept this ADR (done 2026-11-14).
2. Replace `hash()` in keyed streams with `RngUtils.stable_hash` (done 2026-11-14: `Market._rng_for`; the Đạo Đồ
   via pinned keys with `stable_hash` as the fallback for new variants).
3. ADR-0001 step 4: `CombatService` derives `fight_seed` from the session stream (done).
4. **Track 2 P0 hardening (amended 2026-11-29):** (a) Add zero-draw short-circuit to `RngUtils.chance(0.0 / 1.0 / NAN)`
   (decision 6); (b) embed `game_seed` in the 3 per-life keyed streams currently missing it (`event_resolver.gd:623`,
   `quest_service.gd:2656`, `npc_traits.gd:810`); (c) migrate legacy `stable_hash % N` callers onto seeded local RNGs
   (decision 4).

## Validation Criteria
- A static scan (stripping comments and string literals) finds no global random call in `src/gameplay` or `src/core`.
- A save/load round trip resumes the session stream (the next draws match, including negative signed `int64_t` `rng.state`).
- Two lives with the same seed and actions are identical, including their fights.
- Unit tests verify `RngUtils.chance(rng, 0.0)`, `chance(rng, 1.0)`, `chance(rng, NAN)`, and `counted_chance` meters leave `rng.state` unchanged (0 draws), and all sampling tests run over explicit fixed seed lists (`TR-sim-002`).
- Different `game_seed` values diverge on per-life keyed streams (`event_resolver.gd:623`, `quest_service.gd:2656`, `npc_traits.gd:810`), and no new code uses direct `stable_hash(...) % N`.

## Related
- `docs/architecture/architecture.md` (Required ADR 3), ADR-0001, ADR-0003, ADR-0011, `design/gdd/deterministic-sim-core.md`,
  `design/gdd/effects.md`, `design/gdd/npc-builds.md`, `src/core/random/rng_utils.gd`,
  `src/gameplay/session/game_session.gd`, `src/gameplay/economy/market.gd`, `src/gameplay/dao_do/dao_do_generator.gd`
