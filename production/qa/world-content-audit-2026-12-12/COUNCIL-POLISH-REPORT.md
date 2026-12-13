# World Content Polish Council — Master Report (*A Thousand Daos*)

**Date:** 2026-12-12  
**Council Roster:**  
- **`@data-sleuth`** — Quantitative Forensic Auditor & Code-to-Lore Verifier  
- **`@xianxia-critic`** — Xianxia Authenticity & Genre Purist (*Phàm Nhân Tu Tiên* social logic & Hán-Việt register)  
- **`@world-architect`** — Macro Worldbuilding, Systems-Lore & Structural Coherence  
- **`@player-advocate`** — Player Immersion, Emotional Stakes & Anti-Filler Critic  
- **`@council-scribe`** — Chief Advisor, Debate Moderator & Report Scribe  

**Document Structure:** Living multi-wave audit. Every Wave is organized strictly **High-Level (Macro) → Mid-Level (Meso) → Low-Level (Micro)**, grounded in verified code/data forensics, Council debate resolutions, ranked P0–P3 implementation targets, concrete named offender tables, and explicit User Design Rulings.

---

## WAVE 1 — Cast Social Fabric, Marriage/Kinship, Age/Appearance & Romance Rules

> **User Trigger:** *"Content wise, the world still feel unpolished enough. For example, the older casts, should at least be married, especially those that look old, they shouldnt be romancable, can you imagine romancing a granny?"*

### 1. Hard Forensic Metrics (`@data-sleuth`)

Audited against `assets/data/world_history.json` (`start_year = 1200`), `assets/data/cast_life_events.json`, `assets/data/events_stories.json`, `assets/data/npc_interactions.json`, `assets/data/npc_dialogue_lines.json`, `assets/data/traits.json`, and `src/gameplay/`.

#### 1.1 Cast Demographics, Marriage (`dao_lu`) & Kinship (`kin`) at Year 1200
- **Total authored cast:** **1,994** people (**1,833 living**, **161 dead**).
- **Total authored ties:** **2,398** (100% between living pairs; **`kin_with_dead = 0`**):  
  `friend` 1,314 | `rival` 423 | `kin` 399 | `debt` 118 | `enmity` 76 | `master` 35 (+1,405 `people[].master`) | **`dao_lu` 19 (38 people = 2.1% of living cast)** | `ket_nghia` 10 | `feud` 4.
- **Schema gaps on `people[]` & `sects[]`:** Zero fields for `marital_status`, `widowed`/`late_spouse`, `celibate`/`vowed`, `romanceable`, `visual_age_band`, or `sect.marriage_policy`. `clan_id` (from `design/gdd/npc-relationships.md` Rule 2) has **0 occurrences in `src/`**. **49/50 sects** have empty `doctrine`.

| Realm | Living | M / F | Age (min / med / max) | `dao_lu` | `kin` |
|---|---:|---|---|---:|---:|
| `luyen_khi` (Qi Refining) | 936 | 478 (51.1%) / 458 (48.9%) | 15 / 21 / 108 | **10 (1.1%)** | 255 (27.2%) |
| `truc_co` (Foundation Est.) | 656 | 359 (54.7%) / 297 (45.3%) | 16 / 75 / 198 | **17 (2.6%)** | 168 (25.6%) |
| `ket_dan` (Golden Core) | 198 | 110 (55.6%) / 88 (44.4%) | 92 / 210 / 480 | **11 (5.6%)** | 60 (30.3%) |
| `nguyen_anh` (Nascent Soul) | 40 | 25 (62.5%) / 15 (37.5%) | 250 / 480 / 780 | **0 (0.0%)** | 8 (20.0%) |
| `hoa_than` (Deity Transform.) | 3 | 2 (66.7%) / 1 (33.3%) | 820 / 1,120 / 1,440 | **0 (0.0%)** | 0 (0.0%) |
| **Total Living** | **1,833** | **974 (53.1%) / 859 (46.9%)** | **15 / 42 / 1,440** | **38 (2.1%)** | **491 (26.8%)** |

#### 1.2 Marriage Rate by Rank, Age, Sect & Visual Elderly Status
- **By Rank:** `tong_chu` (Sect Head) **5/50 (10.0% — 0/7 Great Sect heads!)** | `thai_thuong` **0/11 (0.0%)** | `retired_head` **0/2 (0.0%)** | `truong_lao` **7/138 (5.1%)** | `chap_su` **4/139 (2.9%)** | `noi_mon` **1/625 (0.2%)** | `ngoai_mon` **0/562 (0.0%)** | Loose/Sectless **20/194 (10.3%)**.
- **Sect & Political Marriage Density:** Only **9 of 19** `dao_lu` couples belong to the 50 sects (1.1% of 1,639 sect cultivators); **10 of 19** are loose/market folk. **Cross-sect marriages (`liên hôn`): 0 / 19** across 7 Great Sects and 43 vassal Minor Sects (`vassal_of: 43`).
- **Age Distribution (living):** `<18`: **167** (age 15: 3, age 16: 67, age 17: 97) | `18–29`: 628 | `30–39`: 87 | `40–59`: 160 | **`60–99`: 393** | **`100–199`: 239** | **`200–499`: 137** | **`500+`: 22**.
  - Among **791** living NPCs age ≥ 60: only **34 (4.3%)** have `dao_lu`.
  - Among **398** living NPCs age ≥ 100: only **21 (5.3%)** have `dao_lu`.
- **Elderly Portrait & Prose Coverage:**
  - `src/gameplay/session/query_common.gd:214-376` (`CANON_OLD_CAST`, **108** living: 29 F, 79 M) + `world_builder.gd:436-440` (`PORTRAIT_OLD_LIFESPAN_FRAC := 0.92`) flag **109 living cast** as `aged_old = true` at Year 0 (**29 F, 80 M**). **103 / 109 (94.5%) are single** — and **100% of those 103 are romanceable today**.
  - **20 additional living NPCs** (13 F, 7 M) have explicit elderly prose (`stooped`, `silver-haired`, `grey-haired`, `bent old man`) yet are **missing from `CANON_OLD_CAST`**.
- **Single-Parent & Prose Desyncs:**
  - Of 399 `kin` ties, 327 are intergenerational (gap ≥ 18y) spanning **216** older-gen parents/elders — only **33 / 216 (15.3%)** have a `dao_lu` (**183 single parents**, including **2 pairs that share a living `kin` child with no `dao_lu` tie**).
  - **94 / 247** living NPCs mentioning children/parents/grandchildren in prose have **0 `kin` ties**; **12 / 25** mentioning husband/wife/widow have **no `dao_lu` or widow state**.
- **Zero-New-NPC Pairing Capacity (`@data-sleuth` #24):** Among existing non-monastic living cast (same sect/home, opposite sex, non-kin, ±1 realm), **119 pairs** can immediately pair **136 / 183 (74.3%)** single older-gen `kin` parents, and up to **219 new pairs (438 NPCs)** exist among age ≥ 60 (+34 existing = **59.7% headroom**) — proving we can hit a rich **35–45% elder marriage rate with 0 filler NPC stubs**.
- **Code & Dialogue Surface Forensics:**
  - `npc_interactions.json` → `dao_lu` has `show_greyed_on_req_fail: true` (displays the romance button on **every met NPC's sheet**). `interaction_rules.gd:464-539`, `ties.gd:348-380`, and `interaction_service.gd:1640-1703` check **zero** of: `aged_old`, `age`, `age_gap`, `kin`, `su_do`, `sect_rank`, monastic vows, or gender.
  - `propose_dual_cultivation` (`Đề nghị song tu`) requires only `[met, band_min: friendly]` — **does not even check `neither_has_dao_lu`**. Verified in `traits.json` & `interaction_service.gd:2037-2042`: **zero combat/build mechanics depend on non-`dao_lu` `propose_dual_cultivation`**.
  - `story_dl_01..16` (16 bespoke Dao Companion heroines): **6 / 16** are `< 18` at Year 0 (ages 15–17). `courtship_arcs` (12 NPC arcs): **6 / 12** involve an actor `< 18` at Year 0.
  - `world_builder.gd:574-578` **silently drops all 35 `ties[kind="master"]`** entries from `world_history.json`, wiping **18 unmirrored master-disciple ties** of flagship heroines & featured cast.
  - `person_lines`: **551** total (244/246 featured cast; 29.2% of living cast) cover **only `greet` (551) and `news` (542)** — **0 / 551** custom `dao_lu`, `charm`, or `propose_dual_cultivation` lines. Generic pools have only 12/11 accept and 8/8 refuse lines — and the `:cold`/`:hostile` refusal buckets (including `pious:cold` celibate refusal!) are **100% unreachable dead code** because `dao_lu` requires `band_min: close` and `propose_dual_cultivation` requires `band_min: friendly`.
  - Text hygiene: **12** featured cast have raw ALL-CAPS image-gen prompt leakage (`LEFT` / `RIGHT`) in player-visible `appearance`; **25–38** share copy-paste `"— and to meet/find/walk beside one person..."` `wants`; **72.2%** (1,324/1,833, all Tier C) have blank `wants`/`secret`.

---

### 2. High-Level (Macro) Critique & Council Debate Resolutions

#### Core Diagnosis
The "romanceable granny" defect is not an isolated missing `if` check — it is the surface symptom of **three deep macro flaws**:
1. **Western Dating-Sim Universalism over Xianxia Social Hierarchy (`bối phận`):** Every met NPC is treated as a single, available romance target one gift-loop away from courtship, with `dao_lu` permanently visible on every character sheet (`show_greyed_on_req_fail: true`), ignoring visual age (`aged_old`), monastic vows, family taboos (`kin` incest, `su_do` master-disciple), marital status, and realm seniority.
2. **Missing Societal Middle Layer (Atomized Monads):** Between individual cultivators and the 50 sects, the living social fabric — marriages, political alliances (`liên hôn`), multi-generational bloodlines (`tu tiên gia tộc`), war widows (`Hồng Nhan Khô Cốt`), and sect celibacy/clan doctrines — is effectively absent (`2.1%` married, `0` cross-sect marriages, `0` dead-history kinship links).
3. **Both Ends of the Age Spectrum & Voice Spectrum Are Unprotected:** Alongside 103 single romanceable elderly-portrait grandmothers/abbesses/hermits, **6 of 16 flagship `story_dl_` heroines** and **6 of 12 `courtship_arcs`** involve **15–17-year-old minors** in a game featuring `"Propose dual cultivation"`. Meanwhile, genuinely evocative bespoke writing (`story_dl_01–09`) collides violently with a cardboard sandbox UI, `lão thân` granny-coquette register collisions, and image-gen prompt leaks.

#### Key Council Debate Resolutions (Where Lenses Clashed & Converged)

| Debate Clash | Positions Raised | Unanimous Council Resolution |
|---|---|---|
| **1. Youthful-Looking (`Trú Nhan`) High-Realm Elders vs. Visual Elderly Elders** | `@xianxia-critic` emphasized that *Phàm Nhân Tu Tiên* Golden Core / Nascent Soul immortals preserve youthful looks (`Trú Nhan`), so age alone shouldn't ban romance (`ve_tinh_han` 340y, `hua_thanh_dao` 365y, `nghe_hong_dau` 400y). `@player-advocate` warned that letting a Luyện Khí kid spam gifts to woo a 365y sect matriarch breaks immersion, and non-featured elders shouldn't feel like spreadsheet targets. | **Two-Layer Bright Line:** (a) **Hard Block + Verb HIDDEN** for `visual_age_band == "elderly"` (`aged_old` + 20 unflagged elderly prose NPCs), `married`, `vowed`, `vowed_widow`, `kin`, `su_do`, and `age < 18`. (b) **Youthful `Trú Nhan` Elders:** Default `thai_thuong`, `retired_head`, and `tong_chu` to non-romanceable (`married`/`widowed`/`vowed`/`solitary`) unless explicitly flagged `romance_open: true` (e.g., `ve_tinh_han`, `hua_thanh_dao`, `nghe_hong_dau`). Romanceable youthful high-realm elders AND youthful `truong_lao` require **`bối phận` parity (`|player_realm - npc_realm| <= 1`, or Kết Đan+ renown parity, or authored `story_dl_` bridge)**. |
| **2. Backfilling Elder Marriages Without "Cardboard Spouse Bloat"** | `@world-architect` called for fixing the 2.1% marriage rate + 0 cross-sect marriages + 183 single parents + Year-1300 demographic decay. `@player-advocate` pushed back hard against spawning 300 nameless Tier-C spouse stubs with blank `wants`/`secret`. `@xianxia-critic` warned against medieval-Europe 95% marriage — xianxia needs widows (`tang ngẫu`) and solitary Dao-seekers (`độc hành thanh tu`). | **Zero-Filler 4-State Elder Mix** (verified viable by `@data-sleuth` #24 — 59.7% headroom from existing cast alone): Across the 791 age-60+ / 103 single `aged_old` cast, target **35–45% `married`** (paired from *existing* cast, prioritizing the 216 `kin`-parents + **10–15 cross-sect `liên hôn`**), **25–30% `widowed`** (linking ~30–40 to the 94 recent historical dead `died ≥ 900` via `late_dao_lu`, rest via compact `late_spouse` text — **0 living stubs**), **15–20% `vowed`**, **10–15% `solitary`**. **Hard cap: 0 filler stubs** (at most ≤12 bespoke consorts only if a Great Sect head's plot demands one). |
| **3. `Băng Tâm Các` & `Lê Hoa Am` Celibacy vs. Authored Romance Arcs** | `@xianxia-critic` initially flagged both `Lê Hoa Am` (`van_thanh_le`/`court_03`) and `Băng Tâm Các` (`bach_ngung_lo`/`court_02`, `bl_03`/`bl_04`) as celibate orders. `@world-architect` & `@xianxia-critic`'s own data checks caught that `Băng Tâm Các` is **57M/60F co-ed** with a canon `dao_lu` couple (`kha_tinh_ba ↔ lam_tuyet_dieu`) and 12 `kin`-parents, whereas `Lê Hoa Am` is **0M/19F** all-female nunnery! | **Two-Tier Austere Sect Policy:** (a) **`celibate_strict`** (`le_hoa` all ranks; elders/abbots of the 4 Daoist `Quán`: `cung_tinh`, `van_khoi`, `nhan_van`, `coc_vu`) — hard-blocks elders, while junior romance arcs (`van_thanh_le`/`court_03`) require explicit **breaking vows / leaving sect (`phá giới / xuất am`)** drama. (b) **`ice_heart_taboo` / `sect_restricted`** (`bang_tam`, `tam_kiem`) — preserves canon `kha_tinh_ba ↔ lam_tuyet_dieu`; office-holding/elder keepers (`so_ngoc_ho`, `tiet_han_mai`) are `vowed`, while junior unions trigger solemn restraint/elder-sanction friction instead of breezy gossip (`bl_03`/`bl_04`). |
| **4. `propose_dual_cultivation` (`Song Tu`) & Widows (`tang ngẫu`)** | `@xianxia-critic` demanded `Song Tu` require `dao_lu` everywhere except demonic sects (`hong_dau`). `@player-advocate` checked whether that soft-locks `dual_cultivator` trait builds. `@data-sleuth` verified **0 builds depend on non-`dao_lu` `Song Tu`**. | **Unanimous Lock:** `propose_dual_cultivation` **hard-requires `dao_lu`** across all orthodox/neutral sects; non-spouse `Song Tu` is permitted **ONLY** at `close` + **scandal/reputation risk** in `dual_cultivation` (`ma`) sects (`hong_dau`) or mutual `dual_cultivator` trait, and obeys every hard block (`aged_old`, `married`-to-other, `vowed`, `kin`, `su_do`, `<18`). Widows split into **`vowed_widow` (`thủ tiết`, default for elderly & grief-defined widows, hard-blocked)** vs rare **`widowed_open`** (youth/prime visage only). |
| **5. Romance UI Visibility & Age Floor** | `@player-advocate` surfaced **167 living cast `<18`**, **6/16 `story_dl_` heroines aged 15–17**, and `show_greyed_on_req_fail: true` teasing impossible romances on elders. | **Unanimous P0:** (a) **Hard 18+ floor** on all romance, `Song Tu`, `story_dl_`, and `courtship_arcs` (age up the 6 `story_dl_` heroines & `du_nguyet_giam` to **18–20**). (b) **Two-tier verb visibility:** **HIDE** `dao_lu`/`propose_dual_cultivation`/`charm` completely on permanent structural blocks; show greyed button *only* for attainable gates (`band_min: close`, `realm_parity`), plus a 1-line **social-status badge** (`Đạo lữ của X` / `Thủ tiết` / `Thanh tu` / `Độc hành`) on character sheets. |

---

### 3. Mid-Level (Meso) Systemic & Content Distortions

1. **50-Sect `marriage_policy` Taxonomy (Currently 0/50 Defined, 49/50 Empty `doctrine`):**
   - **`celibate_strict` (5 sects, 94 living NPCs):** `le_hoa` (Lê Hoa Am — 0M/19F nunnery; junior romance = `phá giới / xuất am`), plus elder/abbot ranks of the 4 Daoist Abbeys: `cung_tinh` (Củng Tinh Quán), `van_khoi` (Vân Khởi Quán), `nhan_van` (Nhàn Vân Quán), `coc_vu` (Cốc Vũ Quán) (lay juniors leave office to wed).
   - **`sect_restricted` / `ice_heart_taboo` (2 sects):** `bang_tam` (Băng Tâm Các — 57M/60F co-ed; senior keepers `vowed`, junior arcs solemn/sanctioned) and `tam_kiem` (Tầm Kiếm Đường — 18M/0F austere sword brotherhood).
   - **`hereditary_clan` (2 confirmed + 5 clan-leaning houses):** `thai_chi` (Thải Chi Cốc — **11/20 surname Nghiêm**!) and `chan_kim` (Chân Kim Các — **4 Tưởng + 3 Ôn = 7/17**; prose explicitly cites Tưởng intermarriage). Manor/trade houses (`ham_nguyet`, `muc_van`, `thien_bao`, `nam_pho`, `chuc_ha`) stay `open` with elevated marriage/`kin` weighting.
   - **`dual_cultivation` (`ma` exception, 1 sect):** `hong_dau` (Hồng Đậu Trang — `ma` alignment, led by ageless `nghe_hong_dau`).
   - **`open` (remaining 40 sects):** Orthodox/neutral/demonic sects targeting 35–45% coupled or widowed among Trúc Cơ+ / age-40+ elders.

2. **Year-0 Elder Social Backfill & 100-Year Simulation Continuity:**
   - **Year-0 Composition (Zero Filler):** Pair ~75–95 existing couples (150–190 NPCs, prioritizing the 183 single `kin`-parents + **10–15 cross-sect `liên hôn`** binding Great Sects to vassal Minor Sects); mark ~120–160 `widowed` (~30–40 linked via `late_dao_lu` to the 94 recent historical dead `died ≥ 900`, bridging History ↔ Cast, remainder via compact `late_spouse` prose + `vowed_widow` flag); mark ~160–190 `vowed` / `solitary`.
   - **Simulation Decay Prevention (`Families.at_start()` & `world_ticker_demographics.gd`):** Currently random worldgen (~3,167 fill NPCs) and seasonal births (`birth_share: 0.30`) spawn **single-parent `kin` only and 0 `dao_lu`**, guaranteeing that by Year 1300 the continent decays right back to 0% married. Add lightweight procedural `dao_lu` pairing of *existing* single random/NPC cultivators (tie + 1-line chronicle, no stub spawning) and two-parent linkage on births.

3. **Political & Mechanical Blindness to Spouses & Families (`src/gameplay/`):**
   - **Inheritance (`src/gameplay/world/inheritance.gd:41-66`):** `heir_of()` passes unbound treasures strictly to `master_id`/disciple → `sect_successor` → Lost. **`dao_lu` spouses and `kin` children inherit nothing.**
   - **Sect Succession (`inheritance.gd:123-141`):** `settle_sect_leader()` picks strictly by raw power (`_stronger_than`), ignoring bloodline priority in `hereditary_clan` sects (`thai_chi`, `chan_kim`) and spousal/factional ties.
   - **Attitude Ripple (`src/gameplay/interaction/interaction_service.gd:2779-2837`):** `_ripple_clan_attitude()` ripples across `kin` (missing 73.2% of cast) and **completely ignores `dao_lu` spouses** — insulting or attacking a sect head's Dao Companion provokes zero reaction from their spouse.
   - **Untyped `kin` Graph:** `kin` is a flat undirected boolean (`{"kind": "kin", "s": 0}`), unable to distinguish parent, child, sibling, grandparent, or in-law.

4. **Dialogue Voice Collapse, Register Collisions & "LLM Waifu" Repetition:**
   - **0 / 551 `person_lines`** cover `dao_lu`, `charm`, `propose_dual_cultivation`, `gift`, `spar`, or `brotherhood` (only `greet` and `news`). Even married NPCs (`dinh_van_tac`) never mention their spouse.
   - **Dead Refusal Pools:** `lines.dao_lu.refuse["pious:cold"]` (*"{self} đã lập thệ thanh tu đoạn tuyệt tình duyên..."*) and `:cold`/`:hostile` refusal buckets are **100% unreachable** because `dao_lu` requires `band_min: close` and `propose_dual_cultivation` requires `band_min: friendly`.
   - **Pre-Bond Senior Register Collision:** Proposing `dao_lu` fires *before* the `dao_lu` tie exists, causing `address_table.senior` (`lão thân`/`lão phu`/`bản tọa` + `tiểu hữu`) to merge into blushing teen-romance generic lines.
   - **Post-Bond Vocative Bug (`address_table.dao_lu`):** `{"you": "đạo lữ", "self": "ta"}` makes spouses address each other literally as *"Spouse"* (`"đạo lữ"`) instead of authentic xianxia forms (`phu quân / nương tử`, `{given} huynh / {given} muội`, `hiền thê / lang quân`, `sư huynh / sư muội`).
   - **Formulaic `wants` & Robotic Tail:** 25–38 featured characters repeat the identical `"— and to meet/find/walk beside one person..."` YA-romantasy cadence; 12 have raw ALL-CAPS `LEFT`/`RIGHT` image-gen prompt leakage in `appearance`; late `person_lines` collapse into an identical 3-sentence merchant template.

---

### 4. Low-Level (Micro) Concrete Named Offenders Table

#### 4.1 Elderly & Monastic Offenders (`aged_old=true`, Single, 100% Romanceable & Dual-Cultivatable Today)

| Key | Name | Sex / Age / Realm | Sect & Rank | Verbatim `appearance` / Defect |
|---|---|---|---|---|
| `thoi_khinh_hong` | Thôi Khinh Hồng | F / 1,120y / Hóa Thần | `tung_dao` (`retired_head`) | *"A small, straight old woman with white hair cut at the jaw..."* — replies *"Tay lão thân đã đưa về phía tiểu hữu rồi..."* |
| `thai_le_tuyet` | Thái Lê Tuyết | F / 440y / Kết Đan | `le_hoa` (`tong_chu` **Abbess**) | *"A small, straight old woman with a shaved head under a white hood..."* — all-female nunnery abbess accepts `Cầu đạo lữ` & `Song tu`! |
| `mai_le_tuyen` | Mai Lễ Tuyền | F / 350y / Kết Đan | `le_tuyen` (`tong_chu`, midwife) | *"A round, laughing old woman with plum blossom pinned in white hair..."* — 100% romanceable |
| `cu_thuy_bach` | Cù Thúy Bách | F / 590y / Nguyên Anh | `thuy_vi` (`thai_thuong`) | *"Tall and bony, with hands cracked like bark and grey hair cut at the jaw..."* — 100% romanceable |
| `lu_tan_ha` | Lư Tàn Hà | F / 478y / Kết Đan | `thinh_vu` (`thai_thuong`) | *"A tiny, brown old woman who sits on the lake shore in every rain..."* — 100% romanceable |
| `tiet_han_mai` | Tiết Hàn Mai | F / 440y / Kết Đan | `bang_tam` (`truong_lao`) | *"Thin and stooped now, her hands always cold..."* — Ice Heart senior elder accepts romance |
| `su_ngung_mac` | Sử Ngưng Mặc | F / 425y / Kết Đan | `thien_xu` (`truong_lao`) | *"Bent and frail, sharp-eyed..."* — 100% romanceable |
| `quy_thu_luy` | Quý Thủ Lũy | F / 400y / Kết Đan | `thien_xu` (`truong_lao`) | *"Grey-skinned and frail from the miasma, with a cough..."* — 100% romanceable |
| `phi_thoa_y` | Phí Thoa Y | F / 295y / Kết Đan | `xuyen_lam` (`truong_lao`, "Road Mother") | *"A small, bent woman under a cape so old its straw has gone silver..."* — 100% romanceable |
| `cam_thu_nguyen` | Cam Thu Nguyên | F / 80y / Trúc Cơ | Loose | *"Back bent by forty crossings. A rope of white hair..."* — prose implies family/widowhood, no flag |
| `mac_quy_khu` | Mạc Quy Khư | M / 1,440y / Hóa Thần | Loose hermit | *"A small brown old man in a fisherman's coat... looks no more than seventy..."* — 100% romanceable |
| `tong_toa_van` | Tống Tọa Vân | M / 780y / Nguyên Anh | `van_khoi` (`tong_chu` **Abbot**) | *"A thin, very old man in patched grey hemp..."* — Daoist abbot accepts `Cầu đạo lữ` & `Song tu` |
| `tham_bac_than` | Thẩm Bắc Thần | M / 720y / Nguyên Anh | `cung_tinh` (`tong_chu` **Abbot**) | *"A small, bald, very old Daoist with a face like a dried river bed..."* — gets *"Draw the curtain softly..."* `Song tu` line |
| `ha_vi_lang` (+19 more) | Hạ Vị Lang (plus `dam_tung_lai` 680y, `to_duong_chi` 535y, `ky_ngan_chuc` 240y, `lo_thu_ha` 200y) | M / 95y / Trúc Cơ | Various | *"A bent old man..."* — **missing from `CANON_OLD_CAST`** (`aged_old = false` despite explicit elderly prose!) |

#### 4.2 Under-18 Romance & Courtship Offenders (P0 Age-Floor Violations)

| Source / Arc | Character Key(s) | Year-0 Age(s) | Defect |
|---|---|---|---|
| `events_stories.json` (`story_dl_`) | `do_thanh_tieu` (**15**), `bach_ngung_lo` (**16**), `tham_chieu_anh` (**16**), `ninh_da_dang` (**16**), `trieu_xich_ha` (**17**), `vuong_kim_tri` (**17**) | 15–17 | **6 / 16 bespoke Dao Companion heroines** are minors at Year 0 in a game with `propose_dual_cultivation` (*"Draw the curtain softly..."*) |
| `cast_life_events.json` (`court_12`) | `du_nguyet_giam` (F, **16y**, Luyện Khí) ↔ `tong_mac_tinh` (M, **42y**, Trúc Cơ) | 16 ↔ 42 | 26-year gap targeting a 16-year-old minor; also `court_01`, `court_02`, `court_05` (16↔17), `court_06` (16), `court_09` (`diep_suong_ngai` **15**) |

#### 4.3 Code, Graph, Dialogue & Prose Offenders

| Category | Exact Target / IDs | Verbatim Defect / Impact |
|---|---|---|
| **Silent `master` Tie Drop (Code Bug)** | `src/gameplay/world/world_builder.gd:574-578` | `_step_ties()` drops all **35 `ties[kind="master"]`**, wiping **18 unmirrored master-disciple ties**: `tham_chieu_anh→tu_nhat_minh`, `khuong_truc_kiem→nguy_thiet_luat`, `do_thanh_tieu→bo_hanh_lam`, `trieu_xich_ha→canh_truong_thien`, `han_truy_phong→thuong_thu_ha`, `chuong_vu_cam→nhiep_vo_thanh`, `sam_man_dang→lo_da_huong`, `lac_dong_minh→ke_chu_sa`, `du_nguyet_giam→muc_tiem_uyen`, `diep_suong_ngai→nghiem_linh_chi`, `phan_kinh_dao→thuong_bach_pham`, `cu_van_do→kha_thuy_cung`, `van_thanh_le→thai_le_tuyet`, `tong_hong_tu→nghe_hong_dau`, `luc_truy_van→khau_muc_van`, `chu_xich_thiet→dong_hong_lo`, `vu_thanh_tuyen→mai_le_tuyen`, plus conflicting master on `du_chuc_nhi` (`chu_xich_thiet` vs `phan_co_dang`). |
| **Unlinked Canon Parents & Widows** | `on_the_hoanh` + `tuong_ngoc_can` (child `on_song_ngoc`); `nghe_hong_dau` + `o_thiem_tu` (child `nghe_xuan_chi`); `on_thuc_ha` (F 128y); `kieu_vong_hai` (F 65y); `mong_thuy_huong`; `mat_thu_ninh` (F 100y) | First two pairs share a living `kin` child with **no `dao_lu` tie**; `on_thuc_ha` (*"married into the Tưởng of Chân Kim"*) has no `dao_lu`; `kieu_vong_hai` (*"still wears her husband's oilskin"*) & `mong_thuy_huong` (*"dead husband's undyed sash"*) have no `widowed`/`vowed_widow` flag and remain courtable. |
| **Image-Gen Prompt Leakage (`LEFT`/`RIGHT`)** | 12 living cast: `tham_chieu_anh`, `do_thanh_tieu`, `trieu_xich_ha`, `han_truy_phong`, `chuong_vu_cam`, `lac_dong_minh`, `du_nguyet_giam`, `vuong_kim_tri`, `phan_kinh_dao`, `cu_van_do`, `ninh_da_dang`, `dinh_pha_son` | Raw ALL-CAPS portrait prompt directions visible in Codex `appearance`: e.g., `tham_chieu_anh`: *"...lower rim of her **LEFT** iris..."*; `do_thanh_tieu`: *"...beside her **RIGHT** lip corner..."*; `han_truy_phong`: *"...on his **LEFT** lower lip..."*. |
| **Copy-Paste `"— and to meet..."` `wants`** | 25 exact / 38 loose (e.g., `tham_chieu_anh`, `chuong_vu_cam`, `sam_man_dang`, `vuong_kim_tri`, `diep_suong_ngai`, `van_thanh_le`) | `van_thanh_le` (`Lê Hoa Am` nun!): *"to meet one sword-peer whose warmth can thaw frost without shattering it"* — Western YA romantasy tone breaking glacier-nunnery authenticity. |
| **Dialogue Register & Vocative Defects** | `npc_dialogue_lines.json` (`address_table.dao_lu`, `lines.dao_lu`, `lines.propose_dual_cultivation`, `person_lines`, `bond_lines`) | (1) `address_table.dao_lu` uses literal `you: "đạo lữ"`. (2) `bl_03_tan_tuyet_cam_dao_lu` & `bl_04_bach_ngung_lo_dao_lu` have Băng Tâm disciples breezily gossiping with zero Ice-Heart tension. (3) `dinh_van_tac` (1 of 19 married men) uses robotic 3-sentence rope-vendor template with zero mention of wife `lieu_tay_sa`. |

---

### 5. Prioritized Polish Action Plan (Wave 1)

#### P0 — Immediate Immersion, Safety & Authenticity Blockers
1. **Romance & `Song Tu` Eligibility Gate + UI Visibility (`src/gameplay/interaction/interaction_rules.gd`, `ties.gd`, `interaction_service.gd`, `assets/data/npc_interactions.json`):**
   - Implement unified `is_romance_eligible(player, npc)` check blocking: `visual_age_band == "elderly"` (unifying `CANON_OLD_CAST`, `aged_old`, and the 20 missed elderly-prose NPCs), `age < 18`, `marital_status in [married, vowed, vowed_widow, solitary]`, `kin`, active `su_do`, and `sect.marriage_policy == "celibate_strict"` (for vow-holders; junior arcs gated by explicit `phá giới` event).
   - Enforce **`bối phận` realm parity** (`|player_realm - npc_realm| <= 1`, or Kết Đan+ renown parity, or authored `story_dl_` override) on youthful-visage (`youth`/`prime`) high-realm targets. Default `thai_thuong`, `retired_head`, and `tong_chu` to non-romanceable unless explicitly flagged `romance_open: true`.
   - Split UI visibility: **HIDE** `dao_lu`, `propose_dual_cultivation`, and `charm` completely on permanent structural blocks (change `show_greyed_on_req_fail` logic to distinguish *structural block → hide* vs *attainable gate like `close`/realm parity → greyed tooltip*). Display a 1-line **social-status badge** (`Đạo lữ của X` / `Thủ tiết` / `Thanh tu` / `Độc hành`) on character sheets.
   - Gate `propose_dual_cultivation` (`Song Tu`) behind **`dao_lu` required** across orthodox/neutral sects; allow non-spouse `Song Tu` **only** at `close` + scandal/reputation cost in `dual_cultivation` (`ma`) sects (`hong_dau`) or mutual `dual_cultivator` trait, obeying all hard blocks above.
2. **Raise Under-18 Floor in Data (`assets/data/world_history.json`, `events_stories.json`, `cast_life_events.json`):**
   - Bump `born` years so all 6 under-18 `story_dl_` heroines (`do_thanh_tieu`, `bach_ngung_lo`, `tham_chieu_anh`, `ninh_da_dang`, `trieu_xich_ha`, `vuong_kim_tri`) and under-18 `courtship_arcs` actors (`du_nguyet_giam` in `court_12`, `khuong_truc_kiem`, `ly_khe_thu`, `diep_suong_ngai`) are **18–20+** at Year 1200 (and rematch or adjust `court_12` age gap).
3. **Fix Silent `master` Tie Drop (`src/gameplay/world/world_builder.gd:574-578`):**
   - Import `ties[kind="master"]` into `master_id` / `su_do` ties (and resolve `du_chuc_nhi`'s conflicting master in `world_history.json`) so the 18 flagship master-disciple bonds stop vanishing at worldgen.

#### P1 — Social Fabric Backfill, Mechanical Wiring & Dialogue Polish
4. **Add Cast & Sect Social Schema (`assets/data/world_history.json`):**
   - On `people[]`: add `marital_status` (`single | married | vowed_widow | widowed_open | vowed | solitary`), `visual_age_band` (`youth | prime | mature | elderly` — fixing the 20 unflagged elderly NPCs and retiring hardcoded `CANON_OLD_CAST` drift), `romance_open` (optional bool for iconic youthful high-realm elders), and `late_spouse` (dead `people[]` key or compact named string).
   - On `sects[]`: add `marriage_policy` (`celibate_strict | sect_restricted | hereditary_clan | dual_cultivation | open`) across all 50 sects per Section 3.1.
5. **Zero-Bloat Year-0 Marriage & Widow Backfill (`assets/data/world_history.json`):**
   - Link the 2 unlinked canon parent pairs (`on_the_hoanh ↔ tuong_ngoc_can`, `nghe_hong_dau ↔ o_thiem_tu`) and `on_thuc_ha`; tag prose widows (`kieu_vong_hai`, `mong_thuy_huong`, `mat_thu_ninh`, `cam_thu_nguyen`) as `vowed_widow`.
   - Pair **~75–95 couples from existing living cast** (prioritizing the 183 single `kin`-parents + **10–15 cross-sect `liên hôn`** binding Great Sects to vassals); assign **~120–160 `widowed`** (~30–40 linked via `late_dao_lu` to the 94 recent historical dead `died ≥ 900`, remainder via `late_spouse` string); assign **~160–190 `vowed`/`solitary`**. **Cap: 0 filler NPC stubs** (≤12 bespoke consorts max only where a Great Sect head's story requires one).
6. **Wire Spouses & Kin into World Systems (`src/gameplay/world/inheritance.gd`, `interaction_service.gd`, `families.gd`, `world_ticker_demographics.gd`):**
   - Update `heir_of()` (`inheritance.gd:41-66`) so `dao_lu` and `kin` inherit before `sect_successor`/Lost; add bloodline/`kin` priority in `settle_sect_leader()` (`inheritance.gd:123-141`) for `hereditary_clan` sects (`thai_chi`, `chan_kim`).
   - Update `_ripple_clan_attitude()` (`interaction_service.gd:2779-2837`) to ripple strong attitude shifts to `dao_lu` spouses.
   - Add lightweight procedural `dao_lu` pairing of *existing* single NPCs in `Families.at_start()` & `world_ticker_demographics.gd` (tie + 1-line chronicle, no stub spawning) + two-parent birth linking so Year 1300 doesn't decay back to 0% married.
7. **Dialogue, Vocative & Text Hygiene (`assets/data/npc_dialogue_lines.json`, `world_history.json`):**
   - Fix `address_table.dao_lu` (replace literal `"đạo lữ"` with gender/personality/sect-aware vocatives: `phu quân / nương tử`, `{given} huynh / {given} muội`, `hiền thê / lang quân`, `sư huynh / sư muội`).
   - Fix `dao_lu` pre-bond register collision (`lão thân` + blushing line) and rewire unreachable `:cold` / `pious:cold` refusal lines to fire on `charm` / vow-boundary refusals.
   - Strip all **12 ALL-CAPS `LEFT`/`RIGHT`** image-gen prompt leaks in `appearance`, rewrite the **25–38 copy-paste `"— and to meet..."` `wants`** (starting with `van_thanh_le`!), and revise `bl_03_tan_tuyet_cam_dao_lu` / `bl_04_bach_ngung_lo_dao_lu` to reflect Băng Tâm restraint.

#### P2 — Voice Depth & Kinship Richness
8. **Custom Romance & Spouse Voice (`npc_dialogue_lines.json`):** Add custom `dao_lu` / `propose_dual_cultivation` lines for at least the **16 `story_dl_` heroines**, plus spouse-aware `greet`/`news` lines for married featured elders (e.g., `dinh_van_tac` referencing `lieu_tay_sa`) and rewrite robotic 3-sentence merchant greetings.
9. **Typed `kin` Relations & `clan_id` (`world_history.json`, `src/`):** Add optional `relation` subtype (`parent_of | sibling | grandparent | in_law`) to `kin` ties, link the 94 prose-family orphans to real `kin` ties, and implement `clan_id` per `design/gdd/npc-relationships.md` Rule 2.

#### P3 — Polish & Flavored Edge Cases
10. **Monastic Forbidden-Love (`phá giới`) Event Framing (`cast_life_events.json`):** Give `court_03` (`van_thanh_le` of `Lê Hoa Am`) explicit vow-breaking/departure drama (`hoàn tục / xuất am`) so it reinforces rather than contradicts `Lê Hoa Am`'s `celibate_strict` identity.
11. **Expand `charm` Elder Rebuke Flavor:** If `charm` remains visible on any non-vowed mature/senior NPC, trigger dignified in-character reprimands rather than generic blush/cold templates.

---

### 6. Open User Design Rulings (Wave 1)

Before implementation begins, **4 crisp taste/policy calls** need the user's sign-off:

1. **Youthful-Looking (`Trú Nhan`) High-Realm Elders (`ve_tinh_han` 340y, `hua_thanh_dao` 365y, `nghe_hong_dau` 400y):** Confirm Council consensus — keep explicitly authored youthful immortals romanceable **with ±1 realm parity** (so a Luyện Khí junior can't gift-spam a Nguyên Anh elder), while defaulting non-featured high-rank elders (`thai_thuong`, `retired_head`, `tong_chu`) to non-romanceable? *(Alternative: allow even non-featured youthful elders once at peer realm, or restrict high-realm elder romance solely to `story_dl_` arcs.)*
2. **Age Floor & Aging Up the 6 Minor `story_dl_` Heroines:** Confirm bumping `do_thanh_tieu` (15), `bach_ngung_lo` (16), `tham_chieu_anh` (16), `ninh_da_dang` (16), `trieu_xich_ha` (17), `vuong_kim_tri` (17), and `du_nguyet_giam` (16 in `court_12`) to **18–20** at Year 1200 + enforcing a hard `age >= 18` gate on all romance and `propose_dual_cultivation`?
3. **Great Sect Heads (`0/7` Currently Married) — Zero vs. ≤12 Bespoke Consorts:** Confirm zero-filler backfill (pairing existing cast + linking dead historical spouses via `late_dao_lu`), and confirm whether **0 new NPCs** or **up to 4–8 bespoke living consorts** for Great Sect heads is preferred.
4. **Non-Spouse `Song Tu` (`propose_dual_cultivation`) Exception:** Confirm hard-requiring `dao_lu` across orthodox/neutral sects, with non-spouse `Song Tu` allowed **only** in `dual_cultivation` (`ma`) sects (`hong_dau`) or mutual `dual_cultivator` trait at `close` + scandal/reputation cost? *(Alternative: strictly `dao_lu`-only everywhere with zero exceptions.)*

---

## WAVE 2 — Sects, Politics, Social Strata & The Land (Geography, Regions, Provinces, Places, Routes & Great Projects)

> **Standing User Constraints Respected Throughout Wave 2:**  
> - **`memory/fixed-world.md` (2026-11-13/14):** **No mortal kingdoms and no unowned wild regions** (`Travel & Map` rule 24 — the 7 Great Sects are the top and only sovereign powers; all 20 regions are owned). Non-sect society MUST live *underneath and between* sect sovereignty (cultivation clans `Thế Gia`, immortal markets `Phường Thị`, black markets `Hắc Thị`, guest elders `Khách Khanh`).  
> - **`memory/realistic-geography.md` (2026-11-13):** **No cartoon theme-park zones** (no elemental poles or "safe center / wild frontier"). Regional soul must grow organically from how sects, lineages, and folk adapt to realistic physical terrain.

### 1. Hard Forensic Metrics (`@data-sleuth`)

Audited against `world_continent.json`, `world_history.json`, `sects_members.json`, `sects_teaching.json`, `great_projects.json`, `province_buildings.json`, `economy.json`, `items_cong_phap.json`, `world_place_lore.json`, `world_provinces.json`, `l10n/vi/*`, and `src/gameplay/`.

#### 1.1 Sects, Origins & Political Ecology
- **Active inventory:** **50 active sects** (7 Great, 43 Minor), **11 fallen sects**, **16 historical wars**, **0 independent minor sects** (all 43 are vassals: `lac_ha` 8, `thien_xu` 7, `tung_dao` 7, `bang_tam` 6, `phuong_minh` 6, `thinh_vu` 5, `thuy_vi` 4).
- **Clone-Stamped Member Pyramids & `Thiên Xu` Hegemony:**
  - **`thien_xu` (Great):** **155** cast (`64 LK / 56 TC / 20 KD / 15 NA / 0 HT`, treasury `140,000`) — holds **15 / 40 (37.5%)** of the continent's Nguyên Anh!
  - **Other 6 Great Sects are near-clones:** `tung_dao` 118 (`56/45/12/4/1`), `lac_ha` 118 (`57/45/13/3/0`), `thinh_vu` 117 (`56/45/13/3/0`), `bang_tam` 117 (`56/45/13/3/0`), `thuy_vi` 117 (`56/45/13/3/0`), `phuong_minh` 115 (`55/44/13/3/0`).
  - **43 Minor Sects:** All 43 sit in `16–21` cast (median `18`); **23 / 43 (53.5%)** share an identical `(10 LK, 6 TC, 1–2 KD, 0 NA)` mold.
- **Alignment Skew & Year-0 Diplomacy Vacuum:** **28 `chinh` (56%)** | **18 `trung` (36%)** | **ONLY 4 `ma` (8%)** (`thinh_vu`, `hong_dau`, `da_quang`, `thu_phan`). Year 0 starts with only **6 grudges** (all between Great Sects; 0 minor-sect grudges), **0 starting pacts/alliances**, and **0 active wars/feuds**.
- **Institutional Uniformity:**
  - **49 / 50 (98%)** have empty `doctrine` (only `thien_xu: "compact_keeper"` is set). **Only `thien_xu` (1/50)** has unique systemic perks (`capacity_mult: 1.5`, `accepted_variants`, `province_buildings.sect_extra`).
  - **`sects_members.json`:** All 50 sects share the **exact same 4 generic ranks** (`ngoai_mon`, `noi_mon`, `truong_lao`, `tong_chu` — 0 per-sect overrides) and identical **`default_dials: {tax:2, expansion:2, openness:2, war_readiness:2, recruitment:2}`**. Six cast ranks authored in `world_history.json` (`tap_dich`, `chap_su`, `chan_truyen`, `thai_thuong`, `khach_khanh`, `retired_head`) are absent from `sects_members.json`.
  - **`sects_teaching.json`:** Formations are rich (**47 unique sets**), **but `cong_phap` only covers 5 / 50 sects** (`bang_tam`, `phat_y`, `lac_ha`, `thien_xu`, `thai_chi` — 45 unmapped, including **4 Great Sects**: `tung_dao`, `thinh_vu`, `thuy_vi`, `phuong_minh`), even though **`items_cong_phap.json` already contains 269 templates** ready to wire!
- **Character-Creation Origin Bugs (`world_continent.json["origins"]`):**
  - **`origins.tong_mon`:** **3 of 7 Great Sects point to stale, pre-move regions** (`Băng Tâm` R08→R07 `#214`, `Phượng Minh` R16→R20 `#449`, `Thính Vũ` R18→R19 `#874`), and **20 / 43 minor sects are missing** (unselectable at creation).
  - **`origins.gia_toc` (7 playable clans):** 4 populated (`Tạ` #79: 8 res/6 Tạ; `Lục` #92: 10/7; `Ôn` #82: 20/10; `Tiêu` #66: 12/7), while **3 / 7 are literal ghost towns with 0 residents**: `Vương` (`#86 Đạo Hương Trấn`: **0 res / 0 Vương anywhere**), `Thẩm` (`#57 Bạch Sa Trấn`: **0 res / 0 Thẩm anywhere**), `Lâm` (`#60 Lộc Minh Trấn`: **0 res / 0 Lâm at town**).
  - `origins.tan_tu` (10 markets): 0/10 stale coordinates.

#### 1.2 The Land, Routes, Great Projects & Localization
- **Map Scale:** **20 regions** | **705 provinces** | **1,494 places** | **650 routes** | **0 duplicate place/province names**.
- **`l10n/vi/` Parity (Verified Healthy):** `world_place_lore.json` **1,494/1,494 (100%)**, `world_provinces.json` **705/705 (100%)**, `world_history.json` **3,158/3,158 (100%)**.
- **Broken Route Topology (`deg = 0`):** **859 / 1,494 (57.5%)** places have 0 routes — including **2 playable Minor Sect Seats** (`#9 Hồng Lô Cốc` in R02, `#230 Thu Phần Các` in R19), **4 Towns** (`#491`, `#993`, `#1006`, `#1085`), **10 Villages**, and **3 Mines** (`#264`, `#737`, `#1077`), mostly `coast=True, port=False` clusters in R02 (`Tuyết Hỏa Giác`) and R20 (`Đan Huyệt Châu`).
- **Content Deserts:**
  - **Place-level:** **1,275 / 1,494 (85.3%)** have 0 living cast (including **8 / 30 major cities**, **37 / 51 towns**, **317 / 347 villages**); **1,051 (70.3%)** have 0 history events; **1,004 (67.2%)** have **both empty**.
  - **Region-level spread:** Richest = **R14 Thiên Tuyền Nguyên** (165 NPCs, 33 scripted) & **R19 Kinh Trập Sơn** (166 NPCs, 19 scripted); Deserts = **R11 Trường Thiên Nguyên** (46 NPCs, **2 scripted**), **R02 Tuyết Hỏa Giác** (67 NPCs, **2 scripted**, 6 isolated settlements), **R09 Hàn Sương Châu** (58 NPCs, **3 scripted**), **R06 Dao Quang Lĩnh** (42 NPCs, 6 scripted), **R17 Triêu Dương Nguyên** (45 NPCs, 5 scripted).
- **Great Projects & Landmarks (`great_projects.json`, `famous_sites`, `tile_secrets`, `hidden_slots`):**
  - `great_projects.json`: **`place_overrides: {}` (0 / 1,494)**; all 10 kinds have inline `name_en`/`name_vi`/`perk` but **0 `desc` or bespoke lore**; **4 of 7 Great Sects (`Thúy Vi`, `Băng Tâm`, `Phượng Minh`, `Thính Vũ`) start with 0 Great Projects** (even `Băng Tâm`'s canon `Ngọc Hồ Đại Trận` is missing!). Code check (`great_projects_catalog.gd:195-298`, `great_projects_perks.gd:387`, `great_projects_sim.gd:847, 1992`): `place_overrides` currently only accepts eligible kind keys (`Array[String]`), so custom Wonder names/legends need a small schema+reader extension.
  - **`famous_sites` (14):** **0 / 14** have player-facing `lore`, **10 / 14** have **`region: 0`** (unassigned!), and **2 / 14** (`Thiết Mã Cảnh`, `Cố Lũy`) leak raw dev tags (`"...for the history (#27)."`).
  - **`tile_secrets` (80):** Artificial **exact 4 per region × 20 regions** (20 pocket veins, 20 rare herbs, 20 buried caches, 20 hidden springs) with **0 names or discovery prose**. **`hidden_slots` (28):** **0 / 28** have names or prose. **`features` (19):** **0 / 19** have lore.
- **Prose Fatigue & Geo Contradictions:** `world_provinces.json` repeats **`"No one lives here..."`** in **66+ provinces**; `world_place_lore.json` has **36 high-confidence geo-vs-prose contradictions** (inland/high-altitude non-coastal tiles claiming sea cliffs, high tide, reed harbours, or coastal shells) and heavy cliché clustering (`stone` 34.7%, `centuries` 24.3%, `generations` 15.5%).

---

### 2. High-Level (Macro) Critique & Council Debate Resolutions

#### Core Diagnosis
The continent feels unpolished because it evolved across **four unsynced expansion passes** (`29 → 50` sects, `212 → 1,494` places, 2026-11-25 Great Sect seat moves, `705` provinces) without reconciling downstream schemas, origin links, route topology, or institutional depth:
1. **"50 Skins on 1 Sect":** Sects wear 15 evocative Hán-Việt institutional forms (`Am`, `Quán`, `Lâu`, `Cung`, `Các`, `Trang`, `Trai`, `Viện`, `Đường`, `Môn`, `Phái`, `Cốc`), yet mechanically collapse into one uniform template (`doctrine: ""`, identical 4 generic ranks calling nuns and assassin-tower masters `"Tông Chủ"`, identical `dials: 2/2/2/2/2`, 45/50 missing `công pháp`, clone-stamped rosters).
2. **Polite Geopolitics & Missing Non-Sect Middle Layer:** With mortal kingdoms explicitly ruled out (`fixed-world.md`), the continent's dramatic lifeblood must come from **`Chính–Ma` ideological tension, vassal intrigue, `Tu Tiên Gia Tộc` (Cultivation Clans), and `Phường Thị` (Immortal Markets)**. Instead, Year 0 has only 4/50 `ma` sects (8%), 0 starting alliances/wars, 3 literal ghost-town origin clans, and no market/black-market institutions.
3. **"Museum Brochure Tourism" Meets Ubisoft Checklists:** `world_place_lore.json` actually has charming baseline prose (and 100% VI translation), making it doubly jarring when major cities are empty (8/30), two playable sect capitals lack roads, `famous_sites` leak `#27` dev notes, World Wonders are unnamed generic stages, and `tile_secrets` form a robotic 4-per-region spreadsheet grid.

#### Key Council Debate Resolutions (Where Lenses Clashed & Converged)

| Debate Clash | Positions Raised | Unanimous Council Resolution |
|---|---|---|
| **1. `Thiên Xu` Hegemony (15 NA), `Ma Đạo` Drought (4/50) & Polite Year-0 Politics** | `@player-advocate` warned against flattening `Thiên Xu` into identical parity, while `@xianxia-critic` & `@world-architect` flagged that 15 NA vs 3–4 each (5× gap) with 0 counter-alliances and only 8% `ma` makes the continent feel toothless — without breaking `fixed-world.md`'s 7 Great Sects + 43 vassals layout. | **Asymmetric Hegemon + Live Powder Keg:** Gently tune `Thiên Xu` from **15 → ~10–12 NA** (still clearly #1 Compact-Keeper at ~2.5× rivals, redistributing 3–4 NA to other Great Sects / loose hermits) AND break the 6 Great Sect clones (`115–118`) into distinct pyramid shapes (`Lạc Hà` wide merchant base, `Băng Tâm`/`Phượng Minh` narrow elite core, `Thính Vũ` Darwinian elder skew, `Tùng Đào` aging traditionalist). Reclassify **3–5 morally grey minor sects to `ma`** (lifting `ma` from 8% → **14–18%**), flag **5–6 border vassals as low-loyalty/contested** (feeding `sect_politics.gd` rebellions), and seed **8–12 Year-0 pacts, secret feuds & spirit-vein border disputes** (incl. a tacit anti-hegemony counterweight). |
| **2. Non-Sect Society & the 3 Ghost Origin Clans (Under `no mortal kingdoms`)** | `@world-architect` & `@xianxia-critic` noted that without mortal kingdoms, `Tu Tiên Gia Tộc` and `Phường Thị` must carry non-sect life; `@player-advocate` guarded against CK3 tax-court bloat. | **Lean 3-Pillar Non-Sect Layer (Zero Mortal-Kingdom Creep):** (a) Elevate the **7 playable `gia_toc` clans** (`Tạ, Vương, Thẩm, Lục, Ôn, Lâm, Tiêu`) into lightweight **`clan_id` sub-factions** (immediately populating the **3 ghost towns `Vương` #86, `Thẩm` #57, `Lâm` #60** with 6–8 living kinsmen each, canon rivalries like `Tạ ↔ Vương`, and Great Sect tribute ties); (b) reuse `economy.json` auctions for periodic named **`Đấu Giá Hội` (Grand Auctions)** rotating across the 10 `phường thị` + **2–3 `Hắc Thị` (Black Markets)** under `Thính Vũ`/borderlands; (c) wire **`Khách Khanh` (Guest Elder)** contracts into `sects_members.json` so high-realm `tán tu` gain political agency without surrendering independence. |
| **3. Scaling Identity Across 50 Sects & `origins.tong_mon`** | `@xianxia-critic` demanded suffix-authentic Hán-Việt leader titles & 6-tier ranks; `@world-architect` & `@player-advocate` wanted zero 50-branch maintenance bloat while ending the "50 skins on 1 sect" feel. | **10 Reusable Sect Archetypes + Suffix Titles + All 50 Unlockable:** Define **8–10 reusable sect archetypes** (`orthodox_hegemon`, `monastic_convent`, `daoist_abbey`, `ice_austere`, `sword_brotherhood`, `alchemy_herb`, `forge_craft`, `merchant_house`, `hereditary_clan`, `demonic_shadow`) driving default `dials`, `doctrine`, `marriage_policy`, pyramid profile, and **15 suffix-derived leader titles** (`Am Chủ`, `Quán Chủ`, `Lâu Chủ`, `Cung Chủ`, `Các Chủ`, `Trang Chủ`, `Cốc Chủ`, `Trai Chủ`, `Viện Chủ`, `Đường Chủ`, `Môn Chủ`, `Chưởng Môn`) — plus bespoke overrides for the **7 Great Sects + ~8 standout minors** and mapping **all 50 sects** into `sects_teaching.json["cong_phap"]` from the 269 existing templates. Fix the 3 stale Great Sect origin regions and **unlock all 50 sects** in `origins.tong_mon` (grouped by Great Sect + vassals, displaying alignment/policy badges rather than silently hiding 20 minors). |
| **4. Polishing 1,494 Places & 705 Provinces Without Bloating Scope** | All three critics independently rejected rewriting all 1,494 entries (existing `world_place_lore.json` prose is good and 100% VI-translated). | **3-Tier Land Depth Model:** **Tier 1 (~120 Hubs: 50 seats, 30 cities, 10 markets, 14 `famous_sites`, 8–12 Wonders)** → populate 8 empty cities, reconnect 2 isolated sect seats, name & legend all Wonders, write `famous_sites` lore & fix `region: 0`; **Tier 2 (~200–300 Towns, Mines, `28 hidden_slots`, Trunk Routes)** → reconnect 4 towns & 3 mines, name `28 hidden_slots` + top 20–30 trunk highways/sea lanes; **Tier 3 (~1,100+ Villages/Wild Sites/Provinces/`80 tile_secrets`)** → keep good baseline prose, fix **36 geo-vs-prose contradictions**, scrub **`"No one lives here..."` ×66**, and break the `4/region` spreadsheet symmetry on `tile_secrets` into terrain-driven clusters with concise evocative names. |

---

### 3. Mid-Level (Meso) Systemic & Content Distortions

1. **Broken 29→50 Migration & Seat-Move Seams:**
   - **Stale `origins.tong_mon`:** 3 Great Sects (`Băng Tâm`, `Phượng Minh`, `Thính Vũ`) spawn players in their pre-2026-11-25 regions, and 20 newer minor sects were never added to character creation.
   - **Disconnected Settlement Islands:** 2 playable minor sect capitals (`#9 Hồng Lô Cốc`, `#230 Thu Phần Các`), 4 towns, 10 villages, and 3 mines have `deg = 0` routes (concentrated in R02 `Tuyết Hỏa Giác` and R20 `Đan Huyệt Châu`).
   - **Unwired `sects_teaching.json["cong_phap"]`:** 45/50 sects (including 4 Great Sects!) have 0 assigned `công pháp` despite 269 templates already sitting in `items_cong_phap.json`.
   - **Rank Ladder Mismatch:** 6 real xianxia ranks present in `world_history.json` (`tap_dich`, `chap_su`, `chan_truyen`, `thai_thuong`, `khach_khanh`, `retired_head`) do not exist in `sects_members.json`.

2. **Empty Map Anchors & Regional Content Deserts:**
   - **3 Ghost Origin Clans (`Vương`, `Thẩm`, `Lâm`)** leave players who pick Clan Origin spawning in empty towns with zero family members.
   - **8 Empty Major Cities** (`#41`, `#43`, `#44`, `#65`, `#68`, `#74`, `#84`, `#89`) have 0 living authored NPCs.
   - **5 Content-Desert Regions (`R11`, `R02`, `R09`, `R06`, `R17`):** Only 2–6 scripted events and 42–67 NPCs each (vs. 165–166 NPCs & 19–33 scripted events in R14/R19).

3. **Nameless Wonders, Dev-Tagged Landmarks & Spreadsheet Secrets:**
   - **4 of 7 Great Sects (`Thúy Vi`, `Băng Tâm`, `Phượng Minh`, `Thính Vũ`)** have 0 Year-0 Great Projects, while `great_projects_catalog.gd` cannot yet display bespoke landmark names/legends (ignoring canon wonders like `Băng Tâm`'s `Ngọc Hồ Đại Trận`).
   - **10 / 14 `famous_sites`** have `region: 0`, **0 / 14** have player-facing `lore`, and **2 / 14** expose dev tags (`#27`).
   - **80 `tile_secrets`** follow a mechanical 4-per-region grid (`20/20/20/20`) with zero titles or discovery flavor, undermining both `realistic-geography.md` and xianxia *cơ duyên* wonder.

---

### 4. Low-Level (Micro) Concrete Named Offenders Table

| Category | Exact ID / File Path | Verbatim Offender / Defect |
|---|---|---|
| **Stale Great Sect Origin Regions (P0)** | `world_continent.json` → `origins.tong_mon` | `Băng Tâm Các` points to `region 8 (Cô Yên Mạc)` (real seat `#214` is **R07 Ngọc Hồ Sơn**); `Phượng Minh Cung` points to `region 16 (Thê Ngô Lĩnh)` (real seat `#449` is **R20 Đan Huyệt Châu**); `Thính Vũ Lâu` points to `region 18 (Tiêu Vũ Lâm)` (real seat `#874` is **R19 Kinh Trập Sơn**). Plus **20 minor sects missing** (`tam_kiem`, `chan_kim`, `chuc_ha`, `coc_vu`, `nhan_van`, `ho_lam`, etc.). |
| **3 Ghost Playable Origin Clans (P0)** | `world_continent.json` → `origins.gia_toc` + `world_history.json` | `Vương gia` (`#86 Đạo Hương Trấn`: **0 residents, 0 Vương anywhere** — despite `Tạ gia` naming them *"old rival"*!), `Thẩm gia` (`#57 Bạch Sa Trấn`: **0 res, 0 Thẩm anywhere**), `Lâm gia` (`#60 Lộc Minh Trấn`: **0 res, 0 Lâm at town**). |
| **Isolated Sect Capitals & Towns (`deg=0`) (P0)** | `world_continent.json` → `routes` | **2 Minor Sect Seats:** `#9 Hồng Lô Cốc` (R02), `#230 Thu Phần Các` (R19). **4 Towns:** `#491 Chung Phàm Trấn`, `#993 Nam Tân Trấn`, `#1006 Thiên Nhai Trấn`, `#1085 Tận Giác Trấn`. **3 Mines:** `#264`, `#737`, `#1077`. **10 Villages** (clustered in R02 & R20). |
| **8 Empty Major Cities (P1)** | `world_continent.json` + `world_history.json` | `#41 Lai Nghi Thành`, `#43 Không Mông Thành`, `#44 Ngũ Thải Thành`, `#65 Thanh Bách Thành`, `#68 Mộc Lan Thành`, `#74 Thảo Đường Thành`, `#84 Thanh Khê Thành`, `#89 Xuân Thảo Thành` — **0 living authored NPCs**. |
| **Dev-Note Leakage & `region: 0` on `famous_sites` (P0/P1)** | `world_continent.json` → `famous_sites` | `Thiết Mã Cảnh` (`famous_sites[0]`) & `Cố Lũy` leak `note: "...whose war it holds is for the history (#27)."` — **0/14** have `lore`; **10/14** have `region: 0`. |
| **36 Geo-vs-Prose Contradictions (P1)** | `world_place_lore.json` + `l10n/vi/world_place_lore.json` | `#674 Quải Vân Phong` (`coast=False, elev=4.52km`, R15): *"towers above the sea cliffs..."*; `#308 Ôn Tân Trì` (`coast=False, river=False`, R11): *"sitting lower than high tide..."*; `#309 Hàn Thú Thang` (inland, R11): *"behind the reed harbour..."*; `#326 Thạch Hôi Khoáng` (high mountain, R15): *"right beside the windy sea... coastal shells..."*; `#623 Hải Lam Khoáng` (`elev=1.42km`): *"coastal mountain cutting..."*; `#253 Chúc Dung Khẩu` (`coast=False`, R20): *"On the eastern shore..."*. |
| **Sect Uniformity & Missing `công pháp` (P1)** | `sects_members.json`, `sects_teaching.json`, `world_history.json` | `le_hoa` (Lê Hoa Am nunnery), `van_khoi` (Vân Khởi Quán abbey), `thinh_vu` (Thính Vũ Lâu demonic tower), `thien_bao` (Thiên Bảo Trai merchant house) all share `doctrine: ""`, `default_dials: 2/2/2/2/2`, and leader title `"sect head (tông chủ)"`. **45/50** sects (incl. Great Sects `tung_dao`, `thinh_vu`, `thuy_vi`, `phuong_minh`) missing from `sects_teaching.json["cong_phap"]`. |
| **Nameless Wonders & Missing Great-Sect Projects (P1)** | `great_projects.json`, `great_projects_catalog.gd:195-298`, `great_projects_perks.gd:387` | `place_overrides: {}`; `#5` (Thiên Xu Stage-4 Warding Wall), `#21` (Nam Phố Stage-3 Scripture Pavilion), `#33`, `#39` lack custom landmark names/lore; **4 Great Sects (`Thúy Vi`, `Băng Tâm`, `Phượng Minh`, `Thính Vũ`) start with 0 projects** (canon `Ngọc Hồ Đại Trận` at `#214` missing!). |
| **Province & Secret Template Fatigue (P2)** | `world_provinces.json`, `world_history.json` | `"No one lives here..."` opens **66+ provinces**; `tile_secrets` repeats exact 4-kind set (`S1-1..S20-4`) across all 20 regions with 0 names or prose. |

---

### 5. Prioritized Polish Action Plan (Wave 2)

#### P0 — Immediate Broken-Experience & World-Integrity Repairs
1. **Fix Character-Creation Origins (`assets/data/world_continent.json`):** Correct the **3 stale Great Sect regions** in `origins.tong_mon` (`Băng Tâm` R08→R07, `Phượng Minh` R16→R20, `Thính Vũ` R18→R19) and **unlock the 20 missing minor sects** (grouped by Great Sect + vassals with alignment/policy badges).
2. **Populate the 3 Ghost Origin Clans (`assets/data/world_history.json`):** Author 6–8 living kinsmen (with `clan_id`, `kin`, and `dao_lu` per Wave 1) at `Vương gia` (`#86 Đạo Hương Trấn`), `Thẩm gia` (`#57 Bạch Sa Trấn`), and `Lâm gia` (`#60 Lộc Minh Trấn`), wiring canon rivalries (`Tạ ↔ Vương`) so Clan Origin never starts in an empty town.
3. **Reconnect Isolated Playable Settlements (`assets/data/world_continent.json` → `routes`):** Add road/sea-lane edges connecting **`#9 Hồng Lô Cốc`**, **`#230 Thu Phần Các`**, the **4 isolated towns (`#491`, `#993`, `#1006`, `#1085`)**, **3 mines (`#264`, `#737`, `#1077`)**, and the **10 coastal villages** in R02/R20.
4. **Scrub Shipped Dev Notes & Fix `famous_sites` Regions (`world_continent.json`):** Remove `"...for the history (#27)."` from `Thiết Mã Cảnh` and `Cố Lũy`, assign valid `region` IDs to the **10/14 sites stuck at `region: 0`**, and add concise EN/VI player-facing `lore` to all 14 `famous_sites`.

#### P1 — Institutional Identity, Geopolitical Teeth & Landmark Wonders
5. **10 Sect Archetypes, Suffix Rank Titles & 6-Tier Ladder (`sects_members.json`, `world_history.json`, `src/`):**
   - Implement **8–10 reusable sect archetypes** driving differentiated `default_dials`, `doctrine`, `marriage_policy` (Wave 1), and **15 suffix-derived Hán-Việt leader titles** (`Am Chủ`, `Quán Chủ`, `Lâu Chủ`, `Cung Chủ`, `Các Chủ`, `Trang Chủ`, `Cốc Chủ`, `Trai Chủ`, `Viện Chủ`, `Đường Chủ`, `Môn Chủ`, `Chưởng Môn`) + bespoke overrides for the 7 Great Sects & ~8 flagship minors.
   - Add the 6 missing cast ranks (`tạp dịch`, `chấp sự`, `chân truyền`, `thái thượng trưởng lão`, `khách khanh`, `retired_head`) into `sects_members.json` so players can climb the authentic ladder or take **`Khách Khanh` (Guest Elder)** contracts as a loose cultivator.
6. **Wire All 50 Sects into `sects_teaching.json["cong_phap"]`:** Map existing templates from `items_cong_phap.json` (269 already exist!) across all **45 unmapped sects**, prioritizing the **4 missing Great Sects** (`tung_dao`, `thinh_vu`, `thuy_vi`, `phuong_minh`).
7. **Seed Iconic Named Great Projects for All 7 Great Sects (`great_projects.json`, `great_projects_catalog.gd`, `great_projects_perks.gd`, `great_projects_sim.gd`):**
   - Extend `starting_projects[]` / `place_landmark_overrides` with optional `custom_name_en/vi` & `lore_en/vi` (and populate `place_overrides`).
   - Name & add 2-line legends to the 8 existing starting Wonders AND add iconic Year-0 Wonders for the 4 neglected Great Sects (e.g., `Băng Tâm`'s canon **`Ngọc Hồ Đại Trận`** at `#214`, `Phượng Minh`'s flame spire at `#449`, `Thúy Vi`'s herb terrace, `Thính Vũ`'s rain-bell/blood array at `#874`).
8. **Geopolitical Teeth & Pyramid Differentiation (`world_history.json`):**
   - Gently rebalance `Thiên Xu` (`15 → ~10–12 NA`) and differentiate the 6 Great Sect clones (`115–118`) into distinct institutional shapes (`Lạc Hà` mercantile wide, `Băng Tâm`/`Phượng Minh` narrow elite, `Thính Vũ` Darwinian elder skew, `Tùng Đào` aging traditionalist).
   - Reclassify **3–5 grey minor sects to `ma`** (8% → 14–18%), flag **5–6 chafing border vassals as low-loyalty/contested**, and seed **8–12 Year-0 pacts, grudges, and spirit-vein border disputes** (incl. an anti-hegemony counterweight).
9. **Fix All 36 Geo-vs-Prose Contradictions (EN + VI) & Populate 8 Empty Cities:** Rewrite the 36 inland/high-altitude coastal prose mismatches in both `world_place_lore.json` and `l10n/vi/world_place_lore.json`, and anchor 1–2 memorable resident NPCs into each of the 8 empty cities (`#41`, `#43`, `#44`, `#65`, `#68`, `#74`, `#84`, `#89`).

#### P2 — Discovery Wonder, Non-Sect Hubs & Province Polish
10. **Non-Sect `Clan` Sub-Factions & `Phường Thị` / `Hắc Thị` Polish (`world_history.json`, `economy.json`, `src/`):** Wire `clan_id` + `patron_sect` + clan rivalries onto the 7 `gia_toc` clans; schedule periodic named **`Đấu Giá Hội` (Grand Auctions)** rotating across the 10 markets; tag **2–3 border/demonic hubs as `Hắc Thị` (Black Markets)**.
11. **Break `tile_secrets` 4/Region Symmetry & Name `28 hidden_slots` + `19 features`:** Redistribute the 80 `tile_secrets` organically by terrain density (more in wild peaks/gorges/swamps, fewer in tamed plains) and add concise Hán-Việt titles + 1–2 sentence discovery/rumor hooks for all 28 `hidden_slots`, 80 `tile_secrets`, and 19 `features`.
12. **Kill Province Template Fatigue (`world_provinces.json` + `l10n/vi/`):** Rewrite the **66+ `"No one lives here..."`** province openings into varied terrain-grounded observations and reinforce the 5 content-desert regions (`R11`, `R02`, `R09`, `R06`, `R17`) with rumor hooks & landmark lore.

#### P3 — Cartographic Polish
13. **Named Trunk Routes & Sea Lanes (`world_continent.json`):** Name the top **20–30 trunk highways, mountain passes, and coastal sea lanes** so travel logs and regional gossip reference real arteries rather than anonymous map edges.

---

### 6. Open User Design Rulings (Wave 2)

1. **`Thiên Xu` Hegemony & `Ma Đạo` Count:** Confirm gently tuning `Thiên Xu` from **15 → ~10–12 Nguyên Anh** (keeping it clear #1 while adding a Year-0 counter-coalition & differentiating the other 6 Great Sects' pyramids) AND shifting **3–5 morally grey minor sects to `ma`** (lifting demonic sects from 4/50 = 8% to ~7–9/50 = 14–18%)? *(Alternative: keep `Thiên Xu` at 15 NA and 4 `ma` sects as-is, and build tension purely via pacts/contested vassals.)*
2. **Unlocking All 50 Sects in `origins.tong_mon`:** Confirm unlocking all 50 sects at character creation (fixing the 3 stale Great Sect regions + adding the 20 missing minor sects, with an in-lore gender note on all-female `Lê Hoa Am`)? *(Alternative: deliberately restrict starting sects to the 7 Great Sects + 23 curated Minors and explain the boundary in UI.)*
3. **Lightweight `Gia Tộc` Sub-Factions & `Hắc Thị` Black Markets:** Confirm upgrading the 7 origin clans (`Tạ, Vương, Thẩm, Lục, Ôn, Lâm, Tiêu`) into lightweight `clan_id` sub-factions under their Great Sect lords (honoring `no mortal kingdoms`), populating the 3 ghost towns (`Vương`, `Thẩm`, `Lâm`), and designating 2–3 border/demonic hubs as `Hắc Thị` black markets?
4. **Adding Year-0 Great Projects to the 4 Neglected Great Sects:** Confirm giving `Băng Tâm` (`Ngọc Hồ Đại Trận`), `Phượng Minh`, `Thúy Vi`, and `Thính Vũ` 1 iconic named starting Wonder each so every Great Sect starts with a signature landmark on the map?

---

## WAVE 3 — Material Culture & World History (Items, Relics, Manuals, Herbs, Beasts, Dao, Annals Timeline, Fallen Sects, Mythos & Glossary)

> **Standing User Constraints Respected Throughout Wave 3:**  
> - **`memory/herb-element-rework.md` (2026-11-21):** Keeps the 5 basic herbs + multi-element herbs + Formula B value-from-age design (plus named main herbs for the 4 breakthrough pills); Wave 3 herb polish is strictly **regional folklore & tactile harvesting prose**, zero formula changes.  
> - **`memory/thien-kiep-deferred-content.md` (2026-11-06):** Boss fight mechanics & reward tuning for Heavenly Tribulation (`Thiên Kiếp`) are deferred until builds/quests settle; Wave 3 tribulation polish is strictly **continent-history mythos callbacks**.  
> - **`memory/builds-are-the-game.md`:** Mechanical clarity stays first-class; poetic Daoist flavor (`Đạo Ngôn`) sits alongside—never replaces—clean build tags.

### 1. Hard Forensic Metrics (`@data-sleuth`)

Audited against `world_history.json` (1,011 events, 11 fallen sects, 34 legendary items, 6 territory eras), `items_named.json` (743), `items_sets.json` (173), `items_cong_phap.json` (269–273), `items_treasures.json` (14), `items_herbs.json` (28), `items_materials.json` (25), `items_recipes.json` (34), `creatures_linh_thu.json` (8 families), `creatures_linh_trung.json` (8 species), `dao.json` (301 Dao Ways), `crafting_diagrams.json` (50), `tribulation_bosses.json` (15), `glossary.json` (82), `l10n/vi/*`, and `src/gameplay/world/world_builder.gd`.

#### 1.1 Chronology, Fallen Sects, Fourth-Wall Leaks & Glossary
- **Annals Chronology (`1,011` events, `1,994` people):** Remarkably clean baseline — **0** before-birth actors, **0** realm-lifespan violations, **0** master-younger or master-died-before-birth bugs, **1,011/1,011** unique EN+VI prose, **0/1,011** Earth fourth-wall leaks. **4 real chronological bugs + 5 near-peer master gaps:**
  1. `N-thinh_vu-07` (Year **1046**): credits `ta_thiet_tru` as active — he **died in 1042** (4 years earlier).
  2. `V132` (Year **340**): references `Phượng Minh Cung` — **140 years before its founding in Year 480!**
  3. `N-nhan_tran-01` (Year **803** vs founded **806**) & `N-tuan_tung-01` (Year **1164** vs founded **1191**).
  4. **5 Near-Peer Master-Disciple Gaps (`<12y`):** `tuong_ngoc_can` (b.1100) → `quan_thap_thu` (b.1105 = **5y gap!**); `lo_kim_tuyen` (1110) → `khuc_phu_thach` (1118 = 8y); `ky_tung_an` (70) → `thoi_khinh_hong` (80 = 10y); `thuong_thien_dao` (1160) → `bo_tay_sa` (1171 = 11y); `nhiep_van_dao` (1166) → `giap_tan_hoi` (1177 = 11y).
- **11 `fallen_sects` — Disconnected Despite Existing Ruin Places:**
  - **11 / 11 (100%)** have **`ruin: null`** (`world_builder.gd:305` sets `hq_place_id == ""` for all 11!) — **EVEN THOUGH 10 / 11 ALREADY HAVE EXACT MATCHING RUIN PLACES (`#213–#226`) IN `world_continent.json`!** Only `ho_thien` (buried by volcano in R07, ruins `#1366`/`#1394`) lacks a `#21x` ruin.
  - **0 / 11** have a surviving manual in `items_cong_phap.json`; only **2 / 11** (`Hàn Giang Môn`, `Lạc Anh Phái`) appear in `items_named.json`; **3 / 11** (`Hồ Thiên Phái`, `Kim Cốc Viên`, `Khải Lôi Môn`) have **0 living cast mentions**; **`Kim Cốc Viên`** has **0 dead members** at all!
- **Real-World Earth Literary Fourth-Wall Leaks (Author Etymology Exposed in Player Data):**
  - `world_history.json["legendary_items"].story`: **6 / 34** (`du_long_thao`, `tung_phong_cam`, `tu_dien`, `co_hac`, `tu_yen_lo`, `ngu_nguyet_mai`)
  - `world_continent.json["famous_sites"].note`: **11 / 14**
  - `world_history.json["fallen_sects"].gloss`: **1 / 11** (`co_pham`)
  - `world_continent.json["origins"]["gia_toc"].note`: **1 / 7** (`ta`)
  - `world_history.json["people"].gloss`: **46 / 1,994**
- **Glossary Wiki Lockout:** `glossary.json` has **82** rich multilingual terms (`en/vi/zh_cn/zh_tw/han_tu`, 26 `forbidden_aliases`), **but only 13 / 82 (15.9%) have `wiki_enabled: true`** — **69 core xianxia terms are hidden from the in-game wiki!**

#### 1.2 Material Culture Provenance Matrix & Relic Pipeline Forensics

| File | Count | Has Lore/Story | Continent Sect / Region Refs | `l10n/vi/` Parity | Forensic Status |
|---|---:|---:|---|---:|---|
| `items_sets.json` | 173 | **173 (100%)** | 9 sects / 0 regions | 100% | **Gold standard** — bespoke human micro-stories |
| `world_history.legendary_items` | 34 | **34 (100%)** | 24 `made_by` / 6 `place` | 100% | **COMPLETELY UNWIRED from `WorldBuilder`! 11/34 unplayable!** |
| `tribulation_bosses.json` | 15 | **15 (100%)** | 0 sects / 0 regions | 100% | Vivid *Thiên Kiếp* dread, 0 continent-history hooks |
| `items_named.json` | 743 | **0 (0.0%)** | 2 / 0 | 100% | **Pure ARPG stat sheets** — BUT **445/743 (59.9%) belong to `items_sets`!** |
| `items_cong_phap.json` | 269 | **0 (0.0%)** | 0 / 0 | 100% | Pure stat/ability lists, 0 lineage/cultivation flavor |
| `dao.json` (Dao Ways) | 301 | 301 (`summary`) | 0 / 0 | 100% | PoE ascendancy patch-note tooltips, 0 Daoist philosophy |
| `creatures_linh_thu.json` | 8 fam | **0 (0.0%)** | 0 / 0 | 100% | Mechanics/tags only |
| `creatures_linh_trung.json` | 8 spp | **0 (0.0%)** | 0 / 0 | 100% | Diet/hooks only, 0 insect-raising lore |
| `crafting_diagrams.json` | 50 | 0 (`idea` only) | 0 / 0 | 100% | Terse tactical 1-liners, 0 school lineage |
| `items_herbs` / `materials` / `treasures` / `recipes` | 28 / 25 / 14 / 34 | 100% (short `desc`) | 0 / 0 | 100% | Excel-formula blurbs; herbs have climate tags, 0 regional folklore |

- **SMOKING GUN — Severed Relic Pipeline (`src/gameplay/world/world_builder.gd:1455-1495`):**
  - **0 / 34** `legendary_items` match `items_named.json` by key; only 23 match by VI name substring; **11 / 34 (32.4%) have NO playable artifact in `items_named.json` at all** (including `tuyen_co_nghi`, canonically held by living Abbot `tham_bac_than`!).
  - `_step_named_items()` (`world_builder.gd:1455-1495`) **NEVER reads `world_history.legendary_items`** (and ignores `items_named.holder`): 581/743 spawn via `world_history.cast_builds`, while unspawned unique relics scatter randomly onto non-cast NPCs (`not p.has("cast_key")`, L1464) or random wild places (L1493), completely bypassing canonical `holder`/`place`/`slot` provenance!
  - `items_named.json["holder"]` (543/743) mixes **515 valid living `people[].key`s** with **28 raw English design briefs** (e.g., *"An elder of a sword sect at Core Formation or above; otherwise Lost in a sword-tomb..."*).

---

### 2. High-Level (Macro) Critique & Council Debate Resolutions

#### Core Diagnosis
Wave 3 reveals a jarring **"Two Different Games Bolted Together"** split:
1. **Unwired Hemispheres (Severed `Cơ Duyên` Loop):** The game already possesses a rich, literary 6-era xianxia history (`1,011` clean EN+VI annals, `11` fallen sects, `34` canonical relics, `173` human `items_sets` micro-stories, `15` terrifying `tribulation_bosses`). Yet the bridge into gameplay is literally cut: `world_builder.gd:1455` never reads `legendary_items`, 11/34 relics aren't playable items, 11/11 `fallen_sects` have `ruin: null` despite 10 existing `#213–#226` ruin places, and 0/11 fallen sects have a recoverable `công pháp` manual.
2. **Path of Exile Spreadsheets Inside a Xianxia Bag:** The second the player opens their inventory, manual library, beast pouch, or signature *Đạo Đồ* screen, the xianxia poetry collapses into cold ARPG stat blocks (`0/743` named-item lore, `0/269` manual lore, `0/16` spirit beast/insect lore, `301/301` PoE ascendancy jargon on `dao.json`, Excel-formula herb descriptions) with **zero references to the continent's 20 regions**.
3. **Fourth-Wall Real-World Earth Literary Leaks:** While naming relics and sites after Tang/Song poetry (`Tử Điện`, `Phù Tang Cảnh`, `Cô Hạc`, `Cố Lũy`) is sublime Hán-Việt artistry, out-of-world author citations (`Lý Bạch`, `Vương Bột`, `Tô Thức`, `Three Kingdoms / Red Cliff`, `"the line her name comes from"`) leaked straight into player-facing `story`/`note`/`gloss` fields across `6/34 legendary_items`, `11/14 famous_sites`, `1/11 fallen_sects`, `1/7 origins.gia_toc`, and `46/1,994 people.gloss`.

#### Key Council Debate Resolutions (Where Lenses Clashed & Converged)

| Debate Clash | Positions Raised | Unanimous Council Resolution |
|---|---|---|
| **1. `dao.json` (301 Ways) Flavor Scope vs. Authoring Cost** | `@player-advocate` & `@world-architect` wanted a 1-line poetic **`Đạo Ngôn` (Daoist aphorism)** on all 301 Ways (separate from mechanical `summary`); `@xianxia-critic` initially pitched ~30–40 flagship Ways to prevent bloat. | **Phased Complete Rollout:** Keep the crisp mechanical `summary` as a clean separate UI build-tag line (`builds-are-the-game.md`). Add a 1-line poetic **`Đạo Ngôn`** (+ optional notable continent walker): **P1 = top ~40 flagship/starter/Great-Sect Ways**, **P2 = complete all 301 Ways** (6 batches of ~50 per `bulk-authoring-gates.md`) so *A Thousand Daos*' signature screen has zero quality cliff. |
| **2. Fixing 743 `items_named` & 269 `items_cong_phap` Without Writing 1,000 Essays** | All seats sought high-impact provenance without bloat. `@player-advocate` proposed inheriting `items_sets.story`; `@data-sleuth` proved **445/743 (59.9%)** of `items_named` belong to `items_sets`! `@world-architect` proposed compact Provenance Stamps. | **2-Tier Provenance Waterfall:** **Tier A (Bespoke 1–2 line lore):** All **34 `legendary_items`** (creating the 11 missing playable relics + wiring `world_builder.gd:1455`), **11 `fallen_sects`** (linking existing `#213–#226` ruins + 1 lost manual each + `Kim Cốc Viên` dead/hook), **50 sect signature `công pháp`**, **16 spirit beasts/insects** (`Kỳ Trùng Phổ` & `Dị Thú Chí` diet/molting/`Huyết Khế` blood-contract lore!), and **28 herbs + 25 materials** (regional folklore, zero Formula B changes). **Tier B (Zero-Cost Inheritance):** Surface `items_sets.story` on all **445** set pieces + compact **`Provenance Stamp`** (`Origin · Era · Holder`, never 6-line essays!) on remaining gear/manuals; split `items_named.holder` into `holder_key` (515) vs `spawn_hint` (28). |
| **3. Handling Earth Literary Citations (`Lý Bạch`, `Vương Bột`, `Red Cliff`)** | `@xianxia-critic` flagged Earth citations breaking diegesis while praising the classical Hán-Việt names themselves. `@world-architect` & `@player-advocate` endorsed clean schema separation. | **Keep Every Name, Purify Diegesis:** **KEEP 100% of classical Hán-Việt names.** Move all Earth author/poem citations (`6/34 legendary_items`, `11/14 famous_sites`, `1/11 fallen_sects`, `1/7 origins.gia_toc`, `46/1,994 people.gloss`) into non-displayed `etymology_note` metadata and replace player-facing text with pure in-world Thiên Nguyên lore (matching the already-clean `0/1,011` `events`). Mirror all new Wave 3 prose into `l10n/vi/` & `zh_CN/`. |
| **4. Glossary Wiki Lockout & Tribulation Mythos** | `@player-advocate` & `@xianxia-critic` flagged **69/82** hidden glossary terms; all noted `tribulation_bosses` already has strong prose & 100% VI parity. | **Unlock Wiki + Light Mythos Callbacks:** Flip `wiki_enabled: true` across the remaining **69/82 `glossary.json` terms**. Respecting `thien-kiep-deferred-content.md` (no fight/reward rebalancing), weave subtle continent-history callbacks into 3–5 `tribulation_bosses` lore blocks (e.g., `Khải Lôi Môn`'s thunder-struck patriarch). |

---

### 3. Mid-Level (Meso) Systemic & Content Distortions

1. **Severed `legendary_items` → `WorldBuilder` Loop:** Fixing one loader (`world_builder.gd:1455-1495`) and authoring 11 missing playable relics immediately turns 34 dead JSON paragraphs into a real continent-wide treasure-hunt layer (canonical owners holding their treasures; lost relics waiting inside `Vạn Cốt Trủng`, `Phù Tang Cảnh`, `A-6`, `R-3`, `V-1`, `#214–#226`).
2. **10 Ready-Made Fallen-Sect Ruin Links Sitting at `null`:** `world_continent.json` already contains `#213 Không Sơn Viện`, `#215 Xích Thành Môn`, `#216 Hàn Giang Môn`, `#217 Thôn Hải Môn`, `#218 Phá Quân Môn`, `#219 Kim Cốc Thành`, `#220 Vân Môn Thành`, `#221 Lôi Trạch Thành`, `#222 Hồng Vũ Thành`, and `#226 Bích Không Cảng` — wiring them into `fallen_sects[].ruin` (plus volcanic ruin `#1366`/`#1394` for `ho_thien`) and pairing each with 1 lost `công pháp` manual + its existing relic completes the classic *Phàm Nhân Tu Tiên* ruin-delving loop (`Ruin ↔ Relic ↔ Manual ↔ History`).
3. **Spirit Creature & Ecology Soul Gap (Only 69 Entries Total!):** `creatures_linh_thu` (8 beast families), `creatures_linh_trung` (8 spirit insects), `items_herbs` (28), and `items_materials` (25) total only **69 entries** — a tiny authoring footprint that transforms alchemy, refining, and beast-taming from generic stat tables into authentic *Phàm Nhân Tu Tiên* material culture (`Kỳ Trùng Phổ` eccentric mineral/miasma diets, molting evolutions `thuế biến`, and `Huyết Khế` blood-contract loyalty danger; regional herb/ore folklore tied to the 20 regions & craft sects like `Thải Chi Cốc`, `Hồng Lô Cốc`, `Chân Kim Các`).
4. **Localization Discipline:** `@data-sleuth` verified **100% `l10n/vi/` parity** across all 12 existing Wave 3 files — every new lore/aphorism/provenance field added in Wave 3 MUST be authored with paired EN + `l10n/vi/` (+ `zh_CN/`) entries so VI parity stays at 100%.

---

### 4. Low-Level (Micro) Concrete Named Offenders Table

| Category | Exact ID / File Path | Verbatim Offender / Defect |
|---|---|---|
| **Unwired Relic Pipeline (Code Bug — P0)** | `src/gameplay/world/world_builder.gd:1455-1495` (`_step_named_items`) | Never reads `world_history.legendary_items` or `items_named.holder`; scatters unspawned unique artifacts onto random non-cast NPCs (L1464) and random wild places (L1493), bypassing canonical holders & ruins. |
| **11 Unplayable Canonical Relics (P0)** | `world_history.json["legendary_items"]` vs `items_named.json` | Missing from `items_named.json`: `tuyen_co_nghi` (held by living Abbot `tham_bac_than`!), `tram_sa_kich` (`Vạn Cốt Trủng`), `phu_tang_chi` (`Phù Tang Cảnh`), `huyet_mac_but` (`A-6`), `xuan_loi_co` (`R-3`), `tan_hong` (`V-1`), `vien_anh_cham` (`#226`), `doc_dieu_can` (`#216`), `phi_tuyet` (`#214`), `kinh_nha` (`#217`), `van_mon_khanh` (`#220`). |
| **11 Unlinked Fallen-Sect Ruins (P0/P1)** | `world_history.json["fallen_sects"]` + `world_builder.gd:305` | All 11 have `ruin: null` (`hq_place_id == ""`) despite 10 existing ruin IDs (`#213` `khong_son`, `#215` `xich_thanh`, `#216` `han_giang`, `#217` `thon_hai`, `#218` `pha_quan`, `#219` `kim_coc`, `#220` `cuu_thieu`, `#221` `khai_loi`, `#222` `lac_anh`, `#226` `co_pham`; `ho_thien` → `#1366`/`#1394`). `kim_coc` also has **0 dead members & 0 living mentions**. 0/11 have a manual in `items_cong_phap.json`. |
| **4 Chronology Bugs + 5 Master Gaps (P0/P1)** | `world_history.json` (`events`, `people`) | `V132` (Year **340**): *"Cửu Thiều Cung's drum fort Minh Cổ Bảo falls; Phượng..."* (`Phượng Minh Cung` founded **Year 480** — 140y later!). `N-thinh_vu-07` (Year **1046**): `ta_thiet_tru` active 4y after death (**1042**). `N-nhan_tran-01` (803 vs founded 806); `N-tuan_tung-01` (1164 vs founded 1191). Master gaps: `tuong_ngoc_can` (b.1100) → `quan_thap_thu` (b.1105 = **5y**!), `lo_kim_tuyen` → `khuc_phu_thach` (8y), `ky_tung_an` → `thoi_khinh_hong` (10y), `thuong_thien_dao` → `bo_tay_sa` (11y), `nhiep_van_dao` → `giap_tan_hoi` (11y). |
| **Earth Fourth-Wall Literary Leaks (P1)** | `world_history.json`, `world_continent.json` | **6/34 `legendary_items`:** `du_long_thao` (*"Lạc Thần Phú... the line her name comes from"*), `tung_phong_cam` (*"Lý Bạch's monk's zither"*), `tu_dien` (*"Vương Bột's twin swords"*), `co_hac` (*"Tô Thức, Hậu Xích Bích Phú"*), `tu_yen_lo`, `ngu_nguyet_mai`. **11/14 `famous_sites`:** `Cố Lũy` (*"Three Kingdoms... Red Cliff"*), `Địa Linh Phúc Địa` (*"Vương Bột, Đằng Vương Các Tự (the text Lạc Hà is named from)"*). **1/11 `fallen_sects`:** `co_pham` (*"Lý Bạch:..."*). **1/7 `origins.gia_toc`:** `ta`. **46/1,994 `people.gloss`**. |
| **Mixed `holder` Schema Pollution (P1)** | `items_named.json` (`holder`) | 515 valid `people[].key`s mixed with **28 raw English design briefs**, e.g. `blade-thousand-cut-sword`: *"An elder of a sword sect at Core Formation or above; otherwise Lost in a sword-tomb..."*. |
| **Zero-Lore Flagship Gear, Manuals & Creatures (P1)** | `items_named.json`, `items_cong_phap.json`, `creatures_linh_thu.json`, `creatures_linh_trung.json` | `s2c-d2-eclipse-bronze-shard` (central to `tham_chieu_anh`'s secret — 0 lore!), `blade-edge-hiding-robe`, `dia_kim` (`Canh Kim Địa Quyết`), `gate-sword-primer`, `crane_raptor` (`Hạc Ưng`), `thiet_khai` (`Thiết Khải Giáp Trùng`), `loi_cham`, `u_anh`. |
| **PoE Jargon Dao Ways & Excel-Formula Herbs (P1/P2)** | `dao.json`, `items_herbs.json` | `dao.json` `am` (`Ám Đạo`): *"First-strike assassination crits, blinding Chaos darkness, escalating deep-night power, and shade-step ambushes."* `items_herbs.json` `ngung_khi_thao`: *"Common Wood-natured grass maturing in 1 year; staple base herb for Qi Refining pills."* |
| **Locked In-Game Wiki (P1)** | `glossary.json` | **69 / 82 (84.1%)** terms have `wiki_enabled: false`. |

---

### 5. Prioritized Polish Action Plan (Wave 3)

#### P0 — Broken Relic/Ruin Pipelines & Chronology Bugs
1. **Unify `legendary_items` (34) → `items_named.json` & Fix `WorldBuilder` (`world_history.json`, `items_named.json`, `src/gameplay/world/world_builder.gd:1455-1495`):**
   - Author the **11 missing playable relics** (`tuyen_co_nghi`, `tram_sa_kich`, `phu_tang_chi`, `huyet_mac_but`, `xuan_loi_co`, `tan_hong`, `vien_anh_cham`, `doc_dieu_can`, `phi_tuyet`, `kinh_nha`, `van_mon_khanh`) with explicit `legendary_key` links on all 34.
   - Update `_step_named_items()` (`world_builder.gd:1455`) to spawn `held` relics on their canonical `holder` and `lost` relics at their canonical `place`/`slot` (`Vạn Cốt Trủng`, `Phù Tang Cảnh`, `A-6`, `R-3`, `V-1`, `#214–#226`) instead of random non-cast NPCs/wild tiles.
2. **Wire All 11 `fallen_sects.ruin` IDs (`world_history.json`):** Populate `ruin` on all 11 fallen sects (`#213`, `#215`–`#222`, `#226` for 10/11 + `#1366`/`#1394` for volcanic-buried `ho_thien`) so `world_builder.gd:305` links every dead sect to its ruin on the map.
3. **Fix the 4 Chronology Bugs + 5 Master-Gap Anomalies (`world_history.json`):** Fix `V132` (Year 340 `Phượng Minh Cung` anachronism), `N-thinh_vu-07` (post-mortem `ta_thiet_tru`), `N-nhan_tran-01`, `N-tuan_tung-01`, and adjust birth years/masters on the 5 `<12y` master-disciple gaps (`tuong_ngoc_can` → `quan_thap_thu`, etc.).

#### P1 — Provenance Inheritance, Diegetic Purification, Creatures & Core Lore (All Mirrored to `l10n/vi/` & `zh_CN/`)
4. **Zero-Cost Set-Story Inheritance + Compact Provenance Stamp (`items_named.json`, tooltip UI):**
   - Surface `items_sets.json["story"]` directly onto set-piece tooltips — instantly granting **445 / 743 (59.9%)** of `items_named` bespoke human provenance for free!
   - Render a compact **Provenance Stamp** (`Origin · Era · Holder`) + 1–2 sentence legend on relics and flagship quest items (e.g., `s2c-d2-eclipse-bronze-shard`); split `items_named.holder` into `holder_key` (515) vs `spawn_hint` (28 prose briefs).
5. **Purify Earth Literary Fourth-Wall Leaks (`world_history.json`, `world_continent.json`):** Keep **100% of classical Hán-Việt names**; move real-world citations (`Lý Bạch`, `Vương Bột`, `Tô Thức`, `Red Cliff`, `Lạc Thần Phú`) across the **6 `legendary_items`**, **11 `famous_sites`**, `co_pham`, `ta`, and **46 `people.gloss`** into non-displayed `etymology_note` metadata and write diegetic Thiên Nguyên lore.
6. **Complete Fallen-Sect & Sect Signature Manuals (`items_cong_phap.json`, `sects_teaching.json`):** Author crisp 1–2 line lineage/cultivation lore on **11 fallen-sect lost manuals** (1 per fallen sect, linked to their ruins + add dead founders & a delver hook for `Kim Cốc Viên`) and the **50 sect signature `công pháp`** (unifying Wave 2 Action #6).
7. **Author *Phàm Nhân Tu Tiên* Creature & Ecology Lore (69 entries total):**
   - Write 2–3 sentence **`Kỳ Trùng Phổ`** & **`Dị Thú Chí`** lore for all **8 `creatures_linh_trung`** and **8 `creatures_linh_thu`** families (eccentric mineral/miasma diets, molting evolutions `thuế biến`, `Huyết Khế` blood-contract loyalty risk, regional habitats).
   - Rewrite the **28 `items_herbs`** (preserving Formula B per `herb-element-rework.md`) and **25 `items_materials`** from Excel-formula blurbs into regional harvesting/forging folklore anchored to the 20 continent regions & craft sects.
8. **Unlock the Full In-Game Wiki (`glossary.json`):** Enable `wiki_enabled: true` across the remaining **69 / 82** glossary terms (populating concise `wiki_summary` / `wiki_body` where blank).
9. **Phase 1 `Đạo Ngôn` on Top ~40 Flagship Dao Ways (`dao.json` + UI):** Add a 1-line poetic Daoist aphorism (`dao_quote` / `Đạo Ngôn`) + optional notable continent walker to the ~40 core/starter/Great-Sect Dao Ways while keeping mechanical `summary` as a clean separate build-tag line.

#### P2 — Completing the Signature Screens & Deep History Ties
10. **Phase 2 Complete All 301 `dao.json` `Đạo Ngôn`:** Finish the remaining ~260 1-line poetic Daoist maxims in 5–6 batches of ~50 (`bulk-authoring-gates.md`) so *A Thousand Daos*' centerpiece tree has zero quality cliff.
11. **Continent-History Callbacks on `tribulation_bosses.json` (Lore Only):** Weave Thiên Nguyên historical echoes into 3–5 tribulation lore entries (e.g., `Khải Lôi Môn`'s fallen patriarch; `Tâm Ma Đạo Ảnh` echoing past rivals) without altering deferred boss fight mechanics/rewards (`thien-kiep-deferred-content.md`).

#### P3 — Crafting & Named-Item Long Tail
12. **School-Lineage Tags on `crafting_diagrams.json` (50) & Remaining Non-Set `items_named`:** Add concise 1-line sect/forge origin stamps (`Origin: Hồng Lô Cốc`, `Chân Kim Các`, `Tùng Đào`) to the 50 formation diagrams and remaining ~260 non-set, non-legendary `items_named` items.

---

### 6. Open User Design Rulings (Wave 3)

1. **Earth Literary Citations (`Lý Bạch`, `Vương Bột`, `Tô Thức`, `Three Kingdoms / Red Cliff`):** Confirm **keeping all classical Hán-Việt names** while moving real-world Earth citations out of player-facing `story`/`note`/`gloss` into an internal `etymology_note` field (optionally toggleable as a "Literary Footnotes" Codex tab if the user likes sharing the poetry allusions, or strictly hidden for full immersion)?
2. **`dao.json` Dual-Line Presentation (`Đạo Ngôn` + Mechanical Summary):** Confirm adding a 1-line poetic Daoist aphorism (`Đạo Ngôn`) above the existing mechanical `summary` across the 301 Ways (P1 top ~40 → P2 all 301) — keeping crisp build readability (`builds-are-the-game.md`) while restoring xianxia mystique?
3. **Canonical Relic Spawning (`world_builder.gd:1455`):** Confirm locking all **34 `legendary_items`** (including the 11 newly authored playable relics) to their authored `holder` / `place` / `hidden_slot` at Year 0 so rumors in the Annals and Codex always lead to real discoverable treasures on the map?

---

## WAVE 4 — Future Events, Living World, Quests & Dialogue Reactivity (Years 1200 → 1600+)

### 1. Hard Forensic Metrics (`@data-sleuth`)

Audited against `world_scripted_events.json` (242), `cast_life_events.json` (154 scenarios, 16 timed arrivals, 12 courtship arcs, 246 featured cast), `events_stories.json` (330 stories / 1,076 events), `events_hooks.json` (867 templates), `events_templates.json` (224 random events), `quest_templates.json` (225 quests), `npc_dialogue_lines.json` (551 `person_lines`, 310 `world_flag_lines`, 240 `regional_rumours`, 200 `bond_lines`), `l10n/*`, and `src/gameplay/world/scripted_world_events.gd` / `cast_life_engine.gd`.

#### 1.1 Temporal Pacing Curve (Years 1200 → 1600+): The Hard Year-1350 Cliff

| Window | `world_scripted_events` (242) | `cast_life` Arrivals (16) | `cast_life` Scenarios (154) | `cast_life` Courtships (12) |
|---|---:|---:|---:|---:|
| **1200–1219 (Y0–19)** | 45 (19 + 26) | 3 (from 1214) | 51 | active |
| **1220–1249 (Y20–49)** | 60 (44 + 16) | 8 | **81** (76 in 1220–39!) | active |
| **1250–1299 (Y50–99)** | 56 (28 + 28) | 5 (last: **1295**) | 3 | last stage min: **1262** |
| **1300–1349 (Y100–149)** | **81** (last: **1349**) | **0** | 19 (max bound: **1360**) | **0** |
| **1350–1399 (Y150–199)** | **0** | **0** | **0** (after 1360) | **0** |
| **1400+ (Y200+)** | **0** | **0** | **0** | **0** |

- **Front-Loaded Cast Life, Silent Late Centuries:** **82.5% (127 / 154)** of cast-life scenarios crowd into **Years 1200–1239**. Past **Year 1350 (+150y)** — precisely when a player enters late Kết Đan / Nguyên Anh / Hóa Thần — **0 scripted events, 0 timed prodigies (last: 1295), 0 courtship arcs (last: 1262), and (past 1360) 0 cast-life scenarios** ever fire again!
- **10 Mortality Race Conditions (`scripted_world_events.gd:96-99`):** **10 late scripted events (Years 1300–1343)** require `requires_alive` actors whose base-realm lifespan expires *before* the event year (`nghe_hong_dau` 533/500, `thai_le_tuyet` 583/500, `bui_phieu_binh` 523–549/500, `dong_hong_lo` 559/500, `su_ngung_mac` 525/500, `pho_am_huong` 592/500, `quan_vu_thanh` 536/500, `van_han_dang` 204/200, `ta_thanh_loan` 249/200). Unless they randomly break through earlier, `ScriptedWorldEvents` silently skips the milestone (`OUTCOME_SKIPPED_DEAD`).

#### 1.2 Realm-Tier Distribution, Trigger Funnels, Reactivity & Cross-Wave Payoffs
- **`events_hooks.json` (867 templates) — 91.7% Low-Realm Skew:** **795 / 867 (91.7%)** are `unrestricted` (433) or `LK/TC` (362); only **25 KD (2.9%)**, **28 NA (3.2%)**, and **19 HT (2.2%)**. Life-milestone hooks are thin (`on_leave_sect`: 10, `on_join_sect`: 13, `on_rank_change`: 13, `on_known_death`: 13, `on_realm_enter`: 15) vs `on_arrive` (281). Opening stem fatigue: `"Sau trận giao đấu"` ×15, `"Khi đặt chân tới"` ×8, `"Vừa đặt chân tới"` ×6.
- **`events_stories.json` (330 stories / 1,076 events):** Healthy choice depth (2-choice: 149, 3-choice: 669, 4-choice: 258; 0 linear popups) and solid realm spread (`unrestricted` 173, `TC` 25, `KD` 81, `NA` 36, `HT` 15) — **BUT 329 / 330 (99.7%) trigger ONLY on `on_arrive` (239) or `on_talk` (90)** (`0` trigger on breakthrough, tribulation, sect war, or seasonal crisis!).
- **`events_templates.json` (224) & `quest_templates.json` (225):** Solid realm coverage, **BUT** **191 / 224 (85.3%)** random events repeat a predictable 3-button cadence (`Bold / Clever / Safe Walk-Away`), and **188 / 225 (83.6%)** quests use parameterized `{offerer}`/`{place}` titles (`_doc` stale-claims *"42 templates total"*).
- **World-Flag Reactivity & Macro Upheaval:**
  - `world_flag_lines` (310) & `regional_rumours` (240; 12/region) have **0 dead required flags**.
  - **474 / 1,506 (31.5%) produced world flags are "write-only"** (never consumed anywhere in dialogue, events, or quests!).
  - `world_scripted_events.json` already fires rich economic/diplomatic ripples (`market_shock` 128, `sect_relations` 97, `region_qi_shift` 70, `sect_diplomacy` 68, `vassal_loyalty` 67, `trade_partnership` 65, `place_scar` 21, `great_project_start` 14), **but macro upheaval is timid**: only **5 `sect_war_start`**, **3 `sect_war_end`**, **4 `royal_marriage`**, and **0 sect falls or new sect foundings**.
- **Cross-Wave Payoff Audit:** **11 / 11 `fallen_sects`** ARE referenced in future content (amplifying Wave 3's `ruin: null` gap!), **BUT 22 / 34 (64.7%) `legendary_items`**, **11 / 14 (78.6%) `famous_sites`**, and **4 active sects (`van_hac`, `trac_anh`, `yen_quang`, `vu_an`)** have **0** future story/event/quest hooks! And `rr_r02_01` points players to `#9 Hồng Lô Cốc` — one of Wave 2's disconnected `deg = 0` sect capitals!
- **Verified Healthy (False Alarms Checked & Cleared by `@data-sleuth` #56):**
  - **`l10n/en/npc_dialogue_lines.json` is 100% HEALTHY** (`551/551 person_lines`, `36/36 lines`, `310/310 world_flag_lines`, `200/200 bond_lines`, `240/240 regional_rumours` at top level; only `zh_CN/npc_dialogue_lines.json` at `256 KB` is partial). All 6 other Wave 4 files are **100% EN + VI translated**.
  - The 45 `events_hooks.json` templates without a `hook` key are **valid `kind: "pulse"` trait-pulse templates** (`NpcTraits` `opens: ["event:..."]`).
  - The 2 string `realm_min: "hoa_than"` templates (`ev_hook_pinnacle_hoa_than_110`, `ev_hook_pinnacle_ascend_revisit`) are safely coerced at runtime by `event_conditions.gd:126` (`_realm_idx`) → downgraded to P3 schema hygiene.
  - The 5 dead story-IDs inside `cast_life_events.json` `protected_romance_flags` (`story_her_tieu_lac_anh`, `story_her2_tieu_lac_anh`, `story_seed2_bach_ngung_lo`, `story_seed2_tham_chieu_anh`, `story_seed2_trieu_xich_ha`) still have sibling `ov_*` flags guarding them → downgraded to P2 cleanup.

---

### 2. High-Level (Macro) Critique & Council Debate Resolutions

#### Core Diagnosis
The underlying future-world machinery (`scripted_world_events.gd`, `cast_life_engine.gd`, 1,076 multi-choice story events, 100% EN+VI dialogue parity) is structurally strong — yet a 200-year cultivation lifespan still hits **three macro walls**:
1. **Inverted Cultivation Pacing (Crowded Act I, Ghost-Town Act III):** 82.5% of cast life fires in Years 0–39, timed prodigies stop at Year 95 (1295), and authored world history ends abruptly at Year 150 (1349). Right as a player reaches `Nguyên Anh` / `Hóa Thần` and expects *"centuries passing while you meditate in seclusion (`tuế nguyệt thương tang`)"*, the continent goes dead silent.
2. **Missing Apex-Realm Dignity & Passive Trigger Funnel:** 91.7% of `events_hooks` sit in unrestricted/LK/TC, and 329/330 authored stories only trigger on walking into a tile (`on_arrive`) or talking (`on_talk`). Ascending to `Nguyên Anh` or surviving a Heavenly Tribulation fails to shake the continent (`on_realm_enter` has only 15 hooks).
3. **Uncollected Chekhov's Guns:** 31.5% of produced world flags (474/1,506) are write-only, 10 late scripted milestones silently evaporate because required elders die of old age before Year 1300–1343, and 22/34 legendary relics + 11/14 famous sites never trigger a single future hook.

#### Key Council Debate Resolutions (Where Lenses Clashed & Converged)

| Debate Clash | Positions Raised | Unanimous Council Resolution |
|---|---|---|
| **1. Post-1350 Longevity Without Infinite Manual Scripting or Repetitive Loops** | All seats agreed Year 1350+ cannot be hand-scripted to Year 2500. `@xianxia-critic` emphasized *Phàm Nhân Tu Tiên*'s `tuế nguyệt thương tang` (emerging from a 20-year `bế quan` seclusion to new prodigies & century-cycle realms); `@player-advocate` warned against hard-scripted sect falls breaking quests; `@world-architect` demanded live-state parameterization so cycles don't repeat static text. | **4 Parameterized Evergreen Cyclic Pulses + Emergent Politics:** (1) **60/100-Year Cyclic Secret Realm Openings (`Bí Cảnh Bách Niên Nhất Khai`)** (`Thiết Mã Cảnh`, `Phù Tang Cảnh`, `Đào Nguyên Cảnh` + Wave 3's 11 fallen-sect ruins); (2) **Generational Prodigy & Succession Waves** (procedural rising geniuses + mid-life `dao_lu`/`royal_marriage` turnover after `timed_arrivals` end in 1295); (3) **40–60-Year Beast Tides (`Thú Triều`) & Demonic Incursions**; (4) **25–40-Year Continental Grand Auctions (`Đấu Giá Hội`) & Great Sect Tournaments (`Đại Hội Tông Môn`)**. Parameterize every cycle against **live world state** (`current_ruling_sect`, `active_war_pair`, `unclaimed_legendary_relics`, procedural prodigies, `previous_cycle_winner` chronicle memory). Drive **sect falls / vassal breakaways emergently via `sect_politics.gd`** (never fixed-date hard wipes!). |
| **2. Rescuing the 10 Lifespan-Broken Late Events (`swe_a7_06..42`)** | `@data-sleuth` flagged 10 Year 1300–1343 events silently skipped (`OUTCOME_SKIPPED_DEAD`) because base-realm lifespans expire earlier. `@xianxia-critic` & `@world-architect` saw an opportunity for pure xianxia pathos. | **`fallback_actor` / `Di Nguyện` (Legacy Branch):** Add `fallback_actor: "sect_successor" \| "disciple" \| "widow"` to `scripted_world_events.gd` so an elder's natural passing transforms the event into a poignant legacy/inheritance scene instead of silently deleting the milestone. |
| **3. Top High-Realm Player-Impact Priorities (After Clearing the EN Dialogue False Alarm)** | Once `@data-sleuth` (#56) proved `l10n/en/npc_dialogue_lines.json` is 100% healthy, all seats ranked what hits players hardest across Hours 15–200. | **Unanimous Priority Order:** **(1) `on_realm_enter` Breakthrough Ceremonies (`Kết Anh Đại Điển` / `Hóa Thần Chiếu Cáo`)** + expanding KD/NA/HT `events_hooks` (curing the 91.7% low-realm skew) + wiring 10–15 non-`on_arrive` story triggers; **(2) 4 evergreen post-1350 cyclic pulses** + procedural prodigy waves; **(3) Wiring top ~40–60 dramatic write-only flags, 22 silent relics & 11 silent famous sites** into rumors/hooks + replacing ~30% of predictable `"walk away"` 3rd buttons with real trade-offs. |

---

### 3. Mid-Level (Meso) Systemic & Content Distortions

1. **Apex-Realm Content Inversion (`events_hooks.json` & `events_stories.json`):** Only 72/867 (8.3%) hooks target KD/NA/HT combined, and 99.7% of authored stories require passive walking (`on_arrive`) or chatting (`on_talk`). Shifting high-realm storytelling onto **active lifecycle hooks** (`on_realm_enter`, `on_sect_war`, `on_known_death`, `on_rank_change`) restores the gravitas of becoming a `Nguyên Anh Lão Tổ`.
2. **Choice & Quest Template Fatigue:** 85.3% of `events_templates` default to a safe `"politely walk away"` 3rd choice, and 83.6% of `quest_templates` rely on generic `{offerer}`/`{place}` titles. High-realm (`NA`/`HT`) quests should center on **faction arbitration, relic expeditions, vein sealing, and lineage succession**.
3. **Unpaid Cross-Wave Narrative Investments:** **22 / 34** canonical relics, **11 / 14** famous sites, **4 active sects** (`van_hac`, `trac_anh`, `yen_quang`, `vu_an`), and **474 / 1,506** world flags are currently silent in future play; even a targeted pass linking the top 40–60 major arc flags into `world_flag_lines`/`regional_rumours` and tying silent relics/sites to the cyclic Secret Realms dramatically amplifies *"A World That Remembers"* (Pillar 5).

---

### 4. Low-Level (Micro) Concrete Named Offenders Table

| Category | Exact ID / File Path | Verbatim Offender / Defect |
|---|---|---|
| **10 Lifespan-Broken Late Scripted Events (P0/P1)** | `world_scripted_events.json` + `src/gameplay/world/scripted_world_events.gd:96-99` | `swe_a7_06` (`nghe_hong_dau` age 533/500), `swe_a7_16` (`thai_le_tuyet` 583/500), `swe_a7_07` & `swe_a7_18` (`bui_phieu_binh` 523–549/500), `swe_a7_19` (`dong_hong_lo` 559/500), `swe_a7_37` (`su_ngung_mac` 525/500), `swe_a7_40` (`pho_am_huong` 592/500), `swe_a7_41` (`quan_vu_thanh` 536/500), `swe_a7_38` (`van_han_dang` 204/200), `swe_a7_42` (`ta_thanh_loan` 249/200) → silently skipped as `OUTCOME_SKIPPED_DEAD`. |
| **Hard Year-1350 Silence Cliff (P1/P2)** | `world_scripted_events.json`, `cast_life_events.json` | Scripted events end **1349** (0 in 1350+); `timed_arrivals` end **1295** (0 in 1300+); `courtship_arcs` end **1262**; `scenarios` end **1360** (82.5% jammed in 1200–1239). |
| **91.7% Low-Realm Hook Skew & Passive Stories (P1)** | `events_hooks.json`, `events_stories.json` | Only 25 KD / 28 NA / 19 HT out of 867 hooks; 329/330 stories trigger ONLY on `on_arrive` (239) or `on_talk` (90); opening cliché `"Sau trận giao đấu"` ×15. |
| **Write-Only World Flags (P1/P2)** | `events_stories.json` / `npc_dialogue_lines.json` | **474 / 1,506 (31.5%)** produced flags never consumed anywhere (e.g., `a3_cr_12_eclipse_lanterns_lit`, `a3_cr_18_vault_decoded`, `a5_04_phantom_market_escaped`, `abbey_secret_voiced`, `cast_secret_guarded`). |
| **Cross-Wave Silent Anchors (P2)** | `world_scripted_events.json`, `events_stories.json`, `npc_dialogue_lines.json` | 4 silent sects (`van_hac`, `trac_anh`, `yen_quang`, `vu_an`); 22/34 silent relics (`bang_tam_ngoc_ho`, `pha_quan_thuong`, `phu_tang_chi`, `tram_sa_kich`); 11/14 silent famous sites (`Cố Lũy`, 3 Blessed Lands, 7 Retreats); `rr_r02_01` points players to Wave 2's unrouted `#9 Hồng Lô Cốc`. |
| **Minor Schema & Hygiene Cleanup (P2/P3)** | `cast_life_events.json`, `events_hooks.json`, `quest_templates.json`, `l10n/zh_CN/` | 5 stale story-IDs in `protected_romance_flags` (`story_her_tieu_lac_anh` etc. — P2); 2 string `realm_min: "hoa_than"` (`ev_hook_pinnacle_hoa_than_110`, `ev_hook_pinnacle_ascend_revisit` — coerced safely, P3); stale `quest_templates.json` `_doc` (*"42 templates"* vs actual 225 — P3); partial `l10n/zh_CN/npc_dialogue_lines.json` (256 KB vs 1.12 MB VI — P2). |

---

### 5. Prioritized Polish Action Plan (Wave 4)

#### P0 — Silent-Event Failure Fix
1. **Add `fallback_actor` / `Di Nguyện` Legacy Branch (`src/gameplay/world/scripted_world_events.gd`, `world_scripted_events.json`):** Support `fallback_actor: "sect_successor" | "disciple" | "widow"` so the **10 lifespan-broken Year 1300–1343 milestones (`swe_a7_06..42`)** trigger inheritance/legacy outcomes instead of silently disappearing (`OUTCOME_SKIPPED_DEAD`).

#### P1 — Apex-Realm Dignity & Reactivity
2. **Breakthrough Ceremonies (`Kết Anh Đại Điển` / `Hóa Thần Chiếu Cáo`) & High-Realm Hook Expansion (`events_hooks.json`, `events_stories.json`):** Add **~40–60 high-realm lifecycle hooks** (`KD`/`NA`/`HT` on `on_realm_enter`, `on_sect_war`, `on_known_death`, `on_rank_change`) and wire **10–15 authored stories** to trigger on breakthroughs, tribulations, and sect wars (breaking the 99.7% `on_arrive`/`on_talk` bottleneck).
3. **Pay Off Top Dramatic Write-Only Flags (`npc_dialogue_lines.json` + `l10n/en/`):** Wire the top **~40–60 high-impact write-only flags** (e.g., `a3_cr_12_eclipse_lanterns_lit`, `a5_04_phantom_market_escaped`, `abbey_secret_voiced`) into `world_flag_lines` and `regional_rumours`, and audit/prune dead bookkeeping flags.

#### P2 — Post-1350 Evergreen Longevity & Cross-Wave Payoffs
4. **4 Parameterized Evergreen Cyclic Macro-Pulses (`src/gameplay/world/`, `world_scripted_events.json`):** Build repeatable post-1350 cycles parameterized by live world state (`current_ruling_sect`, `active_war_pair`, `unclaimed_legendary_relics`, rising prodigies, `previous_cycle_winner`):
   - **60/100-Year Cyclic Secret Realm Openings** (`Thiết Mã Cảnh`, `Phù Tang Cảnh`, `Đào Nguyên Cảnh` + 11 fallen-sect ruins — paying off the **22 silent relics** and **11 silent famous sites**!),
   - **Generational Prodigy & Succession Waves** (procedural rising geniuses + mid-life `dao_lu`/`royal_marriage` turnover after `timed_arrivals` end in 1295),
   - **40–60-Year Beast Tides (`Thú Triều`) & Demonic Incursions**,
   - **25–40-Year Grand Auctions (`Đấu Giá Hội`) & Great Sect Tournaments (`Đại Hội Tông Môn`)**.
5. **Emergent Macro Upheaval & Coverage Patch (`sect_politics.gd`, `world_scripted_events.json`, `cast_life_events.json`):** Allow emergent sect collapses/vassal breakaways via `sect_politics.gd` (protecting authored quests); add 1+ scripted arc each for the **4 silent sects** (`van_hac`, `trac_anh`, `yen_quang`, `vu_an`); clean up the 5 stale story-IDs in `protected_romance_flags`; complete `l10n/zh_CN/npc_dialogue_lines.json`.

#### P3 — Choice Variety & Schema Hygiene
6. **Break 3rd-Choice & Quest-Title Fatigue (`events_templates.json`, `quest_templates.json`, `events_hooks.json`):** Replace ~30% of predictable `"politely walk away"` 3rd choices (especially at `KD`/`NA`/`HT`) with meaningful trade-offs; give high-realm quests evocative non-parameterized titles; normalize the 2 string `realm_min: "hoa_than"` hooks to int `4` and fix `quest_templates.json`'s stale `_doc` count.

---

### 6. Open User Design Rulings (Wave 4)

1. **Emergent Sect Falls vs. Fixed Protected Roster:** Confirm letting `sect_politics.gd` emergently collapse weak minor sects or spawn rebel splinter sects past Year 1250–1350 (with quest/cast fallback guards so nothing soft-locks), while keeping the 7 Great Sects resilient unless shattered in a continental war?
2. **Post-1350 Cyclic Macro-Pulse Cadence:** Confirm the **4 evergreen post-1350 cycles** (Secret Realms every 60–100y, Beast Tides/Incursions every 40–60y, Grand Auctions/Tournaments every 25–40y, procedural prodigy waves every 15–25y) + **`on_realm_enter` Breakthrough Ceremonies** as the cure for the Year-1350 silence cliff?

---

# MASTER EXECUTIVE SYNTHESIS (UNIFIED ACROSS WAVES 1–4)

### 1. The Single Overarching Root Cause (Why the World Feels "Unpolished" Despite Massive Content)

Across all four Waves — 1,994 people, 50 sects, 1,494 places, 705 provinces, 1,011 annals, 743 named items, 301 Dao Ways, 330 stories, and 242 scripted world events — the Council reached one unifying diagnosis:

> **The game does NOT lack content volume or writing talent — it suffers from brilliant horizontal content silos missing vertical foreign-key wiring and post-expansion reconciliation.**

Specifically, **7 systemic root causes** account for ~85% of every unpolished moment a player encounters:
1. **Unwired Vertical Bridges in Code (`src/gameplay/`):** `interaction_rules.gd` ignores `aged_old`/kinship/vows/age; `world_builder.gd:575` silently drops 35 `master` ties; `world_builder.gd:1455` ignores `world_history.legendary_items`; `world_builder.gd:305` reads `ruin: null` on all 11 fallen sects; `inheritance.gd` & `_ripple_clan_attitude()` ignore `dao_lu` spouses; `scripted_world_events.gd:96` silently drops late events when elders age out.
2. **Unsynced Multi-Pass World Expansions:** Moving 3 Great Sect seats left `origins.tong_mon` pointing to old regions; expanding 29→50 sects omitted 20 minor sects from character creation and left 45/50 unmapped in `sects_teaching.json["cong_phap"]`; expanding 212→1,494 places stranded 2 sect capitals & 4 towns at `deg = 0` and left 36 inland-coast prose contradictions and 3 ghost origin clans (`Vương`, `Thẩm`, `Lâm`).
3. **Western RPG Universalism Over Xianxia Social Hierarchy (`bối phận`):** Treating every NPC as a single, universally courtable dating target (`2.1%` married, `103/109` elderly portraits single & romanceable, `show_greyed_on_req_fail: true`, `Song Tu` at `friendly`, 6/16 `story_dl_` heroines aged 15–17) and collapsing 50 distinct sects onto 4 generic ranks (`tông chủ`) and identical `dials: 2/2/2/2/2`.
4. **The History-vs-Inventory Provenance Chasm:** Peak literary prose in `world_history.json` (1,011 annals) and `items_sets.json` (173 stories) sits disconnected from cold ARPG stat sheets in `items_named` (0/743 lore — despite 445 belonging to sets!), `items_cong_phap` (0/269), `creatures` (0/16), and `dao.json` (301 PoE tooltips).
5. **Dev-Metadata & Fourth-Wall Leakage:** ALL-CAPS `LEFT`/`RIGHT` portrait prompts in 12 bios, `"...for the history (#27)."` on 2 `famous_sites`, 28 raw design briefs in `items_named.holder`, and Earth literary citations (`Lý Bạch`, `Vương Bột`, `Tô Thức`, `Red Cliff`) inside player-facing lore.
6. **Inverted Long-Lifespan Pacing:** 82.5% of cast-life scenarios fire in Years 0–39, timed arrivals stop at 1295, authored world history stops at 1349, 91.7% of `events_hooks` target low realms, and 99.7% of stories only fire on `on_arrive`/`on_talk`.
7. **Uncollected Chekhov's Guns:** 474/1,506 write-only world flags, 22/34 silent relics, 11/14 silent famous sites, 69/82 hidden glossary wiki entries, and 0/7 Great Sect heads married.

### 2. Verified Healthy Foundations (Do NOT Break or Rewrite!)
- **EN + VI Localization Parity is ~100% Intact** across `world_place_lore` (1,494), `world_provinces` (705), `world_history` (3,158), all 12 material-culture files (incl. `tribulation_bosses` 15/15), all 6 future-event/quest files, and `npc_dialogue_lines` (`en/` has 100% of 551/310/240/200/36 at top level). *(Only `zh_CN/npc_dialogue_lines.json` is partial.)*
- **Strong Core Literary Craft:** `world_history.json` (1,011 clean annals, 0 Earth leaks, 0 impossible lifespans), `items_sets.json` (173 human micro-stories), `story_dl_01–09`, `tribulation_bosses.json` (15), `events_stories.json` (1,076 multi-choice events, 0 linear popups), and `world_place_lore.json` baseline vignettes are already high-craft — polish by **wiring, tiering, and pruning**, never scorched-earth rewrites!
- **Capable Underlying Simulation Engines:** `scripted_world_events.gd`, `cast_life_engine.gd`, `sect_politics.gd`, and `world_flag_lines` (0 dead required flags!) already have the plumbing needed for high-impact upgrades.

---

### 3. Unified Priority-Ranked Execution Roadmap (Phases A → B → C → D)

> **Sequencing Rule (Council Unanimous):** Land **ALL Phase A code/schema/foreign-key fixes FIRST** before starting Phase B bulk authoring, so every Wave 1–4 content pass drops onto clean, verified bridges and never re-creates horizontal silos.

#### Phase A — P0 Plumbing, Safety & First-Impression Emergency (Fast, Surgical, Highest ROI)
1. **Romance, `Song Tu` & Age-18+ Gates (`interaction_rules.gd`, `ties.gd`, `interaction_service.gd`, `npc_interactions.json`, `world_history.json`):** Hide (never grey-tease) `dao_lu`/`propose_dual_cultivation`/`charm` on permanent blocks (`visual_age_band == "elderly"`, `age < 18`, `married`, `vowed`, `vowed_widow`, `solitary`, `kin`, `su_do`, `celibate_strict`); enforce ±1 realm parity (`bối phận`) on youthful high-realm elders; gate `Song Tu` to `dao_lu` (except `hong_dau`/mutual `dual_cultivator` with scandal risk); bump the 6 minor `story_dl_` heroines & under-18 `courtship_arcs` to `18–20+`.
2. **`WorldBuilder` Foreign-Key Repairs (`world_builder.gd` + `world_history.json`):**
   - Import `ties[kind="master"]` (`world_builder.gd:574-578`, rescuing 18 flagship master-disciple bonds + resolving `du_chuc_nhi`).
   - Wire `_step_named_items()` (`world_builder.gd:1455-1495`) to spawn `world_history.legendary_items` at their canonical `holder`/`place`/`slot`.
   - Populate `fallen_sects[].ruin` (`#213`, `#215`–`#222`, `#226` + `#1366`/`#1394` for `ho_thien`).
3. **Broken Origins, Ghost Clans & Isolated Capitals (`world_continent.json`, `world_history.json`):**
   - Fix the 3 stale Great Sect regions in `origins.tong_mon` (`Băng Tâm` R08→R07, `Phượng Minh` R16→R20, `Thính Vũ` R18→R19) + unlock the 20 missing minor sects.
   - Populate the 3 ghost origin clans (`Vương` #86, `Thẩm` #57, `Lâm` #60 — 6–8 living kinsmen each).
   - Connect isolated settlements (`#9 Hồng Lô Cốc`, `#230 Thu Phần Các`, 4 towns, 3 mines, 10 villages) to `routes`.
   - Scrub `#27` dev notes from `famous_sites` (`Thiết Mã Cảnh`, `Cố Lũy`), fix 10 `region: 0` sites, and add concise `lore`.
4. **Timeline & Late-Event Mortality Fixes (`world_history.json`, `scripted_world_events.gd`):**
   - Fix the 4 chronology bugs (`V132`, `N-thinh_vu-07`, `N-nhan_tran-01`, `N-tuan_tung-01`) + 5 `<12y` master-disciple gaps.
   - Add `fallback_actor` (`Di Nguyện` legacy branch) to `scripted_world_events.gd` rescuing the 10 lifespan-broken Year 1300–1343 events (`swe_a7_06..42`).

#### Phase B — P1 Institutional Soul, Social Fabric & Provenance (Mirror All New Prose to EN/VI/ZH)
5. **Zero-Filler Cast Social Backfill & Mechanical Wiring (Wave 1):** Add `marital_status`, `visual_age_band` (catching the 20 unflagged elderly NPCs), `late_spouse`, `sect.marriage_policy`; backfill 75–95 couples from existing cast (incl. 10–15 cross-sect `liên hôn` + 2 unlinked canon parent pairs), 120–160 `widowed` (~30–40 linked to dead `people[]` via `late_dao_lu`), 160–190 `vowed`/`solitary` (**0 filler stubs**); wire `dao_lu`/`kin` into `inheritance.gd` & `_ripple_clan_attitude()`; add 1-line social status badge on sheets; fix `address_table.dao_lu`, `lão thân` register collision, 12 `LEFT`/`RIGHT` prompt leaks, and 25–38 copy-paste `wants`.
6. **50-Sect Identity, Geopolitical Teeth & Named Wonders (Wave 2):** Implement 8–10 sect archetypes driving `dials`/`doctrine`/`marriage_policy` + 15 suffix-derived leader titles (`Am Chủ`, `Quán Chủ`, `Lâu Chủ`, etc.) + 6 missing cast ranks (incl. `Khách Khanh`); wire all 45 unmapped sects into `sects_teaching.json["cong_phap"]` from the 269 existing templates; rebalance `Thiên Xu` (15→10–12 NA) + differentiate 6 Great Sect pyramids + lift `ma` (4→7–9) + 5–6 restless vassals + 8–12 starting pacts/disputes; extend `great_projects` for custom Wonder names/lore & add Year-0 Wonders for the 4 neglected Great Sects (incl. `Băng Tâm`'s `Ngọc Hồ Đại Trận`); fix 36 geo-vs-prose contradictions (EN+VI) & populate 8 empty cities.
7. **Relics, Set-Story Inheritance, Diegetic Purification & Creatures (Wave 3):** Author the 11 missing playable `legendary_items`; surface `items_sets.story` on set-piece tooltips (**445/743 items fixed for free!**) + compact Provenance Stamp; split `items_named.holder` (`holder_key` vs `spawn_hint`); purify Earth literary citations (`6 legendary_items`, `11 famous_sites`, `co_pham`, `ta`, `46 people.gloss`) into non-displayed `etymology_note` while keeping 100% of classical Hán-Việt names; author 11 fallen-sect lost manuals (+ `Kim Cốc Viên` founders) & 50 sect signature manual blurbs; write **`Kỳ Trùng Phổ` / `Dị Thú Chí` & regional folklore** for all 69 creature/herb/material entries; unlock **69/82** hidden `glossary.json` wiki terms; write P1 `Đạo Ngôn` for top ~40 flagship Dao Ways.
8. **Apex-Realm Dignity & Flag Payoffs (Wave 4):** Add `on_realm_enter` Breakthrough Ceremonies (`Kết Anh Đại Điển` / `Hóa Thần Chiếu Cáo`) + 40–60 KD/NA/HT lifecycle hooks + 10–15 non-`on_arrive` story triggers; wire top ~40–60 dramatic write-only world flags into `world_flag_lines`/`regional_rumours`.

#### Phase C — P2 Deep Replayability & Long-Run Longevity
9. **Post-1350 Evergreen Cyclic Engine & Generational Continuity:** Install the **4 live-state-parameterized cyclic pulses** (60–100y Secret Realms paying off 22 silent relics & 11 silent famous sites; 40–60y Beast Tides/Incursions; 25–40y Grand Auctions & Sect Tournaments; procedural prodigy & mid-life `dao_lu` waves in `Families`/`world_ticker`); enable emergent sect collapses/splinters via `sect_politics.gd`; add arcs for the 4 silent sects (`van_hac`, `trac_anh`, `yen_quang`, `vu_an`).
10. **Non-Sect Fabric & Tier-2/3 Land Polish:** Wire `clan_id` sub-factions on the 7 `gia_toc` clans + 2–3 `Hắc Thị` black markets + typed `kin` relations; break the 4/region `tile_secrets` grid & name 28 `hidden_slots` + 19 `features`; rewrite 66+ `"No one lives here..."` provinces; complete Phase 2 of all **301 `dao.json` `Đạo Ngôn`**; add 3–5 continent-history lore callbacks on `tribulation_bosses.json`; clean 5 stale `protected_romance_flags` IDs; finish `l10n/zh_CN/npc_dialogue_lines.json`.

#### Phase D — P3 Final Polish
11. Custom `dao_lu`/`propose_dual_cultivation` dialogue for the 16 `story_dl_` heroines & spouse-aware elder greetings; `phá giới` departure framing on `court_03` (`Lê Hoa Am`); 20–30 named trunk highways/sea lanes; school-lineage stamps on `crafting_diagrams` (50) & non-set named items; swapping ~30% of safe `"walk away"` 3rd choices for real trade-offs; normalizing 2 string `realm_min: "hoa_than"` hooks & `quest_templates.json` `_doc`.

---

### 4. Consolidated User Design Ruling Menu (12 Decisions Before Implementation)

| # | Wave | Topic | Council Recommendation | Alternative |
|---:|---|---|---|---|
| **1** | W1 | **Youthful `Trú Nhan` High-Realm Elders** (`ve_tinh_han`, `hua_thanh_dao`, `nghe_hong_dau`) | Keep explicitly flagged youthful immortals (`romance_open: true`) romanceable **only with ±1 realm parity**; default non-featured high-rank elders (`thai_thuong`/`retired_head`/`tong_chu`) to non-romanceable. | Restrict high-realm elder romance solely to `story_dl_` arcs, OR open all youthful non-vowed elders at peer realm. |
| **2** | W1 | **Hard 18+ Floor & Aging Up 6 Minor `story_dl_` Heroines** | Bump `do_thanh_tieu` (15), `bach_ngung_lo`/`tham_chieu_anh`/`ninh_da_dang`/`du_nguyet_giam` (16), `trieu_xich_ha`/`vuong_kim_tri` (17) to **18–20+** at Year 1200 + hard `age >= 18` gate on romance & `Song Tu`. | Keep ages & lock romance until Year +3 (still leaves awkward tooltip gaps). |
| **3** | W1 | **Great Sect Heads (`0/7` Married) — Consort Cap** | Zero filler stubs; pair existing cast + link dead spouses via `late_dao_lu`; optional **0–8 bespoke living consorts** only where a Great Sect head's plot needs one. | Strictly 0 new NPCs (all pairings purely from existing cast + widows). |
| **4** | W1 | **Non-Spouse `Song Tu` (`propose_dual_cultivation`) Exception** | Require `dao_lu` across all orthodox/neutral sects; allow non-spouse `Song Tu` **only** at `close` + scandal risk in `hong_dau` (`ma`) or mutual `dual_cultivator` trait (obeying all hard blocks). | Strictly `dao_lu`-only everywhere with zero exceptions. |
| **5** | W2 | **`Thiên Xu` Hegemony (15 NA) & `Ma Đạo` Count (4/50)** | Gently tune `Thiên Xu` to **10–12 NA** (still clear #1) + Year-0 counter-coalition + differentiate 6 Great Sect pyramids; shift **3–5 grey minor sects to `ma`** (8% → 14–18%). | Keep 15 NA & 4 `ma` sects frozen; build tension purely via pacts & restless vassals. |
| **6** | W2 | **Unlocking All 50 Sects in `origins.tong_mon`** | Fix 3 stale Great Sect regions + **unlock all 50 sects** (grouped by Great Sect + vassals, with clear alignment/`marriage_policy` badges). | Deliberately curate 7 Great + 23 Minors and explain the boundary in UI. |
| **7** | W2 | **Lightweight `Gia Tộc` Sub-Factions & `Hắc Thị` Black Markets** | Elevate the 7 origin clans (`Tạ, Vương, Thẩm, Lục, Ôn, Lâm, Tiêu`) into `clan_id` sub-factions (populating 3 ghost towns) under Great Sect suzerainty + tag 2–3 `Hắc Thị` black markets (honoring `no mortal kingdoms`). | Populate the 3 ghost towns as cast-only kin clusters without sub-faction mechanics. |
| **8** | W2 | **Starting Wonders for the 4 Neglected Great Sects** | Give `Băng Tâm` (`Ngọc Hồ Đại Trận`), `Phượng Minh`, `Thúy Vi`, and `Thính Vũ` 1 iconic named Year-0 Great Project each so all 7 Great Sects start with a map landmark. | Keep asymmetric 0-project starts on those 4 and only name the 8 existing Wonders. |
| **9** | W3 | **Earth Literary Citations (`Lý Bạch`, `Vương Bột`, `Red Cliff`)** | **Keep 100% of classical Hán-Việt names**; move Earth citations into non-displayed `etymology_note` and write 100% diegetic Thiên Nguyên lore. | Keep an optional toggleable "Literary Footnotes" tab in Codex for players who enjoy the poetry allusions. |
| **10** | W3 | **`dao.json` Dual-Line Presentation (`Đạo Ngôn` + Summary)** | Add a 1-line poetic Daoist aphorism (`Đạo Ngôn`) above the existing mechanical `summary` across all 301 Ways (P1 top ~40 → P2 all 301). | Keep `Đạo Ngôn` only on the top ~40 flagship Ways. |
| **11** | W3 | **Canonical Relic Spawning (`world_builder.gd:1455`)** | Lock all **34 `legendary_items`** (incl. 11 newly authored playable relics) to their canonical `holder` / `place` / `hidden_slot` at Year 0. | Keep partial randomization on lost relics while locking only `held` relics to canon owners. |
| **12** | W4 | **Post-1350 Evergreen Cycles & Emergent Sect Falls** | Install the **4 live-state-parameterized post-1350 cyclic pulses** + `on_realm_enter` Breakthrough Ceremonies, and let `sect_politics.gd` drive emergent minor-sect falls/splinters (with quest fallbacks) while keeping Great Sects resilient. | Keep all 50 sects immortal unless felled by player intervention. |
