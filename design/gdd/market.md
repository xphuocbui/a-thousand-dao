# Market & Spirit Stone Economy (Phường Thị & Linh Thạch)

> **Reverse-documented & Half-Redesigned** — reverse-documented from `src/gameplay/economy/market.gd`, `src/gameplay/economy/economy_rules.gd`, `assets/data/session_actions.json` (`market`), and `assets/data/economy.json` (`shop`/`shelf`) on `2026-11-29`, at commit `7b8db322`, and extended with user-ratified redesign rules (2026-11-29) closing all provisional `#20` contracts across `#9`, `#16`, `#17`, `#18`, `#19`, `#40`, and `#43`.
> **Status**: Designed (Part A live baseline at `7b8db322` + Part B user-ratified half-redesign; ready for independent `/design-review` or holistic `/review-all-gdds` pass)
> **Creative Director Review (CD-GDD-ALIGN)**: APPROVED 2026-11-29 (checked against `game-concept.md` Pillars 1–5, MDA aesthetics, and standalone `## Player Fantasy`)
> **Author**: user + agents (economy-designer, systems-designer, game-designer)
> **Last Updated**: 2026-11-29
> **Last Verified**: 2026-11-29
> **Implements Pillar**: Pillar 2 (Every Number Is Bounded and Visible), Pillar 3 (Power Is Built, Not Given), Pillar 4 (Every Season Counts), Pillar 5 (A World That Remembers)

## Summary

Market & Spirit Stone Economy (*Phường Thị & Linh Thạch*, `#20`) is the player-facing trading and currency contract sitting atop Regional Economy & Trade (`#43`) and Trade Goods (`#45`), split into a **Two-Tier Market** separating countable commodities from bespoke/unique treasures. **Tier 1 (Ordinary *Phường Thị* Stalls)** handles seasonal raw-good pool views (`restock_raw`), countable consumables (settlement-tiered non-breakthrough pills and non-`pha_canh` talismans), mass-produced common `T0–T1` rolled *pháp khí* & armor (`grade <= 2`), Grade-1 `artifact_blueprint`s, starter `diagram_manual`s, starter `T0` eggs/broods, and Rule 18's `15` guaranteed par manuals distributed across matching great seats — strictly banning breakthrough pills, breakthrough main herbs, `pha_canh`, *Phù Bảo*, and living beasts/colonies. **Tier 2 (Non-Fungible & Unique Treasure Channels)** keeps `T2+` *pháp bảo*, *Thượng/Cực phẩm* gear, named/unique treasures, *Phù Bảo*, and rare manuals/eggs off flat-priced grocery shelves, instead computing a reference **Appraisal (`V_appraised`)** traded through (a) instant **Pavilion Broker / Pawn** (pool-capped `0.55×`, or `0.60×` 3-branch for *Phù Bảo*), (b) **Direct NPC Barter (*Dĩ Vật Dịch Vật*)**, and (c) **Periodic Great-Seat / City Auctions (*Đấu Giá Hội*)**, driven by a **2-Stage NPC Build-Upgrade Funnel** (`O(1)` root/tag/set filter → exact `FighterCompiler` / `#44` `ΔRating` verification) so NPCs pay premiums only for genuine build upgrades and circulate off-build loot back into trade. Spirit Stones (*linh thạch*) remain a pure single-integer currency with optional 100× UI display denominations (closing `#43` OQ 3), and `buy_price_pct` / `sell_price_pct` (`#40`) close with a hard `sell <= floor(0.95 × buy)` anti-arbitrage guard.

> **Quick reference** — Layer: `Feature` · Priority: `MVP` · Key deps: `World Database (#3), Time & Turn (#4), Item Database (#13), Regional Economy & Trade (#43), Trade Goods (#45), Sects & Missions (#26), Character Stats (#7), Modifier System (#40), Power Rankings (#44), NPC Interaction & Dialogue (#30), NPC Traits (#42), NPC Relationships (#46), Cultivation Techniques (#9), Realms & Bottlenecks (#8), Alchemy (#15), Artifact Refining (#16), Formations (#17), Talismans (#18), Spirit Beasts & Spirit Insects (#19), Travel & Map (#25), World Generation (#27)`

## Overview

Every settlement marked `place.market == true` hosts a local market (*phường thị*) that turns regional production and crafting economies into concrete trades. **Spirit Stones (*linh thạch*)** are the game's sole currency — a single conserved integer balance (`linh-thach-money-only.md`, never a priced trade good) whose permanent sinks live in crafting, formations, companions, and cave abodes, and whose late-game numbers display cleanly through optional 100× xianxia denominations (*Hạ / Trung / Thượng / Cực phẩm*).

Because countable commodities (herbs, ores, pills, basic talismans) behave completely differently from bespoke gear and unique treasures (*pháp khí*, armor with rolled affixes, named/unique *pháp bảo*, *Phù Bảo*), this GDD pairs the **Part A Live Baseline** (`7b8db322`: `restock_raw` pool views, `MoneyLedger` pools, Formula G pricing) with a **Part B Two-Tier Market Half-Redesign**:
- **Tier 1 — Ordinary *Phường Thị* Stalls:** Countable commodities + mass-produced common `T0–T1` rolled gear (`grade <= 2`), plus starter manuals/blueprints/diagrams/broods and Rule 18 guaranteed par manuals, priced via Formula G + live sect standing + `#40` `buy_price_pct`/`sell_price_pct` (with a hard same-place no-arbitrage clamp) and bulk iterative slippage.
- **Tier 2 — Non-Fungible & Unique Treasure Channels:** `T2+` artifacts/armor, `grade >= 3` (*Thượng/Cực phẩm*), named/unique items, *Phù Bảo*, and rare eggs/broods never sit on ordinary flat-priced shelves. They receive a build-aware **Reference Appraisal (`V_appraised`)** and trade through **Pavilion Broker / Pawn** (instant pool-capped fallback), **NPC Barter (*Dĩ Vật Dịch Vật*)**, and **Periodic Great-Seat / City Auctions (*Đấu Giá Hội*, Phase C2 module)** — backed by a **2-Stage NPC Build-Upgrade Funnel** (`FighterCompiler` + `#44` `ΔRating`) so NPCs recognize true build upgrades versus off-build deviations.

## Player Fantasy

A village stall sells dried spirit grass, iron billets, and mass-forged Qi Refining blades at posted prices — never a Nascent Soul heirloom sitting beside cabbages. When you hold a bespoke Core Formation sword or a unique named treasure, its true worth isn't a grocery sticker: you can pawn it immediately to a Pavilion Broker if you need cash tonight, barter it face-to-face (*Dĩ Vật Dịch Vật*) with a Sword Elder whose actual combat build gains real strength from it, or consign it to the Great Seat's quadrennial Auction House (*Đấu Giá Hội*) and watch rival elders bid from their own purses (Pillar 1, Pillar 3, Pillar 5). Every appraisal term, tariff, slippage step, pool balance, and auction increment is printed in plain ink — zero hidden vendor magic and zero infinite-money loops (Pillar 2, Pillar 4).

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
   - **Track 2 — Yearly Tier-1 Common & Consumable Shelves (`ensure_stock`, Part B Two-Tier Split):**
     - Regenerates every `restock_every_years = 1` year (`year - place.stock_year >= 1`), clearing only non-reserved non-raw stock (on-continent) or all non-reserved stock (off-continent).
     - **Countable consumables scale with settlement tier (`T0–T4`), while rolled gear on ordinary stalls is strictly capped at common mass-produced `T0–T1` (`grade <= 2`, *Phàm / Hạ / Trung*)** (Formulas F3):
       - `village`: consumable `max_tier = 1`, `1` common `T0–T1` artifact (`grade <= 2`), `2` pills, `1` talisman, `0` manuals/blueprints/diagrams/eggs/broods.
       - `town` / `sect_hall` / `minor_seat`: consumable `max_tier = 2`, `2` common `T0–T1` artifacts (`grade <= 2`), `3` pills, `2` talismans, `1` common `T0–T1` `cong_phap`, `1` Grade-1 `artifact_blueprint` (`35%`), `1` T0–T1 `diagram_manual` (`25%`), `0` eggs/broods.
       - `market` / `city`: consumable `max_tier = 3`, `2` common `T0–T1` artifacts (`grade <= 2`), `4` pills, `3` talismans, `1` common `T0–T1` `cong_phap`, `1` Grade-1 `artifact_blueprint` (`60%`), `1` T0–T1 `diagram_manual` (`45%`), starter `T0` `beast_egg` (`20%`, `rarity <= 2`) and `T0` `insect_brood` (`20%`).
       - `great_seat`: consumable `max_tier = 4`, `3` common `T0–T1` artifacts (`grade <= 2`), `4` pills, `3` talismans, `2` common `T0–T1` `cong_phap`, `2` Grade-1 `artifact_blueprint` (`75%` each), `1` T0–T1 `diagram_manual` (`60%`), starter `T0` `beast_egg` (`30%`, `rarity <= 2`) and `T0` `insect_brood` (`30%`).
     - **Strict Tier-1 Generic-Shelf Exclusions (hard invariants):**
       1. **All Tier-2 non-fungible & high-rarity treasures** (`tier >= 2` artifacts/armor, `grade >= 3` *Thượng/Cực phẩm* gear, named/unique/signature items, `T2+` `cong_phap` outside Rule 18, Grade 2–3 `artifact_blueprint`s, `is_phu_bao: true` *Phù Bảo*, `rarity >= 3` `beast_egg`, `T1+` `insect_brood`) **NEVER spawn on ordinary flat-priced shelves** — they move strictly through Tier-2 channels (Rule 10: Pavilion Broker, NPC Barter, Periodic Auctions, plus crafting/sects/events/ruins).
       2. **Breakthrough pills (`effect.type == "breakthrough"`)** are **strictly excluded** from generic market shelves (superseding legacy `market.gd:89`'s `stock_breakthrough_pill_chance = 0.30`; preserves `alchemy.md` Rule 12's `M_market ≈ 0` scarcity pricing and `canh-gioi.md` breakthrough calibration).
       3. **Breakthrough main herbs (`breakthrough_main_herbs`)** and **Realm-Breaking Talisman (`pha_canh`)** are **strictly excluded** from generic shelves (`canh-gioi.md` Formulas D, `talismans.md` Rule 5c).
       4. **Living Spirit Beasts & Spirit Insect Colonies** are **strictly non-marketable** on generic shelves (`spirit-beasts.md` Rule 8).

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

10. **Tier-2 Non-Fungible & Unique Treasure Trading: Appraisal, Broker Pawn, NPC Barter (*Dĩ Vật Dịch Vật*), & Periodic Auctions (*Đấu Giá Hội*).**
    - **Non-Fungible Classification (`is_non_fungible(item)`):** True for any rolled artifact with `tier >= 2` or `grade >= 3` (*Thượng / Cực phẩm*), any named / unique / signature item, `is_phu_bao == true`, `T2+` `cong_phap` / `diagram_manual`, Grade 2–3 `artifact_blueprint`, `rarity >= 3` `beast_egg`, or `T1+` `insect_brood`.
    - **Reference Appraisal (`V_appraised`, Formulas F6):** Computes a transparent build-aware valuation from `ItemFactory.value_of(item)` plus affix/Effect/set-piece weights and uniqueness class (`1.0×` rolled, `1.25×` repeatable named, `1.60×` unique/signature; `V_pb` verbatim for *Phù Bảo*). `V_appraised` is a reference anchor for Pawn, Barter, and Auction reserves — never a guaranteed flat retail sticker.
    - **Channel 2A — Pavilion Broker / Pawn (Instant Fallback, Available at All Markets):** Any unbound, unreserved non-fungible item may be pawned immediately at `pawn_rate = 0.55` (`0.60` for *Phù Bảo* per Rule 7's exact 3-branch contract), pool-capped at `min(floor(pool_balance), offer_raw)` on-continent (`0` mutation to commodity `sell_pl`/`S`/`q_sold`; refuses if `floor(pool_balance) < 1` or on-continent marketless).
    - **Channel 2B — Direct NPC Barter (*Dĩ Vật Dịch Vật* — `#30` Interaction Integration):** Players may offer unbound non-fungible treasures directly to an NPC in exchange for the NPC's unequipped treasures and/or spirit stones (`MoneyLedger.transfer`, `0` money created). The NPC evaluates both sides using their personal valuation `V_npc(item)` from Rule 11's **2-Stage Build-Upgrade Funnel** — paying a premium (`1.0×–1.45× V_appraised`) for genuine build upgrades while valuing off-build items only at resale fodder (`0.55×`), and valuing their own **unequipped off-build surplus** at `0.90–1.00× V_appraised` (their own **equipped** build gear is valued at `1.60×` or refused outright if Natal / sole weapon / unique heirloom).
    - **Channel 2C — Periodic Great-Seat & Trade-City Auctions (*Đấu Giá Hội*, Phase C2 Module):**
      - Scheduled deterministically every **`auction_period_years = 4`** years at each `great_seat` and major `city` (announced `2` seasons ahead via News/Event Engine; `0`-season attendance when physically present in the auction season).
      - **Lot Pool (`4–8` lots per auction):** Combines (a) unequipped off-build rare items consigned by regional NPCs (`ΔRating <= 0`), (b) pavilion/sect rare lots (`T2–T4` non-unique gear, bespoke *Phù Bảo*, Grade 2–3 blueprints, `rarity 3–4` eggs, `T1` broods — never breakthrough main herbs or duplicate unique items), and (c) **Player Consignments** (player consigns unbound non-fungible items up to `1` season before the auction with a chosen `reserve_price`, paying `house_fee = 10%` to `sect:<holder_id>` on sale, or reclaiming unsold lots at `0` fee).
      - **Conserved Ascending-Bid Resolution:** Selects up to `K_bidders = 8` living regional NPCs via Stage-1 filter, evaluates Stage-2 `WTP_i <= disposable_purse_i` (`purse - reserve`), and runs deterministic English ascending bidding (step `max(10, ceil(0.05 × current_bid))`) with named NPC bidders visible to the player. Hammer price settles atomically via `MoneyLedger.transfer` (`winner → seller` minus `10%` `house_fee → sect:<holder_id>`, or `100% → pool:<holder_id>` for house lots; `0` money created).

11. **2-Stage NPC Build-Upgrade Funnel (Shared with `#24` NPC Builds, `#30` Interaction, & `#44` Power Rankings).**
    - Prevents brittle item-score heuristics and prevents NPCs from derailing their builds with off-element high-rarity gear:
      - **Stage 1 — Fast Static Filter (`O(1)`, runs across regional candidate pools):** Checks usability (`item.tier <= npc.realm_index + (1 if at_peak_stage else 0)`), slot comparison (empty slot OR `tier >= weakest_in_slot.tier` OR `grade > weakest_in_slot.grade`), and `fit_raw` (element match against owned spiritual root & main `cong_phap`, combat tag overlap `[sword]`/`[fire]`/`[bleed]`/`[ward]`/`[companion]` against slotted arts/archetype, and active Item Set completion). Drops `~95%` of irrelevant NPCs immediately.
      - **Stage 2 — Exact Build-Upgrade Verification (`< 2 ms`, runs ONLY on the `<= 8` auction finalists or active barter partner):** Temporarily equips the candidate item (swapping out the weakest occupied slot of that kind), compiles `FighterProfile` via `FighterCompiler`, and computes `ΔRating = rating(with_item) - rating(current)` using `#44` Power Rankings' fast analytical score (or 3-fighter same-realm reference panel):
        - **True Build Upgrade (`ΔRating > 0` and `fit_raw >= 0`):** NPC knows it genuinely strengthens their build; `WTP_mult ∈ (1.0, 1.45]` (Formulas F7), and if won/bartered they equip it immediately (displaced piece becomes surplus).
        - **Build Deviation (`ΔRating <= 0`):** NPC recognizes it hurts or fails to improve their build (even if high rarity/stats) and **never** equips it or bids an upgrade premium; `WTP_mult = 0.55` resale fodder (plus `+0.25` only if the NPC holds a `collector`/`refiner` trait or has a living disciple/heir via `#46` Relationships who passes Stage 1). When an NPC acquires off-build loot in world events (`ΔRating <= 0`), it stays unequipped and enters their Barter / Auction consignment surplus.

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

### F3. Settlement-Tiered Tier-1 Common & Consumable Shelf Table (Part B)

The `settlement_shelf_profile` lookup is defined as (ordinary stalls carry countable consumables scaled to `max_tier_consumable` and common mass-produced rolled gear strictly capped at `T0–T1, grade <= 2`; all `T2+`/high-grade/named/unique gear routes to Tier-2 channels in Rule 10):

| Settlement `kind` | `max_tier_consumable` | Common Rolled Gear (`T0–T1, grade <= 2`) | Pills (non-breakthrough) | Talismans (non-`pha_canh`) | Common `cong_phap` (`T0–T1`) | Grade-1 `artifact_blueprint` | T0–T1 `diagram_manual` | Starter `T0` `beast_egg` / `insect_brood` |
|---|---|---|---|---|---|---|---|---|
| `village` | `1` (`T0–T1`) | `1` | `2` | `1` | `0` | `0` | `0` | `0` / `0` |
| `town` / `sect_hall` / `minor_seat` | `2` (`T0–T2`) | `2` | `3` | `2` | `1` | `1` (`35%`) | `1` (`25%`) | `0` / `0` |
| `market` / `city` | `3` (`T0–T3`) | `2` | `4` | `3` | `1` | `1` (`60%`) | `1` (`45%`) | `1` (`20%`, `r ≤ 2`) / `1` (`20%`) |
| `great_seat` | `4` (`T0–T4`) | `3` | `4` | `3` | `2` | `2` (`75%` ea.) | `1` (`60%`) | `1` (`30%`, `r ≤ 2`) / `1` (`30%`) |

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `max_tier_consumable` | int | `1–4` | data file (`session_actions.json` `market.by_place_kind`) | Maximum tier rolled for countable consumables (`pill`, `talisman`) at this settlement kind (`tier` weighted `[40, 30, 18, 9, 3]` truncated to `max_tier_consumable`) |
| `common_gear_max_tier`, `common_gear_max_grade` | int | `1`, `2` | data file (`session_actions.json` `market`) | Strict cap keeping ordinary stalls to mass-produced `T0–T1`, `Phàm/Hạ/Trung` rolled gear |
| `restock_every_years` | int | `1` (safe `1–2`) | data file (`session_actions.json` `market`) | Years between finished/consumable shelf refreshes |

**Output Range:** Deterministic per-visit seeded shelf count bounded by settlement kind (`4` items in a village up to `17` Tier-1 items in a great seat, plus seasonal raw pool view and any `reserved: true` Rule 18 manual).
**Example:** A `city` rolls `2` common `T0–T1` (`grade <= 2`) artifacts, `4` non-breakthrough pills (`T0–T3`), `3` non-`pha_canh` talismans (`T0–T3`), `1` common `cong_phap`, `60%` chance of `1` Grade-1 `artifact_blueprint`, `45%` chance of `1` T0–T1 `diagram_manual`, `20%` chance of `1` starter `beast_egg` (`rarity ≤ 2`), and `20%` chance of `1` Tier-0 `insect_brood`. Any `T2+` artifact or named treasure appears only via Tier-2 channels (Rule 10).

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

---

### F6. Non-Fungible Reference Appraisal (`V_appraised`) & Pavilion Broker Pawn

The `non_fungible_appraisal` formula is defined as (for `is_phu_bao == true`, `V_appraised = V_pb` per F4; for all other non-fungible items):

`V_appraised = max(1, round_half_up(V_base × (1.0 + 0.12 × n_affix + 0.35 × n_effect_or_set) × unique_mult))`

`pawn_offer = max(1, floor(V_appraised × pawn_rate × slip_eff))` *(capped at `min(floor(pool_balance), pawn_offer)` on-continent; refused if `floor(pool_balance) < 1` or on-continent marketless; zero mutation to commodity `sell_pl`/`S`/`q_sold`)*

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `V_base` | int | `≥ 1` | calculated (`ItemFactory.value_of`, `#13`) | Intrinsic base value by tier & grade |
| `n_affix` | int | `0–6` | calculated (item `affixes.size()`) | Number of rolled stat affixes on the item |
| `n_effect_or_set` | int | `0–3` | calculated (authored Effects + set membership count) | Number of bespoke Effects / set-piece hooks |
| `unique_mult` | float | `1.0` / `1.25` / `1.60` | data file (`economy.json` `appraisal`) | Rolled (`1.0`), repeatable named (`1.25`), or unique/signature (`1.60`) multiplier |
| `pawn_rate` | float | `0.55` (`0.60` for *Phù Bảo*) | data file (`economy.json` `appraisal`) | Instant Pavilion Broker payout share of `V_appraised` |

**Output Range:** `V_appraised >= V_base >= 1`; `pawn_offer ∈ [0, min(pool_balance, floor(0.55 × V_appraised))]`.
**Example:** A unique Tier-3 sword (`V_base = 8,000`, `n_affix = 2`, `n_effect_or_set = 1`, `unique_mult = 1.60`): `V_appraised = round(8000 × (1 + 0.24 + 0.35) × 1.60) = 20,352` spirit stones. Instant Pavilion Broker pawn pays up to `floor(20,352 × 0.55) = 11,193` (pool-capped), whereas consigning it to a Great Seat Auction or bartering with a Sword Elder can clear `20,000–29,000`.

---

### F7. 2-Stage NPC Build-Upgrade Willingness-to-Pay (`WTP_npc`)

The `npc_item_wtp` formula is defined as (after Stage-1 static filter passes and Stage-2 `FighterCompiler` computes `ΔRating`):

`WTP_mult = 1.0 + 0.45 × (ΔRating / (ΔRating + rating_half))` if (`ΔRating > 0` AND `fit_raw >= 0`), else `0.55 + (0.25 if collector_or_heir_fit else 0.0)`

`WTP_npc = min(max(0, floor(purse - reserve)), max(1, floor(V_appraised × WTP_mult)))`

*(For an NPC's **own** item offered in Barter: `ask_mult = 1.60` if equipped and tradable [Natal/unique/sole-weapon refused], or `0.95` if unequipped off-build surplus.)*

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `ΔRating` | float | any | calculated (`FighterCompiler` + `#44` Rating delta on temporary slot swap) | Exact combat rating gain/loss if the NPC equips the item |
| `rating_half` | float | `80.0` (safe `40–150`) | data file (`economy.json` `appraisal`) | Rating delta giving half of the max `+45%` upgrade premium (`+22.5%`) |
| `fit_raw` | float | `[-0.35, 1.40]` | calculated (Stage-1 element + tag + set overlap) | Build compatibility score preventing off-element distortion |
| `purse`, `reserve` | float | `≥ 0` | calculated (`WorldDB` NPC purse & `#43` realm reserve) | Real disposable spirit stones the NPC can spend (`0` minted) |
| `house_fee` | float | `0.10` (safe `0.05–0.15`) | data file (`economy.json` `auction`) | Auction house commission paid to `sect:<holder_id>` on successful lot sale |

**Output Range:** `WTP_mult ∈ [0.55, 1.45)`; `0 <= WTP_npc <= disposable_purse`. Denominator `ΔRating + rating_half > 0` whenever `ΔRating > 0` (zero division by zero).
**Example:** A Core Formation Sword Elder (`disposable_purse = 30,000`) inspects the unique Metal sword (`V_appraised = 20,352`): Stage 1 passes (`fit_raw = +0.75`), Stage 2 measures `ΔRating = +120` → `WTP_mult = 1.0 + 0.45 × 120 / 200 = 1.27`, so `WTP_npc = min(30,000, floor(20,352 × 1.27)) = 25,847`. An Alchemist Elder inspecting the same sword measures `ΔRating = -18` → `WTP_mult = 0.55`, capping their interest at `11,193` (and skipping the auction).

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
- **If a player consigns a non-fungible item to an Auction and no bidder meets `reserve_price`:** the lot goes unsold and returns cleanly to the player's inventory at `0` house fee; if the player dies before the auction fires, consigned lots return to the estate/heir under Continue mode (`#12`).
- **If an NPC wins an auction or barter for an item whose Stage-2 `ΔRating > 0`:** the NPC equips it immediately and moves the displaced piece to their unequipped surplus; if an NPC ever holds an off-build item (`ΔRating <= 0`), they never equip it over their cohesive build and instead mark it available for Barter / Auction consignment.
- **If `buy` or `sell` runs off-continent (`db.count(WorldEconomy.TABLE) == 0`):** uses clamped `mi_luc` charm (`±0.20`), `buy_price_pct`/`sell_price_pct`, and the `0.95×` anti-arbitrage guard, adjusting `c.linh_thach` directly without calling `MoneyLedger` pools.

## Dependencies

| System | Direction | Coupling | Interface / Data Exchanged | Status / Alignment |
|---|---|---|---|---|
| **Regional Economy & Trade (`#43`)** | Upstream | Hard | Formula G (`buy_price`, `sell_price`, `slip`, `tariff`), `p_loc`, `pool:<sect_id>`, `MoneyLedger`, `P_eff`, `turnover_player`, `sold_at`; closes `#43` OQ 3 | Approved (`regional-economy-trade.md`) |
| **Trade Goods (`#45`)** | Upstream | Hard | `unit_value`, scarcity factor `sf`, crafted classes (`CraftEconomy`), raw pool shelf views | Approved (`trade-goods.md`) |
| **World Database (`#3`) & Item Database (`#13`)** | Upstream | Hard | `"market:<place_id>"` shelf records, `ItemFactory`, `value_of`, `bound: true`, `reserved: true`, `items_sets.json` | Approved (`#3`) / In Review (`#13`) |
| **Time & Turn (`#4`)** | Upstream | Hard | 0-season trades, Look-only modal event guard, quadrennial Auction calendar | Approved (`time-and-turn.md`) |
| **Sects & Missions (`#26`)** | Upstream | Hard | Holding `sect_id`, `openness` tariff dial, live player standing `st`, auction house fee recipient (`sect:<holder_id>`) | Approved (`sects.md`) |
| **Modifier System (`#40`) & Character Stats (`#7`)** | Bidirectional | Hard | `eff(mi_luc)`; closes Pending `buy_price_pct` & `sell_price_pct` (`modifiers.md:453–454`) | Approved (`#40`) / In Review (`#7`) |
| **Power Rankings (`#44`) & Combat (`#21`)** | Upstream | Hard (Tier 2) | `FighterCompiler` + fast rating delta `ΔRating` powering Rule 11's Stage-2 NPC Build-Upgrade Funnel | Approved (`power-rankings.md`, `combat.md`) |
| **NPC Interaction (`#30`), Traits (`#42`), Relationships (`#46`)** | Bidirectional | Soft | Direct NPC Barter (*Dĩ Vật Dịch Vật*), `collector`/`refiner` traits, disciple/heir gift fit | Designed (`#30`) / Approved (`#42`, `#46`) |
| **Cultivation Techniques (`#9`)** | Bidirectional | Hard | Distributes & protects all 15 Rule 18 `reserved: true` par-tier manuals across matching great seats | In Review (`cong-phap.md` — closes Rule 18 Market duty) |
| **Realms (`#8`) & Alchemy (`#15`)** | Upstream | Hard | Excludes breakthrough main herbs & breakthrough pills from generic market shelves (`M_market ≈ 0`) | In Review (`#8`) / Designed (`#15`) |
| **Artifact Refining (`#16`), Formations (`#17`), Talismans (`#18`), Spirit Beasts (`#19`)** | Bidirectional | Soft | Closes all provisional `#20` links: Tier-1 Grade-1 blueprints, starter diagrams, tiered talismans (no `pha_canh`), starter `T0` eggs/broods; Tier-2 Appraisal, Broker Pawn, 3-branch *Phù Bảo* collector, Barter, & Auctions for `T2+`/rare/unique items | Approved (`#16`, `#17`, `#18`) / Designed (`#19`) |
| **Travel & Map (`#25`) & World Gen (`#27`)** | Upstream | Soft | `place.market`, `place.kind`, regional market assignments, initial `stock_guaranteed` placement | Designed (`travel-map.md`, `world-generation.md`) |

## Tuning Knobs

| Knob | File | Default | Safe Range | Too High Breaks | Too Low Breaks | Interacts With |
|---|---|---|---|---|---|---|
| `buy_discount_asym`, `buy_discount_half` | `economy.json` (`shop`) | `0.30`, `0.30` | `0.20–0.35`, `0.20–0.45` | Approaches wholesale price, enabling retail buy-resell pressure | `buy_price_pct` feels worthless on tree/items | `bm_fin`, `sell_bonus_asym` |
| `sell_bonus_asym`, `sell_bonus_half` | `economy.json` (`shop`) | `0.35`, `0.35` | `0.20–0.40`, `0.20–0.45` | Always hits `0.95×` anti-arbitrage clamp | `sell_price_pct` feels inert | `sr_fin`, `0.95` guard |
| `shelf.herb_max`, `shelf.material_max` | `economy.json` (`shelf`) | `6`, `20` | `4–12`, `10–50` | Clutters market window with huge item lists | Makes bulk crafting purchases tedious | `w_place`, `buy_bulk` |
| `restock_every_years` | `session_actions.json` (`market`) | `1` | `1–2` | Finished shelves feel frozen across a decade | Encourages spam-waiting at one city for rare blueprints/eggs | `by_place_kind` roll chances |
| `unique_mult`, `pawn_rate` | `economy.json` (`appraisal`) | `1.0 / 1.25 / 1.60`, `0.55` | `1.0–2.0`, `0.45–0.65` | Pawn makes Auctions & Barter irrelevant | Pawn feels punitive when liquidating loot | `house_fee`, `WTP_mult` |
| `rating_half`, `auction_period_years`, `house_fee` | `economy.json` (`auction`) | `80.0`, `4`, `0.10` | `40–150`, `3–6`, `0.05–0.15` | NPCs overpay trivially or auctions feel too rare / taxed | No bidding excitement or auction spam every year | `disposable_purse`, `pawn_rate` |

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

- **AC-MK-05** [Logic] Rule 4, F3 (Two-Tier Settlement Shelves & Strict Exclusions). **GIVEN** `ensure_stock` across `village`, `town`, `city`, and `great_seat`, **WHEN** yearly stock generates, **THEN** countable consumables (`pill`, `talisman`) obey `max_tier_consumable` (`1 / 2 / 3 / 4`), ordinary-stall rolled gear is strictly capped at `T0–T1, grade <= 2`, `village` spawns `0` blueprints/diagrams/eggs/broods, `city`/`great_seat` can spawn Grade-1 `artifact_blueprint`, T0–T1 `diagram_manual`, starter `T0` `beast_egg` (`rarity <= 2`), and starter `T0` `insect_brood`, AND **zero** `tier >= 2` artifacts, **zero** `grade >= 3` gear, **zero** named/unique items, **zero** breakthrough pills (`effect.type == "breakthrough"`), **zero** `pha_canh`, **zero** *Phù Bảo*, and **zero** Grade 2–3 blueprints ever spawn on ordinary shelves.
- **AC-MK-06** [Logic] Rule 5 (Rule 18 Great-Seat Par Manuals). **GIVEN** a newly generated world, **WHEN** `stock_guaranteed` runs, **THEN** all `15` `reserved: true` single-element par manuals (`CF/NS/DT × 5 elements`) are placed across matching-element great seats (fallback lexicographical major market), survive yearly `ensure_stock` clears, and do not duplicate while owned by a living character in `WorldDB`.
- **AC-MK-07** [Logic] Rule 6, F1 (`st`, `buy_price_pct`, `sell_price_pct`, & Anti-Arbitrage Grid). **GIVEN** the full grid `mi_luc ∈ [0..200]`, live sect standing `st ∈ [-100..100]`, `buy_price_pct ∈ [-500..100]`, `sell_price_pct ∈ [-100..500]`, `V ∈ [1..10,000]`, both on-continent and off-continent, **WHEN** computing finished-good buy and sell prices at the same place, **THEN** raw bulk prices remain unaffected by charm/standing/`buy_price_pct`/`sell_price_pct`, off-continent charm clamps to `±0.20`, `m_buy > 0.70`, `m_sell < 1.35`, and `P_sell,final <= P_buy` everywhere (strictly `< P_buy` for `P_buy >= 2`).
- **AC-MK-08** [Logic] Rule 7, F4 (`bound`/`reserved` Refusal, Natal Confirm, Non-Stacking *Phù Bảo*, & 3-Branch Collector Resale). **GIVEN** `bound: true` or `reserved: true` items, **WHEN** `sell` runs, **THEN** refused atomically; **GIVEN** two `is_phu_bao: true` instances or two materials with different `origin_market`/`bound`, **WHEN** `add_or_merge` runs, **THEN** they never merge; **AND GIVEN** an unbound `2/3`-charge *Phù Bảo* (`V_pb = 4,200`), **WHEN** sold via private collector across all 3 branches (off-continent / marketless / on-continent pool `2,000`), **THEN** payouts are `2,520` / refused / `2,000` (capped) with zero mutation to `(talisman, 4)` `sell_pl`, `S`, or `q_sold`.
- **AC-MK-09** [Logic] Rule 8, F2 (Bulk Buy & Exact Iterative Bulk Sell Slippage). **GIVEN** a stack of `5` raw herbs (`V_unit = 120`) at a city (`Dp = 2,000`, `q_sold_start = 0`), **WHEN** `sell_bulk(item_id, 5)` executes, **THEN** total payout equals the exact sum of `5` sequential single-unit sells (`0` slippage bypass) and refuses atomically if `balance(pool) < total_payout`.
- **AC-MK-10** [Logic] Rule 2, F5 (Spirit Stone Display Denominations & Look-Only Lock). **GIVEN** `n = 1,234,567` spirit stones, **WHEN** `decompose_lt(n)` formats it, **THEN** `1,000,000 × cuc + 10,000 × thuong + 100 × trung + ha == n` (`1 Cực 23 Thượng 45 Trung 67 Hạ`) with `c.linh_thach` unchanged; **AND GIVEN** a pending modal event, **WHEN** `buy` or `sell` runs, **THEN** refused with `{ok: false, reason: "event_waiting"}`.
- **AC-MK-11** [UI] UI Requirements (`MarketWindow`). **GIVEN** `MarketWindow` open at a `great_seat` at `1280×720` and `1920×1080`, **WHEN** toggling Plain vs. Graded Spirit Stone display, adjusting bulk quantity steppers, inspecting a `Breakdown` tooltip, and viewing disabled `Bound`/`Reserved` items and capped *Phù Bảo* / Pavilion Broker previews, **THEN** retained screenshots in `production/qa/evidence/` confirm crisp printed figures, zero clipping, and zero color-only state cues.
- **AC-MK-12** [Logic] Rules 4, 10, F6 (Two-Tier Split & Non-Fungible Appraisal / Broker Pawn). **GIVEN** `ensure_stock` at a `great_seat`, **THEN** zero `tier >= 2` rolled artifacts, zero `grade >= 3` gear, and zero named/unique items appear on the ordinary stall shelf (`common_gear_max_tier == 1, common_gear_max_grade == 2`); **AND GIVEN** a unique Tier-3 sword (`V_base = 8,000`, `2` affixes, `1` Effect, `unique_mult = 1.60`), **WHEN** appraised and pawned to a Pavilion Broker with `pool_balance = 9,000`, **THEN** `V_appraised == 20,352`, raw pawn offer is `11,193`, capped payout is `9,000` drawn from `pool:<sect_id>` with zero mutation to commodity `sell_pl`/`S`/`q_sold`.
- **AC-MK-13** [Integration] Rules 10–11, F7 (2-Stage NPC Build-Upgrade Funnel, Barter, & Conserved Auctions). **GIVEN** the same unique Metal sword (`V_appraised = 20,352`) evaluated by a Sword Elder (`ΔRating = +120`, `fit_raw = +0.75`, disposable purse `30,000`) and an Alchemist Elder (`ΔRating = -18`), **WHEN** running Stage 1 + Stage 2, **THEN** the Sword Elder values it at `25,847` (`WTP_mult = 1.27`) and equips it on win/barter, while the Alchemist values it at fodder `11,193` (`WTP_mult = 0.55`) and never equips it; **AND GIVEN** a consigned player item sold at a Great Seat Auction for `24,000` to that Sword Elder, **THEN** `MoneyLedger` transfers `21,600` to the player and `2,400` (`10%` `house_fee`) to `sect:<holder_id>` with Formula H `|gap| < 1e-6`.

## Open Questions

| # | Question | Owner | Target Resolution |
|---|---|---|---|
| 1 | **Phase C implementation split:** Implement Tier-1 shelves + Appraisal + Pavilion Broker Pawn + NPC Barter valuation hook in Phase C1, and the periodic Great-Seat/City Auction UI & bidding loop (*Đấu Giá Hội*) as self-contained Phase C2 module. | `producer` / `gameplay-programmer` | Phase C sprint planning |
| 2 | **Cross-GDD back-link sync:** Remove `"provisional"` tags on Market (`#20`) in `artifact-refining.md`, `talismans.md`, `spirit-beasts.md`, and `cong-phap.md`, mark `buy_price_pct` / `sell_price_pct` Active in `modifiers.md`, close `#43` OQ 3 in `regional-economy-trade.md`, and link NPC Barter valuation in `npc-interaction-dialogue.md` (`#30`) & `npc-builds` (`#24`). | `game-designer` | Holistic `/consistency-check` + `/review-all-gdds` pass |
| 3 | **Part B code implementation defects queued from `market.gd` (`7b8db322`):** Wire live sect standing `st`, clamp off-continent `_charm`, remove legacy `stock_breakthrough_pill_chance = 0.30` from `ensure_stock`, cap ordinary-stall rolled gear to `T0–T1, grade <= 2`, add `bound`/`reserved`/`is_phu_bao` guards + `add_or_merge` key isolation, add `buy_bulk`/`sell_bulk`, and wire `V_appraised` + 2-Stage NPC upgrade funnel. | `gameplay-programmer` | Phase C implementation story |
