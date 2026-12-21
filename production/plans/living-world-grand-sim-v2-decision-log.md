# Living World Grand-Sim v2 — Architectural Decision Log, Feature Inventory, Plateau Analysis & Post-Merge Roadmap

- **Branch:** `t3/living-world-grand-sim-depth` (branched from `origin/main` at `bc3ccf12a`)
- **HEAD Covered:** `d0b2c1cf5` (code verified at `5bdfe738f` across 5 Cycle 11 Wave 11A commits `9f3762d69..5bdfe738f`, tracked evidence & Section 11 backlog in `a7d70cc99..d0b2c1cf5`; `2026-12-21`)
- **Master Plan:** [living-world-grand-sim-v2.md](file:///C:/Users/xphuo/.t3/worktrees/my-game/t3-living-world-grand-s-1220254fcf2a9a97/production/plans/living-world-grand-sim-v2.md)
- **Latest Consolidated Gate Report:** [cycle11-final-gate-2026-12-21.md](file:///C:/Users/xphuo/.t3/worktrees/my-game/t3-living-world-grand-s-1220254fcf2a9a97/production/qa/evidence/grand-sim-v2/cycle11-reports/cycle11-final-gate-2026-12-21.md)

---

## 1. Branch Summary & Commit Ledger

Between `2026-12-16` and `2026-12-21`, `t3/living-world-grand-sim-depth` accumulated **16 logical Conventional Commits** across Design (`Phase D0`), Core Implementation (`Phase 0–4`), and 6 iterative Quality/Depth Cycles (`Cycle 2–7`).

| # | Commit | Date | Phase / Cycle | Summary | Diff Stat |
|---:|---|---|---|---|---|
| 1 | `eaf024c0f` | `2026-12-16` | **Phase D0** | Add GDD `#52` (`dynamic-ages-and-lineages.md`), amend GDDs `#50/#51/#26/#28`, ADRs `0017/0014/0011/0007`, UX spec, and sync entity registry (`786` entities, `0` errors). | `15 files`, `+1,798 / -243` |
| 2 | `a9df1bddd` | `2026-12-16` | **Phase 0** | `10×` Observer throughput (`4.42 s/s`, `AC-OG-25 47/50`), 3-part commons-pool floor, asymptotic `HT >= 5` dampener, and Y1400 save compaction (`6.64 MiB` gz). | `47 files`, `+8,101 / -1,274` |
| 3 | `352dcee0e` | `2026-12-16` | **Phase 1** | `StorytellerRules`, `NpcMemories` (`<=16`), 2-beat personal milestones, `DaoLineages`, and lazy EN/VI `ProseComposer`. | `42 files`, `+15,804 / -252` |
| 4 | `a6ec82734` | `2026-12-16` | **Phase 2** | 6 Dynamic Ages, Top-6/cap-9 Great Powers, permanent Ruins, `annual_series`, cached `GameQuery` DTOs, and Smart Auto-Pause (`era_shift`, `great_power_shift`). | `41 files`, `+10,290 / -119` |
| 5 | `bdd2ae2a1` | `2026-12-16` | **Phase 3** | 6 new `GodModeOps`, `5 -> 10` Story Seeds, `GodModeDrawer` Tab 6 `Rules & Forge`, and map-click cursor tools. | `22 files`, `+8,740 / -597` |
| 6 | `09a398f98` | `2026-12-20` | **Phase 4** | `CharacterFinderWindow` (`F`), `WorldLegendsWindow` Tab 6 `World Ledger` charts, `CharacterWindow` Bio v2, 4 new Map Lenses, and C++17 perf recovery. | `97 files`, `+30,401 / -3,343` |
| 7 | `4cb4d3d47` | `2026-12-20` | **Cycle 2** | Living consequence, importance-ranked chronicle, compact `life_ledger`, 3-slot Rollback, and `ape5` `48/48` verification. | `73 files`, `+19,108 / -1,776` |
| 8 | `b4e1d6e54` | `2026-12-20` | **Cycle 3** | Prose craft upgrades, named ledger, Storyteller preset steering, painted portraits, and native C++17 `S2` fast-path. | `66 files`, `+5,189 / -1,005` |
| 9 | `78163820d` | `2026-12-20` | **Cycle 4** | Legend sync, cast logic hardening, prose craft polish, and Observer Mode layout/pause polish. | `56 files`, `+5,759 / -813` |
| 10 | `c79539911` | `2026-12-20` | **Cycle 5** | Relationship integrity guards, unique legends, Vietnamese stem entropy (`>= 0.90`), and same-commit release export proof. | `52 files`, `+2,996 / -417` |
| 11 | `fa667a69d` | `2026-12-21` | **Cycle 6 (Sim)** | 3-way tie guard (`su_do`/`ket_nghia`/`dao_lu`), `widowed` life beats, Era #2 variety, and bit-identical `s=784` reload parity fixes. | `15 files`, `+1,444 / -91` |
| 12 | `b90844741` | `2026-12-21` | **Cycle 6 (Prose)** | Dedicated `cultivation` / `widowed` prose banks, locale-invariant clause deduplication, and zero mortal leaks. | `9 files`, `+2,426 / -158` |
| 13 | `322bc2f14` | `2026-12-21` | **Cycle 6 (UI)** | 9-realm unique palette, painted portrait header in `CharacterWindow`, `CharacterFinderWindow` fit, and colour-blind/lure Vulkan captures. | `31 files`, `+838 / -123` |
| 14 | `f9b0ad562` | `2026-12-21` | **Cycle 7 (Sim)** | Era cadence (`0.0%` forced, 5/5 distinct Era #2), organic sect promotions, `<= 25y` cast quiet gaps, pre-era spouse anchors, and `S8.3` C++17 perf (`4.52 s/s`). | `14 files`, `+1,321 / -201` |
| 15 | `46da716b9` | `2026-12-21` | **Cycle 7 (Prose)** | Zero semicolon-participles (`; <-ing>`), zero `"Nhất Mạch"` VI-in-EN leaks, EN↔VI semantic parity, and mortal split (`416m+384o`). | `9 files`, `+1,439 / -169` |
| 16 | `1669877b6` | `2026-12-21` | **Cycle 7 (UI/QA)** | Stable sect colour assignment, fixed Titans 4-way priority, zero-clip legends, dual-axis `World Ledger` chart, and 22 same-commit Vulkan PNGs. | `33 files`, `+754 / -296` |

---

## 2. Newly Implemented Features Inventory (Grouped by Domain)

### 2.1 Simulation Core & Performance
- **`RatingService` & `FighterCompiler` Dirty Cache:** Stride-4 combat rating batches reuse dirty-invalidated fighter profiles across ticks, lifting release `10×` Observer `ratings=on` throughput from `~1.58–2.26 s/s` baseline to **`4.72 s/s`** (`150.0 ms` mean / `220.9 ms` p99) and **`5.96 s/s`** (`ratings=off`), with `AC-OG-25 = 47/50` overlap at `4.54 s/s`.
- **SoA Marriages & Native C++17 `world_core` Fast-Paths:** `S2_people`, `S7b_auctions`, `S8b_ties`, `S8.3` (`agency_find_vowed_dao_bond_slots`, `agency_resolve_coloc_chunk`, `ms_cast_last_ll_s` monotonic life-ledger cache, `slot_escape_cautious_cnt`/`reckless_cnt` dirty cache) compiled into `world_core` with **`0` MinGW runtime DLL dependencies** (`KERNEL32.dll` + UCRT only), verified at **`256/256` GdUnit4** cases (`20/20` suites) and **`sr/r2r = 25/30 T/T` (`30/30 r2r=T`)** across **`10/10` 200y soaks** (incl. held-out `seed71`).
- **3-Part Commons-Pool Reserve Floor:**
  1. Persisted `m["pool_reserve_floor"] = reserve_mult * maxf(comm_actual, comm_pre_est)` in `WorldMoney.season()`.
  2. Raised `WorldEconomy._flows()` reserve floor to `(reserve_mult_f + 1.0) * maxf(comm_est, m.last_comm_paid)`.
  3. Routed `EventResolver` and `QuestService` `pool:` debits through `MoneyLedger.transfer_above_floor()`. Result: **`0` pool dips across all 10/10 200y soaks** (incl. held-out `seed71`).
- **Monotone `HT >= 5` Dampener:** Asymptotic NPC breakthrough dampener when `living_ht >= 5` (`0.35×` at `5`, `0.10×` at `6`), **strictly exempting player mortal breakthroughs** (`ape5` `48/48` preserved) and bypassed only under explicit `bypass_caps` sandbox rules.
- **Power-Law Kết Đan & Nascent Soul Thermostats:** `npc_gate_base_mult = [1.18, 1.32, 0.88, 1.0]` paired with power-law KD/NA thermostats keeps `NA_min = 45–50` across all `10/10` runs and `7/10` runs within `-9.5%` to `+7.7%` KD drift (`3/10` late-game drift outliers noted in §5.3).
- **Lossless `SAVE_VERSION = 3` Compaction:** Slimmed dead NPC stubs, pruned non-news routine events, and columnar `annual_series` keep Y1400 `.sav` files at **`37.91–44.45 MiB` UTF-8 / `6.17–7.12 MiB` gz** (budget `<= 45 / <= 12 MiB`) with **`1.447 s`** mean release load time (`3/3 ok`, `<= 2.0 s`).

### 2.2 Dynamic Ages, Organic Politics & Ruins
- **6 State-Driven Dynamic Ages:** *Warring Sects*, *Immortal Ascendance*, *Golden Trade*, *Demon Tide*, *Waning Qi*, and *Great Compact*, running on `35–75y` cadences (`min 30y`, `0.0%` forced eras, `lt30 = 0`) with 14 real-consumer world modifiers (`±10–20%`).
- **Organic Great Sect Politics:** Top-6 ranked Great Sects (cap `<= 9` globally) with coalition friction when `#1 > 1.5× #2`, organic promotion/demotion (`1–5` promotions per 200y standard run; `0` `<10y` rank-6 re-entries), organic shatters, and schisms.
- **Permanent Ruins (`<= 64` map / `<= 128` ledger):** Formed from fallen Great Sects, mega-battles, and Hóa Thần falls (`places[id]["status"] = "ruined"`, detached from active markets/links, `max 1–2` per place, delve payouts strictly conserved from enclosing `stash:` or floored `pool:`).
- **Seed+Preset Omen & Schism Jitter:** `5/5` standard seeds roll **5 distinct Era #2 archetypes** (`waning_qi`, `immortal_ascendance`, `golden_trade`, `warring_sects`, `demon_tide`), and splinter sects draw from **79+ unique splinter names** (`4–11` unique schism sources per run).

### 2.3 Special Cast Lives & Dao Lineages
- **`NpcMemories` (`<= 16`), Trait Drift & Formula B Bias:** Compact `{yr, s, kind, ref_id, key, params}` tuples (S11-pruned on dead strangers) with bounded trait evolution (`<= 1` shift per `15y` per NPC) biasing `Formula B` ambitions.
- **Permanent Compact `life_ledger` & 2-Beat Lull-Breakers:** Tracks `seasons_since_life_beat` and fires lightweight `Intent -> Outcome` mini-schemes inside `S8.3` (*Forge Signature Art/Relic*, *Take Protégé*, *Usurp Elder Seat*, *Found Branch Clan*, *Seclusion Trial*, *Ruin Pilgrimage*) plus `widowed` (`SAVE_VERSION = 3` code `14`).
- **3-Way Mutual Exclusion:** Strict mutual exclusion across `su_do` ↔ `ket_nghia` ↔ `dao_lu` enforced in both GDScript and C++17 `tie_queue` resolution (`full_cast_rel = 4 / 16,380` hits, `0.024%`, across `10/10` soaks; `6/10` runs at `0/0/0/0/0/0`).
- **24 Unified Compound Surnames & Locale-Aware `DaoLineages`:** Supports Blood & Master-Disciple (*Sư Môn*) lineages (cap `<= 128`, modest inheritable bonus `<= +8%` cult / `+3%` breakthrough, Dynasty Renown) with clean EN/VI formatting (`House of <Surname>` / `<Surname> Thị Thế Gia`).
- **Pre-Y1200 Spouse Anchors & `<= 25y` Quiet-Gap Triggers:** Pre-era spouse anchors establish family context without leaking onto later remarriages; `RB20 max_gap` across 20 random cast biographies is **`17–21y <= 25y`** across all `10/10` soaks (`8/10` watched-cast max gap `<= 21.75y`).

### 2.4 World History & Bilingual Prose
- **`ProseComposer` EN/VI Paired Banks (`src/gameplay/world/prose_composer.gd`):** Pure stateless resolver expanding persisted `{comp_id, slots}` tuples lazily at `GameQuery` time across EN and VI, enabling live locale switching (`159–163 ms`) with zero save bloat.
- **Dedicated Event Banks:** Dedicated EN/VI banks for `cultivation`, `widowed`, and `betrayer` beats, plus canonical `"Qi Refining"` EN Realm-0 terminology.
- **Importance-Ranked Top-50 Headlines & Deduplication:** `rank_chronicle_events()` surfaces macro history (`24` macro headlines in Y1350–1400 on S11/41/53, `0.0%` routine filler) with locale-invariant clause deduplication (`H_stem` EN `0.905–0.912`, VI `0.901–0.907`).
- **Zero Grammar/Leak Regressions in Soak Gate:** `0` `; <-ing>` semicolon-participles, `0` VI-in-EN leaks, and `0` VI slang leaks (`"lật kèo"` replaced, classical alchemy `"khai hỏa"` scoped).

### 2.5 Observer Mode & God Mode
- **`CharacterFinderWindow` (`F`):** Z6 panel with Z1/Z2 launch, 4 Quick Preset Chips (*Top Titans*, *Rising Prodigies*, *In Active Drama*, *Free Agents / Unmarried*), `TextNorm.fold()` search, `< 1600 px` clamp/tab-swap arbitration, and `[Watch/Locate/Intervene]` actions.
- **`WorldLegendsWindow` Tab 6 `World Ledger`:** Procedural `Control._draw()` dual-axis Okabe-Ito charts (Realm Pyramid/Pop, Top-8 Sect Power/Territory, Spirit-Stone Economy) + Great Powers table + Z1 Dynamic Era Pill (`<= 140 px`).
- **`CharacterWindow` Biography v2:** `<= 16` Memories timeline, live 2-Beat Ambition strip, painted portraits, and clickable 3-Gen `LineageTreeCanvas`.
- **4 Strategic Map Lenses + `MapLensesPopover` + Colour-Blind Modes:** 10 total lenses (`sect_realms` Observer default, `live_dramas`, `titans_relics`, `legacy_ruins`, plus 6 existing) organized as 4 pinned Z4 buttons + `64 px` `[Lenses]` popover (`<= 480 px` at `720p`, hotkeys `1–0`), with live colour-blind toggle and fixed 4-way Titans priority (`Deity Transformation` > `Nascent Soul` > `Legendary Relic` > `Relic Lure`).
- **`ObserverSpotlightStrip` & Calm `"story"` Auto-Pause:** 4-card unobstructed spotlight strip when Z6 is closed; `era_shift` & `great_power_shift` toggles in Z1 Auto-Pause popover (`0` `world_era_change` spam); Observer New Game modal includes the **Storyteller Preset picker** (*Standard*, *Peaceful Dao*, *Turbulent Jianghu*, *Cataclysmic Chaos*).
- **`GodModeDrawer` (6 Tabs / 10 Story Seeds / Rules & Forge / 3-Slot Rollback):** Tab 6 `Rules & Forge` exposes 3 Storyteller presets, 6 clamped dials, 6 new `GodModeOps` (`set_storyteller_rules`, `create_cultivator`, `drop_relic_lure`, `found_sect`, `shatter_sect`, `bless_bloodline`), `10` Story Seeds (incl. *Spark Coalition*), map-click cursor mode (`province` / `tile_drop` / `sect` with `36 px` Z1a pill & `Esc` cancel), live action-cooldown banner, and **3-slot world-scoped Rollback** checkpoints. Verified across **`1,105` headless UI crawl screens (`0/0/0/0`)**.

---

## 3. Key Architectural & Design Decisions (`DEC-01..DEC-22`)

| ID | Decision | Rationale | Alternatives Considered | Consequences |
|---|---|---|---|---|
| **DEC-01** | **`SAVE_VERSION = 3` Additive Schema with Zero New `WorldDB` Tables (`ADR-0011`)** | Preserves backward save compatibility and avoids migration fragility while keeping Y1400 saves compact (`<= 12 MiB` gz). | Bump to `SAVE_VERSION = 4` with separate `memories` / `eras` / `lineages` tables. | All new state lives inside `people[pid]["memories"]`, `world:w_storyteller_rules`, and `world:w_world_ledgers`; requires strict pruning (`<= 16` memories, `<= 128` lineages, `<= 500` annual pts). |
| **DEC-02** | **Strict Observer Watchlist Invariance (`ADR-0002`)** | Watching or inspecting an NPC must never alter simulation RNG or world outcomes. | Allow watched NPCs to draw extra `session.rng` rolls for drama. | Observer state lives in `w_observer_state` only; simulation uses domain-prefixed `RngUtils.stable_hash` streams, verified via 60-season twin-world invariance tests. |
| **DEC-03** | **Read-Only `GameQuery` DTO Boundary & Allowlisted `GameSession` Mutations (`ADR-0006`)** | Decouples `src/ui/` from `WorldDB` internals, enabling per-`state_revision` caching and safe God Mode mutations. | Let UI windows query `WorldDB` dictionaries directly. | `"WorldDB"` is banned in `src/ui/`; `find_characters`, `world_ledgers`, and `map_lens_data` execute in `< 3–8 ms` via `state_revision` caches. |
| **DEC-04** | **Canonical `"Qi Refining"` EN Realm-0 & 100% EN/VI Parity (`ADR-0010`)** | Eliminates mixed `"Qi Condensation"` / `"Qi Refining"` terminology and enforces zero VI-in-EN or EN-in-VI leaks. | Keep legacy `"Qi Condensation"` in older chronicle strings. | Automated CI (`run_l10n_ci.py`, `check_player_prose_tokens.py`) and soak lints enforce `"Qi Refining"` and `0` bare Sino-Vietnamese terms in EN. |
| **DEC-05** | **Immutable Per-World Sect Colour Slots** | Prevents jarring colour swaps (`Băng Tâm Các` magenta→orange) when splinter sects enter/exit the Top-9 set. | Recompute palette slots lexicographically over the current Top-9 set each frame. | Requires persistent `_gsl_sect_color_slot_by_id` keyed by world seed, initializing `s1..s9` in numeric ID order and assigning new entrants only vacated slots. |
| **DEC-06** | **8-Wide Parallel PID-Isolated Soak Verification & Same-Commit Release Gate** | Eliminates temp save-slot collisions during 8-wide 200y soaks and guarantees all PNGs, soaks, and benchmarks match the final DLL SHA-256. | Run sequential soaks or reuse stale PNGs/PCKs across minor fixes. | Every soak uses `_pid%d` temp slots; `[preset.1]` Windows release export is audited via `verify_export_pck.py` and benchmarked idle-host (`PRE_PROCS=0`) after final SCons build. |
| **DEC-07** | **Stateless Lazy `ProseComposer` (`{comp_id, slots}`)** | Cuts save bloat and enables instant live EN↔VI switching (`~160 ms`) without re-simulating history. | Persist pre-rendered EN and VI prose strings in `events` / `memories`. | All `ProseComposer` expansion happens at `GameQuery` time; requires `dedupe_ctx` and historical `realm_index` guards at every query consumer (not just chronicle). |
| **DEC-08** | **Bit-Identical GDScript ↔ Native C++17 `world_core` Parity** | Delivers `>= 4.5 s/s` `10×` Observer throughput without diverging from GDScript reference logic. | Write C++17 fast-paths with approximate heuristics or dynamic MinGW DLLs. | Static C++ runtime (`use_static_cpp=yes`, `0` MinGW deps) + dual-backend parity suites (`world_core_s2_parity_test.gd`, `npc_agency_native_parity_test.gd`). |
| **DEC-09** | **3-Part Commons-Pool Reserve Floor & `MoneyLedger.transfer_above_floor()`** | Prevents `0.43%` seasonal reserve dips and `pool_min_seasons_cover = 0.000s` under trade/event spikes. | Increase tax rates or mint emergency spirit stones into pools. | `0` pool dips across all 9/9 200y soaks while preserving strict `MoneyLedger |gap| < 1e-5`. |
| **DEC-10** | **Asymptotic `HT >= 5` NPC Dampener with Strict Player Exemption** | Keeps late-game Hóa Thần population in the `2–5` band without breaking player mortal ascension (`ape5`). | Hard-cap Hóa Thần globally at `5` including the player. | `HT` stays `3–5` across all 9/9 200y soaks while `ape5` (`48/48`) remains unaffected. |
| **DEC-11** | **Lull-Breaker 2-Beat Milestones in `S8.3` (Zero Arc-Slot Contention)** | Solves `18.5y p95` / `36.25y p99` Special Cast lulls without starving macro multi-stage story arcs. | Expand `active_arcs` cap beyond `70`. | Watched cast pacing stabilizes at `p50 4.0–5.75y`, `p95 10.5–12.5y`, and `0` arc-slot starvation. |
| **DEC-12** | **3-Way Relationship Mutual Exclusion (`su_do` ↔ `ket_nghia` ↔ `dao_lu`)** | Prevents nonsensical overlapping ties (e.g., marrying one's own sworn sibling or master). | Allow overlapping ties and filter only in UI display. | Enforced in both GDScript and C++17 `tie_queue` resolution; `9/9` soaks report `0/0/0/0/0/0` relationship integrity errors. |
| **DEC-13** | **Procedural `Control._draw()` Okabe-Ito Charts & Lineage Trees** | Provides crisp, colour-blind-safe `World Ledger` charts and 3-Gen trees with zero large-art asset bloat. | Pre-bake textures or import third-party charting addons. | Zero new large PNGs; supports live locale/colour-blind redraws, though top-margin and series dash differentiation must be tuned carefully in `_draw()`. |
| **DEC-14** | **Z4 4-Pinned + `[Lenses]` Popover (`<= 480 px` at `720p`)** | Fits 10 strategic map lenses cleanly within the `1280×720` HUD corridor (`>= 300 px` map corridor). | Display all 10 lens buttons inline on the Z4 bar. | `sect_realms` is Observer launch default; `MapLensesPopover` holds the remaining 6 lenses within `z4_w = 448.0 px`. |
| **DEC-15** | **World-Scoped 3-Slot Rollback & `expected_state_revision` Guard** | Lets God Mode players experiment fearlessly with destructive ops (`shatter_sect`) without stale map-click targets. | Global autosave overwrite or unguarded map-click coordinates. | Captures up to 3 world-scoped checkpoints; `Esc` cancels map-click cursor mode cleanly. |
| **DEC-16** | **Dual-Model Clean-Room Blind Audit Loop & `>= 98%` Target Bar** | Prevents single-model blind spots and score inflation by requiring independent zero-context audits from both Neon and Claude. | Rely solely on automated pass/fail soak thresholds. | Surfaced subtle prose, live-query, colour-shift, and determinism seams at `1669877b6` that automated gates missed. |
| **DEC-17** | **`WorldEconomy._sync_cache` Promotion Invalidation, `evict_db_cache` & C++17 `force_full` Clears** | Eliminates live-vs-cold-reload cache drift when minor sects promote to Great Sects or transient C++17 caches hold stale season state. | Rebuild full economy cache unconditionally on every season tick. | `sr/r2r` jumped `20/30 -> 25/30 T/T` (`30/30 r2r = T`; `5/6` standard seeds + `cataclysmic_chaos` `3/3 T/T`); 5 remaining intermittent `F/T` splits documented in §5.3. |
| **DEC-18** | **Power-Law KD/NA Thermostats & Lifespan-Scaled Organic Mortality** | Restores late-game population diversity under extreme presets (`cataclysmic_chaos`) where flat mortality hazards starved Nascent Soul (`NA`) and Special Cast longevity. | Hard-floor `NA` counts or disable mortality hazards in chaotic presets. | Power-law KD thermostat (`pow(220/KD, 2.2)` clamped `[0.45, 1.55]`), soft NA thermostat (`pow(50/NA, 1.6)` clamped `[0.65, 1.85]`), and `life_scale = clamp(150/max(120, base_lifespan), 0.06, 1.0)` on `organic_mortality_hazard_prob` restored Cataclysmic `NA_min >= 45`. *(Correction from Cycle 10 audit: the earlier `cast_100y_distinct_kinds_mean >= 6.02` claim was stale — across all 20 Cycle 10 runs, `AC-NA-19` landed at `p50 = 5.0`, `mean = 4.41–4.98`, `0/20` passing `>= 6.0`, queued for Cycle 11.)* |
| **DEC-19** | **Cast Life Integrity, Betrayal Hygiene & Calm `10×` Story Auto-Pause** | Eliminates unearned betrayals, hostile `ket_nghia` arcs, missing sect-transfer beats, and noisy `10×` auto-pause spam. | Filter nonsensical betrayals only in chronicle/biography display. | `world_db._sync_cast_sect_office_on_put` locks sect/office + `life_ledger`; betrayals require strict positive-trust ties (no `war_enemy`/`blood_feud` provocation) with canonical `[betrayer, betrayed]` ordering; intact `ket_nghia` excluded from hostile arcs; data-driven `coloc_courtship_prob: 0.35`; calm story auto-pause cooldowns yield `74–95` pauses (`18.5–23.8 / 50y`). |
| **DEC-20** | **Live Biography v2 Parity, Witness Symmetry & Paired Top-50 Merging** | Closes the gap between offline chronicle quality and live `CharacterWindow` queries while eliminating EN↔VI witness drift and duplicate macro headlines. | Maintain separate formatting/dedupe rules for chronicle vs. live biography. | Shared `dedupe_ctx` and historical `realm_index` guards in `character_biography_v2()`; 1:1 EN↔VI witness parity (zero `"Các người"`, zero double-`through`, zero double-locative `quanh vùng nơi`, zero chained `— -ing, -ing`); paired Top-50 macro event merging (`sect_shattered > ruin_formed`); `max_coda = 1`. |
| **DEC-21** | **Cold-Boot Immutable `s1..s9` Sect Colours, 67/67 VI Music, Finder Fit & Release RSS** | Prevents live/reload Great Sect colour swaps, fixes `crawl_ui.gd` horizontal overflow, removes banned UI copy, and adds release RSS telemetry. | Assign palette slots dynamically per frame or truncate Finder buttons. | `_canonical_base_sect_slot` locks immutable `s1..s9` colours (`4/4` surviving Great Sects identical RGB across `p4-01`/`p4-09`); 67/67 VI music titles wired into `MusicPlayerWidget`; `CharacterFinderWindow` `0.70` width (`0` `crawl_ui.gd` findings across `1,105` screens); zero banned `"LT"` / `"Loose"` / `"Meddle"` / `"Pick Drop Tile"`; chart headroom + release RSS telemetry (`1,408.13 -> 2,892.87 MB`). |
| **DEC-22** | **Bit-Identical Cycle 8 Perf Micro-Wins** | Lifts `10×` Observer throughput without altering simulation RNG or GDScript↔C++17 parity. | Defer all perf tuning to post-merge Priority 1. | `uint16_t` prune bitmask, hoisted `MoneyNpcOutputs` vectors, deduped `_refresh_season_thermostat`, and `sect_realm_counts` reuse lift idle release smoke to **`4.72 s/s`** (`ratings=on`, `150.0/220.9 ms`) and **`5.96 s/s`** (`ratings=off`). |

---

## 4. Blind Dual Audit Progression & Cycle 7 Plateau Analysis (Why Helium Swarm Was Invoked for Cycle 8)

### 4.1 Scorecard Progression (`76%` Baseline → Cycle 7 `1669877b6`)

Cycles 1–6 focused on iterative engineering, soak/UI/export verification gates, and targeted remediation (`Phase D0–4` → `Cycle 6`). At `HEAD 1669877b6` (Cycle 7), two independent zero-context clean-room blind audits were run against the strict **`>= 98%`** target bar:

| Criterion | `origin/main` Baseline (`bc3ccf12a`) | Cycle 7 Neon Audit (`1669877b6`) | Cycle 7 Claude Audit (`1669877b6`) | Cycle 8 Target |
|---|---:|---:|---:|---:|
| **1. Detailed World Simulation** | `88%` | **`97.0%`** | **`88.0%`** | `>= 98%` |
| **2. Special Cast Character's Life** | `72%` | **`95.5%`** | **`82.0%`** | `>= 98%` |
| **3. World History** | `78%` | **`96.5%`** | **`78.0%`** | `>= 98%` |
| **4. Observer Mode** | `80%` | **`95.5%`** | **`86.0%`** | `>= 98%` |
| **5. God Mode** | `76%` | **`98.5%`** | **`90.0%`** | `>= 98%` |
| **6. Fun & Replayability While World Goes On** | `65%` | **`97.5%`** | **`84.0%`** | `>= 98%` |
| **Overall / Blended** | **`76.0%`** | **`96.8%`** | **`85.0%`** | **`>= 98%`** |

### 4.2 Why Claude Plateaued at `85%` (`85–86%`)
While Neon scored `96.8%` on the strength of passing CI/soak/export metrics, Claude's strict clean-room inspection of raw 200y dumps, live `CharacterWindow` screenshots, and cross-save trajectories uncovered **8 concrete remaining seams** that capped its scores at `78–90%`:
1. **Seed 11 `s=784` Reload Cache Edge:** `8/9` soaks passed `save_reload_continue_bit_identical = true` and `9/9` passed `r2r_identical = true`, but Seed 11 diverged between live continuation and cold reload (`342fb153...` vs `3475a8ca...`) at `s=784 -> 800`.
2. **Live Biography v2 Missing Dedupe & Realm Guard (`query_grand_sim.gd`):** `character_biography_v2()` still passed current `realm_idx` onto old memories (`:1804`) and omitted `dedupe_ctx` (`:1843`), causing `"buoyed by confidence"` 3× and `"Core Formation"` realm leaks on pre-Y1293 memories in live `p4-08`/`p4-12` PNGs even though `query_chronicle.gd` was already fixed.
3. **Transient Sect Colour Shifts & Label Overlap (`map_view.gd`):** Lexicographical linear probing over Top-9 caused `Băng Tâm Các` and `Phượng Minh Cung` to shift colours between `p4-01` (Y1215) and `p4-09` (Y1380), and `"LẠC HÀ TÔNG"` overlapped `"THÚY VI TÔNG"` at Y1380.
4. **EN↔VI Witness Semantic Drift & Grammar Seams (`prose_composer.json` / `.gd`):** EN witness slots had quality adjectives while VI had quantity words (plus rude `"Các người"`), alongside `"Through <time> through the valley,"`, `"quanh vùng nơi"`, chained `"— -ing, -ing"`, dangling inanimate-subject modifiers, and context-mismatched codas.
5. **Paired Top-50 Duplicates & Cross-Feed Clause Repetition:** Single macro events (e.g., `sect_shattered` + `ruin_formed`, `sect_promoted` + `great_power_shift`) consumed 2 Top-50 headline slots, and 28 stock clauses repeated 62× across 139 sentences.
6. **Seed-Hash Era #2 Bias (`dynamic_ages_engine.gd`):** `+0.72` seed-hash primary bias overrode Storyteller presets (`Peaceful` on Seed 11 rolled `waning_qi`; `Turbulent` vs `Cataclysmic` produced identical 5-era sequences clustered near 30y).
7. **Cast Life Coherence Seams:** Missing `life_ledger` beat on sect transfer/office change, unearned/duplicate betrayals (`loyal` NPCs or no prior positive tie), `ket_nghia` pairs entering hostile rivalry without a falling-out beat, `63.75y` watched-cast max gap, and `cataclysmic_chaos` `cast_100y_distinct_kinds_mean = 5.704 < 6.0`.
8. **UI Copy, Chart Polish & Release RSS Telemetry:** Untranslated EN music titles in VI top bar, duplicate map-targeting footer banner, `"LT"` / `"Meddle"` / `"Pick Drop Tile"` copy, `CharacterFinderWindow` truncation, `p4-07` `6.0k` Y-tick overlap, and missing `memory_rss_mb` / `memory_static_peak_mb` in release smoke JSON.

### 4.3 Cycle 8 `gemini-helium-high` Swarm Plan (Breaking `>= 98%`)
To break through `>= 98%` on **both** auditors in one coordinated wave with zero file overlap, Cycle 8 dispatches 3 exclusive-ownership `gemini-helium-high` workers:
- **`@helium-sim`** (`world_sim_core.{h,cpp}`, DLLs, `world_db.gd`, `world_sim_backend.gd`, `npc_*`, `dynamic_ages_engine.gd`, `game_session.gd`): Eliminate Seed 11 `s=784` reload diff (at `s=200/500/784`), enforce sect-transfer ledger sync, betrayal & `ket_nghia` rivalry guards, `<= 22y` watched-cast max gap, `cataclysmic` `kinds >= 6.2`, `0.18–0.22` seed-bias Era #2 preset authority, mid-run KD smoothness (`±10%` incl. held-out `seed=71`), and calm `"story"` auto-pause (`~65–95` pauses/200y).
- **`@helium-prose`** (`query_grand_sim.gd`, `query_chronicle.gd`, `prose_composer.gd`, `{en,vi}/prose_composer.json`, `phase4_gate2_soak.gd`): Add `dedupe_ctx` + historical `realm_index` guard to `character_biography_v2()`, 1:1 EN↔VI witness parity (zero `"Các người"`), fix all remaining grammar/coda-fit defects, merge paired Top-50 events, cap cross-feed clause repeats (`<= 1` per 50 sentences), and expand `phase4_gate2_soak.gd` to full-cast + 3-split reload + grammar lints.
- **`@helium-ui`** (`map_view.gd`, `map_screen.gd`, `god_mode_drawer.gd`, `character_window.gd`, `character_finder_window.gd`, `historical_chart_canvas.gd`, `audio_config.json`, L10n, QA captures/smoke): Lock immutable per-world sect colour slots + label de-overlap, sync `map_lenses_v2.json` legend copy to live swatches, add `title_vi` music titles, unify single targeting prompt / `"Province"` / `"Spirit Stones"` / `"Intervene"`, fix Finder truncation & `p4-07` `6.0k` margin, and record `RSS` / `static_memory_peak_mb` in release smoke.

---

## 5. Cycle 8 — 12-Agent `Gemini Helium (High)` Swarm (Waves 8A/8B/8C) & Final Verification

### 5.1 Swarm Architecture & Specialist Artifacts

Cycle 8 executed across Waves 8A, 8B, and 8C using a **12-agent `Gemini Helium (High)` swarm**:
- **6 Specialist Auditors / Designers:**
  - Performance analysis: [helium-perf-analysis.md](file:///C:/Users/xphuo/.t3/worktrees/my-game/t3-living-world-grand-s-1220254fcf2a9a97/production/qa/reports/helium-perf-analysis.md)
  - Balance & thermostat audit: [helium-balance-audit.md](file:///C:/Users/xphuo/.t3/worktrees/my-game/t3-living-world-grand-s-1220254fcf2a9a97/production/qa/reports/helium-balance-audit.md)
  - Bilingual prose forensics: [helium-prose-forensics.md](file:///C:/Users/xphuo/.t3/worktrees/my-game/t3-living-world-grand-s-1220254fcf2a9a97/production/qa/reports/helium-prose-forensics.md)
  - Cast life & relationship integrity: [helium-cast-integrity.md](file:///C:/Users/xphuo/.t3/worktrees/my-game/t3-living-world-grand-s-1220254fcf2a9a97/production/qa/reports/helium-cast-integrity.md)
  - UX & pixel-level visual audit: [helium-ux-pixel-audit.md](file:///C:/Users/xphuo/.t3/worktrees/my-game/t3-living-world-grand-s-1220254fcf2a9a97/production/qa/reports/helium-ux-pixel-audit.md)
  - Gameplay loop design: [living-world-grand-sim-v2-loop-design.md](file:///C:/Users/xphuo/.t3/worktrees/my-game/t3-living-world-grand-s-1220254fcf2a9a97/production/plans/living-world-grand-sim-v2-loop-design.md)
- **4 Disjoint Code / Data Writers:** Exclusive-ownership lanes covering C++17 `world_core` & GDScript sim core, balance/thermostats & cast integrity, bilingual `ProseComposer` & `GameQuery` consumers, and UI/L10n/audio/chart polish.
- **1 Regression Test Architect:** Expanded GdUnit4 & soak assertions (`256/256` cases across `20/20` suites, 250-check prose/headline/bio lints, 3-split reload parity).
- **1 Release Gatekeeper:** Executed the final same-commit Wave 8C verification suite recorded in [cycle8-final-gate-2026-12-21.md](file:///C:/Users/xphuo/.t3/worktrees/my-game/t3-living-world-grand-s-1220254fcf2a9a97/production/qa/reports/cycle8-final-gate-2026-12-21.md).

### 5.2 Cycle 8 Wave 8C Same-Commit Verification Receipt

| Gate | Wave 8C Observed Result | Status |
|---|---|---|
| **CI Gate Trio** | `0 / 0 / 0` (`run_l10n_ci.py` · `check_player_prose_tokens.py` · `registry.sh validate`; `4,988` UI keys, `0` prose violations, `786` entities) | **PASS** |
| **GdUnit4 Sweep** | `256 / 256` cases across `20 / 20` suites in `8` buckets (`0` fail, `0` err, `0` orphan, `121.3 s` wall, `5.50×` speedup) | **PASS** |
| **Headless UI Crawl (`crawl_ui.gd`)** | `1,105` screens: `0 / 0 / 0 / 0` (`text=0`, `layout=0`, `runtime=0`, `orphan=0`; locale switch `162.19 ms` VI / `157.12 ms` EN) | **PASS** |
| **200-Year Soaks (`10/10`)** | `10 / 10` `P2=True` (`exit=0`, `err_lines=0`; `6` standard seeds + `3` presets + `mortal-seed11`; `NA_min=45–50`, `DK=6.02–6.71`, `pause=74–95`) | **CONCERNS** *(§5.3)* |
| **Prose / Headline / Bio Lints** | `0 / 250` non-zero lints across all `10/10` runs (`max_coda=1`, `0` `"Các người"`, `0` double-`through`, `0` `quanh vùng nơi`, `0` chained `— -ing, -ing`) | **PASS** |
| **Live Vulkan Forward+ PNGs** | `22 / 22` fresh PNGs (`STALE_PNGS=0`, `7/7 EXIT=0`, `err=0`, `4/4` surviving Great Sects identical RGB, `Intervene` unclipped, VI music `"Thương Đội Tơ Lụa"`) | **PASS** |
| **Windows `[preset.1]` Export & PCK** | `ok=true` (`failure_count=0`, `17,905` files, `2.64 GiB`, `0` MinGW deps on `world_core`/`fight_core`, `STOCK_EXIT=1`) | **PASS** |
| **Dead-Idle Release Smoke & RSS** | `4.72 s/s` (`ratings=on`, `150.0/220.9 ms`), `5.96 s/s` (`ratings=off`), `4.54 s/s` (`AC-OG-25`, `47/50` overlap), `1.447 s` Y1400 load (`3/3 ok`), RSS `1,408.13 -> 2,892.87 MB` | **PASS** |

### 5.3 Honest Residual Notes (Transparently Documented)

1. **`sr/r2r = 25/30 T/T` (`30/30 r2r = T`):** 5 remaining intermittent live-vs-cold-reload divergences (`mortal s=200`, `peaceful s=500`, `turbulent s=784`, `seed23 s=200/500`). All `30/30` reloaded-A vs reloaded-B pairs are bit-identical.
2. **`full_cast_rel = 4 / 16,380` (`0.024%`):** 4 single-character edge hits (`mortal`: `dup_same_spouse=1`, `seed71`: `dup_same_spouse=1`, `seed23`: `unexplained_remarriage=1`, `seed37`: `unexplained_remarriage=1`; `6/10` runs `0/0/0/0/0/0`).
3. **`KD` Drift Outside `±10%` (`3/10` Runs):** `seed11 -12.3%`, `seed53 -12.7%`, `seed23 -18.6%` (`7/10` runs inside `-9.5%` to `+7.7%`).
4. **`watched_max_gap > 25y` (`2/10` Runs):** `seed41 36.75y`, `seed37 63.75y` (`8/10 <= 21.75y`; `RB20` bio max gap is `17–21y` across all `10/10` runs).

### 5.4 Cycle 8 Blind Clean-Room Dual Audit Scorecard (`HEAD 2d126c97c`, `>= 98%` Bar)

Both independent zero-context reviewers audited the Cycle 8 Wave 8C verified state (`HEAD 2d126c97c`) against the `>= 98%` bar:

| Criterion | Gemini 4 Neon (`high`) | Cleared `>= 98%`? | Claude Opus 5.5 (`high`) | Cleared `>= 98%`? |
|---|---:|:---:|---:|:---:|
| **1. Detailed World Simulation** | `94.5%` | No | `87%` | No |
| **2. Special Cast Character's Life** | `95.5%` | No | `86%` *(+4% vs C7 `82%`)* | No |
| **3. World History** | `94.0%` | No | `83%` *(+5% vs C7 `78%`)* | No |
| **4. Observer Mode** | **`98.0%`** | **YES!** | `90%` *(+4% vs C7 `86%`)* | No |
| **5. God Mode** | **`98.5%`** | **YES!** | `87%` | No |
| **6. Fun & Replayability** | `95.5%` | No | `83%` | No |
| **Overall / Findings** | **`96.0%`** (`0` P0, `4` P1, `7` P2) | **2 / 6** | **`86.0%`** plain mean (`86.5%` reported; `0` P0, `6` P1, ~`15` P2) | **0 / 6** |

### 5.5 Why We Stopped Here & Exact `>= 98%` Remaining Plateau List

Both reviewers confirmed **zero P0 blockers**, with Observer Mode (`98.0%`) and God Mode (`98.5%`) clearing the `>= 98%` bar on Gemini 4 Neon and strong blind gains on Claude Opus 5.5 in Cast Life (`82% -> 86%`), World History (`78% -> 83%`), and Observer Mode (`86% -> 90%`). Six well-scoped cross-reviewer gaps separate `96.0% / 86.0%` from universal `>= 98%`:

1. **Reload Parity & God Rollback Soak Coverage:** Remaining `5/30` live-vs-cold reload splits (`mortal s=200`, `peaceful s=500`, `turbulent s=784`, `seed23 s=200/500`) plus a soak-level God decree→rollback integration test.
2. **Dedicated Performance & Memory Optimization Round:** Late-game Y1380 throughput/tail latency (`3.46 s/s` / `p99 369/556 ms`) and RSS growth (`1,408 -> 2,893 MB`) — already tracked as Roadmap Priority 1 (§6).
3. **Late-Game KD Drift, GDD Sync & Residual Cast Edge Cases:** Y1230→Y1400 KD drift curve (`3/10` runs outside `±10%`), GDD Nascent Soul target doc sync (`~50` vs legacy `~27`), `4/16,380` residual relationship edge hits (`2` dup same-spouse, `2` unexplained remarriage), and `2/10` watched-gap outliers (`36.75y`, `63.75y`).
4. **Prose Parity & Template Variety:** Non-`ProseComposer` bilingual parity (`#38` `e245907`), Top-6 demotion coda (`#12` `e248386`), cross-biography 5-gram template reuse, and quoted `npc_event` titles.
5. **Quiet-Seed Macro Headline Floor & Mortal Succession:** Quiet-seed macro headline floor (`seed23` `3` macro / `4` wars, `seed37` `2` macro / `9` wars vs `>= 8` target) and mortal-mode soak succession (`mortal_successions = 0`).
6. **Minor UI / God Mode Copy & Chart Polish:** `"Không thể hoàn tác"` above Undo, `"Thiên Đạo veiled"`, `R-2` `"✓"` glyph, Population chart flat-line/overlap, unlabelled `"(160 y)"`, `"Top 6"` 5 rows, `p3-01` duplicate value display, and World/Incarnate/Ripples PNG coverage.

### 5.6 Cycle 10 Verified Status & Dual Blind Audit Scorecard (`cycle10-final-gate-2026-12-21.md`)

Cycle 10 (`git_head = e8d08844125f`, `git_write_tree = 5fd21bde97ff`) delivered **0/0/0** CI, **357/357** GdUnit4 (`26/26` suites), **20/20** `P2=T` soaks (incl. `400y` `s1600`, max `43.25 MiB <= 45 MiB`), **5/5** distinct Era #2 archetypes, **3/3** Mortal successions (`800/800` mortal seasons), **30/30** fresh Vulkan PNGs, and **`[preset.1]` Windows Release Export PASS** (`17,905` files, `STOCK_EXIT=1`, `Y1400 load = 1.455s`, `AC-OG-25 = 4.26 s/s` / `48/50` overlap). Mechanical verdict was **`CONCERNS`** (`0` `FAIL` rows).

| Auditor | Cycle 10 Overall Score | Key Verified Wins | Primary Remaining Gaps Feeding Cycle 11 (`>= 92%` All 6) |
|---|---:|---|---|
| **Gemini 4 Neon (`high`)** | **`88.7%`** | `357/357` GdUnit4, `20/20` KD end-of-run `±10%`, `all_ok=True` god rollback (`25` decrees + `10` seeds), `r2r=80/80`. | Bare VI tokens on EN UI (`1,322` total hits caught by new `crawl_ui.gd` lint), `AC-NA-19` `0/20` (`p50=5.0`), `lvr` `73/80`, `AC-OG-30` `4`/`16`-watch pacing, `seed23` ruins `τ=0.667`. |
| **Claude Opus 5.5 (`high`)** | **`82.0%`** | Zero P0 blockers, clean `save_sizes_by_checkpoint`, real `mortal_successions=3`, honest telemetry. | `ht_ascensions_total=0` telemetry bug (`text_params.realm_index`), post-death `p1` `s=5300` gap bug, inert god-rollback `money_gap_abs` handle + Y1215-only coverage, Mortal `23.0`-stone leak, pin-disc label occlusion + `p4-11b` direct session call, 720p VI slider truncation, `en/dao.json` VI Dao names (`Cân Bằng Dao`), double-counted `sect_war_ended`+`sect_treaty_signed`, drawn-war winner coda, and Era lock-in on `peaceful_dao`/`cataclysmic_chaos`/`400y`. |

### 5.7 Cycle 11 Verification & Blind Dual Audit Scorecard (`HEAD d0b2c1cf5`, `>= 92%` Bar)

- **Provenance:** 100% verified (`61/61` SHA-256 matches, `0/21` tree mismatches against `CODE_HEAD = 5bdfe738f` / `CODE_TREE = bf829cc9`).
- **Key Verified Gains:** `72/72` (`100%`) 200y Observer `lvr` (`76/80` overall, `80/80` `r2r`); `20/20` money conservation (`<= 1.42e-6`, Mortal `2.35e-7`); `20/20` end KD (`209–222`) & `134/141` (`95%`) all-checkpoint KD; `16/16` `Kendall τ = 1.000`; `20/20` `W_max <= 25y` (`max 13.50y`); `0` `semantic_ledger_audit` across `20/20`; `0/0` headline dupes across `20/20`; `AC-OG-30` `16`-watched `84/84` (`100%`); `bare_vi_in_en` cut `-90.1%` (`1,322 -> 131`); `30/30` live Vulkan PNGs + `[preset.1]` Windows export (`0` failures).
- **Dual Blind Scorecard (`HEAD d0b2c1cf5`):**

| Criterion | Claude Opus 5.6 (`high`) | Gemini 4 Neon (`high`) |
|---|---:|---:|
| **1. World Sim** | `86%` *(+2)* | `86%` |
| **2. Cast Life** | `84%` *(+5)* | `87%` |
| **3. World History** | `84%` *(+4)* | `89%` |
| **4. Observer Mode** | `88%` *(+5)* | `87%` |
| **5. God Mode** | `89%` *(+1)* | `90%` |
| **6. Fun & Replayability** | `86%` *(+8)* | `88%` |
| **Overall / Bar (`>= 92%`)** | **`86.2%`** *(+4.2% vs C10 Opus 5.5 `82.0%`; `0` P0, `0/6 >= 92%`)* | **`87.8%`** *(`0` P0, `0/6 >= 92%`)* |

- **Converged Cycle 12 Backlog (Exact Remaining Gap to `>= 92%` Dual Pass):**
  1. Release perf & RSS + 4-way parallel `--god-rollback-soak` (`AC-OG-25 >= 4.0–4.5 s/s`, `tick p99 <= 250 ms`, `S8.3 <= 15 ms`, `RSS <= 2.2 GiB`; `production/todo.md` §11).
  2. `god_mode_ops.gd:6240,6726` 128-lineage cap eviction per `dynamic-ages-and-lineages.md:130` + valid `found_sect` founder in `Y1380` sweep.
  3. `query_chronicle.gd:4779` replace 51-entry hardcoded `_DAO_WAY_EN` with full 304-Dao lookup + translate great-project names (`Đan Lô`, remove `"rose finished"`).
  4. `dynamic_ages_engine.gd:2326` suppress `top6_exit` for shattered sects + distinct wording for already-ruined places.
  5. `AC-NA-19` `p50 >= 6` (cap solitary seclusion beats, boost non-seclusion kinds) + block sworn-sibling lethal duels without prior falling-out + eliminate `9` dup marriages.
  6. `phase4_gate2_soak.gd:3062` Mortal bot cultivation/recruiting fix (`realm < player.realm` blocked Qi Refining player) + restore `0`-watched `[2,8]` band + tighten `4`-watched `[7,14]`.
  7. Remaining `~112` genuine EN UI bare VI leaks (`game_query.gd:3578` Rankings, `WorldLegends:dynasties`, `Talismans`, `Save/Load`, `Wiki`), watched-pin/route/sprite occlusion (`p4-12b`, `p4-15`), `Titans & Relics` CB palette, `B06` shared-process `0xC0000005` crash, `4/80` `lvr` (`400y` & Mortal), and stale `world_core_s2_parity_test.gd:882`.

---

## 6. Post-Merge Future Roadmap (User-Requested Priorities)

### Priority 1 — Dedicated Performance & Game-Speed Optimization Round *(User-Requested `2026-12-21`)*
- **Cut Full-Tick & `S8.3` Wall Time Further:** Drive early-game `WorldTicker.tick()` well below `158.1 ms` / `228.2 ms` p99 (`S8.3 < 16.56 ms`) and late-game Y1380 `S8.3` well below `22.37 ms`.
- **Lift Release `10×` Throughput Past `6–8 s/s`:** Push uncontended `10×` Observer `ratings=on` from `4.52–4.54 s/s` into the `6–8+ s/s` range via deeper C++17 native batching (`S2`, `S7`, `S8.3`, `S11`).
- **Measure & Optimize Late-Game `p95`/`p99` Tick Latency:** Profile and flatten late-game Y1380+ spikes (currently `194.8 ms` mean / `370.7 ms` p99, `3.90 s/s`).
- **Speed Up 200-Year Headless Soaks:** Reduce 8-wide 200y soak wall time (`639.1 s`) for faster CI and balance iteration.

### Priority 2 — Optional Gameplay-Loop Juice Pass
- **Year-1201 Immediate Opening Flashpoints:** Seed 1–2 crisp early-game conflicts/rivalries right at Y1201 so Observer Mode hooks the player within the first minute.
- **1-Click "Jump & Follow Drama":** Direct button from chronicle headlines and auto-pause toasts to center camera, open `CharacterWindow`, and toggle `Watch` in one click.
- **Interactive "Ripple Result" Feedback Cards:** Concise post-intervention summary card after God Mode decrees/seeds showing immediate world, sect, and cast ripples.
