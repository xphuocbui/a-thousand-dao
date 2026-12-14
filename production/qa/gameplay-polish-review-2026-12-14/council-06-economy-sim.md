# Gameplay Polish Council — Economy Simulation & Systems Economy Audit (`@playtester-econ`)

**Date:** 2026-12-14 (Fresh Post-Dec-13-Polish Audit on Live `HEAD`)  
**Lens:** *Victoria 3* · *Offworld Trading Company* · *Starsector* · *EVE Online* · *Path of Exile* Trade/Crafting Economy  
**Scope:** Two-Tier Markets & Macro Sim Health · Periodic & Grand Auctions + *Vạn Bảo Lâu* / *Hắc Thị* · NPC Barter, Loans & Valuation · Spirit Stone (*Linh Thạch*) Sinks, Faucets, Crafting Margins & `EconomyWindow`  
**Standing Guardrails Honored:** *Linh Thạch* is money only (never priced); builds are the game (economy serves cultivation/crafting/buildcraft — zero merchant-trucking/spreadsheet careers proposed); limitless scaling via cost growth; hold macro combat/population targets; weak `tan_tu` start is intended.

---

## Executive Summary

### What Already Shines (Post-Dec-13 Baseline Verified on `HEAD`)
1. **Strict Monetary Conservation (`MoneyLedger`):** 60-year seed-11 world simulation (`production/qa/gameplay-polish-review-2026-12-13/world-sim-60y-seed11.md:169`) holds **`gap == 0`** across `206,336,036 LT` of real wealth, `3.05×` M/W ratio, and `0` insolvent markets across 240 seasons. That foundation is genuinely rare in indie strategy/RPG sims.
2. **Two-Tier Valuation Architecture (`MarketAppraisal` + `MarketEval`):** Splitting fungible Tier-1 commodities (`WorldEconomy` regional bands) from non-fungible Tier-2 artifacts/manuals/elixirs appraised by actual **off-thread mirror combat duels** (`market_eval.gd`) plus provenance anti-flip caps (`0.55×` shelf/market, `0.80×` 4-season auction lock, `0.79×` permanent elixir resale) is a standout systems design.
3. **Dec 13 Shipped Wins Verified Live:** Realized Net Arbitrage tab (`query_market.gd:1732-2050`, `economy_window.gd:2714-2870`), Continental Auctions tab with Watch Auction alerts, Concave Subtree Respec (`dao_do_tree.gd:995-1012`) + `Tẩy Mạch Đan` alternative, and Sect Treasury Exchange anti-flip floor (`sect_economy.gd:519-540`).

### Top Systemic Economy & Feel Gaps Still Live on `HEAD`
1. **Macro Price Lock Breaks Crafting & Progression (`P0-1` + `P0-2`):** The 236-season `P_max` ceiling streak observed in `world-sim-60y-seed11.md` is **not random noise** — it is two deterministic bugs in `craft_economy.gd` (`pill3/4/5` pinned at `1.94× / 2.44× / 2.50×`, depressing `herb1/2` to `0.71–0.74×`) and `world_economy.gd` (sect works upkeep overwhelming the single-item `special1` class `linh_tuyen_thuy` to `2.19–2.63×`). Combined with static crafting ratios, **Alchemy prints `4×–18×` ROI** at mid/late realms while **Talisman Inscribing (`0.55–0.82×`) and Unbound T0–T2 Refining (`0.28–0.70×`) structurally lose money** even at 100% success.
2. **High-Drama Economic Venues Feel Half-Wired (`P1-1` + `P1-2`):** Great-Seat Auctions leave **`53.4%` of lots unsold** (`244/524`) because `house_reserve_mult = 1.15` mathematically locks out all collector/heir bidders (`<= 0.80`) and forces mechanical `+5%` click-grinds against personality-free robot rivals; all 10 `grand_auctions` venue `specialty_categories` and all 3 *Hắc Thị* (Black Market) economic knobs (`markup_mult`, `fence_buyback_mult`, `scandal_risk`, `contraband_tags`) have **zero readers in `src/`**.
3. **Trust & Readability Leaks in Barter & Economy UI (`P1-3` + `P1-4`):** `BarterWindow` has a **live schema mismatch bug** (`mult_total` vs `wtp_mult`) that prints **`1.00×` on every single appraised player item**, hides Stage-1 fit hints before clicking Appraise, and `EconomyWindow`'s Goods Dossier still displays the old fake gross `max/min` arbitrage percentage right next to the new Realized Net Arbitrage tab.
4. **Late-Game Monument Sink Stalled (`P1-5`):** Great Projects are designed to absorb late-game sect & player wealth, yet `16/32` monuments sit permanently `unbuilt` and **`0` refinements (`R >= 1`)** complete across 60 simulated years because `great_projects_sim.gd` founds new Stage-1 foundations faster than small sects can fund them.

---

## Priority Index

| ID | Sev | Tag | Effort | Summary | Primary Live `HEAD` Files |
|---|---|---|---|---|---|
| **P0-1** | P0 | Both | M | 236-season `P_max` ceiling lock on `pill3/4/5` (`1.94–2.50×`) & `special1` (`2.19–2.63×`) + `herb1/2` glut (`0.71–0.74×`) | `craft_economy.gd:442,783-795,1164`; `world_economy.gd:1958-1961,2198-2280`; `world-sim-60y-seed11.md:147-148` |
| **P0-2** | P0 | Gameplay | S–M | Crafting profit inversion: Alchemy `4×–18×` money printer vs. Talisman (`0.55–0.82×`) & Unbound T0–T2 Refining (`0.28–0.70×`) structural loss | `items_recipes.json`; `crafting_talismans.json`; `crafting_refining.json`; `alchemy.gd:243-255`; `refinery.gd:368-410` |
| **P1-1** | P1 | Both | M | Auction floor collapse: `53.4%` unsold lots (`house_reserve_mult 1.15`), `+5%` robot bidding grind, no jump/proxy bid, dead `grand_auctions` venue specialties | `economy.json:488,521-752`; `market_auctions_bidding.gd:682-691`; `market_auctions_clearing.gd:1135-1180`; `auction_house.gd:1181-1318`; `evergreen_world_cycles.gd:1259` |
| **P1-2** | P1 | Both | M | *Hắc Thị* (Black Markets) are 100% cosmetic lore banners — 4 authored economic fields have 0 codebase readers | `economy.json:754-833`; `query_market.gd:629-688`; `market_window.gd:228-276,735-757` |
| **P1-3** | P1 | Both | XS–S | Live `BarterWindow` bug (`mult_total` vs `wtp_mult` prints `1.00×` on every appraised player item) + blind pre-appraisal trial-and-error | `barter_window.gd:1501,2138-2142,2944`; `market_eval.gd:1833`; `market_barter.gd:204,225` |
| **P1-4** | P1 | Both | S | `EconomyWindow` Goods Dossier still shows fake gross `max/min` arbitrage contradicting the Net Arbitrage tab + no "My Crafts" filter | `economy_window.gd:1440-1456,2714-2870`; `query_market.gd:1732-2050` |
| **P1-5** | P1 | Gameplay | S | Great Projects sink stall: `16/32` monuments permanently `unbuilt` & `0` refinements (`R >= 1`) in 60y + zero NPC `burn_formation` sink | `great_projects_sim.gd:464-583`; `world-sim-60y-seed11.md:170,178-179` |
| **P2-1** | P2 | Gameplay | XS | Sect Treasury Exchange anti-flip floor uses hardcoded `p_loc = 1.0`, leaking profit under high live pill prices | `sect_economy.gd:519-540,718` |
| **P2-2** | P2 | Gameplay | S | `0%`-interest, no-global-debt-cap NPC loans + `+5` attitude farming via instant early repay | `interaction_service.gd:1078-1123,1859,2468-2518,3263-3270` |
| **P2-3** | P2 | Game Feel | S | War-severed trade links are simulated (`world_economy.gd`) but invisible in `EconomyWindow` & `MarketWindow` (synergy with GSG `#8`) | `world_economy.gd:2198-2280`; `query_economy.gd`; `economy_window.gd` |
| **P3-1** | P3 | Game Feel | XS | Consignment clear-rate hint & *Vạn Bảo Lâu* vault-forward arrival toast polish | `market_auctions_clearing.gd`; `market_pavilion.gd` |

---

## Detailed Findings

---

### [P0-1 · Both · M] Chronic 236-Season `P_max` Ceiling Lock on `pill3/4/5` (`1.94–2.50×`) & `special1` (`2.19–2.63×`) + `herb1/2` Structural Glut (`0.71–0.74×`)

**Live `HEAD` Evidence:**
- `production/qa/gameplay-polish-review-2026-12-13/world-sim-60y-seed11.md:147-148`:
  - `max P>=P_max ceiling streak 236 seasons, ex-pill5 236 seasons`
  - World-mean prices vs. healthy `0.90–1.15` target: `pill = 1.79` (`pill3 = 1.94`, `pill4 = 2.44`, `pill5 = 2.50 = p_maxeff`), `special = 1.60` (`special1 = 2.19`, peaking `2.63`), `herb = 0.78` (`herb1 = 0.74`, `herb2 = 0.71`).
- **Root Cause A — Rigid Recipe-Share Starvation & Plan Lock (`craft_economy.gd`):**
  1. Act X expanded the pill catalog to 35 recipes (`pill3`: 15 recipes, `pill4`: 6, `pill5`: 6) requiring regional specialty `r4–r6` herbs (`hoa_than_qua`, `thien_ha_ngoc_lien`, `hon_nguyen_dao_chi`, `van_nien_moc_linh`, etc.).
  2. In `craft_economy.gd:442, 783–795`, every regional workshop tries to craft **every recipe in the global catalog at fixed global share `rr.share`** (`hoa_than_dan` + `phan_thien_dao_dan` + `thai_thanh_hoa_dan` = `75%` of `pill5` plan). For each recipe, `f = minf(f, avail_a[gi] / ng)` drops recipe output to **0.0** whenever even *one* named specialty herb does not grow in that region's market pool.
  3. Compounding lock-ins:
     - **Zero inter-market crafted-good flows** (`craft_economy.gd:14-15` — workshops only serve their own market).
     - **Raw inter-market `_flows` (`world_economy.gd:2198-2280`) trade only aggregate class indices (`herb3`) on class-level price gaps**, so a region with plenty of `herb3` overall will *never* import the specific missing specialty herb needed by `rr.share`.
     - **Plan-expansion lock (`craft_economy.gd:1164`):** `if fill_now < fill_tol (0.95): c.plan = minf(nxt, plan_now)` permanently caps workshop expansion even when pill prices are pinned at `p_maxeff = 2.50×` and `cover` is near zero!
     - Because workshops stall on missing `r4–r6` specialty herbs, they fail to consume common `herb1/2` inputs as well, leaving `herb1/2` structurally depressed at `0.71–0.74×`.
- **Root Cause B — Single-Item `special1` Works-Upkeep Crush (`world_economy.gd:1958-1961` + `assets/data/economy.json`):**
  1. `special1` contains **only ONE trade good** in the entire game catalog: `linh_tuyen_thuy` (`rarity=1, bv=8`).
  2. `world_economy.gd:1958-1961` routes `0.5 * works_due * wmix.special (0.2)` into the `special` family, split across `special1`/`special2` by **static Year-0 baseline share `bs["special1"]`**. As sects construct 500+ works over 60 years (`works_upkeep` climbs to `905,923 LT` by Y1260), fixed `linh_tuyen_thuy` extraction is mathematically crushed into a permanent `2.19–2.63×` ceiling lock.

**Player-Facing Impact:**
- Mid- and late-realm shop pills cost `2.0–2.5×` intended baseline across the entire continent regardless of region (erasing regional price character).
- Directly inflates player Alchemy into a `4×–18×` money-printing exploit (see `P0-2`) and leaks through Sect Treasury Exchange (`P2-1`), while making herbalist gathering feel unrewarding (`herb1/2` perpetually in surplus at `0.71×`).

**Concrete Polish Proposal (`M`):**
1. **Adaptive Regional Workshop Mix (`craft_economy.gd:770-810`):** Within each market's workshop, re-normalize `rr.share` across recipes whose specialty ingredients have positive local supply/import availability (or allow macro NPC workshops a bounded within-class herb substitution factor `e.g., 0.85× efficiency` when a named `r4–r6` specialty is absent locally — **strictly for macro NPC workshop supply, never changing player alchemy recipes!**).
2. **Unlock Crafted Flows or Relax Starved Plan Lock (`craft_economy.gd:1164` & `world_economy.gd:2198-2280`):** Allow surplus regional pill/talisman/artifact hubs to export along non-severed trade links (giving regional alchemy/forging centers real *Starsector*/*Victoria 3* specialization feel!), and relax `fill_tol` freeze when `cover < c_short` and local inputs exist for at least one recipe in the class.
3. **Fix `special1` Works-Upkeep Coupling (`world_economy.gd:1958-1961`):** Shift sect works upkeep `wmix.special` draw preferentially toward `special2` (or cap works `special1` consumption at `<= 0.35 * bs["special1"]` with overflow routed to `special2`/`ore2`, or add 1–2 common `r1` spirit-stone-adjacent industrial reagents to `special1`). Re-verify with 60-year `world_sim.gd`: target `pill`/`special`/`herb` world means inside `0.90–1.15` and `max P_max streak < 16 seasons`.

---

### [P0-2 · Gameplay · S–M] Crafting Margin Inversion: Alchemy Prints `4×–18×` Cash While Talisman Inscribing (`0.55–0.82×`) & Unbound T0–T2 Refining (`0.28–0.70×`) Structurally Lose Money

**Live `HEAD` Evidence (Computed Directly via `python -I` Against Live `assets/data/*.json` + `alchemy.gd:243-255` + `refinery.gd:368-410`):**

| Craft Discipline | Formula / Knobs on `HEAD` | ROI at `P = 1.0` (Shop Sell `0.60×` / Max Charm `0.792×`) | ROI Under Live 60y Sim Prices (`herb 0.74`, `pill3/4/5 1.94–2.50`) | Economic Reality |
|---|---|---|---|---|
| **Alchemy** (`items_recipes.json`, `alchemy.gd:243-255`) | `fuel = 0.05 * V_pill`; 35/35 recipes | **`1.09× – 5.58×`** base (`1.43× – 7.37×` max charm) | **`4.0× – 5.3×`** on `pill3/4/5` (`ngung_nguyen_dan`: **`18.4×`**; `thai_thanh_hoa_dan` / `phan_thien_dao_dan`: **`+26,000` to `+45,000 LT` profit/brew!**) | Runaway infinite money printer; invalidates all other Spirit Stone sinks. |
| **Talisman Inscribing** (`crafting_talismans.json`) | `ink_frac = 0.625` + `V_mat_talisman` (`10/55/300/1600/9000`) -> total input `1.04–1.08×` base value | **`0.55× – 0.58×`** base (`0.73× – 0.76×` max charm) | **`0.65× – 0.70×`** (`talisman = 1.17×`) | **Guaranteed `-18%` to `-45%` loss** on EVERY single tier `T0–T4` even at `100%` success! |
| **Artifact Refining (Unbound)** (`crafting_refining.json`, `refinery.gd:402-410`) | `base_fuel_rate = 0.85 * E[value]` (asymptotic max `40%` cut -> still `0.51 * E[value]`) + `v_mat` + failure risk | **T0: `0.28×`**, **T1: `0.42×`**, **T2: `0.53×`** shop (`0.70×` pawn) | Even master refiner (`heat=2.0`, `30%` cut) loses on T0–T1; only T2–T4 Auction (`1.29–1.65×`) turns positive — with a `53.4%` unsold rate (`P1-1`)! | Training Refining from T0–T2 bankrupts non-alchemist builds; only self-use bound gear makes sense. |

**Player-Facing Impact:**
- Under Standing Ruling #1 (*builds are the game*), crafting should **serve buildcraft** — self-crafting for your own build should beat retail, and selling surplus crafted goods should reward mastery without turning one craft into a brainless infinite-money exploit while punishing two others with guaranteed bankruptcy.
- Right now, *every* optimal character regardless of Dao Path is strongly incentivized to dip Alchemy as an ATM, whereas Talisman Masters (*Phù Sư*) and Refiners (*Luyện Khí Sư*) burn massive Spirit Stones simply leveling their craft and cannot recover costs even on high-quality surplus output.

**Concrete Polish Proposal (`S–M`):**
1. **Fix `P0-1` first** (bringing `pill3/4/5` back from `1.94–2.50×` to `~1.05×` cuts Alchemy's `5×–18×` runaway ROI roughly in half automatically).
2. **Align High-Tier Alchemy Fuel & Ingredient Weights (`items_recipes.json` / `alchemy.gd:243-255`):** Scale alchemy furnace fuel fraction modestly by pill tier (`0.05` at T0–T1 -> `0.10` T2 -> `0.15` T3 -> `0.20` T4–T5) and audit outlier recipes like `ngung_nguyen_dan` so skilled Alchemy yields a healthy `~1.15–1.50×` margin at `P = 1.0`, not `5×–18×`.
3. **Rescue Talisman Inscribing (`crafting_talismans.json`):** Lower `ink_frac` from `0.625` to `0.42–0.45` (or grant skilled *Phù Sư* a `1.25–1.5×` batch yield / reduced ink consumption per skill tier) so a novice breaks near-even for self-use (`~0.85–0.95×` sell) and a master recovers costs cleanly (`~1.05–1.25×` sell) while keeping high-tier *Phù Bảo* as true prestige build pieces.
4. **Smooth T0–T2 Unbound Refining (`crafting_refining.json` / `refinery.gd:402-410`):** Lower `base_fuel_rate` on early/mid tiers (`0.85 -> 0.55` for T0–T1, `0.65` for T2, keeping `0.75–0.85` for late-game T3–T4 sinks) so apprentice Refiners don't hemorrhage `60–72%` per practice forge, while T3–T4 kiln runs remain weighty late-game *Linh Thạch* sinks that pay off on fixed Auctions (`P1-1`).

---

### [P1-1 · Both · M] Auction Floor Collapse: `53.4%` Unsold Lots, Mechanical `+5%` Robot Bidding Grind, Zero Jump/Proxy Agency, & Dead `grand_auctions` Venue Specialties

**Live `HEAD` Evidence:**
- **Structural Clearing Collapse:** `world-sim-60y-seed11.md:172` records Great-Seat live auctions clearing only **`244 / 524 lots` (`46.6%` sold; `53.4%` UNSOLD)**, and fair-reserve T4 lots attracting `>= 1` bidder only **`34.7%`** of the time.
- **Mathematical Cause:** `assets/data/economy.json:488` sets `house_reserve_mult = 1.15` while `auction_bid_cap = 1.35` (`economy.json:368`) and `market_auctions_bidding.gd:682-691` caps collector/heir bidders at `fodder_mult_base (0.55) + collector_bonus (0.25) = 0.80 < 1.15`. That **mathematically bars 100% of collector/heir NPCs** from bidding on any House lot, and forces even upgrade-eligible NPCs to roll `g_eval > 0.15` just to place a single opening bid!
- **Mechanical, Tension-Free Floor Feel (`market_auctions_clearing.gd:1135-1180`, `auction_house.gd:1181-1318`):**
  1. Every lot starts with `leader_id == ""` (no NPC ever steps up to open the bidding aggressively before the player acts unless the player bids or passes).
  2. Every NPC bidder is an identical `min_raise` (`+5%`) robot — zero bidding personality, zero jump bids, zero bluff/hesitation flavor lines in the bidding log.
  3. Player controls (`auction_house.gd:1215-1281`) offer only `Bid Min (+5%)`, manual `SpinBox + Custom Bid`, `All-In` (only when `current_bid < spendable < next_min`), and `Pass`. Bidding a contested lot from `1.15×` to `1.35×` against 2 NPCs requires 5–8 tedious identical clicks with **no Quick Jump (`+10%` / `+25%`)** and **no Proxy Max Bid** ("auto-bid up to X LT").
- **Dead Authored Grand Auction Flavor (`assets/data/economy.json:521-752` vs `evergreen_world_cycles.gd:1259`):**
  - `economy.json` lovingly authors 10 distinct Grand Auction venues with `specialty_categories` (e.g., sword/weapon hall, elixir pavilion, formation hall) and `signature_house` (*Thiên Bảo Trai* sealed-screen anonymity at *Vật Hoa Thị*).
  - Repo-wide `Select-String` confirms **`specialty_categories` has ZERO readers in `src/`**! `_schedule_live_grand_auction` (`evergreen_world_cycles.gd:1259`) simply calls generic `spawn_house_lot_item()` — every Grand Auction across all 10 cities serves the same generic soup of lots, and *Vật Hoa Thị*'s famous silk-screen anonymity is never rendered in `auction_house.gd:1444-1520`.

**Player-Facing Impact:**
- Auctions are one of Xianxia's signature thrill setpieces ("rich young master slams a `+25%` jump bid to intimidate the hall; rivals gasp behind silk screens"). Today, half the lots awkwardly go unsold in silence, and contested lots play like a slow `+5%` cookie-clicker.

**Concrete Polish Proposal (`M`):**
1. **Fix Reserve Floor (`economy.json:488`):** Lower `house_reserve_mult` from `1.15` to **`0.90`** (matching `npc_reserve_mult = 0.90`) or **`0.85`** for T0–T3 and `0.95` for T4. Combined with `auction_bid_cap = 1.35`, opening bids ignite immediately, collectors/heirs can spark early heat, and clear rate rises from `46.6%` to `~75%+` while preserving the `1.35×` ceiling and `MoneyLedger` conservation.
2. **Add Tactile Bidding Agency (`auction_house.gd:1215-1281` & `market_auctions_clearing.gd:1135-1180`):**
   - Add two one-click **Jump Bid** presets (`+15%` / `+30%`) and a **Proxy Max Bid** toggle (auto-steps by `min_raise` up to the player's chosen ceiling, pausing immediately if surpassed — zero repetitive clicking!).
   - Give NPC bidders lightweight **personality tells** driven by existing NPC traits (`proud`/`reckless` NPCs occasionally jump `+15%` or open aggressively; `cautious`/`frugal` NPCs drop out with a crisp Xianxia log line when hit by a `+30%` jump bid — purely readable pacing/flavor, still strictly obeying their `v_npc` / `auction_bid_cap` ceiling).
3. **Wire Grand Auction Venue Specialties & Silk Screens (`evergreen_world_cycles.gd:1259`, `market_auctions_pool.gd`, `auction_house.gd:1444-1520`):** Bias 50–60% of a Grand Auction's house lots toward the host venue's `specialty_categories` (and display the venue specialty badge on the Continental Auctions tab so players *care* which city's Grand Auction they travel to!). At *Vật Hoa Thị* (*Thiên Bảo Trai*), mask rival bidder identities in `AuctionHouse` as **"Sealed Pavilion Booth #1–#8"** until the hammer falls (or unless the player has high perception/contacts).

---

### [P1-2 · Both · M] *Hắc Thị* (Black Markets) Are 100% Cosmetic Lore Banners — Authored `markup_mult`, `fence_buyback_mult`, `scandal_risk`, & `contraband_tags` Have ZERO Readers

**Live `HEAD` Evidence:**
- `assets/data/economy.json:754-833` defines 3 full *Hắc Thị* hubs (*Dạ Vũ Hắc Thị* at Thu Trì Thành, *Dạ Bôi Hắc Thị* at Trường Vân Thành, *Vụ Đăng Hắc Thị* at Phù Kiều Trấn) with concrete gameplay parameters:
  - `markup_mult`: `1.30–1.40`
  - `fence_buyback_mult`: `0.70–0.75`
  - `scandal_risk`: `0.12–0.20`
  - `contraband_tags`: `["forbidden_manual", "unmarked_artifact", "blood_pill", ...]`
- Repo-wide `Select-String` across `src/` confirms **ZERO gameplay callers** for any of those 4 fields!
  - `query_market.gd:629-688`, `market_window.gd:228-276, 735-757`, and `places_panel.gd:1560-2415` only read `name`, `lore`, and `opening_text` to render a static flavor box.
  - `market_pavilion.gd:597` (`dest_bucket = "black_market"`) runs identically at *every* settlement whether or not a *Hắc Thị* exists there.

**Player-Facing Impact:**
- Traveling across a region to visit a notorious Xianxia Black Market (*Hắc Thị*) only to discover an ordinary shop with a decorative paragraph breaks player trust and wastes a rich risk/reward build-acquisition channel (especially for *tán tu* / rogue cultivators or anyone carrying stolen/forbidden sect manuals).

**Concrete Polish Proposal (`M`):**
Wire a lean, conservation-safe **Shadow Desk** sub-tab inside `MarketWindow` strictly at the 3 *Hắc Thị* hubs using `economy.json`'s already-authored fields (no new merchant career bloat!):
1. **Shadow Fencing (`fence_buyback_mult = 0.70–0.75`):** Allows players to offload outside-territory forbidden sect manuals or `0.55×`-provenance-capped Tier-2 gear at `fence_buyback_mult` (beating standard `0.55×` Pavilion Pawn), settled via `MoneyLedger` against the local market pool (`gap == 0`), rolling `scandal_risk` (`0.12–0.20`) for an F16 sect-leak / standing hit if caught.
2. **Contraband Showcase (`markup_mult = 1.30–1.40`, `contraband_tags`):** Rotates 2–3 illicit/rare Tier-2 build pieces matching the hub's `contraband_tags` at `1.30–1.40× V_appraised` (cheaper than Pavilion Showcase's `1.80×`!), **usable even when a player is under Sect Embargo** at that city — giving embargoes and rogue playstyles genuine counterplay!

---

### [P1-3 · Both · XS–S] Live `BarterWindow` Bug (`mult_total` vs `wtp_mult` Always Displays `1.00×`) + Blind Pre-Appraisal Trial-and-Error Friction

**Live `HEAD` Evidence:**
- **Confirmed Live Display Bug (`XS`):**
  - `src/gameplay/economy/market_eval.gd:1833` returns `"wtp_mult": wtp_mult` in the evaluation dictionary.
  - `src/gameplay/economy/market_barter.gd:204, 225` inserts that dictionary directly into `p_rows` -> `appraisal["player_items"]`.
  - `src/ui/windows/barter_window.gd:1501` reads:
    `var mult_v: float = float(ap_row.get("mult_total", 1.0))`
  - Repo-wide `Select-String` confirms `"mult_total"` **exists ONLY in the mock showcase dictionary at `barter_window.gd:2944`** and nowhere in `market_eval.gd` or `market_barter.gd`!
  - **Result:** Every single appraised player item in live NPC Tier-2 Barter falsely prints **`1.00×`** next to `V_npc` (e.g., an item with `V_appraised = 10,000 LT` valued as `0.55×` fodder prints `5,500 LT (1.00×)`!).
- **Pre-Appraisal Blindness (`S`):**
  - Before clicking **Propose / Appraise**, player Tier-2 item cards (`barter_window.gd:1508-1510`) show only raw `V_appraised` with zero clue which of the player's 10–20 artifacts/manuals this NPC actually wants as a build upgrade vs. `0.55×` resale fodder.
  - Players must blindly click items -> run off-thread mirror duels -> discover `0.55×` fodder -> deselect -> repeat. Yet `MarketEval.stage1_usability_and_fit()` (`market_eval.gd:1864`) is **O(1) and pure read-only**!

**Concrete Polish Proposal (`XS` + `S`):**
1. **Immediate Bugfix (`XS`):** Change `barter_window.gd:1501` to `float(ap_row.get("wtp_mult", ap_row.get("mult_total", 1.0)))` and update the mock fixture at line `2944` to `"wtp_mult"`.
2. **Pre-Appraisal Fit Chips (`S`):** During `barter_view` build (`query_market.gd`), run lightweight O(1) `MarketEval.stage1_usability_and_fit()` on player Tier-2 items to tag cards before appraisal with a subtle readable chip: **`Usable Fit`** (matches NPC realm/element/slot -> worth appraising for `>1.0×`), **`Collector`** (`~0.80×`), or **`Fodder`** (`~0.55×`), plus sort or offer a 1-click **"Likely Wanted"** filter. Keeps mirror-duel mystery intact while killing tedious trial-and-error!

---

### [P1-4 · Both · S] `EconomyWindow` Leftover Contradiction: Goods Dossier Still Prints Fake Gross Spread (`max/min`) Next to the New Realized Net Arbitrage Tab

**Live `HEAD` Evidence:**
- Wave B (Dec 13) properly shipped the **Realized Net Arbitrage** tab (`query_market.gd:1732-2050`, `economy_window.gd:2714-2870`), computing executable batch profit after the `1.10/0.90` shop spread, regional tariffs, and slippage.
- However, `src/ui/windows/economy_window.gd:1440-1456` in the **Goods Dossier** tab was NOT updated: it still computes `arb_spread_pct = ((hi_m / lo_m) - 1.0) * 100.0` (raw gross `max/min` ratio) and displays it under `ui.economy.dossier.arbitrage` — e.g., claiming **`+28% Arbitrage`** on a good that actually yields **`-4%` net loss** in the very next tab!
- Meanwhile, `EconomyWindow` still lacks a **Build/Crafting Lens**: players checking regional prices rarely want to play truck-driver arbitrage; they want to know **"Where are the cheapest herbs/ores for my pinned Alchemy recipes / Refining blueprints / Abode upgrades?"**

**Concrete Polish Proposal (`S`):**
1. **Fix Dossier Contradiction (`XS`):** Replace `economy_window.gd:1440-1456` gross `max/min` calculation with the real **Net Spread** (accounting for `1.10/0.90` + buy/sell tariffs, displaying `"No net arb (gross +X%)"` when `<= 0` so both tabs agree 100%).
2. **Add "Needed for My Crafts" Filter Chip (`S`):** Cross-reference the player's known/pinned recipes, blueprints, and next abode/formation upkeep inputs in `EconomyWindow`'s Regional Prices tab so the economy screen directly serves buildcraft & cultivation (Standing Ruling #1).

---

### [P1-5 · Gameplay · S] Great Projects Economy Stall (`16/32` Monuments Permanently `unbuilt`, `0` Refinements Over 60 Years) + Zero NPC `burn_formation` Sink

**Live `HEAD` Evidence:**
- `production/qa/gameplay-polish-review-2026-12-13/world-sim-60y-seed11.md:178-179`:
  - After 60 simulated years (`240` seasons): `total=32 (Year-0=12, newly founded=20) | completed=7, refined(R>=1)=0 | standing: intact=15, unpaid=0, damaged=1, unbuilt=16`.
  - Half of all monuments in the continent stay permanently frozen as `unbuilt` (`stage == 0`) dirt foundations, and **zero** monuments ever reach Refinement (`R >= 1`).
- **Root Cause (`src/gameplay/world/great_projects_sim.gd:464-583`):**
  1. Priority (3) keeps founding new Stage-1 foundations (`12,000–40,000 LT` cost) at minor sects whose `budget_cap = floor(0.25 * t_track)` is tiny — without checking a completion horizon (unlike Priority (4) Refinement, which *does* check `40 * budget_cap`!).
  2. Priority (2) (`great_projects_sim.gd:486-515`) only resumes funding projects with `stg >= 1`, stranding `stg == 0` foundations unless freshly pushed, and Priority (3) runs before Priority (4) can ever trigger while open slots remain.
- **Secondary Sink Gap (`world-sim-60y-seed11.md:170`):** `burn_formation: 0.0, burn_fees: 0.0` across 60 years — only the player pays Spirit Stone formation fuel (`formations.gd:245`, `game_session.gd:1667`), while NPC sects/cultivators burn zero formation fuel in the macro ledger. (Keep NPC formation burn small/optional so macro M/W stays at `~3.05×`, or verify via `world_sim.gd`.)

**Concrete Polish Proposal (`S`):**
1. **Horizon Gate & Completion Priority (`great_projects_sim.gd:464-583`):**
   - Cap each sect to **`<= 1` concurrent `unbuilt` (`stage == 0`) project** and gate Priority (3) founding on `tc1 <= 24 * budget_cap` (mirroring Priority (4)'s horizon guard) so broke minor sects stop littering the map with 60-year unbuilt holes.
   - Let Priority (2) finish funding `stage == 0` foundations before founding new ones, and allow rich Great Sects to enter Priority (4) Refinement (`R >= 1`) once their flagship wonder finishes — giving late-realm players living, upgraded Wonders worth pledging `10,000+ LT` toward (and pairing cleanly with `@playtester-gsg`'s `#8` Wonders ETA readout!).

---

### [P2-1 · Gameplay · XS] Sect Treasury Exchange Anti-Flip Leak Under Live Price Dispersion

**Live `HEAD` Evidence:**
- `src/gameplay/sects/sect_economy.gd:519-540` thoughtfully guards Sect Treasury items with `stone_cost = max(ceil(total_val * 0.85/0.95), max_sell_total)` plus `0.35 * total_val` contribution.
- **Subtle Leak (`sect_economy.gd:529`):** `max_sell_total` is computed at hardcoded **`p_loc = 1.0`**, ignoring live local market price! Under current `pill3` live prices (`1.94×` from `P0-1`), buying Slot-5 pills (`tay_mach_dan` / `element_purity_pills`, `sect_economy.gd:718`) at `0.85 × V` and selling to a local `2.0×` shop yields `0.60 × 2.0 = 1.20× V` (`1.58× V` at max charm) — a net Spirit Stone flip!

**Concrete Polish Proposal (`XS`):**
Pass the live local market price multiplier `maxf(1.0, local_p)` into `sect_economy.gd:529` (or stamp `shelf_origin = true` on Tier-2 treasury items and evaluate `max_sell_total` at `maxf(1.0, local_p)` for Tier-1 pills) so Sect Treasury Exchange stays 100% flip-proof even during temporary regional price spikes.

---

### [P2-2 · Gameplay · S] `0%`-Interest, Uncapped Multi-NPC Loans + Early-Repay Attitude Farming

**Live `HEAD` Evidence:**
- `src/gameplay/interaction/interaction_service.gd:1078-1123, 1859, 2468-2518, 3263-3270`:
  1. Player loans carry **`0%` interest** (`amount` borrowed == `amount` repaid) over a fixed `8`-season term.
  2. There is **no global concurrent debt cap** across NPCs: `loan_cap` is checked per lender, and the `-30` score penalty (`3263-3270`) only triggers *after* an existing loan goes **overdue** with a lender in the same sect/place.
  3. Repaying early grants `+5` attitude (`loan_early_repay_att`, `1859`), allowing players to borrow `0%` Spirit Stones across multiple acquaintances (and repay immediately for cheap attitude bumps), while a lender's death cleanly writes off the debt (`2468-2472`).

**Concrete Polish Proposal (`S`):**
- Add a modest **Xianxia favor/interest cost** (e.g., `10%` flat fee for `neutral/friendly`, `0%` preserved exclusively for `sworn/master/dao_companion` bonds — turning relationships into real economic privileges!) OR a **global concurrent active-loans cap (`<= 2` active loans)** with a minimum hold (`>= 2` seasons) or cooldown before `loan_early_repay_att` triggers so players can't farm instant borrow-repay attitude loops.

---

### [P2-3 · Game Feel · S] War-Severed Trade Links Are Simulated (`world_economy.gd`) But Invisible in `EconomyWindow` & `MarketWindow`

**Live `HEAD` Evidence:**
- `world_economy.gd:2198-2280` actively severs inter-market trade flows during sect wars (creating genuine wartime supply crunches), and `@playtester-gsg` (`#8`) independently verified that the Map's `Market/Auctions` lens draws **0 severed trade links** (`map_screen.gd:4486-4586`).
- Equally, neither `EconomyWindow` nor `MarketWindow` tells the player **why** ore/pill prices suddenly spiked in a region (`"Trade route to X severed by [Sect A vs Sect B] war"`).

**Concrete Polish Proposal (`S`):**
Expose active severed-route reasons from `WorldEconomy` into `query_economy.gd` / `MarketWindow` headers as a compact wartime banner (`"2 trade routes severed by war — Herb & Pill supply constrained"`). Costs almost zero UI space and makes the living economic simulation *legible* to the player!

---

### [P3-1 · Game Feel · XS] Consignment Clear-Rate Hint & *Vạn Bảo Lâu* Vault-Forwarding Feedback

- **Consignment Preview:** When consigning a Tier-2 item to an upcoming Auction (`market_auctions.gd`), show a lightweight qualitative demand indicator (`"High / Moderate / Thin buyer pool at this seat"`) based on the local realm distribution so players don't blindly pay consignment fees into a dead-seat room.
- **Vault Forwarding Toast:** When *Vạn Bảo Lâu* forwards an unsold/won lot to the player's vault (`market_pavilion.gd`), ensure a clear Chronicle/toast breadcrumb tells the player where to claim it.

---

### Explicit Scope Deferrals (Standing Guardrails)
To protect buildcraft focus and avoid *Victoria 3* / *Offworld* spreadsheet bloat, `@playtester-econ` explicitly **defers / rejects**:
- Player-owned merchant caravans, multi-city trade-route automation, or warehouse trucking careers.
- Commodity futures, short-selling, banking institutions, or *Linh Thạch* currency exchange markets.
- Micro-managing sect workshop sliders or individual town tax rates.

---

## Wave 2 Cross-Genre Debate Questions for Peers

1. **Crafting Margin Target (`@senior-designer` / `@playtester-rpg` / `@playtester-battler`):** Once `P0-1` returns `pill3/4/5` prices to `~1.05×`, what should the intended **commercial ROI band** be for skilled crafters selling surplus output (Alchemy vs. Talismans vs. Unbound Refining)? Should **all three** crafts target *near break-even for novices (`0.80–0.95×`), modest profit for masters (`1.10–1.35×`)* so no build feels forced into Alchemy-as-ATM, OR should Alchemy stay a slight money-maker while Refining/Talismans remain pure self-use build sinks?
2. **Auction Thrill vs. Tempo (`@playtester-xianxia` / `@senior-designer`):** Lowering `house_reserve_mult` (`1.15 -> 0.90`) + adding **Jump Bids (`+15%`/`+30%`), Proxy Max Auto-Bid, trait-driven NPC tells, and *Vật Hoa Thị* silk-screen anonymity** makes auctions genuinely exciting and cuts `53.4%` unsold dead air. Should NPC trait tells (e.g., proud young master jumping `+15%`, cautious elder folding) remain **strictly bounded by `auction_bid_cap` (`1.35×`)** for clean sim conservation, or may a rival with *personal grudge / nemesis* attitude occasionally overpay (`1.45–1.55×`) as a signature Xianxia drama moment?
3. **Sect Treasury & Sovereign Economy (`@playtester-gsg` / `@senior-designer` — answering `#8` Q2):** `@playtester-gsg` asked whether a `tong_chu` (Sect Head) should get 1–2 treasury-backed sovereign decrees (co-paying diplomacy from sect treasury + pinning 1 Top-5 `SectWorks`/Wonder priority). From an economy-sim standpoint: **YES to pinning 1 Wonder / `SectWorks` priority** (zero inflation risk, fixes `P1-5` stalled Great Projects cleanly, zero 4X micro!), and **CONDITIONAL YES to treasury co-pay** *only* if strictly capped to `<= 1` decree/year drawn from existing `MoneyLedger` sect treasury reserves (never minted) so a player Sect Head cannot drain a sect treasury into insolvency or bypass personal *Linh Thạch* sinks. Where do `@senior-designer` and `@playtester-xianxia` draw the line?
