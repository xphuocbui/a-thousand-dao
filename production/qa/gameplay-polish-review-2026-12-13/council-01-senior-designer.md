# Gameplay Polish Review — Senior Game Designer Report

**Reviewer:** `@senior-designer` (Gameplay Polish Review Council)  
**Date:** 2026-12-13  
**Scope:** Core seasonal turn loop, action economy, early/mid/late-game pacing, player agency & decision density, risk/reward tension, goal clarity & onboarding, click fatigue vs. meaningful choices, difficulty/comeback curves, and multi-life succession replayability on live `HEAD`.  
**Standing Rulings Honored:** Builds are the game (PoE-style modifier stacking + enablers); limitless scaling via cost/tier/close (no arbitrary caps); macro targets held (`0.70/0.70/0.30/0.20` player edge; `~27 NA / ~3 HT` in 5,000-cultivator world); weak `tán_tu` start is intentional; no spatial/multi-fighter/weather combat; sustain-first 30–60s combat; fixed continent, seasonal turns, no LLM.

---

## 1. What Already Works Well (Preserve These Strengths)

1. **Anti-Trap Guidance & Preview Infrastructure:** `Advisor` (`src/gameplay/session/advisor.gd:177-532`), `AlertRow` (`src/ui/hud/alert_row.gd`), `Advisor.focus_preview` (`src/gameplay/session/advisor_focus.gd:195-536`), `Check focus` escalation (`src/ui/greybox/map_screen.gd:11954-12066`), and `OnboardingHintBanner` (`src/ui/hud/onboarding_hint_banner.gd:1-424`, 8 contextual hints in `advisor_focus.gd:13-80`) form an unusually strong decision-support backbone. `Plant Plan`, `pill_preview`, `dao_node_preview`, and `breakthrough_preview` already exist and give players real foresight when surfaced cleanly.
2. **Stepped Multi-Season Seclusion & Quiet-Season Cadence:** `session_multi_runner.gd` (`closed_door`, `retreat_until_ripe`, `seal_phu_bao`) paired with the UI auto-stepper (`map_screen.gd:12507-12907` — realm-scaled durations `[1, 3, 5, 10, +25, +50]`, "Until Bottleneck" toggle, Space pause, Esc latch stop, and `_compile_seclusion_digest`) plus `TurnController` quiet-season fast cadence (`src/ui/turn/turn_controller.gd:96-141`) solves the classic xianxia "hundreds of empty turns" problem at the engine level.
3. **Asymmetric 1..5 Spiritual Root Curve & Non-Trivial Breakthrough Gates:** Five-root (`5: 0.30` in LK -> `6.00` in NA / `9.00` in HT in `assets/data/character_attributes.json:46-52`) creates genuine build-identity arcs across realms, and realm-specific gates (`density_min: 1.4` for Kết Đan, `tam_ma_max: 20` for Nguyên Anh, `insight` for Hóa Thần in `assets/data/cultivation_realms.json:102-184`) turn breakthroughs into multi-system prep puzzles rather than raw XP bars.
4. **Massive Authored World & Content Library:** Live data already carries 224 pulse templates (`assets/data/events_templates.json`), 915 hook templates across 16 hooks (`assets/data/events_hooks.json`), 342 multi-stage stories (1,112 story events in `assets/data/events_stories.json`), 225 template quests across 4 tiers (`errand` 24, `ordinary` 54, `major` 109, `legendary` 38 in `assets/data/quest_templates.json`), 50 badge-only achievements (`assets/data/meta_achievements.json`), and 10 Codex books (`assets/data/meta_codex.json`). The highest-ROI polish is **friction removal, legibility, and surfacing what already exists**, not adding new systems.

---

## 2. Ranked Gameplay Polish Findings

### P0-1. Split & Inconsistent Season Action Economy: 21 Modal Actions Bypass `TurnController`, Causing Surprise Season Skips & Wasted Partial-Season Budget
- **Player Experience Impact:** The onboarding banner (`advisor_focus.gd:26`) teaches a clean Civ-style loop: *"Pick a Season Focus in the bottom-right, do free actions around it, then press End Turn."* In practice, clicking **Brew / Forge / Refine / Build Formation / Build Work / Claim or Raise Abode / Attune Natal / Breakthrough / Companion Training / Deliver Quest / Run Quest Mission / Search** inside a modal window **immediately advances the clock by 1–4 full seasons**. Players who spent `season_time_used` (e.g. `teach` 0.25 + `spar` 0.10 via `assets/data/npc_interactions.json`) lose that time silently; players who hadn't yet harvested ripe herbs or placed bids on an open auction watch auctions auto-resolve (`game_session.gd:1408`) and seasons pass without passing through `TurnController.gate()` or `check_focus` confirmation.
- **Verified Evidence:**
  - `src/gameplay/session/game_session.gd`: **21 distinct methods** call `_pass_season("")` directly outside `TurnController`, including `craft` (`L3149`), `_finish_forge` (`L3311`), `_finish_refining_upgrade` (`L3364`), `formation_build` (`L3811`), `build_work` (`L4923`), `raise_abode` (`L5028`), `claim_abode` (`L5094`), `attune_natal` (`L6110`), `_comp_ok_season` (`L6826`), `breakthrough` (`L2781`), `quest_deliver` (`L8436`), `quest_mission` (`L8458`), `quest_start_stage` (`L8533`), `search` (`L8591`), etc.
  - `src/ui/greybox/map_screen.gd:5793-5814` (`_on_window_action`): dispatches modal actions straight into `GameSession`, bypassing `TurnController.gate()` (`src/ui/turn/turn_controller.gd:471-486`) and `check_focus` (`map_screen.gd:11954-12066`).
  - `src/gameplay/session/game_session.gd:8426-8439` (`quest_deliver`): consumes **1 entire season** merely to hand over an already-owned item or spirit stones.
- **Root Cause:** Workshop/abode/quest actions were wired as immediate session verbs before the Civ-style `TurnController` Season Focus model was finalized, leaving two incompatible turn models living side by side.
- **Concrete Polish Proposal:**
  1. **Unify cost signaling & pre-flight guard (S):** Every modal button that invokes `_pass_season` gets a standardized `⏳ 1 Season` (or `N Seasons`) pill badge and routes through a shared pre-advance check that warns if: (a) `season_time_used > 0` (partial season will be discarded), (b) an auction is open this season, or (c) ripe herbs / blocking alerts await.
  2. **Convert trivial hand-ins to fractional/free actions (XS):** Change `quest_deliver` (handing over an already-owned item/stones at the quest location) from a full `_pass_season("")` to either free or a `0.10–0.25` `season_time_used` interaction (matching NPC `give`/`talk`/`barter`).
  3. **Optional next step (M — see Debate Tension #1):** Allow queuing workshop/breakthrough actions as the **Season Focus** itself (or make "Craft + Cultivate remainder" respect fractional time) so `End Turn` is the single reliable clock-advance button.
- **Effort:** **S** (guard + badges + `quest_deliver` fix) / **M** (full Season Focus unification).

---

### P0-2. `ClosedDoor` Focus Preview Misleads on Eligibility, Hides Multi-Year Upkeep Costs, & Lacks Economic/Opportunity Safety Stops
- **Player Experience Impact:** Closed-Door seclusion is the backbone of mid/late-game pacing (players skip 5–50 years at a click). Right now, the Focus Comparison card:
  1. Shows `ClosedDoor` as **enabled** when the player is in the wilderness/secret realm or has `<50%` season focus remaining, only for it to fail upon hitting End Turn.
  2. Shows **0 Linh Thạch cost** on the card even when a 10–50 year retreat will silently drain thousands of spirit stones across residence rent, Cave Abode upkeep, Map Works, Great Projects, Formations, and companion feed — causing unpaid works to fade, abode grade to degrade, or beasts to starve mid-retreat without stopping!
  3. Never pauses seclusion for high-value non-lethal events: abode/work fade warnings, active quest deadlines approaching, watched/consigned auctions opening, ripe herbs (during standard `ClosedDoor`), or known secret realms opening.
- **Verified Evidence:**
  - `src/gameplay/session/advisor_focus.gd:343-367` (`focus_preview_impl` `"ClosedDoor"`): does NOT check `s.is_safe_seclusion_location()` or `fshare >= 0.50`, whereas `src/gameplay/session/session_multi_runner.gd:587-599` hard-blocks `begin_closed_door` on both conditions.
  - `src/gameplay/session/advisor_focus.gd:237,343-367`: leaves `cost["linh_thach"] = 0`, causing `src/ui/greybox/map_screen.gd:12684-12691` (`if lt_cost > 0:`) to **never render any upkeep cost chip** on the Closed-Door card, even though `game_session.gd:1312-1388` bills `_bill_residence`, `CaveAbode.season`, `MapWorks.upkeep`, `GreatProjects`, `beasts.player_season`, and `_yearly` formation upkeep every season/year.
  - `src/gameplay/session/session_multi_runner.gd:466-510` (`_evaluate_multi_boundary_stops`): checks only `blocking_event`, `fight`, `breakthrough`, `bottleneck`, `lifespan_warning`, `health_below_half`, and `companion_alert` (and `retreat_until_ripe` at `L1332-1334` skips `p.get("closed_door_stops")` entirely). Zero checks for `abode_upkeep_unpaid`, `abode_work_fading`, `quest_*` deadline, `auction_open`, or `secret_realm_open`.
- **Root Cause:** `focus_preview_impl("ClosedDoor")` only projected `Tu vi` and `lifespan_years`, omitting location/time eligibility and recurring world upkeep; boundary-stop predicates were written around survival rather than economic/opportunity commitments.
- **Concrete Polish Proposal:**
  1. Mirror `is_safe_seclusion_location()` and `fshare >= 0.50` in `advisor_focus.gd:343-367` so `ClosedDoor` disables with a clear reason (`"Return home / sect / abode"` or `"Requires >= 50% season remaining"`).
  2. Compute `projected_upkeep_lt = recurring_season_upkeep * seasons + yearly_upkeep * years` inside `focus_preview_impl("ClosedDoor")` and populate `cost["linh_thach"]` (and flag cinnabar warning if `projected_upkeep_lt > player.linh_thach`).
  3. Add opt-in (default-ON) boundary stop checkboxes in the Seclusion settings: **Upkeep shortfall / work fading**, **Active quest <= 2 seasons left**, **Consigned/watched auction open**, and **Herb ripe** (and unify `retreat_until_ripe` to respect the same stop prefs).
- **Effort:** **S**.

---

### P1-1. Breakthrough `q_extras_ceiling_pp = 10` Silently Zeroes Out Đạo Đồ Nodes, Relics, & Great Projects — And `dao_node_preview` Fails to Warn
- **Player Experience Impact:** A player invests rare Đạo Đồ nodes (`breakthrough_chance`), builds a Tĩnh Thất Great Project, crafts high-grade breakthrough pills, and raises Ngộ Tính / Đạo Tâm — doing everything the game rewards for buildcraft — only to discover none of those bonuses actually moved their breakthrough chance because the 10pp ceiling was already saturated by base stats + pill quality! Even worse, the advisor's own Đạo Đồ preview tells them the node works when its true marginal value is **0pp**.
- **Verified Evidence:**
  - `assets/data/cultivation_realms.json:189-192` & `src/gameplay/cultivation/cultivation_rules.gd:265-290`: `q_extras` sums `pill_quality * 1.5pp` + `ngo_tinh * 0.05pp` + `dao_tam * 0.025pp` + Đạo Đồ `breakthrough_chance` + item/event bonuses + Great Project `Tĩnh Thất`, then hard-clamps the entire sum at `q_extras_ceiling_pp = 10`.
  - Concrete math: At `pill_quality = 3` (`4.5pp`) + `ngo_tinh = 60` (`3.0pp`) + `dao_tam = 60` (`1.5pp`), baseline is **9.0pp** of 10.0pp. At `ngo_tinh = 80, dao_tam = 70, pill_q = 3`, baseline is **10.25pp** — **already over the 10pp cap before a single Đạo Đồ node, artifact affix, event boon, or Tĩnh Thất is counted!**
  - `src/gameplay/session/advisor.gd:1385-1391` (`dao_node_preview`): warns about the cap using ONLY `sh.tree_breakthrough() + sh.other_breakthrough() > bt_ceiling` — omitting `pill_quality`, `ngo_tinh`, `dao_tam`, and `Tĩnh Thất`, so it silently under-reports saturation.
- **Root Cause:** Base character stats + pill grade share the same 10pp bucket as buildcraft/world investments, and the UI preview uses an incomplete formula.
- **Concrete Polish Proposal (Preserving Macro Targets `0.70/0.70/0.30/0.20`):**
  1. **Immediate (XS):** Fix `advisor.gd:1385-1391` (`dao_node_preview`) and `breakthrough_preview` to show the **full `q_extras` breakdown** (`Stats + Pill + Build/World = X / 10pp`) and clearly mark any saturated/wasted pp.
  2. **Buildcraft-respecting overflow (S):** Rather than raising overall breakthrough success rates (which would drift macro targets), **convert overflow `q_extras` above `10pp` into backlash protection** (e.g., each overflow 1pp reduces failure `tu_vi_loss_pct` by 2% and `failure_tam_ma_gain` by 1, up to halving failure penalty). That way macro breakthrough probability stays mathematically identical, while investing in Tĩnh Thất, Đạo Đồ breakthrough nodes, and Grade-5 pills **always feels rewarding** by making failed attempts dramatically safer to recover from!
- **Effort:** **XS** (preview fix) + **S** (overflow -> backlash mitigation).

---

### P1-2. Multi-Life Continue Mode Destroys Your Cave Abode on Death & Suffers a Deflationary Karma Spiral for High-Realm Heirs
- **Player Experience Impact:** Multi-life Continue mode is a signature xianxia fantasy (*passing your Cave Abode, lineage, and hard-won secrets to your disciple or child*). Instead, the live implementation punishes players who pick high-realm heirs:
  1. On death — **before** you even pick an heir on the Succession Screen — your Cave Abode is immediately ruined and your own-ground Great Projects marked unpaid. Your heir inherits your purse and items, but loses the family abode immediately and must travel back and pay half-price + 1 season to reclaim a ruined shell.
  2. Your heir forgets every discovered landmark, map region, and past relationship (`past_ties` is cleared, `MapKnowledge` is reset to fresh start).
  3. The Karma economy collapses by Generation 2–3: taking a Kết Đan heir costs `3` karma, Nguyên Anh costs `6`, Hóa Thần costs `10`, yet `karmic_rules.gd:44` awards **0 realm karma** unless the heir surpasses `start_realm`, AND discovery karma (`known_per_karma: 6`) dries up once Gen 1 fills out common Codex entries. A Nguyên Anh heir (cost 6) who lives 800 years and fails Hóa Thần returns `0–1` karma — making high-realm heirs an economic trap compared to free Luyện Khí rebirth.
- **Verified Evidence:**
  - `src/gameplay/session/session_succession.gd:85-88`: calls `CaveAbode.ruin(home_d)` (`src/gameplay/world/cave_abode.gd:493-499`) and `GreatProjects.on_player_death` (`src/gameplay/world/great_projects_sim.gd:1511-1513`) unconditionally at death, before `STATUS_SUCCESSION` offers `succeed_heir`.
  - `src/gameplay/session/session_succession.gd:570-572`: `succeed_heir` sets `s.past_ties = []` and resets `s.knowledge = MapKnowledge.start(...)`.
  - `assets/data/meta_codex.json:4-8` & `src/gameplay/meta/karmic_rules.gd:29-58`: `realm_karma: [0, 1, 2, 4, 6]` vs `heir_cost: [0, 1, 3, 6, 10]`; `known_per_karma: 6` counts only profile-new entries (`k_new_this_life`); Rule 6 (`karmic_rules.gd:44`) zeroes realm karma when `peak_realm <= start_realm`.
- **Root Cause:** Death-cleanup logic assumed One-Life / Reborn world reset rather than holding the abode in estate escrow for Continue-mode heirs; Karma scoring assumed fresh-Codex Gen 1 discovery volume.
- **Concrete Polish Proposal:**
  1. **Escrow the Cave Abode in Continue Mode (S):** Hold the Cave Abode intact (like `_last_death_estate_held` does for items/purse/beasts) while `status == STATUS_SUCCESSION`. If the player picks an heir (`succeed_heir`), transfer abode ownership directly (with a small inheritance upkeep/attunement fee or `-1` grade decay instead of total ruin); only call `CaveAbode.ruin()` if the player chooses Reborn or ends the run.
  2. **Inherit Lineage Knowledge & Ties (S):** In `succeed_heir`, seed `s.knowledge` with a lineage map subset (explored named landmarks + master's home region) and carry 1–2 master-era ties (sect elders, rivals, sworn brothers who recognize *"You are Master X's disciple!"*).
  3. **Fix Gen 2+ Karma Floor & Legacy Achievements (S):** Award **1–2 Karma** for enduring legacy milestones per life (e.g., completing a Major/Legendary quest, finishing a Great Project, forging a Grade 4+ natal/artifact, advancing at least 1 full stage within Nguyên Anh/Hóa Thần even without breaking realm), and cap `heir_cost` or rebate 50% of `heir_cost` when the heir is your own trained disciple/child (rewarding active mentorship!).
- **Effort:** **M** (combined; each sub-item is **S**).

---

### P1-3. Event & Story Pacing Starves Optimal Cultivators: 96% of 342 Authored Stories Fire Only on `on_arrive` / `on_talk`
- **Player Experience Impact:** The studio authored **342 multi-stage stories (1,112 events)** — a treasure trove of xianxia drama — yet a player who plays the optimal cultivation/alchemy loop (`ClosedDoor` / `RetreatUntilRipe`, easily 60–80% of lifespan in KD/NA/HT) sees almost none of them. Conversely, a player who wanders city-to-city talking to NPCs gets flooded with stacked narrative triggers every turn.
- **Verified Evidence:**
  - `assets/data/events_stories.json` (342 stories): **239/342 (69.9%)** trigger exclusively on `on_arrive`, **90/342 (26.3%)** exclusively on `on_talk`, and only **12/342 (3.5%)** across all other lifecycle hooks (`on_realm_enter: 2`, `on_breakthrough: 1`, `on_tribulation_end: 2`, `on_rank_change: 2`, `on_known_death: 2`, `on_season_start: 2`, `on_year_start: 1`).
  - `src/gameplay/events/event_engine.gd:103-104` & `src/gameplay/session/game_session.gd:1453-1459`: `ClosedDoor` and `RetreatUntilRipe` suppress both pulse events and `on_season_start` hooks.
  - `assets/data/events_templates.json` (224 pulse templates): `requires_realm_min` distribution is `{0: 197, 1: 3, 2: 8, 3: 8, 4: 8}` — 88% of pulse events are realm-0 generic, diluting high-realm flavor in KD/NA/HT.
- **Root Cause:** Story triggers were concentrated into travel/talk hooks during content authoring, while seclusion intentionally suppresses turn interrupts.
- **Concrete Polish Proposal:**
  1. **Post-Seclusion "Emergence / World Catch-Up" Hook (S):** When exiting a multi-year `ClosedDoor` (>= 3 years), roll 1 high-relevance story/hook from a curated "visitor at your gate / rumor reaching your abode / old acquaintance returns" bucket (filtered to current realm), so emerging from seclusion feels dramatic and connects you back to the living world rather than feeling sterile.
  2. **Re-tag ~25–30 existing stories (S):** Add secondary trigger eligibility (`on_year_start` at home/sect, `on_breakthrough`, `on_auction_visit`, `on_craft_success`) to suitable existing stories without writing new prose, plus weight higher-realm pulse templates (`requires_realm_min >= player_realm - 1`) 3× higher in `event_engine.gd` so Nguyên Anh / Hóa Thần players stop rolling generic Luyện Khí roadside pulses.
- **Effort:** **S**.

---

### P1-4. Early-Game Alchemy & Home-Location Trap (`HerbFit`) + Flat `Mission` Grind (`tán_tu` Friction Without Buffing Stats)
- **Player Experience Impact:** Keeping `tán_tu` weak at start is intentional and great for rags-to-riches fantasy. The real friction is **opaque mechanical traps and click-tedium** in the first 30–60 seasons:
  1. **Invisible `HerbFit` Trap:** Growing `hoang_tinh_sam` (40y × 2) for `truc_co_dan` depends heavily on your home node's `HerbFit`. `tools/balance/autoplay.gd:1107-1222` explicitly checks `fit < 0.45` and immediately relocates home — because planting on a `0.15–0.40` fit node triples your wait time and wastes decades of Luyện Khí lifespan! Yet `Advisor` (`advisor.gd:3106`) ONLY warns when `not bool(home_fit.plantable)` (0.0), remaining completely silent on `0.05..0.44` terrible-fit homes!
  2. **Junk-Pill Đan Đạo Grinding:** Reaching `alchemy min_level: 2` for `truc_co_dan` forces repetitive plant/harvest/brew cycles on throwaway `ngung_khi_thao` pills (`autoplay.gd:1272-1290, 1405-1417`) — pure mechanical clicking with zero decision density.
  3. **Flat `Mission` Focus vs. Under-Surfaced Template Quests:** The core `Mission` focus (`assets/data/session_actions.json:14-26`) gives a flat `8–10` Linh Thạch with a `10%` injury roll (`-20%` vitality) and zero choices. Meanwhile, the rich 225-quest template system (`assets/data/quest_templates.json`) is throttled by `offers_per_season: 1` (`assets/data/quest_rules.json:102`), locks all 147 `major`/`legendary` quests off the quest board (`board_allowed: false` in `quest_rules.json`), disables recipe rewards (`recipe_rewards_enabled: false`, `quest_rules.json:135`), and charges 1–4 full seasons at `0` side-income for `quest_mission` (`game_session.gd:8444-8462`). Consequently, `autoplay.gd` has **0** calls to quests, bartering, or NPC dialogue across an entire lifetime!
- **Verified Evidence:**
  - `src/gameplay/session/advisor.gd:3106`: only flags `!plantable`, ignoring low `HerbFit` (`< 0.45`) that `tools/balance/autoplay.gd:1107-1222` treats as mandatory relocation.
  - `assets/data/session_actions.json:14-26`: `mission` = `8–10` LT + `0.10` injury chance.
  - `assets/data/quest_rules.json:102,135`: `offers_per_season: 1`, `recipe_rewards_enabled: false`, `major`/`legendary` have `board_allowed: false`.
  - `src/gameplay/session/game_session.gd:8444-8462`: `quest_mission` runs `_pass_season("")` × 1–4 with `mission_income = 0`.
- **Root Cause:** `HerbFit` relocation threshold wasn't mirrored into `Advisor`; early alchemy XP and template quest economies weren't tuned to compete with the raw `Cultivate + Mission` loop.
- **Concrete Polish Proposal:**
  1. **Advisor `HerbFit` Relocation Warning (XS):** In `advisor.gd:3106`, warn whenever `home_fit.fit < 0.45` for the player's next breakthrough herb, and name the nearest known `>= 0.70` node in the Plant Plan tooltip.
  2. **Batch Brewing / Study-to-Skill Option (S):** Add a `"Batch Brew ×N"` (1 season for up to 3–5 simple pills of the same low-tier recipe, scaled by skill) OR let players earn alchemy XP by studying recipes / buying an apothecary lecture at markets, eliminating repetitive 1-pill clicks while keeping `tán_tu` spirit-stone pressure intact.
  3. **Make Template Quests Competitive & Discoverable (S):** Raise `offers_per_season` from `1` -> `3`; allow 1 realm-appropriate `major` rumor/lead to appear on regional boards (pointing to the NPC giver instead of requiring blind `Ask for work` spam); let `quest_mission` grant a small partial cultivation/skill tick or travel-along-the-way credit so taking quests isn't pure opportunity-cost punishment.
- **Effort:** **XS** (Advisor HerbFit) + **S** (Quest tuning & batch brew).

---

### P2-1. Late-Game (Hóa Thần Lv 101–110) Decision Vacuum & RNG-Gated Ascension
- **Player Experience Impact:** Reaching Hóa Thần is the pinnacle triumph of the game — yet climbing Lv 101 -> 110 requires `1,850,000` Tu vi (`base_rate = 400`, zero mid-realm bottlenecks, no next breakthrough pill) with only 16/342 stories and 33/915 hooks gated at `realm_min == 4`. Worse, once you hit Lv 110 (`hoa_than_pinnacle_110`) and choose to linger in the mortal realm to finish a Great Project or train an heir, **you cannot choose when to ascend!** You must exit seclusion and wait for `ev_hook_pinnacle_ascend_revisit` — a `cooldown_seasons: 12`, `weight: 60` random hook competing inside a 25%-per-season `on_season_start` roll!
- **Verified Evidence:**
  - `assets/data/cultivation_realms.json` (`hoa_than`): `levels: [101, 110]`, `climb_total: 1850000`, `bottleneck_bar: null`, `base_rate: 400`, `lifespan: 2000`.
  - `assets/data/events_hooks.json`: `ev_hook_pinnacle_hoa_than_110` (`once_per_life: true`, `on_season_start`) and `ev_hook_pinnacle_ascend_revisit` (`cooldown_seasons: 12`, `weight: 60`, requires `world` flag `ov_pinnacle_hoa_than_110`). No direct `GameSession` player-initiated ascend action exists.
  - `tools/balance/autoplay.gd:254`: stops simulation the moment `realm_index >= 4`, leaving the entire Hóa Thần -> Lv 110 -> Ascension arc untested by automated pacing telemetry.
- **Root Cause:** Ascension was implemented purely as an `on_season_start` hook event rather than a permanent player-triggered milestone action once unlocked.
- **Concrete Polish Proposal:**
  1. **Direct "Shatter the Void / Phi Thăng" Action (XS):** Once `ov_pinnacle_hoa_than_110` is set (or player reaches Lv 110), expose a permanent **Ascend to Upper Realm** button in the Character / Cultivation panel (and as a pinned goal in `Advisor`) so players who choose to stay can ascend on their own schedule.
  2. **Hóa Thần Capstone Goals (M):** Give Hóa Thần players 2–3 clear, visible "Legacy Capstone" goals tracked in the Advisor (`Complete a Great Project`, `Elevate a Disciple to Kết Đan+`, `Leave a Dao Stele / Found a Lineage`, `Reach Lv 110 & Ascend`) so the final 500+ years have active player-directed meaning instead of pure 50-year Closed-Door skips.
- **Effort:** **XS** (Ascend button) / **M** (Legacy Capstones).

---

### P2-2. Concrete Guidance & Turn-Loop Polish: Missing `way_glimpse` Label in `TurnController`, `AlertRow` Icon Flood, & Onboarding Gaps
- **Player Experience Impact:** Three crisp, high-visibility UX rough edges dilute the otherwise strong guidance layer:
  1. **Misleading End-Turn Button on `way_glimpse`:** When a Dao Way Glimpse awaits, `TurnController.button_label()` still displays `"End turn: Cultivate"` (even though pressing it is blocked), because `BLOCKER_LABELS` and `FALLBACK_REASONS` forgot `"way_glimpse"`.
  2. **`AlertRow` Overflow Flood:** `AlertRow` caps visible icons at 8 (4 in compact mode), yet `Advisor.alerts()` emits **one separate alert per craftable recipe** (`craft_*`) and **one per unequipped item** (`equip_*`). A mid-game player with 5 recipes and 4 spare items fills all 8 slots with craft/equip noise, burying critical alerts (`dao_glimpse_unused`, `quest_*` deadline, `auction_soon`, `abode_upkeep_unpaid`) inside the `+N` overflow chip!
  3. **Onboarding Blind Spots:** The 8 `OnboardingHintBanner` hints (`advisor_focus.gd:13-80`) never explain three load-bearing rules: (a) NPC timed interactions (`teach`/`spar`/`barter`) consume `season_time_used` and scale down your Season Focus yield, (b) `HerbFit` determines whether your home can actually grow breakthrough herbs efficiently, and (c) how Quest Boards & Asking NPCs for work unlock quests.
- **Verified Evidence:**
  - `src/ui/turn/turn_controller.gd:313-322` (`BLOCKER_LABELS`) & `L395-404` (`FALLBACK_REASONS`): handle `life_over`, `perk_pick`, `event`, `mercy` — **`way_glimpse` is absent**.
  - `src/ui/hud/alert_row.gd:122-124` (max 8 / compact 4) vs `src/gameplay/session/advisor.gd:3323-3354` (`craft_*` loop emits per-recipe alert) & `L3357-3400` (`equip_*` loop emits per-item alert).
  - `src/gameplay/session/advisor_focus.gd:13-80`: 8 hints cover first focus, cultivation, exploration, auction, breakthrough, abode, companion, and realm entry; none cover `season_time_used`, `HerbFit`, or Quests.
- **Concrete Polish Proposal:**
  1. Add `"way_glimpse"` to `BLOCKER_LABELS` & `FALLBACK_REASONS` in `turn_controller.gd` (`XS`).
  2. **Collapse per-item `craft_*` and `equip_*` alerts into single grouped alerts** (`craft_ready` with count badge `"3 recipes ready"`, `equip_upgrade` with count badge `"2 upgrades"`) so urgent alerts (`breakthrough`, `way_glimpse`, `upkeep`, `quest_deadline`, `auction_open`) always stay visible in the 8 slots (`XS`).
  3. Add 3 concise contextual hints to `OnboardingHintBanner` (triggering only once when first relevant: first `season_time_used > 0`, first `HerbFit < 0.45`, first market/sect visit with quest board) (`XS`).
- **Effort:** **XS** (all three together are tiny, zero-risk wins).

---

### P2-3. Focus Comparison Discards Concrete Preview Numbers for `Cultivate`, `Explore`, & `Mission`
- **Player Experience Impact:** When opening the Focus Comparison sheet to decide between Cultivating, Exploring, or running a Mission this season, the player sees **generic placeholder chips** (`"100% Tu vi yield"`, `"Discovery & herbs"`, `"Stones & contribution"`) instead of concrete projected numbers (`"+48.2 Tu vi"`, `"+12 Linh Thạch · +4 Contrib"`, `"10% injury risk"`). Ironically, `Advisor.focus_preview` **already computes all of those exact numbers** on the very line before the UI throws them away!
- **Verified Evidence:**
  - `src/ui/greybox/map_screen.gd:4659-4696`: calls `GameQuery.focus_previews(session, ...)` into `fp_map`, then extracts ONLY `risk_band` (`L4673`) for `Cultivate`, `Explore`, and `Mission`, discarding `expected_gain`, `seasons`, `cost`, and `risk_detail` that `src/gameplay/session/advisor_focus.gd:239-310` already computed.
  - `src/ui/windows/focus_comparison.gd:1422-1454` (`_option_deltas`): because no `preview` / `deltas` were passed, falls back to static generic text strings.
- **Root Cause:** Only `ClosedDoor` and `Travel` were wired to pass structured `deltas`/`preview` dicts into `FocusComparison`; the three core single-season focuses were left on the older stub dictionary shape.
- **Concrete Polish Proposal:** Pass `fp_map["Cultivate"]`, `fp_map["Explore"]`, and `fp_map["Mission"]` into their option dicts in `map_screen.gd:4674-4696` and render 2–3 crisp numeric chips (`+X Tu vi (N seasons to next stage)`, `+X LT / +Y Contrib`, `Risk: Z%`) via `_option_deltas`. Directly improves turn-by-turn decision clarity at near-zero cost.
- **Effort:** **XS**.

---

### P3-1. Companion & Estate Maintenance Micro-Friction During Long Lives
- **Player Experience Impact:** Across a 500–2,000 year KD/NA/HT life, players juggle abode works, formations, herb plots, and spirit beasts (`game_session.gd:1312-1388`), with `companion` actions (`_comp_ok_season`) each eating a full season and herb plots requiring manual re-planting after each harvest cycle (whereas `retreat_until_ripe` only tracks one recipe target at a time).
- **Verified Evidence:** `src/gameplay/session/game_session.gd:6826` (`_comp_ok_season` calls `_pass_season("")`), `src/gameplay/session/session_multi_runner.gd:1310-1360` (`retreat_until_ripe` stops at harvest, requiring manual harvest -> replant -> restart retreat loop).
- **Root Cause:** Late-game macro conveniences (auto-replant same herb seed if owned, companion routine training during seclusion) don't exist yet.
- **Concrete Polish Proposal:** Add an optional **"Auto-replant on harvest"** toggle per Cave Abode herb plot (consumes owned seeds; pauses only when out of seeds or storage full) and allow a **"Auto-feed & maintain formations"** upkeep reserve toggle so 100-year Nguyên Anh seclusion feels like a grandmaster managing an estate rather than repeating 4 clicks every harvest.
- **Effort:** **S**.

---

## 3. Open Design Tensions for Council Debate (Wave 2)

1. **Tension A — Single-Clock Focus Model vs. Immediate Workshop/Quest Verbs (P0-1):**
   Should `craft` / `forge` / `build_work` / `breakthrough` / `quest_mission` stay immediate modal actions (just with clear `⏳ 1 Season` badges + pre-flight warnings for open auctions / wasted `season_time_used`), **OR** should they become selectable **Season Focuses** executed on `End Turn` so the clock NEVER advances unexpectedly from inside a popup? *(Tradeoff: Civ-style consistency & zero accidental skips vs. extra click when crafting 3 pills in a row.)*

2. **Tension B — Closed-Door Seclusion Purity vs. Living-World Narrative Pull (P0-2 & P1-3):**
   Seclusion is supposed to feel like shutting out the mortal world for decades — yet right now it causes players to miss ~96% of the 342 authored stories, auctions, and secret realms. Should seclusion stay uninterrupted and fire a **"World Catch-Up / Emergence" beat** when you exit, **OR** should players have configurable "Interrupt me for: Auctions / Secret Realms / Story Visitors / Upkeep Warnings" checkboxes that can wake you mid-retreat? *(Overlap with `@playtester-xianxia` & `@playtester-gsg`!)*

3. **Tension C — Continue-Mode Legacy Snowball vs. Roguelite Reset & Karma Economy (P1-2):**
   If Continue-mode heirs inherit the Cave Abode intact + partial map knowledge + cheaper heir Karma cost, does Generation 2+ become an overly easy snowball that erases the iconic early-game struggle, **OR** is generational compounding (building an abode, lineage, and realm climb across 3 lives to finally reach Hóa Thần) the entire point of Continue Mode (while One-Life / Reborn preserves the fresh-start roguelite challenge)? *(Overlap with `@playtester-rpg` & `@playtester-gsg`!)*
