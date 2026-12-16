# Dynamic Ages, Great Powers, Ruins & Dao Lineages (Kỷ Nguyên Động, Đại Tông Bá Quyền, Di Tích & Đạo Thống)

> **Status**: Designed (Phase D0 — Living World Grand-Sim v2, 6/6 Swarm Council Lock)
> **Author**: user + Antigravity (Design Sub-Agent)
> **Last Updated**: 2026-12-16
> **Last Verified**: 2026-12-16
> **Implements Pillar**: A World That Remembers; Every Number Is Bounded and Visible; Every Season Counts (`game-concept.md` § Game Pillars)
> **Architecture Refs**: `ADR-0002` (Deterministic Keyed RNG), `ADR-0006` (`GameQuery` Deep-Copy Reads), `ADR-0007` (`save["frontend"]` Isolation), `ADR-0010` (EN/VI L10n), `ADR-0011` (`SAVE_VERSION = 3`, Zero New Tables), `ADR-0014` (Simulation Performance & Native Parity), `ADR-0017` (Observer Mode & Sandbox Interventions)

## Summary

System `#52` (**Dynamic Ages, Great Powers, Ruins & Dao Lineages**) gives the continent a living macro-historical arc that continues generating genuine geopolitical and cultural drama indefinitely past Year 1350. Extending the existing `world:w_world_ledgers` singleton under `SAVE_VERSION = 3` (zero new `WorldDB` tables, `< 250 KiB` gz total Grand-Sim v2 footprint), it introduces five interlocked macro-history layers evaluated deterministically on a Spring annual hook with zero `session.rng` draws: (1) **Dynamic Named Ages (`eras`)** cycling through six telemetry-driven archetypes on a `35–75`-year cadence (`min 30y`) with mild `±10–20%` world modifiers; (2) **Great Powers & Hegemony (`great_powers`)** ranking the Top-6 Great Sects (*đại tông môn*) by composite Power Score with minor-to-Great promotion and Great-Sect fall (global cap `<= 9` Great Sects) plus coalition friction whenever `#1 > 1.5× #2`; (3) **Permanent Ruins & Landmarks (`ruins`)** forged from fallen Great Sects, mega-battles, and Soul Formation (*Hóa Thần*) falls (`64` map / `128` ledger cap, detaching ruined seats from markets while enforcing `>= 1` active market continent-wide, with strictly conserved delve payouts); (4) **Dao Lineages (`dao_lineages`)** tracking named Blood (*Huyết Mạch*) and Master-Disciple (*Sư Môn*) dynasties (`<= 128` cap, Dynasty Renown progression, modest inheritable bonuses capped at `<= +8%` cultivation speed and `<= +3%` breakthrough chance); and (5) a compact columnar **Historical Annual Series (`annual_series`)** (`<= 250` stored points — recent `200` years annual + older years downsampled to 5-year buckets, `<= 25 KiB` gz verified at Y1400 / `<= 35 KiB` hard ceiling at 500y) powering grand-strategy Historical Ledger graphs and map lenses.

> **Quick reference** — Layer: `Feature` · Priority: `Full Vision` · Key deps: `World DB (#3), Time & Turn (#4), Save/Load (#5), Travel & Map (#25), Sects & Missions (#26), World Generation & History (#27), Living World Tick (#28), Regional Economy & Trade (#43), Power Rankings (#44), NPC Relationships (#46), Provinces (#48), Great Projects (#49), Observer & God Mode (#50), All-Agent NPC Agency (#51), Localization (#34), Game UI (#37)`

---

## Overview

Before Year 1349, authored world history (`world_history.json`) and `ScriptedWorldEvents` (`#28` S8.1) supply distinct historical eras, wars, and continental turning points. Beyond Year 1350, however, the simulation previously flattened into an undated cycle: no new named historical ages dawned, the starting seven Great Sects (*đại tông môn*) never shifted rank or yielded seats to rising minor sects (*tiểu tông môn*), destroyed sect capitals and legendary battlefields left no permanent scars on the map, bloodlines and master-disciple (*sư môn*) legacies carried no institutional memory, and observers had no multi-century time-series charts to watch empires rise and decline.

**Dynamic Ages, Great Powers, Ruins & Dao Lineages (`#52`)** closes that post-1350 history gap while enriching Years `1200–1350` simultaneously. Every Spring (`season == 0`), a lightweight deterministic pass inside `WorldLedgers.tick_annual_spring()` inspects live world telemetry (active wars, realm pyramid counts, market turnover, crisis pressure, qi drift, sect power, and major falls), updates the active **Named Age**, recalculates the **Great Power Top-6** ladder and hegemony coalition pressure, maintains **Permanent Ruins & Landmarks**, updates **Dao Lineage** Dynasty Renown, and appends one compressed columnar row to `annual_series`. Every rule obeys strict `MoneyLedger` conservation (`|gap| < 1e-5`), zero `session.rng` draws (`ADR-0002`), non-perturbing Read-Only Observer invariance (`#50`), and `SAVE_VERSION = 3` backward compatibility (`ADR-0011`).

---

## Player Fantasy

- **Watch History Write Itself Across Centuries (Observer & Grand-Strategy Fantasy):** Like watching Europe reshape in *EU4/EU5* or dynasties rise and shatter in *CK3*, the player opens the Historical Ledger and sees a century-long *Age of Golden Trade* (*Thương Đạo Phồn Vinh*) fracture into an *Age of Warring Sects* (*Loạn Thế Tông Môn*) when a dominant hegemon triggers a coalition of rivals. A once-obscure minor sect seizes a fractured region and climbs into the Top-6 Great Powers while an ancient capital collapses into a haunted Ruin (*di tích*) etched permanently onto the continent.
- **Carve a Name That Outlives One Mortal Life (Mortal & Dynasty Fantasy):** A cultivator's choices leave enduring marks on the world. Founding a lineage, mentoring prodigies along a *Sư Môn* (Master-Disciple) line, or delving into the ruin of a fallen Soul Formation (*Hóa Thần*) patriarch lets the player feel part of a living cultivation chronology where eras, empires, and bloodlines carry tangible weight without turning the game into an uncapped stat race.
- **Shape Eras Without Breaking the World (God Mode Storyteller Fantasy):** In God Mode (`#50`), shattering a hegemon sect, triggering a coalition via Story Seeds, or blessing a fledgling bloodline visibly ripples through the Great Power table, the `annual_series` graphs, the Dynamic Era Pill, and the `legacy_ruins` map lens — while the economy and realm pyramid remain self-consistent and alive.

---

## Detailed Rules

### 1. Dynamic Named Ages (`world:w_world_ledgers.eras`)

1. **Unified Pre-1200 + Dynamic Y1200+ Era Ledger.**
   - Extends the shipped `world:w_world_ledgers.eras` array (which already holds the 6 authored pre-1200 era spans from `Y0–1200`, ending with *The Age of Vein Wars / Tranh Mạch Kỷ*).
   - Starting at Year `1200`, the world always has exactly one open active Dynamic Age record (`end_year == -1`), referenced by `world:w_world_ledgers.active_era_id`. At Y1200 worldgen (or legacy v3 migration), the initial active age opens as `great_compact` (*Đại Ước Thái Bình*) or `waning_qi`/`warring_sects` according to initial telemetry (default Y1200 seed: `great_compact` reflecting Thiên Xu Tông's North Star Compact).
   - Each dynamic era record stores compact fields:
     `{seq, era_id, source_id, archetype, ordinal, name_en, name_vi, name_hv, name_han, start_year, end_year, trigger_scores, modifiers, headline_cause_ref}` (using `Loc` keys for `name_en`/`name_vi` display and keeping `name_hv`/`name_han` as canonical titles).

2. **Six Dynamic Age Archetypes & Mild World Modifiers (`±10–20%`).**
   - Every modifier is strictly bounded inside **`[-0.20, +0.20]`** so Dynamic Ages noticeably color geopolitics, trade, and cultivation tempo without breaking `ape5` mortal balance bands, realm pyramid equilibrium, or `MoneyLedger` conservation (zero stones minted or burned by era modifiers):

   | Archetype ID | English Name | Hán-Việt Title (*Hán tự*) | Primary Telemetry Drivers | Mild World Modifiers (`±10–20%`) |
   |---|---|---|---|---|
   | `warring_sects` | Warring Sects | *Loạn Thế Tông Môn* (亂世宗門) | High `active_wars`, violent war deaths, active feuds, `#1 > 1.5× #2` hegemony | War declaration willingness `+15%`, war weariness gain `-15%`, border trade tariff friction `+10%`, martial/duel arc seed weight `+20%` |
   | `immortal_ascendance` | Immortal Ascendance | *Tiên Đạo Hưng Thịnh* (仙道興盛) | High Nascent Soul (*Nguyên Anh*) / Soul Formation (*Hóa Thần*) counts & recent breakthroughs | NPC stage speed `+10%`, bottleneck breakthrough pace (`f_season`) `+15%`, Way (*Đạo*) awakening weight `+15%`, Secret Realm expedition weight `+15%` |
   | `golden_trade` | Golden Trade | *Thương Đạo Phồn Vinh* (商道繁榮) | High `gdp_turnover`, high `auction_vol`, stable `avg_price_idx`, low active wars | Inter-market link capacity `+15%`, trade transport drag (`tau`) `-15%`, Grand Auction volume/attendance weight `+20%`, sect trade investment weight `+10%` |
   | `demon_tide` | Demon Tide | *Ma Triều Xâm Lấn* (魔潮侵襲) | High crisis pressure (active Beast Tides / Demon cycles, collapsing sects, demonic faction wars, recent ruins) | Wild beast & frontier encounter rate `+15%`, demonic/crisis arc seed weight `+20%`, raid & defensive mission frequency `+15%`, travel hazard `+10%` |
   | `waning_qi` | Waning Qi | *Linh Khí Suy Vi* (靈氣衰微) | Low continental average land qi density, high scarcity/price inflation, or declining high-realm count | Effective cultivation stage speed `-10%`, herb/vein scarcity pressure `+15%`, relic-hunt & ruin-pilgrimage ambition weight `+20%`, hoarding/defensive stance pull `+10%` |
   | `great_compact` | Great Compact | *Đại Ước Thái Bình* (大約太平) | Sustained peace (`active_wars == 0` or low war rate), strong Thiên Xu Tông / Pact network, healthy commons cover | Attitude convergence toward peace `+15%`, Great Project build progress `+15%`, alliance/courtship/lineage stability `+15%`, war declaration threshold `+15%` |

3. **Cadence, Hysteresis & Deterministic Transition (`35–75y`, `min 30y`).**
   - Evaluated once per year in Spring (`season == 0`) inside `WorldLedgers.tick_annual_spring()`.
   - **Hard Minimum Duration (`era_min_years = 30`):** While `age_years = year - active_era.start_year < 30`, no organic era transition may fire.
   - **Target Cadence (`35–75y`):** Between `age_years = 30` and `74`, the highest-scoring non-current archetype `a*` triggers a transition iff its score clears the hysteresis threshold (Formula A), whose margin tightens monotonically from `age_years = 35` toward `75`. At `age_years >= era_max_years` (`75`), the highest-scoring eligible archetype transitions deterministically so no era stagnates past `75` years.
   - **Anti-Repeat Discipline:** The immediately preceding archetype receives a repeat penalty (`era_repeat_penalty = 0.65`) when re-entering after another era, and the currently active archetype cannot re-select itself at `age_years >= 75` (forcing a genuine historical shift).
   - **Zero `session.rng` Draws (`ADR-0002`):** Tie-breaks among archetypes within `1e-6` score epsilon use `RngUtils.stable_hash("era_tie:%d:%d:%s" % [seed, year, archetype_id])`.
   - **Smart Auto-Pause & UI Hook:** On transition, closes the old era (`end_year = year`), opens the new era with incremented archetype ordinal (e.g., *Second Age of Warring Sects* if repeated a century later), emits a bilingual `chronicle` + `news: true` event (`type: "dynamic_era_shift"`), updates the Z1 Dynamic Era Pill (`<= 140 px`), and triggers `save["frontend"].observer_auto_pause.era_shift` (the auto-pause toggle key remains `era_shift`) when enabled.

---

### 2. Great Powers & Hegemony (`world:w_world_ledgers.great_powers`)

4. **Top-6 Great Power Ranking (`great_power_slots = 6`).**
   - Every Spring, `WorldLedgers` computes a composite **Power Score** (`power_score`, Formula B) for every active sect on the continent (all active Great Sects and all qualifying minor sects).
   - The **Top-6** active Great Sects by descending `power_score` (tie-break: descending controlled regions, then ascending canonical `sect_id`) hold official **Great Power** (*Đại Thế Lực*) rank `#1..#6`.
   - `world:w_world_ledgers.great_powers` persists:
     - `rankings`: current ordered Top-6 entries `[{rank, sect_id, power_score, realms_score, treasury_score, territory_score, prestige_score, prev_rank, years_in_top6}]`
     - `hegemon_id`: `#1` sect ID if `score_1 > 1.5 * score_2`, else `""`
     - `hegemony_ratio`: `score_1 / max(score_2, 1.0)`
     - `streaks`: `{sect_id: {"promote": int, "demote": int}}` — persisted consecutive-Spring sustain counters so `3`-Spring promotion and `5`-Spring demotion streaks survive mid-year save/load identically
     - `history`: append-only bounded shift log (cap `128`) recording `{year, kind: "hegemon_change" | "top6_enter" | "top6_exit" | "sect_promoted" | "sect_demoted" | "sect_shattered", sect_id, other_sect_id, rank, power_score, cause_ref}`.

5. **Minor-to-Great Sect Promotion & Great Sect Demotion/Fall (`great_sect_global_cap = 9`).**
   - **Global Cap (`<= 9` Great Sects):** At most **`9`** active Great Sects (*đại tông môn*) may exist simultaneously across the continent (starting at the `7` authored Great Sects at Y1200).
   - **Organic Minor Sect Rise (Promotion to Tier-2 Great Sect):** In addition to winning a rebel region-war (`sects.md` `AC-SM-47`), an active minor sect (*tiểu tông môn*) qualifies for Spring promotion to a Tier-2 Great Sect when ALL of the following hold:
     1. Active Great Sect count `< great_sect_global_cap` (`9`),
     2. Its leader holds at least Nascent Soul (*Nguyên Anh*, `realm_index >= 3`),
     3. Its `power_score` satisfies `score >= max(promote_score_floor, promote_score_ratio * lowest_gp_score)` (where `promote_score_floor = 1800.0`, `promote_score_ratio = 0.50`, matching `sects.md` Rule 34) — or, when its living leader has reached Soul Formation (*Hóa Thần*, `realm_index >= 4`), `score >= promote_score_floor` (`1800.0`) — for **`promote_sustain_years = 3`** consecutive Springs (persisted in `great_powers.streaks[sect_id]["promote"]`), and
     4. It either holds an independent seat/region (`loyalty_state == "independent"`), OR its lord is Strained/Collapsing or has loyalty `< 30` (Defiant), OR its living leader is Soul Formation (`realm_index >= 4`) with `loyalty_state != "loyal"`, allowing it to carve out its seat province/region or claim an uncontested border region cleanly via `MapChange.transfer`.
   - **Great Sect Demotion & Shattering:**
     - A Great Sect holding `>= 1` region whose `power_score` drops below `demote_score_ratio` (`0.35`) of the `#6` Great Power and whose living roster loses all Nascent Soul+ elders for **`demote_sustain_years = 5`** consecutive Springs (persisted in `great_powers.streaks[sect_id]["demote"]`) **demotes** to a minor sect under the bordering Great Power with highest attitude (or independent if none border), freeing a Great Sect slot.
     - A Great Sect that loses its last region (conquest or `GodModeOps.shatter_sect`) becomes **`Fallen`** (`sects.md` Rule 36), atomically settles escrows and treasuries, converts its seat into a permanent **Ruin**, and emits `great_power_shift`.
   - **Auto-Pause Hook:** Emits `great_power_shift` and triggers `save["frontend"].observer_auto_pause.great_power_shift` (when enabled) strictly on: (1) `#1` hegemon change, (2) Great Power promotion into Top-6, or (3) Great Sect demotion/collapse out of Top-6.

6. **Coalition Friction When `#1 > 1.5× #2` (`hegemony_ratio_threshold = 1.5`).**
   - When the `#1` Great Power's `power_score` exceeds **`1.5 ×`** the `#2` Great Power's `power_score`:
     - Every other active Great Sect (`#2..#9`) receives an additional **Coalition Friction** attitude target penalty toward `#1` (`coalition_friction`, Formula C) layered on top of `sects.md` F7's `bp` term.
     - Great Powers ranked `#2..#6` that share a feud or negative attitude with `#1` gain a `+15` mutual attitude bonus toward each other for forming **Defensive Pacts** (*liên minh phòng thủ*), organically assembling anti-hegemon coalitions without hard-scripted war railroading.
     - Surfaces `#1` as the canonical target for God Mode's ***Spark Coalition*** Story Seed (`#50`).

---

### 3. Permanent Ruins & Landmarks (`world:w_world_ledgers.ruins`)

7. **Three Ruin Creation Triggers.**
   - A permanent Ruin or Battlefield Landmark is stamped into `world:w_world_ledgers.ruins` when any of the following occur:
     1. **Fallen Great Sect Seat (`kind = "fallen_great_sect"`):** A Great Sect collapses organically (loses its last region/seat) or is shattered via `GodModeOps.shatter_sect`.
     2. **Mega-Battle (`kind = "mega_battle"`):** A sect war concludes or resolves a major campaign season with high casualties (`war_casualties >= ruin_megabattle_casualties`, default `30` cultivators) OR `>= 2` Nascent Soul+ (`realm >= 3`) casualties at a contested border place (excluding active sect HQs, vassal HQs, and active market hubs from becoming `"ruined"`).
     3. **Soul Formation Fall (`kind = "hoa_than_fall"`):** Any living Soul Formation (*Hóa Thần*, `realm_index >= 4`) cultivator dies violently (war, arc climax, duel, or tribulation) or passes at a notable landmark (excludes unremarkable natural deaths in a thriving sect capital unless the sect also collapses, to avoid ruining active capitals; in thriving capitals, records a `"monument"` ledger entry without setting `status = "ruined"`).

8. **Caps, Map Detachment & Minimum Active Market Invariant.**
   - **Two-Tier Cap:** At most **`ruin_map_cap = 64`** active map ruins (`map_active == true`, setting `places[place_id]["status"] = "ruined"`) and **`ruin_ledger_cap = 128`** total entries in `world:w_world_ledgers.ruins`.
   - When a 65th map ruin is created, the oldest lowest-priority `mega_battle` map ruin flips `map_active = false` (restoring the place to `"wild"` while preserving its entry in the historical ledger); `fallen_great_sect` and `hoa_than_fall` map ruins are evicted only if all 64 slots are already occupied by equal-or-higher priority ruins.
   - **Market & Trade-Link Detachment (`>= 1` Active Market Floor):**
     - When `places[place_id]["status"]` transitions to `"ruined"`, any market anchored directly on `place_id` is detached from `WorldEconomy` active markets and its incident edges in `mk_links` are removed (or re-anchored to the region's surviving hub).
     - **Hard Safety Invariant (`min_active_markets = 1`):** Before detaching a market hub, the service verifies that `active_market_count > 1`. **`GodModeOps.shatter_sect` rejects with zero mutation** when the target sect owns the continent's last active market; only **organic** Great Sect collapse converts the seat to `status = "scarred_landmark"` (`map_active = true`, `market_detached = false`), keeping the continent's last active market alive until another active market exists.
   - **Record Schema:**
     `{ruin_id, place_id, region_id, kind, name_en, name_vi, created_year, created_season, cause_ref, origin_sect_id, origin_person_id, stash_acct, stash_remaining, salvage_eligible: bool, map_active, market_detached, delve_count, priority}`.

9. **Strictly Conserved Ruin Delve Payouts (Zero Cash Minted).**
   - Every Ruin created from a fallen sect or Soul Formation estate funds its dedicated **`stash:ruin:<ruin_id>`** account strictly via `MoneyLedger.transfer()` — **never** by `MoneyLedger.mint()`. For a fallen or shattered Great Sect (`sects.md` Rule 36): after refunding/settling `MarketAuctions` escrows (`reserved_listing_fee`), split the remaining `sect:<id>` balance **`50%`** to the conqueror (or if no conqueror, to the nearest active `pool:`, else `MoneyLedger.burn(..., "sect_shatter")`) and **`50%`** into **`stash:ruin:<id>`** when `status == "ruined"` (if `status == "scarred_landmark"`, route that second `50%` to the market's own `pool:` instead of a ruin stash). Sweep any orphaned `pool:` / `stash:` of a detached ruined market to the conqueror or nearest active `pool:`, else `MoneyLedger.burn(..., "sect_shatter")`. For a Soul Formation fall, `stash:ruin:<ruin_id>` is funded strictly from the fallen cultivator's heirless estate (`W_dead` diversion before burn).
   - When an NPC (`S8.3` *Ruin Pilgrimage* 2-beat mini-scheme) or player delves a Ruin:
     - Cash payout draws **first** from `stash:ruin:<ruin_id>` via `MoneyLedger.transfer(..., "ruin_delve")` (up to `min(delve_payout_cap, stash_balance)`).
     - If `stash:ruin:<ruin_id>` is empty and `salvage_eligible == true`, a small salvage payout may draw strictly via **`MoneyLedger.transfer_above_floor("pool:<enclosing_sect>", target_acct, req_amt, pool_reserve_floor, "ruin_delve_salvage")`** — respecting the `pool_reserve_floor` (`living-world-tick.md` Rule 22) and yielding `0` cash (narrative/insight/herb flavor only) if the enclosing pool is at or below its reserve floor.
     - **Total Stones Conserved:** `|gap| == 0` (`< 1e-5` floating-point tolerance) on every ruin creation and delve.

---

### 4. Dao Lineages (`world:w_world_ledgers.dao_lineages`)

10. **Named Blood (*Huyết Mạch*) & Master-Disciple (*Sư Môn*) Lineages (Cap `<= 128`).**
    - Tracks two lineage kinds inside `world:w_world_ledgers.dao_lineages`:
      - **`blood` (*Huyết Mạch*):** Kin dynasties linked via `Families` parent/child chains (`parent_id`), seeded from major authored bloodlines in `world_history.json` plus any cultivator who reaches Core Formation (*Kết Đan*)+ with living descendants or completes the `S8.3` *Found Branch Clan* 2-beat milestone (or `GodModeOps.bless_bloodline`).
      - **`su_mon` (*Sư Môn*):** Master-Disciple transmission chains linked via `master_id` / `Ties` `"su_do"` pins, seeded from Soul Formation / Nascent Soul elders and sect founders plus any cultivator who completes *Take Protégé* or *Forge Signature Art* (`S8.3`).
    - **Global Cap (`dao_lineage_cap = 128`):** Persists at most `128` lineage records. When a 129th lineage forms, the lowest-renown extinct lineage (`living_members == 0`) with lowest `renown` is pruned (never pruning an active lineage containing a living player, `observer_watched` target, or `renown >= 100`).
    - **Schema:**
      `{lineage_id, kind: "blood" | "su_mon", name_en, name_vi, founder_id, founder_name, founded_year, sect_id, primary_way_id, renown, tier, cult_bonus, bt_bonus, blessed_until_year, living_members, peak_realm, members_sample: [pid] (cap 12), notable_deeds: [cause_ref] (cap 16)}`.

11. **Dynasty Renown Progression & Bounded Inheritable Bonuses (`<= +8%` / `+3%`).**
    - Each Spring (and on milestone write hooks), living lineage members contribute to **`renown`** (Formula E): Core Formation breakthrough (`+5`), Nascent Soul breakthrough (`+20`), Soul Formation ascension (`+60`), Great Power Sect Master accession (`+25`), forged signature art/relic (`+15`), mega-battle victory (`+15`); mild generational decay (`-2%`/year only when `living_members == 0`, floor `0`).
    - **Four Dynasty Renown Tiers** unlock modest, non-snowballing inheritable bonuses for living members of the lineage:

      | Tier | Title (EN / Hán-Việt) | Renown Threshold | Cultivation Speed Bonus (`cult_bonus`) | Breakthrough Bonus (`bt_bonus`) |
      |---|---|---:|---:|---:|
      | `0` | Fledgling (*Sơ Lập*) | `0–24` | `+0.0%` | `+0.0%` |
      | `1` | Established (*Danh Môn*) | `25–99` | `+2.5%` | `+1.0%` |
      | `2` | Illustrious (*Thế Gia / Chân Truyền*) | `100–249` | `+5.0%` | `+2.0%` |
      | `3` | Immortal Dynasty (*Tiên Tộc / Đạo Thống*) | `>= 250` | `+8.0%` | `+3.0%` |

    - **Hard Non-Stacking Ceiling:** A cultivator belonging to both a `blood` lineage and a `su_mon` lineage (and/or receiving `GodModeOps.bless_bloodline`) takes `max()` per axis, **strictly clamped** to **`cult_bonus <= 0.08` (`+8%`)** and **`bt_bonus <= 0.03` (`+3%`)** (Formula E). `bless_bloodline` mints `0` spirit stones and cannot push bonuses above the `+8% / +3%` ceiling.
    - **3-Generation Tree Read:** `GameQuery` resolves up to 3 generations (`grandparent/grandmaster -> parent/master -> subject -> children/disciples`) from `people[pid]` (`parent_id`, `master_id`, `Ties` `"su_do"`/`"kin"`) + `dao_lineages` for `CharacterWindow`'s clickable procedural lineage tree (`Control._draw()`).

---

### 5. Historical Annual Series (`world:w_world_ledgers.annual_series` & `annual_accum`)

12. **Columnar Spring Sampling (`<= 250` Stored Points, `<= 25 KiB` Gz at Y1400 / `<= 35 KiB` Ceiling at 500y).**
    - **Persisted Mid-Year Accumulator (`world:w_world_ledgers.annual_accum`):** `{year: int, births: int, deaths_nat: int, deaths_viol: int, gdp_turnover: float, auction_vol: float, commons_min_cover: float, high_bt_4s: int}`. Updated incrementally each season (accumulating `births`, `deaths_nat`, `deaths_viol`, `gdp_turnover`, `auction_vol`, and Nascent Soul+ breakthroughs `high_bt_4s`; tracking running `min()` for `commons_min_cover`) and reset each Spring immediately after Formula A scoring and the `annual_series` snapshot are written, so 4-season totals survive mid-year save/load identically.
    - Once every Spring (`season == 0`), immediately after Dynamic Ages, Great Powers, Ruins, and Dao Lineages update (and strictly before S11 compaction), `WorldLedgers` appends one annual snapshot into `world:w_world_ledgers.annual_series`:
      - **`format_version`**: `1`
      - **`resolution_years`**: parallel array (`1` for annual points, `5` for downsampled 5-year buckets)
      - **Global Columnar Arrays (14 synchronized columns, target `N <= 250` stored points):**
        1. `year`: `Array[int]` — calendar year (e.g. `1200, 1201, ...`)
        2. `living_pop`: `Array[int]` — total living non-beast cultivators
        3. `realm_counts`: `Array[Array[int]]` — 5-element realm counts `[r0_lk, r1_tc, r2_kd, r3_na, r4_ht]`
        4. `births`: `Array[int]` — cumulative births/intakes during the preceding 4 seasons
        5. `deaths_nat`: `Array[int]` — old-age deaths during the preceding 4 seasons
        6. `deaths_viol`: `Array[int]` — violent deaths (war, duel, arc, crisis) during the preceding 4 seasons
        7. `money_supply`: `Array[int]` — total conserved spirit stones (`MoneyLedger` world total, rounded integer)
        8. `gdp_turnover`: `Array[int]` — 4-season continental market cash turnover (rounded integer)
        9. `avg_price_idx`: `Array[float]` — continental basket average price index (rounded to `3` decimals, baseline `1.000`)
        10. `commons_min_cover`: `Array[float]` — minimum seasonal commons-pool reserve cover (`min_s(pool / comm_due)`) observed across the preceding 4 seasons (rounded to `3` decimals)
        11. `auction_vol`: `Array[int]` — 4-season clearing volume across `MarketAuctions` (rounded integer)
        12. `active_wars`: `Array[int]` — count of active wars in `world:w_wars` at Spring
        13. `active_arcs`: `Array[int]` — count of active emergent arcs in `world:w_npc_arcs.active` at Spring
        14. `era_id`: `Array[String]` — active Dynamic Age `era_id` at Spring
      - **Top-8 Sects/Year (`top_sects`):** Compact integer-quantized columns of length `N`; each year stores up to `8` compact 5-tuples sorted by descending `power_score`:
        `[sect_id: String, treasury_q100: int, members: int, power_score: int, regions: int]` (treasury rounded to nearest `100` LT and integer `power_score` for high gzip compressibility).
    - **Deterministic 5-Year Downsampling (Recent `200` Years Annual + Older 5-Year Buckets, `<= 250` Stored Points Target):**
      - Retains the most recent **`200`** years at full 1-year (`resolution_years == 1`) granularity. Whenever single-year history ahead of the recent `200`-year window accumulates `5` rows (or total stored points exceed `annual_series_max_points = 250`), collapse the oldest `5` single-year (`resolution_years == 1`) rows into a single `resolution_years == 5` bucket:
        - `year`: midpoint/start year of the 5-year span,
        - State snapshots (`living_pop`, `realm_counts`, `money_supply`, `avg_price_idx`, `active_wars`, `active_arcs`, `era_id`, `top_sects`): end-of-bucket (5th year) snapshot,
        - Flow totals (`births`, `deaths_nat`, `deaths_viol`, `gdp_turnover`, `auction_vol`): arithmetic mean per year across the 5 years (rounded integer),
        - Safety floor (`commons_min_cover`): `min()` across the 5 years so reserve-cover dips are never hidden by averaging.
      - Keeps `<= 250` stored points across `450` years (`200` annual + `<= 50` 5-year buckets; `260` pts at 500y before secondary archival) and ensures gzipped payload stays **`<= 25 KiB` gz verified at Y1400 (`200` pts)** and strictly within a **`<= 35 KiB` hard ceiling at 500y (`260` pts)**.

13. **Read Contracts (`GameQuery`, `ADR-0006`) & Non-Perturbing Invariance.**
    - `GameQuery.world_ledgers(s, {"tab": "ledger"})` returns a deep-copied DTO containing `{active_era, eras, great_powers, ruins, dao_lineages, annual_series}` in **`< 3 ms`** (per-`state_revision` cached).
    - `GameQuery.map_lens_data(s, "legacy_ruins")` and `GameQuery.map_lens_data(s, "sect_realms")` read `great_powers`, `ruins`, and `places` in **`< 5 ms`** (per-`state_revision` cached).
    - All `#52` Spring computations read strictly canonical world state (`people`, `sects`, `places`, `markets`, `w_wars`, `w_npc_arcs`, `w_world_ledgers`) — never consulting `observer_watched`, `watchlist_npcs`, `memorials`, or `save["frontend"]` — preserving bit-identical `WorldTicker.sim_projection_hash(db)` under Read-Only Observer Mode (`#50`).

---

### States and Transitions

#### Dynamic Age Lifecycle (`world:w_world_ledgers.eras`)
| State | Description | Valid Outgoing Transitions |
|---|---|---|
| `LOCKED_MIN_DURATION` | Active era with `age_years < 30` (`era_min_years`); modifiers active, telemetry accumulated | → `ELIGIBLE_SHIFT` (`age_years == 30`) |
| `ELIGIBLE_SHIFT` | Active era with `30 <= age_years < 75`; evaluates Formula A each Spring against tightening hysteresis margin | → `CLOSED` (challenger clears margin; new era opens in `LOCKED_MIN_DURATION`)<br>→ `FORCED_SHIFT` (`age_years == 75`) |
| `FORCED_SHIFT` | Active era at `age_years >= 75` (`era_max_years`); highest-scoring non-current archetype takes over unconditionally | → `CLOSED` (new era opens in `LOCKED_MIN_DURATION`) |
| `CLOSED` | Archived historical era (`end_year >= start_year`); immutable forever | *(Terminal)* |

#### Great Power & Sect Standing Lifecycle
| State | Description | Valid Outgoing Transitions |
|---|---|---|
| `MINOR_VASSAL` / `MINOR_INDEPENDENT` | Minor sect (*tiểu tông môn*); scored every Spring | → `GREAT_SECT_UNRANKED` or `GREAT_POWER_TOP6` (rebel region win OR sustained promotion criteria while active Great Sects `< 9`)<br>→ `FALLEN` (seat lost) |
| `GREAT_SECT_UNRANKED` | Active Great Sect ranked `#7..#9` | → `GREAT_POWER_TOP6` (rises into Top-6 by `power_score`)<br>→ `MINOR_VASSAL` / `MINOR_INDEPENDENT` (demotes after 5y below floor)<br>→ `FALLEN` (last region lost or shattered -> stamps Ruin) |
| `GREAT_POWER_TOP6` | Ranked `#1..#6` Great Power; `#1` enters `HEGEMON` state when `score_1 > 1.5 × score_2` | → `GREAT_SECT_UNRANKED` (drops out of Top-6)<br>→ `FALLEN` (last region lost or shattered -> stamps Ruin) |
| `FALLEN` | Terminal fallen sect; seat converted to Ruin, escrows/treasuries atomically conserved | *(Terminal)* |

#### Ruin / Landmark Lifecycle
| State | Description | Valid Outgoing Transitions |
|---|---|---|
| `MAP_RUIN_ACTIVE` | `places[id]["status"] = "ruined"`, market/links detached (unless `min_active_markets == 1` → `SCARRED_LANDMARK`), delveable from `stash:` or floored `pool:` | → `LEDGER_ARCHIVED` (evicted past `64` map cap by higher-priority ruin; place returns to `"wild"`) |
| `SCARRED_LANDMARK` | Permanent landmark retained on map (`market_detached = false`) exclusively on **organic** Great Sect collapse when detaching would breach `>= 1` active market floor (`GodModeOps.shatter_sect` rejects with zero mutation instead) | → `MAP_RUIN_ACTIVE` (if another active market later opens and seat collapses again)<br>→ `LEDGER_ARCHIVED` |
| `LEDGER_ARCHIVED` | Historical record preserved in `world:w_world_ledgers.ruins` (cap `128`) | *(Terminal)* |

---

## Formulas

### A. Dynamic Age Telemetry Scores & Hysteresis Transition

At each Spring (`season == 0`), normalize live 4-season rolling world metrics into `[0, 1]` telemetry indices:
- `idx_war = clamp(active_wars / 3.0 + 0.5 * clamp(deaths_viol_4s / 80.0, 0, 1) + 0.3 * [hegemony_ratio > 1.5], 0, 1.5)`
- `idx_asc = clamp((living_ht / 4.0) * 0.5 + (living_na / 55.0) * 0.3 + clamp(high_bt_4s / 4.0, 0, 1) * 0.4, 0, 1.5)`
- `idx_trd = clamp((gdp_turnover / max(gdp_baseline, 1.0)) * 0.5 + (auction_vol / max(auc_baseline, 1.0)) * 0.3 + (1.0 - min(active_wars, 3) / 3.0) * 0.4, 0, 1.5)`
- `idx_dem = clamp(active_crises * 0.45 + collapsing_sects * 0.25 + recent_ruins_10y * 0.25 + demon_war_share * 0.35, 0, 1.5)`
- `idx_wan = clamp(max(0.0, 1.0 - avg_qi_ratio) * 1.4 + max(0.0, avg_price_idx - 1.10) * 1.2 + max(0.0, (4.0 - living_ht) / 4.0) * 0.35, 0, 1.5)`
- `idx_cmp = clamp((1.0 - min(active_wars, 3) / 3.0) * 0.55 + clamp(pact_count / 6.0, 0, 1) * 0.35 + clamp((commons_min_cover - 2.0) / 3.0, 0, 1) * 0.25, 0, 1.5)`

For each archetype `a`, raw score `S(a) = idx(a) * repeat_mult(a)`, where `repeat_mult(a) = era_repeat_penalty` (`0.65`) if `a` was the immediately preceding closed archetype, else `1.0`.

Transition margin at age `y = year - active_era.start_year`:
`margin(y) = era_margin_hi - (era_margin_hi - era_margin_lo) * clamp((y - era_soft_min_years) / (era_max_years - era_soft_min_years), 0, 1)`

A transition to `a* = argmax_{a != current} S(a)` fires iff:
- `y >= era_max_years` (`75`), **OR**
- `y >= era_min_years` (`30`) **AND** `S(a*) >= max(era_score_floor, S(current) + margin(y))`

**Variables:**
| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `era_min_years` | int | `30` | `assets/data/dynamic_ages.json` | Hard minimum years before any organic era shift |
| `era_soft_min_years` | int | `35` | `assets/data/dynamic_ages.json` | Start of target `35–75y` transition window |
| `era_max_years` | int | `75` | `assets/data/dynamic_ages.json` | Forced transition ceiling (prevents infinite flat era) |
| `era_margin_hi`, `era_margin_lo` | float | `0.30`, `0.05` | `assets/data/dynamic_ages.json` | Hysteresis lead required over current archetype at `35y` vs `75y` |
| `era_score_floor` | float | `0.45` | `assets/data/dynamic_ages.json` | Minimum telemetry score for a challenger to trigger early |
| `era_repeat_penalty` | float | `0.65` | `assets/data/dynamic_ages.json` | Damping multiplier on immediately prior archetype |
| `gdp_baseline` | float | `250000.0` | `assets/data/dynamic_ages.json` | Baseline 4-season continental market turnover used to normalize `idx_trd` |
| `auc_baseline` | float | `50000.0` | `assets/data/dynamic_ages.json` | Baseline 4-season `MarketAuctions` clearing volume used to normalize `idx_trd` |
| `avg_qi_ratio` | float | `> 0.0` (default `1.0`) | Live telemetry (`places`) | Mean `places[id].qi / base_qi` across active provinces |
| `demon_war_share` | float | `0.0..1.0` | Live telemetry (`w_wars`, `sects`) | Fraction of active wars involving a demonic/orthodox-clash or crisis-tagged sect |
| `pact_count` | int | `>= 0` | Live telemetry (`sects`) | Count of active `alliance`/`defensive_pact` pairs across active sects |
| `high_bt_4s` | int | `>= 0` | `w_world_ledgers.annual_accum.high_bt_4s` | Count of Nascent Soul+ (`realm_index >= 3`) breakthroughs over the trailing 4 seasons |
| `tie_hash` | uint64 | `[0, 2^64)` | `RngUtils.stable_hash` | Deterministic tie-break when `|S(a) - S(b)| < 1e-6` |

**Worked Example:** At Year `1242` (`y = 42` years into `great_compact`), `margin(42) = 0.30 - 0.25 * (7/40) = 0.256`. With `2` active wars, `48` violent war deaths, and a hegemon present: `idx_war = 0.667 + 0.30 + 0.30 = 1.267`, while `idx_cmp = 0.183 + 0.175 + 0.10 = 0.458`. Since `1.267 >= max(0.45, 0.458 + 0.256 = 0.714)`, *The Age of Warring Sects* (*Loạn Thế Tông Môn*) dawns deterministically.

---

### B. Composite Great Power Score (`power_score`)

`power_score(s) = w_realms * R_s + w_treasury * T_s + w_territory * G_s + w_prestige * P_s`

Where:
- `R_s = Σ_{r=0..4} n_{s,r} * p_r + 0.25 * Σ_{v ∈ loyal_vassals(s)} R_v` (using canonical realm weights `p_r = [1, 8, 60, 400, 3000]` matching `sects.md` F8)
- `T_s = 100.0 * ln(1.0 + max(0.0, treasury_s) / 10000.0)` (diminishing log scale so cash hoarding cannot outweigh Soul Formation / Nascent Soul martial strength)
- `G_s = 350.0 * regions_held(s) + 45.0 * active_sites(s) + 180.0 * completed_great_projects(s)`
- `P_s = 30.0 * (H_s + I_s + M_s + Tr_s) + 80.0 * pacts(s) + 50.0 * recent_war_wins_20y(s) + 0.5 * sect_dynasty_renown(s)`

**Variables:**
| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `w_realms` | float | `1.00` | `assets/data/dynamic_ages.json` | Weight on martial realm roster & loyal vassals |
| `w_treasury` | float | `2.00` | `assets/data/dynamic_ages.json` | Weight on log-scaled treasury depth |
| `w_territory` | float | `1.60` | `assets/data/dynamic_ages.json` | Weight on controlled regions, sites, and Great Projects |
| `w_prestige` | float | `1.25` | `assets/data/dynamic_ages.json` | Weight on development tracks, pacts, victories, and renown |
| `p_r` | int[5] | `[1, 8, 60, 400, 3000]` | `sects.json` (F8) | Per-realm martial power weights |

**Output Range:** `[0, ∞)`. **Worked Example:** A tier-1 Great Sect with `300/75/20/4/1` members (`R_s = 6,700`), `treasury = 60,000` (`T_s = 194.6`), `3` regions / `12` sites / `1` Great Project (`G_s = 1,770`), tracks `6/6/6/6` + `2` pacts + `1` war win + `80` renown (`P_s = 970`) yields `power_score = 6,700 + 389.2 + 2,832.0 + 1,212.5 = 11,133.7`. A strong rising minor sect with `120/35/10/2/0` members (`R_s = 1,800`), `treasury = 35,000` (`T_s = 150.4`), `1` region / `4` sites (`G_s = 530`), tracks `5/5/5/4` + `1` pact (`P_s = 650`) scores `3,761.3`, easily clearing `promote_score_floor = 1,800` and `0.50×` the `#6` Great Power to ascend when a slot `< 9` is open.

---

### C. Hegemony Coalition Friction (`coalition_friction`)

Let `score_1` and `score_2` be the `power_score` of ranked `#1` and `#2` Great Powers, and `rho = score_1 / max(score_2, 1.0)`.

- If `rho <= hegemony_ratio_threshold` (`1.50`): `coalition_friction = 0.0`, `coalition_pact_bonus = 0.0`.
- If `rho > hegemony_ratio_threshold` (`1.50`):
  - `coalition_friction = min(coalition_friction_cap, round(coalition_friction_slope * (rho - 1.50)))` applied as an attitude target penalty (`-coalition_friction`) from every other Great Sect toward `#1` in `sects.md` F7.
  - `coalition_pact_bonus = 15.0` added to mutual attitude target between any two non-hegemon Great Powers (`#2..#6`) that both hold `attitude(self, #1) <= -15`.

**Variables:**
| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `hegemony_ratio_threshold` | float | `1.50` | `assets/data/dynamic_ages.json` | `#1 / #2` Power Score ratio activating coalition friction |
| `coalition_friction_slope` | float | `40.0` | `assets/data/dynamic_ages.json` | Attitude penalty points per `1.0` ratio above `1.50` |
| `coalition_friction_cap` | int | `35` | `assets/data/dynamic_ages.json` | Hard cap on coalition attitude penalty |
| `coalition_pact_bonus` | float | `15.0` | `assets/data/dynamic_ages.json` | Mutual defensive-pact attitude bonus among threatened rivals |

**Worked Example:** `#1` scores `11,400` and `#2` scores `6,000` → `rho = 1.90 > 1.50` → `coalition_friction = min(35, round(40 * 0.40)) = 16` attitude penalty toward `#1`, and threatened Great Powers `#2..#6` receive `+15` mutual attitude to form defensive pacts.

---

### D. Ruin Delve Conservation Formula

For any delve request of nominal reward `req_amt > 0` at Ruin `u` (enclosing active market sect `s_enc`):
1. `from_stash = MoneyLedger.transfer("stash:ruin:" + u.ruin_id, actor_acct, min(req_amt, ruin_delve_cap), "ruin_delve")`
2. `rem = max(0.0, min(req_amt, ruin_delve_cap) - from_stash)`
3. If `rem > 0` and `u.salvage_eligible`:
   `from_pool = MoneyLedger.transfer_above_floor("pool:" + s_enc, actor_acct, min(rem, ruin_pool_salvage_cap), pool_reserve_floor[s_enc], "ruin_delve_salvage")`
4. `total_paid = from_stash + from_pool`, `minted = 0.0`, `|gap| == 0.0`.

**Variables:**
| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `ruin_delve_cap` | float | `2,500.0` | `assets/data/dynamic_ages.json` | Max spirit stones extractable per delve from ruin `stash:` |
| `ruin_pool_salvage_cap` | float | `300.0` | `assets/data/dynamic_ages.json` | Max floored salvage drawn from enclosing `pool:` when stash is empty |
| `pool_reserve_floor` | float | `>= 2.02 × comm` | `WorldMoney.season()` (`#28` Rule 22) | Untouchable commons-pool reserve floor |

---

### E. Dao Lineage Dynasty Renown & Bounded Inheritable Bonuses

Annual/event Renown delta for lineage `L`:
`renown' = max(0.0, renown + Σ deeds(L) - decay(L))`
where `deeds(L)` sums `+5` (Core Formation bt), `+20` (Nascent Soul bt), `+60` (Soul Formation bt), `+25` (Great Power Sect Master), `+15` (forged signature art/relic or mega-battle victory), and `decay(L) = 0.02 * renown` iff `living_members == 0` else `0.0`.

Effective inheritable bonuses for cultivator `p` across all lineages `L ∈ lineages_of(p)` plus optional God blessing `bless`:
- `cult_bonus(p) = min(lineage_cult_bonus_cap, max({tier_cult(L.renown) | L ∈ lineages_of(p)} ∪ {bless.cult_bonus}))` where **`lineage_cult_bonus_cap = 0.08`** (`+8%`)
- `bt_bonus(p) = min(lineage_bt_bonus_cap, max({tier_bt(L.renown) | L ∈ lineages_of(p)} ∪ {bless.bt_bonus}))` where **`lineage_bt_bonus_cap = 0.03`** (`+3%`)

**Output Range:** `cult_bonus ∈ [0.0, 0.08]`, `bt_bonus ∈ [0.0, 0.03]`. Never stacks above hard caps.

---

### F. Annual Series Compaction Size Bound

With recent `200` years annual + older years downsampled to 5-year buckets (`<= 250` stored points target; `200` pts at Y1400, `260` pts at 500y) and integer-quantized `top_sects` columns (treasury rounded to nearest `100` LT, integer `power_score`):
- 14 global columns (`~60 B` JSON/point raw) + compact integer-quantized Top-8 Sects 5-tuples (`~190 B` JSON/point raw) ≈ `~50 KiB` raw JSON at Y1400 (`200` pts) and `~65 KiB` raw JSON at 500y (`260` pts), compressing via gzip to **`<= 25 KiB` gz verified at Y1400 (`200` pts)** and strictly within a **`<= 35 KiB` hard ceiling at 500y (`260` pts)**.
- Downsampling trigger: retain the most recent `200` years at `resolution_years == 1`; whenever `5` single-year rows age past the recent `200`-year window (or stored points exceed `annual_series_max_points = 250`), fold the oldest `5` rows with `resolution_years == 1` into `1` row with `resolution_years == 5` (preserving `min()` on `commons_min_cover`).

---

## Edge Cases

- **Legacy `SAVE_VERSION = 3` save lacking `#52` keys in `world:w_world_ledgers`:** `WorldLedgers.ensure(db)` backfills additive defaults (`great_powers` including `streaks`, `ruins`, `dao_lineages`, `annual_accum`, `annual_series`, `active_era_id`) cleanly on load with zero schema migration failure and zero new `WorldDB` tables (`ADR-0011`).
- **Two archetypes tie exactly on trigger score:** Resolved deterministically via `RngUtils.stable_hash("era_tie:%d:%d:%s" % [seed, year, archetype_id])` — zero `session.rng` draws, 100% save/reload identical.
- **Last active market continent-wide targeted by `GodModeOps.shatter_sect` vs organic Great Sect collapse:** `GodModeOps.shatter_sect` **rejects with zero mutation** when the target sect owns the continent's last active market; only **organic** Great Sect collapse invokes the `min_active_markets = 1` fallback, marking the seat `status = "scarred_landmark"` (`market_detached = false`) and keeping the market alive so the continent's economy never deadlocks at `0` markets.
- **Soul Formation (*Hóa Thần*) cultivator dies peacefully of old age inside an active sect capital:** Does NOT destroy the active capital (`places[id]["status"]` stays intact); instead logs a ledger `"monument"` entry (zero map ruin detachment) unless the death occurred in violent combat/tribulation outside an active capital or coincided with sect collapse.
- **Ruin `stash:` is drained to `0` and enclosing `pool:` is at `pool_reserve_floor`:** `MoneyLedger.transfer_above_floor()` returns `0.0` cleanly; delve still succeeds with narrative/insight/herb flavor and zero spirit stones minted (`|gap| == 0`).
- **A cultivator belongs to both a Tier-3 Blood lineage (`+8% / +3%`), a Tier-3 *Sư Môn* lineage (`+8% / +3%`), and a God-blessed bloodline:** Non-stacking `max()` + hard clamp guarantees `cult_bonus == 0.08` and `bt_bonus == 0.03` (never `+16%` or `+24%`).
- **9 active Great Sects already exist when a strong minor sect meets promotion criteria:** Promotion waits cleanly until a Great Sect demotes or falls (`active_great_sects < 9`); the minor sect remains scored and visible on the candidate watch strip.
- **500+ year soak (e.g., Y1200–Y1700+):** `annual_series` retains the most recent `200` years at 1-year granularity and deterministically downsamples older years into 5-year buckets (`<= 250` stored points target; `260` pts at 500y), preserving `min()` on `commons_min_cover` so historical reserve dips remain auditable while staying **`<= 25 KiB` gz verified at Y1400 (`200` pts)** and **`<= 35 KiB` hard ceiling at 500y (`260` pts)**.
- **Read-Only Observer Mode toggling pins, opening Ledger graphs, or switching map lenses:** Zero writes to `w_world_ledgers` or `session.rng`; `WorldTicker.sim_projection_hash(db)` remains bit-identical (`#50` Option A).

---

## Dependencies

### Upstream (This System Reads Them)
| System | Hard / Soft | Interface / Data Consumed |
|---|---|---|
| **World Database (`#3`) & Save/Load (`#5`)** | Hard | Persists additive keys inside `world:w_world_ledgers` under `SAVE_VERSION = 3` (zero new tables, `ADR-0011`) |
| **Deterministic Sim Core (`#2`)** | Hard | `RngUtils.stable_hash` keyed streams (`ADR-0002`); zero `session.rng` draws |
| **Living World Tick (`#28`)** | Hard | Invokes `WorldLedgers.tick_annual_spring()` once per Spring (`season == 0`, after S10 and before S11); supplies annual birth/death/realm counters and applies era modifiers |
| **Sects & Missions (`#26`)** | Hard | Supplies sect rosters, treasuries, regions, sites, development tracks, pacts, wars (`w_wars`), and fall/shatter hooks; consumes Great Power ranking, promotion/demotion, and `#1 > 1.5× #2` coalition friction |
| **Regional Economy & Trade (`#43`) & Market (`#20`)** | Hard | Supplies `gdp_turnover`, `avg_price_idx`, `commons_min_cover`, `auction_vol`, `MoneyLedger` totals & `transfer_above_floor()`, and `mk_links` market detachment with `>= 1` active market guard |
| **Travel & Map (`#25`) & Provinces (`#48`)** | Hard | Supplies `places[id]`, region ownership, and land qi averages; receives `places[id]["status"] = "ruined"` and `legacy_ruins` / `sect_realms` lens data |
| **World Generation & History (`#27`)** | Hard | Honest Y1200 seeding of pre-1200 eras, starting 7 Great Sects, and historical blood/*Sư Môn* lineages from `world_history.json` |
| **All-Agent NPC Agency (`#51`)** | Soft | Supplies `active_arcs` count, `S8.3` 2-beat *Found Branch Clan* / *Take Protégé* / *Ruin Pilgrimage* hooks, and `WorldLedgers` service ownership |
| **NPC Relationships (`#46`) & Great Projects (`#49`)** | Soft | Supplies `Families` parent/child links, `"su_do"` master-disciple ties, and completed Great Project counts for Power Score |

### Downstream (Systems That Depend on This)
| System | Hard / Soft | Interface / Data Provided |
|---|---|---|
| **Observer & God Mode (`#50`)** | Soft | Consumes `era_shift` & `great_power_shift` Smart Auto-Pause hooks (`save["frontend"].observer_auto_pause`), `shatter_sect` / `found_sect` / `bless_bloodline` ledger updates, and *Spark Coalition* target |
| **Guidance Layer (`#35`) / `GameQuery`** | Hard | Exposes `GameQuery.world_ledgers(s, {"tab": "ledger"})` (`< 3 ms`) and `GameQuery.map_lens_data(s, lens_id)` (`< 5 ms`, `ADR-0006`) |
| **Game UI (`#37`) & Localization (`#34`)** | Soft | Drives `WorldLegendsWindow` Tab 6 `"ledger"` procedural `Control._draw()` charts & Great Powers table, Z1 Dynamic Era Pill (`<= 140 px`), `CharacterWindow` 3-Gen Lineage Tree, and `sect_realms` / `legacy_ruins` map lenses (100% EN/VI `Loc`, `ADR-0010`) |

---

## Tuning Knobs

All numeric thresholds live in `assets/data/dynamic_ages.json` (data-driven, never hardcoded):

| Knob / Constant | Default | Valid Range | Owner | Effect |
|---|---:|---|---|---|
| `era_min_years` | `30` | `20–50` | `dynamic_ages.json` | Hard minimum years before an organic Dynamic Age shift |
| `era_soft_min_years` | `35` | `30–60` | `dynamic_ages.json` | Start of target transition window (`35–75y`) |
| `era_max_years` | `75` | `50–120` | `dynamic_ages.json` | Ceiling forcing an era shift when reached |
| `era_margin_hi` / `era_margin_lo` | `0.30` / `0.05` | `0.0–0.6` | `dynamic_ages.json` | Hysteresis score lead at `35y` tapering to `75y` |
| `era_score_floor` | `0.45` | `0.2–0.8` | `dynamic_ages.json` | Minimum telemetry score to win an early transition |
| `era_repeat_penalty` | `0.65` | `0.3–1.0` | `dynamic_ages.json` | Multiplier damping immediate repeat of prior archetype |
| `era_modifier_cap` | `0.20` | `0.05–0.20` | `dynamic_ages.json` | Hard clamp on all Dynamic Age modifiers (`±10–20%`) |
| `gdp_baseline` / `auc_baseline` | `250,000.0` / `50,000.0` | `> 0` | `dynamic_ages.json` | 4-season turnover & auction baselines normalizing `idx_trd` (Formula A) |
| `great_power_slots` | `6` | `4–8` | `dynamic_ages.json` | Number of ranked Great Power slots (`Top-6`) |
| `great_sect_global_cap` | `9` | `7–12` | `dynamic_ages.json` | Hard maximum concurrent active Great Sects globally |
| `promote_score_ratio` / `promote_score_floor` | `0.50` / `1,800.0` | `0.35–1.2` / `> 0` | `dynamic_ages.json` | Minor-to-Great Sect promotion score thresholds (HT-led non-loyal minor sects use `promote_score_floor`) |
| `promote_sustain_years` / `demote_sustain_years` | `3` / `5` | `1–10` | `dynamic_ages.json` | Consecutive Springs required for organic promotion/demotion |
| `hegemony_ratio_threshold` | `1.50` | `1.25–2.0` | `dynamic_ages.json` | `#1 / #2` Power Score ratio triggering coalition friction |
| `coalition_friction_slope` / `coalition_friction_cap` | `40.0` / `35` | `10–80` / `10–50` | `dynamic_ages.json` | Hegemony attitude penalty slope and ceiling |
| `ruin_map_cap` / `ruin_ledger_cap` | `64` / `128` | `16–128` / `64–256` | `dynamic_ages.json` | Active map ruins cap & historical ruin ledger cap |
| `ruin_megabattle_casualties` | `30` | `15–100` | `dynamic_ages.json` | Minimum battle casualties to stamp a `mega_battle` ruin |
| `ruin_delve_cap` / `ruin_pool_salvage_cap` | `2,500` / `300` | `> 0` | `dynamic_ages.json` | Per-delve cash caps from `stash:` and floored `pool:` |
| `min_active_markets` | `1` | `>= 1` | `dynamic_ages.json` | Hard floor of active continental markets protected from detachment |
| `dao_lineage_cap` | `128` | `32–256` | `dynamic_ages.json` | Maximum persisted Dao Lineages (`blood` + `su_mon`) |
| `lineage_cult_bonus_cap` | `0.08` | `0.0–0.08` | `dynamic_ages.json` | Hard ceiling on inheritable cultivation speed bonus (`+8%`) |
| `lineage_bt_bonus_cap` | `0.03` | `0.0–0.03` | `dynamic_ages.json` | Hard ceiling on inheritable breakthrough bonus (`+3%`) |
| `annual_series_recent_annual_years` | `200` | `100–250` | `dynamic_ages.json` | Recent years kept at 1-year granularity before 5y downsampling |
| `annual_series_max_points` | `250` | `200–300` | `dynamic_ages.json` | Target stored point cap (`<= 250` pts; `260` pts at 500y under 200 annual + 5y buckets) |
| `annual_series_max_gz_bytes` | `25,600` (`35,840` @ 500y) | `<= 35,840` | `dynamic_ages.json` | `<= 25 KiB` gz verified at Y1400 (`200` pts); `<= 35 KiB` hard ceiling at 500y (`260` pts) |

---

## Acceptance Criteria

- **AC-DA-01 [Logic] Dynamic Named Ages — 6 Archetypes, Cadence & Clamped Modifiers:** **GIVEN** the 6 Dynamic Age archetypes (`warring_sects`, `immortal_ascendance`, `golden_trade`, `demon_tide`, `waning_qi`, `great_compact`), **WHEN** Spring era evaluation runs with `age_years < 30`, `35 <= age_years < 75`, and `age_years == 75`, **THEN** no shift occurs below `30y`, shifts fire when a challenger clears Formula A hysteresis margin, a forced shift occurs at `75y` to a non-current archetype, every modifier stays strictly within `[-0.20, +0.20]`, tie-breaks use `RngUtils.stable_hash` with `0` `session.rng` draws, and reloading a save produces bit-identical transitions.
- **AC-DA-02 [Integration / Soak] 200-Year Dynamic Era Vitality (Phase 2 Gate):** **GIVEN** continuous 200-year (`800`-season, `Y1200–Y1400`) Observer soaks on Seeds 11 and 23, **THEN** each run produces **`>= 3` distinct Dynamic Eras** across the 200 years with **`>= 1` era transition occurring post-Y1350** (`Y1350–Y1400`), zero eras shorter than `30y`, and zero eras stagnating beyond `75y`.
- **AC-DA-03 [Logic] Great Power Top-6 Composite Score & Global Cap (`<= 9`):** **GIVEN** active Great Sects and rising minor sects, **WHEN** Spring Power Score ranking (Formula B) runs, **THEN** Top-6 Great Powers sort deterministically by descending `power_score` (regions, then `sect_id` tie-break); a qualifying minor sect (`realm >= 3` leader, sustained score, eligible seat/lord) ascends to Tier-2 Great Sect iff active Great Sects `< 9`; when `9` Great Sects already exist, promotion defers cleanly without exceeding `9`; and a weakened Great Sect meeting demotion criteria demotes cleanly, freeing a slot.
- **AC-DA-04 [Logic] Coalition Friction (`#1 > 1.5× #2`):** **GIVEN** `#1` Great Power with `power_score = 11,400` and `#2` with `6,000` (`rho = 1.90`), **THEN** Formula C applies `-16` coalition attitude penalty toward `#1` on all rival Great Sects and `+15` mutual defensive-pact bonus among threatened `#2..#6` powers; **GIVEN** `rho = 1.49`, **THEN** `coalition_friction == 0` and `coalition_pact_bonus == 0`.
- **AC-DA-05 [Integration / Soak] 200-Year Great Power Shifts (Phase 2 Gate):** **GIVEN** 200-year soaks on Seeds 11 and 23, **THEN** `world:w_world_ledgers.great_powers.history` records **`>= 2` Great Power shifts** (hegemony change, Top-6 entry/exit, minor-to-Great promotion, or Great Sect fall/demotion) per 200y run and never exceeds `9` active Great Sects at any season.
- **AC-DA-06 [Logic] Permanent Ruins — Triggers, Caps & Minimum Active Market Guard:** **GIVEN** (a) a fallen Great Sect, a mega-battle (`>= 30` casualties), and a violent Soul Formation fall, (b) a fixture creating 70 map ruins, and (c) both a `GodModeOps.shatter_sect` call AND an organic Great Sect collapse targeting the sect owning the continent's sole remaining active market, **THEN** (a) stamps permanent Ruin entries (including `salvage_eligible: bool`) with `places[id]["status"] = "ruined"` and detaches ruined seats from active markets/`mk_links`, (b) enforces `<= 64` active map ruins and `<= 128` ledger entries (evicting lowest-priority `mega_battle` map ruins first), and (c) `GodModeOps.shatter_sect` **rejects with zero mutation**, whereas only **organic** Great Sect collapse preserves **`>= 1` active market continent-wide** by converting the seat to `status = "scarred_landmark"` (`market_detached = false`) keeping the market alive.
- **AC-DA-07 [Property / Conservation] Ruin Creation & Delve Zero-Mint Conservation:** **GIVEN** 1,000 randomized Ruin creations (fallen sect sweeps, Soul Formation falls) and Ruin delves (with full `stash:`, empty `stash:` + healthy `pool:`, and empty `stash:` + floored `pool:`), **THEN** `MoneyLedger |gap| < 1e-5` on every operation, zero spirit stones are minted, `stash:` delves log cause `"ruin_delve"` and `pool:` salvage delves log cause `"ruin_delve_salvage"`, and enclosing `pool:` never drops below `pool_reserve_floor`.
- **AC-DA-08 [Integration / Soak] 200-Year Permanent Ruins (Phase 2 Gate):** **GIVEN** 200-year soaks on Seeds 11 and 23, **THEN** each run creates **`>= 2` permanent Ruins** visible in `world:w_world_ledgers.ruins` and `GameQuery.map_lens_data(s, "legacy_ruins")`.
- **AC-DA-09 [Logic] Dao Lineages — Cap `<= 128`, Renown & Hard Bonus Ceilings:** **GIVEN** Blood (`blood`) and Master-Disciple (`su_mon`) lineages advancing through Dynasty Renown tiers (`0/25/100/250`), a fixture creating 140 lineages, and a cultivator belonging to two Tier-3 lineages plus `GodModeOps.bless_bloodline`, **THEN** persisted lineages stay `<= 128` (pruning lowest-renown extinct lineages first without pruning watched/player lineages), effective bonuses never stack above **`+8%` cultivation speed (`0.08`)** and **`+3%` breakthrough (`0.03`)**, and `bless_bloodline` mints `0` spirit stones.
- **AC-DA-10 [Logic / Perf] Historical `annual_series` Schema, Downsampling & Gz Budgets:** **GIVEN** a 200-year (`Y1400`, `200` pts) and a 500-year (`260` pts) simulated series, **THEN** `annual_series` contains all 14 global columns (`year`, `living_pop`, `realm_counts[5]`, `births`, `deaths_nat`, `deaths_viol`, `money_supply`, `gdp_turnover`, `avg_price_idx`, `commons_min_cover`, `auction_vol`, `active_wars`, `active_arcs`, `era_id`) plus compact integer-quantized `top_sects` (`<= 8` 5-tuples `[sect_id, treasury_q100, members, power_score, regions]`/yr with treasury rounded to nearest `100` LT and integer `power_score`), keeps the recent `200` years annual and deterministically downsamples older years to 5-year buckets (preserving `min()` on `commons_min_cover`, `<= 250` stored points target), and gzipped JSON size stays **`<= 25 KiB` gz verified at Y1400 (`200` pts)** and strictly within **`<= 35 KiB` hard ceiling at 500y (`260` pts)**.
- **AC-DA-11 [Performance] `GameQuery` Read Contracts (`ADR-0006`):** **GIVEN** a Y1400 5,000+ cultivator save with 200 annual series rows, **WHEN** `GameQuery.world_ledgers(s, {"tab": "ledger"})` and `GameQuery.map_lens_data(s, lens_id)` (`sect_realms`, `legacy_ruins`) execute, **THEN** they return deep-copied DTOs with zero `WorldDB` leaks in **`< 3 ms`** (`ledger`) and **`< 5 ms`** (`map_lens_data`), respectively.
- **AC-DA-12 [Logic] Smart Auto-Pause & Non-Perturbing Observer Invariance:** **GIVEN** `save["frontend"].observer_auto_pause` with `era_shift = true` and `great_power_shift = true`, **WHEN** a Dynamic Age transition (emitting `type: "dynamic_era_shift"`) or Great Power shift (`#1` hegemon change, Great Power promotion into Top-6, or Great Sect demotion/collapse out of Top-6) occurs during Observer auto-advance, **THEN** auto-advance pauses deterministically on the exact transition season; and toggling these flags or inspecting Ledger/Ruins/Lineage UI yields a bit-identical `WorldTicker.sim_projection_hash(db)`.
- **AC-DA-13 [Integration] `SAVE_VERSION = 3` Backward Compatibility, Mid-Year Reload Parity & Zero New Tables (`ADR-0011`):** **GIVEN** a legacy `SAVE_VERSION = 3` save without `great_powers` (`streaks`), `ruins`, `dao_lineages`, `annual_accum`, or `annual_series` inside `world:w_world_ledgers`, **WHEN** loaded, ticked mid-year across save/reload boundaries, and ticked 8+ seasons, **THEN** `WorldDB.TABLES` count is unchanged (`0` new tables), additive defaults initialize cleanly without errors, `great_powers.streaks` and `annual_accum` survive mid-year save/load identically, and save/reload roundtrips bit-identically.
- **AC-DA-14 [UI / L10n] Rosewood & Brass Presentation & Bilingual Compliance (`ADR-0010`):** **GIVEN** `WorldLegendsWindow` Tab 6 `"ledger"`, Z1 Dynamic Era Pill (`<= 140 px`), `CharacterWindow` 3-Gen Lineage Tree, and `sect_realms`/`legacy_ruins` map lenses rendered at `1280×720` and `1920×1080` in `en` and `vi`, **THEN** zero raw Unicode emojis/dingbats appear, `run_l10n_ci.py` and `check_player_prose_tokens.py` report `0` errors, `crawl_ui.gd` reports `0/0/0/0` findings, and retained Vulkan screenshots confirm `>= 300 px` map corridor clearance.
