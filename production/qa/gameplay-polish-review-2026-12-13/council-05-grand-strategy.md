# Gameplay Polish Review — Grand Strategy & Living World Lens (`@playtester-gsg`)

**Reviewer:** Grand Strategy Playtester (`@playtester-gsg` — EU4 / CK3 / Victoria 3 / Dwarf Fortress perspective)  
**Target:** *Ten Thousand Daos* (*Vạn Đạo Trường Sinh*) live `HEAD`  
**Scope:** 5,000-cultivator world tick (`WorldTicker`), geography & travel (`Travel`, `TravelGrid`, `Discovery`, `MapChange`), provinces & buildings (`Provinces`, `ProvinceBuildings`, `SectWorks`), regional economy, trade goods, markets, barter & auctions (`WorldEconomy`, `TradeGoods`, `Market*`, `economy.json`), sect politics, wars & Thiên Xu world-police (`SectPolitics`, `SectMembers`), Great Projects (`GreatProjects*`, `great_projects.json`), quests & world events (`QuestGenerator`, `QuestService`, `ScriptedWorldEvents`, `EvergreenWorldCycles`, `CastLifeEngine`), and **player agency / strategic readability** across map and ledger UIs.

---

## 1. What Works Great as a Living GSG World (Do Not Break)

The underlying world simulation on live `HEAD` is legitimately impressive — far deeper than almost any cultivation RPG or sandbox strategy hybrid:

1. **Conserved, Interlocking Regional Economy (`WorldEconomy`, `TradeGoods`, `MoneyLedger`)**
   - 36 catalogued raw trade goods across 9 rarity-banded classes (`herb1..3`, `ore1..2`, `beast1..2`, `special1..2`) flow across 16+ regional markets (`src/gameplay/economy/world_economy.gd:205-293`, `src/gameplay/session/query_economy.gd:616-640`).
   - Inter-market trade links respect distance, road safety, tariffs (`5%–20%` by Openness `1–4` in `assets/data/economy.json:links`), and **sever automatically during active sect wars** (`world_economy.gd:2170`), routing tariff revenue into sect treasuries (`world_economy.gd:2263-2269`) with strict zero-leak money conservation.
2. **Genuine Two-Tier Markets, Mirror-Duel NPC Valuation & Staggered Auctions (`MarketPavilion`, `MarketBarter`, `MarketAuctions`)**
   - Tier-2 direct NPC barter (`market_barter.gd:103-321`) enforces Rule 9 (no looting equipped gear), attitude gates (`warm >= 10`, `friendly >= 30`), bidirectional spirit-stone boot, and deterministic mirror-duel combat valuation (`MarketEval`).
   - *Vạn Bảo Lâu* (`market_pavilion.gd`) enforces a `25%` seasonal liquidity cap, FIFO vault forwarding to regional hubs, and Formula F16 forbidden-manual leak tracking (`economy.json:manual_leak`) when players fence stolen *chân truyền* manuals outside owner territory.
   - Periodic Auctions (`market_auctions_clearing.gd`, `economy.json:auction`) let Elders draw conserved sect treasury support (`sect_support_frac: 0.15`) to outbid rivals on real consigned and house lots, with exact 4-leg integer conservation (`L1312-1350`).
3. **Emergent Geopolitics, Province Development & Thiên Xu World-Police (`SectPolitics`, `SectWorks`, `ProvinceBuildings`)**
   - Border site friction (`sect_politics.gd:634-636`), balance-of-power threat (`_season_bp`, `L714-732`), vassal loyalty / rebellion / emergent splintering & minor-sect collapse (`_emergent_minor_politics`, `L2550-2656`), and uncapped cost-curved province building development (`sect_works.gd`, `province_buildings.gd`) create a genuinely dynamic continental map without arbitrary caps.
   - Thiên Xu's `compact_keeper` doctrine (`assets/data/sects_members.json:politics.compact_keeper`, `sect_politics.gd:1670-1774`) collects Compact Dues and wages zero-conquest `compact_enforce` punitive wars against high-breach aggressors — an authentic xianxia hegemon mechanic.
4. **10 Mechanically Distinct Great Projects (*Đại Công Trình*, `GreatProjects`)**
   - Uncapped refinement scaling (`L_eff = per_stage * (s + ln(1 + R))`, `great_projects_perks.gd:25-32`), shared NPC+player funding pools with Patron status (`25%` stage or `10,000 LT`, `great_projects_sim.gd:790-797`), war/beast-tide setbacks mitigated by `ho_thanh_dai_tran` (`great_projects_sim.gd:1552-1693`), and real systemic payoffs (e.g., Harbour Works reducing inter-market water `tau`, Trade Quarter cutting slippage & markup, Warding Wall boosting regional war defense).
5. **Authored Living Cast & Multi-Branch Chronicle Depth (`ScriptedWorldEvents`, `CastLifeEngine`)**
   - 256 multi-branch scripted events (`1204–1349`, `assets/data/world_scripted_events.json`) with living fallback actors (`scripted_world_events.gd:236-350`), plus 246 featured cast members, 12 multi-stage NPC courtships with a hard player-romance guardrail (`cast_life_engine.gd:115-142`), and 154 autonomous scenarios.

**Core GSG Diagnosis:** The simulation *under the hood* is already 9/10. What holds the game back from a true 10/10 GSG experience is **the membrane between the simulation and the player**: several headline world systems tick past as read-only chronicles, key player actions are disconnected from the systems they narrate, and the strategic map/ledgers hide the very signals a grand-strategy player needs to plan, exploit, and intervene.

---

## 2. Ranked Gameplay Polish Findings

### P0 — Critical Gameplay Disconnects & Broken Sandbox Loops

#### [GSG-P0-1] Evergreen Macro-Cycles Are 95% Chronicle-Only Theater — Zero Playable Participation or Systemic Hooks
- **Evidence:**
  - `src/gameplay/world/evergreen_world_cycles.gd:443,717,1044,1143` sets four world flags (`evergreen_secret_realm_active`, `evergreen_beast_tide_active`, `evergreen_grand_auction_active`, `evergreen_sect_tournament_active`). A full-repo scan across `src/` and `assets/data/` confirms **zero readers** of any of these four flags.
  - `_emit_grand_auction()` (`evergreen_world_cycles.gd:893-1047`) reads the authored 10-venue circuit in `assets/data/economy.json:grand_auctions` (including Thiên Bảo Trai's flagship *Vật Hoa Thị*), picks a real unclaimed lost relic (`_pick_unclaimed_lost_relic`), and prints a chronicle — but **never creates a playable `MarketAuctions` auction** or puts that relic on the bidding block.
  - `_fire_sect_tournament()` (`evergreen_world_cycles.gd:1050-1182`) explicitly **excludes the player** (`if str(p.get("id", "")) == player_id: continue`, `L1158-1159`) and prints a static NPC winner.
  - `_fire_beast_tide()` (`evergreen_world_cycles.gd:546-722`) writes `best_reg["crisis_pressure"]` (`L654`), which is read **only** by `sect_politics.gd:2648` for minor-vassal splintering. It never applies a `Provinces` beast-tide modifier (`provinces_events.gd:334`), never raises travel hazard, never shocks regional market demand, and never spawns a defense bounty.
  - `_fire_secret_realm()` (`evergreen_world_cycles.gd:332-461`) never opens the site's `MapChange` gate (`map_change.gd:46-125`) or spawns an expedition encounter.
- **Root Cause:** Wave-4 `EvergreenWorldCycles` was designed to solve the post-1350 news silence cliff with zero perturbation to `session.rng` or `MoneyLedger`, stopping at Chronicle text and unused `EventStore` flags.
- **Concrete Polish Proposal:** Hook each evergreen cycle into existing gameplay systems while keeping deterministic keyed RNG:
  1. **Grand Auction:** Trigger a real `MarketAuctions` announced auction (`T+4`) at the circuit venue with +2 bonus lots and (when unclaimed) the spotlighted lost relic consigned as a House lot.
  2. **Beast Tide / Demonic Incursion:** Enqueue a real `Provinces` beast-tide/raid modifier on 1–2 frontier provinces in the target region (which automatically feeds `GreatProjects` setbacks & market supply shocks), boost travel hazard temporarily, and post a high-reward regional defense quest on the Quest Board.
  3. **Secret Realm Opening:** Force-open the chosen secret realm / ruin site for 8 seasons with a map emblem and playable exploration encounter.
  4. **Great Sect Tournament:** Include eligible players (via an opt-in invitation event at the host seat) for a 3-round tournament bracket yielding sect standing, prestige/title, and a Tier-2 prize.
- **Effort:** **L** (or **M** phased: Auction + Beast Tide systemic wiring first, Tournament + Secret Realm second).

#### [GSG-P0-2] Sect War Agency Is Inverted: War Quests Give Zero Warscore While `rally_war_banner` Is a Flat 120-LT Instant Warscore Button (And `tong_chu` / Sect Leadership Is Unreachable)
- **Evidence:**
  - All 8 `requires_sect_war: true` war-front quests (`qt_p3_war_*` in `assets/data/quest_templates.json`, offered via `game_session.gd:8917-8996`) only award `standing` (`+5..+10`) and `wealth` (`amount_share: 0.3..0.35`). `src/gameplay/quests/quest_service.gd` has **0 references** to `warscore`, `w_wars`, or `SectPolitics` — risking your life in a Major "Champion Duel" or "Formation Sabotage" war quest moves your sect's warscore by **0**.
  - Conversely, `src/gameplay/sects/sect_politics.gd:44-55, 3605-3714` lets any Inner Disciple+ click `rally_war_banner` every 2 seasons (`_DIPLO_COOLDOWN_RALLY := 2`) for a hardcoded flat **`120` Spirit Stones** (`_RALLY_STONE_COST := 120`, violating data-driven config) to instantly inject `+6` / `+8` (Elder) / `+10` (Sect Head) warscore (`L3232-3237`) with zero combat or risk, AND grants `+40` contribution + `+4` standing back! Against a `30`-threshold site war (`sects_members.json:politics.goal_thresholds.site`) or `48`-threshold vassal war, spending `480–600 LT` (pocket change by Core Formation) trivially wins wars by clicking a button. `_TRUCE_STONE_COST := 300` and `_ENVOY_STONE_COST := 200` are likewise flat hardcoded constants.
  - Reaching Sect Head (`tong_chu`) is **not implemented**: `assets/data/sects_members.json:promotion` stops at `truong_lao`, and `src/gameplay/sects/sect_members.gd:8, 450-456` explicitly documents *"Not built yet: the head seat (rule 28's open seat or trial)"* — leaving `player.sect_rank == "tong_chu"` checks in `sect_politics.gd:3223,3233,3241` and `great_projects_sim.gd:880` unreachable in normal play. Even as a Nascent Soul Elder, players cannot lobby sect dials, soothe/press restless vassals, propose a feud/war, or petition Thiên Xu.
- **Root Cause:** `FP-72a` (war quests) and `FP-72b` (3 diplomacy buttons) shipped independently without wiring war-quest outcomes to `w_wars.ws`, scaling diplomacy costs to realm/sect economy, or finishing Rule 28 headship & Elder Council governance.
- **Concrete Polish Proposal:**
  1. Wire `qt_p3_war_*` completions in `QuestService.apply_outcomes()` to shift `w_wars.ws` by `+3` (errand) / `+5` (ordinary) / `+8` (major) + minor enemy weariness so **fighting on the front actually swings wars**.
  2. Move diplomacy action costs into `sects_members.json:politics.player_diplomacy`, scale stone costs by sect stipend/realm budget, and make `rally_war_banner` require a meaningful war-chest contribution or tie its bonus to completing a war-front sortie (cooldown 4 seasons, not 2).
  3. Implement **Rule 28 Sect Head Succession / Trial** (when the sitting head dies/retires or via Elder challenge at realm parity) plus 3 high-agency Elder/Head levers: **Soothe/Press Vassal** (adjust vassal loyalty), **Propose Stance Shift** (nudge one sect dial by ±1 on cooldown), and **Petition Thiên Xu** (denounce a `compact_breach >= 1.5` aggressor or pay a truce indemnity).
- **Effort:** **S** for (1)+(2); **M–L** for (3).

---

### P1 — High-Impact Strategic Readability & Gameplay Elevation

#### [GSG-P1-1] Misleading Economy Ledger "Arbitrage" Metric & Missing Trade-Route Economics
- **Evidence:**
  - `src/ui/windows/economy_window.gd:1339-1350` computes and displays an **"Arbitrage"** metric well as raw `(max_market.price_mult / min_market.price_mult - 1) * 100%` (e.g., `+35%`).
  - Under live pricing (`src/gameplay/economy/economy_rules.gd:231,261`, `assets/data/economy.json:shop,links`), raw goods pay `bm_raw = 1.10` on buy, `sr_raw = 0.90` on sell (`1.222×` base spread), **plus** destination import tariff `tar_in = 5%–20%` (`economy.json:links.tariff`), settlement margins (`mg_buy`/`mg_sell` up to `1.15/0.90`), and iterative bulk-sell slippage (`market.gd:1945-1952`).
  - Therefore, a displayed **`+35% Arbitrage` good actually yields ~`+1.8%` to `-11%` net** before counting cargo weight (`base_cargo_capacity: 30` in `economy.json:appraisal`), multi-season travel aging, and travel hazards! Break-even between two cities requires `hi_m / lo_m > 1.29` (Openness 4) to `> 1.53` (Openness 1).
  - `query_economy.gd:599-1204` and `economy_window.gd` also omit market shortage/cover (`cover` / `short`), destination tariff rate, commons pool liquidity (`pool_balance`), player travel ETA, and any "Travel to Hub" jump link.
- **Root Cause:** The Economy ledger displays an idealized price-index ratio instead of computing realized round-trip player trade margin.
- **Concrete Polish Proposal:** Replace raw spread with **Realized Net Arbitrage** (`Est. Buy at Cheapest -> Est. Sell at Best Dest` after `bm_raw`, `sr_raw`, destination `tariff`, and 1st-unit slippage), show **Shortage / Glut status** (`cover < 0.8` vs `> 1.5`) and destination **Tariff & Pool Cash** on the Markets tab, and add one-click **Plot Route** buttons from the good dossier to the cheapest/dearest market hub (showing travel seasons & net `LT / weight / season`).
- **Effort:** **S–M**.

#### [GSG-P1-2] Strategic Map Readability Deficit — Only 3 Map Modes Across 705 Provinces & 50 Sects
- **Evidence:**
  - `src/ui/map/map_view.gd:54-56, 3877-3886` implements only 3 province map modes: `MODE_TERRAIN` (`""`), `MODE_DEV` (`"development"`), and `MODE_GOODS` (`"goods"`).
  - `src/ui/greybox/map_screen.gd:2752-2866` (`_sync_map_world_markers`) only draws world-state markers for player tribulation, the player's own sect seat at war, and **last-4-season news** (`cur_abs - ev_abs > 4` at `L2825`). A continental sect war lasting longer than 4 seasons vanishes from the map for non-members!
  - There is **no map lens** for Diplomacy/Wars/Truces, **no map lens** for Markets/Trade Links/Price Heatmaps/Open Auctions, and **no map lens** for Spiritual Qi Density & Danger Tier.
- **Root Cause:** Province map coloring was built for early Development and Trade Goods milestones; later diplomacy, economy, auction, and qi/danger systems never received map lenses.
- **Concrete Polish Proposal:** Add 3 GSG map lenses reusing `set_province_colours(colours, mode)` + live `WorldDB` markers:
  1. **Diplomatic & War Lens:** Live `w_wars` belligerents (crimson, never expiring after 4 news seasons), Pacts (jade), Feuds (amber), Truces (slate), and Thiên Xu Compact Breach glow.
  2. **Market & Auctions Lens:** Market borders, active trade-link flow lines (red dashed when severed by war), price-index tinting for the selected good class, and pulsing auction pins for Announced/Open Periodic Auctions.
  3. **Qi Density & Danger Lens:** Province spiritual density + danger tier `1–4` for abode siting and safe travel planning.
- **Effort:** **M**.

#### [GSG-P1-3] Periodic Auctions Lack a Continental Calendar, Travel-ETA Check, and Working Watch/Wake Hook
- **Evidence:**
  - `src/gameplay/session/query_market.gd:472-478` filters `db.all(_MarketAuctions.TABLE)` strictly to `eff_pid` (the single settlement open in `MarketWindow`). There is **no continental Auction Calendar** in `MarketWindow`, `EconomyWindow`, `OutlinerPanel`, or `MapView`.
  - `src/gameplay/session/advisor.gd:797-872` fires one raw alert per announced/open auction across ~20+ staggered venues (cluttering AlertRow overflow), looks up a **mismatched config key** `"announce_seasons"` instead of `"auction_announce_seasons"` (`L802`, surviving only via its fallback `4`), and branches escalation on `bool(auc.get("watched", false))` (`L820, 842, 868`) — a flag that is **never written anywhere in `src/`**.
  - Because every auction opens for **1 single season** and auto-resolves at season end (`market_auctions_clearing.gd:264-292`), players in multi-year Closed-Door Retreat or traveling across the continent routinely miss auctions with zero preview of lot categories/tiers or whether they can even reach the venue in `seasons_until_fire`.
- **Root Cause:** Periodic Auctions were wired into the per-settlement Market UI and raw Advisor alerts without a continent-wide schedule or retreat-interrupt watch toggle.
- **Concrete Polish Proposal:** Add a **"Continental Auctions"** view (sub-tab in `MarketWindow` Auctions tab or `EconomyWindow`) listing all `announced` & `open` auctions sorted by `seasons_until_fire`, displaying: Venue, Host Sect, Travel ETA vs Time Left (`Reachable` badge), Lot Count & Headline Categories/Tiers, a real **Watch / Pin** button (writing `auc["watched"] = true` and pausing multi-season `cultivate` / `closed_door` at `T - max(1, ceil(ETA))`), and a one-click Travel/Jump button. Fix `advisor.gd:802` to read `auction_announce_seasons`.
- **Effort:** **S–M**.

#### [GSG-P1-4] False Discovery Rumours Create an Undetectable, Infinite Lifespan Sink
- **Evidence:**
  - `src/gameplay/world/discovery.gd:60-74` flags `20%` of heard rumours as `"false": true` (`rumour_false_share: 0.2`), naming a region where the hidden slot does not lie.
  - When searching (`discovery.gd:124-125, 181-198`), `search_chance()` returns strictly `0.0`, yet the log prints `shown` computed with `clue.merged({"false": false}, true)` — e.g., *"You search for a blessed land in X, without luck (38.4% a season)."*
  - A codebase-wide scan (`discovery.gd`, `map_knowledge.gd`, `game_session.gd`) confirms **false clues are never debunked, never decay/exhaust, and cannot be discarded or cross-checked**. A player can burn 10+ seasons of finite mortal lifespan chasing a 0% ghost while the UI claims ~38%/season odds.
- **Root Cause:** Keeping rumour veracity hidden was implemented without an exhaustion cap or verification verb.
- **Concrete Polish Proposal:** Track cumulative searched coverage `1 - prod(1 - shown_i)` (or `searches_done`) per clue; once cumulative coverage exceeds `85%` (or 3–4 failed seasons on a false rumour), reveal *"After exhaustive sweeps, the rumour proves false"* and clear the clue. Additionally, add a **Verify Rumour** interaction (spend a small fee/favour at a local settlement or elder to confirm veracity before committing seasons) and a manual **Discard Clue** button.
- **Effort:** **XS–S**.

---

### P2 — Medium-Impact Depth & Systemic Polish

#### [GSG-P2-1] Sect Geopolitics Opacity: Dials, War Weariness, Vassal Loyalty & Thiên Xu Breach Are Hidden from `SectWindow`
- **Evidence:** `SectPolitics` computes rich strategic state — 5 sect dials (`dials`), vassal loyalty & state (`loyalty`, `loyalty_state`), active war weariness (`w_a`, `w_d` vs `weariness_limit: 40`, `sect_politics.gd:1956-2002`), border friction (`friction()`), and Thiên Xu's `compact_breach` meter (`>= 2.0` triggers `compact_enforce` punitive war, `sect_politics.gd:1684,1725-1728`). Yet `src/ui/windows/sect_window.gd` contains **0 references** to `compact_breach`, `dials`, `vassal`, `weariness`, or `friction`.
- **Root Cause:** `SectWindow` surfaces outcomes (Wars, Allies, Truces, Rivals, Warscore) without the causal meters that make EU4/CK3 diplomacy readable and predictable.
- **Concrete Polish Proposal:** Add a concise **Geopolitical Posture** block to `SectWindow`: (a) Sect Stance pills from `dials` (e.g., *Expansionist*, *Open Markets*, *Militarist*), (b) **Vassals** sub-list with loyalty bands (`Loyal / Restless / Defiant`), (c) **War Weariness** progress beside Warscore in active wars, and (d) **Compact Breach** warning indicator (`0.0 / 2.0`) showing Thiên Xu intervention risk.
- **Effort:** **S**.

#### [GSG-P2-2] No Continental Great Projects Ledger & Unreachable "Founded Minor Sect Seat" Copy
- **Evidence:** `src/gameplay/session/query_great_projects.gd` provides `map_great_projects()` (for map icons) and `province_great_projects()` (single province), but **no continent-wide Wonders Ledger** exists to browse all 12+ starting and player/NPC Great Projects, locate active `funding` pools, compare outsider access fees vs Patron perks, or find the nearest completed *Great Furnace* (`dan_lo`) or *Sanctuary* (`tinh_that`). Additionally, `great_projects_sim.gd:1125,1144` displays *"or a founded minor sect seat"* even though players cannot found minor sects (`sect_politics.gd:816` is NPC-only).
- **Root Cause:** Great Projects UI is fragmented across individual province panels and map pins.
- **Concrete Polish Proposal:** Add a **"Great Wonders"** ledger view (filterable by Kind, Phase: `Funding / Building / Complete / Damaged`, and `My Patronages`) with Perk summary, Outsider Fee, and Jump/Travel buttons; remove/gate the unreachable *"founded minor sect seat"* text until player sect founding exists.
- **Effort:** **S–M**.

#### [GSG-P2-3] Travel Has No Route Posture Choice (Fastest Time-Only A* Ignores Danger & Discovery Tradeoffs)
- **Evidence:** `src/gameplay/world/travel_grid.gd:108-261` builds a single time-minimizing `_ground` `AStarGrid2D` weighted solely by `c / speed`, completely ignoring tile `danger` (`1–4`) and `hazard`. `travel.gd:645-778` exposes only `"ground"` / `"flight"` / `"teleport"` plus opt-in `suc_dia` / `an_than` talismans — players cannot choose a slightly slower **Safe Road/River Route** to avoid Danger-4 wilderness shortcuts, nor a **Scout/Wilderness Route** to maximize `Discovery.check_path()` (`discovery.gd:203-241`).
- **Root Cause:** Only one cached ground pathfinding graph exists.
- **Concrete Polish Proposal:** Add a second cached `AStarGrid2D` (`_ground_safe`, weighting tiles by `dt * (1 + k_haz * tile_hazard)`) and expose a 2-way **Route Preference** (`Fastest` vs `Safest Roads`) in the Travel Preview showing the exact `Seasons` vs `Encounter Risk %` tradeoff before departing.
- **Effort:** **S–M**.

#### [GSG-P2-4] Sect Province Building Orders (`fund_building`) Lack Macro Visibility & ROI Readouts
- **Evidence:** `game_session.gd:1181-1228` allows sect members to fund province buildings, earning contribution + standing and accelerating sect development. However, `query_economy.gd:1209-1229` (`province_orders`) is only inspectable one province at a time across 705 provinces, and returns only `{kind, name, level, cost, repair, affordable}` — omitting build duration (`build_seasons`), building effect (`+Access`, `+Production`, `+Wall`), and contribution/standing earned.
- **Root Cause:** `SectWorks.candidates()` already ranks every sect-wide building candidate by value-per-LT (`sect_works.gd:332`), but the UI only slices it per clicked province.
- **Concrete Polish Proposal:** Expose the sect's **Top 5 Priority Works** inside `SectWindow` (reusing `SectWorks.candidates()`) with explicit effect badges, build seasons, contribution payout, and one-click Jump/Fund.
- **Effort:** **S**.

---

### P3 — Sandbox Interplay & Post-Launch Elevation

#### [GSG-P3-1] Wartime Smuggling / Mercenary Contracts for `tan_tu` & Neutral Cultivators + Patronage Reactions
- **Evidence:** Both war-front quests (`game_session.gd:8920`) and diplomacy actions (`sect_politics.gd:3302`) strictly require membership in a belligerent sect, even though sect wars sever inter-market trade links (`world_economy.gd:2170`) and create sharp regional shortages. Likewise, reaching Great Project Patron status (`newly_patron == true` at `great_projects_sim.gd:797`) grants silent fee waivers with no reactive NPC/elder acknowledgement or chronicle fanfare.
- **Concrete Polish Proposal:** Open **Wartime Blockade-Running / Mercenary Contracts** on border settlement boards during active wars for `tan_tu` and neutral players (high LT payout + standing with buyer, standing penalty with rival), and fire a lightweight patron recognition event/news hook when the player crosses `newly_patron`.
- **Effort:** **M**.

---

## 3. Debate Questions for Council Peers (Wave 2)

1. **Geopolitical Agency Ceiling vs. Xianxia Humility (`@playtester-xianxia`, `@senior-designer`):**  
   Right now, a Nascent Soul / Spirit Transformation cultivator can fund Great Projects and spam a 120-LT `rally_war_banner` button, yet cannot win a Sect Head succession trial (`tong_chu`), sway sect dials, or move warscore via actual war-front quests. Where should the ceiling of player geopolitical power sit? Should `Qi Condensation -> Foundation` stay humble pawns while `Core Formation -> Nascent Soul+` unlock genuine CK3/EU4 sect-council & headship levers — or should we intentionally keep players out of the `tong_chu` chair?

2. **Evergreen Cycles & Auctions: Playable World Interrupts vs. Cultivation Flow (`@senior-designer`, `@playtester-battler`, `@playtester-rpg`):**  
   `EvergreenWorldCycles` (Grand Auctions, Beast Tides, Secret Realms, Sect Tournaments) currently logs news with zero playable entry, and Periodic Auctions vanish in 1 season without pausing Closed-Door Retreat. If we wire these into real playable events + an opt-in **Watch / Wake-Before-Event** interrupt, how do we keep world events exciting without turning multi-year cultivation retreats into annoying popup spam?

3. **Merchant Arbitrage Playstyle vs. "Builds Are the Game" (`@playtester-rpg`, `@senior-designer`):**  
   With `bm_raw = 1.10`, `sr_raw = 0.90`, `5%–20%` tariffs, slippage, and tight cargo caps (`base_cargo_capacity: 30`), pure raw-goods hauling is barely profitable even when `EconomyWindow` advertises `+35% Arbitrage`. Should we fix the ledger to show true net margin AND make regional trade / wartime smuggling a viable merchant playstyle (amplified by storage bags & movement builds), or should regional price swings mainly exist to reward **crafters** sourcing cheap inputs for pills, talismans, and artifacts?
