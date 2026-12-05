# Act V Geopolitics, World Eras & Mythic Phenomena — Final Verification & Completion Report (2026-12-05)

**Campaign Title:** *Grand Geopolitics, World Eras & Mythic Phenomena* (*Thiên Hạ Đại Thế — Tông Môn Tranh Bá, Kỷ Nguyên Linh Khí & Kỳ Tượng Thương Khung*)  
**Date:** 2026-12-05  
**Companion Reports:**
- Act I: [overnight-content-depth-2026-12-05.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/overnight-content-depth-2026-12-05.md) (committed at `b1402a322`)
- Act II: [act2-content-depth-2026-12-05.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/act2-content-depth-2026-12-05.md)
- Act III: [act3-connected-world-2026-12-05.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/act3-connected-world-2026-12-05.md)
- Act IV: [act4-living-cast-2026-12-05.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/act4-living-cast-2026-12-05.md) (committed at `3139c1d8b`)

**Scope:** Six canonical geopolitical mutations in `SectPolitics` & `ScriptedWorldEvents` (`sect_diplomacy`, `sect_war_start`, `sect_war_end`, `trade_partnership`, `royal_marriage`, `vassal_loyalty` + non-collapsing `border_clash` 5% indemnity resolution), three macro world-era mutations in `GreatProjectsSim` & `ScriptedWorldEvents` (`region_qi_shift`, `great_project_start`, `technique_dissemination`), `+60` new scripted world events / `+180` branches (`108 → 168` events / `324 → 504` branches: `24` Geopolitical, `20` World Eras/Wonders/Qi, `16` Wild World Phenomena), `+40` playable interactive hooks (`521 → 561`), `+60` bilingual reactive `world_flag_lines` (`wfl_61..120`, `60 → 120`), `+2` comprehensive GdUnit4 unit suites (`16` new test cases), full strictly-serial verification across every regression/probe/balance/UI/L10n/compendium gate, and fresh Windows release export.  
**Working Tree Status:** Verified 100% green, uncommitted (ready for review & selective commit; `design/audio/`, `prototypes/audio/`, and parallel-lane `design/gdd/` strictly untouched).

---

## 1. Executive Summary & Cumulative Acts I–V Living-World Totals

### Mission & Five-Act Living-World Progression
- **Act I (*Chronicle of the New Era*):** Built `ScriptedWorldEvents` and Multi-Stage Life-Phase Portraits (`p0 → __p1 → __p2`), introducing `16` aging Young Seeds, `16` romance-ready Heroines, `48` scripted milestones (`Y1204–Y1268`), `20` stories, `36` hooks, and `68` new portraits.
- **Act II (*Hundred Sects Contending & Beauties of the Dao*):** Extended the continent to a full 150-year horizon (`Y1200–Y1350`) with `22` Phase-2 `dao_lu` / grown-seed sequels (`+74` events), `18` existing young standouts upgraded to 3-phase aging (`34` live-aging characters total), `43` middle-sect expansion (`+16` casts, `24` crises to `Y1345`, `100` deepened places), and `52` new portraits.
- **Act III (*The Connected Web*):** Wired systemic world ripples (`sect_relations`, `market_shock`, `reveal_places`, `place_scar`) onto `43` scripted events / `116` branches, connected `50/50` active sects with `+180` cross-sect ties (`35.7%` cross-sect), added `10` multi-sect ensemble sagas (`+38` events), `20` crisis hooks, `12` world-connected quest templates, and `100` reactive dialogue/bond/rumor entries across `20/20` regions.
- **Act IV (*Living Cast*):** Added autonomous `CastLifeEngine` in `WorldTicker` S8 across `66` featured cast, `16` timed & pool-refill cast arrivals (`12F + 4M`, `Y1214–Y1295`) with `16` newly painted portraits (`2,102` installed cast portraits), `8` 3-stage NPC-to-NPC courtship arcs (`24` stages) with hard `is_player_courting` protection, `36` autonomous scenarios, `+28` hooks, `+16` arrival `person_lines`, and `+24` `world_flag_lines`.
- **Act V (*Grand Geopolitics, World Eras & Mythic Phenomena*):** Elevates the continent from character-level drama to macro-historical statecraft, ecological epochs, and mythic wonders across all 150 years (`Y1208–Y1346`):
  1. **Grand Geopolitics (`24` events / `72` branches, `swe_geo_01..24`, `Y1208–Y1338`):** Five major sect wars (`swe_geo_01..05`, mediable via `ev_a5_geo_05..08` player hooks or fought live via `SectPolitics` & `CastLifeEngine` war scenarios), five defensive pacts (`swe_geo_06..10`), four deep rivalries/schisms (`swe_geo_11..14`), four dual-market trade charters (`swe_geo_15..18`), four dynastic alliance weddings (`swe_geo_19..22`, pinning `dao_lu` while honoring `CastLifeEngine.is_player_courting`), and two middle-sect vassal autonomy/tribute pivots (`swe_geo_23..24`).
  2. **World Eras, Wonders & Spiritual-Qi Epochs (`20` events / `60` branches, `swe_era_01..20`, `Y1209–Y1340`):** Regional Golden Ages and Great Droughts that physically shift spiritual-qi densities and elemental shares across entire regions (`region_qi_shift`), scripted Great Project foundings (`great_project_start`) that sects and players organically fund under Formula H conservation, and martial/dao technique breakthroughs disseminated to sect elders & disciples (`technique_dissemination`).
  3. **Mythic & Wild World Phenomena (`16` events / `48` branches, `swe_phen_01..16`, `Y1219–Y1346`):** Continental wonders — Spirit Beast Pilgrimage, Star-Iron Meteor Shower, Sword Mound Resonance, Crimson Lotus Tide, Grand Arts Convocation, Apothecary Crusade, Rogue Free Academy, Alchemy Olympiad, Phantom Night Market, Twin Mines Reversal, Beast-Tamers Compact, Anti-Monopoly Charter, Mirror Mirage Island, Dao Synthesis Debate, Tribulation Beacon, and Century Lanterns — combining diplomacy, regional qi shifts, Great Projects, trade corridors, and disseminated techniques with `40` playable hooks and `60` bilingual reactive world-flag lines.

### Cumulative Acts I–V Living-World Totals

| Domain / Artifact | Before Act I | After Act I (`b1402a322`) | After Act II | After Act III | After Act IV (`3139c1d8b`) | After Act V (2026-12-05) | Act V Delta | Combined Acts I–V Delta |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `assets/data/world_scripted_events.json` — events / branches (world-mutating) | `0` / `0` | `48` / `144` | `108` / `324` | `108` / `324` (`43` / `116`) | `108` / `324` (`43` / `116`) | **`168` / `504`** (`103` / `296` mutating) | **`+60` events / `+180` branches** | **`+168` events / `+504` branches** |
| `assets/data/events_hooks.json` — interactive hook templates | `395` | `431` | `473` | `493` | `521` | **`561`** | **`+40`** (`16` geo + `12` era + `12` phen) | **`+166` hooks** |
| `npc_dialogue_lines.json` — reactive `world_flag` / `bond` / `regional_rumours` | `0` / `0` / `0` | `0` / `0` / `0` | `0` / `0` / `0` | `36` / `24` / `40` | `60` / `24` / `40` | **`120` / `24` / `40`** (`184` bilingual entries) | **`+60` `world_flag_lines`** (`wfl_61..120`) | **`+184` reactive dialogue/rumor entries** |
| `assets/data/events_stories.json` — stories / story events | `92` / `128` | `112` / `199` | `134` / `273` | `144` / `311` | `144` / `311` | **`144` / `311`** | `0` | **`+52` stories / `+183` events** |
| `assets/data/quest_templates.json` — quest templates | `42` | `42` | `42` | `54` | `54` | **`54`** | `0` | **`+12` templates** |
| `assets/data/npc_dialogue_lines.json` — bespoke `person_lines` (VI & EN) | `8` | `8` | `8` | `32` | `48` | **`48`** | `0` | **`+40` bespoke voices** |
| `assets/data/world_history.json` — living / total people (+ live arrivals) | `1,784` / `1,945` | `1,816` / `1,977` | `1,832` / `1,993` | `1,832` / `1,993` | `1,832` / `1,993` *(+`16` arrivals)* | **`1,832` / `1,993`** *(+`16` arrivals → `2,009` authored cast)* | `0` | `+48` Y1200 / **`+64` total authored cast** |
| `assets/data/world_history.json` — authored `ties` (cross-sect coverage) | `2,072` | `2,168` | `2,216` | `2,396` (`855`, `50/50`) | `2,396` (`855`, `50/50`) | **`2,396`** (`855` cross-sect = `35.7%`, `50/50` sects) | `0` static *(+live dynastic/cast ties)* | **`+324` authored** + autonomous tie engine |
| `assets/data/cast_life_events.json` — featured / arrivals / courtships / scenarios | `0` | `0` | `0` | `0` | `66` / `16` / `8` (`24` stg) / `36` | **`66` featured · `16` arrivals · `8` courtships (`24` stg) · `36` scenarios** | `0` | **`+66` / `+16` / `+8` / `+36`** |
| `assets/data/world_place_lore.json` — deepened places (`20/20` regions) | `0` | `36` | `136` | `136` | `136` | **`136`** (`1,494` total) | `0` | **`+136` deepened places** |
| `assets/portraits/portraits.json` — installed cast portraits (`__p1`/`__p2`) | `1,966` (`0`) | `2,034` (`36`) | `2,086` (`72`) | `2,086` (`72`) | `2,102` (`72` phase) | **`2,102`** (`72` phase: `38` `__p1`, `34` `__p2`) | `0` (`$0.00` Act V API spend) | **`+136` installed portraits** (`148` calls, `$2.25` token-rate) |
| `assets/data/l10n/{en,vi}/` P0 / P1 data records (+ UI keys) | `100%` | `11,210` / `7,033` | `11,348` / `7,061` | `11,428` / `7,061` | `11,456` / `7,061` | **`11,496` P0 / `7,061` P1** (+`3,798` UI) | **`+40` P0** (`+180` WSE + `+60` WFL) | **`1.0000 / 1.0000`**, `0` violations, `G_tofu=0` |
| `site/data/*.data.js` (Compendium bundle) | `29/29` | `29/29` (`749.11 MB`) | `29/29` (`752.86 MB`) | `29/29` (`752.90 MB`) | `29/29` (`752.90 MB`) | **`29/29 PASS`** (`4,476` files, `752.90 MB`) | `0` regressions | `5,050` search deep-links |
| `tests/` GdUnit4 suite (`--all --jobs 10` + `--isolate`) | `350` / `2,752` | `351` / `2,754` | `351` / `2,758` | `352` / `2,767` | `353` / `2,772` | **`355` units / `2,793` cases** (`83/83` buckets green) | **`+2` units (`+16` Act V cases)** | **`+5` units / `+41` cases** |
| `build/windows/TenThousandDaos.pck` | `2,216,705,819 B` | `2,317,860,652 B` | `2,394,357,660 B` | `2,395,363,821 B` | `2,417,164,937 B` | **`2,199,115,236 B`** (`2.05 GiB`) | `-218.05 MB` *(post-refactor merge)* | Clean release PCK |

---

## 2. Engine Summary (Geopolitics & Macro World-Era Mutations)

### 2.1 Six Geopolitical Mutations (`SectPolitics` + `ScriptedWorldEvents`)
Implemented across [`src/gameplay/sects/sect_politics.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd) (`+248` lines) and [`src/gameplay/world/scripted_world_events.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd) (`L614–L793`):
1. **`sect_diplomacy`** ([`_apply_sect_diplomacy`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd#L614-L634) → [`SectPolitics.set_diplomatic_state`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd#L1293-L1357)): Bidirectional `"peace" | "pact" | "feud" | "truce"` transitions with coherent attitude floors/caps (`>= +45.0` for `"pact"`, `<= -45.0` for `"feud"` so seasonal F7 decay doesn't immediately undo scripted treaties), canonical non-positive `grudge` updates (`[-100.0, 0.0]`), truce timers, fallen-sect safety skips, and active-war protection (never overwrites an active `"war"` without explicit `close_scripted_war`).
2. **`sect_war_start`** ([`_apply_sect_war_start`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd#L637-L660) → [`SectPolitics.open_scripted_war`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd#L1363-L1428)): Opens canonical `world:w_wars` records, pushes mutual hostility (`attitude <= -55.0`, `grudge -= 15.0`), prevents duplicate wars on already-warring pairs, immediately exposes active wars to `CastLifeEngine.active_sect_wars(db)` (unlocking live Act IV war scenarios!), and introduces the safe `"border_clash"` goal ([`sect_politics.gd:2034`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd#L2034)) resolving via a 5% treasury indemnity transfer (zero money created/destroyed; never collapses a Great Sect).
3. **`sect_war_end`** ([`_apply_sect_war_end`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd#L663-L679) → [`SectPolitics.close_scripted_war`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/sects/sect_politics.gd#L1433-L1478)): Cleanly closes active wars in `world:w_wars`, synchronizes both sects' `wars`/`relation`/`truce` fields, and supports ceasefire transitions straight to `"truce"` or `"pact"` (`attitude >= 45.0`, clearing stale truce timers).
4. **`trade_partnership`** ([`_apply_trade_partnerships`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd#L682-L709)): Pairs diplomatic attitude/optional `"pact"` elevation with bounded dual-market `event_shocks` (`delta ∈ [-0.35, +0.35]`, `duration_seasons ∈ [1, 12]`) applied identically to both partner sects' `WorldEconomy` markets under strict price clamps.
5. **`royal_marriage`** ([`_apply_royal_marriages`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd#L712-L771)): Pins `dao_lu` between living unattached spouses via `Ties.add_pinned(...)` while honoring `CastLifeEngine.is_player_courting(...)` and existing-`dao_lu` guards; independently settles the diplomatic treaty (`end_war`, `set_pact`, attitude boost, grudge clear) even when the personal pin is skipped by the player-agency guardrail.
6. **`vassal_loyalty`** ([`_apply_vassal_loyalty`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd#L774-L793)): Shifts minor-sect `loyalty` clamped to `[0.0, 100.0]` and recomputes canonical `loyalty_state` (`loyal` / `restless` / `defiant`) via `SectPolitics.loyalty_state(gd, loy)`.

### 2.2 Three Macro World-Era Mutations (`GreatProjectsSim` + `ScriptedWorldEvents`)
Implemented across [`src/gameplay/world/great_projects_sim.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/great_projects_sim.gd) (`+108` lines) and [`src/gameplay/world/scripted_world_events.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd) (`L889–L1059`):
1. **`region_qi_shift`** ([`_apply_region_qi_shifts`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd#L889-L945)): Deterministically ranks a region's places by `(density desc, major_tier desc, id asc)`, clamps `d_density ∈ [-0.15, +0.20]` and `max_places ∈ [1, 12]`, and applies canonical `MapChange.scar(...)` density & Wu Xing elemental-share shifts (powering Golden Ages, Great Droughts, and celestial phenomena).
2. **`great_project_start`** ([`_apply_great_project_starts`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd#L948-L972) → [`GreatProjectsSim.open_scripted_project`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/great_projects_sim.gd#L608-L709)): Opens a canonical `PHASE_FUNDING` work order (`pool_lt = 0`, zero spirit stones minted) honoring province concurrency, active-work, damaged/unpaid, and max-stage (`N_k`) guards so organic `WorldMoney._treasury_rule`, `GreatProjects.season_step`, and `GreatProjects.pledge_player` advance it seamlessly.
3. **`technique_dissemination`** ([`_apply_technique_dissemination`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd#L975-L1059)): Grants a validated công pháp template to the named inventor at `layer` and deterministically disseminates `max(1, layer - 1)` to up to `clampi(recipients, 0, 8)` highest-realm living non-player, non-beast sect disciples who do not already hold it, marking `mark_s2_dirty` and invalidating cached power cleanly.

### 2.3 Core Engineering Invariants Verified
- **Formula H Conservation:** All 9 new Act V mutations mint/destroy **zero** spirit stones (`pool_lt = 0`, `border_clash` uses pure `sect → sect` treasury transfer, `trade_partnership` touches market price modifiers only). Verified `|gap|_max <= 4.641e-7` (`rel = 1.414e-13`) across 150 years and `<= 4.298e-7` (`240/240` zero-gap seasons) across both 60-year macro seeds.
- **Zero `session.rng` Draws & Determinism:** Every Act V mutation uses deterministic sorting/hashing (`0` draws from `session.rng`), explicitly asserted in both `scripted_geopolitics_test.gd` (`9/9`) and `scripted_world_eras_test.gd` (`7/7`), with save/load idempotency and cross-run determinism verified.

---

## 3. Act V Content Breakdown

Deterministic idempotent merger: [`tools/design/world/merge_act5_2026_12_05.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/merge_act5_2026_12_05.py)  
Staging packs: [`design/world/depth/act5_2026_12_05/`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act5_2026_12_05) (`pack_act5_geopolitical_events.json`, `pack_act5_geo_hooks_and_dialogue.json`, `pack_act5_eras_wonders_and_qi.json`, `pack_act5_wild_world_phenomena.json`)

| Act V Pillar | Events / Branches | Horizon | Playable Hooks (`ev_a5_*`) | Reactive `world_flag_lines` | Active Mutation Types Across Branches |
|---|---:|---|---:|---:|---|
| **Geopolitics (`swe_geo_01..24`)** | `24` / `72` | `Y1208–Y1338` | `16` (`ev_a5_geo_01..16`) | `24` (`wfl_61..84`) | `sect_diplomacy` (`38`), `trade_partnership` (`27`), `royal_marriage` (`12`), `sect_war_start` (`10`), `vassal_loyalty` (`9`), `sect_war_end` (`3`), `sect_relations` (`53`), `market_shock` (`8`), `place_scar` (`6`) |
| **World Eras & Wonders (`swe_era_01..20`)** | `20` / `60` | `Y1209–Y1340` | `12` (`ev_a5_era_01..12`) | `20` (`wfl_85..104`) | `market_shock` (`58`), `region_qi_shift` (`29`), `vassal_loyalty` (`25`), `great_project_start` (`12`), `technique_dissemination` (`12`), `sect_relations` (`12`) |
| **Mythic Phenomena (`swe_phen_01..16`)** | `16` / `48` | `Y1219–Y1346` | `12` (`ev_a5_phen_01..12`) | `16` (`wfl_105..120`) | `market_shock` (`25`), `region_qi_shift` (`24`), `sect_diplomacy` (`21`), `trade_partnership` (`12`), `great_project_start` (`9`), `technique_dissemination` (`9`), `vassal_loyalty` (`7`) |
| **Total Act V** | **`60` / `180`** | **`Y1208–Y1346`** | **`40`** | **`60` (`wfl_61..120`)** | **`180/180` branches carrying `set_world_flags` + systemic world mutations** |

---

## 4. Complete Verification Matrix (Strictly Serial Execution — Zero Overlapping Godot Processes)

### 4.1 Full GdUnit4 Regression Suite (`--all --jobs 10` + `--isolate`)
- **Full Parallel Run (`python -I tools/run-tests-balanced.py --all --jobs 10`):**
  - Scope: **`355` units / `2,793` total cases** (`83` buckets), wall **`385.4 s`** (serial sum `3,575.6 s`, **`9.28×`** speedup), `0` errors, `0` orphans.
  - **`82/83` buckets passed immediately**, including both new Act V test suites ([`scripted_geopolitics_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/scripted_geopolitics_test.gd) `9/9` in `B73` and [`scripted_world_eras_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/scripted_world_eras_test.gd) `7/7` in `B74`), [`cast_life_engine_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/cast_life_engine_test.gd) (`B71`), [`world_connectedness_and_ripples_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/world_connectedness_and_ripples_test.gd) (`B76`), [`scripted_world_events_and_life_portraits_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/scripted_world_events_and_life_portraits_test.gd) (`B75`), [`world_core_s2_parity_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/world_core_s2_parity_test.gd) (`B29`), [`world_core_native_parity_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/world_core_native_parity_test.gd) (`B78`), and all `4/4` `combat_parity_test.gd` shards (`B80–B83`).
- **1 Diagnosed & Re-Verified Bucket Item (`--isolate`, Serial):**
  1. `B08` — [`tests/integration/l10n/ui_l10n_ime_refresh_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/l10n/ui_l10n_ime_refresh_test.gd): Known 10-way parallel CPU contention micro-timing (`52.85 ms` vs `< 50.0 ms` live locale switch budget) → **`4/4` PASS in `--isolate` (`14.3 s`)**.
- **Final Verdict:** **`355/355` units · `2,793/2,793` cases · `83/83` buckets · `0` errors · `0` failures · `0` orphans.**

### 4.2 150-Year Live Act V Geopolitics & World-Eras Probe
Script: [`tools/design/world/probe_act5_world_history_150y.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/probe_act5_world_history_150y.gd) — Seed `101`, Years `1200 → 1350`, wall **`75.1 s`**, **`PROBE VERDICT: PASS`** (`exit 0`).

| Probe Dimension (Seed `101`, `1200 → 1350`) | Measured Live Result | Verdict |
|---|---|---|
| Scripted world events fired (`due / fired / missed / skipped_dead / skipped_no_branch`) | **`168 / 168 / 0 / 0 / 0`** (`24` geo + `20` era + `16` phen + `108` Acts I–III) | **PASS** |
| Geopolitical mutations fired (`diplomacy / wars_started / trade / marriages / vassal_loyalty`) | **`23` diplomacy · `5` wars_started · `10` trade_partnerships · `4` royal_marriages · `21` vassal_loyalty** | **PASS** |
| Live wars & `CastLifeEngine` cross-system interplay | **`18` distinct wars** in `w_wars` (peak `3` concurrent) · **`17` `CastLifeEngine` war scenarios** (`63` total) | **PASS** |
| Royal marriage `dao_lu` pins (`Y1217`, `Y1237`, `Y1262`, `Y1324`) | **`4 / 4` `dao_lu_pinned = true`** (all 8 spouses alive & pinned on event fire) | **PASS** |
| Diplomatic web state (peak / Y1350 final) | Peak **`20` pact / `55` feud** pairs · Y1350: `17` pact, `54` feud, `1,161` peace, `0` active wars | **PASS** |
| World-era mutations (`qi_shifted_places / projects_started / tech_dissem / tech_recipients`) | **`130` qi-shifted places** (`place_scars: 0 → 139`) · **`6` scripted projects** (`GP: 8 → 48`) · **`7` tech disseminations / `28` recipients** | **PASS** |
| Market shocks & seasonal ripples | **`57 / 57` market shocks fired & expired cleanly** (`170` active-shock seasons; `47` `market_shock` + `10` `trade_partnership`; `70` `sect_relations`) | **PASS** |
| Live `DialogueVoice` Act V `world_flag_lines` (`wfl_61..120`) at Y1350 | **`60 / 60` live flags active at Y1350 · `60 / 60` VI · `60 / 60` EN · `0` errors / `0` token leaks** | **PASS** |
| Macro invariants (`s1` @ Y1260, Great Sects, `d_scale`, MoneyLedger) | **`s1` Y1260: `thriving`, `0` wars, treasury `123,603.6`** · **`7/7` great sects active (`0` collapsed)** · `d_scale_in_band = true` · `\|gap\|_max = 4.641e-7` (`rel = 1.414e-13`) | **PASS** |

### 4.3 60-Year 2-Seed Macro Balance Probe (`world_sim.gd` WITH Full Acts I–V Live)

| Metric (`--years 60 --ratings off --out none --json`) | Seed `101` (`1200 → 1260`) | Seed `202` (`1200 → 1260`) | Status |
|---|---:|---:|---|
| Simulation throughput (`ms_per_season`) | `110.32 ms/season` | `114.21 ms/season` | **PASS** |
| `d_scale_in_band` (`[0.50, 2.00]`) | **`true`** (`0.6098..1.8599`) | **`true`** (`0.6097..1.8598`) | **PASS** |
| `d_scale` (`beast / herb / ore / special`) | `0.6098 / 1.7486 / 1.8281 / 1.8599` | `0.6097 / 1.7316 / 1.8312 / 1.8598` | **PASS** |
| `\|gap\|_max` (MoneyLedger Formula H conservation) | **`3.394e-7`** (`240/240` zero-gap) | **`4.298e-7`** (`240/240` zero-gap) | **PASS** |
| `ac_re_37_violations` | **`0`** | **`0`** | **PASS** |
| `hoard_violations` (`max_ratio` / `70` windows) | **`0`** (`0.862`) | **`0`** (`0.820`) | **PASS** |
| Great Sects health (`7/7`) | **`7/7` `thriving`**, `0` collapses | **`7/7` `thriving`**, `0` collapses | **PASS** |
| `s1` (*Thiên Xu Tông*) at `Y1260` | **`thriving`**, `11` holdings, `8` vassals, treasury `127,098.2`, **`0` wars** | **`thriving`**, `11` holdings, `9` vassals, treasury `113,899.2`, **`0` wars** | **PASS** |
| Great Projects (`total / founded / intact / completed`) | `46 / 38 / 13 / 6` | `48 / 40 / 14 / 7` | **PASS** |
| Living cultivators (`end / min`) | `5,000 / 4,999` | `5,000 / 4,999` | **PASS** |

### 4.4 Headless UI Crawler, Final L10n CI (with Godot `font_check`) & Compendium Verification
- **Headless UI Crawler (`tools/qa/crawl_ui.gd` → [`ui-crawl-act5-2026-12-05.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act5-geopolitics-eras-2026-12-05/ui-crawl-act5-2026-12-05.json)):** **`PASS` (`exit 0`)** — **`632` screens visited**, **`runtime_findings = 0`**, **`orphan_delta = 0`**, **`raw_l10n_key = 0`** (`36` text findings are strictly expected synthetic `placeholder_art` tooltips in `Window:rankings:populated`; `9` layout findings are expected empty-bar/empty-log `zero_size` controls before fill).
- **Full L10n CI (`python -I tools/l10n/run_l10n_ci.py`):** **`PASS` (`exit 0`)** — `C_ui(vi/en)=1.0000/1.0000 (3,798 keys)` | `C_data_P0(vi/en)=1.0000/1.0000 (11,496 recs)` | `C_data_P1(vi/en)=1.0000/1.0000 (7,061 recs)` | `K_collision=0` | `world_history_bare_hv=0/1,009` | `data_bin_l10n_bytes=0` | `preset1_ok=True` | `G_tofu=0` | `H_ratio=[1.4375, 1.5000]` | `bbox_clips=0` | `violations=0`.
- **Compendium Verification (`python -I tools/site/verify_site.py`):** **`29/29 PASS` (`0` failures)** — `28` site files (`23.38 MB`) + `4,448` media files (`729.52 MB`) = `4,476` files (`752.90 MB`); `5,050` searchIndex deep-links, WASM smoke test PASS, Node VM `EntityTooltip` `11/11` types resolved (`0` undefined/NaN).

### 4.5 Fresh Windows Release Export & Serial Headless Boot Receipt
- **Cache Refresh:** `"C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . --import` → **`exit 0`** in **`22.15 s`**.
- **Export Command:** `"C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . --export-release "Windows Desktop" build/windows/TenThousandDaos.exe` → **`exit 0`** in **`47.19 s`**.
- **Exported Artifacts (`build/windows/`):**

| File | Exact Size (Bytes) | Timestamp (Local) |
|---|---:|---|
| [`TenThousandDaos.exe`](file:///C:/Users/xphuo/IdeaProjects/my-game/build/windows/TenThousandDaos.exe) | `109,212,160` | `2026-12-05 15:21:27` |
| [`TenThousandDaos.console.exe`](file:///C:/Users/xphuo/IdeaProjects/my-game/build/windows/TenThousandDaos.console.exe) | `188,928` | `2026-12-05 15:21:27` |
| [`TenThousandDaos.pck`](file:///C:/Users/xphuo/IdeaProjects/my-game/build/windows/TenThousandDaos.pck) | `2,199,115,236` | `2026-12-05 15:22:01` |
| [`fight_core.windows.template_release.x86_64.dll`](file:///C:/Users/xphuo/IdeaProjects/my-game/build/windows/fight_core.windows.template_release.x86_64.dll) | `2,016,256` | `2026-12-05 15:22:01` |
| [`world_core.windows.template_release.x86_64.dll`](file:///C:/Users/xphuo/IdeaProjects/my-game/build/windows/world_core.windows.template_release.x86_64.dll) | `834,560` | `2026-12-05 15:22:01` |

- **Headless Boot Checks (Strictly Serial Runs):**
  - `build/windows/TenThousandDaos.exe --headless --quit-after 5` → **`exit 0`**, `0` script/PCK/GDExtension errors.
  - `build/windows/TenThousandDaos.console.exe --headless --quit-after 5` → **`exit 0`**, `0` script/PCK/GDExtension errors (only expected `DirAccess` notices for unpopulated optional `res://assets/audio/*` subdirectories owned by the separate audio thread).
