# Act XI: Heavenly Tribulation (Thiên Kiếp) — World Canon, Reward Economy, Tempered Buffs & Realm Gate Alignment (`CANON_HOOKS.md`)

- **Authority:** `@tk-lore-advisor` (World Lore, Canon & Rewards Economist)
- **Scope:** Wave 1 canon hooks (`world_history.json` / `world_continent.json` / `world_place_lore.json`), complete 15-boss Reward Economy Table closing **OQ #9** (`6` Step 1 + `9` Step 2), dual-step Tempered Buff specs (**Formulas E**), and Realm Breakthrough Target alignment (**OQ #7 / OQ #8**) for **Act XI: Heavenly Tribulation** (*Thiên Kiếp*).
- **Grounded In:** `design/gdd/thien-kiep.md`, `design/gdd/canh-gioi.md`, `assets/data/tribulation_rules.json`, `assets/data/tribulation_bosses.json`, `assets/data/items_treasures.json`, `assets/data/items_materials.json`, `assets/data/items_recipes.json`, `assets/data/crafting_talismans.json`, `assets/data/items_herbs.json`, `assets/data/items_named.json`, `assets/data/items_rarity.json`, `assets/data/cultivation_realms.json`, `assets/data/character_edges.json`, `assets/data/events_budgets.json`, `assets/data/world_history.json`, `assets/data/world_continent.json`, `assets/data/world_place_lore.json`, `src/gameplay/tribulation/tribulation_rules.gd`, `src/gameplay/session/game_session.gd`, `src/gameplay/character/stat_sheet.gd`, `src/gameplay/items/item_rarity.gd`, `src/gameplay/items/item_factory.gd`, and `memory/difficulty-targets.md`.
- **Synced With:** `PACK_SCHEMA.md` (`#421`, `@tk-merger`), `RUBRIC_PROSE.md` (`#422`, `@tk-critic-prose`), `RUBRIC_TRIBULATION.md` (`#423`, `@tk-critic-builds`), `XIANXIA_GUIDE.md` (`#424`, `@tk-xianxia-expert`), `ENGINE_SPEC.md` (`#425`, `@tk-engine`).

---

## 1. Canon Cosmology & World Hooks (`world_history.json` Ground Truth)

### 1.1 Geographic Naming Correction (Important for Wave 2 Prose)
- A full scan of `assets/data/world_continent.json`, `assets/data/world_history.json`, and `assets/data/glossary.json` confirms the continent is **not** named *Bát Hoang* or *Cửu Châu* in live canon.
- Instead, the cultivation world spans **20 named regions** (from *Lãnh Nguyệt Lâm* in the north to *Đan Huyệt Châu* in the south), counts time by the **Thiên Nguyên Calendar** (*Thiên Nguyên lịch*, Start Year `1200`), and lives under the uneasy balance of **7 Great Sects** bound by the **North Star Compact** (*Bắc Thần Ước*, overseen by *Thiên Xu Tông*).
- **Rule for Wave 2:** Never invent *Bát Hoang* or *Cửu Châu* as proper continental names in boss/step lore. Ground any world-facing cosmological allusions strictly in the real canonical regions, sects, landmarks, and events below — while keeping tribulation bosses themselves **impersonal manifestations of Heaven and Earth's law**, never reincarnated NPCs or sect guardians.

### 1.2 How the Cultivation World Speaks of Both Tribulations

#### Tier 1 — `ket_dan_to_nguyen_anh`: **Nguyên Anh Tiểu Thiên Kiếp** (*Minor Nascent-Soul Tribulation*, 2 Waves)
- **Live Canon Precedent (`world_history.json`, `V033`, Year 1066, Region 3 — *Thanh Loan Lĩnh*):**
  > *"Đường chủ Minh Kính Đường cố đột phá Nguyên Anh; thiên kiếp thiêu rụi tòa điện và giết chết ông, các đệ tử tan tác."*
  > (*"The head of Minh Kính Đường tries to break through to Nascent Soul; his tribulation burns the hall and kills him, and the disciples scatter."*)
- **Cosmological Standing:** Shattering the Core Formation inner core (*phá đan thành anh* — **never** *Kim Đan*, Glossary Rule C2) to condense an infant Nascent Soul draws Heaven's first reckoning: **two waves** of scouring wind-fire, keen metal-thunder, and Heart-Demon (*tâm ma*) scrutiny. In a world of 5,000 simulated cultivators (`world_history.json` begins at Year 1200 with 40 authored living Nascent Soul elders; starting cap 50, long-run equilibrium ~27), surviving *Tiểu Thiên Kiếp* is the line between a senior elder and a sect pillar. Every Nascent Soul sect leader earned their seat by walking out of those two waves whole.

#### Tier 2 — `nguyen_anh_to_hoa_than`: **Hóa Thần Đại Thiên Kiếp** (*Grand Deity-Transformation Tribulation*, 3 Waves)
At Year 1200, only **three** living Deity Transformation (*Hóa Thần*) figures exist across all 20 regions (*Mạc Quy Khư*, *Thôi Khinh Hồng*, *Hàn Tử Ngưu*; plus *Văn Nhân Chỉ Thủy*, who departed the world in Year 40, `C025`). Every great sect tracks the heavens for approaching Grand Tribulations because a single survivor reshapes continental deterrence. Six canonical chronicles define how cultivators speak of *Đại Thiên Kiếp*:

| Year | Chronicle ID | Region / Place / Sects | Canonical Event (Verified from `world_history.json` & `world_place_lore.json`) | Cosmological Echo for Act XI |
|---:|---|---|---|---|
| **260–262** | `C029`, `A019` | *Tuyết Hỏa Giác* (Region 2), *Dục Nhật Đảo* | At age 500, **Mạc Quy Khư** survives his Deity Transformation tribulation; its lightning tears open a Secret Domain (*Bí Cảnh*, `R-2`) of fire and snow, and fishers find burning snow and freezing fire washed ashore. *(Secret known only to Mạc: the vessel *Quy Khư Bình* drank the bolts; public legend believes he weathered it empty-handed.)* | Explains why elemental extremes (skyfire + yin-frost) scar land and condense apex elemental treasures when a Grand Tribulation clears. |
| **480–481** | `C008`, `V151`, `N-thinh_vu-04` | *Kinh Trập Sơn* (Region 19), *Lôi Trạch Thành*, *Nghênh Lôi Trại*, *Văn Lôi Đài*, *Khải Lôi Môn* → *Thính Vũ Lâu* | **Hầu Xuân Lôi**, head of the continent's premier thunder sect **Khải Lôi Môn**, is struck down by his own tribulation; the bolt incinerates *Lôi Trạch Thành* overnight and collapses the Gate. **Thính Vũ Lâu** rises on its land, recovers Khải Lôi's **Thiên Kiếp Kinh** (*Heavenly Tribulation Scripture*), and still holds the Thunder blessed land *Văn Lôi Đài* and *Kinh Lôi Mạch*. | Cautionary maxim of the cultivation world: even a lifelong thunder master perishes when one layer of defense gives way. |
| **699–700** | `N-hermits_sages-02`, `C014`, `C039` | Northern mountains (`A-1`, `S-12`) | Wandering ice swordsman **Hoắc Hàn Quang** asks Mạc Quy Khư how to survive the Deity Transformation tribulation, hears *"with empty hands"*, leaves his sword behind, and dies in his tribulation; where the strike fell, lightning froze into unmelting ice. | Grounding canon echo for **Yin-Frost Calamity Lightning** (*Huyền Âm Băng Lôi*) and its *Hàn Băng Linh Phách* spoil. |
| **718** | `N-hermits_sages-11` | *Đà Linh Trấn*, *Cô Yên Mạc* (Region 8) | **Hàn Tử Ngưu** meets his Deity Transformation tribulation laughing on the windswept ridge with a jar of sorghum wine, descending afterward with a notch-edged iron blade wrapped in oiled cloth. | Shows that unshaken Dao Heart (*Đạo Tâm*) and tempered physique endure Heaven's verdict without grand sect arrays. |
| **1060–1062** | `C180`, `A155` | *Cô Vụ Đảo* (Region 10), *Đàm Ảnh Thành* | A Deity Transformation tribulation over the island sea kills the master of **Đoạn Thương Hải**; he survives blinded, clutching *Thương Tang Kính*. | Shows the lethal finality of failed waves — no mercy, no retreat, and lasting scars even on bystanders. |
| **1018 & 1194** | `N-thien_xu-16`, `N-thien_xu-23` | *Bắc Thần Điện* (Region 14), *Thiên Xu Tông*, *Củng Tinh Quán* | **Từ Nhật Minh** sits at Peak Nascent Soul; *Bắc Thần* star-charts and *Củng Tinh Quán*'s *Tuyền Cơ Nghi* log an eclipsed pole-star foretelling his approaching Deity Transformation tribulation — the silent deterrent behind the North Star Compact. | Connects Grand Tribulation omens directly to the continent's living political stakes at Year 1200. |

---

## 2. Complete Reward Economy Table (Closing OQ #9)

### 2.1 Engine & Rarity Verification Audit
Every proposed `(kind, template, qty, rarity)` below was programmatically verified against:
1. `TribulationRules._lint_boss_reward()` & `_template_exists()` (`src/gameplay/tribulation/tribulation_rules.gd:492-537`)
2. `GameSession._create_tribulation_reward_item()` (`src/gameplay/session/game_session.gd:8741-8769`) + `@tk-engine`'s Wave 3 `tier` pass-through (`#425` §3a)
3. Exact `ItemRarity.of(gd, item)` (`src/gameplay/items/item_rarity.gd:17-64` & `assets/data/items_rarity.json`):
   - `treasure`: `R = template.rarity` (`offset = 0`)
   - `material`: `R = min(6, template.rarity + 1)` (`offset = 1` → raw `4` = **`R5`**)
   - `pill`: `rank = 1 + count(price > edge for edge in [20, 150, 1500, 8000, 60000])`, `R = min(6, rank + 1)` (`offset = 1` → `1500 < price <= 8000` = **`R5`**; `8000 < price <= 60000` = **`R6`**)
   - `talisman`: `R = min(6, tier + 1)` (`offset = 1` → fixed `pha_canh` `tier = 2` = **`R3`**; scaled `kim_cuong` `tier = 4` = **`R5`**)
   - `herb`: `R = template.rarity` (`offset = 0`)
4. Exact canonical localized item names in `assets/data/l10n/{vi,en}/` (`items_treasures.json`, `items_materials.json`, `items_recipes.json`, `crafting_talismans.json`, `items_herbs.json`) and `RUBRIC_PROSE.md` char caps (`vi <= 42`, `en <= 48`, Unicode `×` only when `qty > 1`).

**Why Named Artifacts Were Deliberately Excluded (Economy & L10n Safety Catch):**
- `_create_tribulation_reward_item()` runs **after** `CultivationRules.enter_next_realm(player, gd)` (`game_session.gd:6630`), so `player.realm_index` is already `3` (Nascent Soul) after Step 1 and `4` (Deity Transformation) after Step 2.
- At Tier 4 (`hoa_than`, `value_scale = 3000.0`), a Grade-3 named artifact (`thunder-tribulation-rod`) materializes with a vendor value of **`184,800` LS** (far above Step 2's `28,000` LS ceiling in `RUBRIC_TRIBULATION.md` G4.3!), and at Tier 3 (`nguyen_anh`, `value_scale = 400.0`) it materializes at **`24,640` LS** (far above Step 1's `4,500` LS ceiling!). Furthermore, `assets/data/l10n/{vi,en}/items_named.json` still carries inline bilingual `"Name (Hán-Việt)"` strings (`vi == en`) which fail `RUBRIC_PROSE.md` §1.
- **Why `pha_canh` Moves from Step 2 to Step 1:** In the provisional starter pool, `tk_u_minh_than_kiep` (Step 2) dropped `Phá Cảnh Phù ×2` — useless at `Hóa Thần` (the top realm of the game, with no next breakthrough!) and true `ItemRarity.of() == 3` (below Step 2's `R4–R6` floor). Moving `pha_canh ×2` (`R3`) to **Step 1 (`ket_dan_to_nguyen_anh`)** makes it genuinely priceless right as the player enters Nascent Soul and prepares for the future Deity Transformation bottleneck!

---

### 2.2 Step 1 Rewards — `ket_dan_to_nguyen_anh` (6 Bosses → 2-Wave Draw → 2 Distinct Choices)
- **Player Context:** Just crossed into **Nascent Soul** (*Nguyên Anh*, early stage) with `+61` Đạo Đồ points and Tier-3 *Thông Thiên Linh Bảo* crafting unlocked.
- **Economy Envelope:** **6/6 distinct `(kind, template)`** · **4 distinct kinds** (`treasure` ×3, `material` ×1, `pill` ×1, `talisman` ×1) · **Rarities `R3–R5`** (zero `R6`) · **Value band `600 – 3,450` LS** (strictly within G4.3 `400–4,500` LS, zero dud traps) · **3 Act X items** integrated · **All treasures `qty: 1`** (G4.5 compliant).

| # | Boss ID (`XIANXIA_GUIDE.md`) | `main_kind` | `kind` | `template` | `qty` (+ opt) | `rarity` (`ItemRarity.of`) | Value (LS) | `label_vi` (len) | `label_en` (len) | Thematic & Progression Role |
|---|---|---|---|---|---:|---:|---:|---|---|---|
| 1 | `tk_na_canh_loi_chuy` (*Canh Kim Lôi Chùy*) | `body` | `treasure` | `thien_cong_dao_tinh` | `1` | **`4`** | `2,000` | `Thiên Công Đạo Tinh` (`19`) | `Heavenly-Artisan Dao Crystal` (`28`) | *Act X Treasure (`max_uses: 2`).* Keen-Metal thunder condenses artisan dao crystal (`+220` Artifact Refining XP, `+25%` refining success for 8 seasons) to forge Nascent Soul treasures. |
| 2 | `tk_na_xich_phong_tuy` (*Xích Phong Đoán Cốt*) | `body` | `material` | `tu_kim_sa` | `6` | **`5`** (`4+1`) | `1,080` | `Tử Kim Sa ×6` (`12`) | `Purple Gold Sand ×6` (`19`) | Scouring metallic gale settles into a full 6-unit stack of R5 Metal refining catalyst for Nascent Soul *Thông Thiên Linh Bảo* and *Phù Bảo*. |
| 3 | `tk_na_thanh_loi_kiet` (*Thanh Lôi Tẩy Tủy*) | `qi` | `treasure` | `ngu_sac_linh_lo` | `1` | **`4`** | `2,400` | `Ngũ Sắc Linh Lộ` (`15`) | `Five-Hue Spirit Dew` (`19`) | *Act X Treasure (`max_uses: 2`).* Marrow-washing azure lightning leaves five-hue spirit dew (`+12` chosen owned base Spiritual Root purity up to `100`). |
| 4 | `tk_na_cuu_viem_hoa` (*Cửu Viêm Hỏa Kiếp*) | `qi` | `pill` | `thanh_lo_nguyen_dan` | `1` (`quality: 0`) | **`5`** (`4+1`) | `3,450` | `Thanh Lộ Nguyên Đan` (`19`) | `Azure-Dew Origin Pill` (`21`) | *Act X Pill.* Quenched nine-blaze tribulation condenses a clean Nascent Soul cultivation elixir (`+4,200 tu_vi`, mild toxicity `10`) for an immediate early-stage leap. |
| 5 | `tk_na_tam_ma_dao_anh` (*Tâm Ma Đạo Ảnh*) | `soul` | `treasure` | `dao_an` | `1` | **`4`** | `800` | `Đạo Ấn` (`6`) | `Dao Seal` (`8`) | Breaking the Heart-Demon Dao Shade leaves a Dao Seal key to unseal a hidden Đạo Đồ cluster right as `+61` breakthrough points arrive. |
| 6 | `tk_na_am_phong_hon` (*Âm Phong Thực Hồn*) | `soul` | `talisman` | `pha_canh` | `2` | **`3`** (`2+1`) | `600` | `Phá Cảnh Phù ×2` (`15`) | `Realm-Breaking Talisman ×2` (`26`) | Unshelved breakthrough talismans (`+5 pp` on a future Deity Transformation pill attempt) — priceless long-horizon value entering Nascent Soul. |

---

### 2.3 Step 2 Rewards — `nguyen_anh_to_hoa_than` (9 Bosses → 3-Wave Draw → 3 Distinct Choices)
- **Player Context:** Just ascended to **Deity Transformation** (*Hóa Thần*, early stage, top realm of the game) with `+100` Đạo Đồ points and a 2,000-year lifespan cap.
- **Economy Envelope:** **9/9 distinct `(kind, template)`** (and **15/15 distinct** across both steps!) · **3 distinct kinds** (`treasure` ×6, `pill` ×2, `talisman` ×1 — or `herb` ×1 fallback) · **Rarities `R5–R6`** (zero `R1–R3`, zero `R4` filler) · **Value band `5,500 – 28,000` LS** (tight `5.1×` apex spread, strictly within G4.3 `1,500–28,000` LS, zero dud traps) · **8 Act X apex treasures & pills** integrated · **All treasures `qty: 1`** (G4.5 compliant).

| # | Boss ID (`XIANXIA_GUIDE.md`) | `main_kind` | `kind` | `template` | `qty` (+ opt) | `rarity` (`ItemRarity.of`) | Value (LS) | `label_vi` (len) | `label_en` (len) | Thematic & Progression Role |
|---|---|---|---|---|---:|---:|---:|---|---|---|
| 1 | `tk_kim_loi_ton` (*Tử Kim Lôi Tôn*) | `body` | `treasure` | `thien_loi_dao_tuy` | `1` | **`5`** | `6,500` | `Thiên Lôi Đạo Tủy` (`17`) | `Heaven-Thunder Dao Marrow` (`25`) | *Act X R5 Treasure (`max_uses: 1`).* Purple-Gold Thunder Sovereign condenses Thunder-variant root catalyst (`loi` awakening or `+10` weaker parent purity). |
| 2 | `tk_cuu_tieu_hinh` (*Cửu Tiêu Thiết Hình*) | `body` | `talisman` | `kim_cuong` | `3` (`tier: 4`) | **`5`** (`4+1`) | `14,400` | `Kim Cương Phù ×3` (`16`) | `Diamond-Body Talisman ×3` (`24`) | Tier-4 Deity-Transformation `W4_tal` shield talismans (`4,800` LS each; `qty: 3`) — apex defensive combat prep. *(Requires `@tk-engine` Wave 3 `tier` pass-through `#425` §3a; see zero-change `herb` fallback below.)* |
| 3 | `tk_huyen_nhac_loi` (*Huyền Nhạc Trấn Kiếp*) | `body` | `treasure` | `bat_tu_thanh_moc_tam` | `1` | **`6`** | `28,000` | `Bất Tử Thanh Mộc Tâm` (`20`) | `Undying Verdant-Wood Heart` (`26`) | *Act X R6 Apex Treasure (`max_uses: 1`).* Mountain-crushing tribulation yields `+45 years` Lifespan, `+4` Physique, and full Vitality. |
| 4 | `tk_thien_hoa_kiem` (*Thiên Hỏa Lô Kiếp*) | `qi` | `pill` | `thai_thanh_hoa_dan` | `1` (`quality: 0`) | **`6`** (`5+1`) | `22,000` | `Thái Thanh Hóa Đan` (`18`) | `Grand-Purity Transformation Pill` (`32`) | *Act X R6 Apex Pill.* Skyfire furnace refines a clean Deity Transformation cultivation elixir (`+24,000 tu_vi`, toxicity `12`). |
| 5 | `tk_huyen_bang_loi` (*Huyền Âm Băng Lôi*) | `qi` | `treasure` | `han_bang_linh_phach` | `1` | **`5`** | `5,500` | `Hàn Băng Linh Phách` (`19`) | `Glacial-Ice Spirit Amber` (`24`) | *Act X R5 Treasure (`max_uses: 1`).* Frozen yin-lightning crystallizes Ice-variant root catalyst (`bang` awakening or `+10` Ice purity — echoing Hoắc Hàn Quang, `C039`). |
| 6 | `tk_ngu_hanh_loi` (*Ngũ Hành Hợp Lôi*) | `qi` | `treasure` | `thai_at_tinh_can_lien` | `1` | **`6`** | `24,000` | `Thái Ất Tịnh Căn Liên` (`21`) | `Grand-Unity Root-Purifying Lotus` (`32`) | *Act X R6 Apex Treasure (`max_uses: 1`).* Five-Element Convergence leaves an apex purifying lotus (`+18` chosen base Spiritual Root purity, **breaking past the 100 ceiling**). |
| 7 | `tk_tam_ma_loi_anh` (*Tâm Ma Kính Ảnh*) | `soul` | `treasure` | `cuu_chuyen_dinh_hon_chau` | `1` | **`5`** | `6,800` | `Cửu Chuyển Định Hồn Châu` (`24`) | `Nine-Turn Soul-Anchoring Pearl` (`30`) | *Act X R5 Treasure (`max_uses: 1`).* Shattering the Heart-Demon Mirror leaves a soul-anchoring pearl (`+6` Soul Strength, `-35` Heart Demon, full Vitality). |
| 8 | `tk_u_minh_than_kiep` (*U Minh Đoạn Hồn Lôi*) | `soul` | `treasure` | `thai_hu_khong_tinh` | `1` | **`6`** | `22,000` | `Thái Hư Không Tinh` (`18`) | `Grand-Void Astral Crystal` (`25`) | *Act X R6 Apex Treasure (`max_uses: 1`).* Nether-Soul Severing Thunder condenses Void-variant root catalyst (`hu_khong` awakening or `+12` Void purity). |
| 9 | `tk_nghiep_hoa_loi_kiep` (*Nghiệp Quả Thiên Lôi*) | `soul` | `pill` | `thanh_hu_tinh_tran_dan` | `1` (`quality: 1`) | **`6`** (`5+1`) | `14,400` | `Thanh Hư Tịnh Trần Đan` (`22`) | `Clear-Void Dust-Washing Pill` (`28`) | *Act X R6 Apex Pill.* Clearing Karmic-Debt Thunder leaves a zero-toxicity dual-cleanse elixir (`-50` Pill Toxicity, `-40` Heart Demon). |

> **Zero-Schema-Change Fallback for Step 2 #2 (`tk_cuu_tieu_hinh`):** `@tk-engine` (`#425` §3a) confirmed Wave 3 will pass optional `tier` on `talisman` rewards and recommended adding optional `tier` to `PACK_SCHEMA.md` §4.3. If `@tk-merger` prefers zero schema key additions to `PACK_SCHEMA.md` §4.3, swap `#2` cleanly to: `kind: "herb"`, `template: "hon_nguyen_dao_chi"`, `qty: 1`, `age: 420.0`, `rarity: 6` (exact `ItemRarity.of() = 6`, Formula B value `7,258` LS — `Hỗn Nguyên Đạo Chi` [`18`] / `Primordial-Origin Spirit Mushroom` [`33`], apex R6 herb for Deity Transformation & Longevity elixirs). Either option passes every G4 gate with 0 warnings.

---

## 3. Tempered Buff Specifications (Formulas E & `StatSheet` Stacking)

### 3.1 Additive Stacking Architecture (Verified with `@tk-engine` `#425`)
- `GameSession._run_tribulation()` (`src/gameplay/session/game_session.gd:6631-6641`) stamps `tb["step_id"] = str(tk.get("step_id", ""))` and deduplicates `player.tribulation_buffs` strictly by **`step_id`**.
- `StatSheet._add_tribulation_mods()` (`src/gameplay/character/stat_sheet.gd:1062-1073`) iterates every element in `player.tribulation_buffs` and calls `add_mod(src, st, val, KIND_TRIBULATION)` across all 3 evaluation modes (`_MODE_FULL`, `_MODE_NUMERIC`, `_MODE_COMBAT_PRE_ITEM`).
- Therefore, assigning **Step 1 `source: "tribulation_tempered_na"`** and **Step 2 `source: "tribulation_tempered"`**:
  1. Guarantees **clean additive stacking** when a cultivator survives both Step 1 and Step 2 (neither overwrites the other on `player.tribulation_buffs` or `StatSheet`),
  2. Persists losslessly across save/reload (`character.gd:1351-1365`, `AC-TK-49`),
  3. Surfaces two clearly distinguishable permanent tempering lines in `CharacterWindow` and `StatSheet` breakdowns, and
  4. Preserves backward compatibility with every existing test checking `source == "tribulation_tempered"` (`tribulation_run_test.gd:273-278`, `character_window.gd:2176`).

### 3.2 Exact W-Budget Calculations (`assets/data/tribulation_rules.json:stat_power_weights`)
Live verified weights: `attack_pct = 1.0`, `defense_pct = 1.0`, `tam_ma_resist_pct = 1.5`, `soul_res_pct = 0.6`, `resist_pct = 1.25`.

#### Step 1 (`ket_dan_to_nguyen_anh`) — Budget **`tempered_buff_w = 40.0`** (`<= 40.0 W` per G2.7)
- **`source`:** `"tribulation_tempered_na"`
- **`label_vi`:** `"Tiểu Kiếp Tôi Luyện"` (`19` chars, `8..36` OK)
- **`label_en`:** `"Minor Tribulation-Tempered"` (`26` chars, `10..42` OK)
- **Primary Locked Mods (Exact `40.0 / 40.0 W`):**

| Stat Key | Value | `W_key` | W Cost | Combat / Cultivation Impact |
|---|---:|---:|---:|---|
| `attack_pct` | `+14.0` | `1.0` | `14.0 W` | Permanent L1 offensive foundation forged by surviving the Minor Tribulation. |
| `defense_pct` | `+14.0` | `1.0` | `14.0 W` | Permanent defensive / ward foundation anchoring the new Nascent Soul. |
| `tam_ma_resist_pct` | `+8.0` | `1.5` | `12.0 W` | Permanent `-8%` Heart Demon resistance (`canh-gioi.md` Rule 10), directly shielding the cultivator across centuries of Nascent Soul events and Deity Transformation attempts. |
| **Total** | — | — | **`40.0 W`** | **PASS (`40.0 <= 40.0 W`, `0` unknown/negative keys)** |

*(Optional Pure-Combat Alternative if `@tk-build-smith` wants Step 1's buff to aid directly inside Step 2's Soul waves: `tempered_buff_w = 36.0`, mods `attack_pct: +15.0` [`15.0 W`] + `defense_pct: +15.0` [`15.0 W`] + `soul_res_pct: +10.0` [`6.0 W`] = **`36.0 W`**. Primary `40.0 W` with `tam_ma_resist_pct` is recommended because it fulfills both the lore of Nascent-Soul Heart-Demon tempering and distinct non-redundant progression across realms.)*

#### Step 2 (`nguyen_anh_to_hoa_than`) — Budget **`tempered_buff_w = 60.0`** (`4.11%` of `~1,460 W` Đạo Đồ v5 DT tree)
- **`source`:** `"tribulation_tempered"`
- **`label_vi`:** `"Thiên Kiếp Tôi Luyện"` (`20` chars, `8..36` OK)
- **`label_en`:** `"Tribulation-Tempered"` (`20` chars, `10..42` OK)
- **Primary Recommended Mods (Exact `60.0 / 60.0 W` — Iconic & Zero Regression on `tribulation_run_test.gd:273-274`):**

| Stat Key | Value | `W_key` | W Cost | Impact & Compatibility |
|---|---:|---:|---:|---|
| `attack_pct` | `+30.0` | `1.0` | `30.0 W` | Iconic Grand-Tribulation offensive apex; matches `AC-TK-49` (`tribulation_run_test.gd:273`) verbatim. |
| `defense_pct` | `+30.0` | `1.0` | `30.0 W` | Iconic Grand-Tribulation defensive apex; matches `AC-TK-49` (`tribulation_run_test.gd:274`) verbatim. |
| **Total** | — | — | **`60.0 W`** | **PASS (`60.0 <= 60.0 W`)** |

- **Combined Cumulative Two-Step Survivor Bonus (Step 1 + Step 2 Stacked):**
  `+44.0% attack_pct` + `+44.0% defense_pct` + `+8.0% tam_ma_resist_pct` = **`100.0 W`** (`~6.85%` of a live `~1,460 W` DT tree — unmistakably rewarding without breaking late-game combat balance).
- *(Optional Enriched Step 2 Alternative, if Coordinator elects to update `tribulation_run_test.gd:273-274`: `attack_pct: +20.0` [`20.0 W`] + `defense_pct: +20.0` [`20.0 W`] + `resist_pct: +16.0` [`20.0 W`, live all-damage combat resistance per `combat_engine.json:702`] = **`60.0 W`** exact. Combined two-step total = `+34% attack_pct, +34% defense_pct, +16 resist_pct, +8% tam_ma_resist_pct` = `100.0 W`.)*

---

## 4. Realm Breakthrough Target Alignment (Closing OQ #7 & OQ #8)

### 4.1 Live Numbers vs. `difficulty-targets.md` (`0.70 / 0.70 / 0.30 / 0.20`)
From `assets/data/cultivation_realms.json`, `assets/data/character_edges.json`, `design/gdd/canh-gioi.md` (Formulas C, C2, E), and `memory/difficulty-targets.md`:

| Gate | Live `cultivation_realms.json` (`pill_chance` / `base_chance` / `gate_factor`) | Pre-Tribulation Edge Roll Mean (`canh-gioi.md` Formulas E) | Act XI Tribulation `p_t_edge` Target | Combined Edge Crossing `S_roll × p_t_edge` | `difficulty-targets.md` Player Edge Target | NPC Gate Odds (`character_edges.json`, includes tribulation) |
|---|---|---|---|---|---|---|
| **CF → NS** (`ket_dan` → `nguyen_anh`) | `0.02` / `0.0037` / **`0.32`** (`tam_ma <= 20`) | **`0.31`** (typical edge) / **`0.45`** (edge + full build) | **`0.93`** (`[0.90, 0.96]`, 2 waves, `edge_min >= 0.85`) | **`0.288`** (typical edge) / **`0.419`** (edge + full build) | **`0.30`** | `1 in 15` (`base_g = 0.059`, `max_g = 0.30`) |
| **NS → DT** (`nguyen_anh` → `hoa_than`) | `0.0225` / `0.003` / **`0.20`** (`has_insight`) | **`0.20`** (typical edge) / **`0.30`** (edge + full build) | **`0.90`** (`[0.87, 0.93]`, 3 waves, `edge_min >= 0.80`) | **`0.180`** (typical edge) / **`0.270`** (edge + full build); `roll_target = 0.20 / p_t_ref = 0.222` (`[0.215, 0.230]`) | **`0.20`** | `1 in 20` (`base_g = 0.032`, `max_g = 0.20`) |

### 4.2 Decision & Rationale (Keep `cultivation_realms.json` & `character_edges.json` Unchanged!)
1. **Step 1 (`ket_dan_to_nguyen_anh`, OQ #7) Already Hits Target Without Touching `cultivation_realms.json`:**
   - Because `gate_factor = 0.32` currently yields a pre-tribulation edge roll mean of `~0.31`, multiplying by a fair 2-wave tribulation survival rate **`p_t_edge = 0.93`** (`edge_min >= 0.85`, `base_mean = 0.60 ± 0.05`) produces a combined crossing rate of **`0.288` (~29%)** for a standard edge build and **`~42%`** for a fully built edge cultivator — right on top of the **`0.30`** target in `difficulty-targets.md`!
   - Leaving `cultivation_realms.json` (`nguyen_anh.entry_requirement`) untouched also **preserves 4 non-tribulation unit tests** flagged by `@tk-engine` (`#425` §4: `stat_keys_test.gd:40`, `cultivation_rules_test.gd:368`, `progression_edges_stat_sheet_test.gd:273`, `breakthrough_flow_test.gd:295`).
   - **Future Tuning Lever (Standing Rule from `difficulty-targets.md`):** Never weaken base rules (`gate_factor` or `pill_chance`) for the player. If a future full `tools/balance/autoplay.gd` run ever measures CF→NS combined edge crossing materially below `0.28`, the sanctioned edge-only lever is bumping `character_edges.json:player.breakthrough_bonus_by_gate[2]` from `2` to `3` pp (leaving base rules and all 4 unit tests intact).
2. **Step 2 (`nguyen_anh_to_hoa_than`, OQ #8) Confirmed Aligned:**
   - At `p_t_edge ∈ [0.87, 0.93]`, `TribulationRules.roll_target(p_t_edge)` lands cleanly in **`[0.215, 0.230]`** (matching Locked Ruling A4's `0.2245` calibration).
   - NPCs never execute combat tribulations (`thien-kiep.md` Rule 1, `AC-TK-05`); their gate fate table in `character_edges.json` (`base_g = 0.059 / 0.032`, `max_g = 0.30 / 0.20`, `1 in 15 / 1 in 20` cohort means) already incorporates tribulation mortality and sustains the 5,000-cultivator pyramid (`~27` Nascent Soul / `~3` Deity Transformation equilibrium; `50` / `4` starting world caps). **No changes to `character_edges.json` required.**
3. **Player Experience Guarantee (Not Punishing!):**
   - For a well-prepared Core Formation player (`top_end-r2` / `top_end_the_tu-r2`), `p_t_edge = 0.93` (`edge_min >= 0.85`, wave-1 wipe `<= 3%`) means clearing the breakthrough pill roll almost always culminates in a tense, dramatic, **winnable** 2-wave tribulation climax rather than a frustrating coin-flip death after decades of herb aging — while still punishing neglected glass-cannon or one-note builds (`p_t_base = 0.60 ± 0.05`).

---

## 5. Cross-Agent Handoff Notes

1. **`@tk-build-smith`:** Use the 15 locked boss IDs from `XIANXIA_GUIDE.md` paired 1:1 with the Reward Table in §2.2–§2.3 and the Tempered Buff budgets in §3.2 (`40.0 W` Step 1, `60.0 W` Step 2). Confirm Step 1 targets (`p_t_edge = 0.93 ± 0.03`, `edge_min >= 0.85`, `p_t_base = 0.60 ± 0.05`) so combined CF→NS crossing stays at `~0.29–0.30` with `cultivation_realms.json` untouched.
2. **`@tk-xianxia-expert`:** Note §1.1 — avoid *Bát Hoang* / *Cửu Châu* in Wave 2 prose; use real canonical hooks from §1.2 (*Kinh Trập Sơn*, *Tuyết Hỏa Giác*, *Minh Kính Đường*, *Khải Lôi Môn*, *Văn Lôi Đài*, *Hoắc Hàn Quang*, *Hàn Tử Ngưu*, *Mạc Quy Khư*, *Từ Nhật Minh*) only where fitting and without making any boss an NPC.
3. **`@tk-engine` & `@tk-merger`:**
   - Locked `tempered_buff.source` matches `#425`: `"tribulation_tempered_na"` (Step 1) and `"tribulation_tempered"` (Step 2).
   - Confirm optional `"tier"` on `talisman` rewards in `PACK_SCHEMA.md` §4.3 + `game_session.gd:8753` for Step 2 `#2` (`kim_cuong`, `tier: 4`, `qty: 3`, `rarity: 5`); if omitted from schema, use the zero-change `herb` fallback (`hon_nguyen_dao_chi`, `age: 420.0`, `qty: 1`, `rarity: 6`) noted in §2.3.
   - `cultivation_realms.json` and `character_edges.json` require **zero edits** in Wave 3.
4. **`@tk-critic-builds`:** All 15 rewards pass G4.1–G4.5 programmatically (`6/6` and `9/9` distinct, `15/15` distinct globally; exact `ItemRarity.of()` parity; `4` kinds in Step 1, `3` kinds in Step 2; `qty: 1` on all `max_uses` treasures; zero `R6` in Step 1, zero `R1–R3` in Step 2; zero `184k` Tier-4 named-artifact exploit; zero dud traps).
