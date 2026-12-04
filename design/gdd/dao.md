# The Way (Đạo)

> **Status**: Approved (R2 full /design-review APPROVED 2026-12-03, 0 blocking; code/data parity fixes B1/B2/R7/N2 landed 2026-12-03; review log design/gdd/reviews/dao-review-log.md)
> **Author**: user + Claude (synced 2026-12-03 against `main` `d7528ec33` & `ADR-0016`)
> **Last Updated**: 2026-12-04 (Expanded 301-Way catalogue sync across Waves 7A–19B; R2 full /design-review APPROVED 2026-12-03)
> **Last Verified**: 2026-12-04 (catalogue counts verified against `assets/data/dao.json`, `assets/data/combat_effects.json`, and `design/dao-ways/index.md`; baseline parity verified 2026-12-03 against `events_*.json`, `items_treasures.json`, `world_history.json`, `src/gameplay/dao/dao_way.gd`, and `ADR-0016`)
> **Implements Pillar**: Pillar 1 (Your Dao, Your Name), Pillar 3 (Power Is Built, Not Given), Pillar 4 (Every Season Counts); touches Pillar 5 (A World That Remembers)

## Summary

The Way (Đạo) is the system of comprehended Daos (ngộ đạo): **301 shipped Ways** across 10 categories (from the 302-Way roster in [design/dao-ways/index.md](../dao-ways/index.md); `#83` ◇ *Binh Đạo* is archived whole pending a future mass-battle extension), built from the `93` baseline Ways (Waves 1–6: 12 Wave 1 Alpha flagship Ways, 12 Wave 2 Cast flagship Ways, 69 Wave 3–6 Ways) plus `208` new Ways across Waves 7A–19B (`48,104` total nodes, `61,264` edges, `954` capstones, `5,933` entries in `assets/data/combat_effects.json`, and `1` rare Way Art). A character glimpses a Dao through organic world pulses, bespoke category lineage heritage stories, Way comprehension trials, or Way-attuned or unattuned Dao Slips (`dao_slip`), picks one from three offered (or four with a lineage `offer_bonus`), and builds its planar cluster graph (band `110–170`, default `150` nodes) with the same skill-point pool that buys Đạo Đồ Dao marks and Side-Tree ranks, at a flat `2` points a node (Locked Ruling A1, `dao_node_cost = 2`, `dao_premium = 1.0`). Each stat node carries twice a single Đạo Đồ node's W for twice the point cost (exact W/pt parity with `#10` Đạo Đồ; baseline priced mean `1.947–1.997 W/pt` vs `>= 1.86` floor), so Ways win on unique Effects, Track B/C combat rules, and build-defining capstones rather than 2× flat stat inflation. A life holds up to **4 Ways** (one glimpse per realm from Foundation Establishment), plus the sole **R15b** exception (*Phân Thân Đạo*'s capstone *The Avatar Walks*) unlocking a **5th Dao slot** at `0.5×` stat-line scaling. Core Formation+ NPCs hold at most one Dao (50% target roll on R2–R4, plus all **202** living Kết Đan+ Year-0 cast elders mapped deterministically to exact live canonical Ways: `133` Held + `69` Scripted Awakening).

> **Quick reference** — Layer: `Feature` · Priority: `Alpha → Shipped 301-Way Catalogue` · Governing ADR: `ADR-0016` (`Accepted`) · Key deps: `Spiritual Roots (Linh Căn), Đạo Đồ (#10), Character Stats (#7), Modifier System (#40), Effects System (#41), Event Engine (#23), Combat / FightCore (#21, ADR-0015), Item Database (#13, dao_slip), Localization (#34)`; soft: `Cultivation Techniques (#9), Realms & Bottlenecks (#8), Heavenly Tribulation (#22), Quests (#31), NPC Builds (#24), Living World Tick (#28)`

## Overview

The Way (Đạo) is the system of comprehended Daos (ngộ đạo): Sword, Space, Time, Yin and Yang, and 297 more shipped across **301 live Ways** (`270` open, `31` gated) in `assets/data/dao.json`. A Dao is never rolled into a character's spiritual root. Events, category lineage sanctums, Way comprehension trials, or Way-attuned or unattuned Dao Comprehension Slips (`dao_slip`) grant a glimpse of a Way, and the player builds its graph inside the 3rd `D1` tab of `DaoDoScreen` (`TAB_THE_WAY`) by spending shared Đạo Đồ skill points on stat lines, Effects (rules), Track B/C combat primitives, and capstones (keystones/enablers). Arts still come primarily from cultivation techniques (công pháp); across the 301 shipped Ways only **1** Way (`cam`, Cầm Đạo) holds a rare Way Art (*Song of Heaven's Pipes* / `song-of-heavens-pipes`).

A Dao is a specialisation the character pays for. Every node costs a flat **`dao_node_cost = 2`** from the single shared `Character.tree_points` pool (Locked Ruling A1, 2026-11-29); a stat node holds twice a single map node's W for twice the point cost (`dao_premium = 1.0`, exact W/pt parity with `#10` Đạo Đồ), so Ways earn their points through unique Effects and build-defining capstones rather than raw 2× flat stat inflation. Bought nodes are permanent (no player respec). One glimpse per realm from Foundation Establishment caps a normal life at **4 Ways**, with **Phân Thân Đạo**'s capstone *The Avatar Walks* (`R15b`) as the sole exception granting a **5th Dao slot** whose stat lines scale at `0.5×`. From Core Formation (Kết Đan), random NPCs roll at `50%` per realm (`npc_dao_chance = 0.5`) to hold one abstract Dao (`npc_dao_share = 0.25`, `power_mult = 1.330–1.333`), while Year-0 historical cast elders hold deterministic canonical Ways (`133` Held + `69` Scripted Awakening = `202` living Kết Đan+ cast on exact live Ways).

The system exists because Pillar 1 asks for distinct builds, and the Way is where the strongest build distinction lives: two lives with the same root and technique diverge by Dao, and two lives on the same Dao diverge by facet and capstone. It serves Pillar 3 (power is built by deliberate node/capstone trade-offs against Đạo Đồ and Side-Trees), Pillar 4 (points come from levels and breakthroughs, which cost seasons), and Pillar 5 (glimpses, capstone purchases, and NPC/cast Dao comprehension are written as World Database history). It also gives the 22 mutations moved out of the spiritual root (Spiritual Roots rule 16) a permanent home inside broad Ways alongside newly authored Daos.

## Player Fantasy

A Way is not given. One season — in a sudden resonance atop a spirit peak (`ev_dao_glimpse_natural_pulse`), inside an ancient weapon-tomb or star-observatory sanctum (one of 10 category lineage stories), before a blade-split dewdrop at a Way trial (`ev_dao_trial_*`), or while studying a Way-attuned or unattuned jade **Đạo Giản** (`dao_slip`) — the character glimpses something larger than a technique: the turning of the four seasons, the loneliness of a sword, the patience of an old man fishing a cold river. Three Ways (or four at a lineage sanctum) present themselves in `WayGlimpseModal`, and one is taken. From then on the player opens `The Way` tab beside the Đạo Đồ and owns a planar constellation of small truths with great capstones at its outer rims; every node costs two shared points and moves the build toward rules no ordinary Đạo Đồ land can grant — unfolding a Domain (`Vực Đạo`), locking pre-fight Vows or Laws (`Thiền Đạo`, `Thiên Đạo`), stealing an enemy's art mid-fight (`Thâu Đạo`), or walking a fifth Dao through an Avatar (`Phân Thân Đạo`).

Two lives with the same root and the same technique stop being the same person once their Ways differ, and two lives on the same Way part again at its capstones. The name a build earns (*One Sword*, *Winter Never Ends*, *Within My Domain, I Decide*) is the name the world remembers: glimpses and capstones are logged in the World Database, and 202 named Kết Đan+ elders across the continent already walk — or awaken into — their own canonical Ways.

## Detailed Design

### Core Rules

**What a Dao is**

1. **A Dao is a planar cluster graph with its own unique outline** (`assets/data/dao.json`, `schema_version: 1`, governed by `ADR-0016`).
   Each of the **301 shipped Ways** has a canonical `id` (stored in sorted ascending `id` order), Hán-Việt `name`, poetic `title` (*hiệu*), English `gloss`, `summary`, one of 10 canonical `category` IDs, `accent` hex colour, globally unique `silhouette` name (generated via `tools/design/dao/silhouette_lib.py` and compiled by `tools/design/dao/export_dao.py`), `req` (rule 5), `theme_stats` (rule 12), `facets` (exactly 5), and `110–170` nodes (default `150`; total `48,104` nodes and `61,264` edges across all 301 Ways):
   - the **start** (`start_id = 0`): one node, given free at the glimpse (`301` total);
   - **roads**: `10` travel nodes per Way leading from the start into the five facets, always stat lines (`3,010` total);
   - **five facets**: named sectors of the graph, each one face of the theme (rule 12), holding clusters of **small** stat nodes and **notable** nodes;
   - the **capstones**: the Dao's signatures, `2–6` per Way (`dao_keystone_min = 2`, `dao_keystone_max = 6`, default `5`; `954` total across 301 Ways), placed at BFS depth `>= 10` nodes (`11–14` in Waves 1–6 = `22–28` points at `dao_node_cost = 2`).

   On disk, `assets/data/dao.json` stores each Way's geometry, modifiers, and edges in compact pure-JSON packed strings (`nodes_pack`, `mods_pack`, `edges_pack`, with `node_count` and `edge_count` integrity fields) so `DataRegistry.load_dir()` passes pure-JSON validation, recursive `freeze()`, and `data.bin` snapshotting within `< 15 ms` load and `<= 4 MB` RAM at the `94-Way` `ADR-0016` design scale (`ADR-0012`, `ADR-0016`), and within the `301-Way` (`48,104` nodes) shipped envelope (`< 50 ms` JSON load+validate+freeze, `<= 16 MB` transient parse RAM). At runtime, `DaoWay` (`src/gameplay/dao/dao_way.gd`) decodes lazily into a thread-safe weak-cached CSR `PackedInt32Array` adjacency index (`< 2 ms`, `<= 0.5 MB` for 301 Ways) without mutating frozen `GameData`. Both `tools/design/dao/lint_dao.py` and `DaoWay.validate_catalog()` verify connectivity, full reachability from `start_id`, zero edge crossings, `MIN_SPACING >= 0.6`, `GRAZE_THRESHOLD >= 0.25`, unique `silhouette`, and all Formulas D1 invariants. Adding a Dao is a pure data change, never a rule change.

2. **The shipped catalogue holds 301 broad Ways across 10 categories** (expanded from the `93` Waves 1–6 Ways — Wave 1 = 12 Alpha flagship Ways, Wave 2 = 12 Cast flagship Ways, Waves 3–6 = 69 Ways — plus `208` new Ways across Waves 7A–19B). The 10 canonical `dao.json` categories are `arms` (27), `arts` (28), `companion` (16), `craft` (16), `defense` (18), `element` (33), `heaven` (33), `life` (49), `rules` (52), and `soul` (29). **`#83` ◇ Binh Đạo** (*Thiên Quân Vạn Mã*) is the sole Way from the 302-Way roster ([design/dao-ways/index.md](../dao-ways/index.md), `01`..`302`) excluded from `dao.json` and archived whole for a future mass-battle combat extension (since four of its five facets require mass-battle troops). All 22 mutations relocated from Spiritual Roots rule 16 live inside the shipped Ways (see Catalogue seed mapping), and Way metadata and Effect names/summaries ship with bilingual VI/EN Tier-2 P0 localization overlays (`assets/data/l10n/{vi,en}/{dao,combat_effects}.json`).

3. **Four node kinds** (`start`, `road`/`small`, `notable`, `capstone`):
   - **Stat line:** catalogue modifiers (Modifier System) on the stat sheet with `StatSheet.KIND_WAY` and structured Breakdown source `"The Way: <way> — <node>"`, priced in W (Formulas D1). Start carries no mods; road (`3,010`) and small nodes are always stat lines; notables split between stat notables and Effect/art notables.
   - **Effect:** one Effect record in the shared `assets/data/combat_effects.json` vocabulary (`5,933` total entries across the expanded 301-Way catalogue). `hosts`/`host_dao` validation runs on unpacked `dao.json` node records (synthesized by `DaoWay._decode_packed_way()` and checked by `lint_dao.py` and `DaoWay.validate_catalog()`). Notable Effects have tier `major` or `minor`. Capstones and `major` Effects belong to a single Way; `minor` Effects may come from a shared pool up to `dao_shared_minor_max` (`4`) per Way (`2` shared minors in Waves 1–6: *Stand Fast* on `nghich`/`tho` and *Water Takes the Shape* on `thoi`/`thuy`). A character holds a shared `minor` once: buying a pure-Effect shared `minor` already held via another Way is refused and names the owning Way; if the node also carries stat lines, the duplicate Effect is suppressed while path traversal remains allowed (`ADR-0016` Decision 2).
   - **Art (rare):** an art ID referencing `assets/data/combat_library.json` (packed in optional col-8 of `nodes_pack`), bounded by Combat rule 13 and the catalogue slot table. Across the 301 shipped Ways, **1** Way (`cam`, Cầm Đạo) carries 1 art (`song-of-heavens-pipes`, *Song of Heaven's Pipes / Thiên Lại Khúc* from `design/arts/part-dao.json`), well under `dao_art_share_max` (`20%`; `1/301 = 0.33%`) and `dao_two_art_max` (`2`). Buying a Way art adds it to `DaoWay.held_arts(c, gd)` / available combat arts without forcing a loadout slot.
   - **Capstone:** one Effect of tier `keystone` or `enabler` (`954` capstones total across 301 Ways), paid for by what its `closes` rules out (Effects System rule 14), plus optional stat lines and at most one rare modifier (`_RARE_STATS`). A character may hold multiple capstones of one Way unless they are mutually exclusive rivals (declared as symmetric intra- or cross-Way `rivals` in `dao.json`).

4. **No cap raises and no root factors.** A Dao's **stat lines** may never raise a cap that Character Stats keeps (`_FORBIDDEN_EXACT`: `resist_cap_pct`, `crit_cap_pct`, `crit_mult_cap`, `c_comp_cap`, `q_extras_ceiling_pp`, `evade_cap`, `pierce_cap`, `stack_cap`, `status_stack_cap` on stat lines, or whole-rate multipliers `cultivation_speed_mult`, `lifespan_mult`, `breakthrough_mult`, `root_mult`, `purity_mult`). Lifespan, herb growth, and alchemy follow diminishing-return curves with no clamp (Character Stats rule 14). One Dao's `cultivation_speed_pct` stat lines sum to at most `dao_rate_cap_pct` (`10.0%`; Waves 1–6 maximum **`7.20%`**). Any breakthrough chance from a Way stat line enters via `StatSheet.KIND_WAY` (`KIND_WAY != KIND_TREE`), routing cleanly into `other_breakthrough()` under the `10 pp` `q_extras_ceiling_pp` ceiling without inflating Đạo Đồ's `tree_breakthrough_k` curve. **Effects** that modify breakthrough or heart-demon odds may exceed that ceiling (each tested via bot fixtures, `AC-DAO-29`). **Cap shifts** (`R14`): a Dao holds **at most one cap-shift capstone** targeting a live Combat cap (`cooldown_min`, `soul_lockout`, crit multiplier, pierce, evade cap, etc.; retired caps like `resist_cap_pct` and `c_comp_cap` are forbidden), and at most one capstone that overwrites a layer total (`R15d`).

5. **Requirement (`req`).** A Way declares its prerequisite checked **once at the glimpse** (`DaoWay.meets_requirement()`, never re-checked after unlock):
   - `{}` (empty): **open Way** — **270** live Ways (far exceeding `dao_open_min = 6`).
   - `elements`: all named base elements at purity `>= max(dao_req_purity_min, threshold)` (`30`) — e.g., `kim`, `moc`, `thuy`, `hoa`, `tho`, `doc` (`moc >= 30`), `ngoc` (`tho >= 30`), `thai_duong` (`hoa >= 30`), `vu` (`thuy >= 30`).
   - `elements_any`: at least one named element at purity `>= 30` — `dan` (`moc >= 30` or `hoa >= 30`).
   - `elements_at_least`: at least `count` of the 5 base elements at purity `>= purity` — `ngu_hanh` (`3` base elements at `>= 30`).
   - `variants` / `variant`: owned derived variant at purity `>= 30` — `bang`, `hon_don`, `loi`, `phong`.
   - `min_base_elements` / `tech_kinds`: supported in `DaoWay.meets_requirement()` for future or custom data.
   Total gated Ways in shipped `dao.json`: **31**.

**Gaining a Dao**

6. **A glimpse opens a Dao (generic and themed pinning).** An Event Engine `"dao_glimpse"` effect (player-only; stripped from NPC resolution) or a Way-attuned or unattuned `dao_slip` treasure opens `GameSession.pending_way_glimpse` with up to `dao_offer_size` (`3`, plus any `offer_bonus` such as `+1` from Lineage Heritage sanctums) distinct eligible Ways rolled via `DaoWay.roll_glimpse_offer()` (Formulas D2, zero draws on `session.rng`):
   - **Generic glimpse:** uniform keyed Fisher–Yates over `eligible_ways` (`dao_offer:<seed>:<cid>:<realm>` or `:avatar`).
   - **Themed glimpse (`preferred_ways` / `preferred_category`):** pins matching eligible un-unlocked Ways (strictly obeying `meets_requirement()`) to the front (Card #1+) using keyed shuffle (`dao_offer_themed:<seed>:<cid>:<slot>:<theme>`) and fills remaining slots from the rest of `eligible_ways`.
   - **Blocker & resolution:** `GameSession.pending_blocker()` prioritizes `life_over -> perk_pick -> way_glimpse -> event -> mercy -> none`, blocking turn actions until resolved via `GameSession.way_pick_glimpse(way_id)`. Picking an offered `way_id` unlocks the Way with its free `start_id` node, marks the active glimpse slot key (`str(realm_index)` or `"avatar"`) used, logs one `"dao_glimpse"` WorldDB event, and re-rates the player. Declining (`way_id == ""`) spends the slot key while leaving all offered Ways eligible in future realms. If `eligible_ways` is empty, the glimpse skips cleanly without spending the allowance (`AC-DAO-17`).
   - **Allowance & Advisor:** At most `dao_glimpses_per_realm` (`1`) glimpse per realm from `dao_glimpse_realm_min` (`1`, Foundation Establishment); unused realm glimpses do not carry forward. The Advisor (`src/gameplay/session/advisor.gd`) surfaces `dao_glimpse_unused` while a realm's glimpse remains available.

7. **Points buy nodes from one shared pool.** Every Way node costs a flat **`dao_node_cost = 2`** from `Character.tree_points`, shared identically with `#10` Đạo Đồ (`1 pt/mark`) and Side-Trees (`1 pt/rank`):
   $$\text{unspent} = \text{points\_total} - \text{open\_dao\_marks} - \text{side\_tree\_points\_spent} - \text{way\_points\_spent}$$
   `SideTree.shared_point_budget()` incorporates `DaoWay.points_spent_total(c, gd)` so `D1 Points`, `GameQuery.dao_do()`, `GameQuery.side_trees()`, and `GameQuery.dao_ways()` always agree (`AC-DAO-08`). Allocation is atomic and all-or-nothing via `DaoWay.apply_allocations()` / `GameSession.way_apply(way_id, node_ids)`. There is no separate Dao currency and no study time.

8. **Order within a graph & no respec.** A node can be bought only in a glimpsed Way when it shares an edge with an already-open node (or an earlier node in the same batch; `start_id` is owned free at the glimpse). Every capstone sits at BFS shortest-path depth `>= dao_capstone_depth` (`10` nodes / `20` pts; live shipped depth is `11–14` nodes = `22–28` pts). Bought nodes are permanent and never refunded by player action; the sole refund case is idempotent load-time data migration (`DaoWay.reconcile_character()` under `SAVE_VERSION = 3`) if a future patch removes a previously bought node or Way (`AC-DAO-13`, `19`, `24`).

9. **4-Way Cap + R15b *Phân Thân* 5th Dao Slot.** On the 5-realm ladder (`0..4`), one glimpse per realm from Foundation Establishment (`1..4`) yields `BASE_MAX_WAYS = 4` Ways per life. The **sole exception** is **R15b**: opening *Phân Thân Đạo* (`phan_than`)'s capstone ***The Avatar Walks*** (*Hóa Thân Hành Thế*):
   - Raises `DaoWay.max_ways(c, gd)` from `4` to `AVATAR_MAX_WAYS = 5`.
   - Unlocks a dedicated once-per-life glimpse slot key `DaoWay.AVATAR_GLIMPSE_KEY = "avatar"` (usable once the current realm's normal glimpse is spent or once 4 Ways are held, via any glimpse event or `dao_slip`).
   - Persists the chosen 5th Way ID in `Character.avatar_way_id` (additive `SAVE_VERSION = 3` field).
   - Scales every stat-line modifier from `avatar_way_id` by **`AVATAR_STAT_SCALE = 0.5`** (`0.5×`) across all three `StatSheet` paths (`add_mods_to_sheet`, `add_mods_numeric`, `add_mods_combat`), while its Effects, capstones, and world triggers apply normally.

   **Nothing carries to a new life by default** (`R15a`). Only specific inheritance records in *Luân Hồi Đạo* and *Sư Đạo* pass a bounded legacy noted on death.

10. **Stat nodes match Đạo Đồ W/pt parity, and a facet's rules are bounded by slots.**
    - **Stat nodes (Locked Ruling A1):** At `dao_node_cost = 2` and `dao_premium = 1.0`, every small or road node targets `2.4 W ± 20%` (`1.92–2.88 W` = `1.2 W/pt`) and every stat notable targets `16.0 W ± 20%` (`12.8–19.2 W` = `8.0 W/pt`), with priced mean `>= 1.86 W/pt` (`0.72 · 1.0 · 2.58`). Every one of the 301 shipped Ways passes (Waves 1–6 baseline: `1.947–1.997 W/pt`).
    - **Facet slot table** (linted per Way and across the full catalogue):

      | Where | `major` Effects | `minor` Effects | Arts | Stat lines |
      |---|---|---|---|---|
      | Each facet (its notables) | at most 1 | at most 2 | at most 1, and only as the Dao's art | the other notables and every small node |
      | Start and roads | none | none | none | all (`start` has 0 mods) |
      | Each capstone (`2–6`) | — | — | — | one `keystone` or `enabler` Effect, plus optional stat lines and at most one rare modifier |
      | Whole Dao | at most 5 | at most 10 | **0 as a rule; 1 rarely (`cam`); 2 max named exception** | everything else |

      Across the catalogue, at most `dao_art_share_max` (`20%`; live `1/301 = 0.33%`) of Ways hold an art and at most `dao_two_art_max` (`2`; live `0`) hold two.

**NPCs and Deterministic Year-0 Cast Elders**

11. **Random NPC Way assignment & deterministic Cast Elder Ways.**
    - **Random NPCs (R2–R4, 50% target):** When an ordinary NPC is generated at `realm_index >= 2` (Core Formation+) in `BuildGenerator` or advances into a new realm `>= 2` in `WorldTicker` while `ways_unlocked.is_empty()`, `DaoWay.npc_roll_way()` seeds a deterministic local RNG with `RngUtils.stable_hash("npc_dao:%s:%s:%d" % [game_seed_str, npc_id, realm_index])` and rolls at `npc_dao_chance = 0.5`. On success, it picks uniformly from `eligible_ways` in canonical sorted ID order, stores `c.ways_unlocked = [way_id]` (at most 1 Way; never rolls again), and writes one WorldDB `"npc_dao_way"` fact (`AC-DAO-12`, `25`). Its Dao point split `P_npc` (Formulas D3) is deducted from the Đạo Đồ allocator (`map_points = points_total - P_npc`) and applied via `DaoWay.npc_power_mult()` (`1.330–1.333` at `dao_premium = 1.0`, `npc_dao_share = 0.25`) with zero per-node NPC graph state (`AC-DAO-11`, `16`).
    - **Deterministic Year-0 Cast Elder Ways (`assets/data/world_history.json` `cast_builds`, synced via `tools/design/world/sync_cast_dao.py`):** All **202** living Kết Đan+ cast elders (173 Kết Đan, 27 Nguyên Anh, 2 Hóa Thần) are mapped `100%` onto exact live canonical Ways (`0` Alpha fallbacks):
      - **133 Held at Year 0:** start with `ways_unlocked`, `canonical_dao`, and `dao_facet` populated deterministically.
      - **69 Scripted Awakenings:** start with `scripted_dao` (`way_id`, `facet`, `trigger` in `on_kd_late_or_na` / `on_na_breakthrough`, `awakened: false`) and awaken either upon reaching their authored realm/stage trigger (`DaoWay.try_awaken_scripted()` / `try_awaken_scripted_rec()`) or via their **69 bespoke playable awakening stories** (`story_dao_awaken_<key>` / `st_dao_awaken_<key>` in `assets/data/events_stories.json`) gated by `npc_has_scripted_dao` and resolved by `npc_dao_awaken`, logging one `"npc_dao_way"` WorldDB fact.

**Theme**

12. **A graph belongs to its Dao.** Every node comes from its Dao's theme: stat lines use only `theme_stats` (validated by `lint_dao.py` and `DaoWay.validate_catalog()`), capstones and `major` Effects are globally unique to one Way, shared `minor` Effects are capped at `dao_shared_minor_max` (`4`) per Way, each of the 5 facets opens a distinct build direction, and every Way uses its own unique planar silhouette. Craft and utility Daos prioritize thematic Effects and uncapped curved keys over generic combat stats.

**What the player cannot do:** buy a node in an unglimpsed Dao; buy a node not adjacent to an open node; refund a bought node; hold more than 4 Ways without *The Avatar Walks* (`R15b`, max 5); hold both sides of a rival capstone pair; buy a duplicate pure-Effect shared `minor`; or add a stat line that raises a forbidden cap or multiplies a whole rate.

---

### Track B & Track C Exotic Combat and Dao Hooks (Shipped)

All Way combat Effects execute inside the single C++17 `FightCore` engine (`ADR-0001`, `ADR-0015`, `native/fight_core/src/`) via `assets/data/combat_effects.json` and `FighterCompiler.character_build_file()` (`d["tree_effects"]` + owned Way arts) with **zero GDScript combat loops and zero engine forks**. Across the 93 shipped Ways, **358** Way Effects were upgraded onto Track B primitives (`a442752c5`) and **67** Way Effects onto Track C exotic hooks (`e9dda9427`):

- **Track B Combat Primitives (`a442752c5`):**
  - Expanded status registry (`MAXST` 32→64) with 16 data-driven statuses/curses (`eroded`, `weighed`, `heat_haze`, `blinded`, `veiled`, `fogged`, `drowned`, `rift`, `pressed`, `paralytic`, `sealed_qi`, `afraid`, `possessed`, `hooked`, `ghost_fire`, `snared`), R27/R28 `cleanse_resist`, `dur_stack`, per-dtype `sundered`, tag/dtype-filtered `status_immune`, and `status_chance`.
  - 18 combat `MOD_KEYS` (`tick_evade`, `double_block`, `convert_least_resisted`, `soul_lockout_per_art`, `untargetable`, `companion_sink`, `body_stops_chaos`/`soul`, `shield_floor`, `shield_no_wear`, `sweep_wards`, `max_hit_hp_share`, `ignore_dampen`, `immune_foe_on_hit`, `no_conditional_l5`, `escape_instant`/`sure`, `foe_layer_clip`), R11 `soul_part` `x_soul` scaling, R7/R37 `growing` counter drain, R29 `StateDef.override_element`, `STANDARD_TAGS` (+8 tags), `Profile.tags` (`has_tag.*`), `Profile.life` (`life.*`), live `divine_sense_lead`, and `design/arts/part-dao.json` (*Song of Heaven's Pipes* Way Art + `feint`/`forbidden` arts).
- **Track C Exotic Combat & Dao Hooks (`e9dda9427`):**

  | Rule / Hook | Shipped Mechanism | Hosting Ways (Live Count) |
  |---|---|---|
  | **R4 `free_slots[kind]`** | Conditional free equipment/art/pill/talisman/artifact slot exemptions inside fight loadout compilation | 9 Effects across `can_khon`, `kim`, `hoa`, `dan`, `vu`, `chuong`, `hu_thuc` |
  | **R8 `prep_choices`** | Pre-fight preparation choices with situation gating (`foreseen`, `ambush`, `blind`), `DaoWay.prep_choice_catalog()` / `available_prep_choices()`, `FightScreen` R8 selector UI, and Advisor preset | 12 prep sources: `hoang_tuyen` (`depth`, `lantern`), `thien` (`vows`), `thien_dao` (`rule`, `rewrite`), `kiep` (`trials`), `ti` (`webs`), `vuc` (`rules`), `hoang` (`decree`), `ma` (`sacrifice`), `luan_hoi` (`path`), `ky_go` (`sacrifice`) |
  | **R9 `ground_tag` / Domains** | Active combat ground-tag & *Vực Đạo* Domain rules rewriting fight conditions inside unfolded domains/landscapes | 7 Effects across `vuc` (*Domain Lord*, *Endless Domain*, *Unfold the Domain*, *Within My Domain, I Decide*) and `hoa_paint` (*Quick Sketch*, *The Painted World*, *Unroll the Landscape*) |
  | **R15b *Phân Thân* 5th Dao** | Capstone *The Avatar Walks* unlocks `max_ways = 5`, `"avatar"` glimpse slot, `Character.avatar_way_id`, and `0.5×` stat-line scaling across all 3 `StatSheet` paths | `phan_than` (*The Avatar Walks*) |
  | **R30 Art/Loadout Ops & Two Guards** | `swap_loadout` mid-fight loadout swaps; `remove_art` art sacrifice; `copy_foe_art` (`last_seen_foe_art_id`) art theft; `DaoWay.max_guards_per_art() == 2` | `luan_hoi` (2 `swap_loadout`), `ky_go` (2 `remove_art` + *Every Move Was Planned* 2 guards), `thau` (4 `copy_foe_art`) |
  | **R35 Batch Counter Ops** | `batch_grow` and `batch_decay_*` multi-stack growth/decay ticks with `merge_last` guard | `moc` (1 `batch_grow`, 1 `batch_decay`), `hoa_lac` (1 `batch_decay`) |
  | **R37 Exotic Pulse & Layer Ops** | `snap_cd_to_pulse` (rhythm cooldown snapping), `cost_over_pulse` (staggered blood cost), `body_as_L3` (body shield scaling L3), `unscoped_to_scope` (narrow obsession conversion), `leech_on_ticks` (tick life-leech) | `vu_dance` (*Keep Time*), `huyet` (*Clot*), `the` (*Flesh Made Saint*), `si` (*Forget the Self*), `ma` (*Demon Body*) |

---

### Player-Facing Dao World Content & Dao Slips (Shipped)

Implemented in `8ae685bdd` with `0` `EventDataValidator` errors/warnings and 100% VI/EN localization overlays:

1. **Event Engine Conditions (`src/gameplay/events/event_conditions.gd`):**
   - `player_has_way`: fast record-level check (`DaoWay.has_way_rec()`) supporting `way_id`, `category`, `min_count`, optional derived `state` (`glimpsed`/`keystoned`/`mastered`), and boolean `value`.
   - `player_can_glimpse_way`: checks whether the player has an open glimpse slot (current realm or R15b `"avatar"`) AND qualifies for at least one matching un-unlocked Way (`way_id` and/or `category`, via `DaoWay.can_glimpse_way()`).
   - `npc_has_scripted_dao` / `npc_dao_awaken`: drives the 69 Cast Awakening stories.
2. **Organic Glimpse Pulses:**
   - **`ev_dao_glimpse_natural_pulse`** (`assets/data/events_templates.json`): world-pulse event (`weight: 8`, `npc_capable: false`) gated on `player_can_glimpse_way`, boosted **`2.0×`** at a bottleneck (`at_bottleneck: true`) and **`1.5×`** at `peak`, `spirit_vein`, or `blessed_land`. Offers (1) gaze for a generic `dao_glimpse`, (2) channel the inspiration into `0.10–0.16` stage tu vi and `-5` tâm ma without spending the glimpse, or (3) let it pass.
   - **`ev_dao_glimpse_insight`** (`assets/data/events_cultivation.json`): cultivation-seclusion glimpse pulse (`weight: 12`, `realm_min: 1`, gated on `player_can_glimpse_way`).
3. **10 Bespoke Dao Category Lineage Heritage Stories (`assets/data/events_stories.json`):**
   One 2-stage story per canonical `dao.json` category (`story_dao_lineage_<cat>`, **20 stage events** `st_dao_lineage_<cat>_1` → `_2`): `arms`, `arts`, `companion`, `craft`, `defense`, `element`, `heaven`, `life`, `rules`, `soul`. Stage 1 discovers a category omen and builds story variable `resonance >= 1`; Stage 2 enters the lineage sanctum and offers:
   - Category-themed `dao_glimpse` (`preferred_category: <cat>`, `offer_bonus: 1`, showing up to 4 cards) gated by `player_can_glimpse_way(category)`;
   - Resonance training (`+1 tree_point`, `0.22–0.34` stage tu vi, `-6` tâm ma) gated by `player_has_way(category)`;
   - Transcribing an unattuned `dao_slip` treasure (`way_id == ""`) via a category-matched stat check across the 10 stories (`ngo_tinh` ×5, `than_hon` ×2, `dao_tam` ×2, `can_cot` ×1); or
   - Courteous departure.
4. **93 Bespoke Player Way Comprehension Trials (`assets/data/events_hooks.json`):**
   One `once_per_life`, `cooldown_seasons: 20`, `weight: 3`, `npc_capable: false` hook event per live Way (`ev_dao_trial_<way_id>`), distributed across 6 gameplay hooks (`on_arrive`: 54, `on_discover`: 16, `on_fight_end`: 9, `on_breakthrough`: 6, `on_secret_realm`: 4, `on_tribulation_end`: 4), weighted **`2.5×`** when `player_can_glimpse_way(way_id)` and **`2.0×`** when `player_has_way(way_id)`. Each trial offers:
   - Way-pinned `dao_glimpse` (`preferred_ways: [<way_id>]`) if `player_can_glimpse_way(way_id)`;
   - Deepening resonance (`+1 tree_point`, tu vi, `-6` tâm ma) if `player_has_way(way_id)`;
   - Inscribing a non-fungible Way-attuned `dao_slip` (`treasure: "dao_slip", way_id: "<way_id>"`); or
   - Modest tu vi and departure.
5. **Dao Comprehension Slips (`dao_slip` / *Đạo Giản*, `assets/data/items_treasures.json`) — Way-Attuned & Unattuned:**
   `rarity: 4`, `base_value: 800`, `effect: {"type": "dao_glimpse_slip"}`. Way Trials grant non-fungible Way-attuned slips via `ItemFactory.treasure("dao_slip", {"way_id": "<way_id>"})` with per-instance `way_id` metadata (non-fungible across Ways; validated by `EventValidator` & `EventDataValidator`), while the 10 Lineage Heritage Stories award unattuned slips (`way_id == ""`). Using a slip via `GameSession.use_item()` → `TreasureEffects._use_dao_slip()` resolves in four paths:
   - **Way-attuned (`way_id != ""`), Way not yet held & eligible to glimpse:** consumes the slip, rolls a keyed offer pinning `way_id` as Card #1 (`0` draws on `session.rng`), opens `pending_way_glimpse` (`source_event: "dao_slip:<way_id>"`), and logs a `"dao_glimpse_slip"` WorldDB event.
   - **Way-attuned (`way_id != ""`), Way already held (Dao Resonance):** consumes the slip — on the **first resonance per Way** (tracked persistently via `EventStore` flag `dao_slip_res:<way_id>`) grants **`+1` Đạo Đồ skill point** (`tree_points += 1`); on **repeat slips** of the same Way grants **`0.15 × stage_cost`** tu vi and **`-5` tâm ma**; logs a `"dao_slip_resonance"` WorldDB event.
   - **Unattuned (`way_id == ""`) & eligible to glimpse:** has no resonance branch; verifies `DaoWay.eligible_ways(c, gd)` is non-empty, consumes the slip, triggers a generic unpinned glimpse offer (`0` draws on `session.rng`), opens `pending_way_glimpse` (`source_event: "dao_slip"`), and logs a `"dao_glimpse_slip"` WorldDB event.
   - **Ineligible (Qi Refining, realm glimpse spent, Way cap reached, unmet `req` for an attuned `way_id`, or empty `eligible_ways` for an unattuned slip):** refuses cleanly with a specific reason (`realm_too_low`, `way_cap_reached`, `glimpse_already_used`, `requirement_unmet`, `no_eligible_ways`) and **keeps the slip in inventory**.

---

### States and Transitions

Each Dao is in one of four derived states for a character (`DaoWay.way_state()`). Nothing is ever lost.

| State | Becomes | When | Guard |
|---|---|---|---|
| Unknown | Glimpsed | `GameSession.way_pick_glimpse(way_id)` resolves a `dao_glimpse` event or `dao_slip` offer | `meets_requirement()` holds, Way is not already unlocked, `ways_unlocked.size() < max_ways()` (`4`, or `5` with R15b *The Avatar Walks*), and an open glimpse slot (`str(realm_index)` or `"avatar"`) exists |
| Glimpsed | Glimpsed (node bought) | `GameSession.way_apply(way_id, node_ids)` buys non-capstone node(s) | Each node shares an edge with an open or earlier-in-batch node (`start_id` is open at glimpse), `node_ids.size() * dao_node_cost <= tree_points`, and no pure-Effect duplicate shared `minor` conflict |
| Glimpsed | Keystoned | A first capstone is bought while other buyable nodes remain | Adjacent to an open node (BFS depth `>= 10` nodes / `20` pts; live `11–14` nodes = `22–28` pts) and no symmetric rival capstone is held |
| Glimpsed or Keystoned | Mastered | The last remaining non-rival buyable node is bought | Every node of the graph is open except capstones rival to held capstones (`~292–314` pts at `c = 2`, minus `2` pts per excluded rival) |
| Mastered | — | Terminal | Never lost or player-refunded. If a future data patch adds nodes, derived state reads `Keystoned` until bought (Edge Cases) |

`Keystoned` and `Mastered` are derived from `c.ways_unlocked` and `c.way_nodes_open`, never stored. **Each capstone purchased writes exactly one `"dao_capstone"` World Database event** (even when transitioning directly from `Glimpsed` to `Mastered`); buying the final non-capstone node writes none (`AC-DAO-14`). An NPC goes `Unknown → Glimpsed` via `npc_roll_way()`, Year-0 cast seeding, or `try_awaken_scripted()` with no per-node state.

### Interactions with Other Systems

All core interfaces are now **shipped and governed by `ADR-0016`** (with `ADR-0001`–`ADR-0015`).

| System | Direction | Data | Interface owner |
|---|---|---|---|
| Đạo Đồ (`#10`) & Side-Trees | in / out | Shared `Character.tree_points` pool (`SideTree.shared_point_budget()` subtracts `DaoWay.points_spent_total()`); W/pt parity target (`w̄ = 2.58`, `dao_premium = 1.0`) | Đạo Đồ (total points); this GDD / `DaoWay` (Way costs) |
| Spiritual Roots (`#6`) | in | Read-only root elements, purities, and derived variants for `meets_requirement()` (`dao_req_purity_min = 30`) | Spiritual Roots |
| Cultivation Techniques (`#9`) | in | Technique kinds for optional `req.tech_kinds` checks | Cultivation Techniques |
| Character Stats (`#7`) | out | `StatSheet` Phase 8 (`KIND_WAY`, `O(1)` empty fast-exit) across `build()`, `build_numeric()`, and `_build_combat_pre_item_into()`; structured Breakdown `"The Way: <w> — <n>"`; R15b `0.5×` scale on `avatar_way_id` | Character Stats (`ADR-0013`); `DaoWay` |
| Realms & Bottlenecks (`#8`) | in | `realm_index` for glimpse allowance (`>= 1`), ladder totals for NPC `P_npc`, and gate calibration | Realms & Bottlenecks |
| Event Engine (`#23`) | in / out | `"dao_glimpse"` effect (generic & themed `preferred_ways`/`preferred_category`/`offer_bonus`), `"npc_dao_awaken"` effect, `player_has_way`, `player_can_glimpse_way`, `npc_has_scripted_dao` conditions; 1 natural pulse, 10 lineage stories, 93 trials, 69 cast awakenings | Event Engine & `ADR-0016` |
| Item Database (`#13`) | in / out | Non-fungible Way-attuned & unattuned `dao_slip` (*Đạo Giản*, `dao_glimpse_slip`) via `ItemFactory.treasure()` & `TreasureEffects._use_dao_slip()` | Item Database & `TreasureEffects` |
| Combat / `FightCore` (`#21`, `ADR-0015`) | out | `FighterCompiler.character_build_file()` appends `DaoWay.held_effects()` to `d["tree_effects"]` and `DaoWay.held_arts()` to combat arts; Track B/C ops & R8 `PREP_CHOICES` run inside the single C++17 `FightCore` engine | Combat (`ADR-0001`, `ADR-0015`); `DaoWay` |
| Power Ratings (`ADR-0003`) | out | `RatingService.build_sig(p)` (`rating_service.gd`) fingerprints normalized `ways_unlocked`, `way_nodes_open`, and non-empty `avatar_way_id` (verified in `rating_service_test.gd`; NPC Way scaling invalidates via `ways_unlocked` + `level`); `way_apply()` / `way_pick_glimpse()` sync & re-rate | `RatingService` |
| Modifier System (`#40`) & Effects System (`#41`) | in | W pricing, scope tiers, and shared `assets/data/combat_effects.json` Effect registry (`5,933` entries) | Modifier System; Effects System |
| NPC Builds (`#24`) & Living World Tick (`#28`) | out / in | Core Formation+ 50% `npc_roll_way()`, `npc_point_split()` / `npc_power_mult()`, Year-0 202 Cast Elders (`cast_builds`), and scripted awakenings | NPC Builds & `WorldTicker` |
| World Database (`#4`) | out | `"dao_glimpse"`, `"dao_glimpse_slip"`, `"dao_slip_resonance"`, `"dao_capstone"`, and `"npc_dao_way"` facts (`Pillar 5`) | World Database |
| Save/Load (`#5`, `ADR-0011`) | out | Additive `SAVE_VERSION = 3` fields: `Character.ways_unlocked`, `way_nodes_open`, `way_glimpses_used`, `avatar_way_id`, `canonical_dao`, `dao_facet`, `scripted_dao`; `GameSession.pending_way_glimpse`; idempotent `DaoWay.reconcile_character()` refunds | Save/Load (`ADR-0011`, `ADR-0016`) |
| Localization (`#34`, `ADR-0010`) | out | 100% VI/EN Tier-2 P0 overlays (`assets/data/l10n/{vi,en}/{dao,combat_effects,events_*,items_treasures}.json`) and `Loc` UI keys | Localization |
| Guidance Layer (`#35`) & Game UI (`#37`) | out | `GameQuery.dao_ways(s)` pure-peek DTO, `DaoDoScreen` 3rd `D1` tab (`TAB_THE_WAY`), `WayGraphView`, `WayGlimpseModal`, `FightScreen` R8 prep selector, and `Advisor` hints (`dao_glimpse_unused`, marginal-gain preview, shared-minor marker, R8 preset) | Guidance Layer; Game UI (`ADR-0005`, `ADR-0006`) |

### Catalogue (Shipped: 301 Live Ways in `assets/data/dao.json`)

> **Status: 301/301 live Ways shipped** (`93` baseline Ways across Waves 1–6 + `208` new Ways across Waves 7A–19B = `301` live Ways; `270` open, `31` gated; `48,104` nodes, `61,264` edges, `954` capstones, `5,933` `assets/data/combat_effects.json` entries, `1` rare Way Art `song-of-heavens-pipes` on `cam`).
> **Rollout summary:**
> - **Waves 1–6 (93 baseline Ways):** Wave 1 (12 Alpha flagship Ways: `kiem`, `kim`, `moc`, `thuy`, `hoa`, `tho`, `loi`, `am_duong`, `thoi`, `can_khon`, `hon`, `nghich`) + Wave 2 (12 Cast flagship Ways: `bang`, `cam`, `dan`, `hoa_paint`, `hon_don`, `ky_craft`, `nhan_qua`, `thu`, `thu_keep`, `tieu_dao`, `tran_array`, `vo_vi`) + Waves 3–6 (`wave3`: 14, `wave4a`: 12, `wave4b`: 12, `wave5`: 16, `wave6`: 15 = 69 Ways).
> - **Waves 7A–19B (208 new Ways):** Expanded the shipped catalogue from `93` to `301` live Ways (`01`..`302` in [design/dao-ways/index.md](../dao-ways/index.md), with `#83` ◇ *Binh Đạo* archived).
> **Excluded / archived from the 302-Way roster:** **`#83` ◇ Binh Đạo** (*Thiên Quân Vạn Mã*) is archived whole pending a future mass-battle extension (bringing the 302-entry roster in [design/dao-ways/index.md](../dao-ways/index.md) to **301 live Ways**).
> Each Way has a unique planar silhouette (`tools/design/dao/silhouette_lib.py`) compiled by `tools/design/dao/export_dao.py` and linted by `tools/design/dao/lint_dao.py` + `DaoWay.validate_catalog()`.

#### Category Breakdown (`assets/data/dao.json` — 301 Live Ways)

Full per-Way entries (`01`..`302`) are indexed in [design/dao-ways/index.md](../dao-ways/index.md).

| Category | Live Ways | Notes |
|---|---|---|
| `arms` | 27 | Weapon, martial, and stance Daos |
| `arts` | 28 | Performance, brush, array-art, and craft-art Daos |
| `companion` | 16 | Beast, summon, and bond Daos |
| `craft` | 16 | Alchemy, refining, talisman, and array-craft Daos |
| `defense` | 18 | Ward, iron-body, and sanctuary Daos |
| `element` | 33 | Base elements, derived variants, and phenomena |
| `heaven` | 33 | Celestial, time, space, fate, and cosmic pattern Daos |
| `life` | 49 | Vitality, seasons, death, rebirth, and blood Daos |
| `rules` | 52 | Rule-bending, domain, vow, karma, and law Daos |
| `soul` | 29 | Spirit, mind, emotion, illusion, and obsession Daos |
| **Total** | **301** | **`270` open, `31` gated** (`#83` ◇ *Binh Đạo* archived) |

#### Waves 1–6 Baseline Roster (`1–94`)

> Requirements below use `dao_req_purity_min = 30`; "—" means open (`req: {}`). A † marks a Way or facet carrying a seed relocated from Spiritual Roots rule 16. Ways `95–302` (Waves 7A–19B) are catalogued in [design/dao-ways/index.md](../dao-ways/index.md).

**Heaven and Earth** (the great patterns)

| # | Way | Needs | Five facets | Capstone idea |
|---|---|---|---|---|
| 1 | **Âm Dương Đạo** · *Lưỡng Nghi* (Yin and Yang; the Two Forms) † | — | Âm (Yin: Cold, darkness)† · Dương (Yang: Fire, Light)† · Thái Cực (Taiji: balance, swapping)† · Ngày Đêm (Day and Night: alternating) · Giao Hòa (Union: paired stacks) | The two fish turn |
| 2 | **Thái Dương Đạo** · *Kim Ô* (the Great Sun; the Golden Crow) | Fire | Bình Minh (Sunrise: opening burst) · Chính Ngọ (Noon: peak mid-fight) · Liệt Nhật (Scorching Sun: Fire on Light) · Nhật Miện (Corona: aura) · Hoàng Hôn (Sunset: a last blaze) | A sun that never sets |
| 3 | **Thái Âm Đạo** · *Quảng Hàn* (the Great Moon; the Moon Palace) | — | Nguyệt Tướng (Phases: power that cycles) · Nguyệt Quang (Moonlight: Cold on Light) · Triều Tịch (Tides, with Water) · Dạ Hoa (Night Bloom) · Kính Nguyệt (Borrowed Light) | The full moon every night |
| 4 | **Ngũ Hành Đạo** · *Ngũ Hành Luân Chuyển* (the Five Phases; the Five Turning) | three or more base elements | Tương Sinh (the generating cycle) · Tương Khắc (the overcoming cycle) · Quân Bình (Balance) · Luân Chuyển (Rotation) · Hòa Hợp (Harmony: pair bonus) | All five turn as one |
| 5 | **Tứ Thời Đạo** · *Xuân Hạ Thu Đông* (the Four Seasons; Spring, Summer, Autumn, Winter) | — | Xuân (Spring: growth, healing) · Hạ (Summer: fire, burst) · Thu (Autumn: killing qi, harvest) · Đông (Winter: cold, rest) · Luân Niên (the Turning Year) | Always the right season |
| 6 | **Phong Nguyệt Đạo** · *Phong Hoa Tuyết Nguyệt* (Wind, Flowers, Snow, Moon) | — | Phong (Wind: speed) · Hoa (Flowers: grace, healing) · Tuyết (Snow: Cold, calm) · Nguyệt (Moon: Light) · Tứ Cảnh (the four beauties at once) | Beauty is the blade |
| 7 | **Hỗn Độn Đạo** · *Hồng Mông* (Primordial Chaos; the Primal Haze) | the Primordial Chaos root | Hỗn Độn (Chaos damage) · Vô Hình (Unformed: any element) · Xâm Thực (Erosion: resistance down) · Tiên Thiên (Before Heaven: insight) · Hỗn Hợp (Mixing: element stacks combined) | All five, none of them |
| 8 | **Vô Cực Đạo** · *Vô Cực Sinh Thái Cực* (the Limitless; the Limitless Gives Birth to Taiji) | — | Vô Tướng (Formless) · Vô Hạn (Unbounded growth) · Quy Nhất (Return to One) · Hư Vô (Emptiness) · Sơ Thủy (the First Breath) | Before Taiji, beyond limit |
| 9 | **Tinh Đạo** · *Tinh Hà* (River of Stars) | — | Tinh Trận (Star Arrays) · Tinh Quang (Starlight: Light) · Thiên Lý (Distance: travel, range) · Bắc Đẩu (the Dipper: guidance, fate) · Lưu Tinh (Falling Stars: bursts) | The sky is your array |
| 10 | **Thời Đạo** · *Quang Âm* (Passing Light: Time) † | — | Lão Hóa (Ageing: herbs)† · Tốc (Haste: art speed) · Ngưng (Stillness: enemy timers) · Năm Tháng (Years: lifespan) · Hồi Quang (Rewind: restore) | The fight runs on your clock |
| 11 | **Càn Khôn Đạo** · *Tụ Lý Càn Khôn* (Heaven and Earth in a Sleeve: Space; a World in a Sleeve) † | — | Thuấn Bộ (Step: escape, evade) · Tụ Lý (the Sleeve: inventory) · Liệt Không (Rift: Force damage) · Súc Địa (Folding the Earth: travel) · Phong Tỏa (Sealed Place: stops escape) | Here and there at once |
| 12 | **Mệnh Đạo** · *Thiên Cơ* (Heaven's Secret: Fortune) † | — | Tinh Tượng (Star Signs)† · Khí Vận (Fortune, cơ duyên) · Bói Toán (Divination: see events) · Định Mệnh (Destiny: counted chance) · Hung Tinh (Ill Star: curse luck) | The heavens bend |
| 13 | **Động Tĩnh Đạo** · *Tĩnh Như Xử Nữ, Động Như Thoát Thố* (Motion and Stillness; Still as a Maiden, Swift as a Fleeing Hare) | — | Động (Motion: speed, attack) · Tĩnh (Stillness: defence, regeneration) · Chuyển Thế (Switching stances) · Tĩnh Cực Sinh Động (stillness bursting into motion) · Bất Động (Unmoving) | Two stances, one master |
| 14 | **Hư Thực Đạo** · *Hư Hư Thực Thực* (Empty and Full; Empty and Full, Full and Empty) | — | Hư Chiêu (Feints) · Thực Kích (True Strikes) · Hư Ảnh (False images: evade) · Ẩn Thực (Hidden strength) · Hư Thực Tương Sinh (the empty becomes full) | Which blow was real? |

**Elements and nature**

| # | Way | Needs | Five facets | Capstone idea |
|---|---|---|---|---|
| 15 | **Kim Đạo** · *Bách Luyện* (Hundred Temperings: Metal) † | Metal | Tinh Kim (Refined Metal)† · Thối Thể (Tempered Body: block, body shield) · Lò Rèn (the Forge: artifact power) · Binh Khố (the Armoury: artifact slots) · Kim Phong (Metal Edge: Metal stacks) | The gear is the body |
| 16 | **Mộc Đạo** · *Khô Vinh* (Wither and Bloom: Wood) | Wood | Sinh Trưởng (Growth: stacks that grow) · Gai (Thorns: retaliation) · Rừng (the Forest: ground, companions) · Rễ (Roots: drain) · Khai Hoa (Blossom: bursts after growth) | The forest outlives everything |
| 17 | **Thủy Đạo** · *Nhược Thủy* (Like Water) | Water | Lưu (Flow: art chains) · Triều (Tides: rising and falling) · Uyên (the Depths: linh lực) · Vũ (Rain: healing over time) · Giang Hà (Rivers: travel) | Water wears down the mountain |
| 18 | **Hỏa Đạo** · *Phần Thiên* (Burning Heaven: Fire) † | Fire | Chân Hỏa (True Flame: Burn) · Dung Nham (Lava, with Earth)† · Đan Hỏa (Pill Fire: furnace heat)† · Tro Tàn (Ash: after the Burn) · Niết Bàn (the Phoenix Rises) | The furnace never cools |
| 19 | **Thổ Đạo** · *Bất Động Sơn* (Unmoving Mountain: Earth) † | Earth | Trọng Lực (Gravity)† · Sơn Thể (Mountain Body: block) · Địa Chấn (Earthquake: stagger) · Trần Bích (Dust Wall: Earth stacks) · Bàn Căn (Deep Roots: standing still) | Immovable |
| 20 | **Lôi Đạo** · *Cửu Thiên Lôi* (Thunder of the Nine Heavens) † | Thunder | Thiên Lôi (Heavenly Thunder: tribulation)† · Thiểm Điện (Lightning: crit, speed) · Lôi Thể (Thunder Body) · Phong Bạo (Storm, with Wind) · Tịnh Hóa (Purging: cleanse, demon-slaying) | Carry your own tribulation |
| 21 | **Phong Đạo** · *Thanh Phong* (Clear Breeze: Wind) | Wind | Cuồng Phong (Gale: art speed) · Phiêu (Drift: evade, Wind stacks) · Phong Nhận (Wind Blades: Physical cuts) · Bão Táp (Tempest, with Thunder) · Lãng Du (Wanderer: travel) | Never in one place |
| 22 | **Băng Đạo** · *Băng Tâm* (Ice Heart) | Ice | Sương Giá (Frost: Cold damage) · Băng Thể (Ice Body: shields) · Đông Kết (Freezing: slowed timers) · Băng Xuyên (Glacier: layered wards) · Tuyết Rơi (Snowfall: stealth, calm) | The world stops |
| 23 | **Vụ Đạo** · *Yên Vũ* (Misty Rain) † | Water | Màn Sương (Veil: evade, stealth)† · Hàn Vụ (Cold Mist: Ice debuff) · Mây (Clouds: travel, escape) · Sương Mai (Dew: regeneration) · Chìm (Drowning: linh lực burn) | Unseen until too late |
| 24 | **Ngọc Đạo** · *Ngọc Thanh* (Jade Purity) | Earth | Ngọc Thể (Jade Body: body shield) · Thuần Khiết (Purity: status resistance) · Khúc Xạ (Refraction: split hits) · Ngọc Giản (Jade Slips: insight) · Điêu Khắc (Carving: artifacts) | Flawless |
| 25 | **Quang Đạo** · *Quang Minh* (Radiance) | — | Quang (Radiance: Light damage) · Tịnh (Purity: cleanse) · Thự Quang (First Light: opening burst) · Hào Quang (Halo: wards) · Phán Xét (Judgement: against demons and curses) | Nothing hides |
| 26 | **Ám Đạo** · *Dạ Hành* (Night Walker) | — | Bóng Tối (Darkness: blind, accuracy down) · Ẩn (Hiding: stealth, ambush) · Thích Khách (the Assassin: first strike, crit) · Đêm Sâu (Deep Night: stronger later) · Ảnh Bộ (Shade Step: escape) | Strike from nowhere |

**Life, death and the soul**

| # | Way | Needs | Five facets | Capstone idea |
|---|---|---|---|---|
| 27 | **Sinh Tử Đạo** · *Sinh Diệt* (Arising and Passing) † | — | Sinh (Life: regeneration, healing)† · Diệt (Death: curses, withering)† · Ranh Giới (the Threshold: the Down step) · Thi Khí (Corpse Qi: drain, Corpse Rot) · Trường Sinh (Longevity) | Crossing the line both ways |
| 28 | **Luân Hồi Đạo** · *Lục Đạo Luân Hồi* (the Wheel of Rebirth; the Six Paths) † | — | Bánh Xe (the Wheel: cycling stacks) · Tiền Kiếp (Past Lives: insight) · Tái Sinh (Rebirth: survive a Down) · Vãng Sinh (Passage: soul) · Lục Đạo (the Six Paths: shifting forms) | Death is a door |
| 29 | **Nhân Quả Đạo** · *Gieo Nhân Gặt Quả* (Cause and Effect; Sow the Cause, Reap the Fruit) | — | Nghiệp (Karma: delayed payback) · Nợ (Debts: owed and called) · Báo Ứng (Retribution: retaliation) · Duyên (Affinity: bonds) · Đoạn Nhân Quả (Cutting karma: cleanse) | Every blow comes home |
| 30 | **Bỉ Ngạn Đạo** · *Bỉ Ngạn Hoa Khai* (The Other Shore; the Far-Shore Flower Blooms) | — | Bỉ Ngạn Hoa (the Spider Lily) · Độ (Crossing: escape, survival) · Vong Xuyên (River of Forgetting: curses) · Giác Ngộ (Enlightenment) · Hồng Hoa (Red Petals: bursts on a Down) | Death and awakening, one shore |
| 31 | **Hoàng Tuyền Đạo** · *Hoàng Tuyền Lộ* (the Yellow Springs; the Road to the Yellow Springs) | — | Cửu Tuyền (the Nine Springs: depth) · Di Ngôn (Last Words: last acts) · Dẫn Hồn (Leading Souls) · Hoàn Dương (Return to the Living) · Âm Thủy (Dark Water: Cold, Chaos) | One foot already below |
| 32 | **Quỷ Đạo** · *U Minh* (the Netherworld) | — | Quỷ Bộc (Ghost Servants) · Nhập Xác (Possession) · Oán Hồn (Haunting: curses after death) · Quỷ Hỏa (Ghost Fire: Soul damage) · Quỷ Môn (the Ghost Gate) | The dead fight for you |
| 33 | **Cốt Đạo** · *Bạch Cốt* (White Bones) | — | Cốt Giáp (Bone Armour) · Cốt Thương (Bone Spear: Physical) · Tủy (Marrow: regeneration) · Cốt Nô (Bone Servants) · Sọ Hộ (Skull Ward: soul) | Strength from the inside out |
| 34 | **Hồn Đạo** · *Nguyên Thần* (the Primordial Spirit: Soul) † | — | Thần Thức (Divine Sense) · Hồn Kích (Soul Strike) · Hồn Hộ (Soul Ward) · Linh Bộc (Spirit Servants) · Khôi Lỗi (Puppetry) | The body is a vessel |
| 35 | **Huyết Đạo** · *Huyết Hải* (Sea of Blood) | — | Huyết Giá (Blood Price: health-paid costs) · Xuất Huyết (Bleeding) · Huyết Thuẫn (Blood Shield) · Sinh Lực (Vitality) · Huyết Mạch (Bloodline) | Life is the only currency |
| 36 | **Thể Đạo** · *Bất Diệt Thể* (the Undying Body) | — | Đồng Bì (Bronze Skin: block) · Thiết Cốt (Iron Bones: body shield) · Ngọc Tủy (Jade Marrow: regeneration) · Cự Nhân (the Giant: vitality, căn cốt) · Không Thủ (Bare Hands: basic attack) | Flesh beats treasure |
| 37 | **Liên Đạo** · *Thanh Liên* (Blue Lotus) | — | Xuất Bùn (Out of the Mud: rise after a fall) · Tịnh Thủy (Pure Water: cleanse) · Liên Đài (the Lotus Throne: wards) · Liên Tử (Lotus Seeds: regeneration) · Hương Liên (Lotus Scent: calm) | Untouched by the mud |

**The heart**

| # | Way | Needs | Five facets | Capstone idea |
|---|---|---|---|---|
| 38 | **Tình Đạo** · *Thất Tình* (the Seven Feelings) | — | Hỷ (Joy) · Nộ (Anger: damage when hurt) · Ai (Sorrow: curses) · Ái (Love: bonds, companions) · Cụ (Fear: the enemy loses nerve) | Every feeling, mastered |
| 39 | **Vô Tình Đạo** · *Thái Thượng Vong Tình* (the Heartless Way; the Highest Forget Feeling) | — | Đoạn Tình (Cutting Ties: heart demon immunity) · Lạnh Lùng (Cold Heart: steady power) · Thái Thượng (Above Feeling: insight) · Cô Độc (Alone: no companions, more power) · Như Đá (Like Stone: statuses) | Heaven has no heart |
| 40 | **Tâm Đạo** · *Vấn Tâm* (Questioning the Heart) | — | Tâm Ma (Heart Demons: faced and turned) · Đạo Tâm (the Dao Heart) · Tự Vấn (Self-Questioning: insight) · Kiên Định (Resolve) · Minh Ngộ (Clarity) | No demon left inside |
| 41 | **Thiền Đạo** · *Minh Tâm* (the Bright Heart: Zen) | — | Tĩnh Tọa (Stillness: seclusion cultivation) · Không (Emptiness: resistance, calm) · Thệ Nguyện (Vows: power from self-restriction) · Kim Cương (Diamond Body) · Đốn Ngộ (Sudden Insight) | The mind does not move |
| 42 | **Bồ Đề Đạo** · *Bồ Đề Bản Vô Thụ* (Bodhi: Merit; Bodhi Was Never a Tree) | — | Từ Bi (Compassion: healing others) · Nghiệp Thuẫn (Karma Shield: wards) · Thiện Hạnh (Good Deeds: quests, standing) · Trừ Ma (Exorcism) · Kim Thân (the Golden Body) | Merit outweighs heaven |
| 43 | **Ma Đạo** · *Thiên Ma* (the Heavenly Demon) | — | Ma Lực (Heart Demon Power) · Huyết Tế (Blood Sacrifice) · Ma Hóa (Corruption: Chaos) · Cấm Thuật (Forbidden Arts) · Ma Thân (Demon Body) | Embrace the demon |
| 44 | **Sát Đạo** · *Tu La* (the Asura Way) | — | Sát Ý (Killing Intent: fear, damage) · Chiến Liên (Battle Streak) · Đao Phủ (the Executioner: low-health enemies) · Huyết Hải Tu La (with the Sea of Blood) · Lãnh Huyết (Cold Blood: heart demon control) | A thousand deaths behind you |
| 45 | **Hồng Trần Đạo** · *Vạn Trượng Hồng Trần* (Red Dust; Ten Thousand Fathoms of Red Dust) | — | Thế Gian (the Mortal World: standing, prices) · Duyên Phận (Bonds) · Thất Khổ (the Sorrows: insight from loss) · Phàm Tâm (a Mortal Heart: heart demon) · Hồng Trần Luyện Tâm (tempered by the world) | Cultivated among mortals |
| 46 | **Mộng Đạo** · *Hồ Điệp Mộng* (the Butterfly Dream) | — | Mộng (Dream: rest, insight) · Hồ Điệp (the Butterfly: evade) · Thực Mộng (Dream into Real: swap) · Mộng Cảnh (Dreamscape: ground) · Tỉnh (Waking: cleanse) | Which one is dreaming? |
| 47 | **Huyễn Đạo** · *Kính Hoa Thủy Nguyệt* (Flowers in a Mirror, Moon in Water: Illusion) † | — | Ảo Ảnh (Mirage: evade) · Gương (the Mirror: reflect) · Tâm Ma Ảo (Heart Demons both ways) · Bụi Trần (Dust: the proposed Dust Đạo) · Thủy Nguyệt (the Moon in Water: false targets) | The enemy fights a dream |
| 48 | **Mị Đạo** · *Khuynh Thành* (City-Toppling Beauty: Charm) | — | Mị Lực (Allure) · Thuyết Phục (Persuasion: prices, standing) · Mê Hoặc (Enthral: the enemy hesitates) · Hồ Hỏa (Fox Fire) · ◇ Ngưỡng Mộ (Admirers: followers) | No one will strike you |
| 49 | **Nhẫn Đạo** · *Nhẫn Nhất Thời, Phong Bình Lãng Tĩnh* (Forbearance; Endure a Moment, and Wind and Waves Fall Still) | — | Kiên Nhẫn (Patience: stronger the longer the fight) · Chịu Đựng (Bear It: damage taken to power) · Ý Chí (Iron Will) · Tử Thủ (Last Stand) · Âm Ỉ (Slow Burn: regeneration) | Whoever lasts, wins |
| 50 | **Tiêu Dao Đạo** · *Tiêu Dao Du* (Free Wandering; Free and Easy Wandering) | — | Vô Môn (No Sect) · Vân Hạc (Clouds and Cranes: travel) · Kỳ Ngộ (Chance Meetings) · Tự Tại (a Carefree Heart) · Thoát (Escape) | Bound by nothing |
| 51 | **Hoa Đạo** · *Lạc Hoa* (Falling Petals) | — | Hữu Ý (Petals with intent: grace) · Lưu Thủy Vô Tình (Water without intent: indifference) · Hoa Vũ (Petal Rain: many hits) · Tàn Hoa (Fading: decaying bursts) · Hương Tàn (Lingering Scent: after-effects) | Beautiful because it falls |

**Arms**

| # | Way | Needs | Five facets | Capstone idea |
|---|---|---|---|---|
| 52 | **Kiếm Đạo** · *Kiếm Tâm Thông Minh* (the Sword; a Sword Heart, Clear and Bright) † | — | Kiếm Ý (Sword Intent: crit, pierce) · Phi Kiếm (Flying Swords) · Kiếm Thể (Edge Body: Physical thể tu) · Hàn Phong (Cold Edge) · Kiếm Tâm (Sword Heart: thần thức) | Shipped (`kiem`, 158n, 6 capstones): Nhất Kiếm, Vạn Kiếm Quy Tông, Báo Chiêu, Đông Bất Tận, Tâm Bất Động, Thân Tức Kiếm |
| 53 | **Đao Đạo** · *Cuồng Đao* (the Mad Saber) | — | Trọng Đao (Heavy Saber) · Hoành Tảo (Sweeping Cut) · Đao Ý (Saber Intent) · Huyết Đao (Blood Saber) · Hồi Đao (Return Stroke: counters) | One cut splits the sky (`dao_arm`, 149n) |
| 54 | **Thương Đạo** · *Phá Quân* (the Army-Breaker: Spear) | — | Xuyên Thấu (Piercing) · Trường Thương (Reach: first strike) · Xung Phong (Charge) · Thương Trận (Spear Wall: counters) · Long Thương (Dragon Spear: combos) | The point goes through (`thuong`, 149n) |
| 55 | **Xạ Đạo** · *Xạ Nhật* (Shooting the Suns: Bow) | — | Viễn Xạ (Long Shot) · Tiễn Vũ (Rain of Arrows) · Ưng Nhãn (Hawk's Eye: crit, accuracy) · Linh Tiễn (Spirit Arrows) · Truy Tung (Tracking: hunts, creatures; from Hunting) | Never a miss (`xa`, 150n) |
| 56 | **Chưởng Đạo** · *Thiên Thủ* (a Thousand Hands: Palm) | — | Trọng Chưởng (Heavy Palm: Force) · Chưởng Phong (Palm Wind) · Nội Kình (Inner Strike: through wards) · Hỏa Chưởng (Burning Palm) · Thiên Chưởng (a Thousand Palms: many hits) | One palm, a mountain falls |
| 57 | **Ấn Đạo** · *Pháp Ấn* (Dharma Seals) | — | Ấn Liên (Seal Chains: combos) · Phược Ấn (Binding Seals) · Thiên Ấn (Heaven Seals: big slow arts) · Khoái Ấn (Quick Seals) · Hộ Ấn (Seal Wards) | A seal for every answer |
| 58 | **Vũ Đạo** · *Nghê Thường* (the Rainbow Robe: Dance) | — | Tiết Tấu (Rhythm: art timing) · Xoay (Spin: several targets) · Uyển Chuyển (Grace: evade) · Kiếm Vũ (Sword Dance) · ◇ Hội (Festival: allies' power) | The fight is a dance |
| 59 | **Diệt Đạo** · *Tịch Diệt* (Silent Extinction: Destruction) † | — | Hủy Hoại (Ruin: more damage)† · Phá Giáp (Shatter: resistance shred) · Diệt Tuyệt (Annihilation: Chaos) · Sụp Đổ (Collapse: overkill) · Tai Kiếp (Calamity: self-cost) | Nothing is left standing |
| 60 | **Phệ Đạo** · *Thôn Thiên* (Swallowing Heaven) | — | Thôn (Swallow: drain linh lực) · Hóa (Digest: gains from kills) · Đói (Hunger: stacking need) · Nuốt Đan (Consume Pills: toxicity into power) · Hắc Khẩu (the Maw: soul drain) | Everything is food |
| 61 | **Trấn Đạo** · *Trấn Thiên* (Suppressing Heaven: Sealing) | — | Phong Thuật (Seal Arts: silence) · Khóa Khí (Seal Qi) · Trấn Thú (Seal Beasts) · Lao Ngục (Prison: stop escape) · Tự Phong (Self-Seal: stored power) | Nothing moves without leave |
| 62 | **Độc Đạo** · *Vạn Độc* (Ten Thousand Poisons) † | Wood | Nọc (Venom: Poison stacks)† · Đan Độc (Pill Toxin) · Cổ (Gu: poison beasts) · Ôn Dịch (Plague: statuses spread; from Plague) · Giải Độc (Antidote: cleanse) | Your blood is poison |

**Arts and crafts**

| # | Way | Needs | Five facets | Capstone idea |
|---|---|---|---|---|
| 63 | **Kỹ Đạo** · *Thiên Công* (Heaven's Craftsmanship) | — | Luyện Khí (Refining: artifacts) · Họa Phù (the Talisman Brush) · Khôi Lỗi Thuật (Puppets) · Chế Trận (Formation Making) · Giám Bảo (Appraisal: quality; spirit stones as payment, from Wealth) | Everything carried is self-made |
| 64 | **Đan Đạo** · *Cửu Chuyển* (the Nine Turnings: Pill) † | Wood or Fire | Đan Lô (the Furnace) · Linh Điền (Spirit Fields)† · Hàn Đan (Cold Pill) · Linh Thiện (Spirit Food: buffs; from Cuisine) · Y Đạo (Medicine: healing) | Every pill is perfect |
| 65 | **Trận Đạo** · *Phong Thủy* (Wind and Water: Geomancy) † | — | Trận Pháp (Arrays)† · Linh Mạch (Spirit Veins) · Phù Lục (Talismans) · Hộ Trận (Ward Arrays) · Động Phủ (the Cave Dwelling: home ground) | A formation within the body |
| 66 | **Họa Đạo** · *Thi Họa* (Poetry and Painting) | — | Mặc Thú (Ink Beasts: summons) · Sơn Thủy (Landscape: ground) · Chân Dung (Portrait: copies) · Bút Pháp (Brushstroke: combos) · Thi Quyển (the Living Scroll: stored arts) | What is drawn becomes real |
| 67 | **Cầm Đạo** · *Thiên Lại* (the Pipes of Heaven: Music) | — | Cầm (the Zither: Force, soul) · Chiến Cổ (the War Drum: companions) · Tiêu (the Flute: calm) · Cộng Hưởng (Resonance: stacking hits) · Vô Thanh (Silence: stops enemy arts) | The song decides the fight (`cam`, 147n; sole shipped Way Art `song-of-heavens-pipes`) |
| 68 | **Kỳ Đạo** · *Nhất Cục Thiên Hạ* (the Way of Go; the World in One Game) | — | Tiên Tri (Foresight: guards, slot order) · Bố Cục (the Opening: art order) · Hư Chiêu Kỳ (Feints, counters) · Khí Tử (Sacrifice: give up to gain) · Tàn Cục (Endgame: late-fight power) | Every move was planned |
| 69 | **Tửu Đạo** · *Túy Tiên* (the Drunken Immortal) | — | Túy Quyền (Drunken Fist: erratic evade) · Ủ Rượu (Brewing: spirit wine) · Hỏa Tửu (Fire Wine) · Cuồng Hoan (Revelry: heart demon down) · Say Mèm (Hangover: cost for power) | Drunk is enlightened |
| 70 | **Ti Đạo** · *Hồng Tuyến* (the Red Thread) | — | Sợi Duyên (Fate Threads) · Trói (Binding: slowing) · Mạng Nhện (the Web: traps) · Dây Rối (Puppet Strings) · Thiên Y (Silk Armour) | Every thread leads to you |
| 71 | **Điếu Đạo** · *Hàn Giang Độc Điếu* (Lone Angler on the Cold River) | — | Chờ (Patience: waiting gains) · Mồi (the Lure: draw enemies, events) · Phúc Thủy (Fortune of the Water) · Câu Móc (Line and Hook: pull, stop escape) · Hồ Lặng (the Calm Lake: heart demon) | The fish comes to the hook |
| 72 | **Thâu Đạo** · *Diệu Thủ* (the Wondrous Hand) | — | Trộm Bảo (Steal Treasures) · Trộm Khí (Steal Qi) · Trộm Thuật (Steal Arts) · Khoái Thủ (Quick Hands) · Biến Mất (Vanish) | Whatever they have is yours |

**Beasts and changes**

| # | Way | Needs | Five facets | Capstone idea |
|---|---|---|---|---|
| 73 | **Thú Đạo** · *Bách Thú* (a Hundred Beasts) | — | Linh Khế (Spirit Bond: loyalty, companion share) · Bầy (the Pack) · Thú Thể (Beast Body: borrowed traits) · ◇ Tọa Kỵ (Mounts) · Săn (the Hunt: creatures, materials; from Hunting) | One heart in many bodies |
| 74 | **Long Đạo** · *Chân Long* (the True Dragon) | — | Long Huyết (Dragon Blood: vitality) · Long Lân (Scales: shields) · Long Ngâm (the Roar: fear, silence) · Long Tàng (the Hoard: treasures) · Hô Vũ (Rain-Calling: Water, Lightning) | The dragon wakes |
| 75 | **Hóa Đạo** · *Vạn Hóa* (Ten Thousand Changes) | — | Thú Hình (Beast Forms) · Cự Hình (Giant Form) · Tiểu Hình (Small Form: evade, stealth) · Nguyên Tố Hình (Elemental Form) · Biến Hóa (switching forms mid-fight) | Any shape, any answer |
| 76 | **Phân Thân Đạo** · *Nhất Khí Hóa Tam* (One Breath, Three Bodies) | — | Phân Thân (Split Self: a clone fights) · Kính Ảnh (Mirror Images: evade) · Hóa Thân (an Avatar Body) · Đồng Tâm (Shared Mind: thần thức) · Thiên Thủ Phân Thân (Many Hands: art slots, rare) | There are three of you (`phan_than`, 147n; R15b capstone *The Avatar Walks* unlocks 5th Dao slot at `0.5×` stat lines) |

**People and the world**

| # | Way | Needs | Five facets | Capstone idea |
|---|---|---|---|---|
| 77 | **Hiếu Đạo** · *Ẩm Thủy Tư Nguyên* (Filial Piety; Drinking Water, Remember the Source) | — | Tổ Tiên (Ancestors) · ◇ Gia Tộc (Family) · Trung Môn (Sect Loyalty) · Truyền Thừa (Inheritance) · Báo Ân (Repaying Kindness) | ◇ The lineage fights beside you (archived; a lineage-blessing capstone instead) |
| 78 | **Nho Đạo** · *Hạo Nhiên* (Vast Righteousness) | — | Chính Khí (Righteous Qi) · Thư Pháp (Calligraphy: written arts) · Lễ (Rites: order, buffs) · Học (Learning: comprehension) · Ngôn Linh (Words of Power: silence, command) | The pen cuts deeper |
| 79 | **Thệ Đạo** · *Thiên Thệ* (Oath to Heaven) | — | Tự Thệ (Self-Oaths: closed options for power) · Khế Ước (Contracts) · Thiên Chứng (Heaven as Witness) · Kết Nghĩa (Sworn Bonds) · Nợ Ân (Debts) | A word is law |
| 80 | **Sư Đạo** · *Truyền Đăng* (Passing the Lamp) | — | ◇ Đệ Tử (Disciples who fight) · Giảng Đạo (Teaching: insight) · Đạo Thống (the Lineage of Arts) · Chỉ Điểm (Guidance: others' breakthroughs) · Di Sản (Legacy) | The student surpasses you |
| 81 | **Hiệp Đạo** · *Hiệp Cốt* (Bones of a Hero) | — | Chính Nghĩa (Justice) · Phù Nhược (Protecting the Weak) · Du Hiệp (Wandering Hero: quests) · Quyết Đấu (the Duel) · Danh Tiếng (Reputation) | Righteousness answers |
| 82 | **Hoàng Đạo** · *Nhân Hoàng* (Emperor of Men) | — | Uy Nghiêm (Authority: aura, fear) · ◇ Thần Dân (Followers) · Thánh Chỉ (Decrees) · Cống Phẩm (Tribute) · Long Ỷ (the Throne: home ground) | All under heaven |
| 83 | ◇ **Binh Đạo** (archived whole: mass battle) · *Thiên Quân Vạn Mã* (a Thousand Troops, Ten Thousand Horses) | — | Binh Sĩ (Troops: mass battle) · Chiến Trận (Battle Formations) · Thống Soái (Generalship) · Công Thành (Siege) · Lương Thảo (Supply) | The army is one body |
| 84 | **Thủ Đạo** · *Thủ Hộ* (the Keeper) | — | Thuẫn Tường (Shield Wall) · ◇ Hộ Vệ (Protector: allies) · ◇ Khiêu Khích (Taunt) · Canh Giữ (Vigil: late-fight defence) · Bất Khuất (Unbroken) | Nothing passes you |

**Ways that change the rules** (user request 2026-11-10: "any other cool đạo concepts"; the rule-changers chosen)

| # | Way | Needs | Five facets | Capstone idea |
|---|---|---|---|---|
| 85 | **Nghịch Đạo** · *Nghịch Thiên Cải Mệnh* (Defy Heaven, Change Fate) | — | Nghịch Cảnh (Against the Odds: stronger when behind on health) · Vượt Cấp (Fighting Upward: against higher realms) · Nghịch Kiếp (Defying Tribulation) · Bất Phục (Unyielding: survive a Down) · Cải Mệnh (Rewriting Fate: rerolled odds) | The weaker you are, the harder you strike |
| 86 | **Thiên Đạo** · *Thiên Đạo Vô Thân* (Heaven Has No Favourites) | — | Thiên Quy (Heaven's Rules: limits on the enemy) · Công Bằng (Impartial: both sides capped alike) · Thiên Phạt (Heaven's Punishment: against rule-breakers, demons) · Pháp Tắc (Laws: rule-change Effects) · Thay Trời (Acting for Heaven) | You are the law in this fight |
| 87 | **Kiếp Đạo** · *Độ Kiếp* (Crossing the Calamity) | — | Tự Chuốc (Courting Disaster: self-imposed trials) · Hiểm Phá (Risky Breakthroughs) · Kiếp Hậu (After the Calamity: gains from surviving) · Kiếp Khí (Calamity Qi: tribulation as fuel) · Vạn Kiếp (Ten Thousand Trials: stacks per survival) | Every calamity makes you stronger |
| 88 | **Đại Đạo** · *Đại Đạo Chí Giản* (The Great Way Is Simple) | — | Giản (Simplicity: power per empty slot) · Nhất (The One: one art, one ward) · Bỏ (Letting Go: fewer pieces, stronger ones) · Quy Chân (Return to the True) · Vô Chiêu (No Forms: the basic attack grows) | Less is everything |
| 89 | **Vô Vi Đạo** · *Vô Vi Nhi Trị* (Rule by Not Acting) | — | Bất Động Thủ (Not Striking: power while idle) · Tự Nhiên (Let It Happen: wards and ticks do the work) · Thuận (Yielding: counters) · Thủ Nhu (Keeping Soft: damage taken softened) · Vô Vi Tâm (the Non-Acting Heart) | It wins without moving |
| 90 | **Si Đạo** · *Si* (Obsession) | — | Nhất Niệm (One Thought: one tag, very deep) · Si Mê (Infatuation: stacking focus) · Quên Mình (Self-Forgetting: other stats ignored) · Điên (Madness: heart demon as fuel) · Tuyệt Kỹ (the Peerless Art) | Master of one thing, nothing else |
| 91 | **Hận Đạo** · *Hận Hải Nan Điền* (A Sea of Hatred No One Can Fill) | — | Kẻ Thù (the Nemesis: a sworn enemy from the World Database) · Báo Thù (Vengeance: power against those who wronged you) · Ghi Hận (Grudges: marked foes) · Huyết Thệ (Blood Oath) · Hận Ý (Hatred as qi) | The world remembers, and so do you |
| 92 | **Cô Đạo** · *Thiên Sát Cô Tinh* (the Lone Star of Calamity) | — | Độc Hành (Walking Alone: no companions) · Vô Môn Phái (No Sect) · Cô Tinh (the Lone Star: more power the fewer companions travel with you) · ◇ Khắc Thân (Bringing Misfortune: allies weaken, you rise) · Lạnh (Coldness: heart demon) | Alone under heaven |
| 93 | **Vực Đạo** · *Lĩnh Vực* (Domain) | — | Triển Vực (Unfolding: a domain opens mid-fight) · Vực Quy (Domain Rules: rewrites fight rules inside it) · Vực Áp (Domain Pressure: enemy slowed) · Vực Hộ (Domain Ward) · Vực Thần (Domain Lord: your own ground everywhere) | Within my domain, I decide |
| 94 | **Thần Đạo** · *Hương Hỏa Thành Thần* (A God Made of Incense Smoke) | — | ◇ Tín Đồ (Followers: faith from the world) · Hương Hỏa (Incense: faith as power) · Miếu (Shrines: home ground) · Thần Uy (Divine Majesty: fear, aura) · Hiển Linh (Manifestation: answering prayers, events) | Worshipped, therefore mighty |

**Seed mapping.** Lava, Pill Fire → Hỏa Đạo; Gravity → Thổ Đạo; Life, Death → Sinh Tử Đạo; Poison → Độc Đạo;
Mist → Vụ Đạo; Sword → Kiếm Đạo; Heavenly Thunder → Lôi Đạo; Destruction → Diệt Đạo; Spirit Farming → Đan Đạo;
Refined Metal → Kim Đạo; Array → Trận Đạo; Soul → Hồn Đạo; Illusion → Huyễn Đạo; Stars → Mệnh Đạo;
Space → Càn Khôn; Yin, Yang, Taiji → Âm Dương; Reincarnation → Luân Hồi; Time → Thời Đạo. The proposed Dust,
Talisman and Cold Pill Daos from the root build catalogue are facets (Huyễn Đạo, Trận Đạo, Đan Đạo).

**Folded in the romantic pass:** Wealth (spirit stones as payment → Kỹ Đạo's Giám Bảo), Plague (→ Độc Đạo's
Ôn Dịch), Hunting (→ Thú Đạo's Săn and Xạ Đạo's Truy Tung), Cuisine (→ Đan Đạo's Linh Thiện). Emotion split into
Tình Đạo and Vô Tình.

**Archived for future extensions (◇; user decision 2026-11-10, review D-03).** Combat is one fighter plus attached
companions; it has no allies, party, mounts, disciples, troops, taunt or world followers, and Effects System rule 5
has nothing to read them. The facets marked ◇ were replaced with solo/companion-compatible facets when authored across
Waves 2–6 (while remaining recorded in Combat's future multi-fighter plans). **`#83` ◇ Binh Đạo** is archived whole and
excluded from `assets/data/dao.json`, since four of its five facets require mass-battle troops — leaving **301 live Ways** across the 302-Way roster.
*Thần Đạo* (`than`) was authored onto shrines, faith-as-aura, and manifestation mechanics without needing party allies.

**Shipped roster notes:**
- All weapon form tags (`saber`, `spear`, `bow`, plus Track B's 8 additional `STANDARD_TAGS`) are live in `FightCore`, so `#53` *Đao Đạo* (`dao_arm`), `#54` *Thương Đạo* (`thuong`), and `#55` *Xạ Đạo* (`xa`) ship as open Ways with zero blockers.
- All 301 Ways maintain distinct `theme_stats`, unique `silhouette` geometry, and globally unique `major` Effects and capstones, verified by `lint_dao.py --check --selftest` and `DaoWay.validate_catalog()` (`0` errors).

## Formulas

Stat lines are priced with the Đạo Đồ's weights (its Formulas F1, in W: 1 W is the value of +1 % attack). All formulas below are implemented in `src/gameplay/dao/dao_way.gd` and validated against the 301 shipped Ways in `assets/data/dao.json` (`lint_dao.py --check --selftest` and `DaoWay.validate_catalog()`).

### D1. A Dao's cost, value, and R15b Avatar scaling

The `dao_node_value` formula is defined as:

`cost(n) = c` ; `W_small = m · c · s` ; `W_notable = m · c · b` ; `C_dao = c · (N − 1)` ; `effective_stat(w, v) = (0.5 · v if w == avatar_way_id else v)`

and a 5-part automated data lint on every Dao (`tools/design/dao/lint_dao.py` and `DaoWay.validate_catalog()`), calibrated under Locked Ruling A1 (`c = 2`, `m = 1.0`, exact W/pt parity with Đạo Đồ `#10`):
1. **size and shape:** `110 ≤ N ≤ 170` (total `44,599` nodes / `60,251` edges across 301 Ways, `147–151` nodes per Way under the unified `V3 Winged Sword-Crest` `upward_fan` layout in `pattern_lib.build_v3_upward_fan()`, preserving each Way's unique `silhouette` key and authored facets/Effects/Capstones); connected and fully reachable from `start_id`; zero edge crossings, `MIN_SPACING ≥ 0.6`, `GRAZE_THRESHOLD ≥ 0.25`, globally unique `silhouette`; each facet's clusters lie in its sector; every capstone's BFS depth from start holds at least `dao_capstone_depth` (`10` nodes = `20` pts; Waves 1–6 range **`11–14` nodes = `22–28` pts**); each Way holds `2–6` capstones (live total **`954`** capstones).
2. **each stat node:** a small or road node is `(1 ± t) · W_small` (`1.92–2.88 W`) and a stat notable is `(1 ± t) · W_notable` (`12.8–19.2 W`), with `t = dao_node_tol = 0.2`, so no node is a trap or a jackpot. Capstones' optional stat lines are not held to a band.
3. **the mean:** the W per point over the Dao's priced nodes (`W_node / c`) is at least `0.72 · m · w̄` (`1.86 W/pt` at `m = 1.0`, `w̄ = 2.58`), implying `≥ 9.7%` stat notables among priced nodes. All 301 shipped Ways pass (Waves 1–6 baseline priced means **`1.947–1.997 W/pt`**).
4. **the slot table** (rule 10): Effects and arts sit only on notables; per facet at most `1` `major` and `2` `minor` Effects (an art's rider counts as one); per Dao at most `1` art (or `2` if named an exception); across the catalogue at most `dao_art_share_max` (`20%`; live **`1/301 = 0.33%`** — `cam`'s `song-of-heavens-pipes`) hold an art and at most `dao_two_art_max` (`2`; live **`0`**) hold two; start and road nodes are stat lines only (`start` has 0 mods); each capstone is one `keystone` or `enabler` Effect (`954` capstones total) and at most one rare modifier (`_RARE_STATS`), with symmetric intra- and cross-Way rival pairs; capstones and `major` Effects are unique to one Way, and shared `minor` Effects are capped at `dao_shared_minor_max` (`4`) per Way.
5. **the rate cap:** one Dao's `cultivation_speed_pct` lines sum to at most `dao_rate_cap_pct` (`10.0%`, worth `22 W`; Waves 1–6 maximum is **`7.20%`**). Curved keys (`alchemy_success`, `herb_growth_pct`, `lifespan`) pass through Character Stats rule 14's diminishing-return curves with no per-key lint cap.

**R15b Avatar 5th Dao stat scaling:** When a character unlocks a 5th Way via *Phân Thân Đạo*'s capstone *The Avatar Walks* (`c.avatar_way_id != ""`), every stat-line modifier value on `avatar_way_id` is multiplied by `AVATAR_STAT_SCALE = 0.5` across `add_mods_to_sheet()`, `add_mods_numeric()`, and `add_mods_combat()`. Its Effects, capstones, and world hooks apply at full rules strength.

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| c | int | 2 | `dao.json` (`dao_node_cost`) | Points per node, flat (Locked Ruling A1) |
| m | float | 1.0 | `dao.json` (`dao_premium`) | W/pt multiple against Đạo Đồ (`1.0` = exact W/pt parity) |
| s, b | float | 1.2, 8 | Modifier System (`grade_small`, `grade_notable`) | Map small and notable W budgets |
| w̄ | float | 2.58 | Đạo Đồ Formulas A2 (`w̄_target`) | Mean W per point on Đạo Đồ v5 |
| `dao_rate_cap_pct` | float | 10.0 | `dao.json` | Max `cultivation_speed_pct` per Way (`7.20%` live max) |
| N | int | 110–170 | `dao.json` (`dao_node_count` 150) | Nodes per Way including free start (`147–151` live per Way; `44,599` total live) |
| K | int | 2–6 | `dao.json` (`dao_keystone_min/max`, default 5) | Capstones per Way (`954` total live) |
| t | float | 0.2 | `dao.json` (`dao_node_tol`) | Allowed band around `W_small` / `W_notable` |
| `dao_capstone_depth` | int | 10 (live 11–14) | `dao.json` | Minimum BFS nodes from start to any capstone (`20` pts min; `22–28` pts live) |
| `AVATAR_STAT_SCALE` | float | 0.5 | `DaoWay` (R15b) | Stat-line multiplier on the 5th Dao (`avatar_way_id`) |
| W(n) | float | small 1.92–2.88, notable 12.8–19.2 | calculated | Priced stat-node value (`1.2 W/pt` small, `8.0 W/pt` notable at `c = 2`) |
| C_dao | int | 218–338 (live 292–314) | calculated (`dao_full_points` 298) | Full Mastery points at `c = 2` (start free) |

**Output Range:** At defaults (`c = 2`, `m = 1.0`), small/road nodes are `2.4 W ± 20%` (`1.2 W/pt`) and stat notables `16 W ± 20%` (`8.0 W/pt`). A default Mastered Way (`149` buyable nodes) costs **298 points** (live range `292–314` pts), just over half a life's `566` points. Four Mastered Ways would need ~`1,192` points (five with R15b ~`1,490`), so a life masters at most one or cherry-picks facets and capstones across 2–5 glimpsed Ways while still building deeply in the Đạo Đồ.

**Example:** `kiem` (*Kiếm Đạo · Kiếm Tâm Thông Minh*): `158` nodes, start free → **314 points** to master (`157` buyable × `2` pts), `121` small/road nodes, `15` stat notables, `15` Effect notables (`1` `major` + `2` `minor` per facet), `0` arts, and `6` capstones at BFS depth `11–12` (`22–24` pts). Its stat lines yield `~530 W` (`1.95 W/pt` over `136` priced nodes / `272` pts, passing `≥ 1.86 W/pt`).

### D2. The glimpse offer (generic & themed pinning)

The `dao_offer` formula is defined as:

`E = {d : requirement(d) met, d not yet glimpsed}` ; `k = min(dao_offer_size + offer_bonus, |E|)` ; `offer = first k entries of keyed Fisher–Yates shuffle of E`

A character receives `dao_glimpses_per_realm` (`1`) realm glimpse per realm from `dao_glimpse_realm_min` (`1`, Foundation Establishment) up to `max_ways` (`4`, or `5` with R15b's `"avatar"` slot key).
- **Generic path (`preferred_ways` and `preferred_category` empty):** Fisher–Yates over `E` in canonical sorted `dao.json` `id` order using local `RandomNumberGenerator` seeded with `RngUtils.stable_hash("dao_offer:%s:%s:%s" % [seed, cid, slot_key])` (`slot_key = str(realm_index)` or `"avatar"`). Draws exactly `k` times and consumes **0** draws from `session.rng`.
- **Themed pinning path (`preferred_ways` and/or `preferred_category` non-empty — used by `dao_slip`, 10 Lineage Heritage Stories, and 93 Way Trials):** Pins eligible matching Ways from `preferred_ways` (authored order) followed by keyed-shuffled matching `preferred_category` Ways (`"dao_offer_themed:%s:%s:%s:%s"`), strictly obeying `meets_requirement()`, then fills any remaining slots up to `k` from the rest of `E` (`"dao_offer_themed:...:fill"`).

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| `dao_glimpses_per_realm` | int | 1 | `dao.json` | Normal glimpses per realm |
| `dao_glimpse_realm_min` | int | 1 | `dao.json` | First eligible realm: Foundation Establishment |
| `dao_offer_size` | int | 3 | `dao.json` | Base Ways shown per glimpse (`+offer_bonus`, e.g., `+1` at Lineage Sanctums) |
| `dao_open_min` | int | 6 (live **270**) | `dao.json` lint | Base invariant: `dao_open_min ≥ dao_offer_size + 4·dao_glimpses_per_realm − 1` (`6` for 4 base realms at 3 cards; under R15b 5th Way with 4 held + Lineage `offer_bonus = 1`, `≥ 8` open Ways are needed for a full 4-card offer; both satisfied by `270` live open Ways) |
| `BASE_MAX_WAYS` / `AVATAR_MAX_WAYS` | int | 4 / 5 | `DaoWay` | Life Way cap (5 only with R15b *The Avatar Walks*) |
| \|E\| | int | 270–301 (new life) | calculated | Eligible un-unlocked Ways |

**Output Range:** An offer of `3` (or `4` with `offer_bonus = 1`) whenever `|E| >= k`; guaranteed full offer across all 4 normal realms + the R15b 5th slot because `270` open Ways exist.

### D3. An NPC's Dao & Year-0 Cast Elders

The `npc_dao` formula is defined as:

`P_npc = min(C_dao, ⌊npc_dao_share · points_total(level)⌋)` ; `map_points = points_total − P_npc` ;
`power_mult = (map_points + dao_premium · P_npc) ÷ map_points`

- **Random NPCs (Core Formation+, `realm_index >= 2`):** Roll once per realm entered while `ways_unlocked.is_empty()` with `npc_dao_chance` (`0.5`) via keyed RNG `"npc_dao:<seed>:<npc_id>:<realm>"` until the first success (at most 1 Way). On success, pick uniformly from `eligible_ways` and write one WorldDB `"npc_dao_way"` fact.
- **Year-0 Cast Elders (`assets/data/world_history.json` `cast_builds`):** All **202** living Kết Đan+ cast elders use deterministic canonical assignments (`133` Held at Year 0 + `69` Scripted Awakening, `0` Alpha fallbacks) and share the same `npc_point_split()` / `npc_power_mult()` combat scaling once their Way is active (with zero per-node NPC graph state).

The Đạo Đồ allocator receives `map_points`, and `power_mult` multiplies compiled combat power (`FighterCompiler` NPC Way multiplier). At `dao_premium = 1.0`, `power_mult` restores the deducted map points at exact `1.00×` flat-stat parity against a Dao-less NPC of the same level (`1.330–1.333` on `map_points`).

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| `npc_dao_chance` | float | 0.5 | `dao.json` | Roll chance per realm from Core Formation until first success |
| `npc_dao_share` | float | 0.25 | `dao.json` | Share of NPC points assigned to its Way |
| `dao_premium` | float | 1.0 | `dao.json` (Formulas D1) | W/pt ratio vs Đạo Đồ (`1.0` = exact W/pt parity) |
| `points_total(level)` | int | 161–566 | Đạo Đồ Formulas A | NPC total points at stage's first level |
| `P_npc` | int | 40–141 | calculated | Points deducted from Đạo Đồ allocator |
| `map_points` | int | 121–425 | calculated | Points passed to Đạo Đồ allocator |

**Output Range:** `power_mult` `1.000` (no Way) to `1.333` (`161 → P_npc=40, map=121, 1.331`; `216 → 54, 162, 1.333`; `278 → 69, 209, 1.330`; `458 → 114, 344, 1.331`; `566 → 141, 425, 1.332`; cap `C_dao = 298` never binds below 1,192 points).

**Example:** A Core Formation early NPC (level 41, `161` points) has `P_npc = 40`, `map_points = 121`, `power_mult = 161 / 121 = 1.331`. A Nascent Soul early NPC (`278` points) has `P_npc = 69`, `map_points = 209`, `power_mult = 278 / 209 = 1.330`.

## Edge Cases

**Glimpses, R15b & Dao Slips**

- **If fewer Daos qualify than `dao_offer_size`:** the offer shows what exists. With **78** open Daos live (`dao_open_min = 6`), an empty offer cannot happen in shipped data; if `E` were ever empty, the glimpse skips and keeps the allowance.
- **If a glimpse event arrives after the realm's allowance is used:** `EventValidator` refuses the effect unless the player holds an unused R15b `"avatar"` slot (`DaoWay.glimpse_slot_key() != ""`), and the event plays without it.
- **If the character skips a realm's glimpse:** the realm's allowance is lost on realm-up and does not carry forward.
- **If the player declines every offered Dao:** nothing is granted, the active slot key (`str(realm)` or `"avatar"`) is marked used, and all offered Ways remain in `E`.
- **If the player opens *The Avatar Walks* (`R15b`):** the `"avatar"` slot activates once the current realm's normal glimpse is spent (or at 4 Ways). Picking a Way into the `"avatar"` slot sets `c.avatar_way_id` and scales that Way's stat lines at `0.5×` while keeping its Effects intact. Declining the `"avatar"` offer spends `"avatar"` permanently for that life.
- **If a themed `dao_glimpse` names a `preferred_ways` or `preferred_category` the player already holds or does not qualify for:** ineligible or already-held IDs are skipped (never bypassing `meets_requirement()`), and the offer fills deterministically from the remaining eligible pool.
- **If the player uses a `dao_slip` while ineligible** (Qi Refining, realm glimpse already spent, Way cap reached, unmet `req` for an attuned `way_id`, or empty `eligible_ways` for an unattuned slip): `TreasureEffects._use_dao_slip()` refuses cleanly with a specific reason and **retains the slip** in inventory. For a Way-attuned slip (`way_id != ""`) whose Way is already held, the slip is consumed for Dao Resonance (`+1 tree_point` once per Way via `dao_slip_res:<way_id>`, or `0.15 × stage_cost` tu vi and `-5` tâm ma on repeats); an unattuned slip (`way_id == ""`) has no resonance branch and opens a generic unpinned glimpse when eligible.
- **Self-made lives glimpse like any other life, and no life has a Dao at birth.**

**Buying**

- **If a node costs more than the character's unspent points:** the buy is refused and names the exact shortfall. A glimpsed Dao is always visible with every cost.
- **If a node's stat line is on a curve key** (lifespan, herb growth, alchemy; Character Stats rule 14): it adds through the curve like every other source, and before the buy the Advisor shows its marginal gain (`design/gdd/guidance-layer.md`). On a key that still clamps (the `10 pp` q-extras ceiling, crit caps) it is clamped and `StatSheet` shows the clamp line.
- **If a Dao's Effect overlaps with a Đạo Đồ keystone or another host's Effect:** both apply and stack unless the Effect's `limits` say otherwise (Effects System). Capstones and `major` Effects have globally unique IDs.
- **If a character already holds a shared `minor` through one Dao and tries to buy it in another:** if pure Effect, the buy is refused naming the owning Way (`DaoWay.shared_minor_owner()`) and marked as a dead end by the Advisor; if the node also carries stat lines, the duplicate Effect is suppressed while path traversal stays allowed (`ADR-0016` Decision 2).
- **If a node is not adjacent to an open node (or earlier node in the same batch):** the buy is refused and shows the nearest open node (`DaoWay.nearest_open_node()`).
- **If the character has points but no glimpsed Dao:** points go to the Đạo Đồ or Side-Trees as before; the Way never forces a spend.
- **There is no player respec.** A bought node stays, and a point spent here is never returned by player action.

**Requirements and data changes (`SAVE_VERSION = 3`)**

- **If the root or technique changes after a glimpse:** the Dao stays; `meets_requirement()` is checked once at the glimpse.
- **If a future patch removes a node from a Dao:** `DaoWay.reconcile_character()` refunds `dao_node_cost` (`2`) per removed non-start node into `c.tree_points` on load (idempotent) while keeping all surviving bought nodes open, even if they were originally reached through the removed node (`AC-DAO-13`, `19`).
- **If a future patch adds nodes to a Mastered Dao:** nothing is revoked; derived `way_state()` reads `"keystoned"`, the new nodes are buyable, and no second capstone WorldDB event is written (`AC-DAO-24`).
- **If a glimpsed Dao is deleted from `dao.json`:** `reconcile_character()` refunds `bought_non_start * dao_node_cost` into `c.tree_points`, removes the deleted ID from `ways_unlocked`/`way_nodes_open`, and loads cleanly (`AC-DAO-24`).
- **If a glimpsed Dao's `req` changes in data:** already-glimpsed Ways stay unlocked; only unglimpsed Ways evaluate the updated `req`.

**Arts, Effects, and R8 Prep Choices**

- **If a character owns more arts than art slots:** owned Way arts (e.g., `cam`'s `song-of-heavens-pipes`) appear in available arts without forcing a loadout slot (Combat rule 13).
- **If a capstone is rival to one already held (intra- or cross-Way):** the buy is refused naming the rival (`DaoWay.rival_conflict()`), spending 0 points.
- **If a fight is Ambush or Blind with R8 `prep_choices`:** `DaoWay.available_prep_choices(c, gd, situation)` filters to choices allowed in that situation and enforces situation caps (e.g., `ti` *Quick Web* caps at `1` in Blind; `thien_vows` / `kiep_trials` / `ma_sacrifice` require Foreseen).

**NPCs & Cast Elders**

- **If an ordinary NPC is generated at Core Formation or higher:** it rolls once for its current realm only, not for earlier realms (`AC-DAO-12`).
- **If an NPC's roll succeeds but it qualifies for no Dao:** it holds none and retries in its next realm (unreachable with 270 open Ways in shipped data).
- **If a scripted cast elder reaches their trigger (`on_kd_late_or_na` / `on_na_breakthrough`) before their awakening story fires:** `DaoWay.try_awaken_scripted()` / `try_awaken_scripted_rec()` awakens their canonical Way automatically and marks `scripted_dao.awakened = true`, preventing duplicate awakening events.
- **If an NPC dies:** its Way remains in its WorldDB record as history (`Pillar 5`).
- **If a world is small:** at the 5,000-cultivator minimum floor (`~3` Deity Transformation NPCs), a Way held only at top realms may not appear in every seed; that is allowed.

## Dependencies

All core dependencies are implemented and governed by `ADR-0001`–`ADR-0016`.

**Upstream: this system cannot work without them (hard)**

| # | System | What the Way needs from it |
|---|---|---|
| 1 | Data-Driven Config (`ADR-0012`) | `assets/data/dao.json` (`schema_version: 1`, packed pure JSON) loaded via `DataRegistry`/`GameData` |
| 2 | Deterministic Simulation Core (`ADR-0002`) | Keyed `RandomNumberGenerator` (`dao_offer`, `dao_offer_themed`, `npc_dao`) and structured `Breakdown` |
| 6 | Spiritual Roots (Linh Căn) | Read-only elements, purities, and variants for `meets_requirement()` (`dao_req_purity_min = 30`) |
| 7 | Character Stats (`ADR-0013`) | `StatSheet` Phase 8 (`KIND_WAY`, `O(1)` empty fast-exit) across all 3 build paths & diminishing-return curves |
| 40 | Modifier System | Stat-line catalogue, integer grid quantization, and W pricing (Formulas D1) |
| 41 | Effects System | Shared `assets/data/combat_effects.json` Effect registry (`5,933` entries), tiers, `hosts`, and rival rules |
| 10 | Đạo Đồ (`ADR-0004`) | Shared `Character.tree_points` pool (`SideTree.shared_point_budget()`) and `w̄ = 2.58` W/pt parity target |
| 23 | Event Engine | `"dao_glimpse"` (generic & themed), `"npc_dao_awaken"`, `player_has_way`, `player_can_glimpse_way`, `npc_has_scripted_dao` |

**Upstream: needed for a part of the system (soft)**

| # | System | What it supplies | Without it |
|---|---|---|---|
| 9 | Cultivation Techniques | Technique kinds for optional `req.tech_kinds` | Ways require roots only |
| 8 | Realms & Bottlenecks | Realm index for glimpse allowance (`>= 1`), ladder totals, and gate calibration | No per-realm glimpse cadence |
| 21 | Combat / `FightCore` (`ADR-0015`) | Single C++17 fight engine executing Track B/C ops, R8 `PREP_CHOICES`, and Way art `song-of-heavens-pipes` | Out-of-fight stat lines only |
| 13 | Item Database | Non-fungible Way-attuned & unattuned `dao_slip` (*Đạo Giản*, `items_treasures.json`) & `TreasureEffects._use_dao_slip()` | Glimpses come from events only |
| 22 | Heavenly Tribulation (Thiên Kiếp) | Tribulation events & `on_tribulation_end` trial hooks for Lôi, Kiếp, and Nghịch Đạo | Those trials/facets have no tribulation hook |
| 31 | Quests | Quests and standing for Hiệp Đạo and Bồ Đề Đạo | Those facets fall back to stat lines |
| 24 / 28 | NPC Builds, Living World Tick | Random R2–R4 50% NPC roll, `npc_point_split()`, Year-0 202 Cast Elders, and scripted awakenings | Only the player holds Ways |
| 11 | Progression Edges | Optional future birth/sect early-glimpse edge (Open Question 6) | Glimpse cadence stays `dao_glimpses_per_realm = 1` |

**Downstream: systems that depend on the Way**

| # | System | What it takes |
|---|---|---|
| 10 | Đạo Đồ & Side-Trees | Subtracts `DaoWay.points_spent_total()` from shared unspent points |
| 6 | Spiritual Roots | Relocated mutations live here (Spiritual Roots rule 16) |
| 9 | Cultivation Techniques | No shipped template names a relocated root mutation |
| 23 | Event Engine | `ev_dao_glimpse_natural_pulse`, 10 Lineage Stories (20 events), 93 Way Trials, 69 Cast Awakening Stories |
| 21 | Combat / `RatingService` (`ADR-0003`) | `d["tree_effects"]`, Way arts, R8 prep choices, NPC `power_mult`, and `RatingService.build_sig(p)` invalidation |
| 34 | Localization (`ADR-0010`) | 100% VI/EN Tier-2 P0 overlays for `dao.json`, `combat_effects.json`, `events_*`, `items_treasures.json` |
| 35 / 36 / 37 | Guidance Layer, Debug Terminal, Game UI (`ADR-0005`, `ADR-0006`) | `GameQuery.dao_ways(s)`, `DaoDoScreen` `TAB_THE_WAY`, `WayGraphView`, `WayGlimpseModal`, `FightScreen` R8 prep selector, `Advisor` hints |
| 5 | Save/Load (`ADR-0011`) | Additive `SAVE_VERSION = 3` Way fields and idempotent load-time `reconcile_character()` refunds |

**Cycle and how it is broken:** The Way, Đạo Đồ, and Side-Trees share `Character.tree_points`. Đạo Đồ owns `points_total`; `SideTree.shared_point_budget()` subtracts open Đạo Đồ marks, Side-Tree ranks, and `DaoWay.points_spent_total()` without per-turn cross-calls.

**Combat sub-systems (`#21a`, `#21b`, `#40`, `#41`):**
- **Modifier System (`#40`):** Way nodes carry catalogue modifiers at W prices, including `more` on L2.
- **Effects System (`#41`):** Way nodes and capstones host `1,722` unique Effects across `assets/data/combat_effects.json`.
- **Combat Damage Types (`#21b`):** Way arts (`song-of-heavens-pipes`) and combat Effects declare typed damage parts.
- **Combat Defence & Healing (`#21a`):** Ward, block, body-shield (`body_as_L3`), and sustain Effects run directly in `FightCore`.

## Tuning Knobs

All core constants live in `assets/data/dao.json` (`constants`) with R15b and `dao_slip` constants in `DaoWay` / `TreasureEffects`.

| Knob | Shipped Value | Safe range | What it moves |
|---|---|---|---|
| `dao_node_cost` | 2 | 1–3 | Flat points per node (Locked Ruling A1); scales `C_dao` and `W_small`/`W_notable` |
| `dao_premium` | 1.0 | 1.0–1.5 | W/pt ratio vs Đạo Đồ (`1.0` = exact W/pt parity) |
| `dao_node_count`, `dao_full_points` | 150, 298 (live 147–151 / 292–300) | 110–170, 218–338 at `c = 2` | Point share of a life's 566 points per Mastered Way |
| `dao_capstone_depth` | 10 (live 11–14) | 8–16 | Minimum BFS nodes (`20` pts at `c = 2`; `22–28` live) before a build-defining capstone |
| `dao_keystone_min` / `dao_keystone_max` | 2 / 6 (default 5) | 2–6 | Signature capstones per Way (`954` total live) |
| `dao_shared_minor_max` | 4 | 2–6 | Max shared-pool `minor` Effects per Way (`2` shared minors in Waves 1–6) |
| `dao_rate_cap_pct` | 10.0 (Waves 1–6 max 7.20%) | 5–15 | Max `cultivation_speed_pct` per Way (guards Realms gate calibration) |
| `dao_node_tol` | 0.2 | 0.1–0.3 | Per-node W band tolerance around `W_small` / `W_notable` |
| `dao_req_purity_min` | 30 | 20–50 | Minimum element/variant purity checked at glimpse |
| Shipped data scale | **301 Ways**, `44,599` nodes, `60,251` edges (`147–151` nodes/Way under unified `V3 Winged Sword-Crest` `upward_fan` in `pattern_lib.build_v3_upward_fan()`, packed JSON) | `94-Way` `ADR-0016` baseline: `< 15 ms` load, `<= 4 MB` RAM; `301-Way` shipped envelope: `< 50 ms` JSON load+validate+freeze, `<= 16 MB` transient parse RAM (`< 2 ms` / `<= 0.5 MB` `DaoWay.catalog` CSR index) | Startup load, `data.bin` snapshot size, and CSR cache footprint |
| Facet slot table | 1 `major`, 2 `minor` per facet | ±1 per kind | Rule density vs flat stat lines |
| `dao_art_share_max`, `dao_two_art_max` | 0.2, 2 (live `1/301 = 0.33%`, `0`) | 0–0.3; 0–3 | Rarity of Way arts vs cultivation techniques |
| `dao_glimpses_per_realm` | 1 | 1 | Normal Daos per life (`4` across R1–R4) |
| `dao_glimpse_realm_min` | 1 (Foundation Establishment) | 1–2 | Earliest realm for glimpses |
| `dao_offer_size` | 3 (`+1` Lineage sanctum `offer_bonus`) | 2–4 | Offer cards in `WayGlimpseModal` |
| `dao_open_min` | 6 (live **270**) | `>= dao_offer_size + 4·glimpses - 1` (`>= 8` for full 4-card R15b + `offer_bonus = 1`) | Guaranteed full offer for any character (including R15b 5th Way + Lineage `offer_bonus = 1`; satisfied by `270` live open Ways) |
| `AVATAR_MAX_WAYS` / `AVATAR_STAT_SCALE` | 5 / 0.5 (`DaoWay`, R15b) | 5 / 0.4–0.6 | 5th Dao slot cap and stat-line scaling for *The Avatar Walks* |
| `dao_slip` resonance | `+1` point (1st/Way); `0.15 × stage_cost` tu vi, `-5` tâm ma (repeat) | 1 pt; 0.10–0.20 stage | Reward for studying a `dao_slip` of an already-held Way (`TreasureEffects`) |
| `npc_dao_chance` | 0.5 | 0.2–0.8 | Core Formation+ random NPC Way prevalence (50% target on R2–R4) |
| `npc_dao_share` | 0.25 | 0.10–0.30 | NPC points allocated to Way (`power_mult <= 1.333` at `dao_premium = 1.0`) |

## Visual/Audio Requirements

- **Per-Way visual identity:** Each of the 301 shipped Ways defines a distinct `accent` hex colour and unique planar `silhouette` rendered in `WayGraphView` (`src/ui/dao_do/way_graph_view.gd`), using widened non-feathered `CanvasItem` lines compatible with Godot 4.7.
- **Audio:** Dedicated Way glimpse and capstone SFX cues hook into `#38` Audio Integration (`audio_config.json`) without blocking gameplay.

## Game Feel

- **A glimpse** is a milestone: `WayGlimpseModal` presents `3` (or `4` at a Lineage Sanctum) Ways with Hán-Việt name, poetic *hiệu*, English gloss, 5 facets, and capstone tease; themed trials and Way-attuned `dao_slip` treasures reliably pin the sought Way to Card #1 (while unattuned slips open a generic offer).
- **A node** is a weighty decision: `2` shared points per node compete directly with Đạo Đồ marks and Side-Tree ranks, pushing toward unique Effects and outer-rim capstones.
- **A facet's far end** pays off: its `major` Effect transforms how the build fights or cultivates.
- **A capstone** names the build: `2–6` distinct capstones per Way (`954` total) let two lives in the same Way play completely differently.
- **A graph** reads as its Way: unique planar silhouettes, themed modifiers, and zero generic filler.

## UI Requirements

Shipped across `DaoDoScreen` (`src/ui/dao_do/dao_do_screen.gd`), `WayGraphView` (`src/ui/dao_do/way_graph_view.gd`), `WayGlimpseModal` (`src/ui/dao_do/way_glimpse_modal.gd`), `FightScreen` (R8 prep selector), and `Advisor` (`src/gameplay/session/advisor.gd`), governed by `ADR-0005`, `ADR-0006`, `ADR-0010`, and `ADR-0016`:

- **`DaoDoScreen` 3rd `D1` tab (`TAB_THE_WAY`):** Sits beside `Đạo Đồ` and `Side-Trees`, sharing the unified `D1` Points counter (`Points: <unspent> unspent · <open> Đạo Đồ · <side> Side · <way> Way`), `EscRouter` **Keep / Discard / Cancel** uncommitted-plan guard, and R15b 5th-slot indicator when *The Avatar Walks* is open.
- **`WayGraphView`:** Lists only glimpsed Ways with derived state badges (`Glimpsed` / `Keystoned` / `Mastered`) and points spent; renders the selected Way's `147–158` planar nodes and edges with zoom/pan, facet sector labels, buyable frontier highlights, shortest-path multi-node planning (`2 pts/node`), shortfall markers, rival-capstone and duplicate-shared-minor lock reasons, mouse-transparent `D3` Node card (`AccessibilityServer.LIVE_POLITE`, `>= 4.5:1` contrast), `TooltipLayer` tooltips (`0` built-in `tooltip_text`), and `Confirm in place` `Apply plan` (`action_requested("way_apply", [way_id, node_ids])`).
- **`WayGlimpseModal`:** Opens automatically when `GameSession.pending_blocker().kind == "way_glimpse"`; renders `3` (or `4` with `offer_bonus`) Way cards with Hán-Việt name, *hiệu*, English gloss, requirement met, 5 facets preview, and capstone tease, plus `Confirm in place` `Choose` and explicit `Decline (uses this realm's glimpse)` committing via `GameSession.way_pick_glimpse(way_id)`.
- **`FightScreen` R8 Prep Selector:** Displays unlocked R8 `PREP_CHOICES` permitted by the current fight situation (`foreseen`/`ambush`/`blind`) alongside the Advisor preset.
- **Pure-Peek Boundary & Advisor:** All UI reads flow through `GameQuery.dao_ways(s)` (deep-copied pure JSON; `0` mutation to `to_dict()` / `rng.state`). `Advisor` provides `dao_glimpse_unused` (from Foundation Establishment while the realm's glimpse is open, disappearing once used), pre-buy marginal-gain preview on curved stats, and duplicate shared-minor dead-end markers.

## Cross-References

| Document | What it must say or do |
|---|---|
| `docs/architecture/adr-0016-the-way-94-way-graph-loader.md` | Governing `Accepted` ADR for `dao.json`, `DaoWay`, `SAVE_VERSION = 3`, `StatSheet` Phase 8, `FightCore`, and `DaoDoScreen` `TAB_THE_WAY` |
| `design/gdd/linh-can.md` | Open Question 9 is answered by this GDD, and rule 16 points here |
| `design/gdd/cong-phap.md` | Open Question 11 closes: no shipped template names a relocated mutation |
| `design/gdd/dao-do.md` | Shared `Character.tree_points` pool subtracts `DaoWay.points_spent_total()` |
| `design/gdd/character-stats.md` | `StatSheet.KIND_WAY` Phase 8 provider and R15b `0.5×` Avatar scaling |
| `design/gdd/canh-gioi.md` | Gate calibration holds (`dao_rate_cap_pct <= 10%`); Way breakthrough stat lines count under `10 pp` `q_extras_ceiling_pp`, while breakthrough/heart-demon Effects may exceed it (`AC-DAO-29`) |
| `design/ux/dao-do-view.md` | `D1` 3rd tab (`The Way`), shared Points badge, `WayGraphView`, and `WayGlimpseModal` |
| `design/gdd/guidance-layer.md` | Migrated `#39` Advisor hooks (`dao_glimpse_unused`, curved marginal-gain preview, shared-minor marker, R8 preset) |
| `design/gdd/systems-index.md` | Row 39 and shipped status |
| `design/registry/entities.yaml` | Keys and formulas (`D1`–`D3`) |

## Acceptance Criteria

Evidence: Logic & Integration tests under `tests/unit/dao/` and `tests/integration/dao/`, Config/Data linters (`tools/design/dao/lint_dao.py`, `export_dao.py --check`, `EventDataValidator`, `sync_cast_dao.py --check`), C++/Python combat parity (`test_engine.py`, `parity_export.py --check --quick`, `compile_parity_export.py --check`), and windowed UI tests & screenshots (`tests/integration/ui/ui_the_way_test.gd`, `production/qa/evidence/`).

**Costs and data**

- **AC-DAO-01** [Config/Data] Every Dao in `assets/data/dao.json` (all 301 shipped Ways) has 110–170 nodes; at the defaults (`dao_node_cost = 2`,
  `dao_premium = 1.0`, Locked Ruling A1) every small and road node is `1.92–2.88 W` (`1.2 W/pt ± 20 %`) and every stat
  notable `12.8–19.2 W` (`8.0 W/pt ± 20 %`), and the W per point over priced nodes (`W_node / c`) is at least `1.86`
  (`0.72 · 1.0 · 2.58`, Formulas D1 parts 2–3; Waves 1–6 baseline `1.947–1.997 W/pt`). A fixture small node at `1.8 W` or `3.0 W` fails, and so does a
  notable at `12 W` or `20 W`. With `dao_premium = 1.5` at `c = 2`, the bands scale to `2.88–4.32` and `19.2–28.8 W`.
- **AC-DAO-27** [Config/Data] Graph lint (Formulas D1 part 1). A fixture Dao fails if: a node is
  unreachable from the start; two edges cross; two nodes sit closer than 0.6; a capstone is `9` nodes (`18` points at
  `c = 2`) from the start; or the Dao holds 1 or 7 capstones. All 301 shipped Ways (including `kiem` at `11–12` nodes / `22–24` points) pass.
- **AC-DAO-28** [Config/Data] Slot table (rule 10, Formulas D1 part 4). A fixture facet with 2 `major`
  Effects, or 3 `minor` (an art's rider counting as one) fails; a Dao with 2 arts not named as an exception, or
  any Dao with 3, fails; a catalogue where more than 20 % of Daos hold an art, or 3 Daos hold two, fails (live: `1/301 = 0.33%`, `0` with two); a small or road node
  holding an Effect fails; a capstone with no Effect, two Effects, an Effect of tier `major`, or two rare
  modifiers fails; a rival mark on one capstone of a pair but not the other fails; a fixture pair in two different
  Daos whose `closes` and payload contradict fails until both are marked rival. On unpacked `dao.json` node records (synthesized by `DaoWay._decode_packed_way()` and checked by `lint_dao.py` and `DaoWay.validate_catalog()`), every Effect a Dao holds lists `"dao"` in `hosts` and its hosting Way(s) in `host_dao` (`assets/data/combat_effects.json` holds `5,933` entries; rule 3).
- **AC-DAO-26** [Config/Data] Rate cap (Formulas D1 part 5). A fixture Dao with 12 `alchemy_success` lines passes
  (curved key); a fixture Dao whose `cultivation_speed_pct` lines sum to 11 % fails at `dao_rate_cap_pct = 10.0` and passes
  at `10.0 %` (Waves 1–6 baseline max: `7.20 %`). A fixture Dao with the same lines on an uncapped key passes.
- **AC-DAO-21** [Config/Data] At least `dao_open_min` (`6`) Daos have no root or technique
  requirement (live: **270** open Ways, `31` gated), and the base 4-realm invariant `dao_open_min ≥ dao_offer_size + 4·dao_glimpses_per_realm − 1` holds (under R15b 5th-Way slot with 4 Ways held + Lineage `offer_bonus = 1`, `≥ 8` open Ways are required for a full 4-card offer, also satisfied by the `270` live open Ways). The
  lint fails when a deletion drops the open count below the invariant.
- **AC-DAO-22** [Config/Data] No stat line carries a forbidden cap raise or root factor, and none multiplies a
  whole cultivation rate, lifespan or breakthrough chance (rule 4). Effects on breakthrough or heart-demon odds are
  the exception (rule 4, AC-DAO-29). Every art node (`cam`'s `song-of-heavens-pipes`) passes Combat's art record validation and has typed damage parts.
- **AC-DAO-23** [Config/Data] Every stat line uses only its Dao's `theme_stats`. No capstone or `major` Effect id
  appears in two Daos; a `minor` Effect may, and lists every hosting Dao in `host_dao`. A Dao with five shared `minor` Effects fails (`dao_shared_minor_max = 4`).
  A character holding a shared `minor` through one Dao is refused a pure-Effect duplicate in a second Dao (rule 3; stat-carrying path nodes suppress the duplicate Effect).
- **AC-DAO-02** [Logic] Formulas D1 (Locked Ruling A1): every node costs `2` points (`dao_node_cost = 2`), whether a
  small node, a notable, an Effect, an art or a capstone; the start is free; `W_small` is `2.4 W` (`1.2 W/pt`) and
  `W_notable` is `16 W` (`8.0 W/pt`) at `dao_premium = 1.0`.
- **AC-DAO-03** [Logic] The Formulas D1 example (`kiem`, Kiếm Đạo) has `158` nodes and costs `314` points to master
  (`157` buyable nodes × `2` pts; start free); it holds `121` small or road nodes, `15` stat notables, `15` Effect
  notables (`1` `major` and `2` `minor` per facet), `0` arts and `6` capstones, each `11–12` nodes (`22–24` points) from the
  start; it passes the lint.

**Glimpses**

- **AC-DAO-04** [Logic] With |E| = 7 the generic offer holds three distinct Daos and draws one value per
  entry offered from the keyed `dao_offer` stream (`0` draws on `session.rng`). With |E| = 2 it holds two. The same seed gives the same offer.
- **AC-DAO-05** [Logic] A Qi Refining character is given no glimpse. From Foundation
  Establishment, each realm allows one; a second `dao_glimpse` in the same realm is refused (unless the R15b `"avatar"` slot is open), and
  an unused realm allowance does not carry into the next realm.
- **AC-DAO-06** [Logic] A Dao whose requirement the root does not meet is never offered; a Fire Way is offered at Fire purity 30 and not at 29 (`dao_req_purity_min`). A
  glimpsed Dao stays after a technique change.

**Buying**

- **AC-DAO-07** [Logic] A node in an unglimpsed Dao is refused. The start is owned at the glimpse;
  any other node is refused until an adjacent node is open. A capstone is refused until
  a neighbour is open, and while its rival is held. A buy below cost is refused and names the shortfall. No node is ever
  refunded by player action.
- **AC-DAO-08** [Integration] A character with 350 points who masters a 298-point Dao (`149` buyable nodes at `2`
  points each) has 52 left, and the Đạo Đồ / Side-Tree shared budget sees 52. The map refuses a 53rd Dao mark.
- **AC-DAO-09** [Logic] A Dao's breakthrough-chance line above the q-extras ceiling is clamped and `StatSheet` shows
  the clamp line. A Dao's herb-growth line adds through Character Stats' curve (no clamp line).
- **AC-DAO-10** [Integration, Bot: `autoplay.gd`] `autoplay.gd --edge on --perk dao_cot --dao <id>` verifies worst-case stat-line-only fixture Daos (cultivation speed at rate cap, alchemy/brewing, Dao heart/comprehension) across single and four-Dao lives stay inside AC-CG-31's Realms gate windows. *(Implemented: `tools/balance/autoplay.gd --dao <id>` is implemented and tested in `tests/unit/balance/balance_harness_test.gd`.)*
- **AC-DAO-29** [Integration, Bot: `autoplay.gd`] Each Effect that changes breakthrough or heart-demon odds (rule 4)
  has a bot fixture; the Realms gate runs with it are recorded for Realms recalibration, and the Effect may push
  odds past the `10 pp` q-extras ceiling.

**NPCs**

- **AC-DAO-11** [Logic] Formulas D3 at `dao_full_points = 298` and `dao_premium = 1.0`, on the Đạo Đồ's stage totals:
  `161` points gives `P_npc = 40`, `map_points = 121`, `power_mult = 1.331`; `216` gives `54`, `162`, `1.333`; `278` gives `69`,
  `209`, `1.330`; `458` gives `114`, `344`, `1.331`; `566` gives `141`, `425`, `1.332` (each ±0.001; cap never binds).
  An NPC with no Dao has `power_mult = 1.000`.
- **AC-DAO-12** [Logic] Over 16,000 NPC rolls at `npc_dao_chance = 0.5`, `50% ± 1.6 pp` succeed. An
  NPC generated at Core Formation rolls once, for its current realm only. An NPC that has a Dao
  makes no further roll in later realms and still holds exactly that one Dao. With test data
  where an NPC qualifies for no Dao, a successful roll leaves it with none and it rolls again in
  its next realm.

**Persistence and the world**

- **AC-DAO-13** [Integration] A `SAVE_VERSION = 3` save round trip keeps every Dao glimpsed, node bought, glimpse allowance used, `avatar_way_id`, and `pending_way_glimpse`. A node removed from `dao.json` comes back as unspent points via `DaoWay.reconcile_character()`.
- **AC-DAO-14** [Integration] A glimpse (`"dao_glimpse"`) and each capstone purchase (`"dao_capstone"`) write one World Database
  event each. Buying a capstone as the last node (Glimpsed straight to Mastered) writes exactly one `"dao_capstone"`
  event. Buying the last non-capstone node of a Keystoned Dao writes none.

**UI**

- **AC-DAO-15** [UI] Retained screenshots and UI tests (`ui_the_way_test.gd`) show: the Dao
  list with glimpsed / keystoned / mastered states, the planar graph with flat `2`-pt costs, unaffordable shortfall markers, and buyable frontier highlights, the `WayGlimpseModal` offer of `dao_offer_size` Ways with requirements and descriptions, the Advisor's marginal-gain preview on curved stats, and the `dao_glimpse_unused` heads-up with unspent points (present while unused at Foundation Establishment, absent once used).

**Added by the 2026-11-05 and 2026-11-06 reviews**

- **AC-DAO-16** [Integration] An NPC with a Dao (Formulas D3): the Đạo Đồ allocator is
  called with `map_points`, not `points_total`, and the resulting combat power is multiplied by
  `power_mult`. An NPC with no Dao is called with `points_total` and a multiplier of `1.000`.
- **AC-DAO-17** [Logic] With `E` empty the glimpse is skipped and the realm's allowance is kept; a
  declined offer uses the allowance and leaves every offered Dao in `E`.
- **AC-DAO-18** [Integration] A Dao stat line (`KIND_WAY`) and a Đạo Đồ Dao mark (`KIND_TREE`) that give breakthrough chance both apply.
  The Dao line's share counts only under the `10 pp` q-extras ceiling (a Dao Effect on breakthrough odds may exceed
  it, rule 4 and AC-DAO-29): with the tree's curve at `8 pp` and a Dao line of `4 pp`, extras clamp at `10 pp`
  and `StatSheet` shows the clamp line; with `5.5 pp` + `4 pp`, extras are `9.5 pp` unclamped.
- **AC-DAO-19** [Logic] A node removed by a data change is refunded, and a node that needed it stays bought.
- **AC-DAO-20** [Config/Data, human sign-off] A content review of the shipped catalogue: for each Dao, shown its
  nodes and shape with the name hidden, at least 2 of 3 reviewers name it, and each of its five facets
  is a named face of the theme that opens its own build direction (rule 12).
- **AC-DAO-24** [Logic] Edge Cases: a data change that adds a node to a Mastered Dao leaves it
  Keystoned and writes no second keystone event. A deleted glimpsed Dao refunds its
  bought nodes and the save loads. A changed requirement leaves a glimpsed Dao in place.
- **AC-DAO-25** [Integration] An NPC that rolls or awakens a Dao has its id in its record and one World
  Database `"npc_dao_way"` fact for it, and the id survives a save round trip. An NPC with no Dao has neither.

**Added for Shipped 93-Way, Track B/C, World Content & Cast Dao (2026-12-03)**

- **AC-DAO-30** [Logic / Integration] **R15b Fifth Dao (*The Avatar Walks*):** Opening *The Avatar Walks* in `phan_than` raises `DaoWay.max_ways()` from `4` to `5`, activates the `"avatar"` glimpse slot key (`DaoWay.glimpse_slot_key()`), persists `Character.avatar_way_id` under `SAVE_VERSION = 3`, and scales all stat-line values from `avatar_way_id` by `0.5×` across `add_mods_to_sheet()`, `add_mods_numeric()`, and `add_mods_combat()` while its Effects and capstones remain fully active.
- **AC-DAO-31** [Integration] **Track B & Track C Exotic Combat Hooks:** All 12 `PREP_CHOICES` sources obey Foreseen/Ambush/Blind situation gating and caps (`DaoWay.available_prep_choices()`); R4 `free_slots[kind]`, R9 `ground_tag` domains (`vuc`, `hoa_paint`), R30 (`swap_loadout`, `remove_art`, `copy_foe_art` / `last_seen_foe_art_id`, `max_guards_per_art() == 2` for `ky_go`), R35 (`batch_grow` / `batch_decay_*` with `merge_last`), and R37 (`snap_cd_to_pulse`, `cost_over_pulse`, `body_as_L3`, `unscoped_to_scope`, `leech_on_ticks`) pass C++/Python fight and compile parity (`test_engine.py`, `parity_export --check --quick`, `compile_parity_export --check`) with zero engine forks.
- **AC-DAO-32** [Integration] **Player-Facing Dao World Content & Conditions:** `EventConditions` evaluates `player_has_way` (`true` iff held Ways satisfy `way_id`, `category`, `min_count`, and optional derived `state` in `"glimpsed"`/`"keystoned"`/`"mastered"`; `false` when unmet; inverted when `value: false`) and `player_can_glimpse_way` (`true` iff an open realm or R15b `"avatar"` glimpse slot exists and at least one unheld Way matching optional `way_id`/`category` passes `meets_requirement()`; `false` at Qi Refining, with spent slot, at Way cap, or with unmet `req`; inverted when `value: false`); `ev_dao_glimpse_natural_pulse` gates on `player_can_glimpse_way`; all 10 Dao Category Lineage Heritage Stories (20 stage events in `events_stories.json`) and all 93 bespoke Way Comprehension Trials (`ev_dao_trial_<way_id>` in `events_hooks.json`) pass `EventDataValidator` (`0` errors/warnings), have 100% VI/EN overlays, and pin eligible matching Ways via `preferred_category` / `preferred_ways` with `0` draws on `session.rng`.
- **AC-DAO-33** [Logic / Integration] **Dao Slips (`dao_slip`) — Way-Attuned & Unattuned:** `ItemFactory.treasure("dao_slip", {"way_id": ...})` preserves distinct per-Way `way_id` metadata; using an attuned slip (`way_id != ""`) for an unheld eligible Way consumes the slip and opens `pending_way_glimpse` with `way_id` pinned as Card #1 (`source_event: "dao_slip:<way_id>"`, `"dao_glimpse_slip"` WorldDB event); using an attuned slip for an already-held Way consumes it for Dao Resonance (`+1 tree_point` once per Way via persistent `dao_slip_res:<way_id>`, then `0.15 × stage_cost` tu vi and `-5` tâm ma on repeats, `"dao_slip_resonance"` WorldDB event); using an unattuned slip (`way_id == ""`, as awarded by the 10 Lineage Heritage Stories) has no resonance branch and either consumes the slip to trigger a generic unpinned glimpse (`source_event: "dao_slip"`, `"dao_glimpse_slip"` WorldDB event) or refuses with `no_eligible_ways` when `DaoWay.eligible_ways()` is empty; any ineligible use (`realm_too_low`, `way_cap_reached`, `glimpse_already_used`, `requirement_unmet`, `no_eligible_ways`) refuses cleanly and retains the slip in inventory.
- **AC-DAO-34** [Config/Data / Integration] **Year-0 Cast Elder Ways & 69 Scripted Awakenings:** All 202 living Kết Đan+ cast elders in `assets/data/world_history.json` (`cast_builds`) map 100% onto exact live canonical Ways (`133` Held + `69` Scripted, `0` Alpha fallbacks, verified by `sync_cast_dao.py --check`), and `npc_has_scripted_dao` / `npc_dao_awaken` + `DaoWay.try_awaken_scripted()` awaken scripted elders cleanly with exactly one `"npc_dao_way"` WorldDB fact.
- **AC-DAO-35** [UI] **Shipped `DaoDoScreen` `TAB_THE_WAY`, `WayGraphView`, `WayGlimpseModal` & R8 Selector:** `DaoDoScreen` activates the 3rd `D1` tab (`TAB_THE_WAY`) sharing the unified `D1` Points counter and `EscRouter` guard; `WayGraphView` plans and commits via `way_apply`; `WayGlimpseModal` commits `Choose`/`Decline` via `way_pick_glimpse`; `FightScreen` exposes situation-gated R8 prep choices; `GameQuery.dao_ways(s)` is strictly pure-peek (`0` mutation to `to_dict()` / `rng.state`); and all tooltips route through `TooltipLayer` (`0` built-in `tooltip_text`).

## Open Questions

| # | Question | Owner | Blocks |
|---|---|---|---|
| 1 | **Closed 2026-12-03 (`8ae685bdd` / `ADR-0016`):** Event Engine contract settled and shipped: `"dao_glimpse"` (generic + themed `preferred_ways`/`preferred_category`/`offer_bonus`), `player_has_way` / `player_can_glimpse_way`, organic `ev_dao_glimpse_natural_pulse`, `ev_dao_glimpse_insight`, 10 Lineage Heritage Stories (20 events), 93 Way Trials (`ev_dao_trial_*`), and non-fungible `dao_slip` treasures | — | — |
| 2 | **Closed 2026-12-04:** Expanded 301-Way catalogue shipped across Waves 1–6 (`93`) + Waves 7A–19B (`208`) in `assets/data/dao.json` (`270` open, `31` gated, `44,599` nodes, `60,251` edges, `147–151` nodes/Way under the unified `V3 Winged Sword-Crest` `upward_fan` layout in `pattern_lib.build_v3_upward_fan()`, preserving each Way's unique `silhouette` key and authored facets/Effects/Capstones, `954` capstones, `5,933` `combat_effects.json` entries); `#83` ◇ *Binh Đạo* archived whole for future mass-battle extension | — | — |
| 3 | **Closed 2026-11-10 (`a442752c5`):** Combat is live; `cam`'s rare Way Art (`song-of-heavens-pipes`) follows Combat rule 13 and the catalogue slot table (`1/301 = 0.33% <= 20%`) | — | — |
| 4 | Post-301-Way macro balance pass: verify combat uplift of 1–4 Ways (and R15b 5th Way) with unpriced Track B/C Effects and multi-capstone combinations across realms in a dedicated balance harness run (Locked Ruling A1 stat parity is verified at `1.947–1.997 W/pt` on the Waves 1–6 baseline) | systems-designer | Release balance tuning |
| 5 | NPC Way combat uplift & census pass: `npc_dao_chance = 0.5` and `npc_dao_share = 0.25` give exact flat-stat parity (`power_mult = 1.330–1.333` at `dao_premium = 1.0`) and 50-year census passes (`Y50=[3530,1168,260,39,3]`), but NPCs remain abstract without concrete per-node Effects; decide in release balance whether NPCs need a small Effect uplift or remain abstract | NPC Builds, systems-designer | Release balance tuning |
| 6 | May a Progression Edge (`#11`, birth or sect perk) grant an early glimpse before Foundation Establishment or an extra realm glimpse? Not shipped yet; remains an optional future content hook | game-designer | Optional Progression Edge |
| 7 | **Closed 2026-12-02 (`ADR-0016` / `ae49508fb`):** Shipped on `DaoDoScreen`'s 3rd `D1` tab (`TAB_THE_WAY`) with `WayGraphView`, unified `D1` Points counter, and `WayGlimpseModal` | — | — |
| 8 | **Closed 2026-11-10:** Combat is live and The Way ships with full Track B/C Effects and 1 rare Way Art | — | — |
| 9 | Multi-fighter / mass-battle extension (`#83` ◇ *Binh Đạo* and 31 parked multi-fighter records in `design/world/depth/builds/postponed-2026-11-26.json`): restore `#83` *Binh Đạo* only if multi-fighter combat is added post-Alpha | combat / game-designer | Future multi-fighter expansion |
