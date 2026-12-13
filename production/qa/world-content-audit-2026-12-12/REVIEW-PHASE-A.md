# Phase A Adversarial Council Review — *A Thousand Daos*

**Date:** 2026-12-12  
**Reviewing Body:** 5-Seat World Content Polish Council (`@data-sleuth`, `@xianxia-critic`, `@world-architect`, `@player-advocate`, `@council-scribe`)  
**Scope Audited (Read-Only):** All Phase A (`A1`–`A5` + Integration Sync) code, data, l10n overlays, and live screenshots (`01-elder-thai-le-tuyet-sheet.png`, `02-origin-tong-mon-new-game.png`, `03-sect-window-great-and-minor.png`).

---

## Overall Verdict: **`PASS WITH FIXES`**

Phase A's core engineering and writing quality are **genuinely strong** — every structural P0 bridge (`interaction_rules.gd` romance/Song Tu/age-18+ gates & hidden verbs, `world_builder.gd` `master` ties + `legendary_items` + `fallen_sects.ruin`, 50/50 `origins.tong_mon`, 20 new routes eliminating all `deg=0` settlements, 18 new ghost-clan kinsmen, 14 diegetic `famous_sites`, and 10 `Di Nguyện` legacy events) works cleanly and elevates the world.

However, adversarial inspection of the new data, code, and live screenshots surfaced **6 surgical Must-Fix items** (tiny diffs, zero redesign) that should be resolved before opening Phase B.

---

## 1. Must-Fix Now (Before Phase B)

| # | Severity | Target File(s) & IDs | Verified Defect | Exact Fix Required |
|---:|---|---|---|---|
| **1** | **P0 / Data Bug** | `world_history.json` (`legendary_items.phi_tuyet`), `items_named.json` (`hs-phi-tuyet`) | Phase A updated `fallen_sects` ruin from `#214` (`Băng Tâm Các`, living `great_seat`) to `#1394` (`Bắc Đình Thành`, `kind="ruin"`), **but left `"place": 214` on both `phi_tuyet` and `hs-phi-tuyet`!** `world_builder.gd:1732` therefore spawns a fallen ruin's lost sword inside living `Băng Tâm Các`. | Update `"place"` from `214` → `1394` in both `world_history.json["legendary_items"]["phi_tuyet"]` and `items_named.json["hs-phi-tuyet"]`. |
| **2** | **P0 / Live UI Bug** | New Game Screen (`02-origin-tong-mon-new-game.png`, `ui_terms.json` / New Game scene) | Bottom bar literally renders raw unlocalized i18n keys **`ui.menu.back`** (bottom-left) and **`ui.menu.copy_seed`** (bottom-right) on Minute 0 of the player's first impression. | Bind/add missing EN+VI localization keys for `ui.menu.back` and `ui.menu.copy_seed` (and fix raw Pinyin `"Xuan-tier Technique"` → Hán-Việt `Huyền` on the `Đệ tử tông môn` origin card while touching New Game strings). |
| **3** | **P1 / Live UI Legibility** | Character Sheet Header (`01-elder-thai-le-tuyet-sheet.png`, `character_window.gd`) | Top-left `Age 440 / 500 (60 y)` and top-right `Rating 88,980` (right beside the new `Vowed Celibate` badge) render in **low-contrast dark brown on near-black**, barely legible. | Lighten the header metadata text color to match the parchment/gold contrast of the `Vowed Celibate` badge. |
| **4** | **P1 / Lore-vs-Map Contradiction** | `world_continent.json` (`famous_sites`) + `l10n/vi/` (`site.*`) | Three newly rewritten retreat sites describe sitting at a Great Sect's *current* seat while their coordinates sit **84–125 tiles away** at the old pre-move seats: **`Văn Lôi Đài`** (`reg=18`, says *"above the rain-lashed eaves of Thính Vũ Lâu"*, actual seat `#874` in `reg=19`); **`Tố Tâm Động`** (`reg=9`, says *"behind Băng Tâm Các"*, actual seat `#214` in `reg=7`); **`Bích Ngô Đình`** (`reg=16`, says *"above Phượng Minh Cung"*, actual seat `#449` in `reg=20`). | **Unanimous Council Choice:** Reword all 3 `lore` entries (EN + VI) as **ancestral former-seat (`cựu sơn môn`) retreats** — zero coordinate/map-art churn (honoring `fixed-world.md`) and richer historical continuity! |
| **5** | **P1 / Broken Role Assumption (`Di Nguyện`)** | `world_scripted_events.json` (`swe_a7_16`, `thai_le_tuyet`) | `legacy_summary_vi` hardcodes **`"thay sư phụ phó hội"`** (*"in place of her master"*), which breaks grammatically and factually whenever `fallback_actor: ["disciple", "sect_successor", "elder"]` resolves to a non-disciple `elder` or `sect_successor`. | Replace `"thay sư phụ phó hội"` with role-neutral Hán-Việt phrasing such as **`"thay cố am chủ phó hội"`** (matching the role-neutral craft used on the other 9 `swe_a7_*` events). |
| **6** | **P1 / `han-viet-terminology.md` Breach** | `world_scripted_events.json` (all 10 `swe_a7_*` `legacy_summary_en` / `legacy_title_en`) | **10 / 10** new EN `Di Nguyện` texts translate sect/place names into English or Pinyin (`"Pear Blossom Hermitage"`, `"Red-Bean Manor"`, `"Listening-Rain Tower"`, `"Băng Tâm Pavilion"`, `"Phượng Minh Palace"`, `"Xiao-Yu Forest"`), violating `memory/han-viet-terminology.md` (sect names must stay **Hán-Việt first**: `Lê Hoa Am`, `Hồng Đậu Trang`, `Thính Vũ Lâu`, `Băng Tâm Các`, `Phượng Minh Cung`, `Tiêu Vũ Lâm`). | Restore Hán-Việt proper names across all 10 `swe_a7_*` `legacy_title_en` / `legacy_summary_en` strings. |

---

## 2. Minor / Fold Into Phase B (Non-Blocking)

1. **Vary the 3 New Ghost Clans' Family Mold + Add `person_lines`:** `Vương` (`#86`), `Thẩm` (`#57`), and `Lâm` (`#60`) currently share an identical 6-person demographic mold (`M~145 TC married + F~130 TC married + M~85 TC single + F~70 LK single + M~25 LK single + F 20 LK single`, `master=None`, `0/18` custom `person_lines`). In Phase B, vary 1–2 middle-gen marital states (e.g., 1 widowed matriarch, outer-town birthplaces, clan-elder `master` links) and author `person_lines` so Clan Origin players are greeted warmly by family.
2. **Mixed EN/VI Strings on English Sheets (`01`, `02`, `03`):** Pre-existing localization seams visible in live screenshots: `01` `RECENT HISTORY` mixes raw VI (`"Thái Lê Tuyết trở thành trụ trì Lê Hoa Am."`, `"Lâm Vô Danh gặp gỡ..."`) beside EN (`"comprehends Trấn Đạo"`); `02` prints `"18 LT/yr Stipend"`; `03` prints `Path: Trung lập`, `Craft: Trận sư`, `Nguyên Anh Sơ kỳ`.
3. **Married Player + `charm` (`comely` Trait) UX Clarity (Council 2–1 Resolution):** `@player-advocate` and `@world-architect` voted to keep `charm` (`Mê hoặc`) strictly romantic/hidden when married in Phase A (zero churn on `interaction_rules.gd`), folding into Phase B a clear `comely` trait tooltip or non-romantic post-marriage social-poise perk. *(`@xianxia-critic` noted a minority preference to decouple `charm` from `actor_married` immediately so `comely` stays active as natural charisma.)*
4. **3 Additional Earth-Poet Citations Found in `legendary_items`:** `tram_sa_kich` (`Đỗ Mục`), `doc_dieu_can` (`Liễu Tông Nguyên`), and `phi_tuyet` (`Sầm Tham`) — fold into Phase B's Earth-leak purification pass (total ≥9/34).
5. **Small Hygiene Items:**
   - Mirror the 10 inline `Di Nguyện` legacy strings into `l10n/{vi,en,zh_CN}/world_scripted_events.json` during Phase B localization sync.
   - In `cast_life_engine.gd:896` (`grant_dao_lu`), also set `marital_status = "married"` (mirroring `interaction_service.gd:1679`) alongside the `dao_lu` tie.
   - Note in Phase B ruin lore that `#1394 Bắc Đình Thành` is `Hồ Thiên Phái`'s surviving volcanic outpost (since `Băng Tâm` occupies original seat `#214`).
   - On future evidence re-shots, scroll `01` down to verify `BONDS` hidden and `02` down to show the 50-sect picker.

---

## 3. Confirmed Wins (Verified in Code, Data & Live Screenshots)

1. **Dignified Elder Sheet & Ironclad Romance Gates (`A1` + `01-elder-thai-le-tuyet-sheet.png`):** `interaction_rules.gd:551-681` + `interaction_service.gd:123-131` completely hide `dao_lu`, `propose_dual_cultivation`, and `charm` on all permanent blocks (`elderly` visage, `<18`, `kin`, `su_do`, `married`/`vowed`/`vowed_widow`/`solitary`, `celibate_strict`, `CLOSED_HIGH_RANKS` unless `romance_open`), and dynamically lock aging NPCs past `0.92` lifespan via `_QCommon.is_elderly_visage()`. **130** living cast cleanly flagged `visual_age_band: "elderly"` (**0/108 `CANON_OLD_CAST` missed**). Live screenshot `01` confirms `Vowed Celibate` badge and zero flirt verbs on `Thái Lê Tuyết`!
2. **Age-18+ Floor Clean Across All Story & Courtship Cast (`A2`):** All 12 Year-0 `story_dl_` heroines and all 12 `courtship_arcs` are now **18+** (`court_12`: `du_nguyet_giam` 20 ↔ `tong_mac_tinh` 34) with **0 stale age-prose leaks** in `world_history.json` or `events_stories.json`. Canon restraint held (`nghe_hong_dau` kept `prime/single/romance_open`; `on_thuc_ha`, `kieu_vong_hai`, `mong_thuy_huong` set to `vowed_widow`).
3. **High-Craft 18 New Ghost-Clan Kinsmen (`A2`):** `#86 Vương`, `#57 Thẩm`, `#60 Lâm` are all live with `cast_builds`, 100% EN+VI overlays, zero LLM clichés or `LEFT`/`RIGHT` prompt leakage, and deeply grounded local ties (`Vương Thừa Điền` & `Tô Như Đạo` tying directly into `Tạ Cựu Đường`'s Phong Lâm letters; `Thẩm` harbour trade; `Lâm` lacquer/timber craft vs `Lãng Đào Môn`).
4. **Zero Disconnected Settlements & 50/50 Origin Sects (`A4`):** All 3 stale Great Sect origin regions fixed, all **50/50** sects selectable with 0 region mismatches, and 20 realistic local routes (`3.2–35.1` tiles) reduce `deg=0` settlements (seats/cities/towns/villages/mines) to **0**.
5. **`WorldBuilder` Foreign Keys & Chronology Repaired (`A2`/`A3`):** All **34/34 `ties[kind="master"]`** imported cleanly with 0 inversions (`du_chuc_nhi` conflict cleanly dropped); all **11/11 `fallen_sects.ruin`** linked to valid `kind=="ruin"` places; all **34/34 `legendary_items`** wired via `legendary_key` into `world_builder.gd:1488-1617`; all 4 chronology bugs (`V132`, `N-thinh_vu-07`, `N-nhan_tran-01`, `N-tuan_tung-01`) and 5 master-disciple gaps (`17–20y`) fixed.
6. **Clean Diegetic `famous_sites` & Sublime VI `Di Nguyện` Craft (`A2`/`A5`):** All 14 `famous_sites` now have `region > 0` and 0 Earth poet / Red Cliff / `#27` leaks (preserved cleanly in `etymology_note`). The VI `Di Nguyện` texts display peak Hán-Việt literacy (`cố am chủ`, `cố cốc chủ`, `cố trang chủ`, `viên tịch` for Abbess `Thái Lê Tuyết` vs `tọa hóa`/`quy tiên` for Daoists).

---

## 4. Verified Clean / Retracted False Alarms (Do Not Waste Cycles)

- **`hs-phu-tang-chi` / `hs-huyet-mac-but` `element` (RETRACTED):** `items_named.json` supports only the 9 engine elements + `""` (`quang`/`am` are not valid `element` keys). `hs-huyet-mac-but` (`element: ""` + `scope: ["am"]`) matches existing Darkness relics (`tx-iron-horse-banner`, `tx-iron-horse-tally`) 100%, and `hs-phu-tang-chi` (Sun Tree) intentionally uses solar `hoa`.
- **`hs-kinh-nha` (`Kình Nha Đao`, base `phi_kiem`) — CLEAN:** Zero `"sword"`-scoped modifiers (`attack_pct` scoped `["thuy"]` + unscoped stats); `items_artifacts.json` has no sabre base.
- **`van_thanh_le` Missing from `01` `TIES` Preview — CLEAN (No Inversion):** All 34 `ties[kind="master"]` have correct `(disciple, master)` orientation; `van_thanh_le -> thai_le_tuyet` is live (`game_query.gd:1344` simply caps the compact preview card to `other.slice(0, 3)`).
- **`van_thanh_le` (`vowed`) vs `court_03_glacier_cairn` — CLEAN:** `cast_life_engine.gd:800-900` runs `court_03` without deadlock, and `query_common.gd:502-518` flips her badge dynamically once `dao_lu` is granted.
- **`swe_a7_41` (`quan_vu_thanh`) Pronoun — ACCURATE:** `quan_vu_thanh` has `sex: "F"`, so EN `"her"` and VI `"bà"` are 100% correct.
