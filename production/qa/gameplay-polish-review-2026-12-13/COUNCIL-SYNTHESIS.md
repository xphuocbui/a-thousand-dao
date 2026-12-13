# Gameplay Polish Review Council — Master Synthesis (`COUNCIL-SYNTHESIS.md`)

**Game:** *Ten Thousand Daos* (*Vạn Đạo Trường Sinh* — Godot 4.7.1)  
**Review Date:** 2026-12-13 (audited against live `HEAD`)  
**Council Roster:**
- `@council-chair` — Gameplay Council Chair & Adversarial Moderator (independent `HEAD` fact-checker & synthesizer)
- `@senior-designer` — Core Loop, Pacing, Decision Density, Onboarding & Succession (`council-01-senior-designer.md`)
- `@playtester-rpg` — Min-Maxing RPG / PoE Buildcraft & Itemization (`council-02-minmax-rpg.md`)
- `@playtester-battler` — Autobattler / Card-Game Combat & Tactical Loadouts (`council-03-autobattler-card.md`)
- `@playtester-xianxia` — *Phàm Nhân Tu Tiên* Xianxia Fantasy & Cultivation Loops (`council-04-xianxia.md`)
- `@playtester-gsg` — Grand Strategy Living World, Economy & Geopolitics (`council-05-grand-strategy.md`)

**Standing User Rulings Enforced Throughout Moderation:**
1. *Builds are the game* (PoE-style modifier stacking + enablers; every system serves builds).
2. *Limitless scaling / no arbitrary numeric caps* (bound by cost growth, tiers, closes).
3. *Slightly OP builds are fine* (`balance-depth`); hold macro targets (`0.70/0.70/0.30/0.20` player edge; `~27 NA / ~3 HT` in 5,000-cultivator world); no unnecessary nerf/rebalance loops.
4. *Weak `tan_tu` start is intended* (focus on agency/clarity, never buff starting stats).
5. *No spatial combat; multi-fighter combat parked; no environment/terrain/weather combat conditions.*
6. *Sustain is king* (30–60s same-realm fights, quadratic fatigue from 60s+, Linh Lực as true life bar).
7. *Fixed continent, seasonal turns, no LLM required, original IP only.*

*Verification Legend:* `✔` = Directly verified by `@council-chair` on live `HEAD` code/JSON.

---

## 1. Executive Diagnosis

### A. What Is Already 9–10/10 in Gameplay (Do Not Break)

All five specialists converged on a remarkable verdict: **the underlying simulation, combat engine, and buildcraft architecture are already extraordinary.** Almost none of the polish gap requires reinventing core systems — it requires fixing disconnects and opening the membrane between what the engine already computes and what the player can read, plan, and act upon.

1. **PoE-Scale Buildcraft & Combat Engine (`native/fight_core`, `StatSheet`, `FighterCompiler`) `✔`:** Five multiplicative damage layers (`L1..L5`), 4 defense layers, scoped modifiers, `convert_pct >= 15%` tag propagation, elemental weapon tag inheritance, uncapped `Thần Thức` extra-slot scaling (`EquipSlots`), logarithmic Linh Lực sustain (`regen_base: 0.035`, `regen_k: 0.08`), 60s+ quadratic fatigue, 668 authored arts, 6,051 effects, and 34 statuses.
2. **8,066-Node Đạo Đồ, 173 Sets & 754 Named Items `✔`:** 0 missing and 0 `not_run` Đạo Đồ Effects (`58` keystones, `70` Effects, `25` capabilities); 100% of `182` full-set Effects live in `combat_library.json`; land-affinity purity scaling (`0.5 + purity/100`) and F1/F2/F4/Rule-7 refining math (`refinery.gd`).
3. **50 Formation Diagrams as a *Backpack Battles* Loadout Graph `✔`:** `+`/`-`/`?` polarity nodes, 147 `feed` cooldown links, 79 `adj` links, Linh Lực reservation tradeoffs, Dual Presets (Foreseen vs Ambush), and Tier-4 live HUD telegraphs (`fight_hud_telegraphs.gd`) + Phù Bảo Safety Latch + Combat Belt Pills + 13 R8 Dao Prep choices.
4. **Authentic *Phàm Nhân Tu Tiên* Systemic Cultivation `✔`:** 5-root late-game inversion (`0.3×` LK → `6.0×` NA → `9.0×` HT, `character_attributes.json:46-52`), root-to-craft coupling, nonlinear herb aging (`E(x)` knee at 30y) & *đan độc* dampening, 15 hand-crafted 2/3-wave Tribulation bosses reading live `dao_tam`/`tam_ma` (`tribulation_bosses.json:556-747`), Blood-Soul companion contracts, and social clan/trait betrayal memory.
5. **Conserved 5,000-NPC Living World & Regional Economy `✔`:** 36 trade goods across 16+ markets with zero-leak `MoneyLedger` conservation, war-severed trade links, mirror-duel NPC barter valuation (`MarketEval`), *Vạn Bảo Lâu* vault forwarding + F16 forbidden-manual leak trails, 10 mechanically distinct Great Projects (`L_eff = per_stage * (s + ln(1 + R))`), Thiên Xu `compact_keeper` world-police, 342 multi-stage stories, 915 hooks, 256 scripted world events, and stepped `SessionMultiRunner` seclusion cadence.

---

### B. The 5 Systemic Themes Holding Gameplay Back From a True 10/10

1. **The Broken "Build → Prep → Fight → Diagnose → Refine" Loop:** Foreseen combat preparation shows zero enemy scouting intel and hides already-built companion/formation controls (`game_query.gd:5605-5653` `✔`), while `serialize_fight_view()` silently drops talisman/Phù Bảo telemetry, fatigue rows, shield splits, evades, and `dry_at_ms` (`game_query.gd:5527-5542` `✔`). Combined with false-positive `BuildPreflightAnalyzer` padlocks (`40.0` vs `>0.0` `✔`), opaque `CharacterWindow` sustain math, and locked Mastery/Way respec, players fly blind in the game's core pillar.
2. **Dead Promises & Exploitable Build Traps:** `SideTree` grants free stats from unslotted techniques and unequipped bag items while permanently stranding points on item loss (`side_tree.gd:728-754` `✔`); **644 `not_run` Way effect nodes across 272/301 Ways (including 19 `K` capstones)** silently eat 20+ irreversible points (`dao.json` `✔`); Scripture Pavilion `sect_cong_phap_manuals()` has 0 callers (`item_factory.gd:926` `✔`); and `q_extras_ceiling_pp = 10` silently zeroes out Đạo Đồ breakthrough nodes & *Tĩnh Thất* (`cultivation_rules.gd:265-290` `✔`).
3. **The Simulation–Player Membrane (Chronicle-Only World & Inverted Agency):** The 5,000-NPC world ticks brilliantly under the hood, but all 4 `EvergreenWorldCycles` flags have **0 codebase readers** (`evergreen_world_cycles.gd` `✔`), Sect War quests grant **0 warscore** while a flat hardcoded `120 LT` button prints instant warscore (`sect_politics.gd:49` `✔`), `tong_chu` is 100% unreachable despite live gates (`inheritance.gd:143` `✔`), `EconomyWindow` advertises fake gross arbitrage (`economy_window.gd:1339-1350` `✔`), and 705 provinces have only 3 map modes (`map_view.gd:54-56` `✔`).
4. **Split Turn Clock & Seclusion Isolation:** 18+ modal actions call `_pass_season("")` directly outside `TurnController` (discarding partial `season_time_used` and auto-resolving open auctions `✔`), `ClosedDoor` hides multi-year upkeep costs and lacks safety/opportunity stops (`advisor_focus.gd:343-367` `✔`), `auc["watched"]` has 0 writers (`advisor.gd:820` `✔`), and **96.2% (329/342)** of authored stories trigger only on `on_arrive`/`on_talk` (`events_stories.json` `✔`), starving optimal cultivators.
5. **Endgame & Generational Payoff Cliffs:** Reaching Lv 110 *Hóa Thần* culminates in an RNG-gated hook with `"check": {"type": "none"}` (`ev_hook_pinnacle_hoa_than_110` `✔`) and wasted `tu_vi` on declining; Continue-mode death ruins your Cave Abode *before* you pick an heir (`session_succession.gd:85-88` `✔`), resets `MapKnowledge`/`past_ties`, locks out biological children (`families.gd:299,328` `✔`), and triggers a Gen 2+ Karma death spiral.

---

## 2. Debate Ledger (Wave 2 Cross-Examination)

All 5 council peers debated 6 sharp cross-genre tradeoffs on the board (`#12–#17`).

| # | Debate Topic | Positions & Cross-Examination | Council Verdict & Rationale |
|---|---|---|---|
| **D1** | **Combat Agency, 30–60s Dead-Air & Diagram Crafting** | All 5 peers evaluated pure autobattler depth vs mid-fight "Commander Seals", presentation vs mechanical basic-attack pacing, and static vs craftable diagrams. | **UNANIMOUS (5–0):** Keep combat **100% pure deterministic auto-replay** (NO mid-fight manual buttons — preserves Ruling #1, odds/dummy parity, and mirror-duel `MarketEval`). Deliver tactical agency via **Foreseen Scouting + 1 Gambit/Guard per regular art + Plain-Row priority + `XS` partial-fill Diagrams**. Solve 30–60s dead-air via **presentation first** (Slot-Hold OOM/Guard badges + Act ribbons + Auto-Pace `2.5×`), never altering basic-attack combat math (Ruling #3/#6). Ship **Post-Fight Autopsy DTO fix first** paired with Pre-Fight Sheet telemetry + Reference Dummy. **Defer Diagram Inscribing/Crafting (`L`) to P3.** |
| **D2** | **Buildcraft Ergonomics & Chase vs. Xianxia Scarcity + Ruling #3** | `@playtester-rpg` pushed for frictionless respec, chase loops, and `SideTree` W/pt rebalance; `@playtester-xianxia` defended Dao permanence and *Phàm Nhân* scarcity; Chair tested Ruling #3 ("no rebalance loops"). | **UNANIMOUS (5–0):** (a) Fix `unallocate_mastery` + `not_run` warnings immediately; allow **capped-LT Subtree Respec** (with light xianxia *Tán Công* flavor) and **Way-node respec within an already-chosen Way** while keeping the **chosen Way slots permanent**. (b) Bridge build chase into GSG/Sects via **Set Rumor Tracking**, **Dynamic Way Affinity / Sect-Stele Attunement**, and **`learn_sect_cong_phap`** — preserving scarcity while eliminating blind RNG. (c) Fix `SideTree` unslotted/unequipped exploit + 0-refund leak as a P0 bugfix, **skip broad numeric W/pt rebalance loops** (Ruling #3). **5–0 endorse overflow `>10pp` → breakthrough backlash mitigation** (0% macro rate drift). |
| **D3** | **Split Turn Economy vs. Seclusion Purity & Living-World Pull** | `@senior-designer` offered Effort-S pre-flight guards vs Effort-M Focus-queuing for workshop verbs; `@playtester-gsg` & `@playtester-xianxia` weighed seclusion purity against Auctions, Secret Realms, Stories, and Heart Demons. | **UNANIMOUS (5–0):** Adopt **Effort-S Turn Unification** (`⏳ N Seasons` badges + shared pre-flight warning guard on wasted `season_time_used`/open auctions/ripe herbs + 0-season/fractional `quest_deliver`); reject Effort-M workshop Focus-queuing (hurts crafting flow). Adopt **Unified Opt-In Retreat Wake Toggles** (Upkeep shortfall, Watched Auctions at `T - max(1, ceil(ETA))`, Quest ≤2s, `tam_ma >= 40` Heart Demon, opt-in Secret Realms & Ripe Herbs) **+ Post-Seclusion Emergence beat** (`>= 3y` retreats). |
| **D4** | **Geopolitical Ceiling (`tong_chu`, Sect Wars) & Merchant vs. Crafter Economy** | `@playtester-gsg` & `@playtester-xianxia` co-flagged dead `tong_chu` and inverted war agency; all peers guarded against 4X scope creep and commodity-trucking drift. | **CONSENSUS (5–0 core, 3–2 scope split on custom sect founding):** Wire war-quest warscore + scaled/JSON-driven `rally_war_banner` + Enforcement Hall expulsion + **Rule 28 `tong_chu` Succession Trial** + **3 strategic Elder/Head levers** (Vassal / Dial / Thiên Xu) + `SectWindow` geopolitical meters. **Zero 4X province micro.** *Split on custom Sect Founding (`Khai Sơn Lập Phái`):* `@playtester-xianxia`/`@senior-designer`/`@playtester-battler`/`@playtester-rpg` open to lightweight reuse of sect table, while `@playtester-gsg` warns to defer full custom-sect creation to P3 and strip dead copy (`great_projects_sim.gd:1144`) now. **Chair Ruling:** Ship Rule 28 `tong_chu` Succession + 3 levers in **P1**; place custom *Khai Sơn Lập Phái* in **P2/P3** (immediately strip dead copy in P1). **5–0 on Economy:** Fix `EconomyWindow` to show **Realized Net Arbitrage** (`S`); keep spreads serving **crafters & storage-bag opportunists**, defer dedicated merchant/smuggling careers to P3. |
| **D5** | **Endgame Lv 110 Ascension Climax & Continue-Mode Legacy** | `@playtester-xianxia` demanded a 4-wave *Cửu Thiên Phi Thăng Kiếp*; `@playtester-battler`/`@playtester-rpg` backed an apex build exam; `@senior-designer`/`@playtester-gsg` weighed Continue-mode compounding vs roguelite reset. | **UNANIMOUS (5–0 on core, 4–1 nuance on peaceful ascension):** Ship player-initiated Lv 110 **Ascension Ritual + 4-Wave *Cửu Thiên Phi Thăng Kiếp* Ascension Tribulation** (honoring `tribulation_enabled` toggle, replacing dead `tu_vi` stay reward with Dao Stele / Karma / Lineage boons). *Nuance:* `@playtester-battler` suggested an optional high-bar peaceful ritual for pure crafters; `@playtester-xianxia`/`@playtester-gsg` kept True Ascension martial (when `tribulation_enabled == true`, allowing Great Project array aid) and peaceful retirement (*An nhiên tọa hóa*) distinct. **Chair Ruling:** 4-Wave Ascension Tribulation when `tribulation_enabled == true` (with Sanctuary/Array prep bonuses helping crafters) + distinct peaceful Legacy Retirement option. **5–0 on Continue Mode:** Escrow Cave Abode on death (`-1` grade or re-attunement fee; `ruin()` only on Reborn/End) + partial `MapKnowledge`/ties + player `note_child()` + Gen 2+ Legacy Karma floor. |
| **D6** | **ROI Triage — Cross-Peer #1 Must-Ships & Explicit P3 Defers** | Top peer cross-nominations: **Battler P0-1/P0-2** (2× #1: Senior Designer, RPG), **RPG P0-1/P0-2** (1× #1: Battler + 3× runner-up), **Senior Designer P0-2** (1× #1: GSG), **GSG P0-1** (1× #1: Xianxia). | **UNANIMOUS DEFERRALS (5–0):** (1) Mid-fight manual Commander Seals (Rejected); (2) Craftable/Inscribable Diagram Editor (`L` → P3); (3) Dedicated raw-goods merchant-hauling / deep 4X sect micro (Rejected / P3); (4) Full 624 non-capstone `not_run` Way minors & 319 low-grade stat-stick Named Items (P3 — ship `XS` warning badge + 19 `K` capstones first). |

---

## 3. Top 10 Highest-ROI Gameplay Polish Wins

Ranked by **Player-Visible Gameplay Impact ÷ Engineering Effort**, incorporating Wave-2 consensus votes.

| Rank | ID | Title | Systems | Player Impact | Effort | Council Consensus |
|---|---|---|---|---|---|---|
| **1** | **GP-01** | **Post-Fight Autopsy DTO & Causality Fix** (`serialize_fight_view`, `dry_at_ms`, Fatigue/Evade/`LK_HIT` splits + Scorecard) | Combat Core, FightScreen, GameQuery | Resurrects dead `_render_talismans_used()`, reveals shield/ward splits, OOM timestamps, and Fatigue kills — unlocks "why did I lose?" for every fight. | **XS** (DTO) + **S–M** (rows/card) | **5–0 Unanimous** (#1 pick of Senior Designer & RPG) |
| **2** | **GP-02** | **Fix `SideTree` Active-Loadout Exploit & Permanent Point Black Hole** | Đạo Đồ, SideTree, EquipSlots | Eliminates infinite unslotted-manual / bag-item stat exploit and stops selling/losing items from permanently deleting shared Đạo Đồ points. | **S–M** | **5–0 Unanimous** (#1 pick of Battler) |
| **3** | **GP-03** | **Flag All 644 `not_run` Way Effects (`XS`) + Wire 19 Dead Way Capstones & 11 `pending` Đạo Đồ Notables** | Dao Ways, Đạo Đồ, UI | Stops players from burning 20+ irreversible points on dead headline capstones (`Living Arsenal`, `Every Pill Is Perfect`, etc.) and activates 4 already-live Đạo Đồ stats. | **XS** (badges/pending) + **M** (capstones) | **5–0 Unanimous** (#1 pick of Battler) |
| **4** | **GP-04** | **Foreseen Fight Prep War Room (Enemy Intel Strip + Companion Deploy + Formation Preset Swap)** | FightPrepOverlay, FighterCompiler, GameQuery | Turns Foreseen fights from blind coin-flips into tactical *Mechabellum* counter-building using already-built `beast_active`/`deploy_overrides` hooks. | **M** | **5–0 Unanimous** (#1 pick of Senior Designer & RPG) |
| **5** | **GP-05** | **Unified `ClosedDoor` Preview, Upkeep Forecasting & Opt-In Retreat Wake Toggles (incl. Working Auction Watch)** | Advisor, MultiRunner, Auctions, Discovery | Fixes misleading `ClosedDoor` eligibility/0-LT cost, repairs `advisor.gd:802,820` (`auction_announce_seasons` + writable `watched`), and prevents silent upkeep/auction/quest/Heart-Demon losses. | **S** | **5–0 Unanimous** (#1 pick of GSG) |
| **6** | **GP-06** | **Wire Scripture Pavilion (`learn_sect_cong_phap`) + Sect Treasury Exchange** | Sects, GameSession, ItemFactory | Activates already-authored `sects_teaching.json` manuals (`sect_cong_phap_manuals()` has 0 callers!) and gives Sect Contribution real mid/late-game meaning. | **S–M** | **5–0 Unanimous** |
| **7** | **GP-07** | **Fix Sect War Agency (War-Quest Warscore + Scaled `rally_war_banner` + Enforcement Hall Expulsion)** | Sects, Quests, SectPolitics | Makes risking your life in war quests actually move warscore (`+3/+5/+8`), removes the flat `120 LT` instant-win button, and gives sect standing real teeth. | **S** | **5–0 Unanimous** |
| **8** | **GP-08** | **Turn-Clock Safety Guards (`⏳ N Seasons` Badges + Pre-Flight Conflict Check + Free `quest_deliver`) & Quick UI Truth Fixes** | GameSession, TurnController, Advisor, Diagrams | Eliminates surprise season skips/lost `season_time_used`, fixes `diagram_view(0.0)`, `open_count > slot_count` self-brick (`XS`), `BuildPreflightAnalyzer` `40.0` false padlock, `way_glimpse` label, `AlertRow` flood, and `FocusComparison` numbers. | **S** (bundle of `XS` wins!) | **5–0 Unanimous** |
| **9** | **GP-09** | **Lv 110 Player-Initiated Ascension Ritual + 4-Wave *Cửu Thiên Phi Thăng Kiếp* Climax** | Tribulation, Events, Cultivation | Replaces RNG-gated `"check":"none"` Ascension & wasted stay-`tu_vi` with a true xianxia + buildcraft finale (honoring `tribulation_enabled`). | **M** | **5–0 Unanimous** |
| **10** | **GP-10** | **Wire Evergreen World Cycles into Live Gameplay (Real Grand Auctions, Beast Tide Shock, Secret Realms, Player Tournaments)** | WorldTicker, EvergreenCycles, Auctions, Quests | Turns 4 chronicle-only dead flags into the pulsing continental xianxia calendar players can actually travel to, fight in, and bid at. | **M–L** (phased) | **5–0 Unanimous** (#1 pick of Xianxia) |

---

## 4. Deduplicated Master Gameplay Polish List

### P0 — Critical Gameplay Friction & Broken Loops

#### [P0-1] Broken Post-Fight Autopsy & Severed Telemetry (`GP-01`)
- **Sources:** `@playtester-battler` (P0-2), endorsed 5–0
- **Player Impact:** Players cannot learn why a 30–60s sustain fight was won or lost: talisman/Phù Bảo usage panels stay blank, `HitBreakdown` disclaims missing shield splits on every hit, Fatigue kills vanish from the log, and going OOM for the last 25% of a fight isn't flagged.
- **Verified Evidence:**
  - `src/gameplay/session/game_query.gd:5527-5542` `✔` — `serialize_fight_view()` omits `talisman_usages`, `talisman_non_fire_reasons`, `phu_bao_charges_used`, `blood_essence_hp_paid` (read by `src/ui/fight/fight_screen.gd:10680-10773`), plus `deciding_layer`, `a_end`/`b_end`, and `life_costs`.
  - `native/fight_core/src/fight_engine.hpp:1700-1710` `✔` — Quadratic fatigue reduces `s.hp` with zero `log_row()` call.
  - `native/fight_core/src/fight_engine.hpp:4029` `✔` — `LK_HIT` omits `is_crit`, `ward_sh`, `body_sh`, and `ward_drain` (also `3635-3688` Evades/Avoids & `2667-2719` Heals emit zero rows; `fight_core.cpp:406-435` omits `dry_at_ms`; `fight_log.gd:247-310` requires `>= 50%` total dry time).
- **Concrete Polish Action:** (1) `XS` — Serialize missing `FightResult` fields + export `dry_at_ms` from `fight_core.cpp`. (2) `S` — When `log_enabled == true`, emit `LK_FATIGUE`/`LK_EVADE` rows and include `{is_crit, ward_sh, body_sh, ward_drain}` in `LK_HIT`. (3) `M` — Add a 2-tab Post-Fight Autopsy Scorecard (Verdict + "Went dry at Xs / Ward ate X% Qi / Fatigue dealt X" + Damage/Incoming/Qi-Budget bars).
- **Effort:** `XS` (DTO fix) + `S–M` (log causality & scorecard)

#### [P0-2] Foreseen Fight Prep Blindness ("No Scouting, Locked Formations, Hidden Companion Toggles") (`GP-04`)
- **Sources:** `@playtester-battler` (P0-1, P2-2)
- **Player Impact:** Foreseen fights show only a bare win-% pill with zero enemy build intel and lock formation/companion adjustments, turning Prep Talismans, Combat Belt Pills, and R8 Dao Prep choices into blind guesses.
- **Verified Evidence:**
  - `src/gameplay/session/game_query.gd:5605-5653` `✔` — `fight_prep_context()` sends `enemy_id` and `odds_preview`, zero enemy elements, damage layers, wards, formation, or companions.
  - `src/ui/fight/fight_screen.gd:1624-1802` & `src/gameplay/combat/fight/fighter_compiler.gd:2203-2277` — `fight_prep.beast_active` and `deploy_overrides` are already implemented in the compiler, but unexposed in `FightPrepOverlay`.
  - `src/ui/windows/character_window.gd:3919` — Locks Formation Editor while an event is waiting.
- **Concrete Polish Action:** Add a compact **Opponent Intel Strip** (reusing `tribulation_screen.gd:1010-1050` element badges + Body/Qi/Soul offense shares + Ward Intent/Curse tags, scaled by Divine Sense gap), wire `beast_active` / insect `deploy_overrides` (with F6 attrition risk preview), and add a **1-click Foreseen Formation Preset selector** inside `FightPrepOverlay`.
- **Effort:** `M`

#### [P0-3] `SideTree` Unslotted/Unequipped Exploit & Permanent Shared-Point Black Hole (`GP-02`)
- **Sources:** `@playtester-rpg` (P0-1)
- **Player Impact:** Optimal play devolves into learning throwaway manuals to Layer 6 and stuffing unused items in inventory for permanent passive stats; conversely, selling or losing an item permanently strands any shared Đạo Đồ points spent in its side tree.
- **Verified Evidence:**
  - `src/gameplay/dao_do/side_tree.gd:728-754` `✔` — Technique side trees check `c.techniques.has(tech_key)` (never `CongPhap.slotted(c)`); item side trees check `item.owner_id == c.id` (never `equipped`/`CombatPower.controlled`).
  - `src/gameplay/dao_do/side_tree.gd:553-555, 679` `✔` — Only 1 `side_tree_ranks.erase` call exists (inside manual unallocate); 0 refund/cleanup hooks fire when an item is sold, traded, gifted, or destroyed.
- **Concrete Polish Action:** (1) Gate technique side-tree mods on `CongPhap.slotted(c)` and item side-tree mods on `CombatPower.controlled`. (2) Auto-refund shared points and clean `c.side_tree_ranks["item:<id>"]` whenever an item leaves `owner_id == c.id` or is destroyed. (3) Per Standing Ruling #3, skip broad numeric rebalance loops; instead upgrade the 10 template apex nodes with lightweight mechanical identity when convenient.
- **Effort:** `S–M`

#### [P0-4] 644 `not_run` Dao Way Effects (19 Dead Capstones) + 11 Stale `pending` Đạo Đồ Notables & Dead Reserve Lantern (`GP-03`)
- **Sources:** `@playtester-rpg` (P0-2)
- **Player Impact:** Players spend 20+ irreversible shared points (`dao_node_cost: 2`, zero Way respec) climbing to headline Way capstones (`Living Arsenal`, `Every Pill Is Perfect`, `Bloodline Sovereign`, `Heaven's Gambler`, etc.) that execute zero code; 4 Đạo Đồ notables sit `pending` even though their stats are already live.
- **Verified Evidence:**
  - `assets/data/dao.json` × `assets/data/combat_effects.json` `✔` — Out of `5,468` Way Effect node links, **`644` are `not_run: true`** across **`272 / 301` Ways**, including **`19` `K` capstones** (0 GDScript runtime hosts; `build_file_compiler.gd:988-990` silently drops them).
  - `assets/data/dao_do_map.json` — 11 notables remain `pending` (`#4427/#4463` `refine_grade_chance` and `#4843/#5189` `talisman_power_pct` are already live in `refinery.gd:651` / `fighter_compiler.gd:1937`).
  - `assets/data/combat_library.json` — `fire-undying-ember-lantern` reserves Linh Lực with `grants: []`.
- **Concrete Polish Action:** (1) `XS` — Immediately show a clear **"Not yet active"** indicator on `not_run` nodes in `WayGraphView`, promote the 4 live-stat Đạo Đồ `pending` notables (and swap/wire the other 7), and fix `fire-undying-ember-lantern`. (2) `M` — Wire or replace all **19 dead `K` Way capstones** so no Way apex is a trap. *(Defer the remaining ~625 minor flavor `not_run` nodes to P3.)*
- **Effort:** `XS` (UI badges + Đạo Đồ pending + lantern) + `M` (19 capstones)

#### [P0-5] Split Season Action Economy & Silent Partial-Season/Auction Skips (`GP-08` part 1)
- **Sources:** `@senior-designer` (P0-1)
- **Player Impact:** Clicking Brew/Forge/Refine/Build/Breakthrough/Deliver Quest inside a modal immediately advances 1–4 full seasons outside `TurnController`, silently discarding partial `season_time_used` and auto-resolving open auctions; handing in an owned quest item burns 3 entire months.
- **Verified Evidence:**
  - `src/gameplay/session/game_session.gd` `✔` — **18 direct `_pass_season("")` lines** (`L1928, 1999, 2315, 2504, 2727, 2778, 3149, 3311, 3364, 3811, 4923, 5028, 6110, 6826, 8436, 8458, 8533, 8591`) plus modal callers bypass `TurnController.gate()` (`src/ui/turn/turn_controller.gd:471-486`) via `map_screen.gd:5793-5814`.
  - `src/gameplay/session/game_session.gd:8426-8439` `✔` — `quest_deliver` consumes a full `_pass_season("")` to hand over already-owned goods.
- **Concrete Polish Action:** (1) Add standardized `⏳ N Season(s)` badges to all time-advancing modal buttons and route them through a shared pre-advance warning guard when `season_time_used > 0`, an auction is open this season, or ripe herbs/urgent blockers wait. (2) Convert `quest_deliver` to a **0-season** (or `0.10` `season_time_used`) hand-in.
- **Effort:** `S`

#### [P0-6] `ClosedDoor` Preview Misleads on Eligibility/Upkeep & Lacks Safety/Auction/Heart-Demon Wake Stops (`GP-05`)
- **Sources:** `@senior-designer` (P0-2), `@playtester-gsg` (P1-3), `@playtester-xianxia` (P1-2, P2-1)
- **Player Impact:** `ClosedDoor` appears enabled when illegal, displays `0 LT` upkeep while silently draining thousands of stones (ruining works/beasts mid-retreat), never wakes for 1-season Auctions or open Secret Realms, and synchronous `closed_door(years)` ignores bottlenecks completely.
- **Verified Evidence:**
  - `src/gameplay/session/advisor_focus.gd:343-367` `✔` vs `src/gameplay/session/session_multi_runner.gd:587-599` `✔` — Preview omits `is_safe_seclusion_location()` and `fshare >= 0.50`, and leaves `cost["linh_thach"] = 0`.
  - `src/gameplay/session/advisor.gd:802, 820` `✔` — Reads nonexistent key `"announce_seasons"` (JSON uses `auction_announce_seasons` in `economy.json:481`) and checks `auc.get("watched", false)` which has **0 writers** in `src/`.
  - `src/gameplay/session/session_multi_runner.gd:466-510` & `game_session.gd:1817-1869` — `_evaluate_multi_boundary_stops` omits upkeep shortfall, quest deadlines, watched auctions, open secret realms, and `tam_ma >= 40` intrusions; sync `closed_door(years)` skips bottleneck stops.
- **Concrete Polish Action:** (1) Mirror eligibility checks and compute full projected multi-year upkeep (`residence + abode + works + formations + beasts`) in `advisor_focus.gd:343-367`. (2) Fix `advisor.gd:802` key and wire a real `auc["watched"] = true` toggle + **Continental Auction Calendar** (`query_market.gd:472-478` currently single-place only). (3) Unify **Opt-In Retreat Wake Toggles** across `ClosedDoor` and `RetreatUntilRipe` (default-ON: Upkeep shortfall/work fading, Watched Auctions at `T - max(1, ceil(ETA))`, Quest ≤2s, `tam_ma >= 40` Heart Demon; opt-in: Open Secret Realms, Ripe Herbs) and unify sync `closed_door(years)` bottleneck stops.
- **Effort:** `S` (preview + wake stops + `advisor.gd` fix) + `S` (Continental Auction Calendar)

#### [P0-7] Evergreen World Cycles Are Chronicle-Only Theater (0 Flag Readers, Player Excluded From Tournaments) (`GP-10`)
- **Sources:** `@playtester-gsg` (P0-1), #1 pick of `@playtester-xianxia`
- **Player Impact:** Headline continental xianxia events (10-venue Grand Auctions, Beast Tides, Secret Realm openings, Great Sect Tournaments) print news lines that the player cannot attend, fight in, or exploit.
- **Verified Evidence:**
  - `src/gameplay/world/evergreen_world_cycles.gd:443, 717, 1044, 1143` `✔` — All 4 flags (`evergreen_secret_realm_active`, `evergreen_beast_tide_active`, `evergreen_grand_auction_active`, `evergreen_sect_tournament_active`) have **0 readers** across `src/`.
  - `evergreen_world_cycles.gd:893-1047, 1158-1159` — `_emit_grand_auction` never calls `MarketAuctions`; `_fire_sect_tournament` explicitly skips `player_id`; `_fire_beast_tide` never adds a `Provinces` modifier, hazard, or defense bounty.
- **Concrete Polish Action:** Phase 1 (`M`): Wire **Grand Auctions** into real `MarketAuctions` announced lots (+ unclaimed spotlight relic) and **Beast Tides** into real `Provinces` modifiers + travel hazard + regional defense quests. Phase 2 (`M`): Open **Secret Realm** `MapChange` gates for 8 seasons with playable exploration, and send an opt-in 3-round **Sect Tournament** invitation to eligible players.
- **Effort:** `M–L` (cleanly phaseable)

#### [P0-8] Inverted Sect War Agency (`0` Warscore From Quests vs `120 LT` Instant Win) & Unreachable `tong_chu` (`GP-07`)
- **Sources:** `@playtester-gsg` (P0-2), `@playtester-xianxia` (P0-2, P1-3)
- **Player Impact:** Risking your life in war-front quests moves warscore by `0`, while clicking a flat `120 LT` button every 2 seasons wins wars with zero combat; `tong_chu` headship is promised in UI copy and gates apex formations (`chu_thien`, `tu_thien_kiem`), diplomacy bonuses, and milestones, yet is 100% unreachable; and negative standing never triggers expulsion.
- **Verified Evidence:**
  - `src/gameplay/quests/` `✔` — 0 references to `warscore`/`w_wars` in `quest_service.gd` despite 8 `qt_p3_war_*` war quests (`quest_templates.json`).
  - `src/gameplay/sects/sect_politics.gd:44-55` `✔` — Hardcoded `_RALLY_STONE_COST := 120`, `_DIPLO_COOLDOWN_RALLY := 2`, `_RALLY_WARSCORE_BASE := 6` (also flat `200`/`300 LT` envoy/truce).
  - `src/gameplay/world/inheritance.gd:143, 198` `✔`, `src/gameplay/sects/sect_members.gd:8-11, 450-456` `✔`, `sects_members.json:271-282` — 0 code paths assign `player.sect_rank = "tong_chu"` (and `chan_truyen` has no promotion gate), despite live `tong_chu` gates in `sects_teaching.json:68-70, 146-148, 168-170`, `sect_politics.gd:3223`, and `game_session.gd:8870`.
  - Repo-wide `expel` check: 0 Enforcement Hall expulsion mechanics; player stays Elder at `-100` standing.
- **Concrete Polish Action:** (1) `S` — Wire `qt_p3_war_*` outcomes to `w_wars.ws` (`+3/+5/+8`); move diplomacy costs into `sects_members.json` scaled by sect/realm economy (CD 4, tie rally to war-chest/sortie); wire **Enforcement Hall** warning (`< -25`) & expulsion (`< -50` or witnessed sect-murder); strip unreachable `"founded minor sect seat"` copy (`great_projects_sim.gd:1144`). (2) `M` — Unblock `inheritance.gd:143` + add **Rule 28 `tong_chu` Succession Trial** + **3 strategic Elder/Head levers** (Soothe/Press Vassal, Propose 1 Dial Nudge on CD, Petition Thiên Xu on `compact_breach >= 1.5`); wire or clean dead `chan_truyen` ladder copy.
- **Effort:** `S` (warscore + diplomacy scaling + Enforcement Hall) + `M` (`tong_chu` trial + 3 levers)

#### [P0-9] Scripture Pavilion (`Tàng Kinh Các`) Công Pháp Is Display-Only & Sect Treasury Missing (`GP-06`)
- **Sources:** `@playtester-xianxia` (P0-3), endorsed 5–0
- **Player Impact:** All 50 sects have authored Công Pháp libraries rendered in the Sect Window, but players cannot redeem contribution for a single sect manual or sect resource — turning Contribution into a dead currency after 3,000.
- **Verified Evidence:**
  - `src/gameplay/items/item_factory.gd:926` `✔` — `sect_cong_phap_manuals(sect_key, rank)` exists with **0 callers** anywhere in `src/`.
  - `src/gameplay/session/game_session.gd:6377-6414` (`learn_sect_diagram`) — Only diagram redemption is wired; `sect_members.gd:9-10` `✔` confirms sect store/services were never connected.
- **Concrete Polish Action:** Wire `learn_sect_cong_phap(manual_id)` in `game_session.gd` (enforcing rank/standing/signature gates + contribution cost) and add a **Sect Treasury Exchange** (3–6 rotating seasonal sect-specialty herbs, cleansing pills, materials, breakthrough sub-ingredients bought with Contribution).
- **Effort:** `S–M`

#### [P0-10] Anticlimactic Lv 110 Ascension (*Phi Thăng Thượng Giới*): `"check":"none"`, RNG-Gated Revisit, Dead Stay Reward (`GP-09`)
- **Sources:** `@playtester-xianxia` (P0-1), `@senior-designer` (P2-1)
- **Player Impact:** After 100+ hours building an apex *Hóa Thần* cultivator, Ascension is a free no-check dialog button locked behind a 12-season random hook, and choosing to linger awards dead `tu_vi` at the hard Lv 110 cap.
- **Verified Evidence:**
  - `assets/data/events_hooks.json` `✔` — `ev_hook_pinnacle_hoa_than_110` & `ev_hook_pinnacle_ascend_revisit` both execute `"ascend_upper_realm"` with **`"check": {"type": "none"}`**. No player-initiated Ascend action exists in `GameSession`.
  - `ev_hook_pinnacle_ascend_revisit` decline choice grants `tu_vi` at hard-capped Lv 110 (`cultivation_rules.gd:120-124`).
- **Concrete Polish Action:** (1) Expose a permanent player-initiated **Ascension Ritual (*Phi Thăng Nghi Thức*)** button at Lv 110. (2) Route Ascension through a **4-Wave *Cửu Thiên Phi Thăng Kiếp* Ascension Tribulation** in `tribulation_runner.gd` (Body → Qi → Soul/Heart-Demon → Spatial Rift, honoring `tribulation_enabled` and Great Project array prep bonuses), keeping peaceful mortal retirement (*An nhiên tọa hóa*) as a distinct non-ascension ending. (3) Replace dead stay-`tu_vi` with Dao Stele / Karma / Lineage Capstone rewards.
- **Effort:** `M`

---

### P1 — High-Impact Gameplay Elevation

#### [P1-1] Bundle of High-ROI Combat & Buildcraft Truth Fixes (`XS` Each — Ship Together!) (`GP-08` part 2)
- **Sources:** `@playtester-battler` (P1-1, P2-3), `@playtester-rpg` (P1-2 part 1, P1-4), `@senior-designer` (P2-2, P2-3), `@playtester-xianxia` (P2-4)
- **Verified Evidence (all `✔`):**
  1. **Diagram Upgrade Self-Brick (`diagrams.gd:244-246` `✔`, `game_session.gd:6316-6365`):** Raising 8/50 diagrams causes `open_count > slot_count`, silently reverting both presets to Plain Row. **Fix:** Validate `placed_arts_count <= slot_count` instead — fixes the bug *and* unlocks partial-fill formation optimization!
  2. **Formation Editor `0.0` Strength Lie & Phù Bảo Traps (`game_query.gd:5673` `✔`, `diagrams.gd:580-585` `✔`):** Pass `sheet.total("formation_power_pct")` into `diagram_view()` and show live jade/amber match warnings when an art/Phù Bảo misses a `+`/`adj`/`feed` node.
  3. **`BuildPreflightAnalyzer` Parity Bugs (`build_preflight_analyzer.gd:97, 246` `✔` vs `build_file_compiler.gd:368` `✔`):** Align root gate (`40.0` → `> 0.0`) and feed `FighterCompiler.character_build_file` outputs so Ways, Masteries, Side-Trees, Sets, controlled `EquipSlots`, masterwork arts, and `convert_pct` tags are read accurately.
  4. **Dead `nguyen_to` Jewelry Affix (`items_artifacts.json` `✔`, `combat_power.gd:523-530` `✔`):** Exclude `nguyen_to` from 0/0 rings/necklaces (or make it grant scoped elemental `attack_pct`/`resist_pct` on jewelry).
  5. **HUD/Turn/Hook Rough Edges:** Add `"way_glimpse"` to `turn_controller.gd:313-322` `✔`; group per-recipe `craft_*` and per-item `equip_*` alerts in `advisor.gd:3323-3400` so 8 `AlertRow` slots don't flood; pass already-computed `fp_map` `expected_gain` into `FocusComparison` (`map_screen.gd:4673-4681` `✔`); gate `ev_a7h_12` (`events_hooks.json` `✔`) on `deserted == true || sect_standing < 0` so honorable retirees aren't ambushed as traitors.
- **Effort:** `S` total (every sub-item is `XS`)

#### [P1-2] Programmable Art Guards (Gambits) & Plain-Row Priority
- **Sources:** `@playtester-battler` (P1-2), endorsed 5–0 in D1
- **Player Impact:** Replaces 6 hardcoded C++ AI exceptions with real *FFXII / Unicorn Overlord* deckbuilder skill expression in pure autobattler combat.
- **Verified Evidence:** `src/ui/windows/character_window.gd:4944-5035` (guards only on talismans/Phù Bảo), `native/fight_core/src/fight_engine.hpp:2821-2873` (6 hardcoded art exceptions), `game_query.gd:5070` (`max_guards_per_art` already exists).
- **Concrete Polish Action:** Expose **1 lightweight tactical Guard per slotted regular art** (reusing `EffectRunner::holds`: *Always / HP ≤ X% / Qi ≥ X% / Foe Debuffs ≥ N / Empower Ready / Opening Only*), allow **Plain-Row slot priority reordering**, and add an optional **Defensive Qi Reserve Floor** toggle.
- **Effort:** `M`

#### [P1-3] Respec Ergonomics: `unallocate_mastery`, Capped Subtree Respec & Within-Way Node Respec
- **Sources:** `@playtester-rpg` (P1-1), refined 5–0 in D2
- **Player Impact:** Unlocks build pivoting when rare sets/artifacts drop without breaking Xianxia Dao permanence.
- **Verified Evidence:** `src/gameplay/dao_do/dao_do_mastery.gd` `✔` (0 `unallocate_mastery` methods), `src/gameplay/dao_do/dao_do_tree.gd:29, 767-774` `✔` (`RESPEC_COST_LT_BY_REALM = [20..30000]` = 5M+ LT for R4 30% pivot + `would_orphan_mastery` permanent branch lock), `dao_way.gd:1160-1167` (0 Way respec).
- **Concrete Polish Action:** (1) Add `DaoDoMastery.unallocate_mastery()`. (2) Add right-click **Subtree Respec** (with realm-capped LT cost or *Tẩy Đạo Đan* + brief *Tán Công* seasoning). (3) Allow **Way-node respec within an already-chosen Way** (`2×` Đạo Đồ node cost), keeping the **chosen Way slots themselves permanent**.
- **Effort:** `M`

#### [P1-4] Breakthrough `q_extras_ceiling_pp = 10` Overflow → Backlash Mitigation + Full Preview
- **Sources:** `@senior-designer` (P1-1), endorsed 5–0 in D2
- **Player Impact:** High stats (`ngo_tinh`/`dao_tam`) + Grade-3 pills hit `9.0–10.25pp`, silently zeroing Đạo Đồ breakthrough nodes and *Tĩnh Thất* Great Projects — while `dao_node_preview` fails to warn.
- **Verified Evidence:** `src/gameplay/cultivation/cultivation_rules.gd:265-290` `✔` (clamps full sum at `10pp`); `src/gameplay/session/advisor.gd:1385-1391` `✔` (checks only `tree + other`, omitting stats/pill/Tĩnh Thất).
- **Concrete Polish Action:** (1) Fix `advisor.gd:1385-1391` and `breakthrough_preview` to show full `Stats + Pill + Build/World = X / 10pp`. (2) Convert overflow `> 10pp` into **failure backlash mitigation** (reducing `tu_vi_loss_pct` and `failure_tam_ma_gain` up to 50%) — preserving exact `0.70/0.70/0.30/0.20` macro probabilities (Ruling #3) while making every breakthrough investment valuable.
- **Effort:** `XS` (preview) + `S` (overflow mitigation)

#### [P1-5] Cross-Pillar Endgame Chase: Set Rumor Tracking, Dynamic Way Affinity & Deeper Rolled-Artifact Affixes
- **Sources:** `@playtester-rpg` (P1-2, P1-3), `@playtester-gsg` (D2b), `@playtester-xianxia` (D2b)
- **Player Impact:** 75.4% of Ways (227/301) are wild-card-only, 96.5% of Sets (167/173) require unsearchable world-uniques, and non-named crafted artifacts have only 10 flat non-scaling affixes (`T0 == T4`).
- **Verified Evidence:** `assets/data/items_artifacts.json` `✔` (only 10 affixes; `item_factory.gd:51-57` zero tier scaling); `dao_way.gd:34-90` (52 hardcoded affinity Ways vs 301 total); `items_sets.json` (167/173 require uniques).
- **Concrete Polish Action:** (1) Replace the hardcoded 52-ID `_AFFINITY_TAG_WAYS` with dynamic matching on all 301 Ways' `theme_stats`/`category` + add a **Dao Category Focus** / **Sect-Stele Attunement** bias before glimpse rolls (`S`). (2) Add **Set Rumor Tracking** via taverns/Thiên Cơ once holding 1 piece of a set (`M`). (3) Expand rolled artifact affixes from 10 → ~24 build-relevant stats mapped into `crafting_refining.json:f4_element_affixes` with gentle tier scaling `1.0..1.9×` (`M`).
- **Effort:** `M`

#### [P1-6] Continue-Mode Legacy Overhaul: Abode Escrow, Biological/Adopted Children & Gen 2+ Karma Floor
- **Sources:** `@senior-designer` (P1-2), `@playtester-xianxia` (P1-1), endorsed 5–0 in D5
- **Player Impact:** Continue Mode ruins your Cave Abode *before* heir selection, wipes `MapKnowledge`/`past_ties`, makes biological children impossible (leaving `KarmicRules.heir_candidates`'s `"child"` path dead), and traps Gen 2+ high-realm heirs in a Karma deficit.
- **Verified Evidence:**
  - `src/gameplay/session/session_succession.gd:85-88, 570-572` `✔` — Unconditional `CaveAbode.ruin()` at death; `past_ties = []` & fresh `MapKnowledge.start()` on `succeed_heir`.
  - `src/gameplay/relationships/families.gd:160, 299, 328` `✔` — Only caller of `db.note_child()` explicitly skips `is_player`.
  - `src/gameplay/meta/karmic_rules.gd:29-58` & `meta_codex.json:4-8` — `heir_cost [0,1,3,6,10]` vs `0` same-realm karma + drying Codex.
- **Concrete Polish Action:** (1) Escrow Cave Abode during `STATUS_SUCCESSION` (heir inherits at `-1` grade or 1-season array attunement fee; `ruin()` only on Reborn/End). (2) Seed heir `MapKnowledge` with master's region/landmarks + 1–2 lineage ties & Great Project patronage lineage. (3) Add opt-in **Heir Birth / Formal Adoption** event calling `db.note_child(player.id, child_id)`. (4) Add Gen 2+ Legacy Karma floor (1–2 Karma for Major/Legendary quests, completed Great Projects, or NA/HT stage climbs) + 50% `heir_cost` rebate for trained disciples/children.
- **Effort:** `M`

#### [P1-7] Combat Sustain Telemetry (`CharacterWindow`), Live Slot-Hold / Auto-Pace Readability & Reference Dummy Spar
- **Sources:** `@playtester-battler` (P1-4), `@playtester-rpg` (P2-1, P2-3)
- **Player Impact:** Sustain is king, yet `CharacterWindow` hides Qi regen/burn/OOM timing and all L1–L5/evade/pierce caps; during 30–60s fights, stalled OOM/Guarded slots look identical to idle slots across 1.0s basic-attack lulls; and there is no 1-click sandbox spar to test tweaks.
- **Verified Evidence:** `native/fight_core/src/fight_engine.hpp:3475` `✔` (silent `pay()` skip), `character_window.gd:3814-3830` (only 9 combat metrics; 0 references to `l1_soft`/`layer_caps`/`pierce_cap`/`evade_cap`/`ward_bill`), `fighter_compiler.gd:51-68` (reference fighters already exist).
- **Concrete Polish Action:** (1) Add live **Slot-Hold Badges** (`Need Qi`, `Guard`, `Silenced`, `Soul Lock`), **Act-Transition Ribbons** (*Qi Exhausted / Ward Broken / Fatigue 60s*), and an **Auto-Pace (`2.5×` quiet / `1.0×` casts)** toggle (`S`). (2) Expand `CharacterWindow` Combat tab with **L1–L5 cap progress**, **Qi Regen vs Burn/s & Est. Time-to-OOM**, and per-art compiled tooltips (`M`). (3) Add a 1-click **"Test vs Realm Par Dummy"** (plus `20×` native `run_pairs_batch` win-% button) (`S`).
- **Effort:** `M` (modular `S` pieces)

#### [P1-8] Realized Net Arbitrage Ledger, 3 Strategic Map Lenses & Debunkable False Rumours
- **Sources:** `@playtester-gsg` (P1-1, P1-2, P1-4)
- **Player Impact:** `EconomyWindow` advertises `+35% Arbitrage` routes that actually lose money after `1.10/0.90` spreads + `5–20%` tariffs; non-player wars vanish from the map after 4 news seasons across 705 provinces; and 20% false discovery rumours trap players in an infinite `0%` lifespan sink.
- **Verified Evidence:**
  - `src/ui/windows/economy_window.gd:1339-1350` `✔` — Displays raw `max/min` price ratio ignoring `bm_raw=1.10`, `sr_raw=0.90`, tariffs, and slippage (`economy.json:241-256`).
  - `src/ui/map/map_view.gd:54-56` `✔` (only `TERRAIN`/`DEV`/`GOODS`) & `src/ui/greybox/map_screen.gd:2825` `✔` (`cur_abs - ev_abs > 4` drops active wars).
  - `src/gameplay/world/discovery.gd:60-74, 124-125, 181-198` `✔` — False clues return `0.0`, display fake `shown` %, and never exhaust or allow discard.
- **Concrete Polish Action:** (1) Replace gross spread with **Realized Net Arbitrage** (incl. tariffs, shortage/glut cover, pool cash, travel ETA & Jump button) (`S–M`). (2) Add **3 Map Lenses** reusing `set_province_colours`: **Diplomatic/War** (live `w_wars`), **Market/Auctions** (severed links + auction pins), and **Qi Density/Danger** (`M`). (3) Debunk false rumours after `>= 85%` cumulative searched coverage (3–4 failed seasons) + add **Verify** & **Discard Clue** actions (`XS–S`).
- **Effort:** `M` (modular `XS`–`M` pieces)

#### [P1-9] Curing Cultivator Narrative Starvation + Early-Game `HerbFit`/Quest/Alchemy Polish
- **Sources:** `@senior-designer` (P1-3, P1-4)
- **Player Impact:** 96.2% of 342 authored stories fire only on `on_arrive`/`on_talk`, starving cultivators in seclusion; `Advisor` stays silent on `0.05..0.44` `HerbFit` homes that triple breakthrough-herb wait times; and 147 `major`/`legendary` quests are invisible off boards with `offers_per_season: 1`.
- **Verified Evidence:**
  - `assets/data/events_stories.json` `✔` — `on_arrive: 239`, `on_talk: 90` (`329/342 = 96.2%`). `events_templates.json`: `197/224` pulses are realm-0 generic.
  - `src/gameplay/session/advisor.gd:3106` `✔` — Only checks `not home_fit.plantable`, unlike `autoplay.gd:1107-1222` (`fit < 0.45`).
  - `assets/data/quest_rules.json:102, 135` — `offers_per_season: 1`, `major`/`legendary` `board_allowed: false`, `quest_mission` `0` side income.
- **Concrete Polish Action:** (1) Fire 1 **Post-Seclusion Emergence** story/hook on exiting `>= 3y` retreats, re-tag ~25–30 existing stories with secondary triggers (`on_year_start`/`on_breakthrough`/`on_auction`), and weight realm-matched pulse templates `3×` (`S`). (2) Warn in `advisor.gd:3106` when `home_fit.fit < 0.45` (`XS`), add **Batch Brew ×N** for low-tier alchemy XP (`S`), raise `offers_per_season: 1 → 3`, and allow 1 regional `major` rumor lead on boards (`S`).
- **Effort:** `S`

#### [P1-10] Active Mid-Loop `Tâm Ma` (*Tĩnh Tâm* Action + Seclusion Intrusion) & Deeper Social Bonds / Sect Hall Missions
- **Sources:** `@playtester-xianxia` (P1-2, P1-3, P1-4)
- **Player Impact:** One `+15 tam_ma` backlash takes 15 years to decay (`0.25`/season) with no meditation verb; `mission()` is a flat cash button; and iconic bonds (`ket_nghia`, `su_do`, `dao_lu`, `feud`) have thin or zero mechanical payoffs.
- **Verified Evidence:** `character_attributes.json:59` (`tam_ma_natural_decay: 0.25`), `game_session.gd:1874-1934` (generic `mission()`), `tie_tick.gd:600-692` (`su_do` +5%, `dao_lu` +8%, `ket_nghia` 0 mechanics).
- **Concrete Polish Action:** (1) Add **Quiet Contemplation (*Tĩnh Tâm Điều Tức*)** seasonal action (`-6..-12 tam_ma`, `+dao_tam`) + `tam_ma >= 40` **Heart Demon seclusion intrusion** (`M`). (2) Replace flat `mission()` with a **3-task Sect Hall Assignment Board** keyed to rank/sect specialty (`M`). (3) Give each pinned bond 1 signature payoff (`su_do` Breakthrough Protector `-35%` backlash; `dao_lu` Shared Abode + `-5 tam_ma` harmony; `ket_nghia` no-markup barter & warning letters; `feud` active rival/elder vendetta ambushes & auction counter-bidding) (`M`).
- **Effort:** `M`

---

### P2 — Medium-Impact Polish & Depth

1. **[P2-1] Expand Formation Diagram Vocabulary & Topology-Aware `Diagrams.place()`** (`@playtester-battler` P1-3) — `crafting_diagrams.json` `✔` uses only 3 mod keys (`damage_pct: 90`, `art_speed_pct: 75`, `art_cost_pct: 45`), `28/50` have 0 `adj` links, and `diagrams.gd:264-488` ignores `adj_mod`/`feed` links during Auto-Fit. Upgrade `Diagrams.place()` to score `adj`/`feed` topology (`S`) and add 4–5 engine-native node keys (`stack_grant`, `status_dur_pct`, `crit_chance_pct`, `heal_pct`, `opening_haste_pct`) + audit narrow scope tags (`bulwark`/`spear`/`summon`) (`M`).
2. **[P2-2] Expand Prep Talisman Archetype Coverage & Belt Pill Threshold Tuning** (`@playtester-battler` P2-1) — `crafting_talismans.json` has only 5 Prep talismans (missing Water/Ice/Thunder/Wind/Soul offense & Drain/Reserved/Soul defense). Add 4–6 counter-building Prep Talismans + `25%/40%/55%` Combat Belt Pill trigger presets in `FightPrepOverlay` (`S–M`).
3. **[P2-3] Endgame Công Pháp Gaps (`Thể Tu` T3 = 0) & Mechanical Cluster Masteries** (`@playtester-rpg` P2-2) — `items_cong_phap.json` `✔` has **0 Thiên-tier Body manuals** (`T0:3, T1:5, T2:1, T3:0`) and 1 each for `am`/`loi`/`quang`/`hon_don`; `dao_do_masteries.json` has 0/95 mechanical effects. Author 3–4 T3 Body + variant manuals and upgrade 1–2 options per Cluster Mastery group with mechanical hooks (`M`).
4. **[P2-4] Sect Geopolitics Readability, Priority `SectWorks` & Continental Great Wonders Ledger** (`@playtester-gsg` P2-1, P2-2, P2-4) — Expose `dials`, `vassals`, `weariness`, `compact_breach`, and Top 5 `SectWorks.candidates()` inside `SectWindow` (`S`); add a continental **Great Wonders Ledger** (`S–M`).
5. **[P2-5] Travel Route Posture (`Fastest` vs `Safest Roads`)** (`@playtester-gsg` P2-3) — `travel_grid.gd:108-261` uses time-only A*. Add a second cached `_ground_safe` graph weighted by tile hazard so Travel Preview offers a real `Seasons vs Encounter Risk %` tradeoff (`S–M`).
6. **[P2-6] Cave Abode Polish: Sect Mountain Abodes, Best-Travel-Mode `open_abode`, Lootable `_npc_ruin` Shells & Minor-Stage Beats** (`@playtester-xianxia` P2-1, P2-2) — Fix `open_abode` hardcoded `"ground"` walk (`game_session.gd:2563-2602`), allow `noi_mon`/`truong_lao` **Sect Spirit-Peak Abodes**, populate `_npc_ruin` (`cave_abode.gd:844-941`) with surviving aged herbs + damaged array + heirloom relic, and add a crisp minor-stage consolidation beat (`M`).
7. **[P2-7] Companion Tactical Postures & Non-Combat Xianxia Utility / Core-Feeding** (`@playtester-battler` P2-2, `@playtester-xianxia` P2-3) — Add 2–3 combat postures (*Strike / Hook-Focus / Guard-Intercept*), 1 non-combat family utility (herb scouting / field guarding / early flight), and allow feeding surplus monster cores/herbs alongside Linh Thạch (`M`).
8. **[P2-8] Tribulation Pre-Flight Omen Checklist (*Thiên Kiếp Dự Cảm*) & Onboarding Hint Additions** (`@playtester-xianxia` P3-1, `@senior-designer` P2-2) — Surface wave count, Body/Qi/Soul wave domains, `no_heal` warning, and `dao_tam`/`tam_ma` readiness band before Kết Đan→Nguyên Anh & Nguyên Anh→Hóa Thần tribulations (`S`); add 3 contextual onboarding hints for `season_time_used`, `HerbFit`, and Quest Boards (`XS`).
9. **[P2-9] Hóa Thần Legacy Capstones & Lightweight *Khai Sơn Lập Phái* (Optional Custom Sect Founding)** (`@senior-designer` P2-1, `@playtester-xianxia` P0-2) — Track 2–3 visible Hóa Thần Legacy Goals in `Advisor` (`M`), and (after Rule 28 `tong_chu` ships) consider a minimalist *Khai Sơn Lập Phái* ritual reusing the existing sect table (`M`).

---

### P3 — Post-Launch / Nice-to-Have

1. **[P3-1] Practice Spar "Quick-Tweak & Re-Spar" Drawer** (`@playtester-battler` P3-1) — In-place loadout swapping inside Practice Fight screen (`M`).
2. **[P3-2] Macro Estate QoL Toggles** (`@senior-designer` P3-1) — Per-plot Auto-Replant (using owned seeds) and Auto-Feed/Formation upkeep reserve toggles for 500–2,000y lives (`S`).
3. **[P3-3] Diagram Inscribing / Node-Tuning Crafting Loop** (`@playtester-battler` P1-3.3) — Deferred 5–0 in D1/D6 (`L`); static mod expansion + `XS` partial-fill covers 80% of value first.
4. **[P3-4] Remaining ~625 Minor/Major `not_run` Way Effects & Enriching 319 Grade 1–2 Stat-Stick Named Items** (`@playtester-rpg` P0-2 tail, P3-1) — Deferred 5–0 in D6 after shipping `XS` badges + 19 `K` capstones (`L`).
5. **[P3-5] Wartime Blockade-Running / Mercenary Contracts for `tan_tu` & Patronage Recognition Events** (`@playtester-gsg` P3-1) — High-flavor sandbox extension once war-quest warscore & evergreen cycles land (`M`).

---

## 5. Rejected / Filtered Proposals (Standing Rulings & Scope Enforcement)

| Proposal Considered | Source / Raised In | Verdict & Why Filtered |
|---|---|---|
| **Mid-Fight Manual "Commander Seals" / Active Combat Buttons** | D1 (`@playtester-battler` Q1) | **REJECTED (5–0).** Violates Standing Ruling #1 (*Builds are the game*) and breaks C++ single-pass deterministic pre-sim, odds previews, `FightCore.run_pairs_batch`, and mirror-duel `MarketEval` parity. Solved instead via Foreseen Scouting + Programmable Art Guards. |
| **Broad Numeric `SideTree` W/pt Nerf / Rebalance Pass** | `@playtester-rpg` P0-1.3 / D2c | **FILTERED (5–0).** Violates Standing Ruling #3 (*slightly OP builds are fine; no unnecessary nerf/rebalance loops*). Gating activation to active slotted/equipped loadout (`P0-3`) restores real opportunity cost without triggering a balance churn loop. |
| **Basic-Attack Mechanical Rhythm / Qi-Recovery Rework** | D1b (`@playtester-battler` Q3) | **REJECTED (5–0).** Risks violating Standing Rulings #3 & #6 (30–60s sustain calibration & fatigue curve). Solved safely via live Slot-Hold badges, Act ribbons, and Auto-Pace `2.5×` playback. |
| **Raising `q_extras_ceiling_pp` Above 10pp to Boost Breakthrough Odds** | `@senior-designer` P1-1 analysis | **REJECTED (5–0).** Would drift macro breakthrough targets (`0.70/0.70/0.30/0.20`, Ruling #3). Replaced with **overflow `> 10pp` → backlash mitigation**, preserving exact success rates. |
| **Full Effort-M Workshop Focus-Queuing Behind `End Turn`** | `@senior-designer` Tension A / D3a | **REJECTED (5–0).** Adds click friction during multi-item crafting/forging prep. Effort-S `⏳ N Seasons` badges + shared pre-flight guard + 0-season `quest_deliver` solves 95% of surprise skips cleanly. |
| **Dedicated Raw-Goods Merchant Caravan-Hauling Career** | `@playtester-gsg` Q3 / D4b | **REJECTED (5–0).** Drifts away from Ruling #1 (*Builds are the game*) and *Phàm Nhân* fantasy into commodity trucking. Fix `EconomyWindow` to show **Realized Net Arbitrage** (`P1-8`), keeping price spreads serving crafters and opportunistic storage-bag trade. |
| **Deep 4X Sect Governance (Tax Sliders, Army Stacks, Province Micro)** | D4a (`@playtester-gsg` / `@playtester-xianxia`) | **REJECTED (5–0).** Scope trap conflicting with personal cultivation focus. Capped at Rule 28 `tong_chu` trial + 3 high-level Elder/Head strategic levers (`P0-8`). |
| **Buffing `tan_tu` Starting Stats / Guaranteeing Breakthrough Pills in Shops** | `@playtester-xianxia` Q1 | **REJECTED (5–0).** Directly violates Standing Rulings #3 & #4 (*weak `tan_tu` start is sacred*; scarcity targets are deliberate). Early friction is solved purely through `HerbFit` warnings, batch brewing, and quest discovery (`P1-9`). |
