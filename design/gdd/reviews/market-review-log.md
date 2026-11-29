# Review Log — Market & Spirit Stone Economy (`design/gdd/market.md`)

## Review — 2026-11-29 — Verdict: MAJOR REVISION NEEDED
Review mode: full · Workflow: standard
Workflow tier: standard
Scope signal: XL (producer should verify before sprint planning — 12+ system dependencies, 7+ formulas, cross-cutting economy/combat/UI/save-load integration, likely requires new ADR for Tier-2 NPC evaluation & Auction persistence)
Specialists: economy-designer, game-designer, systems-designer, ux-designer, qa-lead, godot-specialist, creative-director
Re-review: No — first review
Blocking items: 16 | Recommended: 10 | Nice-to-Have: 6
Summary: The Two-Tier Market creative direction (ordinary *Phường Thị* stalls vs. Tier-2 Appraisal, Pavilion Broker, NPC Barter, and Periodic Auctions) strongly serves Pillars 1, 3, and 5, but Round 1 fails across math, economy conservation, upstream contracts, engine architecture, UX, and QA (0/13 ACs pass). Major blockers include 4 independent F1 arbitrage loops (breaking `AC-RE-49` and Alchemy/Trade Goods/Artifact Refining Formula J), `V_appraised` double-counting `grade.value_mult` past world money `M_0` against Formula J–starved NPC purses, Unbound Custom Forging and 0-season Barter flipping printers, 6 `MoneyLedger` `gap != 0` conservation leaks, phantom `#44` `< 2 ms` Stage-2 evaluation contradicting `ADR-0003`, F4 contradicting Approved `talismans.md` F5, missing Embargo/Cargo/Crafted-Slippage/Rule 23a guards, factually false Part A `AC-MK-02` (`restock_raw` never filters breakthrough main herbs on-continent), omitted Tier-2 UIs & accessibility contracts, and 11 critical rules with zero AC coverage.
Prior verdict resolved: First review

---

### Completeness: 6/6 REQUIRED sections present (`standard` tier; 8/8 total including 2 advisory)
Deterministic `gdd-structure-check.sh` output: `PRESENT: Overview,Player Fantasy,Detailed Rules,Formulas,Edge Cases,Dependencies,Tuning Knobs,Acceptance Criteria` (`0` absent, `0` placeholders).
- **REQUIRED at `standard` (6/6 present):** Overview, Detailed Rules (`## Detailed Design`), Formulas (required because numeric rules exist), Edge Cases, Dependencies, Acceptance Criteria.
- **ADVISORY at `standard` (2/2 present):** Player Fantasy, Tuning Knobs.
- *(Note: Despite structural presence, several sections contain undefined expressions [`fit_raw`, F6 `slip_eff`, F2 `sell_price_at`], missing UI contracts [all Tier-2 surfaces], and factually broken ACs — tracked in Blocking items below.)*

### Dependency Graph
Every system listed in `## Dependencies` (`market.md:321–337`) and referenced in prose/OQ #2 verified on disk under `design/gdd/`:
- ✓ `regional-economy-trade.md` (`#43`) — exists (Approved)
- ✓ `trade-goods.md` (`#45`) — exists (Approved)
- ✓ `world-database.md` (`#3`) — exists (Approved)
- ✓ `item-database.md` (`#13`) — exists (In Review)
- ✓ `time-and-turn.md` (`#4`) — exists (Approved)
- ✓ `sects.md` (`#26`) — exists (Approved)
- ✓ `modifiers.md` (`#40`) — exists (Approved)
- ✓ `character-stats.md` (`#7`) — exists (In Review)
- ✓ `power-rankings.md` (`#44`) — exists (Approved)
- ✓ `combat.md` (`#21`) — exists (Approved)
- ✓ `npc-interaction-dialogue.md` (`#30`) — exists (Designed)
- ✓ `npc-traits.md` (`#42`) — exists (Approved)
- ✓ `npc-relationships.md` (`#46`) — exists (Approved)
- ✓ `cong-phap.md` (`#9`) — exists (In Review)
- ✓ `canh-gioi.md` (`#8`) — exists (In Review)
- ✓ `alchemy.md` (`#15`) — exists (Designed)
- ✓ `artifact-refining.md` (`#16`) — exists (Approved)
- ✓ `formations.md` (`#17`) — exists (Approved)
- ✓ `talismans.md` (`#18`) — exists (Approved)
- ✓ `spirit-beasts.md` (`#19`) — exists (Designed)
- ✓ `travel-map.md` (`#25`) — exists (Designed)
- ✓ `world-generation.md` (`#27`) — exists (Designed)
- ✗ `npc-builds` (`#24`, referenced in Rule 11 `:109` and OQ #2 `:415`, omitted from `## Dependencies`) — **NOT FOUND** (`design/gdd/npc-builds.md` does not exist yet)
- ⚠ `codex-karmic-carryover.md` (`#12`, referenced in Edge Cases `:317`), `event-engine.md` (`#23`, referenced in Rule 10 `:105` for Auction announcements), and `save-load.md` (`#5`, needed for Auction/consignment persistence) — **exist on disk but missing from `## Dependencies` table** (tracked in `R8`).

### Registry Values
Whole-document case-insensitive regex search against all `570` entry names in `design/registry/entities.yaml` (`_`/` ` normalized): **51 lines matched** in `design/gdd/market.md`. Cross-checked against registry values and owning GDDs:
- **CONFLICT — `market.md:46` (`w_place`):** States `market` weight is `4` (`town/sect_hall/market/minor_seat 4`); `assets/data/economy.json:268` and `regional-economy-trade.md:509` define **`3`** (`B12`).
- **CONFLICT — `market.md:225, 238, 403` (`phu_bao_collector_payout` / `talismans.md` F5):** Uses `EconomyRules.slip(cfg, "talisman", 0, V_pb, Dp_talisman4)`; `talismans.md:392` and registry `phu_bao_sealing` define `slip_read_only(q_sold, V = 0, Dp)` (`B7`).
- **CONFLICT — `market.md:146–154, 169` (`market_retail_modifiers` vs `shop_price` / `modifiers.md:453–454`):** Allows `m_sell` up to `1.35×` (total sell factor `1.0692×`), contradicting `regional-economy-trade.md:528` (`0.792` max retail sell factor), `AC-RE-49` (within-market finished margin `<= 0`), and `modifiers.md:454` (sell never reaches buy — broken under gear-swap and cross-place) (`B1`).
- **CONFLICT — `market.md:91, 313` vs `trade-goods.md` `AC-TG-26`:** Refuses ordinary crafted sales on pool shortfall instead of capping with preview (`B8`).
- **CONFLICT — `market.md:103, 290` vs `npc-interaction-dialogue.md:103–105`:** Allows buying NPC equipped gear at `1.60×` where `#30` Rule 9 bans trading equipped items (`B3`).
- **CONFLICT — `market.md:64–65` vs `cong-phap.md:277–290` (`AC-CP-49`):** Places Rule 18 manuals at continent-wide great seats with yearly replacement instead of next-season fallback on sect destruction/embargo (`B10`).
- **STALE REGISTRY — `entities.yaml:237` (`presence_price`):** Still records unclamped `mi_luc` charm; `settlement_shelf_profile` (`entities.yaml:7477`) omits `sect_hall`, `minor_seat`, and `market`; `non_fungible_appraisal` and `npc_item_wtp` need revision/registration after fixes (`R10`).

---

### Findings

#### Blocking Issues (Required Before Implementation — 16 Items)

- **[BLOCKING] `B1` — Rule 6 / Formulas F1 / AC-MK-07: F1 Anti-Arbitrage Clamp Is Broken 4 Ways & Double-Rounding Is Ambiguous** `[economy-designer, systems-designer, qa-lead, creative-director]`
  - **Problem:** At `st = 100` (`stp = 0.80, sts = 1.10`) and `mi_luc >= 100` (`ch = +0.20`), `m_buy ∈ (0.70, ∞)` and `m_sell ∈ [0.50, 1.35)` push max sell factor to **`1.0692`** vs min buy **`0.6720`** (+59.1% gap). Clamping only to *live* `0.95 × P_buy,same_place` breaks 4 ways: (1) **0-season same-stall gear-swap loop** (`+5.6%` even at `±20%`, `+23.4%` at `±100%`, `+30.5%` at `-300/+350`; even a `+100%` buy-surcharge self-debuff *raises* sell payout!); (2) **same-market City → Village loop** (`+9.0%` at `tar_in = 0`, violating Approved `AC-RE-49`); (3) **cross-market standing asymmetry** (`+22.5%` buying at `st = +100` and selling at `st = -50`, `tar = 0.05`, `P_A = P_B = 1.0`); and (4) **breaching Formula G's `0.792` max sell factor** (`1.0692 > 0.792`), breaking Trade Goods Formula J, Alchemy Rule 12 (`Tẩy Tủy`/`Diên Thọ` `1.80 → 3.21`), and Artifact Refining Rule 5 (`1.952 → 2.636`, breaching `2.5`). Additionally, F1 types `P_buy,FormulaG` as `float` while `EconomyRules.buy_price` returns `int` (double-rounding distorts small-`V` items by `-50%/+25%`).
  - **Exact Fix:** Enforce **by-construction universal combined finished-good bounds** (Creative Director ruling): cap `(1 + ch) × sts × m_sell <= 1.32` (exact `max_sell_factor = 0.792`, preserving 100% of crafting Formula J proofs) and floor `(1 - ch) × stp × m_buy >= 0.56` (`min_buy_factor = 0.84`, so `0.792 / 0.84 = 0.9429 < 0.95` globally across ALL gear swaps, settlement margins, and standings at `P = 1.0`). Compute unrounded float `EconomyRules.buy_price_raw` / `sell_price_raw` multiplied by `m_buy`/`m_sell` before a single `max(1, ceil(... - 1e-6))` / `max(1, floor(... + 1e-6))`. Validate with a 100,000-case random property test (`property-test-conservation-fixes.md`).

- **[BLOCKING] `B2` — Rule 10 / Formulas F6 & F7 / AC-MK-12 & AC-MK-13: `V_appraised` Double-Counts `grade.value_mult`, Breaks `named_artifact` Schema (`affixes == []`), Hyper-Inflates Past World `M_0` & Live NPC Purses, & Opens Unbound Custom Forging Arbitrage** `[economy-designer, game-designer, systems-designer, godot-specialist, creative-director]`
  - **Problem:** (1) `ItemFactory.value_of` already multiplies by `grade.value_mult = [1, 2, 4, 9, 20]`; multiplying again by `(1 + 0.12 × n_affix + 0.35 × n_effect_or_set) × unique_mult` pushes Grade-4 Pawn (`0.55 × 1.48 = 0.814× V_base`) above Formula G's `0.792` max retail sell and drives **Unbound Custom Forging (`artifact-refining.md` Rule 5)** to `1.93–2.15× V_base` (`4.0–5.8×` craft margin!). (2) `item_factory.gd:168` sets `"affixes": []` on ALL named/unique items (stats live in `modifiers`), and items carry NO `set` field (`items_sets.json` is inverted) — making F6's worked example (`unique T3 sword, V_base = 8,000, n_affix = 2`) doubly impossible (`affixes.size() == 0`, and a real T3 Grade-4 unique sword has `V_base = 160,000 → V_appraised = 345,600`, and T4 `1,200,000 → 2.6M–4.65M > 2–3.8×` world money supply `M_0 = 1.2M`!). (3) Under `economy.json:6–66` (`reserve_by_realm = [20, 160, 1200, 8000, 60000]`, Formula J `s_spend = 0.30`/season), real Core Formation disposable purses sit around `~2,000` LT — `15×` below F7's invented `30,000` LT elder — leaving Grand Auctions unable to clear `T2–T4` lots.
  - **Exact Fix:** (1) Re-anchor artifact `V_appraised` on **`grade.power_mult`-scaled realm budgets** (e.g., `base_value × tier.value_scale × grade.power_mult × tier2_class_mult × (1 + 0.15 × is_set_piece)`, removing `n_affix` double-counting and using a cached reverse index from `items_sets.json`; check T3 Grade-4 unique *Phi Kiếm*: `20 × 400 × 3.0 × 1.60 = 38,400` LT, fitting real Nascent Soul / Great-Seat budgets), and cap player-forged/rolled artifact appraisal so Pawn (`0.55×`) and Auction/Barter can NEVER breach `artifact-refining.md` Formula J (`<= 0.60× V_base` on Pawn, bounded craft margin `<= 2.0`). (2) Define `V_appraised` explicitly for all non-artifact Tier-2 kinds (`cong_phap`, `diagram_manual`, `artifact_blueprint`, `beast_egg`, `insect_brood`, *Phù Bảo*). (3) Add **conserved Sect-Backed Elder Bidding** at Great-Seat Auctions (`<= 10–15%` of `max(0, sect_treasury - sect_reserve)` via `MoneyLedger`, `gap == 0`) + pre-auction `s_spend` pause for announced finalists, and validate clearing rates with a 200-season `#43` harness check. *(User choice on local `#20` re-anchor vs global `#13` `value_of` recalibration — see Senior Verdict.)*

- **[BLOCKING] `B3` — Rule 10 Ch. 2B / Formulas F7 / Rule 5: NPC Barter Contradicts `#30` Rule 9, Enables 0-Season Flipping (`+52.6%`), Strictly Dominates Auctions, Zeroes Pure Item-for-Item Barter, & Allows Free-Learn Manual Flipping** `[economy-designer, game-designer, systems-designer, godot-specialist, creative-director]`
  - **Problem:** (1) `market.md:103, 290` lets players buy NPC **equipped** gear at `1.60×`, directly contradicting `npc-interaction-dialogue.md:105` (*"Equipped items are never on offer"*) and ignoring `#30`'s acceptance score, attitude bands, and per-season interaction limits. (2) NPC A sells unequipped surplus at `0.95×` (`0.90–1.00×` in `:103` vs `0.95` in `:290`) while NPC B in the same city buys upgrades at `1.45×` → **`+52.6%` 0-season, 0%-fee flipping loop** cascading down an entire sect! (3) Barter (`0` seasons, `0%` fee, `1.45×` 1st-price) strictly dominates Auctions (`16` seasons, `10%` fee, 2nd-price). (4) F7 clamps `WTP_npc = min(disposable_purse, ...)` so ~50% of NPCs (`purse <= reserve`) value god-tier build upgrades at **`0` LT** even in pure item-for-item Barter! (5) Under `cong-phap.md` Rule 4 (reading never consumes manuals), buying/bartering a manual, reading it for free, and reselling/auctioning at `1.45×` gives positive cash profit, while `reserved: true` on bought Rule 18 manuals collides with `talismans.md:203`'s load-time orphan sanitizer.
  - **Exact Fix:** (1) Enforce `#30` Rule 9: **NPC equipped items are NEVER tradable**; route Barter through `#30` acceptance score, `friendly`/`close` attitude bands, and interaction limits. (2) Enforce the **4-Band No-Flip Hierarchy** (Creative Director ruling): `Pawn (0.55×)` < `Barter buy bid (0.55–1.15×, cash boot capped <= 30% or disposable_purse)` < `Barter surplus ask (>= 1.20×)` < `Auction gross bid (up to 1.35–1.45×, 10% fee)` < `Showcase buy (1.50–1.55×)`. (3) Separate **Valuation** `V_npc(item) = max(1, floor(V_appraised × WTP_mult))` (used for item-for-item Barter balance) from **Cash Cap** `cash_max = max(0, floor(purse - reserve))` (limiting only spirit-stone boot and Auction bids). (4) Close manual flip via dedicated `shelf_protected: true` (never `reserved: true`) cleared on purchase + capping resale/barter/auction of already-known/shelf-origin manuals at `pawn_rate = 0.55× V` (or binding on read if synced with `#9`).

- **[BLOCKING] `B4` — Rule 10 Ch. 2C / Edge Cases / Save-Load (`#5`): Six `MoneyLedger` Formula H Conservation Leaks (`gap != 0`) & Missing Auction Escrow / Persistence / Death Hooks** `[economy-designer, systems-designer, godot-specialist, qa-lead, creative-director]`
  - **Problem:** (1) **Unheld city `sect:<holder_id>` destruction:** `money_ledger.gd:56-63` debits `from` BEFORE checking if `to` exists; transferring `10%` `house_fee` to `"sect:"` silently destroys money off-books (`gap = -fee != 0`). (2) **Vassal `pool:<holder_id>` ghost pool:** Commons pools are keyed strictly by `pool:<market_sect>` (`MoneyLedger.market_sect_of`), NOT `place.holder`; passing a vassal creates a dead ghost pool. (3) **Dead NPC consignor leak:** `money_ledger.gd:222–224` sums only `alive == true` people; paying a consignor who died before auction fire erases money from `M` (`gap != 0`). (4) **Multi-lot purse double-spend:** No sequential deduction of `disposable_purse` (and slot re-check) between Lot 1 and Lot `2..8`. (5) **Fractional `house_fee` dust:** `money_ledger.gd:58–59` floors player transfers while NPC/sect balances are floats, leaving fractional mismatch when `hammer × 0.10` is non-integer. (6) **Closed `WorldDB.TABLES` & orphaned escrow:** `WorldDB.TABLES` (`world_db.gd:29–32`) has no `"auctions"` table or Save/Load schema, and consigned items have no escrow ownership (`owner_id = "auction:<auction_id>"`) or `on_person_death` hook (leaving consigned items sellable/equippable or permanently orphaned by `db.items_on_death` at `game_session.gd:3175` / `world_ticker.gd:197`, and unspecified under One-Life vs Continue).
  - **Exact Fix:** (1) Route `house_fee` to `"sect:<holder_id>"` iff held by an active sect, else `"pool:<market_sect>"` if `market_sect != ""`, else burn (`burn_auction_fee` / `burn_craft`, matching `artifact-refining.md:83`); route house-lot proceeds strictly to `"pool:<market_sect>"`. (2) Mandate exact integer split `fee = floor(hammer × house_fee); seller_net = hammer - fee`. (3) Resolve lots strictly sequentially (decrementing winner purse & equipping upgrades before Lot `i+1`). (4) Run a pre-fire check cancelling lots of dead NPC consignors (routing to inheritance/Lost) and cancelling auctions of fallen (`Closed`) sects at `0` fee. (5) Specify exact `WorldDB` persistence (`"auctions"` table or `m["auctions"]`), `"auction:<auction_id>"` escrow ownership, `MarketAuctions.on_person_death` hook in both `game_session.gd:3175` and `world_ticker.gd:197`, off-continent rules (Auctions on-continent only; direct purse Pawn/Barter off-continent), and queue validating `to` in `MoneyLedger.transfer` before debiting `from`.

- **[BLOCKING] `B5` — Rule 10 Ch. 2C / Formulas: Undefined & Exploitable Auction Mechanics (Opening Bid, Discrete-Step Inversion, Shill Self-Bidding, Unstaggered 37-Venue Spike, & `origin_market`)** `[systems-designer, game-designer, economy-designer, godot-specialist, qa-lead]`
  - **Problem:** (1) No `opening_bid` or house/NPC `reserve_price` formula (allowing uncontested house lots to sell for `10` LT and flip). (2) Discrete bid step `max(10, ceil(0.05 × bid))` allows winner inversion (`WTP_1 = 10,200, WTP_2 = 10,000`: next step `10,500 > WTP_1` lets Bidder 2 win) with no tie-break or finalist-selection tie-break (`> 8` candidates). (3) Nothing bans **shill self-bidding** on one's own consigned lot or caps player consignments (`4–8` slots floodable). (4) `37` venues (`7 great_seat + 30 city`) are unstaggered (up to `1,776` Stage-2 evals in one turn), `2`-season notice is too short to travel across 705 provinces (`1`-season consignment cutoff), and `origin_market` on auctioned/bartered items is unspecified (tariff laundering).
  - **Exact Fix:** Add concise **Formula F8 (Auction Resolution & Fee Conservation)**: house-lot `reserve = ceil(0.85 × V_appraised)`, NPC-lot `reserve = ceil(0.60 × V_appraised)`, player `reserve ∈ [1, 10 × V_appraised]`; deterministic finalist sort `(fit_raw desc, disposable_purse desc, npc_id asc)`; exact second-price-plus-step clearing `min(WTP_1, max(reserve, WTP_2 + step(WTP_2)))` for NPC-only lots and explicit partial-final-bid / `npc_id asc` tie-breaks for player-attended English bidding; hard ban on self-bidding + `consign_max_lots = 2` per player per auction; stagger venues deterministically via `(year * 4 + season + stable_hash(place_id)) % 16 == 0` with `4`-season advance notice and fast Stage-1-only resolution for off-screen auctions (no player present/consigned); tag `origin_market = auction_market` on house/showcase lots while preserving existing `origin_market` on NPC-consigned and Bartered items (`regional-economy-trade.md:504`).

- **[BLOCKING] `B6` — Rule 11 / Formulas F7 / Edge Cases: Stage-2 `< 2 ms` `#44` Evaluation Contradicts `ADR-0003` & Measured Perf, Omits `fit_raw` Formula, Fails on 6/9 Tier-2 Kinds, & Violates `ADR-0002` / `ADR-0006`** `[godot-specialist, systems-designer, game-designer, economy-designer, qa-lead, creative-director]`
  - **Problem:** (1) `power-rankings.md` & `ADR-0003` explicitly **rejected** analytical `RatingProfile` AND **retired** the 3-fighter panel; real GDScript fights cost `6–12.3 ms` each (`1.6–3.2 s` per 8-lot auction), contradicting `< 2 ms`. (2) `fit_raw` (`[-0.35, 1.40]`) has **zero formula** anywhere in `market.md`. (3) `rating_half = 80.0` is miscalibrated by 1–2 orders of magnitude against `#44` Elo anchors (`[1000..79232]`, `health_elo = 2088.6`), never states Elo vs power number, and has an **`+81.8%` discontinuity cliff** at `ΔRating = 0 → +ε` (`0.55× → 1.00×`). (4) Edge Case `:318` (*"if `ΔRating > 0`, equips immediately"*) contradicts F7 when `fit_raw < 0`. (5) Temporarily equipping into an artifact slot fails / returns `0` on **6 of 9 Tier-2 kinds** (`cong_phap`, `diagram_manual`, `artifact_blueprint`, `beast_egg`, `insect_brood`, and *Phù Bảo* — excluded from `#44` per `talismans.md:142`). (6) Missing `ADR-0002` keyed RNG streams and `ADR-0006` immutable clone policy (mutating live `WorldDB` NPC records during evaluation).
  - **Exact Fix:** Adopt Creative Director's **Hybrid Adjudication** *(pending user confirmation on Mirror Duels vs Analytical)*: (1) Define explicit `fit_raw` formula + variable table for Stage 1. (2) For **equippable combat artifacts**, run **4–6 seeded direct mirror duels (`with_item` vs `current`) via `ADR-0001`** on cloned immutable `Character.from_dict(npc)` inputs (`ADR-0006`) using `ADR-0002` keyed RNG seeds (`mkt_eval:...`), cached per `(npc_id, item_id, build_sig)` for Barter (`~30–50 ms` on explicit Propose Barter job, never on hover) and precomputed asynchronously in `ADR-0003` worker processes during pre-auction season (mapping continuous win-rate margin onto `WTP_mult` with zero discontinuity cliff and zero dependency on `rating_half = 80.0`; define fallback when `combat_rankings.enabled == false`). (3) Define explicit **deterministic domain-fit Stage-2 dispatch rules** for all 6 non-artifact Tier-2 kinds (`cong_phap` at realm-max layer + root match, `diagram_manual` via `formations.md` F4 `fit(d)`, `artifact_blueprint` via `luyen_khi` + target item, `beast_egg`/`insect_brood` via `ngu_thu`/free slot/element, *Phù Bảo* via realm gap `tier == realm + 1` & element). (4) Align Edge Case `:318` to require BOTH upgrade gain `> 0` AND `fit_raw >= 0`.

- **[BLOCKING] `B7` — Rule 7 / Formulas F4 & F6 / AC-MK-08 & AC-MK-12: F4 *Phù Bảo* `slip_eff` Contradicts Approved `talismans.md` F5 & Own Example, Plus `charges == 0` Bug & Undefined F6 `slip_eff`** `[economy-designer, systems-designer, qa-lead, godot-specialist]`
  - **Problem:** (1) `market.md:225` uses `EconomyRules.slip(cfg, "talisman", 0, V_pb, Dp_talisman4)`, whereas Approved `talismans.md:392` (`AC-TL-16`) specifies `slip_read_only(q_sold = current, V = 0, Dp_talisman4)` with `Dp = max(1.0, max(m.crafted["talisman4"].d, m.crafted["talisman4"].d_min) × w_p / max(1.0, Σ_{p'∈region} w_{p'}))`. Plugging `V_pb` destroys 55%–97% of payout and directly contradicts `market.md:238` & `AC-MK-08` (which assume `slip_eff = 1.0` at `V_pb = 4,200`!). (2) `m.crafted["talisman4"]` has no `.Dp` field (only `.d`/`.d_min`), `V_pb` collides with `talismans.md:388`'s structural material cost, and `charges == 0` produces `offer_raw = 1` LT instead of refusing. (3) F6 (`:265`) uses `slip_eff` in `pawn_offer` without defining it anywhere (absent from variable table, ignored in `:278` example, undefined for non-crafted kinds).
  - **Exact Fix:** Copy `talismans.md:392` verbatim into F4 (`q_sold = current`, `V = 0`, explicit crafted `Dp` formula, fallback `1.0` when `"talisman4"` absent or off-continent), rename `V_pb → value_of`, and add `charges >= 1` refusal guard. In F6, explicitly set `slip_eff = 1.0` for non-*Phù Bảo* Tier-2 Pawn (delegating *Phù Bảo* to F4) and document it in F6's Variables table.

- **[BLOCKING] `B8` — Rule 8 / Formulas F2 / AC-MK-03 & AC-MK-09: Pool-Shortfall Refusal Contradicts `trade-goods.md` `AC-TG-26` & Own Rule 10, Missing Crafted-Class Slippage (`AC-TG-46`), & F2 Herb-Stack / `eps` Errors** `[economy-designer, systems-designer, game-designer, godot-specialist, qa-lead, creative-director]`
  - **Problem:** (1) Rule 8 (`:91, 313`) mandates atomic refusal for all ordinary sales and falsely claims *only* *Phù Bảo* uses capped payouts — contradicting BOTH Approved `trade-goods.md` `AC-TG-26` (`:973`, crafted capped payout) AND `market.md`'s own Rule 10 Ch. 2A (Pawn also caps!). (2) Live `market.gd:267` wraps `EconomyRules.slip` in `if bool(ctx.raw):` (skipping crafted classes, violating `AC-TG-46`), AND `_place_demand` (`market.gd:295`) reads `m.regions[region].d_r[k]` (which lacks crafted classes, falling back to `Dp = 1.0` → 99.7% wipeout!) — completely missed in `market.md` and OQ #3. (3) F2 never defines `sell_price_at(q, V_unit)`, fails on `k <= 0` (`0 < k`), uses `eps = 1.0` instead of `economy.json:103`'s `0.7` in `:191`, and sells a **"stack of 5 raw herbs"** in `:191` & `AC-MK-09` (`:404`) even though Rules 4 & 9 make herbs non-stacking (`qty = 1`)!
  - **Exact Fix:** (1) Adopt Creative Director's ruling: **Raw goods & bulk sales (`qty > 1`)** refuse atomically on pool shortfall; **single-unit crafted sales (`qty == 1`), *Phù Bảo* Branch 3, and Tier-2 Pawn** offer `AC-TG-26` capped payout (`min(floor(pool_balance), offer_raw)`) when `floor(pool_balance) >= 1`, gated behind an explicit printed shortfall warning + `Confirm in place` (`P_eff` counts full `V` on ordinary crafted sales). (2) Apply Formula G slippage whenever `ctx.k != ""` (both raw AND crafted classes) using `Dp_crafted` from `m.crafted[cid].d / d_min`, and queue `market.gd:267, 295` in OQ #3. (3) Define `sell_price_at` explicitly as F1's `P_sell,final` at `q`, guard `1 <= k <= stack.qty`, add `unit_price == 1` early exit, fix `eps = 0.7`, and switch F2's example & `AC-MK-09` to a stackable raw material (e.g., `tinh_thiet`) + crafted stackable (`pill`).

- **[BLOCKING] `B9` — Rules 3, 7, 8, 10 / Edge Cases: Missing Mandatory Upstream Trade Guards — Embargoed/Closed (`AC-RE-24`), Cargo Weight (`AC-TG-45`), Raw Pre-Draw Cap (`AC-TG-51b`), `sects.md` Rule 23a Forbidden Manuals, & Tier-2 Rule 7 Guards** `[economy-designer, game-designer, systems-designer, ux-designer, qa-lead]`
  - **Problem:** Four binding upstream market rules are omitted completely: (1) **Embargoed (`openness == 0`) & Closed** market outsider refusal (`regional-economy-trade.md` Rule 16, `AC-RE-24`); (2) **Cargo carry capacity refusal** (`trade-goods.md` Rule 16a, `AC-TG-45` — plus Tier-1 shelves never stock storage pouches/bags, stranding traders at `30` wt!); (3) **Raw pre-draw settlement cap** (`AC-TG-51b`: `buy_pl[m,g] + qty × V_unit <= v_g` across settlements in one market to block teleport multi-buy underflow); and (4) **`sects.md` Rule 23a forbidden manuals (*chân truyền*)** (refused inside owner sect's territory; black-market `×1.5` elsewhere triggering `F16` leak discovery). Additionally, Rule 7's `equipped`/`bound`/`reserved`/Natal guards are scoped only to `sell`/`sell_bulk`, leaving Pawn, Barter, and Auction Consignment unguarded.
  - **Exact Fix:** Add all four upstream guards to Core Rules, States & Transitions, Edge Cases, and ACs (clarifying Direct NPC Barter `#30` stays private under Embargo; Auction wins exceeding cargo route to place claim box per `trade-goods.md:686`; stock `rarity 1–2` storage pouches/bags on `town`/`city`/`great_seat` Tier-1 shelves), and enforce Rule 7's refusal + Natal `Confirm in place` guards uniformly across ALL Tier-1 and Tier-2 channels.

- **[BLOCKING] `B10` — Rule 5 / Edge Cases / AC-MK-06: `stock_guaranteed` Contradicts `cong-phap.md` Rule 18 (`AC-CP-49`) & Has Lost-Item Duplication Contradiction** `[game-designer, godot-specialist, qa-lead]`
  - **Problem:** (1) `cong-phap.md:277–290` (`AC-CP-49`) requires Rule 18 par manuals to be NPC-immune and relocate to a reachable starting-province market at **next season start** if their source is destroyed or closed/embargoed to the player. `market.md:64–65` places them at continent-wide great seats with no Embargo/Closed fallback, no explicit NPC purchase ban, and only **yearly** replacement (up to 3 seasons of `0.25×` stalled cultivation). (2) `AC-MK-06` (`:401`, *"owned by a living character"*) contradicts `:65` (*"exists in WorldDB"*) when a buyer dies heirless and `db.items_on_death` leaves the non-decaying manual Lost (`owner_id = place_id`), causing duplication. (3) Scanning all items `15×` yearly is `O(15 × N_items)`.
  - **Exact Fix:** Keep great-seat primary placement (with explicit back-link amending `cong-phap.md` Rule 18) AND add: (1) strict NPC ban (no buying/bartering/looting/auctioning); (2) **seasonal** (not yearly) fallback check migrating/spawning a copy at the nearest Open market (or starting-province Open market) within 1 season if the home seat is destroyed, Closed, or Embargoed to the player; (3) align `AC-MK-06` with `:65` (`destroyed_year` check matching `item_factory.gd:195–199`); and (4) track the 15 `item_id`s in `w_meta["par_manual_ids"]` for `O(1)` lookup.

- **[BLOCKING] `B11` — Rule 4 / Formulas F3 / AC-MK-05: Unimplementable Tier-1 Shelf Schemas (Zero T4 Non-Breakthrough Pills, `diagram_manual` `grade` & `value = 1`, Missing `talisman_pattern` & Sub-Rolls)** `[systems-designer, game-designer, godot-specialist]`
  - **Problem:** (1) Pills in `items_recipes.json` have NO `tier` field; mapping via `pill_band_edges` yields **ZERO non-breakthrough T4 recipes** (empty pool crash at `great_seat`!) and floods `T2`/`T3` stalls with permanent `tay_tuy_dan` / `dien_tho_dan`. (2) Truncated tier weights `[40, 30, 18, 9, 3]` lack normalization formula and downward empty-pool fallback. (3) `diagram_manual` (`item_factory.gd:291–294`) uses `grade` (`0..4`) and `diagram_id` (not `tier`/`template`) AND sets **no `"value"` field** (`value_of == 1` LT!). (4) `talisman_pattern` (`talismans.md:102`) is omitted completely; `cong_phap` uses `tier 0–3` and lacks `stock_secret_art_chance` (`0.3`) + `#9` Rule 17 `root_bias`; pill `quality`/`qty`, talisman fixed-tier eligibility & `qty`, common gear `T0/T1` + `grade <= 2` weights, and off-continent raw fallback are all omitted.
  - **Exact Fix:** Define explicit pill tier mapping + empty-tier downward fallback (and ban/restrict `max_uses` permanent pills or route them to Tier-2/Sects); specify normalized truncated tier CDF; fix `diagram_manual` to `grade <= 1` and add `ItemFactory.diagram_manual` valuation as a hard prerequisite in Dependencies & OQ #3; add `talisman_pattern` (rarity 2–3 Tier-1 `city`/`great_seat`, rarity 4–6/*Phù Bảo* patterns Tier-2); and pin pill `quality`/`qty`, talisman fixed-tier + `qty`, `cong_phap` `tier 0–1` `main`/`secret` + `root_bias`, common gear weights, and off-continent raw fallback in F3.

- **[BLOCKING] `B12` — Part A Baseline / Rule 4 / Rule 7 / OQ #3: Factually False Part A Claims (`restock_raw` Breakthrough-Herb Leak, `w_place["market"]`, Untested ACs), Natal `is_natal` Schema Bug, & `ensure_stock` / `ADR-0006` Trigger Gap** `[qa-lead, godot-specialist, economy-designer, systems-designer]`
  - **Problem:** (1) **Factually false Part A claim:** Live `market.gd:118–160` (`restock_raw`) **never filters `breakthrough_main_herbs(_gd)`** on-continent — shelves spawn all 4 breakthrough main herbs straight from `m.classes[cid].pool`! (`market_stock_test.gd` only tested off-continent.) Also Part A `AC-MK-01` and `AC-MK-04` have **zero tests** in `tests/` despite being labeled *"Passing on `7b8db322` Today"*. (2) `market.md:46` states `w_place["market"] = 4`, contradicting `economy.json:268` and `regional-economy-trade.md:509` (`3`). (3) **Natal schema bug:** `market.md:84, 310` checks `is_natal == true` on the item record, which does NOT exist (`ItemFactory` has no `is_natal`; Natal status lives on `player.natal_item_id` / legacy `player.nurtured_id` per `artifact-refining.md:89` & `character.gd:120–122`). (4) **`ensure_stock` trigger gap (`ADR-0006`):** `ensure_stock` runs ONLY inside `GameSession.travel()` (`game_session.gd:1135`, drawing `session.rng`), never on `new_game`/`rebirth` or `_pass_season`, and cannot run in `GameQuery` — so turn-1 markets start empty and staying in one city never restocks! (5) Live bugs missed in OQ #3: `game_session.gd:2648` passes deleted pre-merge `item_id` to `_codex_note_item`, and `GameSession.buy/sell` (`:2642–2661`) call `_guard(false)` (no Look-only event lock).
  - **Exact Fix:** Correct `w_place["market"] = 3`; split `AC-MK-02` into Part A (off-continent) and Part B `AC-MK-05b` (filter `breakthrough_main_herbs` inside `restock_raw`); relabel Part A ACs accurately (`0` untested claims); change Natal check to `item_id == c.natal_item_id` (clearing `natal_item_id/natal_seasons/natal_paused` on confirmed sale); mandate `ensure_stock` on `new_game`/`rebirth`, `travel`, and `_pass_season` for `player.location_id` using an `ADR-0002` keyed RNG stream (`mkt_stock:...`); and add `_codex_note_item` + `_guard` Look-only fixes to OQ #3.

- **[BLOCKING] `B13` — Player Fantasy / Rule 4 / Rule 10 / OQ #1: Phase C1 Without Phase C2 Auctions Leaves Zero Market-Screen Tier-2 Buying Channel & Turns Pawn Into a Pillar-5 Item Black Hole** `[game-designer, creative-director]`
  - **Problem:** Removing all `T2+`/`grade >= 3`/named gear from Tier-1 shelves in Phase C1 while deferring Auctions to Phase C2 leaves Core Formation+ players visiting a Great Seat with ONLY `T0–T1` gear on market shelves (indistinguishable from a village stall) and deletes every pawned player treasure into a black hole (violating Pillar 5 *A World That Remembers*).
  - **Exact Fix:** Per Creative Director adjudication *(pending user scope decision)*, upgrade Channel 2A in Phase C1 into a two-way **Treasure Pavilion Desk (*Vạn Bảo Lâu*)** with a curated **Appraised Showcase** (`0–2` items at `city`, `1–4` at `great_seat`, `0` at `village`/`town`, holding pawned player items & bounded regional NPC surplus, rotating yearly, swept into Auctions in Phase C2) priced at an **arbitrage-proof `showcase_mult = 1.50–1.55× V_appraised`** (strictly `> max_barter_bid` and `> max_auction_net`, immune to Tier-1 discounts, paid into `pool:<market_sect>`).

- **[BLOCKING] `B14` — UI Requirements / Rule 3 / Rule 7 / AC-MK-11: All Tier-2 UI Contracts Omitted, Incomplete `🔒` Look-Only Parity, & Missing `Confirm in place` on Lossy Tier-2 Actions** `[ux-designer, game-designer, creative-director]`
  - **Problem:** (1) `UI Requirements` (`:363–371`) describes ONLY Tier-1 Buy/Sell tabs + *Phù Bảo* collector, omitting Pavilion Broker Pawn/Showcase, Direct NPC Barter (`CharacterWindow` Interact → `Trade`, superseding `person.md`), and Periodic Auction House (2-season/4-season Z1a alert, consignment flow + Inventory `consigned` lock state, turn-stepped live bidding with NO real-time timers per `accessibility-requirements.md:127, 130`, and settlement summary) — even while `AC-MK-11` asserts testing `"Pavilion Broker previews"`. (2) Look-only lock (`hud.md:36–43, 1211`) omits per-control `🔒` lock marks & tooltips across every Tier-1 and Tier-2 verb (`buy_bulk`, `sell_bulk`, `pawn`, `barter`, `consign`, `attend/bid`). (3) `Confirm in place` (`interaction-patterns.md:258`, initial focus on `[Cancel]`, zero timeout) is specified only for Natal sales, missing pool-capped *Phù Bảo*/crafted/Pawn sales (forfeiting shortfall!), unique Pawns, Barter commits, and Auction consignments.
  - **Exact Fix:** Expand `## UI Requirements` with explicit specs for **Pavilion Desk (Phase C1)**, **NPC Barter Tray (`CharacterWindow` Interact → `Trade`, Phase C1)**, and **Auction House (`design/ux/auction-house.md`, Phase C2)**; add `consigned` lock state to Rule 7 & `inventory.md` handoff; mandate per-control `🔒` Look-only parity across all mutating Tier-1/2 actions; and require `Confirm in place` (Cancel-focused) on Natal sales, all pool-capped shortfall sales, unique Pawns, Barter commits, and Auction consignments.

- **[BLOCKING] `B15` — Rule 2 / Formulas F5 / UI Requirements: Spirit Stone 100× Toggle Conflicts with `hud.md` Z1 Width, Omits `n = 0` & Signed Deltas, Violates Locale Rules, & Missing Committed Accessibility Contract / Hit-Target Compliance** `[ux-designer, systems-designer, qa-lead]`
  - **Problem:** (1) `market.md:366` puts `Plain / Graded` in `MarketWindow`'s header without defining global scope vs `hud.md:277`'s fixed `144 / 112 px` Z1 `Linh thạch` box (where `"1 Cực 23 Thượng 45 Trung 67 Hạ"` overflows!). (2) Under F5's zero-omission, `n = 0` formats as `""`, negative deltas fail modulo (`-125 → -2 Trung -25 Hạ`), float balances fail `%`, internal-zero formatting is unstated, and VI labels are mixed with EN commas (`124,500`), contradicting `hud.md:876–878` (`124.500` VI / `124,500` EN via `tr()`). (3) `UI Requirements` omits the committed accessibility tier (**Standard + Reduced Motion + AccessKit**, `design/accessibility-requirements.md:37`), numeric floors (`16 px`/`14 px` text, `4.5:1`/`3:1` contrast, `UiScale 75–150%` at `1280×720`), `Ctrl+F` IME safety, `Esc`/`Q`/`F2` bindings, rarity words in AccessKit names, and live regions; squeezing 5 stepper buttons (`−10/−1/+1/+10/Max`) into each table row violates `≥ 32×32 layout px` hit targets at `1280×720`.
  - **Exact Fix:** Make Spirit Stone format a **global setting** (default `Plain`, quick-toggle in `MarketWindow`) with explicit Z1 compact rule (top 2 tiers or `124k`/`1.2M` in Z1 + full Graded & exact integer in hover tooltip); amend F5 for `n = int(floor(val))`, `n == 0 → "0 Hạ"`, sign-factored `decompose_lt(|n|)`, internal-zero rule, and locale-aware EN/VI strings + AccessKit spoken names; cite `design/accessibility-requirements.md` committed tier with all numeric/keyboard/AccessKit/Reduced-Motion specs; and move bulk quantity steppers into the pinned **Selected** pane (`inventory.md` `I6` pattern) to preserve `≥ 32×32 layout px` hit targets.

- **[BLOCKING] `B16` — Acceptance Criteria (`AC-MK-01` – `AC-MK-13`): 0/13 ACs Pass Adversarial QA Audit & 11 Critical Rules/Invariants Have Zero AC Coverage** `[qa-lead, ux-designer]`
  - **Problem:** Every single existing AC fails audit: Part A `AC-MK-02` is factually false on `7b8db322` and `AC-MK-01`/`04` have zero tests; `AC-MK-03` misstates pool refusal as raw-only; `AC-MK-05` has no seed/sample size and misses 3 settlement kinds + 6 exclusions; `AC-MK-06` omits seed count, fallback, and `AC-CP-49`; `AC-MK-07` misses gear-swap/cross-place/standing arbitrage and lacks a random property test; `AC-MK-08` contradicts F4's formula and omits Natal Confirm (promised in its title!); `AC-MK-09` omits `buy_bulk` (promised in its title!), crafted slippage, and uses non-stacking herbs; `AC-MK-10` misses `n = 0` and Tier-2 Look-only; `AC-MK-11` is subjective/unmeasurable and omits Tier-2 screens, multi-scale `75%/100%/150%`, EN/VI, and AccessKit; `AC-MK-12` omits `is_non_fungible` matrix & `slip_eff`; `AC-MK-13` hardcodes `ΔRating`/`fit_raw` stubs and skips Barter/Auction loops. **11 critical rules have ZERO AC coverage** (Embargo/Closed `AC-RE-24`, Cargo cap `AC-TG-45`, Raw pre-draw `AC-TG-51b`, Crafted slippage `AC-TG-46`, Natal Confirm, `buy_bulk`, 7-key `add_or_merge`, Barter settlement, Auction multi-lot/death/unheld, Save/Load round-trip, `ADR-0002`/`0006` determinism/pure-peek, and randomized conservation property tests).
  - **Exact Fix:** Replace `AC-MK-01..13` with atomic, fixture-pinned, seeded, measurable criteria (`AC-MK-01` through `AC-MK-15`, including `AC-MK-05a/b`, `AC-MK-08a/b`, `AC-MK-09a/b`, `AC-MK-10a/b`, `AC-MK-11a–d`, `AC-MK-13a/b`, `AC-MK-14`, `AC-MK-15`, plus 100k-case F1 no-arbitrage and 1k-trial Auction conservation random property tests).

---

#### Recommended Revisions (10 Items)

- **[RECOMMENDED] `R1` — Rule 8 / Rule 10: Macro Commons-Pool Drain Guard (`AC-RE-39`) & Sects F3 `house_fee` / `turnover_player` Accounting** `[economy-designer]`
  - **Fix:** Add a per-season Tier-2 Pawn liquidity cap (`pawn_cap = floor(0.25 × pool_balance)` per market per season, protecting `AC-RE-39`'s 2-season mission reserve) or validate pool health in the economy harness; explicitly state whether `house_fee` paid to `sect:<holder_id>` increments Sects F3 `gross_income` and whether house-lot purchases increment `turnover_player`.

- **[RECOMMENDED] `R2` — Rule 10 Ch. 2B / Dependencies: Reconcile Existing `#30` `InteractionService._exec_trade` with Tier-2 Barter & Add Missing Guards** `[godot-specialist]`
  - **Fix:** Specify cleanly how live `src/gameplay/interaction/interaction_service.gd:732–790` (`_exec_trade`) splits Tier-1 items (Formula G + `haggle_prices`) from Tier-2 items (`V_npc` Barter valuation), and require `bound`, `reserved`, `is_phu_bao`, and Natal refusal guards in `_exec_trade` as well as `Market.sell`.

- **[RECOMMENDED] `R3` — Rule 6 / Rule 7 / Rule 10: Restrict F1 Modifiers Strictly to Tier-1, Disambiguate Vassal Standing `st`, & State `st <= -30` Public-Market Non-Refusal** `[game-designer, godot-specialist, systems-designer]`
  - **Fix:** State explicitly that `buy_price_pct`, `sell_price_pct`, `mi_luc` charm, and `st` apply ONLY to Tier-1 finished & specialty stall prices (never to Pawn, *Phù Bảo* collector, Barter, Auction, or Showcase); pin standing lookup (`place.holder` if active sect, else `m.sect_id`; inject `SectMembers` or read `"standing"` table; widen `st` in `EconomyRules` to `float` or explicit `int(round(st))`); and clarify `sects.md:766`'s `st <= -30` refusal applies to sect-owned stock, NOT public market shelves (`regional-economy-trade.md:502`).

- **[RECOMMENDED] `R4` — Rule 1 / Rule 4 / Rule 9 / Rule 10: Tier-2 Eligibility Polish (`T2 grade <= 1` Junk, `linh_thach_khoang` `9/7`, `talisman_pattern`, `grade` in `add_or_merge`, & Seeds Boundary)** `[economy-designer, game-designer, godot-specialist, qa-lead]`
  - **Fix:** Exclude `T2, grade <= 1` (*Phàm/Hạ* 0–1 affix) junk from Auctions (Pawn-only or Tier-1 resale into `CraftEconomy`); document `linh_thach_khoang` fixed `9/7` pricing (`AC-TG-01b`, immune to F1 modifiers); add `talisman_pattern` to Rule 9's non-stacking exclusion list; add `grade` (and safe `.get("template", "")`) to Rule 9's `add_or_merge` key for `artifact_blueprint`; and document `spirit-herbs.md` Rule 5 herb-seed ownership (plus retiring dead `stock_seed_types = 5` in `session_actions.json:35`).

- **[RECOMMENDED] `R5` — Rule 11 / Formulas F7: Stage-1 Peak-Stage `+1` Tier Usability, `EquipSlots` Extra-Slot Swap Semantics, `NpcTraits.has(npc, ...)` Namespace, & F7 Table Cleanup** `[godot-specialist, systems-designer]`
  - **Fix:** Confirm whether `FighterCompiler` permits equipping `tier == npc.realm_index + 1` (if not, restrict Stage 1 to `item.tier <= npc.realm_index` or preview at `realm + 1`); define exact `EquipSlots` slot-swap rule (free base/extra slot first honoring `single_artifact`, else weakest compatible non-unique/non-Natal/non-set piece); specify `NpcTraits.has(npc, "collector") or NpcTraits.has(npc, "refiner")` (`assets/data/traits.json:1286, 3642`, scoping `refiner` to artifacts/blueprints); move `house_fee` from F7's table to F8 and add `collector_or_heir_fit` and `ask_mult` to F7's table.

- **[RECOMMENDED] `R6` — UI Requirements: Declare Panel Container Widths (`Z6` Side Panel / Auction Full Screen) & Align Category Filters + `Ctrl+F` Search with `inventory.md`** `[ux-designer]`
  - **Fix:** Declare `MarketWindow` as a **Z6 Side Panel with History** (`50%`/`62%` width per `ui_windows.json`, pinned Selected/Trade pane collapsing above body at `1280×720`, `Reply strip` + `Refusal note`) and Auction Live Bidding as a **Full Screen** (keeping Z1 top bar per `hud.md:219`); align category filter chips with `inventory.md`'s Vietnamese kind order (`Pháp bảo, Công pháp, Đan dược, Bảo vật, Phù lục, Trận đồ, Linh thảo, Tài liệu` + blueprint/egg sub-labels), include `Ctrl+F` diacritic-folding search (`WorldDB.fold`), and persist filter/tab state.

- **[RECOMMENDED] `R7` — Visual/Audio Requirements & Game Feel: Art Bible Principle 3 (Cinnabar Rule), Link Styles, `PlaceholderArt`, Visual SFX Backups, & Same-Frame Refresh (`AC-TG-50`)** `[ux-designer]`
  - **Fix:** Add to `Visual/Audio Requirements`: Cinnabar `#84191B` reserved strictly for End turn / event choices / underlined terms (Market buttons stay carved wood + brass rim, never tinted parchment/numbers); `hud.md:315` link styles (underlined bold prices, rarity-colored item names + rarity word, relation-colored clickable NPC bidder names); `PlaceholderArt` stripes for missing icons; and visual backups for every SFX (Reply strip / Refusal note / outbid banner). Add to `Game Feel`: same-frame trade/purse/cargo/`Breakdown` refresh (`AC-TG-50`) while macro `sf`/`P` stay frozen until End turn, plus Tier-2 Pawn vs Barter vs Auction pacing contrast.

- **[RECOMMENDED] `R8` — Dependencies & UI Requirements: Complete UX Handoff List & Missing System Dependency Rows** `[ux-designer, main-review]`
  - **Fix:** Add `Codex & Karmic Carryover (#12)`, `Event Engine (#23)`, `Save/Load (#5)`, and `NPC Builds (#24, Not Started)` to `## Dependencies`; update `market.md:365, 371` to list all 6 downstream UX touchpoints (`hud.md`, `province-panel.md`, `inventory.md`, `character-sheet.md` [replacing superseded `person.md`], `interaction-patterns.md`, and `design/accessibility-requirements.md`), plus Phase C2 `design/ux/auction-house.md`.

- **[RECOMMENDED] `R9` — Open Question #3 & Balance Targets: Expand Code-Defect Queue & Add Economic Health Metrics** `[economy-designer, godot-specialist]`
  - **Fix:** Add to OQ #3: remove legacy `realm_index` shelf scaling (`market.gd:68`), fix crafted-class slippage & `Dp` (`market.gd:267, 295`), guard `MoneyLedger.transfer` against unknown `to` before debiting `from` (`money_ledger.gd:56–63`), fix `_codex_note_item` post-merge `bought_id` (`game_session.gd:2648`), wire Look-only `_guard` (`game_session.gd:2642–2661`), and add `ItemFactory.diagram_manual` valuation (`item_factory.gd:291–294`). Add explicit economic health target metrics (seasons of realm missions to afford T0–T4 consumables/gear, auction clearing ratio vs `V_appraised`, max seasonal Pawn share of commons pools).

- **[RECOMMENDED] `R10` — Entity Registry & `item-database.md` Sync (`entities.yaml` & `stack_key`)** `[systems-designer, economy-designer, qa-lead]`
  - **Fix:** Deprecate/update stale `presence_price` (`entities.yaml:237`), add `sect_hall`/`minor_seat`/`market` to `settlement_shelf_profile`, register revised `buy_discount_asym`/`sell_bonus_asym`/combined retail bounds `0.56`/`1.32`/`non_fungible_appraisal`/`npc_item_wtp`/Auction F8 constants in `entities.yaml`, and add explicit back-link syncing Rule 9's expanded `stack_key` (`tier`, `grade`, `origin_market`) with `item-database.md` Formulas G (`:702`) and `artifact-refining.md:67`.

---

#### Nice-to-Haves / Suggestions (6 Items)

- **[NICE-TO-HAVE] `N1` — Formulas F3: Shift `great_seat` Tier-4 Consumable Weights Upward** `[economy-designer]`
  - **Suggestion:** Replace flat `[40, 30, 18, 9, 3]` (only `3%`/slot = `11.5%`/year for a T4 consumable at a Great Seat) with settlement-tiered weights (e.g., `great_seat: [10, 20, 30, 25, 15]`) so Great Seats feel tangibly distinct from villages.

- **[NICE-TO-HAVE] `N2` — Rule 10 Ch. 2C / UI Requirements: Small Non-Refundable Listing Fee (`2%`) & Pre-Auction Consignment Cancellation** `[economy-designer, ux-designer]`
  - **Suggestion:** Consider a `2%` non-refundable auction listing fee (preventing zero-cost reserve fishing) and allow players to cancel a consignment at `0` penalty up until the auction season starts, paired with a non-blocking Z1a alert when an auction opens in the player's current/consigned settlement.

- **[NICE-TO-HAVE] `N3` — UI Requirements: First-Use Inline Hints for Nested `Breakdown` & Denomination Toggle (`Teach where it is used`)** `[ux-designer]`
  - **Suggestion:** Add a dismissible footer hint on the first price `Breakdown` (`"Middle-click or rest to pin; hover highlighted terms"`) and a tooltip on the `Plain / Graded` toggle explaining exact lossless `100×` xianxia conversion.

- **[NICE-TO-HAVE] `N4` — Tuning Knobs & Acceptance Criteria: Add `Category (Feel / Curve / Gate)` Column, Missing Tier-2 Knobs, & `[Playtest]`/`[Harness]` Experiential ACs** `[game-designer]`
  - **Suggestion:** Add the studio-standard `Category` column (`Feel`/`Curve`/`Gate`) and expose `common_gear_max_tier`, `common_gear_max_grade`, `K_bidders`, `consign_max_lots`, and `showcase_markup` in `Tuning Knobs`, plus 1–2 `[Playtest]`/`[Harness]` ACs verifying Phase C1 village-vs-great-seat contrast and `>= 50%` multi-bidder clearing rates on fair-reserve consigned lots over 200 `#43` seasons.

- **[NICE-TO-HAVE] `N5` — UI Requirements / Formulas F4 & F6: `GameQuery` Deep-Copy Facade Boundary (`ADR-0006`) & `round_half_up` GDScript/Python Parity** `[godot-specialist]`
  - **Suggestion:** Note explicitly that `MarketWindow` reads strictly via `GameQuery` deep copies (`ADR-0006` Decision 4) and commits via `GameSession.run(...)`, and note `int(floorf(x + 0.5))` for `round_half_up` parity between GDScript `roundf()` and Python `round()` (banker's rounding).

- **[NICE-TO-HAVE] `N6` — Formulas F4 & F6 / Rule 4: Minor Parity Cleanups** `[systems-designer, godot-specialist]`
  - **Suggestion:** Note F4's intentional omission (or synced addition) of `+ 1e-6` vs `talismans.md:392`; align unknown `place.kind` fallback weight between `market.gd:138` (`1.0`) and `market.gd:300` (`0.0`); align `n_affix` table range (`:272`) with final F6 definition (`0–4` rolled vs `3–6` named `modifiers`); and document off-continent `stock_herb_rarity_max = 4` (`market.gd:70`).

---

### Specialist Disagreements & Creative Director Adjudications

1. **Stage-2 NPC Build-Upgrade Evaluation Method (`Rule 11`):**
   - *`godot-specialist`:* Recommends **4–6 seeded direct mirror duels (`with_item` vs `current`) via `ADR-0001` real fight engine** (`~30–50 ms`/finalist, cached for Barter, worker-precomputed for staggered Auctions) to honor `ADR-0003` (Effects/combos cannot be scored analytically).
   - *`game-designer` & `systems-designer`:* Recommend a **`< 1 ms` deterministic analytical `BuildEvalScore(FighterProfile)`** (`DPS_eff × EHP_eff`, realm-invariant relative gain `g_rel`) for instant, noise-free evaluation.
   - *`[creative-director]` Adjudication (User Ratification Recommended):* **Hybrid — Mirror Duels for combat artifacts + deterministic domain-fit rubric for the 6 non-artifact Tier-2 kinds.** Preserves `ADR-0003` Effect fidelity while offloading Auctions to the shipped `ADR-0003` worker process (`0 ms` live attendance). Analytical `BuildEvalScore` remains a viable Phase C1 fallback only if the user accepts undervaluing Effect-only uniques until mirror duels replace it.

2. **Crafted-Sale Pool Shortfall Behavior (`Rule 8` vs `trade-goods.md` `AC-TG-26`):**
   - *`economy-designer`:* Keep **capped payout** (`min(floor(pool_balance), price)`) on single-unit crafted sales (`qty == 1`), *Phù Bảo* Branch 3, and Pawn (preserving `AC-TG-26`); refuse raw & bulk (`qty > 1`) atomically.
   - *`game-designer`:* Refuse ALL Tier-1 Raw & Crafted sales atomically (preventing accidental value destruction) and narrow `AC-TG-26` via back-link strictly to Tier-2 Pawn & *Phù Bảo* (or opt-in confirm).
   - *`[creative-director]` Ruling:* **Adopt `economy-designer`'s split WITH mandatory `Confirm in place` shortfall confirmation** on single-unit crafted sales, *Phù Bảo*, and Pawn — preserving `AC-TG-26` verbatim while eliminating silent value loss and turning liquidity into a Pillar 4 travel trade-off.

3. **F1 Anti-Arbitrage Clamp Strategy (`buy_price_pct` / `sell_price_pct`):**
   - *`economy-designer`:* Universal combined bounds `(1 + ch) × sts × m_sell <= 1.32` (exact Formula G `0.792` ceiling, preserving 100% of crafting Formula J proofs) and `(1 - ch) × stp × m_buy >= 0.56` (`min_buy = 0.84`, so `0.792 / 0.84 = 0.9429 < 0.95` globally).
   - *`systems-designer`:* Unified asymptotes (`1.02` buy / `0.96` sell) or tightened `0.07/0.07` asymptotes (`max_sell = 0.8474`).
   - *`qa-lead`:* Static global sell floor `floor(0.6384 × V × p_loc × sf)`.
   - *`[creative-director]` Ruling:* **Adopt `economy-designer`'s universal combined bounds (`<= 1.32` sell / `>= 0.56` buy)** — the only option that closes all 4 arbitrage loopholes simultaneously AND preserves Alchemy, Trade Goods, and Artifact Refining's `0.792` crafting lint proofs untouched.

4. **`V_appraised` Re-Anchoring & NPC Purse Solvency (`F6` / `F7`):**
   - *`economy-designer`:* Re-anchor artifact `V_appraised` on `grade.power_mult` (eliminating `20×` `value_mult` hyper-inflation above `M_0` and Unbound Custom Forging arbitrage).
   - *`game-designer`:* Keep `V_base` without `n_affix` double-counting + add Pre-Auction Saving & Sect-Backed Elder Bidding (`<= 15%` treasury surplus).
   - *`[creative-director]` Adjudication (User Scope Decision on `#20`-local vs `#13`-global):* **Combine both — re-anchoring `V_appraised` on `power_mult`-scaled realm budgets is mandatory** (no saving scheme makes NPCs afford `2.6M–4.65M` LT uniques), AND **add conserved Sect-Backed Elder Bidding (`<= 10–15%` treasury surplus via `MoneyLedger`)** so Great-Seat Auctions have authentic xianxia solvency against Formula J `burn_stone`. Recommend keeping the re-anchor local to `#20` `V_appraised` to avoid cascading `#13`/`#43`/`#45` churn.

5. **Phase C1 Tier-2 Buying Channel (`Pavilion Showcase` — *Vạn Bảo Lâu*):**
   - *`game-designer`:* Flags Phase C1 without Phase C2 Auctions as Blocking; proposes a two-way **Treasure Pavilion Desk** with an Appraised Showcase (`V_appraised × 1.25`) holding pawned & surplus items.
   - *`economy-designer` / `systems-designer`:* Did not propose a Showcase; note `1.25×` markup is too low and re-opens Showcase → Auction flipping.
   - *`[creative-director]` Adjudication (User Scope Decision):* **Recommend two-way *Vạn Bảo Lâu* Pavilion Showcase in Phase C1 AT arbitrage-proof `1.50–1.55× V_appraised`** (strictly above Barter `1.15×` and Auction net `1.31×`, immune to Tier-1 discounts, paid into `pool:<market_sect>`), solving both the Phase C1 Tier-2 desert and the Pawn black hole safely.

*(Factual note resolved during review: `systems-designer` R3 questioned whether `"collector"` exists as an NPC trait; `godot-specialist` R5 verified directly in `assets/data/traits.json:1286, 3642` that both `"collector"` [`lifestyle`] and `"refiner"` [`calling`] exist and are read via `NpcTraits.has(npc, ...)`.)*

---

### Senior Verdict `[creative-director]`
The Two-Tier Market vision is creatively strong and worth keeping intact, but Round 1 reveals deep mathematical, conservation, schema, architecture, UX, and testability defects across both Part A and Part B (`16` Blocking, `10` Recommended, `6` Nice-to-Have; `0/13` ACs passing). Keep the macro economy bounded and abstract (respecting Anti-Pillar 5 — never add continuous per-NPC shopping AI), present the **3 strategic user decisions** before rewriting (`[1]` Stage-2 Mirror Duels vs Analytical `BuildEvalScore`, `[2]` `#20`-local `V_appraised` re-anchor vs `#13`-global `value_of` recalibration, `[3]` Phase C1 two-way *Vạn Bảo Lâu* Showcase at `1.50–1.55×` vs Pawn+Barter only), apply all 16 Blocking fixes, and run Round 2 FULL `/design-review`.

### Verdict: MAJOR REVISION NEEDED

Reviewed-Content-Hash: design/gdd/market.md 7d28e89a67171b1cc328c45f2ef3b724df868fec
Reviewed-Content-Hash: design/registry/entities.yaml 3f6264b8fe784dfe8bbdb8c7f5ce2521e170d6dd
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md a97e820b576005d9fa1460cc568a4e26dd33da88
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/regional-economy-trade.md 9084dfbd255e932a97758bd1b5e83345088fa717
Reviewed-Content-Hash: design/gdd/trade-goods.md 4114de5549c4bfffef3fe811c59a175c6cac4188
Reviewed-Content-Hash: design/gdd/artifact-refining.md 436cea9def3ff95d5c1fdb9bd6251c9f0b10ba8a
Reviewed-Content-Hash: design/gdd/talismans.md 24d823c2b0ccdac8985ae020207073ef14e57a2a
Reviewed-Content-Hash: design/gdd/spirit-beasts.md afaa7ab602cdae413804ea428358428e0e660dc5
Reviewed-Content-Hash: design/gdd/cong-phap.md c3c1189f827780766848bfb6473f496132d0bde2
Reviewed-Content-Hash: design/gdd/modifiers.md db9046bdd222e76820aa96ede583f73dea409acd
Reviewed-Content-Hash: design/gdd/power-rankings.md bff65b559327a26be7d36b4de5f1ddef7fa9afae
Reviewed-Content-Hash: design/gdd/sects.md 1d2b81c7d9df97dc754c278db062fa4d317df4c1
Reviewed-Content-Hash: design/gdd/npc-interaction-dialogue.md 954abfd1c5a60070db44d469627206570be63169
Reviewed-Content-Hash: design/gdd/item-database.md deecc2e2f9d9cc9e3d07ff0f5ee2b62af610bb42
Reviewed-Content-Hash: design/gdd/canh-gioi.md 0895674473ce7c4144af8cd36832e246e0263345
Reviewed-Content-Hash: design/gdd/alchemy.md f1c493503acf3471d11d9c16940387721eea9abd
Reviewed-Content-Hash: design/ux/hud.md a73538c324d1a6b573490e8149984b4d11ff6156
Reviewed-Content-Hash: design/ux/inventory.md a3480c3894d2a5b9e07c9cce36348d7021ed73ed


---

## Round 2 (full) — 2026-11-29 — Verdict: MAJOR REVISION NEEDED
Review mode: full · Workflow: standard
Workflow tier: standard
Scope signal: XL (producer should verify before sprint planning — 27 system dependencies, 8 formulas, cross-cutting economy/crafting/combat-worker/UI/save-load integration, requires dedicated ADR for Tier-2 Mirror-Duel caching & Auction persistence)
Specialists: economy-designer, game-designer, systems-designer, ux-designer, qa-lead, godot-specialist, creative-director
Re-review: Yes — prior verdict was MAJOR REVISION NEEDED on 2026-11-29 (Round 1: 16 Blocking, 10 Recommended, 6 Nice-to-Have)
Blocking items: 19 | Recommended: 16 | Nice-to-Have: 8
Summary: Round 1 cleanly established the Two-Tier Market architecture, universal F1 retail bounds (`0.56`/`1.32`), verbatim *Phù Bảo* F4 parity, and *Vạn Bảo Lâu* Showcase concept — keeping the creative direction strongly aligned with all 5 Pillars. However, Round 2's independent 6-specialist adversarial audit + live-code verification uncovered severe regressions and newly exposed defects: a Tier-1 Grade-2 vs. Tier-2 Grade-3/4 artifact price cliff (`-45%` to `-62%`) that destroys `#16` Unbound Custom Forging and lets Showcase undercut `#16` Bound Named Forging; four active arbitrage/embezzlement exploits (`max_uses` permanent pills `3.18×–3.81×` + Showcase leak, `#30` `_exec_trade` `haggle_prices` outside F1 bounds, same-city Auction-Snipe→Barter flipping, and Player-as-Sect-Head Elder treasury siphoning); `listing_fee` prepayment breaking `MoneyLedger` cancel/fallen-sect refunds; late `on_person_death` hooks, wiped `gross_income`, four wrong/missing live GDScript APIs (causing `0%` Elder bidding), missing `ADR-0003` worker `"m"` opcode & `_gate` Mutex stall, missing `game_seed` on per-life RNG streams, F2 `"artifact1"` crash / F3 `tier_of` off-by-one & scaled-talisman bugs, `20–100×` Stage-2B `diagram_manual` scale error, Z1/Z6/`UiScale`/Barter/Claim-Box UX blockers, and `19/21` failing ACs (including a factually false Part A `AC-MK-03`).
Prior verdict resolved: No (partial progress — 5/16 Round 1 blockers fully resolved; 11/16 partial or regressed into Round 2 findings)

---

### Completeness: 6/6 REQUIRED sections present (`standard` tier; 8/8 total including 2 advisory)
Deterministic `gdd-structure-check.sh` output: `PRESENT: Overview,Player Fantasy,Detailed Rules,Formulas,Edge Cases,Dependencies,Tuning Knobs,Acceptance Criteria` (`0` absent, `0` placeholders).
- **REQUIRED at `standard` (6/6 present):** Overview, Detailed Rules (`## Detailed Design`), Formulas (required because numeric rules exist), Edge Cases, Dependencies, Acceptance Criteria.
- **ADVISORY at `standard` (2/2 present):** Player Fantasy, Tuning Knobs.

### Dependency Graph
Every system listed in `## Dependencies` (`market.md:495–512`) and `## Cross-References` (`:580–595`) verified on disk under `design/gdd/`:
- ✓ `regional-economy-trade.md` (`#43`) — exists
- ✓ `trade-goods.md` (`#45`) — exists
- ✓ `world-database.md` (`#3`) — exists
- ✓ `save-load.md` (`#5`) — exists
- ✓ `item-database.md` (`#13`) — exists
- ✓ `time-and-turn.md` (`#4`) — exists
- ✓ `sects.md` (`#26`) — exists
- ✓ `modifiers.md` (`#40`) — exists
- ✓ `character-stats.md` (`#7`) — exists
- ✓ `combat.md` (`#21`) — exists
- ✓ `power-rankings.md` (`#44`) — exists
- ✓ `npc-interaction-dialogue.md` (`#30`) — exists
- ✓ `npc-traits.md` (`#42`) — exists
- ✓ `npc-relationships.md` (`#46`) — exists
- ✗ `npc-builds.md` (`#24`) — **NOT FOUND** (explicitly flagged `Not Started` at `:508`; needed before Phase C1/C2 NPC surplus seeding)
- ✓ `cong-phap.md` (`#9`) — exists
- ✓ `canh-gioi.md` (`#8`) — exists
- ✓ `alchemy.md` (`#15`) — exists
- ✓ `artifact-refining.md` (`#16`) — exists
- ✓ `formations.md` (`#17`) — exists
- ✓ `talismans.md` (`#18`) — exists
- ✓ `spirit-beasts.md` (`#19`) — exists
- ✓ `spirit-herbs.md` (referenced in `:36, :70, :592`) — exists
- ✓ `codex-karmic-carryover.md` (`#12`) — exists
- ✓ `event-engine.md` (`#23`) — exists
- ✓ `travel-map.md` (`#25`) — exists
- ✓ `world-generation.md` (`#27`) — exists

### Registry Values
`bash .agents/scripts/registry.sh validate`: clean (`572` entity entries, `0` errors, `0` duplicates). Whole-document case-insensitive regex search against all `572` entry names in `design/registry/entities.yaml` (`_`/` ` normalized): **49 lines matched** in `design/gdd/market.md`.
- **Resolved from Round 1:** `w_place["market"] = 3`, `phu_bao_collector_payout` (`talismans.md:389–392` parity), `presence_price` deprecated (`entities.yaml:237`), `settlement_shelf_profile` updated for all 7 kinds (`entities.yaml:7535`), `market_retail_modifiers`/`bulk_trade_total`/`decompose_lt`/`non_fungible_appraisal`/`npc_item_wtp`/`auction_resolution`/`auction_house_rules` registered cleanly (`entities.yaml:3248–3377, 7511–7560`).
- **Remaining / Re-Sync Conflicts Identified in Round 2:**
  - **CONFLICT — `market.md:359–363` vs `artifact-refining.md:68, 218–220` & `item-database.md` (`grade.value_mult`):** F6 re-anchor onto `grade.power_mult` creates a severe Tier-1 Grade-2 (`4.0×`) → Tier-2 Grade-3/4 (`2.2×`/`3.0×`) price inversion and a `2.35–4.09×` divergence on Grade 2–3 `artifact_blueprint` valuation (`R2-B1`, `R2-R8`).
  - **CONFLICT — `market.md:128, 164, 365` vs `alchemy.md` Rule 12 (`max_uses` pills):** Tier-2 `WTP_mult` (`1.0765×` Barter / `1.2058×` Auction net) breaches Alchemy's `1.2–2.0` Formula J craft margin (`R2-B2`).
  - **CONFLICT — `market.md:139` vs `modifiers.md:453–454` & `regional-economy-trade.md` `AC-RE-49`:** `#30` `haggle_prices` (`0.90`/`1.05`) in `_exec_trade` sits outside F1's `0.84`/`0.792` bounds (`R2-B4`).
  - **CONFLICT — `market.md:142` vs `artifact-refining.md:70, 147`:** `"Already known"` `0.55×` cap penalizes duplicate `artifact_blueprint`s that `#16` guarantees stay tradable (`R2-B3`).
  - **CONFLICT — `market.md:278` vs `talismans.md:207, 215–225`:** F3 filters talismans by `fixed_tier`, omitting `tier_mode: "scaled"` combat/prep talismans (`R2-B13`).
  - **CONFLICT — `market.md:560, 565, 574` vs `assets/data/ui_windows.json:9, 34`, `hud.md:277`, `accessibility-requirements.md:89–90, 96`:** Dual width `50%/62%`, `Trận đồ` chip order, Z1 `112 px` Compact Graded overflow, `UiScale 150% @ 1280×720`, and `14 px` panel badge floor (`R2-B16`, `R2-B17`).
  - **RE-SYNC REQUIRED AFTER ROUND 3:** `entities.yaml:3297` (`value_of = 1` output range), `:3334` (F6 artifact appraisal), `:3356` (Barter/Auction ladder & `max_uses` cap), `:3374` (`posmod`, reserves, `reserved_listing_fee`), and `:7556` (`auction_house_rules`).

---

### Round 1 Verification Summary (`16` Blocking · `10` Recommended · `6` Nice-to-Have · `3` CD Adjudications)

| R1 ID | Round 2 Status | Verification Summary |
|---|---|---|
| `B1` | **PARTIAL** | Stall F1 bounds (`0.56`/`1.32`, single-round) verified 0 failures in 100k Python property test; **reopened via `#30` `_exec_trade` `haggle_prices` outside F1 clamp (`R2-B4`)** and missing `AC-MK-07` checks (`R2-B19`). |
| `B2` | **REGRESSED** | `affixes == []` & `M_0` scale fixed; **regressed into Tier-1 G2 → Tier-2 G3/4 `-45%–62%` price cliff + `#16` Unbound/Bound forging break (`R2-B1`), `0%`-fire `npc.rank`/`sect_cost`/`ItemSets` API errors (`R2-B9`), and T3/T4 Elder solvency/embezzlement (`R2-B6`)**. |
| `B3` | **PARTIAL / REGRESSED** | `#30` Rule 9 no-equipped gear, `V_npc` vs `cash_max`, & `shelf_protected: true` resolved; **regressed via `"already known"` cap punishing looted duplicate blueprints (`R2-B3`), `max_uses` pill `3.2×–3.8×` printer (`R2-B2`), Auction-Snipe→Barter flip (`R2-B5`), and `Ask for teaching`/Sect-Library unguarded flips (`R2-B3`)**. |
| `B4` | **PARTIAL / REGRESSED** | Unheld routing, `pool:<market_sect>`, `"auctions"` table, and `MoneyLedger.transfer` `to`-check queued; **regressed via up-front `listing_fee` refund conservation failure & `:474` `ΔM` error (`R2-B7`), late `on_person_death` hooks after purse settlement, wiped `gross_income`, `"a"` prefix & claim-box `place_id` collisions (`R2-B8`)**. |
| `B5` | **PARTIAL** | Reserves, partial final bid, shill ban, stagger, & `origin_market` added; **reopened by `0.60`/`0.85` Auction-Snipe→Barter flips (`R2-B5`) and English bidding `WTP == reserve` / `+1` griefing / stale sequential `WTP_eff` (`R2-B15`)**. |
| `B6` | **PARTIAL** | Hybrid Mirror-Duel design, `fit_raw`, smooth `WTP_mult`, & `ADR-0006` clone policy added; **reopened by missing `rating_worker.gd` `"m"` opcode & `_gate` `30–50 s` stall (`R2-B10`), `20–100×` Stage-2B `diagram_manual` scale bug, 6 undefined Stage-1/2B vars, & off-element *Phù Bảo* contradiction (`R2-B14`)**. |
| `B7` | **RESOLVED** | F4 matches `talismans.md:389–392` verbatim (`slip_read_only(q_sold, V=0, Dp_talisman4)`, `charges >= 1`, absent `"talisman4"` fallback `1.0`); F6 defines `slip_eff = 1.0`. *(Minor `AC-MK-08a` gaps in `R2-B19`, `value_of = 1` range typo in `R2-N5`.)* |
| `B8` | **PARTIAL** | CD pool-shortfall split, crafted slippage `AC-TG-46`, `eps = 0.7`, & stackable examples (`60`, `133`) verified; **reopened by unguarded `m.crafted["artifact1"]` crash / `-84%` wipeout (`R2-B12`)**. |
| `B9` | **RESOLVED (minor rec)** | All 4 upstream guards (`AC-RE-24`, `AC-TG-45` + pouches/claim box, `AC-TG-51b`, `sects.md` Rule 23a) and uniform Tier-2 Rule 7 guards added. *(Minor F16 Barter/Auction gap in `R2-R11`, `r >= 3` storage rings in `R2-R8`, claim-box UI in `R2-B18`.)* |
| `B10` | **RESOLVED (minor rec)** | `shelf_protected: true`, NPC ban, seasonal fallback, `w_meta["par_manual_ids"]`, & `destroyed_year` non-duplication resolved. *(Signposting in `R2-R10`; Save/Load sanitizer AC in `R2-B19`.)* |
| `B11` | **PARTIAL** | Downward fallback, `diagram_manual` valuation, & `talisman_pattern` added; **reopened by `CraftEconomy.tier_of` 1-indexed off-by-one emptying `T0` pills, `fixed_tier` emptying scaled talismans, `diagrams.json` typo (`R2-B13`), and Showcase `max_uses` pill leak (`R2-B2`)**. |
| `B12` | **PARTIAL** | `w_place["market"] = 3`, `restock_raw` filter split, `c.natal_item_id`, `_codex_note_item`, & `_guard` fixed; **reopened by missing `game_seed` on `mkt_stock`/`mkt_showcase`/`mkt_eval` (`R2-B11`), factually false `AC-MK-03` & vacuous `AC-MK-05b` (`R2-B19`)**. |
| `B13` | **PARTIAL** | Two-way *Vạn Bảo Lâu* Showcase added; **reopened by `1.55×` undercutting `#16` Bound Named Forging (`R2-B1`), auto-spawning `tay_tuy_dan`/`dien_tho_dan` (`R2-B2`), & `0`-slot/overflow forwarding (`R2-R9`)**. |
| `B14` | **PARTIAL** | Tier-2 UI specs, `🔒` Look-only list, & 5 `Confirm in place` triggers added; **reopened by 3-level Barter nesting, missing player-to-NPC boot, dead-end Place Claim Box, missing Auction Spectator/All-In/Leave controls, hidden escrowed Inventory rows, missing `Confirm in place` (`chân truyền`/Showcase), & broken `Esc` stack (`R2-B18`)**. |
| `B15` | **PARTIAL** | Global `spirit_stone_format`, `n=0`/signed F5, Selected-pane steppers, & committed accessibility tier added; **reopened by Z1 `112/144 px` Compact Graded overflow (`R2-B16`), impossible `UiScale 150% @ 1280×720`, & `14 px` panel badge floor violation (`R2-B17`)**. |
| `B16` | **FAIL** | Expanded from 13 to 21 ACs, but **19/21 fail adversarial QA audit** (`R2-B19`) with `8` over-bundled mega-ACs and `12` uncovered rules. |
| `R1` | **RESOLVED (minor rec)** | `25%` Pawn cap, `gross_income`, & `turnover_player` added *(caveat in `R2-R11`; `gross_income` wipe bug in `R2-B8`)*. |
| `R2` | **RESOLVED** | `_exec_trade` Tier-1/2 split + Rule 7 guards cleanly specified *(haggle clamp in `R2-B4`)*. |
| `R3` | **RESOLVED** | Tier-1-only F1 scope, live `st` (`WorldDB` `"standing"` verified), & `st <= -30` public non-refusal resolved. |
| `R4` | **RESOLVED** | `T2 grade <= 1` exclusion, `linh_thach_khoang` `9/7`, `talisman_pattern`, 8-key `add_or_merge`, & seeds boundary resolved. |
| `R5` | **PARTIAL** | Usability & `EquipSlots` added, but `NpcTraits.has` doesn't exist (`R2-B9`), `single_artifact` lives in `CombatPower.controlled` (`R2-R2`), & F7 Variables table still incomplete (`R2-R12`). |
| `R6` | **PARTIAL** | Z6, Selected pane, Auction Full Screen, & `Ctrl+F` (`WorldDB.fold`) added; **reopened by `1280×720` chrome overflow, non-existent `50%/62%` dual width, `Trận đồ` order, & unmapped sub-kinds (`R2-B17`)**. |
| `R7` | **RESOLVED** | Cinnabar rule, link styles, `PlaceholderArt`, visual SFX backups, & same-frame `AC-TG-50` added *(minor polish in `R2-N6`)*. |
| `R8` | **PARTIAL** | Missing system deps & 6 UX specs added; `design/ux/game-menu.md` & `BarterWindow` delta missing (`R2-R15`). |
| `R9` | **PARTIAL** | OQ #3 defect queue & metrics table added; needs Round 2 code-queue updates and realistic T4 solvency target (`R2-B6`). |
| `R10` | **RESOLVED** | `entities.yaml` cleanly updated for Round 1 *(re-sync required after Round 3 fixes)*. |
| `N1–N6` | **5/6 RESOLVED, 1 PARTIAL** | `N1` (great-seat weights), `N3` (hints), `N4` (Category/knobs/`AC-MK-14/15`), `N5` (`GameQuery`/`round_half_up`), & `N6` (4 parity cleanups) resolved; `N2` (`2%` `listing_fee`) requires escrow fix (`R2-B7`) & copy clarity (`R2-R13`). |
| **CD #1–#3** | **ADOPTED (Choice #2 re-opened)** | Choice #1 (Hybrid Mirror Duels) & Choice #3 (Two-way *Vạn Bảo Lâu* Showcase) adopted cleanly; **Choice #2 (`#20`-local `power_mult` re-anchor) exposed the Grade 2→3 cliff & `#16` forging clash — re-opened as Round 2 Decision #1**. |

---

### Findings

#### Blocking Issues (Required Before Implementation — 19 Items)

- **[BLOCKING] `R2-B1` — Rule 10 / F6 / AC-MK-12: Tier-1 Grade-2 vs. Tier-2 Grade-3/4 Artifact Price Inversion (`-45%–62%` Cliff), `#16` Unbound Forging Destruction, & Showcase Undercutting `#16` Bound Named Forging** `[economy-designer, game-designer, systems-designer, qa-lead, creative-director]`
  - **Problem (`market.md:124, 130, 359–361, 372–387, 622` vs `artifact-refining.md:52–53, 68, 218–226, 263`):** Tier-1 `T0–T1 G0–G2` uses `grade.value_mult = [1, 2, 4]`, while Tier-2 F6 switches to `grade.power_mult = [1.0, 1.3, 1.7, 2.2, 3.0]`. For `T1` *Phi Kiếm* (`base = 20, scale = 8`): Grade 2 (*Trung*, Tier-1) buys at **`960` LT** and sells at **`384–506` LT**, whereas strictly stronger Grade 3 (*Thượng*, Tier-2) appraises at `352` LT → Pawns for **`193` LT** (`-50%` to `-62%`!) and buys on *Vạn Bảo Lâu* Showcase for **`546` LT** (`-43%` cheaper than village Grade 2!), and Grade 4 (*Cực*) appraises at `480` LT → Pawns for **`264` LT** and Showcase-buys for **`744` LT** (same inversion at `T0`: G2 Buy `120`/Sell `48–63` vs G3 Pawn `24`/Showcase `69`, G4 Pawn `33`/Showcase `93`). Simultaneously, `#16` Unbound Custom Forging (`T2` cost `5,625` LT) loses money even on a 3% Grade-4 jackpot at max Auction net (`4,698` LT), while `1.55×` Showcase lets an `L = 0` player buy an unbound `T2 G3` sword for `4,092` LT — cheaper than `#16` `L = 6` Bound Named Forging (`4,464` LT + 1 season + blueprint + fail risk, violating Pillar 3).
  - **Exact Fix (User Decision #1 Required):** Adopt Creative Director **Option A (Recommended):** compress `#13` `items_artifacts.json` `grade.value_mult` globally from `[1, 2, 4, 9, 20]` to **`[1.0, 1.35, 1.9, 2.8, 4.0]`** (`tier2_class_mult = [1.0, 1.20, 1.45]`, Showcase **`1.80×`**, **no auto-spawn of `grade >= 3` or unique items on Showcase** — only player-pawned `g >= 3` appear), restoring `item.value == V_appraised`, strict grade & cross-tier monotonicity (`T1 G4 640 < T2 G0 1,200`; `T2 G4 4,800 < T3 G0 8,000`; `T4 G4` unique `348k = 29% M_0`), solvent `#16` Unbound Forging, and Pillar-3 protection for `#16` Bound Named Forging. *(Fallback Option B: `#20`-local `T0–T1` bridge `[1, 2, 4, 5.5, 7]` + `1.85×` Showcase [no auto-spawn `g >= 3`] + mandatory `#16` `fuel_custom_unbound` back-link.)* Add monotonicity & Tier-1/Tier-2 continuity invariants to `AC-MK-12a`.

- **[BLOCKING] `R2-B2` — Rules 9, 10, 11 / F6, F7 / AC-MK-12: Permanent `max_uses` Pills Crafted-to-Tier-2 Arbitrage (`3.18×–3.81×`), Auto-Showcase Scarcity Leak, & Stackable Tier-2 `qty > 1` Bug** `[economy-designer, game-designer, systems-designer, qa-lead, creative-director]`
  - **Problem (`market.md:119, 126, 128, 136, 164, 365` vs `alchemy.md` Rule 12, `items_recipes.json:176–281`, `item_factory.gd:373–379`):** (1) Alchemy Rule 12 calibrated `tay_tuy_dan` (`430`) and `dien_tho_dan` (`2,140`) to `margin = 1.80` at Tier-1 `0.792×`. Moving them to Tier-2 with `V_appraised = ItemFactory.value_of` (up to `2.5×` at `quality = 3`) and `g_eval = 0.65` gives `WTP_mult = 1.0765×` (0-season Barter) / `1.2058×` net (Auction), yielding **`3.18×–3.81×` craft margin** (`6.5×–7.6×` on crit yield!). (2) `:136` auto-spawns `tay_tuy_dan` (`667` LT) and `dien_tho_dan` (`3,317` LT) on **37 yearly Showcases**, destroying Pillar 3/4 herb-aging and lifespan pressure. (3) Stackable Tier-2 items (`max_uses` pills, `grade >= 2` `artifact_blueprint`) carry `qty > 1` while `value_of` is per-unit — risking consuming an entire stack for 1 unit's payout!
  - **Exact Fix (CD Ruling #3):** (1) **Ban `max_uses` pills from auto-generated Showcase stock** (display only if player-pawned; natural supply strictly Alchemy, Sects, Events, and rare bounded Auction lots `0–1`/Great-Seat Auction); (2) mandate atomic **`qty == 1` unit splitting** across ALL Tier-2 channels (Pawn, Showcase, Barter, Auction Consignment) for stackable Tier-2 items; and (3) **cap `max_uses` pill `upgrade_cap = 0.79`** in F7 (`WTP_mult <= 0.79` Barter, `<= 0.71` Auction net, preserving 100% of Alchemy Formula J).

- **[BLOCKING] `R2-B3` — Rule 10 Ch. 2B / F7 / OQ #2: `"Already Known"` `0.55×` Cap Punishes Legitimate Duplicate Loot & Misses `Ask for teaching` / Sect-Library Manual Flipping** `[game-designer, economy-designer, creative-director]`
  - **Problem (`market.md:142, 365, 414, 490, 623` vs `artifact-refining.md:70, 146–147`, `talismans.md:102`, `npc-interaction-dialogue.md:96`):** `artifact_blueprint`, `diagram_manual`, and `talisman_pattern` are **consumed on learn** — capping `"already known"` copies at `0.55×` solves a zero-surface exploit while directly contradicting `#16:70, 147` (*"duplicate blueprints stay tradable/giftable"*) and breaking diegetic logic for looted `cong_phap`. Meanwhile, free manual copies from `#30:96` `Ask for teaching` and discounted Sect-Library manuals (`0.80×` at `st = +100`) can be flipped unread at `1.305×` net.
  - **Exact Fix (CD Ruling #4):** Drop `"already known"` completely; stamp **`shelf_origin: true`** on manuals/blueprints/diagrams/patterns bought from **Tier-1 Stalls AND Sect Libraries** (`0.55×` cap), stamp **`market_bought: true`** on non-consumed `cong_phap` bought via Showcase/Barter/Auction (`0.55×` cap), and queue `bound: true` on `#30:96` `Ask for teaching` gifted manual copies in OQ #2.

- **[BLOCKING] `R2-B4` — Rule 6 / Rule 10 Ch. 2B: `#30` `InteractionService._exec_trade` `haggle_prices` Breaches F1's Universal `0.84` / `0.792` Bounds & Formula J** `[economy-designer, creative-director]`
  - **Problem (`market.md:86–89, 139` vs `interaction_rules.gd:342–355`, `interaction_service.gd:756–785`):** Keeping Tier-1 `_exec_trade` on Formula G + `haggle_prices` (`0.90` buy / `1.05` sell) outside F1's universal bounds re-opens `+4.76%` haggled-NPC→stall loops (`0.756` vs `0.792`), `+9.92%` NPC-A→NPC-B gear-swap loops (`0.756` vs `0.8316`), and `0.8316× > 0.792×` zero-slippage crafted dumps.
  - **Exact Fix:** Clamp `_exec_trade` `haggle_prices` on Tier-1 finished goods strictly **inside** F1's universal `0.84` buy floor and `0.792` sell ceiling, and enforce cargo cap (`AC-TG-45`) + `origin_market` preservation in `_exec_trade`.

- **[BLOCKING] `R2-B5` — Rule 10 Ch. 2C / F7, F8: Same-City 0-Season Auction-Snipe (`0.60×`/`0.85×`) → Barter (`0.80–1.15×`) Flipping & Hostile Barter Gate** `[economy-designer, game-designer, creative-director]`
  - **Problem (`market.md:132, 140–141, 417–420, 450`):** `npc_reserve_mult = 0.60` and `house_reserve_mult = 0.85` sit strictly below Barter Buy (`1.15×`, and `0.60× < collector 0.80×`), enabling same-city 0-season `+33%` to `+91.7%` Auction-Snipe→Barter flips. Meanwhile gating Tier-2 Barter behind `friendly` (`att >= 30`, 3–5 years of gifting) with `ask_mult = 1.35×` contradicts `#30` Formulas D and punishes upgrading elders.
  - **Exact Fix (CD Ruling #5):** Re-ladder to **`Pawn (0.55×) < Barter Bid (1.15×) < Auction Net (1.215×, gross cap 1.35×) < Barter Ask (1.25×) < Showcase (1.80×)`**; relax Tier-2 Barter entry to **`warm` (`att >= 10`)**; raise **`house_reserve_mult = 1.15`** and **`npc_reserve_mult = 0.90`**; and stamp **`auction_bought_s = S_abs`** capping Barter resale at `0.80×` while `S_abs - auction_bought_s < 4` (`0.80 < 0.90` → zero same-city snipe flip).

- **[BLOCKING] `R2-B6` — Rule 10 Ch. 2C / F7, F8 / AC-MK-15: Sect-Backed Elder Bidding Scalar Budget Bug, Player-as-Sect-Head Treasury Embezzlement, & Infeasible `T4` Clearing Target** `[economy-designer, creative-director]`
  - **Problem (`market.md:147, 152, 422, 459, 537, 626`):** (1) `sect_auction_budget_rem` is written as a single scalar instead of per-sect `sect_auction_budget_rem[npc.sect_id]`, never guards loose/inactive/Strained sects, and omits fire-time `T` initialization. (2) A **Player-as-Sect-Head** (`sects.md` Rules 28–29) can consign Tier-2 items so their own Elders bid `1.35–1.45×` via `sect_support`, siphoning sect treasury straight into `c.linh_thach` while `10%` `house_fee` returns to their own sect! (3) Continent-wide `~27` NS and `~3` DT cultivators (`difficulty-targets.md`) plus `~5,032` LT Great Sect `15%` surplus make `AC-MK-15`'s `>= 50%` / `>= 2` bidders infeasible on `T4` lots.
  - **Exact Fix:** Key `sect_auction_budget_rem[sect_id]` per active non-Strained sect initialized at **fire time `T`** (`0` for loose/inactive/Strained); set **`sect_support = 0` whenever `npc.sect_id == consignor.sect_id` (or consignor is player belonging to `npc.sect_id`)**; and scope `AC-MK-15`'s `>= 50%` / `>= 2`-bidder target explicitly to `T2–T3` fair-reserve lots with a calibrated rare-lot target for `T4`.

- **[BLOCKING] `R2-B7` — Rule 10 Ch. 2C / F8 / AC-MK-13b: Auction `listing_fee` Prepayment Breaks `MoneyLedger` Refund Conservation, Unspecified `fee < listing_fee` & 4-Leg Self-Transfer, & `:474` `ΔM` Error** `[economy-designer, godot-specialist, systems-designer, qa-lead, creative-director]`
  - **Problem (`market.md:145–147, 451, 458–462, 474, 480, 624` vs `money_ledger.gd:56–67, 130, 149–160`):** (1) Prepaying `listing_fee` at `T−4..T−1` directly to `sect:<holder_id>` or `burn_craft` cannot be refunded on cancel or fallen (`Closed`) sect (`sects.md:720` zeroes treasury; burned stones cannot un-burn without minting `gap != 0`). (2) `fee < listing_fee` (when `player_reserve < 0.20 × V_appraised`) and the 4-leg transfer (`npc + sect` → `seller + holder_sect`, including `winner_sect == holder_id` self-transfer returning `0` in `money_ledger.gd:60`) are unspecified. (3) `:474` states fire-season `ΔM = -5,859, player_net = +5,859` even though `115` LT moved in an earlier season (true fire-season under prepayment was `-5,974 / +5,974`).
  - **Exact Fix (CD Ruling #2):** Mirror Approved `talismans.md:393` (`sealing_job.reserved_ink`): deduct `c.linh_thach -= listing_fee; lot.reserved_listing_fee = listing_fee` at consignment (**zero `MoneyLedger` call yet**, `ΔM = 0`); restore on cancel, fallen sect, or death (before `_settle_player_purse`); require `player_reserve >= listing_fee`; at fire, restore escrow and settle **`fee_eff = max(listing_fee, floor(hammer × house_fee))`** ONCE (or `listing_fee` once if unsold) via explicit 4 integer transfer legs (skipping `from == to` and excluding self-transfers from `gross_income`), making fire-season `ΔM = -5,859, player_net = +5,859, gap = 0` exact in `:474`.

- **[BLOCKING] `R2-B8` — Rules 3, 10 / `WorldDB` / `WorldMoney`: Late `on_person_death` Hooks, Wiped `gross_income`, `WorldDB` Prefix `"a"` Collision, `_owner_ix` Bypass, & Claim-Box `place_id` Collision** `[godot-specialist, creative-director]`
  - **Problem (`market.md:49, 146–147, 462, 481, 624, 634` vs `game_session.gd:3152–3175`, `world_ticker.gd:185–197`, `world_money.gd:97–98`, `world_db.gd:29–32, 44, 232–237, 264`):** (1) Hooking `MarketAuctions.on_person_death` at `game_session.gd:3175` and `world_ticker.gd:197` runs **AFTER** `_settle_player_purse` (`:3153`) and `WorldMoney.settle_death` (`:188`), leaking refunded fees into dead purses (`gap != 0`). (2) `WorldMoney._mines` (`:97–98`) unconditionally resets `s["gross_income"] = 0.0` every season before `SectEconomy.season` (`:181`) reads it, erasing player-turn auction fees. (3) `WorldDB.TABLES` prefix `"a"` is already taken by `"event_stories"`; direct `item["owner_id"]` writes corrupt `_owner_ix`; claim-box `owner_id = place_id` collides with decaying/lootable Lost items (`world_db.gd:264`).
  - **Exact Fix:** Hook `on_person_death` strictly **before `_settle_player_purse`** (`game_session.gd:3152`) & **`estate_at_death` / `WorldMoney.settle_death`** (`world_ticker.gd:185`); accumulate fees in `sect["auction_fee_income"]` folded into `gross_income` inside `WorldMoney._mines` / `_market_income`; assign `"auctions": "c"` in `WorldDB.TABLES`; mandate `db.set_owner()` for all ownership transitions; and key claim-box items as `"claim:<place_id>:<player_id>"` (excluded from `ItemRarity.decay_lost`).

- **[BLOCKING] `R2-B9` — Rule 11 / F6, F7: Four Non-Existent / Wrong Live GDScript APIs (`0%` Elder Bidding & Compile Crashes)** `[godot-specialist, systems-designer, creative-director]`
  - **Problem (`market.md:154, 357, 361, 381, 399, 422, 432, 435, 507, 622` vs `character.gd:149`, `npc_traits.gd:1193–1206`, `world_money.gd:362, 369`):** (1) `npc.rank in ["elder", "head"]` does NOT exist — live field is **`npc.sect_rank in ["truong_lao", "tong_chu"]`** (`0%` Elder bidding as written!). (2) `sect_cost` does NOT exist — live cost is **`float(db.get_record("money", "m_stipends").get("by_sect", {}).get(sid, 0.0)) + float(sect.get("cash_costs", 0.0))`** × `cfg.money.reserve_mult` (`4`). (3) `NpcTraits.has(npc, ...)` does NOT exist — live API is **`NpcTraits.held(npc).has(...)`**. (4) `ItemSets` class does NOT exist anywhere in `src/gameplay/`.
  - **Exact Fix:** Update all four symbols in `market.md` to exact live contracts (`npc.sect_rank`, `WorldMoney` cost formula, `NpcTraits.held(npc).has(...)`, and `ItemSets.set_of(gd, named_id)` with `ItemSets` creation queued in `Dependencies` & OQ #3).

- **[BLOCKING] `R2-B10` — Rule 11 / F7 / OQ #3: `ADR-0003` Worker Pool Lacks Mirror-Duel `"m"` Opcode & `_gate` Mutex Stalls `30–50 s`** `[godot-specialist, creative-director]`
  - **Problem (`market.md:156–157, 403, 632` vs `rating_worker.gd:89–104`, `rating_service.gd:296–303`, `rating_worker_pool.gd:35, 81`, `season_batch.gd:94–120`):** Live `rating_worker.gd` only handles `"p"` and `"f"` (`rs.fight_score()`, discarding `a_end.health / health_max` & `b_end.health / health_max` needed for `g_eval`!), `RatingWorkerPool._gate` is a static `Mutex` held `30–50 s` by `_start_ratings()` (spawning a second pool stalls `End turn` up to `50 s`), and saving/reloading at `T−1` drops unpersisted evals.
  - **Exact Fix:** Add `"m"` (mirror-eval) opcode to `rating_worker.gd` (`["m", id_a, id_b, seed, swap_sides]` → `[win_code, a_hp_frac, b_hp_frac]`, un-swapping sides when `duel_idx % 2 == 1`), piggyback pre-auction tasks as an extra wave inside `SeasonBatch` (0 extra startup, 0 `_gate` stall), and persist finished `eval_cache` on the `"auctions"` `WorldDB` record (or deterministically rebuild on load).

- **[BLOCKING] `R2-B11` — Rules 3, 10, 11 / `ADR-0002`: Keyed RNG Streams Omit `game_seed` (Identical Shops Across Every Playthrough)** `[godot-specialist, creative-director]`
  - **Problem (`market.md:46, 136, 156, 610` vs `adr-0002-random-streams.md:78–82, 104`):** `mkt_stock`, `mkt_showcase`, and `mkt_eval` omit `game_seed`, violating `ADR-0002` Decision 4 (per-life streams must mix `game_seed`; only fixed-world `stock_guaranteed` stays seedless).
  - **Exact Fix:** Mix `game_seed` into all three per-life streams (`"mkt_stock:%d:%s:%d"`, `"mkt_showcase:%d:%s:%d"`, `"mkt_eval:%d:%s:%s:%d"`).

- **[BLOCKING] `R2-B12` — Rule 8 / F2: Unguarded `m.crafted[ctx.k]` Crashes or Triggers `-84%` Slippage Wipeout on Tier-0 *Phàm* Artifacts (`"artifact1"`)** `[systems-designer, creative-director]`
  - **Problem (`market.md:114, 246` vs `craft_economy.gd:48`, `artifact-refining.md:112`):** `CraftEconomy.class_of_item` maps 14/22 Tier-0 *Phàm* artifact bases (`base_value <= 20`) to `"artifact1"`, which **does NOT exist in `m.crafted`**. Unguarded `m.crafted[ctx.k]` crashes GDScript or defaults `Dp = 1.0` → `(1 + 20/1)^(-0.6) = 0.161` (`-84%` wipeout!).
  - **Exact Fix:** Add explicit missing-key fallback in Rule 8 (`:114`) & F2 (`:246`): when `not m.crafted.has(ctx.k)`, set `slip = 1.0` (matching F4 `:306`), never `Dp = 1.0` or unguarded lookup.

- **[BLOCKING] `R2-B13` — Rule 4 / F3 / AC-MK-05a: `CraftEconomy.tier_of` 1-Indexed Off-by-One, Missing `tier_mode: "scaled"` Talismans, & Wrong `diagrams.json` Filename** `[godot-specialist, systems-designer, qa-lead, creative-director]`
  - **Problem (`market.md:277–281, 610` vs `craft_economy.gd:25–30, 100`, `talismans.md:207, 215–225`, `diagrams.gd:21`):** (1) `CraftEconomy.tier_of` returns **`1..6`** (`tu_khi_dan` → `1`), so clamping `pill_band_edges` directly to `0..4` without `- 1` leaves `T0` EMPTY! (2) `:278` filters talismans by `fixed_tier == t`, emptying all `tier_mode: "scaled"` combat/prep talismans (breaking F3's own T4 example `:294`) and omitting `ItemFactory.talisman(id, qty, tier)`. (3) `:281` writes `diagrams.json` instead of **`assets/data/crafting_diagrams.json`**.
  - **Exact Fix:** Write `tier = int(r.tier) if r.has("tier") else clampi(CraftEconomy.tier_of(gd, float(r.price)) - 1, 0, 4)`; include both `tier_mode == "scaled"` (instantiated at rolled `t`) and `tier_mode == "fixed"` (`fixed_tier == t`, noting `requires_pattern` `suc_dia` exclusion) with `ItemFactory.talisman(..., tier)` queued in OQ #3; and fix `diagrams.json` → `crafting_diagrams.json`.

- **[BLOCKING] `R2-B14` — Rule 11 / F7: Stage-2B `diagram_manual` `20–100×` Scale Error, 6 Undefined Stage-1/2B Variables, Off-Element *Phù Bảo* Contradiction, & Undefined `T−4` `s_spend` Pause** `[systems-designer, qa-lead, game-designer, creative-director]`
  - **Problem (`market.md:147, 152–164, 177, 396–413` vs `formations.md:166–174`, `crafting_diagrams.json:65–95`, `spirit-beasts.md:103, 129`):** (1) `fit(d)` in Formations is `0..100+` (`10..20+`/node), so `clamp(fit(d) - best_known_fit, 0, 1)` saturates at `1.0` on any `+1` diagram and omits `realm_min`/`skill_min`/`N <= slot_count`. (2) Six Stage-1/2B variables/schemas are undefined or mismatched: `item_tags`/`npc_build_tags` (plus empty-tag universal armor → `0.0`), `grade_gap`/`min_level` (`talisman_pattern` uses `rarity`, not `grade`), `rarity_or_tier_fit` + egg/brood realm gates, `current_main_tier` on `secret`/`body` `cong_phap` + `names: Array`, and `Linh Căn Quả` lacking `max_uses`. (3) Stage 1 (`fit_raw >= 0`) rejects off-element *Phù Bảo* (`-0.35 < 0`), contradicting Stage-2B `:163`'s `max(0.0, elem_match)`. (4) `s_spend` pause (`:147, 177`) targets "finalists" at `T−4` before consignments close (`T−1`) and hits `9–10` of `37` venues every season.
  - **Exact Fix:** Normalize `diagram_manual` to `clamp((fit(d) - best_known_fit) / max(20.0, best_known_fit), 0.0, 1.0)` with usability gates; define all 6 extractors/formulas explicitly; clamp `elem_match >= 0.0` on *Phù Bảo* in Stage 1 (`pb.sealed_element`, `max(1, max_charges)`); and scope `s_spend` pause deterministically to `realm >= 2` NPCs in the **7 Great Seats'** regions during `T−4..T−1` (verified in `AC-MK-15`).

- **[BLOCKING] `R2-B15` — Rule 10 Ch. 2C / F8: Player-Attended English Bidding Opening-Bid Bug (`WTP == reserve`), `+1` Griefing, & Stale Sequential `WTP_eff`** `[systems-designer, creative-director]`
  - **Problem (`market.md:456, 459`):** (1) Requiring `WTP_eff > current_bid` when `current_bid` starts at `opening_bid = reserve` makes an NPC with `WTP_eff == reserve` never bid (leaving a lot UNSOLD that NPC-only `:455` clears!). (2) Unrestricted `current_bid < bid <= WTP_eff` permits `+1` stone griefing to dodge `step(b)`. (3) Sequential lots `i+1..N` omit recomputing `WTP_eff` and slot occupancy after Lot `i`.
  - **Exact Fix:** Distinguish "no leader yet" (`WTP_eff >= reserve`, opening bid `= reserve`) from "leader exists" (`WTP_eff > current_bid`), restrict partial final bids strictly to **all-in** (`bid == max_affordable` iff `current_bid < max_affordable < current_bid + step(current_bid)`), and recompute remaining finalists' `WTP_eff` and winner slot occupancy before Lot `i+1`.

- **[BLOCKING] `R2-B16` — Rule 2 / F5 / UI / AC-MK-10a: Z1 Compact Graded Display Physically Overflows `112 px` AND `144 px` Box** `[ux-designer, systems-designer, creative-director]`
  - **Problem (`market.md:339–341, 351, 618` vs `hud.md:277, 914–917`):** `hud.md:277` reserves `144` / `112` layout px total for Z1 `Linh thạch` (leaving only `~68 px` normal / `~58 px` compact for value text beside the `32 px` medallion + `▲`). `"1 Cực 23 Thượng"` (`~132 px` text / `~186 px` total) and EN `"1 Supreme 23 High"` (`~148 px` text / `~202 px` total) overflow both widths by `66–90%`!
  - **Exact Fix:** In Z1 Graded mode, format **top-1 denomination with 1 decimal + compact 1–2 char tier code**: VI `H / Tr / Th / C` (`"67H"`, `"45,6Tr"`, `"23Th"`, `"1,2C"`, `<= 52 px`), EN `L / M / H / S` (`"67L"`, `"45.6M"`, `"23H"`, `"1.2S"`, `<= 44 px`), keeping Z1 Plain mode verbatim to `hud.md:277` (no unit text, `k/M` above `99,999`) and printing the full 4-tier Graded string + exact integer in tooltips & AccessKit.

- **[BLOCKING] `R2-B17` — UI Requirements / AC-MK-11a: `MarketWindow` `1280×720` Chrome Overflow, Non-Existent Dual Width, Wrong Chip Order, Impossible `UiScale 150% @ 1280×720`, & `14 px` Panel Badge Violation** `[ux-designer, qa-lead, creative-director]`
  - **Problem (`market.md:560, 564–566, 574, 620` vs `ui_windows.json:9, 34`, `ui_scale.gd:27–37`, `accessibility-requirements.md:89–90, 96`):** (1) `"50% standard, 62% when wide"` does not exist in `ui_windows.json:9`. (2) 6 header items + 4 tabs + search + 9 chips + collapsed Selected pane consume `~560–620 px` of Z6's `~538 px` height at `1280×720`, leaving **`0 px`** for item rows! (3) `Trận đồ` is listed 7th instead of `ui_windows.json:34`'s **3rd**, and `artifact_blueprint`/`talisman_pattern`/`beast_egg`/`insect_brood` have no assigned chips. (4) `UiScale 150% @ 1280×720` is impossible (`ui_scale.gd:27–37` caps at `100%`), `75%` intentionally drops text below `16 px` (`accessibility-requirements.md:96`), and `14 px` panel labels/badges violate `accessibility-requirements.md:89–90` (`16 px` floor for all panel text/badges; `14 px` strictly tooltip/Breakdown secondary lines).
  - **Exact Fix:** Commit `MarketWindow` to single `ui_windows.json` width **`0.62`**; trim header to 2 compact rows (move Pawn remaining allowance into Pavilion sub-header + Pool tooltip; show Search/Chips only on Buy/Sell; collapse Selected into a compact bottom bar/drawer below `1500 px`); match `ui_windows.json:34` order and map all 4 sub-kinds; fix scale matrix (`1280×720` at `75%/100%`, `1920×1080` at `75%/100%/150%`, text floors enforced at `>= 100%`); and restore `>= 16 px` for all panel text/badges (`>= 14 px` tooltip/Breakdown secondary lines only).

- **[BLOCKING] `R2-B18` — UI Requirements / AC-MK-11b: 3-Level Barter Nesting, Broken Player Boot, Dead-End Claim Box, Missing Auction Controls, Hidden Escrowed Inventory, Missing `Confirm in place`, & Broken `Esc` Stack** `[ux-designer, creative-director]`
  - **Problem (`market.md:49, 51, 146, 561–562, 570, 575, 621` vs `interaction-patterns.md:35, 258–267, 277`, `hud.md:222–224`, `inventory.md:156, 214`):** (1) Embedding Barter Tray inside `CharacterWindow → Interact → Trade` is 3 levels deep (violating `interaction-patterns.md:35, 277`); boot slider omits player-to-NPC boot (`0..c.linh_thach`); missing `"Appraising…"` busy state, stale-appraisal warning, empty-cash copy, Rule 9 note, and `0.55×` provenance badge. (2) Place Claim Box has zero collection UI/banner/Z1a alert. (3) Auction House omits Consignor Spectator mode, Opening-Bid / player `"All-In Bid"` controls, and `Back to map` mid-auction leave confirmation. (4) `owner_id = "auction:<id>"` hides consigned items from `GameQuery.inventory`, contradicting `AC-MK-11b`. (5) Missing `Confirm in place` on outside-territory *chân truyền* (`-40` standing F16 risk) & Showcase buy (`64.5%` spread), multi-warning merge rule, and incomplete `Esc` priority stack.
  - **Exact Fix:** Promote `Trade` to a Z6 `BarterWindow` panel (`0.62` width, two-way `SpinBox` + `"Match Balance"` boot, `"Appraising…"` async state, stale indicator, empty-cash/Rule 9/`0.55×` notices); add `MarketWindow` Claim Box banner + `"Collect"` + Z1a alert; add Auction Spectator, Opening/All-In bid, & `Back to map` leave confirm; project `consignor_id == player_id` rows into `GameQuery.inventory` as read-only `Consigned` entries; add triggers (6) *chân truyền* & (7) Showcase buy to `:570` with single merged prompt; and pin exact `Esc` stack (`tooltip → armed Confirm → inline chooser/input → deselect row → close panel`).

- **[BLOCKING] `R2-B19` — Acceptance Criteria (`AC-MK-01` – `AC-MK-15`): `19 / 21` ACs Fail Audit — False Part A `AC-MK-03`, Vacuous `AC-MK-05b`, Accessibility/Phase Failures, `8` Over-Bundled Mega-ACs, & `12` Uncovered Rules** `[qa-lead, ux-designer, creative-director]`
  - **Problem (`market.md:603–626` vs live `tests/`):** (1) **Factually false Part A `AC-MK-03`:** cites `tests/integration/economy/` (only `money_conservation_test.gd`, zero `Market.buy`/`sell` calls! Actual tests are in `tests/unit/economy/market_shop_test.gd`) and falsely claims `turnover_player` & `buy` `MoneyLedger` transfer pass (`0` assertions in `tests/`). (2) **Vacuous `AC-MK-05b`:** `pool[g] >= 10 × unit_value` gives `units = 0` on real markets (passes without filter!) and never tests unknown `place.kind` on `_place_demand` (`market.gd:300`, returning `0.0`!). (3) `AC-MK-05a` contradicts F3 `:271–272` on `town` pouches & `market` patterns/eggs/broods; `AC-MK-09a` omits required fixture params & `k` bounds / `unit == 1` exit; `AC-MK-07` misses equal-`sf`, unclamped `_charm` under `b_pct > 0`, small-`V` single-round, live `st`, & `st <= -30` non-refusal; `AC-MK-11a/b` contradicts `accessibility-requirements.md:96`, bundles Phase C1 + C2, and omits `4.5:1`/`3:1` contrast, `Ctrl+F` IME, Coblis colorblind, Reduced Motion, & `AC-TG-50`; `AC-MK-14` is subjective; `AC-MK-15` omits `:536, :539` affordability & Pawn share assertions. (4) **12 critical rules have ZERO AC coverage** (Save/Load `shelf_protected` vs `sealing_job == null` orphan sanitizer, Showcase 2-year expiry/sweep/`buy_showcase`/`T2 g <= 1` exclusion, `s_spend` pause, off-screen & `combat_rankings.enabled == false` proxy, `_exec_trade` Tier-1/2 split, live `st` & `st <= -30`, `listing_fee` cancel/fallen/unsold/`fee < listing_fee`/off-market & claim-box collection, player-attended bidding/tie-breaks/`consign_max_lots`, `(fit_raw < 0, g_eval > 0)` / `collector_or_heir_fit` / `ADR-0002` mirror determinism, Barter `MoneyLedger` settlement & `origin_market`, off-continent Pawn & raw fallback, and `AC-MK-15` affordability/Pawn share).
  - **Exact Fix:** De-bundle all 8 mega-ACs into atomic, phase-tagged, fixture-pinned criteria (`AC-MK-01..04` factual Part A; `05a/b/c`, `06`, `07a/b`, `08a/b/c/d`, `09a/b`, `10a/b`, `11a/b/c` [Phase C1 Market, Phase C1 Barter, Phase C2 Auction], `12a/b`, `13a/b/c/d`, `14`, `15`) covering every single invariant above.

---

#### Recommended Revisions (16 Items)

- **[RECOMMENDED] `R2-R1` — Rule 11 / UI: Barter Stage-2 Mirror Eval (`~74–140 ms`) Must Run Off-Main-Thread via `BackgroundCall` (`ADR-0006`)** `[godot-specialist, ux-designer]`
  - **Fix:** Replace `:157`'s underestimated `~35–50 ms` with measured `ADR-0003:118` `6 × 12.3 ms = ~74 ms` (`100–140 ms` editor) and mandate running `"Propose / Appraise Barter"` as an asynchronous `BackgroundCall` read-only job (never synchronously on the UI thread).
- **[RECOMMENDED] `R2-R2` — Rule 11: `CombatPower.controlled` Attribution, Stage-1 Gate Clarification, & Fresh Clone-`B` `StatSheet`** `[godot-specialist]`
  - **Fix:** Attribute `single_artifact` to `CombatPower.controlled` (not `EquipSlots.assign`), clarify `item.tier <= npc.realm_index` is Stage 1's own usability gate, and state explicitly that clone `B` builds a fresh `StatSheet` via `builds.sheet_of(clone_B)` against an existing `db` item ID without mutating `db`.
- **[RECOMMENDED] `R2-R3` — Rule 10 / Save-Load (`#5`): JSON Float Coercion & `String` Keys for `"auctions"` Table** `[godot-specialist]`
  - **Fix:** Specify `String`-only Dictionary keys and explicit `int(...)` normalization on load/read for `"auctions"` integer fields (`fire_season`, `reserve`, `reserved_listing_fee`, `hammer`).
- **[RECOMMENDED] `R2-R4` — Rules 3, 10 / F6: Snapshot `pool_start_of_season`, Guard `pawn_season_cap >= 1`, Exclude Forbidden Manuals from Showcase, & Map `buy_pl ↔ m.player.bought_g`** `[godot-specialist, systems-designer]`
  - **Fix:** Queue snapshotting `m["pool_start_of_season"]` at end of `WorldMoney.season()` / `WorldBuilder._step_money()`; floor `pawn_season_cap` at `max(1, floor(0.25 × pool_start_of_season))` when `pool_start_of_season >= 1` (else `0`); exclude outside-territory `×1.5` forbidden manuals from entering public Showcase pedestals (pinning rounding `max(1, floor(V_appraised × pawn_rate × 1.5))`); and map `buy_pl[m, g] ↔ m.player.bought_g[cid][good]` in OQ #3.
- **[RECOMMENDED] `R2-R5` — Rule 3 / OQ #3: `_pass_season` `ensure_stock` Ordering & `_guard()` `"reason"` Field** `[godot-specialist]`
  - **Fix:** Place `ensure_stock` strictly **after** `ticker.tick()` in `GameSession._pass_season` (`game_session.gd:725`) so `restock_raw` sees the new `m.season`; add `"reason": "event_waiting"` to `GameSession._guard()` and enforce Look-only on `interact` Barter commits too.
- **[RECOMMENDED] `R2-R6` — UI / Rule 7: Composite `GameQuery.market_view` (Single `StatSheet` Build) & Live `c.nurtured_id` Fallback** `[godot-specialist]`
  - **Fix:** Specify a composite `GameQuery.market_view(s, place_id)` building `s.sheet()` once per refresh (`O(1)` vs `O(N_items)`), and note `c.natal_item_id` fallback to `c.nurtured_id` in OQ #3(i) until `#16`'s migration lands.
- **[RECOMMENDED] `R2-R7` — Rule 4 / F3 / Dependencies: Promote `T2–T4` Repeatable Pill Recipes to Hard Content Prerequisite & Add Optional Sub-Pool Skip Guard** `[game-designer, systems-designer]`
  - **Fix:** Live `items_recipes.json` has 0 repeatable `T2–T4` pills (making Great-Seat pill shelves collapse to 2 Foundation pills); promote `T2–T4` repeatable recipes in `#15` to a Hard Content Prerequisite in `Dependencies`/OQ #2, and add graceful `0`-spawn skip when optional sub-pools are empty prior to `#16/#18/#19` data landing.
- **[RECOMMENDED] `R2-R8` — Rules 4, 10, 11 / F6: Unwired Schemas (`storage` Kind & `r >= 3` Rings, `beast_egg`/`insect_brood` `value_of`, Authored `T0–T1` `cong_phap`, *Phù Bảo* `+1`/`+2` Gap, & `artifact_blueprint` `#16:68` Alignment)** `[systems-designer, economy-designer]`
  - **Fix:** Queue `storage` item kind/schema & `beast_egg`/`insect_brood` `value_of` wiring in OQ #3; add `rarity >= 3` storage rings to `is_non_fungible`/Rule 9/F6/Stage-2B (`0.65` if strictly larger capacity); widen Stage-2B `:159` to all Tier-2 `cong_phap` (incl. authored `T0–T1`); align `:152` and `:163` *Phù Bảo* gap rules; and align `artifact_blueprint` valuation with `#16:68` under `R2-B1`.
- **[RECOMMENDED] `R2-R9` — Rule 10 Ch. 2A: *Vạn Bảo Lâu* Pawn Overflow & `0`-Slot Settlement Forwarding** `[game-designer]`
  - **Fix:** Specify that Tier-2 pawns at `0`-slot settlements (`village`/`town`/`sect_hall`/`minor_seat`) forward to the regional market's primary `great_seat`/`city` vault, and pawns exceeding visible Showcase slots (`2`/`4`) queue FIFO in `"vault:<place_id>"` for Showcase or next Phase C2 Auction (preserving Pillar 5).
- **[RECOMMENDED] `R2-R10` — Rules 5, 10 Ch. 2C: Rule 18 Great-Seat / Relocation Signposting & Remote Consignment Settlement** `[game-designer]`
  - **Fix:** Signpost which Great Seat stocks a player's element par manual (and chronicle any seasonal Embargo/fall relocation); confirm that absent-player consigned lots resolve via NPC-only clearing, remit proceeds to purse + Season Summary, and route unsold lots to the settlement's place claim box.
- **[RECOMMENDED] `R2-R11` — Rules 3, 8, 10: Wire `sects.md` Rule 23a F16 Leak on Outside-Territory Barter/Auction & Clarify `AC-RE-39` Scope** `[economy-designer]`
  - **Fix:** Trigger `sects.md` F16 leak discovery on ALL outbound sales/barters/auctions of `sect_owner_id != ""` manuals outside owner territory; clarify in `:539` that `pawn_season_pool_frac = 0.25` guards against repeatable non-*Phù Bảo* Pawn dumps while single-unit crafted/*Phù Bảo* `AC-TG-26` sales keep `Confirm in place` shortfall semantics.
- **[RECOMMENDED] `R2-R12` — Formulas F1/F5/F6/F7/F8 & OQ #3: Complete Variables Tables, Defensive Guards, & `buy_price_raw`/`sell_price_raw`** `[systems-designer]`
  - **Fix:** Populate missing formula symbols across F1/F5/F6/F7/F8 Variables tables (plus 4-row EN/VI unit table in F5 and explicit `sects.md` F3 / `AC-RE-60` back-link for `khach_khanh` exclusion); guard `base.get("base_value", 1)` in F6 and `max(1.0, hp_max)` in F7; and add `EconomyRules.buy_price_raw`/`sell_price_raw` to OQ #3.
- **[RECOMMENDED] `R2-R13` — UI Requirements: Auction `listing_fee` Credit Copy, `T−1` Cutoff, Non-Blocking `#23` News, Remote Z1a Click, & Season Summary** `[ux-designer]`
  - **Fix:** Print `"2% deposit now · credited to 10% fee if sold · refunded if cancelled before T · forfeited if unsold"`, pin `T−1` cutoff, state `#23` notices are non-blocking News lines (never Z7 modal cards), route remote Z1a clicks to map pan + consignment summary, and log skipped/remote outcomes in Season Summary (`hud.md:733`).
- **[RECOMMENDED] `R2-R14` — UI Requirements: Complete Keyboard/IME/Gamepad, AccessKit Live Regions, Colorblind Barter Meter, & Reduced Motion Parity** `[ux-designer]`
  - **Fix:** Extend IME/hotkey suppression to Auction Reserve, Custom Bid, and Barter Boot numeric fields; add `Ctrl+Tab`/`Alt+←/→`/`Ctrl+C` & gamepad controls; specify polite vs assertive `Control.accessibility_live` for search count, armed Confirm, Barter verdict, and tab `", selected"`; add `✓ Will accept / ✗ Short by X` colorblind backup; and wire all animations (incl. Z1 loss flash → `"−X"`) through `hud.md:870`'s central motion helper.
- **[RECOMMENDED] `R2-R15` — UI Requirements & UX Flag: Complete Handoffs (`game-menu.md`, `barter-window.md`), `Breakdown` Completeness, & Barter `Will / won't badge`** `[ux-designer]`
  - **Fix:** Add `design/ux/game-menu.md` (persisted `spirit_stone_format`), `design/ux/barter-window.md` (or shared in `market-window.md`), and concise deltas for `inventory.md`/`hud.md`/`accessibility-requirements.md` to `:578`; add `0.55×` provenance cap & remaining Pawn cap to `Breakdown` (`:552`); and show `#30`'s `Will / won't badge` + attitude lever on Barter entry.
- **[RECOMMENDED] `R2-R16` — Rule 6 / Tuning Knobs: Document Late-Game `sell_price_pct` Saturation (`mi_luc = 100, st = 100`)** `[game-designer, economy-designer]`
  - **Fix:** Document explicitly in `Tuning Knobs` and `Breakdown` (`"Capped at 0.792× max retail ratio"`) that `(1 + ch) × sts = 1.32` already saturates `f_sell_ceil` at max Presence + max Standing (or optionally grant a bounded non-arbitrageable Tier-2 fee/Showcase affinity within the `0.55 / 1.15 / 1.215 / 1.25 / 1.80` ladder).

---

#### Nice-to-Haves / Suggestions (8 Items)

- **[NICE-TO-HAVE] `R2-N1` — F8 / `entities.yaml:3374`: Defensive `posmod` for Auction Staggering** `[godot-specialist, systems-designer, creative-director]` — Live `rng_utils.gd:78–82` masks `& 0xFFFFFFFF` (unsigned), so `% 16` is safe for `S_abs >= 0`, but writing `posmod(S_abs + RngUtils.stable_hash(place_id), 16) == 0` guarantees GDScript/Python parity even on synthetic negative years.
- **[NICE-TO-HAVE] `R2-N2` — Godot 4.7.1 Implementation Hygiene (`ADR-0001:31, 251`)** `[godot-specialist]` — Keep plain `Dictionary` / typed `RefCounted` classes (avoid unverified `Dictionary[K, V]`) and explicit return types on overridden methods in `ItemSets` and `MarketAuctions`.
- **[NICE-TO-HAVE] `R2-N3` — Rule 10 (`:129`): Allow `T2 grade <= 1` Rolled Artifacts in Direct NPC Barter** `[game-designer]` — Keep them excluded from Showcase & Auctions without blocking bartering a `T2` *Hạ phẩm* blade to a needy NPC.
- **[NICE-TO-HAVE] `R2-N4` — Rule 11 (`:162`): Label `ngu_thu == 0` as NPC Preference, Not Hatching Gate** `[game-designer]` — Clarify `spirit-beasts.md:103, 129` imposes no `ngu_thu` gate on hatching; `ngu_thu == 0` here is purely an NPC build-focus preference filter.
- **[NICE-TO-HAVE] `R2-N5` — Minor Formula/Pool Cleanups** `[systems-designer]` — Fix F4 Output Range (`:324`, `entities.yaml:3297`) to `max(1, floor(0.60 × value_of))` for `value_of = 1`; exclude universal starter `"truong_xa"` (`crafting_diagrams.json:52`) from `diagram_manual` shelves; guard `max_uses` lookup on `treasure` items (`linh_can_qua`).
- **[NICE-TO-HAVE] `R2-N6` — Visual/Audio (`:545–546`): Art Bible Contrast & `PlaceholderArt` Precision** `[ux-designer]` — Specify regular-weight item names (people bold), `#E88A78` light cinnabar on dark wood (`#84191B` banned at `1.9:1`), `#5E4316` gilt on parchment (`#C9A25A` banned at `1.5:1`), and `PlaceholderArt` stripes on missing rival bidder medallions.
- **[NICE-TO-HAVE] `R2-N7` — UI Localization & Wiki Hint Persistence** `[ux-designer]` — State `30–40%` VI/EN expansion headroom (`tr()` everywhere) and confirm first-use `Breakdown`/`Plain–Graded` hints remain readable in the in-game wiki (`accessibility-requirements.md:144`).
- **[NICE-TO-HAVE] `R2-N8` — Minor Part A / AC Polish** `[qa-lead]` — Fix `AC-MK-04` line ref (`363–366`), add `attend_auction` & `0`-season/no-mutation assertion to `AC-MK-10b`, and note live `market_stock_test.gd` runs `120` seeds for `AC-MK-02`.

---

### Specialist Disagreements & Creative Director Adjudications

1. **Grade-2 → Grade-3/4 Artifact Price Inversion & `#16` Crafting Alignment (`R2-B1` — USER CONFIRMATION REQUIRED):**
   - *`game-designer`:* Re-open Round 1 Choice #2 and compress `#13` `items_artifacts.json` `grade.value_mult` globally + raise Showcase to `1.75–1.85×` (Option A preferred; `#20`-local bridge + `#16` fuel back-link as Option B).
   - *`economy-designer`:* Global F6 `appraisal_grade_mult = [1.0, 2.0, 4.0, 6.0, 9.0]` + `#16` Unbound fuel back-link *(CD rejected: pushes `T4 G4` unique to `864k = 72% M_0` and creates cross-tier inversions `T1 G4 1,440 > T2 G0 1,200`)*.
   - *`systems-designer`:* Bridge `T0–T1` `[1, 2, 4, 6, 8]` while keeping `T2–T4` on `power_mult` *(CD rejected as written: inverts `T1 G4 1,280 > T2 G0 1,200`, keeps `#16` Unbound Forging money-losing, and lets `1.55×` Showcase undercut `#16` Bound Named Forging)*.
   - *`[creative-director]` Adjudication (Present to User Before Round 3 Rewrite):* **Recommend Option A — compress `#13` `grade.value_mult` globally to `[1.0, 1.35, 1.9, 2.8, 4.0]`** (`tier2_class_mult = [1.0, 1.20, 1.45]`, Showcase **`1.80×`**, no auto-spawn of `grade >= 3` or unique items on Showcase): single source of truth (`item.value == V_appraised`), zero cross-tier inversions (`T1 G4 640 < T2 G0 1,200`; `T4 G4` unique `348k = 29% M_0`), solvent `#16` Unbound Forging, and Pillar-3 protection for `#16` Bound Named Forging (triggers `WorldEconomy._calibrate()` already gated by `#16` Rule 11). **Option B** (`#20`-local `T0–T1` `[1, 2, 4, 5.5, 7]` + `1.85×` Showcase + mandatory `#16` Unbound fuel amendment) remains available if `#13` must stay frozen.

2. **`listing_fee` Escrow Mechanism (`R2-B7`):**
   - *`economy-designer` & `godot-specialist` Option A:* Player-side `reserved_listing_fee` mirroring Approved `talismans.md:393` `sealing_job.reserved_ink` (zero `MoneyLedger` changes).
   - *`qa-lead`, `systems-designer`, & `godot-specialist` Option B:* Dedicated `"escrow:<auction_id>"` holder in `MoneyLedger._find_slot`.
   - *`[creative-director]` Ruling:* **Adopt Option A (player-side `reserved_listing_fee`)** with `player_reserve >= listing_fee`, pre-`_settle_player_purse` death cleanup, and single settlement at fire (`fee_eff = max(listing_fee, floor(hammer × house_fee))`, 4-leg self-transfer no-op). Reuses the proven Approved `#18` pattern with zero `MoneyLedger` schema changes.

3. **Permanent `max_uses` Pills (`R2-B2`):**
   - *`game-designer`:* Ban from auto-Showcase + `qty == 1` splitting.
   - *`economy-designer` & `qa-lead`:* Also cap Tier-2 `WTP_mult` to preserve Alchemy Rule 12 Formula J (`<= 1.80`).
   - *`[creative-director]` Ruling:* **Combine all three** — ban `max_uses` pills from auto-generated Showcase, mandate `qty == 1` splitting across all Tier-2 channels, and set `max_uses` `upgrade_cap = 0.79` (`<= 0.79×` Barter / `<= 0.71×` Auction net).

4. **`"Already Known"` / `shelf_origin` `0.55×` Cap (`R2-B3`):**
   - *`game-designer`:* Drop `"already known"`; keep `shelf_origin: true` + `market_bought: true` on non-consumed `cong_phap` + `bound: true` on `#30:96` `Ask for teaching`.
   - *`economy-designer`:* Also stamp `shelf_origin: true` on Sect-Library purchases (`0.80×` at `st = +100`).
   - *`[creative-director]` Ruling:* **Combine both** — drop `"already known"`, stamp `shelf_origin: true` on Tier-1 Stall & Sect-Library manuals/blueprints/diagrams/patterns, `market_bought: true` on non-consumed `cong_phap`, and queue `bound: true` on `#30:96` `Ask for teaching`.

5. **Barter Gate & Auction Reserves (`R2-B5`):**
   - *`game-designer`:* Relax Barter entry to `warm` (`att >= 10`) + lower swap spread.
   - *`economy-designer`:* Raise Auction reserves (`house 1.15`, `npc 0.85`) to stop same-city Auction-Snipe→Barter flips.
   - *`[creative-director]` Ruling:* **Adopt unified re-laddering** — `Pawn (0.55×) < Barter Bid (1.15×) < Auction Net (1.215×, gross cap 1.35×) < Barter Ask (1.25×) < Showcase (1.80×)`, Barter entry **`warm` (`att >= 10`)**, `house_reserve_mult = 1.15`, `npc_reserve_mult = 0.90`, plus 4-season `0.80×` Barter resale cap via `auction_bought_s`.

6. **`stable_hash % 16` Signed-Modulo Severity (`R2-N1`):**
   - *`systems-designer` (`R2-SD-B6`):* Flagged signed 64-bit `% 16` risk as Blocking.
   - *`godot-specialist` (`R2-N1`):* Verified live `src/core/rng_utils.gd:78–82` masks `& 0xFFFFFFFF` (unsigned `[0, 2^32 - 1]`).
   - *`[creative-director]` Factual Resolution:* **Downgrade to Nice-to-Have (`R2-N1`)** — keep `posmod(S_abs + RngUtils.stable_hash(place_id), 16) == 0` as defensive GDScript/Python parity polish.

---

### Senior Verdict `[creative-director]`
The Two-Tier Market vision remains creatively strong and aligned with all 5 Pillars, and Round 1 locked down the macro structure, F1 stall bounds, and *Phù Bảo* F4 parity cleanly. However, Round 2's full 6-specialist + live-code audit surfaced **19 Blocking defects** — including the Grade-2 → Grade-3/4 artifact price cliff & `#16` forging break, 4 live money-printing/embezzlement exploits, `listing_fee` refund conservation and death-hook ordering bugs, 4 wrong/missing live GDScript APIs (`0%` Elder bidding), `ADR-0003` worker pool & `ADR-0002` `game_seed` mismatches, F2/F3/Stage-2B formula bugs, physically impossible Z1/Z6/`UiScale` UX specs, and `19/21` failing ACs (with factually false Part A `AC-MK-03`). Present **User Decision #1** (Option A global `#13` `grade.value_mult` compression `[1.0, 1.35, 1.9, 2.8, 4.0]` [Recommended] vs Option B `#20`-local bridge + `#16` fuel back-link), apply Creative Director Rulings #2–#6 and all 19 Blocking fixes, sync `design/registry/entities.yaml`, and run Round 3 `full` `/design-review`.

### Verdict: MAJOR REVISION NEEDED

Reviewed-Content-Hash: design/gdd/market.md 2da05df6ef91b2e7a0cc0d0e158d5c03c0d19e89
Reviewed-Content-Hash: design/registry/entities.yaml 3f9566aa0839fdc184f42f50e10856e4780ae460
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/regional-economy-trade.md 9257bff46dc73ef5a8edc524933e48acffcc42f3
Reviewed-Content-Hash: design/gdd/trade-goods.md 4114de5549c4bfffef3fe811c59a175c6cac4188
Reviewed-Content-Hash: design/gdd/artifact-refining.md 436cea9def3ff95d5c1fdb9bd6251c9f0b10ba8a
Reviewed-Content-Hash: design/gdd/talismans.md 24d823c2b0ccdac8985ae020207073ef14e57a2a
Reviewed-Content-Hash: design/gdd/spirit-beasts.md fd0a9511aacc26d8747f64e5095b4428b9ae453e
Reviewed-Content-Hash: design/gdd/cong-phap.md 3d612c96519e35cf5d52bec0fb420d88d8b78c32
Reviewed-Content-Hash: design/gdd/modifiers.md db9046bdd222e76820aa96ede583f73dea409acd
Reviewed-Content-Hash: design/gdd/power-rankings.md 0dbfc8e4d22fe0b710ec106ed713318d981ffb6f
Reviewed-Content-Hash: design/gdd/sects.md 1d2b81c7d9df97dc754c278db062fa4d317df4c1
Reviewed-Content-Hash: design/gdd/npc-interaction-dialogue.md 421c43be7473a396be22340313873406f35cc6ca
Reviewed-Content-Hash: design/gdd/item-database.md deecc2e2f9d9cc9e3d07ff0f5ee2b62af610bb42
Reviewed-Content-Hash: design/gdd/canh-gioi.md 0895674473ce7c4144af8cd36832e246e0263345
Reviewed-Content-Hash: design/gdd/alchemy.md f1c493503acf3471d11d9c16940387721eea9abd
Reviewed-Content-Hash: design/gdd/formations.md 3a3b92ce1f71d2b406b26e90bad864bae3068c00
Reviewed-Content-Hash: design/ux/hud.md 52ed4ca1a3fa21f9cf00435ee1761e7842247273
Reviewed-Content-Hash: design/ux/inventory.md 199fa75f80c1cd1f117c1b8426c3fdd0da583126
Reviewed-Content-Hash: design/ux/interaction-patterns.md f6e8343efb47aaa5f76b8aed552a1b7e54698d59
Reviewed-Content-Hash: design/ux/character-sheet.md 3c70ddcbf05daf177762502c96937411fd3888ee
Reviewed-Content-Hash: design/ux/province-panel.md 88efc9239093cdee19ec7012fa4ccb1e37e60c60
Reviewed-Content-Hash: design/accessibility-requirements.md 26a4d001869a6b2b8bfb68aae722594640aaae34
Reviewed-Content-Hash: design/art/art-bible.md b78c36b60550296d7580b427322da0d823f1af34


---

## Round 3 (full) — 2026-11-29 — Verdict: NEEDS REVISION
Review mode: full · Workflow: standard
Workflow tier: standard
Scope signal: XL (producer should verify before sprint planning — 27 system dependencies, 8 formulas, cross-cutting economy/crafting/combat-worker/UI/save-load integration; Phase C1 [Tier-1 + Option A + Pavilion + Barter] vs. Phase C2 [Staggered Auctions + `SeasonBatch` `"m"` opcode + Claim Box] split and dedicated ADR remain mandatory before coding)
Specialists: economy-designer, game-designer, systems-designer, ux-designer, godot-specialist, qa-lead, creative-director
Re-review: Yes — prior verdict was MAJOR REVISION NEEDED on 2026-11-29 (Round 2: 19 Blocking, 16 Recommended, 8 Nice-to-Have)
Blocking items: 16 | Recommended: 14 | Nice-to-Have: 12
Summary: Round 3 marks a decisive inflection point from Round 2 (`MAJOR REVISION NEEDED` → **`NEEDS REVISION`**): all 6 specialists and the Creative Director confirm the Two-Tier Market creative vision, Option A global `#13` `grade.value_mult = [1.0, 1.35, 1.9, 2.8, 4.0]`, monotone 5-band no-flip ladder (`0.55 < 1.15 < 1.215 < 1.25 < 1.80`), universal F1 retail bounds (`0.56`/`1.32`), origin-based provenance flags, per-sect Elder Bidding with anti-embezzlement ban, `CraftEconomy.tier_of - 1` & missing `"artifact1"` guard, `game_seed` keyed RNG, and factual Part A ACs (`4/4` PASS; overall AC pass rate jumped `2/21` → `19/29`) are cleanly resolved with zero strategic dilemmas open. Remaining work consists of 16 surgical engine-timing, live-schema, pixel-budget, and AC-calibration blockers (multi-lot `reserved_listing_fee` per-lot restore timing, `WorldTicker` `player = null` & season-`T` open-window race, `on_person_death` missing `player: Character` & Claim Box orphaning, `SeasonBatch` one-season-late lag & `"m"` synthetic-key contract, `GameSession._guard(false)` Look-only bypass, `WorldBuilder._step_money()` Turn-1 `pool_start_of_season` order, missing `sect["auction_fee_income"] = 0.0` reset, `max_uses` House-lot `0.79 < 1.15` dead reserve & `entities.yaml:3359` drift, `#30` `_exec_trade` raw-good haggle exemption, updated `spirit-beasts.md` `egg.realm_index` & 1-per-species colony ban, 5 live Stage-1/2B schema bugs incl. `cong_phap` `origin == "authored"` & `cp.names == []` Body manuals, Stage-1 `K_bidders = 8` truncation dropping crafters/tamers, live `ResourceBox` Z1 right-clipping, `MarketWindow` `1280×720` chrome overflow, `hud.md` gamepad `LB/RB` & Full-Screen clickable rival conflicts, and 4 live-data AC calibrations).
Prior verdict resolved: Partial (significant convergence — 9/19 R2 Blocking, 12/16 R2 Recommended, 8/8 R2 Nice-to-Have, and 4/6 CD Rulings fully resolved; remaining defects are surgical drop-in fixes)

---

### Completeness: 6/6 REQUIRED sections present (`standard` tier; 8/8 total including 2 advisory)
Deterministic `gdd-structure-check.sh` output: `PRESENT: Overview,Player Fantasy,Detailed Rules,Formulas,Edge Cases,Dependencies,Tuning Knobs,Acceptance Criteria` (`0` absent, `0` placeholders).
- **REQUIRED at `standard` (6/6 present):** Overview, Detailed Rules (`## Detailed Design`), Formulas (required because numeric rules exist), Edge Cases, Dependencies, Acceptance Criteria.
- **ADVISORY at `standard` (2/2 present):** Player Fantasy, Tuning Knobs.

### Dependency Graph
Every system listed in `## Dependencies` (`market.md:575–590`) and `## Cross-References` (`:663–676`) verified on disk under `design/gdd/`:
- ✓ `regional-economy-trade.md` (`#43`), `trade-goods.md` (`#45`), `world-database.md` (`#3`), `save-load.md` (`#5`), `item-database.md` (`#13`), `time-and-turn.md` (`#4`), `sects.md` (`#26`), `modifiers.md` (`#40`), `character-stats.md` (`#7`), `combat.md` (`#21`), `power-rankings.md` (`#44`), `npc-interaction-dialogue.md` (`#30`), `npc-traits.md` (`#42`), `npc-relationships.md` (`#46`), `cong-phap.md` (`#9`), `canh-gioi.md` (`#8`), `alchemy.md` (`#15`), `artifact-refining.md` (`#16`), `formations.md` (`#17`), `talismans.md` (`#18`), `spirit-beasts.md` (`#19`, **CHANGED since Round 2 — cross-checked!**), `spirit-herbs.md`, `codex-karmic-carryover.md` (`#12`), `event-engine.md` (`#23`), `travel-map.md` (`#25`), `world-generation.md` (`#27`) — all exist on disk.
- ✗ `npc-builds.md` (`#24`) — **NOT FOUND** (explicitly flagged `Not Started` at `:586`; soft Tier-2 dependency for NPC surplus seeding).

### Registry Values
`bash .agents/scripts/registry.sh validate`: clean (`572` entity entries, `0` errors, `0` duplicates). Whole-document case-insensitive regex search against all `572` entry names in `design/registry/entities.yaml` (`_`/` ` normalized): **65 lines matched** in `design/gdd/market.md`.
- **Resolved from Round 2:** `presence_price` deprecated (`entities.yaml:237`), `market_retail_modifiers` (`:3251`), `bulk_trade_total` (`:3270`), `phu_bao_collector_payout` (`:3288`, fixed `value_of = 1` range), `decompose_lt` (`:3305`), `non_fungible_appraisal` (`:3319`, Option A), `auction_resolution` (`:3363`, `posmod` & escrow), `buy_price_pct`/`sell_price_pct` (`:7514, :7526`), `settlement_shelf_profile` (`:7538`), and `auction_house_rules` (`:7552`) all synced cleanly.
- **Remaining / Newly Surfaced Registry & Cross-GDD Conflicts:**
  - **CONFLICT — `entities.yaml:3359` (`npc_item_wtp`) vs `market.md:469–470`:** Registry omits `min(upgrade_cap, ...)` on `else fodder` and `max(0.0, ...)` around `upgrade_cap - fodder`, evaluating collector `WTP_mult = 0.80 > 0.79` on `max_uses` pills (`R3-B8`).
  - **CONFLICT — `market.md:172, :185` vs updated `spirit-beasts.md:76, 115–116, 150`:** `market.md` gates `beast_egg` on undefined `realm_rarity_cap[npc.realm_index]` instead of `egg.realm_index <= npc.realm_index`, and omits `spirit-beasts.md`'s 1-per-`species_id` insect colony ban (`R3-B10`).
  - **CONFLICT — `market.md:133, 172, 183–184, 452` vs live `item_factory.gd`, `crafting_formations.json`, `formations.md`, `talismans.md`, `artifact-refining.md`:** `cong_phap.template_id` (`origin == "authored"`), `cp.names == []` Body manuals (`0.0` not `-0.70`), `npc.tran_dao` (`npc.skills["tran_phap"].level`), `d.nodes.size()` (`unlock <= 1`), `pattern.min_level` (`talismans.md:102, 385`), and `artifact_blueprint.tier` (`blueprint_min_tier[item.grade]`) (`R3-B11`).
  - **CONFLICT — `market.md:644, 656` vs `hud.md:219–222, 823`, `interaction-patterns.md:524`:** Gamepad `LB/RB` tab cycling (must be `LT/RT`) and clickable rival bidder names on `AuctionHouse` Full Screen (must be tooltip-only) (`R3-B15`).
  - **RE-SYNC REQUIRED AFTER ROUND 4:** `entities.yaml:3359` (`npc_item_wtp` `min(upgrade_cap, fodder)` + House `max_uses` `1.35×`), `:3377` (`auction_resolution` per-lot `reserved_listing_fee` restore), `:3336` (`max(1, floor(0.55 * V_appraised))`), `:7523/:7535` (`+ #30 _exec_trade`), and `:3316` (Z1 Compact Graded `< 10` decimal rule).

---

### Round 2 Verification Summary (`19` Blocking · `16` Recommended · `8` Nice-to-Have · `6` CD Rulings)

#### Round 2 Blocking Items (`9` RESOLVED · `10` PARTIAL)

| R2 ID | R3 Status | Verification Summary |
|---|---|---|
| `R2-B1` | **RESOLVED** | Option A (`[1.0, 1.35, 1.9, 2.8, 4.0]`, `tier2_class_mult = [1.00, 1.20, 1.45]`, `1.80×` Showcase, no auto-spawn `g >= 3`/unique) verified across all 22 bases × `T0–T4`: `0` `T0–T1 G2→G3/4` & `0` same-base cross-tier inversions, solvent `#16` Unbound Forging, and `1.80×` Showcase `>` single-attempt `fc = 0` `#16` Bound Named Forging (`base = 12 T2 G2: 2,463 > 2,396`). *(Minor `AC-MK-12a` wording/base pinning in `R3-B16`; `item_factory.gd` `round_half_up` in `R3-R5`.)* |
| `R2-B2` | **PARTIAL** | Auto-Showcase ban, `qty == 1` splitting, and F7 `0.79` cap cleanly added; **reopened because blanket `0.79` makes House/NPC `max_uses` Auction lots (`1.15`/`0.90` reserve) `0%` NPC-biddable and `entities.yaml:3359` omits `min(upgrade_cap, fodder)` (`R3-B8`)**. |
| `R2-B3` | **RESOLVED** | `"Already known"` removed; `shelf_origin: true` (Tier-1 + Sect Library) & `market_bought: true` (non-consumed `cong_phap`) protect looted duplicate blueprints (`#16:70, 147`) while blocking free-read flips; `#30:96` `Ask for teaching` `bound: true` queued in OQ #2(c). *(Minor `×1.5` forbidden-manual Pawn guard in `R3-R4`.)* |
| `R2-B4` | **PARTIAL** | Tier-1 finished `#30` `_exec_trade` `haggle_prices` clamp (`0.84`/`0.792`), cargo cap, & `origin_market` preservation verified `0 / 100,000` failures; **reopened because raw goods & `linh_thach_khoang` are not explicitly exempted from `_exec_trade` `haggle_prices` (`R3-B9`)**. |
| `R2-B5` | **RESOLVED** | Strictly monotone 5-band ladder (`0.55 < 1.15 < 1.215 < 1.25 < 1.80`), `warm` (`att >= 10`) Barter entry, `1.15`/`0.90` reserves, and 4-season `auction_bought_s` (`0.80 < 0.90`) verified negative-EV across all 0-season pairs (including infinite boot-chain bound `0.969 < 1.15`). |
| `R2-B6` | **RESOLVED** | Per-sect `sect_auction_budget_rem[sid]` at fire `T` (`0` for loose/inactive/Strained, live `m_stipends + cash_costs`), `npc.sect_rank in ["truong_lao", "tong_chu"]`, `npc.sect_id != consignor_sect_id` anti-embezzlement ban, and calibrated `T2–T3` (`>= 50%`, `>= 2` bidders) / `T4` (`>= 25%`, `>= 1` bidder) targets verified. |
| `R2-B7` | **PARTIAL** | Player-side `reserved_listing_fee`, `fee_eff`, 4-leg integer split (0 failures in 1,000 Python trials), self-transfer skip, and `:552` worked example verified exact; **reopened by F8 `:518` bulk-vs-per-lot restore exploit (`R3-B1`) and `WorldTicker` `MoneyLedger.new(_db)` `player = null` silent credit loss (`R3-B2`)**. |
| `R2-B8` | **PARTIAL** | Hook positions (`game_session.gd:3152`, `world_ticker.gd:185`), `"auctions": "c"` (verified FREE in `world_db.gd:29–32`), `db.set_owner()`, and `"claim:<place_id>:<player_id>"` exclusion from `decay_lost` verified; **reopened by `on_person_death` omitting `player: Character` & orphaning Claim Box items (`R3-B3`), plus missing `sect["auction_fee_income"] = 0.0` seasonal reset (`R3-B7`)**. |
| `R2-B9` | **PARTIAL** | All 4 Round 2 APIs (`npc.sect_rank`, `m_stipends + cash_costs`, `NpcTraits.held`, `ItemSets`) fixed; **reopened by non-existent `cong_phap.template_id` at `:133` (`R3-B11`)**. |
| `R2-B10` | **PARTIAL** | `"m"` opcode & `eval_cache` persistence added; **reopened by live `SeasonBatch` one-season-late lag (`T-2` vs `T-1`) + missing `batch.builds` synthetic-key & `results_to_dict()` `"mirrors"` contract (`R3-B4`)**. |
| `R2-B11` | **RESOLVED** | `game_seed` mixed into `mkt_stock`, `mkt_showcase`, and `mkt_eval` (`ADR-0002` Decision 4); fixed-world `stock_guaranteed` stays seedless. |
| `R2-B12` | **RESOLVED** | Missing crafted-class guard `not m.crafted.has(ctx.k) -> slip = 1.0` cleanly specified (`:120, :274, :564, AC-MK-09a, OQ #3(d)`), verified necessary even under Option A (`"artifact1"` stays absent). |
| `R2-B13` | **RESOLVED** | `CraftEconomy.tier_of(...) - 1`, `tier_mode == "scaled"` + `"fixed"` talismans (`ItemFactory.talisman(id, qty, tier)`), and `assets/data/crafting_diagrams.json` all verified exact. |
| `R2-B14` | **PARTIAL** | Normalized `fit(d)`, Stage-1 *Phù Bảo* `elem_match >= 0.0`, empty-tag armor `0.50`, `Linh Căn Quả` guard, & Great-Seat `s_spend` pause resolved; **reopened by updated `spirit-beasts.md` `egg.realm_index` & 1-per-species ban (`R3-B10`), 4 live Stage-1/2B schema mismatches & `cp.names == []` Body manual `-0.70` rejection (`R3-B11`), and Stage-1 `K_bidders = 8` truncation crowding out crafters/tamers (`R3-B12`)**. |
| `R2-B15` | **RESOLVED** | Opening bid `WTP_eff >= reserve` & strict All-In partial bid (`current_bid < max_affordable < current_bid + step`) verified inversion-free & terminating. *(Minor Lot `i+1` `O(1)` slot-dominance clarification in `R3-R7`.)* |
| `R2-B16` | **PARTIAL** | Top-1 `H/Tr/Th/C` & `L/M/H/S` codes, zero guard, and locale unit table added; **still blocking against live `resource_box.gd` (`32 px` text budget with `▲` vs `53–56 px` `"99,9Th"` right-clipping unit suffix, `R3-B13`)**. |
| `R2-B17` | **PARTIAL** | Single `0.62` width, `Trận đồ` 3rd + 4 sub-kinds, valid `UiScale` matrix, & `>= 16 px`/`>= 14 px` floors fixed; **still blocking against live `WindowHost` `1280×720` inner height (`370–401 px` vs `330–406 px` stacked chrome, leaving `34–70 px` / `-6 px` instead of `>= 260 px`, `R3-B14`)**. |
| `R2-B18` | **RESOLVED** | Z6 `BarterWindow` (2-level), bidirectional boot + `"Match Balance"`, `"Appraising…"` + stale badge, Claim Box banner/Z1a, Auction Spectator/Opening/All-In/`Back to map` confirm, projected `Consigned` rows, all 7 `Confirm in place` triggers + merge rule, & 5-step `Esc` stack all present. *(New Full-Screen clickable rival conflict in `R3-B15`; layout polish in `R3-R10..R12`.)* |
| `R2-B19` | **PARTIAL** | Major leap (`2/21` → **`19/29` PASS**, `4/4` Part A factually verified against disk, all `12/12` R2 uncovered rules addressed); **10/29 ACs still fail (`6` Blocking in `R3-B16`, `R3-B1`, `R3-B3`; `4` Recommended in `R3-R13`, `R3-R14`)**. |

#### Round 2 Recommended (`12` RESOLVED · `4` PARTIAL), Nice-to-Have (`8/8` RESOLVED), & CD Rulings (`4` RESOLVED · `2` PARTIAL)
- **Recommended Resolved (`12`):** `R2-R1` (`BackgroundCall`), `R2-R2` (`CombatPower.controlled`, fresh `builds.sheet_of`), `R2-R3` (`String` keys & `int` coercion), `R2-R6` (`GameQuery.market_view` & `nurtured_id` fallback), `R2-R7` (`T2–T4` repeatable pills Hard Prerequisite & optional skip), `R2-R9` (`0`-slot & full-Showcase vault forwarding), `R2-R10` (Rule 18 signposting & absent consignment), `R2-R11` (`sects.md` F16 on Barter/Auction & `AC-RE-39` scope), `R2-R12` (Variables tables, defensive guards, `buy_price_raw`/`sell_price_raw`, `khach_khanh`), `R2-R13` (`2%` deposit copy, `T−1`, non-blocking `#23` News, remote Z1a, Season Summary), `R2-R15` (handoffs incl. `game-menu.md`/`barter-window.md`, `Breakdown`, `Will / won't badge`), `R2-R16` (`sell_price_pct` saturation).
- **Recommended Partial (`4`):** `R2-R4` (`R3-B6` `WorldBuilder._step_money()` ordering), `R2-R5` (`R3-B5` `_guard(false)` + `R3-R8` `teleport`/`succeed_heir`), `R2-R8` (`R3-B11` `cong_phap.template_id`), `R2-R14` (`R3-B15` gamepad `LB/RB` → `LT/RT`).
- **Nice-to-Have (`8/8` RESOLVED):** `R2-N1`..`R2-N8` all cleanly applied *(stale line ref in `R2-N4` updated in `R3-N3`)*.
- **CD Option A & Rulings #2–#6:** Option A (`R2-B1`), Ruling #4 (`R2-B3`), Ruling #5 (`R2-B5`), and Ruling #6 (`R2-N1`) **RESOLVED**; Ruling #2 (`R2-B7` per-lot restore in `R3-B1`) and Ruling #3 (`R2-B2` House `max_uses` in `R3-B8`) **PARTIAL**.

---

### Findings

#### Blocking Issues (Required Before Implementation — 16 Items)

- **[BLOCKING] `R3-B1` — F8 (`:518, :528`) / `AC-MK-13c` (`:712`) / `entities.yaml:3377`: Multi-Lot `reserved_listing_fee` Restore Timing Enables Unsold-Fee Default** `[economy-designer, systems-designer, godot-specialist, qa-lead]`
  - **Problem:** F8 `:518` states *"At auction fire (`T`): FIRST restore `c.linh_thach += lot.reserved_listing_fee; lot.reserved_listing_fee = 0`; THEN settle ONCE below!"* If executed in bulk at auction start `T` before Lot 1 opens, an attending player who consigned Lot 2 (`reserved_listing_fee = 4,000`) receives `+4,000` spendable cash before Lot 1, can bid All-In winning Lot 1 (`c.linh_thach → 0`), and then default when Lot 2 settles **UNSOLD** at `:528` (zero-cost reserve fishing or conservation breach).
  - **Exact Fix:** Pin `:518` (and `entities.yaml:3377`) strictly to **per-lot restore inside Lot `i`'s settlement step** (immediately AFTER Lot `i` bidding closes and right BEFORE Lot `i`'s sold/unsold `MoneyLedger` transfer — keeping later consigned lots' `reserved_listing_fee` locked off spendable cash during earlier lots). Add a multi-lot All-In-Lot-1 + Unsold-Lot-2 assertion to `AC-MK-13c`.

- **[BLOCKING] `R3-B2` — Rule 10 Ch. 2C (`:166–167`) / OQ #3(j) (`:723`): `WorldTicker.tick()` `MoneyLedger.new(_db)` (`player = null`) Silently Drops Absent-Player Proceeds & Season-`T` Open-Window Race** `[godot-specialist]`
  - **Problem:** Live `world_ticker.gd:44` creates `MoneyLedger.new(_db)` (`player = null`). In `money_ledger.gd:46, 64–67, 297–301`, `_add("player", n)` silently skips `player.linh_thach += int(n)` when `player == null` while STILL updating `_books().player_net` (silently erasing player auction proceeds while `season_check().gap` falsely reports `0`!). Furthermore, auto-resolving `fire_season == T` auctions inside `ticker.tick()` on `T−1 → T` fires before the player can click the 0-season `"Attend Auction"` button during season `T` (`:44, :650`).
  - **Exact Fix:** Specify the exact season-`T` lifecycle in Rule 10 Ch. 2C & OQ #3(j): (1) entering `S_abs == fire_season` (`T`) transitions auctions to `"open"` (never auto-resolving inside `ticker.tick()` while a player is active), letting the player attend in `0` seasons with `MoneyLedger.new(db, player)`; (2) at end of season `T` inside `GameSession._pass_season` **strictly BEFORE `season += 1` and `ticker.tick()`**, auto-resolve any still-`"open"` `fire_season == T` auctions (skipped local OR remote consignments) via NPC-only clearing using **`MoneyLedger.new(db, player)`** (`player != null`).

- **[BLOCKING] `R3-B3` — Rule 10 Ch. 2C (`:165–166`) / `AC-MK-13d` (`:713`): `on_person_death` Missing `player: Character` (Refund Overwritten) & `"claim:<place_id>:<player_id>"` Death Orphaning** `[godot-specialist, qa-lead]`
  - **Problem:** (1) `:165` omits `player: Character` from `MarketAuctions.on_person_death`; live `game_session.gd:3153, 3195, 4197` reads `player.linh_thach` in `_settle_player_purse` and overwrites the DB dict in `sync_player()`, silently erasing DB-only fee refunds! (2) `db.items_on_death(player.id, ...)` (`world_db.gd:277`) only iterates `items_of(player.id)`, permanently orphaning unclaimed `"claim:<place_id>:<player_id>"` Place Claim Box items on player death. (3) `AC-MK-13d` omits testing BOTH One-Life (`continue_mode == false`) & Continue (`continue_mode == true`) death paths, plus absent-player **sold** proceeds + `Back to map` leave clearing.
  - **Exact Fix:** Change signature to `MarketAuctions.on_person_death(db, person_id, player: Character = null)` (crediting restored `reserved_listing_fee` directly to `player.linh_thach` when `player != null`, and sweeping all `"claim:*:<person_id>"` items via `db.set_owner` to `person_id` before `db.items_on_death` or to Lost at `<place_id>` if heirless), and assert both death modes + absent-player sold proceeds + `Back to map` in `AC-MK-13d`.

- **[BLOCKING] `R3-B4` — Rule 11 (`:179`) / States (`:201`) / OQ #3(j): `SeasonBatch` One-Season-Late Lag (`T−2` vs `T−1`) & Missing `rating_worker.gd` `"m"` Synthetic-Key / `results_to_dict()` Contract** `[godot-specialist]`
  - **Problem:** In live `game_session.gd:723, 740, 3605–3642`, `_start_ratings()` runs at the **start** of `T−1` (before player `T−1` consignments!) AND `_roll_ratings()` on `T−1 → T` applies `_rating_prev` (planned at **`T−2`** — `T−1`'s batch isn't applied until `T → T+1`!). Moreover, `rating_worker.gd:66, 111–114` resolves `id_a`/`id_b` exclusively from `batch["builds"]`, and `SeasonBatch.results_to_dict()`/`from_results()` only persists `panels` and `pairs` (not `"m"` mirror results).
  - **Exact Fix:** Piggyback House/NPC/already-consigned lots' `"m"` wave into **`T−2`'s `SeasonBatch`** (compiling clone `B` on main thread via `FighterCompiler.character_build_file(clone_B, gd, db, builds.sheet_of(clone_B))` into `batch.builds` under synthetic key `"%s|m|%s" % [npc_id, item_id]`, persisting `"mirrors"` in `SeasonBatch.results_to_dict()`/`from_results()`), and compute any late `T−2`/`T−1` player consignments (at most `2` lots × `48` duels ≈ `0.25–0.5 s` at `~200 fights/s`, `ADR-0003:119`) via **`WorkerThreadPool`** (zero `RatingWorkerPool._gate` lock) off-main-thread on `attend_auction` or end-of-`T` settlement.

- **[BLOCKING] `R3-B5` — Rule 3 (`:45`) / OQ #3(g) (`:723`): `GameSession.buy()`, `sell()`, and `interact()` Call `_guard(false)`, Bypassing Look-Only Event/Mercy Locks** `[godot-specialist]`
  - **Problem:** Live `game_session.gd:483–492` only checks `has_pending_event()` and `has_pending_mercy()` inside `_guard(needs_time)` when **`needs_time == true`**, yet `buy()` (`:2643`), `sell()` (`:2656`), and `interact()` (`:2695`) all call `_guard(false)`. Simply adding `"reason": "event_waiting"` to `_guard()` (`:45, :723(g)`) leaves all three completely unlocked during Look-only, failing `AC-MK-10b` and `hud.md:36–43`.
  - **Exact Fix:** Mandate `_guard(true)` (or a dedicated `_guard_mutating()` checking `has_pending_event()` / `has_pending_mercy()` with `"reason": "event_waiting"` even for 0-season actions) on ALL mutating Tier-1/Tier-2 Market actions AND mutating `interact` (`Trade`/Barter commits).

- **[BLOCKING] `R3-B6` — Rule 10 Ch. 2A (`:151`) / OQ #3(f) (`:723`): `WorldBuilder._step_money()` Runs 10 Lines BEFORE `WorldEconomy.build()`, Leaving Turn-1 `pool_start_of_season == 0`** `[godot-specialist, creative-director — promoted]`
  - **Problem:** Live `world_builder.gd:105` calls `_step_money()` 10 lines BEFORE `WorldEconomy.build()` (`:115`), when `"markets"` has `0` records. Snapshotting `m["pool_start_of_season"]` inside `_step_money()` leaves `pool_start_of_season == 0` on Turn 1, disabling Pavilion Pawn across the continent during Season 1.
  - **Exact Fix:** Snapshot `m["pool_start_of_season"]` strictly *after* BOTH `_step_money()` and `WorldEconomy.build()` complete (end of `WorldEconomy.build()` at `world_economy.gd:115`) AND at the end of `WorldMoney.season()` (`world_money.gd:44`), reading `int(m.get("player", {}).get("pawn_paid_season", 0))` (auto-reset by `m["player"] = {}` at `world_economy.gd:510`).

- **[BLOCKING] `R3-B7` — F8 (`:528, :536`) / `AC-MK-13c` (`:712`) / OQ #3(f) (`:723`): Missing `sect["auction_fee_income"] = 0.0` Seasonal Reset Compounds Sect Income Forever** `[godot-specialist, economy-designer, creative-director — promoted]`
  - **Problem:** Folding `sect["auction_fee_income"]` into `gross_income` inside `WorldMoney._mines` / `_market_income` without immediately resetting `sect["auction_fee_income"] = 0.0` causes every past auction's fees to inflate `gross_income`, vassal F4 tribute (`sect_economy.gd:181`), and F12 mission `cash_cap` every season permanently.
  - **Exact Fix:** Explicitly state in `:536`, `AC-MK-13c`, and OQ #3(f) that `WorldMoney._mines` / `_market_income` folds `sect["auction_fee_income"]` into `gross_income` and **resets `sect["auction_fee_income"] = 0.0`** in the same tick.

- **[BLOCKING] `R3-B8` — Rule 10 Ch. 2C (`:162`) / F7 (`:465, :470`) / F8 (`:513–514`) / `entities.yaml:3359`: `max_uses` Pills at Great-Seat Auctions Are `0%` NPC-Biddable (`0.79 < 0.90/1.15`) & Registry Collector Leak (`0.80 > 0.79`)** `[economy-designer, game-designer, systems-designer, creative-director — promoted]`
  - **Problem:** (1) `:162` spawns `0–1` permanent `max_uses` elixirs as House lots at Great-Seat Auctions (`house_reserve = 1.15×`, `npc_reserve = 0.90×`), while F7 `:465` caps ALL NPC `WTP_mult <= 0.79` — mathematically preventing ANY NPC from bidding on House or NPC-consigned lifespan/purity elixirs. (2) `entities.yaml:3359` writes `else fodder` without `min(upgrade_cap, ...)` (and omits `max(0.0, ...)`), allowing collector `0.80 > 0.79`.
  - **Exact Fix (CD Ruling Option (a)):** (1) Allow standard Auction **`upgrade_cap = 1.35`** strictly on **`consignor_id == ""` (Pavilion-authenticated House) `max_uses` lots** at Great-Seat Auctions (zero Alchemy Formula J breach: player buying at `>= 1.15×` still resells `<= 0.79×`); (2) keep **`upgrade_cap = 0.79`** strictly on Direct NPC Barter and player-consigned (`consignor_id == player_id`) `max_uses` pills (both `if` and `else`: `min(upgrade_cap, fodder_mult)`); (3) **ban `max_uses` pills from NPC consignment**; and (4) sync `entities.yaml:3359`. *(Fallback Option (b) — dropping `max_uses` from House Auction lots — surfaced in Specialist Disagreements.)*

- **[BLOCKING] `R3-B9` — Rule 6 (`:92–95`) / F1 (`:242–245`) / `AC-MK-07b` / OQ #3(c): `#30` `_exec_trade` `haggle_prices` Missing Raw-Good & `linh_thach_khoang` Exemption** `[economy-designer, creative-director]`
  - **Problem:** Live `interaction_service.gd:756–777` applies `InteractionRules.haggle_prices` (`0.90` buy / `1.05` sell) to ALL items traded via `_exec_trade`, while `market.md:92, :242` only specifies clamping for Tier-1 finished goods — leaving raw goods at `0.99 / 0.945` (outside Formula G `1.10 / 0.90`) and `linh_thach_khoang` outside fixed `9 / 7` (`AC-TG-01b`).
  - **Exact Fix:** Explicitly state in Rule 6 (`:92`), F1 (`:242`), `AC-MK-07b`, and OQ #3(c) that on-continent raw goods and `linh_thach_khoang` are strictly **exempt** from `#30` `_exec_trade` `haggle_prices`.

- **[BLOCKING] `R3-B10` — Rule 11 (`:172, :185`) vs Updated `spirit-beasts.md:76, 115–116, 150`: Wrong/Undefined `realm_rarity_cap` Gate on `beast_egg` & Missing 1-Per-Species Colony Ban on `insect_brood`** `[game-designer, systems-designer, economy-designer]`
  - **Problem:** (1) Updated `spirit-beasts.md:115–116` defines `beast_egg` with `realm_index (0..3)` and gates `hatch_beast` strictly on **`egg.realm_index <= owner.realm_index`**, NOT `realm_rarity_cap` (undefined in `market.md`, only 3 elements `[3, 4, 5]` in `artifact-refining.md:66` — OOB at `realm 3/4`, and lets QR NPCs bid `1.35×` for unhatchable CF R3 eggs while rejecting QR R4 eggs!). (2) `spirit-beasts.md:76, 150` bans duplicate colonies of the same `species_id`, yet `:172, :185` lets Swarm-Master NPCs bid `1.35×` for a duplicate `species_id` brood they can never hatch.
  - **Exact Fix:** Replace `egg.rarity <= realm_rarity_cap[npc.realm_index]` with **`egg.realm_index <= npc.realm_index`** at `:172` & `:185`, and add **`not npc_owns_colony_species(npc, brood.species_id)`** to Stage 1 & Stage 2B.

- **[BLOCKING] `R3-B11` — Rules 10–11 (`:133, :172, :183–184`) / F7 (`:452`): Five Live-Schema Bugs Across `cong_phap`, `diagram_manual`, `talisman_pattern`, & `artifact_blueprint`** `[systems-designer, godot-specialist]`
  - **Problem:** (1) `cong_phap` has NO `template_id` field (`item_factory.gd:260–310` uses **`origin == "authored"`** and `tech_id`), misclassifying 100% of authored `T0–T1` manuals as Tier 1 (`:133`); (2) `:452` scores empty `cp.names == []` Body Techniques & element-free authored manuals (`item_factory.gd:238`, `cong-phap.md:173–174`) at `-0.70` (`fit_raw = -0.35 < 0`), rejecting 100% of Body manuals; (3) `:183` writes `npc.tran_dao` instead of live **`npc.skills["tran_phap"].level`** (`crafting_formations.json:4`, `character.gd:130`; likewise `luyen_khi`/`phu_luc`/`ngu_thu` live in `npc.skills[k].level`); (4) `:183` checks `d.nodes.size() > npc_slot_count` (undefined `npc_slot_count` + Grade-2+ diagrams have up to `9` total nodes unlocking across `L = 1..5`, falsely rejecting valid diagrams instead of counting **`unlock <= 1`** open nodes per `formations.md:34, 45`); (5) `talisman_pattern` (`talismans.md:102, 385`) has NO `pattern.min_level` (normal uses `Talismans.def_of(gd, template_id).min_level`; *Phù Bảo* pattern uses `realm >= max(2, tier_hint)` & `phu_luc >= max(5, min_level_by_tier[tier_hint])`, plus omitted from Stage 1 `:172`), and `artifact_blueprint` (`artifact-refining.md:64, 235`) has NO `.tier` (Stage 1 `:172` must check **`blueprint_min_tier[item.grade] <= npc.realm_index + 1`**).
  - **Exact Fix:** Correct all 5 live-schema contracts in `:133, :172, :183–184, :452` (including defining `npc_slot_count = slots_by_realm[npc.realm_index] + bonus_slots` and clarifying `:172`'s `d.realm_min` vs `+1` clause).

- **[BLOCKING] `R3-B12` — Rule 11 (`:172–174, :182–188`): Stage-1 `K_bidders = 8` Truncation Runs Before `O(1)` Non-Artifact Usability/Calling Gates, Crowding Out Real Crafters & Tamers** `[game-designer]`
  - **Problem:** Truncating all regional NPCs to top `K_bidders = 8` by `(fit_raw, disposable_purse)` BEFORE Stage 2B checks `luyen_khi`/`tran_phap`/`phu_luc`/`ngu_thu` calling levels, free companion/colony slots, non-duplicate `species_id`, `not known`, `cp.tier > ref_tier`, `ring_cap > owned_cap`, or `pill_uses < max_uses` causes wealthy non-crafter elders to fill all 8 finalist slots with `g_eval = 0.0` (`0.55×`, below reserves), starving specialist auctions of actual refiners/formation masters/tamers.
  - **Exact Fix:** Execute every non-artifact kind's `O(1)` hard usability, calling-level, slot, and non-redundancy gate **BEFORE** sorting & truncating to `K_bidders = 8` (or run `O(1)` Stage 2B over all Stage-1 passers and truncate by `(V_npc desc, disposable_purse desc, npc_id asc)`), reserving Stage-1-only truncation strictly for Stage 2A combat artifacts that require mirror duels.

- **[BLOCKING] `R3-B13` (Reopens `R2-B16`) — Rule 2 (`:40`) / F5 (`:383–388`) / `AC-MK-10a` (`:703`): Z1 Compact Graded Overflows Live `ResourceBox` (`112 px`) & Right-Clips Unit Suffix (`10,000×` Misread)** `[ux-designer, systems-designer]`
  - **Problem:** Live `resource_box.gd:32–34, 58, 102` uses `16 px` padding + **`40 px`** brass socket (`32 × 1.25`) + `12 px` gaps + `~12 px` `▲` = `80 px` chrome, leaving only **`~32 px`** for `_number` in the `112 px` compact box (`50 px` without `▲`), while `"99,9Th"` / `"99,9Tr"` measure **`~53–56 px`** and right-clip `Th`/`Tr` via `clip_text = true` (`10,000×` misread!).
  - **Exact Fix:** (1) In F5 Z1 Compact Graded (`:384–387`), print 1 decimal **only when `< 10`** and drop the decimal at `>= 10` (`"9,9Tr"` → `"10Tr".."99Tr"`, `"9,9Th"` → `"10Th".."99Th"`, `"9,9C"` → `"10C".."999C"`, `"1kC"` at `>= 10^9`), bounding every string to `<= 4–5` chars (`<= 42 px` VI / `<= 36 px` EN); (2) add the paired `hud.md` / `ResourceBox` compact delta (`4 px` padding/gaps, `32 px` socket → `53 px` text budget, or wider compact box) and assert zero suffix clipping with `▲` visible on `9,999` / `999,999` / `999,999,999` in `AC-MK-10a` & `AC-MK-11a`.

- **[BLOCKING] `R3-B14` (Reopens `R2-B17`) — UI Requirements (`:642, :646–647`) / `AC-MK-11a` (`:705`): `MarketWindow` `1280×720` Chrome Height (`330–406 px`) Overflows Live `WindowHost` (`370–401 px`)** `[ux-designer]`
  - **Problem:** Live `map_screen.gd:941–942`, `rosewood_theme.gd:349–350`, `kit.json:25–30`, `window_host.gd:44–67`, and `game_window.gd:48–121` leave only **`~370–401 px`** inside `MarketWindow` at `1280×720 @ 100%` (and `1920×1080 @ 150%`), whereas `:642, :646` stacks `76` (2 header rows) + `38` (4 tabs) + `40` (Search) + `74` (2-row 9 chips) + `102` (bottom Selected bar) = **`330 px`** (`366` with Claim Box; `406` with Reply strip) — leaving `34–70 px` (or `-6 px` overflow), making `>= 260 px` row viewport impossible.
  - **Exact Fix:** Move Settlement/Tier/Embargo into `WindowHost`'s title bar (`window_title(v)`), shrink sticky header to **1 status row** (`Pool | Cargo | Plain/Graded | Claim (N)`, `<= 32 px`) + **1 Tab bar** (`32 px`), replace the 2-row 9-chip `HFlowContainer` below `compact_width = 1500 px` with an inline **`OptionButton` beside Search** (`[Search…] [Tất cả ▾]`, `34 px`), and keep a narrow **pinned right-hand Selected pane** (`GameWindow.use_side`, `~290 px` beside `~448 px` list) OR render Selected inside the scroll body (`inventory_window.gd:170–180`), reducing sticky chrome to `~108–114 px` and achieving **`>= 260 px`** row viewport.

- **[BLOCKING] `R3-B15` — UI Requirements (`:644, :656`): Approved `hud.md` Conflicts on Gamepad `LB/RB` Tab Cycling & Full-Screen Clickable Rival Names** `[ux-designer]`
  - **Problem:** (1) `:656` binds gamepad `LB/RB` to cycle panel tabs, colliding with `hud.md:823` & `game_window.gd:240` (shoulders cycle Z2 windows; `Tab bar` uses **`LT / RT`** per `interaction-patterns.md:524` & `character-sheet.md:417`). (2) `:644` specifies *"clickable rival NPC bidder names"* on `AuctionHouse` Full Screen, violating `hud.md:219–222, 283` (Z6 panels are hidden on Full Screens; Z6 targets must degrade to **tooltip-only**).
  - **Exact Fix:** Change `:656` gamepad tab cycling to **`LT / RT`**, and make `:644` rival bidder names on `AuctionHouse` Full Screen **tooltip-only** (hover/`Q`/`F2`/click-to-lock nested bidder tooltip, never navigating to Z6).

- **[BLOCKING] `R3-B16` — Acceptance Criteria (`AC-MK-05b, 12a, 14, 15`) & OQ #3: Four Live-Data & Calibration AC Blockers** `[qa-lead, economy-designer]`
  - **Problem:**
    1. `AC-MK-05b` (`:692`): `pool[g] >= 200 × unit_value` is **vacuous in `lac_ha`** (`Σ w_place = 237 + 1 = 238 → floor(200/238) = 0`), AND live `world_generation.json` (`continent.kinds`) has `"market": false` on `great_seat`/`town`/`village`/`minor_seat`/`sect_hall` (untracked in OQ #3!).
    2. `AC-MK-12a` (`:708`): `"all auto-spawnable T2–T4 G2 templates"` contradicts `:154` (`T2–T3` rolled `G2` only); `T_i G4 < T_{i+1} G0` fails cross-base (`25 × 4 = 100 > 12 × 8 = 96`); and `(1)` omits `p_loc = 1.0` while `(2)` leaves `#16` Bound Named Forging cost unpinned (`base = 12 T2 G2` Showcase `2,463 > 2,396` at `1.1×` raw buy `fc = 0`, `< 2,507` at village `1.265×`).
    3. `AC-MK-14` (`:714`): `7` consumable rolls with `[10, 20, 30, 25, 15]` miss `T0` `47.8%` and `T4` `32.1%` (`> 65%` single-visit flake!), and uses `[Playtest]` instead of `[Integration]`.
    4. `AC-MK-15 (3)` (`:715`, `:616`): `0.15–0.60` seasons of realm mission pay is **impossible** on live data (`tu_khi_dan` `18` LT = `1.80×` realm-0 pay `10`; `hoang_long_dan` `135` = `1.69×` realm-1 pay `80`; `#18` scaled talismans = `1.80×` across ALL realms `T0–T4`).
  - **Exact Fix:** (1) Seed `AC-MK-05b` at `pool[g] >= max(250, ceil(tot_w) + 1) × unit_value` with a positive-control non-barred herb `>= 1` on `"outpost"`, and queue enabling `"market": true` in `world_generation.json` (`continent.kinds`) in OQ #3; (2) fix `AC-MK-12a` to same-base `b`, `p_loc = 1.0`, `T2–T3` auto-spawnable rolled `G2`, and exact `#16` single-attempt `fc = 0` cost (`fuel_named(fc=0) + ceil(1.10 × V_req)`); (3) rewrite `AC-MK-14` (`[Integration]`) to assert `max_tier_consumable == 4` + `>= 1` consumable `tier >= 2` (or pinned deterministic seed + `warm` NPC fixture); (4) recalibrate `:616` & `AC-MK-15 (3)` to measured live calibration (`1.0–3.0×` single realm mission pay `[10, 80, 600, 4000, 30000]`, or specify total seasonal realm income denominator explicitly).

---

#### Recommended Revisions (14 Items)

- **[RECOMMENDED] `R3-R1` — Rules 5, 6, 10 (`:74–80, 83, 133, 647`): Exempt Unbought `shelf_protected: true` Rule 18 `tier >= 2` Manuals from Tier-2 Buy Pricing** `[game-designer]`
  - Clarify that unbought `shelf_protected: true` Earth/Heaven (`tier >= 2`) Rule 18 par manuals purchase on the Tier-1 Buy tab at Tier-1 F1 `P_buy` (`cong-phap.md:288`), clearing `shelf_protected` and stamping `shelf_origin: true` + `market_bought: true`; once player-owned, outbound resale routes via Tier-2 at `0.55×`.
- **[RECOMMENDED] `R3-R2` — Rule 10 Ch. 2A/2B (`:152, 154, 158` vs `npc-interaction-dialogue.md:300`): Auto-Showcase Slot/Category Weights & `#30` Formulas D Visibility Reconciliation** `[game-designer]`
  - Add a data-driven slot-count & category-weight table for auto-Showcase in F3/F6 (`economy.json` `showcase`), and reconcile `warm` (`att >= 10`) Barter entry with `#30` Formulas D (`warm` exposes unequipped non-unique Tier-2 surplus; `friendly` adds named/unique surplus; queue in OQ #2(i)).
- **[RECOMMENDED] `R3-R3` — F7 Stage 1 (`:451–454`): Companion Tags in `npc_build_tags` & `elem_match >= 0.0` on Root-Adding Elemental `treasure`s** `[game-designer]`
  - Include `"companion"`, `"beast"`, `"insect"`, `"swarm"`, and owned companion family tags in `npc_build_tags` when `npc.skills["ngu_thu"].level > 0` (or owns companions), and clamp `elem_match = max(0.0, elem_match)` on `kind == "treasure"` (so root-adding *Linh Căn Quả* aren't rejected by cultivators lacking that element).
- **[RECOMMENDED] `R3-R4` — Rule 3 (`:53`) / F6 (`:420`): Outside-Territory `×1.5` Forbidden Manual Tier-2 Scoping & `shelf_origin` Guard** `[economy-designer]`
  - Confirm `sect_owner_id != ""` forbidden manuals are strictly Tier-2 (`is_non_fungible`, `sects.md:304` contribution-only) and disable the `×1.5` Pawn bonus if `shelf_origin == true` or `market_bought == true`.
- **[RECOMMENDED] `R3-R5` — F6 (`:407, :410`) / OQ #3(e) vs `item_factory.gd:147, 173`: Update `ItemFactory` Artifact Value from `int()` Truncation to `round_half_up()`** `[systems-designer]`
  - Under Option A's non-integer `grade.value_mult`, `int()` diverges by `-1` LT from F6's `round_half_up()` on 18+ `T0–T1` artifacts; queue switching `item_factory.gd:147, 173` to `round_half_up()` in OQ #3(e).
- **[RECOMMENDED] `R3-R6` — F5 (`:383–388, :400`): Exact Integer `fmt1` & Unsigned Z1 Balance Scope** `[systems-designer]`
  - Define `fmt1` via exact integer tenths (`q10 = m // div10; whole = q10 // 10; frac = q10 % 10`) to eliminate IEEE-754 float formatting artifacts, and clarify `compact_z1` applies strictly to unsigned Z1 balances (`m >= 0`).
- **[RECOMMENDED] `R3-R7` — Rule 11 (`:179`) / F8 (`:521, :537`): `O(1)` Stage-1 Slot-Dominance Re-Gate for Sequential Lot `i+1`** `[systems-designer]`
  - Specify explicitly that sequential Lot `i+1` applies an `O(1)` Stage-1 slot-dominance check against Lot `i`'s newly equipped win (setting `g_eval = 0.0` if now dominated, zero live main-thread mirror re-runs).
- **[RECOMMENDED] `R3-R8` — Rule 3 (`:46`) / OQ #3(h): Add Missing `ensure_stock` Triggers on `GameSession.teleport()` & `succeed_heir()`** `[godot-specialist]`
  - Queue `market.ensure_stock(dest_id)` on `GameSession.teleport()` (`game_session.gd:1321`, which runs `_pass_season()` before updating `location_id`) and `GameSession.succeed_heir()` (`game_session.gd:3329`).
- **[RECOMMENDED] `R3-R9` — Rule 2 / Rule 11 / OQ #3: Register `spirit_stone_format` in `ui_windows.json` `"settings"` & Enforce `ADR-0006` One-Job Guard on `BarterWindow` `BackgroundCall`** `[godot-specialist]`
  - Live `PlayerSettings` (`player_settings.gd:19–59`) rejects keys absent from `ui_windows.json` `"settings"`; queue adding `"spirit_stone_format": {"default": "plain", "options": ["plain", "graded"]}` and enforce `ADR-0006` Decision 6 one-job guard (tooltip `busy = true`, block concurrent session reads, join `finish()` on close/`NOTIFICATION_PREDELETE`).
- **[RECOMMENDED] `R3-R10` — UI Requirements (`:643`): `BarterWindow` `1280×720` Two-Column 2-Line Stacked Cards, Tier-1/2 Tabs, & Unambiguous Boot Toggle** `[ux-designer]`
  - In `794 px` (`328 px`/column), use 2-line stacked item cards (or 1-column below `1500 px`), split Tier-1 Spare Goods vs Tier-2 Barter Tray into 2 tabs, replace signed boot `SpinBox` with a **`You add` / `They add` toggle + non-negative `SpinBox`**, and update balance live on boot edits without marking mirror appraisal stale.
- **[RECOMMENDED] `R3-R11` — UI Requirements (`:641–643`): `WindowHost` Stale-History (`Alt+←/→`) States & `MarketWindow` Entry Points** `[ux-designer]`
  - Define read-only stale states when stepping Back to a departed `MarketWindow` or moved/dead NPC `BarterWindow`, and list `MarketWindow` entry points explicitly (Map bubble, Places `P`, Place panel, Z1a alert — no Z2 button / no `M` hotkey clash).
- **[RECOMMENDED] `R3-R12` — UI Requirements (`:651, :656`): `Esc` Step 3 Search Coverage, Dynamic Merged Confirm Height, & `Ctrl+C` Item-Row Parity** `[ux-designer]`
  - Include focused `Ctrl+F` Search `LineEdit` in `Esc` Step 3, let merged multi-warning `Confirm in place` expand dynamically without clipping, and clarify `Ctrl+C` copies item text on rows AND Breakdown text on prices/tooltips.
- **[RECOMMENDED] `R3-R13` — Acceptance Criteria (`AC-MK-11b, 11c` `:706–707`): Bring `BarterWindow` & `AuctionHouse` to Full Accessibility Matrix Parity** `[ux-designer, qa-lead]`
  - Add `75%` `UiScale` end (`accessibility-requirements.md:96, 234`), VI+EN headroom, Coblis red-green checks, `>= 16 px`/`32×32`/`4.5:1`/`3:1`, IME suppression on Boot/Reserve/Custom Bid fields, AccessKit polite/assertive live regions, and `🔒` Look-only badges to `AC-MK-11b` & `AC-MK-11c`.
- **[RECOMMENDED] `R3-R14` — Acceptance Criteria (`AC-MK-12b, 13a, 13d`): Remaining Test-Coverage & Scope Polish** `[qa-lead]`
  - Add same-season second Pawn refusal + next-season `pawn_paid_season` reset to `AC-MK-12b`; add `rating_worker.gd` `"m"` parity, Stage-1 slot-swap protection, & `BackgroundCall` cache key to `AC-MK-13a`; and split `AC-MK-13d` into `13d` (English Bidding & Stagger/`s_spend`) + `13e` (Death Hooks, Save/Load, Claim Box, & Remote Settlement).

---

#### Nice-to-Have / Suggestions (12 Items)

- **[NICE-TO-HAVE] `R3-N1` — Pre-Purchase `market_bought` Tooltip Signposting (`:148, :643–644`)** `[game-designer]` — Display `"Market-bought manual (max 0.55× resale)"` in Showcase/Barter/Auction tooltips before purchase.
- **[NICE-TO-HAVE] `R3-N2` — Explicit `destroyed_year = year` on Expired Phase C1 Showcase & Black-Market *Chân Truyền* Absorption (`:53, :79, :153`)** `[game-designer]` — Keep WorldDB history and Continue-mode Rule 18 checks aligned with `item_factory.gd:195–199`.
- **[NICE-TO-HAVE] `R3-N3` — `spirit-beasts.md` Citation & Schema Sync (`:185, :589, :673, :723`)** `[game-designer, economy-designer]` — Update stale `spirit-beasts.md:103, 129` → `:116, 150` and note finalized `value`/`element`/`tags` schemas & Sect Beast Hall `1.2×` contract.
- **[NICE-TO-HAVE] `R3-N4` — Minor Formula Variables Table Entries (`F3`, `F4`, `F6`, `F7`)** `[systems-designer]` — Add `V_npc_received` (F7), `blueprint_min_tier` (F6), `commons_tiers`/`diagram_manual_base_value` (F3), and F4 Branch 1 exemption from `pool_balance` (`:357`).
- **[NICE-TO-HAVE] `R3-N5` — Registry & Wording Polish (`entities.yaml:3336, :7523, :7535`; `market.md:142, :708`)** `[economy-designer]` — Fix `entities.yaml:3336` to `max(1, floor(0.55 * V_appraised))`, append `+ #30 _exec_trade Tier-1 finished` to `:7523/:7535`, and reword tautological `Pawn <= 0.60 × V_base` to `E[Pawn EV] < attempt cost`.
- **[NICE-TO-HAVE] `R3-N6` — Pre-Redesign `crafting_talismans.json` Defensive Defaults (`OQ #3(b)`)** `[godot-specialist]` — Read `tier_mode`/`fixed_tier`/`requires_pattern`/`market_shelved` via `.get(...)` defaults until `#18`'s data migration lands.
- **[NICE-TO-HAVE] `R3-N7` — Exact `ui_scale.gd` Path & `inventory.md` Handoff Notes (`:638, :655, :659`)** `[ux-designer]` — Fix path to `src/ui/hud/ui_scale.gd:27–37`; note syncing the 4 sub-kind chips and `0 carried wt` on projected `Consigned` rows in `inventory.md` handoff.
- **[NICE-TO-HAVE] `R3-N8` — Hide Bulk Steppers on `stack.qty == 1` (`:647`)** `[ux-designer]` — Collapse `−10 / −1 / +1 / +10 / Max` when `qty == 1`.
- **[NICE-TO-HAVE] `R3-N9` — Full-Screen Z1a Alert Degradation (`:650`)** `[ux-designer]` — Note remote Auction/Claim Box Z1a alerts degrade to tooltip-only on Full Screens (`hud.md:221–222`).
- **[NICE-TO-HAVE] `R3-N10` — Complete Rule 7 Mention in `AC-MK-08a` (`:697`)** `[qa-lead]` — Also mention `place.market == false` and living beast/colony refusals.
- **[NICE-TO-HAVE] `R3-N11` — `_codex_note_item` Boundary Note in `AC-MK-09a` (`:701`)** `[qa-lead]` — Clarify `_codex_note_item` runs at the `GameSession` wrapper boundary on `buy_bulk`'s returned post-merge `item_id`.
- **[NICE-TO-HAVE] `R3-N12` — `AC-MK-05a` `#15` Recipe Fixture Note (`:691`)** `[qa-lead]` — Note `T2–T4` repeatable pill testing depends on `#15` `OQ #2(b)` or injected fixture recipes.

---

### Specialist Disagreements & Creative Director Adjudications

1. **`max_uses` Pills at Great-Seat Auctions (`R3-B8`):**
   - *`economy-designer`:* Must keep player-owned / Barter / player-consigned `max_uses` resale `<= 0.79×` to preserve Alchemy Rule 12 Formula J.
   - *`game-designer` & `systems-designer`:* Blanket `0.79` makes `:162`'s House `max_uses` Auction lots (`1.15×` reserve) receive `0%` NPC bids.
   - *`[creative-director]` Ruling:* **Adopt Option (a)** — allow standard Auction `upgrade_cap = 1.35` strictly on `consignor_id == ""` (Pavilion-authenticated House) `max_uses` lots at Great-Seat Auctions; keep `0.79` strictly on Direct NPC Barter and player-consigned `max_uses` pills (both `if` and `else` branches, synced into `entities.yaml:3359`); ban `max_uses` pills from NPC consignment. *(Fallback Option (b) — dropping `max_uses` from House Auction lots — remains available if the user prefers a single universal cap without a House-lot distinction.)*
2. **Severity Promotion on Turn-1 `pool_start_of_season` & `auction_fee_income` Reset (`R3-B6`, `R3-B7`):**
   - *`godot-specialist` & `economy-designer`:* Tagged Recommended.
   - *`[creative-director]` Adjudication:* **Promoted to Blocking** because implementing the GDD verbatim disables Turn-1 Pavilion Pawn across the continent and permanently compounds auction fee income into sect budgets every season forever.
3. **No other unresolved specialist disagreements:** All 6 specialists independently converged on `NEEDS REVISION` with strong multi-specialist corroboration across `R3-B1` (4-way), `R3-B10` (3-way), and `R3-B3`/`R3-B11`/`R3-B13`/`R3-B16` (2-way).

---

### Senior Verdict `[creative-director]`
Round 3 validates that the Two-Tier Market creative vision, Option A `grade.value_mult` unification, monotone 5-band hierarchy, universal F1 retail bounds, origin-based provenance, per-sect Elder Bidding, and factual Part A baseline (`4/4` PASS; `19/29` total ACs PASS) are solid and aligned with all 5 Pillars — zero strategic redesigns or user dilemmas remain. Apply the 16 surgical Blocking fixes (and sweep the 14 Recommended items + `design/registry/entities.yaml` re-sync) before running Round 4 `full` `/design-review`, which is positioned cleanly for `APPROVED`.

### Verdict: NEEDS REVISION

Reviewed-Content-Hash: design/gdd/market.md 85cbbbded5c3c63b29df35ee21ecaebbb5eba2ec
Reviewed-Content-Hash: design/registry/entities.yaml fd3336332b636cc4714ab984cd2673e90a080e8d
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/regional-economy-trade.md 9257bff46dc73ef5a8edc524933e48acffcc42f3
Reviewed-Content-Hash: design/gdd/trade-goods.md 4114de5549c4bfffef3fe811c59a175c6cac4188
Reviewed-Content-Hash: design/gdd/artifact-refining.md 436cea9def3ff95d5c1fdb9bd6251c9f0b10ba8a
Reviewed-Content-Hash: design/gdd/talismans.md 24d823c2b0ccdac8985ae020207073ef14e57a2a
Reviewed-Content-Hash: design/gdd/spirit-beasts.md a31c806125919a3f90ecf7c98e00a41d957182c1
Reviewed-Content-Hash: design/gdd/cong-phap.md 3d612c96519e35cf5d52bec0fb420d88d8b78c32
Reviewed-Content-Hash: design/gdd/modifiers.md db9046bdd222e76820aa96ede583f73dea409acd
Reviewed-Content-Hash: design/gdd/power-rankings.md 0dbfc8e4d22fe0b710ec106ed713318d981ffb6f
Reviewed-Content-Hash: design/gdd/sects.md 1d2b81c7d9df97dc754c278db062fa4d317df4c1
Reviewed-Content-Hash: design/gdd/npc-interaction-dialogue.md 421c43be7473a396be22340313873406f35cc6ca
Reviewed-Content-Hash: design/gdd/item-database.md deecc2e2f9d9cc9e3d07ff0f5ee2b62af610bb42
Reviewed-Content-Hash: design/gdd/canh-gioi.md 0895674473ce7c4144af8cd36832e246e0263345
Reviewed-Content-Hash: design/gdd/alchemy.md f1c493503acf3471d11d9c16940387721eea9abd
Reviewed-Content-Hash: design/gdd/formations.md 3a3b92ce1f71d2b406b26e90bad864bae3068c00
Reviewed-Content-Hash: design/ux/hud.md 52ed4ca1a3fa21f9cf00435ee1761e7842247273
Reviewed-Content-Hash: design/ux/inventory.md 199fa75f80c1cd1f117c1b8426c3fdd0da583126
Reviewed-Content-Hash: design/ux/interaction-patterns.md f6e8343efb47aaa5f76b8aed552a1b7e54698d59
Reviewed-Content-Hash: design/ux/character-sheet.md 3c70ddcbf05daf177762502c96937411fd3888ee
Reviewed-Content-Hash: design/ux/province-panel.md 88efc9239093cdee19ec7012fa4ccb1e37e60c60
Reviewed-Content-Hash: design/ux/game-menu.md 0e6eb104c0475f488e4e099618a9a213e4d7a165
Reviewed-Content-Hash: design/accessibility-requirements.md 26a4d001869a6b2b8bfb68aae722594640aaae34
Reviewed-Content-Hash: design/art/art-bible.md b78c36b60550296d7580b427322da0d823f1af34


---

## Round 4 (full) — 2026-11-29 — Verdict: NEEDS REVISION
Review mode: full · Workflow: standard
Workflow tier: standard
Scope signal: XL (producer should verify before sprint planning — 27 system dependencies, 8 formulas, cross-cutting economy/crafting/combat-worker/UI/save-load integration; Phase C1 [Tier-1 + Option A + Pavilion + Barter] vs. Phase C2 [Staggered Auctions + `SeasonBatch` `"m"` opcode + Claim Box] split and dedicated ADR remain mandatory before coding)
Specialists: economy-designer, game-designer, systems-designer, ux-designer, godot-specialist, qa-lead, creative-director
Re-review: Yes — prior verdict was NEEDS REVISION on 2026-11-29 (Round 3: 16 Blocking, 14 Recommended, 12 Nice-to-Have)
Blocking items: 4 | Recommended: 3 | Nice-to-Have: 8
Summary: Round 4 confirms decisive convergence toward `APPROVED`: `14/16` Round 3 Blocking items, `14/14` Round 3 Recommended items, `12/12` Round 3 Nice-to-Have items, and CD Ruling Option (a) (`R3-B8`) + `entities.yaml:3359` are cleanly resolved; `systems-designer` and `qa-lead` issued `APPROVED` (`8/8` Formulas F1–F8 PASS, `30/30` ACs PASS [`4/4` Part A + `26/26` Part B], `0` failures in `100k` F1/haggle and `1,000`-trial F8 adversarial multi-lot property tests). Only **4 surgical Blocking defects** remain: `2` narrow Round 3 partial carry-overs (`R4-B1`: `SeasonBatch` `"m"` wave missing clone `A` in `batch.builds`, both `id_a`/`id_b` in `batch.profiles`, `_bulk_share` budget bypass, and `WorkerThreadPool` thread-safety pre-compile/post-join contract; `R4-B2`: Auction `K_bidders = 8` truncation ignoring `WTP_eff`/`lot.reserve`, letting 8 broke QR/FE collectors crowd out wealthy Elders on House `max_uses` pills, `storage` rings, `cong_phap`, and Stage-2A artifacts) and `2` post-Round-3 cross-GDD drift contradictions against newly updated `design/gdd/spirit-beasts.md` (`R4-B3`: missing `Market.restock_raw()` `m.hub_place_id` hub-shelf visibility floor sequenced strictly after `breakthrough_main_herbs(gd)` filtering; `R4-B4`: `MarketWindow` category filters conflicting with `spirit-beasts.md:624`'s standalone `beast_egg` / `insect_brood` entries in `assets/data/ui_windows.json:34` `inventory.kind_order`). Next pass: Round 5 `lean` (`/design-review --review lean` per `review-loop-full-then-lean.md`) to verify these 4 fixes and close `APPROVED`.
Prior verdict resolved: Partial (strong convergence — `14/16` R3 Blocking, `14/14` R3 Recommended, `12/12` R3 Nice-to-Have, and CD Option (a) resolved; `2` narrow R3 partials + `2` post-R3 `spirit-beasts.md` cross-GDD drift items remain)

---

### Completeness: 6/6 REQUIRED sections present (`standard` tier; 8/8 total including 2 advisory)
Deterministic `gdd-structure-check.sh` output: `PRESENT: Overview,Player Fantasy,Detailed Rules,Formulas,Edge Cases,Dependencies,Tuning Knobs,Acceptance Criteria` (`0` absent, `0` placeholders).
- **REQUIRED at `standard` (6/6 present):** Overview, Detailed Rules (`## Detailed Design`), Formulas (required because numeric rules exist), Edge Cases, Dependencies, Acceptance Criteria.
- **ADVISORY at `standard` (2/2 present):** Player Fantasy, Tuning Knobs.

### Dependency Graph
Every system listed in `## Dependencies` (`market.md:605–622`) and `## Cross-References` (`:699–714`) verified on disk under `design/gdd/`:
- ✓ `regional-economy-trade.md` (`#43`), `trade-goods.md` (`#45`), `world-database.md` (`#3`), `save-load.md` (`#5`), `item-database.md` (`#13`), `time-and-turn.md` (`#4`), `sects.md` (`#26`), `modifiers.md` (`#40`), `character-stats.md` (`#7`), `combat.md` (`#21`), `power-rankings.md` (`#44`), `npc-interaction-dialogue.md` (`#30`), `npc-traits.md` (`#42`), `npc-relationships.md` (`#46`), `cong-phap.md` (`#9`), `canh-gioi.md` (`#8`), `alchemy.md` (`#15`), `artifact-refining.md` (`#16`), `formations.md` (`#17`), `talismans.md` (`#18`), `spirit-beasts.md` (`#19`, **CHANGED since Round 3 — cross-checked!**), `spirit-herbs.md`, `codex-karmic-carryover.md` (`#12`), `event-engine.md` (`#23`), `travel-map.md` (`#25`), `world-generation.md` (`#27`) — all exist on disk (`26/27`).
- ✗ `npc-builds.md` (`#24`) — **NOT FOUND** (explicitly flagged `Not Started` at `:618`; soft Tier-2 dependency for NPC surplus seeding).

### Registry Values
`bash .agents/scripts/registry.sh validate`: clean (`572` entity entries, `0` errors, `0` duplicates). Whole-document case-insensitive regex search against all `572` entry names in `design/registry/entities.yaml` (`_`/` ` normalized): **54 lines matched** in `design/gdd/market.md`.
- **Resolved from Round 3:** All 5 Round 3 registry re-sync targets (`entities.yaml:3317` `decompose_lt` exact integer tenths `< 10`, `:3337–3339` `non_fungible_appraisal` `max(1, floor(0.55 * V_appraised))` & `WorldEconomy.build()` snapshot, `:3359–3361` `npc_item_wtp` `min(upgrade_cap, fodder)` + House `max_uses` `1.35×` + live schemas, `:3378–3379` `auction_resolution` per-lot `reserved_listing_fee` restore + `auction_fee_income = 0.0` reset + `on_person_death` Claim Box sweep, `:7524/:7536` `buy_price_pct`/`sell_price_pct` `#30` `_exec_trade` raw/ore exemption, and `:237` deprecated `presence_price`) verified synced cleanly with `design/gdd/market.md`.
- **Newly Surfaced Cross-GDD Conflicts (Post-Round-3 `spirit-beasts.md` Update):**
  - **CONFLICT — `market.md:58` vs `spirit-beasts.md:136, :670, :711, :718`:** `market.md:58` specifies `units = floor(share × pool[g] / unit_value)` unconditionally, omitting `spirit-beasts.md:136`'s `Market.restock_raw()` `m.hub_place_id` hub-shelf visibility floor (`units = maxi(1, units)` when `pool[g] >= v`, strictly after `breakthrough_main_herbs(gd)` filtering) (`R4-B3`).
  - **CONFLICT — `market.md:684, :697, :743` vs `spirit-beasts.md:624`:** `market.md:684` claims `ui_windows.json:34` `inventory.kind_order` verbatim order while folding `beast_egg`/`insect_brood` under `Bảo vật` (`4` sub-kinds), contradicting `spirit-beasts.md:624`'s standalone registration of `["beast_egg", "Trứng Linh Thú"]` and `["insect_brood", "Trùng Noãn"]` between `"talisman"` and `"herb"` (`R4-B4`).
- **Minor Registry Housekeeping (`R4-N5`, non-blocking):** `entities.yaml:3337` (`pawn_offer_raw` vs `0.55` to encompass `×1.5` forbidden-manual note), `:3339` (`not shelf_origin and not market_bought` guard on `×1.5`), and `:3378` (trim redundant trailing `/fire`).

---

### Round 3 Verification Summary (`16` Blocking · `14` Recommended · `12` Nice-to-Have · CD Option a)

#### Round 3 Blocking Items (`14` RESOLVED · `2` PARTIAL)

| R3 ID | R4 Status | Verification Summary |
|---|---|---|
| `R3-B1` | **RESOLVED** | Per-lot `reserved_listing_fee` restore strictly inside Lot `i`'s settlement step pinned across `:164, :171, :549, :560, :563, :580, :584, :750 (AC-MK-13c), :762` & `entities.yaml:3378`. Verified `0 / 1,000` conservation/default failures in adversarial All-In-Lot-1 + Unsold-Lot-2 Python property tests. |
| `R3-B2` | **RESOLVED** | Season-`T` `"open"` transition (never auto-resolving in `WorldTicker.tick()` with `player = null`) + end-of-`T` auto-resolve inside `GameSession._pass_season` strictly BEFORE `season += 1`/`ticker.tick()` using `MoneyLedger.new(db, player)` cleanly specified (`:168–170, :218, :550, :752, :762`). |
| `R3-B3` | **RESOLVED** | `MarketAuctions.on_person_death(db, person_id, player: Character = null)` hooked before `_settle_player_purse` (`game_session.gd:3152`) & `estate_at_death` (`world_ticker.gd:185`), crediting live `player.linh_thach` + DB and sweeping `"claim:*:<person_id>"` before `db.items_on_death`; `AC-MK-13e` asserts One-Life + Continue + NPC death + absent-player sold + `Back to map` (`:167, :548, :752, :762`). |
| `R3-B4` | **PARTIAL** | `T−2` `SeasonBatch` timing, synthetic clone-`B` key `"%s|m|%s"`, `"mirrors"` in `results_to_dict()`/`from_results()`, and `WorkerThreadPool` late consignments added (`:193, :217, :748, :762`); **reopened (`R4-B1`)** because live `rating_service.gd:717–729, :407–409` leaves clone `A` (`id_a`) absent from `batch.builds` for non-panel/non-pair finalists, leaves both `id_a`/`id_b` absent from `batch.profiles` (`pool == null` crash at `season_batch.gd:265`), and lacks `SeasonBatch.budget` / `_bulk_share` exemption + `WorkerThreadPool` thread-safety pre-compile/post-join contract. |
| `R3-B5` | **RESOLVED** | `_guard(true)` / `_guard_mutating()` (`"reason": "event_waiting"`) mandated across all 13 mutating Tier-1/Tier-2 Market actions and mutating `interact` Trade commits (`:45, :589, :742, :762`). |
| `R3-B6` | **RESOLVED** | `m["pool_start_of_season"]` snapshot moved strictly to end of `WorldEconomy.build()` (after `WorldBuilder._step_money()`) AND end of `WorldMoney.season()`, with `AC-MK-12b` verifying Turn-1 `> 0` (`:153, :446, :463, :747, :762`). |
| `R3-B7` | **RESOLVED** | `sect["auction_fee_income"] = 0.0` immediate seasonal reset after folding into `gross_income` cleanly specified (`:171, :568, :584, :750, :762` & `entities.yaml:3379`). *(Minor pin strictly to `WorldMoney._mines()` in `R4-N1`.)* |
| `R3-B8` | **RESOLVED** | CD Ruling Option (a) applied cleanly across `:5, :164, :204, :493–500, :523–524, :531, :600, :749–750` & `entities.yaml:3359–3360, :7560–7562`: House `consignor_id == ""` `max_uses` Great-Seat lots allow `upgrade_cap = 1.35`; Barter & player-consigned `max_uses` clamp `min(0.79, ...)` on both `if` and `else` branches; NPC consignment of `max_uses` banned. |
| `R3-B9` | **RESOLVED** | On-continent raw goods (`ctx.raw == true`) and `linh_thach_khoang` (`9/7`) explicitly exempted from `#30` `_exec_trade` `haggle_prices` (`:13, :84–85, :92–97, :159, :242, :258–262, :595, :734, :762` & `entities.yaml:7524, :7536`). Verified `0 / 100,000` arbitrage/haggle failures. |
| `R3-B10` | **RESOLVED** | `egg.realm_index <= npc.realm_index` and `not npc_owns_colony_species(npc, brood.species_id)` 1-per-species colony ban synced (`:183–184, :201, :621, :711, :748` & `entities.yaml:3361`). |
| `R3-B11` | **RESOLVED** | All 5 live schemas verified exact (`cong_phap` `origin == "authored"` & `cp.names == []` `0.0`, `npc.skills["tran_phap"].level`, `unlock <= 1` vs `npc_slot_count = slots_by_realm[r] + bonus_slots`, `talisman_pattern` `def_of`/`tier_hint`, `artifact_blueprint` `blueprint_min_tier[item.grade]`) (`:135, :176–181, :186, :196–200, :481, :748`). |
| `R3-B12` | **PARTIAL** | Stage-2B `O(1)` calling/slot/non-redundancy gates now execute before `K_bidders = 8` truncation (`:188, :488, :748`), solving non-crafter crowd-out; **reopened (`R4-B2`)** because Stage-2B sorts by `(V_npc desc, disposable_purse desc, npc_id asc)` and Stage-2A by `(fit_raw desc, disposable_purse desc, npc_id asc)` without `WTP_eff`/`lot.reserve` affordability filtering — letting 8 broke QR/FE collectors/parents outrank wealthy CF/NS Elders on House `max_uses` pills & `storage` rings (turning them into 0-bidder unsold lots). |
| `R3-B13` | **RESOLVED** | F5 Z1 Compact Graded uses exact unsigned integer tenths (`fmt_tenths`, 1 decimal `< 10`, integer-only `>= 10`, max `5` chars VI / `4` chars EN, `<= 42 px` / `<= 36 px`) + compact `ResourceBox` padding/socket delta (`:40, :403–413, :425–426, :741, :743, :762`). *(Minor 1-px arithmetic nit `60/52` vs `59/53` in `R4-N7`.)* |
| `R3-B14` | **RESOLVED** | `MarketWindow` moves Settlement/Tier/Embargo to `WindowHost` `window_title(v)`, trims sticky header to 1 status row (incl. inline `Claim (N)`) + 1 Tab bar + inline `[Search…] [Category ▾]` `OptionButton` below `1500 px`, and pins Selected via `GameWindow.use_side(290)` (`:675–680, :743`). *(Live `GameWindow` empty-`bar` separator & stepper wrap polish in `R4-R3`.)* |
| `R3-B15` | **RESOLVED** | Gamepad tab cycling fixed to `LT / RT` (`hud.md:823`, `game_window.gd:240`), and `AuctionHouse` Full Screen rival bidder names fixed to bold relation-colored tooltip-only (`hud.md:219–222, 283`) (`:682, :694, :743–745`). |
| `R3-B16` | **RESOLVED** | All 4 AC calibrations verified exact: `AC-MK-05b` (`:730`, `max(250, ceil(tot_w)+1)` + `ngung_khi_thao` + `world_generation.json` in OQ #3(a)); `AC-MK-12a` (`:746`, same-base, `p_loc = 1.0`, `T2–T3` rolled `G2`, `#16` `fc = 0` cost — `0` violations across all 22 live bases); `AC-MK-14` (`:753`, deterministic `[Integration]`); `AC-MK-15 (3)` (`:648, :754`, `1.0–3.0×` single realm mission pay `[10, 80, 600, 4000, 30000]` & `0.20–1.80×` / `0.70–2.0×` talismans verified vs live data). Overall AC pass rate: **`30 / 30` PASS**. |

#### Round 3 Recommended (`14 / 14` RESOLVED) & Nice-to-Have (`12 / 12` RESOLVED)
- **Recommended (`14/14` RESOLVED):** `R3-R1` (Rule 18 `shelf_protected` Tier-1 Buy exemption), `R3-R2` (auto-Showcase weights & `#30` `warm`/`friendly` reconciliation), `R3-R3` (companion tags in `npc_build_tags` & `elem_match >= 0.0` on `treasure`), `R3-R4` (`sect_owner_id != ""` Tier-2 & `×1.5` `shelf_origin`/`market_bought` guard), `R3-R5` (`item_factory.gd:147, 173` `round_half_up()`), `R3-R6` (exact integer `fmt_tenths` & unsigned `compact_z1`), `R3-R7` (Lot `i+1` `O(1)` slot-dominance re-gate), `R3-R8` (`teleport()` & `succeed_heir()` `ensure_stock`), `R3-R9` (`ui_windows.json` `"settings"` registration & `BarterWindow` `ADR-0006` one-job guard), `R3-R10` (`BarterWindow` 2-line stacked cards, 2 tabs, `You add`/`They add` toggle + live balance), `R3-R11` (stale-history banners & entry points), `R3-R12` (`Esc` Step 3 Search, dynamic merged Confirm, `Ctrl+C` parity), `R3-R13` (`AC-MK-11b`/`11c` full accessibility parity), `R3-R14` (`AC-MK-12b` reset, `AC-MK-13a` `"m"`/slot-swap/cache, `13d`/`13e` split).
- **Nice-to-Have (`12/12` RESOLVED):** `R3-N1`..`R3-N12` all cleanly applied.

---

### Findings

#### Blocking Issues (Required Before Implementation — 4 Items)

- **[BLOCKING] `R4-B1` (Reopens `R3-B4` partial) — Rule 11 (`:193`), States (`:217`), `AC-MK-13a` (`:748`), OQ #3(j) (`:762`): `SeasonBatch` `"m"` Wave Missing Clone `A` in `batch.builds`, Missing Both `id_a`/`id_b` in `batch.profiles`, Missing `SeasonBatch.budget`/`_bulk_share` Exemption, & `WorkerThreadPool` Thread-Safety Contract** `[godot-specialist, creative-director]`
  - **Problem:** Live `rating_service.gd:717–729` populates `batch.builds` ONLY for `panels`/`pairs`, and `:407–409` populates `batch.profiles` ONLY for `pairs`. Storing only clone `B` (`"%s|m|%s"`) in `batch.builds` leaves clone `A` (`npc_id`) absent for most auction finalists (silent worker skip at `rating_worker.gd:101`) and leaves both `id_a`/`id_b` absent from `batch.profiles` (crashing `pool == null` / thread fallback at `season_batch.gd:265`). Moreover, `season_batch.gd:112–115` and `game_session.gd:3609, 3621` shrink `budget` under `_bulk_share` during multi-season actions, which can truncate mirror evals to `0` if `"m"` shares `SeasonBatch.budget`.
  - **Exact Fix:** Require `T−2` main-thread planning to populate **both** clone `A` (`npc_id`, if absent) and clone `B` (`"%s|m|%s"`) into `batch.builds` **AND** compile/populate both into `batch.profiles`; execute the `"m"` wave inside `SeasonBatch.run()` strictly **outside `budget` / `panel_budget`** (after `_run_pairs`, before `pool.end()`); and for late `T−2`/`T−1` `WorkerThreadPool` consignments, pre-compile `(profile_A, profile_B)` on the calling thread before `add_group_task`, restrict worker lambdas to immutable `FighterProfile`s + disjoint pre-sized array slots (never `WorldDB`), and write `auction.eval_cache` strictly after `wait_for_group_task_completion`.

- **[BLOCKING] `R4-B2` (Reopens `R3-B12` partial) — Rule 11 (`:187–188`), F7 (`:488`), `AC-MK-13a` (`:748`): Auction `K_bidders = 8` Truncation Ignores `WTP_eff` & `lot.reserve` (Broke-Collector & Broke-Cultivator Crowd-Out)** `[game-designer, creative-director]`
  - **Problem:** Stage-2B (`:188, :488`) truncates to `K_bidders = 8` sorted by `(V_npc desc, disposable_purse desc, npc_id asc)` without checking `WTP_eff` or `lot.reserve`. On Great-Seat House `max_uses` pills (`R3-B8`, `1.15×` reserve) and `storage` rings (`g_eval = 0.65`, no realm gate), ANY 8 broke QR/FE collectors or parents (`fodder_mult = 0.80` → `WTP_mult = 1.2826`) strictly outrank EVERY wealthy non-collector CF/NS Elder (`fodder_mult = 0.55` → `1.2520`) and fill all `8` finalist slots with `WTP_eff < reserve` → `0`-bidder unsold lots (undercutting CD Ruling Option a and `AC-MK-15 (4)`!). Same crowd-out occurs on `cong_phap` (broke low-realm `ref_tier = 0` outranking rich Elders) and Stage-2A artifacts (`:187`: 8 broke high-`fit_raw` cultivators consuming all 48 mirror duels ahead of wealthy `truong_lao`/`tong_chu` Elders).
  - **Exact Fix:** (1) For **Stage-2B Auctions**, compute `O(1)` `WTP_eff = min(V_npc, cash_max + sect_support_est)` across all Stage-1 passers, **filter strictly to `WTP_eff >= lot.reserve`**, and sort/truncate to `K_bidders = 8` by **`(WTP_eff desc, V_npc desc, npc_id asc)`**; (2) for **Stage-2A Auctions**, pre-filter Stage-1 passers to **`cash_max + sect_support_est >= floor(0.90 × lot.reserve)`** (10% headroom for `T−2 → T` purse growth) and sort by **`(fit_raw desc, cash_max + sect_support_est desc, npc_id asc)`** before truncating to `K_bidders = 8` (Direct NPC Barter stays untruncated & purse-independent on `V_npc`); and (3) add a broke-collector crowd-out regression assertion (10 broke QR/FE collectors vs 1 wealthy non-collector CF/NS Elder on a House `max_uses` pill & `storage` ring) to `AC-MK-13a`.

- **[BLOCKING] `R4-B3` — Rule 4 Track 1 (`:58–59`), Dependencies (`:621`), Cross-References (`:711`), `AC-MK-05b` (`:730`), OQ #3(a) (`:762`): Missing `Market.restock_raw()` `m.hub_place_id` Hub-Shelf Visibility Floor (`spirit-beasts.md:136, :670, :711`)** `[economy-designer, game-designer, godot-specialist, creative-director — upheld over systems-designer/qa-lead Recommended]`
  - **Problem:** Updated `design/gdd/spirit-beasts.md:136` & `AC-SB-24` (`:711`) require `Market.restock_raw()` (`market.gd:148`, owned by `market.md` per Rule 1) to apply a hub-shelf floor (`units = maxi(1, units)` when `float(pool[g]) >= unit_value` and `place_id == str(m.get("hub_place_id", ""))`, `world_economy.gd:103`) so rare R4 materials (`yeu_hon_tinh` `480`, `thien_hoa_tinh` `220`, `huyen_bang_tinh` `200`, `hau_tho_tinh` `190`) are not hidden on large-market hub shelves (`lac_ha` `Σ w_place = 238`, `share = 3.36%` hides `yeu_hon_tinh` below `14,280` LT). `market.md:58` still specifies unconditional `units = floor(share × pool[g] / unit_value)` with no hub floor and no filter-first ordering guarantee.
  - **Exact Fix:** Add the hub-shelf floor to Rule 4 (`:58–59`), explicitly sequencing `breakthrough_main_herbs(gd)` exclusion **strictly BEFORE** `if pool[g] >= unit_value and place_id == str(m.get("hub_place_id", "")): units = maxi(1, units)` (bounded by `AC-TG-51b`); cite `spirit-beasts.md:136` in Dependencies (`:621`) & Cross-References (`:711`); queue `market.gd:148` in OQ #3(a) (`:762`); and add a hub-floor + breakthrough-herb precedence assertion to `AC-MK-05b` (`:730`).

- **[BLOCKING] `R4-B4` — UI Requirements (`:684, :697`), `AC-MK-11a` (`:743`) vs `spirit-beasts.md:624`: Contradictory `ui_windows.json:34` `inventory.kind_order` Mapping for `beast_egg` & `insect_brood`** `[ux-designer, creative-director — upheld over game-designer Recommended fold]`
  - **Problem:** Updated `spirit-beasts.md:624` registers `["beast_egg", "Trứng Linh Thú"]` and `["insect_brood", "Trùng Noãn"]` as standalone entries in `assets/data/ui_windows.json:34` `inventory.kind_order` (between `"talisman"` and `"herb"`), directly contradicting `market.md:684` (which claims `ui_windows.json:34` verbatim order while folding `beast_egg`/`insect_brood` under `Bảo vật`) and `:697` / `AC-MK-11a` (`:743`, instructing `inventory.md` to sync `"4 sub-kinds"`).
  - **Exact Fix (CD Ruling — Verbatim Mirror):** Mirror updated `ui_windows.json:34` `inventory.kind_order` verbatim at `:684` — inserting standalone **`Trứng Linh Thú`** (`beast_egg`) and **`Trùng Noãn`** (`insect_brood`) between `Phù lục` and `Linh thảo` (hiding absent category chips at `>= 1500 px` matching `inventory_window.gd:154`; `0 px` extra height in `< 1500 px` `OptionButton`), removing `beast_egg`/`insect_brood` from `Bảo vật`, and updating `"4 sub-kinds"` → `"3 sub-kinds"` (`artifact_blueprint`, `storage`, `talisman_pattern`) at `:697` and `AC-MK-11a` (`:743`).

---

#### Recommended Revisions (3 Items)

- **[RECOMMENDED] `R4-R1` — Game Feel (`:665`) / UI Requirements (`:681, :688`): Surface `0.79×` Private-Elixir Cap & Over-Cap Consignment Reserve Warning** `[game-designer]`
  - Print the `0.79×` private-elixir NPC cap inside `Breakdown` / `BarterWindow`, and show a non-blocking inline warning in the Auction `Consign Lot` picker whenever `player_reserve > floor(effective_npc_cap × V_appraised)` (`0.55×` provenance-capped / `0.79×` player `max_uses` pill / `1.35×` standard) so players never forfeit their `2%` deposit unknowingly.
- **[RECOMMENDED] `R4-R2` — Rule 3 (`:46`), States (`:211`), `AC-MK-05c` (`:731`), OQ #3(h) (`:762`): Add `GameSession.blink()` Trigger & Sequence `_pass_season` `ensure_stock` After `_check_secret_realm_transitions()`** `[godot-specialist]`
  - Add `GameSession.blink()` (`game_session.gd:1669–1682`, Capability `#21`) to `ensure_stock` triggers and place `_pass_season`'s `ensure_stock` strictly after `_check_secret_realm_transitions()` (`game_session.gd:728`, which can eject `player.location_id` to a market gate).
- **[RECOMMENDED] `R4-R3` — UI Requirements (`:680, :685`), OQ #3(g) (`:762`): Live `GameWindow` Empty-`bar` `32 px` Separator Overhead & `use_side(290)` Stepper Wrapping** `[ux-designer]`
  - Hide `GameWindow`'s unused bottom `HSeparator` + empty `bar` (`game_window.gd:48–51, 120–121`, reclaiming `32 px` so the `370 px` lower bound hits `>= 260 px` instead of `232 px`) and wrap `−10 / −1 / +1 / +10 / Max` inside an `HFlowContainer` / 2 rows within `use_side(290)` (`SCROLL_MODE_DISABLED` horizontally) so `_side_scroll` stays strictly at `290 px`.

---

#### Nice-to-Have / Suggestions (8 Items)

- **[NICE-TO-HAVE] `R4-N1` — Pin `sect["auction_fee_income"]` Fold & Reset Strictly to `WorldMoney._mines()` (`:171, :568, :750`)** `[economy-designer, godot-specialist]` — Drop `/ _market_income` (which skips vassal city holders with `0` sites) and pin strictly to `WorldMoney._mines()` (`world_money.gd:97–98`).
- **[NICE-TO-HAVE] `R4-N2` — Update Shifted Line Citations (`:153, :184, :201, :446, :621, :711, :762`)** `[systems-designer, game-designer, godot-specialist]` — Update `spirit-beasts.md:150` → `:115–116, :120, :155–156` and `world_economy.gd:115` → `:114`.
- **[NICE-TO-HAVE] `R4-N3` — Canonical Pillar 1 Name (`:9`)** `[game-designer]` — Update `Pillar 1 (Cultivation Fantasy)` → `Pillar 1 (Your Dao, Your Name)` (`game-concept.md:327`).
- **[NICE-TO-HAVE] `R4-N4` — AC Testability Polish (`:729–754`)** `[qa-lead]` — Pin `AC-MK-12a (2)` `E[Pawn EV]` params (`rho = 1.0, fc <= 0.24, p_crit = 0.225`) & drop tautological parenthetical; add `PlayerSettings` key-registration check to `AC-MK-10a`; add explicit `[Phase C1]`/`[Phase C2]` tags to Part B ACs; add controlling-sect member positive control for `Embargoed` in `AC-MK-08c (1)`.
- **[NICE-TO-HAVE] `R4-N5` — Minor Death-State & Registry Wording Hygiene (`:167, :761`; `entities.yaml:3337, :3339, :3378`)** `[economy-designer, systems-designer]` — Clarify `:167` `on_person_death` cancels across both `"announced"` and `"open"` auctions; note OQ #2(j) Round 3 `entities.yaml` entries are already synced (minor wording polish at `:3337` `pawn_offer_raw`, `:3339` `not shelf_origin and not market_bought`, `:3378` trim trailing `/fire`).
- **[NICE-TO-HAVE] `R4-N6` — Generalize Empty `item_tags` Fallback Wording (`:482`)** `[systems-designer]` — Clarify `0.50` default applies to all empty-tag universal items (not only `Giáp`/`Đạo Bào`).
- **[NICE-TO-HAVE] `R4-N7` — Live UI Precision Polish (`:413, :425, :681, :741, :762`)** `[ux-designer]` — Update `ResourceBox` arithmetic `59 / 53 px` → `60 / 52 px` (`+10 px` clear of `<= 42 px`, noting direct `32×32` compact socket override); queue `"market": 0.62` & `"barter": 0.62` in `ui_windows.json:9` `"widths"` in OQ #3(g); tighten `:681` `794 px` vs `< 1500 px` breakpoint phrasing.
- **[NICE-TO-HAVE] `R4-N8` — Godot 4.7 `AccessibilityServer.AccessibilityLiveMode` Rename Note (`:695, :762`)** `[godot-specialist]` — Note `Control.accessibility_live` uses `AccessibilityServer.AccessibilityLiveMode` in Godot 4.7 (`breaking-changes.md:21`).

---

### Specialist Disagreements & Creative Director Adjudications

1. **`Market.restock_raw()` `m.hub_place_id` Hub-Shelf Visibility Floor (`R4-B3`, `spirit-beasts.md:136`):**
   - *`economy-designer`, `game-designer`, `godot-specialist`:* **Blocking** — `market.md` owns `restock_raw`, directly contradicts `spirit-beasts.md:136` / `AC-SB-24`, hides R4 materials in `lac_ha`, and needs explicit filter-first (`breakthrough_main_herbs` before `maxi(1, units)`) ordering.
   - *`systems-designer`, `qa-lead`:* **Recommended** — `#20` is internally sound and `spirit-beasts.md:718` already tracks syncing it.
   - *`[creative-director]` Adjudication:* **UPHOLD AS BLOCKING (`R4-B3`).** Direct cross-GDD contradiction on a function `market.md` owns plus a real filter-ordering hazard; trivial surgical fix.
2. **`beast_egg` & `insect_brood` in `ui_windows.json:34` `inventory.kind_order` (`R4-B4`, `spirit-beasts.md:624`):**
   - *`ux-designer`:* **Blocking (Verbatim Mirror)** — match updated `ui_windows.json:34` (`Trứng Linh Thú` & `Trùng Noãn` between `Phù lục` and `Linh thảo`, hiding absent chips at `>= 1500 px`, `0 px` cost in `< 1500 px` `OptionButton`, `3` folded sub-kinds).
   - *`game-designer`:* **Recommended (Explicit Fold)** — explicitly document folding them into `Bảo vật` to preserve a 9-chip budget.
   - *`[creative-director]` Adjudication:* **UPHOLD AS BLOCKING (`R4-B4`) & ADOPT VERBATIM MIRROR.** Preserves a unified Buy→Inventory→Hatch mental model across sibling panels at `0 px` compact height cost and zero visual clutter where eggs/broods are absent.

---

### Senior Verdict `[creative-director]`
`design/gdd/market.md` has converged cleanly across its architecture, economy, formulas (`8/8` PASS), conservation proofs (`0` failures across `100k` F1 and `1k` F8 tests), and ACs (`30/30` PASS), with `14/16` Round 3 Blocking, `14/14` Recommended, and `12/12` Nice-to-Have items resolved. Apply the **4 surgical Blocking fixes** (`R4-B1..B4`) and sweep the `3` Recommended items (`R4-R1..R3`), then run **Round 5 in `lean` mode** (`review-loop-full-then-lean.md`) to confirm those 4 fixes and sign off `APPROVED`.

### Verdict: NEEDS REVISION

Reviewed-Content-Hash: design/gdd/market.md 113673c62a41fd6bf8953e9f2a3416e64d708808
Reviewed-Content-Hash: design/registry/entities.yaml 173953431adbb186fabc0476d6346922effecfa6
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/spirit-beasts.md f52fb3b10e56de57aed8136ee2522f6ad2829944
Reviewed-Content-Hash: design/gdd/artifact-refining.md 436cea9def3ff95d5c1fdb9bd6251c9f0b10ba8a
Reviewed-Content-Hash: design/gdd/talismans.md 24d823c2b0ccdac8985ae020207073ef14e57a2a
Reviewed-Content-Hash: design/gdd/alchemy.md f1c493503acf3471d11d9c16940387721eea9abd
Reviewed-Content-Hash: design/gdd/formations.md 3a3b92ce1f71d2b406b26e90bad864bae3068c00
Reviewed-Content-Hash: design/ux/hud.md 52ed4ca1a3fa21f9cf00435ee1761e7842247273
Reviewed-Content-Hash: design/ux/interaction-patterns.md f6e8343efb47aaa5f76b8aed552a1b7e54698d59
Reviewed-Content-Hash: design/ux/character-sheet.md 3c70ddcbf05daf177762502c96937411fd3888ee
Reviewed-Content-Hash: design/accessibility-requirements.md 26a4d001869a6b2b8bfb68aae722594640aaae34


---

## Round 5 (full) — 2026-11-29 — Verdict: NEEDS REVISION
Review mode: full · Workflow: standard
Workflow tier: standard
Scope signal: XL (producer should verify before sprint planning — 27 system dependencies, 8 formulas, cross-cutting economy/crafting/combat-worker/UI/save-load integration; Phase C1 [Tier-1 + Option A + Pavilion + Barter] vs. Phase C2 [Staggered Auctions + `SeasonBatch` `"m"` opcode + Claim Box] split and dedicated ADR remain mandatory before coding)
Specialists: economy-designer, game-designer, systems-designer, ux-designer, godot-specialist, qa-lead, creative-director
Re-review: Yes — prior verdict was NEEDS REVISION on 2026-11-29 (Round 4: 4 Blocking, 3 Recommended, 8 Nice-to-Have)
Blocking items: 1 | Recommended: 4 | Nice-to-Have: 6
Summary: Round 5 confirms near-complete convergence: all 4 Round 4 Blocking items (`R4-B1`, `R4-B3`, `R4-B4`, and the primary `R4-B2` crowd-out architecture), 3/3 Recommended items (`R4-R1..R3`), 8/8 Nice-to-Have items (`R4-N1..N8`), and the post-Round-4 `m.primary_market_place_id` & `yeu_hon_tinh = 180` cross-sync with `design/gdd/spirit-beasts.md` are cleanly resolved, earning `APPROVED` from `4/6` specialists (`game-designer`, `ux-designer`, `godot-specialist`, `qa-lead` with `30/30` ACs PASS, `7/8` formulas PASS, and `0` failures across `100,000` F1/haggle cases, all `22` live artifact bases, and F5 Z1 exact integer-tenths checks). However, **1 surgical Blocking defect (`R5-B1`)** was newly surfaced inside the `R4-B2` Stage-2B fix: F7 defines `WTP_eff` inconsistently 24 lines apart (`:188, :493` use un-gated `sect_support_est` from `:490` without `g_eval > 0.0`, directly contradicting `:517–518`'s `g_eval > 0.0 AND fit_raw >= 0.0` gate), letting `8` broke `g_eval == 0` collector Elders (`WTP_eff = 7,900`) displace genuine wealthy buyers (`7,606`) on player-consigned `max_uses` pills / low-reserve Stage-2B lots and then collapse to `0` at fire time — turning sellable player lots UNSOLD and forfeiting their `2%` deposit. Fix `R5-B1` (optionally sweeping `R5-R1..R4`), then run Round 6 (`--review lean` or `--review full`) to verify `R5-B1` and close `APPROVED`.
Prior verdict resolved: Partial (`3/4` Round 4 Blocking fully resolved + `R4-B2` partial carry-over into `R5-B1`; `3/3` Recommended, `8/8` Nice-to-Have, and post-R4 `spirit-beasts.md` sync resolved)

---

### Completeness: 6/6 REQUIRED sections present (`standard` tier; 8/8 total including 2 advisory)
Deterministic `gdd-structure-check.sh` output: `PRESENT: Overview,Player Fantasy,Detailed Rules,Formulas,Edge Cases,Dependencies,Tuning Knobs,Acceptance Criteria` (`0` absent, `0` placeholders).
- **REQUIRED at `standard` (6/6 present):** Overview, Detailed Rules (`## Detailed Design`), Formulas (required because numeric rules exist), Edge Cases, Dependencies, Acceptance Criteria.
- **ADVISORY at `standard` (2/2 present):** Player Fantasy, Tuning Knobs.

### Dependency Graph
Every system listed in `## Dependencies` (`market.md:610–628`) and `## Cross-References` (`:704–720`) verified on disk under `design/gdd/`:
- ✓ `regional-economy-trade.md` (`#43`), `trade-goods.md` (`#45`), `world-database.md` (`#3`), `save-load.md` (`#5`), `item-database.md` (`#13`), `time-and-turn.md` (`#4`), `sects.md` (`#26`), `modifiers.md` (`#40`), `character-stats.md` (`#7`), `combat.md` (`#21`), `power-rankings.md` (`#44`), `npc-interaction-dialogue.md` (`#30`), `npc-traits.md` (`#42`), `npc-relationships.md` (`#46`), `cong-phap.md` (`#9`), `canh-gioi.md` (`#8`), `alchemy.md` (`#15`), `artifact-refining.md` (`#16`), `formations.md` (`#17`), `talismans.md` (`#18`), `spirit-beasts.md` (`#19`, **CHANGED since Round 4 — cross-checked!**), `spirit-herbs.md`, `codex-karmic-carryover.md` (`#12`), `event-engine.md` (`#23`), `travel-map.md` (`#25`), `world-generation.md` (`#27`) — all exist on disk (`26/27`).
- ✗ `npc-builds.md` (`#24`) — **NOT FOUND** (explicitly flagged `Not Started` at `:623`; soft Tier-2 dependency for NPC surplus seeding).

### Registry Values
`bash .agents/scripts/registry.sh validate`: clean (`572` entity entries, `0` errors, `0` duplicates). Whole-document case-insensitive regex search against all `572` entry names in `design/registry/entities.yaml` (`_`/` ` normalized): **60 lines matched** in `design/gdd/market.md`.
- **Resolved from Round 4:** All Round 4 registry updates (`entities.yaml:3337` `pawn_offer_raw`, `:3339` `world_economy.gd:114` & `not shelf_origin and not market_bought`, `:3361` `R4-B1/B2`, `:3378` trimmed trailing `/fire`, `:3379` `WorldMoney._mines()` & `"announced"`/`"open"` death cancel) plus deprecated `:237` `presence_price` verified synced with `design/gdd/market.md`.
- **Sync Needed With `R5-B1`:** `entities.yaml:3361` (`npc_item_wtp` notes) will need a 1-line update alongside `R5-B1` to cite live `sect_support` (`g_eval > 0.0`) for Stage-2B vs `sect_support_est` for Stage-2A.
- **Minor Registry Nit (`R5-N2`, non-blocking):** `entities.yaml:3317` (`decompose_lt` notes) still reads `compact ResourceBox 53 px text budget` instead of `52 px` (`R4-N7`, updated at `market.md:417, :429, :702, :746, :748`).

---

### Round 4 & Post-R4 Verification Summary (`4` Blocking · `3` Recommended · `8` Nice-to-Have · Post-R4 Sync)

#### Round 4 Blocking Items (`3` RESOLVED · `1` PARTIAL → `R5-B1`)

| R4 ID | R5 Status | Verification Summary |
|---|---|---|
| `R4-B1` | **RESOLVED** | `market.md:193–196, :221, :621, :753 (AC-MK-13a), :757 (AC-MK-13e), :767 (OQ #3j)` & `entities.yaml:3361` verified against live `rating_service.gd:390–411, 717–730`, `season_batch.gd:95–155, 243–265`, and `rating_worker.gd:89–114`: `T−2` planning populates **both** clone `A` (`npc_id`) and clone `B` (`"%s|m|%s"`) in `batch.builds` AND `batch.profiles`, executes `"m"` strictly outside `budget`/`panel_budget` after `_run_pairs` before `pool.end()`, persists `"mirrors"` in `results_to_dict()`/`from_results()`, and pre-compiles `(profile_A, profile_B)` before `WorkerThreadPool.add_group_task` with post-join `eval_cache` writes. |
| `R4-B2` | **PARTIAL → `R5-B1`** | Stage-2A pre-filtering (`:187, :491`) and Stage-2B `WTP_eff >= lot.reserve` + `(WTP_eff desc, V_npc desc, npc_id asc)` truncation (`:188, :493`) cleanly fix broke-collector crowd-out on House `max_uses` pills (`1.15×`), `storage` rings, `cong_phap`, and standard combat artifacts (`AC-MK-13a (7)` `:753` verified against live `items_recipes.json`); **reopened narrowly as `R5-B1`** because Stage-2B (`:188, :493`) uses un-gated `sect_support_est` (`:490`, omitting `g_eval > 0.0`), contradicting `:517–518` and re-introducing broke-Elder crowd-out on player-consigned `max_uses` pills & low-reserve Stage-2B Great-Seat lots. |
| `R4-B3` + Post-R4 Sync | **RESOLVED** | `market.md:58–59, :217, :237, :626, :716, :735 (AC-MK-05b), :767 (OQ #3a)` cleanly sync `m.primary_market_place_id` (`m.hub_place_id` if `hub.market == true`, else highest-`w_place` `place.market == true` settlement in `m.id`, tie-broken by distance to `m.hub_tile` then `place_id` asc), strictly sequence `breakthrough_main_herbs(gd)` filtering BEFORE `units = maxi(1, units)` (bounded by `AC-TG-51b`), and sync `yeu_hon_tinh = 180` verbatim with `design/gdd/spirit-beasts.md:134, :140, :678, :721`. Zero stale `480` or `m.hub_place_id`-only references remain. |
| `R4-B4` | **RESOLVED** | `market.md:689, :702, :748 (AC-MK-11a), :767 (OQ #3g)` mirror `spirit-beasts.md:628–629` & `ui_windows.json` `inventory.kind_order` verbatim — standalone `Trứng Linh Thú` (`beast_egg`) and `Trùng Noãn` (`insect_brood`) between `Phù lục` and `Linh thảo` (hiding absent chips at `>= 1500 px`, `0 px` extra height in `< 1500 px` `OptionButton`), updating folded sub-kinds to `3` (`artifact_blueprint`, `storage`, `talisman_pattern`). |

#### Round 4 Recommended (`3 / 3` RESOLVED) & Nice-to-Have (`8 / 8` RESOLVED)
- **Recommended (`3/3` RESOLVED):** `R4-R1` (`0.79×` private-elixir cap in `Breakdown`/`BarterWindow` `:670, :686, :748–749` + non-blocking inline over-cap reserve warning in Auction `Consign Lot` `:693, :750`), `R4-R2` (`GameSession.blink()` `game_session.gd:1669–1682` & `_pass_season` `ensure_stock` strictly after `_check_secret_realm_transitions()` `:728` at `:46, :215, :217, :618, :736, :767`), `R4-R3` (hide unused `GameWindow` bottom `HSeparator` + empty `bar` & wrap bulk steppers in `HFlowContainer` / 2 rows within `use_side(290)` at `:685, :690–691, :748, :767` — minor line-number precision tracked in `R5-R2`).
- **Nice-to-Have (`8/8` RESOLVED):** `R4-N1` (`WorldMoney._mines()` `world_money.gd:97–98` strictly pinned at `:171, :573, :619, :717, :755, :767` & `entities.yaml:3379`), `R4-N2` (all `spirit-beasts.md` & `world_economy.gd:114` citations updated), `R4-N3` (canonical `Pillar 1 (Your Dao, Your Name)` at `:9`), `R4-N4` (all 4 AC testability updates verified: `AC-MK-12a` pinned `#16` params & tautology dropped, `AC-MK-10a` `PlayerSettings` check, all 26 Part B ACs phase-tagged, `AC-MK-08c` controlling-sect member positive control), `R4-N5` (`"announced"` & `"open"` death cancel at `:167, :757` & `entities.yaml:3379` + registry polish), `R4-N6` (generalized `0.50` empty `item_tags` default at `:186, :486, :525`), `R4-N7` (`60 / 52 px` compact `ResourceBox` math + direct `32×32` socket + `ui_windows.json:9` widths + `< 1500 px` `BarterWindow` phrasing at `:417, :429, :686, :702, :746, :748, :767`), `R4-N8` (Godot 4.7 `AccessibilityServer.AccessibilityLiveMode` at `:700, :748, :767`).

---

### Findings

#### Blocking Issues (Required Before Implementation — 1 Item)

- **[BLOCKING] `R5-B1` (Narrow carry-over inside `R4-B2`) — Rule 11 (`:188`), Formula F7 (`:490, :493` vs `:517–518`), `AC-MK-13a (6)–(7)` (`:753`), OQ #3(j) (`:767`), `entities.yaml:3361`: Stage-2B `WTP_eff` Uses Un-Gated `sect_support_est` (Ignoring `g_eval > 0.0`), Creating an Intra-Formula `WTP_eff` Conflict & Re-Introducing Broke-Collector Crowd-Out / Deposit Forfeiture** `[economy-designer, systems-designer, game-designer (Recommended), creative-director — upheld as Blocking]`
  - **Problem:** F7 defines the exact same symbol `WTP_eff` inconsistently 24 lines apart: Stage-2B (`:188, :493`) computes `WTP_eff = min(V_npc, cash_max + sect_support_est)` using `:490`'s un-gated `sect_support_est` (which omits `g_eval > 0.0`, valid only for `T−2` Stage-2A pre-filtering before mirror duels run), directly contradicting `:517–518` (which strictly sets `sect_support = 0` whenever `g_eval <= 0.0` or `fit_raw < 0.0`). **Verified Python counterexample:** On a player-consigned `max_uses` pill at a Great-Seat Auction (`V_appraised = 10,000`, `player_reserve = 5,500`, `upgrade_cap = 0.79`), `8` personally broke `g_eval == 0.0` collector Elders (`cash_max = 0`, `sect_support_est = 20,000`, `fodder = 0.80` → `WTP_mult = 0.79`, `V_npc = 7,900`) compute phantom `:493` `WTP_eff = 7,900`, strictly outranking `2` wealthy genuine `g_eval = 0.65` non-collector buyers (`WTP_mult = 0.7606`, `V_npc = 7,606`, `WTP_eff = 7,606`), filling all `K_bidders = 8` finalist slots, and then collapsing at fire-time `:517` (`g_eval == 0.0 → sect_support = 0`) to true `WTP_eff = 0 < 5,500` — turning a sellable lot into a `0`-bidder **UNSOLD** lot and forfeiting the player's `2%` deposit! Same crowd-out hits any player-consigned Stage-2B manual/ring/diagram/egg/brood with `player_reserve <= 0.80 × V_appraised`.
  - **Exact Fix:**
    1. Keep un-gated `sect_support_est` (`:490`) scoped strictly to `T−2` **Stage-2A** pre-filtering (`:187, :491`).
    2. In **Stage-2B** (`market.md:188`, `:493`, `entities.yaml:3361`), specify that `O(1)` Stage-2B finalist selection executes at fire time `T` sequentially per Lot `i` using F7 `:517–518`'s **exact `g_eval > 0.0 AND fit_raw >= 0.0`-gated `sect_support`** (`sect_support_2b = sect_support_est if (g_eval > 0.0 and fit_raw >= 0.0) else 0`, reading live `cash_max` and live `sect_auction_budget_rem[sid]`), so Stage-2B `WTP_eff` matches `:518` identically before filtering `WTP_eff >= lot.reserve` and sorting/truncating to `K_bidders = 8`.
    3. Extend `AC-MK-13a (7)` (`:753`) with a 1-line regression case confirming that `8` broke `g_eval == 0.0` collector Elders (`cash_max = 0`, active sect surplus) evaluate `sect_support == 0` (`WTP_eff == 0 < reserve`) on a player-consigned `max_uses` pill (`player_reserve = 0.55 × V_appraised`) and never crowd out a wealthy genuine non-collector buyer.

---

#### Recommended Revisions (4 Items)

- **[RECOMMENDED] `R5-R1` — Rule 11 (`:187`), Formula F7 (`:491`): Stage-2A Low-Reserve Crowd-Out Floor** `[game-designer]`
  - Floor the Stage-2A pre-filter affordability threshold at `floor(0.90 × max(lot.reserve, floor(0.55 × V_appraised)))` so a player consigning a combat artifact at "no-reserve" (`player_reserve = listing_fee = 0.02×`) cannot have `8` broke `0.02×` higher-`fit_raw` cultivators take all `8` mirror-duel slots ahead of wealthy Elders.
- **[RECOMMENDED] `R5-R2` — UI Requirements (`:685`), `AC-MK-11a` (`:748`), OQ #3(g) (`:767`): Fix `GameWindow` Bottom `HSeparator` + `bar` Line Citation & Reclaimed Height** `[ux-designer, godot-specialist]`
  - Update `game_window.gd:48–51, 120–121` (`32 px`) → **`game_window.gd:99–100`** (`show_view()` `:124–138`, reclaiming `~16 px` [`6 + 4 + 6`]) so implementers never touch the header `HSeparator` at `:51`.
- **[RECOMMENDED] `R5-R3` — UI Requirements (`:417`), OQ #3(g) (`:767`): Queue `assets/data/ui_hud.json:7` `resource_box_width_compact: 100 → 112` Sync & Fix `resource_box.gd` Baseline Citations** `[ux-designer, godot-specialist]`
  - Live `assets/data/ui_hud.json:7` ships `"resource_box_width_compact": 100` (vs `hud.md:277`'s `112 px`), leaving `40 px` after `60 px` chrome (`2 px` short of `42 px` VI `"9,9Th"`); queue syncing `ui_hud.json:7` to `112 px` in Phase C1 OQ #3(g), and update live `resource_box.gd` baseline citations (`:32–34` `±6`/`5`, `:100–106` `1.25×` socket).
- **[RECOMMENDED] `R5-R4` — Rule 11 (`:194–195`), OQ #3(j) (`:767`) (Phase C2 ADR Note): Attach `Diagrams.panel_payload()` to Clone `B` & `_cancelled` Guard in `_run_mirrors`** `[godot-specialist]`
  - Live `FighterCompiler.character_build_file()` omits `build["diagram"]` (`RatingService._profile()` attaches `Diagrams.panel_payload()` separately at `rating_service.gd:693–695`); record attaching `Diagrams.panel_payload()` to clone `B` (preventing asymmetric mirror duels for NPCs with Set diagrams) and checking `_cancelled` in `_run_mirrors` in `:194–195` / OQ #3(j) / Phase C2 ADR.

---

#### Nice-to-Have / Suggestions (6 Items)

- **[NICE-TO-HAVE] `R5-N1` — `m.primary_market_place_id` Territory-Change Refresh & Lazy Fallback (`:59, :767`)** `[economy-designer, godot-specialist]` — Note refreshing `m.primary_market_place_id` in `WorldEconomy._sync_regions()` on territory/hub changes (with lazy resolution in `Market.restock_raw()` when absent from an older save).
- **[NICE-TO-HAVE] `R5-N2` — Registry & OQ #2(j) Housekeeping (`entities.yaml:3317`, `market.md:766`)** `[economy-designer, systems-designer, game-designer, qa-lead]` — Update `entities.yaml:3317` `53 px → 52 px` and prune already-completed Round 4 `entities.yaml` to-dos from OQ #2(j).
- **[NICE-TO-HAVE] `R5-N3` — F7 Variables Table & Minor Prose Precision (`:59, :522–534, :567`)** `[systems-designer]` — Add `sect_support_est`, `sect_support`, and `sect_auction_budget_rem` rows to F7's Variables table (`:522–534`), clarify `:567` `(hammer if player won)` on House/Showcase `p_part`, and write `"shortest Euclidean distance to m.hub_tile"` at `:59, :735, :767`.
- **[NICE-TO-HAVE] `R5-N4` — Minor 1-Line Shifted Code Citations (`:170, :685–702, :748, :767`)** `[ux-designer, godot-specialist, qa-lead]` — Sync `ui_windows.json:35` (`inventory.kind_order`), `inventory_window.gd:168–170, 188–189`, `game_window.gd:219–226`, and `game_session.gd:702`.
- **[NICE-TO-HAVE] `R5-N5` — `/ux-design` `GameWindow.use_side(290)` Carry-Forward Note (`:685`)** `[ux-designer]` — Carry the `use_side(290)` responsive width/scroll constraint into `design/ux/market-window.md` authoring.
- **[NICE-TO-HAVE] `R5-N6` — `AC-MK-05b` Sub-Case Wording & `[Phase C1/C2]` Tag Formatting (`:735, :740, :742–743, :748`)** `[qa-lead]` — Explicitly phrase `AC-MK-05b` `(a)` vs `(b)` as separate sub-cases and tag `AC-MK-08a/08c/08d/11a` as `[Phase C1/C2]` where minor Phase C2 sub-clauses appear.

---

### Specialist Disagreements & Creative Director Adjudications

1. **`R5-B1` — Stage-2B `WTP_eff` Un-Gated `sect_support_est` (`:188, :490, :493`) vs Fire-Time `g_eval > 0.0`-Gated `sect_support` (`:517–518`):**
   - *`economy-designer`, `systems-designer`:* **Blocking** — direct intra-formula contradiction inside F7 + proven broke-collector crowd-out & `2%` player deposit forfeiture.
   - *`game-designer`:* **Recommended** — independently caught the exact same mismatch, rated non-blocking.
   - *`[creative-director]` Adjudication:* **UPHOLD AS BLOCKING (`R5-B1`).** Two conflicting definitions of `WTP_eff` 24 lines apart fail unambiguous implementability, and the verified `python -I` counterexample (`7,900 > 7,606` → collapses to `0 < 5,500`) silently forfeits a player's `2%` deposit when willing buyers exist — directly breaching `R4-B2`'s crowd-out invariant. Surgical 1-line fix + 1-line regression case in `AC-MK-13a (7)`.
2. **Promotion Check on `R5-R1..R4`:** All `4` remain **Recommended** (`R5-R1` `< 0.55×` reserve is dominated by Pawn; `R5-R2` & `R5-R3` are live citation/Phase C1 queue precision ahead of `/ux-design`; `R5-R4` is a Phase C2 ADR note).

---

### Senior Verdict `[creative-director]`
`design/gdd/market.md` has cleanly closed all `4` Round 4 Blocking items (`R4-B1`, `R4-B3`, `R4-B4`, and the primary `R4-B2` crowd-out architecture), `3/3` Recommended items, and `8/8` Nice-to-Have items, earning `APPROVED` from `4/6` specialists (`game-designer`, `ux-designer`, `godot-specialist`, `qa-lead` with `30/30` ACs PASS). Only **1 surgical Blocking defect (`R5-B1`)** remains — gating Stage-2B Auction `WTP_eff` on `g_eval > 0.0 AND fit_raw >= 0.0` (matching `:517–518`) using live fire-time `cash_max` / `sect_auction_budget_rem[sid]`. Apply `R5-B1` (and sweep `R5-R1..R4` in the same edit), then run Round 6 to confirm `R5-B1` and close `APPROVED`.

### Verdict: NEEDS REVISION

Reviewed-Content-Hash: design/gdd/market.md cdcd22d42e38f502ad362969fd787e14fff7b3a9
Reviewed-Content-Hash: design/registry/entities.yaml 20ec70582330885d91293adf394123fd87820646
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/spirit-beasts.md fc37bd896defd12e1681bddaf7aaf2838901e892


---

## Round 6 (full) — 2026-11-29 — Verdict: APPROVED
Review mode: full · Workflow: standard
Workflow tier: standard
Scope signal: XL (producer should verify before sprint planning — 27 system dependencies, 8 formulas, cross-cutting economy/crafting/combat-worker/UI/save-load integration; preserve the Phase C1 [Tier-1 + Option A `#13` `grade.value_mult` + Pavilion Desk + `BarterWindow`] vs. Phase C2 [Staggered Auctions + `SeasonBatch` `"m"` opcode + Place Claim Box] delivery split, dedicated pre-coding ADR, `/ux-design` specs, and the two Hard Prerequisites [`#13` Option A + `WorldEconomy._calibrate()`, `#15` repeatable `T2–T4` pill recipes])
Specialists: economy-designer, game-designer, systems-designer, ux-designer, godot-specialist, qa-lead, creative-director
Re-review: Yes — prior verdict was NEEDS REVISION on 2026-11-29 (Round 5: 1 Blocking, 4 Recommended, 6 Nice-to-Have)
Blocking items: 0 | Recommended: 0 | Nice-to-Have: 7
Summary: Unanimous **APPROVED** across all `6/6` specialists (`economy-designer`, `game-designer`, `systems-designer`, `ux-designer`, `godot-specialist`, `qa-lead`) and `creative-director` (`0` Blocking, `0` Recommended, `0` Disagreements). The sole Round 5 Blocking defect (`R5-B1`), all `4/4` Recommended revisions (`R5-R1..R4`), and all `6/6` Nice-to-Have items (`R5-N1..N6`, with `entities.yaml:3317` & `:3361` already applied on disk) are cleanly resolved. All `8/8` formulas PASS boundary/degeneracy checks, all `30/30` ACs (`4/4` Part A + `26/26` Part B) PASS QA audit, `python -I` property checks record `0` failures across `100,000` F1/haggle cases, `1,000` F8 multi-lot conservation trials, all `22` live artifact bases under Option A, F5 Z1 exact integer-tenths formatting, and the `R5-B1` broke-collector-Elder crowd-out counterexample; `7` minor non-blocking housekeeping/citation notes (`R6-N1..N7`) remain for opportunistic cleanup during OQ #2 / Phase C1.
Prior verdict resolved: Yes (`1/1` Round 5 Blocking, `4/4` Recommended, and `6/6` Nice-to-Have items resolved)

---

### Completeness: 6/6 REQUIRED sections present (`standard` tier; 8/8 total including 2 advisory)
Deterministic `gdd-structure-check.sh` output: `PRESENT: Overview,Player Fantasy,Detailed Rules,Formulas,Edge Cases,Dependencies,Tuning Knobs,Acceptance Criteria` (`0` absent, `0` placeholders).
- **REQUIRED at `standard` (6/6 present):** Overview, Detailed Rules (`## Detailed Design`), Formulas (required because numeric rules exist), Edge Cases, Dependencies, Acceptance Criteria.
- **ADVISORY at `standard` (2/2 present):** Player Fantasy, Tuning Knobs.

### Dependency Graph
Every system listed in `## Dependencies` (`market.md:613–630`) and `## Cross-References` (`:707–722`) verified on disk under `design/gdd/`:
- ✓ `regional-economy-trade.md` (`#43`), `trade-goods.md` (`#45`), `world-database.md` (`#3`), `save-load.md` (`#5`), `item-database.md` (`#13`), `time-and-turn.md` (`#4`), `sects.md` (`#26`), `modifiers.md` (`#40`), `character-stats.md` (`#7`), `combat.md` (`#21`), `power-rankings.md` (`#44`), `npc-interaction-dialogue.md` (`#30`), `npc-traits.md` (`#42`), `npc-relationships.md` (`#46`), `cong-phap.md` (`#9`), `canh-gioi.md` (`#8`), `alchemy.md` (`#15`), `artifact-refining.md` (`#16`), `formations.md` (`#17`), `talismans.md` (`#18`), `spirit-beasts.md` (`#19`, `APPROVED` — verified synced), `spirit-herbs.md`, `codex-karmic-carryover.md` (`#12`), `event-engine.md` (`#23`), `travel-map.md` (`#25`), `world-generation.md` (`#27`) — all exist on disk (`26/27`).
- ✗ `npc-builds.md` (`#24`) — **NOT FOUND** (explicitly flagged `Not Started` at `:626`; soft Tier-2 dependency for NPC surplus seeding).

### Registry Values
`bash .agents/scripts/registry.sh validate`: clean (`572` entity entries, `0` errors, `0` duplicates). Whole-document case-insensitive regex search against all `572` entry names in `design/registry/entities.yaml` (`_`/` ` normalized): **60 lines matched** in `design/gdd/market.md`.
- **Resolved from Round 5 (`0` conflicts):** `entities.yaml:3317` (`decompose_lt` notes: `52 px` compact `ResourceBox` text budget) and `:3361` (`npc_item_wtp` notes: `sect_support_est` scoped strictly to `T−2` Stage-2A with `floor(0.90 * max(lot.reserve, floor(0.55 * V_appraised)))` floor; Stage-2B fire-time sequential `g_eval > 0.0 AND fit_raw >= 0.0`-gated `sect_support_2b` over live `cash_max` & `sect_auction_budget_rem[sid]`; `Diagrams.panel_payload()` & `_cancelled`), plus `:237` deprecated `presence_price` and all `#20` formula/constant entries (`:3252–3381`, `:7519–7564`) verified synced with `design/gdd/market.md`.
- **Minor Registry Housekeeping (`R6-N4`, non-blocking):** `entities.yaml:3301` (`phu_bao_collector_payout` `output_range`) lists Branch 3's `pool_balance`-capped upper bound while omitting Branch 1 off-continent's uncapped `[1, max(1, floor(0.60 * value_of))]` (already present in `:3302` `expression` and `market.md:381`).

---

### Round 5 Verification Summary (`1` Blocking · `4` Recommended · `6` Nice-to-Have)

#### Round 5 Blocking Items (`1 / 1` RESOLVED)

| R5 ID | R6 Status | Verification Summary |
|---|---|---|
| `R5-B1` | **RESOLVED** | `market.md:5, :187–188, :490, :493, :516–518, :534–536, :756 (AC-MK-13a (6)–(7)(d)), :770 (OQ #3j)` and `entities.yaml:3361` strictly scope un-gated `sect_support_est` to `T−2` Stage-2A pre-filtering before mirror duels run, while Stage-2B executes `O(1)` at fire time `T` sequentially per Lot `i` using exact `g_eval > 0.0 AND fit_raw >= 0.0`-gated `sect_support_2b` over live `cash_max` and `sect_auction_budget_rem[sid]` (algebraically identical to F7 `:517–518`: `min(V_npc, cash_max + B) == min(V_npc, cash_max + min(B, max(0, V_npc - cash_max)))` for all `V_npc >= 1, cash_max >= 0, B >= 0`). Verified in `python -I` on the Round 5 counterexample (`V_appraised = 10,000, reserve = 5,500, upgrade_cap = 0.79`): all `8` broke `g_eval == 0` collector Elders evaluate `sect_support_2b = 0 -> WTP_eff = 0 < 5,500` and are excluded cleanly while the `2` wealthy genuine buyers (`7,606`) clear the lot. Regression case `(d)` verified in `AC-MK-13a (7)` (`:756`). |

#### Round 5 Recommended Items (`4 / 4` RESOLVED)

| R5 ID | R6 Status | Verification Summary |
|---|---|---|
| `R5-R1` | **RESOLVED** | Stage-2A pre-filter affordability floor `floor(0.90 × max(lot.reserve, floor(0.55 × V_appraised)))` wired consistently across `market.md:187, :491, :756 (AC-MK-13a (6)–(7)(c)), :770 (OQ #3j)` and `entities.yaml:3361`; safe down to `V_appraised = 1` and closes `0.02×` no-reserve crowd-out without creating any player trap. |
| `R5-R2` | **RESOLVED** | `market.md:688`, `AC-MK-11a` (`:751`), and OQ #3(g) (`:770`) updated to live `src/ui/windows/game_window.gd:99–100` (toggled in `show_view()` `:124–138`), keeping header `HSeparator` at `:51` untouched and reclaiming `~16 px` (`6 + 4 + 6`). Verified against live `map_screen.gd:1061–1065`, `rosewood_theme.gd:593–594`, and `window_host.gd:45–74`: leaves `~295–300 px` scrollable row viewport (`+35–40 px` over `>= 260 px` floor; even conservative `370 - 110 = 260 px` holds). |
| `R5-R3` | **RESOLVED** | `market.md:417` and OQ #3(g) (`:770`) queue syncing live `assets/data/ui_hud.json:7` `"resource_box_width_compact": 100 → 112` (`hud.md:277`) with `resource_box.gd:32–34, 100–106` baseline citations and `60 / 52 px` compact chrome/text override (`+10 px` clear of worst-case `<= 42 px` VI `"9,9Th"`/`"999C"`). Verified Z1 top-bar total horizontal fit at `1280×720` (`~1,185–1,215 px <= 1,228 px`). |
| `R5-R4` | **RESOLVED** | `market.md:5, :194–195, :756 (AC-MK-13a (2)), :770 (OQ #3j)` and `entities.yaml:3361` specify attaching `Diagrams.panel_payload()` (`rating_service.gd:693–695`) to clone `B`'s `build["diagram"]` and checking `_cancelled` inside `_run_mirrors`, verified against live `rating_service.gd:692–695` and `season_batch.gd:84, 98, 194, 221, 255, 262`. |

#### Round 5 Nice-to-Have Items (`6 / 6` RESOLVED)
- **`R5-N1` RESOLVED:** `WorldEconomy._sync_regions()` refresh + `Market.restock_raw()` lazy fallback cleanly added (`:59, :770`; minor `gd` parameter implementation note in `R6-N7`).
- **`R5-N2` RESOLVED (minor OQ wording nit in `R6-N1`):** `entities.yaml:3317` (`52 px`) and `:3361` (`R5-B1`/`R5-R1`/`R5-R4`) are already applied on disk; OQ #2(j) (`:769`) just still labels the completed Round 5 delta `"pending"`.
- **`R5-N3` RESOLVED:** F7 Variables table rows (`sect_auction_budget_rem`, `sect_support_est`, `sect_support` [`sect_support_2b`]) added at `:534–536`; `(hammer if player won)` added at `:570`; `"shortest Euclidean distance to m.hub_tile"` standardized at `:59, :738, :770`.
- **`R5-N4` RESOLVED:** Shifted line citations verified exact against live code (`ui_windows.json:35`, `inventory_window.gd:168–170, 188–189`, `game_window.gd:219–226`, `game_session.gd:702`).
- **`R5-N5` RESOLVED:** `/ux-design` `GameWindow.use_side(290)` responsive carry-forward note added at `:688`.
- **`R5-N6` RESOLVED:** `AC-MK-05b` (`:738`) explicitly splits Sub-case (a)/(b); `AC-MK-08a` (`:743`), `AC-MK-08c` (`:745`), `AC-MK-08d` (`:746`), and `AC-MK-11a` (`:751`) carry `[Phase C1/C2]` tags.

---

### Quantitative & Audit Checks (Round 6)
- **Formulas (`8 / 8` PASS, `[systems-designer]`):** F1–F8 all verified free of division-by-zero, negative/infinite degeneracy, rounding drift, and `fee_eff > hammer` inversion (`player_reserve >= listing_fee` guarantees `seller_net >= 0`, `gap == 0` at every boundary).
- **Property Tests (`python -I`):** F1 (`100,000` random cases incl. `#30` `haggle_prices` clamp) = `0` arbitrage fails, `0` `0.792` breaches; F8 (`1,000` randomized multi-lot trials incl. adversarial All-In-Lot-1 + Unsold-Lot-2 spend-and-default) = `0` conservation fails, `0` negative balances; Option A `grade.value_mult` across all `22` live bases in `assets/data/items_artifacts.json` = `0` G2→G3 or cross-tier inversions; F5 Z1 Compact Graded exact integer tenths (`<= 5` chars VI / `<= 4` chars EN); `R5-B1` Stage-2B counterexample = `0` broke-Elder crowd-out.
- **Acceptance Criteria (`30 / 30` PASS, `[qa-lead]`):** `4/4` Part A (`AC-MK-01..04`) + `26/26` Part B (`AC-MK-05a..15`) verified deterministic, measurable, properly typed, phase-tagged, and aligned with live tests/code.

---

### Findings

#### Blocking Issues (Required Before Implementation — 0 Items)
- none

#### Recommended Revisions (0 Items)
- none

#### Specialist Disagreements
- none (`6 / 6` specialists and `creative-director` unanimously `APPROVED` with `0` Blocking and `0` Recommended items)

#### Nice-to-Have / Housekeeping Notes (7 Items — Non-Blocking, Fold into OQ #2 / Phase C1)
- **[NICE-TO-HAVE] `R6-N1` — `market.md:769` (OQ #2(j)):** Flip `"serial Round 5 delta pending (R5-B1, R5-R1, R5-N2)"` to `"Round 3–5 sync DONE"` since `design/registry/entities.yaml:3317` (`52 px`) and `:3361` (`sect_support_2b`, `0.55×` Stage-2A floor, `Diagrams.panel_payload()`, `_cancelled`) are already updated on disk `[economy-designer, game-designer, systems-designer, qa-lead]`.
- **[NICE-TO-HAVE] `R6-N2` — `market.md:629` (Dependencies table):** Update Spirit Beasts (`#19`) status from `Designed (#19)` to `Approved (#19)` (`Approved (#16, #17, #18, #19)`) `[game-designer]`.
- **[NICE-TO-HAVE] `R6-N3` — `market.md:155` (Rule 10 Ch. 2A Pavilion Pawn):** Split parenthetical wording to `"recycled by the Pavilion / absorbed by black-market brokers (respectively), both marked destroyed_year = year"` so `T2 grade <= 1` junk is not grouped under black-market brokers `[game-designer]`.
- **[NICE-TO-HAVE] `R6-N4` — `design/registry/entities.yaml:3301` (`phu_bao_collector_payout` `output_range`):** Include Branch 1 off-continent uncapped `[1, max(1, floor(0.60 * value_of))]` alongside Branch 3's `pool_balance`-capped bound (matching `:3302` `expression` and `market.md:381`) `[systems-designer]`.
- **[NICE-TO-HAVE] `R6-N5` — `market.md:417` (Formula F5):** Note compact `ResourceBox` uses Z1 HUD threshold `compact_below: [1600, 900]` (`assets/data/ui_hud.json:38–41`, `map_screen.gd:1380–1383`), distinct from Z6's `compact_width: 1500` (`ui_windows.json:7`) `[ux-designer]`.
- **[NICE-TO-HAVE] `R6-N6` — `market.md:682, :689` (UI Requirements):** Update `window_host.gd:222` → `window_host.gd:267–272` (`_step()` stale-history `{"gone": true}` handler; `:222` is `current()`) `[ux-designer, godot-specialist]`.
- **[NICE-TO-HAVE] `R6-N7` — `market.md:59, :770` (OQ #3(a)):** Note passing `gd: GameData` into `WorldEconomy._sync_regions(gd, db)` (`src/gameplay/economy/world_economy.gd:552`) when refreshing `m.primary_market_place_id` so it can read `cfg.shop.w_place` `[godot-specialist]`.

---

### Senior Verdict `[creative-director]`
I agree fully with all `6/6` specialists (`0` Blocking, `0` Recommended, `0` Disagreements). Every Round 5 finding (`R5-B1`, `R5-R1..R4`, `R5-N1..N6`) is cleanly resolved, `8/8` formulas and `30/30` ACs pass rigorous verification, and `design/gdd/market.md` strongly delivers its xianxia Two-Tier Market player fantasy and all 5 Game Pillars without arbitrage, conservation leaks, or UI/engine contradictions. None of the `7` minor housekeeping/citation notes (`R6-N1..N7`) warrant promotion. Preserve the XL Phase C1 / Phase C2 delivery split, the pre-coding ADR and `/ux-design` specs, and the `#13` Option A + `#15` repeatable `T2–T4` pill Hard Prerequisites before coding. **Final Senior Verdict: APPROVED.**

### Verdict: APPROVED

Reviewed-Content-Hash: design/gdd/market.md 1a92f51f36e449c14a7212324f9b7253f9fcb5a8
Reviewed-Content-Hash: design/registry/entities.yaml 1bafc2dd46d04652e2f3c4935d5b0df434b3f4fa
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/spirit-beasts.md fc37bd896defd12e1681bddaf7aaf2838901e892
