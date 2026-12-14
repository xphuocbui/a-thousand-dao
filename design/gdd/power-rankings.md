# Power Rankings

> **Status**: Revised 2026-12-01 (resolving the 2026-12-01 full re-review's 4 blockers & 5 recommendations; prior ladder revision approved 2026-11-14; post-approval updates: 2026-11-14 rule 16 `worldgen_fight_budget` + `rung_div = 32` rescaling, 2026-11-22 rule 13 one-season lag & ADR-0006, 2026-11-28/30 Locked Ruling A4 Option B + rule 16a cast precompute, 2026-12-01 ADR-0015 OQ3 Option A fight-budget upgrades & recalibration, 2026-12-03 `k_max = 416` ladder widening, 2026-12-04 asymmetric `k_min = -256 / k_max = 416` calibration `e98314b110fe8c6c`).
> **Changed 2026-11-22 (user decision, HUD design):** rule 13 applies each season's batch one season late, so End turn does not wait for the rating fights. **Built 2026-11-22:** `game_session.gd` holds two batches (`_rating_prev`, `_rating_batch`; `_roll_ratings` at the season's end); a save keeps the unapplied previous batch's results; `AC-PR-60` checks the one-season lag and multi-season budget split, and `AC-PR-48` checks the saved batch; batches run in worker processes (ADR-0003 decision 13; evidence `production/qa/evidence/combat-port/worker-processes-2026-11-22.md`).
> **Changed 2026-11-28 (Batch 1), 2026-11-30 (Locked Ruling A4 — Option B Real Hóa Thần Buff & Truthful Calibration), 2026-12-01 (Option A Recalibration + struck-answers-ward `per_pulse: 2` Refresh), & 2026-12-03/04 (Asymmetric `k_min = -256, k_max = 416` Calibration):** (1) Real Hóa Thần (R4) combat scaling buffed in `assets/data/combat_engine.json` (`U[4]: 251.19 → 1758.33`, `BLOCK_UNIT[4]: 6.883 → 48.181`, exact `×7.0` preserving same-realm R4 pacing and ADR-0001 dual-engine parity) so real compiled Hóa Thần cultivators genuinely beat top Nguyên Anh in 1v1 fights; (2) `combat_reference_fighters.json` refreshed with truthful real-median `POST_DAO_DO_TYPICAL[4]` (`M = 77.42`, `n_body = 7.07`, `n_qi = 6.84`, `ward_pts = 922.9`, `block = 124.8`; `t6_typical_mirror_r4` `37.83 s`, kept in lockstep with `combat_reference_fighters.json`, distinct from `combat_library.json`'s pre-Đạo-Đồ character-compiler stand-in base); (3) live shipped `combat_rankings.json` calibrated 2026-12-04 on the asymmetric ladder `k_min = -256, k_max = 416` (`673` rungs/realm, `×1/256` to `×8,192`), `rung_div = 32`, `calibration_fights = 800`, `calibration_probe_fights = 80` (`data_version = "e98314b110fe8c6c"`, `health_elo = 2,207.45` [`2207.449`], `100%` strictly monotonic across all `3,360` gaps, anchors `[1000.0, 21800.952, 43644.938, 65668.123, 87764.517]`, realm steps `20,801.0 / 21,844.0 / 22,023.2 / 22,096.4` Elo, R4 ceiling `122,758.906` providing `+13,269.8` Elo headroom above `thoi_khinh_hong` post-Cluster-Masteries; superseding the 2026-12-03 symmetric `833`-rung run `bbb503143e78d83c` and 2026-12-01 `k_max = 256` run `e7b92e27924224a1`); (4) **Rule 16a** offline precomputed `assets/data/cast_ratings.json` regenerated 2026-12-04 (`asset_digest = "f4e5078d2b0fd488"`, `e98314b110fe8c6c`, `1,748` living cast + `21` living spirit beasts = `1,769` entries, `128,416` total fights / `72.6` avg fights/panel, `0/1,769` off-top and `0/1,769` off-bottom clipping across all 5 realms; `thoi_khinh_hong 109,489.1 > mac_quy_khu 100,346.8 > A_4 87,764.5 > cu_thuy_bach 85,437.3`), with graceful fallback to rule 16 on version or build-signature mismatch.
> **Amended 2026-12-01 (user, ADR-0015 OQ3):** Enabled by the measured `0.293 ms/fight` release-export C++ native fight-core speed-up (`145.18×` over tuned GDScript, `805.2×` over the 2026-11-30 baseline), Option A raises fight-budget and accuracy knobs: `probe_fights` `4 → 8`, `coarse_probe_fights` `2 → 4`, `match_fights` `[1, 2, 2, 0, 0] → [2, 4, 4, 0, 0]`, `season_fight_budget` `10,000 → 60,000` (`~17.6 CPU-s` / `~2.5 s` on 8 workers), `worldgen_fight_budget` `8,000 → 60,000` (`~17.6 CPU-s` / `~2.5 s` on 8 workers), `calibration_fights` `400 → 800`, and `calibration_probe_fights` `40 → 80`. Rule 16's priority order and scope stay unchanged (`AC-PR-26` preserved).
> **Amended 2026-12-14 (Observer Mode Option A rating cadence — `#50` `observer-god-mode.md` & `ADR-0017`):** Updates Rule 13, adds Formula J (`observer_rating_stride`, `observer_season_fight_budget`), updates Edge Cases, and adds `#50` / `#51` / `ADR-0017` to Dependencies & Cross-References. `_roll_ratings()` executes on **every** season start in both Mortal Play and Observer Mode, preserving the shipped **2-season lag (`X → X + 2`)** across `_rating_batch` → `_rating_prev` with zero slot overwrites and zero `eval_cache` starvation. On stride ticks `(abs_season - observer_rating_anchor) % observer_rating_stride == 0` (`observer_rating_stride = 4` in Observer Mode, `1` in Mortal Play), `_start_ratings()` plans a full rating batch capped at `observer_season_fight_budget = 6,000` (`~250 ms` on 8 workers, fitting inside the `X → X + 2` 2-tick overlap window so `10x` sustains `~5.0–7.5 seasons/s` with ratings on without blocking `_roll_ratings()`; panels + pairs + any `T−2` `"m"` auction mirrors); on non-stride ticks, whenever any `"announced"` auction has `fire_season == abs_season + 2`, `_start_ratings()` invokes dedicated **`RatingService.plan_mirror_only_batch(game_seed: int, season_key: int) -> SeasonBatch`** (or a `mirror_only: bool = false` early-exit fast path in `plan_season()` **before** `refresh(season_key)` and `_kd_slice()`, populating only `_MarketAuctions.plan_batch_mirrors(...)` into an empty `SeasonBatch` with `budget = 0`, `panels = []`, `pairs = []`), else sets `_rating_batch = null`. Inside **`RatingService.apply_batch(b)`** (`rating_service.gd:959`), `snapshot_prev()` executes **only when `not b.panels.is_empty() or not b.pairs.is_empty()`**, so mirror-only batches never wipe leaderboard `prev` / `prev_realm` delta arrows. In detached Observer states (`player == null`), live Elo/panel/pair/mirror **application (`apply_batch`)** occurs strictly inside `_roll_ratings()` (never on Pause/load), while `plan_season()` `refresh(season_key)` executes strictly on stride ticks inside `_pass_world_only_season()` (never on non-stride ticks, Pause, or UI reads); pause refresh is **strictly display-only** (`RatingService.peek_*` over a cloned table or last applied snapshot + freshness label; never mutating live ratings via `_finish_ratings(true)` on Pause). `MORTAL_PLAY` and `POSSESSED_SANDBOX` preserve shipped `AC-PR-39` synchronous post-action player panel refreshes.
> **Author**: the user + Claude
> **Last Updated**: 2026-12-14 (Option A Observer Mode cadence & mirror-only batch contract per `#50` `observer-god-mode.md` & `ADR-0017`; earlier 2026-12-04 asymmetric `k_min = -256` / `k_max = 416` / `673` rungs/realm calibration `e98314b110fe8c6c` for Cluster Masteries R4 headroom + 100% strictly monotonic ladder; prior 2026-12-03 symmetric `bbb503143e78d83c`, 2026-12-01 `e7b92e27924224a1` & 2026-11-30 A4 Option B evidence `production/qa/evidence/tech-setup/a4-calibration-2026-11-30.md`)
> **Last Verified**: 2026-12-04
> **Implements Pillar**: Pillar 1 (Your Dao, Your Name), Pillar 3 (Power Is Built, Not Given), Pillar 5 (A World That Remembers)

## Summary

Every cultivator's fighting strength, measured by real fights: a ladder-panel rating when a build changes, refined
by same-realm matchmaking each season and by round robins at the top, shown as the one power number (replacing
chiến lực and `display_power`) and used to decide NPC-against-NPC fights in the living world.

> **Quick reference** — Layer: `Feature` · Priority: `MVP` · Key deps: `Combat, Combat Defence & Healing, Realms, NPC Build Generation, Living World Tick`

## Overview

Power Rankings measures every cultivator's fighting strength by having them fight, and keeps the world's standings
from those fights. Each fighter (every NPC and the player) has one **power rating** on an Elo-style scale. It is
seeded by a **panel**: whenever a fighter's build changes, it fights a ladder of scaled copies of its realm's typical
fighter until it finds the rung it breaks even with, and the rating that best explains those results is its base. **Matchmaking** then
refines it: each season every NPC fights a few same-realm opponents of similar rating, and the results move a small
learned offset on top of the base, so a build that beats the panel but loses to real people (or the reverse) is
rated by what it actually does. The strongest tiers (Nguyên Anh and Hóa Thần) also play a **full round robin** each
season, so the very top of the world is ranked exactly. The rating converts to the one **power number** shown
everywhere (it replaces Combat Formulas K's `display_power` and today's chiến lực: an unbuilt character of a realm
shows about that realm's power base), and the world's NPC-against-NPC fights are decided from ratings instead of the
old duel roll. Players feel it directly: the number on a character sheet is earned in fights, a rival's rank moves
as they grow, and a strange build that works shows it. All fights run through the real fight engine
(ADR-0001), off the session's random stream (ADR-0002).

## Player Fantasy

**My name on the list, earned in fights.** Every cultivator in the world knows where they stand, and so does the
player. The power number on the character sheet is not a sum of stats: it is what this build has proved against real
fighters (Pillar 3, Power Is Built, Not Given). A strange build that should not work, but does, climbs; a build that
looks strong on paper and loses, falls.

**The world keeps score** (Pillar 5). A rival's rank moves as they grow; a sect elder sits at 3rd of 27 Nguyên Anh; a
name the player once beat is now above them. The strongest under heaven are a short list everyone can read, the
**Vấn Đỉnh Bảng** (the Summit-Asking List), and the player's own name can join it (Pillar 1, Your Dao, Your Name).

**What the player should feel:** pride when the number moves after something they did (a breakthrough, a new piece,
a won fight); curiosity about who is above them and why; never confusion about why it moved.

## Detailed Design

### Core Rules

1. **Who is rated.** Every living character the fight compiler can compile (Combat rule 2): every NPC, the player and
   spirit beasts. Beasts are panel-rated at their own realm (their power number is shown on their own card; under
   `--ratings on`, owned beasts compile directly into the owner's `FighterProfile` via `creatures_linh_thu.json` F3
   formulas rather than reading the beast's standalone Elo rating — `BeastKeeper.power_shares` applies only in
   `--ratings off` fallback mode, per `npc-builds.md` Rule 11), and are never listed in a ranking or matched.
2. **One rating per fighter.** A fighter's **rating** is `base + offset` on an Elo-style scale (Formulas A). `base`
   comes from the ladder panel (rule 4); `offset` is learned from fights against real opponents (rules 6-8).
3. **Anchors and ladders.** Each realm's post-Đạo-Đồ typical reference fighter (`POST_DAO_DO_TYPICAL`, `r = 0..4`,
   exported by `tools/design/combat_sim/export_reference_fighters.py` into `assets/data/combat_reference_fighters.json`
   with `t6_typical_mirror_r0..r4` kept in lockstep) has a fixed rating `A_r` (Formulas A), so a realm's typical fighter
   rates the same in every world and every season. This post-Đạo-Đồ reference profile is distinct from
   `assets/data/combat_library.json`'s pre-Đạo-Đồ `typical` (Combat Formulas B, `fight.enemy_file("typical", r)`), which
   remains the character-compiler stand-in base for real characters and `fight.py --selftest`. The anchors above
   Luyện Khí, the ladder rungs' ratings and `health_elo` are measured once per data version by the export tool
   (Formulas C) and stored with the data (`assets/data/combat_rankings.json`); a game never calibrates.
4. **The panel.** A fighter of realm r is panel-rated on realm r's **ladder**: copies of the realm's typical
   fighter scaled from ×1/256 to ×8,192 in strength (`k_min = -256`, `k_max = 416`, `rung_div = 32`, `673` rungs/realm), each with a calibrated rating. It searches the ladder for the rung
   it breaks even with, a few fights a rung on either side of the coin order (a warm search from its current rating
   after a build change at its own realm, a cold one from the realm's typical rung otherwise), and its `base` is the
   rating that best explains those results against the rungs' known ratings (Formulas B). A panel runs when the fighter is created and again
   whenever its build changes (rule 5).
5. **What changes a build.** A stage change; a technique learned, slotted, unslotted or raised a layer; an
   item equipped or removed; a Đạo Đồ point spent; a capability gained; a change to talents or linh căn; or a change
   to the active combat formation diagram (`diagram_preset_foreseen` for the player, per `guidance-layer.md` Rule 6;
   `c.diagram` for NPCs). Both `Diagrams.panel_payload()` and `RatingService.build_sig(p)` read
   `diagram_preset_foreseen` for the player (falling back to `c.diagram` for NPCs and pre-migration saves), so the
   player's Elo panel rates the Foreseen setup and re-rates whenever `diagram_preset_foreseen` changes (edits to
   `diagram_preset_ambush` do not change `build_sig(p)` or invalidate the rating). The
   fighter's state becomes Stale (States below) and it keeps its current rating until the new panel runs. A
   breakthrough to a new realm is not a Stale change: the fighter becomes Provisional at its new realm (Formulas G,
   Edge Cases).
6. **Learned offset.** Every fight that runs between two fighters (matchmaking, round robin, the player's event
   fights) moves both fighters' `offset` by the Elo update (Formulas D), whatever their state; a world fight's rating
   roll (rule 11) moves none. `offset` stays within ±`offset_cap`. `offset_keep` applies once, when a panel replaces
   `base` (including the first panel after a breakthrough or a data change); until then the offset is carried
   unchanged. So what a fighter proved against people outlasts a build change but fades.
7. **Matchmaking.** Each season every NPC of realm r fights `match_fights[r]` matchmaking fights (2 at Luyện Khí, 4
   at Trúc Cơ and Kết Đan, none at Nguyên Anh and Hóa Thần, whose round robin covers them; raised from 1 / 2 / 2 under ADR-0015 OQ3 Option A) against NPCs of its own realm near its rating.
   Pairing, for each of the realm's `match_fights[r]` rounds: sort the realm's living NPCs (Rated, Stale and
   Provisional alike) by their rating at the start of the season, highest first, ties by id; walk the list in
   order; each NPC not yet paired this round is paired with one still-unpaired NPC within `match_window` places,
   chosen by a keyed draw (rule 13) on the game seed, the season, the realm and the round. Each fight counts for
   both sides. The player never fights matchmaking fights: the player's offset moves only through the player's
   own fights.
8. **Round robins.** Each season, every rated NPC of Nguyên Anh and Hóa Thần fights every other rated NPC of those
   two realms once. Once a year, every rated Kết Đan NPC is due to fight every other rated Kết Đan NPC once; the year's pairs
   are dealt evenly across its seasons, and each season's slice is played in a keyed-shuffle order (rule 13, keyed on the game seed, the year and the season) so that when a tight budget truncates a season, which pairs drop does not depend on id. The Kết Đan round robin is best effort and remains the lowest-priority work (rule 14); at the ADR-0015 OQ3 Option A `season_fight_budget` of `60,000`, its entire seasonal slice (~4,536 pairs) fits comfortably inside the non-panel share (`30,000` fights) even when panels use their full half (Season budget). Here and throughout this GDD, a **rated** NPC is any living NPC with a
   rating, whatever its state (Rated, Stale or Provisional), as in rule 7. Round-robin fights update offsets as matchmaking fights do.
9. **Rankings.** A realm's ranking lists its rated NPCs and the player, ordered by rating. The top list,
   the **Vấn Đỉnh Bảng** (the Summit-Asking List, "the strongest under heaven"), is the round-robin realms' ranking. Provisional fighters stand in the same order by their estimated rating,
   marked as provisional (user decision 2026-11-24, "Mix by estimate"; it replaced "listed after the Rated and Stale
   ones", which left the board nearly empty early on). Ties in rating break by more rated fights, then by age (older first), then by id.
10. **The power number.** A fighter's rating converts to the one **power number** the game shows and stores
    (Formulas E). It replaces chiến lực and Combat Formulas K's `display_power` wherever one number is shown or
    stored: character sheets, NPC records, beast cards (with `BeastKeeper.power_shares` reading it strictly in
    `--ratings off` fallback mode; under `--ratings on`, owned beasts compile directly via `spirit-beasts.md` F3),
    and members ranked in a mass clash (the stored value is the
    rating; the number is derived from it on read, Formulas E).
11. **World fights.** An NPC-against-NPC fight in the Living World Tick (duel, feud, ambush) is decided by one roll
    from the two ratings (Formulas F), one draw from the session stream as the duel was. No fight runs. Each side's
    rating for the roll is lowered by its injury (Formulas F, `v`); the stored rating is not touched. Wars and
    great battles keep Combat's `rating_clash` (Combat Formulas K), with members ranked by power number.
12. **The player's fights.** An event fight the player takes runs the full fight (Combat; ADR-0001 step 4) and, when
    the opponent is rated, moves both offsets (rule 6). The event card's odds stay the fight engine's trial fights
    (ADR-0001 step 4), which read the actual matchup rather than the two ratings.
13. **Determinism and the session stream.** Every panel, matchmaking and round-robin fight is seeded from a keyed
    stream (ADR-0002 decision 4, ADR-0003 decision 4); none draws from the session stream. A **pair fight**
    (matchmaking, round robin, the player's event fights) is keyed on the game seed, the season, the two fighters' ids
    (sorted) and the fight's index among that pair's fights in the season. A **panel fight** has a rung, not a second
    fighter, so it is keyed on the game seed, the season, the fighter's id, the ladder's realm, the rung k and the
    fight's index among that fighter's panel fights against that rung in the season, counted across every panel the
    fighter runs that season (a coarse then a full panel, or a second build's panel). World-generation panels use
    season 0. So no two fights of a season share a seed. Pairing reads the ratings at the start of the season; the fights do not read ratings.
    **One season late / 2-slot pipeline (`X → X + 2`, user decision 2026-11-22; amended 2026-12-14 for `#50` Option A Observer cadence).** In `GameSession`, `_start_ratings()` plans season `X`'s batch into `_rating_batch` at the end of season `X`; at the start of season `X + 1`, `_roll_ratings()` shifts `_rating_batch` → `_rating_prev` (without applying `batch(X)` yet); at the start of season `X + 2`, `_roll_ratings()` applies `_rating_prev` (`batch(X)`) in the fixed order below before season `X + 2`'s tick and pairing read ratings. Thus every planned batch runs in the background across the intervening season (`X + 1`) and applies deterministically at **`X + 2`** (shipped **2-season lag `X → X + 2`**, at most two batches in flight: `_rating_prev` and `_rating_batch`). End turn waits only when `_rating_prev` is still running at `X + 2` start, so the wait is hidden unless two turns pass faster than one batch (measured 2026-11-22: a first season waited 105 s under same-season application). A multi-season command applies each batch on the same 2-season lag, the same as single turns. The power number shown is up to one full season cycle old; its Stale and Provisional states (States table) are unchanged.
    - **Observer Mode cadence (Option A, 2026-12-14 — `#50` `observer-god-mode.md` Formula C, `ADR-0017`):** `_roll_ratings()` continues to run on **every** season start inside `_pass_world_only_season()`, preserving the exact shipped **2-season lag `X → X + 2`** in both Mortal Play and Observer Mode (Formulas J). On stride ticks `(abs_season - observer_rating_anchor) % observer_rating_stride == 0` (`observer_rating_stride = 4` in Observer Mode, `1` in Mortal Play; `observer_rating_anchor` initialized once to `season_index()` (`abs_season`) on initial Observer entry or when absent, persisted in `w_observer_state.rating_cursor`, and never reset or re-based on load, resume, or subsequent `Possess → Detach` / `Possess → Death` transitions), `_start_ratings()` plans a **full rating batch** capped at `observer_season_fight_budget = 6,000` (`~250 ms` wall time on 8 workers, fitting inside the `X → X + 2` 2-tick overlap window so `10x` sustains `~5.0–7.5 seasons/s` with ratings on without blocking `_roll_ratings()`; panels + pairs + any `T−2` `"m"` auction mirrors, passing `player = null, sheet = null` when detached). On **non-stride ticks**, if any `"announced"` auction has `fire_season == abs_season + 2`, `_start_ratings()` invokes dedicated **`RatingService.plan_mirror_only_batch(game_seed: int, season_key: int) -> SeasonBatch`** (or a `mirror_only: bool = false` early-exit fast path in `plan_season()` **before** `refresh(season_key)` and `_kd_slice()`), building an empty `SeasonBatch` (`budget = 0`, `panels = []`, `pairs = []`), populating ONLY `_MarketAuctions.plan_batch_mirrors(...)`, and handing it off to workers; otherwise it sets `_rating_batch = null`. Inside **`RatingService.apply_batch(b)`** (`rating_service.gd:959`), `snapshot_prev()` is invoked **only when `not b.panels.is_empty() or not b.pairs.is_empty()`**, so mirror-only batches never wipe leaderboard `prev` / `prev_realm` delta arrows. Because `_roll_ratings()` shifts and applies every season, both full stride batches (`X → X + 2`) and non-stride `T−2` mirror-only batches (`T − 2 → T`) apply cleanly with zero slot overwrites and zero `eval_cache` starvation. **Observer worker cap (`SeasonBatch.batch_threads`):** `SeasonBatch` exposes `var batch_threads: int = 0` (`season_batch.gd:512, 551, 590`, passing `var n_threads: int = (batch_threads if batch_threads > 0 else 0) if threaded else 1` into `FightBackend.run_panels_batch` / `run_pairs_batch` / `run_mirrors_batch`), populated to `maxi(1, OS.get_processor_count() - 2)` inside `RatingService.plan_season()` / `plan_mirror_only_batch()` during Observer Mode (`player == null`) so in-process native threads never oversubscribe CPU cores alongside the UI main thread and `BackgroundCall` `WorldTicker` thread. **Detached Observer live-mutation scope & display-only pause refresh:** in detached Observer states (`player == null`), live Elo/panel/pair/mirror **application (`apply_batch`)** occurs strictly inside `_roll_ratings()` (never on Pause/load), while `plan_season()` `refresh(season_key)` executes strictly on stride ticks inside `_pass_world_only_season()` (never on non-stride ticks, Pause, or UI reads) — pausing (manual or auto-pause) NEVER calls `_finish_ratings(true)` and NEVER mutates the live `ratings` table, instead rendering the last applied snapshot with its freshness label (`"Ratings as of Y<year> <season>"`) or computing read-only `RatingService.peek_*` over a cloned table (`ADR-0006` D1). In `MORTAL_PLAY` and `POSSESSED_SANDBOX` (`player != null`), shipped `AC-PR-39` synchronous post-action player panel refreshes remain preserved unchanged. Simulation rating scheduling is 100% invariant to UI clock speed (`Step / 1x / 4x / 10x`), pauses, and save/load.
    - **Fixed apply order.** A season's results are applied after the batch in one fixed order: first every panel result, by fighter id (each sets `base`, then applies `offset_keep` to `offset` and `n` once); then every pair fight, by the sorted pair ids and the fight index; then any `"m"` auction mirrors into `auction.eval_cache`. Each pair update reads both fighters' rating and `n` as they stand at that point in the order (Formulas D), so the outcome never depends on which fight finished first and a fighter's panel and same-season fights always combine the same way.
14. **Scheduling.** Rating work runs in the background through the season, in this order: the player's panel;
    panels of Stale and Provisional fighters (higher realm first, then those in the player's current region, then by
    id); the Nguyên Anh and Hóa Thần round robin; matchmaking; the Kết Đan round robin's pairs for the season. At
    most `season_fight_budget` fights run in a season (the `60,000` default assumes the default native C++ backend of
    `ADR-0015` at `0.293 ms/fight`; a GDScript-only fallback environment at `~42.5 ms/fight` should lower
    `season_fight_budget` to the GDScript-safe tier, e.g. `10,000`), and panels may use at most `panel_budget_share` of
    it: panels beyond that share wait for the next season, and share the panels leave unused goes to the round robins
    and matchmaking. When a season ends with work left, unfinished panels carry to the next season and that season's
    unplayed matchmaking and round-robin fights are dropped. Consistent with rule 13's one-season-lag rule, season N's
    batch runs across seasons N and N+1 and always completes and applies deterministically at the end of season N+1
    (before season N+2's pairing reads ratings), so ratings never depend on machine speed. **Multi-season actions**
    (user decision 2026-11-14, after a release-build season batch measured about 36 s): when one action passes several
    seasons back to back (cultivating several seasons, closed-door cultivation, a long road), the seasons that begin
    inside it share one `season_fight_budget`, split evenly in order; each batch still applies one season late, and
    the season after the action is planned at the full budget (`AC-PR-60`). An action therefore waits for about one
    season's batch however many seasons it passes, and rankings refine more slowly during long closed-door cultivation.
15. **Provisional ratings.** A fighter without a panel of its current realm (an NPC created during play, until its
    panel runs in the season batch; a fighter that has just broken through to a new realm; every fighter of an old
    save) takes a **provisional rating**: its realm's anchor moved by its stage (Formulas G). It is shown as
    provisional until its first panel at that realm runs.
16. **World generation.** When a new game is created, `RatingService.worldgen()` first applies any valid offline
    precomputed cast ratings (rule 16a), then runs the player's synchronous full panel, and then runs **coarse** panels
    (Formulas B: `coarse_probe_fights = 4` fights a probe, stopped at a `coarse_bracket`-rung bracket — `32` rungs at
    `rung_div = 32`, `4` on the illustrative `rung_div = 4` test ladder) while the game loads, outside any season
    budget, for every remaining **unrated** living non-player fighter (non-cast generated NPCs and any uncached or
    mismatched cast fallback) of Kết Đan and above, then those at the player's starting place, in that order (higher
    realm first, then by id), until `worldgen_fight_budget` (`60,000` assuming the default native C++ backend of
    `ADR-0015`; lower to a GDScript-safe fallback such as `8,000` if `FightBackend` falls back to GDScript, to stay
    within `AC-PR-51`'s `120 s` worldgen cap) fights have run (user decision 2026-11-14, amended 2026-11-28 for rule 16a
    and 2026-12-01 for ADR-0015 OQ3 Option A, keeping priority order and scope unchanged). Those coarse-panelled fighters start **Stale** with their coarse base; every other
    unrated generated NPC starts **Provisional** (rule 15). If no unrated high-realm or local fighters are queued,
    world generation skips launching the worker pool altogether. `RatingService` runtime panels continue to cover the
    player, all non-cast generated NPCs, and any cast fighter whose build later changes during play.
16a. **Offline precomputed cast ratings (user decision 2026-11-28).** Because the fixed world's authored cast and
    authored spirit beasts are deterministic across every `game_seed` (`WorldBuilder` Steps 1–4b), every living
    authored cast member (`1,748`) and living authored spirit beast (`21`) in `assets/data/world_history.json` (`1,769`
    entries total, keyed by `cast_key`, `0` key collisions) has its full-panel base rating precomputed offline by
    `tools/design/ranking/export_cast_ratings.gd` (via `RatingWorkerPool`, canonical `precompute_seed = 0`, `season = 0`)
    and stored in `assets/data/cast_ratings.json`. At `worldgen()`, `RatingService` validates the file header
    (`schema_version == 1`, `data_version` matching `combat_rankings.json`, `world_data_version` and
    `world_history_version` matching `world_history.json`; `export_cast_ratings.gd --check` also checks `asset_digest`
    over `CAST_ASSET_FILES` — `combat_library`, `dao_do_map`, `items_sets`, `items_named`, `items_cong_phap`,
    `traits`, `combat_rules`, plus `creatures_linh_thu` and `creatures_linh_trung` per `spirit-beasts.md` and
    `npc-builds.md` Rule 12) and each living non-player entry's `realm` and live `RatingService.build_sig(p)` (reading
    `diagram_preset_foreseen` for the player and `c.diagram` for NPCs in lockstep with `Diagrams.panel_payload()`, plus
    full companion state hash with resolved primary element per `spirit-beasts.md`, and quantized `natal_sig_bucket` per
    `npc-builds.md` Rule 12) against the stored `realm` and `sig`. Every matching fighter loads instantaneously as **Rated** with `base = _snap(entry.base)`, `offset = 0`,
    `n = 0` (`panels = 1`, `0` load-time fights; `entry.fights` records the offline panel fight count for diagnostics
    and is not counted in `n`, per Formulas D), with authored beasts still excluded from rankings and matchmaking
    (rule 1). Any header mismatch aborts the file cleanly, and any missing entry or `realm`/`sig` mismatch skips only
    that fighter, falling back seamlessly to rule 16 without crashing or applying a stale rating. Because loaded cast
    records carry their live `sig` and `version`, subsequent build changes, breakthroughs, or data-version updates
    trigger `Stale` / `Provisional` normally (rules 5, 15, Edge Cases).

### States and Transitions

The rating state of one fighter:

| State | Meaning | Enters from | Leaves to |
|---|---|---|---|
| Provisional | Rated by Formulas G only; shown marked | Created at world generation outside rule 16's load set (non-cast generated NPCs and uncached cast fallback); created during play; Rated or Stale (it breaks through to a new realm); loaded from an old save (Edge Cases) | Rated (its first panel at its realm runs), Gone (it dies) |
| Rated | `base` from a panel of its current build | Provisional, Stale (a panel runs); loaded at world generation from precomputed cast ratings (rule 16a) | Stale (its build changes, or a new data version), Provisional (a breakthrough), Gone (it dies) |
| Stale | Its build changed, or its base is a world-generation coarse panel; keeps its rating until the full panel | Rated (a build change of rule 5, or a new data version); created at world generation (rule 16: non-cast generated NPCs and uncached cast fallback) | Rated (the panel runs), Provisional (a breakthrough), Gone (it dies) |
| Gone | Dead or removed; no longer fights or ranks | Rated, Stale, Provisional | none (its last rating stays on its record for the chronicle) |

A build change or a new data version leaves a Provisional fighter Provisional: its pending panel already compiles
the current build against the current data. A Provisional or Stale fighter may still be matched and fought: a world fight reads its current rating, and a
matchmaking or round-robin fight updates its offset as usual.

### Interactions with Other Systems

| System | Direction | What flows | Interface owner |
|---|---|---|---|
| Combat | in | `FighterCompiler.compile`, `CombatService` fights, the reference fighters, `rating_clash` for wars | Combat |
| Realms | in | Realm and stage (anchors, provisional ratings, the panel's realms), power base `B_p` | Realms |
| Character Stats, Cultivation Techniques, Item Database, Đạo Đồ, Formations (#17), Guidance Layer (#35) | in | Build-change signals (rule 5); `Diagrams.panel_payload()` and `RatingService.build_sig(p)` read `diagram_preset_foreseen` for the player (`c.diagram` for NPCs) | each system raises; Power Rankings listens |
| The Way (#39) | in | `RatingService.build_sig(p)` (`rating_service.gd:261–284`) fingerprints normalized `ways_unlocked`, `way_nodes_open`, and non-empty `avatar_way_id` (NPC Way scaling invalidates via `ways_unlocked` + `level`); `way_pick_glimpse()` / `way_apply()` sync & re-rate (`dao.md`, `ADR-0016`) | The Way (`dao.md`); `RatingService` |
| NPC Build Generation (#24) | in | New NPCs (`Provisional`), plus `npc-builds.md` Rules 11–12 (sole combat power authority in `world_ticker.gd:129, 134`, dedicated `is_beast` compilation + `beast.power_mult = 1.1`, quantized `natal_sig_bucket` in `build_sig(p)`, `CAST_ASSET_FILES` additions, `cast_ratings.json` regeneration gate `AC-PR-58`) | NPC Build Generation (`npc-builds.md`) |
| Spirit Beasts (#19) | in | `RatingService.build_sig()` full companion state hash (incl. resolved primary element), `CAST_ASSET_FILES` adding `creatures_linh_thu` & `creatures_linh_trung`, plain-dict `RatingWorker` compilation, and F6 attrition/injury skip (`spirit-beasts.md` Rule 10 & Dependencies) | Spirit Beasts (`spirit-beasts.md`) |
| Market (#20) | in / out | `rating_worker.gd` `"m"` opcode piggybacked in `T−2` `SeasonBatch` (strictly outside `budget`/`panel_budget`, returning `"mirrors"` in `results_to_dict()`, applying at `T = X + 2` on both stride full batches and non-stride `plan_mirror_only_batch` batches under Option A without triggering `snapshot_prev()`) + pre-compiled `WorkerThreadPool` for late consignments (`market.md` Rule 11 & Dependencies) | Market (`market.md`); Power Rankings (worker pool) |
| Observer & God Mode (#50) *(2026-12-14)* | in / out | In: `observer_mode`, `observer_rating_stride` (`4` in Observer Mode, `1` in Mortal Play), `observer_season_fight_budget` (`6,000`), persisted `observer_rating_anchor`, detached `player = null`. Out: Option A every-season `_roll_ratings()` (`X → X + 2` lag), stride full batches vs. non-stride `RatingService.plan_mirror_only_batch(...)` (`mirror_only` early-exit before `refresh(season_key)` & `_kd_slice()`), `apply_batch(b)` `snapshot_prev()` guard (`not b.panels.is_empty() or not b.pairs.is_empty()`), detached Observer mutation boundary (`apply_batch` strictly inside `_roll_ratings()`, `plan_season()` `refresh(season_key)` strictly on stride ticks inside `_pass_world_only_season()`; `AC-PR-39` preserved in `MORTAL_PLAY` / `POSSESSED_SANDBOX`), display-only pause refresh (`RatingService.peek_*` over cloned table or last applied snapshot + freshness label; zero live mutation on Pause) | Observer & God Mode (`observer-god-mode.md`, `ADR-0017`); Power Rankings |
| All-Agent NPC Agency & Emergent Arcs (#51) *(2026-12-14)* | out | Top-50 rating ladder (`rating_rank <= 50`) feeding Formula E Tier-1 derivation floor, and O(1) `RatingService.world_fight()` for S8.3 co-location encounters and emergent arc duels | Power Rankings answers; NPC Agency reads |
| Living World Tick | in / out | In: the season hook that runs the batch, deaths. Out: world-fight outcomes (rule 11) | Living World Tick asks, Power Rankings answers |
| Event Engine | in / out | In: the player's rated fights (rule 12). Out: power numbers for enemy choice and text | Event Engine |
| Sects & Missions | out | Ratings and power numbers for ranks, leaders and wars | Sects reads |
| Game UI, Debug Terminal | out | Power number, rating state, rankings | UI reads |
| Save / Load | in / out | Each fighter's base, offset, state, rated-fight count and the data version of its panel; the season's pending work | Session saves |

## Formulas

All constants are data (`assets/data/combat_rankings.json`); ratings and offsets are floats stored to 0.1.
`systems-designer` proposed the first formulas (lean review). **Revised 2026-11-14 (user) from measured fights**
(`design/research/power-rankings-measurements.md`): fights are sharp (×1.2 strength ≈ 250 Elo, ×2 always wins) and a
realm is about ×29 in typical-health terms, about 4,400 Elo. So ratings are true Elo with **measured** anchors, and a
panel searches a **ladder** of scaled typical fighters instead of fighting 3–4 fixed members. Values marked
*illustrative* are replaced by the calibration tool's measured values (Formulas C).

### A. Rating scale and anchors

The rating_scale formula is defined as:

`E(R_a, R_b) = 1 / (1 + 10^((R_b − R_a) / 400))` ; `A_0 = 1000` ; `A_r` (r ≥ 1) measured (Formulas C)

Ratings are standard Elo: 400 points are 10:1 odds. `A_r` is the rating of realm r's typical reference fighter
(Combat Formulas B), measured once per data version by searching realm r−1's ladder (Formulas C) and stored with the
data, so a realm's typical fighter rates the same in every world and every season. `realm_step_r = A_r − A_{r−1}`.

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| r | int | 0–4 | Realms | Realm index |
| A_0 | int | 1000 | data file | Rating of Luyện Khí's typical fighter (the scale's origin) |
| A_r | float | live `1,000.0 / 21,801.0 / 43,644.9 / 65,668.1 / 87,764.5` (exact `[1000.0, 21800.952, 43644.938, 65668.123, 87764.517]`; *illustrative* `1000 / 5400 / 9800 / 14200 / 18300`) | calibration (Formulas C) | Rating of realm r's typical fighter |
| realm_step_r | float | live `20,801.0 / 21,844.0 / 22,023.2 / 22,096.4` (`e98314b110fe8c6c` calibration; *illustrative* ~4,400) | calculated | Gap between adjacent anchors (`NS → DT` restored via real R4 `U[4]`/`BLOCK_UNIT[4]` ×7.0 + truthful `POST_DAO_DO_TYPICAL[4]`, Locked Ruling A4 Option B, recalibrated `e98314b110fe8c6c`) |
| R_a, R_b | float | live −27,139.9 to 122,758.906 (plus ~±400 off-end prior margin; *illustrative* about −7,000 to 26,000) | calculated | The two fighters' ratings, `base + offset` |
| E | float | (0, 1) | calculated | a's expected score against b |

**Output Range:** E is strictly between 0 and 1, so it needs no clamp. Across a realm step E is above 0.9999: a lower
realm's typical fighter never beats a higher one's, as measured.
**Example:** R_a 1450 against R_b 1400: E = 1 / (1 + 10^(−0.125)) = **0.571**.

### B. Panel: the ladder search

**The ladder.** Realm r's ladder has rungs `k = k_min … +k_max` (`−256 … +416` live; `±32` illustrative). Rung k is realm r's typical reference fighter
(`combat_reference_fighters.json`) with its offence (`stage_mult`) and both pools (`n_body`, `n_qi`) multiplied by
`g = 2^(k / (2 · rung_div))` and its flat block (`block`, `body_block`) divided by `g` (cancelling `stage_mult`'s
block scaling), so it is `f_k = 2^(k / rung_div)` times as strong (damage × health). At the live defaults (`rung_div`
32, `k_min` −256, `k_max` 416 — `673` rungs/realm) the ladder runs from ×1/256 to ×8,192 (`2^(−256/32) = 2^(−8)` to `2^(+416/32) = 2^(+13)`), about 64.0–142.9 Elo a rung near typical (on the illustrative test
ladder at `rung_div` 4, `k_max` 32 it runs ×1/256 to ×256, about 240 Elo a rung, ×1.19). Each rung's rating
`L_{r,k}` is calibrated (Formulas C); `L_{r,0} = A_r`.

**A probe** is `probe_fights` fights against one rung, half on each side of the coin order; the fighter wins the
probe when its score is strictly above half (`score > probe_fights / 2`; tie moves down).

**The search.** Start at rung `k_0`: the rung whose rating is nearest the fighter's current rating (a **warm**
search, for a Stale fighter at its own realm) or rung 0 (a **cold** search, for a new fighter or after a
breakthrough). Step `s_0` is `warm_step` (`16` live; `2` illustrative) or `cold_step` (`64` live; `8` illustrative).
Probe `k_0`; move by the step in the direction of
the result (up after a win, down after a loss), doubling the step each move, until the result flips or the move
reaches `k_min` or `+k_max` (the last probe is then at `k_min` or `+k_max`). Then bisect the bracket between the last win and the last
loss until it is 1 rung wide (`coarse_bracket` rungs for a **coarse** search, which uses `coarse_probe_fights`).

**The base.** `base` is R* solving
`Σ_probes n_p · E(R*, L_{r,k_p}) + prior_games · E(R*, L_{r,k_0}) = Σ_probes S_p + prior_games · 0.5`
by bisection on `[L_{r,k_min} − 2000, L_{r,k_max} + 2000]` (60 steps; the left side rises strictly in R, so the
root is unique and the result deterministic). The prior (one pseudo-game drawn against the start rung) gives a finite
answer when a fighter wins or loses every probe, off the end of the ladder.

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| k_p, n_p, S_p | int, int, float | rung k_min..+k_max; 4 or 8; 0–n_p | the search | Each probe's rung, fights and score (1 a win, 0.5 a `draw` — including mutual fatigue draws per Combat `AC-CB-58`; `time_limit` retired, 0 a loss) |
| L_{r,k} | float | live −27,139.9 to 122,758.906 (*illustrative* A_r ± 7,700) | Formulas C | Calibrated rung ratings |
| rung_div | int | 32 (*illustrative* 4) | data file | Rungs per doubling of strength |
| k_min | int | −256 (*illustrative* −32) | data file | Rungs below typical (×1/256 at rung_div 32; ×1/256 at −32 / 4) |
| k_max | int | 416 (*illustrative* 32) | data file | Rungs above typical (673 rungs/realm paired with `k_min = −256`, ×1/256 to ×8,192 at rung_div 32; ×1/256 to ×256 at ±32 / 4) |
| probe_fights / coarse_probe_fights | int | 8 / 4 | data file | Fights a probe (raised from 4 / 2 under ADR-0015 OQ3 Option A) |
| warm_step / cold_step | int | 16 / 64 (*illustrative* 2 / 8) | data file | First step of a warm or cold search |
| coarse_bracket | int | 32 (*illustrative* 4) | data file | Bracket width (rungs) at which a coarse search stops |
| prior_games | float | 1 | data file | Pseudo-games drawn against the start rung |
| base | float | about L_{r,k_min} − 400 to L_{r,k_max} + 400 | calculated | The panel base rating |

**Output Range:** inside the ladder the base lands within about one rung of the break-even rung. Off the end it lands
a few hundred points beyond the end rung (about +340 for a clean sweep, test ladder). On the live ladder (`rung_div = 32`,
`k_min = -256`, `k_max = 416`, `warm_step = 16`, `cold_step = 64`, `coarse_bracket = 32`, `probe_fights = 8`, `coarse_probe_fights = 4`):
a warm search takes **6–8 probes (48–64 fights)** near the prior rating (up to **13 probes** across the full `−256..+416`
interior), a cold search takes **8–12 probes** (2026-12-04 `e98314b110fe8c6c` `cast_ratings.json` measured mean **72.6 fights** across
`1,769` entries), and a coarse search takes **3–5 probes (12–20 fights)**. (On the illustrative `rung_div = 4` test
ladder, a warm search takes 3–4 probes and a cold one 5–8.)
**Example** (*illustrative* Trúc Cơ ladder, A_1 5400, 240 a rung): a cold search scores 4/4 at rung 0, 0/4 at rung 8,
3/4 at rung 4, 1/4 at rung 6 and 2/4 at rung 5: bracket [4, 5], 20 fights, **base ≈ 6,559** (rung 4.83), power 1,830.

### C. Ladder calibration

The ladder_calibration formula is defined as:

`gap_{r,k} = 400 · log10(s' / (1 − s'))`, with `s' = (S + prior_games · 0.5) / (N + prior_games)` for rung k+1 against
rung k; `L_{r,k+1} = L_{r,k} + gap_{r,k}` and `L_{r,k−1} = L_{r,k} − gap_{r,k−1}` from `L_{r,0} = A_r`

`A_{r+1}` is the base of a Formulas B search of realm r+1's typical fighter on realm r's ladder at
`calibration_probe_fights` a probe. `health_elo = gap_h / log10(1.2)`, where gap_h is the gap (same closed form) of
realm r's typical fighter with health ×1.2 against the unscaled one, averaged over the realms. The export tool runs
all of it once per data version and stores the results with the data (Core Rules rule 3; ADR-0003 decision 6).
**Saturation guard:** when any adjacent-rung share s' is above 0.99 (or below 0.01), the rungs are too far apart to
measure; calibration fails and names the realm and rungs, and `rung_div` is raised before the data ships.

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| N | int | 800 | data file (`calibration_fights`) | Fights for one rung gap, half on each side (raised from 400 under ADR-0015 OQ3 Option A) |
| S | float | 0–N | the fights | The upper rung's score |
| prior_games | float | 1 | data file | The same prior as Formulas B |
| s' | float | (0, 1) | calculated | The prior-shrunk share |
| gap_{r,k} | float | live `64.0–142.9` Elo within `±32` rungs of typical (`22.6–337.3` Elo overall across all `3,360` gaps, `100%` strictly monotonic; *illustrative* `200–280`) | calculated | Elo between adjacent rungs |
| calibration_probe_fights | int | 80 | data file | Fights a probe when measuring an anchor (raised from 40 under ADR-0015 OQ3 Option A) |
| health_elo | float | measured `2,207.45` (`2207.449`; *illustrative* ~3,000) | calculated | Elo per tenfold of health (Formulas F) |

**Measured 2026-12-04 (asymmetric `k_min = -256, k_max = 416`, `e98314b110fe8c6c` — live shipped `combat_rankings.json`, `rung_div = 32`, `calibration_fights = 800`, `calibration_probe_fights = 80`; superseding the 2026-12-03 symmetric `k_max = 416` run `bbb503143e78d83c`, 2026-12-01 `k_max = 256` run `e7b92e27924224a1`, and prior 2026-11-30 A4 run `a66febe64e386d70`):**
- **Genuine Hóa Thần (R4) combat scaling (`combat_engine.json`):** `U[4]` raised `251.19 → 1758.33` and `BLOCK_UNIT[4]` raised `6.883 → 48.181` (exact `×7.0`, preserving same-realm R4 pacing and ADR-0001 dual-engine parity) to counter the R3 ceiling on artifact count (`3`), grade (`4`), technique tier (`3`), and `L1` hard cap (`+400`).
- **Reference fighters (`POST_DAO_DO_TYPICAL`, `export_reference_fighters.py`):** 5 truthful post-Đạo-Đồ typical profiles
  layered on `fight.enemy_file("typical", r)` (`M = 4.59 / 11.66 / 31.08 / 93.74 / 77.42`, `n_body = 1.44 / 2.78 /
  5.77 / 12.19 / 7.07`, `ward_pts = 499.4 / 614.7 / 777.2 / 1,037.8 / 922.9`, keeping the 3-art reference kit;
  `POST_DAO_DO_TYPICAL[4]` truthfully matches real median compiled Hóa Thần pools/layers rather than inflating synthetic stats;
  `combat_library.json`'s pre-Đạo-Đồ `typical` stays untouched as the character-compiler stand-in base). Synced
  `t6_typical_mirror_r0..r4` 10,000-seed mean fight lengths: **`34.17 / 39.05 / 47.22 / 51.42 / 37.83 s`** (all 5
  cleanly within `30–60 s`).
- **Calibrated ladders (`export_rankings_calibration.py --workers 8`, deterministic `ProcessPoolExecutor`):**
  `k_min = -256, k_max = 416` (`673` rungs/realm, `5 × 672 = 3,360` rung gaps, `100%` strictly monotonic with `0` non-monotonic or saturation errors; `64.0–142.9` Elo within `±32` rungs of typical, `22.6–337.3` Elo overall), anchors **`[1000.0, 21800.952, 43644.938, 65668.123, 87764.517]`** (realm steps **`20,801.0 / 21,844.0 / 22,023.2 / 22,096.4`** Elo); **`health_elo = 2,207.45`** (`2207.449`); exact ladder spans across all 5 realms:
  R0 `−27,139.9..45,689.9`, R1 `−3,751.2..67,017.6`, R2 `19,442.4..86,314.9`, R3 `42,642.9..103,284.9`, R4 `64,336.5..122,758.906` (R4 ceiling **`122,758.906`** providing **`+9,686.2` Elo headroom** above `mac_quy_khu` `113,072.7` after the 2026-12-06 Mạc Quy Khư canon & Five-Element Generating Cycle overhaul; previously `+13,269.8` above `thoi_khinh_hong` `109,489.1`).
- **Precomputed cast & live cohort check (2026-12-04 `k_min = -256, k_max = 416` regeneration, `e98314b110fe8c6c`, refreshed 2026-12-06 in `cast_ratings.json`):** `1,833` living cast + `21` living beasts = `1,854`
  entries (`134,736` total fights); **`0/1,854` off-top clipping** and **`0/1,854` off-bottom clipping** across all 5 realms; **`0/3` authored Hóa
  Thần** off-top (`mac_quy_khu 113,072.7 > thoi_khinh_hong 109,489.1 > han_tu_nguu 103,421.7 > A_4 87,764.5`, `+9,686.2` Elo headroom below the `122,758.906` ceiling, all beating top Nguyên Anh `100%` in 1v1 fights) and **`0/40` Nguyên Anh**
  off-top (`tu_nhat_minh 86,012.8 < A_4 87,764.5`); in the 2026-11-30 seeds 101–105 cohort probe that closed Open Question 10, generated R4 median (`89,667.1`, `4/5` at `89,009–90,554`) likewise sat cleanly above `A_4` and `cu_thuy_bach`.

**Earlier baseline (2026-11-14, pre-Đạo-Đồ typicals)** (`rung_div` 32, `k_max` 192): rung gaps near typical 110–144
Elo; anchors 1,000 / 14,195 / 29,506 / 46,842 / 61,627; `health_elo` 3,134; single-threaded calibration took 36 min
(~770,000 fights). After Đạo Đồ v5 and World Depth cast authoring raised live builds, pre-Đạo-Đồ typicals caused top
Nguyên Anh and both authored Hóa Thần to clip `+256`, prompting the 2026-11-28 post-Đạo-Đồ refresh and 2026-12-03/04 `k_min = -256 / k_max = 416` asymmetric calibration above. The
illustrative numbers in Formulas A, B, E, G's examples keep the test ladder (240 a rung).
**In a generated world** (pre-Đạo-Đồ baseline run 2026-11-14, `production/qa/evidence/combat-port/ratings-world-2026-11-14.md`):
after 4 years, median NPC strength was ×0.65 / ×1.14 / ×2.65 / ×3.6 / ×5.3 pre-Đạo-Đồ typical by realm, showing power
68 / 1,100 / 23,100 / 306,000 / 5.1 M with non-overlapping realms.
**Output Range:** each gap positive and finite while the guard holds. At `k_min = -256, k_max = 416` (`673` rungs/realm) and `calibration_fights = 800`,
calibration runs 5 realms × 672 gaps × 800 fights = 2,688,000 gap fights plus anchor (`calibration_probe_fights = 80`) and `health_elo` probes.
**Example:** rung k+1 scores 300 wins and 20 draws in 400 against rung k: s' = 310.5 / 401 = 0.7743, so
gap = 400 · log10(310.5 / 90.5 = 3.431) = **214.2**.

### D. Offset update

The offset_update formula is defined as:

`offset_a ← clamp(offset_a + K(n_a) · (s_a − E(R_a, R_b)), −offset_cap, +offset_cap)`, with
`K(n) = max(K_min, K_0 / (1 + n / n_half))`, R and n read as they stand when this fight is applied in the season's fixed order (Core Rules rule 13), both sides' values taken before either is updated by this fight; after each applied fight `n ← n + 1` for both sides; on a new panel,
`offset ← offset · offset_keep` and `n ← floor(n · offset_keep)`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| s_a | float | 0, 0.5, 1 | the fight | a's result (a `draw` — including a mutual fatigue draw per Combat `AC-CB-58` — is 0.5; `time_limit` retired) |
| n_a | int | ≥ 0 | state | a's rated fights (panel fights do not count) |
| K_0 | int | 48 | data file | K for a fighter with no rated fights |
| n_half | int | 10 | data file | Rated fights at which K halves |
| K_min | int | 16 | data file | K floor, reached at 20 rated fights |
| offset_cap | int | 200 | data file | Largest offset: ~1.5–3 rungs near typical on the live `rung_div = 32` ladder (under one rung on the *illustrative* `rung_div = 4` ladder, ×1.2 strength), never enough to overturn a realm (live ~20,800–22,100 Elo; *illustrative* ~4,400) |
| offset_keep | float | 0.5 | data file | Share of the offset and of n a new panel keeps |

**Output Range:** offset −200 to +200; one fight moves it at most 48.
**Example:** a (R 1450, n 4, K = 48 / 1.4 = 34.3) loses to b (R 1400, n 14, K = 48 / 2.4 = 20): E_a = 0.571, so
offset_a −19.6 and offset_b +11.4.

### E. Power number

The power_number formula is defined as:

`power = max(1, round_int(round_3sf(B_p[r*] · 10^((R − A_{r*}) / (A_{r*+1} − A_{r*})))))`, where r* is the largest r ≤ 3 with
`A_r ≤ R`, or 0 when R < A_0

The power number is log-linear between the anchors: a realm's typical fighter shows exactly that realm's power base
`B_p[r]`, and each realm's anchor gap is one tenfold of power, as the power bases are. Below `A_0` the Luyện Khí
segment's slope continues; above `A_4` the Nguyên Anh to Hóa Thần slope continues. The stored value is the rating;
the power number is computed on read and shown to 3 significant figures (whole numbers below 100: 59.25 shows as 59) with thousands separators.

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| R | float | live −27,139.9 to 122,758.906 (*illustrative* about −7,000 to 26,000) | Formulas B, D, G | The fighter's rating |
| B_p[r] | int | 100 / 1,000 / 10,000 / 100,000 / 1,000,000 | Character Stats (`power_base`) | Each realm's power base |
| A_r | float | Formulas A | calibration | The anchors |
| power | int | 1 upward | calculated | The shown power number |

**Output Range:** 1 (floor) upward. Typical fighters show 100 / 1,000 / 10,000 / 100,000 / 1,000,000.
**Example** (*illustrative* anchors): R 6,500 lies between A_1 5400 and A_2 9800: 1000 · 10^(1100 / 4400) = 1,778,
shown as **1,780**.

### F. World fight

The world_fight formula is defined as:

`R_roll = R + health_elo · log10(max(v, v_c))` for each side; `P(A) = clamp(E(R_roll_a, R_roll_b) + (eff_khi_van_A − eff_khi_van_B) · khi_van_per_point, p_min, p_max)`

A wins when one draw from the session stream is below P(A). World fights have no draws.

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| R_a, R_b | float | Formulas A | Formulas B, D, G | The two ratings |
| eff_khi_van | float | as the duel | Character Stats | Effective khí vận of each side |
| v | float | 0.05–1 | Combat Formulas K (vitality fraction) | A side's current vitality as a share of full; 1 when uninjured |
| v_c | float | 0.4 | data file (`combat_rules.json` duel `injured_power_floor`) | Floor on v: at most −878.4 rating for the roll at live `health_elo = 2,207.45` (`2,207.449 · log10 0.4`; −1,194 at *illustrative* `health_elo = 3,000`) |
| health_elo | float | measured `2,207.45` (`2207.449`; *illustrative* ~3,000) | Formulas C | Elo per tenfold of health, measured |
| khi_van_per_point | float | 0.001 | data file (`combat_rules.json` duel) | Win chance per point of khí vận |
| p_min, p_max | float | 0.02, 0.98 | data file (`combat_rules.json` duel `min_win_chance`, `max_win_chance`) | Clamp: a Hóa Thần still loses to a Luyện Khí 2 % of the time |

**Output Range:** 0.02–0.98. Injury matters as it does in fights: at v 0.5 a fighter loses **664.5** points for the roll
at live `health_elo = 2,207.45` (`E = 0.021` against an equal opponent; at *illustrative* `health_elo = 3,000` it loses
903 points and hits the 0.02 floor; measured: ×1.5 health wins 97 % of fights).
**Example:** R 1450 against 1400 with +10 khí vận, both uninjured: 0.571 + 0.010 = **0.581**. With A at v 0.9 and
no khí vận: at live `health_elo = 2,207.45`, `R_roll_a = 1450 − 101.0 = 1349.0`, so P(A) = **0.427** (*illustrative*
`health_elo = 3,000`, `AC-PR-34a`: `R_roll_a = 1450 − 137.3 = 1312.7`, P(A) = **0.377**).

### G. Provisional rating

The provisional_rating formula is defined as:

`R_prov = L_r(stage_mult[stage]²)`: realm r's ladder read at strength `f = stage_mult²`, interpolated between rungs
(rung `k = rung_div · log2 f`)

A stage multiplies both damage and pools (1.00 / 1.15 / 1.30 / 1.45), so its fighter is about `stage_mult²` times
as strong as the realm's typical (stage-0) fighter: rungs `0 / 12.90 / 24.22 / 34.31` at live `rung_div = 32`
(`0 / 1.61 / 3.03 / 4.29` at *illustrative* `rung_div = 4`).

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| r, stage | int | 0–4, 0–3 | Realms | The fighter's realm and stage |
| stage_mult | float | 1.00–1.45 | Realms (`stage_multiplier`) | The stage multiplier |
| L_r(f) | float | Formulas C | calculated | Ladder rating at strength f, linear in k between rungs |
| R_prov | float | live `A_r` to `A_r + 2,945..3,858` (*illustrative* `A_r` to about `A_r + 1,030`) | calculated | The provisional rating (no offset) |

**Output Range:** `A_r` (stage 0) to `A_r + 2,945..3,858` (stage 3 across R0–R4 on the live `2026-12-04` `e98314b110fe8c6c` ladders:
`+3,858.0 / +3,826.4 / +3,603.3 / +3,104.1 / +2,944.9`; about `A_r + 1,030` on the *illustrative* test ladder). A
provisional fighter's rating is `R_prov + offset` (its offset carried unchanged); the first panel replaces `R_prov` with
`base` and then applies `offset_keep`.
**Example** (*illustrative* Trúc Cơ ladder, A_1 5400, 240 a rung): stage 2 is rung 3.03: 5400 + 727 = **6,127**,
power 1,460.

### Season budget

| Value | Default | Note |
|---|---|---|
| match_fights | [2, 4, 4, 0, 0] | By realm; Nguyên Anh and Hóa Thần are covered by their round robin (raised from [1, 2, 2, 0, 0] under ADR-0015 OQ3 Option A) |
| match_window | 5 | Places either side in the realm's rating order |
| season_fight_budget | 60,000 | ~17.6 CPU-s (~2.5 s wall time on 8 workers) at the 0.293 ms/fight measured in release-export native C++ (ADR-0015 OQ3 Option A, 2026-12-01; 145.18× over tuned GDScript, 805.2× over 2026-11-30 baseline; Open Question 7) |
| observer_season_fight_budget | 6,000 | Observer Mode stride-4 full-batch cap (`~1.76 CPU-s` / `~250 ms` wall time on 8 workers at `0.293 ms/fight` native C++); `10x`-safe operating range **`2,000–8,000`** fits inside the `~270–400 ms` `X → X + 2` 2-tick overlap window so `10x` sustains `~5.0–7.5 seasons/s` with ratings on without blocking `_roll_ratings()`. Values `8,001–20,000` remain configurable and deterministic while gracefully throttling `10x` throughput (Formulas J) |
| panel_budget_share | 0.5 | Largest share of the season budget panels may use (Core Rules rule 14); safe range 0.3–0.7 |

The population, from `world_generation.json` realm weights (`3,936 / 844 / 191 / 27 / 3`, sum `5,001`) for a ~5,000-cultivator world: about 3,936 Luyện Khí,
844 Trúc Cơ, 191 Kết Đan, 27 Nguyên Anh and 3 Hóa Thần. At 4 seasons a year and `match_fights = [2, 4, 4, 0, 0]`: matchmaking (7,872 + 3,376 + 764) / 2 =
**6,006** fights; the Nguyên Anh and Hóa Thần round robin C(30, 2) = **435**; the Kết Đan yearly round robin
C(191, 2) / 4 ≈ **4,536** a season. That is about **10,977** fights of non-panel work.

**Panels.** Measured over 10 years of a generated world (2026-11-14), 2.3–6.4 % of NPCs change build a season
(mean 3.85 %, about 190), 95 % of them by a stage change and the rest by a breakthrough; the world tick gives NPCs no
new techniques or items yet. At live `rung_div = 32` and `probe_fights = 8`, about 180 warm panels (6–8 probes = `48–64` fights each, max 12 probes = `96`) and 10 cold ones (8–10 probes = `64–80` fights each; shipped cast mean `72.6`) are about **9,300–12,300** fights/season, well inside
the **30,000**-fight panel share (`0.5 × 60,000`), leaving ~17,700–20,700 fights/season of headroom for Provisional refinement and post-data-version re-panelling. Even in a season that uses the whole 30,000-fight panel share, the remaining 30,000 fights cover the top round
robin (`435`), all matchmaking (`6,006`), and the full seasonal Kết Đan slice (`~4,536`) with ~19,023 fights to spare. Only under a tighter budget does the Kết Đan slice truncate; because the slice is shuffled (rule 8), a
truncated season leaves a random, not id-ordered, share of pairs unplayed.

**World generation** (rules 16 and 16a):
- **With precomputed cast ratings (rule 16a, 2026-11-28; Option A budget 2026-12-01):** all `1,748` living authored cast members and `21` living
  authored spirit beasts (`1,769` entries in `assets/data/cast_ratings.json`) load instantaneously as **Rated** with
  `0` load-time fights. This eliminates `128,416` full-panel fights (measured 2026-12-04 on `e98314b110fe8c6c` at `probe_fights = 8`, `72.6` avg fights/panel; previously `~63,000` at `4`) from early-season background panel drain (including
  every authored Hóa Thần, Nguyên Anh, and nearly every Kết Đan fighter). At `new_game()`, `worldgen()` runs only the
  player's synchronous full panel plus coarse panels (`coarse_probe_fights = 4`) for unrated **non-cast generated NPCs** of Kết Đan and above and
  at the player's starting place (`~400–1,400` coarse fights in a 5,000-cultivator world, well below
  `worldgen_fight_budget = 60,000` — ~17.6 CPU-s / ~2.5 s on 8 workers at 0.293 ms/fight), and skips launching the worker pool entirely when no unrated high/local NPCs are
  queued. Remaining ~3,230 non-cast generated NPCs start Provisional and refine in the background by rule 14's order: at
  `60,000` fights/season (`30,000`-fight panel share), that ~234,000-fight Provisional tail (`~3,230 × 72.6`) now clears
  in **~8 seasons (~2 years)** at full panel share (~11–13 seasons alongside steady-state build-change churn), down from
  ~8–10+ years under the pre-Option-A `10,000`-fight budget.
- **Pre-rule-16a baseline (measured 2026-11-14, without cast precompute):** coarse searches for Kết Đan and above
  (~230 NPCs, ~2,300 fights) plus the starting place, capped at `worldgen_fight_budget` (8,000 fights), took ~40 s at
  ~200 fights/s on threads (`production/qa/evidence/combat-port/rating-spike-2026-11-14.md`), leaving ~80,000 fights of
  Provisional refinement in the background; over 4 years of a 5,177-person world, a full 10,000-fight season took
  31–47 s on threads, Trúc Cơ finished by season 9, and Luyện Khí needed ~8–10 years more. Worker processes (ADR-0003
  decision 13) and rule 16a now absorb both the load cost and the authored-cast refinement tail.

### J. Observer Rating Cadence & Mirror-Only Batches (Option A, 2026-12-14)

The Option A Observer cadence formula (`#50` `observer-god-mode.md` Formula C, `ADR-0017`) preserves the exact shipped 2-slot `X → X + 2` pipeline (`_rating_batch` → `_rating_prev` via every-season `_roll_ratings()`) while capping stride-4 Observer batches to `observer_season_fight_budget = 6,000` (`~250 ms` on 8 workers, fitting inside the `X → X + 2` 2-tick overlap window so `10x` sustains `~5.0–7.5 seasons/s` with ratings on without blocking `_roll_ratings()`) and keeping simulation outcomes 100% invariant to UI clock speed (`Step / 1x / 4x / 10x`), manual/auto-pauses, and save/load:

`stride = max(1, observer_rating_stride)` if `observer_mode` else `1`
`batch_budget = observer_season_fight_budget` if `observer_mode` else `season_fight_budget`
`is_stride_tick(X) = ratings_enabled ∧ ((X − observer_rating_anchor) mod stride == 0)`
`has_due_mirrors(X) = ratings_enabled ∧ (∃ a ∈ auctions : a.status == "announced" ∧ a.fire_season == X + 2)`

At season `X` end (`_start_ratings()`, passing `player = null, sheet = null` when detached):
- **Thread cap plumbing (`SeasonBatch.batch_threads`):** `SeasonBatch` declares `var batch_threads: int = 0` (`season_batch.gd:512, 551, 590`, computing `var n_threads: int = (batch_threads if batch_threads > 0 else 0) if threaded else 1` across `_run_panels_native`, `_run_pairs_native`, and `_run_mirrors_native`). Whenever invoked in Observer Mode (`player == null`), `RatingService.plan_season()` and `RatingService.plan_mirror_only_batch()` set `b.batch_threads = maxi(1, OS.get_processor_count() - 2)` so native `FightBackend` workers reserve cores for the UI main thread and `BackgroundCall` `WorldTicker` thread.
- If `is_stride_tick(X)`: plan a **full rating batch** (panels + pairs within `batch_budget` + any `T−2` `"m"` auction mirrors outside budget) into `_rating_batch`.
- Else if `has_due_mirrors(X)`: invoke dedicated **`RatingService.plan_mirror_only_batch(game_seed: int, season_key: int) -> SeasonBatch`** (or a `mirror_only: bool = false` early-exit fast path in `plan_season()` **before** `refresh(season_key)` and `_kd_slice()`) — building an empty `SeasonBatch` (`budget = 0`, `panels = []`, `pairs = []`), populating ONLY `_MarketAuctions.plan_batch_mirrors(...)`, and handing off to workers into `_rating_batch`.
- Else: set `_rating_batch = null`.

At **every** season start (`_roll_ratings()` in both `_pass_season()` and `_pass_world_only_season()`):
- `prev = _rating_prev; _rating_prev = _rating_batch; _rating_batch = null; if prev != null: _apply_batch(prev)`
- Inside **`RatingService.apply_batch(b)`** (`rating_service.gd:959`), invoke `snapshot_prev()` **only when `not b.panels.is_empty() or not b.pairs.is_empty()`**, so mirror-only batches update auction `eval_cache` without wiping leaderboard `prev` / `prev_realm` delta arrows. Under this guard, the Rankings change/delta column in Observer Mode reflects rank movement since the last full rating batch (`~4` seasons at default `observer_rating_stride = 4`) rather than the immediately preceding season, and relabels accordingly.
- Every non-null batch planned at season `X` (full stride batch or non-stride `T−2` mirror-only batch) shifts into `_rating_prev` at `X + 1` and applies deterministically at **`X + 2`** (`fire_season` for `T−2` mirrors, before `MarketAuctions` clears at the end of `X + 2`).
- **Detached Observer live-mutation scope & display-only pause refresh:** in detached Observer states (`player == null`), live Elo/panel/pair/mirror **application (`apply_batch`)** occurs strictly inside `_roll_ratings()` (never on Pause/load), while `plan_season()` `refresh(season_key)` executes strictly on stride ticks inside `_pass_world_only_season()` (never on non-stride ticks, Pause, or UI reads) — pausing NEVER invokes `_finish_ratings(true)` and NEVER mutates the live `ratings` table; UI renders the last applied snapshot with its freshness label (`"Ratings as of Y<year> <season>"`) or computes read-only `RatingService.peek_*` over a cloned rating table inside `ObserverFrameSnapshot`. In `MORTAL_PLAY` and `POSSESSED_SANDBOX` (`player != null`), shipped `AC-PR-39` synchronous post-action player panel refreshes remain preserved unchanged.

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `observer_rating_stride` | int | `1–12` (default `4` in Observer Mode; `1` in Mortal Play) | data file (`observer_mode.json`) | Fixed simulation stride between full rating batches in Observer Mode, independent of UI speed |
| `observer_season_fight_budget` | int | `2,000–8,000` (`10x`-safe operating range; default `6,000`; `8,001–20,000` configurable and deterministic with graceful `10x` throttling) | data file (`observer_mode.json`) | Fight budget cap per stride-4 Observer full batch (`~1.76 CPU-s` / `~250 ms` on 8 workers at `0.293 ms/fight` native C++); the `2,000–8,000` `10x`-safe range fits within the `~270–400 ms` `X → X + 2` 2-tick overlap window so `10x` sustains `~5.0–7.5 seasons/s` with ratings on without blocking `_roll_ratings()`, while values `8,001–20,000` remain configurable and deterministic while gracefully throttling `10x` throughput; simulation data, speed-invariant |
| `observer_rating_anchor` | int | `≥ 0` | persisted (`w_observer_state.rating_cursor.observer_rating_anchor`) | Absolute season anchor initialized once to `season_index()` (`abs_season`) on initial Observer entry (or when absent), persisted in `w_observer_state.rating_cursor`, and never reset or re-based on load, resume, or subsequent `Possess → Detach` / `Possess → Death` transitions |
| `X` (`abs_season`) | int | `≥ 0` | Time & Turn Formula A (`year * seasons_per_year + season`) | Current absolute season index |
| `ratings_enabled` | bool | `{false, true}` | data file (`combat_rankings.json` `enabled`) | Global Power Rankings toggle |
| `is_stride_tick(X)` | bool | `{false, true}` | calculated | True when `_start_ratings()` plans a full rating batch (panels + pairs within `batch_budget` + `T−2` mirrors) |
| `has_due_mirrors(X)` | bool | `{false, true}` | calculated | True when at least one `"announced"` auction has `fire_season == X + 2`, requiring `RatingService.plan_mirror_only_batch(...)` (`budget = 0`, `panels = []`, `pairs = []`, skipping `refresh(season_key)` & `_kd_slice()`) on non-stride ticks |
| `batch_threads` | int | `0` (default unbounded) or `maxi(1, OS.get_processor_count() - 2)` in Observer Mode | `SeasonBatch.batch_threads` (`season_batch.gd:512, 551, 590`) | Native `FightBackend.run_*_batch()` worker cap populated by `RatingService.plan_season()` / `plan_mirror_only_batch()` during Observer Mode (`player == null`) via `n_threads = (batch_threads if batch_threads > 0 else 0) if threaded else 1` |

**Output Range:** Every non-null planned batch applies at exact lag **`X + 2`** (`0` slot overwrites, `0` `eval_cache` starvation, `0` wiped `prev`/`prev_realm` deltas on mirror-only batches, bit-identical `state_hash` across `Step / 1x / 4x / 10x`, pauses, and reloads; stride-4 Observer batches finish in `~250 ms` on 8 workers, sustaining `~5.0–7.5 seasons/s` at `10x` with ratings on).
**Ranking-Quality Benchmark (`observer-god-mode.md` `AC-OG-25`):** Over 40 Observer seasons at `observer_season_fight_budget = 6,000` / `observer_rating_stride = 4`, compare `rating_rank` top-50 against a reference run on the **same detached Observer world and seed** at `observer_rating_stride = 1`, `season_fight_budget = 60,000` (eliminating mortal-world player/RNG divergence) — assert `>= 42/50` (`>= 84%`) top-50 overlap and a newly rising contender entering top-50 within `<= 2` strides (`8` seasons).
**Example:** With `observer_rating_anchor = 4800`, `observer_rating_stride = 4`, and `observer_season_fight_budget = 6,000`:
- Season `4800` (stride): `_start_ratings()` plans a full batch (`6,000`-fight budget for panels + pairs, plus any `4802` mirrors outside budget; `~250 ms` on 8 workers) → shifts at `4801` → applies at `4802` without blocking `_roll_ratings()`.
- Season `4801` (non-stride, no `4803` auction): `_rating_batch = null` → shifts `null` at `4802` → applies nothing at `4803`.
- Season `4802` (non-stride, `"announced"` auction at `fire_season = 4804`): `_start_ratings()` invokes `plan_mirror_only_batch` (`budget = 0`, `panels = []`, `pairs = []`, skipping `refresh()` & `_kd_slice()`) → shifts at `4803` → applies `eval_cache` at `4804` before auction clearing without calling `snapshot_prev()` (preserving leaderboard `prev` / `prev_realm` delta arrows).
- Season `4804` (stride): `_start_ratings()` plans the next `6,000`-fight full batch → shifts at `4805` → applies at `4806`.

## Edge Cases

- **If a fighter breaks through to a new realm**: it becomes Provisional at the new realm (Formulas G), its offset
  carried unchanged until its panel against the new realm runs (which then applies `offset_keep` once), and is
  shown as provisional until then. Keeping the
  old rating would leave a new Trúc Cơ cultivator rated as a Luyện Khí one for a season.
- **If a fighter's build changes several times in one season**: it gets one panel, for the build it has when the
  panel runs.
- **If the player's build changes** (equip, learn, a Đạo Đồ point, a breakthrough …): the player's panel runs at the
  end of the action that changed it (~14–23 ms native C++ for 48–80 fights at 0.293 ms/fight, up to ~28 ms for a 12-probe / 96-fight warm shift; previously ~100+ ms in GDScript, on the action's thread, outside the season budget), at most once
  per build. Opening the power number never runs a panel: while the player is Stale it shows the stored rating
  marked `?`. (Changed 2026-11-22 by ADR-0006 decision 1: reads never change the world; it was "runs when the player
  opens a Stale power number".)
- **If a fighter runs off the end of its ladder** (wins at rung +`k_max` or loses at `k_min`): the prior
  (Formulas B) gives a finite rating a few hundred points beyond the end rung, and the panel logs the fighter's id.
  It is ranked correctly against everyone inside the ladder; two fighters both beyond the same end are ordered by
  their offsets. After the 2026-12-01 Option A recalibration at `k_max = 256` (`rung_div = 32`), `cast_ratings.json`
  and the seed-`101` live probe measured `0/1,769` off-top clipping across all 5 realms (`0/2` authored Hóa Thần and
  `0/27` Nguyên Anh) and `3/1,769` R2 off-bottom entries (`dap_van`, `ngoc_dieu`, `thanh_dien` at `19,075.8 < 19,546.2`,
  bounded cleanly by the prior; the 2026-11-14 pre-Đạo-Đồ probe had found no generated NPC beyond ×64). On `2026-12-04`,
  the live ladder was calibrated asymmetrically at `k_min = -256, k_max = 416` (`673` rungs/realm, `100%` strictly
  monotonic across all `3,360` gaps, `data_version = "e98314b110fe8c6c"`, `health_elo = 2,207.45`, R4 ceiling
  `122,758.906`), providing `+13,269.8` Elo headroom above `thoi_khinh_hong` (`109,489.1`) post-Cluster-Masteries
  with `0/1,769` off-top and `0/1,769` off-bottom clipping in `cast_ratings.json`.
- **If a fight ends in a `draw`** (including a mutual fatigue draw per Combat `AC-CB-58`; `time_limit` is retired under Combat's unbounded fatigue): it scores 0.5 for both sides in panels and offsets. World
  fights (Formulas F) have no draws.
- **If a fighter cannot compile** (the compiler refuses an art or field): it keeps its current rating and state, the
  refusal is logged with the fighter's id, and its panel is retried the next season. It never blocks the batch.
- **If a realm has fewer than 2 rated NPCs** (any state, Core Rules rule 8): it has no matchmaking or round robin that season; its fighters keep
  their panel rating and offset.
- **If matchmaking leaves an NPC unpaired** (an odd count, or every neighbour within `match_window` already used):
  the window widens by `match_window` once; if still unpaired, the NPC sits out that season's pass.
- **If the same pair would meet twice in one season's matchmaking**: that candidate is struck from the draw and the
  NPC redraws among its other unpaired candidates in the window; if none is left it follows the widening rule above.
  Round robins pair each pair exactly once.
- **If the player's own panel or event fight applies mid-season**: it applies at once, not in the batch's fixed
  order (rule 13). The order is still deterministic, because it follows the player's play order from the same save.
- **If beasts are counted**: the `21` living authored spirit beasts load as `Rated` at `0` load-time fights via
  `cast_ratings.json` (rule 16a); non-cast generated beasts add panels to the demand figures of Season budget (one per
  beast, a coarse panel of 12–20 fights at its realm at world generation, then a warm panel of 48–64 fights — 6–8 probes,
  up to 96 — when its build changes on the live `rung_div = 32` ladder) and are rated at world generation like non-cast NPCs. Beasts remain excluded from rankings and matchmaking
  (rule 1); their count is data and small beside the NPC population.
- **If a fighter dies with fights pending**: its pending fights are dropped; results already applied stand. Its
  last rating stays on its record (Gone).
- **If a fighter has a panel and pair fights in the same season**: panels apply first, then pair fights (Core Rules rule 13), so the new `offset_keep` halving never discounts that season's fresh results.
- **If the season ends with rating work left**: unfinished panels carry to the next season; that season's unplayed
  matchmaking and round-robin fights are dropped (Core Rules rule 14). The Kết Đan round robin's undealt pairs are
  dropped at the year's end, not carried.
- **If the reference fighters or the combat data change** (a new data version): the shipped data carries new
  anchors and ladders (Formulas C), every Rated fighter becomes Stale with its offset carried (Provisional fighters stay Provisional), and the panels spread over the following
  seasons by the usual order (each applying `offset_keep` once).
- **If precomputed cast ratings are missing or out of date** (`assets/data/cast_ratings.json`, rule 16a): if the file
  is absent or its `schema_version`, `data_version`, `world_data_version`, or `world_history_version` mismatches the
  active `combat_rankings.json` / `world_history.json`, the whole file is ignored and every cast member falls back
  cleanly to rule 16 (coarse panels up to `worldgen_fight_budget`, the rest `Provisional`). If the header matches but
  a single entry is missing or its stored `realm` or `sig` differs from `RatingService.build_sig(p)`, only that entry
  is skipped and falls back to rule 16. No crash occurs and no stale rating is ever applied.
- **If an old save has no ratings**: every living fighter loads as Provisional.
- **If a world fight pairs an injured fighter**: its roll rating drops by `health_elo·log10(max(v, v_c))` (Formulas F), at
  most 878.4 points at live `health_elo = 2,207.45` (about 1,194 at *illustrative* `health_elo = 3,000`); its stored rating, offset and rank do not change, so an injury never moves a ranking.
- **If a world fight pairs a Provisional fighter**: it uses the provisional rating; no offset moves (offsets move only
  from fights that run).
- **If two fighters have the same rating**: rankings break the tie by more rated fights, then older, then id (Core
  Rules rule 9).
- **If Power Rankings is switched off** (its own flag, Dependencies): the power number shown is chiến lực, world
  fights use the duel, and no rating work runs; ratings already stored stay in the save untouched.
- **If the player picks weak opponents to raise their offset**: each win against a much weaker rated fighter moves
  the offset by almost nothing (E near 1), and the offset is capped at ±200, so farming cannot move the power number
  more than about ×1.021–×1.022 on the live scale (`10^(200/22,096)` to `10^(200/20,801)` inside a realm; about ×1.11, `10^(200/4,400)`, on the *illustrative* scale).
- **If Observer Mode pauses (manual or auto-pause) while a stride batch or mirror-only batch is in flight (2026-12-14, `#50` Option A)**: In detached Observer states (`player == null`), live Elo/panel/pair/mirror **application (`apply_batch`)** occurs strictly inside `_roll_ratings()` (never on Pause/load), while `plan_season()` `refresh(season_key)` executes strictly on stride ticks inside `_pass_world_only_season()` (never on non-stride ticks, Pause, or UI reads); pause refresh is **strictly display-only** — it NEVER calls `_finish_ratings(true)` and NEVER mutates the live `ratings` table (`MORTAL_PLAY` and `POSSESSED_SANDBOX` keep shipped `AC-PR-39` synchronous post-action player panel refreshes). The UI displays the last applied snapshot with its freshness label (`"Ratings as of Y<year> <season>"`) or computes a read-only `RatingService.peek_*` preview over a cloned table (`ADR-0006` D1), leaving the 2-slot `_rating_batch` / `_rating_prev` pipeline and future `X + 2` application bit-identical to an unpaused run.
- **If an `"announced"` Market Auction fires on a non-stride Observer season — or two auctions fire on consecutive seasons `T` and `T + 1` (2026-12-14, `#50` Option A)**: because `_roll_ratings()` executes on **every** season start inside `_pass_world_only_season()` and non-stride seasons invoke **`RatingService.plan_mirror_only_batch(game_seed, season_key)`** (or `mirror_only` early-exit before `refresh(season_key)` & `_kd_slice()`, populating only `_MarketAuctions.plan_batch_mirrors(...)` with `budget = 0`, `panels = []`, `pairs = []`) whenever any `"announced"` auction has `fire_season == abs_season + 2`, neither auction overwrites `_rating_batch`, every auction's mirrors land in `eval_cache` at `X + 2 == fire_season` before end-of-season clearing, and `apply_batch(b)` skips `snapshot_prev()` when `b.panels.is_empty() and b.pairs.is_empty()` so leaderboard `prev` / `prev_realm` delta arrows are never wiped.
- **If Observer Mode runs detached (`player == null`) or enters `POST_DEATH_OBSERVER` (2026-12-14, `#50`)**: `POST_DEATH_OBSERVER` clears `life_over = false` so `_start_ratings()` does not stall; `_start_ratings()` runs cleanly with `player = null, sheet = null` (skipping only the player panel slot), and `observer_rating_anchor` persists in `w_observer_state.rating_cursor` without resetting on save/load or resume.

## Dependencies

| System | Kind | What it supplies or takes | Status |
|---|---|---|---|
| Combat (#21) | Hard, upstream | The fight engine, `FighterCompiler.compile`, `CombatService`, the reference fighters; `rating_clash` for wars | Approved; engine built (ADR-0001). Formulas K's `display_power` is replaced by this GDD's power number (user decision 2026-11-14), and rule 17's "individual NPC duels run the full fight" by Core Rules rule 11's rating roll for world fights. **Combat amended 2026-11-14** (combat.md rule 17, Formulas K, AC-CB-65) |
| Combat Defence & Healing (#21a) | Hard, upstream | The defence the compiled fighters carry | Approved; built |
| Realms & Bottlenecks (#8) | Hard, upstream | Realm, stage, `power_base` | Cross-review waived (2026-11-29); built |
| Character Stats, Cultivation Techniques, Item Database, Đạo Đồ, Formations (#17), Guidance Layer (#35) | Hard, upstream | The build every panel compiles, the build-change signals of Core Rules rule 5, and `diagram_preset_foreseen` (`c.diagram` fallback for NPCs) read by `Diagrams.panel_payload()` and `RatingService.build_sig(p)` | Approved or waived; built |
| The Way (#39) | Soft, upstream | `RatingService.build_sig(p)` fingerprints normalized `ways_unlocked`, `way_nodes_open`, and non-empty `avatar_way_id` (`rating_service.gd:261–284`); `DaoWay.held_effects()`, `held_arts()`, and `npc_power_mult()` compile into panels; `way_pick_glimpse()` / `way_apply()` trigger player re-rating | Approved (`dao.md`, `ADR-0016`); built |
| NPC Build Generation (#24) | Hard, upstream | New NPCs (`Provisional`); Rules 11–12 enforce sole combat power authority in `world_ticker.gd:129, 134`, dedicated `is_beast` compilation + `beast.power_mult = 1.1`, quantized `natal_sig_bucket` in `build_sig(p)`, `CAST_ASSET_FILES` additions, and `cast_ratings.json` regeneration gate (`AC-PR-58`) | Approved (`npc-builds.md`); built |
| Spirit Beasts (#19) | Soft, upstream | `RatingService.build_sig()` full companion state hash (incl. resolved primary element), `CAST_ASSET_FILES` adding `creatures_linh_thu` & `creatures_linh_trung`, plain-dict `RatingWorker` compilation, and F6 post-fight attrition/injury skip (`spirit-beasts.md` Rule 10) | Approved (`spirit-beasts.md`); built |
| Market (#20) | Soft, both ways | `rating_worker.gd` `"m"` opcode piggybacked in `T−2` `SeasonBatch` (strictly outside `budget`/`panel_budget`, emitting `"mirrors"` in `results_to_dict()`) + pre-compiled `WorkerThreadPool` for late consignments (`market.md` Rule 11) | Approved (`market.md`); built |
| World Generation & History (#27) | Soft, upstream | Creates every person at world build and runs this GDD's start there (Provisional ratings and rule 16's capped coarse panels, `worldgen_fight_budget`) as its build step 8 | Cross-review waived (`world-generation.md`); built; its Dependencies lists #44 |
| Living World Tick (#28) | Hard, both ways | Calls the season batch and asks for world-fight outcomes (Core Rules rules 11, 14) | Cross-review waived (`living-world-tick.md`); built |
| Event Engine (#23) | Soft, both ways | Sends the player's rated fights; reads power numbers | Cross-review waived (`event-engine.md`); built |
| Sects & Missions (#26) | Soft, downstream | Reads ratings and power numbers for ranks, leaders and wars | Approved; built |
| Game UI (#37), Debug Terminal (#36) | Soft, downstream | Show the power number, rating state and rankings (`design/ux/rankings.md`) | Both built (HUD & rankings UI landed) |
| Save / Load (#5) | Hard, both ways | Stores each fighter's rating fields and the season's pending work (`ADR-0011`) | Approved; built |
| Observer & God Mode (#50) *(2026-12-14)* | Soft, both ways | Option A rating cadence (`observer_rating_stride = 4`, `observer_season_fight_budget = 6,000`, persisted `observer_rating_anchor`), every-season `_roll_ratings()` (`X → X + 2` lag), non-stride `RatingService.plan_mirror_only_batch(...)` (`mirror_only` early-exit before `refresh(season_key)` & `_kd_slice()`), `apply_batch(b)` `snapshot_prev()` guard (`not b.panels.is_empty() or not b.pairs.is_empty()`), detached `player = null` planning, detached Observer mutation boundary (`apply_batch` strictly inside `_roll_ratings()`, `plan_season()` `refresh(season_key)` strictly on stride ticks inside `_pass_world_only_season()`; `AC-PR-39` preserved in `MORTAL_PLAY` / `POSSESSED_SANDBOX`), and display-only pause refresh (`RatingService.peek_*` over cloned table or last applied snapshot + freshness label; never `_finish_ratings(true)` on Pause) (`observer-god-mode.md` Rule 4, Formula C, `AC-OG-07`, `AC-OG-25`; `ADR-0017`) | Designed (`observer-god-mode.md`) |
| All-Agent NPC Agency & Emergent Arcs (#51) *(2026-12-14)* | Soft, downstream | Consumes the top-50 rating ladder (`rating_rank <= 50`) in Formula E's Tier-1 derivation floor and strictly O(1) `RatingService.world_fight()` duel rolls in S8.3 co-location encounters and emergent arc duels (zero `CombatService.resolve()` inside `WorldTicker.tick()`) | Designed (`design/gdd/npc-agency-and-arcs.md`) |
| ADR-0001, ADR-0002, ADR-0003, ADR-0006, ADR-0011, ADR-0012, ADR-0015, ADR-0017 | Constraint | Dual-engine `CombatService`, keyed random streams, fight-based rating architecture & worker processes, read-never-writes `GameSession` facade, save persistence, data-driven config & worker snapshot contract, native C++ fight core, Observer Mode Option A speed- & pause-invariant rating cadence | Accepted (ADR-0017 Proposed) |

**Feature flag.** Power Rankings ships behind its own flag (`combat_rankings.json` `enabled`, `true` in shipped data
since 2026-11-15), separate from `combat_rules.json` `fight_engine`. Off, the power number is chiến lực and world
fights use the duel (Edge Cases).

**Bidirectional notes** (2026-11-14 revision; updated 2026-11-29 Group-2 backfill, 2026-12-01 review sync, & 2026-12-14 `#50`/`#51` Option A cadence & agency sync): added to Combat (rule 17, Formulas K, AC-CB-65), the registry
(`rating_clash`, `display_power`, `rating_scale`, `ladder_calibration`, `block_unit`, `npc_rating_backed_world_duel`, `observer_rating_stride`, `observer_season_fight_budget`, and tuning constants), ADR-0003 (decisions 9–13), ADR-0006, ADR-0011, ADR-0012, ADR-0015 (OQ3 Option A), ADR-0017, Realms, Sects,
Living World Tick (`living-world-tick.md`), Spirit Beasts (`spirit-beasts.md`), Market (`market.md`), Guidance Layer (`guidance-layer.md`), `design/ux/rankings.md`, NPC Builds (`npc-builds.md` Rules 11–12, `AC-PR-58`), The Way (`dao.md` `#39`), Time & Turn (`time-and-turn.md` Rule 13b), Observer & God Mode (`observer-god-mode.md` `#50`), and All-Agent NPC Agency & Emergent Arcs (`npc-agency-and-arcs.md` `#51`).

## Tuning Knobs

All in `combat_rankings.json` unless noted. Ranges are starting points to be confirmed by the first measured data pass.

| Knob | Default | Safe range | Affects |
|---|---|---|---|
| `rung_div` | 32 | 24–64 | Rungs per doubling of strength (64.0–142.9 Elo a rung within `±32` rungs of typical at 32, measured); raise if the saturation guard fires. *Raised from 4 on 2026-11-14 by the guard: at 4 adjacent rungs won 96–100 %, because a rung scales linh lực too and linh lực decides sustain fights* |
| `k_min` | −256 | −512 to −128 | Lower ladder reach `2^(k_min / rung_div)`: ×1/256 at `rung_div = 32` (paired with `k_max = 416` for `673` rungs/realm on `2026-12-04`, `data_version = "e98314b110fe8c6c"`, `100%` strictly monotonic across all `3,360` gaps) |
| `k_max` | 416 | 192–512 | Upper ladder reach `2^(k_max / rung_div)`: ×8,192 at `rung_div = 32` (`673` rungs/realm paired with `k_min = -256`, `data_version = "e98314b110fe8c6c"`, R4 ceiling `122,758.906` -> `thoi_khinh_hong` `+13,269.8` Elo headroom post-Cluster-Masteries). Keep `k_max / rung_div ≥ 6` (×64 minimum); AC-PR-56 checks it |
| `probe_fights` / `coarse_probe_fights` | 8 / 4 | 4–16 / 2–8 | Panel accuracy against compute (raised from 4 / 2 under ADR-0015 OQ3 Option A) |
| `warm_step` / `cold_step` | 16 / 64 | 8–32 / 32–128 | First step of a search; fewer probes when the guess is good (scaled with `rung_div`: the same strength steps as 2 / 8 at rung_div 4) |
| `coarse_bracket` | 32 | 16–64 | Where a world-generation coarse search stops; world-generation load time (scaled with `rung_div`) |
| `worldgen_fight_budget` | 60,000 | 8,000–100,000 | Coarse-panel fights at a new game's load (rule 16): ~17.6 CPU-s (~2.5 s on 8 workers) at 0.293 ms/fight native C++ (ADR-0015 OQ3 Option A); assumes default native C++ backend — lower to ~8,000 in GDScript-only fallback (~42.5 ms/fight) to stay within AC-PR-51's 120 s limit |
| `prior_games` | 1 | 0.5–2 | Finite result off the ladder end; pull toward the start rung |
| `calibration_fights` / `calibration_probe_fights` | 800 / 80 | 400–1,600 / 40–160 | Rung-gap and anchor accuracy, once per data version (raised from 400 / 40 under ADR-0015 OQ3 Option A) |
| `health_elo` | measured (`2,207.45`, `e98314b110fe8c6c` calibration) | not tuned | Injury on a world-fight roll; written by calibration (Formulas C) |
| `K_0` / `K_min` / `n_half` | 48 / 16 / 10 | K 8–64; n_half 5–20 | How fast offsets move and settle |
| `offset_cap` | 200 | 100–300 | How far real fights can move a rating from its panel base |
| `offset_keep` | 0.5 | 0.25–0.75 | How much a fighter's earned offset survives a build change |
| `match_fights` / `match_window` | [2, 4, 4, 0, 0] / 5 | window 3–10 | Matchmaking volume and pair closeness (raised from [1, 2, 2, 0, 0] under ADR-0015 OQ3 Option A) |
| `season_fight_budget` | 60,000 | 10,000–120,000 | Background compute per season (~17.6 CPU-s / ~2.5 s on 8 workers at 0.293 ms/fight native C++; ADR-0015 OQ3 Option A); assumes default native C++ backend — lower to ~10,000 in GDScript-only fallback (~42.5 ms/fight) |
| `panel_budget_share` | 0.5 | 0.3–0.7 | Panels against round robins in a season |
| `duel.injured_power_floor` (`combat_rules.json`) | 0.4 | 0.2–0.6 | Largest injury penalty on a world-fight roll |
| `observer_rating_stride` (`observer_mode.json`, 2026-12-14) | 4 (Observer) / 1 (Mortal) | 1–12 | Fixed season stride between full rating batches in Observer Mode (Rule 13, Formulas J; non-stride ticks invoke `plan_mirror_only_batch` when `fire_season == abs_season + 2` without calling `refresh()`/`_kd_slice()` or `snapshot_prev()`, and `_roll_ratings()` runs every season for `X → X + 2` lag) |
| `observer_season_fight_budget` (`observer_mode.json`, 2026-12-14) | 6,000 | 2,000–8,000 (`10x`-safe; 8,001–20,000 configurable with graceful `10x` throttling) | Fight budget cap per stride-4 Observer full batch (`~1.76 CPU-s` / `~250 ms` wall time on 8 workers at `0.293 ms/fight` native C++); `2,000–8,000` fits within the `~270–400 ms` `X → X + 2` 2-tick overlap window so `10x` sustains `~5.0–7.5 seasons/s` with ratings on without blocking `_roll_ratings()`, while values `8,001–20,000` remain configurable and deterministic while gracefully throttling `10x` throughput (Rule 13, Formulas J) |

## Visual/Audio Requirements

Rankings presentation is specified in `design/ux/rankings.md` (carved-hardwood/brass UI windows; rankings are read as
numbers and lists, not VFX events). Audio cues remain owned by the Audio system (`#38`).

- **Rank changes are news, not effects.** A rise into or out of a realm's top 10, or into the Vấn Đỉnh Bảng
  (the top list), is a world-news line (Living World Tick's news) with the old and new rank. No VFX.
- **Provisional is visible.** A provisional rating shows its power number in a muted style with a "~" or
  "(provisional)" mark, never as an exact figure.
- **Audio:** a single soft cue when the player's own rank changes by a whole place in the realm top 10 or enters the
  top list; no sound for NPC changes. Owned by the Audio system when it is designed.

## Game Feel

- **Earned, not given.** The power number moves after the player does something (a breakthrough, a new piece, a won
  fight), and the change is shown at that moment, with the old number, as the stat-sheet deltas already do.
- **No waiting.** Rating work never blocks a turn: the player's own panel is the only synchronous run during play (~14–23 ms native C++ for 48–80 fights at 0.293 ms/fight, up to ~28 ms for a 12-probe / 96-fight warm shift; previously ~100+ ms in GDScript),
  the world-generation panels run once while a new game loads (rule 16), and everything else runs in the background through the season.
- **Stable at rest.** A fighter whose build did not change moves only by its offset, at most 48 points a fight and
  ±200 in all, so a number does not jitter from season to season without a cause.

## UI Requirements

- **Character sheet and NPC cards:** the power number (Formulas E) where chiến lực is shown today, with the state
  (provisional, stale) and the realm rank ("12th of 844 Trúc Cơ").
- **Rankings screen** (debug terminal command first, `rankings [realm]`): a realm's ranking, the player's place
  highlighted, each row name, sect, stage, power number and rated-fight count; and the Vấn Đỉnh Bảng (the top list).
- **Explain:** `explain power` breaks the number into panel base, offset and the last fights that moved the offset.
- **Change since last season** (user 2026-11-24; `design/ux/rankings.md`): each ranking row shows the places it
  climbed (▲N) or lost (▼N) since the season's results before the latest, "=" when it held, "new" when its record was
  in another realm then. Just before a season's batch containing panels or pairs is applied (rule 13; skipped for mirror-only batches so leaderboard delta arrows are never wiped), every rating record keeps `prev` (its
  base + offset, snapped to 0.1 like them) and `prev_realm`; the ranking read ranks the same list by those values (a
  fighter with no record yet ranks at today's estimate, so it is never "new" for lack of a record). Before any batch
  has applied, the column shows "—". The read never writes (ADR-0006). In Observer Mode, under the `snapshot_prev()` guard (Rule 13, Formulas J), this change/delta column reflects rank movement since the last full rating batch (`~4` seasons at default `observer_rating_stride = 4`) rather than the immediately preceding season, and relabels to **`Rank Δ`** (localized `ui.rankings.col_change_observer`, tooltip `"Change since last full rating batch (4 seasons)"`, AccessKit `"since last full rating batch …"`).
- **Event cards** keep showing the trial-fight odds (ADR-0001 step 4), not a rating estimate.

## Cross-References

| This document references | Section there | What | Use here |
|---|---|---|---|
| `design/gdd/combat.md` | Rule 2, Formulas B, Formulas K | The compiler, the reference fighters, `rating_clash`, `display_power` | Panels and fights; `display_power` replaced by Formulas E |
| `design/gdd/combat-defence.md` | Formulas A0–G | Defence in compiled fighters | Read through the compiler |
| `design/gdd/canh-gioi.md` | Formulas (stage multiplier), rule 20 | Realm, stage, `power_base` | Anchors, provisional ratings, the power number |
| `design/gdd/character-stats.md` | Formulas C, `power_base` | Pools, `B_p` | Formulas E's scale |
| `design/gdd/cong-phap.md` | Rules 6, 17, 19 | Technique slots and NPC techniques | Build changes; what panels compile |
| `design/gdd/item-database.md` | Rules 11, 21 | Equipping and what pieces give | Build changes |
| `design/gdd/sects.md` | Ranks, leaders, wars | Readers of ratings | Downstream |
| `design/gdd/npc-builds.md` | Rules 11–12, Formulas F7 (`npc_rating_backed_world_duel`) | Sole combat power authority, `is_beast` compilation, `natal_sig_bucket`, `CAST_ASSET_FILES`, `AC-PR-58` gate | Upstream build & world-duel integration |
| `design/gdd/spirit-beasts.md` | Rule 10, Formulas F3 & F6 | Companion state hash in `build_sig()`, `creatures_linh_thu`/`creatures_linh_trung` in `CAST_ASSET_FILES`, F3 compilation, F6 attrition skip | Upstream companion compilation & cache validity |
| `design/gdd/market.md` | Rule 11, Dependencies | `"m"` mirror-fight opcode piggybacked in `T−2` `SeasonBatch` (outside rating budgets) + `WorkerThreadPool` late consignments | Shared worker-pool integration |
| `design/gdd/guidance-layer.md` | Rule 6 | `diagram_preset_foreseen` vs `diagram_preset_ambush` | Rule 5 & `build_sig()` diagram binding |
| `design/gdd/dao.md` | Interactions, Formulas D3, `AC-DAO-11`, `AC-DAO-30` | `RatingService.build_sig(p)` (`ways_unlocked`, `way_nodes_open`, non-empty `avatar_way_id`), `npc_power_mult()`, `way_pick_glimpse()` / `way_apply()` re-rating | Upstream build & `build_sig()` invalidation (`#39`) |
| `design/ux/rankings.md` | Layout Specification, Rankings Screen | Rankings list, Vấn Đỉnh Bảng, provisional marker, ▲/▼/=/new/— season delta column | UI Requirements & Game UI (#37) |
| `docs/architecture/adr-0001-combat-engine-in-godot.md` | Decision 5, Migration Plan step 5 | `CombatService`, the rating profile | Dual-engine fight parity (amended by ADR-0003) |
| `docs/architecture/adr-0002-random-streams.md` | Decisions 3, 4 | One draw per world fight; keyed streams | Core Rules rules 11, 13 |
| `docs/architecture/adr-0003-fight-based-power-ratings.md` | Decisions 1–13 | RatingService architecture, ladder calibration, worker processes, one-season lag | Architectural blueprint for this GDD |
| `docs/architecture/adr-0006-game-session-facade.md` | Decision 1 | Reads never mutate world state | Player post-action panel (Edge Cases, `AC-PR-39`), non-mutating ranking reads |
| `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md` | Save schema | Persistence of ratings, `prev`/`prev_realm`, and pending batches | Save/Load (`AC-PR-48`, `AC-PR-49`) |
| `docs/architecture/adr-0012-data-driven-config-and-registry.md` | Config & worker snapshot contract | `combat_rankings.json` validation and worker data snapshots | Tuning Knobs, `AC-PR-56`, worker processes |
| `docs/architecture/adr-0015-native-fight-core.md` | Decisions, OQ3 Option A | C++ GDExtension native fight core (`0.293 ms/fight`) | Option A budgets (`60,000`), `probe_fights = 8`, GDScript fallback, OQ 7 & OQ 9 |
| `design/gdd/observer-god-mode.md` | Rule 4, Formula C, `AC-OG-07`, `AC-OG-25` | Option A speed- & pause-invariant rating cadence (`observer_rating_stride = 4`, `observer_season_fight_budget = 6,000`), `plan_mirror_only_batch` + `apply_batch` `snapshot_prev()` guard, detached Observer mutation boundary (`apply_batch` strictly inside `_roll_ratings()`, `refresh(season_key)` strictly on stride ticks; `AC-PR-39` preserved in `MORTAL_PLAY` / `POSSESSED_SANDBOX`), display-only pause refresh, detached `player = null`, ranking-quality benchmark | Rule 13, Formulas J, Edge Cases, Dependencies (`#50`, 2026-12-14) |
| `design/gdd/npc-agency-and-arcs.md` | Formula E, S8.3, Dependencies | Top-50 rating ladder (`rating_rank <= 50`) Tier-1 derivation floor and O(1) `RatingService.world_fight()` in S8.3 co-location encounters and emergent arc duels | Interactions, Dependencies (`#51`, 2026-12-14) |
| `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` | §3.3 | Every-season `_roll_ratings()` (`X → X + 2` lag), `observer_season_fight_budget = 6,000` stride full batches vs. non-stride `plan_mirror_only_batch` + `apply_batch` `snapshot_prev()` guard, non-mutating `RatingService.peek_*` pause preview | Rule 13, Formulas J, Dependencies (2026-12-14) |

## Acceptance Criteria

Drafted with `qa-lead` (lean review). [Logic] criteria run in GdUnit4 with fixed seeds and the default
`combat_rankings.json`; fights are stubbed with scripted results where a criterion tests arithmetic, not the engine.
Ratings compare within ±0.05 (the stored 0.1).

**Core Rules**

- **AC-PR-01** [Logic] Rule 1. **GIVEN** NPCs, the player and a spirit beast, **WHEN** ratings start and a season runs, **THEN** all three have a rating and a power number; the beast is in no ranking and no pair.
- **AC-PR-02** [Logic] Rule 2. **GIVEN** base 1447.0 and offset 11.4, **WHEN** the rating is read, **THEN** it is 1458.4, with base and offset stored separately to 0.1.
- **AC-PR-03** [Logic] Rule 3, Formulas A. **GIVEN** test calibration data (anchors 1000 / 5400 / 9800 / 14200 / 18300, 240 a rung) and two worlds with different seeds read in seasons 1 and 9, **WHEN** each realm's typical fighter's rating is read, **THEN** it is the stored anchor in every case.
- **AC-PR-04** [Logic] Rule 3. **GIVEN** anchors, ladders and `health_elo` stored for the data version, **WHEN** a game loads and runs a season, **THEN** calibration runs 0 fights and the stored values are used.
- **AC-PR-05** [Logic] Rule 4. **GIVEN** fighters at Luyện Khí, Trúc Cơ and Hóa Thần, **WHEN** their panels run, **THEN** every probe is a rung of the fighter's own realm's ladder, within `[k_min, +k_max]` (`−256..+416` at `rung_div = 32`, `673` rungs/realm; `±32` on the illustrative `rung_div = 4` test ladder), and rung `k`'s fighter is that realm's typical reference fighter with `stage_mult`, `n_body` and `n_qi` multiplied by `g = 2^(k / (2 · rung_div))` and `block`/`body_block` divided by `g`.
- **AC-PR-06** [Logic] Rule 4, Formulas B. **GIVEN** the illustrative test fixture (`rung_div = 4`, `k_max = 32`, `warm_step = 2`, `cold_step = 8`, `coarse_bracket = 4`, `probe_fights = 4`, `coarse_probe_fights = 2`) and a scripted fighter that wins every probe at rung 4 or below and loses above (`score > probe_fights / 2`; tie moves down), **WHEN** a cold panel runs, **THEN** it probes rungs 0, 8, 4, 6, 5 in that order, 4 fights each with 2 on each side of the coin order (20 fights, none counted in n), ending at bracket [4, 5]; **WHEN** a warm panel runs from rung 3, **THEN** it probes 3, 5, 4 (12 fights); **WHEN** a coarse panel runs cold, **THEN** it probes 0, 8, 4 at 2 fights each (6 fights).
- **AC-PR-07** [Logic] Rule 5 (parametrised over its causes other than a breakthrough, which is AC-PR-37). **GIVEN** a Rated fighter at R, **WHEN** any build change of rule 5 happens, **THEN** it is Stale and still rated R until a panel runs. **GIVEN** the player Rated, **WHEN** `diagram_preset_foreseen` changes, **THEN** `RatingService.build_sig(p)` changes, the player becomes Stale, and `Diagrams.panel_payload()` compiles `diagram_preset_foreseen`; **WHEN** only `diagram_preset_ambush` changes, **THEN** `build_sig(p)` and rating state are unchanged (NPCs read `c.diagram`).
- **AC-PR-08** [Logic] Rule 5. **GIVEN** a Rated fighter, **WHEN** it ages a season, travels or gains khí vận, **THEN** it stays Rated and no panel is queued.
- **AC-PR-09** [Logic] Rule 6, Formulas D. **GIVEN** offset +195, n 0, E 0.5, **WHEN** it wins a rated fight, **THEN** its offset is +200.0 (not +219); the mirror gives −200.0.
- **AC-PR-10** [Logic] Rule 6. **GIVEN** offset +40.0 and n 15, **WHEN** a new panel replaces its base, **THEN** its offset is +20.0 and n is 7.
- **AC-PR-11** [Logic] Rule 7. **GIVEN** a seeded world with at least 20 NPCs in each realm, **WHEN** a season's matchmaking runs, **THEN** each NPC is in at most 2 / 4 / 4 / 0 / 0 matchmaking fights by realm, every pair is same-realm, and both sides' offsets update.
- **AC-PR-12** [Logic] Rule 7. **GIVEN** the same world, **WHEN** pairs form, **THEN** every pair is within 5 places in the start-of-season rating order, or within 10 when widened (AC-PR-36).
- **AC-PR-13** [Logic] Rule 7. **GIVEN** a Trúc Cơ player mid-ranking, **WHEN** 4 seasons of matchmaking run, **THEN** the player is in no pair and the player's offset and n are unchanged.
- **AC-PR-14** [Logic] Rule 8. **GIVEN** 28 rated Nguyên Anh and Hóa Thần NPCs, **WHEN** a season runs, **THEN** exactly 378 round-robin fights run, every pair once.
- **AC-PR-15** [Logic] Rule 8. **GIVEN** 200 Kết Đan NPCs unchanged for a year and an ample budget, **WHEN** its 4 seasons run, **THEN** 19,900 pairs run, each once, 4,975 a season; **AND GIVEN** a budget that truncates each season's slice to 35 %, **THEN** the played pairs follow the keyed shuffle (identical for the same seed) and over 20 seeds no id band (a tenth of the realm's NPCs in id order) plays fewer than 25 % or more than 45 % of its pairs.
- **AC-PR-16** [Logic] Rule 9. **GIVEN** NPCs all at 1500.0 (n 10, age 50, id 7), (n 10, age 80, id 9), (n 12, age 30, id 3) and a Provisional NPC at 1600, **WHEN** the ranking is built, **THEN** the order is the Provisional NPC (marked), id 3, id 9, id 7.
- **AC-PR-17** [Logic] Rule 9. **GIVEN** a realm with a Gone NPC and the player, **WHEN** its ranking is built, **THEN** the player is listed, the Gone NPC is not, and the top list is exactly the Nguyên Anh and Hóa Thần ranking.
- **AC-PR-18** [Integration] Rule 10. **GIVEN** the flag on, the test anchors and a fighter at R 6,500, **WHEN** the character sheet, the NPC record, a beast's own card, and a mass-clash member ranking read power, **THEN** all read 1,780 and none reads chiến lực (under `--ratings on`, owned beasts compile directly via `spirit-beasts.md` F3; `BeastKeeper.power_shares` applies only in `--ratings off` fallback mode).
- **AC-PR-19** [Logic] Rule 11. **GIVEN** NPCs at 1450 and 1400 with +10 khí vận for A, **WHEN** the world tick resolves their duel, **THEN** 0 fights run, the session stream advances exactly 1 draw, and a draw of 0.580 gives A, 0.582 gives B.
- **AC-PR-20** [Integration] Rule 11. **GIVEN** a sect war, **WHEN** it resolves, **THEN** it uses `rating_clash` with members ordered by power number.
- **AC-PR-21** [Integration] Rule 12. **GIVEN** the player (R 1450, n 4) against a rated NPC (R 1400, n 14), **WHEN** the player takes the event fight and loses, **THEN** a full fight ran, the player's offset moves −19.6 and the NPC's +11.4, and both n rise by 1.
- **AC-PR-22** [Integration] Rule 12. **GIVEN** an event card for a fixed matchup, **WHEN** the opponent's offset changes by +150 with builds unchanged, **THEN** the card's odds are unchanged (trial fights, not E).
- **AC-PR-23** [Logic] Rule 13. **GIVEN** game seed X, season S and fighters a and b, **WHEN** their fight is seeded with a and b in either order, **THEN** the seed and the result are identical; **AND GIVEN** a Trúc Cơ panel probe's 8 fights against one rung, and a Kết Đan pair that meets in matchmaking and its round robin in the same season, **THEN** every one of those fights has a distinct seed; **AND GIVEN** a fighter whose coarse panel and later full panel both probe rung 4 in one season (or a player whose panel runs for two builds in one season), **THEN** the fights against that rung carry indexes 0, 1, 2, … in run order and no two share a seed; a world-generation panel's seeds use season 0.
- **AC-PR-24** [Logic] Rule 14. **GIVEN** a queue with the player's Stale panel, a Stale Hóa Thần panel, a Provisional Luyện Khí panel, the Nguyên Anh and Hóa Thần round robin, matchmaking and Kết Đan round-robin pairs, **WHEN** the batch runs, **THEN** they run in exactly that order.
- **AC-PR-25** [Logic] Rule 14. **GIVEN** `season_fight_budget` 200 and `panel_budget_share` 0.5 in test data and more work than that, **WHEN** a season runs, **THEN** exactly 200 fights run (the player's synchronous post-action panel, AC-PR-39, runs outside the season budget), of which at most 100 are panel fights; **AND GIVEN** only 40 panel fights queued, **THEN** the other 160 are round-robin and matchmaking fights.
- **AC-PR-26** [Logic] Rules 15, 16, 16a. **GIVEN** a new game's world generation with matching `cast_ratings.json` and non-cast generated NPCs, **WHEN** loading finishes, **THEN** every matching living authored cast member and authored spirit beast starts `Rated` (`offset = 0`, `n = 0`, `0` load-time fights), the player is `Rated` from a synchronous full panel, every unrated non-cast generated NPC (and any uncached cast fallback) of Kết Đan and above, then those at the player's starting place, is `Stale` with a coarse base until `worldgen_fight_budget` (set to 60 in test data) is spent, every other unrated generated NPC is `Provisional`, the first season's budget count is 0, and the first season's queue holds the unrated/stale fighters' full panels in rule 14's order; **AND GIVEN** a Trúc Cơ stage-2 NPC created during play, **WHEN** its rating is read before its panel runs, **THEN** it is Provisional at 6,127 (test ladder).
- **AC-PR-58** [Logic] Rule 16a. **GIVEN** `assets/data/cast_ratings.json` matching the active `data_version`, `world_data_version`, `world_history_version`, and each living authored cast member's `realm` and `build_sig`, **WHEN** `RatingService.worldgen()` runs, **THEN** matching living cast and authored beasts load as `Rated` (`base` snapped to `0.1`, `offset = 0`, `n = 0`, `panels = 1`, `0` load fights), the player and non-cast generated NPCs still run rule 16 panels, and a post-load build change on a loaded cast member transitions it `Rated -> Stale`; **AND GIVEN** a missing file, mismatched header version, or an entry whose `sig` or `realm` mismatches, **THEN** the affected fighters fall back cleanly to rule 16 (`Stale` coarse panel or `Provisional`) with no crash and no stale rating applied.
- **AC-PR-59** [Integration] Rules 3, 4, Formulas C. **GIVEN** the post-Đạo-Đồ `combat_reference_fighters.json` (`POST_DAO_DO_TYPICAL`) and `combat_rankings.json` (`k_min = -256`, `k_max = 416`, `rung_div = 32`, `673` rungs/realm), **WHEN** `export_reference_fighters.py --check`, `export_rankings_calibration.py --check`, `combat_parity_test.gd`, and `tools/design/ranking/export_cast_ratings.gd -- --check` run, **THEN** all `5/5` `t6_typical_mirror_r0..r4` mirrors last `30.0–60.0 s`, calibration is `100%` strictly monotonic with `0` saturation errors across `5 × 672 = 3,360` rung gaps, **`0` off-top and `0` off-bottom clipping** occur across all 5 realms (`0/3` authored Hóa Thần and `0/40` Nguyên Anh clip rung `+416`), and `mac_quy_khu > thoi_khinh_hong > han_tu_nguu > A_4 > cu_thuy_bach` holds on base panel rating alone.
- **AC-PR-60** [Logic] Rules 13, 14. **GIVEN** a seeded session advancing seasons N, N+1, and N+2, **WHEN** season N's batch is planned at the start of season N, **THEN** season N's results are NOT applied before season N+1's pairing (at most two batches are in flight, `_rating_prev` and `_rating_batch`) and ARE applied in rule 13's fixed order (panels by fighter id, then pair fights by sorted pair ids and fight index) at the end of season N+1 before season N+2's pairing reads ratings; **AND GIVEN** a single multi-season action advancing `M > 1` seasons back to back, **THEN** the `M` seasons beginning inside the action split one `season_fight_budget` evenly in order (total planned fights across those `M` seasons `≤ season_fight_budget`), each batch still applies one season late, and the first season after the action plans at the full `season_fight_budget`.

**Formulas**

- **AC-PR-27** [Logic] A. **GIVEN** 1450 and 1400, **WHEN** E is computed, **THEN** E = 0.571 (±0.001), E(a,b) + E(b,a) = 1, a 400-point gap gives 0.909, and one realm step (about 4,400) gives above 0.9999.
- **AC-PR-28** [Logic] B. **GIVEN** the test Trúc Cơ ladder (A_1 5400, 240 a rung), start rung 0 and probes at rungs 0 / 8 / 4 / 6 / 5 scoring 4 / 0 / 3 / 1 / 2 of 4, **WHEN** the base is solved, **THEN** it is 6,559 ± 1, bit-identical across two runs.
- **AC-PR-29** [Logic] B. **GIVEN** the same ladder and a cold search that wins every probe (rungs 0, 8, 24, 32, each scoring 4 of 4), and its mirror that loses every probe (0, −8, −24, −32), **WHEN** solved, **THEN** the bases are 13,418 ± 1 (L_32 13,080 + 338) and −2,618 ± 1, both finite, and the fighter's id is logged.
- **AC-PR-30** [Logic] C. **GIVEN** a test calibration fixture with `calibration_fights = 400` and `prior_games = 1` where rung k+1 scores 300 wins and 20 draws in 400 against rung k, **WHEN** the gap is calibrated, **THEN** s' = 0.7743 and the gap is 214.2 ± 0.1; **AND GIVEN** a gap whose share is 398.5 of 400, **THEN** calibration fails and names the realm and the rungs.
- **AC-PR-31** [Logic] D. **GIVEN** a (1450, n 4) loses to b (1400, n 14), **WHEN** offsets update, **THEN** K_a = 34.3, K_b = 20.0, offset_a −19.6, offset_b +11.4.
- **AC-PR-32** [Logic] D. **GIVEN** n = 0 / 10 / 20 / 40, **WHEN** K is computed, **THEN** it is 48 / 24 / 16 / 16.
- **AC-PR-33** [Logic] E. **GIVEN** the test anchors and R = 6,500 / 1000 / 5400 / 9800 / 14200 / 18300 / 0 / 25,000 / −20,000, **WHEN** the power number is computed, **THEN** it is 1,780 / 100 / 1,000 / 10,000 / 100,000 / 1,000,000 / 59 / 43,100,000 / 1.
- **AC-PR-34** [Logic] F. **GIVEN** 1450 against 1400 with +10 khí vận, then 2600 against 1000, then 1000 against 2600, **WHEN** P(A) is computed, **THEN** it is 0.581 / 0.98 / 0.02.
- **AC-PR-34a** [Logic] F. **GIVEN** `health_elo` 3,000 and A (1450, v 0.9) against B (1400, v 1), no khí vận, **WHEN** P(A) is computed, **THEN** it is 0.377 (±0.001); with A at v 0.5 it is 0.02 (the floor); **AND GIVEN** v 0.05 and v 0.4 on one side, **THEN** both use v_c 0.4 (−1,194); stored rating, offset and rank are unchanged after the fight.
- **AC-PR-54** [Integration] B. **GIVEN** a generated 5,000-NPC world after world-generation coarse panels and one year of refinement, **WHEN** bases are read per realm, **THEN** in each realm with at least 20 NPCs the 10th-to-90th percentile spread of `base` is at least 1,000 points (the 2026-11-14 probe measured ×10 to ×23 in typical-health terms) and no 240-point bin holds more than 25 % of the realm's NPCs.
- **AC-PR-56** [Logic] B, Tuning Knobs. **GIVEN** `combat_rankings.json` with `k_max / rung_div` below 6, **WHEN** the data loads, **THEN** it is refused with the knob names logged; **AND GIVEN** the default `k_min = -256`, `k_max = 416`, `rung_div = 32` (`673` rungs/realm), **THEN** it loads and the ladder spans ×1/256 to ×8,192.
- **AC-PR-55** [Integration] B. **GIVEN** 50 sampled NPCs with a cold full panel, **WHEN** each takes a warm panel from its rating and, separately, a coarse one, **THEN** the warm base is within ×1.19 strength of the cold base (`rung_div / 4` rungs: 8 at 32) for at least 90 % and the coarse base within ×1.68 (`3 · rung_div / 4` rungs: 24 at 32) for at least 85 % (Open Question 8). *Rescaled 2026-11-14 (user decision) from the rung counts written at `rung_div` 4; coarse's bar lowered from 90 % because a coarse base only orders a new world until its full panel runs. Measured: warm 100 %, coarse 88 %.*
- **AC-PR-35** [Logic] G. **GIVEN** the test ladders and Trúc Cơ stage 2, Luyện Khí stage 0 and Hóa Thần stage 3, **WHEN** R_prov is computed, **THEN** it is 6,127 (power 1,460) / 1000 / 19,329.

**Edge Cases**

- **AC-PR-36** [Logic] **GIVEN** an odd count in a realm and a forced case with every neighbour within 5 used, **WHEN** pairing runs, **THEN** the window widens once to 10, an NPC still unpaired sits out, and no pair repeats in the season.
- **AC-PR-37** [Logic] **GIVEN** a Rated Luyện Khí stage-3 NPC with offset +40, **WHEN** it breaks through to Trúc Cơ stage 0, **THEN** it is Provisional at 5400 + 40 = 5,440 (test anchors), shown provisional; **WHEN** its Trúc Cơ panel then runs, it is a cold search, **THEN** its offset becomes +20.
- **AC-PR-38** [Logic] **GIVEN** 3 build changes in one season, **WHEN** the batch runs, **THEN** exactly 1 panel runs, compiled from the final build.
- **AC-PR-39** [Integration] **GIVEN** the player Rated, **WHEN** an action changes the player's build and the power number is then opened twice with no build change between, **THEN** 1 panel runs, at the end of that action; opening the number runs none and leaves `to_dict()` unchanged; and the season budget count is unchanged. (Revised 2026-11-22, ADR-0006 decision 1.)
- **AC-PR-40** [Logic] **GIVEN** a panel fight and a rated fight that each end in a `draw` (including a mutual fatigue draw per Combat `AC-CB-58`; `time_limit` retired), **WHEN** scored, **THEN** each is 0.5 for both sides.
- **AC-PR-41** [Logic] **GIVEN** the compiler refuses fighter X, **WHEN** the batch runs, **THEN** it completes, X's state and rating are unchanged, the log names X's id, and X's panel is queued next season.
- **AC-PR-42** [Logic] **GIVEN** a realm with 1 rated NPC, **WHEN** a season runs, **THEN** that realm has 0 matchmaking and round-robin fights and the NPC's rating is unchanged.
- **AC-PR-43** [Logic] **GIVEN** an NPC with pending fights and one already applied, **WHEN** it dies mid-season, **THEN** its pending fights drop, the applied result stands, and it is Gone with its last rating kept, absent from rankings.
- **AC-PR-44** [Logic] **GIVEN** budget 50 and a queue of panels, round-robin and matchmaking work, **WHEN** the season ends, **THEN** unfinished panels head the next queue, unplayed matchmaking and round-robin fights drop, and at the year's end undealt Kết Đan pairs drop.
- **AC-PR-45** [Logic] **GIVEN** Rated and Provisional fighters and a changed data version, **WHEN** the game loads, **THEN** the new anchors and ladders are read (0 calibration fights in the game), every Rated fighter is Stale with its offset carried and every Provisional fighter stays Provisional; each panel then applies `offset_keep` once, in the AC-PR-24 order.
- **AC-PR-46** [Logic] **GIVEN** a Provisional NPC at 6,127 in a world fight, **WHEN** it resolves, **THEN** P uses 6,127 and no offset or n changes on either side.
- **AC-PR-47** [Logic] **GIVEN** a fighter (1800, n 0) beating a rated 1000 opponent, **WHEN** offsets update, **THEN** its offset moves +0.5 (E 0.990), and 1,000 such wins never exceed +200.

**Cross-system**

- **AC-PR-48** [Integration] **GIVEN** fighters with base, offset, state, n, panel data version and pending season work, **WHEN** the game saves and reloads, **THEN** every field matches and the next season's ratings equal those of a run that never saved.
- **AC-PR-49** [Integration] **GIVEN** an old save with no rating fields, **WHEN** it loads, **THEN** every living fighter is Provisional at R_prov.
- **AC-PR-57** [Logic] UI Requirements, change since last season. **GIVEN** a ranked realm and its snapshot (every
  record's `prev`), **WHEN** one record from the lower half gains enough offset to lead, **THEN** the ranking read
  gives it rank 1 and a move equal to its old rank − 1, someone it passed shows a negative move, and with no snapshot
  every move is 0 and nobody is "new" (`session_reads_test`).
- **AC-PR-50** [Integration] **GIVEN** `combat_rankings.json` `enabled` false and a save with stored ratings, **WHEN** a season runs, the sheet shows power and a world fight resolves, **THEN** the sheet shows chiến lực, the world fight uses the duel with 1 session draw, rating code runs 0 fights, and the stored ratings save back byte-identical.

**Performance and determinism**

- **AC-PR-51** [Performance] **GIVEN** a 5,000-NPC world at the default `60,000` budget on the default native C++ backend (`ADR-0015`, 8 workers), **WHEN** a season batch runs, **THEN** at most 60,000 fights run and the batch completes in `≤ 15 s` wall time (~17.6 CPU-s / ~2.5 s typical at `0.293 ms/fight`), all off the main thread, no main-thread frame exceeds 33 ms, and the player's synchronous panel completes within 200 ms (~14–23 ms typical, up to ~28 ms); **AND GIVEN** a new 5,000-NPC world on 8 workers, **THEN** the world-generation coarse panels complete within 120 s (Open Question 7; GDScript-only fallback environments lower `season_fight_budget` / `worldgen_fight_budget` per rules 14 and 16).
- **AC-PR-53** [Logic] Rule 13, Formulas D. **GIVEN** a fighter with a Stale panel and a matchmaking fight in the same season, **WHEN** the batch applies, **THEN** the panel applies first (offset ×0.5, n halved), then the fight updates the halved offset with K read from the halved n, in every run and worker count.
- **AC-PR-52** [Logic] **GIVEN** seed X and season S, **WHEN** the batch runs twice with 1 worker and twice with 8 (once with forced random completion delays), **THEN** every fighter's base, offset, n and state are bit-identical across all four runs, and the session stream advances only by world-fight draws, 1 each.

## Open Questions

| # | Question | Owner | Resolve by |
|---|---|---|---|
| 1 | ~~Calibration: generated NPCs sit far from the typical fighter~~ **Resolved 2026-11-14 (user):** the ladder panel rates NPCs wherever they sit, so Power Rankings does not need NPCs near typical. The measured spread (`design/research/power-rankings-measurements.md`: Luyện Khí median ×0.26, Kết Đan median ×8.5 of typical) goes to the NPC substance and difficulty-target work as an input | user | Done |
| 2 | ~~Does `realm_step` 400 match fights?~~ **Resolved 2026-11-14 (user):** no; a realm is about 4,400 Elo (typical r+1 ≈ ×29 typical r). Anchors are measured (Formulas A, C) | systems-designer | Done |
| 3 | ~~Top-end member saturates~~ **Resolved 2026-11-14 (user):** confirmed (top-end beats even ×256 typical); the top-end member is gone, replaced by the ladder, with a saturation guard on rung gaps (Formulas C) | systems-designer | Done |
| 4 | ~~The strongest-under-heaven list needs an in-world name~~ **Resolved 2026-11-14 (user):** Vấn Đỉnh Bảng (問鼎榜, the Summit-Asking List), rule 9 | writer | Done |
| 5 | ~~How many builds change a season?~~ **Measured 2026-11-14:** 2.3–6.4 % (mean 3.85 %), 95 % stage changes; fits the panel share. **Re-measure** once the world tick gives NPCs techniques and items, which it does not yet | systems-designer | When NPC acquisition is built |
| 7 | ~~Fight cost~~ **Measured 2026-11-14 (ADR-0003 spike, release export):** a real NPC fight is 12.3 ms single-threaded; `WorkerThreadPool` gives only about ×2.5 on 16 cores (string, StringName and dictionary reference traffic serialises GDScript threads). Resolved by limiting rule 16's load set (`worldgen_fight_budget`). **Amended 2026-12-01 (ADR-0015 OQ3 Option A):** release-export C++ native fight core measured `0.293 ms/fight` (`145.18×` over tuned GDScript, `805.2×` over 2026-11-30 baseline), enabling `season_fight_budget` `10,000 → 60,000` (`~17.6 CPU-s` / `~2.5 s` on 8 workers), `worldgen_fight_budget` `8,000 → 60,000` (`~17.6 CPU-s` / `~2.5 s` on 8 workers), `probe_fights` `4 → 8`, `coarse_probe_fights` `2 → 4`, `match_fights` `[1, 2, 2, 0, 0] → [2, 4, 4, 0, 0]`, `calibration_fights` `400 → 800`, and `calibration_probe_fights` `40 → 80` while keeping rule 16's load priority order and scope unchanged | systems-designer | Done |
| 9 | ~~Thread scaling: an integer-keyed hot loop (modifier keys, statuses and hit contexts as integers and typed objects instead of string-keyed dictionaries)~~ **Resolved 2026-12-01 (`ADR-0015`):** implemented as the C++ GDExtension native fight core with integer-keyed hot loop (`0.293 ms/fight` release-export, `145.18×` over tuned GDScript, `805.2×` over the 2026-11-30 baseline), unlocking Option A budgets (`60,000` fights/season in `~2.5 s` on 8 workers; `1,769` cast precompute in `7.11 s`) | lead-programmer | Done |
| 8 | ~~Is a warm search as accurate as a cold one, and a coarse one good enough to order a new world?~~ **Resolved 2026-11-14 (user):** measured on 50 NPCs, warm within ×1.19 of cold 100 %, coarse within ×1.68 88 %; AC-PR-55 rescaled to strength, coarse at 85 %; no knob change | systems-designer | Done |
| 6 | Which world events read ranks (challenges for a top-10 place, sect recruitment of high-ranked rogues, rivalries) is for the Living World Tick and Sects to design | world-builder | With the Living World Tick GDD |
| 10 | ~~Endgame `NS → DT` Elo anchor compression & cast overlap (Locked Ruling A4, 2026-11-29)~~ **Resolved 2026-11-30 (Locked Ruling A4 Option B; `production/qa/evidence/tech-setup/a4-calibration-2026-11-30.md`) & refreshed 2026-12-01 (Option A `800/80` + struck-answers-ward `per_pulse: 2`):** Buffed real R4 Hóa Thần combat scaling in `combat_engine.json` (`U[4]: 251.19 → 1758.33`, `BLOCK_UNIT[4]: 6.883 → 48.181`, exact `×7.0`), matched `POST_DAO_DO_TYPICAL[4]` truthfully to real median R4 builds (`M = 77.42`, `n_body = 7.07`, `t6_typical_mirror_r4` `37.83 s`), recalibrated `combat_rankings.json` (live 2026-12-01 `data_version = "e7b92e27924224a1"`, `A_4 = 87,781.361`, `NS → DT` step `+22,338.0` Elo, `health_elo = 2,089.448`, `0` saturation errors across `2,560` gaps), and regenerated `cast_ratings.json` (`asset_digest = "30aafe32abc10e53"`, `1,769` entries, `128,288` fights / `72.5` avg, `0/1,769` off-top clipping, `3/1,769` R2 off-bottom at `19,075.8`; `cu_thuy_bach 85,223.5 < A_4 87,781.4 < mac_quy_khu 101,854.5 < thoi_khinh_hong 108,949.9`) | systems-designer | Done |
