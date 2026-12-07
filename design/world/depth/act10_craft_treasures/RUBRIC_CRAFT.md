# Act X: Craft, Systems & Substance Rubric (`RUBRIC_CRAFT.md`)

- **Authority**: `@a10-critic-craft` — Literary & Systems Critic #1 (Substance, Mechanical Identity & Build Depth)
- **Gate Power**: Mandatory approval gate (1 of 4 alongside `@a10-xianxia-expert`, `@a10-lore-advisor`, `@a10-critic-prose`) for all 4 Act X staging packs before Wave 3 merge.
- **Scope**: `59` new catalogue entries (+ optional polish on `29` existing entries) across 4 disjoint packs:
  1. `pack_act10_herbs.json` — Spirit Herbs (`items_herbs.json`: `11 -> 28`, `+17` new)
  2. `pack_act10_pills.json` — Alchemy Pill Recipes (`items_recipes.json`: `12 -> 34`, `+22` new)
  3. `pack_act10_formations.json` — Cave Abode Formations (`crafting_formations.json`: `3 -> 12`, `+9` new)
  4. `pack_act10_treasures.json` — Heavenly Treasures (`items_treasures.json`: `3 -> 14`, `+11` new)
- **Pairs with**: `ENGINE_SPEC.md` (`@a10-engine`), `XIANXIA_GUIDE.md` (`@a10-xianxia-expert`), `CANON_HOOKS.md` (`@a10-lore-advisor`), `RUBRIC_PROSE.md` (`@a10-critic-prose`), `PACK_SCHEMA.md` (`@a10-merger`).
- **Voice Benchmark**: Inherits Act IX (`RUBRIC_PROVENANCE.md` / `world_place_lore.json`) — terse, tactile, unsentimental, grounded in Daoist craft and lived continent reality. No mythic bloat, no RPG catalog filler.

---

## 1. Zero Redundant Clones (Mechanical & Niche Distinctness)

Every single one of the `59` new entries must justify its slot in the catalogue by opening a real ecological, crafting, economic, or build decision. **Cosmetic reskins and "+10% bigger" clones are P0 AUTO-VETO.**

### 1.1 Spirit Herbs (`+17` new; `11 -> 28`)
- **Existing Baseline (`11`)**:
  - **5 Basic Single-Element Fallbacks (LOCKED)**: `ngung_khi_thao` (`moc`, R1, 1y, V2/S2, T50±25/R55±25), `thiet_tuyen_thao` (`kim`, R1, 1y, V3/S3, T35±25/R30±25), `thanh_tam_lien` (`thuy`, R1, 3y, V6/S5, T55±25/R70±25), `hoa_linh_chi` (`hoa`, R2, 5y, V10/S8, T70±25/R40±25), `hoang_tinh_sam` (`tho`, R2, 10y, V20/S15, T45±25/R45±25).
  - **6 Existing Multi-Element Herbs**: `xich_huyet_dang` (`hoa+moc`, R3), `bang_tam_thao` (`thuy+kim`, R3), `kim_tuy_qua` (`kim+tho`, R4), `van_nien_moc_linh` (`moc+tho`, R5), `anh_tam_lien` (`thuy+moc`, R5), `hoa_than_qua` (`hoa+kim`, R6).
- **Basic-Fallback Preservation & Settlement Economy Cap (P0 — synced with `ENGINE_SPEC.md` §1.1):**
  - `Alchemy._ensure_herb_cache` selects the first single-element herb per base element as `basic_herb`, and `HerbField.seed_catalog` unlocks basic herbs at Realm 0. Therefore **ALL `17` new herbs MUST have `elements.size() >= 2`** (`is_basic_herb == false`), keeping the exact 5 canonical single-element fallbacks untouched.
  - To keep Continent 11 settlement herb share inside `map_production_test.gd:106` (`[0.25, 0.40]`), enforce the locked rarity budget: **`0` new R1, max `2` narrow-climate R2 (`tol <= 20`), `4` R3, `5` R4, `4` R5, `2` R6**.
  - Every new herb MUST be referenced directly as a `usual` herb (or covered by live recipes) so `economy_query_test.gd:251` (`used_in_crafts.size() >= 1`) passes for all `28` herbs.
- **Distinct `(element/variant, rarity, climate_band)` Niche**:
  - Every new herb must occupy a unique combination of `(element/elements, rarity, climate_band)` across all `28` herbs.
  - Two herbs sharing the same `rarity` and overlapping `element`/`elements` MUST be separated on the 0–100 climate plane by at least `>= 20` points on `temp_ideal` or `rain_ideal` (or hold distinct secondary/variant elements with distinct biome/region roles).
  - Valid element/variant IDs strictly from `assets/data/character_elements.json`: base `moc, hoa, tho, kim, thuy`; variants `phong, huyet, hu_khong, loi, am, hon_don, quang, bang`. Every variant herb MUST pair with `>= 1` base parent element in `elements[]`.
  - **Live Continent Viability (Formula G)**: Every new herb must achieve `fit >= 0.60` ("good") on `>= 3` real regions of `world_continent.json` (`>= 3` wild `herb_ground` regions for R2–R5; `>= 2` for R6 per `ENGINE_SPEC.md` §1.2; `< 2` viable regions is a **P0**).

### 1.2 Alchemy Pill Recipes (`+22` new; `12 -> 34`)
- **4 Calibrated Breakthrough Recipes Are UNTOUCHABLE (P0)**: `truc_co_dan`, `ngung_nguyen_dan`, `hoa_anh_dan`, `hoa_than_dan` keep their calibrated `main herb` (`herb`, `min_age`, `qty`), companion values, `fuel == 0`, and scarcity prices (`400 / 3,000 / 12,000 / 40,000`) unchanged (only optional `lore`/l10n polish allowed, zero mechanical edits).
- **Distinct `(effect_archetype, realm/tier, risk_tradeoff)` Niche**:
  - **Cultivation (`tu_vi`) Tier Fill & Archetype Split**: Existing catalogue only covers `luyen_khi` (`tu_khi_dan`) and `truc_co` (`hoang_long_dan`). Act X MUST fill `ket_dan`, `nguyen_anh`, and `hoa_than` cultivation pills with a real **Clean vs Fierce** decision:
    - **Clean / Gentle archetype**: moderate `tu_vi`, low `toxicity` (`6–14`), repeatable daily-driver intake that keeps the `dan_doc` brake (`1 - dan_doc/100`) healthy.
    - **Fierce / Overdrive archetype**: substantially higher `tu_vi` (`>= 1.5×–2.2×` the clean sibling per swallow), steep `toxicity` (`18–35`), higher brew difficulty or pricier herb inputs — rewards high `dan_doc_resist_pct`, Water purity, Detox arrays, or burst pushes before a bottleneck.
    - Never two `tu_vi` pills at the same `realm_scale` with similar `tu_vi / toxicity` ratios (`< 35%` separation in either yield or toxicity = **P1**; near-identical = **P0**).
  - **Permanent `stat` (`thien_phu`) Pills**: Must cover distinct stats from the exact 6 live keys in `character_attributes.json`: `can_cot` (existing `huyet_khi_dan`), `ngo_tinh`, `than_hon` (**NEVER** `than_thuc` — **P0 AUTO-VETO**!), `khi_van`, `dao_tam`, `mi_luc`. No two pills may grant permanent points to the exact same `thien_phu` stat at the same tier. Every permanent `stat` pill MUST set `max_uses` (`2..3`).
  - **Cleanse, Recovery, Purity & Lifespan Pills**: Every new `dan_doc`, `tam_ma`, `heal_pct`, `purity`, `lifespan`, or `ENGINE_SPEC.md`-approved extended pill effect (e.g. `element_purity`, `dual_cleanse`) must occupy a distinct potency/realm/cost tier with **zero strict dominance** (no new pill may give strictly better effect AND lower toxicity AND lower price than an existing pill of the same type).
  - **Market `#20` OQ #2b Hard Prerequisite**: Act X MUST supply **repeatable (`max_uses == 0`, non-breakthrough) pills** across **T2 (`151–1,500` LT)**, **T3 (`1,501–8,000` LT)**, and **T4 (`8,001–60,000` LT)** per `items_rarity.json:pill_band_edges` (`[20, 150, 1500, 8000, 60000]`), so Tier-1 settlement shelves (`market`, `city`, `great_seat`) stock live mid/high-tier repeatable pills instead of collapsing to T0–T1.

### 1.3 Cave Abode Formations (`+9` new; `3 -> 12`)
- **Existing Baseline (`3`)**: `tu_linh` (`density_bonus`, `+0.15/lv`, `home`), `thanh_moc` (`herb_growth_pct`, `+15.0/lv`, `always`), `ho_son` (`defense_pct`, `+10.0/lv`, `home`).
- **Slot Competition Discipline**: Grade 1–5 cave abodes hold only **`2 / 3 / 4 / 5 / 6` total work slots** (`cave_abode.json:slots_by_grade`), shared with Linh Điền, Luyện Bảo Lò, Phù Án, and Thú Lan. Every one of the `9` new formations MUST earn a coveted slot:
  - **1:1 Distinct Live `StatSheet` Lever (P0)**: Every formation must target a **unique, actively-read `StatSheet` key** locked in `ENGINE_SPEC.md` and present in `character_stat_labels.json`. Zero duplicate `stat` keys across all `12` formations; zero dead/unwired stats.
  - **Sign Polarity & `applies` Scope (P0)**: Verify sign convention against `ENGINE_SPEC.md` (e.g., negative `qi_deviation_pct` to *reduce* deviation chance, positive `dan_doc_decay` to *speed* toxicity decay). `applies: "home" | "always"` must fit both the array's xianxia fiction and gameplay loop (craft/cultivation/meditation arrays belong `"home"`; companion/garden-linked arrays `"always"` only when explicitly justified in `ENGINE_SPEC.md`).
  - **Meaningful Upkeep vs Benefit**: Every formation must balance `per_level` against `cost_lt`, `material_rarity`, and `upkeep_lt_per_level` — accounting for `formation_power_pct` multiplication (`Formations.add_mods` multiplies `per_level * lv * (1 + formation_power_pct / 100)`) and uncapped abode levels (`free_level = grade + 2`, `Trận Pháp skill + 1`). No "must-pick zero-downside" array (`per_level` wildly overpowered for `upkeep_lt_per_level: 5`), and no trap array whose benefit is negligible at L1–L3.

### 1.4 Heavenly Treasures (`+11` new; `3 -> 14`)
- **Existing Baseline (`3`)**: `linh_can_qua` (`add_element`, R5, V4000), `dao_an` (`unseal_item`, R4, V800 — retired legacy key), `dao_slip` (`dao_glimpse_slip`, R4, V800).
- **Turning-Point / Build Identity (Zero Uncapped Stat Creep — P0)**:
  - Every new treasure must unlock a concrete **build pivot, root/variant catalyst, targeted purity breakthrough, toxicity-tolerance reset, Dao comprehension, abode vein upgrade, soul tempering, longevity milestone, or craft ceiling break** mapped 1:1 to a live `TreasureEffects` handler locked in `ENGINE_SPEC.md`.
  - **Zero Clones**: No two treasures may share the same `effect.type` + target with merely scaled numbers. Where two treasures share a handler family (e.g., two distinct tiers or specializations), they must differ materially in scope, constraint, scarcity band, or build choice.
  - **Mandatory Per-Life Caps on Permanent Gains (P0)**: Any treasure granting permanent stats, purity, root mutation, lifespan, vein/abode upgrades, or Dao points MUST enforce a strict per-life cap (`max_uses` or one-time flag in `TreasureEffects` + `ENGINE_SPEC.md`), preventing infinite auction/event snowballing.

---

## 2. Economic & Balance Sanity (Repo Formulas)

All numerical fields must hold up under `ItemFactory` Formula B, `Alchemy` F1–F4, `TradeGoods` Formula J, `HerbFit` Formula G, `CaveAbode` F1–F3, `MoneyLedger` conservation (`|gap| == 0`), and equilibrium market price bands `[0.9, 1.15]`.

### 2.1 Spirit Herbs Economic Bounds
- **Value & Seed Ladder by Rarity**:
  | Rarity | `mature_years` | `base_value` (LT) | `seed_price` (LT) | `seed / base` Ratio | Notes |
  |---|---|---|---|---|---|
  | **R1** | `1–3` | `2–8` | `2–6` | `0.70–1.00` | R1 may sit near `1.0×` so plots don't print free stones at L1 |
  | **R2** | `5–12` | `10–28` | `7–20` | `0.60–0.85` | Strictly `seed_price < base_value` |
  | **R3** | `15–35` | `40–85` | `25–55` | `0.55–0.75` | `density_need = 1.0` |
  | **R4** | `40–70` | `130–300` | `75–180` | `0.50–0.65` | `density_need = 1.2` |
  | **R5** | `60–120` | `380–1,200` | `200–600` | `0.40–0.60` | `density_need = 1.5` |
  | **R6** | `100–150` | `2,200–4,500` | `900–2,000` | `0.35–0.50` | `density_need = 1.8` |
- **No Hyper-Faucet Plot Yield (Spirit Herbs F3)**:
  - Check raw mature-harvest yield per herb-year: `(base_value - seed_price) / mature_years`.
  - Reference ceiling from existing catalogue: R2 `1.0`, R3 `0.75`, R4 `1.2`, R5 `8.3` (`anh_tam_lien`), R6 `18.0` (`hoa_than_qua`).
  - **Hard Cap (P0)**: No new herb may exceed `1.35×` the existing ceiling for its rarity band (`R3 <= 1.5`, `R4 <= 2.5`, `R5 <= 11.0`, `R6 <= 24.0` LT/herb-year at `h=1, fit=1`).
- **Climate Parameters**: `temp_ideal` and `rain_ideal` in `[5, 95]`; `temp_tol` and `rain_tol` in `[15, 25]` (`20–25` standard; never `< 15` unless an R5–R6 specialty verified `fit >= 0.6` on `>= 2` continent regions, never `> 30` which flattens regional identity).

### 2.2 Alchemy Pills Economic & `dan_doc` Bounds
- **Craft Margin Formula J (with Alchemy F2 Fuel — P0)**:
  - Let `V_in = sum(ing.value)` across all element-value ingredients, and `fuel = ceil(0.05 * price)`.
  - `margin = (0.60 * price * yield) / (1.10 * V_in + fuel)`
  - `profit = 0.60 * price * yield - (1.10 * V_in + fuel)`
  - **Target Band**: `margin` in **`[1.20, 2.00]`** (Alchemy F4 target `1.80`).
  - **Hard Gate (P0)**: Every new non-breakthrough recipe MUST have `margin` in **`[1.15, 2.20]`** (own-use specialty pills below `1.15` require explicit rationale in `ENGINE_SPEC.md`, and **ZERO** recipes may hit the Formula J warning `margin > 2.50 AND profit >= 600`!).
  - **Ingredient `usual` Validity (P0)**: Every ingredient `{element, value, usual}` must name an existing or Act X herb whose `element`/`elements` contains `element`, with `value >= base_value(usual)` (at least 1 mature unit equivalent) so NPC workshops (`CraftEconomy`) draw sane pools without destabilizing market price indices `[0.9, 1.15]`.
- **Cultivation (`tu_vi`) Scaling & `dan_doc` Brake**:
  - Calibrated against `cultivation_realms.json` (`climb_total` / `base_rate` per season):
    | `realm_scale` | `climb_total` | `base_rate` | Clean `tu_vi` / swallow | Clean `toxicity` | Fierce `tu_vi` / swallow | Fierce `toxicity` |
    |---|---|---|---|---|---|---|
    | `luyen_khi` | `1,025` | `10` | `25` (existing) | `6` | `45–65` | `14–20` |
    | `truc_co` | `5,600` | `25` | `150` (existing) | `10` | `260–360` | `20–28` |
    | `ket_dan` | `42,000` | `60` | `650–950` | `8–12` | `1,400–2,000` | `22–32` |
    | `nguyen_anh` | `276,000` | `150` | `3,500–5,500` | `10–14` | `7,500–11,000` | `25–35` |
    | `hoa_than` | `1,850,000` | `400` | `18,000–28,000` | `10–15` | `40,000–60,000` | `28–40` |
  - **No `0`-Toxicity `tu_vi` Pills (P0)**: Every `tu_vi` pill MUST carry `toxicity >= 5` so the `dan_doc` brake (`1 - dan_doc / 100`) always governs consumption pacing.
  - **Cleanse & Recovery Economy**: `dan_doc` cleanse pills carry `toxicity: 0`; `tam_ma` / `heal_pct` carry `toxicity: 0..6`. Higher-tier cleanse pills must scale `price` and `V_in` proportionally so washing fierce-pill toxicity is a real spirit-stone + herb investment, not a free loop.
  - **Progression Monotonicity**: `min_level` (`1..9`), `difficulty` (`40..85`), `xp` (`25..500`), and `yield` (`1..2`) must rise cleanly with realm/price tier.
  - **Permanent Pill Caps**: `stat` (`+2..+4`, `max_uses: 2..3`), `purity` / `element_purity` (`+5..+10`, `max_uses: 2..3`), `lifespan` (`+15..+35` years, `max_uses: 1..2` — total cumulative lifespan from all pills must never rival an entire realm jump's lifespan grant).

### 2.3 Cave Abode Formations Economic Bounds
- `cost_lt`: `80..280` LT; `cost_growth`: `2.5` standard (`2.2..2.8` allowed with rationale); `materials_per_level`: `1` (or `2` for apex); `material_rarity`: `1..3`; `upkeep_lt_per_level`: `6..20` LT/year (before Thổ purity cut).
- `max_level`: `5` display hint (note: standing abode arrays are uncapped in code beyond `Trận Pháp skill + 1` and `grade_surcharge` above `grade + 2`, so `per_level` MUST stay bounded even at L6–L10 with `formation_power_pct`!).
- **Soft-Cap Check**: Evaluate `per_level * 5 * 1.5` (L5 with +50% formation power) for every array:
  - Craft success (`alchemy_success`, `refining_success`, `talisman_success`): failure-divider stats — `per_level` in `4.0..8.0` (L5×1.5 = `+30..+60`, strong without trivializing skill/purity).
  - Percentage combat/cultivation/pill/companion stats (`pill_effect_pct`, `companion_power_pct`, `tam_ma_resist_pct`, `qi_deviation_pct`): `per_level` in `3.0..10.0` (sign-verified!).
  - Flat decay/stealth stats (`dan_doc_decay`, `stealth`): `dan_doc_decay` `0.4..0.8`/lv (base natural decay is `1.0`/season!), `stealth` `3.0..6.0`/lv.

### 2.4 Heavenly Treasures Scarcity & Value Bounds
- **Rarity**: Strictly `4..6` (`R4`: Trúc Cơ/Kết Đan turning-point relic; `R5`: Kết Đan/Nguyên Anh rare treasure; `R6`: Nguyên Anh/Hóa Thần apex treasure).
- **`base_value` Alignment**:
  - `R4`: `800..3,000` LT
  - `R5`: `3,500..15,000` LT
  - `R6`: `18,000..65,000` LT
- Values must align with `events_budgets.json` realm ceilings (`600 / 5,000 / 40,000 / 300,000`) and Great-Seat Auction house reserves (`1.15× base_value`) without breaking `MoneyLedger` (`|gap| == 0`).

---

## 3. Narrative & Provenance Depth (`lore` Field Craft Gate)

Every new entry (`59`) — and any existing entry given new `lore` — carries two distinct bilingual text layers:
- **`desc`**: Crisp, exact mechanical/functional summary (`<= 140` chars VI, `<= 150` chars EN).
- **`lore`**: Vivid 1–2 sentence classical xianxia provenance/craft vignette (`80..220` chars VI, `90..240` chars EN).

### 3.1 Zero Stat-Parroting & Swap-Test (P0 AUTO-VETO)
- **BANNED in `lore` (Stat / Desc Echo)**:
  - Restating numbers, modifiers, realm caps, use limits, or `desc` wording (*"Tăng 15 năm thọ nguyên, dùng tối đa 2 lần"* / *"Grants +10% alchemy success while at home"* / *"Restores vitality and cleanses pill toxicity"*).
  - Generic encyclopedia filler (*"Một loại linh thảo quý hiếm chứa nhiều linh khí hệ Hỏa"* / *"A rare fire-attribute herb prized by alchemists across the realm"*).
- **REQUIRED in `lore`**: At least one concrete, sensory, craft-grounded, or world-anchored detail invisible in the mechanical block: a harvest omen, soil scent, kiln slag color, array stone hum, physical side-effect, market forgery tell, or real *A Thousand Dao* region/sect craft lineage (`CANON_HOOKS.md`).
- **Irreplaceable Swap-Test (P0 AUTO-VETO)**: If swapping out the entry's name lets the `lore` fit 4+ other entries in the same pack without feeling wrong, **P0 VETO**.

### 3.2 Six Craft-Domain Provenance Angles (Mandatory Rotation)
Every entry should tag an `angle` (matching `PACK_SCHEMA.md`) and embody it concretely:

| Angle Key | Core Focus | Concrete Texture Examples |
|---|---|---|
| `material_craft` | Botanical quirk, harvest window, mineral/array-plate craft detail | Dew beads freeze on its serrated leaf before dawn; array stakes split cleanly only when cut along winter-felled ironwood grain. |
| `process_tell` | Cauldron flame control, slag/smoke omen, array hum, tempering habit | Turns the cauldron rim matte indigo three breaths before coalescing; veterans listen for a dry bell-crack before dousing the hearth. |
| `continent_origin` | Specific `world_continent.json` region, biome, or active/fallen sect lineage (`CANON_HOOKS.md`) | Harvested along the salt-crusted ledges of Hàn Sương Châu; old apothecaries of Đan Huyệt Châu still wrap the stems in oiled lotus bark. |
| `sensory_price` | Quiet physical aftertaste, lingering mark, subtle backlash or environment tell | Leaves copper tang under the tongue for half a season; moths circle the sealed jade jar through closed shutters; dulls hearth ash pale gray. |
| `trade_ledger` | Market counterfeit tell, herb-picker taboo, sect rationing, auction provenance | Merchants test true berries against cold bronze—fakes leave a yellow smear; outer halls ration two stalks per furnace season. |
| `historical_trace` | Eccentric master's margin note, war-era field workaround, ruined-abode shard, mortal trade root | First noted in an apothecary's flood-year ledger when mountain roads closed; its seven-stake layout began as a salt-kiln draft baffle. |

### 3.3 Per-Pack Diversity, Opener & Jaccard Quotas
- **Banned Template Openers (P0 AUTO-VETO)**:
  - **VI**: `"Một loại linh thảo..."`, `"Một loại đan dược..."`, `"Một tòa trận pháp..."`, `"Một kiện chí bảo..."`, `"Linh thảo này..."`, `"Đan dược này..."`, `"Trận pháp này..."`, `"Bảo vật này..."`, `"Tương truyền..."`, `"Được luyện từ..."`, `"Tạo ra từ..."`.
  - **EN**: `"A rare herb..."`, `"A precious pill..."`, `"An ancient formation..."`, `"A heavenly treasure..."`, `"This herb..."`, `"This pill..."`, `"This formation..."`, `"This treasure..."`, `"Legend says..."`, `"Said to be..."`, `"Brewed from..."`, `"Forged from..."`.
- **Banned Cliché Closers**: Never repeat stock tails (*"...vẫn còn lưu truyền tới nay"* / *"...prized by cultivators everywhere"* / *"...few mortals ever behold"*).
- **Per-Pack Distribution Caps**:
  | Pack | New Entries | Min Angles Used | Max Single Angle Share | Max Identical 3-Word Opener | Within-Pack Jaccard Cap |
  |---|---|---|---|---|---|
  | **Herbs** | `17` | `>= 5/6` | `<= 30%` (`<= 5`) | `<= 1` repeat (max `2` occurrences) | `< 0.45` (P1), `>= 0.55` (P0) |
  | **Pills** | `22` | `>= 5/6` | `<= 30%` (`<= 6`) | `<= 1` repeat (max `2` occurrences) | `< 0.45` (P1), `>= 0.55` (P0) |
  | **Formations** | `9` | `>= 4/6` | `<= 3` entries | `0` repeats (every opener unique) | `< 0.45` (P1), `>= 0.55` (P0) |
  | **Treasures** | `11` | `>= 5/6` | `<= 3` entries | `0` repeats (every opener unique) | `< 0.45` (P1), `>= 0.55` (P0) |
- **Paired Sibling Contrast**: Clean vs Fierce cultivation pills of the same realm MUST contrast sharply in craft process, scent, and physical price—never recycle the same anecdote or sensory motif across siblings.

### 3.4 Rarity & Tier Weight Scaling (P0 for Gross Mismatch)
| Band | Scope | Required Register & Weight | Auto-VETO Mismatch |
|---|---|---|---|
| **Low** | R1–R2 herbs, Luyện Khí–Trúc Cơ pills, basic upkeep arrays (`upkeep <= 8`) | Earthy, utilitarian, rustic: ditch banks, outer-court rations, chipped clay pots, cheap lime stakes, practical herb-picker habits. | Ancient immortals, cosmic thunder, or mythic prophecy attached to an R1–R2 grass or cheap Luyện Khí pill. |
| **Mid** | R3–R4 herbs, Kết Đan pills, specialized craft/ward arrays, R4 treasures | Regional workshop pedigree, inner-court ledgers, stubborn artisan craft quirks, tangible physical/meridian costs. | Empty fluff with no physical anchor, or world-ending hyperbole on a Kết Đan staple. |
| **High / Apex** | R5–R6 herbs, Nguyên Anh–Hóa Thần elixirs, apex arrays, R5–R6 treasures | Sparse, cold **historical stillness**: weight conveyed through quiet restraint, long intervals, sealed jars, hushed auction halls, irreversible choices. | Anime boasts (*"shatters heaven and earth"*, *"unrivaled beneath the Nine Heavens"*), exclamation marks, or loud exposition. |

---

## 4. P0 / P1 / P2 Grading Rubric & Wave 2 Approval Bar

Every Wave 2 pack review by `@a10-critic-craft` will output a structured defect table with exact item IDs, severity (`P0` / `P1` / `P2`), and concrete fix instructions.

### Severity Definitions
- **`P0` (Blocker — AUTO-VETO)**:
  1. **Clone / Redundancy**: Duplicate herb `(element/elements, rarity, climate_band)`, duplicate pill `(effect_archetype, realm, tradeoff)`, duplicate formation `stat`, or duplicate treasure handler+role.
  2. **Broken Engine Contract**: Invalid `thien_phu` key (e.g. `than_thuc` instead of `than_hon`), dead/unwired `StatSheet` key, wrong modifier sign, unapproved `effect.type`, invalid `usual` herb not listing that element, mutation of any of the 4 calibrated breakthrough recipes, or missing per-life cap on permanent-gain pills/treasures.
  3. **Broken Economy / Balance**: Pill Formula J margin outside `[1.15, 2.20]` (without approved own-use waiver) or triggering `margin > 2.5 & profit >= 600`; herb with `< 2` (or `0`) viable `fit >= 0.6` regions on `world_continent.json`; R2–R6 herb with `seed_price >= base_value` or hyper-faucet yield exceeding §2.1 cap; `0`-toxicity spammable `tu_vi` pill; missing repeatable T2–T4 pills for Market `#20` OQ #2b; treasure rarity `< 4` or economy-breaking `base_value`.
  4. **Craft / Narrative Auto-VETO**: `lore` parrots stats or echoes `desc`; fails Swap-Test; uses a banned template opener; missing/empty `lore`; within-pack Jaccard `>= 0.55`; gross rarity-tone mismatch (cosmic hyperbole on low-tier or anime boasts on apex).
- **`P1` (Major — MUST FIX BEFORE APPROVAL)**:
  1. **Weak Mechanical Contrast**: Clean vs Fierce `tu_vi` pair insufficiently separated (`< 35%` gap in `tu_vi` or `toxicity`); formation upkeep/cost out of proportion to `per_level` utility; treasure feels like a flat stat bump rather than a build turning point.
  2. **Curve / Telemetry Drift**: Pill margin in `[1.15, 1.20)` or `(2.00, 2.20]` without clear justification; non-monotonic `min_level` / `difficulty` / `xp`; non-specialty herb with only `2` viable `fit >= 0.6` regions instead of `>= 3`; formation `per_level` overly strong at L5×1.5.
  3. **Narrative Variety / Craft Slip**: Angle distribution breaks §3.3 quotas (`> 30%` single angle or `< min angles`); 3-word opener repeat exceeds §3.3 cap; within-pack Jaccard in `[0.45, 0.55)`; sibling entries reuse a sensory motif; `desc` misstates exact numbers/caps or exceeds char cap.
- **`P2` (Minor — Polish Suggestion, Non-Blocking)**:
  - Sharper craft verb, slightly tighter phrasing, extra contrast between adjacent rarities, or optional touch-up on untouched legacy entries.

### Wave 2 Verdict Policy
- **`APPROVED`**: **`0 P0`** and **`0 P1`** (plus validator `check_act10_craft.py` PASS on that pack).
- **`CHANGES_REQUESTED`**: Any `>= 1 P0` or `>= 1 P1`. Author fixes every listed ID and re-tags `@a10-critic-craft` for fast diff + full-pack metric re-audit.
