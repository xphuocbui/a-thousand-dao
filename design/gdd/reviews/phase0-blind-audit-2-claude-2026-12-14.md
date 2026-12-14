# Phase 0 Blind Cold-Eyes Audit #2 — Living World Package (`#50` / `#51` / UX / `ADR-0017` / Master Plan)

> **Reviewer**: Claude Opus 5.5 (High) — independent blind review sub-agent
> **Date**: 2026-12-14
> **Blindness**: No file under `design/gdd/reviews/` or `production/session-state/` was read, listed or searched; no `git log` / `git diff` / `git show` was run. Every finding below was checked directly against the live tree (`src/`, `assets/data/`, `tests/`, `design/art/art-bible.md`, the design docs in scope), and `bash .agents/scripts/registry.sh validate` was run.
> **Method**: Contract claims were traced to shipped GDScript (`money_ledger.gd`, `session_succession.gd`, `game_session.gd`, `world_db.gd`, `world_ticker.gd`, `world_ticker_pruning.gd`, `talent_place.gd`, `land_qi.gd`, `ties.gd`, `sect_members.gd`, `tribulation_runner.gd`, `codex.gd`, `map_save_coordinator.gd`) and data (`cast_life_events.json`, `world_continent.json`, `world_history.json`). The formula examples were recomputed by hand, and every row of the UX pixel-budget table was recomputed.

---

## Executive Summary

| Track | Scope | Verdict | P0 | P1 | P2 | P3 |
|---|---|---|---:|---:|---:|---:|
| **1** | GDD `#50` Observer & God Mode | **CONCERNS / NEEDS REVISION** | 0 | 2 | 3 | 1 |
| **2** | GDD `#51` All-Agent NPC Agency & Arcs | **CONCERNS / NEEDS REVISION** *(carries the shared P1-2 text in Rule 1(c) / AC-NA-01)* | 0 | 0 | 2 | 0 |
| **3** | UX specs & Art Bible compliance | **PASS / APPROVED** *(advisories only)* | 0 | 0 | 1 | 1 |
| **4** | `ADR-0017`, ADR-0007/0011/0014 amendments, `architecture.md`, Master Plan | **CONCERNS / NEEDS REVISION** | 0 | 1 | 0 | 3 |
| **5** | Cross-doc consistency, upstream GDDs, registry | **PASS / APPROVED** *(advisories only; `registry.sh validate`: 751 entities, 0 errors)* | 0 | 0 | 1 | 3 |

**Exact Finding Counts:** `P0: 0 | P1: 3 | P2: 7 | P3: 8 (Total: 18)`

Each finding is counted once, under the track that owns it. Where a finding's text is repeated in other documents, the finding lists every file to fix.

**Verified sound** (checked, not just read): MoneyLedger conservation on the Possess and Detach legs. The zero-before-transfer ordering gives exactly `gap_w == 0`, because `money_in_world()` excludes `is_player` rows and `WorldDB._note_person()` re-binds `_player_id` on `put`. The Formula B worked example. The Formula A/D/E/F/G/K arithmetic and examples in `#51`. The `654²` packed-array sizes (1.63 MiB each). All 8 UX pixel-budget rows at 1280×720 and 1920×1080. The Art Bible palette, contrast pairs, focus ring and §7.17 icon rules. The Esc ladder, which is the same verbatim in `hud.md:844-855` and UX §2.4. AC-ID parity (26 + 17) across GDDs, ADR and plan. Data counts: 246 featured cast, 154 scenarios, shipped caps 2/1, 1,494 places, 670 routes, 654 route-touched places, 50 + 11 sects, 34 legendary items, 2,014 people, 1,011 events. Shipped APIs: `Ties` constants, `Ties.set_master`, `SectPolitics.open/close_scripted_war`, `RatingService.world_fight` / `peek_person`, `CombatPower.duel`, `WorldTicker.npc_death`. The S8 ordering (`S8_cast_life` → evergreen → procedural marriages → `S8_natal_sync` → `S8b_ties`).

---

## Detailed Findings

### P0 — Blocker

None.

### P1 — Must-Fix Before Phase 1 Coding

#### P1-1 (Track 4, also Track 1) — Possessed-host death "short-circuit" nulls `s.player` and clears `life_over` *inside* `end_life()`, which breaks the 13 shipped call sites that expect a dead-but-non-null player after death

- **Where:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:113` (§1.4 "Possessed-Host Death — Single Pipeline", step 3), `:88` (state table). Also `design/gdd/observer-god-mode.md:41` (Rule 2 bullet 4), `:304` (Edge Case), `:163` (state table); `production/plans/living-world-observer-god-mode.md:25, 133, 241` (Story 1.1b / 2.2).
- **Evidence:** The contract says death "executes strictly through `SessionSuccession.end_life()`" and then, as step (3), "short-circuit post-settlement sandbox death … clear `life_over = false`, null `s.player = null` & `s.ticker.player = null`". But `end_life()` is called synchronously from the **middle** of 13 player actions (`grep 'end_life(' src/gameplay` → 13 sites: `game_session.gd:1646, 7411, 8435, 8874, 9146, 9182, 9247, 10802`, …), and those callers keep running after it returns:
  - `game_session.gd:1880-1896` (`cultivate()`): `if r.died: break` … then **unconditionally** `gd.realm_label(player.realm_index, player.stage)`. With `s.player == null`, this is a null-instance crash.
  - `game_session.gd:1645-1650` (`_pass_season` step 17) sets `out.died = true` and returns. Every multi-season loop, `SessionMultiRunner` and `TurnController` then keys on `r.died` / `life_over == true` to stop. Resetting `life_over = false` inside `end_life` makes `is_life_over()` false again before the caller has seen the death.
  - `end_life()` itself goes on, **after** settlement, to use `s.player` (epitaph, `codex.record_life(s, …)`, memorial snapshot, `summary`, `s.life_ended.emit(summary)`, `session_succession.gd:330-456`). Shipped behaviour everywhere is that, after death, `player` stays a dead `Character` until an explicit later action (`succeed_heir`, `end_playthrough`, `new_game`).
- **Fix:** Split the pipeline. `end_life()` keeps its shipped postcondition (`life_over = true`, `s.player` = dead Character). In sandbox, it only (a) computes `is_continue = … and not is_sandbox_mode()`, (b) skips Codex/karma/stele, and (c) sets a transient `_pending_sandbox_death := true` (or `playthrough_status = "ended"` plus a sandbox flag). A separate **`## Action.` `finalize_sandbox_death()`** — or `enter_observer_mode("post_death")` reused with an `OBSERVER_GOD` branch, called by `MapScreen` / `TurnController` after the action's `result.events` delivers `life_ended` — then runs `_mark_prior_player(s, prev_id, false, true)`, nulls `s.player` / `s.ticker.player`, clears `life_over`, and sets `OBSERVER_GOD`. State this in ADR §1.4, GDD Rule 2.4 / Edge Cases / state table, and Plan Story 2.2. Add an AC-OG-02(c) clause: "a sandbox host dying inside `cultivate(10)` returns `{ok:true, died:true}` without error, and the follow-up finalize leaves `player == null`".

#### P1-2 (Track 1, shared with Track 2/4 text) — The "zero S2 age-flush via `peek_record`" contract and AC-OG-08 cannot be met as written: `WorldDB.peek_record()` *does* flush deferred `_s2_age`

- **Where:** `design/gdd/observer-god-mode.md:71` (Rule 5, "Zero-flush write rule … preventing S2 deferred `_s2_age` writeback side effects") and `:389` (**AC-OG-08**: "strictly via `db.peek_record("people", pid)` **with zero S2 age-flush** or dirty marks"). Repeated in `design/gdd/npc-agency-and-arcs.md:27` (Rule 1(c)), ADR-0017 `:169, :195, :341`, and Plan `:27, :139, :143, :173`.
- **Evidence:** `src/gameplay/world/world_db.gd:1967-1983` `_fetch_record(table, id, mark_dirty=false)`: `if _slots_on and (mark_dirty or _any_age_dirty): … if _any_age_dirty: sync_age_slot(sl)`. `sync_age_slot` (`:315-326`) writes `d_rec["age"] = _s2_age[sl]` and can set `d_rec["aged_old"] = true`. The doc comment on `:1992` says so: *"Read-only record lookup … (flushes deferred age without dirtying SoA/colony)"*. `peek_record` only avoids the *dirty marks*. It does not avoid the age writeback.
- **Impact:** A Logic test that asserts "zero S2 age-flush" (for example by checking `_s2_age_dirty[sl]` before and after) fails on shipped code. The non-perturbation guarantee is probably still true, because the flush writes the identical float and `aged_old` is threshold-idempotent. But the contract states a false mechanism, and an implementer may "fix" `peek_record` to match it.
- **Fix:** Reword everywhere as "zero dirty marks (no `mark_s2_dirty_slot`, no colony dirty, no `mark_hook_dirty`, no `put`); the deferred-age flush performed by `peek_record` is value-idempotent." Change AC-OG-08 / AC-NA-01 to assert bit-identical `sim_projection_hash` plus zero dirty marks, not "zero age-flush". Alternatively, add a dedicated `WorldDB.set_person_flag(pid, key, value)` that touches `_tables.people[pid]` directly, and cite that instead.

#### P1-3 (Track 1, also Track 4) — The 10× "~5.5–8 seasons/s, ~50–73 s per century" and stride-4 design ignore that a full rating batch must *finish* before it applies at `X + 2`

- **Where:** `design/gdd/observer-god-mode.md:55` (Rule 4) and Formula A Output Range (`:201`); Formula C (`:243-273`); ADR-0017 §3 and the Summary; ADR-0014 amendment §4; UX OC3 tooltip (`observer-and-chronicle.md:242`).
- **Evidence:**
  - Every throughput figure is qualified "(native, **ratings off**)". Observer Mode, though, runs ratings by design: stride-4 full batches, `ratings_enabled` defaults on, and AC-OG-01 / AC-OG-07 test "ratings on".
  - A full batch is `season_fight_budget = 60,000` fights, "~17.6 CPU-s (~2.5 s wall time on 8 workers)" (`design/gdd/power-rankings.md:469, 661`). AC-PR-51 (`:810`) allows up to **≤ 15 s**.
  - The shipped apply path blocks until the batch completes: `_roll_ratings()` → `_apply_batch(prev)` → `_complete_batch(b)` → `b.finish()` (`game_session.gd:12874-12937`).
  - At 10× a stride batch planned at `X` therefore has only ~2 ticks (≈ 0.25–0.36 s) of overlap before season `X + 2`'s `_roll_ratings()` waits ~2.2 s for it. Real throughput with ratings on is ≈ 4 seasons / (4 × ~0.14 s + ~2.2 s) ≈ **1.4–1.5 seasons/s**. That is slower than the 4× target (300 ms per season = 3.3 seasons/s), so 4× and 10× become indistinguishable, and a century takes ≈ 4.5 minutes, not 50–73 s. Mirror-only batches (`budget = 0`) are unaffected.
- **Fix:** Choose, document and test one of:
  - (a) an Observer-specific `observer_season_fight_budget`, sized so that batch wall time ≤ `observer_rating_stride − 2` ticks at 10×. This is simulation data, so it is still speed-invariant.
  - (b) a larger stride (8–12) with the same check.
  - (c) a "ratings off" default for Observer.
  
  Restate the 1×/4×/10× throughput with ratings **on**. Add a performance AC (for example AC-OG-25b: "10× sustains ≥ N seasons/s over 40 seasons with ratings on, on the release export, 8 workers").

### P2 — Should-Fix / Improvement

#### P2-1 (Track 1) — "Keep Watching World" step 1 re-finalizes awards and Lives that `end_life()` already wrote; idempotency is unspecified

- **Where:** `design/gdd/observer-god-mode.md:38` (Rule 2 step 1), AC-OG-02 (`:383`), ADR-0017 `:111` step (1).
- **Evidence:** `session_succession.gd:338-339` already calls `s.codex.record_life(s, cause, …)` unconditionally at death ("Always writes regardless of birth mode, `cheated`", `codex.gd:77`). Continue-mode karma is already credited at death (`s.karma += s._last_death_karma_earned`, `session_succession.gd:~392`). Calling "finalize … Lives entry ONCE" again at `enter_observer_mode("post_death")` either double-writes or is a no-op, and the doc doesn't say which.
- **Fix:** State that `enter_observer_mode("post_death")` performs **no** Codex, karma or achievement writes, because they were finalized by `end_life()`. Rewrite AC-OG-02(a/b) to assert the Lives count is unchanged across the transition. Also say what happens to Continue-mode karma already banked into `s.karma` when the heir is forfeited.

#### P2-2 (Track 1) — Formula D places the `0.1` floor on base density, but the shipped floor is on the *stacked* `q_i`; the output range does not match the code path it claims to scale

- **Where:** `design/gdd/observer-god-mode.md` Formula D (`:276-297`), AC-OG-13 (`:390`).
- **Evidence:** `talent_place.gd:6` floors the **total stacked density** (`raw_i = root_i · max(q_i, 0.1)`). `LandQi.stacked_density(…, d4, …)` (`land_qi.gd:191-224`) sums `d4 + l3 + l2 + l1 + bonus` with no `0.1` floor on `d4`. If `qi_mult_divine` scales D4 only (as the GDD says), a `density = 0.0` place gives `d4' = 0`, not `0.025`. The AC's `0.025/0.50` expectations test a quantity the engine never computes.
- **Fix:** Define `d4' = qi_mult_divine · place_base_density` (scaling layer D4), keep the 0.1 floor where TalentPlace applies it (on `q_i`), and recompute the AC-OG-13 expectations as `{0.0 → 0.0, 1.2 → 0.30 / 6.0}` for D4.

#### P2-3 (Track 1) — "Live rating table mutations occur ONLY inside `_roll_ratings()`" contradicts the shipped post-action panel and `#50` Rule 8

- **Where:** `design/gdd/observer-god-mode.md:58`, `:266`; ADR-0014 amendment §4.
- **Evidence:** `game_session.gd:12946-12952` `_sync_and_rate()` calls `ratings.refresh_person(…)` / `ratings.run_panel(player, …)` synchronously after player actions (AC-PR-39). `#50` Rule 8 (`:149`) and AC-OG-24 require "immediately refreshes `StatSheet` and power rating" for the possessed self-target, which is the same out-of-roll mutation.
- **Fix:** Scope the invariant to detached observer states (`player == null`). Say explicitly that `MORTAL_PLAY` and `POSSESSED_SANDBOX` keep the shipped synchronous post-action player panel.

#### P2-4 (Track 2) — The "< 30 ms" all-pairs routing build is not credible for the GDScript reference oracle

- **Where:** `design/gdd/npc-agency-and-arcs.md:59` (Rule 4), Formula C (`:192`, `:213`); ADR-0014 amendment §1; Plan Story 3.0.
- **Evidence:** Filling two `654 × 654` packed tables is 427,716 cells × 2 writes, plus 654 single-source shortest-path runs over a 670-edge graph. At typical GDScript throughput (tens of millions of simple ops/s), the writes alone take tens of ms and the Dijkstra runs take hundreds. The budget is stated without a backend, and `WORLD_SIM_FORCE_GDSCRIPT=1` must also build the table.
- **Fix:** Give a per-backend budget (native < 30 ms; GDScript oracle measured in Story 3.0), or cache the matrix keyed on `world_continent.json` `map_version` / `data_version`. Add the build time to the Story 3.0 microbenchmark gate.

#### P2-5 (Track 2) — Non-perturbation invariant (a) ("no simulation step reads dead watched-only records") is asserted, not audited; S11 retention can cascade through shared events

- **Where:** `design/gdd/npc-agency-and-arcs.md:27` (Rule 1(a)); `#50` Rule 5.
- **Evidence:** S11 decides compaction per record from its events (`world_ticker_pruning.gd:89-111` `_has_chronicle_or_biography_event`, `:115-200` `compact_dead_strangers`, `:271+` `prune_old_events`). Keeping a watched record's events also keeps events it shares with other dead or living people. That can change whether *another* dead record is compacted to a stub (`:186`), and what living NPCs' `events_of()` return. Dead-record readers outside S5/S8/S8.3 (heir and kin indices, `KarmicRules.heir_candidates`, `_collect_tie_cause_events`, Families) aren't enumerated.
- **Fix:** List the dead-record and event readers checked in Story 1.1b. Add an AC-NA fixture that watches and unwatches ≥ 32 NPCs that later die, across 200 seasons, and asserts an identical `sim_projection_hash`, including NPCs that share events with them.

#### P2-6 (Track 3) — ~30 required painted `128×128` UI icons don't exist, with no production story, budget or placeholder rule

- **Where:** `design/ux/observer-and-chronicle.md:36-50` (Icon Registry); AC-OG-18 (retained screenshots); Plan Story 1.4 / 2.3 / Risk R8.
- **Evidence:** Checked on disk: `badge_clock_pause`, `badge_watch_star`, `seal_thien_dao`, `badge_observer_eye`, `badge_cat_death`, `medal_observer_elite` and `badge_warn_brass` are all **missing** in `assets/icons/ui/` (only `badge_lock_brass.png` exists). Art Bible §7.17 bans the Unicode fallback in chrome, so UI screenshots can't pass AC-OG-18 without the art.
- **Fix:** Add an icon production story (count, image quality, cost) ahead of Story 1.4. Specify the interim `PlaceholderArt` texture (the project's magenta "PLACEHOLDER" convention) so builds are honest and screenshots are clearly not final.

#### P2-7 (Track 5) — Bidirectional dependency gap: `combat.md` and `power-rankings.md` don't back-link `#51`

- **Where:** `#51` Dependencies (`npc-agency-and-arcs.md:400`) lists **Combat (`#21`) & Power Rankings (`#44`)** as **Hard** upstream (O(1) `world_fight`, `rating_rank <= 50` in the Formula E tier floor).
- **Evidence:** `grep -c npc-agency-and-arcs` gives `combat.md` = 0 and `power-rankings.md` = 0. Both link only `#50` (`combat.md:1431`, `power-rankings.md:211, 630`). Plan Gate 0.3 item 9 counts `combat.md` as a done back-link.
- **Fix:** Add `#51` rows to both Dependencies tables (`world_fight` O(1) usage in S8.3, and the top-50 rating ladder as a Tier-1 floor input).

### P3 — Minor Polish / Nit

- **P3-1 (Track 1):** `observer-god-mode.md:41` (and the ADR and plan copies) says computing `is_continue = … and not s.is_sandbox_mode()` "settles **all** Continue-mode branches". In fact it forces the **non-Continue (One Life)** branch of `end_life()` (`session_succession.gd:198-208, 282-286`), which is the one that settles everything. Reword to "routes sandbox deaths through the One-Life settlement branch".
- **P3-2 (Track 4):** In ADR-0017 Key Interfaces §4 ("**New** Public Domain Mutators"), `TalentPlace.invalidate_place_q(db, place_id)` already ships (`talent_place.gd:71`, `place_id: String = ""`), so it should be listed as existing. `TribulationRunner.npc_run()` is genuinely new (`tribulation_runner.gd` has only `run` / `run_ascension` / `compile_boss` / `settle_talismans`), but GDD Rule 7a and AC-OG-20 call it a "public API" without saying it is new.
- **P3-3 (Track 4):** Stale line references in ADR-0017 §1.3 item 3 / item 7: `sync_player()` is `game_session.gd:641-692` (not `L663-675`), `sheet()` is `:771`, `is_life_over()` / `pending_blocker()` are `:808 / :815-837` (not `L808-817`). The `_start_ratings` reference (`:12829`) is correct.
- **P3-4 (Track 4):** The `ADR-0007` Status line (`adr-0007-frontend-block-in-saves.md:4`) still reads "amended 2026-11-29 … 4-key". The 2026-12-14 8-key amendment (`:104+`) isn't recorded in the Status header, and it commits an Accepted ADR to a contract owned by a still-**Proposed** ADR-0017. Note "effective on ADR-0017 acceptance".
- **P3-5 (Track 3):** The UX OC3 tooltip (`observer-and-chronicle.md:242`) says "Max throughput (~6–8 seasons/s)", while GDD `#50` and the plan say "~5.5–8 seasons/s". Both will change under P1-3 anyway.
- **P3-6 (Track 5):** ADR-0017 `:35` and `:469` say "all **7** upstream GDDs (`#1, #4, #5, #12, #28, #32, #43`)". Plan Gate 0.3 says "**8** substantive upstream GDDs (including `power-rankings.md`)", and `power-rankings.md` was amended. Add `#44` to the ADR list.
- **P3-7 (Track 5):** Plan `:17` says "`entities.yaml` (**750 entries**, 0 errors)". `registry.sh validate` reports **751** entities, 0 errors (and tr 34, architecture 52, 0 duplicate / path_missing / status / layout).
- **P3-8 (Track 5):** "Formula I" label collision. Shipped code comments (`game_session.gd:12828, 12847`, `session_multi_runner.gd:383`) use "Formula I" for the bulk fight-budget split (`time-and-turn.md` §I). `power-rankings.md:503` now adds a different "Formula I" (Observer cadence), and `time-and-turn.md:254` cites "power-rankings … Formula I". Qualify the references (for example "Power Rankings Formula I" vs "Time & Turn Formula I"), or rename the new one.

---

## Phase 0 Readiness Verdict

**HOLD.**

There are no P0 blockers. Conservation, determinism and backward compatibility are sound in design, and in the parts checked against code they are exact. But Plan Gate 0.4 requires `0 P0 / 0 P1` before `/architecture-decision accept ADR-0017`, and three P1s remain:

1. **P1-1:** move the sandbox-death short-circuit out of `end_life()`.
2. **P1-2:** correct the `peek_record` "zero age-flush" contract and AC-OG-08 / AC-NA-01.
3. **P1-3:** reconcile Observer 10× throughput and stride-4 with blocking rating-batch completion.

All three are contained text and contract fixes across `#50`, `#51`, ADR-0017, ADR-0014 and the plan. None needs re-architecture. Re-verify after they land.
