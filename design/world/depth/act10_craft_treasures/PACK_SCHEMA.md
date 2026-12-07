# Act X Staging Pack Schema & Locked 59-ID Contract (`PACK_SCHEMA.md`)

- **Authority:** `@a10-merger` (Single Validator, Merger & GDD Integrator)
- **Synced 100% With:** `ENGINE_SPEC.md` (`@a10-engine`), `XIANXIA_GUIDE.md` (`@a10-xianxia-expert`), `CANON_HOOKS.md` (`@a10-lore-advisor`), `RUBRIC_CRAFT.md` (`@a10-critic-craft`), `RUBRIC_PROSE.md` (`@a10-critic-prose`), and `#386` EN polish (`canh_kim_tinh_can_dan` -> `Keen-Metal Root-Purifying Pill`).
- **Validator:** `python -I tools/design/world/check_act10_craft.py <pack.json ...>` / `--all` / `--self-test`
- **Merger (Wave 3 Only):** `python -I tools/design/world/merge_act10_craft.py --all` (two-pass idempotent, `PASS2_BYTE_DIFFS: 0`)

---

## 1. Disjoint Staging Files & Ownership

Each Wave 1 author writes **exclusively** to their own staging JSON file under `design/world/depth/act10_craft_treasures/`:

| Pack File | `pack_id` | `owner` | `domain` | New `entries` | `existing_polish` | `icon_prompt` Required? |
|---|---|---|---|---:|---:|---|
| `pack_act10_herbs.json` | `pack_act10_herbs` | `@a10-herbs` | `items_herbs` | **17** (`11 -> 28`) | **11** (existing herbs) | **YES** (for Wave 4 `herb_<id>.png` + `trade_goods/<id>.png`) |
| `pack_act10_pills.json` | `pack_act10_pills` | `@a10-pills` | `items_recipes` | **22** (`12 -> 34`) | **12** (existing pills) | **YES** (for Wave 4 `pill_<id>.png`) |
| `pack_act10_formations.json` | `pack_act10_formations` | `@a10-formations` | `crafting_formations` | **9** (`3 -> 12`) | **3** (existing arrays) | Optional (omit or `null`; arrays have no item icons) |
| `pack_act10_treasures.json` | `pack_act10_treasures` | `@a10-treasures` | `items_treasures` | **11** (`3 -> 14`) | **3** (existing treasures) | **YES** (for Wave 4 `treasure_<id>.png`) |
| **TOTAL** | — | 4 disjoint authors | 4 domains | **59** | **29** | **50 new icon prompts** |

**File Hygiene (Hard Gate):**
- UTF-8 encoding, **zero BOM**, **UTF-8 NFC** normalized across the entire file, **LF (`\n`)** line endings only (never CRLF), 2-space indent, trailing newline.
- Authors NEVER touch `assets/data/`, `assets/data/l10n/`, `design/gdd/`, or `src/`.

---

## 2. Top-Level JSON Envelope

```json
{
  "schema_version": 1,
  "pack_id": "pack_act10_herbs",
  "owner": "@a10-herbs",
  "domain": "items_herbs",
  "entries": [ ],
  "existing_polish": [ ]
}
```

- Required top-level keys: `schema_version` (`1`), `pack_id` (must match filename stem), `owner`, `domain`, `entries` (exact expected count).
- Optional top-level key: `existing_polish` (array of existing live IDs in this domain to receive cleaned bilingual `desc` and Act-IX-grade bilingual `lore`; **strongly recommended in Wave 1** so all `29` existing entries reach Act X parity without touching base mechanics).
- No extra unknown top-level keys are permitted.

---

## 3. New Entry Schema (`entries[]`)

Every object in `entries[]` has exact keys:

| Key | Type | Required | Rules |
|---|---|---|---|
| `id` | `string` | Always | Must match the exact locked `snake_case` ID in §6; zero collisions across all 11 live registries. |
| `angle` | `string` | Always | One of the 6 craft provenance angles: `material_craft`, `process_tell`, `continent_origin`, `sensory_price`, `trade_ledger`, `historical_trace`. |
| `name_vi` | `string` | Always | Locked classical Hán-Việt Title Case name (§6). Written as base JSON `name` and `l10n/vi` `name`. |
| `name_en` | `string` | Always | Locked crisp US English Title Case name (§6). Written as `l10n/en` `name`. |
| `desc_vi` | `string` | Always | **`15..140` chars**, accurate mechanical VI tooltip (exact realm, stat, element, cap, home/always scope). |
| `desc_en` | `string` | Always | **`15..150` chars**, accurate mechanical US English tooltip. Written as base JSON `desc` and `l10n/en` `desc`. |
| `lore_vi` | `string` | Always | **`80..220` chars**, 1–2 sentences of tactile Act-IX provenance/craft micro-fiction. Zero title echo, zero stat parroting, zero `!`. |
| `lore_en` | `string` | Always | **`90..240` chars**, co-authored US English counterpart with 1:1 numeric/temporal/proper-noun/craft parity. |
| `icon_prompt` | `string` | Required on `items_herbs`, `items_recipes`, `items_treasures`; omit on `crafting_formations` | **`40..280` chars** English art prompt brief for Wave 4 icon generation: isolated centered object silhouette, material/vessel/foliage details, muted dark xianxia painterly ink-and-mineral style on dark slate background, zero text/borders/watermarks. |
| `data` | `object` | Always | Domain-specific mechanics object (see §3.1–§3.4). Do **not** repeat `id`, `name`, or `desc` inside `data` — `merge_act10_craft.py` synthesizes the exact live base JSON record from `id`, `name_vi`, `desc_en`, and `data`. |

### 3.1 `items_herbs` — `data` Schema (`17` New Herbs)
```json
{
  "element": "bang",
  "elements": ["bang", "thuy"],
  "mature_years": 50,
  "base_value": 165,
  "seed_price": 95,
  "rarity": 4,
  "temp_ideal": 24,
  "temp_tol": 20,
  "rain_ideal": 55,
  "rain_tol": 20
}
```
- **Hard Rules:**
  - `element`: valid canonical element (`moc`, `hoa`, `tho`, `kim`, `thuy`, `bang`, `loi`, `phong`, `quang`, `am`, `huyet`, `hu_khong`, `hon_don` — NEVER `duong`).
  - `elements`: array of **`>= 2`** unique valid elements, **starting with `element`** and containing **`>= 1` base element** (`moc`/`hoa`/`tho`/`kim`/`thuy`), preserving the 5 canonical `is_basic_herb` fallbacks and guaranteeing Formula G viability.
  - `rarity`: integer in **`2..6`** (**`0` new R1 herbs**; max **`2` R2 herbs** with `temp_tol <= 20` and `rain_tol <= 20`).
  - `seed_price < base_value` for all R2–R6; economic bounds & yield caps per `RUBRIC_CRAFT.md` §2.1.
  - `temp_ideal`, `rain_ideal` in `[5, 95]`; `temp_tol`, `rain_tol` in `[15, 25]`.
  - **Formula G Continent Gate:** Must achieve `fit >= 0.60` in **`>= 3` distinct regions** of `world_continent.json` + `continent_11_grid.bin`, and keep Formula H2 settlement herb output ratio `lh / by_kind.herb` safely inside `[0.25, 0.40]`.

### 3.2 `items_recipes` — `data` Schema (`22` New Pills)
```json
{
  "ingredients": [
    {"element": "moc", "value": 170, "usual": "ngoc_tuy_chi"},
    {"element": "thuy", "value": 18, "usual": "thanh_lo_truc"}
  ],
  "difficulty": 65,
  "min_level": 4,
  "yield": 1,
  "xp": 120,
  "toxicity": 8,
  "price": 640,
  "effect": {
    "type": "tu_vi",
    "value": 800,
    "realm_scale": "ket_dan"
  }
}
```
- **Hard Rules:**
  - Zero new `"breakthrough"` recipes.
  - Every ingredient is `{"element": <base_or_variant>, "value": <number > 0>, "usual": <herb_id>}` where `usual` exists in the 28-herb catalogue, lists `element` in its `elements`, and satisfies `value >= base_value(usual)`.
  - `min_level` in `1..9`, `difficulty` in `35..90`, `yield` in `1..3`, `xp > 0`, `price > 0`, `toxicity >= 0`.
  - **Formula J Craft Margin:** With `V_in = sum(ing.value)` and `fuel = ceil(0.05 * price)`, `margin = (0.60 * price * yield) / (1.10 * V_in + fuel)` MUST be in **`[1.15, 2.20]`** (target `[1.20, 2.00]`; never `margin > 2.50 and profit >= 600`), and `price * yield >= 1.25 * V_in`.
  - **Allowed `effect` Shapes:**
    - `{"type": "tu_vi", "value": >0, "realm_scale": "luyen_khi"|"truc_co"|"ket_dan"|"nguyen_anh"|"hoa_than"}` (`toxicity >= 5` mandatory!)
    - `{"type": "dan_doc", "value": <0}` (`toxicity == 0`)
    - `{"type": "tam_ma", "value": <0}` (`0 <= toxicity <= 6`)
    - `{"type": "dual_cleanse", "dan_doc": <0, "tam_ma": <0}` (`toxicity == 0`)
    - `{"type": "heal_pct", "value": 1..100}` (`0 <= toxicity <= 6`)
    - `{"type": "stat", "stat": "ngo_tinh"|"can_cot"|"than_hon"|"khi_van"|"dao_tam"|"mi_luc", "value": 1..5, "max_uses": 1..3}` (**NEVER** `"than_thuc"`!)
    - `{"type": "element_purity", "element": "kim"|"moc"|"thuy"|"hoa"|"tho", "value": 1..10, "max_uses": 1..3}`
    - `{"type": "purity", "value": 1..10, "max_uses": 1..3}`
    - `{"type": "lifespan", "value": 5..40, "max_uses": 1..2}`
  - **Market `#20` Repeatable Coverage:** Repeatable pills (`max_uses == 0`, non-breakthrough) across the combined 34-pill catalogue must cover all 5 `pill_band_edges` tiers (`<=20`, `21..150`, `151..1500`, `1501..8000`, `8001..60000`).

### 3.3 `crafting_formations` — `data` Schema (`9` New Cave Abode Arrays)
```json
{
  "stat": "alchemy_success",
  "per_level": 8.0,
  "applies": "home",
  "max_level": 5,
  "cost_lt": 160,
  "cost_growth": 2.5,
  "materials_per_level": 1,
  "material_rarity": 2,
  "upkeep_lt_per_level": 12
}
```
- **Hard Rules:**
  - `stat` MUST be one of the 9 unique verified live `StatSheet` keys (zero duplicates across all 12 arrays, zero dead keys):
    `alchemy_success`, `refining_success`, `talisman_success`, `tam_ma_resist_pct`, `dan_doc_decay`, `stealth`, `companion_power_pct`, `pill_effect_pct`, `qi_deviation_pct`.
  - Sign & magnitude: `qi_deviation_pct` MUST have `per_level < 0` (`-15.0..-3.0`); all other 8 MUST have `per_level > 0` within `RUBRIC_CRAFT.md` §2.3 bounds (`dan_doc_decay`: `0.4..0.8`; `stealth`: `3.0..6.0`; craft success: `4.0..8.0`; pct stats: `3.0..10.0`).
  - `applies`: `"always"` ONLY for `companion_power_pct`; `"home"` for the other 8.
  - `max_level == 5`; `80 <= cost_lt <= 320`; `2.2 <= cost_growth <= 2.8`; `materials_per_level in [1, 2]`; `1 <= material_rarity <= 3`; `6 <= upkeep_lt_per_level <= 20`.
  - Naming suffix lock: `name_vi` MUST end with `Trận`; `name_en` MUST end with `Array`.

### 3.4 `items_treasures` — `data` Schema (`11` New Heavenly Treasures)
```json
{
  "base_value": 5500,
  "rarity": 5,
  "effect": {
    "type": "variant_catalyst",
    "variant": "bang",
    "purity": [25, 45],
    "raise": 10,
    "require_parents": true,
    "max_uses": 1
  }
}
```
- **Hard Rules:**
  - `rarity` strictly in `4..6`; `base_value` in R4 `800..3000`, R5 `3500..15000`, R6 `18000..65000`.
  - Every new treasure MUST set `"max_uses"` (integer `1..2`) inside `effect`.
  - **Allowed Wave 3 `effect.type` Whitelist (`7` Handlers, Exact Subfields):**
    1. `variant_catalyst`: `variant` (in 8 valid variants), `purity` (`[min, max]` ints `10..80`), `raise` (`> 0`), `require_parents` (bool), `max_uses` (`1`).
    2. `targeted_purity`: `raise` (`5..25`), `cap` (`100` or `-1`), `max_uses` (`1..2`).
    3. `cleanse_tolerance`: `dan_doc_clear` (bool), `tam_ma_delta` (`<= 0`), `reset_pill_uses` (`1`), `max_uses` (`1` strictly!).
    4. `dao_tea`: `tree_points` (`1..2`), optional `stat` (6 `thien_phu` keys), `stat_value` (`0..5`), `tam_ma_delta` (`<= 0`), `tu_vi_frac` (`0.0..0.35`), `max_uses` (`1` strictly!).
    5. `abode_vein_core`: `density` (`0.1..0.5`), `element` (`"pick"` or base element), `push_amount` (`10..35`, when `element == "pick"`) or `push` (`dict`, when fixed element), `max_uses` (`1..2`).
    6. `soul_longevity`: optional `stat` (6 `thien_phu` keys), `stat_value` (`0..8`), `lifespan_years` (`0..60`), `tam_ma_delta` (`<= 0`), `vitality_full` (bool), `max_uses` (`1`).
    7. `craft_catalyst`: `skill` (`"dan_dao"|"luyen_khi"|"tran_phap"|"phu_luc"`), `xp` (`50..400`), `bonus_stat` (`"alchemy_success"|"refining_success"|"talisman_success"|"formation_power_pct"`), `bonus_value` (`5.0..40.0`), `duration_seasons` (`4..16`), `max_uses` (`1..2`).

---

## 4. Existing-Entry Polish Schema (`existing_polish[]`)

Each pack may include `"existing_polish"` covering the existing live IDs of its own domain (`11` herbs, `12` pills, `3` formations, `3` treasures = `29` total). **Zero base mechanical fields or existing `name` fields are ever modified.**

```json
{
  "id": "hoang_long_dan",
  "angle": "process_tell",
  "desc_vi": "Đan dược tu luyện cảnh giới Trúc Cơ; tăng tu vi ổn định với lượng đan độc vừa phải.",
  "desc_en": "Foundation Establishment cultivation pill; steadily advances cultivation base with moderate Pill Toxicity.",
  "lore_vi": "...",
  "lore_en": "..."
}
```

- Required keys: `id` (must be an existing live ID in this domain), `angle`, `lore_vi`, `lore_en`.
- `desc_vi` & `desc_en`: **REQUIRED** for `items_herbs` (11), `items_recipes` (12 — fixes all 12 untranslated VI `desc` + `hoang_long_dan` EN realm bug + missing caps), and `crafting_formations` (3); **OPTIONAL** for `items_treasures` (3 — existing `name`/`desc` are already clean; omit to keep verbatim, or provide cleaned pair).
- When `desc_en` is supplied on `existing_polish`, `merge_act10_craft.py` also updates base JSON `desc` cleanly (removing legacy dev notes like `thiet_tuyen_thao`'s Trade Goods fallback note and `kim_tuy_qua`'s `"golden core"` leak) while keeping every single mechanical field bit-identical.

---

## 5. Prose, Glossary & Diversity Gates (Automated in `check_act10_craft.py`)

All strings (`name_vi`, `name_en`, `desc_vi`, `desc_en`, `lore_vi`, `lore_en`) must pass with **0 ERRORS**:
1. **Bounds:** `desc_vi <= 140`, `desc_en <= 150`, `80 <= len(lore_vi) <= 220`, `90 <= len(lore_en) <= 240`, `vi != en`.
2. **Hygiene:** UTF-8 NFC, zero BOM/CRLF/tabs/newlines, zero CJK/Hanzi, zero `{tokens}`, zero printf `%s`/`%d`, zero BBCode/Markdown, zero `!`.
3. **Glossary C1–C10 (`lint_glossary.py` with `check_c6_c8=True`):** zero `Kim Đan`/`golden core`, zero `Đan Điền`/`Dao Origin`, zero `Luyện Khí` for Artifact Refining (always `Luyện Bảo`/`Khí Đạo`/`Artifact Refining`), zero `secret realm`, zero bare `chân truyền`, zero ambiguous bare `tầng`/`layer`, zero unaccented Hán-Việt or raw talent IDs, zero bare Hán-Việt realms in EN, zero silver/gold currency.
4. **Register & Anti-Calque:** zero modernisms (`audit`, `clinic`, `canteen`, `budget`, `missile`, `acid`, `calibrate`, `pressure`, `dosage`, `chemical`, `laboratory`, `dầu hỏa`, `bi đông`, `phòng khám`, `kiểm toán`, `hóa chất`, `liều lượng`, etc.), zero Western RPG calques (`mana`, `health potion`, `buff`, `debuff`, `cooldown`, `reagent`, `enchant`, `bình máu`, `hồi chiêu`), zero hype adjectives (`legendary`, `peerless`, `vô địch`, `nghịch thiên`, etc.), zero simile crutches (`như thể`, `tựa hồ`, `as if`, `as though`), zero Act VIII clichés (`ngọc giản`/`jade slip` in `lore`, `khẽ gật đầu`, `cười lạnh`), zero Buddhist creep on Daoist craft, strict US English spelling (zero UK `colour`/`flavour`/`vapour`/`defence`/`grey`/`centre`/`sulphur`/`armour`).
5. **Zero Novel-IP Names:** zero RMJI / Er Gen / IET / Honghuang copyrighted names (`XIANXIA_GUIDE.md` §5.2).
6. **Zero Title Echo / Stat-Parroting / Template Openers in `lore`:** `lore` never echoes its own `name`, never contains `+\d+%` or stat labels, never opens with stock templates (`Tương truyền...`, `Viên đan này...`, `This pill...`, `Legend says...`, etc.).
7. **Diversity & Anti-Snowclone Caps (per pack, new `entries[]`):**
   - **Herbs (`17`):** `>= 5/6` angles, max `<= 5` per angle, max `2` identical 3-word openers, within-pack Jaccard `< 0.55` (WARN `>= 0.45`).
   - **Pills (`22`):** `>= 5/6` angles, max `<= 6` per angle, max `2` identical 3-word openers, within-pack Jaccard `< 0.55` (WARN `>= 0.45`).
   - **Formations (`9`):** `>= 4/6` angles, max `<= 3` per angle, **`0` repeated 3-word openers**, within-pack Jaccard `< 0.55` (WARN `>= 0.45`).
   - **Treasures (`11`):** `>= 5/6` angles, max `<= 3` per angle, **`0` repeated 3-word openers**, within-pack Jaccard `< 0.55` (WARN `>= 0.45`).
   - **Cross-Pack (`--all`):** cross-pack token Jaccard `< 0.60`.

---

## 6. Locked 59-ID Master Roster & 29-ID Existing Polish List

### 6.1 `pack_act10_herbs.json` (`17` New + `11` Existing)
| # | Locked `id` | Locked `name_vi` | Locked `name_en` | `element` / `elements` | Rarity |
|---:|---|---|---|---|---|
| 1 | `bach_kim_hoa` | Bạch Kim Hoa | Pale-Gold Blossom | `kim` / `["kim", "tho"]` | R2 |
| 2 | `thanh_lo_truc` | Thanh Lộ Trúc | Azure-Dew Bamboo | `moc` / `["moc", "thuy"]` | R2 |
| 3 | `tu_loi_truc` | Tử Lôi Trúc | Purple-Thunder Bamboo | `loi` / `["loi", "kim"]` | R3 |
| 4 | `thanh_phong_diep` | Thanh Phong Diệp | Azure-Gale Leaf | `phong` / `["phong", "moc"]` | R3 |
| 5 | `u_minh_chi` | U Minh Chi | Nether-Shade Spirit Mushroom | `am` / `["am", "tho"]` | R3 |
| 6 | `dia_nhu_sam` | Địa Nhũ Sâm | Earth-Marrow Ginseng | `tho` / `["tho", "kim"]` | R3 |
| 7 | `han_suong_lien` | Hàn Sương Liên | Cold-Frost Lotus | `bang` / `["bang", "thuy"]` | R4 |
| 8 | `huyet_ngoc_qua` | Huyết Ngọc Quả | Blood-Jade Fruit | `huyet` / `["huyet", "hoa"]` | R4 |
| 9 | `ngoc_tuy_chi` | Ngọc Tủy Chi | Jade-Marrow Spirit Mushroom | `moc` / `["moc", "thuy"]` | R4 |
| 10 | `hau_tho_linh_sam` | Hậu Thổ Linh Sâm | Deep-Earth Spirit Ginseng | `tho` / `["tho", "hoa"]` | R4 |
| 11 | `thuy_nguyet_lan` | Thủy Nguyệt Lan | Water-Moon Orchid | `thuy` / `["thuy", "moc"]` | R4 |
| 12 | `thai_duong_qua` | Thái Dương Quả | Solar-Radiance Fruit | `quang` / `["quang", "hoa"]` | R5 |
| 13 | `hu_khong_hoa` | Hư Không Hoa | Void-Rift Blossom | `hu_khong` / `["hu_khong", "kim"]` | R5 |
| 14 | `huyen_hoang_qua` | Huyền Hoàng Quả | Dark-Yellow Earth Fruit | `tho` / `["tho", "kim"]` | R5 |
| 15 | `xich_tinh_linh_chi` | Xích Tinh Linh Chi | Crimson-Star Spirit Mushroom | `hoa` / `["hoa", "tho"]` | R5 |
| 16 | `hon_nguyen_dao_chi` | Hỗn Nguyên Đạo Chi | Primordial-Origin Spirit Mushroom | `hon_don` / `["hon_don", "tho", "moc"]` | R6 |
| 17 | `thien_ha_ngoc_lien` | Thiên Hà Ngọc Liên | Star-River Jade Lotus | `thuy` / `["thuy", "kim", "bang"]` | R6 |

*Existing 11 herb IDs for `existing_polish`:* `ngung_khi_thao`, `thiet_tuyen_thao`, `thanh_tam_lien`, `hoa_linh_chi`, `hoang_tinh_sam`, `xich_huyet_dang`, `bang_tam_thao`, `kim_tuy_qua`, `van_nien_moc_linh`, `anh_tam_lien`, `hoa_than_qua`.

### 6.2 `pack_act10_pills.json` (`22` New + `12` Existing)
| # | Locked `id` | Locked `name_vi` | Locked `name_en` | Effect Type |
|---:|---|---|---|---|
| 1 | `xich_diem_dan` | Xích Diễm Đan | Crimson-Flame Pill | `tu_vi` (`luyen_khi`, Fierce) |
| 2 | `lieu_nguyen_dan` | Liêu Nguyên Đan | Prairie-Fire Pill | `tu_vi` (`truc_co`, Fierce) |
| 3 | `ngoc_tuy_dan` | Ngọc Tủy Đan | Jade-Marrow Pill | `tu_vi` (`ket_dan`, Clean) |
| 4 | `huyet_sat_dan` | Huyết Sát Đan | Blood-Fiend Pill | `tu_vi` (`ket_dan`, Fierce) |
| 5 | `thanh_lo_nguyen_dan` | Thanh Lộ Nguyên Đan | Azure-Dew Origin Pill | `tu_vi` (`nguyen_anh`, Clean) |
| 6 | `thien_hoa_nguyen_dan` | Thiên Hỏa Nguyên Đan | Heaven-Fire Origin Pill | `tu_vi` (`nguyen_anh`, Fierce) |
| 7 | `thai_thanh_hoa_dan` | Thái Thanh Hóa Đan | Grand-Purity Transformation Pill | `tu_vi` (`hoa_than`, Clean) |
| 8 | `phan_thien_dao_dan` | Phần Thiên Đạo Đan | Sky-Scorching Dao Pill | `tu_vi` (`hoa_than`, Fierce) |
| 9 | `khai_ngo_dan` | Khai Ngộ Đan | Enlightenment-Opening Pill | `stat` (`ngo_tinh`) |
| 10 | `duong_hon_dan` | Dưỡng Hồn Đan | Soul-Nourishing Pill | `stat` (`than_hon`) |
| 11 | `kien_tam_dan` | Kiên Tâm Đan | Steadfast-Heart Pill | `stat` (`dao_tam`) |
| 12 | `tu_van_dan` | Tụ Vận Đan | Fortune-Gathering Pill | `stat` (`khi_van`) |
| 13 | `tuyet_lien_giai_doc_dan` | Tuyết Liên Giải Độc Đan | Snow-Lotus Detox Pill | `dan_doc` |
| 14 | `bang_tam_ngung_than_dan` | Băng Tâm Ngưng Thần Đan | Frost-Heart Spirit-Stilling Pill | `tam_ma` |
| 15 | `thanh_hu_tinh_tran_dan` | Thanh Hư Tịnh Trần Đan | Clear-Void Dust-Washing Pill | `dual_cleanse` |
| 16 | `sinh_co_tao_hoa_dan` | Sinh Cơ Tạo Hóa Đan | Life-Weaving Creation Pill | `heal_pct` (`100`) |
| 17 | `canh_kim_tinh_can_dan` | Canh Kim Tịnh Căn Đan | Keen-Metal Root-Purifying Pill | `element_purity` (`kim`) |
| 18 | `thanh_moc_tinh_can_dan` | Thanh Mộc Tịnh Căn Đan | Verdant-Wood Root-Purifying Pill | `element_purity` (`moc`) |
| 19 | `huyen_thuy_tinh_can_dan` | Huyền Thủy Tịnh Căn Đan | Profound-Water Root-Purifying Pill | `element_purity` (`thuy`) |
| 20 | `xich_diem_tinh_can_dan` | Xích Diễm Tịnh Căn Đan | Scarlet-Flame Root-Purifying Pill | `element_purity` (`hoa`) |
| 21 | `hau_tho_tinh_can_dan` | Hậu Thổ Tịnh Căn Đan | Deep-Earth Root-Purifying Pill | `element_purity` (`tho`) |
| 22 | `thien_nguyen_tho_dan` | Thiên Nguyên Thọ Đan | Heaven-Origin Longevity Pill | `lifespan` (`+35y`, cap `1`) |

*Existing 12 recipe IDs for `existing_polish`:* `tu_khi_dan`, `thanh_doc_dan`, `hoi_xuan_dan`, `hoang_long_dan`, `tinh_tam_dan`, `truc_co_dan`, `huyet_khi_dan`, `ngung_nguyen_dan`, `tay_tuy_dan`, `dien_tho_dan`, `hoa_anh_dan`, `hoa_than_dan`.

### 6.3 `pack_act10_formations.json` (`9` New + `3` Existing)
| # | Locked `id` | Locked `name_vi` | Locked `name_en` | Live `stat` | `applies` |
|---:|---|---|---|---|---|
| 1 | `dia_hoa_dan` | Địa Hỏa Tụ Đan Trận | Earth-Fire Alchemy Array | `alchemy_success` | `home` |
| 2 | `linh_cham_bao` | Linh Châm Luyện Bảo Trận | Spirit-Anvil Refining Array | `refining_success` | `home` |
| 3 | `thanh_mac_phu` | Thanh Mặc Phù Án Trận | Clear-Ink Talisman Array | `talisman_success` | `home` |
| 4 | `tinh_tam_tran` | Tĩnh Tâm Ngưng Thần Trận | Heart-Stilling Array | `tam_ma_resist_pct` | `home` |
| 5 | `thanh_tuyen_tran` | Thanh Tuyền Tẩy Độc Trận | Clear-Spring Detox Array | `dan_doc_decay` | `home` |
| 6 | `an_vu_tran` | Ẩn Vụ Mê Tung Trận | Mist-Veil Concealment Array | `stealth` | `home` |
| 7 | `ngu_thu_vien` | Ngự Thú Linh Uẩn Trận | Spirit-Beast Sanctuary Array | `companion_power_pct` | `always` |
| 8 | `dan_van_tran` | Đan Vận Hồi Nguyên Trận | Elixir-Resonance Array | `pill_effect_pct` | `home` |
| 9 | `ngu_hanh_dinh` | Ngũ Hành Định Mạch Trận | Five-Element Stabilizing Array | `qi_deviation_pct` (`< 0`) | `home` |

*Existing 3 formation IDs for `existing_polish`:* `tu_linh`, `thanh_moc`, `ho_son`.

### 6.4 `pack_act10_treasures.json` (`11` New + `3` Existing)
| # | Locked `id` | Locked `name_vi` | Locked `name_en` | Rarity | Handler (`effect.type`) |
|---:|---|---|---|---:|---|
| 1 | `han_bang_linh_phach` | Hàn Băng Linh Phách | Glacial-Ice Spirit Amber | R5 | `variant_catalyst` (`bang`) |
| 2 | `thien_loi_dao_tuy` | Thiên Lôi Đạo Tủy | Heaven-Thunder Dao Marrow | R5 | `variant_catalyst` (`loi`) |
| 3 | `thai_hu_khong_tinh` | Thái Hư Không Tinh | Grand-Void Astral Crystal | R6 | `variant_catalyst` (`hu_khong`) |
| 4 | `ngu_sac_linh_lo` | Ngũ Sắc Linh Lộ | Five-Hue Spirit Dew | R4 | `targeted_purity` (`cap: 100`) |
| 5 | `thai_at_tinh_can_lien` | Thái Ất Tịnh Căn Liên | Grand-Unity Root-Purifying Lotus | R6 | `targeted_purity` (`cap: -1`) |
| 6 | `tay_tran_linh_tuyen` | Tẩy Trần Linh Tuyền | Dust-Washing Spirit Spring | R5 | `cleanse_tolerance` |
| 7 | `ngo_dao_co_tra` | Ngộ Đạo Cổ Trà | Ancient Dao-Comprehension Tea | R5 | `dao_tea` |
| 8 | `dia_mach_linh_tam` | Địa Mạch Linh Tâm | Earth-Vein Spirit Core | R5 | `abode_vein_core` |
| 9 | `bat_tu_thanh_moc_tam` | Bất Tử Thanh Mộc Tâm | Undying Verdant-Wood Heart | R6 | `soul_longevity` |
| 10 | `cuu_chuyen_dinh_hon_chau` | Cửu Chuyển Định Hồn Châu | Nine-Turn Soul-Anchoring Pearl | R5 | `soul_longevity` |
| 11 | `thien_cong_dao_tinh` | Thiên Công Đạo Tinh | Heavenly-Artisan Dao Crystal | R4 | `craft_catalyst` (`luyen_khi`) |

*Existing 3 treasure IDs for `existing_polish`:* `linh_can_qua`, `dao_an`, `dao_slip`.
