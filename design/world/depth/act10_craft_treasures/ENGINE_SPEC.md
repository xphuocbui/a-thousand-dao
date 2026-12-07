# Act X Engine, Systems & Economy Specification (`ENGINE_SPEC.md`)

**Owner:** `@a10-engine` (Engine, Systems & Economy Architect)  
**Scope:** Wave 0 architecture lock & Wave 3 targeted engine/UI extension blueprint for **Act X: Elixirs, Arrays & Heavenly Treasures** (`+17` Spirit Herbs → `28`, `+22` Pill Recipes → `34`, `+9` Cave Abode Formations → `12`, `+11` Heavenly Treasures → `14`).  
**Baseline Verified:** Live codebase (`src/`, `assets/data/`, `assets/map/continent_11_grid.bin`, `tests/`). Zero edits made to `src/` or `assets/data/` in Wave 0.

---

## 1. Spirit Herbs (`assets/data/items_herbs.json`: `11 -> 28`, `+17` New Herbs)

### 1.1 Exact JSON Schema & Invariants
Each entry in `items_herbs.json["herbs"]` MUST supply:

```json
{
  "id": "snake_case_unique",
  "name": "Classical Hán-Việt Name",
  "element": "primary_base_or_variant_id",
  "elements": ["primary_id", "secondary_base_id"],
  "mature_years": 25,
  "base_value": 55,
  "seed_price": 38,
  "rarity": 3,
  "desc": "Concise mechanical/botanical tooltip.",
  "temp_ideal": 40,
  "temp_tol": 20,
  "rain_ideal": 55,
  "rain_tol": 20
}
```

**Hard Engine Rules Locked:**
1. **ALL 17 new herbs MUST have `"elements"` with length `>= 2` (`ItemFactory.is_basic_herb(h) == false`).**
   - *Why:* `ItemFactory.is_basic_herb(t)` (`src/gameplay/items/item_factory.gd:220`) returns `herb_elements(t).size() <= 1`.
   - `HerbField.seed_catalog(realm_index)` (`src/gameplay/crafting/herb_field.gd:62`) allows **every** basic herb at Realm 0 (`Luyện Khí`) regardless of rarity! Giving all 17 new herbs `elements.size() >= 2` preserves the exact 5 canonical basic herbs (`ngung_khi_thao`, `thiet_tuyen_thao`, `thanh_tam_lien`, `hoa_linh_chi`, `hoang_tinh_sam`), preserves `Alchemy._basic_by_el` and `basic_pool` priority (`alchemy.gd:44,222`), and strictly enforces `seed_rarity_by_realm: [3, 4, 5, 6, 6]`.
2. **Variant-Element Herbs (`bang`, `loi`, `phong`, `quang`, `am`, `huyet`, `hu_khong`, `hon_don`) — Answer to `@a10-xianxia-expert` #379:**
   - Setting primary `"element"` to the variant ID (e.g. `"element": "bang"`) is **100% supported** across `GameData.element_name()` (`game_data.gd:339`), `GameData.element_label()` (`game_data.gd:352`), `LocaleFormat.element_name()` / `element_display()` (`locale_format.gd:600,622,721`), `ItemCard`, `WikiData`, `QueryEconomy`, `TradeGoods`, and `MapProduction`!
   - **MANDATORY:** Every variant herb MUST pair its variant ID with at least one base parent element in `"elements"` (e.g. `["bang", "thuy"]`, `["loi", "hoa", "kim"]` or `["loi", "kim"]`, `["phong", "moc"]`, `["quang", "hoa"]`, `["am", "thuy"]`, `["huyet", "hoa"]`, `["hu_khong", "tho"]`, `["hon_don", "moc", "tho"]`).
   - *Why:* `HerbFit.fit_value()` (`src/gameplay/world/herb_fit.gd:78-85`) evaluates **`max(f_e)` over `elements`**. On `world_continent.json`, `huyet`, `hu_khong`, and `hon_don` have **0** places with `qi.variants[v] > 0`, and `phong` has only 5 places (all with `density <= 1.04`). Pairing a base element guarantees `>= 3` high-fit regions (`fit >= 0.6`) on the continent while still rewarding true variant hotspots (`elem_full_share_variant = 15` vs `elem_full_share = 25`), AND lets `Alchemy` and `QueryEconomy._good_crafting_uses` match the herb cleanly to base-element recipes (`economy_query_test.gd:251` asserts `used_in_crafts.size() >= 1` for EVERY herb!).
3. **CRITICAL ECONOMY CAP — ZERO new R1 herbs; at most 2–3 narrow-climate R2 herbs (`tol <= 20`):**
   - *Empirical Finding:* `MapProduction.local_output()` (Formula H2, `map_production.gd:314-325`) sums `fit * omega^(rarity - 1)` (`omega = 0.5`) across all fitting herbs at every settlement, whereas wild `herb_site` output is fixed by site grade and split.
   - Baseline settlement herb output on Continent 11 is `~67,455` (`R1: 48,327 | R2: 15,544 | R3: 2,794 | R4: 516 | R5: 264 | R6: 9`), placing settlement herb share `lh / by_kind.herb` at `~33%` inside `tests/unit/world/map_production_test.gd:106`'s hard band **`[0.25, 0.40]`** (and total non-mine value inside **`320,000 ± 64,000`**).
   - Adding a single broad R1 herb adds `~16,000` (+24%!) and risks breaching `0.40`. Recommended rarity budget across the **+17 new herbs**:
     - **R1:** `0` new (keep 3 existing)
     - **R2:** `2` new (narrow climate `temp_tol <= 20, rain_tol <= 20`, adds `~4,000–6,000`)
     - **R3:** `4` new (adds `~4,000–5,000`)
     - **R4:** `5` new (adds `~1,500–2,000`)
     - **R5:** `4` new (adds `~500`)
     - **R6:** `2` new (adds `~20`)
     - Total delta `~+10,000` → shifts `lh / by_kind.herb` to `~36%` (safely centered in `[0.25, 0.40]`).
4. **Formula B Pricing & Aging (`items_herbs.json["equivalent"]`):**
   - `s = 0.1, x_k = 3, d = 0.45, K_y = 30, D_y = 10`.
   - `base_value` progression aligned with existing catalogue: R2 `12–24 LT`, R3 `35–75 LT`, R4 `120–220 LT`, R5 `380–950 LT`, R6 `2,000–3,200 LT`. `seed_price` typically `0.40–0.75 × base_value`.
5. **Economy / Market Auto-Discovery:**
   - `TradeGoods.class_of()` automatically maps herbs by rarity band (`R1–R2 → herb1`, `R3–R4 → herb2`, `R5–R6 → herb3`).
   - `WorldBuilder._step_herb_grounds()`, `MapProduction`, `WorldEconomy.class_ids()`, `Market.restock_raw()`, `Codex.BOOK_HERBS`, and `WikiData` pick up all new herbs dynamically via `gd.herbs()`.
   - **Breakthrough main herb invariant:** Do NOT add new `"breakthrough"` pill recipes (`Market.breakthrough_main_herbs()` MUST stay exactly `["hoang_tinh_sam", "kim_tuy_qua", "anh_tam_lien", "hoa_than_qua"]`).

### 1.2 Empirically Verified Formula G Climate Bands (`world_continent.json` + `continent_11_grid.bin`)
Formula G (`herb_fit.gd:66-92`): `fit = f_e * f_T * f_R * f_D`, with `elem_floor = 0.3`, `elem_full_share = 25`, `elem_full_share_variant = 15`, `fall = 30`, `density_need_by_rarity = [0, 0, 0, 1.0, 1.2, 1.5, 1.8]`, `climate_index: t_c = [-10, 40]°C`, `r_mm = [0, 1600] mm`. A wild herb ground requires **`fit >= 0.60`** (`map_resources.json`).

**Measured High-Share Envelopes Across All 1,494 Continent Places (p10 / median / p90):**

| Element | D ≥ 1.0 (R3) Regions & T / R | D ≥ 1.2 (R4) Regions & T / R | D ≥ 1.5 (R5) Regions & T / R | D ≥ 1.8 (R6) Regions & T / R |
|---|---|---|---|---|
| **`kim`** | 17 regs · T `9/37/59` · R `18/52/100` | 16 regs · T `6/37/58` · R `16/58/100` | 12 regs · T `1/32/56` · R `22/94/100` | 5 regs · T `24/43/57` · R `22/100/100` |
| **`moc`** | 19 regs · T `19/32/71` · R `37/52/89` | 16 regs · T `21/32/71` · R `37/52/89` | 5 regs · T `19/32/57` · R `46/58/100` | 3 regs · T `24/57/57` · R `46/100/100` |
| **`thuy`** | 18 regs · T `18/36/73` · R `41/61/100` | 15 regs · T `20/38/72` · R `44/80/100` | 5 regs · T `17/33/59` · R `48/83/100` | **0 places** (R6 `thuy` MUST pair `kim`/`tho`/`moc`!) |
| **`hoa`** | 15 regs · T `28/53/72` · R `15/67/100` | 11 regs · T `28/53/70` · R `14/36/100` | 5 regs · T `26/45/57` · R `19/20/80` | 2 regs · T `39/53/56` · R `19/19/20` (pair `kim`/`tho` for `>=3` regs!) |
| **`tho`** | 20 regs · T `11/41/60` · R `17/41/100` | 16 regs · T `8/40/59` · R `16/43/100` | 13 regs · T `1/32/56` · R `20/80/100` | 5 regs · T `24/43/57` · R `20/100/100` |

**Measured Variant Qi Hotspots (`qi.variants[v] > 0`):**
- **`bang`** (23 places / 15 hg, 6 regs `[6, 7, 8, 15, 18, 19]`): `T = 0..56`, `R = 19..100`, `D = 0.77..2.26` → recommended band `T: 20..30 ± 20`, `R: 45..65 ± 20` (paired `["bang", "thuy"]` or `["bang", "kim"]`).
- **`loi`** (21 places / 14 hg, 4 regs `[7, 15, 16, 19]`): `T = 1..54`, `R = 100`, `D = 1.01..2.00` → recommended band `T: 35..45 ± 20`, `R: 80..95 ± 20` (paired `["loi", "kim"]` or `["loi", "hoa", "kim"]`).
- **`phong`** (5 places / 3 hg, 3 regs `[14, 18, 19]`): `T = 31..46`, `R = 13..24`, `D = 0.77..1.04` → recommended band `T: 38..48 ± 20`, `R: 25..40 ± 20` (paired `["phong", "moc"]` or `["phong", "tho"]`).
- **`quang`** (9 places / 6 hg, 4 regs `[6, 7, 8, 16]`): `T = 0..42`, `R = 24..100`, `D = 1.18..1.76` → recommended band `T: 35..45 ± 20`, `R: 45..65 ± 25` (paired `["quang", "hoa"]` or `["quang", "kim"]`).
- **`am`** (29 places / 16 hg, 10 regs `[3, 9, 12..19]`): `T = 15..68`, `R = 14..100`, `D = 0.30..1.66` → recommended band `T: 30..45 ± 20`, `R: 40..60 ± 20` (paired `["am", "thuy"]` or `["am", "tho"]`).
- **`huyet` / `hu_khong` / `hon_don`**: `0` natural map variant places → MUST pair with base element (`["huyet", "hoa"]`, `["hu_khong", "tho"]` or `["hu_khong", "kim"]`, `["hon_don", "tho", "moc"]`) using a `T = 30..55 ± 20..25, R = 30..75 ± 20..25` band so `>= 3` regions reach `fit >= 0.60`.

**Validator Rule (`check_act10_craft.py`):** Evaluate exact Formula G on `world_continent.json` + `continent_11_grid.bin`: EVERY new herb MUST have **`>= 3` distinct regions with `fit >= 0.60`** (and `>= 3` wild `herb_ground` regions for R2–R5; `>= 2` wild `herb_ground` regions for R6), and total settlement herb output delta must keep `lh / by_kind.herb` inside `[0.25, 0.40]`.

---

## 2. Alchemy Pill Recipes (`assets/data/items_recipes.json`: `12 -> 34`, `+22` New Pills)

### 2.1 Confirmed Exact `thien_phu` Stat Keys (`assets/data/character_attributes.json`)
| Key | Hán-Việt | Role | Existing Pill? |
|---|---|---|---|
| `ngo_tinh` | Ngộ tính | Comprehension, technique power, breakthroughs, alchemy | None (add in Act X) |
| `can_cot` | Căn cốt | Physique, max khí huyết | `huyet_khi_dan` (+2, max 3) |
| `than_hon` | Thần hồn | Soul strength (**BASE of `than_thuc`** — NEVER use `"than_thuc"`!) | None (add in Act X) |
| `khi_van` | Khí vận | Fortune, crafting crits, rare finds | None (add in Act X) |
| `dao_tam` | Đạo tâm | Dao heart, resists tâm ma & qi deviation | None (add in Act X) |
| `mi_luc` | Mị lực | Presence, NPC attitude & shop prices | Optional / spare |

### 2.2 Existing & Wave 3 `PillEffects.consume()` Handlers
**Existing `effect.type` handlers (`src/gameplay/items/pill_effects.gd`):**
- `"tu_vi"`: `{"type": "tu_vi", "value": float, "realm_scale": "luyen_khi"|"truc_co"|"ket_dan"|"nguyen_anh"|"hoa_than"}`
- `"dan_doc"`: `{"type": "dan_doc", "value": float < 0}` (respects `cleanse_potency_floor = 0.25`)
- `"tam_ma"`: `{"type": "tam_ma", "value": float < 0}` (respects `cleanse_potency_floor = 0.25`)
- `"heal_pct"`: `{"type": "heal_pct", "value": float 1..100}`
- `"stat"`: `{"type": "stat", "stat": <thien_phu_key>, "value": float, "max_uses": int}` (clamped `1..100`, scaled via `talent_gain(value, m)`)
- `"lifespan"`: `{"type": "lifespan", "value": float, "max_uses": int}` (adds `value * m` to `c.lifespan_bonus`, subject to `CultivationRules.lifespan_bonus_curved`)
- `"purity"`: `{"type": "purity", "value": float, "max_uses": int}` (raises `c.linh_can.weakest_element(gd)` via `purity_gain(value, m)`, cap `100`)
- `"breakthrough"`: `{"type": "breakthrough", "tag": String}` (**LOCKED — do NOT add new breakthrough recipes!**)

**New Wave 3 Targeted Extensions to `PillEffects.consume()` & `ItemCard._pill_effect_summary()`:**
1. **`"element_purity"`** — Element-targeted root purification (1 pill per base element: `kim`, `moc`, `thuy`, `hoa`, `tho`):
   - **JSON:** `{"type": "element_purity", "element": "kim"|"moc"|"thuy"|"hoa"|"tho", "value": 5, "max_uses": 2}`
   - **Pre-checks (`PillEffects.consume`):**
     - Enforce `max_uses` via `c.pill_uses[item.template]`.
     - Reject (keep pill) if `not c.linh_can.elements.has(target_el)` → `"%s requires a %s spiritual root."`.
     - Reject (keep pill) if `c.linh_can.purity(target_el) >= 100.0` → `"%s can do nothing: your %s root is already at full purity."`.
   - **Effect:** `c.linh_can.raise_purity(gd, target_el, purity_gain(float(fx.value), m))` (capped at `100.0`, recomputes derived variants); appends `{"what": "purity", "id": target_el, "from": before_p, "to": after_p}` to `changes` so `GameSession.use_item` logs `player_root_purified` automatically.
   - **`ItemCard._pill_effect_summary`:** `"+%s %s purity" % [_fmt_num(fval), gd.element_label(str(fx.get("element", "")))]`.
2. **`"dual_cleanse"`** — High-tier dual washing of BOTH `dan_doc` and `tam_ma`:
   - **JSON:** `{"type": "dual_cleanse", "dan_doc": -45, "tam_ma": -30}` (both values `< 0`; optional `"toxicity": 0`).
   - **Cleanse Floor (`pill_effects.gd:53`):** Add `"dual_cleanse"` to `str(fx.type) in ["dan_doc", "tam_ma", "dual_cleanse"]` so `cleanse_potency_floor = 0.25` applies even at high `dan_doc`!
   - **Pre-check:** Reject (keep pill) if `c.dan_doc <= 0.0 and c.tam_ma <= 0.0` → `"%s can do nothing: both đan độc and tâm ma are already clear."`.
   - **Effect:** `c.dan_doc = maxf(c.dan_doc + float(fx.dan_doc) * m, 0.0)` and `c.tam_ma = maxf(c.tam_ma + float(fx.tam_ma) * m, 0.0)`.
   - **`ItemCard._pill_effect_summary`:** `"%s đan độc, %s tâm ma" % [_signed_num(float(fx.get("dan_doc", 0.0))), _signed_num(float(fx.get("tam_ma", 0.0)))]`.

### 2.3 Realm `tu_vi` Scaling & Market Tier Band Alignment (`pill_band_edges`)
`items_rarity.json["pill_band_edges"] = [20, 150, 1500, 8000, 60000]`. `Market._get_static_stock_pools()` (`market.gd:64-74`) automatically populates Tier-1 settlement shelves (`pill_buckets[0..4]`) with **repeatable** pills (no `breakthrough`, no `max_uses`) using `CraftEconomy.tier_of(gd, price) - 1`. Previously `pill_buckets[2..4]` (`KD`, `NA`, `HT`) were **empty**!

| Realm (`realm_scale`) | `climb_total` / `base_rate` | Market Bucket & Price Band | Clean `tu_vi` Pill (Low Tox) | Fierce `tu_vi` Pill (High Yield / High Tox) | `min_level` / `difficulty` |
|---|---|---|---|---|---|
| `luyen_khi` | `1,025` / `10` | `pill1` (`<= 20 LT`) | *Existing:* `tu_khi_dan` (`+25`, tox `6`, `12 LT`) | Fierce LK: `+45..50`, tox `14..16`, `18..20 LT` | `1..2` / `40..48` |
| `truc_co` | `5,600` / `25` | `pill2` (`21..150 LT`) | *Existing:* `hoang_long_dan` (`+150`, tox `10`, `90 LT`) + Clean TC (`+115..125`, tox `4..5`, `75..85 LT`) | Fierce TC: `+250..280`, tox `20..22`, `130..145 LT` | `2..4` / `55..65` |
| `ket_dan` | `42,000` / `60` | `pill3` (`151..1,500 LT`) | Clean KD: `+700..850`, tox `6..8`, `450..650 LT` | Fierce KD: `+1,350..1,600`, tox `20..24`, `950..1,300 LT` | `4..6` / `64..74` |
| `nguyen_anh` | `276,000` / `150` | `pill4` (`1,501..8,000 LT`) | Clean NA: `+3,800..4,500`, tox `8..10`, `2,600..3,800 LT` | Fierce NA: `+7,200..8,500`, tox `22..26`, `5,200..7,000 LT` | `6..7` / `72..80` |
| `hoa_than` | `1,850,000` / `400` | `pill5` (`8,001..60,000 LT`) | Clean HT: `+22,000..26,000`, tox `10..12`, `16,000..24,000 LT` | Fierce HT: `+40,000..48,000`, tox `26..30`, `32,000..45,000 LT` | `7..9` / `78..88` |

**Economy & Ingredient Rules:**
- Every non-breakthrough recipe ingredient uses `{"element": "<base_or_variant>", "value": <number>, "usual": "<existing_or_new_herb_id>"}` where `usual` MUST exist in `items_herbs.json` AND list `element` in its `herb_elements(h)`!
- `price * yield` should be `>= 1.25 × sum(ingredient.value)` so NPC workshops (`CraftEconomy`) run profitable margins without negative spread, and `price <= events_budgets.json per_realm[r].pill_price_max`.
- Permanent `max_uses > 0` pills (`stat`, `element_purity`, `lifespan`) automatically route to **Tier-2 Pavilion/Auction/Barter** (`MarketAppraisal.is_permanent_max_uses_pill`) and `MarketAuctions.spawn_house_max_uses_pill()`.

---

## 3. Cave Abode Formations (`assets/data/crafting_formations.json`: `3 -> 12`, `+9` New Arrays)

### 3.1 Verified Live `StatSheet` Keys (100% Confirmed Active Readers)
`Formations.add_mods()` (`src/gameplay/crafting/formations.gd:256-277`) pushes `float(f.per_level) * float(lv) * (1.0 + sheet.total("formation_power_pct") / 100.0)` directly onto `StatSheet`.

**Verified 9 New Live Stat Keys (Zero Dead Keys!):**

| # | `stat` Key | Live Reader in `src/gameplay/` | `applies` | Suggested `per_level` | Notes / Safety Verification |
|---|---|---|---|---|---|
| 1 | `alchemy_success` | `alchemy.gd:77` (failure divider `fail / (1 + x/100)`) | `"home"` | `+8.0` | Strictly bounded `[5, 95]`% by Alchemy F1 |
| 2 | `refining_success` | `refinery.gd:240` (failure divider) | `"home"` | `+8.0` | Strictly bounded by Refining F1; complements `earth_fire_furnace` |
| 3 | `talisman_success` | `talismans.gd:387` (failure divider) | `"home"` | `+8.0` | Strictly bounded by Talismans F1; complements `talisman_altar` |
| 4 | `tam_ma_resist_pct` | `character_rules.gd:133` (`resist_factor` clamp `[0.1, 2.0]`) | `"home"` | `+10.0` | Clamped at 90% max reduction — cannot zero-out heart demons |
| 5 | `dan_doc_decay` | `character_rules.gd:84` (flat decay/season) | `"home"` | `+0.5` | Added to natural (`1.0`) + Thủy purity; respects Alchemist's Heart |
| 6 | `stealth` | `event_resolver.gd` & `stat_sheet.gd` (`+0.01/pt` hide/conceal) | `"home"` | `+5.0` | Respects Sun That Never Sets cap; hides abode / approach |
| 7 | `companion_power_pct` | `combat_power.gd:551,569` (`1 + x/100`) | `"always"` | `+6.0` | Persists while travelling (like `thanh_moc` over herb field) |
| 8 | `pill_effect_pct` | `pill_effects.gd:55` (`potency.mul`) | `"home"` | `+6.0` | Rewards returning home to swallow scarce/permanent elixirs |
| 9 | `qi_deviation_pct` | `cultivation_rules.gd:322` (`maxf(0.0, 1.0 + total/100.0)`) | `"home"` | **`-10.0`** | **VERIFIED:** Negative values multiply backlash chance down safely (`interaction_service.gd:1674` uses `-10.0`; `maxf(0.0, ...)` prevents negative probability even with high `formation_power_pct`!) |

*(Existing 3 arrays stay untouched: `tu_linh` → `density_bonus` / `home`, `thanh_moc` → `herb_growth_pct` / `always`, `ho_son` → `defense_pct` / `home`. Dead keys NEVER to use: `pill_quality_chance`, `formation_upkeep_pct`, `refining_furnace`. Combat Formations in `crafting_diagrams.json` remain strictly separate from Cave Abode Standing Arrays!)*

### 3.2 Slot, Cost & Upkeep Math (`CaveAbode` + `Formations`)
- **Abode Slots (`cave_abode.json`):** `slots_by_grade = [2, 3, 4, 5, 6]` across grades 1–5; every built standing array (`f:<id>`) competes for slots with Layer-1 `MapWorks` (`w:<id>`). Dormant arrays (`CaveAbode.sleep`) contribute `0` stats and `0` upkeep.
- **Build Cost (`formations.gd:46-55,113`):** `lt = round(cost_lt * cost_growth^(L - 1)) * 2^max(0, L - (grade + 2))`, `materials = materials_per_level * L` of rarity `>= material_rarity`. Recommended `cost_lt`: `120–320 LT`, `cost_growth`: `2.4–2.6`, `materials_per_level`: `1`, `material_rarity`: `1..3`, `upkeep_lt_per_level`: `6–18 LT/year`.
- **Upkeep (`formations.gd:164-195`):** Yearly, reduced by `clamp(tho_purity * 0.004, 0, 0.9)`. Unpaid upkeep drops the single highest-`upkeep_lt_per_level` active array by 1 level.
- **Skill Ceiling (`formations.gd:76-81`):** `max_level(c, id) = c.skill_level("tran_phap") + 1 + (Cap #15 extra_levels)`. JSON keeps `"max_level": 5` for schema parity.
- **ID Collision Guard:** Do NOT reuse any ID from `crafting_diagrams.json` or `crafting_talismans.json` (see `CANON_HOOKS.md` §3).

### 3.3 CRITICAL Wave 3 UI Extension: Building Standing Arrays in `AbodeScreen`
Inspection of `src/gameplay/session/game_query.gd:2547-2571` and `src/ui/windows/abode_screen.gd:783-863` revealed a live UX gap:
- `GameQuery.abode()` currently lists already-built arrays in `out.works` (with `next_cost: {}` instead of real cost!) and ONLY populates `out.catalogue` with Layer-1 `MapWorks` — unbuilt `crafting_formations` could only be built via terminal command!
- **Wave 3 Targeted Fix (`game_query.gd` + `abode_screen.gd`):**
  1. In `GameQuery.abode()`:
     - For built arrays in `out.works`, populate `"next_cost"` from `s.formations.build_cost(id, lv + 1)` (scaled by `CaveAbode.price_mult(gd, g, lv + 1)`, `"seasons": 1`), `"upkeep": int(d.get("upkeep_lt_per_level", 0)) * eff`, `"upkeep_unit": "year"`, `"applies": str(d.get("applies", "home"))`, `"desc": str(d.get("desc", ""))`.
     - Append all unbuilt `crafting_formations.json` entries to `out.catalogue` with `"kind": "array"`, `"applies": str(f.get("applies", "home"))`, `"upkeep": int(f.get("upkeep_lt_per_level", 0))`, `"upkeep_unit": "year"`, `"next_cost"` from `s.formations.build_cost(fid, 1)` + `"seasons": 1`, `"ok"` / `"reason"` from `s.formations.can_build(c, fid)` (or slot/skill check), and `"desc": str(f.get("desc", ""))`.
  2. In `AbodeScreen._catalogue_row()`:
     - When `str(c.get("kind", "")) == "array"`, dispatch `"action": "formation_build"` with `"args": [str(c.id)]`, display a crisp `[Home]` / `[Always]` scope tag and `/year` upkeep label, and attach a `TooltipLayer` tooltip including localized `desc` + Act X italic `lore`!

---

## 4. Heavenly Treasures (`assets/data/items_treasures.json`: `3 -> 14`, `+11` New Treasures)

### 4.1 Zero-Migration Persistence & Market Compatibility
Inspection of `src/gameplay/economy/market_eval.gd:1054-1064` confirmed that **`MarketEval._is_max_uses_reached()` ALREADY reads `effect.max_uses` on treasures and checks `c.pill_uses[item.template]`!**
- Therefore, ALL permanent/capped Heavenly Treasures MUST set `"max_uses": <int >= 1>` inside `"effect"` and increment `c.pill_uses[item.template]` upon successful consumption!
- **Result:** Zero `SAVE_VERSION` bump, zero new `Character` fields, automatic NPC auction usability filtering, and deterministic lifetime caps.

### 4.2 Exact `TreasureEffects` Handler Spec (3 Existing + 7 Clean New Handlers)
Existing handlers (DO NOT modify): `"add_element"` (`linh_can_qua`), `"unseal_item"` (`dao_an`), `"dao_glimpse_slip"` (`dao_slip`).

**New Wave 3 Handlers in `src/gameplay/items/treasure_effects.gd`:**

| `effect.type` | Exact JSON Schema | Exact Engine Behavior & Refusal Guards | UI / Modal Flow |
|---|---|---|---|
| **`variant_catalyst`** | `{"type": "variant_catalyst", "variant": "<variant_id>", "purity": [25, 45], "raise": 10, "require_parents": true, "max_uses": 1}` | Checks `max_uses` in `c.pill_uses`. If `variant` already owned: for innate (`requires == []`) raises `c.linh_can.variants[v]` by `raise` (cap `100`, refused if `>= 100`); for derived raises weakest parent in `def.requires` by `raise` (cap `-1.0`, recomputes derived). If unowned: checks `requirement_met(gd, v)` when `require_parents == true` (and `base_count <= void_max_elements` for `hu_khong`), refuses & keeps item if unmet; otherwise awakens `v` (innate rolls `purity[0..1]`, derived uses `derived_purity`), records in `rolled`, emits `changes: [{what:"variant", ...}]`. | Direct Use + Confirm (`InventoryWindow`). Logs `player_linh_can_changed` + Codex variants. |
| **`targeted_purity`** | `{"type": "targeted_purity", "raise": 12, "cap": 100, "max_uses": 2}` (`cap: -1` allows exceeding 100 for apex relics) | Checks `max_uses`. Collects owned base elements in cycle order with `cap < 0 or purity(e) < cap`. Refuses if empty. Auto-applies if only 1 eligible root; if `> 1` and `element` not in eligible, returns `{"ok": false, "needs_element": true, "options": eligible, "preview_kind": "targeted_purity", ...}` without consuming! Raises chosen root via `raise_purity(gd, el, raise, cap)` and appends `changes`. | Reuses existing `InventoryWindow.ask_element()` chooser + tailored `TreasureEffects.preview_lines()`. |
| **`cleanse_tolerance`** | `{"type": "cleanse_tolerance", "dan_doc_clear": true, "tam_ma_delta": -30, "reset_pill_uses": 1, "max_uses": 1}` | Strictly `max_uses: 1`. Refuses & keeps item if `c.dan_doc <= 0`, `c.tam_ma <= 0`, AND no **recipe** in `c.pill_uses` has count `> 0`. Clears `c.dan_doc = 0.0` (if `dan_doc_clear`), applies `tam_ma_delta` (floor `0.0`), and decrements `c.pill_uses[k]` by `reset_pill_uses` (floor `0`) **ONLY for keys where `not gd.recipe(k).is_empty()`** (strict anti-loop guard: NEVER resets treasure usage counts!). | Direct Use + Confirm. |
| **`dao_tea`** | `{"type": "dao_tea", "tree_points": 1, "stat": "ngo_tinh", "stat_value": 3, "tam_ma_delta": -15, "tu_vi_frac": 0.0, "max_uses": 1}` (sub-fields optional) | Strictly `max_uses: 1`. Adds `tree_points` to `c.tree_points`, raises optional `thien_phu[stat]` (clamped `1..100`), applies optional `tam_ma_delta` (floor `0`), and computes optional `tu_vi = tu_vi_frac * CultivationRules.stage_cost(c, gd)` returned in result dict for `GameSession.use_item()` to apply via `CultivationRules.add_tu_vi()`. | Direct Use + Confirm. |
| **`abode_vein_core`** | `{"type": "abode_vein_core", "density": 0.25, "element": "hoa"|"pick", "push": {"hoa": 20}, "max_uses": 2}` | Checks `max_uses`, `c.home_id != ""`, `c.location_id == c.home_id`, and `not home.get("qi", {}).is_empty()` (refuses & keeps if away or no home qi). If `element == "pick"`, prompts `needs_element` over the 5 base elements (reusing `ask_element()`) and builds `push = {picked: float(fx.get("push_amount", 20.0))}`. Appends `{"name": item.name, "active": true, "dD": float(fx.density), "push": push_dict}` to `home.qi["layer3"]` (naturally capped by `world_map.json` `density_cap_l3 = 1.0` & `match_cap_l3 = 0.3` and immediately boosts `LandQi.stacked_density`, `land_match`, and `HerbFit`!). | Direct Use (or `ask_element()` if `element == "pick"`). |
| **`soul_longevity`** | `{"type": "soul_longevity", "stat": "than_hon"|"dao_tam"|"can_cot"|"ngo_tinh"|"khi_van"|"mi_luc", "stat_value": 5, "lifespan_years": 30, "tam_ma_delta": -20, "vitality_full": true, "max_uses": 1}` (sub-fields optional) | Checks `max_uses`. Refuses if `stat != ""` and `c.base_stat(stat) >= 100` AND `lifespan_years <= 0` AND not restoring vitality/tam_ma. Applies `thien_phu` gain (clamped `1..100`), adds `lifespan_years` to `c.lifespan_bonus` (curved via `lifespan_bonus_curved`), restores `c.vitality = 1.0` if `vitality_full`, reduces `tam_ma`. | Direct Use + Confirm. |
| **`craft_catalyst`** | `{"type": "craft_catalyst", "skill": "dan_dao"|"luyen_khi"|"tran_phap"|"phu_luc", "xp": 200, "bonus_stat": "alchemy_success"|"refining_success"|"talisman_success"|"formation_power_pct", "bonus_value": 25.0, "duration_seasons": 8, "max_uses": 2}` | Checks `max_uses`. Grants craft skill XP via `c.add_skill_xp(skill, xp, 100.0, 9)` (reads skill config's `xp_per_level` / `max_level`), AND appends `{"source": item.name, "stat": bonus_stat, "value": bonus_value, "expires_season": abs_season + duration_seasons}` to `c.interaction_buffs` (already read by `StatSheet.build` line 1049 and persisted in `SAVE_VERSION = 3`!). | Direct Use + Confirm (`GameSession.use_item` passes `abs_season` via optional arg `ctx: Dictionary = {}`). |

### 4.3 How Heavenly Treasures Enter Play (Wave 3 Wiring)
1. **`assets/data/events_budgets.json` (`per_realm.*.treasures`):**
   - `luyen_khi`: stays `[]` (no heavenly treasures at Qi Refining).
   - `truc_co`: existing `["linh_can_qua", "dao_slip"]` + R4 treasures (`base_value <= 2,500`).
   - `ket_dan`: add R5 treasures (`base_value 2,500–8,000`).
   - `nguyen_anh` & `hoa_than`: add R6 apex treasures (`base_value 8,000–30,000`).
2. **Periodic Auctions (`market_auctions.gd`, `market_auctions_pool.gd`, `economy.json`):**
   - Add `"treasure"` to `_HOUSE_CATS` (9 categories).
   - Update `economy.json["auction"]["house_category_weights"]` **preserving `"artifact": 34` and sum `== 100`** (required by `compact_keeper_and_bankruptcy_test.gd:330` and `market_auctions_lifecycle_test.gd:1180,1198`):
     - `"artifact": 34` (UNCHANGED), `"storage": 19` (`-2`), `"diagram_manual": 12` (`-1`), `"phu_bao": 11` (`-1`), `"artifact_blueprint": 7`, `"insect_brood": 5`, `"talisman_pattern": 5`, `"treasure": 4` (`+4`), `"beast_egg": 3`.
   - In `house_pool_for()`, cache `treasures_city` (`rarity <= 5`) and `treasures_gs` (`rarity <= 6`), excluding retired `"dao_an"` and Way-attuned `"dao_slip"`. Spawn via `items.treasure(tid)` in `spawn_house_lot_item()`.
3. **Codex & Wiki:** Both already auto-index all entries in `items_treasures.json` (`codex.gd:386-389`, `wiki_data.gd:31`).
4. **GameSession (`game_session.gd:5395-5455`):** Pass `{"abs_season": MapChange.abs_season(year, season, gd)}` to `TreasureEffects.use()`, handle `t.has("tu_vi")` via `CultivationRules.add_tu_vi()`, route `t.get("preview_kind", "add_element")` to `TreasureEffects.preview_lines()`, and record `codex.record(Codex.BOOK_ITEMS, tpl_id, "known", ...)` on successful use.

---

## 5. L10n & Tooltip Lore Display Audit (Extending Act IX Pattern)

**Current State Verified:**
- `Loc.resolve_optional_data(domain, record_id, "lore")` (`src/ui/l10n/loc.gd:293`) ALREADY works for ANY Tier-2 domain under `assets/data/l10n/{vi,en}/<domain>.json`!
- `ItemCardView.resolve_card_lore()` / `resolve_item_lore()` (`src/ui/windows/item_card_view.gd:348-392`) currently ONLY dispatch `items_named` and `items_cong_phap` — they do **NOT** yet dispatch `items_herbs`, `items_recipes`, or `items_treasures`!
- `AbodeScreen`, `CodexWindow`, and `WikiData` do **NOT** yet resolve optional `"lore"` for the 4 Act X domains.

**Wave 3 Targeted Wiring (Minimal, Clean, Zero Regressions):**
1. **`ItemCard.build()` (`src/gameplay/items/item_card.gd:638-662`):** Add `"template": str(item.get("template", ""))` to `header` (1 line).
2. **`ItemCardView` (`src/ui/windows/item_card_view.gd:348-393`):** Extend `resolve_card_lore()` and `resolve_item_lore()` to dispatch:
   - `kind == "herb"` → `l.resolve_optional_data("items_herbs", tpl_id, "lore")`
   - `kind == "pill"` → `l.resolve_optional_data("items_recipes", tpl_id, "lore")`
   - `kind == "treasure"` → `l.resolve_optional_data("items_treasures", tpl_id, "lore")`
   - Automatically renders Act-IX italic sepia `ItemCardLore` across `InventoryWindow`, `MarketWindow`, `BarterWindow`, `AuctionWindow`, and `TooltipLayer`!
3. **`AbodeScreen` (`src/ui/windows/abode_screen.gd`):** On array cards (`kind == "array"`) in `_work_row()` and `_catalogue_row()`, register `TooltipLayer.set_tip()` with `"lore": l.resolve_optional_data("crafting_formations", str(id), "lore")`.
4. **`CodexWindow` (`src/ui/windows/codex_window.gd`):** On `herbs`, `recipes`, and `items` entries, attach optional `"lore"` via `Loc.resolve_optional_data(...)` to the card tooltip (and italic line when `level == "known"`).
5. **`WikiData` (`src/ui/windows/wiki_data.gd:279-316`):** For `item:herb_*`, `item:pill_*`, `item:treasure_*`, read `l.resolve_optional_data(str(g[1]), tid, "lore")` and include as an optional `lore` field / body paragraph when non-empty.
6. **L10n CI (`tools/l10n/lint_strings.py:545-552`):** Already auto-reads expected record IDs from all 4 base JSON files. All 8 live overlays (`assets/data/l10n/{vi,en}/{items_herbs,items_recipes,crafting_formations,items_treasures}.json`) MUST cover 100% of live IDs (`28` herbs, `34` recipes, `12` formations, `14` treasures) with `name`, `desc`, and `lore`. Do NOT touch `assets/data/l10n/zh_CN/`.

---

## 6. Existing Tests Impacted & Wave 3/4 Action Matrix

| Test File | Exact Assertion Impacted | Severity | Wave 3 / 4 Action |
|---|---|---|---|
| `tests/unit/ui/economy_query_test.gd:219-221,251` | Hardcodes `total_goods == 36`, `goods.size() == 36`, `active_goods <= 36` (`11 herbs + 25 materials`); line `251` asserts `used_in_crafts.size() >= 1` for every good. | **FAILS if unupdated** | Wave 3: Update `36` → dynamic `s.gd.herbs().size() + s.gd.materials().size()` (`53`). Schema lock guarantees `used_in_crafts >= 1` for all 28 herbs. |
| `tests/unit/ui/ui_wiki_test.gd:77-78` | Asserts `herbs.size() == items_herbs.herbs.size()` AND `herbs.all(func(e): return str(e.icon).ends_with(".png"))` (`ResourceLoader.exists("res://assets/icons/items/herb_<id>.png")`). | **FAILS without icons** | Wave 4 (or before full QA gate): Generate all `17` `assets/icons/items/herb_<id>.png` (+ `22` `pill_<id>.png`, `11` `treasure_<id>.png`, missing `treasure_dao_slip.png`, and `17` `assets/icons/trade_goods/<herb_id>.png`)! |
| `tests/unit/world/map_production_test.gd:106,111` | Asserts `lh / by_kind.herb in [0.25, 0.40]` and `abs(non_mine_total - 320000) <= 64000`. | **Balance-sensitive** | Protected by **0 new R1 herbs + max 2 narrow R2 herbs** rule; re-run & verify in Wave 3 QA. |
| `tests/unit/crafting/herb_rework_test.gd:73-110,208-209` | Checks 5 basic herbs, 6 existing multi-element herbs, `seed_catalog(0)`, and `breakthrough_main_herbs` (`4` exact IDs). | **Safe if rules followed** | Protected by `elements.size() >= 2` on all 17 new herbs and `0` new `breakthrough` recipes. |
| `tests/unit/economy/market_tier1_stock_test.gd:114` & `tests/integration/beasts/supply_market_and_beast_pen_test.gd:74` | Asserts `Market.breakthrough_main_herbs(gd).size() == 4`. | **Safe if rules followed** | Protected by adding `0` new `breakthrough` recipes. |
| `tests/unit/sects/compact_keeper_and_bankruptcy_test.gd:329-335` & `tests/integration/economy/market_auctions_lifecycle_test.gd:1173-1201` | Asserts `auction.house_category_weights.artifact == 34`, sum `== 100`, all `_HOUSE_CATS` keys present, `artifact > 330/1000`. | **Safe if weights preserved** | Protected by keeping `artifact: 34` and reallocating `4` weight to `"treasure"` from `storage`/`diagram_manual`/`phu_bao`. |
| `tests/unit/economy/craft_economy_test.gd` | Checks `pill1..pill5` exist, `fill_now in [0, 1]`, prices within `[p_min, p_maxeff]`. | **Verify in Wave 3 QA** | Run full suite after merge. |
| `tests/unit/items/consumable_effects_test.gd` | Tests `PillEffects` & `TreasureEffects` contracts. | **Extend in Wave 3** | Add unit tests for `element_purity`, `dual_cleanse`, all 7 new `TreasureEffects` handlers, `AbodeScreen` array building, and Act X `Loc.resolve_optional_data` lore coverage! |
| `tests/integration/world/cast_ratings_digest_and_census_gate_test.gd` | Verifies combat ratings digest is bit-identical. | **Non-negotiable gate** | Act X touches zero combat formulas/gear/techniques — must remain 100% bit-identical. |
| `tools/l10n/run_l10n_ci.py` | Verifies 100% VI/EN coverage on `items_herbs`, `items_recipes`, `crafting_formations`, `items_treasures`, `0` CJK leaks, `0` tofu. | **Non-negotiable gate** | Must pass with `0` violations in Wave 3 QA. |
