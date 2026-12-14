# Phase 0 Round 3 Convergence Gate Review — Claude (Opus 5.5, high) — 2026-12-14

> **Scope:** the same Phase 0 package as Round 2: GDD `#50` `design/gdd/observer-god-mode.md`, GDD `#51` `design/gdd/npc-agency-and-arcs.md`, UX `design/ux/observer-and-chronicle.md` (+ `hud.md`, `province-panel.md`), `ADR-0017` (Proposed), the `ADR-0007` / `ADR-0011` / `ADR-0014` amendments, `docs/architecture/architecture.md`, `production/plans/living-world-observer-god-mode.md`, the upstream backfills (`time-and-turn`, `save-load`, `regional-economy-trade`, `living-world-tick`, `codex-karmic-carryover`, `achievements`), `design/registry/entities.yaml`.
> **Method:**
> - I built a closure checklist from both Round 2 reports (Claude: 1 / 7 / 7 / 12; Gemini: 3 / 5 / 2 / 3).
> - I checked each item by grepping every doc that carries it, so I could catch fixes that landed in one place and not another.
> - **Rating-pipeline code:** I grepped every `_finish_ratings(` call site in `src/`. All five pass `false`: `new_game` (`game_session.gd:317`), `shutdown` (`:12745`), `end_life` (`session_succession.gd:177`) and load (`session_persistence.gd:414`), plus the definition at `:12884`. No shipped path applies a batch early. The save path drains pending batches into the save **unapplied** (`session_persistence.gd:22–26`, `:58–59`) and restores them on load (`:593–596`). Observer wall-time or pause-triggered autosave therefore cannot mutate live ratings, so P0-1 is not reopened through the save path.
> - **Code checked:** `money_ledger.gd` (`transfer` :56–92, `money_in_world` :410–452, `season_check`, `_find_slot`); `session_succession.gd` (`end_life` :170–215, `_settle_player_purse` :1087, `_promote_heir_purse` :1132–1152, `_mark_prior_player` :670–685, `_record_prior_player` :1774); `world_db.gd` (`ensure_person_slots` :182, `sync_purse` / `_read_purse` :210–270, slot append path :1680–1691); `world_ticker_pruning.gd` (compaction stubs, :128–200); `ties.gd:30–38`; `sect_members.gd`; `art-bible.md:575`; `assets/data/cast_life_events.json`; `assets/data/world_continent.json`.
> - **Validator:** `.agents/scripts/registry.sh validate` gave `750` entities, `34` TR, `52` architecture, and 0 duplicate / tr_unknown / path_missing / status / layout errors.
> - **AC parity:** I checked by script. `#50` ∪ `#51` = 43 IDs; `ADR-0017` = 43; plan = 43; the symmetric difference is ∅.
> - **Independence:** I did not read the other Round 3 report.

## Executive Summary

| Track | R1 (Claude) | R2 (Claude: P0/P1/P2/P3) | **R3 Verdict** | R3 Open P0 / P1 / P2 / P3 | Delta |
|---|---|---|---|---|---|
| 1. GDD `#50` Observer & God Mode | NEEDS REVISION (major) | FAIL / BLOCKED (1 / 3 / 2 / 1) | **PASS / APPROVED** | 0 / 0 / 1 / 2 | Closed: the pause catch-up P0, both purse handoffs and the possessed-death pipeline. I traced each against `money_ledger.gd`, and each conserves. Residual: the rating-anchor initialisation is unspecified (P2), plus two notation nits. |
| 2. GDD `#51` NPC Agency & Arcs | NEEDS REVISION | NEEDS REVISION (0 / 2 / 3 / 0) | **PASS / APPROVED** | 0 / 0 / 0 / 0 | Closed: the shortlist with `watched` removed, `sim_projection_hash`, a compaction-invariant `person_slot` (confirmed in code), `last_eval_season` dropped everywhere, `{owner, ref_id, until_season}` in all docs, routing at `~2.5 MiB` (654 on-network places confirmed from data), the Y1400 CI gate vs the Y2000 projection, and absolute small-tier bands. |
| 3. UX Observer & Chronicle (+ `hud`, `province-panel`) | NEEDS REVISION | NEEDS REVISION (0 / 1 / 2 / 6) | **PASS / APPROVED** | 0 / 0 / 0 / 0 | Closed: the Art Bible §7.12 double ring (zero `#1E1915` / `#C8B998`), `_input()` interception, a word-for-word 9-step `Esc` ladder, `incoming_travelers`, the allowlist, the `resolving` guard, `y = 60 px`, glyph and badge registry entries, the probe marked "to verify", and 1,194 px reconciled. |
| 4. Architecture & Plan | FAIL | NEEDS REVISION (0 / 1 / 0 / 3) | **PASS / APPROVED** | 0 / 0 / 0 / 2 | `ADR-0007` now carries the 13 + 2 catalog verbatim, with the defaults matching GDD Rule 5. Also closed: `w_wars` split, 9 ranks, `replay_kind`, `StatSheet`, `architecture.md` refresh, 5-Tab Drawer. Residual: an AC-OG-25 tier mismatch that the R2 retype introduced on one side only, and `rating_cursor` field placement in the plan. |
| 5. Upstream GDDs, Registry, Index | FAIL | CONCERNS (0 / 0 / 0 / 2) | **PASS / APPROVED** | 0 / 0 / 0 / 0 | The backfills (`time-and-turn:254`, `save-load:250/405`, `regional-economy-trade:615`, `living-world-tick:59/142/158`) all match the canonical texts. The registry validates clean. |

**Exact Finding Counts:** `P0: 0 | P1: 0 | P2: 1 | P3: 4 (Total: 5)`

| | Round 1 | Round 2 | Round 3 |
|---|---|---|---|
| **Claude** | 6 / 39 / 16 / 17 = **78** | 1 / 7 / 7 / 12 = **27** | **0 / 0 / 1 / 4 = 5** |

Against my Round 1 baseline, that is a 93.6 % reduction (78 → 5).

---

## Round 2 Closure Verification

### Round 2 P0s and P1s, both reports

| R2 ID | Theme | R3 Status | Evidence |
|---|---|---|---|
| **Claude P0-1** | Pause-time `_finish_ratings(true)` catch-up changes history | **Closed** | **Fixed anchor.** `run = ((abs_season − observer_rating_anchor) mod stride) == 0` appears at `observer-god-mode.md:248`, `ADR-0017:180`, `entities.yaml:4261` and `time-and-turn.md:254`.<br>**Display-only pause.** `observer-god-mode.md:58/263/265`, `ADR-0017:185/323/403`, `ADR-0014:419`, plan `:164/:181`, UX `:32/:240/:247`.<br>**Old stride driver gone.** The only remaining mentions of `applied_rating_season` are "NEVER used as stride driver".<br>**Test.** AC-OG-07 (`:382`) asserts a bit-identical hash with N pauses. |
| Claude P1-1 · Gemini P0-01 | `ADR-0007` stale trigger vocabulary | **Closed** | `ADR-0007:116–132` example plus `:139–141` allowlist: 13 canonical keys plus `preset` / `spoiler_safe_duels`. The defaults match GDD Rule 5 (`:80–94`) and UX `:348–350`. The parser at `:145` copies the 15 sub-keys. A repo grep for `pinned_death`, `pinned_duel` or `pinned_arc_stage` finds nothing outside the review files. |
| Claude P1-2 · Gemini P0-03(1) | Possess purse duplicates / dust leaks | **Closed** | **Spec.** `observer-god-mode.md:139` steps 1–4 and `ADR-0017:118–122` run zero → bind → `transfer(npc→PLAYER, floor)` → dust to `pool:`/burn while `is_player == false` → flip.<br>**Trace against `money_ledger.gd`.** ΔM = −whole and `player_net` = +whole, so gap = 0. Moving dust between `npc` and `pool` leaves M unchanged. Flipping `is_player` on a 0.0 record leaves M unchanged. **Conserves.** |
| Claude P1-3 · Gemini P0-03(2) | Detach order breaks conservation | **Closed** | **Spec.** One sequence appears in GDD `:42–45` / `:141–145`, `ADR-0017:114/125`, `regional-economy-trade.md:615` and the plan: `sync_player` → zero record + `_mark_prior_player(copy_purse := false)` → `transfer(PLAYER→npc:)` → record.<br>**Trace.** `_mark_prior_player` already calls `sync_purse(dead_id)` first (`:673`), so no stale packed purse comes back over the zeroed record. After that, ΔM = +L and `player_net` = −L, so gap = 0. **Conserves.** |
| Claude P1-4 | Possessed-host death runs two pipelines | **Closed** | `observer-god-mode.md:41` and the transitions table `:158`, `ADR-0017:88/113/400`: player-death path only, `npc_death()` never called on `is_player == true`, SuccessionScreen skipped, one settlement. AC-OG-02(c) (`:377`) asserts exactly one settlement and `|gap| < 1e-5`. *(Robustness nit: P3-2.)* |
| Claude P1-5 · Gemini P1-04(8) | `last_eval_season` vs omitted agent dict | **Closed** | Formula A is now `((abs + person_slot) % cadence == 0) or promoted_season == abs` (`#51:155`). `last_eval_season` is "NOT persisted" in `#51:25`, `ADR-0011:407`, `ADR-0017:219/240` and `save-load.md:250/405`. The field lists match across all four docs. |
| Claude P1-6 | Non-perturbing hash cannot be bit-identical | **Closed** | `WorldTicker.sim_projection_hash(db)` is defined at `#51:27` and `ADR-0017:218/379`, with exclusions. The assertions now use the projection hash, not whole-world `state_hash`: AC-NA-01 (`#51:449`, read in full), plan Story 1.1b `:140`, and the `observer_readonly_isolation_test.gd` line at `:144`. Invariant (a), "no sim step reads watched-only dead records", is mirrored at `living-world-tick.md:59`. Invariant (b), "`person_slot` is compaction-invariant", is **true in code**: S11 compaction stubs records in place (`world_ticker_pruning.gd:186–191`), no `people` record is ever removed, and slots are assigned in insertion order (`world_db.gd:182–206`, `:1680`). |
| Claude P1-7 | Focus ring contradicts the Art Bible | **Closed** | UX `:8`, `:29–30`, `:615`, `:620`, `:643` now quote `art-bible.md:575` verbatim: bone `#E8D9B5` outer ring, ink `#2B2118` inner ring, the same on wood and parchment. Both hexes are in the Art Bible palette (`:163`, `:183`). There are zero `#1E1915` / `#C8B998` hits anywhere in `design/` (including `registry/` and `art/`), `docs/` or `production/plans/`, review files excluded. |
| Gemini P0-02 | `watched` tops the S8.3 shortlist | **Closed** | `#51:319`, AC-NA-06 `:454`, `ADR-0017:407`: `active_arc > tier_0_spotlight > blood_feud / war_enemy > canonical (pid_a, pid_b)`. `observer_watched` is read only after commit. A repo grep for the `watched >` priority finds nothing. |
| Gemini P1-01 | `Space` in `_unhandled_input` | **Closed** | UX `:252` / `:662`, `hud.md:836`, plan `:194` all use `_input()` with `set_input_as_handled()`. There are zero `_unhandled_input` hits in the three docs. |
| Gemini P1-02 | `Esc` ladder order differs | **Closed** | UX `:263–271` and `hud.md:846–854` match word for word: 9 steps, IME → banner → tooltip → modal → … → GameMenu. |
| Gemini P1-03 | `route_cost_matrix` at 42.57 MiB | **Closed** | **Old text gone.** A grep for `0.25–1.5`, `0.25–0.5`, `precomputed route table` and `254²` finds nothing in `#51`, `ADR-0014`, `ADR-0017`, the plan or `travel-map`. The only `1,494²` hits say the dense matrix is *replaced*. `path` at `#51:215` is "reconstructed **on demand**".<br>**New design.** `#51:59/191/452`, `ADR-0017:222/521`, plan `:275`: a 654 × 654 `Float32` hub matrix (1.63 MiB) + an `Int16` next-hop table (0.82 MiB) + 840 feeders, with O(1) flight. **Data verified:** `world_continent.json` has 1,494 places, 670 routes and **654** distinct route endpoints. |
| Gemini P1-04 (1–7) | Signature / DTO / schema drift | **Closed** | **`observer_set_watch` / `possess_npc` (grep across plan, ADR-0017, UX and GDD).** The only declared `observer_set_watch` form is `(kind, entity_id, watched, star_level: int = 2)`, with zero `opts` variants. `possess_npc` is declared only as `(pid: String, confirm_sandbox: bool = false)`; the other hits are call sites (`possess_npc(pid, true)`) or bare `possess_npc()` mentions in prose.<br>**Other signatures.** `observer_step(speed_id, auto_pause_prefs, run_until)` appears in plan `:167` and UX `:240`. `seed_arc_for(db, gd, abs_season, game_seed, params)` appears in GDD OQ3 `:408`.<br>**Allowlists.** `possession_compare` appears in UX `:32` and plan `:241`; `observer_pin_replay` appears in UX `:32` and plan `:213`.<br>**Province panel.** `province-panel.md:433` now cites `GameQuery.incoming_travelers(s, place_id)`.<br>**Replay kind.** `ADR-0011:394` uses `replay_kind`.<br>**`actor_claims`.** `{owner, ref_id, until_season}` in all docs, with zero `arc_or_event_id` hits. |
| Gemini P1-05 | `ADR-0014:400` Tier-1 ranks | **Closed** | `ADR-0014:400` now gives Formula E verbatim with all 9 `SENIOR_AND_CORE_RANKS`. That matches `#51:262`, and against code it is the 7 `ties.gd:30–38` ranks plus `chan_truyen` and `chap_su` (`sect_members.gd`). |

### Round 2 P2s and P3s

| R2 ID | R3 Status | Evidence |
|---|---|---|
| Claude P2-1 (mid-run detach karma / `Lives`) | Closed | GDD `:42` and `ADR-0017:114` say the life's karma and `Lives` entry are forfeit. |
| Claude P2-2 (stride 4 vs 5) | Closed | Fixed anchor. Its initialisation is unspecified; see the new **P2-1**. |
| Claude P2-3 (`actor_claims` schema) | Closed | See the Gemini P1-04 row above. |
| Claude P2-4 / Gemini P3-02 (AC-NA-12 horizon) | Closed | `#51:93/95/103/460`: the Y1400 (800 s / 200 y) CI gate is separate from the Y2000 analytical projection. |
| Claude P2-5 (AC-NA-17 bands) | Closed | Absolute bands (Hóa Thần 2–5, Nguyên Anh 22–32) and the `ape5` KPI baseline are in AC-NA-17 (`#51:465`). |
| Claude P2-6 (`spoiler_safe_duels`) | Closed | The 13 + 2 = 15 sub-key allowlist is stated the same way in `ADR-0007:139–145`, `ADR-0017:188/245`, `ADR-0011:419`, `save-load.md:12/183/229/249`, `entities.yaml:167`, UX `:373/:662`, plan `:30/:77/:86/:173`, GDD `:99` and AC-OG-26. |
| Claude P2-7 (Watch/Star/Pin while `resolving`) | Closed | UX `:370` and `:481`: refused, with the "Finishing current season…" tooltip. |
| Gemini P2-01 (`architecture.md`) | Closed | Refreshed 2026-12-14 with ADR-0017 Proposed. The path at `:217` is `tests/unit/ui/ui_frontend_rule_test.gd`. |
| Gemini P2-02 (`w_wars` split) | Closed | `ADR-0017:531`, plan `:150`: `SectPolitics` keeps the operational `w_wars`; `WorldLedgers` appends `w_world_ledgers.wars`. |
| Claude P3-1 (`sandbox_mode`) | Closed | GDD `:31`: `sandbox_mode := sandbox_latched`. |
| Claude P3-2 (flash limit) | Closed | `≤ 2 flashes/s, ≥ 500 ms` in GDD `:338`, UX `:31/:411/:456/:616` and plan `:261`. |
| Claude P3-3 (Esc verbatim) | Closed | See Gemini P1-02. |
| Claude P3-4 (banner overlap) | Closed | UX `:62/:105/:402`: `y = top_bar_height + 4 = 60 px`. |
| Claude P3-5 (`☠` / `⏸` glyphs) | Closed | UX glyph registry: `memorial_tablet.png`, `clock_pause.png`. |
| Claude P3-6 (`status_*` icons) | Closed | `badge_lock.png` / `badge_warn.png`. |
| Claude P3-7 (API verified too early) | Closed | UX `:617`: "to verify (Story 2.3 probe)". |
| Claude P3-8 (`observer_step` arity) | Closed | Plan `:167`. |
| Claude P3-9 (`sheet()` `{}`) | Closed | `ADR-0017:101`: "`null` / an empty `StatSheet`". |
| Claude P3-10 (AC-OG-25 tier) | **Partially closed, regressed** | The plan is retyped to Logic but the GDD still says Integration; see the new **P3-3**. |
| Claude P3-11 (Tier-1 ranks) | Closed | See Gemini P1-05. |
| Claude P3-12 (`seed_arc_for`) | Closed | GDD OQ3 `:408`. |
| Gemini P3-01 (5-Tab Drawer) | Closed | Plan `:249`. |
| Gemini P3-03 (60 → 154 scenarios) | Closed | `living-world-tick.md:142–143`. Matches `cast_life_events.json` (`scenarios: 154`). The 2 → 4 / 1 → 2 caps are correctly labelled as a Phase 4 target against the shipped data's 2 / 1 (`:158–159`, plan `:80`). |
| Claude R2 note: `hud.md` 1,142 vs 1,194 px | Closed | `hud.md:767` (1,142 px, mortal bar) + 44 px `✦` + 8 px gap = 1,194 px. UX `:101/:223` shows the arithmetic. |

**Every R2 P0 and P1 from both reports is Closed (4 P0, 12 P1).**

---

## Remaining Findings

### P0

None.

### P1

None.

### P2

#### P2-1 · `observer_rating_anchor` is persisted and drives Formula C, but no doc says when or to what it is set (Track 1; copied to Track 4)

**Locations:**
- `design/gdd/observer-god-mode.md:248`, `:257` (range `>= 0`, "persisted")
- `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:180`, `:184`
- `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:396`
- plan `:81`, `:164`

**Defect:**
- The anchor is the only free parameter in the determinism-critical schedule, and no doc defines how it is initialised or reset. A grep for an assignment finds only the worked example "`= 4800`" (`:268`).
- An implementer could reasonably set it at observer-mode entry, at every resume, or at load. Setting it at load or resume would break AC-OG-07's save/reload bit-identity. The shipped load path is careful here: it drops batches with `_finish_ratings(false)` (`session_persistence.gd:414`) and then restores the saved pending batches (`:593–596`). The anchor needs the same explicit persist-and-restore rule.
- The `POSSESSED_SANDBOX` (stride 1) → Detach → `OBSERVER_GOD` (stride 4) round trip does not say whether the anchor re-bases.
- The docs also say "plan and apply ONLY on the schedule", which does not settle whether a batch planned at season `X` is applied at `X + 1` (the shipped `_rating_prev` behaviour) or at `X + stride`. Either choice is deterministic, but the docs should name one.

**Fix:** Add one line to Formula C and `ADR-0017` §3:
1. `observer_rating_anchor := abs_season` at the moment `session_mode` first enters an observer state.
2. It is re-based only on a mode transition, never on load or resume.
3. Name the apply season (e.g. "applied at the next scheduled season").

Add a reload-mid-stride case to AC-OG-07.

### P3

1. **`_mark_prior_player` call notation differs, and step 4 repeats work the helper already does (Track 1/4).**
   - **Forms in use:**
     - GDD `:42`, `:142` and `:377` write `_mark_prior_player(s, copy_purse := false)`.
     - `ADR-0017:113` writes `(s, prev_id, clear_containers, copy_purse := false)`.
     - `ADR-0017:125` writes `(s, prev_id, false, copy_purse := false)`.
     - The shipped signature is `(s, dead_id, clear_containers)` (`session_succession.gd:670`).
   - **Repeated work:** the shipped helper already ends with `_record_prior_player(s, dead_id)` (`:685`), so the explicit "Step 4: `_record_prior_player`" in both sequences runs twice. The helper is idempotent (`:1782`), so this is harmless.
   - **Fix:** Use the ADR form in the GDD, and note that step 4's call is covered by the helper.
2. **Possessed-host-death release targets a dead record (Track 1).**
   - **Defect:** The "detach-style release" `transfer(PLAYER, "npc:" + prev_id, player_lt, "detach")` (`ADR-0017:113`) credits a record that `money_in_world()` excludes as not alive (`money_ledger.gd:424–444`). Conservation holds only because step (2)'s single estate settlement leaves `player.linh_thach == 0` first (`_settle_player_purse`, `session_succession.gd:1087`).
   - **The trap:** the shipped `end_life()` **holds** the estate instead of settling it in Continue mode when `killer_id == ""` (`:203–206`). An implementer who reuses `end_life()` for a possessed host after a Continue-mode mortal life would release a non-zero purse into a dead record, giving gap = −L.
   - **Mitigation already in place:** AC-OG-02(c) asserts `|gap| < 1e-5`, so the test would catch it.
   - **Fix:** State in Rule 2 step 4 and `ADR-0017:113` that the estate settles unconditionally (no `_last_death_estate_held`) and that the release step asserts `player.linh_thach == 0` (a no-op transfer).
3. **AC test-tier mismatch, partly introduced by the R2 P3-10 retype (Track 4).**
   - **AC-OG-25:** `[Integration]` at `observer-god-mode.md:400`, but `Logic` in the plan matrix (`:415`). Plan `:385` claims "zero mismatched file tiers".
   - **AC-NA-15:** `[Logic / Perf]` at `npc-agency-and-arcs.md:463`, but `Soak / Perf` in the plan.
   - **Fix:** Retype the GDD tags to match the plan, or the reverse. I checked the other 41 ACs by script and they agree.
4. **`rating_cursor` field placement differs in the plan (Track 4).**
   - **Defect:** Plan `:81` stores `observer_rating_anchor` as a top-level `w_observer_state` field, with `rating_cursor: {planned_season, pending_season, applied_season}`. GDD `:174` / `:257`, `ADR-0017:184` and `ADR-0011:396` nest the anchor **inside** `rating_cursor`. `load_dict()` rejects structurally malformed optional records, so one shape has to win.
   - **Fix:** Use the nested form in plan `:81`.

---

## Gate 0.4 Verdict

**PASS (Ready for ADR-0017 Acceptance)** — from the Claude side.

- **Claude Round 3:** `P0 = 0` and `P1 = 0` on all five tracks.
- **Reduction:** total findings went from 78 (R1) to 27 (R2) to **5** (R3).
- **Code traces:** the two conservation fixes (possess, detach) and the non-perturbation invariant (`person_slot` compaction-invariance) hold against shipped code, not just in text.
- **Remaining items:** the one P2 and four P3s are text clarifications. None blocks `/architecture-decision accept ADR-0017`. Fold P2-1 into the Story 1.3 acceptance criteria if it is not fixed before acceptance.
- **Joint gate:** Gate 0.4 requires `P0 == 0` and `P1 == 0` in **both** the Claude and the Gemini Round 3 reports. This report settles only the Claude half.
