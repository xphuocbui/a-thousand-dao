# Act III Connected-World Pass — Final Verification & Completion Report (2026-12-05)

**Campaign Title:** *The Connected Web — Systemic Ripples, Living Voices & Continental Consequences* (*Thiên Mạng Liên Hoàn — Thế Giới Cộng Hưởng*)  
**Date:** 2026-12-05  
**Companion Reports:**
- Act I: [overnight-content-depth-2026-12-05.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/overnight-content-depth-2026-12-05.md) (committed at `b1402a322`)
- Act II: [act2-content-depth-2026-12-05.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/act2-content-depth-2026-12-05.md)

**Scope:** Systemic world-ripple engine (`sect_relations`, `market_shock`, `reveal_places`, `place_scar`), reactive living-world dialogue & organic rumor discovery (`DialogueVoice` + `InteractionService`), `+180` cross-sect ties across `50/50` active sects (`35.7%` cross-sect), `43` scripted events / `116` branches carrying systemic ripples on BOTH unintervened baseline (`43`) and player-agency (`73`) branches, `+24` bespoke character voices (`8 → 32`), `+10` multi-sect ensemble sagas (`+38` events), `+20` world-flag crisis hooks, `+12` world-connected quest templates, `+100` bilingual living-world dialogue & regional rumor entries across `20/20` regions, full serial verification, and fresh Windows release export.  
**Working Tree Status:** Verified 100% green, uncommitted (ready for review & selective commit; `design/audio/` and `prototypes/audio/` strictly untouched).

---

## 1. Executive Summary & Cumulative Act I + II + III Growth

### Mission & Architectural Progression
Act I built the living cast, multi-stage aging portraits, and timed `ScriptedWorldEvents` foundation. Act II expanded the continent to a full 150-year horizon (`1200–1350`) with `dao_lu` sequels, `34` live-aging characters, `43` middle sects, and `108` scripted milestones. **Act III ("The Connected Web")** wires every layer of that world together so events, diplomacy, markets, land qi, bonds, quests, and everyday NPC speech react to one another:
1. **Systemic World Ripples (`ScriptedWorldEvents`):** Major continental events and middle-sect crises now move bidirectional sect attitudes (`sect_relations`), shock regional commodity markets with expiring `event_shocks` under strict `MoneyLedger` Formula H conservation (`market_shock`), unhide secret places (`reveal_places`), and scar or enrich local qi density & elemental shares (`place_scar`) — firing live on **both** unintervened `default` branches (`43` baseline ripples) and player-steered agency branches (`73` intervention ripples).
2. **Reactive Living-World Voices & Rumors (`DialogueVoice` + `InteractionService`):** NPCs across the continent now comment directly on active world crises (`world_flag_lines`), react to the player's `dao_lu` / `friend` / `rival` bonds with iconic cast (`bond_lines`, with strict self-gossip guard), propagate continental `scripted_world_event` headlines across an 8-season news window, and surface organic region-specific rumors (`regional_rumours`) across all `20/20` regions that reveal non-hidden landmarks without leaking hidden secret realms.
3. **Continental Web of Content:** `+180` cross-sect ties connect `50/50` active sects (`35.7%` cross-sect tie share), `+24` signature character voice profiles (`8 → 32`), `+10` ensemble sagas (`+38` events), `+20` crisis intervention hooks, `+12` world-connected quest templates, and `+100` bilingual world-reaction / bond / rumor entries — all 100% VI/EN parity-verified with zero bare Hán-Việt violations and zero font tofu.

### Combined Act I + Act II + Act III Cumulative Living-World Metrics

| Domain / Artifact | Before Act I | After Act I | After Act II | After Act III (2026-12-05) | Act III Delta | Combined I+II+III Delta |
|---|---:|---:|---:|---:|---:|---:|
| `assets/data/world_history.json` — living cast / total people | `1,784` / `1,945` | `1,816` / `1,977` | `1,832` / `1,993` | **`1,832` / `1,993`** | `0` | `+48` / `+48` |
| `assets/data/world_history.json` — authored relationship `ties` | `2,072` | `2,168` | `2,216` | **`2,396`** | **`+180`** | **`+324`** |
| Cross-sect relationship ties (share / sect coverage) | — | — | `675` (`30.5%`) | **`855` (`35.7%`, `50/50` sects)** | **`+180` (`+5.2 pp`)** | **`50/50` active sects linked** |
| `assets/data/world_scripted_events.json` — events / branches | `0` / `0` | `48` / `144` | `108` / `324` | **`108` / `324`** | `0` | `+108` / `+324` |
| Scripted events / branches with systemic world ripples | `0` / `0` | `0` / `0` | `0` / `0` | **`43` events / `116` branches** (`43` default + `73` agency; `22` `place_scar`) | **`+43` / `+116`** | **`+43` / `+116`** |
| `assets/data/npc_dialogue_lines.json` — bespoke `person_lines` (VI & EN) | `8` | `8` | `8` | **`32`** | **`+24`** | **`+24`** |
| `npc_dialogue_lines.json` — `world_flag_lines` / `bond_lines` / `regional_rumours` | `0` / `0` / `0` | `0` / `0` / `0` | `0` / `0` / `0` | **`36` / `24` / `40`** (`100` bilingual entries, `20/20` regions) | **`+100`** | **`+100`** |
| `assets/data/events_stories.json` — stories / story events | `92` / `128` | `112` / `199` | `134` / `273` | **`144` / `311`** | **`+10` / `+38`** | **`+52` / `+183`** |
| `assets/data/events_hooks.json` — interactive hook templates | `395` | `431` | `473` | **`493`** | **`+20`** | **`+98`** |
| `assets/data/quest_templates.json` — quest templates | `42` | `42` | `42` | **`54`** | **`+12`** | **`+12`** |
| `assets/data/world_place_lore.json` — places deepened (`20/20` regions) | `0` | `36` | `136` | **`136`** (`1,494` total) | `0` | `+136` |
| `assets/portraits/portraits.json` — total / phase variants (`__p1`/`__p2`) | `1,966` (`0`) | `2,034` (`36`) | `2,086` (`72`) | **`2,086` (`72`)** | `0` (`$0.00` Act III spend) | `+120` (`+72` phase) |
| `assets/data/l10n/{en,vi}/` P0 / P1 data records | `100%` | `11,210` / `7,033` | `11,348` / `7,061` | **`11,428` P0 / `7,061` P1** | **`+80` P0** | `1.0000 / 1.0000`, `0` violations |
| `site/data/*.data.js` (Compendium bundle) | `29/29` | `29/29` (`749.11 MB`) | `29/29` (`752.86 MB`) | **`29/29 PASS`** (`4,476` files, `752.90 MB`) | `+0.04 MB` (`characters.data.js`) | `5,050` search entries |
| `tests/` GdUnit4 suite (`--all --jobs 10` + `--isolate`) | `350` / `2,752` | `351` / `2,754` | `351` / `2,758` | **`352` units / `2,767` cases** (`69/69` buckets green) | **`+1` unit / `+9` cases** | **`+2` units / `+15` cases** |
| `build/windows/TenThousandDaos.pck` | `2,216,705,819 B` | `2,317,860,652 B` | `2,394,357,660 B` | **`2,395,363,821 B`** (`2.23 GiB`) | `+1.01 MB` | `+178.66 MB` |

---

## 2. Engine Upgrades (Zero RNG Contamination, Strict Formula H Conservation)

### 2.1 `ScriptedWorldEvents` — 4 Systemic World-Ripple Mutations
File: [`src/gameplay/world/scripted_world_events.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd) (`+177/-?` lines)
- **`sect_relations` (`_apply_sect_relations`):** Applies bidirectional diplomatic attitude deltas (`clampf(att + delta, -100.0, 100.0)`) between resolved sect pairs (`key` or `sect_id`), persisted cleanly in `WorldDB` across save/load roundtrips.
- **`market_shock` (`_apply_market_shocks`):** Applies clamped price multipliers (`delta` in `[-0.6, +1.0]`, price clamped to `[p_min, p_max]`) to matching `classes` and `crafted` goods in `WorldEconomy` markets and appends expiring `event_shocks` (`expires_season = abs_season + clampi(dur, 1, 24)`). Performs **zero** `MoneyLedger` transfers/mints, preserving Formula H conservation (`|gap| = 0`).
- **`reveal_places` (`_apply_reveal_places`):** Unhides hidden places (`hidden = false`) and immediately invalidates `MapProduction.invalidate_settle_grid(db)` and `WorldSimBackend.invalidate_geo_cache(db)`.
- **`place_scar` (`_apply_place_scars`):** Delegates to `MapChange.scar(...)` to shift a place's qi density (`d_density`) and elemental shares (`push`) with an authored `cause` record.
- **Chronicle Telemetry & Zero-RNG Guarantee:** Every fired scripted event logs exact `data.ripples` counts (`sect_relations`, `market_shocks`, `revealed_places`, `scarred_places`) and consumes **`0`** draws from `session.rng`.

### 2.2 `DialogueVoice` — World, Bond & Regional Rumor Reactivity
File: [`src/gameplay/interaction/dialogue_voice.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/interaction/dialogue_voice.gd) (`+486` lines)
- **`pick_world_reaction(...)`:** Matches active `EventStore` world-scope flags (`requires_flags` / `forbidden_flags`), `sect_keys`, `region_ids`, `verbs`, `results`, and `tones` deterministically with `0` `session.rng` draws, rendering clean VI relational and EN `vocative_en` lines (`fallback_level = -1`, `source = "world_flag"`).
- **`pick_bond_reaction(...)`:** Evaluates player ties (`dao_lu`, `friend`, `rival`, etc.) with canonical `target_cast_key` NPCs, enforces `speaker_sect_keys` filtering and a strict **self-gossip guard** (a character never gossips about their own bond), and auto-injects `{target}` with zero leftover tokens (`source = "bond"`).
- **`pick_regional_rumour(...)`:** Surfaces deterministic region-matched organic rumors (`regional_rumours`), filtering out rumors linked to closed stories (`_is_story_closed`) and respecting `requires_flags` / `forbidden_flags` and per-NPC `shared_regional_rumours` deduplication.
- Integrated seamlessly into `DialogueVoice.pick_line(...)` so greetings and replies naturally reflect the live world state.

### 2.3 `InteractionService` — 8-Season Continental News & Organic Rumor Discovery
File: [`src/gameplay/interaction/interaction_service.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/interaction/interaction_service.gd) (`+92` lines)
- **Step-3 Continental `scripted_world_event` Propagation (`_pull_news_item`):** Extends the `news` verb so distant NPCs propagate major continental `scripted_world_event` headlines (`headline_vi` / `headline_en`) within an **8-season** propagation window (up from 4-season local news), tracked in `shared_news_events`.
- **Step-4 Organic Regional Rumors (`_exec_news` + `_reveal_place_by_cid`):** Once local places and recent events are exhausted, NPCs share unseen `regional_rumours` for their region, revealing non-hidden `place_cid` landmarks directly to `MapKnowledge` while strictly refusing to leak `hidden: true` secret realms.
- **AC-NI-08 Preservation:** Once all steps including `regional_rumours` are exhausted, `news` returns `nothing_new` spending `0` season interaction count and setting `0` cooldown.

---

## 3. Content Breakdown (4 Staging Packs · Deterministic Idempotent Merger)

Merger script: [`tools/design/world/merge_act3_2026_12_05.py`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/merge_act3_2026_12_05.py) (verified **`0` diffs** across all `14` live JSON files on Run 2 idempotency check).

### 3.1 Social Web, Systemic Ripples & Character Voices (`pack_act3_social_web_and_ripples.json`)
Source: [`pack_act3_social_web_and_ripples.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act3_2026_12_05/pack_act3_social_web_and_ripples.json)
- **`+180` Cross-Sect Ties (`2,216 → 2,396` total; `855` cross-sect = `35.7%`, `50/50` active sects connected):** `125` `friend`, `38` `rival`, `11` `debt`, `3` `enmity`, `1` `ket_nghia`, `1` `kin`, `1` `master`.
- **`43` Rippled Scripted Events / `116` Rippled Branches (`73` player-agency + `43` baseline `default`):**
  - Every one of the `43` continental/crisis/breakthrough rippled events now ripples on **both** its player-agency branches (`73` patches) **and** its unintervened `default` branch (`43` gentle baseline patches: `sect_relations` `delta ∈ [-10, +10]`, `market_shock` `delta ∈ [-0.14, +0.18]`, `duration_seasons ∈ {3, 4}`, plus `9` mild baseline `place_scar` shifts on events whose crisis branches scar the land — `22` total `place_scar` branches across `13` agency + `9` baseline).
- **`+24` Bilingual Character Voice Profiles (`person_lines`: `8 → 32`):**
  `bach_ngung_lo`, `cu_van_do`, `dam_da_hoa`, `diep_suong_ngai`, `do_thanh_tieu`, `ha_trieu_dao`, `hua_thanh_dao`, `khuong_truc_kiem`, `lam_thuy_uyen`, `ngu_tich_nguyet`, `nguy_minh_giam`, `ninh_da_dang`, `sa_kinh_nhi`, `sam_man_dang`, `tan_tuyet_cam`, `tham_chieu_anh`, `tham_tich_vu`, `to_cam_loan`, `to_mo_van`, `tong_hong_tu`, `tong_mac_tinh`, `trieu_xich_ha`, `ve_tinh_han`, `vuong_kim_tri`.

### 3.2 `10` Multi-Sect Ensemble Sagas (`+38` Events → `144` Stories / `311` Events)
Source: [`pack_act3_ensemble_sagas.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act3_2026_12_05/pack_act3_ensemble_sagas.json)

| # | Story ID | Events | English Title | Vietnamese Title |
|---:|---|---:|---|---|
| 1 | `story_ens_prodigy_backstage` | `4` | *Ten-Directions Prodigy: Backstage* | *Thập Phương Tân Tú: Sau Bức Màn* |
| 2 | `story_ens_ice_fire_vein` | `4` | *Ice and Flame: North-South Pact* | *Băng Hỏa Giao Mạch: Ước Bắc Nam* |
| 3 | `story_ens_eclipse_altar` | `4` | *Eclipse Night: Star-Pivot Altar* | *Nhật Thực Chi Dạ: Thiên Xu Đàn* |
| 4 | `story_ens_thirteen_pavilions` | `4` | *League of Thirteen Pavilions* | *Thập Tam Các: Liên Minh Trung Môn* |
| 5 | `story_ens_scarlet_night_tide` | `4` | *Scarlet Bean and Nightglow* | *Hồng Đậu Dạ Quang: Ám Triều Nam* |
| 6 | `story_ens_southern_storm_sea` | `3` | *Thunder Tide of Southern Sea* | *Lôi Triều Nam Hải: Liên Châu Độ* |
| 7 | `story_ens_verdant_beast_pulse` | `3` | *Ancient Roots & Beast Pulse* | *Tùng Đào Cổ Dược & Bách Thú* |
| 8 | `story_ens_starfall_vault` | `4` | *Cloud-Chart & Starfall Vault* | *Vân Đồ Tàn Bi: Khai Cổ Khố* |
| 9 | `story_ens_autumn_lantern_banquet` | `4` | *Autumn Banquet: Four Heroines* | *Hồng Nhan Tứ Tuyệt: Đêm Thu* |
| 10 | `story_ens_century_promise` | `4` | *Inheritors: A Century Promise* | *Thế Hệ Kế Thừa: Hẹn Trăm Năm* |

### 3.3 `20` World-Flag Crisis Hooks (`473 → 493`) & `12` World-Connected Quest Templates (`42 → 54`)
Source: [`pack_act3_crisis_hooks_and_quests.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act3_2026_12_05/pack_act3_crisis_hooks_and_quests.json)
- **20 World-Flag Crisis Intervention Hooks (`ev_a3_cr_01..20`):** Cover Array-Stone Mine aftershocks, Rising Stars echoes, Bắc Thần solar-array glare, Đà Linh toll standoff, Thiên Ngoại star-iron dispute, Ngọc Hồ Sơn glacier cold-tide, Tiêu Vũ mist bell-cart, Chúc Dung phoenix-ash surge, Hoa Cái mercury fumes, Thu Phần cracked ward-stele, eastern herb-valley blight, 1242 eclipse lantern watch, Sunken Tide-Beacon storm surge, Hộ Lâm–Vụ Ẩn shifting mist, steppe beast stampede, 1280 leyline shift aftershocks, Middle-Sect League embargo, 1312 Ice-Sword Vault echoes, 1325 Demonic Tide frontier skirmish, and 1345 Spirit-Tide Nascent Soul Tribune.
- **12 World-Connected Quest Templates (`qt_a3_01..12`):** Crisis relief pill convoy, border cease-fire courier, minor-sect blood-feud mediation, cross-sect old debt settlement, ruin stele transcription, prodigy breakthrough ward escort, spirit-market price-stabilization caravan, inter-sect honor duel arbiter, hidden spirit-vein survey, demonic-frontier neutral safe-passage escort, stolen inheritance manual recovery, and Thiên Nguyên Continental Compact envoy.

### 3.4 `100` Bilingual Living-World Dialogue & Regional Rumor Entries (`20/20` Regions)
Source: [`pack_act3_reactive_dialogue_rumors.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act3_2026_12_05/pack_act3_reactive_dialogue_rumors.json)
- **`36` `world_flag_lines` (VI & EN):** Sect- and region-aware NPC reactions to major Act I–III continental world flags (`wfl_01..36`).
- **`24` `bond_lines` (VI & EN):** Reactive sect gossip & respect lines for `dao_lu`, `friend`, and `rival` bonds with iconic cast (`bl_01..24`).
- **`40` `regional_rumours` (VI & EN):** Exactly `2` authored rumors in every one of the `20/20` continental regions (`rr_r01_01..rr_r20_02`).

---

## 4. Full Verification Matrix (Strictly Serial Execution — Zero Overlapping Godot Processes)

### 4.1 150-Year Connected-World Probe (`Pass A` Baseline vs `Pass B` Player Agency)
Script: [`tools/design/world/probe_act3_connected_world_150y.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/design/world/probe_act3_connected_world_150y.gd) — Seed `101`, Years `1200 → 1350`, wall **`188.5 s`**, **`PROBE VERDICT: PASS`** (`exit 0`).

| Metric (Seed `101`, `1200 → 1350`) | Pass A — Unintervened Baseline (`0` flags) | Pass B — Player Agency (`38` flags / `43` events) | Verdict |
|---|---:|---:|---|
| Wall time | `98.8 s` | `88.6 s` | **PASS** |
| Scripted events (`fired / due / missed / skipped_dead`) | **`108 / 108 / 0 / 0`** | **`108 / 108 / 0 / 0`** | **PASS** |
| Ripple events logged (`data.ripples`) | **`43`** | **`43`** | **PASS** |
| `sect_relations` mutations fired (`pairs moved vs Y1200`) | **`50`** (`549` pairs) | **`60`** (`545` pairs) | **PASS** |
| Diplomatic divergence (Pass B vs Pass A) | Baseline reference | **`235` sect pairs diverged** (`max |Δ| = 65.0`) | **PASS** |
| `market_shock` fired / expired by Y1350 / active at Y1350 | **`16 / 16 / 0`** (`6` markets, `52` active seasons) | **`21 / 21 / 0`** (`7` markets, `62` active seasons) | **PASS** |
| `place_scar` fired & applied (`before → after`) | **`9`** (`0 → 9`, e.g., Tùng Đào, Lê Hoa, Thu Phần, Hàn Diễm, Chúc Dung) | **`7`** (`0 → 7`, stabilized positive scars) | **PASS** |
| MoneyLedger `|gap|_max` (Formula H conservation) | **`4.008e-7`** (`< 1e-6`) | **`5.121e-7`** (`< 1e-6`) | **PASS** |
| `d_scale_in_band` & Great Sects active / collapsed | **`true`** · **`7 / 7` active** (`0` collapsed) | **`true`** · **`7 / 7` active** (`0` collapsed) | **PASS** |
| Live `DialogueVoice.pick_world_reaction` (VI / EN) | — | **`20` distinct VI / `20` distinct EN**, `0` token errors | **PASS** |
| Live `DialogueVoice.pick_bond_reaction` (`dao_lu`/`friend`/`rival`) | — | **`3/3` PASS VI & EN**, `self_gossip_guard=true`, `0` token errors | **PASS** |
| Live `DialogueVoice.pick_regional_rumour` (`20/20` regions) | — | **`20/20` VI & `20/20` EN**, `0` missing, `0` token errors | **PASS** |

### 4.2 Full GdUnit4 Regression Suite (`--all --jobs 10` + `--isolate`)
- **Full Parallel Run (`python -I tools/run-tests-balanced.py --all --jobs 10`):**
  - Scope: **`352` units / `2,767` total cases** (`69` buckets), wall **`407.1 s`** (serial sum `3,829.9 s`, **`9.41×`** speedup), `0` errors, `0` orphans.
  - **`67/69` buckets passed immediately**, including [`world_connectedness_and_ripples_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/world_connectedness_and_ripples_test.gd) (`8/8` PASS), [`scripted_world_events_and_life_portraits_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/world/scripted_world_events_and_life_portraits_test.gd), [`interaction_session_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/interaction/interaction_session_test.gd), [`ui_l10n_ime_refresh_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/l10n/ui_l10n_ime_refresh_test.gd), and all `4/4` combat parity shards.
- **2 Diagnosed & Resolved Bucket Items (`--isolate` Re-Verified):**
  1. `B21` — [`tests/integration/interaction/npc_interaction_e2e_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/integration/interaction/npc_interaction_e2e_test.gd): Real Act III integration finding — the `AC-NI-08` `nothing_new` setup had only exhausted local places and 4-season events, so Act III's new step-4 `regional_rumours` delivered a live regional rumor instead of `nothing_new`. Updated lines `143–154` to also exhaust `shared_regional_rumours` and the 8-season continental event window (matching `interaction_session_test.gd`) → **`8/8` PASS in `--isolate` (`23.3 s`)**.
  2. `B63` — [`tests/unit/crafting/refining_success_fuel_knapsack_test.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/unit/crafting/refining_success_fuel_knapsack_test.gd): 10-way parallel CPU contention timing (`1.176 ms` vs `1.0 ms` budget on 200-item T4 knapsack) → **`5/5` PASS in `--isolate` (`7.3 s`)**.
- **Final Verdict:** **`352/352` units · `2,767/2,767` cases · `69/69` buckets · `0` errors · `0` failures · `0` orphans.**

### 4.3 2-Seed 60-Year Macro Balance Probe (`world_sim.gd` WITH Act III Baseline Ripples Live)

| Metric (`--years 60 --ratings off --out none --json`) | Seed `101` (`1200 → 1260`) | Seed `202` (`1200 → 1260`) | Status |
|---|---:|---:|---|
| Simulation throughput (`ms_per_season`) | `92.66 ms/season` | `93.23 ms/season` | **PASS** |
| `d_scale_in_band` (`[0.50, 2.00]`) | **`true`** (`0.6098..1.8599`) | **`true`** (`0.6097..1.8598`) | **PASS** |
| `d_scale` (`beast / herb / ore / special`) | `0.6098 / 1.7486 / 1.8281 / 1.8599` | `0.6097 / 1.7316 / 1.8312 / 1.8598` | **PASS** |
| `|gap|_max` (MoneyLedger conservation) | **`3.184e-7`** (`240/240` zero-gap) | **`3.502e-7`** (`240/240` zero-gap) | **PASS** |
| `ac_re_37_violations` | **`0`** | **`0`** | **PASS** |
| `hoard_violations` (`max_ratio` / `70` windows) | **`0`** (`0.817`) | **`0`** (`0.815`) | **PASS** |
| Great Sects health (`7/7`) | **`7/7` `thriving`**, `0` collapses | **`7/7` `thriving`**, `0` collapses | **PASS** |
| `s1` (*Thiên Xu Tông*) at `Y1260` | **`thriving`**, `11` holdings, `8` vassals, treasury `120,848.5`, `0` wars | **`thriving`**, `11` holdings, `8` vassals, treasury `118,653.8`, `0` wars | **PASS** |
| Living cultivators (`end / min`) | `5,000 / 4,999` | `5,000 / 4,999` | **PASS** |

### 4.4 Headless UI Crawler, L10n CI (with Godot `font_check`) & Compendium Verification
- **Headless UI Crawler (`tools/qa/crawl_ui.gd` → [`ui-crawl-act3-2026-12-05.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act3-connected-world-2026-12-05/ui-crawl-act3-2026-12-05.json)):** **`PASS` (`exit 0`)** — **`632` screens visited**, **`runtime_findings=0`**, **`orphan_delta=0`**, **`raw_l10n_key=0`** (`36` text findings are strictly expected synthetic `placeholder_art` tooltips in `Window:rankings:populated`; `9` layout findings are expected empty-bar/empty-log `zero_size` controls before fill).
- **Full L10n CI (`python -I tools/l10n/run_l10n_ci.py`):** **`PASS` (`exit 0`)** — `C_ui(vi/en)=1.0000/1.0000 (3,940 keys)` | `C_data_P0(vi/en)=1.0000/1.0000 (11,428 recs)` | `C_data_P1(vi/en)=1.0000/1.0000 (7,061 recs)` | `K_collision=0` | `world_history_bare_hv=0/1,009` | `data_bin_l10n_bytes=0` | `preset1_ok=True` | `G_tofu=0` | `H_ratio=[1.4375, 1.5000]` | `bbox_clips=0` | `violations=0`.
- **Compendium Verification (`python -I tools/site/verify_site.py`):** **`29/29 PASS` (`0` failures)** — `28` site files (`23.38 MB`) + `4,448` media files (`729.52 MB`) = `4,476` files (`752.90 MB`); `2,014` characters, `1,853` rated, `1,009` history events, `5,050` searchIndex deep-links, Node VM `EntityTooltip` `11/11` types resolved (`0` undefined/NaN).

### 4.5 Fresh Windows Release Export & Headless Boot Receipt
- **Cache Refresh:** `Godot_v4.7.1-stable_win64_console.exe --headless --path . --import` → **`exit 0`** (re-registered `DialogueVoice`, `InteractionService`, `ScriptedWorldEvents`).
- **Export Command:** `"C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . --export-release "Windows Desktop" build/windows/TenThousandDaos.exe` → **`exit 0`** in **`60.72 s`**.
- **Exported Artifacts (`build/windows/`):**

| File | Exact Size (Bytes) | Timestamp (Local) |
|---|---:|---|
| [`TenThousandDaos.exe`](file:///C:/Users/xphuo/IdeaProjects/my-game/build/windows/TenThousandDaos.exe) | `109,212,160` | `2026-12-05 10:37:20` |
| [`TenThousandDaos.console.exe`](file:///C:/Users/xphuo/IdeaProjects/my-game/build/windows/TenThousandDaos.console.exe) | `188,928` | `2026-12-05 10:37:20` |
| [`TenThousandDaos.pck`](file:///C:/Users/xphuo/IdeaProjects/my-game/build/windows/TenThousandDaos.pck) | `2,395,363,821` | `2026-12-05 10:38:07` |
| `fight_core.windows.template_release.x86_64.dll` | `2,016,256` | `2026-12-05 10:38:07` |
| `world_core.windows.template_release.x86_64.dll` | `834,560` | `2026-12-05 10:38:07` |

- **Headless Boot Checks (Serial Runs):**
  - `build/windows/TenThousandDaos.exe --headless --quit-after 5` → **`exit 0`**, `0` script/PCK/GDExtension errors.
  - `build/windows/TenThousandDaos.console.exe --headless --quit-after 5` → **`exit 0`**, `0` script/PCK/GDExtension errors (only expected `DirAccess` notices for unpopulated optional `res://assets/audio/*` subdirectories owned by the separate audio thread).
