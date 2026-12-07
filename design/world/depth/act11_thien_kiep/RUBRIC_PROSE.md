# Act XI Mandatory VI/EN Prose, Xianxia Authenticity & UI Conciseness Gate (`RUBRIC_PROSE.md`)

**Authority:** `@tk-critic-prose` (Xianxia Authenticity & Bilingual VI/EN Prose Critic for Act XI: Heavenly Tribulation / *Thiên Kiếp*)
**Scope:** Hard **VETO** gate over every bilingual player-facing string across both Act XI staging packs (`pack_step1_na_bosses.json` — 6 `ket_dan_to_nguyen_anh` bosses + step config; `pack_step2_ht_bosses.json` — 9 `nguyen_anh_to_hoa_than` bosses + step config) and their merged L10n overlays (`assets/data/l10n/{vi,en}/tribulation_bosses.json`, `assets/data/l10n/{vi,en}/tribulation_rules.json`).

**Grounded Sources:** `design/gdd/thien-kiep.md`, `design/gdd/localization.md`, `assets/data/glossary.json`, `assets/data/l10n/{vi,en}/character_stat_labels.json`, `src/ui/windows/tribulation_screen.gd`, `tools/l10n/lint_glossary.py`, and standing rules (`han-viet-terminology.md`, `game-system-direction.md`, `no-environment-conditions.md`, `no-spatial-fight.md`).

---

## 1. Bilingual Field Contract & `TribulationScreen` UI Conciseness (`1280×720`)

Every Act XI step and boss record MUST ship complete paired **`vi`** and **`en`** strings in **UTF-8 NFC**, plain text only:
- **Zero** `{tokens}`, `%s`/`%d` printf specifiers, BBCode (`[b]`, `[i]`, `[color]`), or Markdown (`**`, `*`, `` ` ``).
- **Zero** newlines (`\n`/`\r`), tabs (`\t`), leading/trailing whitespace, double spaces, or invisible control characters.
- **Zero** `vi == en` duplicates, **zero** inline mixed bilingual strings (retiring the provisional `"Kim Lôi Tôn (Golden Thunder Sovereign)"` / `"Thiên Kiếp tôi luyện (Tribulation-Tempered)"` pattern per `localization.md` Rule 3), **zero** Hanzi/CJK (`[\u4e00-\u9fff\u3400-\u4dbf]`) inside `vi`/`en` fields, and **zero** emojis or uncovered Unicode symbols (guaranteeing `G_tofu == 0` and zero mojibake on `Literata` + `Cormorant Garamond`).

### Layout-Grounded Character Budgets (`src/ui/windows/tribulation_screen.gd` at `1280×720`)

At `1280×720`, `TribulationScreen` renders up to **9 boss cards simultaneously** in a 3-column `BossPool` grid (`~360–390 px` per card), a single-line `WaveHeader` (`Wave k / N — <Boss> | Start HP X% · Qi Y%` beside `✓ Cleared` / `✗ Failed`), a 3-column `RewardPicker` grid (`1) <reward.label>`), and a full-width `TemperedBuffPanel` and sticky step header. Every field is bounded so cards stay crisp without vertical bloat, awkward wrapping, or clipped Vietnamese double-diacritics (`1.35×–1.55×` line-height band):

| Field | `vi` Hard Bounds | `en` Hard Bounds | UI Surface & Voice Contract |
|---|---|---|---|
| **Boss `name`** (`name_vi` / `name_en`) | **`6..32` chars** (2–6 Hán-Việt syllables, Title Case) | **`8..38` chars** (2–4 words, Title Case) | Pure Hán-Việt in `vi`; crisp classical English in `en`. Must fit 1 line in `BossCard` header beside `Weight X.X (YY%)` and keep `WaveHeader` concise. |
| **Boss `lore`** (`lore_vi` / `lore_en`) | **`70..190` chars** (1–2 sentences) | **`75..210` chars** (1–2 sentences) | Concrete sensory/cosmological imagery of what Heaven's wrath manifests and tests. Never repeats boss `name` (zero title echo) and never duplicates `tactical_note` or stat numbers. |
| **Boss `tactical_note`** (`tactical_note_vi` / `tactical_note_en`) | **`35..110` chars** (1 crisp line) | **`40..120` chars** (1 crisp line) | 1-line pre-commit counterplay cue matching actual `main_kind`, `resist`, `arts`, and `build.effects`. Must fit cleanly in 1–2 wrapped lines inside a `360 px` `BossCard`. |
| **Step `name`** (`name_vi` / `name_en`) | **`10..42` chars** (Title Case) | **`12..48` chars** (Title Case) | Pure Hán-Việt in `vi` (e.g., `Nguyên Anh Tiểu Thiên Kiếp`, `Hóa Thần Đại Thiên Kiếp`); clean canonical English in `en` (`Minor Nascent-Soul Tribulation`, `Grand Deity-Transformation Tribulation`). |
| **Step `lore` / `desc`** (`lore_vi`/`lore_en` or `desc_vi`/`desc_en`) | **`70..180` chars** (1–2 sentences) | **`75..200` chars** (1–2 sentences) | Sets the stakes of the breakthrough threshold in the sticky header / confirmation panel; grounded in *Phàm Nhân Tu Tiên* restraint, never melodrama. |
| **`tempered_buff.label`** (`label_vi` / `label_en`) | **`8..36` chars** (Title Case) | **`10..42` chars** (Title Case) | Pure `vi` / pure `en` lasting sheet-line title (e.g., `Tiểu Kiếp Tôi Luyện` ↔ `Minor Tribulation-Tempered`; `Thiên Kiếp Tôi Luyện` ↔ `Tribulation-Tempered`). Zero inline parenthetical bilingual glosses and zero raw `W` budget text inside the label. |
| **`reward.label`** (`label_vi` / `label_en`) | **`<= 42` chars** | **`<= 48` chars** | Exact canonical localized item name from live `assets/data/l10n/{vi,en}/` (`items_*.json` / `crafting_talismans.json`). Append ` ×N` (Unicode `×` `U+00D7`, never ASCII `x`) **only** when `qty > 1`; omit quantity suffix when `qty == 1`. |

> **Hard Non-Duplication Rule (`lore` vs `tactical_note`):** `lore` carries visual/auditory manifestation, elemental wrath, and cosmological dread (*what descends from the clouds*). `tactical_note` carries crisp mechanical threat and counterplay (*what layer it punishes and what answers it*). Never bleed raw percentages or stat mechanics into `lore`, and never bloat `tactical_note` with purple flavor.

---

## 2. Zero Novel IP, Modernisms, Western-RPG Jargon, Clichés & Similes (Auto-VETO)

*Heavenly Tribulation* follows *Phàm Nhân Tu Tiên* restraint: awe, cold weight, ozone, charred stone, marrow-deep tremor, and silent reckoning — never shonen shouting, never MMO raid tooltips, never webnovel IP borrowing.

### 2.1 Zero Novel IP Borrowing (P0 Auto-VETO)
Never reuse characters, signature treasures, lightning names, techniques, sects, or regions from *Phàm Nhân Tu Tiên* (RMJI), Er Gen, IET, or other xianxia novels:
- **RMJI Forbidden Names:** `Hàn Lập`, `Thanh Trúc` (`Thanh Trúc Phong Vân Kiếm`), `Thiên Nam`, `Loạn Tinh Hải`, `Phệ Kim Trùng`, `Chưởng Thiên Bình`, `Hư Thiên Đỉnh`, `Tịch Tà Thần Lôi`, `Phong Lôi Sí`, `Đại Diễn Quyết`, `Phạm Thánh Chân Ma Công`, `Thanh Nguyên Kiếm Quyết`, `Bắc Cực Nguyên Quang`, `Huyết Sắc Cấm Địa`, `Lạc Vân Tông`, `Hợp Hoan Tông`, `Vạn Niên Linh Nhũ`, `Cửu Khúc Linh Sâm`, `Huyết Luyện Thần Quang`, `Mặc Phủ`, `Nam Cung Uyển`, `Lệ Phi Vũ`, `Nguyên Dao`.
- **Other Xianxia Novel IP Forbidden Names:** `Vương Lâm`, `Mạnh Hạo`, `Bạch Tiểu Thuần`, `Tần Vũ`, `Tiêu Viêm`, `Lâm Động`, `Thạch Hạo`, `Diệp Phàm`, `Cửu Thiên Thập Địa`, `Dị Hỏa`, `Cổ Đế`, `Đấu Khí`.

### 2.2 Zero Modern, Industrial, Scientific & Sci-Fi Terms (P0 Auto-VETO)
- **EN Forbidden:** `overdrive`, `geothermal`, `voltage`, `high-voltage`, `amperage`, `watt`, `circuit`, `short-circuit`, `plasma`, `electromagnetic`, `emp`, `laser`, `microwave`, `radar`, `sonar`, `frequency`, `kinetic`, `thermal`, `thermodynamic`, `pressure`, `pressurized`, `calibrate`, `calibration`, `overload`, `overclock`, `battery`, `capacitor`, `static charge` (never leak the internal art ID `"static-charge"` as prose!), `chemical`, `acid`, `acidic`, `radiation`, `radioactive`, `nuclear`, `shockwave` (use `thunderclap` / `concussion` / `tremor`), `missile`, `artillery`, `torpedo`, `radar`, `audit`, `budget`, `clinic`, `canteen`, `laboratory`, `molecule`, `synthetic`, `dosage`, `metabolism`, `valve`, `kerosene`.
- **VI Forbidden:** `quá tải`, `địa nhiệt`, `điện áp`, `cao áp`, `hiệu điện thế`, `mạch điện`, `đoản mạch`, `tĩnh điện`, `dòng điện`, `xung điện`, `từ trường`, `tần số`, `động năng`, `nhiệt năng`, `áp lực`, `áp suất`, `hiệu chuẩn`, `hóa chất`/`hoá chất`, `axit`, `phóng xạ`, `hạt nhân`, `tên lửa`, `pháo kích`, `kiểm toán`, `ngân sách`, `phòng khám`, `căng tin`/`căn tin`, `phòng thí nghiệm`, `hóa học`/`hoá học`, `liều lượng`, `dầu hỏa`/`dầu hoả`, `bi đông`.

### 2.3 Zero Western-RPG / Gamey / MMO Terms (P0 Auto-VETO)
- **EN Forbidden:** `DPS`, `AoE`, `tank`, `tanking`, `tanky`, `debuff`, `debuffs`, `buff`, `buffs` (use `tempering`, `blessing`, `ward`, `protection`, `status`, `curse`, `affliction`), `proc`, `procs`, `proccing`, `meta`, `cooldown`, `mana`, `HP`, `MP`, `ATK`, `DEF`, `crit rate`, `stat boost`, `stat stick`, `burst window`, `nuke`, `one-shot`, `oneshot`, `glass cannon`, `kite`, `kiting`, `aggro`, `RNG`, `cheese`, `farm`, `farming`, `grind`, `enchant`, `enchantment`, `reagent`, `health potion`, `mana potion`, `healing potion`, `item slot`, `boss fight`, `phase 2`, `enrage timer`, `min-max`.
- **VI Forbidden:** `DPS`, `AoE`, `tank`, `debuff`, `buff`, `proc`, `meta`, `hồi chiêu`, `bình máu`, `bình mana`, `sát thương diện rộng` (prefer `lôi phủ khắp trận` / `chiêu thức lan tỏa`), `chịu đòn kiểu tank`, `chỉ số` (in `lore`), `ô trang bị` (in `lore`), `cày cuốc`, `đánh trùm`, `lên cấp`.

### 2.4 Zero Similes, Exclamation Marks, Melodrama & Stock Clichés (P0 Auto-VETO)
1. **Strict Simile Ban (P0):**
   - **VI Forbidden:** `tựa`, `tựa hồ`, `như thể`, `giống như`, `giống như thể`, `như muốn`, `dường như` (when used as figurative simile crutch). Note: ban bare `tựa` everywhere in Act XI prose (`\btựa\b`).
   - **EN Forbidden:** `like a`, `like an`, `as if`, `as though`, `resembling a`. State the physical or spiritual phenomenon directly (*"Iron hail shears the ward"* — never *"Strikes fall like an iron storm"*).
2. **Zero Exclamation Marks (`!`)** anywhere in VI or EN.
3. **Zero Title Echo in `lore` (P0):** Never start `lore` by repeating the boss's or step's own `name` (*"Kim Lôi Tôn là đạo lôi..."* / *"Golden Thunder Sovereign is a bolt that..."*).
4. **Zero Hype Adjectives / Melodrama (P0):**
   - **EN:** `legendary`, `devastating`, `unstoppable`, `terrifying`, `almighty`, `supreme`, `godlike`, `earth-shattering`, `unmatched`, `fearsome`, `mythic`, `epic`, `miraculous`, `ultimate`, `insane`, `overpowered`, `peerless`, `cataclysmic`, `apocalyptic`, `unimaginable`.
   - **VI:** `vô địch`, `vô song`, `kinh thiên động địa`, `tuyệt thế`, `bá đạo`, `thần kỳ`, `kinh khủng`, `khủng khiếp`, `nghịch thiên`, `chấn động thiên địa`, `huyền thoại`, `tối thượng`, `siêu phàm`, `hủy thiên diệt địa`, `khó tưởng tượng`.
5. **Zero Spatial or Terrain/Weather Fight Hallucinations (P0 — `no-environment-conditions.md` & `no-spatial-fight.md`):**
   - `tactical_note` MUST NOT mention ground/terrain/biome bonuses (`standing on stone`, `near water`, `high ground`, `mountain vein`), physical positioning (`keep distance`, `step back`, `flank`, `close the gap`, `melee range`, `dodge sideways`), or weather buffs. Every combat fight is non-spatial, one side vs. one side, with ground tag strictly `["tribulation"]`!
   - Visual cloud/sky/ash imagery is welcome in `lore` (as atmosphere), never as a fake combat rule in `tactical_note`.
6. **Zero Act VIII Clichés & Stock Openers:**
   - **P0 Clichés:** `ngọc giản`/`jade slip` in `lore`, `khẽ gật đầu`/`nods slightly`, `cười lạnh`/`cold smile`, `khóe môi`, `mắt lóe hàn quang`, `siết chặt`, `trầm mặc hồi lâu`, `cannot help but`, `a reminder that`, `khiến người đời hiểu ra rằng`.
   - **P1 Template Openers:** Do not open `lore` with `Tương truyền...`, `Legend says...`, `Said to be...`, `Đạo thiên kiếp này...`, `This tribulation...`, `Tên yêu ma này...`, `This boss...`.
7. **Strict US English Spelling (P0):**
   - Use `defense`, `offense`, `armor`, `vapor`, `flavor`, `color`, `ash-gray`, `center`, `sulfur`, `tempering`, `stabilize`, `mold`, `honor`, `vigor`, `savor`, `catalog`.
   - **Forbidden UK spellings:** `defence`, `offence`, `armour`, `vapour`, `flavour`, `colour`, `grey`, `centre`, `sulphur`, `stabilise`, `mould`, `honour`, `vigour`, `savour`, `catalogue`. *(Note: while the GDD prose uses British `offence`/`defence`, player-facing EN game data & L10n strictly use US English per Act IX/X `RUBRIC_PROSE.md` and `character_stat_labels.json`.)*

---

## 3. Strict Glossary (C1–C10) & Canonical Combat Terminology Lock

Every Act XI string (`vi` and `en`) MUST pass `tools/l10n/lint_glossary.py:check_text_rules(..., check_c6_c8=True)` with **0 violations**:

| Rule | Mandatory Standard | Forbidden (P0 Auto-VETO) |
|---|---|---|
| **C1** | `Luyện Khí` is strictly Realm 0 (*Qi Refining*). Artifact craft is `Luyện Bảo` / `Luyện Chế` / `Khí Đạo` (`Artifact Refining` / `Way of Artifacts`). | `luyện khí sư`, `lò luyện khí`, `chợ luyện khí`, `luyện khí level/success` |
| **C2** | Realm 2 is **`Kết Đan`** / **`Core Formation`**. Never `Kim Đan`! *(Watch out when writing Step 1 `ket_dan_to_nguyen_anh` lore — never say "shattering the Kim Đan / Golden Core"; write **"phá đan thành anh"** / **"shattering the core to birth the Nascent Soul"** or **"Kết Đan viên mãn"** / **"peak Core Formation"**!)* | `Kim Đan`, `kim đan` |
| **C3** | Skill tree is **`Đạo Đồ`** in both VI and EN. Body meridians are lowercase `kinh mạch` / `meridians` only. | `Kinh Mạch Đồ`, `Meridian Map`, `Kinh Mạch points` |
| **C4** | Root reservoir is **`Đạo Nguyên`** / **`Dao Source`**. | `Đan Điền`, `Khởi Nguyên` (non-exempt), `Dao Origin` |
| **C5** | Hidden domains are **`Bí Cảnh`** / **`Secret Domain`**. | `secret realm` / `Secret Realm` |
| **C6** | (`check_c6_c8=True`) Never leave bare `tầng` or `layer` in strings containing `công pháp`/`technique`/`manual`. In tribulation prose, prefer `đợt` (`wave`), `trùng` (`tier/fold`), `mạch` (`pulse`), or `lớp` (`shell/veil`) so C6 never triggers. | Bare `tầng` / `layer` near `công pháp`/`technique`/`manual` |
| **C7** | Keep `cơ duyên` (*Fortuitous Encounter*) distinct from `kỳ ngộ` (*Lucky Encounter*). | Cross-mapping `cơ duyên` ↔ `Lucky` or `kỳ ngộ` ↔ `Fortuitous` |
| **C8** | (`check_c6_c8=True`) Zero bare `chân truyền` / `chan_truyen` in JSON overlays (no `.po` `msgctxt`). Use `nội truyền`, `đích truyền`, `tông truyền`, `bí truyền`. | Any `chân truyền` / `chan_truyen` |
| **C9** | Full Vietnamese diacritics on every Hán-Việt word (`tu vi` is the sole unaccented exception). Zero raw `snake_case` stat/art IDs in display text. | `huyet`, `linh luc`, `khi huyet`, `ngo tinh`, `can cot`, `dan doc`, `tam ma`, `linh thach`, `canh gioi`, `tho nguyen`, `soul_res`, `body_shield`, `attack_pct`, `iron-spark`, etc. |
| **C10** | Parentheses `English (Hán-Việt)` only if ever glossing; in Act XI cards/names/labels **never** mix inline VI+EN glosses. | Square brackets `English [Hán-Việt]`; inline `"Kim Lôi Tôn (Golden Thunder Sovereign)"` |

### Canonical Act XI Combat & Cultivation Vocabulary (`VI ↔ EN`)
Use the exact terms locked in `assets/data/glossary.json` and `assets/data/l10n/{vi,en}/character_stat_labels.json`:

| Concept | Canonical `vi` | Canonical `en` | Notes |
|---|---|---|---|
| **Realms** | `Luyện Khí`, `Trúc Cơ`, `Kết Đan`, `Nguyên Anh`, `Hóa Thần` | `Qi Refining`, `Foundation Establishment`, `Core Formation`, `Nascent Soul`, `Deity Transformation` | **Zero** bare Hán-Việt realms in EN; **zero** `Kim Đan` in VI. |
| **Tribulation Tiers** | `Thiên Kiếp`, `Tiểu Thiên Kiếp`, `Đại Thiên Kiếp` | `Heavenly Tribulation`, `Minor Tribulation`, `Grand Tribulation` | Step 1 = Minor Nascent-Soul; Step 2 = Grand Deity-Transformation. |
| **Threat Kinds** | `Thể chất` / `Vật lý` (`body`), `Linh khí` / `Ngũ hành` (`qi`), `Thần hồn` (`soul`) | `Body` / `Physical` (`body`), `Qi` / `Elemental` (`qi`), `Soul` (`soul`) | Must match boss's actual `main_kind`. |
| **Damage & Elements** | `Lôi` (`Lightning`/`Thunder`), `Hỏa` (`Fire`), `Hàn`/`Băng` (`Cold`/`Ice`), `Kim` (`Metal`), `Mộc` (`Wood`), `Thủy` (`Water`), `Thổ` (`Earth`), `Phong` (`Wind`), `Độc` (`Poison`), `Huyết` (`Blood`), `Ám` (`Darkness`), `Quang` (`Light`) | `Lightning` (damage) / `Thunder` (root/purity), `Fire`, `Cold` (resist) / `Ice` (root), `Metal`, `Wood`, `Water`, `Earth`, `Wind`, `Poison`, `Blood`, `Darkness`, `Light` | Align damage vs. element cleanly (`kháng Lôi` ↔ `Lightning resistance`, `kháng Hàn` ↔ `Cold resistance`, `kháng Hỏa` ↔ `Fire resistance`, `kháng Vật lý` ↔ `Physical resistance`). |
| **Defenses & Stats** | `hộ thuẫn` (`ward`), `hộ thể cương khí` (`body shield`), `đỡ đòn` (`block`), `né tránh` (`evade`), `kháng thần hồn` (`Soul resistance`), `kháng trạng thái` (`status resistance`), `Đạo tâm` (`Dao Heart`), `thần thức` (`Divine Sense`), `khí huyết` (`Vitality`), `linh lực` (`Spiritual Power`), `xuyên phá` (`pierce`), `xuyên kháng` (`resistance penetration`), `chí mạng` (`critical strike`), `hút khí huyết` (`Vitality leech`), `tâm ma` (`Heart Demon`) | `ward`, `body shield`, `block`, `evade`, `Soul resistance`, `status resistance`, `Dao Heart`, `Divine Sense`, `Vitality`, `Spiritual Power`, `pierce`, `resistance penetration`, `critical strike`, `Vitality leech`, `Heart Demon` | Exact match to `character_stat_labels.json`. Never call `ward` `"mana shield"` or `body shield` `"armor bar"`. |
| **Combat Mechanics** | `tẩy giải` / `giải trừ trạng thái` (`cleanse`), `chú thuật` (`curse`), `thiêu đốt` (`burn`), `xuất huyết` (`bleed`), `hàn khí` / `đóng băng` (`chill`/`freeze`), `trúng độc` (`poison`), `kiệt sức` (`fatigue`), `phù lục` (`talisman`), `Phù Bảo` (`Phù Bảo` / `Talisman Treasure`), `trận pháp` (`formation`), `đan dược` (`pill`) | `cleanse`, `curse`, `burn`, `bleed`, `chill`/`freeze`, `poison`, `fatigue`, `talisman`, `Phù Bảo`, `formation`, `pill` | `Phù Bảo` is a Tier-1b/2 cultivation term; never translate as `"scroll"` or `"relic"`. |
| **Proper Nouns (World Canon)** | Canonical Hán-Việt (`Bát Hoang`, `Cửu Châu`, sect/region names from `CANON_HOOKS.md`) | Exact identical Hán-Việt with full diacritics | Never half-translate (`"Lạc Hà Sect"` is P1 VETO; write `Lạc Hà Tông`). |

---

## 4. Strict 1:1 VI ↔ EN Semantic & Mechanical Parity

Every `(vi, en)` pair across all 6 surfaces is audited side-by-side:

1. **Concrete Imagery Parity:** Every elemental color, sensory cue, weapon/phenomenon image, and cosmological detail in `vi` MUST appear in `en` — and vice versa. Zero dropped clauses, zero hallucinated extra sentences or metaphors added in only one language.
2. **Mechanical & Counterplay Parity (`tactical_note`):**
   - Every defensive or offensive hint in `vi` MUST match `en` 1:1 (*"Kháng Lôi và Hộ thể cương khí giảm mạnh sát thương; tránh kéo dài trận quá lâu."* ↔ *"Lightning resistance and body shield blunt its blows; finish before fatigue sets in."*).
   - **Ground-Truth Verification:** Every `tactical_note` MUST match the boss's actual JSON record (`main_kind`, `resist`, `off_shares`, `build.arts`, `build.ward`/`body_shield`, `build.effects`). Calling a boss resistant to Cold when its JSON only has `fire`/`lightning` resist, or warning of Bleed when none of its arts inflict Bleed, is a **P0 Factual Defect**.
3. **Scope, Realm & Numeric Parity:**
   - Step `name` and `lore`/`desc` MUST accurately reflect exact `wave_count` (2 waves for `ket_dan_to_nguyen_anh`, 3 waves for `nguyen_anh_to_hoa_than`), exact `from_realm` → `to_realm`, and no healing / no retreat stakes if mentioned.
   - `reward.label_vi` and `reward.label_en` MUST carry the exact same item identity and exact same `qty` (`×N` for `qty > 1`, bare name for `qty == 1`), verified against live `assets/data/l10n/{vi,en}/` item names.
4. **Natural Co-Authored Voice (No Translationese):**
   - **VI:** Blend tactile *thuần Việt* verbs/textures (`giáng xuống`, `nứt đá`, `rát họng`, `đông cứng`, `âm ỉ`, `xé toạc`) with authoritative *Hán-Việt* cosmological nouns (`kiếp vân`, `thiên lôi`, `thần thức`, `tâm ma`, `nguyên anh`, `đạo tâm`). Cut passive calques (`được tạo thành bởi...`, `một cách dữ dội`).
   - **EN:** Lean active verbs, stark classical xianxia cadence, dry restraint. Never stiff word-for-word calques (*"is a lightning that descends to punish..."*).

---

## 5. Bad-vs-Gold VI/EN Benchmarks Across All 6 Act XI Surfaces

### 5.1 Boss `name`
- **BAD:**
  - `vi`: `Kim Lôi Tôn (Golden Thunder Sovereign)` *(inline bilingual mix — P0)*
  - `en`: `Tịch Tà Thần Lôi Overlord` *(RMJI novel IP + bare HV in EN — P0)*
- **GOLD:**
  - `vi`: `Tử Kim Hình Lôi` *(15 chars)*
  - `en`: `Purple-Gold Executioner Thunder` *(31 chars)*

### 5.2 Boss `lore`
- **BAD:**
  - `vi`: `Tử Kim Hình Lôi là đạo thiên lôi vô địch giáng xuống như thể búa thần chấn động thiên địa, tạo ra áp lực điện áp khủng khiếp!`
  - `en`: `Purple-Gold Executioner Thunder is an unstoppable, legendary bolt striking like a divine hammer with devastating high-voltage pressure!`
  - *Why VETO:* Title echo, hype (`vô địch`, `chấn động thiên địa`, `khủng khiếp`, `unstoppable`, `legendary`, `devastating`), simile (`như thể`/`like a`), modernisms (`áp lực`, `điện áp`, `high-voltage`, `pressure`), `!`.
- **GOLD:**
  - `vi`: `Mây kiếp nén thành sắc tím vàng đặc quánh rồi bổ thẳng xuống đỉnh đầu, không tán khí mà dồn trọn sức nặng vào xương cốt. Sét đánh qua đâu đá núi sụp thành bụi mịn, không để lại một vết cháy.` *(188 chars)*
  - `en`: `Tribulation clouds compress to dense purple-gold and drop straight onto the crown, driving full weight into bone rather than scattering as sparks. Rock beneath the strike crumbles to fine dust without a single scorch mark.` *(222 chars → trim to ≤ 210!)*
  - **GOLD (Trimmed within 210 EN cap):**
    - `vi`: `Mây kiếp nén sắc tím vàng bổ thẳng xuống đỉnh đầu, dồn trọn sức nặng vào xương cốt. Đá núi dưới vết sét sụp thành bụi mịn, không để lại một vệt cháy.` *(149 chars)*
    - `en`: `Tribulation clouds compress to purple-gold and drop straight onto the crown, driving full weight into bone. Rock beneath the strike crumbles to fine dust without a scorch mark.` *(176 chars)*

### 5.3 Boss `tactical_note`
- **BAD:**
  - `vi`: `Trùm hệ vật lý DPS cao, nhớ giữ khoảng cách, tank bằng giáp máu và né AoE trước khi hồi chiêu!`
  - `en`: `High-DPS physical tank-buster; kite at range, stack HP buffs, and dodge its AoE proc window!`
  - *Why VETO:* RPG/MMO jargon (`DPS`, `tank`, `AoE`, `HP`, `buffs`, `proc`, `hồi chiêu`), spatial hallucination (`giữ khoảng cách` / `kite at range`), `!`, VI/EN mismatch.
- **GOLD:**
  - `vi`: `Đòn thể chất xuyên giáp nặng, kháng Vật lý và Lôi cao; cần đỡ đòn, hộ thể cương khí và sát thương ngũ hành hoặc thần hồn.` *(121 chars → trim to ≤ 110!)*
  - **GOLD (Trimmed within 110 VI / 120 EN cap):**
    - `vi`: `Đòn thể chất nặng, kháng Vật lý và Lôi; hãy dựa vào đỡ đòn, hộ thể cương khí và chiêu ngũ hành.` *(95 chars)*
    - `en`: `Heavy physical blows with high Physical and Lightning resistance; answer with block, body shield, and elemental arts.` *(117 chars)*

### 5.4 Step `name` & `lore`/`desc`
- **BAD:**
  - `name_vi`: `Nguyên Anh Tiểu Thiên Kiếp (Minor Tribulation)` / `name_en`: `Kết Đan to Nguyên Anh Trial`
  - `desc_vi`: `Phá Kim Đan thành Nguyên Anh phải qua 2 đợt sét kinh thiên động địa, thất bại là mất mạng!`
  - `desc_en`: `Shattering your Golden Core triggers a terrifying 2-wave boss rush where one mistake is an instant oneshot!`
  - *Why VETO:* Inline bilingual mix, bare HV realms in EN, C2 (`Kim Đan`), hype (`kinh thiên động địa`, `terrifying`), RPG (`boss rush`, `oneshot`), `!`, VI/EN mismatch.
- **GOLD:**
  - `name_vi`: `Nguyên Anh Tiểu Thiên Kiếp` *(26 chars)*
  - `name_en`: `Minor Nascent-Soul Tribulation` *(30 chars)*
  - `lore_vi`: `Phá đan thành anh tất chiêu hai đợt tiểu kiếp khảo nghiệm gân cốt và đạo tâm. Qua kiếp thì nguyên anh vững chắc; bại nửa chừng tất thân tử đạo tiêu.` *(147 chars)*
  - `lore_en`: `Shattering the core to birth a Nascent Soul draws two tribulation waves testing bone and Dao Heart. Survival seals the new realm; any defeat ends the life.` *(155 chars)*

### 5.5 `tempered_buff.label`
- **BAD:**
  - `vi`: `Thiên Kiếp tôi luyện (Tribulation-Tempered) [60W]` *(inline bilingual + raw W bracket — P0)*
  - `en`: `Tribulation-Tempered Buff (+60W)` *(RPG word `Buff` + raw W — P0)*
- **GOLD:**
  - Step 1: `vi` `Tiểu Kiếp Tôi Luyện` *(19 chars)* / `en` `Minor Tribulation-Tempered` *(26 chars)*
  - Step 2: `vi` `Thiên Kiếp Tôi Luyện` *(20 chars)* / `en` `Tribulation-Tempered` *(20 chars)*

### 5.6 `reward.label`
- **BAD:**
  - `vi`: `Lôi Kích Mộc x3 (Lightning-Struck Wood)` *(inline bilingual + ASCII `x` — P0)*
  - `en`: `Lôi Kích Mộc x3` *(bare untranslated HV + ASCII `x` — P0)*
- **GOLD:**
  - `qty == 3`: `vi` `Lôi Kích Mộc ×3` *(15 chars)* / `en` `Lightning-Struck Wood ×3` *(24 chars)*
  - `qty == 1`: `vi` `Đạo Ấn` *(6 chars)* / `en` `Dao Seal` *(8 chars)*

---

## 6. Wave 2/3 Severity Grading (`0 P0 / 0 P1` Mandatory for Approval)

Every Wave 2 staging pack (`pack_step1_na_bosses.json`, `pack_step2_ht_bosses.json`) and merged L10n overlay MUST reach **`0 P0 / 0 P1`** before `@tk-critic-prose` signs **`APPROVED`**:

- **P0 (Auto-VETO — blocks merge immediately):**
  1. Any `lint_glossary.py:check_text_rules(..., check_c6_c8=True)` violation (C1–C10, including `Kim Đan`, bare `chân truyền`, unaccented Hán-Việt, raw `snake_case` IDs, or square-bracket glosses).
  2. Encoding / format defect: non-NFC UTF-8, Hanzi/CJK characters in `vi`/`en`, mojibake, emojis, `{tokens}`, `%s`/`%d`, BBCode/Markdown, control chars/newlines, empty field, `vi == en`, inline mixed bilingual string (`"A (B)"` mixing VI & EN), untranslated English in `vi`, or bare Hán-Việt realms in `en`.
  3. Length bound violation outside §1 table (boss `name`, `lore`, `tactical_note`; step `name`, `lore`/`desc`; `tempered_buff.label`; `reward.label`).
  4. Any §2 ban: novel IP, modern/industrial/sci-fi term, Western-RPG/MMO term, simile (`tựa`, `tựa hồ`, `như thể`, `giống như`, `like a`, `like an`, `as if`, `as though`), `!`, hype/melodrama, title echo in `lore`, Act VIII cliché, spatial/terrain fight hallucination in `tactical_note`, or UK English spelling.
  5. Any VI ↔ EN parity failure (dropped/hallucinated clause, mismatched element/realm/wave-count/image/counterplay) or factual mismatch against the boss's real JSON (`main_kind`, `resist`, `arts`, `build.effects`, `reward.template`/`qty`).
  6. `reward.label` mismatch against live `assets/data/l10n/{vi,en}/` canonical item names, ASCII `xN` instead of `×N`, or spurious `×1` suffix.
- **P1 (Must-Fix before approval):**
  1. Translationese, passive VI calques (`được ... bởi`, `một cách ...`), or stiff EN prose.
  2. `lore` that merely paraphrases `tactical_note` (or leaks raw stat percentages into `lore`), or `tactical_note` too vague to guide pre-commit preparation (*"Be careful and prepare well"*).
  3. Stock/template openers (`Tương truyền...`, `Legend says...`, `This tribulation...`) or within-step repetition (Jaccard token overlap `>= 0.50` across bosses in the same step, or `>= 3` bosses sharing the same 3-word opener or identical elemental imagery).
  4. Half-translated canon proper nouns (`Lạc Hà Sect` instead of `Lạc Hà Tông`) or inconsistent Title Case across boss names / step names / buff labels.
- **P2 (Advisory Polish):** Minor cadence, rhythm, or sonic sharpening once all P0/P1 gates are green.

---

## 7. Exact Automated Guardrails for `@tk-merger` (`check_act11_tribulation.py`)

To make Wave 2–4 verification deterministic and fast, `tools/design/world/check_act11_tribulation.py` should enforce these prose/L10n checks (in addition to structural/lint/reward/art checks):

1. **Encoding & Hygiene:** `unicodedata.normalize("NFC", s) == s`, zero `[\u4e00-\u9fff\u3400-\u4dbf]`, zero `[\r\n\t]`, zero `{[^}]+}`, zero `%(?:\([a-z_]+\))?[sdif]`, zero `\[/?(?:b|i|u|color|url)\b`, zero `!`, zero leading/trailing or double spaces, zero `vi == en`.
2. **Inline Bilingual Mix Guard:** Flag any `name_vi`/`name_en`/`label_vi`/`label_en` containing `\(.*[A-Za-z]{3,}.*\)` inside `vi` or `\([^)]*[àáảãạăắằẳẵặâấầẩẫậđèéẻẽẹêếềểễệìíỉĩịòóỏõọôốồổỗộơớờởỡợùúủũụưứừửữựỳýỷỹỵ][^)]*\)` inside `en`.
3. **Glossary CI Gate:** Call `tools/l10n/lint_glossary.py:check_text_rules(text, loc, exemptions, check_c6_c8=True)` on every `vi` and `en` field (expect `0` violations).
4. **Length Bounds:** Enforce exact §1 min/max bounds for `boss.name`, `boss.lore`, `boss.tactical_note`, `step.name`, `step.lore`/`desc`, `tempered_buff.label`, and `reward.label`.
5. **Regex Banlists (Case-Insensitive, Word-Bounded):**
   - **Novel IP:** `hàn\s+lập|thanh\s+trúc|thiên\s+nam|loạn\s+tinh\s+hải|phệ\s+kim\s+trùng|chưởng\s+thiên\s+bình|hư\s+thiên\s+đỉnh|tịch\s+tà\s+thần\s+lôi|phong\s+lôi\s+sí|đại\s+diễn\s+quyết|phạm\s+thánh|huyết\s+sắc\s+cấm\s+địa|lạc\s+vân\s+tông|hợp\s+hoan\s+tông|vạn\s+niên\s+linh\s+nhũ|cửu\s+khúc\s+linh\s+sâm|vương\s+lâm|mạnh\s+hạo|tiêu\s+viêm|thạch\s+hạo`
   - **Modern/Sci-Fi EN:** `\b(?:overdrive|geothermal|high-voltage|voltage|amperage|watt|circuit|short-circuit|plasma|electromagnetic|emp|laser|microwave|radar|sonar|frequency|kinetic|thermal|thermodynamic|pressuri[sz]ed|pressure|calibrat\w+|overload|overclock|battery|capacitor|static\s+charge|chemical|acidic?|radiation|radioactive|nuclear|missile|artillery|audit\w*|budget|clinic|canteen|laboratory|molecule|synthetic|dosage|metabolism|valve|kerosene)\b`
   - **Modern/Sci-Fi VI:** `(?:quá\s+tải|địa\s+nhiệt|điện\s+áp|cao\s+áp|hiệu\s+điện\s+thế|mạch\s+điện|đoản\s+mạch|tĩnh\s+điện|dòng\s+điện|xung\s+điện|từ\s+trường|tần\s+số|động\s+năng|nhiệt\s+năng|áp\s+lực|áp\s+suất|hiệu\s+chuẩn|h[oó]a\s+chất|axit|phóng\s+xạ|hạt\s+nhân|tên\s+lửa|kiểm\s+toán|ngân\s+sách|phòng\s+khám|căn[g]?\s+tin|phòng\s+thí\s+nghiệm|h[oó]a\s+học|liều\s+lượng|dầu\s+h[oỏ]a|bi\s+đông)`
   - **RPG/Gamey EN:** `\b(?:dps|aoe|tank(?:ing|y)?|debuffs?|buffs?|procs?|proccing|meta|cooldowns?|mana|hp|mp|atk|def|crit\s+rate|stat\s+boost|stat\s+stick|burst\s+window|nuke|one-?shot|glass\s+cannon|kit(?:e|ing)|aggro|rng|enchant\w*|reagent|health\s+potion|mana\s+potion|healing\s+potion|boss\s+fight|enrage\s+timer|min-?max)\b`
   - **RPG/Gamey VI:** `(?:\bdps\b|\baoe\b|\btank\b|\bdebuff\b|\bbuff\b|\bproc\b|\bmeta\b|hồi\s+chiêu|bình\s+máu|bình\s+mana|cày\s+cuốc|đánh\s+trùm)`
   - **Simile VI:** `(?<!\w)(?:tựa(?:\s+hồ)?|như\s+thể|giống\s+như(?:\s+thể)?|như\s+muốn)(?!\w)`
   - **Simile EN:** `\b(?:like\s+an?|as\s+if|as\s+though|resembling\s+an?)\b`
   - **Hype EN:** `\b(?:legendary|devastating|unstoppable|terrifying|almighty|supreme|godlike|earth-shattering|unmatched|fearsome|mythic|epic|miraculous|ultimate|insane|overpowered|peerless|cataclysmic|apocalyptic)\b`
   - **Hype VI:** `(?:vô\s+địch|vô\s+song|kinh\s+thiên\s+động\s+địa|tuyệt\s+thế|bá\s+đạo|thần\s+kỳ|kinh\s+khủng|khủng\s+khiếp|nghịch\s+thiên|chấn\s+động\s+thiên\s+địa|huyền\s+thoại|tối\s+thượng|siêu\s+phàm|hủy\s+thiên\s+diệt\s+địa)`
   - **UK Spelling EN:** `\b(?:defence|offence|armour|vapour|flavour|colour|grey|centre|stabilis\w+|catalys\w+|sulphur|catalogue|mould|honour|vigour|rumour|savour)\b`
   - **Bare Hán-Việt Realm in EN:** `\b(?:Luyện\s+Khí|Trúc\s+Cơ|Kết\s+Đan|Kim\s+Đan|Nguyên\s+Anh|Hóa\s+Thần)\b`
   - **Spatial/Environment Hallucination in `tactical_note`:** `\b(?:keep\s+distance|kite|flank|melee\s+range|close\s+the\s+gap|step\s+back|high\s+ground|standing\s+on|terrain|biome|weather)\b` / `(?:giữ\s+khoảng\s+cách|áp\s+sát\s+tầm\s+gần|địa\s+hình|thời\s+tiết)`
6. **Title Echo & Repetition:** Reject `boss.name_vi` inside `boss.lore_vi` or `boss.name_en` inside `boss.lore_en` (case-insensitive); flag pairwise Jaccard overlap `>= 0.50` across `lore` within the same step.
7. **Reward Label Truth Check:** Verify `reward.label_vi` and `reward.label_en` against the canonical localized item name loaded from `assets/data/l10n/{vi,en}/` + exact ` ×{qty}` when `qty > 1` (and no `×1` or ASCII `x` when `qty == 1` or `> 1`).
