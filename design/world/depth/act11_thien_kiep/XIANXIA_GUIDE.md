# Act XI: Heavenly Tribulation (Thiên Kiếp) — Xianxia Cosmology, Boss Identities & Prose Authority (`XIANXIA_GUIDE.md`)

- **Authority:** `@tk-xianxia-expert` (Xianxia & Cultivation Authenticity Director)
- **Scope:** Wave 1 cosmology lock, canonical 2-tier tribulation roster (`6` Minor Nascent-Soul bosses + `9` Grand Deity-Transformation bosses = `15` total), bilingual VI/EN prose laws, and engine/test compatibility flags for **Act XI: Heavenly Tribulation** (*Thiên Kiếp*).
- **Grounded In:** `design/gdd/thien-kiep.md`, `design/gdd/localization.md`, `assets/data/glossary.json`, `assets/data/tribulation_rules.json`, `assets/data/tribulation_bosses.json`, `memory/thien-kiep-deferred-content.md`, `memory/han-viet-terminology.md`, `memory/game-system-direction.md`, `memory/no-environment-conditions.md`, `memory/no-spatial-fight.md`.
- **Synced With:** `PACK_SCHEMA.md` (`@tk-merger`), `RUBRIC_PROSE.md` (`@tk-critic-prose`), `RUBRIC_TRIBULATION.md` (`@tk-critic-builds`).
- **Consumed By:** `@tk-lore-advisor` (world hooks, reward economy, tempered buffs), `@tk-build-smith` (15 distinct mechanical builds & calibration), `@tk-engine` (rules/harness/L10n/UI upgrades & test updates), `@tk-critic-prose` (bilingual prose gate), `@tk-critic-builds` (mechanical identity gate), `@tk-merger` (schema/validator & single writer).

---

## 1. Two-Tier *Phàm Nhân Tu Tiên* Heavenly Tribulation Cosmology

In this world's cultivation order — grounded in the restrained, systemic ethos of *Phàm Nhân Tu Tiên* (zero novel IP) — **Heavenly Tribulation (*Thiên Kiếp*)** is not a theatrical duel against a named god or monster. It is Heaven and Earth's impersonal rejection (*thiên địa bài xích*) whenever a mortal forces an irreversible leap in existence: first from mortal core to immortal infant soul, and then from solitary Nascent Soul to a being that commands Heaven and Earth's own primal qi (*Thiên Địa Nguyên Khí*).

- **No Escape, No Mercy, No Place Exploits:** A tribulation tests the cultivator's own body, spiritual power, wards, formations, consumables, and Dao Heart (*Đạo Tâm*). Per Combat Rule 26 (`no-environment-conditions.md`) and Combat Rule 25 (`no-spatial-fight.md`), neither terrain/weather nor distance/multi-foe gimmicks govern tribulation combat; every calamity acts directly upon the cultivator's Vitality (*Khí Huyết*), Spiritual Power (*Linh Lực*), ward (*hộ thuẫn*), body shield (*hộ thể cương khí*), statuses/curses, and Divine Sense (*Thần Thức*).
- **Escalating Two-Tier Structure:**

### Tier 1 — `ket_dan_to_nguyen_anh` · **Nguyên Anh Tiểu Thiên Kiếp** (*Minor Nascent-Soul Tribulation*, 2 Waves)
- **Cosmological Threshold:** When a Core Formation (*Kết Đan*) Great Perfection cultivator shatters the inner core to condense the Nascent Soul (*Phá Đan Thành Anh* — **never** write *Kim Đan*; Glossary Rule C2), the newborn soul emits a faint aura that breaks mortal bounds. Heaven responds with a **Minor Tribulation** (*Tiểu Thiên Kiếp*): two consecutive trials drawn from flesh-scouring wind and fire, keen elemental lightning, and the classic **Heart-Demon (*Tâm Ma*)** scrutiny that stalks the exact instant the Nascent Soul opens its eyes.
- **Scale & Tone:** Intimate, sharp, unforgiving — a forge rather than a cataclysm. It strips away hollow pill-fed cultivation (*đan dược đôi tích*): a cultivator who neglected physical grounding, elemental wards, or Dao Heart stability shatters before the Nascent Soul can settle.
- **Step Display Copy (Canonical 1:1 VI/EN Pair):**
  - **VI Title:** `Nguyên Anh Tiểu Thiên Kiếp` (元嬰小天劫)
  - **EN Title:** `Minor Nascent-Soul Tribulation`
  - **VI Lore:** `Phá đan thành anh tất dẫn thiên địa bài xích; hai đợt lôi hỏa và tâm ma liên tiếp khảo nghiệm nhục thân, linh lực lẫn đạo tâm trước khi Nguyên Anh thành hình.`
  - **EN Lore:** `Shattering the core to birth the Nascent Soul draws Heaven and Earth's rejection; two consecutive waves of thunder-fire and heart-demon scrutiny test flesh, spiritual power, and Dao Heart before the infant soul settles.`

### Tier 2 — `nguyen_anh_to_hoa_than` · **Hóa Thần Đại Thiên Kiếp** (*Grand Deity-Transformation Tribulation*, 3 Waves)
- **Cosmological Threshold:** Advancing from Nascent Soul (*Nguyên Anh*) to Deity Transformation (*Hóa Thần*) means refining a thread of Heaven and Earth's primal energy into the soul (*Nguyên Thần*). Heaven answers with the **Grand Tribulation** (*Đại Thiên Kiếp*): three relentless waves drawn from nine apex calamities — iron-law executioners that crush bone and armor, primordial elemental storms that melt or freeze wards, and karmic soul-severing bolts that weigh centuries of ambition, slaughter, and broken oaths.
- **Scale & Tone:** Cold, solemn, cosmic dread. Between waves, Vitality never recovers; only eight pulses of Spiritual Power flow back. Surviving all three waves remakes the body whole and leaves a permanent tribulation-forged imprint on the cultivator's foundation; failing any wave ends the life on the spot.
- **Step Display Copy (Canonical 1:1 VI/EN Pair):**
  - **VI Title:** `Hóa Thần Đại Thiên Kiếp` (化神大天劫)
  - **EN Title:** `Grand Deity-Transformation Tribulation`
  - **VI Lore:** `Đoạt nguyên khí thiên địa hợp thành Nguyên Thần là vượt ngưỡng phàm trần; ba đợt thiên kiếp liên hoàn giáng xuống không ngừng nghỉ, kẻ chuẩn bị sơ hở tất hóa tro bụi.`
  - **EN Lore:** `Seizing Heaven and Earth's primal qi to forge the Deity Soul crosses mortal bounds; three relentless waves descend without respite, reducing every unprepared cultivator to ash.`

---

## 2. Critical Compatibility Finding for `@tk-engine` (Existing IDs & Tests)

A full codebase scan (`src/`, `tests/`, `assets/data/`, `tools/`) found hardcoded references to existing provisional boss IDs and names:

1. **`tests/unit/tribulation/tribulation_ui_test.gd:473, 478`** — Asserts against **live `GameQuery` data**:
   - Line 473: `assert_true(_find(sc, "BossCard_tk_kim_loi_ton") != null, "renders real boss pool record from GameQuery")`
   - Line 478: `assert_true("\n".join(t_lines).contains("Kim Lôi Tôn"), "TerminalViews.tribulation_preview_for formats live GameQuery preview")`
   - *(Lines 23–52, 112–204, 233–378 use local fixture dicts referencing `tk_kim_loi_ton`, `tk_thien_hoa_kiem`, `tk_tam_ma_loi_anh`.)*
2. **`tests/integration/tribulation/tribulation_combat_test.gd:178, 187, 203`** — Hardcodes **`tk_tam_ma_loi_anh`** (`main_kind == "soul"`) against live `nguyen_anh_to_hoa_than` pool and asserts `p_t_hat ≈ 0.37381` (derived from the old 6-boss weight sum `9`). When Step 2 expands from 6 to **9 bosses**, `@tk-engine` MUST update line 203's analytical expectation (or isolate that unit fixture) without weakening `AC-TK-65`!
3. **`src/ui/greybox/map_screen.gd:6668–6693`** — Local preview mock references `tk_kim_loi_ton`, `tk_thien_hoa_kiem`, `tk_tam_ma_loi_anh`.

**Locked Roster Strategy (Zero Broken Save/UI IDs):**
- **Preserve & Elevate all 6 existing Step 2 IDs** (`tk_kim_loi_ton`, `tk_cuu_tieu_hinh`, `tk_thien_hoa_kiem`, `tk_huyen_bang_loi`, `tk_tam_ma_loi_anh`, `tk_u_minh_than_kiep`), clearing `"provisional": true` → `"provisional": false`, upgrading their titles, lore, tactical notes, builds, and rewards.
  - Note: Naming `tk_kim_loi_ton` **`Tử Kim Lôi Tôn`** (*Purple-Gold Thunder Sovereign*) deliberately preserves both the ID `tk_kim_loi_ton` AND the substring `"Kim Lôi Tôn"`!
  - Note: Keep the legacy ID spelling `tk_thien_hoa_kiem` (not `kiep`) for save/test stability while displaying `Thiên Hỏa Lô Kiếp` (*Skyfire Furnace Tribulation*).
- **Add 3 brand-new Step 2 apex IDs** (`tk_huyen_nhac_loi`, `tk_ngu_hanh_loi`, `tk_nghiep_hoa_loi_kiep`) → **9 bosses** (`3 body`, `3 qi`, `3 soul`).
- **Add 6 brand-new Step 1 IDs** (`tk_na_*`) → **6 bosses** (`2 body`, `2 qi`, `2 soul`).

---

## 3. Step 1 Roster — `ket_dan_to_nguyen_anh` (6 Minor Nascent-Soul Bosses)

Balanced `2 body / 2 qi / 2 soul` (`33.3%` weight share per threat kind; zero `main_kind` above `0.50`).

| # | Locked ID | `main_kind` | VI Name (`Hán tự`) | EN Name | Elemental & Tactical Identity | Primary Counterplay Axis |
|---|---|---|---|---|---|---|
| 1 | `tk_na_canh_loi_chuy` | `body` | **Canh Kim Lôi Chùy** (庚金雷錘) | *Keen-Metal Thunder Hammer* | Dense white-gold metal-charged lightning condensing into heavy blunt blows that crack brittle wards and test skeletal endurance. | Physical mitigation, Block, Lightning resistance |
| 2 | `tk_na_xich_phong_tuy` | `body` | **Xích Phong Đoán Cốt** (赤風鍛骨) | *Crimson-Gale Bone Scour* | Classic scouring tribulation wind laced with hot metallic grit that flays exposed meridians and stacks persistent bleeding across the exchange. | Vitality depth, Physical defense, Bleed/status resistance |
| 3 | `tk_na_thanh_loi_kiet` | `qi` | **Thanh Lôi Tẩy Tủy** (青雷洗髓) | *Azure-Thunder Marrow Wash* | Rapid forked wood-lightning volleys descending in brisk cadence to drain protective wards and starve Spiritual Power before Wave 2. | Lightning resistance, Spiritual Power recovery, efficient ward |
| 4 | `tk_na_cuu_viem_hoa` | `qi` | **Cửu Viêm Hỏa Kiếp** (九炎火劫) | *Nine-Blaze Fire Tribulation* | Rolling curtains of scarlet tribulation fire that bake wards dry and layer compounding burns while shrugging off flame attacks. | Fire resistance, burn cleanse, decisive finishing speed |
| 5 | `tk_na_tam_ma_dao_anh` | `soul` | **Tâm Ma Đạo Ảnh** (心魔道影) | *Heart-Demon Dao Shade* | At the instant the core shatters, dormant obsession and doubt condense into a pale lightning-veined phantom striking straight at the waking Nascent Soul. | Soul resistance, Dao Heart (*Đạo Tâm*), strong Divine Sense |
| 6 | `tk_na_am_phong_hon` | `soul` | **Âm Phong Thực Hồn** (陰風蝕魂) | *Yin-Wind Soul Gnaw* | Colorless, bone-chill tribulation draft that leaves robes untouched while laying soul curses and eroding composure from within. | Soul resistance, curse/status resistance, steady offense |

---

## 4. Step 2 Roster — `nguyen_anh_to_hoa_than` (9 Grand Deity-Transformation Bosses)

Balanced `3 body / 3 qi / 3 soul` (`33.3%` weight share per threat kind; zero `"provisional": true` records remaining).

| # | Locked ID | Lineage | `main_kind` | VI Name (`Hán tự`) | EN Name | Elemental & Tactical Identity | Primary Counterplay Axis |
|---|---|---|---|---|---|---|---|
| 1 | `tk_kim_loi_ton` | Elevated | `body` | **Tử Kim Lôi Tôn** (紫金雷尊) | *Purple-Gold Thunder Sovereign* | Sovereign purple-gold metal-lightning bearing heaven's execution weight; breaks thin guards with piercing physical-thunder strikes. | Physical defense, Lightning resistance, sturdy Block/ward |
| 2 | `tk_cuu_tieu_hinh` | Elevated | `body` | **Cửu Tiêu Thiết Hình** (九霄鐵刑) | *Nine-Heavens Iron Verdict* | Relentless iron-law slashes and binding shackles from the ninth vault that bleed Vitality and punish evasive or slow-recovering builds. | Vitality depth, Bleed/status resistance, reliable mitigation |
| 3 | `tk_huyen_nhac_loi` | **NEW** | `body` | **Huyền Nhạc Trấn Kiếp** (玄岳鎮劫) | *Dark-Peak Crushing Tribulation* | Mountain-heavy earth-thunder slams wrapped in thick earthen-lightning armor; crushes brittle builds and drags low-penetration builds toward fatigue. | Armor/ward pierce, high sustained offense, Physical mitigation |
| 4 | `tk_thien_hoa_kiem` | Elevated *(legacy ID kept)* | `qi` | **Thiên Hỏa Lô Kiếp** (天火爐劫) | *Skyfire Furnace Tribulation* | Descending skyfire locking the cultivator inside an invisible furnace of layered Fire-Lightning burns that melt shallow wards. | Fire & Lightning resistance, burn cleanse, ward recovery |
| 5 | `tk_huyen_bang_loi` | Elevated | `qi` | **Huyền Âm Băng Lôi** (玄陰冰雷) | *Yin-Frost Calamity Lightning* | Black-blue yin lightning veined with bone-numbing frost; slows art cadence, chills Spiritual Power flow, and shatters ungrounded wards. | Cold & Lightning resistance, Spiritual Power sustain, status resistance |
| 6 | `tk_ngu_hanh_loi` | **NEW** | `qi` | **Ngũ Hành Hợp Lôi** (五行合雷) | *Five-Element Convergence Bolt* | Rotating spiral of Metal, Wood, Water, Fire, and Earth lightning — the dread Five-Element Tribulation that exposes any single-element gap. | Broad elemental resistance, versatile ward, strong pressure |
| 7 | `tk_tam_ma_loi_anh` | Elevated | `soul` | **Tâm Ma Kính Ảnh** (心魔鏡影) | *Heart-Demon Mirror Shade* | Mirror-smooth lightning veil reflecting every hidden crack in the cultivator's resolve back upon the Nascent Soul past outer armor. | Soul resistance, high Dao Heart (*Đạo Tâm*), Divine Sense depth |
| 8 | `tk_u_minh_than_kiep` | Elevated | `soul` | **U Minh Đoạn Hồn Lôi** (幽冥斷魂雷) | *Nether-Soul Severing Thunder* | Silent gray-violet thunder from the verge of the Nether cutting at the tether between flesh and Divine Sense with lingering soul curses. | Soul resistance, curse cleanse, strong Divine Sense |
| 9 | `tk_nghiep_hoa_loi_kiep` | **NEW** | `soul` | **Nghiệp Quả Thiên Lôi** (業果天雷) | *Karmic-Debt Heaven Thunder* | Red-black judgement thunder tallying centuries of bloodshed and broken vows, striking simultaneously with soul-searing retribution and spirit flame. | Balanced Soul + Fire/Lightning resistance, decisive finishing burst |

---

## 5. Naming, Tone & Bilingual Prose Laws

Every boss `name`, `lore`, `tactical_note`, step title/lore, `tempered_buff.label`, and `reward.label` MUST obey these laws in both `vi` and `en`:

### 5.1 Authentic *Phàm Nhân Tu Tiên* Voice
- **Register:** Solemn, restrained, concrete. Convey awe and quiet dread through tangible physical, spiritual, and soul sensations — *cracking ribs, baked wards, chilled meridians, stinging Divine Sense, silence before the bolt* — never melodramatic shouting or ornate purple prose.
- **Hard Bans (P0 Failures):**
  1. **Zero Novel IP:** Never reference *Hàn Lập*, *Thanh Trúc Phong Vân Kiếm*, *Tịch Diệt Thần Lôi*, *Thiên Nam*, *Loạn Tinh Hải*, *Chưởng Thiên Bình*, *Phệ Kim Trùng*, *Huyết Sắc Cấm Địa*, *Linh Hoàn*, or any character/sect/artifact/tribulation name from existing novels.
  2. **Zero Similes:** Ban Vietnamese `tựa`, `tựa như`, `như thể`, `giống như`, `dường như` and English `like a`, `like an`, `as if`, `as though`, `resembling`. State what the calamity *is* and *does* directly (`"Searing skyfire seals the ward in an invisible furnace"`, NOT `"burns like a furnace"`).
  3. **Zero Modern / Sci-Fi / Western-RPG Jargon:** Ban `DPS`, `AoE`, `tank`, `debuff`, `buff`, `proc`, `meta`, `overdrive`, `geothermal`, `voltage`, `pressure` / `áp lực`, `overload` / `quá tải`, `DoT`, `CC`, `HP`, `MP`, `crit`, `RNG`, `burst window`, `glass cannon`, `cooldown` / `hồi chiêu`, `stunlock`, `static charge`. Use exact canonical combat & cultivation terms from `character_stat_labels.json`: `hộ thuẫn` (`ward`), `hộ thể cương khí` (`body shield`), `đỡ đòn` (`block`), `né tránh` (`evade`), `kháng thần hồn` (`Soul resistance`), `Đạo tâm` (`Dao Heart`), `thần thức` (`Divine Sense`), `khí huyết` (`Vitality`), `linh lực` (`Spiritual Power`), `xuyên phá` (`pierce`), `tẩy giải` (`cleanse`), `chú thuật` (`curse`), `thiêu đốt` (`burn`), `xuất huyết` (`bleed`), `kiệt sức` (`fatigue`).
  4. **Zero Hype / Exclamation Marks / UK Spelling:** Zero `!`, zero shonen hype (`nghịch thiên`, `vô địch`, `kinh thiên động địa`, `devastating`, `unstoppable`, `cataclysmic`), zero title echo in `lore`, and strictly US English (`defense`, `offense`, `armor`, `vapor`, `color`, `gray`).
  5. **Zero Spatial or Environment-Condition Claims (`no-environment-conditions.md`, `no-spatial-fight.md`):** Never mention distance, range, knock-back, ground/terrain/biome bonuses, weather requirements, or multiple enemies in `tactical_note` or mechanics.
  6. **Glossary Collisions C1–C10 (`assets/data/glossary.json`):**
     - **C1:** Reserve `Luyện Khí` strictly for Realm 0; Artifact Refining is `Luyện Bảo` / `Khí Đạo`.
     - **C2:** Realm 2 is **`Kết Đan`** / **`Core Formation`** — **NEVER `Kim Đan`**. (Referring to the inner core in VI: write `nội đan`, `đan nguyên`, or `phá đan thành anh`.)
     - **C3–C5:** Skill tree is `Đạo Đồ`; root node is `Đạo Nguyên` (never `Đan Điền` or `Khởi Nguyên`); hidden domains are `Bí Cảnh` / `Secret Domain` (never `Secret Realm`).
     - **C6 & C8:** Never use bare `tầng`/`layer` near `công pháp`/`technique`/`manual`, and never use bare `chân truyền` in JSON overlays.
     - **C9:** Never write unaccented Hán-Việt (`linh luc`, `khi huyet`, `tam ma`, `dao tam`, `than thuc`, `linh thach`, `tho nguyen`).
     - **C10:** Never use square brackets `[Hỏa]` or inline mixed VI+EN glosses (`"Kim Lôi Tôn (Golden Thunder Sovereign)"`) in L10n overlays; VI stays pure Hán-Việt and EN stays pure English (zero Hanzi in `vi`/`en` fields).

### 5.2 Field-by-Field Voice & Length Budgets (`1280×720` `TribulationScreen`, Synced with `RUBRIC_PROSE.md`)
To prevent overflow, truncation, or `+40%` expansion breakage on `TribulationScreen` boss cards and wave headers:

| Field | `vi` Budget & Voice | `en` Budget & Voice |
|---|---|---|
| `name` | **`6..32` chars** (3–5 Hán-Việt syllables), pure Hán-Việt, no English parentheses or Hanzi. | **`8..38` chars** (2–4 crisp words), classical English matching the Hán-Việt meaning 1:1. |
| `lore` | **`70..190` chars** (1–2 crisp sentences). Concrete sensory/cosmological imagery; zero title echo, zero stat numbers. | **`75..210` chars** (1–2 crisp sentences). Strict 1:1 semantic parity with `vi`; no extra metaphors or dropped clauses. |
| `tactical_note` | **`35..110` chars** (1 crisp line). Names primary threat (`khí huyết`, `linh lực`, `thần hồn`, element/status) and concrete build counter (`kháng Lôi`, `đỡ đòn`, `hộ thể cương khí`, `kháng thần hồn`, `Đạo tâm`, `tẩy giải`, `xuyên phá`). | **`40..120` chars** (1 crisp line). Exact 1:1 parity with `vi`; matches actual JSON `main_kind`, `resist`, `arts`, and `build.effects`. |
| Step `name` / `lore` | Name **`10..42` chars**; Lore **`70..180` chars** (1–2 sentences). | Name **`12..48` chars**; Lore **`75..200` chars** (1–2 sentences). |
| `tempered_buff.label` | **`8..36` chars**, pure Hán-Việt. Step 1: `Tiểu Kiếp Tôi Luyện` (or `Tiểu Kiếp Đoán Anh`); Step 2: `Thiên Kiếp Tôi Luyện`. | **`10..42` chars**, clean English. Step 1: `Minor Tribulation-Tempered`; Step 2: `Tribulation-Tempered`. |
| `reward.label` | **`<= 42` chars**. Pure Hán-Việt canonical item name from `assets/data/l10n/vi/` + ` ×N` only when `qty > 1`. | **`<= 48` chars**. Clean canonical English item name from `assets/data/l10n/en/` + ` ×N` only when `qty > 1`. |

### 5.3 Concrete Gold-Standard Examples (1:1 VI/EN Parity, Passing All `RUBRIC_PROSE.md` Checks)
- **Example A (`tk_na_canh_loi_chuy`, Step 1 `body`):**
  - `name_vi`: `Canh Kim Lôi Chùy` (`17`) · `name_en`: `Keen-Metal Thunder Hammer` (`25`)
  - `lore_vi`: `Sát khí Canh Kim ngưng trong tầng mây kiếp, hóa thành chùy lôi giáng thẳng xuống cốt tủy kẻ vừa phá đan.` (`103`)
  - `lore_en`: `Keen-Metal killing qi condenses inside the tribulation clouds, driving heavy thunder blows into the bones of a shattered core.` (`126`)
  - `tactical_note_vi`: `Đòn vật lý và Lôi nặng nề; đỡ đòn cao, hộ thể cương khí và kháng Lôi giữ vững khí huyết.` (`88`)
  - `tactical_note_en`: `Heavy Physical and Lightning strikes; high block, body shield, and Lightning resistance preserve Vitality.` (`106`)
- **Example B (`tk_ngu_hanh_loi`, Step 2 `qi`):**
  - `name_vi`: `Ngũ Hành Hợp Lôi` (`16`) · `name_en`: `Five-Element Convergence Bolt` (`29`)
  - `lore_vi`: `Năm luồng thiên lôi Kim, Mộc, Thủy, Hỏa, Thổ xoắn chặt thành một đạo, soi thẳng vào kẽ hở yếu nhất trên hộ thuẫn.` (`113`)
  - `lore_en`: `Five strands of Metal, Wood, Water, Fire, and Earth lightning braid into one bolt, exposing the weakest seam in a cultivator's ward.` (`132`)
  - `tactical_note_vi`: `Sát thương đa hệ chuyển đổi liên tục; cần kháng ngũ hành đều, hộ thuẫn dày và thế công bền bỉ.` (`94`)
  - `tactical_note_en`: `Rotating five-element strikes; balanced elemental resistance, a thick ward, and steady offense break it.` (`104`)
- **Example C (`tk_tam_ma_loi_anh`, Step 2 `soul`):**
  - `name_vi`: `Tâm Ma Kính Ảnh` (`15`) · `name_en`: `Heart-Demon Mirror Shade` (`24`)
  - `lore_vi`: `Màn lôi quang phẳng lặng phản chiếu từng vết rạn trong chấp niệm trăm năm, đánh thẳng vào Nguyên Anh qua lớp giáp ngoài.` (`120`)
  - `lore_en`: `A mirror-still veil of lightning reflects every fracture of a century's obsessions, striking past outer armor into the Nascent Soul.` (`132`)
  - `tactical_note_vi`: `Đòn thần hồn xuyên phòng hộ ngoài; kháng thần hồn, Đạo tâm vững và thần thức dày giúp trụ vững.` (`95`)
  - `tactical_note_en`: `Soul strikes bypass outer armor; Soul resistance, a steady Dao Heart, and deep Divine Sense hold the line.` (`106`)

---

## 6. Reward Flavor Philosophy (Handoff to `@tk-lore-advisor`)

In *Phàm Nhân Tu Tiên*, surviving a Heavenly Tribulation leaves behind no arbitrary "quest loot." When the last bolt dissipates, the residual heaven-earth spiritual qi condenses into **tribulation spoils** — thunder-struck timber, star-forged metal sand, purified dao marrow, rare heavenly elixirs, or realm-breaking talismans tempered by the storm itself.
- **Step 1 (`ket_dan_to_nguyen_anh`, 6 bosses):** R3–R5 rewards fitting a fresh Nascent Soul cultivator entering the upper tier of the world — zero duplicate rewards across all 6 bosses so every 2-wave survival presents 2 genuinely distinct spoils.
- **Step 2 (`nguyen_anh_to_hoa_than`, 9 bosses):** R4–R6 apex rewards fitting a new Deity Transformation ancestor (Act X Heavenly Treasures, R5–R6 refining materials, apex elixirs, rare talismans) — zero duplicate rewards across all 9 bosses so every 3-wave survival offers a meaningful 3-way crowning choice.
