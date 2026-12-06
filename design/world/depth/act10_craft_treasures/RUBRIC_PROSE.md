# Act X Mandatory VI/EN Prose, Register & L10n Parity Gate (`RUBRIC_PROSE.md`)

**Authority:** `@a10-critic-prose` (Literary Critic #2 — VI/EN Prose, Hán-Việt Purity, Glossary & Parity)
**Scope:** 1 of 4 mandatory approval gates (with **VETO power**) over all 4 Act X staging packs (`59` new entries across `items_herbs`, `items_recipes`, `crafting_formations`, `items_treasures`) **plus** the existing-entry bilingual polish block (`29` live entries).

---

## 1. Bilingual Field Contract (`vi` & `en`)

Every Act X entry (and every polished existing entry) MUST supply complete, paired `vi` and `en` fields in UTF-8 **NFC**, plain text only (zero `{tokens}`, zero BBCode/Markdown, zero `%s`/`%d` printf specifiers, zero newlines/tabs, zero leading/trailing whitespace, zero `vi == en` duplicates, zero CJK/Hanzi leaks).

| Field | `vi` Target & Hard Bounds | `en` Target & Hard Bounds | Role & Voice |
|---|---|---|---|
| **`name`** | Classical Hán-Việt compound (2–5 syllables), full Vietnamese diacritics, Title Case | Crisp, evocative classical xianxia English (Title Case; hyphenated compound modifiers) | Matches existing domain conventions (see §2) |
| **`desc`** | **`<= 140` chars** (hard ceiling) | **`<= 150` chars** (hard ceiling) | Concise, accurate mechanical/functional tooltip — exact realm, stat, use cap, element, or home/always scope; zero flavor bloat |
| **`lore`** | **`80..220` chars** (hard floor `80`, hard ceiling `220`) | **`90..240` chars** (hard floor `90`, hard ceiling `240`) | 1–2 crisp sentences of Act-IX-grade provenance/craft micro-fiction; physical texture, harvest/kiln/array habit, or world-grounded lineage; **never** repeats `desc` or full `name` |

> **Hard Non-Duplication Rule (`desc` vs `lore`):** `desc` carries the rules and numbers; `lore` carries sensory craft, provenance, price, or habit. Never restate `+X%`, `max_uses`, cooldowns, or raw stat lines inside `lore`.

---

## 2. Domain Naming Conventions (`name` & `desc`)

Keep every new entry 100% consistent with the existing live overlays under `assets/data/l10n/{vi,en}/`:

1. **Spirit Herbs (`items_herbs`):**
   - **VI `name`:** Pure Hán-Việt botanical compound ending in classical flora roots (`Thảo`, `Liên`, `Chi`, `Sâm`, `Đằng`, `Quả`, `Hoa`, `Diệp`, `Mộc`, `Tâm`, `Căn`, `Lộ`, `Nha`, `Lan`, `Trúc`, `Huyết`, `Tủy`). E.g. `Ngưng Khí Thảo`, `Thanh Tâm Liên`, `Hỏa Linh Chi`, `Kim Tủy Quả`.
   - **EN `name`:** Hyphenated descriptive modifier + clean English botanical noun (`Qi-Condensing Grass`, `Clear-Heart Lotus`, `Golden-Marrow Fruit`, `Crimson-Blood Vine`) or clean 2–3 word compound (`Fire Spirit Mushroom`). Never leave untranslated pinyin/Hán-Việt flora nouns (`lingzhi` -> `Spirit Mushroom` or `Ganoderma`; never `Thao`/`Sam` in EN).
   - **`desc`:** Element(s), maturity age, and primary medicinal/alchemical use (no dev notes, no raw `snake_case`, canonical EN element & realm names).
2. **Alchemy Pills (`items_recipes`):**
   - **VI `name`:** Pure Hán-Việt elixir name ending in `Đan` (or classical `Hoàn` / `Tán` / `Dịch` / `Lộ` where fitting, predominantly `Đan`). E.g. `Tụ Khí Đan`, `Thanh Độc Đan`, `Tẩy Tủy Đan`, `Diên Thọ Đan`.
   - **EN `name`:** Hyphenated or crisp 2–3 word compound ending in `Pill` / `Elixir` / `Pellet` (`Qi-Gathering Pill`, `Core-Condensing Pill`, `Marrow-Cleansing Pill`, `Longevity Pill`).
   - **`desc`:** Exact cultivation realm (for `tu_vi`/`breakthrough`), exact canonical stat/effect, toxicity profile (when relevant), and exact per-life cap (`tối đa N lần mỗi đời` ↔ `N uses per life` / `once per life`) matching base JSON numbers 1:1.
3. **Cave Abode Formations (`crafting_formations`):**
   - **VI `name`:** Pure Hán-Việt array name ending in `Trận` (e.g. `Tụ Linh Trận`, `Thanh Mộc Trận`, `Hộ Sơn Trận`).
   - **EN `name`:** Hyphenated/evocative modifier + `Array` (consistent with `Spirit-Gathering Array`, `Verdant-Wood Array`, `Mountain-Guarding Array`; use `Array` consistently on abode formations so they stay distinct from combat formation diagrams).
   - **`desc`:** Clearly state the abode role, the exact canonical stat lever boosted per level (per `assets/data/l10n/{vi,en}/character_stat_labels.json`), and whether it applies at home (`khi ở động phủ` / `while at home`) or always (`luôn hiệu lực` / `always active`).
4. **Heavenly Treasures (`items_treasures`):**
   - **VI `name`:** Evocative classical Hán-Việt compound (`Linh Căn Quả`, `Đạo Ấn`, `Đạo Giản`, `...Lộ`, `...Trà`, `...Tâm`, `...Tinh`, `...Tủy`, `...Lô`, `...Hạch`).
   - **EN `name`:** Grounded, stately English treasure name (`Spiritual Root Fruit`, `Dao Seal`, `Dao Comprehension Slip`) — poetic without RPG hype.
   - **`desc`:** Clearly state one-time use / per-life cap and exact mechanical turning point using canonical glossary terms (`Đạo Đồ` stays `Đạo Đồ` in EN per `glossary.json` Tier 1a; `Spiritual Root` / `linh căn`; `Pill Toxicity` / `đan độc`; `Heart Demon` / `tâm ma`).

---

## 3. Strict *Phàm Nhân Tu Tiên* Register & Auto-VETO Bans

*A Thousand Dao* (*Vạn Cổ Trường Sinh*) is resource-scarce, tactile, and unsentimental. Authority comes from kiln ash, root-rot, horn knives, chipped glaze, lamp-soot, and quiet costs — never melodrama or RPG jargon.

### Mandatory Zero-Tolerance Bans (`name`, `desc`, and `lore`)
1. **Zero Title Echo in `lore` (Auto-VETO):** Never open `lore` by repeating the entry's full `name` (*"Hoàng Long Đan là viên đan..."* / *"Yellow Dragon Pill is a pill that..."*). Enter immediately via harvest method, furnace heat, stone pillar placement, lineage habit, or physical trace.
2. **Zero Exclamation Marks (`!`)** anywhere in VI or EN.
3. **Zero Hype Adjectives / Melodrama (Auto-VETO):**
   - **EN:** `legendary`, `devastating`, `unstoppable`, `terrifying`, `almighty`, `supreme`, `godlike`, `earth-shattering`, `unmatched`, `fearsome`, `mythic`, `epic`, `miraculous`, `ultimate`, `insane`, `overpowered`, `peerless`.
   - **VI:** `vô địch`, `vô song`, `kinh thiên động địa`, `tuyệt thế`, `bá đạo`, `thần kỳ`, `kinh khủng`, `khủng khiếp`, `nghịch thiên`, `chấn động thiên địa`, `huyền thoại`, `tối thượng`, `siêu phàm`.
4. **Zero Modern / Industrial / Anachronistic Terms (Auto-VETO):**
   - **EN:** `audit` (`audits`/`audited`/`auditing`), `clinic`, `canteen`, `budget`, `missile`, `acid`/`acidic`, `calibrate`/`calibration`, `pressure`/`pressurized`, `checkpoint`, `pharmacy`/`pharmacist`, `whistleblower`, `credit line`, `censor-agent`, `industrial`, `chemical`, `invoice`, `valve`, `voltage`, `static charge`, `battery`, `laboratory`/`lab`, `dosage`/`dose` (prefer `draught`/`pill`/`measure`), `supplement`, `metabolism`, `molecule`/`molecular`, `synthetic`, `retire` (use `withdraw`/`step down`), `kerosene`, `flask` is fine only as earthen/jade/gourd vessel (avoid modern `beaker`/`vial-rack`/`thermos`).
   - **VI:** `dầu hỏa`/`dầu hoả`, `bi đông`, `phòng khám`, `căng tin`/`căn tin`, `ngân sách`, `tên lửa`, `kiểm toán`, `công nghiệp`, `hóa chất`/`hoá chất`, `axit`, `hóa đơn`/`hoá đơn`, `hiệu chuẩn`, `áp lực`, `tụt áp`, `sụt áp`, `tích điện`, `về hưu`, `nhà thuốc tây`, `phòng thí nghiệm`, `hóa học`, `liều lượng` (prefer `phân lượng`/`dược lực`), `van` (valve — only valid inside `van xin`/`van lạy`/`van nài`/`van vỉ`).
5. **Zero Western RPG / Gamey Calques (Auto-VETO):**
   - **EN:** `mana`, `mana potion`, `health potion`, `healing potion`, `buff`, `debuff`, `cooldown`, `DPS`, `HP`, `MP`, `ATK`, `DEF`, `enchant`/`enchantment`, `reagent`, `alchemical reagent`, `item slot`, `RPG`, `stat boost`, `crit rate`, `farming` (in the RPG grind sense — use `tending`/`cultivating`).
   - **VI:** `bình máu`, `bình mana`, `hồi chiêu`, `cường hóa phép`, `ô trang bị` (in `lore`), `chỉ số` (in `lore`), `cày cuốc`.
6. **Zero Simile Crutches & Act VIII Clichés (Auto-VETO):**
   - **Simile Ban:** Zero `như thể`, `tựa hồ`, `như muốn`, `giống như thể` in VI; zero `as if`, `as though`, `like a ...` simile chains in EN `lore`. State the concrete sensory fact directly.
   - **Cliché Crutches:** Zero `ngọc giản` / `jade slip` in `lore` (physical `dao_slip` `desc` is the lone mechanical exception), zero `khẽ gật đầu` / `nods slightly` / `nods warmly`, `cười lạnh` / `cold smile`, `khóe môi`, `mắt lóe hàn quang`, `siết chặt`, `trầm mặc hồi lâu`, `cannot help but`, `a reminder that`, `khiến người đời hiểu ra rằng`.
   - **Template Openers (P1/WARN):** Do not open `lore` with `Tương truyền...` / `Legend says...` / `Said to be...` / `Viên đan này...` / `This pill...` / `Loài thảo dược này...` / `This herb...` / `Trận pháp này...` / `This array...` / `Bảo vật này...` / `This treasure...`.
7. **Zero Novel-IP Copying (Auto-VETO):**
   - Never copy copyrighted item/pill/herb/treasure names from *Phàm Nhân Tu Tiên* (RMJI), Er Gen, IET, or other webnovels (see `@a10-xianxia-expert`'s `XIANXIA_GUIDE.md` Auto-VETO list).
8. **Bilingual Literary Register:**
   - **VI (Primary Voice):** Ground physical labor, soil, flame, scent, and wear in crisp *thuần Việt* (`vết rạn`, `khói rơm`, `nhựa đắng`, `đá xanh`, `mùa sương muối`); reserve pure *Hán-Việt* for cultivation craft, alchemy, array theory, and sect lineages (`đan sư`, `linh điền`, `trận nhãn`, `động phủ`, `tán tu`, `tông quy`). Cut passive calques (`được luyện bởi...`, `được trồng ở...`) and filler adverbs (`một cách chậm rãi`).
   - **EN (Co-Authored Counterpart):** **US English spelling strictly** (`vapor`, `flavor`, `color`, `tempering`, `stabilize`, `center`, `ash-gray`, `defense`, `sulfur`, `catalog`, `mold`, `armor`, `practice` — NEVER UK `vapour`, `flavour`, `colour`, `stabilise`, `centre`, `grey`, `defence`, `sulphur`, `catalogue`, `mould`, `armour`). Lean active verbs, concrete nouns, dry understatement — never literal translationese.

---

## 4. Strict Glossary (C1–C10), US Spelling & Encoding Gate

Every pack string (`name`, `desc`, `lore` in both `vi` and `en`) MUST pass `tools/l10n/lint_glossary.py:check_text_rules(..., check_c6_c8=True)` with **0 violations**:

| Rule | Mandatory Standard | Forbidden (Auto-VETO) |
|---|---|---|
| **C1** | Reserve `Luyện Khí` strictly for Realm 0 (*Qi Refining*). Artifact craft uses `Luyện Bảo` / `Luyện Chế` / `Khí Đạo` (EN: `Artifact Refining` / `Way of Artifacts`). | `chợ luyện khí`, `luyện khí sư`, `lò luyện khí`, `luyện khí success/level` |
| **C2** | Realm 2 is **`Kết Đan`** / **`Core Formation`**. | `Kim Đan`, `golden core` in player-facing text |
| **C3** | Skill tree is **`Đạo Đồ`** in BOTH VI and EN (`glossary.json` Tier 1a). Body meridians lowercase `kinh mạch` / `meridians` only. | `Kinh Mạch Đồ`, `Meridian Map`, `Kinh Mạch points` |
| **C4** | Root reservoir is **`Đạo Nguyên`** / **`Dao Source`**. | `Đan Điền`, `Dao Origin`, non-exempt `Khởi Nguyên` |
| **C5** | Hidden exploration domains are **`Bí Cảnh`** / **`Secret Domain`**. | `secret realm` / `Secret Realm` |
| **C6** | (`check_c6_c8=True`) Never leave bare `tầng` or `layer` in technique/dual-context strings without `tầng công pháp` / `technique layer`; in prose prefer `cảnh`, `bậc`, `tầng linh khí`, `chương`, or `thiên` to avoid triggering C6. | Ambiguous bare `tầng` / `layer` near `công pháp`/`technique`/`manual` |
| **C7** | Keep `cơ duyên` (*Fortuitous Encounter*) distinct from `kỳ ngộ` (*Lucky Encounter*). | Cross-mapping `cơ duyên` ↔ `Lucky` or `kỳ ngộ` ↔ `Fortuitous` |
| **C8** | (`check_c6_c8=True`) JSON overlays lack `.po` `msgctxt`, so **zero** bare `chân truyền` / `chan_truyen` allowed anywhere in Act X packs. Use `nội truyền`, `đích truyền`, `tông truyền`, `bí truyền` (`inner-lineage`, `direct-lineage`, `sealed-lineage`). | Any `chân truyền` / `chan_truyen` in Tier-2 JSON overlays |
| **C9** | Full Vietnamese diacritics on all Hán-Việt (`tu vi` is the sole permitted unaccented form). Zero raw `snake_case` IDs in display strings. | `huyet`, `linh luc`, `khi huyet`, `ngo tinh`, `can cot`, `dan doc`, `tam ma`, `linh thach`, `canh gioi`, `tho nguyen`, `than_hon`, `khi_van`, `dao_tam`, `mi_luc` |
| **C10** | Parentheses `English (Hán-Việt)` if ever glossing (normally omit glosses in tooltips/lore). | Square brackets `English [Hán-Việt]` |

### Canonical Term Lock (VI ↔ EN)
- **Realms (NEVER bare Hán-Việt realms in EN):**
  - `Luyện Khí` ↔ `Qi Refining`
  - `Trúc Cơ` ↔ `Foundation Establishment`
  - `Kết Đan` ↔ `Core Formation`
  - `Nguyên Anh` ↔ `Nascent Soul`
  - `Hóa Thần` ↔ `Deity Transformation`
- **Base & Variant Elements:** `Kim`↔`Metal`, `Mộc`↔`Wood`, `Thủy`↔`Water`, `Hỏa`↔`Fire`, `Thổ`↔`Earth`; `Băng`↔`Ice`, `Lôi`↔`Thunder`, `Phong`↔`Wind`, `Huyết`↔`Blood`, `Quang`↔`Light`, `Ám`↔`Darkness`, `Hư Không`↔`Void`, `Hỗn Độn`↔`Primordial Chaos` (`chaos` prose-case).
- **Core Stats & Cultivation Nouns (per `glossary.json` & `character_stat_labels`):**
  - `tu vi`↔`cultivation base`, `linh khí`↔`spiritual qi`, `linh lực`↔`Spiritual Power`, `khí huyết`↔`Vitality`, `thần thức`↔`Divine Sense`, `thọ nguyên`↔`Lifespan`, `đan độc`↔`Pill Toxicity`, `tâm ma`↔`Heart Demon`, `linh căn`↔`Spiritual Root`, `linh thạch`↔`spirit stones` (sole currency — **zero** silver/gold/coins in cultivator commerce!), `động phủ`↔`cave abode`, `linh điền`↔`spirit field`, `pháp bảo`↔`Magic Treasure`, `Đạo Đồ`↔`Đạo Đồ`.
  - **Innate Talents (`thiên phú`):** `Căn cốt`↔`Physique`, `Ngộ tính`↔`Comprehension`, `Thần hồn`↔`Soul Strength`, `Khí vận`↔`Fortune`, `Đạo tâm`↔`Dao Heart`, `Mị lực`↔`Presence`.
  - **Crafts:** `Luyện đan`↔`Alchemy`, `Luyện bảo`/`Khí Đạo`↔`Artifact Refining`/`Way of Artifacts`, `Trận pháp`↔`Formation`, `Phù lục`↔`Talisman`.
- **Proper Nouns (Regions, Sects, Figures):** Keep canonical Hán-Việt proper nouns **untranslated and identically diacriticked** in both VI and EN (e.g. `Thanh Lô`, `Phượng Minh Cung`, `Lạc Hà Tông`, `Băng Tâm Các`, `Thiên Xu Tông`, `Tùng Đào Cung`, `Thúy Vi Tông`, `Thính Vũ Lâu`, `Vân Khởi Quán` — never half-translate `"Thanh Lô Sect"` or `"Băng Tâm Pavilion"`). Cross-check every region, sect, date, and figure against `@a10-lore-advisor`'s `CANON_HOOKS.md`.
- **Encoding & CJK Hygiene:** UTF-8 **NFC** strictly; zero Hanzi/CJK (`[\u4e00-\u9fff\u3400-\u4dbf]`) in VI or EN; zero smart-quote mismatches or invisible control characters.

---

## 5. 1:1 VI ↔ EN Semantic & Numeric Parity

Every pair `(vi, en)` across `name`, `desc`, and `lore` is audited side-by-side:
1. **Exact Numeric & Temporal Parity:** Every number, year/maturity count, use cap, percentage, realm tier, and duration MUST match identically (`ba mươi năm` ↔ `30 years`; `sáu mươi năm` ↔ `sixty years`; `hai canh giờ` ↔ `two double-hours`; `tối đa 3 lần mỗi đời` ↔ `3 uses per life`). Never drop a cap in EN or change *three winters* into *two years*.
2. **Exact Proper Noun & Element Parity:** Every region, sect, landmark, historical figure, herb, and element named in VI MUST appear in EN (and vice versa) with exact spelling.
3. **Exact Craft-Detail Parity:** If VI specifies a horn knife, dry-straw flame, quartz hollow, or bluestone pillar, EN MUST carry that exact physical detail (never replace with a vague abstraction).

---

## 6. Mandatory Existing-Entry Bilingual Polish Backlog (`29` Live Entries)

Inspection of the live files under `assets/data/` and `assets/data/l10n/{vi,en}/` surfaced concrete pre-existing defects that Act X MUST resolve in the existing-entry polish block:

1. **`items_recipes` (`12` existing pills) — P0 Live Defect:**
   - `assets/data/l10n/vi/items_recipes.json`: **All 12 `desc` strings are currently untranslated English** (e.g. `"Gathers qi; small tu vi."`, `"Washes out đan độc."`, `"Trúc Cơ-grade cultivation pill."`). Rewrite all 12 into clean, idiomatic Vietnamese `desc` matching exact base mechanics.
   - `assets/data/l10n/en/items_recipes.json`:
     - **`hoang_long_dan` factual bug:** EN `desc` currently reads `"Aids late Qi Refining cultivation."`, but base `items_recipes.json` defines `"realm_scale": "truc_co"` (`value: 150`, `toxicity: 10`). Fix to **Foundation Establishment** cultivation pill!
     - **`huyet_khi_dan`, `tay_tuy_dan`, `dien_tho_dan`:** Restore missing numeric/cap parity in EN `desc` (`3 uses per life`, `+6` weakest-root purity / `3 uses per life`, `+15 years` / `2 uses per life`).
   - Add Act-IX-grade bilingual `lore` (`vi` & `en`) to all 12 existing pills.
2. **`items_herbs` (`11` existing herbs):**
   - Currently `l10n/{vi,en}/items_herbs.json` only stores `name` (no `desc`, no `lore`).
   - Base `items_herbs.json` contains dev-draft English `desc` leaks: `thiet_tuyen_thao` (`"(Trade Goods fallback; its climate band and seed price are guesses)."`), bare Hán-Việt realms/stats in EN (`Trúc Cơ`, `khí huyết`, `tâm ma`, `Nguyên Anh`, `Hóa Thần`), and `kim_tuy_qua` (`"golden core"` — adjacent to forbidden C2 `Kim Đan`).
   - Provide clean, accurate bilingual `desc` + `lore` for all 11 existing herbs in the overlays (and clean up base `desc` cleanly if merged by `@a10-merger`).
3. **`crafting_formations` (`3` existing arrays):**
   - Currently `l10n/{vi,en}/crafting_formations.json` only stores `name` (no `desc`, no `lore`); base `crafting_formations.json` has mixed VI/EN dev `desc` (`"Gathers linh khí over the động phủ..."`).
   - Provide clean bilingual `desc` + `lore` for `tu_linh`, `thanh_moc`, and `ho_son`.
4. **`items_treasures` (`3` existing treasures):**
   - `linh_can_qua`, `dao_an`, `dao_slip` already have clean `name` and `desc` (`dao_an` EN `Đạo Đồ` is canonical Tier 1a). Add Act-IX-grade bilingual `lore` to all 3 (`dao_slip` `lore` must avoid repeating the `ngọc giản`/`jade slip` cliché crutch).

---

## 7. Four Domain Bad-vs-Gold VI/EN Benchmarks

### Domain 1 — Spirit Herb (`items_herbs`)
- **BAD:**
  - VI `desc`: `Thảo dược cực mạnh hệ huyet tăng máu và công kích!`
  - EN `desc`: `A mythic Blood herb used as an alchemical reagent for health potions!`
  - VI `lore`: `Huyết Ngọc Chi là loài linh thảo vô địch mọc trong bí cảnh như thể máu thần long nhỏ xuống!`
  - EN `lore`: `Blood-Jade Ganoderma is a legendary herb growing in a secret realm as if dragon blood dripped from the heavens!`
  - *Why VETO:* C9 (`huyet`), RPG calques (`alchemical reagent`, `health potions`), hype (`vô địch`, `mythic`, `legendary`), C5 (`secret realm`), title echo, simile (`như thể`/`as if`), `!`, VI/EN drift.
- **GOLD:**
  - `name`: VI `Huyết Ngọc Chi` / EN `Blood-Jade Ganoderma`
  - VI `desc`: `Linh chi hệ Huyết và Hỏa, chín sau ba mươi năm; dùng luyện đan bổ khí huyết và tẩy luyện cốt tủy.` *(98 chars)*
  - EN `desc`: `Blood- and Fire-natured ganoderma maturing in 30 years; brewed into vitality and marrow-refining elixirs.` *(105 chars)*
  - VI `lore`: `Mọc thành từng tán mỏng trên vách đá rỉ nước khoáng đỏ sau trận mưa thu. Thợ hái thảo phải dùng dao sừng cắt sát gốc, bởi lưỡi sắt chạm vào sẽ làm nhựa đỏ đông đen ngay trước khi kịp gói lá.` *(189 chars)*
  - EN `lore`: `Thin red caps fan across mineral-seeping cliffs after autumn rain. Gatherers sever the stem with horn knives; an iron blade turns the crimson sap black before it can be wrapped in leaf.` *(184 chars)*

### Domain 2 — Alchemy Pill (`items_recipes`)
- **BAD:**
  - VI `desc`: `Aids Kim Đan cultivation with low dan doc.`
  - EN `desc`: `A Kết Đan pill calibrated to boost mana regeneration with minimal chemical dosage!`
  - VI `lore`: `Thanh Hỏa Đan là chân truyền bí đan của Thanh Lô tông, uống vào mát như thể gió xuân thổi qua Đan Điền.`
  - EN `lore`: `Clear-Flame Pill is a peerless pill from Thanh Lô Sect; the flavour cools your Dan Tian as if spring wind blew through!`
  - *Why VETO:* Untranslated English in VI `desc`, C2 (`Kim Đan`), C9 (`dan doc`), bare HV realm in EN (`Kết Đan`), modernisms (`calibrated`, `chemical`, `dosage`), RPG (`mana`), UK spelling (`flavour`), C8 (`chân truyền`), C4 (`Đan Điền`), half-translated sect (`Thanh Lô Sect`), title echo, simile (`như thể`/`as if`), `!`.
- **GOLD:**
  - `name`: VI `Thanh Hỏa Đan` / EN `Clear-Flame Pill`
  - VI `desc`: `Tăng tu vi cảnh giới Kết Đan, dược tính ôn hòa và lưu lại rất ít đan độc.` *(74 chars)*
  - EN `desc`: `Advances Core Formation cultivation base with mild potency and minimal Pill Toxicity.` *(85 chars)*
  - VI `lore`: `Đan sư Thanh Lô giữ lửa rơm khô suốt hai canh giờ cuối để tách sạch lớp khói đắng trước khi thu lò. Viên đan ra lò màu xanh tro, nuốt vào chỉ thấy cổ họng hơi mát chứ không bốc nóng kinh mạch.` *(193 chars)*
  - EN `lore`: `Thanh Lô alchemists hold a dry-straw flame through the final two double-hours to drive off bitter smoke before unsealing the furnace. Ash-green pills slide down cool, sparing the meridians any scorch.` *(200 chars)*

### Domain 3 — Cave Abode Formation (`crafting_formations`)
- **BAD:**
  - VI `desc`: `Trận pháp tầng cao giúp giảm áp lực tâm ma và +15% kháng tâm ma ở động phủ.`
  - EN `desc`: `High-tier array giving +15% Heart Demon defence buff inside your clinic-quiet cave abode!`
  - VI `lore`: `Tĩnh Thần Trận được khắc ở chợ luyện khí, khiến người ngồi trong động phủ yên tĩnh như thể hóa đá.`
  - EN `lore`: `Mind-Stilling Array is engraved at a weapon-refining market, auditing drafts as if the room froze solid.`
  - *Why VETO:* C6 risk (`tầng`), modernism (`áp lực`, `clinic`, `auditing`), UK spelling (`defence`), RPG (`buff`), C1 (`chợ luyện khí`), title echo, simile (`như thể`/`as if`), `!`, VI/EN mismatch.
- **GOLD:**
  - `name`: VI `Tĩnh Thần Trận` / EN `Mind-Stilling Array`
  - VI `desc`: `Trận pháp tĩnh thất trong động phủ: tăng kháng tâm ma mỗi cấp khi bế quan tại gia.` *(82 chars)*
  - EN `desc`: `Quiet-chamber abode array: raises Heart Demon resistance per level while cultivating at home.` *(93 chars)*
  - VI `lore`: `Bốn trụ đá xanh chôn lệch nửa tấc quanh bồ đoàn để triệt tiếng gió lùa qua khe núi. Khách ghé động phủ thường thấy trà trong chén lặng phẳng không gợn dù ngoài vách đá mưa đổ tầm tã.` *(183 chars)*
  - EN `lore`: `Four bluestone pillars sit half an inch off-axis around the meditation mat, muting mountain-crevice drafts. Visitors notice tea resting glassy-still in its cup even while rain lashes the cliff outside.` *(201 chars)*

### Domain 4 — Heavenly Treasure (`items_treasures`)
- **BAD:**
  - VI `desc`: `Bảo vật tuyệt thế tăng độ tinh khiết linh căn bằng hóa chất thiên địa, dùng 1 lần.`
  - EN `desc`: `Supreme treasure that upgrades a Spiritual Root slot once per life for a massive stat boost!`
  - VI `lore`: `Ngũ Sắc Linh Lộ đựng trong bi đông ngọc giản, nhỏ một giọt là nghịch thiên cải mệnh!`
  - EN `lore`: `Five-Hue Spirit Dew kept in a canteen jade slip; one drop is a miraculous, unstoppable fate-changer!`
  - *Why VETO:* Hype (`tuyệt thế`, `nghịch thiên`, `Supreme`, `miraculous`, `unstoppable`), modernisms (`hóa chất`, `bi đông`, `canteen`), RPG (`slot`, `stat boost`), cliché (`ngọc giản`/`jade slip`), title echo, `!`, VI/EN mismatch.
- **GOLD:**
  - `name`: VI `Ngũ Sắc Linh Lộ` / EN `Five-Hue Spirit Dew`
  - VI `desc`: `Linh lộ hiếm có: dùng một lần để nâng độ tinh khiết cho một hệ linh căn đã chọn (tối đa 1 lần mỗi đời).` *(103 chars)*
  - EN `desc`: `Rare spirit dew: consumed once to raise the purity of a chosen Spiritual Root element (once per life).` *(102 chars)*
  - VI `lore`: `Cứ sáu mươi năm sương núi tụ trong hốc đá thạch anh mới đọng nổi một giọt cỡ hạt đỗ. Kẻ mở nút bình hồ lô trong đêm không gió vẫn nghe tiếng nước gõ khe khẽ vào thành ngọc.` *(172 chars)*
  - EN `lore`: `Sixty years of mountain mist inside a quartz hollow condense to a single bean-sized drop. Unstoppering the gourd on a windless night still yields a faint chime of liquid tapping against jade.` *(190 chars)*

---

## 8. Wave 2 Severity Grading & Checker Contract

Every Wave 1 pack (and polish block) must reach **`0 P0 / 0 P1`** before `@a10-critic-prose` signs **`APPROVED`**:

- **P0 (Auto-VETO — blocks merge immediately):**
  1. Any `lint_glossary.py` violation with `check_c6_c8=True` (C1–C10, bare `chân truyền`, bare `tầng`/`layer`).
  2. Non-NFC UTF-8, Hanzi/CJK characters, `{tokens}`, printf specifiers, BBCode/Markdown, control characters, empty field, `vi == en`, or untranslated English in VI / bare Hán-Việt realms in EN.
  3. Length bound violation: `desc` > `140` VI / `> 150` EN; `lore` outside `80..220` VI / `90..240` EN.
  4. Title echo in `lore`, `!` anywhere, hype adjectives, modernisms, Western RPG calques, simile crutches (`như thể`/`tựa hồ`/`as if`/`as though`), Act VIII clichés, or novel-IP names.
  5. Factual or numeric mismatch between `desc` and base JSON mechanics (e.g. wrong realm, wrong stat, wrong `max_uses`), or VI ↔ EN mismatch on numbers, years, realms, elements, proper nouns, or craft details.
  6. UK English spelling in EN (`colour`, `flavour`, `vapour`, `defence`, `grey`, `centre`, `stabilise`, `sulphur`, `catalogue`, `armour`, `mould`).
- **P1 (Must-Fix before approval):**
  1. Translationese or passive VI calques (`được luyện bởi`, `một cách...`), awkward EN phrasing, or `lore` that merely paraphrases `desc`.
  2. Template/stock openers (`Tương truyền...`, `Viên đan này...`, `This pill...`, `Legend says...`) or high within-pack repetition (Jaccard overlap `>= 0.55` or repeated 3-word openers `>= 3` times in a pack).
  3. Half-translated proper nouns or inconsistent naming suffixes within a domain (`Array` vs `Formation`, inconsistent Hán-Việt capitalization).
- **P2 (Advisory Polish):** Minor cadence/rhythm tightening when all P0/P1 gates are green.

### Exact Automated Guardrails for `@a10-merger` (`check_act10_craft.py`)
In addition to carrying over Act IX's `check_act9_lore.py` checks (`HANZI_RE`, `PRINTF_RE`, `TOKEN_BRACE_RE`, `EXCLAMATION_RE`, `CONTROL_WS_RE`, `BARE_HV_REALM_EN_RE`, `ARTIFACT_LUYEN_KHI_VI_RE`, `SILVER_CURRENCY_*`, `lint_glossary.check_text_rules(..., check_c6_c8=True)`), `check_act10_craft.py` should enforce:
- `desc_vi <= 140`, `desc_en <= 150`; `80 <= len(lore_vi) <= 220`, `90 <= len(lore_en) <= 240`.
- Extended `MODERNISM_EN_RE` (adding `clinic`, `canteen`, `budget`, `missile`, `laboratory`, `molecule`, `synthetic`, `dosage`, `kerosene`, `battery`, `supplement`, `metabolism`) and `MODERNISM_VI_RE` (adding `dầu\s+h[oỏ]a`, `bi\s+đông`, `phòng\s+khám`, `căng\s+tin|căn\s+tin`, `ngân\s+sách`, `tên\s+lửa`, `phòng\s+thí\s+nghiệm`, `hóa\s+học|hoá\s+học`).
- `SIMILE_VI_RE` (`như\s+thể|tựa\s+hồ|giống\s+như\s+thể`) and `SIMILE_EN_RE` (`\bas\s+(?:if|though)\b`).
- `UK_SPELLING_EN_RE` (`\b(?:colour|flavour|vapour|defence|offence|grey|centre|stabilis\w+|catalys\w+|sulphur|catalogue|armour|mould|honour|vigour|rumour|savour)\b`).
- `RPG_CALQUE_EN_RE` (`\b(?:mana|health\s+potion|healing\s+potion|buffs?|debuffs?|cooldown|enchant\w*|alchemical\s+reagent|stat\s+boost|dps)\b`) and `RPG_CALQUE_VI_RE` (`bình\s+máu|bình\s+mana|hồi\s+chiêu`).
- Title-echo check on `lore_vi` / `lore_en` against the entry's own `name_vi` / `name_en`.
- Within-pack Jaccard anti-repetition (`< 0.55`) and opener diversity (`< 3` identical 3-word openers per pack).
