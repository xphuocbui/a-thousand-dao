# Phase 0 Round 2 Re-Review — Claude (Opus 5.5, high) — 2026-12-14

> **Scope:** GDD `#50` `design/gdd/observer-god-mode.md`; GDD `#51` `design/gdd/npc-agency-and-arcs.md`; UX `design/ux/observer-and-chronicle.md` plus the 2026-12-14 synced sections of `hud.md`, `character-sheet.md`, `person.md`, `province-panel.md` and `fight-screen.md`; `ADR-0017` (Proposed) and the 2026-12-14 amendments to `ADR-0007`, `ADR-0011` and `ADR-0014`; `production/plans/living-world-observer-god-mode.md`; the 7 upstream GDD backfills (`living-world-tick`, `time-and-turn`, `save-load`, `regional-economy-trade`, `achievements`, `codex-karmic-carryover`, `game-concept`); `design/registry/entities.yaml`; `design/gdd/systems-index.md`.
> **Method:** I built a closure checklist from the three Round 1 reports (Claude, Gemini, Codex) and read the remediated documents and diffs.
> - **Code checked:** `money_ledger.gd` (`transfer`, `_slot`, `money_in_world`, books); `game_session.gd` (`_roll_ratings`, `_finish_ratings`, `_start_ratings`, `sync_player`, `sheet`); `session_succession.gd` (`_mark_prior_player`, `_promote_heir_purse`, `advance_world_only`); `character.gd` (`linh_thach: int`, `from_dict`); `world_ticker.gd` (rating reads at S5); `world_ticker_pruning.gd`; `map_save_coordinator.gd`; `session_persistence.gd` (status allowlist); `game_query.gd` (`player.id` sites); `ui_frontend_rule_test.gd`; `ties.gd`; `cast_life_events.json`; `art-bible.md` §4.
> - **Registry:** `.agents/scripts/registry.sh validate` gives 0 duplicate / 0 unknown TR / 0 missing path / 0 status / 0 layout. I checked `entities.yaml` and the upstream GDD diffs by targeted grep plus full reads of the lines cited below: `achievements.md:49–51`, `:308`; `codex-karmic-carryover.md:200`; `regional-economy-trade.md:615`; `time-and-turn.md:254`.
> - **AC parity:** the `#50` GDD has 26 unique IDs, `#51` has 17, `ADR-0017` maps 43 and the master plan maps 43. Counts match.
> - **Independence:** I did not read the other Round 2 reports.
> - **Closure method:** R1 P0s are verified per ID. R1 P1s are verified per ID for Claude and by theme for Gemini and Codex.

## Executive Summary

| Track | R1 (Claude) | R2 Verdict | Open P0 / P1 / P2 / P3 (this track) | Delta |
|---|---|---|---|---|
| 1. GDD `#50` Observer & God Mode | NEEDS REVISION (major) | **FAIL / BLOCKED** | 1 / 3 / 2 / 1 | Most of R1 is closed. A new P0 came in with the pause-time rating catch-up. The possess/detach purse handoff is still wrong in a new form. |
| 2. GDD `#51` NPC Agency & Arcs | NEEDS REVISION | **NEEDS REVISION** | 0 / 2 / 3 / 0 | Tier, arc, travel and mortality math are closed. The new `overdue` term does not fit the omitted agent dict, and the "non-perturbing" hash AC cannot pass as written. |
| 3. UX Observer & Chronicle (+ synced specs) | NEEDS REVISION | **NEEDS REVISION** | 0 / 1 / 2 / 6 | 720p math, hotkeys and `O`/`Space` arbitration are closed. The focus-ring spec contradicts the Art Bible. |
| 4. Architecture (`ADR-0017`, `0007`/`0011`/`0014`, plan) | FAIL | **NEEDS REVISION** | 0 / 1 / 0 / 3 | `ADR-0017` is now coherent. The `ADR-0007` amendment still uses the old trigger-key vocabulary, which reopens R1 Gemini P0-05. |
| 5. Cross-doc consistency (7 upstream GDDs, registry, index) | FAIL | **CONCERNS** | 0 / 0 / 0 / 2 | The R1 drift table is closed, apart from the two signature/rank nits. The backfills are faithful to the docs they copy (achievements gate, codex Rule 9, economy Formula H), so they also carry the P0-1, P1-2/P1-3 and P1-5 text (locations listed under those findings). The registry validates clean. |

**P0: 1 | P1: 7 | P2: 7 | P3: 12 (Total: 27)**

R1 Claude baseline: P0 6 · P1 39 · P2 16 · P3 17 (78). **Gate 0.4 (0 P0 / 0 P1) is NOT MET.** All 8 blocking items are contract or text fixes. None needs a redesign.

---

## Round 1 Closure Verification Summary

### R1 P0s, by ID (all 23)

| R1 ID | Theme | R2 status | Evidence / residual |
|---|---|---|---|
| Claude P0-1 · Gemini P0-03 · Codex P0-06 | Replay contradicts history; loser gear stripped; no world-roll transcript | **Closed** | Pre-settlement snapshots plus `"authoritative"` / outcome-conditioned `"reenactment"` (k = 0..31). Consistent across GDD Rule 6, `ADR-0017` §4 and plan Story 1.3. |
| Claude P0-2 · Gemini P0-02 · Codex P0-07 | Rating stride depends on speed; T-2 mirror starvation | **Partially closed, regressed** | The speed-invariant `observer_rating_stride = 4` and always-on T-2 mirrors are closed. The new pause catch-up via `_finish_ratings(true)` brings the same class of defect back through pause timing (**P0-1**). |
| Claude P0-3 · Gemini P0-04 · Codex P0-01/02 | `player == null` blast radius; Spring/HUD paths; detached save | **Closed** | Story 1.0 audit, `_pass_world_only_season()` on `advance_world_only()` with no `_yearly()`, mode-aware persistence, `sync_player()` preserves the 8 fields. One minor text defect remains (**P3-8**). |
| Claude P0-4 | Three sources of truth for mode; `life_over` stays true | **Closed** | One `session_mode` enum plus `detached_origin` plus `sandbox_latched`; 4-value status; `life_over = false` on post-death; POSSESSED death goes to `OBSERVER_GOD`. |
| Codex P0-03 | Post-death strands the estate and stops ratings | **Closed** | Escrow settlement before transition (GDD Rule 2, `ADR-0017` §1.4, codex-karmic backfill); `_start_ratings` guard fix in `ADR-0014`/`ADR-0017`. |
| Claude P0-5 · Codex P0-04 | Possession hydration path; reversible identity and purse handoff | **Partially closed** | Hydration via `hydrate_player_from_record()` on `Character.from_dict()` and reuse of `prior_player` are closed. The purse handoff is still not conservative in either direction (**P1-2**, **P1-3**). |
| Claude P0-6 · Gemini P0-01 · Codex P0-05 | MoneyLedger contract and Formula B conservation | **Partially closed** | Formula B now matches `money_ledger.gd:475–489` and uses `mint/burn(…, "divine")` with an intervention window; I re-derived the examples. The residual is the possess/detach purse handoff (**P1-2**, **P1-3**). |
| Gemini P0-05 | `save["frontend"]` key and value contradictions across 4 docs | **Reopened (ADR-0007 only)** | GDD, `ADR-0017`, UX, plan, save-load and registry agree on 4 keys and the 13-key catalog. `ADR-0007` still carries the old 13-key vocabulary and defaults, and its parser would drop the canonical keys (**P1-1**). |
| Gemini P0-06 | WorldDB schema conflicts; S11 exemption trap vs 25 MiB | **Mostly closed** | Top-level flags, `type: "npc_agency"` hygiene and a byte-budget table are in place. The residual is the `agent` dict / `last_eval_season` contradiction (**P1-5**). |
| Gemini P0-07 | 1280×720 horizontal collision | **Closed** | I re-derived the math: compact Z1 is 790 px; the POSSESSED bar is 1,194 px (hud.md:767 says 1,142); Z6 + Z2 rail is 914 px; Drawer + Z6 leaves a 300 px map; modal x = 370..910. |
| Codex P0-08 | Action delivery vs worker ownership | **Closed** | `TurnController` owns the busy state; refuse, never queue; `replay_spectator_fight` is a `## Job.`. Watch actions during `resolving` are a residual (**P2-7**). |
| Codex P0-09 | Arc concurrency fails at startup and after mass closures | **Closed** | Y1200 bootstrap of 60, 10-season warm-up, `arc_warmup_cap = 10` while active < 55, shared `season_admitted`. |
| Codex P0-10 | Shared actor lock has no producer or collision policy | **Closed** | Tick-owned `actor_claims` created before S8 with a stated priority order. Schema drift between docs is a residual (**P2-3**). |

### R1 P1 themes (Claude P1-1..39 and the Gemini/Codex P1 equivalents)

These are **closed**: trigger-key catalog (GDD/ADR-0017/UX/plan); Qi clamp `0.25..5.0` over a `0.1` floor; Drawer in POSSESSED (`pending_blocker()` guard); `observer_watched` bloat (32 cap, `divine_touched` split, separate 64-entry memorials); stale statuses; replay `situation` enum; tier contradictions (`tier = min(derived_floor, sticky_tier)`, all 9 ranks); pinned NPCs perturbing agency tier; travel speeds (now match `travel-map.md:737`); the 60–80 band; missing formulas; actor lock; S8.3 slot ordering (before `S8_natal_sync` / `S8b_ties`); S8.3 budget and microbenchmark gate; save-size table (I re-summed the columns: 21.65 / 22.50 / 22.94 / 23.46 / 24.52 MiB); lethality bounds (`escape_floor = -0.30` makes `fatal_cap` reachable; I re-derived the examples); 720p fit; possessed top bar fold; `Space` before `ui_accept`; `O` replacing `W`; reads blocked at 10× (`ObserverFrameSnapshot`); wall-time autosave; memorials outside the cap; the visibility predicate (30 / 8 seasons); `CastLifeEngine` 2/1 → 4/2 caps documented against `cast_life_events.json`; plan vs ADR migration phases; 43/43 AC traceability.

R1 P1-35 (duel resolution conflict) is also closed: O(1) `world_fight` in-tick, and `CombatService.resolve()` only for God-Mode forced duels outside the tick.

These are **still open**:
- R1 P1-25 frontend key drift → **P1-1**.
- R1 P1-29 ADR signatures → **P3-8**, **P3-12**.

---

## Remaining Findings

### P0 — Blocking

#### P0-1 · Pause-time rating catch-up makes world history depend on when the player pauses (Track 1; copied to Tracks 4–5)

**Locations:**
- `design/gdd/observer-god-mode.md:253` (Formula C) and `:370` (AC-OG-07)
- `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:180`, `:301`, `:314–315`
- `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:419` (2026-12-14 amendment)
- `design/gdd/time-and-turn.md:254`
- `design/registry/entities.yaml:4260–4261` (Formula C expression and note)
- `production/plans/living-world-observer-god-mode.md:161` and `:178`

**Defect:** `observer_refresh_ratings()` must "apply a fresh catch-up batch immediately via `_finish_ratings(true)` when paused".
- In code, `_finish_ratings(true)` (`game_session.gd:12884–12903`) applies **both** `_rating_prev` and the current `_rating_batch` right away. The normal path applies a batch one season later, in `_roll_ratings` (`:12874`).
- Applied ratings feed the simulation. `world_ticker.gd:1004–1006` (S5 `ratings.world_fight`, `rating_of`) and `:1332–1345` (upset and loot rules) read them on the next tick.
- Formula C's cursor is keyed on `applied_rating_season` (GDD Formula C; `entities.yaml` expression), so an early apply also moves every later stride.
- A pause therefore changes the next season's S5 duel outcomes and the stride schedule. Pauses include auto-pause, and auto-pause is driven by UI-only `save["frontend"].observer_auto_pause` prefs.

This breaks the core promise in Rule 4 / Formula C / AC-OG-07 ("bit-identical across Step/1x/4x/10x/**auto-pause**/reload"). The plan's own test (`plan:178`) asserts both halves of the contradiction. It is the R1 P0-2 defect class (ADR-0002 parity) coming back by another route.

**Fix:**
1. Make the pause refresh **display-only**: compute a preview (`RatingService.peek_*` over a cloned table, or finish the batch without `_apply_batch`) and return it in the `ObserverFrameSnapshot`. Never mutate the live table outside `_pass_season`'s scheduled roll.
2. Alternatively, delete the catch-up and show "ratings as of season X" freshness, which the UX readout already supports.
3. Re-key Formula C on `planned_season` (a schedule fixed by `abs_season`), not `applied_rating_season` (see **P2-2**).
4. Update every location listed above in one pass. AC-OG-07 must assert a bit-identical `state_hash` for a run with N pauses vs 0 pauses.

### P1 — Must fix before Gate 0.4

#### P1-1 · `ADR-0007` amendment still defines the old auto-pause key vocabulary and would drop canonical prefs (Track 4)

**Location:** `docs/architecture/adr-0007-frontend-block-in-saves.md:112–145` (JSON example from `:117`; schema `:139`; parser `:145`).

**Defect:**
- The example and allowlist use `pinned_death`, `pinned_duel`, `hoa_than_ascension`, `sect_war`, `sect_succession`, `vassal_rebellion`, `sect_fall_founding`, `secret_realm`, `beast_tide_incursion`, `pinned_arc_stage`, `pinned_breakthrough`, `pinned_bond`, `era_milestone` and an optional `"preset"` key.
- The canonical catalog elsewhere (GDD Rule 5 table, `ADR-0017` §3 at `:183`, UX §3.4, plan `:170`, registry) uses different keys: `watched_npc_death`, `watched_npc_duel`, `world_realm_ascension_hoa_than_plus`, `watched_sect_war_or_treaty`, `watched_sect_succession_or_rebellion`, `world_catastrophe_or_cycle`, `watched_npc_arc_climax`, `watched_npc_realm_breakthrough`, `watched_npc_major_bond`, `watched_arc_stage_advance`, `world_artifact_forged_or_claimed`, `world_era_change` and `run_until_target_reached`.
- Defaults differ: arc stage is `true` here vs `false`; bond is `false` here vs `true`.
- The parser "copies only allowlisted trigger keys", so an implementation built from `ADR-0007` silently discards every canonical pref.

`ADR-0007` is the Accepted ADR that owns `save["frontend"]`, so this outranks the others at implementation time. It reopens R1 Gemini P0-05 and Claude P1-25.

**Fix:** Replace the `ADR-0007` example, allowlist and defaults with the 13 canonical keys, copied from GDD Rule 5. Either add `spoiler_safe_duels` as a declared 14th non-trigger pref or keep it out (see **P2-6**). Drop `"preset"` or declare it. Add a registry or grep check so `pinned_death` cannot reappear.

#### P1-2 · Possession purse handoff duplicates whole stones and loses the fractional remainder; AC-OG-14 asserts an impossible state (Track 1)

**Locations:**
- `design/gdd/observer-god-mode.md:138`, `:226`, `:377` (AC-OG-14)
- `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:118`
- plan `:235`
- `design/gdd/regional-economy-trade.md:615`

**Defect:** Here is the prescribed order run against the code.
1. `hydrate_player_from_record()` uses `Character.from_dict()`, which sets `player.linh_thach = _as_int(d, "linh_thach")` (`character.gd:1487`). The host's purse (say 12.75) is now in the live player as 12, and the record keeps 12.75. Neither `observer-god-mode.md:138` nor `ADR-0017:117–118` zeroes the hydrated purse.
2. `transfer("npc:"+pid, "player", 12, "possess")` (`money_ledger.gd:56–92`) moves another 12. The player now holds 24: 12 stones minted outside the books. The player purse sits outside M, so `|gap|` alone cannot catch this duplicate. The AC must also assert the player's purse.
3. Setting `is_player = true` takes the record out of M (`money_in_world` skips player records). The 0.75 that "stays deterministically on `npc:pid`" leaves M without a booking. `sync_player()` later overwrites the record's `linh_thach` with the player's 24.

So `|gap| < 1e-5` fails, and AC-OG-14 ("0.75 left on `npc:N.id`, `|gap| < 1e-5`") cannot pass. The shipped heir path already solves this case: `_promote_heir_purse` (`session_succession.gd:1132–1152`) zeroes `new_p.linh_thach`, transfers the NPC balance, and routes the remainder to `pool:<market sect>` (`"succession_rounding"`) or burns it.

**Fix:** Possession must reuse the `_promote_heir_purse` pattern:
1. Zero the hydrated player purse.
2. Transfer `floor(purse)` with `"possess"`.
3. Route the fractional remainder to the market pool, or burn it with the cause `"possess_rounding"`, **before** `is_player = true`.

Rewrite AC-OG-14 to assert: player purse == floor(P); record remainder routed or burned and booked; `|gap| < 1e-5` over the transition season.

#### P1-3 · Detach purse handoff: GDD and ADR prescribe opposite orders and both break conservation (Track 1)

**Locations:**
- Mark, then transfer: `design/gdd/observer-god-mode.md:43–44` and `:140`
- Transfer, then mark: `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:113` and `:121`; plan `:236`
- AC-OG-03 (`observer-god-mode.md:366`) has no ledger assertion

**Defect:** `sync_player()` has already copied the player purse L into the record. `_mark_prior_player()` sets `old_rec.linh_thach = s.player.linh_thach` whenever the player is the record (`session_succession.gd:670–680`). `MoneyLedger._find_slot` (`money_ledger.gd:521–538`) resolves `npc:<pid>` to the record regardless of `is_player`, so both transfers below really move money.
- **ADR order** (transfer `player → npc:` L, then mark): the record becomes 2L, then mark sets it to the player's now-zero purse, so the record ends at 0. `player_net` = −L and ΔM = 0, so **gap = −L**: the host's whole purse is destroyed.
- **GDD order** (mark, then transfer): mark sets record = L and `is_player = false`; the transfer adds L, so the record = 2L. ΔM = +2L and `player_net` = −L, so **gap = +L**: the purse is duplicated.

**Fix:** Use one canonical sequence in GDD, ADR and plan:
1. `sync_player()`.
2. `_mark_prior_player()`, which moves the purse onto the record.
3. Book only the boundary crossing, with no second balance move. Add a `MoneyLedger.release_player_purse(n, "detach")` that does `player_net -= n` while the purse moves onto the now-counted record. Equivalently: zero the record, then `transfer("player", "npc:"+pid, L, "detach")`, then mark without re-copying.

Add `|gap| < 1e-5` to AC-OG-03, and to AC-OG-14's detach leg.

#### P1-4 · Possessed-host death follows two mutually exclusive pipelines (Track 1)

**Locations:**
- `design/gdd/observer-god-mode.md:155` (POSSESSED → `OBSERVER_GOD` "on death → *Keep Watching World*")
- `design/gdd/observer-god-mode.md:286` ("settle the host's estate/succession normally via `WorldTicker.npc_death()`")
- `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:88` (POSSESSED row: "on death via `enter_observer_mode(\"post_death\")`") and `:112` (which requires `life_over == true` and settles escrow itself)
- AC-OG-02(c) (`observer-god-mode.md:365`)

**Defect:**
- Path A is the player death flow: `life_over`, the SuccessionScreen, then `enter_observer_mode("post_death")` with escrow settlement.
- Path B is the NPC death flow, `npc_death()`. It settles the estate and sect succession directly, but the host has `is_player == true`.

Following both settles the estate twice. Following only B leaves `life_over` and the SuccessionScreen undefined. It is also unspecified whether the SuccessionScreen (heir and rebirth CTAs) appears in a sandbox, where choosing an heir would re-enter mortal play. That transition is forbidden by the monotonic `sandbox_latched` (`:158`).

**Fix:**
1. Name one sequence. Recommended: mark the host's death through the player death path (one estate settlement); skip the SuccessionScreen in sandbox; auto-transition to `OBSERVER_GOD` through the same detach-style release (`_mark_prior_player`), with the purse booked per P1-3.
2. State that `npc_death()` is **not** called for the player record.
3. Extend AC-OG-02(c) to assert exactly one estate settlement and `|gap| < 1e-5`.

#### P1-5 · Formula A's `overdue` term contradicts the omitted Tier-2 `agent` dict; ADR-0011 drops `last_eval_season` (Track 2; copied to Tracks 4–5)

**Locations:**
- `design/gdd/npc-agency-and-arcs.md:25` ("`agent` sub-dict … omitted when default Tier-2 idle"), `:153–154`, `:163` (`last_eval_season` "persisted (`agent`)", range `-1..`)
- `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:407–408` (agent fields omit `last_eval_season`)
- `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:232` and plan `:81` (include it)
- `design/registry/entities.yaml:4309` (Formula A expression)

**Defect:** An idle Tier-2 agent has no `agent` dict, so it has no `last_eval_season`.
- If the default is −1, `overdue` is true **every season** for about 3,200 idle Tier-2 agents. That breaks the ~1,287 evals/season budget and the `S8.3 ≤ 15 ms` gate.
- If evaluating writes `last_eval_season` back, every Tier-2 agent gets a dict after its first eval. That breaks the save model's "omitted when idle" assumption (the ~1,800–2,000 agent dicts in the byte table).
- The `ADR-0011` schema has no slot for the field at all.

**Fix:** Drop `last_eval_season` from storage and make `overdue` derivable. Keep `last_tier_change_season` only on promoted or demoted agents (who already have a dict), and define `overdue := (abs - max(last_tier_change_season, slot_phase_start)) >= cadence`. Alternatively, keep a transient in-memory `PackedInt32Array` rebuilt deterministically on load from `(person_slot, tier, abs_season)`. Align `ADR-0011:407–408`, `ADR-0017:232`, plan `:81` and the registry expression to whichever choice is made.

#### P1-6 · "Non-perturbing" `observer_watched` cannot give a bit-identical `state_hash` as specified (Track 2; also #50)

**Locations:**
- `design/gdd/npc-agency-and-arcs.md:443` (AC-NA-01)
- plan `:137` and `:141` (Story 1.1b: "two observers with different watchlists produce bit-identical 20-season `state_hash`")
- `design/gdd/observer-god-mode.md:63` (Rule 5)
- `design/gdd/living-world-tick.md:59` (S11 "never compacted" amendment)

**Defect:** `observer_watched` is stored **on `people[pid]`** and also exempts the record from S11 compaction. It also changes replay capture into `w_observer_state.replay_descriptors`. Two runs with different watchlists therefore differ in the people table, in compaction outcomes for dead watched NPCs, and in `w_observer_state`. Any whole-world `state_hash` differs, so the AC fails by construction. Even the shipped digest (`tools/perf/world_ticker_profiler.gd:280–305`) hashes `db.count("events")` and `db.count("people")`, and S11 retention of a watched NPC's events changes those counts. The tests cannot tell "perturbs the simulation" apart from "changes the stored record". There is a deeper risk too. Formula A's `person_slot` comes from `WorldDB.person_slots_view()` (`#51:162`). If compaction changes slot assignment, watching an NPC moves other agents' cadence phase, which is a real simulation perturbation. The docs do not rule this out.

**Fix:**
1. Define a **simulation-projection hash** that excludes `observer_watched`, `w_observer_state`, `replay_descriptors`, and the compaction state of records retained only because of `observer_watched`.
2. Add an invariant that no simulation step reads a record retained only for being watched (S5/S8 samples draw from living records only), and that `person_slot` does not depend on compaction state.
3. Alternatively, move the watch bit off `people[pid]` into `w_observer_state` and run S11 retention from that set.

Rewrite AC-NA-01 and the Story 1.1b test against the projection hash.

#### P1-7 · UX focus-ring spec contradicts the Art Bible, and the BLOCKING screenshot gate enforces the contradiction (Track 3)

**Locations:**
- `design/ux/observer-and-chronicle.md:30–31` and `:612`
- plan `:191` and `:253`
- `design/art/art-bible.md:575`

**Defect:** The UX spec prescribes "dark ink outer keyline (`#1E1915`)" on parchment and a brass ring on wood, and attributes this to "Art Bible §4". The Art Bible says: "Focus ring | Double ring: bone outside, ink inside | **The same on wood and parchment**". `#1E1915` (and `#C8B998`) are not in the Art Bible palette. AC-OG-18's screenshot gate signs off "Art Bible compliance" against the UX values, so either the gate fails or the Art Bible is violated.

**Fix:** Replace the UX ring spec with the Art Bible's double ring (bone outer, ink inner, the same on both surfaces), using palette tokens rather than new hex values. If a surface-matched ring is really wanted, take it to the art-director as an Art Bible amendment first.

### P2 — Should fix

- **P2-1 · Mid-run detach never states what happens to the abandoned Fated life's karma and `Lives` entry (Track 1).**
  - **Locations:** `observer-god-mode.md:43–44`; UX modal `observer-and-chronicle.md:151–167`.
  - **Defect:** The blanket codex rule (`codex-karmic-carryover.md:200`, Rule 9: no writes while `observer_mode`) implies the life gets **no** `Lives` entry and **no** karma, ever, because it never dies as a player. The GDD never says so, and the modal warns only about achievements and Codex discoveries.
  - **Fix:** State in Rule 2 that the detached life's karma and `Lives` entry are forfeit. Add the line "This life will not be recorded in your Lives or earn karma" to modal 1.2b.
- **P2-2 · Formula C stride is ambiguous (4 vs 5 seasons) (Track 1).**
  - **Locations:** `observer-god-mode.md:238`; `entities.yaml:4260`.
  - **Defect:** `run_ratings_this_season` keys off `applied_rating_season`, but batches apply one season after planning (`_roll_ratings`). The plan-to-plan gap is 4 or 5 depending on whether `applied_rating_season` is stamped with the planned season or the apply season, and the docs do not say which.
  - **Fix:** Use `run = (abs_season - anchor) mod stride == 0` on a fixed anchor, and persist only `planned_season` for validation.
- **P2-3 · `actor_claims` schema drift (Track 2).**
  - **Locations:** `#51:70` and `ADR-0017`/plan `:80` give `{owner: "cast_life"|"scripted"|"evergreen"|"arc:<id>", until_season}`; `ADR-0011:399` and `ADR-0014:405` give `{owner, arc_or_event_id, until_season}`.
  - **Defect:** `load_dict()` rejects "structurally malformed" optional records, so a validator built from one doc rejects saves written to the other. Non-arc owners also carry no event ID, so a claim cannot be released when its event is invalidated.
  - **Fix:** Use `{owner: String, ref_id: String, until_season: int}` in all five places.
- **P2-4 · The AC-NA-12 save-gate horizon is not executed by any planned gate (Track 2).**
  - **Locations:** `#51:93` (byte table to Y2000, 3,200 seasons), `:454` (AC-NA-12, titled "800-Season" yet checks Y2000); plan Story 4.3 gate 2 (Y1200–Y1400 only); `ADR-0011`/`ADR-0014` ("100–200 simulated years").
  - **Fix:** Either add a Y2000 checkpoint to the soak gate, or cut AC-NA-12 to Y1400 and mark the Y2000 column as a projection.
- **P2-5 · AC-NA-17 tolerances cannot be tested (Track 2).**
  - **Location:** `#51:459`.
  - **Defect:** ±5% on ~3 Hóa Thần (±0.15) and ~27 Nguyên Anh (±1.35) is below integer resolution. "Mortal KPIs unregressed" has no metric list.
  - **Fix:** Use absolute bands for small tiers (Hóa Thần 2–5, Nguyên Anh 22–32, in line with the difficulty targets). Name the KPI set with thresholds, e.g. the `ape5` 69/55/33/27 baselines ± a stated margin.
- **P2-6 · `spoiler_safe_duels` breaks the strict 13-key validation (Track 3).**
  - **Location:** `observer-and-chronicle.md:370` adds `"spoiler_safe_duels": bool` inside `observer_auto_pause`.
  - **Defect:** GDD Rule 5 and the `ADR-0007` parser accept only the 13 catalog keys, so the pref is dropped on load.
  - **Fix:** Make it a separate declared frontend key, which turns "4 observer keys" into 5 and must be synced everywhere, or add it to the parser as a named non-trigger field.
- **P2-7 · Watch / Star / Pin behaviour while `resolving == true` is unspecified (Track 3).**
  - **Location:** `observer-and-chronicle.md:476` (§5.3; Watch/Star/Pin are `## Action.`).
  - **Defect:** `ADR-0006` says mutating clicks are refused, never queued. The God-Mode drawer has a "latch pause, disable" rule; watch toggles have none.
  - **Fix:** State that they are refused with a "Finishing current season…" tooltip and stay disabled until `BackgroundCall.finish()`, matching the Drawer rule.

### P3 — Nits

1. **`sandbox_mode` is defined two ways (Track 1).** `observer-god-mode.md:31` uses `sandbox_latched OR session_mode in {OBSERVER_GOD, POSSESSED_SANDBOX}`; `ADR-0017:78` uses `sandbox_latched` only. They agree only because entering those modes latches. Use the ADR form in both.
2. **Flash limit differs (Track 3).** UX `:32`/`:408`/`:453` say "≤ 3 flashes/s, ≥ 350 ms"; GDD `:326` and plan `:257` say "≤ 2". Pick one (the Art Bible ceiling is 3/s; 2/s is stricter and fine) and use it everywhere.
3. **Esc ladder is not verbatim (Track 3).** `observer-and-chronicle.md:262` claims it is "synced verbatim with `hud.md`", but the step order differs (IME/tooltip/modal vs hud's breakthrough banner/confirm/tooltip). Copy hud.md's list exactly, or drop the claim.
4. **Banner overlaps Z1 (Track 3).** The banner is at "y = 48–56 px" (`:62`, `:105`, `:399`), while Z1 is a 56 px strip (`:58`, `top_bar_height`). That overlaps by up to 8 px. Anchor it at `y = top_bar_height + 4`.
5. **Glyph registry gaps (Track 3).** The `☠` and `⏸` wireframe glyphs (`:382`) are missing from the glyph registry (`:40–48`), so `G_tofu == 0` is not guaranteed. Add production assets for both.
6. **`status_*` icon mapping (Track 3).** `observer-and-chronicle.md:48` maps 🔒/⚠ to `assets/icons/ui/status_lock.png` / `status_warn.png`. R-2 (`.claude/rules/ui-code.md:24`) bans `status_*` in headers, tabs, KPI tiles, entity cards and choice pills. The spec names no such surface for these glyphs, so this is a nit for now. Map them to `badge_*` / `seal_*` anyway, so they cannot leak into a banned surface later.
7. **API marked verified too early (Track 3).** `observer-and-chronicle.md:614` marks `accessibility_should_reduce_animation()` as "verified in Phase 2 probe", but plan `:246` schedules that probe before Story 2.3. Mark it "to verify (Story 2.3 probe)".
8. **`observer_step` argument count (Track 4).** Plan `:164` gives `observer_step(speed_id, auto_pause_prefs)` with 2 arguments; `ADR-0017:166`/`:313` give 3 (`run_until`). Add `run_until` to the plan.
9. **Invalid type (Track 4).** `ADR-0017:101` (Story 1.0 audit list) says "`sheet()` returning `{}`", but `sheet()` is typed `-> StatSheet` (`game_session.gd:771`). Say "returning `null` / an empty `StatSheet`".
10. **AC-OG-25 test tier (Track 4).** Plan `:381` claims "zero mismatched file tiers", but AC-OG-25 is typed Integration (`:411`) and lists only `tests/unit/` suites. Retype it as Logic, or add an integration suite.
11. **Tier-1 rank list (Track 5).** `ADR-0014:400` lists Tier-1 senior ranks as `Ties.DAO_LU_CELIBATE_ELDER_RANKS` (7 ranks, `ties.gd:30–38`). `#51:256` defines `SENIOR_AND_CORE_RANKS` as 9 (adding `chan_truyen` and `chap_su` from `sect_members.gd`). Cite `SENIOR_AND_CORE_RANKS` in `ADR-0014`. The plan calls it "shipped"; it is a composed set, so say "composed from shipped `ties.gd` + `sect_members.gd`".
12. **`seed_arc_for` signature (Track 5).** `observer-god-mode.md:396` (OQ3 "RESOLVED") gives `seed_arc_for(s, family_id, role_map, cause_ref)`; `ADR-0017` and plan `:37` lock `seed_arc_for(db, gd, abs_season, game_seed, params)`. Update the GDD's OQ3 text.

---

## Notes for the remediation lane

- **Batch 1 (contracts):** P0-1, P1-2, P1-3 and P1-4 all touch `observer-god-mode.md` Rules 2/4/8, Formula C, `ADR-0017` §1.4/§3 and plan Stories 1.3/2.2. One writer should take them together so the purse and death sequences land consistently. P0-1 also needs the four copied texts updated (`ADR-0014`, `time-and-turn.md:254`, `entities.yaml:4261`, plan `:161`/`:178`).
- **Batch 2:** P1-5 and P1-6 are `#51` plus `ADR-0011` schema work.
- **Small fixes:** P1-1 is a single-file `ADR-0007` rewrite of one block. P1-7 is a UX/Art Bible wording fix.
- **What I verified clean and did not report:** Formula B and D worked examples; the `#51` Formula D mortality examples (0.322 / 0.65 / 0.02 / 0.238); the save-size column sums; the 720p and 1080p layout arithmetic; travel speeds vs `travel-map.md:737`; `cast_life_events.json` counts (246 featured / 154 scenarios / 12 courtships / 16 arrivals); 43/43 AC parity across GDDs, ADR-0017 and the plan; `registry.sh validate` clean; the shipped `session_persistence.gd:329` 3-value status allowlist and `map_save_coordinator.gd` 4-key frontend parser (both correctly listed as Story 1.0 targets).
