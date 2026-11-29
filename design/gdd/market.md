# Market & Spirit Stone Economy (Phường Thị & Linh Thạch)

> **Reverse-documented & Half-Redesigned** — reverse-documented from `src/gameplay/economy/market.gd`, `src/gameplay/economy/economy_rules.gd`, `assets/data/session_actions.json` (`market`), and `assets/data/economy.json` (`shop`/`shelf`) on `2026-11-29`, at commit `7b8db322`, and extended with user-ratified redesign rules (2026-11-29) closing all provisional `#20` contracts across `#9`, `#16`, `#17`, `#18`, `#19`, `#40`, and `#43`.
> **Status**: Designed (Part A live baseline at `7b8db322` + Part B user-ratified half-redesign; ready for independent `/design-review` or holistic `/review-all-gdds` pass)
> **Creative Director Review (CD-GDD-ALIGN)**: APPROVED 2026-11-29 (checked against `game-concept.md` Pillars 1–5, MDA aesthetics, and standalone `## Player Fantasy`)
> **Author**: user + agents (economy-designer, systems-designer, game-designer)
> **Last Updated**: 2026-11-29
> **Last Verified**: 2026-11-29
> **Implements Pillar**: Pillar 2 (Every Number Is Bounded and Visible), Pillar 3 (Power Is Built, Not Given), Pillar 4 (Every Season Counts), Pillar 5 (A World That Remembers)

## Summary

Market & Spirit Stone Economy (*Phường Thị & Linh Thạch*, `#20`) is the player-facing trading and currency contract sitting directly atop Regional Economy & Trade (`#43`) and Trade Goods (`#45`). It specifies how every settlement market (`owner_id = "market:<place_id>"`) builds seasonal raw-good pool views (`restock_raw`) alongside settlement-tiered yearly finished and specialty shelves (artifacts, pills, tiered talismans, Grade-1 `artifact_blueprint`s, starter `diagram_manual`s, `cong_phap`, and city/great-seat `beast_egg` / `insect_brood` stock while strictly excluding breakthrough pills, breakthrough main herbs, and Realm-Breaking Talismans [*Phá Cảnh Phù*]), how Rule 18 guaranteed par-tier cultivation manuals are distributed across matching great seats, how Spirit Stones (*linh thạch*) stay a pure single-integer currency with optional 100× xianxia UI denominations (closing `#43` OQ 3), how `buy_price_pct` / `sell_price_pct` (`#40`) apply safely with a hard same-place no-arbitrage clamp, how bulk trades preserve Formula G slippage and `MoneyLedger` conservation, and how `bound: true`, `reserved: true`, Natal Treasures, and 3-branch *Phù Bảo* private collector resales are guarded.

> **Quick reference** — Layer: `Feature` · Priority: `MVP` · Key deps: `World Database (#3), Time & Turn (#4), Item Database (#13), Regional Economy & Trade (#43), Trade Goods (#45), Sects & Missions (#26), Character Stats (#7), Modifier System (#40), Cultivation Techniques (#9), Realms & Bottlenecks (#8), Alchemy (#15), Artifact Refining (#16), Formations (#17), Talismans (#18), Spirit Beasts & Spirit Insects (#19), Travel & Map (#25), World Generation (#27)`

## Overview

Every settlement marked `place.market == true` hosts a local market (*phường thị*) that turns regional production and crafting economies into concrete items a cultivator can buy, sell, and haul across the continent. **Spirit Stones (*linh thạch*)** are the game's sole currency — a single conserved integer balance (`linh-thach-money-only.md`, never a priced trade good) whose stone sinks live in Formations, Alchemy, Artifact Refining, Talismans, Spirit Beasts, and Cave Abode, and whose high-realm readability is handled via pure UI denomination formatting (*Hạ / Trung / Thượng / Cực phẩm*).

This GDD splits cleanly into two reconciled layers:
- **Part A — Live Baseline (shipped at `7b8db322`):** place-owned shelves (`market:<place_id>`), seasonal raw-good pool views (`restock_raw`), yearly finished-good restock (`ensure_stock`), breakthrough main-herb exclusion, Formula G on-continent pricing (`bm_raw 1.1 / sr_raw 0.9`, `bm_fin 1.5 / sr_fin 0.6`, place margins, import tariffs, seasonal sell slippage) and `MoneyLedger` commons-pool settlement (`pool:<sect_id>`), off-continent fallback pricing, and `WorldDB` item ownership transfers.
- **Part B — User-Ratified Half-Redesign (target contract):** settlement-tiered finished & specialty shelves (`village` T0–T1 through `great_seat` T0–T4) covering all modern craft/companion drops while banning breakthrough pills and `pha_canh` from generic shelves; wiring live sect standing (`st`) and closing `modifiers.md`'s Pending `buy_price_pct` / `sell_price_pct` with an asymptotic floor and hard `sell <= floor(0.95 × buy)` anti-arbitrage clamp; strict `bound: true` / `reserved: true` / Natal-confirm / non-stacking *Phù Bảo* & 3-branch collector-resale guards; bulk buy/sell with exact iterative slippage; distributed great-seat placement for Cultivation Techniques Rule 18 guaranteed par manuals; and optional 100× Spirit Stone UI display denominations.

## Player Fantasy

Walking into a frontier village stall feels nothing like stepping into a Great Sect's grand bazaar. In a remote mining hamlet you buy cheap bulk iron and sell pelts before local coin runs dry; in a grand sect city you browse Tier-3 artifacts, hunt a rare Grade-1 refining blueprint or starter Spirit Insect brood, leverage hard-won sect standing and charm to shave retail spreads, and haul regional specialties across borders while weighing road danger and import tariffs (Pillar 5, Pillar 4). Every coin in your purse, every tariff line, every slippage step, and every pool liquidity limit is printed in plain ink — no hidden vendor magic, no infinite-gold loop, and no shortcut around the breakthrough resources you must grow or earn yourself (Pillar 2, Pillar 3).

## Detailed Design

### Core Rules

1. **Scope & Layer Boundary.** This GDD owns player-facing market shelves (`ensure_stock`, `restock_raw`, `stock_guaranteed`), item eligibility/exclusion rules, player buy/sell pricing wrappers (including `buy_price_pct` / `sell_price_pct` and anti-arbitrage guards), bulk trade execution and stack merging (`add_or_merge`), trade refusal/confirmation guards (`bound`, `reserved`, equipped, planted, Natal, *Phù Bảo* collector resale), Spirit Stone (*linh thạch*) currency & display-denomination rules, and the `MarketWindow` UI contract. It does **not** own macro regional supply/demand/cover/price-inertia/inter-market trade links or `MoneyLedger` Formula H conservation (Regional Economy & Trade `#43`); raw good definitions, crafted-class workshop plans, or scarcity factor Formula D (Trade Goods `#45`); item base valuation or herb aging curves (Item Database `#13`); or sect standing progression (Sects & Missions `#26`).

2. **Spirit Stones (*Linh Thạch*) — Pure Currency & UI Denominations (closes `#43` OQ 3).**
   - **Single integer currency (`linh-thach-money-only.md`):** Spirit stones are never a priced trade good, never occupy inventory slots, and never split into separate grade wallets in simulation state. Every character purse (`c.linh_thach`), sect treasury, and commons pool holds one integer/float quantity denominated in base Lower-Grade Spirit Stones (*Hạ phẩm linh thạch*, `1 unit`).
   - **Optional 100× UI display denominations (Part B):** To keep late-game balances legible (Core Formation–Deity Transformation balances reach `10^4–10^7`), the UI layer offers a presentation-only toggle between **Plain Integer** (`124,500 linh thạch`) and **Graded Xianxia Display** (`12 Thượng 45 Trung` using `1 Cực phẩm = 100 Thượng phẩm = 10,000 Trung phẩm = 1,000,000 Hạ phẩm`, Formulas F5). Conversion is strictly cosmetic with zero rounding loss or exchange fees.
   - **Sinks:** Markets transfer money between `player` and `pool:<sect_id>` (zero net money creation or destruction on trade); permanent stone destruction happens strictly in dedicated system sinks (`burn_craft`, `burn_formation`, `burn_abode`, `burn_stone` per `#43` Formula H).

3. **Action Economy & Guards (Time & Turn `#4`, `hud.md`).**
   - Buying (`buy`, `buy_bulk`) and selling (`sell`, `sell_bulk`, `sell_phu_bao_collector`) are **0-season** actions usable only while the player is physically located at a settlement with `place.market == true`.
   - **Look-only lock (`hud.md:36–43`):** While any blocking modal event or mercy decision is pending, all buy/sell commits are blocked (`{ok: false, reason: "event_waiting"}`); read-only browsing of current market shelves and price breakdowns remains allowed.

4. **Two-Track Market Stocking: Seasonal Raw Pool View + Settlement-Tiered Yearly Finished & Specialty Shelves.**
   - **Track 1 — Seasonal Raw-Good Pool View (`restock_raw`, Part A baseline, preserved unchanged):**
     - On the continent, once per regional market season (`place.shelf_season != m.season`), all non-reserved `"herb"` and `"material"` items owned by `"market:<place_id>"` are cleared and rebuilt as a deterministic **view** (never a withdrawal) of `m.classes[cid].pool` scaled by settlement weight `share = w_place[kind] / Σ w_place` (`city`/`great_seat` `8`, `town`/`sect_hall`/`market`/`minor_seat` `4`, `village` `1`).
     - Each shelved good (`pool[g] >= unit_value`) spawns `units = floor(share × pool[g] / unit_value)`: herbs as individual mature-age (`mature_years`) items capped at `shelf.herb_max = 6`; materials as one stack capped at `shelf.material_max = 20`. Un-shelved goods (`pool[g] < unit_value`) do not appear.
     - Breakthrough main herbs (`breakthrough_main_herbs(gd)` per `canh-gioi.md` Formulas D) remain strictly excluded from random stock.
   - **Track 2 — Yearly Finished & Specialty Shelves (`ensure_stock`, Part B half-redesign):**
     - Regenerates every `restock_every_years = 1` year (`year - place.stock_year >= 1`), clearing only non-reserved non-raw stock (on-continent) or all non-reserved stock (off-continent).
     - **Settlement-tiered stock table (replaces legacy player-`realm_index` scaling everywhere):** Each settlement kind sets `max_tier` and item counts/roll chances (Formulas F3) so visiting cities and great seats is mechanically meaningful:
       - `village`: `max_tier = 1` (`T0..T1`), `1` artifact, `2` pills, `1` talisman, `0` manuals/blueprints/diagrams/eggs/broods.
       - `town` / `sect_hall` / `minor_seat`: `max_tier = 2` (`T0..T2`), `2` artifacts, `3` pills, `2` talismans, `1` `cong_phap`, `1` Grade-1 `artifact_blueprint` (`35%`), `1` T0–T1 `diagram_manual` (`25%`), `0` eggs/broods.
       - `market` / `city`: `max_tier = 3` (`T0..T3`), `3` artifacts, `4` pills, `3` talismans, `1` `cong_phap`, `1` Grade-1 `artifact_blueprint` (`60%`), `1` T0–T1 `diagram_manual` (`45%`), specialty `beast_egg` (`20%`, max rarity `3`) and `insect_brood` (`20%`, Tier `0` starter brood).
       - `great_seat`: `max_tier = 4` (`T0..T4`), `4` artifacts, `4` pills, `3` talismans, `2` `cong_phap`, `2` Grade-1 `artifact_blueprint` (`75%` each), `1` T0–T1 `diagram_manual` (`60%`), specialty `beast_egg` (`30%`, max rarity `4`) and `insect_brood` (`30%`, Tier `0–1` brood).
     - **Strict Generic-Shelf Exclusions (hard invariants):**
       1. **Breakthrough pills (`effect.type == "breakthrough"`)** are **strictly excluded** from generic market shelves (superseding legacy `market.gd:89`'s `stock_breakthrough_pill_chance = 0.30`; preserves `alchemy.md` Rule 12's `M_market ≈ 0` scarcity pricing and `canh-gioi.md` breakthrough calibration).
       2. **Breakthrough main herbs (`breakthrough_main_herbs`)** are **strictly excluded** from generic shelves (`canh-gioi.md` Formulas D).
       3. **Realm-Breaking Talisman (`pha_canh`)** and **Talisman Treasures (*Phù Bảo*, `is_phu_bao: true`)** are **strictly excluded** from generic shelves (`talismans.md` Rules 5c–5d; bespoke *Phù Bảo* only enter via events/elders/ruins or future authored auctions).
       4. **Grade 2–3 `artifact_blueprint`s** and **unique/signature items** are **strictly excluded** from generic shelves (`artifact-refining.md` Rule 6, `item-database.md` Rule 20c; Grade-1 repeatable blueprints only).
       5. **Living Spirit Beasts & Spirit Insect Colonies** are **strictly non-marketable** on generic shelves (`spirit-beasts.md` Rule 8; only starter `beast_egg` and `insect_brood` items appear on specialty city/great-seat shelves).

5. **Cultivation Techniques Rule 18 Guaranteed Par Manuals (`stock_guaranteed`, `cong-phap.md` Rule 18).**
   - **Duty:** Ensure one `reserved: true` copy of every par-tier single-element main cultivation method exists in the world for realms Core Formation (`2`), Nascent Soul (`3`), and Deity Transformation (`4`) × 5 base elements (`kim`, `moc`, `thuy`, `hoa`, `tho`) = **15 guaranteed manuals**.
   - **Part B Distribution (replacing `province[0].id` dump):** At world generation, each of the 15 manuals is assigned deterministically to a **great seat** whose holding sect's primary element matches `e` (falling back lexicographically to the largest `great_seat` / `city` market if no sect matches), stored in `WorldDB`'s `"items"` table with `reserved: true` and `owner_id = "market:<seat_id>"`.
   - **Persistence & Fallback:** `reserved: true` copies survive every yearly `ensure_stock` clear. Once purchased by a cultivator, `WorldDB` tracks its live `owner_id` / location (and if the manual is ever destroyed or leaves the world, `stock_guaranteed` restocks a single replacement copy at its home seat on the next yearly check).

6. **Pricing, Sect Standing, & Modifier Keys (`buy_price_pct`, `sell_price_pct`, `#40` Closure).**
   - **On-Continent Raw Goods (Regional Economy `#43` Formula G — untouched):** Bulk spread (`bm_raw = 1.1`, `sr_raw = 0.9`), local price `p_loc × sf`, place margins `mg_buy`/`mg_sell`, import tariff `tar_in`, seasonal sell slippage `slip`. **Immune** to `mi_luc` charm, sect standing `st`, `buy_price_pct`, and `sell_price_pct` (preserving `#43` `AC-RE-21`, `AC-RE-22`, and `AC-RE-49` trade profit bands).
   - **On-Continent Finished & Specialty Goods (Part B closure):** Uses Formula G retail spread (`bm_fin = 1.5`, `sr_fin = 0.6`), `mi_luc` charm (`±0.004/pt`, clamped `±0.20`), **live sect standing `st`** read from the market's holding sect (`sects.md` F11, fixing legacy `st = 0` in `market.gd:254, 270`), **plus** Modifier System (`#40`) keys:
     - `buy_price_pct` (`I`, lower = better, `0.3 W`): discounts asymptotically toward a `0.70×` floor (`m_buy`, Formulas F1); positive values raise buy price linearly.
     - `sell_price_pct` (`I`, higher = better, `0.3 W`): raises sell price asymptotically toward a `1.35×` ceiling (`m_sell`, Formulas F1); negative values lower sell price down to a `0.50×` floor.
   - **Hard Same-Place Anti-Arbitrage Clamp (`modifiers.md:454`):** For every item at any market, `sell_price_final = min(sell_price_raw, max(1, floor(0.95 × buy_price_same_place)))`, guaranteeing `sell_price <= buy_price` (and strictly `< buy_price` whenever `buy_price >= 2`) across all combinations of `mi_luc`, `st`, `buy_price_pct`, and `sell_price_pct`.
   - **Off-Continent / Marketless Fallback (bugfix):** Uses `buy_markup = 1.5`, `sell_ratio = 0.6`, **clamped** `mi_luc` charm `±0.20` (fixing legacy unclamped `_charm` in `market.gd:201`), `buy_price_pct` / `sell_price_pct`, and the same `sell <= floor(0.95 × buy)` clamp.

7. **Trade Refusal Guards, Natal Confirm, & 3-Branch *Phù Bảo* Collector Resale.**
   - **Hard Refusals on `sell` / `sell_bulk` (0 seasons, nothing mutated):**
     1. Place has no market (`not place.market`);
     2. Item not owned by player;
     3. Item is currently equipped (`c.equipped.has(item_id)`);
     4. Herb is currently planted (`kind == "herb" and plot >= 0`);
     5. **Part B — `bound == true`** (`item-database.md` Rule 13, `artifact-refining.md` Rules 5–7): refused with `"Bound — cannot be sold; use Discard in Inventory to remove"`;
     6. **Part B — `reserved == true`** (`talismans.md`, `cong-phap.md` Rule 18): refused with `"Reserved item cannot be sold"`;
     7. **Part B — Living beasts / insect colonies:** have no sell path in `Market`.
   - **Natal Treasure `Confirm in place` (`artifact-refining.md` UX/Rule 8):** Selling an **unbound** Natal Treasure (`is_natal == true && not bound`) triggers the shared `Confirm in place` warning (`"Selling your Natal Treasure permanently resets its bond years and bonuses"`); confirming clears Natal attunement and completes the sale.
   - **3-Branch *Phù Bảo* Private Collector Resale (`talismans.md` F5 — exact contract):** Selling an unbound `is_phu_bao == true` Talisman Treasure bypasses standard retail spread/charm/standing/tariff and uses `sr_fin = 0.60`, `mg_sell = 1.0`, `charm = 0`, `st = 0`, `tar_in = 0`, **never mutating `(talisman, 4)` `sell_pl`, `S`, or `q_sold`**:
     - *Branch 1 (Off-continent, `db.count(WorldEconomy.TABLE) == 0`):* pays `max(1, floor(value_of × 0.60))` directly to `c.linh_thach`.
     - *Branch 2 (On-continent marketless, `sect_id == ""`):* refuses (`0` LT, item kept).
     - *Branch 3 (On-continent market):* refuses if `floor(pool_balance) < 1` (item kept); else reads crafted-class `Dp` from `m.crafted["talisman4"]` (fallback `slip_eff = 1.0` when absent) and pays `min(floor(pool_balance), max(1, floor(value_of × 0.60 × slip_eff)))` from `pool:<m.sect_id>` (displaying the `AC-TG-26` capped-offer preview whenever pool-capped).

8. **Commons Pool Liquidity & Bulk Trades (`buy_bulk`, `sell_bulk`).**
   - **Strict Pool Liquidity Refusal (ordinary sales):** On the continent, if `MoneyLedger.balance("pool:<sect_id>") < total_payout`, ordinary sales are **refused atomically** (`"The traders here cannot pay <X> linh thạch this season — visit a larger market"`), preserving `#43` Formula H no-minting and motivating travel to wealthier markets. *(Only Branch 3 *Phù Bảo* private collector resale uses a capped-offer payout.)*
   - **Bulk Buy (`buy_bulk(item_id, qty)`):** Validates `1 <= qty <= item.qty` and `c.linh_thach >= qty × buy_price`, settles in one `MoneyLedger.transfer("player", pool, total, "shop_buy")` call, increments `turnover_player`, records `WorldEconomy.record_player_trade` with `qty × unit_value`, tags `origin_market = ctx.market`, and merges safely.
   - **Bulk Sell (`sell_bulk(item_id, qty)`):** Validates `1 <= qty <= item.qty`, computes **exact iterative Formula G slippage** across `j = 0..qty-1` (Formulas F2 — preventing bulk slippage bypass!), validates `balance(pool) >= total_payout`, settles atomically via `MoneyLedger.transfer(pool, "player", total_payout, "shop_sell")`, updates `sold_at` by `qty × unit_value`, and deducts `qty` units.

9. **Safe Stack Merging (`add_or_merge`, Part B bugfix):**
   - Merges stackable items (`pill`, `material`, normal `talisman`, `artifact_blueprint`) ONLY when **all** of the following match: `kind`, `template`, `quality`, `tier`, `bound`, `reserved`, and `origin_market`.
   - **Strict non-stacking exclusion:** `is_phu_bao == true` instances, rolled/named `artifact`s, `herb`s (individual ages), `cong_phap`, `diagram_manual`, `beast_egg`, and `insect_brood` **never** merge in `add_or_merge`.

### States and Transitions

| Market Shelf / Trade State | Entry Condition | Active Behavior | Valid Transitions |
|---|---|---|---|
| **Unstocked** | Market place created before first visit/tick | Empty shelf (`stock == []`) | → **Stocked** via `ensure_stock` / `restock_raw` / `stock_guaranteed` |
| **Stocked (Current Season & Year)** | `shelf_season == m.season` AND `year - stock_year < 1` | Raw pool view + finished/specialty items + `reserved` Rule 18 manuals available for 0-season trades | → **Raw Stale** on season tick (`m.season` increments); → **Finished Stale** on yearly rollover; → **Locked (Read-Only)** during modal event/mercy |
| **Raw Stale** | New regional market season (`shelf_season != m.season`) | Next `ensure_stock` / `restock_raw` rebuilds non-reserved `herb`/`material` view without touching finished/reserved stock | → **Stocked** |
| **Finished Stale** | `year - stock_year >= restock_every_years` | Next `ensure_stock` replaces non-reserved finished/specialty stock using settlement tier table while preserving `reserved: true` manuals | → **Stocked** |
| **Locked (Read-Only)** | Blocking modal event or mercy decision pending (`hud.md:36–43`) | Shelf browsing and price `Breakdown` tooltips remain visible; all buy/sell commits refused (`event_waiting`) | → **Stocked** when modal resolves |

### Interactions with Other Systems

| System | Direction | Data & Contract | Interface Owner |
|---|---|---|---|
| **Regional Economy & Trade (`#43`)** | Upstream | Supplies Formula G (`buy_price`, `sell_price`, `slip`, `tariff`), `p_loc`, `pool:<sect_id>`, `MoneyLedger` transfers, and `P_eff`/`turnover_player`/`sold_at` booking; `#20` closes `#43` OQ 3 (Spirit Stone denominations). | Regional Economy (`#43`) |
| **Trade Goods (`#45`)** | Upstream | Supplies raw good `unit_value`, scarcity factor `sf`, crafted classes (`CraftEconomy.class_of_item`), and shelf pool visibility (`pool[g] >= unit_value`). | Trade Goods (`#45`) |
| **Sects & Missions (`#26`)** | Upstream | Supplies holding `sect_id`, `openness` dial (import tariff), and **live player standing `st`** (Part B fix). | Sects (`#26`) |
| **Modifier System (`#40`) & Character Stats (`#7`)** | Upstream | Supplies `eff(mi_luc)`, `buy_price_pct`, and `sell_price_pct` (closed here from Pending). | Modifiers (`#40`) / Character Stats (`#7`) |
| **Item Database (`#13`)** | Upstream | Supplies `ItemFactory`, `value_of`, `bound: true` non-tradeability, and rarity/tier tables. | Item DB (`#13`) |
| **Cultivation Techniques (`#9`)** | Bidirectional | Owns Rule 18 par-manual specification; `#20` distributes and protects all 15 `reserved: true` copies across great seats. | Công Pháp (`#9`) / Market (`#20`) |
| **Realms (`#8`) & Alchemy (`#15`)** | Upstream | Bars breakthrough main herbs and breakthrough pills from generic shelves (`M_market ≈ 0`). | Realms (`#8`) / Alchemy (`#15`) |
| **Artifact Refining (`#16`), Formations (`#17`), Talismans (`#18`), Spirit Beasts (`#19`)** | Bidirectional | `#20` closes all provisional shelf & resale contracts: Grade-1 `artifact_blueprint`, starter `diagram_manual`, tiered talismans (no `pha_canh`), 3-branch *Phù Bảo* collector resale, Natal `Confirm in place`, specialty `beast_egg` / `insect_brood`, and non-marketable living beasts/colonies. | Each craft/companion GDD + Market (`#20`) |
| **World DB (`#3`) & Time & Turn (`#4`)** | Upstream | Stores `"market:<place_id>"` items and `reserved: true` manuals; enforces 0-season Look-only modal guards. | World DB (`#3`) / Time & Turn (`#4`) |

## Formulas

### F1. Retail Price Modifiers (`buy_price_pct`, `sell_price_pct`) & Anti-Arbitrage Guard

The `market_retail_modifiers` formula is defined as (applied to finished and specialty goods only; raw bulk goods use `m_buy = 1.0`, `m_sell = 1.0`):

`m_buy = 1.0 - 0.30 × (-b_pct / 100) / ((-b_pct / 100) + 0.30)` if `b_pct < 0`, else `1.0 + b_pct / 100`

`m_sell = 1.0 + 0.35 × (s_pct / 100) / ((s_pct / 100) + 0.35)` if `s_pct > 0`, else `max(0.50, 1.0 + s_pct / 100)`

`P_buy = max(1, ceil(P_buy,FormulaG × m_buy - 1e-6))`

`P_sell,raw = max(1, floor(P_sell,FormulaG × m_sell + 1e-6))`

`P_sell,final = min(P_sell,raw, max(1, floor(0.95 × P_buy,same_place)))`

*(Off-continent fallback replaces `P_buy,FormulaG` / `P_sell,FormulaG` with `V × 1.5 × (1 - ch)` and `V × 0.6 × (1 + ch)` where `ch = clamp((eff(mi_luc) - 50) × 0.004, -0.20, 0.20)`.)*

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `b_pct` | float | any | calculated (`StatSheet.total("buy_price_pct")`) | Retail buy-price modifier (`< 0` discount, `> 0` surcharge) |
| `s_pct` | float | any | calculated (`StatSheet.total("sell_price_pct")`) | Retail sell-price modifier (`> 0` bonus, `< 0` penalty) |
| `buy_discount_asym`, `buy_discount_half` | float | `0.30`, `0.30` | data file (`economy.json` `shop`) | Asymptotic buy-discount ceiling (`m_buy > 0.70`) and half-point |
| `sell_bonus_asym`, `sell_bonus_half` | float | `0.35`, `0.35` | data file (`economy.json` `shop`) | Asymptotic sell-bonus ceiling (`m_sell < 1.35`) and half-point |
| `P_buy,FormulaG`, `P_sell,FormulaG` | float | `> 0` | calculated (`EconomyRules` Formula G with live sect standing `st`) | Base regional shop buy/sell prices before `#40` retail modifiers |
| `P_buy,same_place` | int | `≥ 1` | calculated (`P_buy` for same item at `qty = 1`, `tar_in = 0`, `slip = 1`) | Reference same-place buy price enforcing `modifiers.md:454` no-arbitrage guard |

**Output Range:** `m_buy ∈ (0.70, inf)`, `m_sell ∈ [0.50, 1.35)`, `P_buy >= 1`, `1 <= P_sell,final <= P_buy` (and strictly `P_sell,final < P_buy` whenever `P_buy >= 2`). Zero division by zero (`(-b_pct/100) + 0.30 > 0.30` whenever `b_pct < 0`).
**Example:** Finished artifact `V = 1,000`, `p_loc = 1.0`, city (`mg = 1.0`), `mi_luc = 100` (`ch = +0.20`), sect standing `st = 50` (`stp = 0.90`, `sts = 1.05`), `b_pct = -30`, `s_pct = +35`: `m_buy = 1 - 0.30 × 0.30 / 0.60 = 0.85`; `P_buy = ceil(1000 × 1.5 × 0.80 × 0.90 × 0.85) = 918`. `m_sell = 1 + 0.35 × 0.35 / 0.70 = 1.175`; `P_sell,raw = floor(1000 × 0.60 × 1.20 × 1.05 × 1.175) = 888`. Anti-arbitrage ceiling: `floor(0.95 × 918) = 872`, so `P_sell,final = min(888, 872) = 872 < 918` (zero same-place loop!).

---

### F2. Bulk Buy & Exact Iterative Bulk Sell Slippage

The `bulk_trade_total` formula is defined as:

`total_buy(k) = k × P_buy`

`total_sell(k) = Σ_{j=0}^{k-1} sell_price_at(q_sold_start + j × V_unit, V_unit)`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `k` | int | `1..stack.qty` | player input | Number of units bought or sold in one atomic transaction |
| `q_sold_start` | float | `≥ 0` | calculated (`m.player.sold_at[place][k]`) | Base value of class `k` already sold by player at this place this season |
| `V_unit` | float | `> 0` | calculated (`ItemFactory.value_of` for 1 unit) | Base value of a single unit |

**Output Range:** `total_buy(k) >= k`; `total_sell(k) >= k` and strictly matches selling `1` unit `k` times sequentially (`0` slippage arbitrage).
**Example:** Selling `k = 3` untagged raw herbs (`V_unit = 120`, city `Dp = 2,000`, `q_sold_start = 0`, `eps = 1.0`) sums unit prices at `q_sold = 0, 120, 240`, identical to 3 single sales.

---

### F3. Settlement-Tiered Finished & Specialty Shelf Table (Part B)

The `settlement_shelf_profile` lookup is defined as:

| Settlement `kind` | `max_tier` | Artifacts | Pills (non-breakthrough) | Talismans (non-`pha_canh`) | `cong_phap` | Grade-1 `artifact_blueprint` | T0–T1 `diagram_manual` | Specialty `beast_egg` / `insect_brood` |
|---|---|---|---|---|---|---|---|---|
| `village` | `1` (`T0–T1`) | `1` | `2` | `1` | `0` | `0` | `0` | `0` / `0` |
| `town` / `sect_hall` / `minor_seat` | `2` (`T0–T2`) | `2` | `3` | `2` | `1` | `1` (`35%`) | `1` (`25%`) | `0` / `0` |
| `market` / `city` | `3` (`T0–T3`) | `3` | `4` | `3` | `1` | `1` (`60%`) | `1` (`45%`) | `1` (`20%`, `r ≤ 3`) / `1` (`20%`, `T0`) |
| `great_seat` | `4` (`T0–T4`) | `4` | `4` | `3` | `2` | `2` (`75%` ea.) | `1` (`60%`) | `1` (`30%`, `r ≤ 4`) / `1` (`30%`, `T0–T1`) |

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `max_tier` | int | `1–4` | data file (`session_actions.json` `market.by_place_kind`) | Maximum tier rolled for finished goods at this settlement kind (`tier` weighted `0..max_tier`, favoring lower tiers `[40, 30, 18, 9, 3]` truncated to `max_tier`) |
| `restock_every_years` | int | `1` (safe `1–2`) | data file (`session_actions.json` `market`) | Years between finished/specialty shelf refreshes |

**Output Range:** Deterministic per-visit seeded shelf count bounded by settlement kind (`4` items in a village up to `18` finished/specialty items in a great seat, plus seasonal raw pool view and any `reserved: true` Rule 18 manual).
**Example:** A `city` rolls `3` artifacts (`T0–T3`), `4` non-breakthrough pills, `3` non-`pha_canh` talismans, `1` `cong_phap`, `60%` chance of `1` Grade-1 `artifact_blueprint`, `45%` chance of `1` T0–T1 `diagram_manual`, `20%` chance of `1` `beast_egg` (`rarity ≤ 3`), and `20%` chance of `1` Tier-0 `insect_brood`.

---

### F4. 3-Branch *Phù Bảo* Private Collector Resale (Exact Sync with `talismans.md` F5)

The `phu_bao_collector_payout` formula is defined as:

`V_pb = round_half_up(full_value × charges / max(1, max_charges))`

`offer_raw = max(1, floor(V_pb × 0.60 × slip_eff))` *(where `slip_eff = EconomyRules.slip(cfg, "talisman", 0, V_pb, Dp_talisman4)` on-continent, fallback `1.0` if `m.crafted["talisman4"]` absent or off-continent)*

`payout = offer_raw` (Branch 1 off-continent) · `0` refused (Branch 2 on-continent marketless, or Branch 3 `floor(pool_balance) < 1`) · `min(floor(pool_balance), offer_raw)` (Branch 3 on-continent market, drawn from `pool:<m.sect_id>`, zero mutation to `(talisman, 4)` `sell_pl`/`S`/`q_sold`).

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `V_pb` | int | `≥ 1` | calculated (`ItemFactory.value_of`, `talismans.md` F5) | Charge-prorated assessed value of the *Phù Bảo* |
| `Dp_talisman4` | float | `≥ 1.0` | calculated (`m.crafted["talisman4"]`) | Place share of Tier-4 talisman demand (`slip_eff = 1.0` if absent) |
| `pool_balance` | float | `≥ 0` | calculated (`MoneyLedger.balance("pool:<sect_id>")`) | Local commons pool spirit-stone liquidity |

**Output Range:** `0` (refused, item kept) or `[1, min(pool_balance, floor(0.60 × V_pb))]`.
**Example:** A `2/3`-charge *Phù Bảo* with `V_pb = 4,200` at an on-continent city (`slip_eff = 1.0`, `pool_balance = 2,000`): `offer_raw = 2,520`, capped to `payout = 2,000` with explicit shortfall preview (`AC-TG-26`).

---

### F5. Spirit Stone Display Denomination Formatting (Presentation Only)

The `decompose_lt` display function is defined as (for integer `n >= 0`, pure UI view, never alters stored `n`):

`cuc = floor(n / 1,000,000)` · `thuong = floor((n % 1,000,000) / 10,000)` · `trung = floor((n % 10,000) / 100)` · `ha = n % 100`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `n` | int | `≥ 0` | calculated (`c.linh_thach`, price, or pool balance) | Exact integer balance in base Hạ phẩm spirit stones |

**Output Range:** Exact lossless decomposition (`1,000,000 × cuc + 10,000 × thuong + 100 × trung + ha == n`).
**Example:** `n = 124,500` formats as `"12 Thượng 45 Trung"` (graded mode) or `"124,500 linh thạch"` (plain mode); hover tooltip always prints the exact integer.

## Edge Cases

- **If a player attempts to buy/sell at a non-market place (`place.market == false`):** refused in `0` seasons (`"There is no market here"`), nothing mutated.
- **If a player attempts to buy/sell while a blocking modal event or mercy decision is pending:** refused in `0` seasons (`{ok: false, reason: "event_waiting"}`); read-only browsing stays open.
- **If a player attempts to sell an equipped item, planted herb, `bound: true` item, or `reserved: true` item:** refused atomically with explicit reason string; item remains in inventory.
- **If a player sells an unbound Natal Treasure (`is_natal == true && not bound`):** requires shared `Confirm in place` warning (`artifact-refining.md`); confirming resets Natal attunement and completes the sale; cancelling leaves item untouched.
- **If `buy_price_pct` and `sell_price_pct` stack to extreme values (e.g., `-500%` buy and `+500%` sell) alongside max `mi_luc` and `st = 100`:** `m_buy > 0.70`, `m_sell < 1.35`, and the hard same-place guard `P_sell,final <= max(1, floor(0.95 × P_buy,same_place))` guarantees zero same-place arbitrage profit.
- **If a player bulk-sells `k > 1` raw goods in one transaction:** exact iterative slippage (Formulas F2) charges the exact same cumulative payout as `k` individual sales; if `balance(pool) < total_payout`, the entire bulk sale refuses atomically (no partial hidden split unless player lowers `k`).
- **If an on-continent market's commons pool lacks enough spirit stones for an ordinary sale (`balance(pool) < price`):** refused cleanly (`"The traders here cannot pay <X> linh thạch this season — visit a larger market"`); only Branch 3 *Phù Bảo* private collector resale offers a capped payout (`min(floor(pool_balance), offer_raw)`) when `floor(pool_balance) >= 1`.
- **If `add_or_merge` receives a `is_phu_bao: true` talisman, a `bound: true` item, or an item from a different `origin_market`:** `is_phu_bao: true` NEVER merges; stackables with differing `bound`, `reserved`, `tier`, `quality`, or `origin_market` stay in separate stacks so import tariffs (`tar_in`) and bind rules are never corrupted.
- **If `restock_raw` sees an unshelved raw good (`pool[g] < unit_value`):** that good is omitted from the shelf cleanly (never displays `0`-qty stacks).
- **If a Rule 18 `reserved: true` par manual is bought from a great seat:** `ensure_stock` does not duplicate it while it exists in the world; only if the manual record is removed/destroyed from `WorldDB` does `stock_guaranteed` spawn one replacement copy on the next yearly check.
- **If `buy` or `sell` runs off-continent (`db.count(WorldEconomy.TABLE) == 0`):** uses clamped `mi_luc` charm (`±0.20`), `buy_price_pct`/`sell_price_pct`, and the `0.95×` anti-arbitrage guard, adjusting `c.linh_thach` directly without calling `MoneyLedger` pools.

## Dependencies

| System | Direction | Coupling | Interface / Data Exchanged | Status / Alignment |
|---|---|---|---|---|
| **Regional Economy & Trade (`#43`)** | Upstream | Hard | Formula G (`buy_price`, `sell_price`, `slip`, `tariff`), `p_loc`, `pool:<sect_id>`, `MoneyLedger`, `P_eff`, `turnover_player`, `sold_at`; closes `#43` OQ 3 | Approved (`regional-economy-trade.md`) |
| **Trade Goods (`#45`)** | Upstream | Hard | `unit_value`, scarcity factor `sf`, crafted classes (`CraftEconomy`), raw pool shelf views | Approved (`trade-goods.md`) |
| **World Database (`#3`) & Item Database (`#13`)** | Upstream | Hard | `"market:<place_id>"` shelf records, `ItemFactory`, `value_of`, `bound: true`, `reserved: true` | Approved (`#3`) / In Review (`#13`) |
| **Time & Turn (`#4`)** | Upstream | Hard | 0-season trades, Look-only modal event guard | Approved (`time-and-turn.md`) |
| **Sects & Missions (`#26`)** | Upstream | Hard | Holding `sect_id`, `openness` tariff dial, live player standing `st` | Approved (`sects.md`) |
| **Modifier System (`#40`) & Character Stats (`#7`)** | Bidirectional | Hard | `eff(mi_luc)`; closes Pending `buy_price_pct` & `sell_price_pct` (`modifiers.md:453–454`) | Approved (`#40`) / In Review (`#7`) |
| **Cultivation Techniques (`#9`)** | Bidirectional | Hard | Distributes & protects all 15 Rule 18 `reserved: true` par-tier manuals across matching great seats | In Review (`cong-phap.md` — closes Rule 18 Market duty) |
| **Realms (`#8`) & Alchemy (`#15`)** | Upstream | Hard | Excludes breakthrough main herbs & breakthrough pills from generic market shelves (`M_market ≈ 0`) | In Review (`#8`) / Designed (`#15`) |
| **Artifact Refining (`#16`)** | Bidirectional | Soft | Grade-1 `artifact_blueprint` stock, `bound: true` refusal, shared Natal `Confirm in place` guard | Approved (`artifact-refining.md` — closes provisional `#20` link) |
| **Formations (`#17`)** | Bidirectional | Soft | Starter T0–T1 `diagram_manual` shelf stock | Approved (`formations.md`) |
| **Talismans (`#18`)** | Bidirectional | Soft | Tiered talisman stock (excluding `pha_canh`), non-stacking *Phù Bảo*, 3-branch collector resale | Approved (`talismans.md` — closes provisional `#20` link) |
| **Spirit Beasts & Spirit Insects (`#19`)** | Bidirectional | Soft | Specialty city/great-seat `beast_egg` & `insect_brood` stock; non-marketable living beasts/colonies | Designed (`spirit-beasts.md` — closes provisional `#20` link) |
| **Travel & Map (`#25`) & World Gen (`#27`)** | Upstream | Soft | `place.market`, `place.kind`, regional market assignments, initial `stock_guaranteed` placement | Designed (`travel-map.md`, `world-generation.md`) |

## Tuning Knobs

| Knob | File | Default | Safe Range | Too High Breaks | Too Low Breaks | Interacts With |
|---|---|---|---|---|---|---|
| `buy_discount_asym`, `buy_discount_half` | `economy.json` (`shop`) | `0.30`, `0.30` | `0.20–0.35`, `0.20–0.45` | Approaches wholesale price, enabling retail buy-resell pressure | `buy_price_pct` feels worthless on tree/items | `bm_fin`, `sell_bonus_asym` |
| `sell_bonus_asym`, `sell_bonus_half` | `economy.json` (`shop`) | `0.35`, `0.35` | `0.20–0.40`, `0.20–0.45` | Always hits `0.95×` anti-arbitrage clamp | `sell_price_pct` feels inert | `sr_fin`, `0.95` guard |
| `shelf.herb_max`, `shelf.material_max` | `economy.json` (`shelf`) | `6`, `20` | `4–12`, `10–50` | Clutters market window with huge item lists | Makes bulk crafting purchases tedious | `w_place`, `buy_bulk` |
| `restock_every_years` | `session_actions.json` (`market`) | `1` | `1–2` | Finished shelves feel frozen across a decade | Encourages spam-waiting at one city for rare blueprints/eggs | `by_place_kind` roll chances |
| `by_place_kind` blueprint/diagram/egg/brood roll chances | `session_actions.json` (`market`) | `0.20–0.75` (F3 table) | `0.10–0.85` | Floods every market with rare blueprints/eggs, weakening exploration | Players never encounter specialty stock in a 60–120 min life | `restock_every_years`, Event Engine drops |

*(Formula G spreads `bm_raw`, `sr_raw`, `bm_fin`, `sr_fin`, `ch_step`, `ch_max`, `mg_buy`, `mg_sell`, and `w_place` remain owned by Regional Economy & Trade `#43` and are referenced without duplication.)*

## Visual/Audio Requirements

*(Category is `Economy`; aligned with `design/art/art-bible.md` Sections 1–4 — **Rosewood Campaign Table**: "The world is painted, the furniture is carved, the numbers are printed.")*
- **Print over paint (Principle 1):** Every unit price, bulk total, import tariff tag, slippage step, commons-pool liquidity gauge, and `Breakdown` tooltip renders as crisp printed type on plain parchment, with optional 100× Spirit Stone denomination toggle (`Plain` / `Graded`).
- **Clear trade status cues:** Unsellable (`Bound`, `Reserved`, `Equipped`, `Planted`), `Origin Market` import badges, and `Pool Low` warnings render with explicit printed text/icons (never color alone).
- **Audio (deferred to `#38`):** Crisp jade-clink on purchase/sale, muffled refusal thud on pool shortfall or locked trade.

## Game Feel

- **Visible price causality (Pillar 2):** Hovering any Buy or Sell price opens a full `Breakdown` tooltip showing base value `V`, local price `p_loc`, scarcity `sf`, place margin, `mi_luc` charm, sect standing `st`, `buy_price_pct`/`sell_price_pct`, `tar_in` tariff, seasonal `slip`, and any `0.95×` anti-arbitrage clamp or pool liquidity cap.
- **Regional contrast (Pillar 5):** Village stalls feel lean and utilitarian; Great Sect markets feel abundant and aspirational, rewarding travel and standing.

## UI Requirements

- **Market Window (`MarketWindow` — UX spec `design/ux/market-window.md`, updating `province-panel.md` / `inventory.md` handoffs):**
  - **Header:** Place name, settlement tier badge (`T0–T4`), regional market link, **Local Traders' Commons Pool** balance readout (`pool:<sect_id>`), and Spirit Stone display toggle (`Plain` / `Hạ·Trung·Thượng·Cực`).
  - **Buy Tab:** Category filters (`Raw Herbs`, `Materials`, `Artifacts`, `Pills`, `Talismans`, `Manuals & Blueprints`, `Specialty`), `Reserved (Rule 18)` badge on guaranteed par manuals, quantity stepper (`−10 / −1 / +1 / +10 / Max`) for `buy_bulk`, and live printed total + `Breakdown`.
  - **Sell Tab:** Player inventory list with visible disabled states & tooltips on `Bound`, `Reserved`, `Equipped`, and `Planted` items; shared `Confirm in place` prompt on unbound Natal Treasures; quantity stepper for `sell_bulk` showing live cumulative slippage total; and explicit **Private Collector Offer** panel for unbound *Phù Bảo* (including capped-offer warning when `pool_balance < offer_raw`).
  - **Accessibility:** Zero color-only cues; full keyboard/gamepad stepping on bulk quantities; Look-only lock banner during blocking modal events.

**📌 UX Flag — Market & Spirit Stone Economy (`#20`)**: This system has UI requirements. In Phase 4 (Pre-Production), run `/ux-design` to create `design/ux/market-window.md` **before** writing UI epics. Stories that reference UI should cite `design/ux/market-window.md`, not the GDD directly.

## Cross-References

| Referenced Document | Section / Rule | What This GDD Reads or Supplies |
|---|---|---|
| `design/gdd/regional-economy-trade.md` | Formula G (`shop_price`), Formula H (`MoneyLedger`), Formula L1, OQ 3 | Base shop pricing, pool conservation, slippage, tariffs; closes OQ 3 via UI denominations |
| `design/gdd/trade-goods.md` | Rules 8, 10, 11; Formula D (`sf`), `AC-TG-26`, `AC-TG-33` | Raw pool shelf view, crafted classes, capped collector-offer preview |
| `design/gdd/modifiers.md` | Stat List (`buy_price_pct`, `sell_price_pct`), Rule 7, OQ 4 | Closes both Pending Market modifier keys with asymptotic bounds and same-place no-arbitrage guard |
| `design/gdd/cong-phap.md` | Rule 18, `AC-CP-43`, `AC-CP-49` | Distributes and protects all 15 `reserved: true` par-tier single-element manuals |
| `design/gdd/canh-gioi.md` & `design/gdd/alchemy.md` | Realms Formulas D; Alchemy Rule 12 | Strict exclusion of breakthrough main herbs and breakthrough pills from generic shelves |
| `design/gdd/artifact-refining.md` | Rules 5–8, `AC-AR-17` | Grade-1 `artifact_blueprint` stock, `bound: true` sell refusal, shared Natal `Confirm in place` |
| `design/gdd/talismans.md` | Rules 5c–5d, F5, `AC-TL-13` | Tiered talisman stock, `pha_canh` exclusion, non-stacking *Phù Bảo*, 3-branch collector resale |
| `design/gdd/spirit-beasts.md` | Rules 6, 8, OQ 1 | Specialty city/great-seat `beast_egg` & `insect_brood` stock; living beasts/colonies non-marketable |
| `design/gdd/sects.md` | Formula F3 (`Turn_m`), Formula F11 (`sect_standing_price`) | `turnover_player` booking and live sect standing `st` on retail prices |

## Acceptance Criteria

*(Split into Part A Live Baseline at `7b8db322` and Part B Half-Redesign Target, matching the repo's reverse-document standard.)*

### Part A — Live Baseline ACs (Passing on `7b8db322` Today)

- **AC-MK-01** [Logic] Baseline `restock_raw`. **GIVEN** an on-continent market place at a new market season (`shelf_season != m.season`), **WHEN** `restock_raw` runs, **THEN** non-reserved `herb` and `material` shelf items rebuild deterministically from `m.classes[cid].pool` scaled by `w_place`, capped at `herb_max = 6` mature herbs and `material_max = 20` material units, omitting any good with `pool[g] < unit_value`, without modifying `pool[g]`.
- **AC-MK-02** [Logic] Baseline `breakthrough_main_herbs`. **GIVEN** `ensure_stock` running off-continent or on-continent, **WHEN** random herbs are generated, **THEN** zero breakthrough main herbs (`breakthrough_main_herbs(gd)`) appear on the shelf.
- **AC-MK-03** [Integration] Baseline `MoneyLedger` & `WorldEconomy` trade booking. **GIVEN** an on-continent buy or sell at a market with sufficient funds, **WHEN** `buy` or `sell` completes, **THEN** funds transfer atomically between `player` and `pool:<sect_id>` (Formula H `|gap| < 1e-6`), `buy` tags `origin_market = ctx.market` and increments `turnover_player`, `sell` increments `m.player.sold_at[place][k]`, and raw sales when `balance(pool) < price` refuse without mutating inventory or purse.
- **AC-MK-04** [Logic] Baseline sell refusal guards. **GIVEN** an equipped artifact or planted herb (`plot >= 0`), **WHEN** `sell` is called, **THEN** the sale is refused with `0` stones paid and the item unchanged.

### Part B — Half-Redesign Target ACs (Implementation Queue)

- **AC-MK-05** [Logic] Rule 4, F3 (Settlement-Tiered Shelves & Strict Exclusions). **GIVEN** `ensure_stock` across `village`, `town`, `city`, and `great_seat`, **WHEN** yearly stock generates, **THEN** finished item tiers obey `max_tier` (`1 / 2 / 3 / 4` respectively), `village` spawns `0` blueprints/diagrams/eggs/broods, `city`/`great_seat` can spawn Grade-1 `artifact_blueprint`, T0–T1 `diagram_manual`, `beast_egg`, and `insect_brood`, AND **zero** breakthrough pills (`effect.type == "breakthrough"`), **zero** `pha_canh`, **zero** *Phù Bảo*, and **zero** Grade 2–3 blueprints ever spawn on generic shelves.
- **AC-MK-06** [Logic] Rule 5 (Rule 18 Great-Seat Par Manuals). **GIVEN** a newly generated world, **WHEN** `stock_guaranteed` runs, **THEN** all `15` `reserved: true` single-element par manuals (`CF/NS/DT × 5 elements`) are placed across matching-element great seats (fallback lexicographical major market), survive yearly `ensure_stock` clears, and do not duplicate while owned by a living character in `WorldDB`.
- **AC-MK-07** [Logic] Rule 6, F1 (`st`, `buy_price_pct`, `sell_price_pct`, & Anti-Arbitrage Grid). **GIVEN** the full grid `mi_luc ∈ [0..200]`, live sect standing `st ∈ [-100..100]`, `buy_price_pct ∈ [-500..100]`, `sell_price_pct ∈ [-100..500]`, `V ∈ [1..10,000]`, both on-continent and off-continent, **WHEN** computing finished-good buy and sell prices at the same place, **THEN** raw bulk prices remain unaffected by charm/standing/`buy_price_pct`/`sell_price_pct`, off-continent charm clamps to `±0.20`, `m_buy > 0.70`, `m_sell < 1.35`, and `P_sell,final <= P_buy` everywhere (strictly `< P_buy` for `P_buy >= 2`).
- **AC-MK-08** [Logic] Rule 7, F4 (`bound`/`reserved` Refusal, Natal Confirm, Non-Stacking *Phù Bảo*, & 3-Branch Collector Resale). **GIVEN** `bound: true` or `reserved: true` items, **WHEN** `sell` runs, **THEN** refused atomically; **GIVEN** two `is_phu_bao: true` instances or two materials with different `origin_market`/`bound`, **WHEN** `add_or_merge` runs, **THEN** they never merge; **AND GIVEN** an unbound `2/3`-charge *Phù Bảo* (`V_pb = 4,200`), **WHEN** sold via private collector across all 3 branches (off-continent / marketless / on-continent pool `2,000`), **THEN** payouts are `2,520` / refused / `2,000` (capped) with zero mutation to `(talisman, 4)` `sell_pl`, `S`, or `q_sold`.
- **AC-MK-09** [Logic] Rule 8, F2 (Bulk Buy & Exact Iterative Bulk Sell Slippage). **GIVEN** a stack of `5` raw herbs (`V_unit = 120`) at a city (`Dp = 2,000`, `q_sold_start = 0`), **WHEN** `sell_bulk(item_id, 5)` executes, **THEN** total payout equals the exact sum of `5` sequential single-unit sells (`0` slippage bypass) and refuses atomically if `balance(pool) < total_payout`.
- **AC-MK-10** [Logic] Rule 2, F5 (Spirit Stone Display Denominations & Look-Only Lock). **GIVEN** `n = 1,234,567` spirit stones, **WHEN** `decompose_lt(n)` formats it, **THEN** `1,000,000 × cuc + 10,000 × thuong + 100 × trung + ha == n` (`1 Cực 23 Thượng 45 Trung 67 Hạ`) with `c.linh_thach` unchanged; **AND GIVEN** a pending modal event, **WHEN** `buy` or `sell` runs, **THEN** refused with `{ok: false, reason: "event_waiting"}`.
- **AC-MK-11** [UI] UI Requirements (`MarketWindow`). **GIVEN** `MarketWindow` open at a `great_seat` at `1280×720` and `1920×1080`, **WHEN** toggling Plain vs. Graded Spirit Stone display, adjusting bulk quantity steppers, inspecting a `Breakdown` tooltip, and viewing disabled `Bound`/`Reserved` items and capped *Phù Bảo* collector previews, **THEN** retained screenshots in `production/qa/evidence/` confirm crisp printed figures, zero clipping, and zero color-only state cues.

## Open Questions

| # | Question | Owner | Target Resolution |
|---|---|---|---|
| 1 | **Periodic Grand Auctions (*Đấu Giá Hội*):** Whether future Alpha/Beta content adds periodic multi-year Great Seat auctions for bespoke *Phù Bảo*, Grade-2/3 blueprints, rare `beast_egg`s, or breakthrough pills (strictly outside generic market shelves, bounded by Event Engine budgets). | `economy-designer` | Post-Phase C expansion (Event Engine `#23`) |
| 2 | **Cross-GDD back-link sync:** Remove `"provisional"` tags on Market (`#20`) in `artifact-refining.md`, `talismans.md`, `spirit-beasts.md`, and `cong-phap.md`, mark `buy_price_pct` / `sell_price_pct` Active in `modifiers.md`, and close `#43` OQ 3 in `regional-economy-trade.md`. | `game-designer` | Holistic `/consistency-check` + `/review-all-gdds` pass |
| 3 | **Part B code implementation defects queued from `market.gd` (`7b8db322`):** Wire live sect standing `st`, clamp off-continent `_charm`, remove legacy `stock_breakthrough_pill_chance = 0.30` from `ensure_stock`, implement `by_place_kind` shelf table, add `bound`/`reserved`/`is_phu_bao` guards + `add_or_merge` key isolation, and add `buy_bulk` / `sell_bulk`. | `gameplay-programmer` | Phase C implementation story |
