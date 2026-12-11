# Polish Audit — Lane 02: Systems, Buildcraft, Economy & Living-World Balance

**Date:** 2026-12-11  
**Baseline:** `main` HEAD `8341933b7` (*post-* Acts I–XI, Buildcraft Sprints 1–5, Elo-Collapse Trap Fix Pass, Option #2 `sqrt(stage_mult)` + Geometric `stage_mult = (1 + 0.37)^stage`, A1 Beast Scaling, A2 Act XI Step 2 Recalibration, and Overnight Map/UI Overhauls)  
**Auditor:** `@systems-balance-auditor` (read-only code, data & pure-Python simulation audit; zero Godot launches, zero edits to game files)  
**Governing Rulings:** `MEMORY.md` (`builds-are-the-game`, `balance-depth` — hold macro targets / don't chase balance loops, `difficulty-targets` — player edge `0.70/0.70/0.30/0.20`, `scale-without-caps`, `linh-thach-money-only`, `no-environment-conditions`, `no-spatial-fight`, `fight-length-and-economy` — 30–60 s sustain-is-king).

---

## Executive Summary (Top 3 Takeaways)

1. **Three high-severity progression & buildcraft leaks silently erase player payoff (`SB-01` P0, `SB-02` P1, `SB-03` P1, `SB-04` P1 — all `$0 in-repo`):**
   - **`649` Dao Way nodes (`629` Minor Notables + `20` Capstones across `272 / 301` Ways = `90.4%`) grant literally `+0%` at runtime (`SB-01`):** Their `mods_pack` column is blank, `combat_effects.json` marks them `not_run: true` with empty `records`/`static`, and `src/gameplay/*.gd` has zero handlers (`dao_way.gd:2436-2450`). Players pay `2` Đạo Đồ points per node (`dao_node_cost: 2`) for promises like *Fine Mechanism (+8% refining)* or *Gentle Longevity (+8% lifespan)* and receive nothing.
   - **`Kết Đan → Nguyên Anh` hits a `0 / 15` (`0%`) brick wall (`SB-02`):** In the live 30-life Sprint 5 autoplay (`autoplay-30lives-2026-12-10.txt`), `101` attempts across `15` competent lives averaged `4.38%` odds (max `7.53%`) vs. the `30%` target (`difficulty-targets.md`), locking players out of Nguyên Anh, Hóa Thần, and Act XI's 2-step Tribulation — compounded by `4/10` `tong_mon` lives stalling in Luyện Khí (`max LT 23–34`, Tier-0 `"hoang"` Công Pháp despite promising `"a better công pháp"`).
   - **No build respec + `1.1%` random Way lottery (`SB-03`, `SB-04`):** Normal Dao glimpses draw `3` unweighted uniform random Ways from `~270` (`dao_way.gd:1488-1496`), while **zero respec** exists across Đạo Đồ, Side Trees, Ways, or Cluster Masteries (`dao_do_masteries.json` sets `allow_reallocate: false` even though the full paid reallocation backend + UI are already built).
2. **Rich authored combat & crafting content is trapped behind reachability, pacing, and pricing bottlenecks (`SB-05`–`SB-08` — all `$0 in-repo`):**
   - **`65 / 664` (`9.8%`) hand-authored Combat Arts (`source == "part_authored"`)** — complete with custom effects, icons, L10N, and VFX/SFX — plus **`3` authored Công Pháp** have **zero** acquisition path anywhere in code or data (`item_factory.gd:120` pools only `part_common`).
   - **Basic attacks deal `49.7%–52.4%` of early-realm damage (`45.9%` even at Hóa Thần!)** and every art starts on **full cooldown at `t = 0`** (`fight_engine.hpp:5800-5816`), creating a `2.0–4.0 s` opening lull before the first signature art fires (`SB-06`).
   - **Alchemy (`34` brewed pills) has `0 / 34` combat-active effects** (`V_BURN_PILL` remains generic debuff smoke-only, `SB-07`), and **Combat Formation Diagram raise costs** (`cost_lt * 2.5^(L-1)`) exceed player wealth by `3–5×`, stranding most players at Level 1 (`SB-08`).
3. **Macro balance & Buildcraft Sprints 1–5 are genuinely strong — polish should target surgical edges, not global rebalances (`SB-09`–`SB-12`):**
   - **Already verified healthy (NOT re-flagged):** `0` P0/P1 lints across `1,833` living builds; `trap` builds already plunged from `625 -> 182 -> 32` (zero Tier-A/B/Heroine/Leader traps post-2026-12-10 trap fix pass); `933/954` (`97.8%`) Way capstones wired in `combat_effects.json`; macro economy Formula H `|gap| <= 4.13e-7`, `7/7` thriving Great Sects, `auction.house_category_weights` already wired in `market_auctions_pool.gd:106`, and `R1/R3/R4` fight durations cleanly inside `33–42 s` (`0` timeouts).
   - **Remaining surgical polish:** A `verdant-cycle-scripture` cluster (`8/24` `OVERTUNED`), `32` Tier-C traps + `28` `UNDERSTATURED` elders, `SectPolitics`'s `ws == 0` war-truce deadlock bug (`sect_politics.gd:1835`), niche auction clearing (`T4 artifact 19.1%`, `beast_egg 0.9%`, `cong_phap 0%`), `0` wild authored beasts + `0` Spirit Insect story hooks, and `L1–L5` combat layer visibility in `BuildPreflightStrip`.

---

## Baseline Health Snapshot (Verified Live on `main` `8341933b7`)

| Domain | Verified Live Metric | Status | Notes |
|---|---|---|---|
| **Build Linter (`lint_compiled_builds.py`)** | `1,833` living builds: **`0` P0 author, `0` P0 engine, `0` P1** | **GREEN** | `assign_build_levels.py --check` `2,030/2,030` exact match |
| **`v3.1` Craft Tiers (1,833 living)** | `apex 206`, `high 559`, `solid 543`, `partial 493`, **`trap 32`** | **STRONG** | Down from `182` traps pre-Dec-10 pass; `0` Tier-A/B/Heroine traps (`SB-09`) |
| **Stature Badges (1,833 living)** | `HONEST 1,135`, `HOT 190`, `UNDERPOWERED 456`, `UNDERSTATURED 28`, `OVERTUNED 24` | **MIXED** | `8/24` `OVERTUNED` share `verdant-cycle-scripture` (`SB-09`) |
| **Combat Pacing (100 sim fights R0–R4)** | Med duration `16.7 / 41.6 / 23.3 / 33.0 / 39.9 s`, `0` timeouts | **MIXED** | Durations healthy, but `first_art 2.0–4.0 s` & `basic` = `45–52%` dmg (`SB-06`) |
| **Player Autoplay Gates (30 lives)** | `LK→TC 77%`, `TC→KD 75%`, **`KD→NA 0% (0/15)`**, `NA→HT 0/0` | **RED (`KD→NA`)** | Target `70/70/30/20%`; `KD→NA` mean odds `4.38%` (`SB-02`) |
| **Dao Ways (`301` Ways)** | `933/954` capstones live, **`649` N+K nodes dead (`+0%`)** | **RED (`SB-01`)** | Plus `3/~270` (`1.1%`) unweighted random glimpse pool (`SB-03`) |
| **Macro Economy (`world_sim.gd`)** | `|gap| <= 4.13e-7`, `7/7` Great Sects thriving, T2–3 `55.6%` | **GREEN** | Residual edges: `ws==0` war truce bug, `T4 artifact` `19.1%`, `pill5` pin (`SB-10`) |

---

## Ranked Findings

### `SB-01` — `649` Dao Way Notable & Capstone Nodes Across `272 / 301` Ways (`90.4%`) Are Dead Prose-Only Nodes (`+0%` Runtime Payoff)

- **Severity:** `P0`
- **Player Impact:** A player who unlocks one of the 301 Dao Ways and spends **2 Đạo Đồ points** (`dao_node_cost: 2` — double the main tree's cost) on a Major/Minor Notable or Capstone promising concrete gameplay stats (e.g., *Fine Mechanism*: `"+8% refining success"`, *Gentle Longevity*: `"+8% lifespan"`, *Mountain-Still Heart*: `"+12% heart demon resistance"`, *Sheltered Companion*: `"+12% companion health"`, or **all 3 capstones of `ky_craft`**) receives **literally zero mechanical effect**. Because `90.4%` of all Ways contain at least one dead node, players feel betrayed when inspecting their stat sheet after investing precious Way points.
- **Concrete Evidence:**
  - Read-only Python cross-check of `assets/data/dao.json` (`nodes_pack` + `mods_pack`), `assets/data/combat_effects.json` (`6,051` records), and all `src/gameplay/**/*.gd`:
    - Across all `301` Ways, `5,468` Notable (`N`) and Capstone (`K`) nodes reference a `combat_effects.json` entry: `4,817` (`88.1%`) have live combat `records`/`static`/`reserve`, while **`651` (`11.9%`)** are marked `not_run: true` with empty `records`/`static`/`reserve`.
    - Only **`2 / 651`** (`The Avatar Walks` in `phan_than` and `Every Move Was Planned` in `ky_go`, `src/gameplay/dao/dao_way.gd:16-24`) have GDScript handlers, and only `2` have non-empty `mods_pack` indices.
    - **`649` nodes (`629` Minor Notables + `20` Capstones across `272 / 301` Ways)** have **blank column 4 (`mods_pack` index)** in `assets/data/dao.json`, `not_run: true` in `combat_effects.json`, and **zero** references in `src/gameplay/**/*.gd`!
    - Example raw `nodes_pack` rows verified in `assets/data/dao.json`:
      - `am_khi`: `6.44,5.29,N,3,\tChế Tạo Tinh Xảo (Fine Mechanism)\tFine Mechanism\tm` (blank `mods_pack` index after `3,`)
      - `an_dat`: `6.44,5.29,N,3,\tĐịnh Tâm (Mountain-Still Heart)\tMountain-Still Heart\tm`
      - `an_tinh`: `6.44,5.29,N,3,\tThọ Nguyên Êm (Gentle Longevity)\tGentle Longevity\tm`
      - `ky_craft`: **all `3/3` capstones** (`Everything Carried Is Self-Made`, `Heaven's Craftsmanship`, `Hands Stained with Ink`) are unwired.
    - `src/gameplay/dao/dao_way.gd:2403-2514` (`add_mods_to_sheet`, `_add_mods_fast`) reads strictly `nd["mods"]` (from `mods_pack`); `stat_sheet.gd:533-540` merges `DaoWay.held_effects()` which `FighterCompiler` skips whenever `not_run: true`.
    - Breakdown of unwired nodes by category: `life` (`174 N + 9 K`), `rules` (`106 N + 2 K`), `soul` (`66 N`), `heaven` (`61 N + 3 K`), `craft` (`61 N + 4 K`), `arts` (`39 N`), `element` (`33 N + 2 K`), `arms` (`31 N`), `companion` (`31 N`), `defense` (`27 N`).
- **Root Cause & Fix Sketch:** Out-of-combat Way notables were exported into `combat_effects.json` as `not_run: true` stubs instead of populating `dao.json`'s `mods_pack` stat columns (`refining_success`, `lifespan_pct`, `tam_ma_resist_pct`, `stealth`, `co_duyen_pct`, `taming_chance`, `companion_health_pct`, `cultivation_speed_pct` — **almost all of which are ALREADY live `StatSheet` keys** used by other nodes in `dao.json`!).
  1. Write a deterministic migration script to backfill `mods_pack` entries in `assets/data/dao.json` for all ~500+ pure-stat `not_run` Minor Notables whose stat already exists on `StatSheet`.
  2. Wire the remaining ~20 non-stat Capstones & ~100 rule-based Notables (`ky_craft`, `Change Fate`, `Carefree`, `Beast Core Feast`, `Array Discs`, `Clouds and Cranes`, etc.) via lightweight hooks in `DaoWay` / `GameSession` / crafting services, or convert unimplementable stubs into clean stat+effect equivalents.
  3. Add a CI assertion in `DaoWay` validator forbidding any Way node that has BOTH empty `mods` AND a `not_run` / empty `combat_effects` entry without an allowlisted GDScript handler.
  - **Cost & Effort:** `$0 in-repo` · **Effort: `M`**
- **Cross-Lane Links:** `@narrative-l10n-auditor` (`NL-12` non-flagship Way thinness), `@ui-visual-auditor` (Way graph tooltips currently display prose for dead nodes).

---

### `SB-02` — `Kết Đan → Nguyên Anh` Breakthrough Wall (`0 / 15 = 0%` vs. `30%` Target) & `tong_mon` Origin Starvation

- **Severity:** `P1`
- **Player Impact:** Even a competent player playing optimally across 500 years hits a **brick wall at Kết Đan Đại viên mãn** (`4.38%` mean breakthrough chance per `Hóa Anh Đan` attempt, `0 / 15` reaching Nguyên Anh in live 30-life autoplay), locking players out of Nguyên Anh, Hóa Thần, late-century Y1300+ sagas, and **both steps of Act XI Heavenly Tribulation**. Separately, **Sect Disciple (`tong_mon`)** performs *worse* than Rogue (`tan_tu`) and Clan (`gia_toc`), with `4 / 10` lives stalling permanently in Luyện Khí at `max LT 23–34` and receiving the exact same Tier-0 `"hoang"` Công Pháp despite promising `"a better công pháp"`.
- **Concrete Evidence:**
  - `production/qa/evidence/sprint5/autoplay-30lives-2026-12-10.txt:33-41`:
    - `LK→TC`: `20/26 = 77%` (target `70%` — PASS), mean odds `26.84%`, max `42.39%`.
    - `TC→KD`: `15/20 = 75%` (target `70%` — PASS), mean odds `21.68%`, max `33.89%`.
    - **`KD→NA`: `0 / 15 = 0%`** (target **`30%`** — SEVERE MISS): `101` attempts, **mean odds `4.38%`, max `7.53%`**, `0` lives reached Nguyên Anh or Hóa Thần.
    - Origin split to Trúc Cơ: `gia_toc 8/10`, `tan_tu 7/10`, **`tong_mon 5/10`** — seeds `505, 606, 909, 1010` `tong_mon` all died at age `120` in Luyện Khí with `max LT 23–34`, `0` breakthroughs, `0` trips, `home sect g1 0/2`.
  - Exact formula trace in `src/gameplay/cultivation/cultivation_rules.gd:247-287`, `assets/data/cultivation_realms.json:137-146,192`, and `assets/data/character_edges.json:26`:
    - `nguyen_anh.entry_requirement`: `pill_chance: 0.02`, **`gate_factor: 0.32`**.
    - `breakthrough.q_extras_ceiling_pp: 10` caps ALL combined Pill quality + Ngộ tính + Đạo tâm + Đạo Đồ tree + Item/Event + Great Project *Tĩnh Thất* bonuses at `+10%`.
    - `character_edges.json:26`: `breakthrough_bonus_by_gate: [18, 9, 2, 4]` — at Gate 2 (`KD→NA`), the protagonist gets only **`+2%`** (vs `+18%` at `LK→TC` and `+9%` at `TC→KD`), which `× 0.32` becomes **`+0.64%`**!
    - Maximum realistic per-attempt odds: `(0.02 + 0.10 + 0.02 + 0.04 failure_insight + 0.05 talisman) × 0.32 = 7.36%` — **and Act XI Step 1 Tribulation (`ket_dan_to_nguyen_anh`) now multiplies that further by `~0.62–0.93`!**
  - `assets/data/character_attributes.json` (`origins`): `tong_mon` has `"desc": "...a better công pháp."`, `"linh_thach": 50`, `"starting_herbs": [{"herb": "ngung_khi_thao", "qty": 1}]`, `"cong_phap_tier": "hoang"` — **identical** `"hoang"` tier to `tan_tu` (`30 LT`, `2` herbs, `+5 khi_van`) and `gia_toc` (`120 LT`, `2` herbs + 8-year `hoang_tinh_sam`). `game_session.gd:558-560` rolls `gd.cong_phap_tier_rank("hoang") == 0` for all 3 origins.
- **Root Cause & Fix Sketch:** `KD→NA` was never re-tuned after `gate_factor = 0.32` + `q_extras_ceiling_pp = 10` + Act XI Step 1 Tribulation stacked multiplicatively.
  1. Raise `character_edges.json:player.breakthrough_bonus_by_gate[2]` from `2` → `18` (and `[3]` `4` → `14`, or lift `nguyen_anh.pill_chance` `0.02` → `0.055`), targeting `~10–14%` per-attempt `Hóa Anh Đan` odds so 3–6 attempts × Step 1 Tribulation converge cleanly onto the **`30%` `KD→NA` / `20%` `NA→HT`** targets in `difficulty-targets.md`.
  2. Fulfill `tong_mon`'s stated fantasy by setting `cong_phap_tier: "huyen"` (Tier 1) or guaranteeing an authored sect-aligned starter technique + verifying why `tong_mon` autoplay skipped `mission()`/`home` upgrades on seeds `505/606/909/1010`.
  - **Cost & Effort:** `$0 in-repo` · **Effort: `S`**
- **Cross-Lane Links:** Directly corroborates `@loop-feel-auditor` (`LF-08`); `@narrative-l10n-auditor` (Act VII/VIII's 43 Nguyên Anh / Hóa Thần sagas are currently gated behind this `0%` wall).

---

### `SB-03` — `301` Dao Ways Acquisition Bottleneck: Unweighted `3 / ~270` (`1.1%`) Uniform Random Glimpses Starve Build-Matching Ways

- **Severity:** `P1`
- **Player Impact:** *Ten Thousand Daos* invested massively in **301 distinct Dao Ways** (each a ~148-node graph with 3–4 capstones), yet a player gets only **1 glimpse per realm** (`Trúc Cơ`, `Kết Đan`, `Nguyên Anh`, `Hóa Thần` = max 4 Ways per 500-year life) and is offered **3 completely unweighted uniform random Ways** out of ~270 eligible Ways (`1.1%` chance to see any desired Way!). A Sword/Ice cultivator routinely gets offered *Cooking*, *Gambling*, and *Puppetry* at Trúc Cơ, making The Way feel like pure slot-machine RNG instead of intentional buildcraft.
- **Concrete Evidence:**
  - `assets/data/dao.json` (`constants`): `dao_glimpse_realm_min: 1`, `dao_glimpses_per_realm: 1`, `dao_offer_size: 3`; only `31 / 301` Ways carry elemental `req` filters, leaving `~270–290` eligible Ways in the pool.
  - `src/gameplay/dao/dao_way.gd:1488-1496` (`roll_glimpse_offer`): when `clean_pref_ways` and `pref_cat` are empty — which is the exact call made during normal cultivation glimpses (`src/gameplay/session/game_session.gd:5570`: `roll_glimpse_offer(player, gd, seed_str, 0, [], "", slot_key)`) — it runs a **pure unweighted Fisher-Yates shuffle** over `eligible_ways(c, gd)`.
  - `assets/data/events_stories.json` references only `112 / 301` Ways by exact ID (`64` flagship multi-stage sagas + `48` incidental refs), leaving **`189 / 301` (`62.8%`) Ways** reachable *only* through this `1.1%` uniform lottery or rare `dao_slip` treasures (corroborating `@narrative-l10n-auditor` `NL-12`).
- **Root Cause & Fix Sketch:** `roll_glimpse_offer()` already supports `preferred_ways` and `preferred_category`, but normal cultivation glimpses pass empty arguments and never inspect the player's build identity.
  1. Add **affinity-slotted glimpse draws** in `DaoWay.roll_glimpse_offer()`: raise `dao_offer_size: 3 -> 5` where **2 slots** draw from Ways matching the player's equipped art tags / root elements / active Công Pháp category, **1 slot** draws from their Sect's signature Ways (`world_history` / `sects_teaching`), and **2 slots** remain wild-card discovery across all 301 Ways.
  2. Add a repeatable **Dao Comprehension / Library Study** or **1× Linh Thạch/Insight reroll** inside `WayGlimpseModal` so players pursuing a specific non-flagship Way can steer toward it deterministically.
  - **Cost & Effort:** `$0 in-repo` · **Effort: `S`**
- **Cross-Lane Links:** `@narrative-l10n-auditor` (`NL-12`), `@ui-visual-auditor` (`UV-05` `WayGlimpseModal` styling).

---

### `SB-04` — Zero Build Respec Across `7,276` Đạo Đồ Nodes, `95` Cluster Masteries (`allow_reallocate: false`), Side Trees & Ways

- **Severity:** `P1`
- **Player Impact:** In a PoE-style buildcraft game (`builds-are-the-game.md`) where a single character lives 200–500 years and discovers build-defining Named Items, Sets, Công Pháp, and Dao Ways mid-run, **every single point spent in Đạo Đồ, Side Trees, Ways, and Cluster Masteries is permanently irreversible**. Picking a Trúc Cơ Mastery or pathing toward an early weapon cluster before finding a Kết Đan signature relic bricks a player's build with zero recovery path — and wastes an obvious, lore-authentic late-game Linh Thạch sink.
- **Concrete Evidence:**
  - `assets/data/dao_do_masteries.json`: `"allow_reallocate": false`, **even though** `"reallocate_cost_lt_by_realm": [0, 500, 2000, 10000, 40000]` is already defined and full paid reallocation logic + UI already exist in `src/gameplay/dao_do/dao_do_mastery.gd:76,690` and `src/ui/dao_do/dao_do_screen.gd:1475,1792`!
  - `src/gameplay/session/game_session.gd:6900`: explicitly states `"and shared unspent point pool with zero refunds/respec"`.
  - `src/gameplay/dao_do/dao_do_tree.gd` and `src/gameplay/dao_do/side_tree.gd`: zero unallocate / refund / respec methods exist.
- **Root Cause & Fix Sketch:** Mastery reallocation was built behind a feature flag (`allow_reallocate: false`) to keep early balance runs clean and never switched on; Đạo Đồ leaf-node respec was never added.
  1. **Immediate 1-line win:** Flip `assets/data/dao_do_masteries.json` `"allow_reallocate": true` (verify `reallocate_cost_lt_by_realm` routes through `MoneyLedger.player_pay(..., "burn_respec")` so Formula H stays conserved).
  2. Add **leaf-node unallocation** (`unallocate_node(node_id)` checking graph connectivity back to the root start node via BFS) on `DaoDoTree` & `SideTree`, costing scaled Linh Thạch (e.g. `[20, 120, 800, 5000, 30000]` LT per point) or a craftable *Tẩy Mạch Đan* (Meridian Cleansing Pill) — simultaneously solving build lock-in, adding a player-controlled Linh Thạch sink (`linh-thach-money-only.md`), and deepening Alchemy payoff.
  - **Cost & Effort:** `$0 in-repo` · **Effort: `S–M`** (`S` for Masteries, `M` for Đạo Đồ BFS leaf-respec)
- **Cross-Lane Links:** `@loop-feel-auditor`, `@ui-visual-auditor` (`DaoDoScreen`), `@sensory-juice-auditor` (add refund audio cue).

---

### `SB-05` — `65` Authored Combat Arts (`part_authored`) + `3` Authored Công Pháp Are Completely Unobtainable Dead Content

- **Severity:** `P1`
- **Player Impact:** **`65 / 664` (`9.8%`)** of the game's Combat Arts — complete with hand-authored rules, custom `combat_effects`, icons, VI/EN provenance lore, and VFX/SFX recipes — can **never be obtained or cast by any player or NPC**, including exciting build-enablers like `chain-sword` (crit lowers other art CDs by 0.5s), `flare-up` (consumes 20 Fire stacks for burst), `banyan-shade` (heal refund), `burning-reply`, `cinder-cloak`, `ebb-and-flow`, `far-flash`, `bedrock-breath`, `empty-blade-feint`, and `feed-the-fire`. Likewise, `3` authored Công Pháp, `10 / 58` Đạo Đồ Keystones, `10 / 173` Sets, and the `con` (Staff) weapon base have **zero** living cast presence.
- **Concrete Evidence:**
  - Full-repo reachability scan across `assets/data/*.json` and `src/**/*.gd`:
    - `combat_library.json` has `664` arts. `105` have zero references in `items_cong_phap.json`, `items_named.json`, `combat_library.items/bases`, `crafting_talismans.json`, `dao.json`, `world_history.json`, or `tribulation_bosses.json`.
    - `40 / 105` have `source == "part_common"`, which `src/gameplay/items/item_factory.gd:120` dynamically rolls onto procedural weapons.
    - **`65 / 105` have `source == "part_authored"`**, which has **`0` hits anywhere in `src/`**! (`64` have `group == null`, `1` belongs to `thunder-in-the-rain-canon`; `25` are unaligned/phys, `13` Wood, `12` Fire, `12` Wind, `11` Earth, `9` Metal, `9` Water, `7` Ice, `7` Thunder; `18` `quick`, `15` `heavy`, `13` `seal`, `11` `heal`, `8` `ward`).
  - `items_cong_phap.json`: `19 / 269` templates have `0` cast users; `10` are generic `dia_*`/`thien_*` templates (`0` abilities), `4` (`black-ice-method`, `blood-ink-canon`, `nhat_nguyet_phan_hanh_kinh`, `painted-beams-dawn-flight`) appear in `world_scripted_events.json`, while **`3` authored multi-art Công Pháp (`formless-ruin-canon`, `khoi_minh_quang_quyet`, `north-wind-cold-light-sword`)** appear in `0` cast builds, `0` sect teachings (`sects_teaching.json`), and `0` events/quests!
  - `dao_do_map.json`: **`10 / 58` Keystones (`17.2%`)** are targeted by `0 / 1,833` living NPCs (`#2892 Ever-Burning Furnace`, `#2893 Burning Lifespan`, `#3726 Open Sky`, `#3727 No Ward`, `#4786 Autumn Harvest`, `#5507 Flowing Water`, `#6497 Bare Rack`, `#8997 Hidden Moon`, `#9006 Utmost Yin`, `#9014 Returning Wave`).
  - `combat_library.bases`: **`con` (Staff)** is the sole weapon base out of `32` with `0 / 1,833` cast users; **`10 / 173` Sets** have `0` living cast wearers with `>= 2` pieces.
- **Root Cause & Fix Sketch:** Early-development `part_authored` prototype arts were imported into `combat_library.json` (and even received Act IX lore & VFX recipes!) without ever being attached to an artifact roll pool, Công Pháp template, or sect teaching table.
  1. Wire high-synergy `part_authored` arts into: (a) Grade-3+ rolled rare artifact bonus art rolls in `ItemFactory` (`part_authored` weighted pool for rare/masterwork crafts, giving Refining a huge buildcraft payoff!), and/or (b) the `0`-ability generic `dia_*`/`thien_*` Công Pháp templates and under-served Tier-0 starters (`SB-06`).
  2. Attach `formless-ruin-canon`, `khoi_minh_quang_quyet`, and `north-wind-cold-light-sword` to `sects_teaching.json` or ruin/auction manual tables.
  3. Add a lightweight CI reachability check flagging any new art/Công Pháp with `0` acquisition paths.
  - **Cost & Effort:** `$0 in-repo` · **Effort: `M`**
- **Cross-Lane Links:** `@loop-feel-auditor` (`LF-07` early-realm 1-art starter thinness — many of these `65` orphan arts include `1–2 s` `quick` cantrips like `empty-blade-feint`, `feed-the-fire`, `chain-sword`!).

---

### `SB-06` — Combat Opening Dead-Air & Basic-Attack Dominance (`49.7%–52.4%` of Early-Realm Damage Is Vanilla Basic Pokes)

- **Severity:** `P1`
- **Player Impact:** Every fight begins with a **`2.0–4.0 s` dead-air lull** where neither cultivator casts a single Combat Art — only generic `1.0 s` physical pokes — and across the entire fight, **~50% of all damage dealt in Luyện Khí & Trúc Cơ (and `45.9%` even in Hóa Thần!) comes from untagged vanilla `basic` attacks** rather than the player's carefully built Elemental/Weapon Combat Arts. This both dulls combat spectacle and dilutes elemental/art-tag build differentiation.
- **Concrete Evidence:**
  - `native/fight_core/src/fight_engine.hpp:5800-5816` (`open()`): initializes every art slot to **full cooldown** at `t = 0` (`s.ready[i] = ms(first)` where `first = cd / (1 + opening_haste_pct/100)`), while `s.basic_ready = ms(basic_cd(s))` (`1.0 s`).
  - `native/fight_core/src/fight_engine.hpp:3258-3264`: `basic` fires every `1.0 s` independently for `1.0 + basic_coef_add` physical coefficient (whereas a typical `4–5 s` art deals `~2–3×` once every `4–5 s`!).
  - **Empirical 100-fight simulation** (`tools/design/combat_sim/engine.py`, `20` paired fights per realm from `tests/parity/compile/compile_cases.json`):
    - **R0 Luyện Khí:** median duration `16.7 s`, **`first_art` med `2.00 s` (max `4.00 s`)**, `max_art_gap` p90 `3.24 s`, **`basic_dmg_share = 49.7%`**.
    - **R1 Trúc Cơ:** median duration `41.6 s`, **`first_art` med `2.00 s` (max `4.00 s`)**, `max_art_gap` p90 `2.94 s`, **`basic_dmg_share = 52.4%`**.
    - **R2 Kết Đan:** median duration `23.3 s`, **`first_art` med `2.23 s` (max `4.00 s`)**, **`basic_dmg_share = 44.6%`**.
    - **R3 Nguyên Anh:** median duration `33.0 s`, `first_art` med `1.94 s`, `basic_dmg_share = 34.7%`.
    - **R4 Hóa Thần:** median duration `39.9 s`, `first_art` med `1.26 s`, **`basic_dmg_share = 45.9%`**.
  - Cast-wide `world_history.json` cadence check: `253 / 936` (`27.0%`) Luyện Khí cast builds have `<= 2` active arts with `min_cd >= 3.0 s` (and `67/83 = 80.7%` of Tier-0 starter Công Pháp unlock only `1` art at Layer 1 with `3.5 s` median CD, per `@loop-feel-auditor` `LF-07`).
- **Root Cause & Fix Sketch:** Starting every art at 100% remaining cooldown delays the opening exchange, while `basic_cooldown = 1.0 s` at `coef = 1.0` produces `1.0 coef/sec` DPS — rivaling or exceeding an entire suite of 3–5 s arts!
  1. **Brisker Opening (zero balance churn):** In `fight_engine.hpp:open()` (and GDScript/Python parity), start each fighter's shortest-CD active art at **`0.45×` initial CD** (or give a universal `0.8 s` opening clash window), cutting `first_art` latency from `2.0–4.0 s` to `~0.8–1.2 s` while keeping mid-fight DPS unchanged.
  2. **Re-center DPS on Build Arts (optional Phase 2 tuning):** Trim `basic_cooldown` from `1.0 s -> 1.35 s` (or `basic_coef` `1.0 -> 0.70`) while nudging baseline art coefficients `+15%` (or granting starter Công Pháp a second quick `1.5–2.0 s` Layer-1 art from `SB-05`'s orphan pool) so **Combat Arts drive `65–75%` of fight damage** while keeping median durations right in the `30–60 s` target window (verify `cast_ratings.json` Elo ordering after).
  - **Cost & Effort:** `$0 in-repo` · **Effort: `M`** (requires C++/GDScript/Python/WASM parity sync + `cast_ratings.json` refresh)
- **Cross-Lane Links:** `@loop-feel-auditor` (`LF-07` early-realm pacing & opt-in mid-fight agency), `@sensory-juice-auditor` (`SJ-08` combat rhythm audio).

---

### `SB-07` — Alchemy (`34` Pills) & `burn_pill` Have Zero Active Combat Consumable Payoff

- **Severity:** `P1`
- **Player Impact:** While Act X expanded Alchemy to `34` pills and `28` herbs, **`0 / 34` brewed Alchemy pills have real combat effects**. Unlike Talismans (which ship `3` active combat arts, `5` fight-prep offense/defense slips, and `Phù Bảo`), brewing pills serves only out-of-combat progression (`tu_vi`, breakthroughs, permanent stats, toxicity), while `burn_pill` in combat remains a placeholder debuff-smoke trigger. For an Alchemist (`Đan Sư`), the signature Xianxia fantasy of popping an emergency recovery or burst elixir mid-duel is missing — doubly painful because `LF-02` notes manual Alchemy currently lacks UI too.
- **Concrete Evidence:**
  - `assets/data/items_recipes.json` (`34` recipes): `10` `tu_vi`, `5` permanent `stat`, `5` `element_purity`, `4` `breakthrough`, `2` `dan_doc`, `2` out-of-combat `heal_pct` (`hoi_xuan_dan`, `sinh_co_tao_hoa_dan`), `2` `tam_ma`, `2` `lifespan`, `1` `purity`, `1` `dual_cleanse` — **`0` combat-wired consumables**.
  - `assets/data/combat_engine.json` `_doc`: explicitly states *"Pill smoke (2026-11-26, user: smoke only for now)... A burned pill gives its burner nothing until pills have fight effects."*
  - `native/fight_core/src/effect_runner.hpp:2729-2756` (`V_BURN_PILL`): consumes 1 charge from `s.pills_left` and applies only generic `a.n * grade` elemental debuff stacks on the foe + emits `EV_PILL_BURNED`.
  - Sprint 2C `D14` added `3` permanent equipped gear pieces (`s2c-d14-nine-turn-brass-pill-box`, `s2c-d14-ash-sealed-cooling-poultice`, `s3-d8-pill-fire-tempered-ring`) — zero brewed fight elixirs.
- **Root Cause & Fix Sketch:** Combat pill effects were intentionally deferred when `pill-smoke` was prototyped on 2026-11-26 and never circled back after Act X expanded the pill catalogue.
  1. Map `4–6` existing brewed recipes (`hoi_xuan_dan` / `sinh_co_tao_hoa_dan` → emergency HP restore when `< 40%` HP; `tu_khi_dan` / `hoang_long_dan` → Qi surge when `< 35%` Qi; `thanh_doc_dan` → cleanse debuffs; `tinh_tam_dan` → Soul shield/restore) into a **1-slot Combat Belt Pill** selectable in `FightPrepOverlay` (auto-triggered on threshold or manual if `LF-07` interactive trigger ships!), scaled by pill quality and `pill_effect_pct` (adding minor `dan_doc` post-fight as natural anti-spam cost).
  2. Keep `burn_pill` (`pill-smoke`) working seamlessly on top for Alchemist offensive builds.
  - **Cost & Effort:** `$0 in-repo` · **Effort: `M`**
- **Cross-Lane Links:** `@loop-feel-auditor` (`LF-02` Alchemy UI, `LF-07` mid-fight consumable agency).

---

### `SB-08` — Combat Formation Diagram Upgrade Costs Outpace Player Wealth by `3–5×` (Locking Multi-Node Puzzle at Level 1)

- **Severity:** `P2`
- **Player Impact:** The `50` authored Combat Formation Diagrams (`crafting_diagrams.json`) are one of the game's coolest PoE-adjacent puzzles — polarity slots (`+`/`-`/`?`) and directed cooldown `feed` links unlock as you raise a diagram from L1 → L2 → L3+. However, **raise costs are `3–5×` higher than a player's entire realm wealth**, so normal players can almost never upgrade a same-realm diagram past Level 1, leaving nodes 3–5 and feed chains permanently locked!
- **Concrete Evidence:**
  - `assets/data/crafting_diagrams.json` (`cost_lt: [160, 1200, 10000, 80000, 600000]`, `cost_growth: 2.5`) + `src/gameplay/crafting/diagrams.gd:216-218` (`cost_lt[g] * 2.5^(L-1)`):
    - **Grade 0 (Luyện Khí, `events_budgets` max `80 LT`):** L1→L2 = **`400 LT`** (`5.0×` budget), L2→L3 = **`1,000 LT`** (`12.5×`). Live 30-life autoplay Luyện Khí peak LT was **`23–172 LT`**.
    - **Grade 1 (Trúc Cơ, budget `600 LT`):** L1→L2 = **`3,000 LT`**, L2→L3 = **`7,500 LT`**. Autoplay Trúc Cơ peak LT was **`488–874 LT`**.
    - **Grade 2 (Kết Đan, budget `5,000 LT`):** L1→L2 = **`25,000 LT`**, L2→L3 = **`62,500 LT`**. Autoplay Kết Đan peak LT was **`5,801–19,883 LT`** (median `5,801 LT`).
    - **Grade 3 (Nguyên Anh, budget `40,000 LT`):** L1→L2 = **`200,000 LT`**, L2→L3 = **`500,000 LT`**.
    - **Grade 4 (Hóa Thần, budget `300,000 LT`):** L1→L2 = **`1,500,000 LT`**, L2→L3 = **`3,750,000 LT`**, and **per-fight L3 lay fuel is `30,720 LT` per single fight** (`diagrams.gd:199-212`).
- **Root Cause & Fix Sketch:** `cost_lt` starts at `2×` `events_budgets.linh_thach_max` *and* multiplies by `2.5^(level - 1)` with `level = 2` on the very first upgrade (so L1→L2 pays `2.5×` base instead of `1.0×` base!).
  1. Change `diagrams.gd:218` exponent to `level - 2` (or halve `cost_lt` to `[80, 600, 4500, 35000, 220000]` and tune `cost_growth: 2.5 -> 1.8`) so L1→L2 costs `~1.0×` realm budget (attainable mid-realm) and L2→L3 costs `~1.8×` (meaningful realm-peak sink).
  2. Dampen Grade 3–4 `fuel_growth` slightly (`1.6 -> 1.35`) so high-realm laid diagrams remain a real Linh Thạch sink without costing a small sect's treasury per duel.
  - **Cost & Effort:** `$0 in-repo` · **Effort: `S`**
- **Cross-Lane Links:** `@ui-visual-auditor` (`UV-05` `FormationBoard` empty `Plain Row` UX).

---

### `SB-09` — Buildcraft Archetype Outliers, Residual `32` Traps / `28` Understatured Elders, `12` Deferred Items & `31` Parked Records

- **Severity:** `P2`
- **Player Impact:** Post-Sprint-5 & Dec-10 Hierarchy Alignment, cast buildcraft is dramatically healthier (`0` P0/P1 lints, `trap 625 -> 32`, `0` Tier-A/B/Heroine traps), but three localized pockets remain: (1) one dominant Wood-sustain Công Pháp (`verdant-cycle-scripture`) accounts for **`33%` (`8 / 24`) of all `OVERTUNED` builds** (including `#1` Kết Đan `luc_thanh_sam` at `58,671` and `#1` Trúc Cơ `bao_nham_tinh` at `31,974`), (2) `28` `UNDERSTATURED` builds include Tier-A sect leader `on_thu_dang` and elders `uy_thanh_diem`, `trieu_huyet_y`, `tong_thuy_vu` plus `6` Luyện Khí s2 builds sitting at `-4,600..-6,217` Elo, and (3) `32` Tier-C builds remain trapped (`mean via=1.24`).
- **Concrete Evidence:**
  - Live `assign_build_levels.py` metrics (`1,833` living cast):
    - **`24` `OVERTUNED`:** `23 / 24` in `truc_co`, `1 / 24` in `ket_dan`; **`8 / 24`** use `verdant-cycle-scripture`, `3 / 24` `still-moon-tide-scripture`, `2 / 24` `mountain-heart-canon`, `2 / 24` `wild-geese-formation-canon`.
    - **`32` `trap` (all Tier-C):** `26` `truc_co`, `6` `luyen_khi`; `0` P0/P1 lints, `32/32` fail `viable_floor_ok` (`via=1.24`, `syn=3.13`), worst `nghiem_tuyet_ngan` (`-13,071.9` Elo, `0.1%` pct, `touchstone-primer`) and 3 `hundred-herb-mending-scripture` builds (`nhac_du_huong`, `ngai_bach_chi`, `phuong_kim_cham`).
    - **`28` `UNDERSTATURED`:** includes Tier-A leader `on_thu_dang` (`Vọng Triều Đường`), Tier-A elders `uy_thanh_diem`, `trieu_huyet_y`, `tong_thuy_vu`, `quan_phuc_thu`, `tong_hong_tu`, and `6` `luyen_khi s2` outliers (`luong_kien_sinh` `-6,217.8` to `do_lang_quyen` `-4,601.4`).
  - **Audit of the `12` Deferred Triage Items (`A16..E13`, `APPROVED-TRIAGE-PLAN.md`):**
    - *Worth promoting in a small Wave 2 pack (`$0 in-repo`, Data-Only/UI):* **`B8`** (Staff arts — directly activates `con`, the sole unused weapon base!), **`D13`** (Ice/Wood/Red-Sun/Blood sect de-cloning sets — reduces clone overlap across 97 builds), and **`E11`/`E13`** (3-line Battle Readout + Encounter Clock HUD polish).
    - *Keep deferred/cut (per `balance-depth.md`):* `A16`, `B11`, `C15`, `C22`, `D6`, `D7`, `E2`, `E3` (already bridged by Sprints 2–3 or high engine/stall-meta risk).
  - **Audit of the `31` Parked Multi-Fighter / Ally-Counting Records (`design/gdd/combat.md:517`, `design/gdd/effects.md:234`):**
    - Correctly parked & excluded from export per user ruling (`no-spatial-fight.md`: one side vs. one side, no ally positions). **Verdict: Keep parked** — do not unpark unless multi-fighter battles are explicitly reintroduced.
- **Root Cause & Fix Sketch:** Respecting `balance-depth.md` (*slightly OP builds are fine; don't chase balance loops*), do **not** run a global rebalance sweep. Instead, do one surgical 1-hour pass: (a) add `B8` Staff arts so `con` has active kits, (b) upgrade the `6` `-5k` Luyện Khí s2 + worst `10` Tier-A `UNDERSTATURED` elders + `3` `hundred-herb-mending-scripture` trap kits in `world_history.json`, and (c) leave `verdant-cycle-scripture` intact unless it breaks R2/R3 ordering (currently `0` cross-realm beats of next-realm `s0` median!).
  - **Cost & Effort:** `$0 in-repo` · **Effort: `S`**
- **Cross-Lane Links:** `@ui-visual-auditor` (`E11`/`E13` optional HUD follow-ups).

---

### `SB-10` — Living-World & Economy Polish: `SectPolitics` `ws == 0` War-Truce Bug, Niche Auction Liquidity (`T4 artifact 19.1%`) & `pill5` Ceiling Pin

- **Severity:** `P2`
- **Player Impact:** While the macro economy is well-conserved (`|gap| <= 4.13e-7`, `7/7` Great Sects thriving, core T2–T3 auction clearing `55.6% >= 2` bidders), three simulation seams reduce living-world vitality: (1) evenly matched sect wars deadlocked at `warscore == 0` **can never end via weariness truce**, bleeding both sects indefinitely until fortune nudges `ws != 0`, (2) **T4 rare artifacts (`19.1%` cleared, `3.1% >= 2` bidders)**, **`beast_egg` (`0.9%`)**, and **NPC `cong_phap` consignments (`0.0%`)** routinely go unsold at Great-Seat Auctions, making high-tier auctions feel barren, and (3) **`pill5` stays pinned at `2.46–2.50×` ceiling for `197 / 200` seasons**, while `Candidate #9` (`inv_frac=0.6`, `reserve_mult=8`) remains blocked only by a hardcoded test assertion.
- **Concrete Evidence:**
  - `src/gameplay/sects/sect_politics.gd:1831-1841` (`_resolve_wars`):
    ```gdscript
    elif (int(w.ws) > 0 and float(w.w_a) >= tr_a) or (int(w.ws) < 0 and float(w.w_d) >= tr_d):
        end = "truce"
    ```
    When `int(w.ws) == 0`, **every** branch (`> 0`, `< 0`, `>= thr`, `<= -thr`) evaluates `false` — even when BOTH `w.w_a >= tr_a` and `w.w_d >= tr_d`!
  - `production/qa/evidence/balance/post-mastery-balance-check-2026-12-03.md:91-107` (3-seed 200-season `world_sim.gd`):
    - `T4 artifact`: **`19.1%` (`>= 1`) / `3.1%` (`>= 2`)** across `188` lots (overall T4 `29.3%` is carried by `T4 storage` at `62.1%`).
    - `m1-macro-sink-calibration.md:143-161`: `beast_egg` **`0.9%` (`5/553`, `0% >= 2`)**, `cong_phap` NPC consign **`0.0%` (`0/50`)**, `talisman_pattern` **`14.2%` (`2.0% >= 2`)**, `insect_brood` **`22.4%` (`5.7% >= 2`)**. *(Note: `market_auctions_pool.gd:106` already properly reads `economy.json:auction.house_category_weights`, reducing niche spam from `47.3%` to `22.8%`, so the old uniform 1/8 bug is NOT re-flagged.)*
    - `pill5`: `2.459–2.500×` (`ceiling_streak_max = 197 / 200` seasons across all 3 seeds).
  - `production/qa/evidence/balance/m1-macro-sink-calibration.md:64-65`: Candidate #9 (`inv_frac=0.6`, `reserve_mult=8`) improved `AC-RE-59` to `10/10` (`12.7–23.0%`) and `AC-RE-37` to `898/900`, blocked only because `tests/unit/economy/economy_rules_test.gd:99-107` asserts live `economy.json` constants instead of an inline fixture.
- **Root Cause & Fix Sketch:**
  1. **War deadlock fix (`sect_politics.gd:1835`):** Add `or (int(w.ws) == 0 and (float(w.w_a) >= tr_a or float(w.w_d) >= tr_d))` so deadlocked stalemates conclude cleanly via truce once weariness peaks.
  2. **T4 & niche auction liquidity (`market_auctions_bidding.gd` / `market_eval.gd`):** Allow **cross-region Nguyên Anh/Hóa Thần Elders** (continent-wide for T4 lots, since only ~27 NA + 3 HT exist across 7 regions!) to bid on Great-Seat T4 artifacts, and relax Stage-1 calling gates slightly for `beast_egg`/`cong_phap` so high-rank sect elders buy them as sect-treasury/disciple gifts.
  3. **Macro polish:** Decouple `economy_rules_test.gd:99-107` onto an inline config fixture and adopt Candidate #9 (`inv_frac=0.6`, `reserve_mult=8`); verify `smoke-m1-market-economy.md:96` (`_prune_old_events` null-`"news"` guard) is clean in `world_ticker_pruning.gd`.
  - **Cost & Effort:** `$0 in-repo` · **Effort: `S`**
- **Cross-Lane Links:** `@tech-release-auditor` (`S7_money` headless perf & test fixture hygiene), `@narrative-l10n-auditor` (`NL-06` News surfacing of sect wars & auctions).

---

### `SB-11` — Companion, Mastery, Side-Tree & Abode Subsystem Depth Gaps (`0` Wild Authored Beasts, `0` Insect Stories, `0 / 95` Effect Masteries, `10` Generic Side-Trees)

- **Severity:** `P2`
- **Player Impact:** Several flagship secondary systems have rock-solid mechanics under the hood but thin **build-defining payoff** in live play:
  - **Spirit Beasts (`36` authored):** **`36 / 36` have an NPC `owner_id`** (`0` wild authored beasts to hunt/tame; `0` in Nguyên Anh/Hóa Thần) — players can only tame procedural beasts or buy eggs. Plus `FighterCompiler.compile_companions()` drops `family`/`species` metadata (`SJ-05`), silencing all 26 bespoke companion SFX stems.
  - **Spirit Insects (`8` species):** All `8` have crisp combat payloads (`creatures_linh_trung.json`), **but `0 / 8` have any dedicated story/quest/wild encounter** — players discover them only via the Sect Beast Hall starter T0 or `5–6%` Auction/Showcase RNG.
  - **Cluster Masteries (`19` groups / `95` options) & Side-Trees (`10` templates):** **`0 / 95` Mastery options grant a combat Effect** (all 95 are stat `%` or `+25%` cluster amp), and all `269` Công Pháp + `731` Named Items collapse onto just **`10` generic Side-Tree templates** (`dao_do_side_trees.json`: `12` tech bindings, `11` item bindings) competing 1-for-1 with the main Đạo Đồ's `shared_point_budget` (`side_tree.gd:123`).
  - **Cave Abode Formations (`12`):** `formations.gd:268` gates `"home"` arrays to `location_id == home_id` unless Capability 14 is held; `10 / 12` are pure cultivation/craft utility, leaving Abode arrays mostly invisible in away-from-home combat.
- **Concrete Evidence:**
  - `assets/data/world_history.json` (`beasts`): `36/36` have non-empty `owner_id` (`20` `luyen_khi`, `13` `truc_co`, `3` `ket_dan`, `0` `nguyen_anh`/`hoa_than`).
  - `assets/data/creatures_linh_trung.json` vs. `events_*.json` & `quest_templates.json`: `0 / 8` species (`thiet_khai`, `han_tam`, `huyet_sat`, `xich_diem`, `loi_cham`, `thon_linh`, `bich_doc`, `u_anh`) have dedicated insect-taming stories or quests (`u_anh` matches only as a substring in unrelated keys).
  - `assets/data/dao_do_masteries.json`: `19` groups, `95` options, `19` `cluster_amp_pct`, **`0` with `effect`**.
  - `assets/data/dao_do_side_trees.json`: `10` templates (`tech_kim/moc/thuy/hoa/tho/body/general`, `item_blade/defence/vessel`); `src/gameplay/dao_do/side_tree.gd:32-94,123-149`.
  - `src/gameplay/crafting/formations.gd:268`: `if lv <= 0 or (str(f.applies) == "home" and c.location_id != c.home_id and not c.has_capability(14)): continue`.
- **Root Cause & Fix Sketch:** These systems were built cleanly to pass M1–M3 structural ACs before Act VII–XI deepened narrative and Sprint 2–5 deepened buildcraft.
  1. Fix `FighterCompiler.compile_companions()` to preserve `family`/`species` metadata (`$0`, Effort `S`, unblocks `SJ-05`).
  2. Seed `6–8` tameable wild named Spirit Beasts (including `3` Kết Đan and `2` Nguyên Anh apex guardians in frontier landmarks) + `4–6` Spirit Insect discovery/swarm pulses in `events_templates.json` (`$0`, Effort `S–M`).
  3. Upgrade **1 signature option per Mastery group (`19 / 95`)** to grant a distinct build-defining `combat_effect` (using existing `combat_engine.json` primitives, zero C++!) so spending a rare Mastery point feels like a PoE Mastery milestone rather than another `+8%` stat line (`$0`, Effort `M`).
  4. Give Side Trees either a **free 1–2 point "Technique Mastery" sub-allowance** per mastered Công Pháp layer (so players actually explore Side Trees instead of hoarding every point for the main Đạo Đồ) or bump Side-Tree W/pt slightly above `2.58` (`$0`, Effort `S`).
  - **Cost & Effort:** `$0 in-repo` · **Effort: `M`**
- **Cross-Lane Links:** `@sensory-juice-auditor` (`SJ-05` companion SFX metadata), `@narrative-l10n-auditor` (`NL-11` Spirit Beast Tier-2 L10n & Codex backstory).

---

### `SB-12` — Build Planning & Combat Math Transparency Gaps (`L1–L5` Layer Saturation & Point-Investment Preview)

- **Severity:** `P3`
- **Player Impact:** Sprint 5's `BuildPreflightAnalyzer` (`E7–E10`) and `FightHudTelegraphs` (`E12, E14–E16`) dramatically improved override/tag/stance clarity, but players still fly blind on *Ten Thousand Daos*' core multiplicative math: **`5` offense/defense layers (`L1–L5` caps `[400, 300, 250, 150, 100]` + `L1` soft-cap at `200%`)** are invisible on the Character/Build Sheet, and hovering a node across Đạo Đồ (`1 pt`), Side Trees (`1 pt`), or a Dao Way (`2 pts`) gives no before/after stat or EHP/DPS delta preview.
- **Concrete Evidence:**
  - `assets/data/combat_engine.json` (`K.layer_caps = [400, 300, 250, 150, 100]`, `K.l1_soft = [200, 0.5]`) and `native/fight_core/src/fight_engine.hpp:5831-5844` (`m_of()`): stacking `L1` from `200% -> 240%` yields half value, whereas adding `20%` to an empty `L3`/`L4` multiplies total damage directly — yet `src/gameplay/combat/fight/build_preflight_analyzer.gd` (`1,577` lines) checks overrides, `only_tag`, clocks, and stances without exposing `L1–L5` layer saturation or `basic` vs. `art` share.
  - `src/ui/dao_do/dao_do_screen.gd`: node hover cards show raw node text without showing live `"If allocated: +X% EHP / +Y% Art DPS"` or `L1` soft-cap warnings.
- **Root Cause & Fix Sketch:** `FighterCompiler.compile()` already computes the exact `L1–L5` layer breakdown (`layers[0..4]`) in microseconds.
  1. Surface a compact **5-Layer Saturation Bar (`L1..L5` + amber marker past `L1 > 200%`)** and **Art vs. Basic DPS estimate** in `BuildPreflightStrip` (`character_window.gd`).
  2. Add a cached 1-line delta preview on `DaoDoScreen` / `WayGraphView` hover cards (especially for `2`-pt Way nodes vs. `1`-pt Đạo Đồ nodes).
  - **Cost & Effort:** `$0 in-repo` · **Effort: `M`**
- **Cross-Lane Links:** `@ui-visual-auditor` (`UV-03` Đạo Đồ search, `UV-04` hover card viewport clipping).

---

## Summary Priority & Cost Matrix

| ID | Title | Sev | Cost | Effort | Primary Files |
|---|---|---:|---|---|---|
| **SB-01** | `649` Dao Way nodes (`272/301` Ways) dead prose-only (`+0%`) | `P0` | `$0 in-repo` | `M` | `assets/data/dao.json`, `combat_effects.json`, `dao_way.gd` |
| **SB-02** | `KD→NA` `0/15` (`4.38%`) breakthrough wall + `tong_mon` stall | `P1` | `$0 in-repo` | `S` | `character_edges.json`, `cultivation_realms.json`, `character_attributes.json` |
| **SB-03** | `301` Dao Ways `3/~270` (`1.1%`) unweighted random glimpse pool | `P1` | `$0 in-repo` | `S` | `assets/data/dao.json`, `dao_way.gd`, `game_session.gd` |
| **SB-04** | Zero build respec (`allow_reallocate: false` on built Masteries + Đạo Đồ) | `P1` | `$0 in-repo` | `S–M` | `dao_do_masteries.json`, `dao_do_tree.gd`, `side_tree.gd` |
| **SB-05** | `65` `part_authored` Combat Arts + `3` Công Pháp unreachable | `P1` | `$0 in-repo` | `M` | `item_factory.gd`, `combat_library.json`, `items_cong_phap.json`, `sects_teaching.json` |
| **SB-06** | Combat `2–4 s` opening lull + `basic` = `45–52%` of all damage | `P1` | `$0 in-repo` | `M` | `native/fight_core/src/fight_engine.hpp`, `fight.gd`, `combat_engine.json` |
| **SB-07** | Alchemy `0/34` brewed pills have combat effects (`burn_pill` smoke-only) | `P1` | `$0 in-repo` | `M` | `items_recipes.json`, `effect_runner.hpp`, `fighter_compiler.gd` |
| **SB-08** | Formation Diagram raise costs `3–5×` player wealth (L1 lock) | `P2` | `$0 in-repo` | `S` | `crafting_diagrams.json`, `diagrams.gd` |
| **SB-09** | `verdant-cycle` (`8/24` OT), `32` Tier-C traps, `28` elders, `B8` Staff | `P2` | `$0 in-repo` | `S` | `world_history.json`, `combat_library.json`, `APPROVED-TRIAGE-PLAN.md` |
| **SB-10** | `SectPolitics` `ws==0` war-truce deadlock, T4/niche auctions, `pill5` | `P2` | `$0 in-repo` | `S` | `sect_politics.gd`, `market_auctions_bidding.gd`, `economy_rules_test.gd` |
| **SB-11** | `0` wild beasts, `0` insect stories, `0/95` effect masteries, `10` side-trees | `P2` | `$0 in-repo` | `M` | `fighter_compiler.gd`, `dao_do_masteries.json`, `dao_do_side_trees.json`, `world_history.json` |
| **SB-12** | Build planning `L1–L5` layer saturation & hover delta previews | `P3` | `$0 in-repo` | `M` | `build_preflight_analyzer.gd`, `build_preflight_strip.gd`, `dao_do_screen.gd` |

**Total Estimated Spend Across All 12 Findings:** **`$0 in-repo`** (zero external API spend required).
