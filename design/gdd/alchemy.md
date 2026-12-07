# Alchemy (Luyện Đan)

> **Status**: In Design
> **Author**: user + Claude
> **Last Updated**: 2026-11-29
> **Last Verified**: 2026-11-21
> **Implements Pillar**: 3 (Power Is Built, Not Given), 4 (Every Season Counts), 2 (Every Number Is Bounded and Visible)
> **Creative Director Review (CD-GDD-ALIGN)**: REVISED 2026-11-21 — breakthrough pills keep a named main herb (Pillar 2 concern closed) and a scarcity price (Pillar 3 concern closed), both after the Realms re-run

## Summary

Alchemy (luyện đan) turns herbs into pills: the breakthrough pills a realm gate needs, and cultivation, healing, detox, stat and lifespan pills. A recipe asks for herbs by **element value**, so many young herbs or one old one both serve. The brew succeeds on odds the alchemist builds (Đan Đạo mastery, Fire root, comprehension, `alchemy_success`), burns its herbs and a fuel of stones either way, and rewards extra value with quality. It closes the engine chain from root to breakthrough (Pillar 3), spends seasons of growing on one visible gamble (Pillars 4, 2), and its fuel is a small, lasting stone sink.

> **Quick reference** — Layer: `Feature` · Priority: `MVP` · Key deps: `Spirit Herbs & Fields, Item Database, Character Stats, Realms & Bottlenecks, Trade Goods`

## Overview

Alchemy (luyện đan) turns spirit herbs into pills (đan dược): breakthrough pills that a realm gate needs, cultivation pills, healing, detox, stat and lifespan pills. A brew follows a **recipe**: herbs counted by their age equivalents (Item Database Formula B), a difficulty, and a minimum Đan Đạo level. It succeeds with a chance built from the alchemist's Đan Đạo mastery, Fire root, comprehension and `alchemy_success`. A failed brew burns its herbs. Putting in older herbs than the recipe needs raises the pill's **quality**. NPC workshops brew too, as Trade Goods' craft plan, so pills are also a priced crafted good.

Alchemy is where seasons of herb growing become power. It is the last step of the engine chain (root → herbs → pills → breakthrough → combat), and it is a sink: herbs are spent whether or not the brew succeeds, and laying a cauldron costs fuel.

**Player fantasy:** the alchemist's gamble. Herbs tended for decades go into the cauldron for one attempt at the pill a breakthrough needs. The odds are the alchemist's own making (Pillar 3): a Fire root, a trained hand, older herbs for a better pill. Every term of the chance is shown before the fire is lit (Pillar 2).

## Detailed Design

### Core Rules

1. **Scope.** This GDD owns recipes (ingredients by element and value, difficulty, `min_level`, yield, toxicity, effect, price), brew success, pill quality, fuel, crit, the Đan Đạo mastery and capabilities #10 and #11. It does not own herb values and equivalents (Item Database Formula B), what a pill does to a character (Character Stats for toxicity and stat effects; Realms for breakthrough use), market prices (Regional Economy) or NPC workshops' plans (Trade Goods).
2. **A recipe is a record** in `items_recipes.json`: `id`, ingredients as a list of (`element`, `value`), for a breakthrough recipe also a **main herb** (`herb`, `min_age`, `qty`), `difficulty`, `min_level`, `yield`, `xp`, `toxicity`, `effect`, `price`; e.g. Ngưng Nguyên Đan needs 2 Kim Tủy Quả ≥ 42 years and Fire ≥ 41 *(user decisions 2026-11-21: recipes by element value; breakthrough main herb, user decision 2026-11-21 after the Realms re-run; `production/plans/herb-element-rework.md`)*. Supported pill `effect.type` handlers (`pill_effects.gd`, extended **Act X, 2026-12-06**): `tu_vi`, `dan_doc`, `tam_ma`, `heal_pct`, `stat` (the 6 canonical `thien_phu` keys: `ngo_tinh`, `can_cot`, `than_hon`, `khi_van`, `dao_tam`, `mi_luc`), `lifespan`, `purity` (weakest root), `element_purity` (targets one base element `kim`/`moc`/`thuy`/`hoa`/`tho`, capped by `max_uses`, requires owned root with purity `< 100`), `dual_cleanse` (washes both `dan_doc` and `tam_ma`, subject to `cleanse_potency_floor = 0.25`), and `breakthrough` (4 calibrated recipes only). Live catalogue (`Act X`, `2026-12-06`): **34 recipes** (`12` baseline + `22` new: 8 Clean-vs-Fierce `tu_vi` across all 5 realms, 4 permanent `thien_phu` pills, 4 high-tier cleanse/heal pills, 5 Five-Element Generating-Cycle `element_purity` pills, and 1 apex `lifespan` pill), all paired with VI/EN `desc` + `lore` overlays (`l10n/{vi,en}/items_recipes.json`).
3. **Brewing takes the season**, anywhere. The character picks a recipe; capability #10 allows one more brew in the same season.
4. **Level gate.** A recipe can be attempted at Đan Đạo level `min_level − 1` or above (level 0 can attempt level-1 recipes).
5. **Ingredients by value.** Each ingredient needs herbs of its element whose values (Item Database Formula B, `base_value × E(age / mature_years)`) add up to at least its `value`, so many young herbs or one old herb both serve. A multi-element herb fills one ingredient of any one of its elements at its full value. The default picks the youngest herbs first until the value is met, so an old treasure is never burned by accident; the player may choose others. Herbs are never split, and planted herbs are never used. A breakthrough recipe's **main herb** is the exception: it needs `qty` herbs of that named herb, **each at least `min_age`**, with no substitution by value or by other herbs, which is exactly how Realms Formula D's pill supply models it (rule 11). The brew is refused, with what is missing, if the herbs fall short.
6. **Fuel.** Lighting the cauldron costs `fuel = ceil(fuel_frac × price)` linh thạch (Formulas F2). It is paid when the brew starts and burned whatever the result: a sink in Regional Economy Formula H. The brew is refused if the character cannot pay. **A breakthrough pill (a recipe with a main herb, rule 2) burns no fuel** (user decision 2026-11-22, after the harness A/B: at 20 a brew, Trúc Cơ Đan's fuel cost a poor Qi Refining life its attempts, and the share of lives reaching Foundation Establishment fell from 65 % to 44 %).
7. **Success.** The chance is `p_brew` (Formulas F1), the designed form shared with Realms Formula D and Character Stats rule 14: a base from difficulty, Đan Đạo level and comprehension, plus 0.25 points per Fire purity, with `alchemy_success` dividing the failure chance, clamped to 5–95 %. *(The built code adds `alchemy_success` linearly; it changes to this form.)*
8. **Failure.** The herbs and the fuel are lost ("the cauldron cracks"). The alchemist gains half the recipe's xp. With capability #11 there is a chance of one strange pill (`mutated_pill`).
9. **Success.** The brew makes `yield + alchemy_yield` pills, plus `crit_extra_yield` on a Khí vận crit (chance `eff(khi_van) × 0.0015`, Character Stats). Quality is the rank of ρ (value put in over value needed, summed over the ingredients) against `quality_grade_thresholds`. **Player-brewed breakthrough pills (`effect.type == "breakthrough"`) carry `bound: true` on creation** (`codex-karmic-carryover.md` Rule 4a / Locked Ruling A2; `item-database.md` Rule 13), excluding them from Continue-mode heir estate transfer and market resale. Pills of the same recipe, quality, and `bound` state stack. The alchemist gains the recipe's xp.
10. **Đan Đạo mastery** (đạo nghệ, levels 0–9). Level n + 1 costs `xp_per_level × (n + 1)`, and each level adds `skill_success_per_level` to the base chance (Character Stats storage; not a sheet modifier, so not curved).
11. **Breakthrough recipes are calibrated.** The four breakthrough pills keep a named **main herb** with the calibrated quantity and `min_age` (rule 5), and their companion herb becomes an element value (Formulas F5). The Realms re-run of 2026-11-21 showed that a value-form main ingredient roughly doubles pill supply at every gate (compounding basic herbs; buying cheap basics off the shelf), so the main herb stays exactly as Realms calibrates it, and Realms' rule that no market stocks a main herb stands. A change to a main herb re-runs Realms Formula D.
12. **Price follows the margin, not the reverse.** A recipe that sells is priced so Trade Goods Formula J's craft margin, fuel included, sits in 1.2–2.0; the lint reads ingredient values directly. Where a recipe's ingredients are fixed (rule 11, or by design), its price moves instead. *(User decision 2026-11-21: this replaces the "raise their inputs and keep their prices" part of the 2026-11-14 decision for Tẩy Tủy and Diên Thọ Đan; their built ingredients stand and their prices fall. Trade Goods is amended.)* **Breakthrough pills have a scarcity price instead** (user decision 2026-11-21, after the M_market check): the four keep their prices (Trúc Cơ 400, Ngưng Nguyên 3,000, Hóa Anh 12,000, Hóa Thần 40,000) and the margin lint skips them, because Realms counts on almost no bought pills (`M_market ≈ 0`: a pill stocked about 1 restock in 10 at 11–15 years of missions). At 1,140 a Core Formation pill would cost 4–6 years of missions and fall inside a Foundation Establishment life.
    - **Market (`#20`, Approved) Pill Channel Split & Tier-1 Content Prerequisite (`market.md` Rules 4 & 10, F3, F7, OQ #2b):**
      - *Tier-1 ordinary stalls (`market.md` Rule 4 & F3):* Stock repeatable pills scaled to settlement tier (`village` `T0–T1`, `town`/`sect_hall`/`minor_seat` `T0–T2`, `market`/`city` `T0–T3`, `great_seat` `T0–T4`; recipe tier maps via `int(r.tier)` if present, else `clampi(CraftEconomy.tier_of(gd, float(r.price)) - 1, 0, 4)`), and **strictly exclude** both **breakthrough pills (`effect.type == "breakthrough"`)** (superseding legacy `stock_breakthrough_pill_chance = 0.30` and preserving `M_market ≈ 0`) and **permanent `max_uses > 0` pills** (`huyet_khi_dan`, `tay_tuy_dan`, `dien_tho_dan`, plus Act X's 10 permanent `stat`/`element_purity`/`lifespan` pills). **Resolved 2026-12-06 (Act X):** repeatable `T0–T4` (`pill1..pill5`) shelves are now fully populated across all 5 realms (`12` new repeatable `tu_vi` and cleanse/heal recipes; Open Question 7 closed).
      - *Tier-2 routing for permanent `max_uses > 0` pills (`market.md` Rule 10 & F7):* Permanent `max_uses > 0` pills (`huyet_khi_dan`, `tay_tuy_dan`, `dien_tho_dan`) route strictly to Tier-2 channels (split `qty == 1` per Tier-2 verb), are **banned from auto-generated *Vạn Bảo Lâu* Showcase slots** (appearing on Showcase only if player-pawned) and **banned from NPC Auction consignment**, and clamp **`WTP_mult ≤ 0.79`** (`upgrade_cap = 0.79` across both `if` and `else` branches — even for collectors — capping Direct NPC Barter at **`0.79× V_appraised`** and player-consigned Auctions at **`0.711×` net**) to prevent brew-flipping while preserving Formula J. Pavilion-authenticated **House-supplied Great-Seat Auction lots (`consignor_id == ""`)** allow `upgrade_cap = 1.35` (clearing up to **`1.35× V_appraised`**, above `house_reserve = 1.15×`).
13. **NPC workshops** brew through Trade Goods' craft plan and pay fuel the same way, booked as one aggregate burn in Formula H. A workshop sources an element value from the ingredient's `usual` herb (the herb the recipe used before the rework), so Trade Goods' calibrated demand for each herb good is unchanged; only players substitute by value.
14. **Visibility** (Pillar 2). Before lighting the fire, the screen shows the herbs to be used with their ages and values against each ingredient's value, the fuel, the chance with each term on its own line, the quality that ρ will give, and the toxicity; after the brew, the roll and the result.

### States and Transitions

**A brew (one attempt)**

| State | Meaning | Becomes | When |
|---|---|---|---|
| Chosen | A recipe is picked | Ready; Refused | The checks pass (level, herbs by value, fuel); or one fails, with the reason |
| Ready | The herbs and fuel are shown, with the chance and the quality ρ would give | Lit; Chosen | The player confirms; or changes the herb choice |
| Lit | Fuel paid and burned; herbs consumed | Succeeded; Failed | The roll against `p_brew` |
| Succeeded | Pills made: yield, crit, quality; full xp | Done | At once |
| Failed | Herbs and fuel lost; half xp; with #11, a chance of a strange pill | Done | At once |
| Done | The season passes (with #10, one more brew may follow in the same season) | — | — |

**Đan Đạo mastery:** level 0 → 9 by xp; it never falls. **Pills** are Item Database items (held, stacked by recipe and quality, consumed on use).

### Interactions with Other Systems

| System | Direction | What flows | Owner of the interface |
|---|---|---|---|
| Spirit Herbs & Fields #14 | in | Harvested herbs with their ages | Spirit Herbs |
| Item Database #13 | in / out | In: herb values (Formula B), element lists, pill templates. Out: pills with quality, stacks; `pill_value = price × (1 + 0.5 × quality)` | Item Database (items, values); this GDD (recipes) |
| Character Stats #7 | in / out | In: Fire purity, comprehension, Khí vận (crit), `alchemy_success` (failure divider), `alchemy_yield`, the Đan Đạo level storage. Out: a pill's toxicity and stat effects when it is used | Character Stats (stats, toxicity); this GDD (the brew) |
| Realms & Bottlenecks #8 | out / in | Out: breakthrough pills by tag and quality; `p_brew0`. In: the calibration that fixes the four breakthrough recipes (Formula D) | Realms (the gate and calibration); this GDD (the recipes) |
| Trade Goods #45 | out / in | Out: recipes as a crafted class's inputs; the margin lint's inputs. In: NPC workshops' craft plan | Trade Goods (plan, lint); this GDD (recipes, fuel) |
| Regional Economy #43 | out | Fuel burned (player per brew; NPC workshops as one aggregate) in Formula H; pill prices | Regional Economy |
| Market & Spirit Stone Economy #20 | out | Tier-1 settlement-tiered shelves stock repeatable `T0–T4` pills (Hard Content Prerequisite OQ #2b: add repeatable `T2–T4` recipes so shelves do not collapse to `T0–T1`) and strictly exclude breakthrough (`effect.type == "breakthrough"`) and permanent `max_uses > 0` pills (`huyet_khi_dan`, `tay_tuy_dan`, `dien_tho_dan`); permanent `max_uses` pills route to Tier-2 (banned from auto-Showcase & NPC consignment; capped at `0.79× V_appraised` in Barter & player-consigned Auctions; House Great-Seat Auction lots clear up to `1.35×`) | Market (`#20`, Approved); this GDD (recipes, prices) |
| Time & Turn #4 | in | The season a brew takes | Time & Turn |
| Đạo Đồ #10 | in | Capabilities #10 (second brew a season) and #11 (strange pill on failure) | Đạo Đồ |
| Sects #26 | out | Pills as kind stipends (Trade Goods' kind share) | Sects |
| Event Engine #23 | out | Gifted pills enter like brewed ones | Event Engine |
| Game UI #37 | out | The brew screen data | This GDD owns the data; UI owns layout |

## Formulas

Starting values are built ones or **guesses** for the balance harness. Herb values are Item Database Formula B's.

### F1. Brew success

The brew_success formula is defined as:

`p0 = (100 − difficulty + skill_success_per_level × L + 0.1 × comprehension) / 100`; `p_brew = clamp(1 − (1 − p0 − 0.0025 × Fire) / (1 + max(0, alchemy_success) / 100), 0.05, 0.95)` (the form shared with Realms Formula D and Character Stats rule 14)

**Variables:**
| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| difficulty | int | 40–75 | recipe | The recipe's difficulty |
| L, skill_success_per_level | int, float | 0–9; 6 | Character Stats storage; `items_recipes.json` | Đan Đạo level; points per level |
| comprehension | float | 0+ | Character Stats (effective) | Ngộ tính, 0.1 points each |
| Fire | float | 0–100+ | Spiritual Roots | 0.25 points per purity |
| alchemy_success | float | any; floored at 0 | Character Stats | Divides the failure chance |

**Output Range:** 5–95 %.
**Example:** Ngưng Nguyên Đan (difficulty 70), L 5, comprehension 50, Fire 60, `alchemy_success` 20: p0 0.65, failure 1 − 0.65 − 0.15 = 0.20, ÷ 1.2 = 0.167, so **p_brew 0.83**.

### F2. Fuel

The brew_fuel formula is defined as:

`fuel = ceil(fuel_frac × price)`, or 0 for a breakthrough pill (rule 6)

**Variables:**
| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| fuel_frac | float | 0.05 | data file *(guess)* | Share of the recipe's price burned per brew |
| price | int | 12–40,000 | recipe | The recipe's price |

**Output Range:** 0 (the four breakthrough pills) or 1 stone (Tụ Khí Đan) to 107 (Diên Thọ Đan).
**Example:** the repriced Diên Thọ Đan (2,140) burns 107 a brew; Ngưng Nguyên Đan, a breakthrough pill, burns none.

### F3. Quality and value

The pill_quality formula is defined as:

`ρ = Σ value put in / Σ value needed` over the ingredients; quality = the highest rank q with ρ ≥ `quality_grade_thresholds[q]`; `pill_value = price × (1 + 0.5 × quality)` (Item Database)

**Variables:**
| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| quality_grade_thresholds | float list | 0 / 1.5 / 2.5 / 4 | `items_recipes.json` | ρ at which ranks 0–3 begin |

**Output Range:** quality 0–3.
**Example:** Hoàng Long Đan (Fire ≥ 11, Earth ≥ 20; V 31) with Fire 22 and Earth 40 put in: ρ = 62 / 31 = 2.0, quality 1. For a breakthrough recipe the main herb counts its value at `min_age` as the need, so older main herbs raise ρ too.

### F4. Price from the margin (a recipe whose ingredients are fixed, rule 12)

The recipe_price formula is defined as:

`price = m* × bm_raw × V_in / (sr_fin × yield × ps_mean − m* × fuel_frac)`

**Variables:**
| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| m* | float | 1.8 | data file *(guess; the middle of Trade Goods' 1.2–2.0)* | Target margin |
| bm_raw, sr_fin | float | 1.10; 0.6 | Regional Economy Formula G | Raw buy factor; finished sell ratio |
| ps_mean | float | 1 | Trade Goods Formula J's convention | Mean success assumed by the lint |
| V_in | float | ≥ 1 | Item Database Formula B | Σ ingredient values |
| yield | int | 1–2 | recipe | Pills per brew |

**Output Range:** a price that sets the margin at m*.

| Recipe | Inputs by element value (V_in) | Margin at today's price | New price | Margin |
|---|---|---|---|---|
| Tẩy Tủy Đan | Fire 50 + Water 62 = 112 | 6.06 (2,500) | **430** | 1.80 |
| Diên Thọ Đan | Wood 400 + Metal 150 = 550 | 3.51 (5,000) | **2,140** | 1.80 |

Ngưng Nguyên Đan is a breakthrough pill and keeps its scarcity price of 3,000 (rule 12), outside the lint. The other nine recipes sit at 0.86–3.16 with fuel; those above 2.5 earn under `margin_warn_profit` (600) a brew, so the lint does not warn. Trúc Cơ Đan's margin is 1.74 under the re-tuned curve (its Earth 96, Formulas F5).

### F5. Breakthrough recipes: main herb and companion value (rule 11)

The breakthrough_values formula is defined as: the main herb keeps the calibrated `qty` × herb ≥ `min_age`; the companion's value `V_e = qty × base_value × E(min_age / mature_years)` (Item Database Formula B, with the effective knee and doubling).

| Pill | Main herb (each at least) | Companion value |
|---|---|
| Trúc Cơ Đan (FE) | 2 Hoàng Tinh Sâm ≥ 40 y | Fire ≥ 11 |
| Ngưng Nguyên Đan (CF) | 2 Kim Tủy Quả ≥ 42 y | Fire ≥ 41 |
| Hóa Anh Đan (NS) | 4 Anh Tâm Liên ≥ 60 y | Fire ≥ 11 |
| Hóa Thần Đan (DT) | 4 Hóa Thần Quả ≥ 100 y | Wood ≥ 320 |

**Realms re-run (2026-11-21; `production/plans/herb-element-rework.md`).** Root-free, 3 plots, h 1: with value-form main ingredients, the years to ripen k pills fell from 120 / 250 / 500 (k = 1 / 3 / 6) to 103 / 119 / 129 at CF → NS and from 200 / 480 / 960 to 116 / 132 / 142 at NS → DT, so brews in the window rose from 3–4 to 6 or more at every gate, and one pill's herbs could be bought as hundreds of mature basics (about 4,000 stones at NS). With the main herb kept, its supply is identical to the calibration, and the companions (small values) are never the slower ingredient. **The main herbs are therefore no longer provisional**, and the breakthrough pills keep their scarcity prices (rule 12), so `M_market ≈ 0` holds as calibrated: nothing here is provisional any more.

### F6. Mastery

The dan_dao_xp formula is defined as: a success gives the recipe's `xp`, a failure `xp × fail_xp_fraction`; level n + 1 costs `xp_per_level × (n + 1)`.

**Variables:**
| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| xp | int | per recipe | recipe | Xp of a success |
| fail_xp_fraction, xp_per_level, max_level | float, float, int | 0.5; 100; 9 | `items_recipes.json` (as built) | Failure share; level cost scale; top level |

**Output Range:** level 0–9 (4,500 xp to level 9).

### Boundary and loop checks

- **Difficulty 100 at level 0:** p0 0, so `p_brew` clamps at 0.05. **Negative `alchemy_success`:** floored at 0, so it never raises the failure chance.
- **ρ below 1:** cannot happen; the brew is refused if the value falls short.
- **Fuel for a price-1 recipe:** at least 1, by the ceil.
- **Positive loop:** brews → xp → higher odds → more brews. Bounded by level 9 and the 95 % clamp.
- **Sink size:** fuel is modest (at most 107 a brew; breakthrough pills burn none). Crafting fuel is a real but small sink; most of its volume comes through NPC workshops.

## Edge Cases

**Before the brew**

- **If the alchemist's level is below `min_level − 1`**: refused, with the level needed, and nothing is spent.
- **If the herbs of an element fall short of the value**: refused, with each missing value ("Metal 252 needed, 180 held"). Nothing is spent.
- **If the fuel cannot be paid**: refused, nothing spent.
- **If a multi-element herb could fill two ingredients**: it fills one, chosen by the player; the default puts it where the shortfall is larger.
- **If only an old treasure herb can meet a value**: the default uses it only when no younger set suffices, and the screen warns which herb is about to be spent.
- **If the player picks more value than needed**: allowed; the excess raises ρ and so quality (F3), and none of it is refunded.

**The brew**

- **If the season ends mid-way**: it cannot; a brew is the whole season (or the second slot with capability #10).
- **If `p_brew` would pass 95 % or fall below 5 %**: it is clamped.
- **If the brew fails with capability #11**: the strange pill is rolled after the herbs and fuel are lost; it never refunds them.
- **If Khí vận crits on a recipe with yield 1**: the brew makes 2.
- **If two brews run in one season** (#10): each pays its own fuel and herbs and rolls on its own.

**Values and prices**

- **If a herb's value is fractional**: values are summed as stored and compared at the end; the screen rounds for display only.
- **If a recipe's price falls into a lower crafted-goods band** (Tẩy Tủy, Trade Goods `pill_band_edges`): the pill is priced and stocked in its new band; Trade Goods is amended.
- **If Item Database's re-tune changes a herb's value curve**: every recipe's value need is re-checked against the Realms calibration before release (F5).

**Pills and NPCs**

- **If pills of the same recipe and quality already exist**: they stack.
- **If an NPC workshop brews**: its fuel is part of Trade Goods' workshop cost and booked as one aggregate burn, never per brew.
- **If a pill is a breakthrough pill**: Realms decides when it can be used; Alchemy only makes it.

## Dependencies

| System | Type | Interface | State | Lists Alchemy? |
|---|---|---|---|---|
| Spirit Herbs & Fields (#14) | Hard | Harvested herbs and their ages | Designed, in review | Yes |
| Item Database (#13) | Hard | Herb values (Formula B), element lists, pill items, `pill_value` | In review | Yes; **catalogue and Formula B re-tune owed** (`production/plans/herb-element-rework.md`) |
| Character Stats (#7) | Hard | Fire purity, comprehension, Khí vận, `alchemy_success`, `alchemy_yield`, Đan Đạo storage, pill toxicity | In review | Yes |
| Realms & Bottlenecks (#8) | Hard (both ways) | Breakthrough pills; `p_brew0`; the calibration behind the four breakthrough recipes | In review | Yes; **Formula D re-run for the value form owed** |
| Trade Goods (#45) | Hard | Crafted class, craft plan, margin lint, `pill_band_edges` | Approved | Yes; **amendment owed** (prices, value-form lint, NPC fuel) |
| Regional Economy (#43) | Soft (out) | Fuel burned in Formula H; pill prices | Approved | Yes; **fuel term owed** (`burn_craft`) |
| Time & Turn (#4) | Soft | The season a brew takes | Built, no GDD | n/a |
| Đạo Đồ (#10) | Soft | Capabilities #10, #11 | In review | Yes |
| Event Engine (#23) | Soft | Gifted pills | Designed | Yes |
| Sects (#26) | Soft | Pills as kind stipends | Approved | **No: note owed** |
| Game UI (#37) | Soft | The brew screen | Not started | n/a |
| Market & Spirit Stone Economy (#20) | Soft (out) | Tier-1 repeatable `T0–T4` shelves (Hard Content Prerequisite OQ #2b for `T2–T4` recipes); Tier-1 bans on `effect.type == "breakthrough"` & permanent `max_uses` pills; Tier-2 `0.79×` Barter/player-Auction cap & `1.35×` House Great-Seat Auction cap | Approved 2026-11-29 (`design/gdd/market.md`) | Yes |
| Artifact Refining (#16) | Soft (sibling craft) | Shared `burn_craft` sink (Formula H) & Trade Goods Formula J craft-margin policy | Approved 2026-11-29 (`design/gdd/artifact-refining.md`) | Yes |
| Talismans (#18) | Soft (sibling craft) | Shared `burn_craft` sink, `market_shelved = false` breakthrough exclusion (`pha_canh` mirrors breakthrough pills), & optional unplanted-herb elemental ink catalyst | Approved 2026-11-29 (`design/gdd/talismans.md`) | Yes |
| Spirit Beasts & Spirit Insects (#19) | Soft (shared supply) | Shared `items_herbs.json` supply with `breakthrough_main_herbs(gd)` excluded and aged alchemy herbs (`held_value > 2 × herb_credit`) protected from auto-feed | Approved 2026-11-29 (`design/gdd/spirit-beasts.md`) | Yes |

**Circularity:** none added. Alchemy reads herbs and stats and writes pills; Realms' calibration constrains the recipes but is a design-time check, not a runtime loop.

**Owed:** back-links in Trade Goods, Regional Economy, Sects and Realms, plus the herb rework's Item Database and Trade Goods catalogue changes. None has been edited.

**Back-link written 2026-11-25** (world-depth rulings): **NPC Traits** (#42, rule 8a) opens `craft:alchemy`
(`pill_master_tongue`) on an alchemist; what the edge gives is this GDD's rule, still to write (NPC Traits Open
Question 15).

**Back-links written 2026-11-29** (`#16`, `#18`, `#19`, `#20` all Approved):
- **Market & Spirit Stone Economy** (`#20`, Approved, `design/gdd/market.md` Rules 4 & 10, F3, F7, OQ #2b): (1) **Hard Content Prerequisite** queued in Open Question 7 to add repeatable `T2–T4` pill recipes to `alchemy.md` / `assets/data/items_recipes.json` (feeding F3 settlement-tiered Tier-1 shelves so `town`/`city`/`great_seat` shelves do not fall back step-by-step to `T0–T1`); (2) Tier-1 stalls strictly exclude both breakthrough pills (`effect.type == "breakthrough"`) and permanent `max_uses > 0` pills (`huyet_khi_dan`, `tay_tuy_dan`, `dien_tho_dan`); (3) permanent `max_uses` pills route to Tier-2 (banned from auto-Showcase & NPC consignment, capped at `0.79× V_appraised` in Barter and player-consigned Auctions to prevent brew-flipping, while House-supplied Great-Seat Auction lots clear up to `1.35×`).
- **Artifact Refining** (`#16`, Approved, `design/gdd/artifact-refining.md`), **Talismans** (`#18`, Approved, `design/gdd/talismans.md`), and **Spirit Beasts & Spirit Insects** (`#19`, Approved, `design/gdd/spirit-beasts.md`): sibling crafts/companion systems aligned on `burn_craft`, Formula J margins, `breakthrough_main_herbs(gd)` protection, and `market_shelved = false` breakthrough parity.
- **Codex & Karmic Carryover** (`#12`, `design/gdd/codex-karmic-carryover.md` Rule 4a / Locked Ruling A2): player-brewed breakthrough pills (`effect.type == "breakthrough"`) carry `bound: true` on creation and are excluded from Continue-mode heir inheritance.

## Visual/Audio Requirements

Art bible §1–4 are still placeholders; this section draws on §7 and the pillars.

- **Terminal today.** The brew screen prints the recipe, a per-element value bar as text (`Metal 252 / 252 ✓`), the herbs to be spent with age and value, the fuel, `p_brew` with one line per term, the quality ρ gives, and the toxicity; after the roll, the result line.
- **Game UI intent.** An ink-wash cauldron over a fire whose colour follows the dominant element; herbs drop in as medallions (art bible §7.9 frames, §7.5 hues). Success: smoke clears to a pill in its quality's ring; failure: the cauldron cracks.
- **Events needing a visual and sound later:** lighting the fire, success with quality, a Khí vận crit, failure, the strange pill (#11), a level gained.

## Game Feel

The moment that matters: **the roll on a breakthrough pill**, with every term visible beforehand, so the result feels earned or bravely risked.

- **Before:** the screen makes the choice plain: which herbs go in, what the old treasure would add in quality, what is burned.
- **After:** the result names the deciding term ("Fire root +15 pp") and, on failure, what was lost.

## UI Requirements

| Screen or element | Must show | Must allow |
|---|---|---|
| Recipe list | Known recipes with level gate, element values needed, held value per element, fuel, `p_brew` | Pick a recipe |
| Brew screen | Herbs chosen per ingredient (age, value), the old-treasure warning, multi-element herbs' assignment, fuel, `p_brew` lines, quality preview, toxicity | Change the herb choice; assign a multi-element herb; light the fire |
| Result | Roll vs chance, pills made with quality and crit, xp, a level gained, what was lost on failure | Continue |
| Character sheet | Đan Đạo level and xp | Open the breakdown |

All of these work in the debug terminal first, with numbered menus.

> **📌 UX Flag — Alchemy:** this system has UI requirements. In Pre-Production, run `/ux-design` for the brew screen and the recipe list before writing epics. Stories that touch this UI should cite `design/ux/[screen].md`, not this GDD.

## Cross-References

| This GDD | References | What |
|---|---|---|
| Rules 5, 9; F3, F5 | Item Database Formula B; rule 15 | Herb value, pill value, the catalogue (rework owed) |
| Rule 7; F1 | Realms Formula D; Character Stats rule 14 | `p_brew`'s form, the failure divider |
| Rules 11, 12; F4, F5 | Realms Formula D; Trade Goods Formula J; `pill_band_edges` | Calibrated recipes, the margin lint, price bands |
| Rules 6, 13; F2 | Regional Economy Formula H (`burn_craft`, all three crafts' fuel) | Fuel as a sink |
| Rule 9 | Character Stats (Khí vận crit) | Crit chance |
| Rules 3, 8 | Đạo Đồ capabilities #10, #11 | Second brew, strange pill |
| Rule 1 | Spirit Herbs & Fields | Herb supply |
| Overall | `production/plans/herb-element-rework.md` | The element-value recipe decision |
| Rule 12; OQ 7 | `design/gdd/market.md` (`#20`, **Approved**) | Rules 4 & 10, F3, F7, OQ #2b: Tier-1 repeatable `T0–T4` shelves & `T2–T4` recipe prerequisite, Tier-1 breakthrough & `max_uses` pill exclusions, Tier-2 `0.79×` Barter/player-Auction cap & `1.35×` House Great-Seat Auction cap |
| Rules 6, 12; F2, F4 | `design/gdd/artifact-refining.md` (`#16`, **Approved**) | Shared `burn_craft` sink & Formula J craft-margin policy |
| Rules 6, 12 | `design/gdd/talismans.md` (`#18`, **Approved**) | Shared `burn_craft` sink, `market_shelved = false` breakthrough parity (`pha_canh`), & unplanted-herb ink catalyst |
| Rules 5, 11 | `design/gdd/spirit-beasts.md` (`#19`, **Approved**) | Shared `items_herbs.json` supply with `breakthrough_main_herbs(gd)` exclusion & aged-herb auto-feed guard |

## Acceptance Criteria

**Core rules**

- **AC-AL-01** [Logic] Rule 4. **GIVEN** Đan Đạo level 4 and a recipe with `min_level` 6, **THEN** refused with "level 5 needed" and nothing spent; **GIVEN** level 5, **THEN** allowed.
- **AC-AL-02** [Logic] Rule 5. **GIVEN** Hoàng Long Đan (Fire ≥ 11, Earth ≥ 20) and Earth herbs worth 15, **THEN** refused with "Earth 20 needed, 15 held"; **GIVEN** five Earth herbs worth 5 each, **THEN** the default takes them youngest first until 20 is met, splitting none. **GIVEN** Ngưng Nguyên Đan with one Kim Tủy Quả at 42 and Metal herbs worth 500, **THEN** refused with "Kim Tủy Quả ≥ 42 years: 1 of 2" (the main herb is never substituted).
- **AC-AL-03** [Logic] Rule 5. **GIVEN** a Fire-Earth herb worth 50 and a recipe needing Fire 41 and Earth 30, **THEN** the herb fills only one of them at 50; **GIVEN** planted herbs, **THEN** they are never used.
- **AC-AL-04** [Logic] Rule 6, F2. **GIVEN** a price of 1,140, **THEN** 57 stones are burned when the brew starts, on success or failure; **GIVEN** Tụ Khí Đan (12), **THEN** 1; **GIVEN** 56 stones held, **THEN** refused, nothing spent.
- **AC-AL-05** [Logic] Rule 7, F1. **GIVEN** difficulty 70, level 5, comprehension 50, Fire 60, `alchemy_success` 20, **THEN** `p_brew` is 0.833 (±0.005). **GIVEN** difficulty 100 at level 0, **THEN** 0.05; **GIVEN** a chance above 0.95, **THEN** 0.95; **GIVEN** `alchemy_success` −30, **THEN** it is treated as 0.
- **AC-AL-06** [Logic] Rule 8. **GIVEN** a failed brew, **THEN** the herbs and fuel are gone and half the recipe's xp is gained; **GIVEN** capability #11, **THEN** a strange pill may appear and nothing is refunded.
- **AC-AL-07** [Logic] Rule 9. **GIVEN** a success with yield 1, `alchemy_yield` 0 and a Khí vận crit, **THEN** 2 pills; **GIVEN** an existing stack of that recipe and quality, **THEN** they merge.
- **AC-AL-08** [Logic] Rule 9, F3. **GIVEN** Hoàng Long Đan with Fire 22 and Earth 40 put in against needs of 11 and 20, **THEN** ρ is 2.0 and quality 1; **GIVEN** ρ 4.0, **THEN** quality 3; **GIVEN** quality 2 on a 1,140 pill, **THEN** `pill_value` 2,280.
- **AC-AL-09** [Logic] Rule 3. **GIVEN** a brew, **THEN** the season passes; **GIVEN** capability #10, **THEN** a second brew may follow in the same season, each with its own fuel, herbs and roll.
- **AC-AL-10** [Logic] Rule 10, F6. **GIVEN** level 0, **THEN** level 1 costs 100 xp and level 2 costs 200; **GIVEN** 4,500 xp in all, **THEN** level 9, and no level beyond.
- **AC-AL-11** [Logic] Rule 14. **GIVEN** the brew screen, **THEN** it shows the herbs to be spent with ages and values against each need, the fuel, `p_brew` with one line per term, the quality ρ gives, and the toxicity.

**Formulas and data**

- **AC-AL-12** [Config] F4. **GIVEN** the shipped recipes, **THEN** Tẩy Tủy Đan is 430 and Diên Thọ Đan 2,140, each with margin 1.80 (±0.02) including fuel; the four breakthrough pills keep 400 / 3,000 / 12,000 / 40,000 and the lint skips them; no other recipe above 2.5 earns `margin_warn_profit` or more a brew.
- **AC-AL-13** [Config] F5. **GIVEN** the shipped breakthrough recipes, **THEN** their main herbs are 2 Hoàng Tinh Sâm ≥ 40, 2 Kim Tủy Quả ≥ 42, 4 Anh Tâm Liên ≥ 60 and 4 Hóa Thần Quả ≥ 100 years, and their companion values Fire 11, Fire 41, Fire 11 and Wood 320.

**Cross-system**

- **AC-AL-14** [Integration] Realms Formula D. **GIVEN** a brew of a breakthrough pill, **THEN** its success chance equals Realms' `p_brew` for the same inputs.
- **AC-AL-15** [Integration] Regional Economy Formula H. **GIVEN** a season with player brews and NPC workshop brews, **THEN** the player's fuel and the workshops' aggregate fuel are separate sink entries, and `ΔM = F_mine − sinks` holds.
- **AC-AL-16** [Integration] Character Stats. **GIVEN** a pill with toxicity 10 taken, **THEN** toxicity rises by Character Stats' rule (10 × the resistance factor).
- **AC-AL-18** [Logic] Rule 6. **GIVEN** the four breakthrough recipes, **THEN** `fuel` is 0; **GIVEN** Hoàng Long Đan (90), **THEN** `fuel` is `ceil(0.05 × 90)` = 5.

**Screens**

- **AC-AL-17** [UI] **GIVEN** the brew screen for a recipe with a multi-element herb and an old treasure herb available, **THEN** a screenshot in `production/qa/evidence/` shows the value bars per element, the treasure warning, the fuel and the chance lines, with no meaning carried by colour alone.

**Gaps noted (not criteria):** the breakthrough values' fairness waits on the Formula B re-tune and the Realms re-run; recipe content (more recipes, multi-element herbs, and repeatable `T2–T4` pill recipes required by Market `#20` OQ #2b / F3) waits on the catalogue rework.

## Open Questions

| # | Question | Owner | Resolve by |
|---|---|---|---|
| 1 | **Decided 2026-11-21:** Item Database's effective knee and doubling (K_y 30, D_y 10 years); F5 recomputed under it. The Realms re-run (question 2) remains | Item Database; user | Done |
| 2 | **Closed 2026-11-21:** the Realms re-run found value-form main herbs doubled supply, so breakthrough pills keep named main herbs (rule 11); breakthrough pills keep scarcity prices so `M_market ≈ 0` holds (rule 12). A harness pass with real lives still confirms the edge | Realms; Balance Harness | Done (harness confirmation pending) |
| 3 | Back-links owed: Trade Goods (prices, value-form lint, NPC fuel, band moves), Regional Economy (`burn_craft`), Sects (kind pills), Realms | user | After this GDD |
| 4 | **Closed 2026-11-21:** six multi-element herbs (Xích Huyết Đằng Fire+Wood, Băng Tâm Thảo Water+Metal, Kim Tủy Quả Metal+Earth, Vạn Niên Mộc Linh Wood+Earth, Anh Tâm Liên Water+Wood, Hóa Thần Quả Fire+Metal); new recipes for them are content work | user | Done |
| 5 | `fuel_frac` (0.05) and the sink size: is crafting fuel worth keeping as a sink, or only as a cost? **Partly closed 2026-11-22:** the harness A/B found fuel on breakthrough pills cut the Foundation gate, so they burn none (rule 6); fuel stays on market pills | Balance Harness | Sink size still open |
| 6 | **Implemented 2026-11-21:** recipes by element value with a strict main herb, fuel, the designed `p_brew` form. Still lagging, in Character Stats' code: the stat sheet caps `alchemy_success` at 3 (rule 14 replaced the cap with the failure divider on 2026-11-10) | implementer (Character Stats) | Next Character Stats build pass |
| 7 | ~~**Hard Content Prerequisite (`#20` Market OQ #2b / F3, queued 2026-11-29):** Add repeatable `T2–T4` pill recipes to `alchemy.md` and `assets/data/items_recipes.json`~~ **Resolved 2026-12-06 (Act X):** expanded `items_recipes.json` from `12 -> 34` (`+22` recipes: 8 Clean-vs-Fierce `tu_vi` across LK–HT + 4 repeatable cleanse/heal filling `pill1..pill5` T0–T4 shelves + 10 permanent `stat`/`element_purity`/`lifespan` routed to Tier-2/Auctions; all 4 breakthrough recipes unchanged) | game-designer / content | Done |
