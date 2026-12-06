# Act IX Mandatory VI/EN Prose & Glossary Standard (`RUBRIC_PROSE_LORE.md`)

**Authority:** `@a9-critic-prose` (VI/EN Micro-Fiction, Cadence & Glossary Gate) — **VETO power** over Wave 1 Calibration Pilot (`100` entries) and Wave 2–3 batches (`1,569` entries; `3,138` VI/EN strings across `items_named`, `items_cong_phap`, `combat_library`).

---

## 1. Tooltip Micro-Fiction Format (Hard Engine & UI Gate)

Lore renders directly beneath the bilingual title in 1280×720 tooltips and detail panes.

- **Length & Rhythm:** **1–2 crisp sentences.** Target **`55–220` chars** in VI and **`55–240` chars** in EN (validator hard floor `45`, **hard ceiling `260` chars** — anything above clips or bloats tooltips).
- **Zero Title Echo (Auto-VETO):** Never open by repeating the item/technique/art's full name (*"Edge-Hiding Robe is a robe that..."* / *"Tàng Nhận Đạo Bào là chiếc đạo bào..."*). Drop straight into the maker, scar, smell, ledger stamp, or practitioner's habit.
- **Plain Prose Only:** Zero `{tokens}`, zero BBCode/Markdown, zero newlines or leading/trailing spaces, zero `lore_vi == lore_en`, UTF-8 **NFC** only.

---

## 2. Strict *Phàm Nhân Tu Tiên* Register

*Vạn Cổ Trường Sinh* is resource-scarce, unsentimental, and long-memoried. Weight comes from chipped lacquer, kiln ash, cold iron, ration tallies, and quiet prices—never destiny speeches.

- **Zero Exclamation Marks (`!`)** in VI or EN.
- **Zero Hype Adjectives / Melodrama (Auto-VETO):**
  - **EN:** `legendary`, `devastating`, `unstoppable`, `terrifying`, `almighty`, `supreme`, `godlike`, `earth-shattering`, `unmatched`, `fearsome`, `mythic`, `epic`.
  - **VI:** `vô địch`, `kinh thiên động địa`, `tuyệt thế`, `bá đạo`, `thần kỳ`, `kinh khủng`, `khủng khiếp`, `nghịch thiên`, `chấn động thiên địa`, `huyền thoại`.
- **Zero Modern / Industrial / Anachronistic Terms (Auto-VETO):**
  - **EN:** `acid`, `calibration`/`calibrate`, `pressure`, `checkpoint`, `pharmacy`, `credit line`, `whistleblower`, `censor-agent`, `industrial`, `chemical`, `audit`, `invoice`, `valve`, `voltage`, `static charge`, `retire` (use `withdraw`/`step down`).
  - **VI:** `công nghiệp`, `hóa chất`, `axit`, `hóa đơn`, `kiểm toán`, `tích điện`, `van` (valve), `sụt áp`, `tụt áp`, `áp lực`, `hiệu chuẩn`, `về hưu`, `nhà thuốc tây`.
- **Zero Act VIII Cliché Crutches & Translationese (Auto-VETO):**
  - Banned crutches: `ngọc giản` / `jade slip`, `khẽ gật đầu` / `nods slightly`/`nods warmly`, `cười lạnh` / `cold smile`, `khóe môi`, `mắt lóe hàn quang`, `siết chặt`, `trầm mặc hồi lâu`, `"cannot help but..."`, `"let out a cold snort"`, `"as if..."` simile chains, and theme-lecturing (*"khiến người đời hiểu ra rằng..."* / *"a reminder that..."*).
- **Bilingual Literary Parity:**
  - **VI (Primary Voice):** Anchor physical wear and action in sharp *thuần Việt* (`vết mẻ`, `khói muội`, `lạnh buốt cổ tay`, `bạc phếch`); reserve *Hán-Việt* for cultivation craft, lineage, and institutions (`tông quy`, `khí đạo`, `linh văn`, `tán tu`). Cut passive calques (`"được rèn bởi..."`) and filler adverbs (`"một cách lạnh lùng"`).
  - **EN (Co-Authored Counterpart):** Spare verbs, concrete nouns, dry understatement—never a word-for-word gloss of VI and never purple prose.

---

## 3. Glossary C1–C10, Proper Nouns & Factual Parity

Every string must pass `tools/l10n/lint_glossary.py` and `tools/design/world/check_act9_lore.py` with **0 violations**:

| Rule | Mandatory Standard | Forbidden (Auto-VETO) |
|---|---|---|
| **C1** | Reserve `Luyện Khí` strictly for Realm 0 (*Qi Refining*). Artifact craft uses `luyện bảo` / `luyện chế` / `khí đạo` (EN: `artifact refining` / `forging`). | `chợ luyện khí`, `luyện khí sư`, `nghề luyện khí` |
| **C2** | Realm 2 is **`Kết Đan`** / **`Core Formation`**. | `Kim Đan` |
| **C3** | Skill tree is **`Đạo Đồ`** (body meridians lowercase `kinh mạch` / `meridians` only). | `Kinh Mạch Đồ`, `Meridian Map`, `Kinh Mạch points` |
| **C4** | Root reservoir is **`Đạo Nguyên`** / **`Dao Source`**. | `Đan Điền`, `Dao Origin`, non-exempt `Khởi Nguyên` |
| **C5** | Hidden domains are **`Bí Cảnh`** / **`Secret Domain`**. | `secret realm` |
| **C6** | In technique lore, use `chương`, `thiên`, `đoạn`, or `tầng công pháp` (`stanza`, `chapter`, `technique layer`). | Ambiguous bare `tầng` / `layer` next to `công pháp` / `technique` / `manual` |
| **C7** | Keep `cơ duyên` (*Fortuitous Encounter*) distinct from `kỳ ngộ` (*Lucky Encounter*). | Cross-mapping `cơ duyên` ↔ `Lucky` or `kỳ ngộ` ↔ `Fortuitous` |
| **C8** | **Overlay trap:** `lint_glossary.py` flags `chân truyền` / `chan_truyen` without a `.po` `msgctxt` (`sect_rank` / `item_provenance`), which JSON overlays lack. Avoid bare `chân truyền` in lore—use `nội truyền`, `đích truyền`, `tông truyền`, `bí truyền` (`inner-lineage`, `direct-lineage`, `sealed-lineage`). | Bare `chân truyền` in Tier-2 lore overlays |
| **C9** | Full Vietnamese diacritics on all Hán-Việt; `tu vi` is the sole valid unaccented form. | `huyet`, `linh luc`, `khi huyet`, `linh thach`, `tho nguyen`, `tam ma`, raw `snake_case` IDs |
| **C10** | Parentheses `English (Hán-Việt)` if glossing (usually omit in lore). | Square brackets `English [Hán-Việt]` |

- **EN Realms:** Canonical English ONLY—`Qi Refining`, `Foundation Establishment`, `Core Formation`, `Nascent Soul`, `Deity Transformation`. Never bare Hán-Việt realms in EN.
- **Currency:** Always **`spirit stones`** (`linh thạch`) in cultivator commerce—never `silver`, `gold`, or `coins`.
- **Consistent Hán-Việt Proper Nouns in VI & EN:** `Hàn Tân`, `Phượng Minh Cung` (not Tông), `Lạc Hà Tông`, `Băng Tâm Các`, `Thiên Xu Tông`, `Tùng Đào Cung`, `Thúy Vi Tông`, `Thính Vũ Lâu`, `Thanh Lô`, `Vân Khởi Quán` (Daoist, not Buddhist), `Thái Nhất Phong`. Never half-translate (`"Phượng Minh Palace"`, `"Lạc Hà Sect"`).
- **Encoding:** Zero Hanzi/CJK characters, zero `%s`/`%d` printf specifiers.
- **1:1 VI/EN Factual & Numeric Parity:** Years, counts, durations, elements, materials, and sect/place names MUST match identically across VI and EN. No dropping a date in EN or changing *three winters* to *two years*.

---

## 4. Six Bad-vs-Gold VI/EN Benchmarks

### Named Gear 1 — Rustic / Low-Grade Robe (`blade-edge-hiding-robe`, Grade 2)
- **BAD (VI):** Tàng Nhận Đạo Bào là chiếc đạo bào tuyệt thế được rèn ở chợ luyện khí, tăng né tránh và kháng lửa cực mạnh!
- **BAD (EN):** Edge-Hiding Robe is a legendary robe from a weapon-refining checkpoint that increases evasion and stops fire under high pressure!
  - *Why VETO:* Repeats full title, stat-parrots, `!`, hype (`tuyệt thế`/`legendary`), C1 (`chợ luyện khí`), modernisms (`checkpoint`/`pressure`), VI/EN drift.
- **GOLD (VI):** Đường khâu mép tay cố tình chừa một lóng vải thô để giấu mũi phi châm gỉ, bán theo bó ở các sạp tán tu vùng biên. Mặc qua ba mùa sương muối, lớp dầu trẩu bong dần nhưng nếp áo vẫn không sột soạt khi rút thép. *(208 chars)*
- **GOLD (EN):** One finger-joint of coarse lining is left loose at each cuff to hide a rusted needle, sold in bundles at border rogue stalls. Three frosts strip the tung oil, yet the sleeve still slides silent over steel. *(205 chars)*

### Named Gear 2 — High-Grade Sect Sword (`blade-rain-calling-sword`, Grade 3)
- **BAD (VI):** Hoán Vũ Phi Kiếm là bảo kiếm vô địch của trưởng lão Kim Đan, xuất chiêu kinh thiên động địa khiến địch nhân khiếp sợ!
- **BAD (EN):** Rain-Calling Flying Sword is a devastating sword of a Kim Đan elder that triggers Sword Rain for terrifying damage!
  - *Why VETO:* Title echo, hype (`vô địch`, `kinh thiên động địa`, `devastating`, `terrifying`), C2 (`Kim Đan`), bare HV realm in EN, stat-parroting, `!`.
- **GOLD (VI):** Sống kiếm khoan bảy lỗ nhỏ hứng sương đêm; khi kiếm khí đi qua, hơi ẩm rỉ thành màn mưa mỏng lạnh buốt gáy. Mỗi lần xuất vỏ, kiếm tu phải lau khô bằng tro vỏ trấu trước lúc trời sáng kẻo rãnh khí bị gỉ mờ. *(205 chars)*
- **GOLD (EN):** Seven pinholes along the spine drink night dew, bleeding a chill veil of mist whenever sword qi runs the fuller. Owners wipe the groove with husk ash before dawn, or rust quietly chokes the channels. *(199 chars)*

### Cultivation Technique 1 — Common *Hoàng* Manual (`warm-hearth-breath`, Tier 0)
- **BAD (VI):** Noãn Táo Thổ Nạp Pháp là một môn công pháp Hoàng giai chép trên ngọc giản, giúp tụ linh khí vào Đan Điền ổn định như hiệu chuẩn lò công nghiệp.
- **BAD (EN):** Warm Hearth Breathing is a Huang-tier jade slip manual that calibrates your Dan Tian like an industrial stove to boost qi regen.
  - *Why VETO:* Title echo, cliché (`ngọc giản`/`jade slip`), C4 (`Đan Điền`), modernism (`hiệu chuẩn`/`công nghiệp`/`calibrates`/`industrial`), stat-parroting, bare HV tier in EN.
- **GOLD (VI):** Chép lại từ nhịp thở của thợ đốt than xứ bắc, bản giấy dầu này thường đổi lấy ba viên linh thạch hạ phẩm ở chợ sớm. Không mở được đường lớn, nhưng đủ giữ ấm phổi qua mùa đông khắc nghiệt trên núi đá. *(199 chars)*
- **GOLD (EN):** Adapted from northern charcoal-burners' breathing, this oil-paper pamphlet trades for three low-grade spirit stones at dawn markets. It opens no grand road, only keeps a cultivator's lungs thawed through mountain winters. *(221 chars)*

### Cultivation Technique 2 — Apex *Thiên* Canon (`stilled-hour-sutra`, Tier 3)
- **BAD (VI):** Đình Thời Kinh là chân truyền bí điển vô song của cao thủ Hóa Thần trong bí cảnh xưa, chỉ cần luyện tới tầng 15 là dừng được thời gian!
- **BAD (EN):** Stilled Hour Sutra is an unstoppable Hóa Thần scripture from an ancient secret realm; reach layer 15 to freeze time!
  - *Why VETO:* Title echo, C8 (`chân truyền`), C5 (`secret realm`), C6 bare `tầng`/`layer`, bare HV realm in EN (`Hóa Thần`), hype (`vô song`/`unstoppable`), `!`.
- **GOLD (VI):** Bản khắc thẻ đồng không ghi tên người soạn, chỉ dặn cuối chương đừng hành công khi chuông canh đổ. Hai tu sĩ Kết Đan từng cố đọc liền một hơi đều bước ra khỏi thạch thất với mái tóc bạc trắng. *(192 chars)*
- **GOLD (EN):** The bronze-tablet copy names no author, warning only in its closing chapter never to circulate it while watch-bells strike. Two Core Formation cultivators who read it in one sitting left the stone chamber white-haired. *(218 chars)*

### Combat Art 1 — Pragmatic Outer-Court Strike (`broad-saber-sweep`, Common)
- **BAD (VI):** Khoan Đao Tảo là chiêu thức gây sát thương vật lý mạnh mẽ, áp lực lớn khiến kẻ địch không kịp trở tay!
- **BAD (EN):** Broad Saber Sweep is a terrifying attack art applying heavy pressure and dealing high physical damage on a short cooldown!
  - *Why VETO:* Title echo, stat-parroting (`cooldown`, damage), modernism (`áp lực`/`pressure`), hype (`terrifying`), `!`.
- **GOLD (VI):** Nhát quét ngang tầm thắt lưng mà đệ tử ngoại môn tập trên bãi sỏi trước khi đủ linh thạch đổi phi kiếm. Thế đao nặng và lộ sơ hở ở vai trái, nhưng một khi đã vung hết tầm thì khó có bộ pháp nào chen vào kịp. *(207 chars)*
- **GOLD (EN):** A waist-high sweep outer disciples drill on gravel yards before they can afford a flying sword. It leaves the left shoulder open, yet once the heavy arc commits, few footwork forms slip inside its reach. *(203 chars)*

### Combat Art 2 — Ancient Esoteric Art (`autumn-comes`, Authored)
- **BAD (VI):** Thu Lai là tuyệt chiêu thần kỳ của người xưa, triệu hồi linh hồn chém nát tâm thần địch nhân và làm chậm đồng hồ chiến đấu!
- **BAD (EN):** Autumn Comes is a mythic secret art that summons ghosts to shatter enemy soul bars and stop their clock!
  - *Why VETO:* Title echo, hype (`thần kỳ`/`mythic`), stat-parroting (`soul bars`, `stop their clock`), `!`, generic RPG filler.
- **GOLD (VI):** Không có khẩu quyết mở đầu; người thi triển chỉ nín thở đúng hai nhịp đợi chiếc lá khô chạm đáy giếng cạn. Trong khoảnh khắc im lìm ấy, gió thu năm 803 từ Chiết Kích Nguyên dội ngược vào tai kẻ đối diện. *(203 chars)*
- **GOLD (EN):** No opening chant accompanies the gesture; the caster holds two dry breaths until a dead leaf touches a dry well. In that hush, the Year 803 autumn wind of Chiết Kích Nguyên washes backward into the foe's ears. *(209 chars)*

---

## 5. Wave 1–3 Prose Gate VETO Checklist

Every pilot (`100`) and production batch (`b1`/`b2`) is rejected with exact `(id, locale, rule)` citations if ANY item fails:
1. **Budget & Shape:** VI `55–220` chars (hard `45..260`), EN `55–240` chars (hard `45..260`), 1–2 sentences, zero title echo, plain NFC text.
2. **Register Purity:** Zero `!`, zero hype adjectives, zero modern/industrial terms, zero Act VIII cliché crutches.
3. **Glossary & Canon Hygiene:** Zero C1–C10 errors (including avoiding bare `chân truyền` under C8), canonical EN realms, `spirit stones` currency, verified Hán-Việt proper nouns, zero Hanzi/printf/tokens.
4. **Cadence & Literary Parity:** Natural *thuần Việt × Hán-Việt* VI; lean, non-calque EN; **1:1 numeric, temporal, material, and sect-name parity** between VI and EN.
