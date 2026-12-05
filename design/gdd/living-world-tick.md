# Living World Tick

> **Status**: Designed 2026-11-15 (pending review; lean mode, no specialist lenses run)
> **Author**: user + Claude
> **Last Updated**: 2026-12-05 (Acts I–VI "The Deep Weave" Living World Backfill: S8 `ScriptedWorldEvents` [`168` events / `504` branches `Y1204–Y1346`, `4` Act III systemic ripple types + `9` Act V mutation primitives (`6` geopolitical + `3` macro world-era), `data["geopolitics"]` & `data["world_eras"]` telemetry, `world:w_scripted_events`] and `CastLifeEngine` [`66+` featured cast, `16` timed arrivals, `12` 3-stage courtship arcs / `36` stages incl. next-gen arrival courtships with `is_player_courting` guard, `60` autonomous scenarios incl. `12` Act V-reactive, `6` multi-part sequel chains & `6` cross-gen arrival scenarios, `world:w_cast_life`, zero-flush `db.table_view("people")`, `< 0.5 ms/season` S8 budget]; earlier 2026-12-02 Balance Tuning P1-2)
> **Last Verified**: 2026-11-15
> **Implements Pillar**: A World That Remembers; Every Season Counts (game-concept.md § Game Pillars); anti-pillar: not a granular world simulation
> **Amended 2026-11-25** (user rulings, world-depth pass: `design/world/depth/DECISIONS-2026-11-25.md` group 11): the intake floor `world_cultivators_min` is 5,000, was 3,000 (Formulas C, Edge Cases, AC-LW-09, AC-LW-27).
> **Amended 2026-11-29** (back-links synced from Approved `#16`, `#18`, `#19`, `#20` GDDs + Holistic Fix Pass): Spirit Beasts (`#19`) `WorldTicker` lifecycle, pre-aging player-beast skip, `beast_lifespan`, conserved `BeastKeeper.npc_season()`, and `npc_death()` hooks; Market (`#20`) season-`T` `"open"` / end-of-`T` `GameSession._pass_season` auto-resolve, `MarketAuctions.on_person_death` ordering, `T−4..T−1` `s_spend` saving pause, and `T−2` `SeasonBatch` `"m"` mirror wave; Formulas E `bonus_ceilings` retired in favor of canonical `bonus_curves` (`lifespan_frac: 0.15`, `character-stats.md` Rule 14); single authoritative S1–S11 tick sequence ratified reconciling `world_ticker.gd`, `npc-builds.md:54` pre-stub intake, and `BeastKeeper.npc_season()` (B9); `WorldTicker` `db.log_event()` `text_key`/`text_params` contract added for mid-save locale switching (W10).
> **Amended 2026-12-02** (Balance Tuning P1-2): `tick.npc_cultivation_seasons_per_stage` changed from scalar `14` to per-realm array `[18, 28, 60, 120, 220]` (matching realm lifespans `120 / 200 / 500 / 1,000 / 2,000` yrs so at live post-M1 `econ_mult` `1.2–1.6×`, NPCs take ~11 / 17 / 33 / 59 / 102 yrs to reach peak stage instead of 6.5–8.7 yrs across all realms; backward-compatible with scalar `int`/`float` override).
> **Amended 2026-12-05** (Acts I–VI "The Deep Weave" Living World Backfill): S8 now runs `ScriptedWorldEvents.tick_season` (`src/gameplay/world/scripted_world_events.gd`, `assets/data/world_scripted_events.json` — `168` events / `504` branches `Y1204–Y1346`, including Act V's `6` geopolitical and `3` macro world-era mutation primitives) and `CastLifeEngine.tick_season` (`src/gameplay/world/cast_life_engine.gd`, `assets/data/cast_life_events.json` — `60` autonomous scenarios, `12` 3-stage courtship arcs / `36` stages, `16` timed arrivals) strictly after `event_engine.run_npc_season` and strictly before `S8b_ties` (`TieTick.run`), consuming zero `session.rng` draws and preserving strict Formula H `|gap| == 0` conservation and native S2 deferred-age parity.

## Summary

Once each season the world moves without the player: every non-player cultivator ages, heals, trains at a pace set by talent and place, may break through (the fixed cast by authored fates) or die of old age (leaving an estate and, for a sect leader, a successor), the world refills to its 5,000 cultivators and its wild beasts, one rare duel may happen, and the tick then calls the other seasonal systems (Sects, Travel & Map, Regional Economy, NPC events, NPC Traits, Power Rankings) in one fixed order. It does no per-body, per-item or per-tile simulation. News lines (tin đồn) about people the player knows, or events big enough to matter, tell the player what they would hear; after long seclusion a digest sums up the years; once a year old records are compacted so the save stays small.

> **Quick reference** — Layer: `Feature` · Priority: `Vertical Slice` · Key deps: `World DB, Realms, NPC Builds, Edges (NPC half), Time & Turn; calls Sects & Missions, Travel & Map, Regional Economy & Trade, Event Engine, NPC Traits, Power Rankings`

## Overview

The Living World Tick is the one place where the season passes for everyone except the player. The player's own season (cultivating, travelling, resting) is resolved first by the session; the tick then advances the world's 5,000 cultivators by one season and runs, in a fixed order, the seasonal step that every other world system owns. It is **abstract by design**: the land is fixed, the history is authored, and the tick changes only records (age, stage, realm, life, wealth, sect membership, a rare duel's result) and a news log, never positions on a path or items one by one (anti-pillar in game-concept.md). It is automatic: the player never operates it, they hear what it did as news, as changed prices and sects, and as the people they know ageing, rising or dying. Without it the world would stand still between visits, and *A World That Remembers* and *Every Season Counts* would be empty.

This GDD describes a system that is **partly built**. The people step, intake, the duel and item decay exist in `src/gameplay/world/world_ticker.gd`; the calls into Sects, Travel & Map, Regional Economy, NPC events and NPC Traits are owned by GDDs that are designed but not built. Every rule and step below is marked **Built**, **Changed** (built, and this GDD alters it) or **To build**.

## Detailed Design

### Core Rules

1. **One tick per season, for the whole world.** The session calls the tick once each time a season passes, whatever the player did (cultivate, travel, closed-door, rest). A bulk command of *n* seasons calls it *n* times, in order. A year rollover runs the session's yearly step first. *(Built.)*
2. **The player (and player-owned Spirit Beasts) are never touched.** The tick skips the record flagged `is_player`. `WorldTicker.tick()` (`world_ticker.gd:64–86`) MUST hoist `var player_id: String` above the `for p in _db.living():` loop at line 64 and skip player-owned Spirit Beasts (`p.get("is_beast", false) and str(p.get("owner_id", "")) == player_id`) **strictly BEFORE aging at line 67** (`p["age"] += season_years`), so player-owned beasts never double-age or double-grow (`GameSession._pass_season` Step 13b owns all player beasts; `spirit-beasts.md` Rules 2, 6). The player's own ageing, cultivation and death stay with the session. *(Built for player; **To build** for pre-L67 player-beast skip.)*
3. **Season order is fixed** (table below). A step reads only what earlier steps in the same tick, or earlier ticks, wrote; no step reads a value a later step writes this season. Each callee GDD owns the inside of its step; this GDD owns the order, the hand-offs and the budget.
4. **The people step (S2).** For every living non-player person, in World DB table order: add `1 / seasons_per_year` to `age`; if `age` ≥ lifespan, the person dies of old age (rule 9) and takes no further step; otherwise:
   - **Recovery.** Vitality recovers by the player's own rule: `vitality = min(vitality + injury_recovery_frac_per_season, 1)` (0.25, `character_attributes.json`). Heart demon (tâm ma) and pill poison (đan độc) are not tracked for NPCs. *(To build: today NPC injuries from events never heal, so their rating roll stays lowered for life.)*
   - **Stage.** Below the last stage of the realm, the person advances one stage with chance `p_stage_i` (Formulas A, scaled by talent and place, Formulas H), which raises `level` to the new stage's first level and refreshes the stored power. *(Changed: today the chance is the same for everyone.)*
   - **Breakthrough.** At the last stage, if a next realm exists: on first reaching the bình cảnh (bottleneck) of a realm, the person's fate for that realm is set once and stored in `bt_fate`: **authored** for a fixed-cast member who has an authored fate for that realm (rule 15), otherwise **rolled** from Progression Edges' per-gate NPC odds. A fated person breaks through with chance `p_bt` each season (Formulas B), moving to the next realm, stage 0, and logging a `tick_breakthrough` event. An unfated person stays at the bình cảnh until death. NPCs never run a Heavenly Tribulation (Thiên Kiếp rule 1): their fate already includes it.
   - **Beasts (Spirit Beasts `#19`, `spirit-beasts.md` Rule 6).** Player-owned beasts are skipped before aging (rule 2). Wild and NPC-owned Spirit Beasts (`is_beast == true`) age `+0.25` years/season and check old-age death strictly against **`creatures_linh_thu.json` `beast_lifespan = [150, 260, 650, 1400, 3000]`** years (~`1.25×` cultivator lifespan) — NOT cultivator `_gd.realm(realm_index).lifespan`. An ownerless beast does nothing but age and die; an NPC-owned beast trains like a person and NPC-owned beasts are capped at `min(4, owner.realm_index + 1)`. Conserved NPC beast upkeep (**`BeastKeeper.npc_season()`**) runs in **S6** right after `CaveAbode.npc_season()` (strictly guarded by `if money != null:`, running **after S2 `old_age_death`** so dead NPCs are already skipped and their beasts already released by `npc_death()`, superseding the legacy `world_ticker.gd:54` pre-`old_age_death` ordering), charging each living NPC's seasonal beast upkeep strictly from disposable surplus above `reserve_by_realm[owner_r]` (`max(0.0, floor(owner.linh_thach - reserve))`) in one batched **`MoneyLedger.burn_many(takes, "craft_fuel")`** call (booking into Formula H `burn_craft`, keeping `|gap| == 0`; below reserve, skips gracefully without abandonment). Beasts are not counted as cultivators for intake; wild beasts have their own refill (rule 16). *(Partially built; **To build** for pre-L67 player-beast skip, `beast_lifespan`, NPC cap, and conserved `BeastKeeper.npc_season()` in S6.)*
5. **Sects season tick & F17 intake demand (S3, harmonized 2026-11-29 with `npc-builds.md:54`).** After S2's people step (deaths, successions, breakthroughs), the Sects tick runs (great sects, then vassals) to update sect treasuries, wars, embargoes, and compute each sect's F17 demand `d_s` for new Qi Refining members (`0` for Strained/Collapsing sects) before intake builds any new person.
6. **Pre-stub intake & sect admission (S4, decided 2026-11-15; reconciled 2026-11-29 with `npc-builds.md:54`).** The tick alone creates people. Counting living non-beast non-player cultivators `C` after S2/S3 deaths, S4 computes `spawn` against `max(world_cultivators, world_cultivators_min)` (Formulas C; headcount cannot drift, `canh-gioi.md` rule 12). To satisfy `npc-builds.md:54`'s **single-pass pre-stub admission** rule (so `NpcTraits.roll`, `scripture_pavilion`, sect lineage, 6-skill mastery, and talisman pouches all initialize cleanly in one `create_person` call with zero post-hoc overwrite): (a) roll `spawn` candidate `(birthplace, linh_can, thien_phu)` stubs — with `birth_share` (`0.3`, user decision 2026-11-21) born to a living ordinary cultivator aged ≥ `16 + parent_age_gap` with fewer than `children_max` children (taking surname, `parent_id`, birthplace, and parent's sect if passing its outer test); (b) run `SectAdmission.fill_claims()` (Formulas D against S3's F17 demands `d_s`, setting rank by realm per Sects rule 19) + `SectEconomy.pick_master()` over the stubs, placing any unclaimed stubs as **loose** cultivators; and (c) invoke `BuildGenerator.create_person(rng, opts)` **once** per stub with final `sect_id`, `sect_rank`, `location_id`, and `master_id` already populated. The fixed `intake_sect_share` (0.9) and `intake_rank_shares` retire. *(Changed; needs edits to `canh-gioi.md` rule 12 and the progression config, see Open Questions 1.)*
7. **One rare duel (S5, aligned with `ADR-0014` Decision 2b, `power-rankings.md` Rule 11 / Formulas F, & `npc-builds.md` F7).** With chance `event_chance_per_season` the tick picks two living non-player, non-beast cultivators by a shuffle on the session stream and resolves their duel in O(1) via `RatingService.world_fight()` (1 session draw; injury scaled by `health_elo · log10(max(v, v_c))` without running a full fight), or by `CombatPower.duel` when ratings are off. The result logs a `tick_duel` news line, grants `"humbled"` if the winner is lower-rated than the loser (`npc-builds.md` F7), enqueues a close-fight rival tie when within threshold (`#46`), and — when `duel_kill_p > 0.0` (live defaults `duel_kill_p = 0.05`, `duel_kill_p_max = 0.25`, never targeting the player) — rolls lethal death with probability `kp = min(duel_kill_p · ratio_eff, duel_kill_p_max)` (`ratio_eff = pow(10.0, clamp(ΔR / elo_kill_scale, -2.0, 2.0))` under ratings; `winner.power / max(loser.power, 1.0)` when ratings are off), calling `npc_death(loser, year, season, "Tử trận", "duel", winner.id, "tick_duel_kill", ...)` where the killer takes the purse and unbound items as a known kill (`#46` rule 13). *(Built; rating-backed `humbled` & `ratio_eff` in `#24` Phase B1.)*
8. **Items decay in Spring.** On season 0 of each year, lost items left untouched long enough decay (Item Database rule 14) before the people step, with a `tick_item_decay` news line each. *(Built.)*
9. **Death and estate (decided 2026-11-15; amended 2026-11-29 for `#19`/`#20`).** When the tick kills a person (`WorldTicker.npc_death()` at `world_ticker.gd:181` / `old_age_death()`), in this strict order: (a) mark `alive` false, record `death_cause` and `death_year`, log `tick_death`; (a2) **Market Auction & Claim Box hook (`market.md` Rule 10 Ch. 2C & OQ #3j):** call **`MarketAuctions.on_person_death(db, person_id, null)`** strictly **BEFORE** `estate_at_death` / `WorldMoney.settle_death` (`world_ticker.gd:185`; player death calls it with live `player` before `_settle_player_purse` at `game_session.gd:3152`), cancelling all pending consigned lots owned by `person_id` across **both `"announced"` and `"open"` auctions**, restoring `reserved_listing_fee` and consigned items via `db.set_owner(item, person_id)`, and sweeping all Place Claim Box **`"claim:*:<person_id>"`** items into the dead person's estate (or Lost at `<place_id>` if heirless) before `items_on_death` runs; (a3) **Spirit Beast release & dead-beast erasure (`spirit-beasts.md` Rule 6):** release every living beast with `owner_id == dead_npc.id` to the wilds (`owner_id = ""`, `is_natal = false`), AND when the dying record `p` is itself an NPC-owned beast (`p.get("is_beast", false)` and `str(p.get("owner_id", "")) != ""`), erase `p.id` from its owner's `beasts` array and clear `owner_id = ""`, `is_natal = false` (zero stale dead beast IDs); (b) items pass to the heir named by `Inheritance.heir_of`, or become Lost where the person died (Item Database rule 14); (c) the **purse** (`linh_thach`) follows the items: to the heir if there is one; else to the treasury of the person's sect if they were a member; else it is counted in `W_dead` for the region (Regional Economy F, burned from the economy); (d) if the person led a sect, the tick calls Sects' succession (rule 15) immediately, so no sect has a dead leader at any later step. Stones are conserved: purse before = heir + treasury + `W_dead`. *(Built for a, b, d; **To build** for a2, a3, c.)*
10. **Succession belongs to Sects.** The tick never picks a successor. It calls Sects' succession and logs `tick_succession` with the result. The built `_succeed_leader` moves behind that call. A succession never picks the player (Sects, as built).
11. **Deterministic streams.** The tick draws from the session stream passed in (ADR-0002 rule 1), in World DB table order, one fixed draw pattern per person (rules 4, 7). A callee that makes a variable number of draws of its own takes **one** draw from the session stream as its seed and draws from its own generator (ADR-0002 rule 3); one with order-free values uses a keyed stream (rule 4). The same seed and the same actions give the same world.
12. **News, filtered like the Event Engine's, & mid-save locale switching (`localization.md` Rules 7 & 10).** Every event the tick logs goes to the World DB event log, its fallback `text` filled from `world_generation.json` `history.texts` by event type, naming people and places. Text stands alone with no LLM (llm-parked). On every `db.log_event()` call (`tick_breakthrough`, `tick_duel`, `tick_death`, `tick_succession`, `tick_item_decay`, etc.), **`WorldTicker` populates `text_key = "history." + type` and typed `text_params`** (entity/place/sect/item IDs and scalars) alongside fallback `text`, so News logs and `DialogueVoice`'s `{history}` token re-render cleanly in the active locale across mid-save locale switches (`vi <-> en <-> zh_CN`, `localization.md` Rules 7 & 10). An event is marked `news: true`, and so reaches the player as *tin đồn*, only when (Event Engine rule 20's test):
    - it names a person the player **knows** (Event Engine rule 19: met, holds a flag on, or with an attitude other than 0), or
    - it is **newsworthy** by the tick's list (data, `tick.news_rules`): a breakthrough into Nascent Soul (Nguyên Anh) or higher; the death of a Core Formation (Kết Đan) or higher person, a sect leader or a living fixed-cast member; a great sect's succession; a duel in which either side is on the published top list (Power Rankings).

    Everything else stays in the log only. Each season the session shows the latest `news_lines_per_season` (3, as built) news lines. *(Changed: today every tick event is news, so three strangers a season crowd out what matters.)*
13. **The chronicle is read-only.** The tick appends to the event log; it never edits the authored chronicle (World Generation rule 1).
14. **No LLM in the tick.** Every step is rules and data. An LLM may narrate the news later; it cannot change a result.
15. **The fixed cast: authored fate, rolled timing (decided 2026-11-15).** A living fixed-cast member (World Generation rule 5) may carry an authored `fates` list, one entry per realm gate: *will* or *won't* break through. At the bình cảnh the tick stores that value as `bt_fate` instead of rolling (rule 4); the season it happens is still rolled by Formulas B, and stage climbs use Formulas A and H like anyone else. A gate with no authored entry is rolled. Cast members are not protected: they age, can die of old age before an authored breakthrough, and can die by events or war. So each game keeps the arcs (who can rise, who is stuck) and varies the timing. *(To build; World Generation owns the authored `fates` field.)*
16. **Wild beasts refill (S4b).** After S4 pre-stub intake, each region's ownerless beasts are topped up to the region's target by Formulas I, each new beast at a realm drawn from the region's danger. Event-spawned beasts count toward the target. Beasts never join the cultivator pool. *(To build; the targets are set with Spirit Beasts #19, provisional.)*
17. **Seclusion digest.** When one player command passes more than one season (closed-door cultivation, long travel, a rest of years), the session shows, at the end, a **digest** of the news those seasons made instead of the last 3 lines: first the totals (deaths, breakthroughs, successions, wars and changes of hands among the known and the newsworthy), then lines grouped by person the player knows, newest first, capped at `digest_lines_max` (12) with "and *n* more in the log". The digest reads the log; it adds no events. *(To build.)*
18. **Bulk runs.** A bulk command runs its ticks back to back with a progress line once a simulated year. Each tick keeps the per-season budget (Formulas G), so a century of seclusion (400 ticks) takes up to about one minute (Open Questions 7).
19. **Yearly upkeep of the log (S11, in Spring).** Once a year, after S10, the tick compacts the dead and prunes old news so the save does not grow without bound (Formulas J):
    - A person dead for more than `retain_full_years` (10) is reduced to a **stub**: id, name, sex, realm and stage, sect, birth and death year, death cause, killer, heir, place of death. The build, sheet, traits, rating and memories are dropped.
    - A log event older than `news_keep_years` (50) that was never `news: true` is deleted.
    - **Never compacted or pruned:** the fixed cast, anyone the player knows or knew, all prior player life IDs (`Codex` Lives / `last_death`) and `session.past_ties` person IDs, anyone named by the chronicle, an open quest or story, or a held flag, and every chronicle, `news: true`, or player-referencing (`event.people.has(player_id)`) event.
    *(To build.)*
20. **NPC Relationships (S8b).** After NPC events and before traits, the tick calls NPC Relationships (#46), which applies the season's queued tie changes in its own seven sub-steps (deaths and inheritance, ends, lost-notability evictions, strength changes, new parts with eviction, hardening, then the hook pass that adds and removes the `tie` cultivation rows; `npc-relationships.md` rule 9) and touches only the people named in them; fading is computed when read, so nothing scans ties (`npc-relationships.md` rules 4, 9). Revenge and help among NPCs are this tick's choices, weighted by ties, inside the violent-death budget (Open Questions 4; NPC Relationships rule 14a); revenge may also target the player (#46 rule 15b). A kill by this tick or a Power Rankings world fight is known (it passes feuds) unless an event flags it `secret` (#46 rule 13), and S11's pruning of old events must not strip the cause payloads tie records carry (#46 rule 1b).
21. **Market Periodic Auctions (*Đấu Giá Hội*, Market `#20` Rule 10 Ch. 2C & F8, added 2026-11-29).**
    - **Never auto-resolve player-attended or `"open"` auctions inside `WorldTicker.tick()`:** live `world_ticker.gd:44` creates `MoneyLedger.new(_db)` with `player = null` (which silently skips `player.linh_thach += int(n)` at `money_ledger.gd:46, 297–301` and would race ahead of a player's 0-season `"Attend Auction"` click). Instead, entering `S_abs == fire_season` (`T`) transitions scheduled auctions to **`status = "open"`** (in headless non-player world ticks, `WorldTicker` resolves only NPC/House auctions where `consignor_id != player_id`), and at the end of season `T`, **`GameSession._pass_season`** (`game_session.gd:702–725`) auto-resolves every still-`"open"` `fire_season == T` auction via NPC-only clearing using **`MoneyLedger.new(db, player)` (`player != null`)** strictly **BEFORE `season += 1` and `ticker.tick()`** (crediting absent-player sold proceeds to live `player.linh_thach` and moving unsold or cargo-full items into `"claim:<place_id>:<player_id>"`).
    - **`T−4..T−1` Great-Seat saving pause:** during the 4 seasons preceding a Great-Seat Auction (`T−4..T−1`), living `realm >= 2` NPCs residing in any of the 7 Great Seats' regions pause Regional Economy Formula J `s_spend` stone burning so elder/core buyers retain auction liquidity.
    - **`T−2` `SeasonBatch` `"m"` mirror wave (S10):** because `_roll_ratings()` applies `_rating_prev` one season late on `T−1 → T`, House, NPC, and already-consigned Stage-2A combat-artifact auction lots piggyback their mirror-duel **`"m"` opcode wave** into `T−2`'s `SeasonBatch` (populating both clone `A` `npc_id` and clone `B` `"%s|m|%s"` with `Diagrams.panel_payload()` into `batch.builds` and `batch.profiles`, executing `_run_mirrors` strictly outside `budget`/`panel_budget` after `_run_pairs` and before `pool.end()`, and persisting `"mirrors"` in `results_to_dict()`/`from_results()` to populate `auction.eval_cache` on `T−1 → T`). *(To build, Phase C2.)*

### The season order (Single Authoritative S1–S11 Sequence, Ratified 2026-11-29)

This table is the **single authoritative tick sequence** reconciling `world_ticker.gd` (whose legacy prototype order ran Economy/Sects/Map before People and `TieTick` before NPC Events; refactored to this sequence per `time-and-turn.md` `AC-TT-37`), `npc-builds.md:54` (single-pass pre-stub intake requiring Sects F17 demand before `BuildGenerator.create_person()`), and `spirit-beasts.md` Rule 6 (`BeastKeeper.npc_season()` running in S6 after S2 `old_age_death`, cleanly skipping dead NPCs whose beasts were already released by `npc_death()`):

| Step | What runs | Owner of the inside | Reads | Writes | State |
|---|---|---|---|---|---|
| S0 | The player's own season; end-of-`T` auto-resolve of still-`"open"` `#20` auctions (`MoneyLedger.new(db, player)`) strictly BEFORE `season += 1` / `ticker.tick()`; year rollover and `_yearly` (`GameSession` Step 13b owns player beasts after `ticker.tick()`) | Session (+ Market `#20`, Spirit Beasts `#19`) | — | player, clock, `"auctions"` | Built (auctions/Step 13b: To build) |
| S1 | Open season clock & ledger (`Ties.set_now`, `MoneyLedger.open_season`); finish the previous season's rating batch and apply it (including `T−1 → T` `#20` `"mirrors"` into `auction.eval_cache`) | This GDD + Power Rankings (rule 13) + Market `#20` | batch results | ledger, ratings, `eval_cache` | Built (`"mirrors"`: To build) |
| S2 | **People step**: Spring `ItemRarity.decay_lost` and `TalentPlace.recompute` (Formulas H) first; hoist `player_id` above `:64` and skip player-owned beasts before `:67` aging; ageing (`beast_lifespan` for wild/NPC beasts), `NpcTraits.fade`, old-age death (`MarketAuctions.on_person_death` before `estate_at_death`/`WorldMoney.settle_death`, `npc_death()` beast release & dead-beast erasure, estate, immediate sect succession call), `NpcTraits.update_waning`, vitality recovery, stage advance (by talent & place), breakthrough (authored or rolled fate) | This GDD (+ `#19`, `#20`, `#42`) | people, realms, places, `"auctions"` | people, items, events, `"auctions"` | Built (recovery, authored fate, estate purse, `#19`/`#20` hooks: To build) |
| S3 | **Sects season tick (pre-intake demand)**: great sects, then vassals — wars, treasuries, embargoes, and computing F17 intake demand `d_s` (`0` for Strained/Collapsing sects) against post-S2 rosters and newly resolved successions | Sects & Missions (#26) | people, sects, treasuries | sects, treasuries, F17 demands `d_s` | Changed / To build |
| S4 | **Pre-stub intake & sect admission (`npc-builds.md:54`)**: compute `spawn` to target; roll candidate `(birthplace, linh_can, thien_phu)` stubs (including `birth_share` family births); run `SectAdmission.fill_claims()` (Formulas D against S3 F17 demands) + `SectEconomy.pick_master()` over stubs and place unclaimed stubs loose; invoke `BuildGenerator.create_person(rng, opts)` **once** per stub with final `sect_id`, `sect_rank`, `location_id`, and `master_id` | This GDD + Sects (#26) + NPC Builds (#24) | cultivator count, F17 demands `d_s`, `scripture_pavilion` halls | new people, sect rosters, ranks | Changed / To build |
| S4b | **Wild beast refill** per region (Formulas I) | This GDD + Spirit Beasts (#19) | beasts per region, danger | new wild beasts | To build |
| S5 | **Duel** (rare): pick two living non-player, non-beast people; Power Rankings world-fight roll; enqueue close-fight rival ties | This GDD + Power Rankings (#44) | living people, ratings | events, queued ties | Built |
| S6 | **Travel & Map, Cave Abode, NPC Beast Upkeep, & Provinces**: `MapProduction.season`, `MapChange.season`, reserves, secret-realm cycles, fading works, ownership, contract records, regional head counts; then `CaveAbode.npc_season()` (`#47` rules 8, 12); followed immediately by conserved **`BeastKeeper.npc_season()`** (`if money != null:`, `MoneyLedger.burn_many(..., "craft_fuel")` strictly above `reserve_by_realm`, `#19` Rule 6 — running **after S2 `old_age_death`**, skipping dead NPCs cleanly); then `Provinces.season` (`#48` rule 13: buildings + sparse Great Projects `#49` step over `db.table("great_projects")` `≤ 2.0 ms`, yearly population, production, access, per-province contract); within `T_map`, ≤ 5 ms | Travel & Map; Cave Abode; Spirit Beasts `#19`; Provinces `#48`; Great Projects `#49` | sect holdings, living NPC purses | places, regions, homes, NPC beast upkeep, provinces, great projects | To build / Reorder |
| S7 | **Regional Economy & Market tick** (with Trade Goods & Market `#20`): `WorldEconomy.season` + `WorldMoney.season` (`_baskets`, unified `_workshop_fuel` `burn_craft`, `_mines`, `W_dead`), flows, prices, stock, market restock; `T−4..T−1` `s_spend` saving pause for `realm >= 2` NPCs in the 7 Great Seats' regions; entering `S_abs == fire_season` transitions scheduled auctions to `status = "open"` (never auto-resolving player-attended/open auctions in `WorldTicker.tick()`) | Regional Economy & Trade; Market `#20` | contract, `W_dead`, sects, `"auctions"` | prices, sect income, `"auctions"` | To build / Reorder |
| S8 | **NPC events, scripted milestones, & autonomous cast life**: `InteractionService.tick_world_season`, `event_engine.run_npc_season` (fixed cast, people the player knows, a keyed sample), `ScriptedWorldEvents.tick_season` (`world_scripted_events.json`), and `CastLifeEngine.tick_season` (`cast_life_events.json`) strictly before `S8b_ties`; invoke `BuildGenerator.sync_natal_pause(db, gd, tree_ref, spid, abs_season)` strictly on affected CF+ NPCs whose `artifact_slots` modifier changes (`npc-builds.md:135–138`, `artifact-refining.md:94`) | Event Engine (#23) + NPC Interaction (#30) + Living World Tick (`ScriptedWorldEvents`, `CastLifeEngine`) + NPC Builds (#24) | everything above | people, events, `world:w_scripted_events`, `world:w_cast_life`, `sect_relations`, `market_shock`, places, ties, traits, affected Natal pause state | Built (2026-12-05) |
| S8b | **NPC Relationships (`TieTick`)**: apply queued ties from S2–S8 (deaths/inheritance, duels, wars, NPC events) in seven sub-steps; then the hook pass (`tie` rows, invoking `BuildGenerator.sync_natal_pause(db, pid, now_season)` on `_hook_dirty` CF+ NPCs whose `artifact_slots` changes; `npc-builds.md:135–138`, `artifact-refining.md:94`) | NPC Relationships (#46) + NPC Builds (#24) | events, deaths, breakthroughs, travel, people | ties, `tie` modifier rows, affected Natal pause state | Approved (2026-11-21), reorder after S8 |
| S9 | **NPC Traits season steps**: event-driven grants, expiries, modifier rows; invoke `BuildGenerator.sync_natal_pause(db, pid, now_season)` strictly on affected CF+ NPCs whose `artifact_slots` changes (`npc-builds.md:135–138`, `artifact-refining.md:94`) | NPC Traits (#42) + NPC Builds (#24) | events' grants | traits, sheets, affected Natal pause state | To build |
| S10 | **Start the next rating batch** (piggybacking `T−2` `#20` auction `"m"` mirror wave outside `budget`/`panel_budget`); check the player's lifespan; hand news (or the digest, rule 17) to the session | Power Rankings; Market `#20`; Session | — | batch plan | Built (digest, `"m"` wave: To build) |
| S11 | **Yearly upkeep** (Spring only): compact dead strangers (`> retain_full_years`), prune old non-news events (`> news_keep_years`), preserving all Rule 19 exemptions | This GDD | log, people | stubs | To build |

Quests' world effects (offerer estates, NPC wealth and rank changes) are written by their own systems at S8 or by the player's action, not by a separate tick step.

### S8 Living-World Subsystems: `ScriptedWorldEvents` & `CastLifeEngine` (2026-12-05 — Acts I–VI Living World Backfill)

Added in Acts I–VI and wired in `src/gameplay/world/world_ticker.gd` strictly inside `S8_interact_events` after `event_engine.run_npc_season` and strictly **before** `S8b_ties` (`TieTick.run`) so any emergent ties or pinned hooks (`dao_lu`, `ket_nghia`, `su_do`) resolve cleanly in the same season's S8b pass. Both subsystems consume **zero `session.rng` draws** (all variability derives from `RngUtils.stable_hash` / `RngUtils.keyed_index` / `RngUtils.keyed_rng`), preserving save/load and native-vs-GDScript tick parity.

#### S8.1 `ScriptedWorldEvents` (`src/gameplay/world/scripted_world_events.gd`)

Drives authored living-world milestone events from `assets/data/world_scripted_events.json` (`DATA_FILE = "world_scripted_events"`): **`168` events / `504` branches** spanning Years **`1204–1346`** — `108` Acts I–II events / `324` branches (`48` Act I character/world milestones `1204–1268`, `36` Act II existing young standout Core Formation & Nascent Soul arcs `1212–1285`, `24` Act II middle-sect & continental crises `1208–1345`) plus **`60` Act V events / `180` branches** (`24` geopolitical events `swe_geo_*` `1208–1338`, `20` macro world-era events `swe_era_*` `1209–1340`, and `16` continental phenomena events `swe_phen_*` `1219–1346`).

- **Branching & Living-Cast Guards:** Each due unfired event (`year > ev.year` or `year == ev.year and season >= ev.season`) first verifies every `cast_key` in `requires_alive` is present and alive (`OUTCOME_SKIPPED_DEAD = "skipped_dead"` otherwise), then selects the first branch whose `requires_flags` and `forbidden_flags` match the canonical `EventStore` `"world"` scope (`has_world_flag` / `set_world_flag` / `clear_world_flag`; `OUTCOME_SKIPPED_NO_BRANCH = "skipped_no_branch"` if none match).
- **Upgrade-Only Cast Mutations:** Person-scoped mutations are strictly defensive and never regress an NPC who advanced naturally:
  - `awaken_dao` (applied before `builds.on_breakthrough` so an authored canonical Dao Way takes precedence; logs `DaoWay.log_npc_way_fact`),
  - `realm` / `stage` (upgrade-only promotion via `Ladder.stage_first_level`, syncing `lifespan`, `max_tu_vi`, clearing `bt_fate` on realm promotion, and invoking `builds.on_breakthrough` / `builds.on_stage_up` / `BuildGenerator.erase_db_power_cache` plus `db.mark_hook_dirty` and `db.mark_s2_dirty`),
  - `rank` (applied only while `sect_id != ""`),
  - `home` (relocates `location_id` and `home_id`),
  - `add_tech` (adds missing manual or upgrades `layer` upward only),
  - `grant_traits` / `set_coping` (via `NpcTraits.grant` / `NpcTraits.grant_v2`),
  - `grant_gear` (flavor/named artifact bounded by `MAX_NPC_ITEMS = 64`, deterministic `swe_gear:...` seed, zero money minting),
  - `ties_add` (`Ties.write_debt`, `Ties.add_pinned`, or `Ties.write_soft` between living cast pairs),
  - `set_world_flags` / `clear_world_flags` (persisted in `EventStore` `"world"` scope).
- **Act III Systemic World-Ripple Mutations (`43` events / `116` branches = `43` unintervened baseline `default` + `73` player-agency branches; `22` `place_scar` branches):**
  1. `sect_relations` (`_apply_sect_relations`): bidirectional diplomatic attitude shift `clampf(att + delta, -100.0, 100.0)` across resolved sect pairs.
  2. `market_shock` (`_apply_market_shocks`): clamped commodity price shift `delta ∈ [-0.6, 1.0]` clamped to `[p_min, p_max]` across matching `classes` and `crafted` goods in `WorldEconomy` markets, appending expiring `event_shocks` (`duration_seasons ∈ [1, 24]`). Performs **zero `MoneyLedger` transfers or mints**, maintaining strict Formula H `|gap| == 0`.
  3. `reveal_places` (`_apply_reveal_places`): unhides `hidden: true` places and invalidates `MapProduction.invalidate_settle_grid(db)` and `WorldSimBackend.invalidate_geo_cache(db)`.
  4. `place_scar` (`_apply_place_scars`): delegates to `MapChange.scar(db, place_id, d_density, push, year, season, cause, gd)` to shift local qi density and elemental shares.
- **Act V Geopolitical Mutations (`6` primitives — zero `session.rng` draws, strict Formula H `|gap| == 0`):**
  1. `sect_diplomacy` (`_apply_sect_diplomacy`): calls `SectPolitics.set_diplomatic_state(db, sid_a, sid_b, relation, attitude_delta, grudge_delta, truce_seasons)` on resolved active sect pairs (`sects.md` Act V Addendum).
  2. `sect_war_start` (`_apply_sect_war_start`): opens a scripted war via `SectPolitics.open_scripted_war(db, attacker_sid, defender_sid, goal, year, season)`, defaulting `goal_kind` to safe `"border_clash"` (optional `goal_name`, `threshold`).
  3. `sect_war_end` (`_apply_sect_war_end`): closes any active war between resolved sects via `SectPolitics.close_scripted_war(db, sid_a, sid_b, relation, truce_seasons)` (defaults `"truce"`, `16` seasons).
  4. `trade_partnership` (`_apply_trade_partnerships`): raises mutual diplomacy via `SectPolitics.set_diplomatic_state` (`attitude_delta` default `18.0`, optional `set_pact = true` → `"pact"`) and applies symmetric clamped market price shifts (`delta ∈ [-0.35, 0.35]` default `-0.12`, `duration_seasons ∈ [1, 12]` default `6`, `good_kind` / `class_id` default `"herb"`) to both sects' markets via `_apply_single_market_shock` with zero money minting.
  5. `royal_marriage` (`_apply_royal_marriages`): resolves `spouse_a`/`spouse_b` and `sect_a`/`sect_b` (inferring sects from spouses when omitted); if both spouses are alive and neither holds a living `dao_lu`, enforces the **`CastLifeEngine.is_player_courting` guardrail** (`respect_player_guardrail` default `true`) before pinning `"dao_lu"` via `Ties.add_pinned`. Independently closes any active war between the sects (`end_war` default `true`) and applies `SectPolitics.set_diplomatic_state` (`set_pact` default `true`, `attitude_delta` default `25.0`, `grudge_delta = -25.0`, `truce_seasons` default `16`).
  6. `vassal_loyalty` (`_apply_vassal_loyalty`): shifts an active vassal sect's `loyalty` by `delta` clamped to `[0.0, 100.0]` and refreshes `loyalty_state` via `SectPolitics.loyalty_state(gd, loy)`.
  - **Telemetry:** When any geopolitical counter is non-zero, chronicle/news events attach `data["geopolitics"] = {diplomacy, wars_started, wars_ended, trade_partnerships, royal_marriages, vassal_loyalty}`.
- **Act V Macro World-Era Mutations (`3` primitives — zero `session.rng` draws, strict Formula H `|gap| == 0`):**
  1. `region_qi_shift` (`_apply_region_qi_shifts`): resolves target region (`region_id` / `region` via `_region_match_set`), deterministically ranks region places by descending `density`, descending `_place_major_tier` (`great_seat`/`sect_hq` > `minor_seat` > `city` > `town`/named > other), and ascending `place_id`, then invokes `MapChange.scar(db, target_pid, d_density, push, year, season, cause, gd)` across up to `max_places ∈ [1, 12]` (default `5`) places with `d_density ∈ [-0.15, 0.20]`.
  2. `great_project_start` (`_apply_great_project_starts`): calls `GreatProjectsSim.open_scripted_project(gd, db, sid, pid, gp_kind, year, season)` (`great-projects.md` Act V Addendum) to open a `pool_lt = 0` funding work order with zero minted spirit stones and full occupancy/province-concurrency/max-stage guards.
  3. `technique_dissemination` (`_apply_technique_dissemination`): validates `tech_id` / `tech` via `gd.tech_template`, optionally grants it at `layer` (default `2`) to a living `inventor` (upgrade-only via `_apply_add_tech`), and deterministically selects up to `recipients ∈ [0, 8]` (default `4`) highest-realm living non-player, non-beast members of the target `sect` (sorted by descending `realm_index`, ascending `pid`) who lack the technique, granting it at `maxi(1, layer - 1)` and marking `mark_s2_dirty` + erasing `BuildGenerator` power cache.
  - **Telemetry:** When any macro world-era counter is non-zero, chronicle/news events attach `data["world_eras"] = {qi_shifted_places, projects_started, tech_disseminations, tech_recipients}`.
- **Chronicle & Persistence:** Logs bilingual `chronicle`/`news` records (`scripted: true`, `newsworthy: true`, `headline_vi`/`headline_en`, `text_vi`/`text_en`, plus `data["ripples"]`, `data["geopolitics"]`, and `data["world_eras"]` telemetry when non-zero) and persists outcomes in `WorldDB` `"world"` singleton `WORLD_STATE_ID = "w_scripted_events"` (`{id: "w_scripted_events", fired: {<event_id>: <branch_id> | "skipped_dead" | "skipped_no_branch"}}`).

#### S8.2 `CastLifeEngine` (`src/gameplay/world/cast_life_engine.gd`)

Drives autonomous living-cast dynamics from `assets/data/cast_life_events.json` (`DATA_FILE = "cast_life_events"`) over a curated `featured_cast` roster (`66` starting stars plus dynamically appended `arrived_featured`), wired strictly before `S8b_ties` (`TieTick.run`). Reads `people` through zero-flush `db.table_view("people")` (never invoking `get_record("people", ...)` during roster indexing) so native S2 deferred-age parity stays undisturbed.

- **Seasonal Caps & Budget:** `max_scenarios_per_season = 2` (`DEFAULT_MAX_SCENARIOS_PER_SEASON = 2`), `max_courtships_per_season = 1` (`DEFAULT_MAX_COURTSHIPS_PER_SEASON = 1`), keeping combined S8 `ScriptedWorldEvents` + `CastLifeEngine` overhead **`< 0.5 ms/season`**.
- **Subsystem 1 — `timed_arrivals` (`16` new-generation casts: `12` female + `4` male across Years `1214–1295`):**
  - Triggers when `year >= year_min` (and `year <= year_max` when set), `season` matches (if set), and `EventStore` `"world"` `requires_flags`/`forbidden_flags` hold; includes an `or_pool_refill_below` safety net (thresholds `16 / 14 / 12`) that accelerates arrival from `max(1208, year_min - 6)` onward whenever unattached living female featured cast count drops below threshold.
  - Spawns via canonical `BuildGenerator.create_person` (keyed seed `cast_arrival:<seed>:<cast_key>`), `builds.refresh_power`, `RatingService.ensure`, `db.mark_s2_dirty`, and `db.mark_hook_dirty`, stamping `authored_arrival: true` and strictly **`linh_thach = 0.0`, `money = 0.0`** (zero unbacked money creation; Formula H `|gap| == 0`). Applies authored `ties_add` and `set_world_flags`, appends `cast_key` to `arrived_featured`, and logs a `cast_arrival` chronicle/news event (`scripted: true`, `cast_life: true`, `arrival: true`).
- **Subsystem 2 — `courtship_arcs` (`12` 3-stage NPC-to-NPC arcs / `36` stages total, expanded `8 → 12` in Act VI):**
  - Advances `Stage 1 (Spark) → Stage 2 (Trial) → Stage 3 (Vow / Parting)` across `court_01_dusk_and_storm` .. `court_12_lunar_mirror_and_dipper_ink` (including `3` next-gen timed-arrival courtships `court_09_pine_gale_and_frost_moth`, `court_10_still_tide_and_cauldron`, `court_11_woven_ember_and_starlight` plus cross-sect arc `court_12_lunar_mirror_and_dipper_ink`) with `min_seasons_since_prev = 12` seasons (`3` yr between consecutive stages, `>= 6` yr minimum span across a full 3-stage arc), optional `min_friend` / world-flag gates, and live `SectPolitics` war-state branching (`active_sect_wars(db)` reading `SectPolitics.WARS`, `sects[].wars`, and `sects[].relation == "war"`).
  - Grants pinned `dao_lu` (`grant_dao_lu` → `Ties.add_pinned(..., "dao_lu", ...)`) only if both actors are alive and neither already holds a living `dao_lu`.
  - **Hard Player-Agency Guardrail (`is_player_courting`):** blocks **all** courtship stages (`1, 2, 3`) whenever either actor has a `dao_lu` pin with `player_id`, `attitude >= PLAYER_COURT_ATTITUDE_THRESHOLD` (`35`), or any arc `protected_romance_flags` or automatic claim flags (`ov_her_<ck>_bonded`, `story_seed2_<ck>_dao_lu`, `cl_player_claimed_<ck>`) in `"world"` or `player_id` scope.
- **Subsystem 3 — `scenarios` (`60` condition-triggered autonomous cast-life events, expanded `36 → 60` in Act VI):**
  - Categories across all `60` templates: `16` expeditions (`expedition`), `13` sect-war campaigns (`war`), `18` Dao debates / cultivation & market solidarity scenes (`cultivation`), and `13` organic bond milestones (`bond`).
  - Combines the `36` Acts I–IV baseline templates (`12` `cl_exp_*`, `10` `cl_war_*`, `8` `cl_cul_*`, `6` `cl_bnd_*`) with **`24` Act VI ("The Deep Weave") `cl_dw_01..24` scenarios**: **`12` Act V world-era/phenomena-reactive scenarios (`cl_dw_01..12`)**, **`6` multi-part sequel chains (`cl_dw_13..18`)**, and **`6` cross-generation timed-arrival scenarios (`cl_dw_19..24`)**.
  - Uses deterministic keyed-hash rotation (`cl_sc_rot:...` over scenarios, `cl_rot:...` over featured candidates, `once_per_pair` deduplication) and weighted outcome selection (`cl_out:...`, with `triumph` weight scaled by `avg_realm` and `avg_khi_van`). Applies `ties_add`, `grant_traits`, `grant_gear` (`MAX_NPC_ITEMS = 64`), `sect_relations`, `market_shock` (zero money minting), and `set_world_flags`/`clear_world_flags`, logging bilingual `cast_life` chronicle/news events (`scripted: true`, `cast_life: true`).
- **Persistence:** Persisted in `WorldDB` `"world"` singleton `WORLD_STATE_ID = "w_cast_life"` (`{id, scenario_history, courtships, arrivals, arrived_featured}`).

**S8 Living-World Tuning Knobs (2026-12-05)**

| Knob / Constant | Default | Owner | Effect |
|---|---:|---|---|
| `ScriptedWorldEvents.MAX_NPC_ITEMS` | `64` | `scripted_world_events.gd` | Item ceiling above which optional `grant_gear` skips |
| `CastLifeEngine.MAX_NPC_ITEMS` | `64` | `cast_life_engine.gd` | Item ceiling above which scenario `grant_gear` skips |
| `max_scenarios_per_season` (`DEFAULT_MAX_SCENARIOS_PER_SEASON`) | `2` | `cast_life_events.json` / `cast_life_engine.gd` | Continental cap on autonomous scenarios per season |
| `max_courtships_per_season` (`DEFAULT_MAX_COURTSHIPS_PER_SEASON`) | `1` | `cast_life_events.json` / `cast_life_engine.gd` | Continental cap on courtship stage advances per season |
| `CastLifeEngine.PLAYER_COURT_ATTITUDE_THRESHOLD` | `35` | `cast_life_engine.gd` | Minimum player attitude locking an NPC out of NPC-to-NPC courtship |
| `min_seasons_since_prev` (courtship stages 2 & 3) | `12` | `cast_life_events.json` | Minimum seasons between courtship stages (`>= 6` yr full 3-stage cadence) |
| `or_pool_refill_below` (`timed_arrivals`) | `16 / 14 / 12` | `cast_life_events.json` | Unattached living female featured-cast floor triggering early arrival |

### States and Transitions

The tick has no state of its own across seasons: its inputs are the World DB and the session stream. A single tick moves through these phases.

| Phase | Entered when | Leaves when | Notes |
|---|---|---|---|
| Idle | between seasons | the session passes a season | no work, no budget |
| Running (S1–S10) | the session calls `tick(rng, year, season)` | S10 completes | runs to completion on the main thread; the rating batch alone runs in the background (Power Rankings rule 14) |
| Done | S10 returns the news ids | the session reads them | the world is consistent: no dead leaders, headcount at target, no pending pool |

A person's life state, owned by World DB, changes here only as **Alive → Dead** (old age or lethal S5 world duel, rules 7 & 9). Realm and stage change only upward. Nothing in this tick returns a dead person to life.

### Interactions with Other Systems

| System | Direction | What passes | Owner of the interface |
|---|---|---|---|
| **World DB** | in / out | people, sects, places, events, items; the event log | World DB (storage); this GDD (what it writes) |
| **Realms & Bottlenecks** (canh-gioi.md) | in | lifespan, stage counts, level of a stage, headcount targets, the fate roll's odds | Realms |
| **NPC Build Generation** (#24) | in / out | `create_person` for `_intake` (`scripture_pavilion` ordering), `on_stage_up` / `on_breakthrough`, `refresh_power`, and rating-backed `world_ticker.gd:129, 134` (`design/gdd/npc-builds.md` Rules 6 & 11a) | NPC Builds (Designed, `npc-builds.md`) |
| **Progression Edges** (#11) | in | per-gate NPC breakthrough odds (`npc_step_chance(p, db)` with consistent `db` passing for `meditation_chamber`), authored `p.fates` override (`PE-B05`), lightweight NPC `tho_nguyen` lifespan (`PE-B07`), `fated_breakthrough_per_season`, intake settings (`design/gdd/progression-edges.md` Rule 9e–f) | Progression Edges (Designed, `progression-edges.md`) |
| **Time & Turn** | in | `seasons_per_year` (4), the year and season passed to the tick | Time & Turn |
| **Sects & Missions** (#26) | out / in | out: the pool, succession calls, deaths; in: F17 claims, sect season tick | Sects (the tick's inside); this GDD (the order) |
| **Travel & Map** (#25) | out / in | out: pool placement of loose cultivators, deaths; in: the seasonal map update, head counts per region | Travel & Map |
| **Regional Economy & Trade** (#43) | out / in | out: `W_dead`, the sect tick done; in: its economy tick | Regional Economy |
| **Event Engine** (#23) | out / in | out: the season's world state; in: the NPC event step | Event Engine |
| **NPC Traits** (#42) | out / in | out: events' trait grants; in: the three season steps | NPC Traits |
| **Power Rankings** | out / in | out: batch start and finish; in: world-fight rolls | Power Rankings |
| **Item Database** | out / in | out: deaths, Spring decay call; in: inheritance, Lost items | Item Database |
| **Quests** (#31) | out | the estate (purse) at death, for payouts to offerers' quest rewards | Quests (provisional) |
| **World Generation & History** (#27) | in | the fixed cast and their authored `fates` | World Generation |
| **Spiritual Roots** | in | the root curve factor (Formulas H) | Spiritual Roots |
| **Spirit Beasts & Spirit Insects** (#19) | in / out | in: `beast_lifespan` (`[150, 260, 650, 1400, 3000]`), NPC beast cap `min(4, owner_r + 1)`, wild beast targets per region; out: pre-L67 player-beast skip, conserved `BeastKeeper.npc_season()` (`MoneyLedger.burn_many(..., "craft_fuel")` above `reserve_by_realm`), `npc_death()` beast release & dead-beast erasure, wild beast refill | Spirit Beasts (rules/upkeep); this GDD (tick order & refill) |
| **Market & Spirit Stone Economy** (#20) | in / out | in: `S_abs == fire_season` `"open"` transition, `T−4..T−1` Great-Seat `s_spend` saving pause (`realm >= 2`), `T−2` `SeasonBatch` `"m"` mirror wave; out: `MarketAuctions.on_person_death` before `estate_at_death`/`settle_death` (cancelling `"announced"`/`"open"` lots & sweeping `"claim:*:<person_id>"`), never auto-resolving open player auctions in `WorldTicker.tick()` | Market (auction/death rules); this GDD (tick order & S10 hand-off) |
| **NPC Relationships** (#46) | out / in | out: the S8b step, the season's deaths, rescues and betrayals; in: ties as weights for help and revenge | NPC Relationships |
| **The Way** (#39, `dao.md`) | out / in | out: R2+ realm breakthroughs (`on_breakthrough`), stage triggers (`on_stage_up`), S8 NPC story ticks; in: `DaoWay.npc_roll_way()` (`0.5` chance on R2+ breakthrough while `ways_unlocked` empty), `try_awaken_scripted()` fallback for the 69 `story_dao_awaken_*` Cast Elders, and S11 pruning protection for `"npc_dao_way"`, `"dao_glimpse"`, and `"dao_capstone"` events | The Way (`dao.md`); this GDD (tick hooks & S11 retention) |
| **Save / Load** | out | stubs and a pruned log | Save / Load |

## Formulas

### A. Stage chance

`p_stage_i = min( m_i / max(N_stage[r], 1), 1 )`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| N_stage[r] | int[] (or scalar int/float) | ≥ 1 per realm | data file (`world_generation.json` tick.`npc_cultivation_seasons_per_stage`) | Per-realm seasons the average unboosted NPC takes per stage: `[18, 28, 60, 120, 220]` for R0–R4 (Balance Tuning P1-2, 2026-12-02: calibrated against realm lifespans `120 / 200 / 500 / 1,000 / 2,000` yrs under post-M1 `econ_mult` `1.2–1.6×` census so NPCs take ~11 / 17 / 33 / 59 / 102 yrs to reach peak stage instead of 6.5–8.7 yrs across all realms; backward-compatible with scalar `int`/`float` override which fills all realms uniformly; was scalar 14 on 2026-11-21, originally 12) |
| m_i | float | 0.5 – 2.0 before normalising | Formulas H | The person's talent and place multiplier; 1 for an owned beast |
| p_stage_i | float | (0, 1] | calculated | The person's chance per season of one stage |

**Output Range:** (0, 1]; 1 at `N_stage[r] ≤ m_i`. **Example:** at `m_i = 1`, R0 (`N_stage[0] = 18`) gives `0.0556`/season (mean 18 unboosted seasons, ~11 yrs to peak stage at live `econ_mult`); R3 (`N_stage[3] = 120`) gives `0.00833`/season (mean 120 unboosted seasons, ~59 yrs to peak stage at live `econ_mult`). At `m_i = 1.55` in R0 it is `0.0861` (~11.6 seasons); at `m_i = 0.63` in R0 it is `0.0350` (~28.6 seasons).

### B. Breakthrough

`p_bt = fate_ok · f_season`, where `fate_ok = [ u < p_gate ]` is drawn once per realm at the bình cảnh and stored, and `f_season = npc.fated_breakthrough_per_season`.

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| u | float | [0, 1) | session stream | One draw, stored in `bt_fate` with the realm index |
| p_gate | float | [0, 1] | Progression Edges `npc_step_chance(p, db).total` (`progression-edges.md` Rule 9e–f) | The person's odds for this gate (with consistent `db` passing for `meditation_chamber`; authored `p.fates` override `PE-B05` bypasses the roll) |
| f_season | float | (0, 1] | data file (`progression_edges.json` npc) | Chance each season that a fated person breaks through |
| p_bt | float | 0 or f_season | calculated | Per-season chance |

**Output Range:** 0 (unfated) or `f_season`. A fated person's wait is geometric with mean `1 / f_season` seasons. **Example:** `f_season` 0.08 (`character_edges.json`, as built; canh-gioi.md rule 12) gives a mean of 12.5 seasons, about 3 years; 95 % break through within 36 seasons. An unfated person never advances, so the realm's headcount is bounded by lifespan. For a fixed-cast member with an authored fate, `fate_ok` is the authored value and `u` is not drawn (rule 15).

### C. Intake

`spawn = max( max(world_cultivators, world_cultivators_min) − C, 0 )`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| world_cultivators | int | 5,000 | data file (`world_generation.json` people) | The headcount target |
| world_cultivators_min | int | 5,000 (2026-11-25: floor 5,000, was 3,000; World Generation Open Question 8) | data file | The floor; the target is the larger of the two |
| C | int | 0 – ∞ | calculated | Non-beast living non-player people after this season's deaths |
| spawn | int | ≥ 0 | calculated | New Qi Refining cultivators this season |

**Output Range:** 0 up to the season's deaths, so about 10 a season (42 a year at 5,000, canh-gioi.md). **Example:** target 5,000, C 4,988 after 12 deaths gives spawn 12; the new people are age 16, realm 0, stage 0.

### D. Pool allocation

Each sect *s* has demand `d_s` = F17's intake (Sects F17) for this season, 0 for a Strained or Collapsing sect. With pool size `P = spawn` and total demand `D = Σ d_s`:

`claim_s = d_s` if `D ≤ P`; otherwise `claim_s = floor(P · d_s / D)`, and the remaining `P − Σ floor` go one each to the sects with the largest remainder, ties to the lower sect id. `loose = P − Σ claim_s`.

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| P | int | ≥ 0 | calculated | The season's spawn |
| d_s | int | ≥ 0 | Sects F17 | Sect *s*'s demand |
| D | int | ≥ 0 | calculated | Total demand |
| claim_s | int | 0 – d_s | calculated | New members the sect receives |
| loose | int | ≥ 0 | calculated | New cultivators no sect took |

**Output Range:** `Σ claim_s + loose = P`; no sect gets more than it asked for. **Example:** P 10, three sects with demands 30, 20, 10 (D 60): exact shares 5.00, 3.33, 1.67 give floors 5, 3, 1 (9); the one left over goes to the largest fraction (0.67, the third sect): claims 5, 3, 2, loose 0. Demand far exceeds supply at default settings (29 sects want hundreds), so in practice the supply, not F17, sets sect growth (Open Questions 1).

### E. Lifespan check

`lifespan = (base_life(realm) + B_life) · (1 + lifespan_pct / 100)`, where for positive bonuses (`lifespan_bonus > 0`), `B_life = k_life · ln(1 + lifespan_bonus / k_life)` with `k_life = f_life · base_life(realm)` (`CultivationRules.lifespan_bonus_curved`, matching live `world_ticker.gd:77–78`; penalties `lifespan_bonus < 0` apply uncurved after positive bonuses per `character-stats.md` Rule 14 & Formulas I); death when `age ≥ lifespan`. *(Retired `bonus_ceilings` hard cap replaced 2026-11-10 by canonical diminishing-returns `bonus_curves` in `character_attributes.json` — no hard upper cap.)*

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| base_life | float | years | data file (`cultivation_realms.json`) | The realm's base lifespan (Realms rule 13: 120 / 200 / 500 / 1,000 / 2,000) |
| lifespan_bonus | float | real (may be negative) | World DB person record | Raw lifespan years from pills, techniques, items (positive share bent through `bonus_curves`; penalties apply after) |
| f_life | float | `0.15` | data file (`character_attributes.json` `bonus_curves.lifespan_frac`) | Diminishing-returns curve scale as a share of `base_life` (replaces retired `bonus_ceilings`) |
| lifespan_pct | float | `0` (or `+20` with `tho_nguyen`) | World DB / `progression-edges.md` Rule 9f (`PE-B07`) | Percentage lifespan multiplier (applied after curved `B_life`, e.g. lightweight NPC `tho_nguyen` perk) |
| age | float | ≥ 0 | World DB | Years; `+1/seasons_per_year` each season |

**Output Range:** Unbounded above (slow diminishing returns via `k_life · ln(1 + Σ⁺ / k_life)`, no hard cap); may fall below `base_life` if penalties exceed curved bonuses. **Example:** Qi Refining `base_life = 120`, `f_life = 0.15` (`k_life = 18.0`), `lifespan_bonus = 30`, `lifespan_pct = 0`: `B_life = 18 · ln(1 + 30 / 18) = 17.65` → `lifespan = 137.65` (with `tho_nguyen` `+20%`: `137.65 × 1.20 = 165.18`). A person at age `137.5` dies the season age reaches `137.75`.

**Spirit Beasts override (`spirit-beasts.md` Rule 6):** Player-owned Spirit Beasts are skipped before aging (`world_ticker.gd:64–67`, owned by `GameSession` Step 13b). Wild and NPC-owned Spirit Beasts (`is_beast == true`) ignore cultivator `base_life(realm)` and die of old age when `age >= beast_lifespan[realm_index]`, where `beast_lifespan = [150, 260, 650, 1400, 3000]` years in `creatures_linh_thu.json`.

### F. Estate conservation

`purse_dead = to_heir + to_sect + W_dead`, with exactly one term non-zero.

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| purse_dead | int | ≥ 0 | World DB (`linh_thach`) | The dead person's stones at death |
| to_heir | int | 0 or purse_dead | calculated | Whole purse to `heir_of` |
| to_sect | int | 0 or purse_dead | calculated | Whole purse to the sect treasury (member, no heir) |
| W_dead | int | 0 or purse_dead | calculated | Whole purse to the region's economy (no heir, no sect) |

**Output Range:** 0 to the purse; the sum over the world's stones is unchanged by the tick except through `W_dead`, which Regional Economy accounts as a burn. **Example:** a sectless hermit with 340 stones and no heir adds 340 to `W_dead` for their place's region.

**Codex & Karmic Carryover (`codex-karmic-carryover.md` Rule 4a / Formulas D, `continue_heir_estate`):** Continue-mode dead player `purse_remainder = purse_dead − heir_purse` routes via Formula F (to the dead player's sect treasury if a member, else `W_dead`), preserving Formula H `|gap| == 0`.

### G. Tick budget

`T_tick = T_people + T_intake + T_duel + T_sects + T_map + T_econ + T_events + T_traits + T_ratings_main`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| T_people | ms | to measure | calculated | People step, S2 (the built 60–90 ms is this step alone, canh-gioi.md OQ 21) |
| T_sects | ms | ≤ 8 mean, ≤ 15 p99 | Sects AC-SM | S3 |
| T_map | ms | ≤ 20 mean, ≤ 50 p95 | Travel & Map AC | S6 (excluding the stacked D·M, 10 ms) |
| T_econ | ms | ≤ 8 | Regional Economy AC | S7 |
| T_events | ms | not stated | Event Engine | S8: no budget in event-engine.md (**NOT SOURCEABLE** from the GDDs read) |
| T_traits | ms | ≤ 2 median, ≤ 5 p99 | NPC Traits AC | S9 |
| T_ratings_main | ms | ≤ 10 added | Combat AC-CB-67 | Rating clashes on the main thread |

A bulk run of *n* seasons (rule 18) costs `n · T_tick`; a century (400 seasons) at the provisional mean is 60 s.

**Output Range / budget:** the callee ceilings above sum to about 48 ms; with the built people step at 60–90 ms the first full tick is **about 110–140 ms**, over the 60–90 ms the Sects GDD assumed. **Provisional target (a guess, to measure): mean ≤ 150 ms, p99 ≤ 250 ms at 5,000 cultivators**, with no frame stall beyond 33 ms in the background batch (Power Rankings AC-PR-51). **Example:** 90 + 8 + 20 + 8 + 2 + 10 = 138 ms plus events.

### H. Talent and place multiplier (decided 2026-11-15)

`raw_i = root_i · max(q_i, 0.1)` · `s_i = clamp( (raw_i / mean_raw)^γ, m_lo, m_hi )` · `m_i = s_i / mean(s)`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| root_i | float | > 0 | calculated (`CultivationRules.curve_factor`, the player's root curve) | The person's spiritual root (linh căn) factor; cached on the record when the person is created or the root changes |
| q_i | float | ≥ 0.1 | Travel & Map Formula B (stacked density) | Qi density of the person's place: the stacked density of land, blessed land and layer-2 works (province buildings and the ground's own works), with `settled_density_cap` in settlements; no personal layers or `density_bonus` (user decision 2026-11-24, was the place's land `density`). A sect member uses the sect seat, so a sect's buildings speed its members; computed once per place per season |
| mean_raw | float | > 0 | calculated | Mean of `raw_i` over living non-beast NPCs |
| γ | float | 0 – 1 | data file (`tick.talent_gamma`, 0.5) | Softens talent: 0 makes everyone equal, 1 makes speed proportional to talent |
| m_lo, m_hi | float | 0.5, 2.0 | data file (`tick.talent_min`, `tick.talent_max`) | Clamp on the multiplier before normalising |
| mean(s) | float | > 0 | calculated | Mean of `s_i` over the same people |
| m_i | float | ≈ 0.5 – 2.0 | calculated | The multiplier used in Formulas A |

`mean_raw` and `mean(s)` are recomputed once a year, in Spring, at the start of S2; a person created mid-year uses the current means. Dividing by `mean(s)` keeps the world's average stage speed equal to `1 / N_stage[r]` **by construction**, so Realms' calibration of the average climb holds. The spread can still move realm shares (talented people reach the bình cảnh sooner), so AC-LW-27 re-checks Realms' headcounts. γ, `m_lo` and `m_hi` are guesses.

**Output Range:** `m_i` from about `m_lo / mean(s)` to `m_hi / mean(s)`; the mean of `m_i` is exactly 1. **Example:** a strong root (factor 2.0) at a seat of density 1.5 gives raw 3.0; with mean_raw 1.2, (2.5)^0.5 = 1.58; with mean(s) 1.02, m = 1.55, about 8 seasons a stage. A weak root (0.5) at density 1.0: (0.417)^0.5 = 0.645, m = 0.63, about 19 seasons.

### I. Wild beast refill

`spawn_r = max( B_r − b_r, 0 )` for each region *r*

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| B_r | int | ≥ 0 | data file (per region, set with Spirit Beasts #19; **provisional**) | The region's target of living ownerless beasts |
| b_r | int | ≥ 0 | calculated | Living ownerless beasts in the region after S2 |
| spawn_r | int | ≥ 0 | calculated | New wild beasts this season, each at a realm drawn from the region's danger band (Travel & Map tile danger) |

**Output Range:** 0 to the region's deaths this season. **Example:** B_r 40, b_r 37 after three deaths gives 3 new beasts.

### J. Log size after upkeep

`full_dead ≤ deaths_per_year · retain_full_years` · `stub_bytes_per_year ≈ deaths_per_year · stub_size` · `kept_events ≤ events_per_year · news_keep_years + news_events`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| deaths_per_year | int | about 42 | calculated (canh-gioi.md rule 12) | Cultivator deaths a year at 5,000 |
| retain_full_years | int | 10 | data file (`tick.retain_full_years`) | Years a dead stranger keeps the full record |
| stub_size | bytes | about 200 | measured (guess) | One compacted record in the save |
| news_keep_years | int | 50 | data file (`tick.news_keep_years`) | Years a non-news event is kept |
| events_per_year | int | to measure | calculated | Non-news events the world logs a year |
| news_events | int | grows slowly | calculated | News and chronicle events, never pruned |

**Output Range:** at most about 420 full dead records at any time; stubs grow by about 8 KB a year (about 8 MB over 1,000 years). **Example:** 42 deaths a year · 10 years = 420 full records kept; everyone dead longer than 10 years who is not protected is a stub.

## Edge Cases

- **If the world has fewer than the floor (5,000; 2026-11-25: floor 5,000, was 3,000) cultivators after a season** (mass death, a long bulk run): intake spawns `target − C` in one tick, so the floor holds at once; the spawn can exceed 10 and the extra people are claimed or loose by rule 6.
- **If a leader dies and the sect has no eligible successor**: Sects' succession returns none; the tick logs no `tick_succession`, the sect is leaderless and enters Sects' Strained state at S3 the same season. The tick never invents a leader.
- **If a person dies who is both a sect leader and holds items and a purse**: order is rule 9 a–d; the heir may be the successor; the purse goes to the heir first, never to the sect when an heir exists.
- **If `heir_of` names a dead or non-existent person**: treated as no heir (Item Database rule 14 and Inheritance already skip the dead); the purse goes to the sect or `W_dead`.
- **If two people reach lifespan the same season**: both die in table order; each estate is settled before the next person's, so an heir who dies the same season passes the inheritance on in order.
- **If the duel picks a person who died earlier this tick**: the pair is chosen after the people step from the living, so a dead person is never picked. With fewer than two living candidates the duel is skipped silently (no news).
- **If ratings are off or a person has no rating**: the duel uses `CombatPower.duel`; a missing power defaults to 1.0 (as built).
- **If a fated person's `bt_fate` realm index differs from their current realm**: the stored fate is stale; it is re-rolled once for the new realm (as built).
- **If the player is the only person in a table** (tests): the people step does nothing, the duel is skipped, intake spawns to the target.
- **If a step of a callee is not built yet**: the tick skips that step and **says so by name** in the debug log (`tick_step_skipped: S3 sects`); a skipped step never reads as a step that ran and changed nothing.
- **If the player dies this season** (S10 lifespan check): the tick has already completed; the session ends the life after the tick, so the world is consistent when the life closes.
- **If a bulk command passes *n* seasons and the player dies at season *k* < *n***: the remaining seasons are not run for that life.
- **If a fixed-cast member's authored fate says *will* but they die of old age first**: they die; the authored fate does not extend life. A story that needed them reads `a person alive` as false (Event Engine conditions).
- **If a fixed-cast member has an authored fate for a gate they already passed at world start**: the entry is ignored.
- **If a person's place has no density** (a new place, a stub): q = 1.0. **If every NPC has the same raw value**: every `m_i` is 1. **If the world has no living non-beast NPC**: Formulas H is skipped and `m_i` is 1.
- **If a person moves or changes sect mid-year**: `raw_i` is recomputed when it is read (the place's density), only the means wait for Spring; the mean of `m_i` may drift from 1 until the next Spring, by at most the year's moves.
- **If vitality is already 1**: recovery does nothing. **If an NPC is at the vitality floor**: recovery starts from the floor; injuries never kill in the tick.
- **If a news-filter rule names a person the player came to know this season**: the test is made when the event is logged; earlier events about that person stay log-only.
- **If a bulk command passes seasons with no news**: the digest says so in one line ("the world was quiet"), not an empty block.
- **If the player knows a dead stranger only through a stub** (met them, then 10 years passed): anyone the player knew is never compacted (rule 19), so this cannot happen; a person the player meets later is already a stub only if dead, and a stub is never met.
- **If a stub is the heir, killer or parent in another record**: the id still resolves to the stub's name; nothing that needs the build reads a dead person.
- **If a region has no beast target** (B_r missing): no refill there; the data loader reports the missing region by name.
- **If the session loads a save**: the tick has no saved state of its own. The next tick runs from the loaded World DB and the restored session stream; the pending pool is always empty at a save (the tick is atomic, rule 3).

## Dependencies

| System | Dependency | Nature | Status | Note |
|---|---|---|---|---|
| World DB | people, sects, places, items, event log | Hard | Built | |
| Realms & Bottlenecks | lifespan, stages, fate odds, headcounts | Hard | Designed (approved) | |
| NPC Build Generation (#24) | `create_person` (`_intake` `scripture_pavilion` ordering), `on_stage_up` / `on_breakthrough`, `refresh_power`, rating-backed `world_ticker.gd:129, 134` (`npc-builds.md` Rules 6 & 11a) | Hard | Designed (`npc-builds.md`) | |
| Progression Edges (#11, NPC half) | NPC breakthrough odds (`db` passing for `meditation_chamber`), authored `p.fates` override (`PE-B05`), lightweight NPC `tho_nguyen` lifespan (`PE-B07`), intake config (`progression-edges.md` Rule 9e–f) | Hard | Designed (`progression-edges.md`) | |
| Time & Turn | `seasons_per_year`, clock | Hard | Built | |
| Sects & Missions (#26) | the S3 tick, F17, S4 admission, succession | Hard | Designed (approved) | Slice 1 built; the tick is not |
| Travel & Map (#25) | S6 update, pool placement | Hard | Designed | Not built |
| Regional Economy & Trade (#43) | S7, `W_dead` | Soft | Designed | The tick runs without it |
| Event Engine (#23) | S8 | Soft | Designed | |
| NPC Traits (#42) | S9 | Soft | Designed | |
| Power Rankings | S1, S4, S10 | Soft | Built, approved | Duel falls back to `CombatPower.duel` |
| Item Database | inheritance, decay, Lost items | Hard | Built | |
| Quests (#31) | estate | Soft | Revised, not reviewed | |
| World Generation & History (#27) | the fixed cast's authored `fates` (rule 15) | Soft | Designed | New field for World Gen's cast table |
| Spiritual Roots (linh-can.md) | root curve factor for Formulas H | Hard | Designed | Read only |
| Spirit Beasts & Spirit Insects (#19) | pre-L67 player-beast skip, `beast_lifespan`, conserved `BeastKeeper.npc_season()`, NPC beast cap, `npc_death()` beast release & dead-beast erasure, wild beast targets (Formulas I) | Soft | Approved 2026-11-29 | `spirit-beasts.md` lists this GDD back; region refill targets provisional |
| Market & Spirit Stone Economy (#20) | `S_abs == fire_season` `"open"` transition, `GameSession._pass_season` end-of-`T` auto-resolve, `MarketAuctions.on_person_death`, `T−4..T−1` `s_spend` pause, `T−2` `SeasonBatch` `"m"` wave | Soft | Approved 2026-11-29 | `market.md` lists this GDD back |
| Artifact Refining (#16) | crafting economy & estate item persistence (via S7 / death settlement) | Soft | Approved 2026-11-29 | `artifact-refining.md` |
| Talismans (#18) | S7 `WorldMoney.season()` NPC workshop `burn_craft` & `_end_life()` *Phù Bảo* `sealing_job` cleanup before purse/item settlement | Soft | Approved 2026-11-29 | `talismans.md` |
| NPC Relationships (#46) | S8b | Soft | Designed 2026-11-20 | `npc-relationships.md` lists this GDD back |
| Codex & Karmic Carryover (#12) | rule 9 (the player's estate, unchanged); the closed-door ticks for a rebirth's 4 × `rebirth_years` seasons | Soft | Approved 2026-11-21 | `codex-karmic-carryover.md` lists this GDD back |
| Cave Abode & Home Works (#47) | S6 (abode step) | Soft | Approved 2026-11-21 | `cave-abode.md` lists this GDD back |
| Great Projects (#49) | S6 sparse monument step inside `Provinces.season` (`≤ 2.0 ms` within `T_map`) & `great_project_*` news events (`text_key`/`text_params`) | Soft | Approved (`great-projects.md`) | `great-projects.md` lists this GDD back |
| The Way (#39) | R2+ NPC Way roll (`npc_roll_way()`, `npc_dao_chance = 0.5`) on breakthrough, `try_awaken_scripted()` fallback for 69 `story_dao_awaken_*` Cast Elders, and S11 pruning protection for Way WorldDB events | Soft | Approved (`dao.md`) | `dao.md` Rule 11 & Formulas D3 |
| Save / Load | stubs and pruned events (rule 19) | Hard | Built | The save must load a stub |
| Character Stats | `injury_recovery_frac_per_season` (rule 4) | Hard | Designed | The player's rule, applied to NPCs |

Back-links owed (not written; other files are being edited elsewhere): Sects (F17 note: demand is a claim on the tick's pool; succession called by the tick), Canh-gioi rule 12 (intake share retired; NPC stage chance now scaled by Formulas H, which reopens an approved rule), World Generation (authored `fates` per cast member), Event Engine rule 20 (the tick uses the same news test), Regional Economy (`W_dead` source row: this GDD), Power Rankings ("Still owed" line), Travel & Map (tick row: GDD exists), Quests OQ 9, Event Engine rule 19, NPC Traits Dependencies row, World Generation row (#28).

**Back-links written 2026-11-25** (world-depth rulings, `design/world/depth/DECISIONS-2026-11-25.md`):
- **Sects & Missions** (#26, rule 20c, F21): sects fill their Formulas D claims only with pool members whose roots pass
  their outer test, own-ground births first; a child born to a member (rule 5) joins the parent's sect only if it
  passes that test, else it enters the pool like any newcomer.
- **Spiritual Roots** (#6, rule 2, Formulas A2, D4): a birth's root reads its birthplace **province's** land qi (the
  whole province, wild land included) and the province's strongest variant tile.
- **NPC Traits** (#42, F4b, F5b, F6b): each birth calls the v2 creation roll and talent inheritance with drift; the
  season step runs coping fade (20 seasons, hardening after 3 refreshes) and Waning years (`waning_share` 0.10).

**Back-links written 2026-11-29** (approved `#16`, `#18`, `#19`, `#20` GDDs):
- **Artifact Refining** (#16, `artifact-refining.md`, **Approved 2026-11-29**): status synced in Dependencies & Cross-References.
- **Talismans** (#18, `talismans.md`, **Approved 2026-11-29**): S7 `WorldMoney.season()` NPC workshop ink burns into `burn_craft`; player death invokes the *Phù Bảo* `sealing_job` cleanup hook in `GameSession._end_life()` strictly before `_settle_player_purse` and `items_on_death`.
- **Spirit Beasts & Spirit Insects** (#19, `spirit-beasts.md` Rules 2, 6 & OQ #2, **Approved 2026-11-29**): hoist `player_id` above `world_ticker.gd:64` and skip player-owned beasts before line-67 aging (`GameSession` Step 13b owns player beasts); age wild/NPC beasts against `beast_lifespan = [150, 260, 650, 1400, 3000]`; cap NPC-owned beasts at `min(4, owner.realm_index + 1)`; run conserved `BeastKeeper.npc_season()` in **S6** after `CaveAbode.npc_season()` and **after S2 `old_age_death`** (`if money != null:`, `MoneyLedger.burn_many(..., "craft_fuel")` above `reserve_by_realm`, skipping dead NPCs cleanly); release dead NPCs' beasts and erase dead NPC-owned beasts from their owner's `beasts` array in `WorldTicker.npc_death()`.
- **Market & Spirit Stone Economy** (#20, `market.md` Rule 10 Ch. 2C, F8 & OQ #3j, **Approved 2026-11-29**): never auto-resolve player-attended/open auctions inside `WorldTicker.tick()` (`MoneyLedger.new(_db)` has `player = null`); entering `S_abs == fire_season` sets `status = "open"` and `GameSession._pass_season` auto-resolves still-`"open"` auctions with `MoneyLedger.new(db, player)` strictly before `season += 1` / `ticker.tick()`; hook `MarketAuctions.on_person_death(db, person_id, player)` strictly before `estate_at_death` / `WorldMoney.settle_death` (cancelling across `"announced"` and `"open"` auctions and sweeping `"claim:*:<person_id>"`); pause Formula J `s_spend` during `T−4..T−1` for `realm >= 2` NPCs in the 7 Great Seats' regions; piggyback `T−2` `SeasonBatch` `"m"` mirror wave onto S10.

**Back-links written 2026-12-03** (approved `#49` GDD):
- **Great Projects** (#49, `design/gdd/great-projects.md` Rules 8, 15, **Approved**): runs sparsely inside **S6** `Provinces.season` step 1 over `db.table("great_projects")` (`≤ 2.0 ms` budget within `T_map`, never scanning all `1,494` places), applying previous-season `works_due`/`npc_alloc` (`ADR-0008` D4 1-season lag), advancing `"building"` countdowns, rolling keyed War/Beast Tide setbacks (F6), invoking `ProvinceBuildings` dirty-cache hooks, and emitting localized `great_project_*` news lines (`text_key` + `text_params`, `ADR-0010`).
- **The Way** (#39, `design/gdd/dao.md` Rule 11 & Formulas D3, **Approved 2026-12-03**): Core Formation+ (`realm_index >= 2`) ordinary NPCs roll `DaoWay.npc_roll_way()` (`0.5`) once per realm entered on breakthrough while `ways_unlocked` is empty; the `69` scripted Cast Elders awaken via `DaoWay.try_awaken_scripted()` on reaching `on_kd_late_or_na` / `on_na_breakthrough` if their `story_dao_awaken_*` Event Engine awakening has not yet fired; S11 yearly upkeep preserves `"npc_dao_way"`, `"dao_glimpse"`, and `"dao_capstone"` WorldDB records.

## Visual/Audio Requirements

Narrative systems need this section; the tick has almost no presentation of its own.
- **Visual:** none beyond text. The season's news appears as *tin đồn* lines, each starting with a bracketed tag as built (`[tin đồn]`).
- **Audio:** no sound of its own; the season-advance cue belongs to Time & Turn and Game UI.
- `art-director` not consulted — lean mode. Review manually before production.

## Game Feel

A season must pass without a visible stall: the main thread finishes the tick within the budget in Formulas G, and nothing the tick does needs an animation. The "world moved" feeling comes from the news (up to 3 lines a season on screen) and from consequences the player later notices: a named rival who has died, a sect that changed hands, a price that moved.

## UI Requirements

- The season summary shows the latest news lines (as built, 3) that pass the news test (rule 12).
- After a command of more than one season, the summary shows the seclusion digest (rule 17) instead: totals, then lines grouped by known person, at most 12, with a pointer to the log.
- A bulk run shows a progress line once a simulated year (rule 18).
- A news log screen lists the full log of `news: true` events, newest first, filterable by person and place (Codex and Game UI own it).
- No control for the tick itself.

📌 UX Flag — Living World Tick: this system has UI requirements (the news log). In Pre-Production, run `/ux-design` for the news log before writing epics.

## Cross-References

| This GDD says | Source |
|---|---|
| Headcount 5,000, floor 5,000 (2026-11-25: floor 5,000, was 3,000), intake by target not population | canh-gioi.md rule 12 |
| Stage chance per-realm `1/N_stage[r]` (`[18, 28, 60, 120, 220]`, P1-2 2026-12-02; scalar override supported); fate rolled once per realm | canh-gioi.md, `world_ticker.gd` |
| Sect tick order (great, then vassals), F17 intake, succession rule 15 | sects.md (season tick, F17, rule 15) |
| Economy tick after the Sects tick and Travel & Map production; `W_dead` | regional-economy-trade.md rule 19, Formulas |
| NPC events after the tick's own steps | event-engine.md rule 19 |
| Trait steps after events resolve | npc-traits.md (Season tick order) |
| World fights are one rating roll; batch scheduling | power-rankings.md rules 11, 13, 14 |
| Estates, Lost items, decay | item-database.md rule 14 |
| Seasonal map update; head counts per region | travel-map.md (Interactions, Edge) |
| Random streams | docs/architecture/adr-0002-random-streams.md |
| Known person; news only for the known or newsworthy | event-engine.md rules 19, 20 |
| NPCs never run a tribulation; their fate includes it | thien-kiep.md rule 1 |
| Fixed cast of 60–100 authored people | world-generation.md rule 5 |
| Injury recovery 0.25 a season | `character_attributes.json` (Character Stats) |
| Root curve factor | linh-can.md; `CultivationRules.curve_factor` |
| Sparse S6 monument step (`≤ 2.0 ms`), `great_project_*` news events | great-projects.md (`#49` Rules 8, 15) |
| Anti-pillar: not a granular simulation | game-concept.md § Anti-Pillars |
| Spirit Beasts `#19` `WorldTicker` pre-L67 skip, `beast_lifespan`, conserved `BeastKeeper.npc_season()`, NPC cap, `npc_death()` hooks | spirit-beasts.md (Approved 2026-11-29; Rules 2, 6; OQ #2) |
| Market `#20` season-`T` `"open"` / end-of-`T` auto-resolve, `MarketAuctions.on_person_death`, `T−4..T−1` `s_spend` pause, `T−2` `SeasonBatch` `"m"` wave | market.md (Approved 2026-11-29; Rule 10 Ch. 2C; F8; OQ #3j) |
| Talismans `#18` S7 NPC workshop `burn_craft` & `_end_life()` *Phù Bảo* death cleanup | talismans.md (Approved 2026-11-29; Rules 5d, 9) |
| Artifact Refining `#16` crafting economy & estate item rules | artifact-refining.md (Approved 2026-11-29) |
| The Way `#39` R2+ NPC Way roll on breakthrough, 69 `story_dao_awaken_*` scripted elder awakenings, S11 Way fact protection | dao.md (Approved 2026-12-03; Rule 11, Formulas D3, AC-DAO-12/14/25/34) |

## Acceptance Criteria

- **AC-LW-01** [Logic] Rule 1. **GIVEN** a session, **WHEN** a season passes by any player action, **THEN** the tick is called exactly once for that season, and *n* bulk seasons call it *n* times in order.
- **AC-LW-02** [Logic] Rule 2. **GIVEN** a world with a player record, **WHEN** a tick runs, **THEN** the player's `age`, `realm_index`, `stage` and `alive` are unchanged by the tick.
- **AC-LW-03** [Logic] Rule 4, A. **GIVEN** 1,000 Qi Refining people at stage 0, every `m_i` 1 and `N_stage` 12, **WHEN** one tick runs on a fixed seed, **THEN** the number advanced is within 4σ of 83 (binomial 1,000, 0.0833), and every advanced person's `level` equals the stage's first level.
- **AC-LW-04** [Logic] Rule 4, E. **GIVEN** a person with age 99.9, base_life 100, bonus 0, 4 seasons a year, **WHEN** a tick runs, **THEN** they die (age 100.15 ≥ 100); **GIVEN** the same person with age 99.7, **THEN** they live. **GIVEN** Qi Refining `base_life = 120`, `bonus_curves.lifespan_frac = 0.15` (`k_life = 18.0`), and `lifespan_bonus = 30`, **THEN** `lifespan` uses `120 + 18 · ln(1 + 30 / 18) = 137.65` with no retired `bonus_ceilings` hard cap (and multiplies by `1.20` when `tho_nguyen` `+20%` `lifespan_pct` applies).
- **AC-LW-05** [Logic] Rule 4, B. **GIVEN** a person at the last stage whose stored `bt_fate.realm` is another realm, **WHEN** a tick runs, **THEN** a new fate is stored for the current realm and at most one draw is used for it.
- **AC-LW-06** [Logic] Rule 4, B. **GIVEN** an unfated person at the bình cảnh, **WHEN** 400 ticks run, **THEN** they never change realm.
- **AC-LW-07** [Logic] Rule 4. **GIVEN** an ownerless beast, **WHEN** a tick runs, **THEN** it ages and may die but its stage and realm are unchanged, and it is not counted in `C`.
- **AC-LW-08** [Logic] Rule 5, C. **GIVEN** target 5,000 and 4,988 living cultivators after deaths, **WHEN** a tick runs, **THEN** 12 new Qi Refining people of age 16 exist afterwards; **GIVEN** 5,000 or more, **THEN** none.
- **AC-LW-09** [Logic] Rule 5, C. **GIVEN** 2,000 cultivators and a floor of 3,000 (an injected fixture floor; the shipped floor is 5,000 since 2026-11-25) with a target of 5,000, **WHEN** a tick runs, **THEN** the tick spawns up to the larger of the two, 3,000; **GIVEN** the shipped floor 5,000 and a target of 4,000, **THEN** it spawns 3,000 (5,000 − 2,000).
- **AC-LW-10** [Integration] Rules 5, 6, D. **GIVEN** S3 F17 sect demands 30, 20, 10 and S4 pre-stub intake `spawn = 10`, **WHEN** S4 runs `SectAdmission.fill_claims()` + `SectEconomy.pick_master()` before `BuildGenerator.create_person()`, **THEN** the sects receive 5, 3 and 2 and 0 are loose (each newcomer built once with final `sect_id` and `master_id`); with demands 3, 2, 1, they receive 3, 2, 1 and 4 are loose; `Σ claims + loose = P` in both.
- **AC-LW-11** [Integration] Rule 6. **GIVEN** a Strained sect with demand, **WHEN** the pool is allocated, **THEN** its claim is 0.
- **AC-LW-12** [Logic] Rule 7. **GIVEN** `event_chance_per_season` 1.0 and two living fighters with ratings 1450 and 1400, **WHEN** a tick runs, **THEN** 0 fights run, the session stream advances by the world-fight draws only, and a `tick_duel` news line names both; with fewer than two living fighters, no news and no draw.
- **AC-LW-13** [Logic] Rule 7 (`ADR-0014` S5, `power-rankings.md` Formulas F, `npc-builds.md` F7). **GIVEN** an S5 world duel with `duel_kill_p = 0.0`, **THEN** neither fighter's `alive` changes; **AND GIVEN** live defaults (`duel_kill_p = 0.05`, `duel_kill_p_max = 0.25`), **WHEN** an S5 duel runs, **THEN** it resolves in O(1) via `RatingService.world_fight()` (injury scaled by `health_elo`), grants `"humbled"` if the winner is lower-rated, enqueues a close-fight rival tie when within threshold, and rolls lethal death against the non-player loser with probability `kp = min(duel_kill_p · ratio_eff, duel_kill_p_max)` via `npc_death()` (`"tick_duel_kill"`, known kill passing purse and unbound items to `winner.id`).
- **AC-LW-14** [Logic] Rule 8. **GIVEN** a Lost item past its decay age, **WHEN** the season is Spring, **THEN** it decays before the people step with a `tick_item_decay` line; **WHEN** the season is not Spring, **THEN** it does not.
- **AC-LW-15** [Logic] Rules 9, F. **GIVEN** a dead person with 340 stones and an heir, **THEN** the heir gains 340, the sect and `W_dead` gain 0; **GIVEN** no heir and a sect, the sect treasury gains 340; **GIVEN** no heir and no sect, `W_dead` is 340.
- **AC-LW-16** [Property] Rule 9, F. **GIVEN** 400 seasons from a seeded 5,000-person world, **THEN** at each season the world's total stones plus cumulative `W_dead` is unchanged by the tick's deaths.
- **AC-LW-17** [Logic] Rules 9, 10. **GIVEN** a sect leader who dies of old age, **WHEN** the tick finishes S2, **THEN** the sect already has a living leader chosen by Sects' succession, a `tick_succession` line names them, and the player is never the successor.
- **AC-LW-18** [Logic] Edge. **GIVEN** a leader with no eligible successor, **THEN** no `tick_succession` line is logged and the sect is leaderless and Strained at S3 in the same tick.
- **AC-LW-19** [Integration] Rule 3, season order. **GIVEN** a tick with every step built, **THEN** a trace shows the ratified authoritative S1–S11 order (`S1 → S2 → S3 → S4 → S4b → S5 → S6 [incl. BeastKeeper.npc_season after S2 old_age_death] → S7 → S8 → S8b → S9 → S10 [→ S11 Spring]`), each exactly once.
- **AC-LW-20** [Integration] Rule 3. **GIVEN** a step not built, **WHEN** a tick runs, **THEN** the log names the skipped step; no step's absence is silent.
- **AC-LW-21** [Logic] Rule 11. **GIVEN** the same seed and the same actions run twice for 100 seasons, **THEN** the two World DB dumps and event logs are identical.
- **AC-LW-22** [Logic] Rule 11. **GIVEN** a callee with a variable number of draws, **THEN** the tick takes exactly one draw from the session stream for it.
- **AC-LW-23** [Logic] Rule 12. **GIVEN** a tick that logs events, **THEN** each has fallback `text` with no unfilled `{key}`, populates `text_key = "history." + type` and typed `text_params` for mid-save locale switching (`localization.md` Rules 7 & 10), sets `news` per Rule 12's filter, and references the people and places named.
- **AC-LW-24** [Logic] Rule 13. **GIVEN** the authored chronicle, **WHEN** 40 ticks run, **THEN** no authored event is changed or removed.
- **AC-LW-25** [Integration] Edge. **GIVEN** a save taken at any season boundary, **WHEN** it is loaded and ticked, **THEN** the world equals the world of an uninterrupted run with the same seed (stream and DB restored).
- **AC-LW-26** [Performance] Formulas G. **GIVEN** a 5,000-cultivator world, **WHEN** 400 seasons run with every built step, **THEN** the main-thread tick has a mean ≤ 150 ms and p99 ≤ 250 ms (provisional guess, Open Questions 2), and the people step alone is reported separately.
- **AC-LW-27** [Integration] Realms headcount. **GIVEN** 400 seasons from the shipped world, **THEN** the cultivator count is ≥ 5,000 (2026-11-25: floor 5,000, was 3,000) after every season, equals the target after the intake step, and the realm shares stay within the tolerance Realms states for its solved counts (Open Questions 3).
- **AC-LW-28** [Integration] Rule 12. **GIVEN** a season with deaths, breakthroughs and a duel, **THEN** the session shows at most 3 `[tin đồn]` lines and the full list is in the event log.
- **AC-LW-29** [Logic] Rule 12. **GIVEN** in one season a stranger's Foundation breakthrough, a stranger's Nascent Soul breakthrough, the old-age death of a Qi Refining person the player met, and a stranger's Qi Refining death, **THEN** the second and third are `news: true`, the first and fourth are logged with `news: false`.
- **AC-LW-30** [Logic] Rule 4. **GIVEN** an NPC at vitality 0.5, **WHEN** one tick runs, **THEN** vitality is 0.75; after two more, 1.0 and never above.
- **AC-LW-31** [Logic] Formulas H. **GIVEN** 1,000 NPCs with mixed roots and places, **WHEN** the Spring recomputation runs, **THEN** the mean of `m_i` is 1 within 1e-9, every `s_i` lies in [0.5, 2.0], and a person with a higher `raw_i` never has a lower `m_i`.
- **AC-LW-32** [Logic] Formulas H. **GIVEN** `talent_gamma` 0, **THEN** every `m_i` is 1 and the stage chances equal Formulas A at m 1.
- **AC-LW-33** [Logic] Rule 15. **GIVEN** a fixed-cast member with an authored *won't* for the Core Formation gate and a 1.0 per-gate roll chance, **WHEN** they reach the bình cảnh, **THEN** `bt_fate.ok` is false and no draw is made for the fate; with *will*, `bt_fate.ok` is true and they break through by Formulas B's timing.
- **AC-LW-34** [Logic] Rule 15. **GIVEN** a fixed-cast member with *will* who reaches lifespan first, **THEN** they die of old age as anyone else.
- **AC-LW-35** [Logic] Rule 16, I. **GIVEN** a region with target 40 and 37 wild beasts after deaths, **WHEN** a tick runs, **THEN** 3 new ownerless beasts exist in the region, and the cultivator count and pool are unchanged.
- **AC-LW-36** [Integration] Rule 17. **GIVEN** a closed-door command of 40 seasons during which 2 people the player knows die and one newsworthy breakthrough happens, **THEN** the digest shows totals, the two deaths grouped by person and the breakthrough, at most 12 lines, and no line about a stranger who is not newsworthy.
- **AC-LW-37** [Logic] Rule 19. **GIVEN** a stranger dead 11 years, a stranger dead 9 years, a fixed-cast member dead 30 years and a person the player met dead 30 years, **WHEN** Spring upkeep runs, **THEN** only the first is a stub, and the stub keeps id, name, realm, sect, birth and death year, cause, killer, heir and place.
- **AC-LW-38** [Logic] Rule 19. **GIVEN** a 60-year-old non-news event, a 60-year-old news event and a chronicle event, **WHEN** upkeep runs, **THEN** only the first is deleted.
- **AC-LW-39** [Integration] Rule 19, J. **GIVEN** a save after 400 seasons and a save after 4,000 seasons from the same seeded world, **THEN** the full dead records are at most `deaths_per_year · retain_full_years` plus the protected, and the later save loads with every stub id resolving to a name.
- **AC-LW-40** [Performance] Rule 18, G. **GIVEN** a 400-season closed-door command at 5,000 cultivators, **THEN** it completes in at most 60 s on the reference machine with a progress line each simulated year (provisional, Open Questions 7).
- **AC-LW-41** [Integration] S8.1 `ScriptedWorldEvents` *(2026-12-05 — Acts I–V Living World Backfill)*. **GIVEN** the shipped `assets/data/world_scripted_events.json` (`168` events / `504` branches, `Y1204–Y1346`), **WHEN** `ScriptedWorldEvents.tick_season` advances across a seeded campaign, **THEN** (a) `0` draws are consumed from `session.rng`, (b) branches evaluate `EventStore` `"world"` flags (`requires_flags` / `forbidden_flags`) and record outcomes (`branch_id` / `"skipped_dead"` / `"skipped_no_branch"`) in `world:w_scripted_events`, (c) `realm`/`stage` and `add_tech` mutations never regress a naturally advanced NPC, and (d) all 4 Act III systemic ripple mutations (`sect_relations`, `market_shock`, `reveal_places`, `place_scar` across `43` events / `116` branches) execute deterministically with strict Formula H `|gap| == 0`.
- **AC-LW-42** [Integration] S8.2 `CastLifeEngine` — Arrivals & Parity *(2026-12-05 — Acts I–IV Living World Backfill)*. **GIVEN** `assets/data/cast_life_events.json` (`16` `timed_arrivals`, `12` F + `4` M across `1214–1295`), **WHEN** `CastLifeEngine.tick_season` runs inside S8 strictly before `S8b_ties` (`TieTick.run`), **THEN** (a) roster indexing uses zero-flush `db.table_view("people")` preserving native S2 deferred-age parity and `0` `session.rng` draws, (b) arrived cast spawn via canonical `BuildGenerator.create_person` + `refresh_power` with `authored_arrival: true` and `money == 0.0` / `linh_thach == 0.0` (Formula H `|gap| == 0`), and (c) `or_pool_refill_below` accelerates arrival when unattached living female featured cast falls below threshold.
- **AC-LW-43** [Logic] S8.2 `CastLifeEngine` — Courtships & Player Agency *(2026-12-05 — Acts I–VI Living World Backfill)*. **GIVEN** any of the `12` 3-stage `courtship_arcs` (`36` stages total, incl. next-gen timed-arrival arcs `court_09..11` and cross-sect arc `court_12`; `min_seasons_since_prev = 12`, `max_courtships_per_season = 1`), **WHEN** either actor has `Ties.has_pin(db, player_id, npc_id, "dao_lu")`, `attitude >= 35` (`PLAYER_COURT_ATTITUDE_THRESHOLD`), or any protected/claimed romance flag in `"world"` or `player_id` scope, **THEN** `CastLifeEngine.is_player_courting` returns `true` and blocks all 3 courtship stages; otherwise stages branch on live `SectPolitics` war state (`active_sect_wars`) and persist progress in `world:w_cast_life`.
- **AC-LW-44** [Performance / Integration] S8.2 `CastLifeEngine` — Scenarios & S8 Budget *(2026-12-05 — Acts I–VI Living World Backfill)*. **GIVEN** the `60` condition-triggered `scenarios` over `66+` featured cast (`max_scenarios_per_season = 2`, incl. `24` Act VI `cl_dw_01..24`: `12` Act V-reactive, `6` multi-part sequel chains, and `6` cross-gen arrival scenarios), **WHEN** S8 runs across a 5,000-cultivator world, **THEN** at most `2` scenarios and `1` courtship stage fire per season, all dynamic ties/traits/gear/ripples persist cleanly in `world:w_cast_life` across save/load roundtrips with Formula H `|gap| == 0`, and combined `ScriptedWorldEvents` + `CastLifeEngine` S8 time stays `< 0.5 ms/season`.
- **AC-LW-45** [Integration] S8.1 `ScriptedWorldEvents` — Act V Geopolitics, Macro World Eras & Conservation *(2026-12-05 — Act V Living World Backfill)*. **GIVEN** the `60` Act V events / `180` branches (`swe_geo_*`, `swe_era_*`, `swe_phen_*` across `Y1208–Y1346`) exercising all `6` geopolitical primitives (`sect_diplomacy`, `sect_war_start`, `sect_war_end`, `trade_partnership`, `royal_marriage`, `vassal_loyalty`) and all `3` macro world-era primitives (`region_qi_shift`, `great_project_start`, `technique_dissemination`), **WHEN** `ScriptedWorldEvents.tick_season` fires them across a seeded campaign, **THEN** (a) `0` draws are consumed from `session.rng`, (b) `royal_marriage` skips the `dao_lu` pin whenever `CastLifeEngine.is_player_courting` is `true` for either spouse (while still allowing independent sect diplomacy), (c) `great_project_start` commissions strictly at `pool_lt == 0`, `trade_partnership` mints `0` spirit stones, and every mutation preserves strict `MoneyLedger` Formula H `|gap| == 0`, and (d) emitted chronicle/news records carry accurate `data["geopolitics"]` and `data["world_eras"]` telemetry dictionaries whenever any corresponding counter is non-zero.

## Open Questions

1. **Intake and loose cultivators.** With the fixed 0.9 sect share retired (decision 2026-11-15), sects' demand (hundreds) far exceeds the supply (about 10 a season), so almost no new cultivator is loose; loose people then come only from desertion and collapse. Is that wanted, or should a share stay loose? Also: Sects rule 19 sets rank by realm, so `intake_rank_shares` (elder 0.06, inner 0.30) retire; canh-gioi.md rule 12 and the progression config need that edit. Owner: user, Sects. Resolve at the Sects tick build.
2. **The tick budget.** The 60–90 ms in canh-gioi.md is the built people step alone; callee ceilings add about 48 ms plus events (no budget stated). The provisional 150 ms mean / 250 ms p99 is a guess. Measure in the Balance Harness once S5–S9 exist; owner: performance-analyst, technical-director. Related: ADR on world scale and simulation budget (architecture.md, ADR 6).
3. **Realm shares at steady state.** Intake adds only Qi Refining and `bt_fate` bounds breakthroughs; does the stationary distribution match Realms' solved counts (3936 / 844 / 191 / 27 / 3)? Quests OQ 9 asks the same. Measure with `tools/balance/world_census.gd` over 400 seasons.
4. **NPC duel budget** (Combat OQ 11). One rare duel a season with chance `0.6` and `duel_kill_p = 0.05` (`duel_kill_p_max = 0.25`) is the baseline. When wars, feuds and NPC deaths by violence expand (Sects F9, Event Engine), calibrate the overall budget of violent deaths a season so Realms' headcounts hold. NPC Relationships rule 14a also relies on it to damp blood-feud revenge (2026-11-20). Owner: world-builder, Combat.
5. **NPC acquisition** (Power Rankings OQ 5). The tick gives NPCs no techniques or items; does a season ever raise an NPC's build beyond stage and realm? Addressed by `design/gdd/npc-builds.md` (`#24`, Designed) Rules 6 & 11a (`on_stage_up` / `on_breakthrough` held-gear & tree progression, `_intake` `scripture_pavilion` ordering, and rating-backed `world_ticker.gd:129, 134`).
6. **Wound and injury.** *(Resolved 2026-11-21 / `ADR-0014` Decision 2b [S5] / `npc-builds.md` F7):* S5 world duels resolve in O(1) via `RatingService.world_fight()` (with existing injury scaled by `health_elo · log10(max(v, v_c))` per `power-rankings.md` Formulas F) and may kill the non-player loser at `duel_kill_p = 0.05` (`duel_kill_p_max = 0.25`) via `npc_death()` (`"tick_duel_kill"`, passing purse and unbound items to `winner.id` as a known kill for `#46` rule 13 blood-feud propagation). Broader non-duel violent death/injury rates stay governed by OQ 4.
7. **Fast-forward for long seclusion.** A century at about 150 ms a season is a minute of waiting. If that is too slow, a lighter bulk mode could run S6–S7 (map, economy) once a year instead of each season during a bulk command. Decide after measuring (Open Questions 2). Owner: performance-analyst, user.
8. **Talent multiplier values.** γ 0.5 and the clamp 0.5–2.0 are guesses; check the realm shares (AC-LW-27) and that the fastest NPCs do not crowd the top list. Owner: systems-designer, with Realms (canh-gioi.md rule 12 needs the note that the chance is now scaled).
9. **Authored fates for the 51 living cast members** are not written yet; World Generation's cast table needs a `fates` entry per gate they have not passed. Owner: user (authoring pass).
10. **Beast targets per region** (Formulas I) wait on Travel & Map's danger-band tuning (`spirit-beasts.md` `#19` is Approved 2026-11-29).
11. **Back-link edits** listed in Dependencies are not written yet because other sessions have uncommitted edits in sects.md, canh-gioi.md and others; commit own paths only.

