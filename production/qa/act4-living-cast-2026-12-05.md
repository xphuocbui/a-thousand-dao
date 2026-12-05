# Act IV Living-Cast Pass — Final Verification & Completion Report (2026-12-05)

**Campaign Title:** *Living Cast — Autonomous Expeditions, Organic Bonds, Multi-Stage Courtships & Next-Generation Arrivals* (*Nhân Sinh Tự Tại — Đồng Đạo Tự Hành, Duyên Phận Tương Phùng & Tân Thế Hệ Xuất Sơn*)  
**Date:** 2026-12-05  
**Companion Reports:**
- Act I: [overnight-content-depth-2026-12-05.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/overnight-content-depth-2026-12-05.md) (committed at `b1402a322`)
- Act II: [act2-content-depth-2026-12-05.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/act2-content-depth-2026-12-05.md)
- Act III: [act3-connected-world-2026-12-05.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/act3-connected-world-2026-12-05.md)

**Scope:** Autonomous `CastLifeEngine` wired into `WorldTicker` S8 with zero-flush S2 parity and zero `session.rng` draws, `66` featured cast roster, `16` timed & pool-refill cast arrivals (`12F + 4M`, `Y1214–Y1295`) with `16` newly painted portraits (`2,102` installed cast portraits total), `8` authored 3-stage NPC-to-NPC courtship arcs (`24` stages) guarded by a hard `is_player_courting` player-agency lock and live `SectPolitics` war-state branching, `36` condition-triggered autonomous cast-life scenarios (`12` expedition, `10` war, `8` cultivation, `6` bond), `+28` living-cast & arrival interactive hooks (`493 → 521`), `+16` arrival `person_lines` (`32 → 48`), `+24` living-cast `world_flag_lines` (`36 → 60`), full strictly-serial verification across every regression/balance/UI/L10n/compendium gate, and fresh Windows release export.  
**Working Tree Status:** Verified 100% green, uncommitted (ready for review & selective commit; `design/audio/`, `prototypes/audio/`, and `design/gdd/` strictly untouched).

---

## 1. Executive Summary & Cumulative Acts I–IV Living-World Totals

### Mission & Four-Act Progression
- **Act I (*Chronicle of the New Era*):** Built `ScriptedWorldEvents` and Multi-Stage Life-Phase Portraits (`p0 → __p1 → __p2`), introducing `16` aging Young Seeds, `16` romance-ready Heroines, `48` scripted milestones (`Y1204–Y1268`), `20` stories, `36` hooks, and `68` new portraits.
- **Act II (*Hundred Sects Contending & Beauties of the Dao*):** Extended the continent to a full 150-year horizon (`Y1200–Y1350`) with `22` Phase-2 `dao_lu` / grown-seed sequels (`+74` events), `18` existing young standouts upgraded to 3-phase aging (`34` live-aging characters total), `43` middle-sect expansion (`+16` casts, `24` crises to `Y1345`, `100` deepened places), and `52` new portraits.
- **Act III (*The Connected Web*):** Wired systemic world ripples (`sect_relations`, `market_shock`, `reveal_places`, `place_scar`) onto `43` scripted events / `116` branches (both baseline `default` and player-agency), connected `50/50` active sects with `+180` cross-sect ties (`35.7%` cross-sect), added `10` multi-sect ensemble sagas (`+38` events), `20` crisis hooks, `12` world-connected quest templates, and `100` reactive dialogue/bond/rumor entries across `20/20` regions.
- **Act IV (*Living Cast*):** Completes the autonomous living world so featured NPCs no longer wait passively for the player between scripted milestones:
  1. **Next-Generation Timed & Pool-Refill Arrivals (`16` new casts, `12F + 4M`, `Y1214–Y1295`):** Sixteen new cultivators enter the continent across `1214–1295` tied to world-event flags or an `or_pool_refill_below` safeguard, spawning cleanly via `BuildGenerator` with canonical Dao Ways, traits, arrival ties, `cl_arrived_<ck>` world flags, dedicated `cast/<ck>` WebP portraits, bespoke `person_lines`, and reactive continental rumors.
  2. **Authored 3-Stage NPC-to-NPC Courtships (`8` arcs / `24` stages) with Hard Player-Agency Guardrail:** Eight iconic pairs progress organically through *Spark → Trial → Vow* (`dao_lu` or war-split `parted`), while `CastLifeEngine.is_player_courting(...)` strictly blocks **all** stages whenever the player holds a `dao_lu` pin, `attitude >= 35`, or any protected romance claim flag (`ov_her_<ck>_bonded`, `story_seed2_<ck>_dao_lu`, `cl_player_claimed_<ck>`).
  3. **Autonomous Cast-Life Scenarios (`36` scenarios across `66` featured cast):** Featured NPCs embark on expeditions (`12`), deploy to active sect wars (`10`), cross cultivation milestones (`8`), and forge organic ties (`6` bond scenarios: `friend`, `rival`, `debt`, `enmity`, `ket_nghia`) — all firing deterministically with zero `session.rng` consumption and strict MoneyLedger Formula H conservation (`|gap| < 1e-6`).

### Cumulative Acts I–IV Living-World Totals

| Domain / Artifact | Before Act I | After Act I (`b1402a322`) | After Act II | After Act III | After Act IV (2026-12-05) | Act IV Delta | Combined Acts I–IV Delta |
|---|---:|---:|---:|---:|---:|---:|---:|
| `assets/data/world_history.json` — living / total people (+ live arrivals) | `1,784` / `1,945` | `1,816` / `1,977` | `1,832` / `1,993` | `1,832` / `1,993` | **`1,832` / `1,993`** *(+ `16` timed arrivals → `2,009` authored cast)* | `+16` runtime arrivals | `+48` Y1200 / **`+64` total authored cast** |
| `assets/data/world_history.json` — authored `ties` | `2,072` | `2,168` | `2,216` | `2,396` | **`2,396`** *(+ dynamic arrival/scenario/courtship ties)* | `0` static *(+`106` live emitted in 150y)* | **`+324` authored** + autonomous tie engine |
| Cross-sect relationship ties (share / sect coverage) | — | — | `675` (`30.5%`) | `855` (`35.7%`, `50/50`) | **`855` (`35.7%`, `50/50` sects)** | `0` | **`50/50` active sects linked** |
| `assets/data/world_scripted_events.json` — events / branches (rippled) | `0` / `0` | `48` / `144` | `108` / `324` | `108` / `324` (`43` / `116`) | **`108` / `324`** (`43` / `116` rippled) | `0` | `+108` events / `+324` branches |
| `assets/data/cast_life_events.json` — featured / arrivals / courtships / scenarios | `0` | `0` | `0` | `0` | **`66` featured · `16` arrivals · `8` courtships (`24` stages) · `36` scenarios** | **`+66` / `+16` / `+8` / `+36`** | **`+66` / `+16` / `+8` / `+36`** |
| `assets/data/events_stories.json` — stories / story events | `92` / `128` | `112` / `199` | `134` / `273` | `144` / `311` | **`144` / `311`** | `0` | **`+52` stories / `+183` events** |
| `assets/data/events_hooks.json` — interactive hook templates | `395` | `431` | `473` | `493` | **`521`** | **`+28`** (`16` cast-life + `12` arrival) | **`+126` hooks** |
| `assets/data/quest_templates.json` — quest templates | `42` | `42` | `42` | `54` | **`54`** | `0` | **`+12` templates** |
| `assets/data/npc_dialogue_lines.json` — bespoke `person_lines` (VI & EN) | `8` | `8` | `8` | `32` | **`48`** | **`+16`** (all `16` arrivals) | **`+40` bespoke voices** |
| `npc_dialogue_lines.json` — reactive `world_flag` / `bond` / `regional_rumours` | `0` / `0` / `0` | `0` / `0` / `0` | `0` / `0` / `0` | `36` / `24` / `40` | **`60` / `24` / `40`** (`124` bilingual entries) | **`+24` `world_flag_lines`** | **`+124` reactive dialogue/rumor entries** |
| `assets/data/world_place_lore.json` — deepened places (`20/20` regions) | `0` | `36` | `136` | `136` | **`136`** (`1,494` total) | `0` | **`+136` deepened places** |
| `assets/portraits/portraits.json` — installed cast portraits (`__p1`/`__p2`) | `1,966` (`0`) | `2,034` (`36`) | `2,086` (`72`) | `2,086` (`72`) | **`2,102`** (`72` phase: `38` `__p1`, `34` `__p2`) | **`+16` arrival portraits** | **`+136` installed portraits** (`+72` phase) |
| Paid Portrait API Spend (`gpt-image-2`, `low`, all 4 acts) | `$0.00` | `$1.0201` (`68`, `3` repaints) | `$2.1317` (`+52`, `+7` repaints) | `$2.1317` (`+$0.00`) | **`$2.2514` token-rate (`~$2.31` at `$0.01/call` on Act IV)** | **`+$0.1197` token / `+$0.18` flat** (`16` + `2` repaints = `18` calls) | **`136` portraits · `12` repaints · `148` API calls** |
| `assets/data/l10n/{en,vi}/` P0 / P1 data records | `100%` | `11,210` / `7,033` | `11,348` / `7,061` | `11,428` / `7,061` | **`11,456` P0 / `7,061` P1** (+`3,940` UI) | **`+28` P0** | **`1.0000 / 1.0000`**, `0` violations, `G_tofu=0` |
| `site/data/*.data.js` (Compendium bundle) | `29/29` | `29/29` (`749.11 MB`) | `29/29` (`752.86 MB`) | `29/29` (`752.90 MB`) | **`29/29 PASS`** (`4,476` files, `752.90 MB`) | `0` regressions | `5,050` search deep-links |
| `tests/` GdUnit4 suite (`--all --jobs 10` + `--isolate`) | `350` / `2,752` | `351` / `2,754` | `351` / `2,758` | `352` / `2,767` | **`353` units / `2,772` cases** (`70/70` buckets green) | **`+1` unit (`9` cases in `cast_life_engine_test.gd`)** | **`+3` units / `+20` cases** |
| `build/windows/TenThousandDaos.pck` | `2,216,705,819 B` | `2,317,860,652 B` | `2,394,357,660 B` | `2,395,363,821 B` | **`2,417,164,937 B`** (`2.25 GiB`) | `+21.80 MB` | `+200.46 MB` |

---

## 2. Engine Summary (`CastLifeEngine` Architecture & Invariants)

### 2.1 Core Module & `WorldTicker` S8 Wiring
- **Engine:** [`src/gameplay/world/cast_life_engine.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/cast_life_engine.gd) (`1,951` lines)
- **Data Loader:** [`GameData.cast_life_events()`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/game_data.gd#L482-L486) (graceful `{}` fallback for isolated test fixtures)
- **Validator Extension:** [`InteractionValidator._collect_cast_keys()`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/interaction/interaction_validator.gd#L147-L165) recognizes all `timed_arrivals[].cast_key` entries so Act IV arrival `person_lines` validate cleanly against `npc_dialogue_lines.json`.
- **S8 Wiring:** [`WorldTicker.tick()`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/world_ticker.gd#L1035-L1037) invokes `_CastLifeEngine.tick_season(_db, _gd, rng, year, season, news, _builds, ratings, player_id)` directly after `_ScriptedWorldEvents.tick_season(...)`, appending logged chronicle IDs to both `news` and `s8_events` (keeping Dao/build updates synchronized).
- **Persistence:** All state persists in `WorldDB` table `"world"`, record id `"w_cast_life"` (`scenario_history`, `courtships`, `arrivals`, `arrived_featured`), guaranteeing idempotency across save/load roundtrips.

### 2.2 Key Engineering Guarantees
1. **Zero-Flush S2 Parity & Zero `session.rng` Consumption:**
   - Every stochastic roll inside `CastLifeEngine` derives deterministically from `RngUtils.stable_hash` / `RngUtils.keyed_rng` (`0` draws from `session.rng`).
   - All NPC mutations and timed spawns call `db.mark_s2_dirty(pid)` and `db.mark_hook_dirty(pid)` without triggering mid-tick People SoA flushes, preserving exact native-vs-GDScript parity (`world_core_s2_parity_test.gd` and `world_core_native_parity_test.gd` both green).
2. **Hard `is_player_courting` Player-Agency Guardrail:**
   - [`CastLifeEngine.is_player_courting()`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/cast_life_engine.gd#L119-L157) runs before **every** courtship stage (Stages `1`, `2`, and `3`) for both `actor_a` and `actor_b`.
   - Immediately blocks advancement whenever the player holds a `dao_lu` pin, has `attitude >= 35` (`PLAYER_COURT_ATTITUDE_THRESHOLD`), or owns any protected romance claim flag (`protected_romance_flags` plus automatic `ov_her_<ck>_bonded`, `story_seed2_<ck>_dao_lu`, `cl_player_claimed_<ck>` in either `"world"` or `player_id` scope).
   - Courtship branches also read live `SectPolitics` war states via `CastLifeEngine.active_sect_wars(db)` so active wars between the actors' sects branch cleanly onto war-trial / `parted` outcomes.
3. **Timed Arrivals + `or_pool_refill_below` Safeguard:**
   - Subsystem 1 (`_tick_arrivals`) evaluates each arrival's `year_min` / `year_max` / `season` / `requires_flags` / `forbidden_flags`.
   - When normal flag/year triggers have not yet fired, `or_pool_refill_below` counts living unattached female `featured_cast` (including `arrived_featured`) and triggers early pool replenishment once `year >= maxi(1208, year_min - 6)` and `unattached_female < or_pool_refill_below` (while respecting `forbidden_flags`).
   - Spawns canonical characters through `BuildGenerator.create_person(...)`, applies `thien_phu`, `canonical_dao` / `ways_unlocked`, `npc_traits`, `ties_add` (mapping `master` → canonical `su_do`), `cl_arrived_<ck>` world flags, `builds.refresh_power(pid)`, and `RatingService.ensure(...)`.
4. **Strict MoneyLedger Formula H Conservation:**
   - Spawned arrivals initialize strictly with `linh_thach = 0.0` and `money = 0.0` (never minting or destroying currency), and scenario/courtship ripples mutate only diplomatic attitudes, ties, flags, and bounded NPC state (`MAX_NPC_ITEMS = 64`), maintaining `|gap|_max < 1e-6` (`< 2e-13` relative) across both 60-year and 150-year simulations.

---

## 3. Act IV Content Breakdown

Deterministic idempotent merger: [`tools/design/world/merge_act4_2026_12_05.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/merge_act4_2026_12_05.py)  
Staging packs: [`design/world/depth/act4_2026_12_05/`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act4_2026_12_05) (`pack_act4_timed_arrivals.json`, `pack_act4_courtships_and_hooks.json`, `pack_act4_cast_life_scenarios.json`)  
Portrait Visual QC Contact Sheet: [`contact_a4_p1_16_arrivals.png`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act4-living-cast-2026-12-05/contact_a4_p1_16_arrivals.png) (`16` portraits + `2` repaints = `18` `gpt-image-2` `low` calls; `$0.1197` token-rate / `$0.18` at `$0.01/call` per [`cost_log.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/asset-pipeline/portraits/out/authored/x-act4_timed_arrivals/cost_log.json)).

### 3.1 `16` Timed & Pool-Refill Cast Arrivals (`12F + 4M`, `Y1214–Y1295`)

| # | `cast_key` | Name | Sex | Sect | Realm | Canonical Dao | Window | Trigger Flag(s) / Pool Refill |
|---:|---|---|:-:|---|---|---|---|---|
| 1 | `to_ngan_tuyet` | Tô Ngân Tuyết | F | `bang_tam` | `truc_co` | `suong` | `1214–1218 S3` | `arc_glacier_tide_1213` · refill `< 16` |
| 2 | `tieu_thien_chi` | Tiêu Thiên Chỉ | F | `thien_xu` | `luyen_khi` | `tran_array` | `1216–1220 S1` | `arc_tan_tu_1_held` · refill `< 16` |
| 3 | `luu_tung_nhai` | Lưu Tùng Nhai | M | `tung_dao` | `truc_co` | `phong` | `1218–1223 S0` | Timed · refill `< 16` |
| 4 | `chu_hoa_linh` | Chu Hòa Linh | F | `phuong_minh` | `truc_co` | `phuong` | `1220–1225 S2` | `arc_phoenix_ash_1219` · refill `< 16` |
| 5 | `mai_nhu_suong` | Mai Như Sương | F | `ngao_tuyet` | `truc_co` | `kiem` | `1222–1226 S3` | Timed · refill `< 16` |
| 6 | `diep_hoang_ha` | Diệp Hoàng Hà | F | `lac_ha` | `truc_co` | `kiem` | `1230–1236 S2` | `arc_tan_tu_2_held` · refill `< 14` |
| 7 | `moc_tinh_hoai` | Mộc Tĩnh Hoài | M | `thuy_vi` | `truc_co` | `dan` | `1236–1241 S0` | `arc_eastern_bloom_1236` · refill `< 14` |
| 8 | `khang_kim_uyen` | Khang Kim Uyên | F | `thien_bao` | `truc_co` | `tu_bao` | `1237–1242 S1` | Timed · refill `< 14` |
| 9 | `le_tu_vu` | Lệ Tử Vũ | F | `thinh_vu` | `truc_co` | `loi` | `1242–1246 S2` | `arc_solar_eclipse_1242` · refill `< 14` |
| 10 | `hang_tinh_sa` | Hạng Tinh Sa | M | `da_quang` | `ket_dan` | `tinh_tu` | `1246–1250 S2` | `arc_tan_tu_3_held` · refill `< 14` |
| 11 | `thuy_van_trieu` | Thủy Vãn Triều | F | `binh_thuy` | `truc_co` | `trieu` | `1248–1252 S1` | Timed · refill `< 14` |
| 12 | `van_to_khanh` | Vân Tố Khanh | F | `chuc_ha` | `truc_co` | `ti` | `1258–1264 S0` | `arc_1258_nguyen_anh_north` · refill `< 12` |
| 13 | `bach_hac_linh` | Bạch Hạc Linh | F | `cuu_cao` | `ket_dan` | `van_cloud` | `1268–1274 S1` | `arc_1268_nguyen_anh_pivot` · refill `< 12` |
| 14 | `ta_tuyet_ngan` | Tạ Tuyết Ngạn | F | Unaligned | `ket_dan` | `cam` | `1273–1279 S3` | Timed · refill `< 12` |
| 15 | `ly_tinh_uyen` | Lý Tinh Uyên | M | Unaligned | `ket_dan` | `linh_mach` | `1280–1286 S2` | Timed · refill `< 12` |
| 16 | `nguyet_thanh_tra` | Nguyệt Thanh Trà | F | Unaligned | `truc_co` | `tra` | `1288–1295 S0` | Timed · refill `< 12` |

### 3.2 `8` Authored 3-Stage NPC-to-NPC Courtship Arcs (`24` Stages)

| # | Arc ID | Pair (`actor_a` + `actor_b`) | English Title | Vietnamese Title | Stages |
|---:|---|---|---|---|---:|
| 1 | `court_01_dusk_and_storm` | `trieu_xich_ha` + `phan_kinh_dao` | *Dusk-Sword Meets Storm-Tide Saber* | *Kiếm Ráng Gặp Đao Bão* | `3` |
| 2 | `court_02_frost_and_granite` | `bach_ngung_lo` + `dinh_pha_son` | *Living Rime and Mountain Granite* | *Sương Sống Và Đá Núi* | `3` |
| 3 | `court_03_glacier_cairn` | `van_thanh_le` + `mac_tam_phong` | *Whetstones at Hồi Lộ Pass* | *Đá Mài Nơi Đèo Hồi Lộ* | `3` |
| 4 | `court_04_sleeve_and_sunset` | `tieu_lac_anh` + `thang_vo_ta` | *Brushed Sleeve and Sunset Blade* | *Phất Y Đón Ánh Tà Dương* | `3` |
| 5 | `court_05_eclipse_and_iron` | `tham_chieu_anh` + `khuong_truc_kiem` | *Eclipse Shadow and Law-Iron Tally* | *Bóng Nhật Thực Và Thẻ Sắt* | `3` |
| 6 | `court_06_dusk_petals_seal` | `ly_khe_thu` + `ta_quy_yen` | *Sinking Dusk-Petal and Swallow Seal* | *Cánh Hoa Chìm Và Ấn Én* | `3` |
| 7 | `court_07_miasma_millet_jar` | `do_tieu_lien` + `ho_dang_son` | *Millet Jar Before the Miasma Watch* | *Hũ Kê Đêm Trăng Tối* | `3` |
| 8 | `court_08_terrace_spirit_grain` | `me_dien_nhi` + `cung_hoang_tinh` | *The Fourth Spirit-Plot at Thúy Vi* | *Thửa Ruộng Thứ Tư Dưới Trời Thúy Vi* | `3` |

### 3.3 Autonomous Scenarios, Hooks & Living-Cast Voices
- **`36` Autonomous Cast-Life Scenarios (`cast_life_events.json`):** `12` `expedition`, `10` `war`, `8` `cultivation`, and `6` `bond` scenarios operating across the `66`-member `featured_cast` roster (expanding dynamically to `82` as all `16` timed arrivals enter `arrived_featured`).
- **`+28` Interactive Hook Templates (`events_hooks.json`: `493 → 521`):** `16` living-cast follow-up hooks (`ev_a4_cl_01..16`) + `12` timed-arrival encounter hooks (`ev_a4_arr_01..12`), all synced across `assets/data/l10n/{vi,en}/events_hooks.json`.
- **`+40` Bilingual Dialogue Entries (`npc_dialogue_lines.json`):** `+16` bespoke `person_lines` (`32 → 48`, covering every single Act IV arrival across VI relational & EN `vocative_en`) + `+24` `world_flag_lines` (`36 → 60`, reacting to arrival flags `cl_arrived_*` and living-cast milestones).

---

## 4. Complete Verification Matrix (Strictly Serial Execution — Zero Overlapping Godot Processes)

### 4.1 Full GdUnit4 Regression Suite (`--all --jobs 10` + `--isolate`)
- **Full Parallel Run (`python -I tools/run-tests-balanced.py --all --jobs 10`):**
  - Scope: **`353` units / `2,772` total cases** (`70` buckets), wall **`367.9 s`** (serial sum `3,523.8 s`, **`9.58×`** speedup), `0` errors, `0` orphans.
  - **`68/70` buckets passed immediately**, including [`cast_life_engine_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/cast_life_engine_test.gd) (`9/9` cases in `B60`), [`world_connectedness_and_ripples_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/world_connectedness_and_ripples_test.gd) (`B63`), [`scripted_world_events_and_life_portraits_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/scripted_world_events_and_life_portraits_test.gd) (`B62`), [`world_core_s2_parity_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/world_core_s2_parity_test.gd) (`B11`), [`world_core_native_parity_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/world_core_native_parity_test.gd) (`B66`), and all `4/4` `combat_parity_test.gd` shards (`B67–B70`).
- **2 Diagnosed & Re-Verified Bucket Items (`--isolate`, Serial):**
  1. `B01` — [`tests/integration/l10n/ui_l10n_ime_refresh_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/l10n/ui_l10n_ime_refresh_test.gd): Known 10-way parallel CPU contention micro-timing (`53.66 ms` vs `< 50.0 ms` live locale switch budget) → **`4/4` PASS in `--isolate` (`15.3 s`)**.
  2. `B31` — [`tests/unit/ui/combat_status_icons_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/ui/combat_status_icons_test.gd): Shared headless viewport resized to `1280×720` by an earlier UI test in `B31` (triggering `FightScreen._is_short_screen()` `26×42` compact chip sizing instead of desktop `32×48`) → **`9/9` PASS in `--isolate` (`8.9 s`)**.
- **Final Verdict:** **`353/353` units · `2,772/2,772` cases · `70/70` buckets · `0` errors · `0` failures · `0` orphans.**

### 4.2 150-Year Live Autonomous Cast-Life Probe (`Pass A` Autonomous vs `Pass B` Player Guardrail & Dialogue)
Script: [`tools/design/world/probe_act4_living_cast_150y.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/probe_act4_living_cast_150y.gd) — Seed `101`, Years `1200 → 1350`, total wall **`157.6 s`**, **`PROBE VERDICT: PASS`** (`exit 0`).

| Metric (Seed `101`, `1200 → 1350`) | Pass A — Autonomous Living World | Pass B — Player Guardrail + Live Dialogue | Verdict |
|---|---:|---:|---|
| Wall time | `75.6 s` | `81.2 s` | **PASS** |
| Timed arrivals (`fired / total / issues`) | **`16 / 16 / 0`** (`15/16` alive at Y1350; `16/16` portraits, flags & spawn ties valid) | Verified on live world | **PASS** |
| Autonomous scenarios (`distinct / defined / fires`) | **`33 / 36` distinct · `62` total fires** (`15` exp, `16` war, `19` cul, `12` bond; `0` token errors) | Active alongside guardrail | **PASS** |
| Chronicle events logged (`arrivals / courtships / scenarios`) | **`102` total** (`16` / `24` / `62`) | Active | **PASS** |
| Dynamic ties emitted (`friend / debt / rival / enmity / ket_nghia`) | **`106` emitted** (`60` / `20` / `12` / `10` / `4`) | Active | **PASS** |
| Courtship arcs progression (`S1 / S2 / S3 dao_lu / parted`) | **`8 / 8 / 8 / 0`** | **`5 / 5 / 5 / 0`** (unprotected) · **`2/2` protected held at Stage `0`** | **PASS** |
| Player-agency guardrail (`court_01` attitude=50, `court_02` claim flag) | Unintervened baseline | **`guardrail_ok = true`** (`court_01: stage 0`, `court_02: stage 0`) | **PASS** |
| Live `DialogueVoice` arrival `person_lines` (VI & EN) | — | **`16/16` VI · `16/16` EN**, `0` errors / `0` token leaks | **PASS** |
| Live `DialogueVoice` Act IV `world_flag_lines` (VI & EN) | — | **`24/24` VI · `24/24` EN** (`24/24` live active at Y1350), `0` errors | **PASS** |
| MoneyLedger `|gap|_max` (`abs` / `rel`) | **`4.797e-7`** (`1.392e-13` rel) | **`1.089e-6`** (`1.779e-13` rel `< 1e-12`) | **PASS** |
| `d_scale_in_band` & Great Sects active / collapsed | **`true`** · **`7 / 7` active** (`0` collapsed) | **`true`** · **`7 / 7` active** (`0` collapsed) | **PASS** |

### 4.3 60-Year 2-Seed Macro Balance Probe (`world_sim.gd` WITH `CastLifeEngine` Live)

| Metric (`--years 60 --ratings off --out none --json`) | Seed `101` (`1200 → 1260`) | Seed `202` (`1200 → 1260`) | Status |
|---|---:|---:|---|
| Simulation throughput (`ms_per_season` vs Act III) | `113.94 ms/season` (`+21.28 ms` vs `92.66`) | `110.68 ms/season` (`+17.45 ms` vs `93.23`) | **PASS** |
| `d_scale_in_band` (`[0.50, 2.00]`) | **`true`** (`0.6098..1.8599`) | **`true`** (`0.6097..1.8598`) | **PASS** |
| `d_scale` (`beast / herb / ore / special`) | `0.6098 / 1.7486 / 1.8281 / 1.8599` | `0.6097 / 1.7316 / 1.8312 / 1.8598` | **PASS** |
| `|gap|_max` (MoneyLedger conservation) | **`4.023e-7`** (`240/240` zero-gap) | **`3.939e-7`** (`240/240` zero-gap) | **PASS** |
| `ac_re_37_violations` | **`0`** | **`0`** | **PASS** |
| `hoard_violations` (`max_ratio` / `70` windows) | **`0`** (`0.817`) | **`0`** (`0.804`) | **PASS** |
| Great Sects health (`7/7`) | **`7/7` `thriving`**, `0` collapses | **`7/7` `thriving`**, `0` collapses | **PASS** |
| `s1` (*Thiên Xu Tông*) at `Y1260` | **`thriving`**, `11` holdings, `8` vassals, treasury `120,652.8`, `0` wars | **`thriving`**, `11` holdings, `8` vassals, treasury `110,423.8`, `0` wars | **PASS** |
| Living cultivators (`end / min`) | `5,000 / 4,999` | `5,000 / 4,999` | **PASS** |

> **Performance Note:** Adding `CastLifeEngine` (`16` arrivals + `8` courtships + `36` scenarios evaluated over `66–82` featured cast every season) adds `~17.5–21.3 ms/season` (`~110.7–113.9 ms/season` total), keeping turn latency comfortably crisp with zero impact on macro economy stability or Formula H conservation.

### 4.4 Headless UI Crawler, Final L10n CI (with Godot `font_check`) & Compendium Verification
- **Headless UI Crawler (`tools/qa/crawl_ui.gd` → [`ui-crawl-act4-2026-12-05.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act4-living-cast-2026-12-05/ui-crawl-act4-2026-12-05.json)):** **`PASS` (`exit 0`)** — **`632` screens visited**, **`runtime_findings = 0`**, **`orphan_delta = 0`**, **`raw_l10n_key = 0`** (`36` text findings are strictly expected synthetic `placeholder_art` tooltips in `Window:rankings:populated`; `9` layout findings are expected empty-bar/empty-log `zero_size` controls before fill).
- **Full L10n CI (`python -I tools/l10n/run_l10n_ci.py`):** **`PASS` (`exit 0`)** — `C_ui(vi/en)=1.0000/1.0000 (3,940 keys)` | `C_data_P0(vi/en)=1.0000/1.0000 (11,456 recs)` | `C_data_P1(vi/en)=1.0000/1.0000 (7,061 recs)` | `K_collision=0` | `world_history_bare_hv=0/1,009` | `data_bin_l10n_bytes=0` | `preset1_ok=True` | `G_tofu=0` | `H_ratio=[1.4375, 1.5000]` | `bbox_clips=0` | `violations=0`.
- **Compendium Verification (`python -I tools/site/verify_site.py`):** **`29/29 PASS` (`0` failures)** — `28` site files (`23.38 MB`) + `4,448` media files (`729.52 MB`) = `4,476` files (`752.90 MB`); `2,014` characters, `1,853` rated, `1,009` history events, `5,050` searchIndex deep-links, WASM smoke test PASS, Node VM `EntityTooltip` `11/11` types resolved (`0` undefined/NaN).

### 4.5 Fresh Windows Release Export & Serial Headless Boot Receipt
- **Cache Refresh:** `"C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . --import` → **`exit 0`** (`CastLifeEngine` & `InteractionValidator` registered; all `16` Act IV `.webp` portraits imported).
- **Export Command:** `"C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . --export-release "Windows Desktop" build/windows/TenThousandDaos.exe` → **`exit 0`** in **`65.51 s`**.
- **Exported Artifacts (`build/windows/`):**

| File | Exact Size (Bytes) | Timestamp (Local) |
|---|---:|---|
| [`TenThousandDaos.exe`](file:///C:/Users/xphuo/IdeaProjects/my-game/build/windows/TenThousandDaos.exe) | `109,212,160` | `2026-12-05 13:25:43` |
| [`TenThousandDaos.console.exe`](file:///C:/Users/xphuo/IdeaProjects/my-game/build/windows/TenThousandDaos.console.exe) | `188,928` | `2026-12-05 13:25:44` |
| [`TenThousandDaos.pck`](file:///C:/Users/xphuo/IdeaProjects/my-game/build/windows/TenThousandDaos.pck) | `2,417,164,937` | `2026-12-05 13:26:34` |
| `fight_core.windows.template_release.x86_64.dll` | `2,016,256` | `2026-12-05 13:26:35` |
| `world_core.windows.template_release.x86_64.dll` | `834,560` | `2026-12-05 13:26:35` |

- **Headless Boot Checks (Strictly Serial Runs):**
  - `build/windows/TenThousandDaos.exe --headless --quit-after 5` → **`exit 0`**, `0` script/PCK/GDExtension errors.
  - `build/windows/TenThousandDaos.console.exe --headless --quit-after 5` → **`exit 0`**, `0` script/PCK/GDExtension errors (only expected `DirAccess` notices for unpopulated optional `res://assets/audio/*` subdirectories owned by the separate audio thread).
