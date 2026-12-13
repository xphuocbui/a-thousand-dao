# Phase C Adversarial Swarm Council Review — *A Thousand Daos*

**Date:** 2026-12-12  
**Reviewing Body:** 5-Seat World Content Polish Council (`@data-sleuth`, `@xianxia-critic`, `@world-architect`, `@player-advocate`, `@council-scribe`)  
**Scope Audited (Read-Only):** All 6 Phase C lanes (`C1`–`C6`) — `evergreen_world_cycles.gd`, `world_ticker.gd`, `world_ticker_demographics.gd`, `families.gd`, `sect_politics.gd`, `world_scripted_events.json` (`swe_c2_01..14`), `cast_life_events.json`, `world_history.json` (`clans`, 430 typed `kin`, 80 `tile_secrets`, 28 `hidden_slots`), `world_continent.json` (`features`), `economy.json` (`black_markets`, `grand_auctions`), `world_provinces.json` (705), `tribulation_bosses.json` (5 callbacks), `dao.json` (301/301 `Đạo Ngôn`), and `l10n/{en,vi}/`.

---

## Overall Verdict: **`PASS WITH FIXES`**

Phase C's **literary craft and core simulation architecture are genuinely impressive**: all `301/301` `Đạo Ngôn` aphorisms are unique, poetic, and jargon-free; all `705/705` provinces are free of `"No one lives here"` filler; all `5` Heavenly Tribulation callbacks and `3` `Hắc Thị` black markets are canon-authentic; `evergreen_world_cycles.gd` is 100% deterministic with clean persistence; and `sect_politics.gd`'s emergent collapse conserves money via `MoneyLedger` (`|gap| == 0`) and re-homes quests with zero soft-locks.

However, adversarial audit caught **1 P0, 5 P1, 3 P2, and 3 P3 defects** that must be fixed right now before handing Phase C to the independent **Claude Opus 5.5 (High)** + **Codex GPT-6.3 Astra (High)** cross-provider review gate.

---

## 1. Prioritized Fix List (P0 → P3 — Fix All Before External Cross-Provider Gate)

### P0 — Must-Fix Immediately (Player-Visible Localization Break)

| # | Lane | Target File(s) & IDs | Verified Defect | Exact Fix Required |
|---:|---|---|---|---|
| **1** | **C1** | `assets/data/l10n/{en,vi}/` + `evergreen_world_cycles.gd`, `world_ticker_demographics.gd`, `sect_politics.gd` | **ALL 10 new C1 `history.*` chronicle keys are completely absent from `assets/data/` (`l10n/en/`, `l10n/vi/`, `world_generation.json`):** `history.evergreen_secret_realm`, `history.evergreen_beast_tide`, `history.evergreen_grand_auction`, `history.evergreen_sect_tournament`, `history.evergreen_prodigy_wave`, `history.tick_npc_marriage`, `history.sect_fallen`, `history.sect_minor_collapsed`, `history.vassal_splinter_switch`, `history.vassal_splinter_independent`. Because `Loc.render_chronicle()` (`loc.gd:609-640`) finds no template, **English players see raw hardcoded Vietnamese strings** (`"Năm 1265, Bí Cảnh..."`, `"X và Y kết thành đạo lữ tại Z."`) in News & Chronicle! | Add clean EN + VI templates (following `han-viet-terminology.md`) for all **10** `history.*` keys in `l10n/en/` and `l10n/vi/` and add a GdUnit4 assertion confirming `Loc.render_chronicle()` renders English cleanly for every C1 event kind. |

---

### P1 — Must-Fix Before External Gate (Structural, Canon & Guardrail Bugs)

| # | Lane | Target File(s) & IDs | Verified Defect | Exact Fix Required |
|---:|---|---|---|---|
| **2** | **C1** | `src/gameplay/world/world_ticker_demographics.gd:834-961` | **Procedural Marriage Can Hijack 20/24 `courtship_arcs` Cast + Missing Same-Surname Guard:** `_STORY_DL_PROTECTED_KEYS` protects only the 16 `story_dl_` heroines, leaving **20 of 24 `cast_life_events.json` `courtship_arcs` actors** (`dinh_pha_son`, `mac_tam_phong`, `phan_kinh_dao`, `khuong_truc_kiem`, `thang_vo_ta`, `ly_khe_thu`, `ta_quy_yen`, `do_tieu_lien`, `ho_dang_son`, `me_dien_nhi`, `cung_hoang_tinh`, `diep_suong_ngai`, `luu_tung_nhai`, `thuy_van_trieu`, `moc_tinh_hoai`, `van_to_khanh`, `hang_tinh_sa`, `du_nguyet_giam`, `tong_mac_tinh`, `van_thanh_le`) unprotected — a random Spring 1201 marriage permanently deadlocks their authored 3-stage courtship arcs! Also lacks a **same-surname (`đồng tính bất hôn`) guard** at L954–958, permitting unlinked clan cousins to marry. | Add all 24 `courtship_arcs` actors (or load them dynamically from `cast_life_events.json`) into the marriage protection set, AND add a same-surname guard (`_surname(a) != _surname(b)`) to procedural NPC pairing. |
| **3** | **C3** | `assets/data/world_history.json` (`ties` — 430 typed `kin`) | **Mortal ~45y Age-Gap Heuristic Mislabeled 69 / 148 Cultivating Parents/Uncles as `grandparent_of`:** Cultivating parents routinely have children at age 50–145; using a mortal age cutoff caused **69 of 148** `grandparent_of` ties to directly contradict explicit `son`/`daughter`/`father`/`mother`/`uncle` bio prose! Examples: `cat_luu_quang (960) -> cat_doan_nhac (1070)` (*"First son of the head"*), `cat_luu_quang -> cat_thoi_phong (1102)` (*"son of Thối Tinh Môn's head"*), `lo_thu_ha (1000) -> lo_thanh_ngan (1140)` (*"mother of..."*), `ta_khac_thach (1060) -> ta_tieu_bi (1180)` (*"the stele warden's son"*), `tang_bach_thong (1050) -> tang_phan_ly / tang_van_tieu` (*"father of..." / "Daughter of..."*), `dien_han_tac -> dien_tieu_thach` (*"The grave-cutter's son"*), and `cat_doan_nhac -> cat_tinh_chuy` (*"raised by his **uncle**"* → `extended_kin`, NOT `grandparent_of`!). | Reconcile all 148 `grandparent_of` ties against character `role`/`wants`/`secret`/`gloss` prose: retag direct parent-child pairs as `parent_of` and uncle/aunt/cousin pairs as `extended_kin`, reserving `grandparent_of` strictly for true 2-generation grandparent bonds. |
| **4** | **C3** | `assets/data/world_history.json` (`clans`) + `l10n/{en,vi}/world_history.json` | **Clan Canon Contradiction (`Ôn ↔ Tưởng`), Asymmetric Rivalry (`Lục → Vương`) & `0/9` Clan L10n:**<br>(a) **`on` (`Ôn gia`) ↔ `tuong` (`Tưởng gia`)** are marked `rival_clans`, directly contradicting canon bios (`on_thuc_ha` *"married into the Tưởng of Chân Kim"*; `on_the_hoanh` + `tuong_ngoc_can` co-parent `on_song_ngoc`) — they are **intermarried in-law houses (`thông gia`)** sharing `Chân Kim Các`!<br>(b) **Asymmetric rivalry:** `luc` lists `rival_clans: ["vuong"]`, while `vuong` lists only `["ta"]`.<br>(c) **`clans` has `0/9` `l10n` records** (unlike `tile_secret` 80/80 and `hidden_slot` 28/28). | Remove `on` and `tuong` from each other's `rival_clans` (tag as `allied_clans` / `in_law_clans` instead); make `luc` ↔ `vuong` symmetric (or give `luc` a clean symmetric rival); add EN + VI `l10n` records for all **9 `clans`**. |
| **5** | **C3 + C4** | `world_history.json["features"]`, `world_continent.json["features"]`, `economy.json`, `world_builder.gd`, `interaction_service.gd`, `evergreen_world_cycles.gd`, UI | **Unwired New Data Silos & Duplicated `features` Table (Dead JSON Risk):**<br>(a) Both `world_continent.json["features"]` (19 rich records + EN/VI l10n) AND `world_history.json["features"]` (19 bare `{kind, tile, name}` stubs) exist — **and `src/` reads NEITHER**.<br>(b) `clans` / `clan_id` (9 clans, 85 cast) have **0 `src/` readers**.<br>(c) `economy.json["black_markets"]` (3) and `economy.json["grand_auctions"]` (10) have **0 `src/` readers**, meaning players never see `Dạ Vũ Hắc Thị`, `Dạ Bôi Hắc Thị`, or `Vụ Đăng Hắc Thị` in play! | **(i)** Remove or deduplicate the bare `world_history.json["features"]` stub so `world_continent.json["features"]` is the single canonical source.<br>**(ii)** Pass `clan_id` through `world_builder.gd` `_apply_social_fields()` and read it in `interaction_service.gd` `_ripple_clan_attitude()` (~15 lines — brings all 9 clans mechanically alive!).<br>**(iii)** Wire `evergreen_world_cycles.gd` `_fire_grand_gathering()` to pull names/schedules from `economy.json["grand_auctions"]`, and surface a lightweight badge/lore blurb on Place/Market/Map UI for `black_markets` (`Hắc Thị`) and `world_continent.features`! |
| **6** | **C2** | `assets/data/world_scripted_events.json` (`swe_c2_01`, `van_hac`) | **Role-Hardcoded `Di Nguyện` Wording:** `swe_c2_01` `legacy_summary_vi` hardcodes **`"tuân theo di nguyện thầy"`** (*"following master's dying wish"*), despite `fallback_actor: ["disciple", "sect_successor", "elder"]` (exact same Phase A bug as `swe_a7_16`). | Replace `"tuân theo di nguyện thầy"` with role-neutral **`"tuân theo di nguyện cố viện chủ"`**. |

---

### P2 — Overlay & Structural Hygiene (Fix Before External Gate)

| # | Lane | Target File(s) & IDs | Verified Defect | Exact Fix Required |
|---:|---|---|---|---|
| **7** | **C2** | `assets/data/l10n/{en,vi}/world_scripted_events.json` | All **14** new events (`swe_c2_01..14`) store titles/summaries/legacies inline only (`0` overlay records), breaking parity with the 792 existing `SWE-*` overlay entries (and with Phase A's 10 `swe_a7_*` inline-only note). | Mirror all **14 `swe_c2_01..14`** entries into `l10n/{en,vi}/world_scripted_events.json` for full overlay parity. |

---

### P3 — Hán-Việt Precision Polish (Fix Alongside P0–P2)

| # | Lane | Target File(s) & IDs | Verified Defect | Exact Fix Required |
|---:|---|---|---|---|
| **8** | **C2** | `world_scripted_events.json` (`swe_c2_04`, `phi_nhan_tam` of `trac_anh`) | Uses **`viên tịch`** (strictly Buddhist monastic death) for secular terrace elder `Phí Nhân Tâm`. | Replace `viên tịch` → **`quy tiên`** or **`tạ thế`**. |
| **9** | **C6** | `assets/data/dao.json` (`ways[nhan_qua].dao_quote`) + `l10n/en/dao.json` | Uses bare English **`"Nascent Soul"`** without Hán-Việt annotation (`han-viet-terminology.md`). | Update `"Nascent Soul"` → **`"Nascent Soul (Nguyên Anh)"`** (or timeless `"Nguyên Anh ancestor"`). |
| **10** | **C5** | `assets/data/tribulation_bosses.json` (`tk_nghiep_hoa_loi_kiep`) + `l10n/{en,vi}/tribulation_bosses.json` | Writes `"Bắc Thần Ước"` instead of the canonical **`"Bắc Thần Minh Ước"`** used in `great_projects.json` `#5`. | Align `"Bắc Thần Ước"` → **`"Bắc Thần Minh Ước"`** across base/EN/VI. |

---

## 2. Confirmed Wins Across C1–C6 (Do Not Regress!)

1. **C6 `301/301` `Đạo Ngôn` Aphorisms (`dao.json` + EN/VI):** Genuine literary triumph — **301/301** populated, **0** exact duplicates, **0** ARPG jargon leaks, **0** Earth citations, and extraordinary opening diversity (max 2-word opener is only `3/301` EN / `2/301` VI!).
2. **C5 `705/705` Provinces & 5 `Thiên Kiếp` Callbacks:** **0** remaining `"No one lives here"` / `"không ai sống"` filler across all 705 provinces (EN+VI); all **5** tribulation lore callbacks (`Cửu Thiều`/`Lạc Thiều Âm`, `Hầu Xuân Lôi`/`Khải Lôi` 480, `Khúc Hồ Già`/`Hồ Thiên` 425, `Quý Trường Kích`/`Chiết Kích Nguyên` 803, `Bắc Thần Minh Ước`) verified 100% canon-accurate with zero mechanic/stat drift.
3. **C1 Deterministic Core & Zero-Softlock Emergent Politics:** `evergreen_world_cycles.gd` uses **0** global RNG draws (`RngUtils.stable_hash` + persisted `world:w_evergreen_cycles`); `sect_politics.gd:2616-2708` cleanly ends wars, conserves treasury via `MoneyLedger` (`|gap| == 0`), releases members/player (`former_sect_id`), and re-homes active/offered quests to `active_lord_id`.
4. **C3 Exploration Wonder (`80` `tile_secrets` & `28` `hidden_slots`):** **80/80** redistributed across 20 regions (`0` OOB, `0` duplicate names/stems, `80/80` EN+VI) and **28/28** named `hidden_slots` (`0` broken `origin` refs, all `8` relic slots covered, `28/28` EN+VI).
5. **C4 Authentic `Hắc Thị` Craft:** `Dạ Vũ Hắc Thị` (#42), `Dạ Bôi Hắc Thị` (#35 — verified `coast=True, port=True`!), and `Vụ Đăng Hắc Thị` (#1064) feel genuinely *Phàm Nhân Tu Tiên*.
6. **C2 Clean Flags, Mortality Safety & Ancestral-Seat Continuity:** `protected_romance_flags` is **100% clean** (`0` dead flags across 12 `courtship_arcs`); **14/14** `swe_c2_01..14` carry complete `fallback_actor` + `legacy_title`/`legacy_summary` (EN+VI) and preserve Hán-Việt proper names in EN; `swe_c2_09` seamlessly honors Phase A/B's ancestral-seat canon (*"bearing Băng Tâm Ngọc Hồ back from Tố Tâm Động to Ngọc Hồ Sơn"*).

---

## 3. Verified Clean / Cleared False Alarms (Zero Wasted Cycles)

- **`evergreen_world_cycles.gd:294` `people_refs.append(ruling_sid)` — CLEARED (NOT A BUG):** Matches engine-wide convention (`sect_politics.gd:2724`, `cast_life_engine.gd:924`), where both person IDs and sect IDs sit in `db.log_event`'s `actors`/`people` array so `db.events_of(sect_id)` indexes sect chronicle entries cleanly.
- **4 Cultivating `sibling` Pairs With `>25y` Age Gap — CLEARED (GENUINE):** `cat_thoi_phong`/`cat_doan_nhac` (32y), `tieu_thu_dao`/`tieu_thu_tan` (34y), `luc_ke_dien`/`luc_dao_hoa` (35y), `quan_than_ngon`/`quan_phuc_thu` (45y) are authentic long-lived cultivating siblings (focus C3 `kin` cleanup strictly on the 69/148 `grandparent_of` bio contradictions).
- **`swe_c2_06` (`tao_mo_tu`) & `swe_c2_14` (`bach_ngung_lo`) Mortality Safety — CLEARED:** All 14 `swe_c2_01..14` already carry complete `fallback_actor` + `legacy_title`/`legacy_summary` (EN+VI).
