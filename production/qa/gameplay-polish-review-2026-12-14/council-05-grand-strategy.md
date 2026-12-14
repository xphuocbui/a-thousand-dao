# Gameplay & Game Feel Polish Audit — Grand Strategy & Living World Lens (`@playtester-gsg`)

**Game:** *Ten Thousand Daos* (*Vạn Đạo Trường Sinh* — Godot 4.7.1)  
**Audit Date:** 2026-12-14 (Fresh post-Dec-13-Polish audit against live `HEAD` `64b8fa496`)  
**Lens:** Grand Strategy (*EU4*, *CK3*, *Victoria 3*, *Dwarf Fortress*) — Living 5,000-NPC World, Geopolitical Agency, Great Projects, Evergreen World Cycles, 705-Province Strategic Map & Lenses, Travel/Discovery, Chronicle/News/Rankings Readability.  
**Standing Guardrails Enforced:** Fixed 705-province realistic continent; seasonal turns; 5,000-cultivator world (`~27 NA / ~3 HT`); builds are the game (ZERO 4X province-micro bloat); limitless scaling; no LLM required.

---

## Executive Summary

Waves A–C (Dec 13) delivered major structural leaps: Rule 28 `tong_chu` succession, 3 Elder/Head levers, war-quest warscore, Enforcement Hall, Scripture Pavilion + Sect Treasury, live Grand Auctions / Sect Tournaments / Beast Tide modifiers, 3 Strategic Map Lenses, `Fastest`/`Safest Roads` posture, and clue debunking/corroboration.

Auditing **live `HEAD`** as a grand-strategy player reveals a clear pattern: **the Dec-13 systems landed as mechanically sound "v1 plumbing", but several half-wired hooks, inverted incentives, and flat visual projections stop the living continent from feeling truly reactive and legible over a 30–150 year campaign.** Specifically:

1. **Exploration tension was accidentally killed** by `corroborate_clue` acting as an instant, `0`-season, cross-continent, `5 LT` infallible truth oracle (`discovery.gd:464-544`).
2. **Evergreen World Cycles are still half-wired**: a `-4.0` sign bug zeroes out Beast Tide vassal destabilization (`world_generation.json:857` × `evergreen_world_cycles.gd:891`); Beast Tide defense quests have **0 readers** in `src/gameplay/quests/`; `tournament_renown` has **0 readers** anywhere in the repo; and entering a Great Sect Tournament is hidden inside `EconomyWindow` with zero `FightPrepOverlay` scouting.
3. **The 3 Strategic Map Lenses are flat v1 drafts** (`map_screen.gd:4413-4663`): Diplo/War paints all warring sects identical red with no Pact/Feud/Truce/Own-Sect/War-Goal palette; Market/Auctions draws zero severed trade links; Qi/Danger erases Qi density on all Danger 3–4 provinces (the exact late-game Spirit Veins players hunt!); and lens legends/locales drop on fullscreen return or EN/VI toggle (`map_screen.gd:8780, 13294`).
4. **Becoming `tong_chu` (Sect Head) actually *penalizes* your personal wallet (`1.5×` Stone cost)** (`sects_members.json:593`, `sect_politics.gd:3573`) while granting zero unique sovereign steering (not even pinning a Top-5 `SectWorks` or Great Project priority), and the Rule-28 Head Trial launches blind without scouting or `FightPrepOverlay`.
5. **Continental readability still lacks a Sect Hegemony Ledger**, `RankingsWindow` lacks season-over-season deltas, `MapView._draw_travel_route()` draws a decorative Bezier arc that ignores `Fastest` vs `Safest Roads`, and post-1350 `Living Era` chronicles have zero world impact.

---

## P0 — Critical Gameplay & Game-Feel Breaks

### [P0-1] `corroborate_clue` Is a Zero-Risk, Zero-Time, Cross-Continent Infallible Oracle (Kills Exploration Tension)
- **Tag:** `Gameplay`
- **Verified Live `HEAD` Evidence:**
  - `src/gameplay/world/discovery.gd:30` (`CORROBORATE_LT_COST := 5`), `464-467`:
    ```gdscript
    var same_place: bool = player != null and player.location_id != "" and npc_loc == player.location_id
    var in_clue_reg: bool = clue_reg != "" and npc_reg == clue_reg
    if not same_place and not in_clue_reg:
    ```
  - `src/gameplay/world/discovery.gd:497-544` — Directly reads `ledger(db)` ground truth: if false, marks `debunked = true` immediately; if true, marks `corroborated = "verified"` and grants `+0.15` clue `quality`.
  - `src/ui/windows/places_panel.gd:909-956` — Tooltip literally advertises `"Ask {name} to verify this lead (5 LT, instant)."` / `"(favor: 0 LT, instant)."`.
- **Player Impact:** Opus R2's concern is **100% confirmed — and worse than expected**. Because of `same_place` OR `in_clue_reg`, **any random neutral cultivator standing in your starting village can infallibly verify a secret-realm rumour on the opposite side of the 705-province continent for 5 LT and 0 season time.** Every 20% false rumour is instantly eliminated before you ever step outside, and every true rumour gets a free `+0.15` quality buff. Discovery loses all *Dwarf Fortress / CK3* uncertainty, travel commitment, and social value of cultivating actual local contacts.
- **Concrete Polish Proposal:**
  1. **Enforce real locality:** Remove the `same_place` bypass when `clue_reg != here_region_id` (only contacts residing in `clue_reg`, or sect/Thiên Cơ archivists with regional reach, can weigh in on `clue_reg`).
  2. **Replace infallible oracle with probabilistic intelligence:** Compute contact reliability `p_acc` from local tie + realm/standing (e.g., `0.62` neutral local → `0.85` friendly Elder/local scholar), spend `0.15` `season_time_used` + realm-scaled LT (`15 * realm_mult`), and return *confidence assessment* (`"Likely genuine"`, `"Doubtful"`, `"Inconclusive"`) rather than reading `ledger(db)` as 100% absolute truth — allowing a second independent witness in the region to raise certainty to ~95%, while keeping auto-debunk at `85%` search coverage (`discovery.gd:24`) as the hard anti-softlock safety net.
- **Effort:** `S`

---

### [P0-2] Half-Wired Evergreen World Cycles: Zeroed Beast-Tide Loyalty Bug, 0-Reader Defense Quests & Tournament Renown, and Buried Tournament UI
- **Tag:** `Both`
- **Verified Live `HEAD` Evidence:**
  - **Inverted Sign Bug Zeroing Vassal Pressure:** `assets/data/world_generation.json:857` sets `"vassal_loyalty_penalty": -4.0`, while `src/gameplay/world/evergreen_world_cycles.gd:891` clamps it with `var loy_pen: float = maxf(0.0, float(bt_cfg.get("vassal_loyalty_penalty", 4.0)))` → evaluates to **`0.0`** every time! Beast Tides never actually destabilize low-loyalty frontier vassals.
  - **Dead Beast Tide Defense Quests:** `evergreen_world_cycles.gd:899, 908-909, 984` writes `defense_quest_tag`, `defense_quest_active = true`, and world flag `evergreen_defense_quest_region_<rid>` — repo-wide search confirms **0 readers** in `src/gameplay/quests/` or `assets/data/`. Beast Tides raise travel hazard (`1.5×`) without spawning any playable regional defense bounty/quest for the player to fight back.
  - **Dead Tournament Reward (`tournament_renown`):** `evergreen_world_cycles.gd:1933-1942` awards `+35` `interaction_flags["tournament_renown"]` and milestone `evergreen_tournament_champion` — repo-wide search confirms **0 readers** anywhere in `src/` or `assets/data/` (zero LT, zero prize item, zero `reputation` gain, zero `RankingsWindow`/Codex display).
  - **Buried UI & Blind Duel:** `src/ui/windows/economy_window.gd:3039-3172` is the **only** UI surface showing Active Evergreen Cycles and the `"Enter Tournament (1v1 Nonlethal)"` button (`economy_window.gd:3146-3156`)! A martial arts **Great Sect Tournament** lives inside the **Economy Window** with zero CTA in `PlacesPanel` (at the host HQ), `SectWindow`, or `NewsWindow`. Clicking it fires `enter_evergreen_tournament()` (`game_session.gd:10608-10640`) blindly with zero `FightPrepOverlay` scouting or loadout prep!
  - **Passive Secret Realm Cycle:** `evergreen_world_cycles.gd:449-650` only picks sites *already* open (`_is_site_accessible_and_open`) and provides no special arrival encounter/expedition hook beyond a `session_multi_runner` wake.
- **Player Impact:** Evergreen Cycles were supposed to be the beating 150-year geopolitical heartbeat of the continent. Right now, players miss Tournaments unless they randomly open `EconomyWindow`, win dead renown flags when they do, never get Beast Tide defense bounties, and see zero vassal upheaval from crises.
- **Concrete Polish Proposal:**
  1. `XS`: Fix `world_generation.json:857` (`4.0`) and `evergreen_world_cycles.gd:891` (`absf(...)`); credit tournament wins to live `player.reputation` + modest realm-scaled LT/contribution prize + `RankingsWindow` Champion badge.
  2. `S`: Surface contextual Active Cycle CTAs directly on `PlacesPanel` (when standing at the Tournament HQ / Grand Auction market / Beast Tide region / open Secret Realm), `SectWindow`, and `NewsWindow` cards; route `enter_evergreen_tournament` through `FightPrepOverlay` (foreseen exhibition duel).
  3. `S–M`: Wire `QuestBoard` / `QuestGenerator` to read `evergreen_defense_quest_region_<rid>` and spawn 1–2 timed Beast Tide Defense Bounties in the stricken region (rewarding extra contribution/standing and reducing crisis duration/severity on completion).
- **Effort:** `M` (cleanly phaseable: `XS` + `S` + `S–M`)

---

## P1 — High-Impact Grand Strategy & Strategic Map Polish

### [P1-1] The 3 New Strategic Map Lenses Are Shallow First Drafts & Lose Legend/Locale State
- **Tag:** `Both`
- **Verified Live `HEAD` Evidence:**
  - **Flat 2-Color Diplomatic / War Lens:** `src/ui/greybox/map_screen.gd:4413-4483` & `src/gameplay/session/game_query.gd:10759-10939` — Paints EVERY sect at war identical crimson (`#A62626`) and EVERY peaceful sect identical teal (`#4C7266`). If 4 sects fight 2 separate wars, all 4 turn identical red: impossible to tell who is fighting whom, which region is the war-goal (`w.goal`), who holds a **Pact**, who is in a **Feud**, who is under **Truce**, which territory is the **player's own sect**, or who is approaching Thiên Xu's `compact_breach >= 2.0` intervention threshold.
  - **Incomplete Market / Auctions Lens:** `src/ui/greybox/map_screen.gd:4486-4586` — Highlights auctions and hubs only; renders **0 war-severed trade links**, **0 trade link corridors**, **0 Watched/Grand Auction distinction**, and **0 shortage/glut heat**.
  - **Qi/Danger Lens Erases High-Danger Spirit Veins:** `src/ui/greybox/map_screen.gd:4638-4645`:
    ```gdscript
    if has_bt or danger_v >= 4:
        c = Color(high_danger_col, 0.74 if has_bt else 0.58)
    elif danger_v >= 3:
        c = Color(mid_col.lerp(high_danger_col, 0.45), 0.48)
    else:
        var qi_t: float = clampf((qi_v - 0.7) / 1.6, 0.0, 1.0)
    ```
    Short-circuiting on `danger_v >= 3` completely **wipes out Qi density color** on every Danger 3–4 province (the exact Blessed Lands & high-tier Spirit Veins mid/late-game cultivators search for!). Also omits dominant **elemental affinity** and **player root `land_match`**.
  - **Non-Clickable Overlapping Lens Badges + Legend/Locale Bugs:** `src/ui/map/map_view.gd:3967-4009` draws lens badges (`WAR`, `AUCTION`, `BEAST TIDE`) via raw `_draw()` with zero click handling and zero collision decluttering; `src/ui/greybox/map_screen.gd:13294` hides `_mode_legend` for all 3 strategic lenses whenever `_set_zones_shown(true)` runs (returning from Fight/Abode/Tribulation!); and `map_screen.gd:8780` refreshes only `"goods"` on locale/accessibility toggle, leaving strategic lens hover tooltips in the old language/palette.
  - **Ambient Map Still Drops Non-Player Wars After 4 Seasons:** `src/ui/greybox/map_screen.gd:2954-3013` (`_sync_map_world_markers`) still scrapes the last 40 news items with `cur_abs - ev_abs > 4` instead of querying live `w_wars` and `active_evergreen_cycles`.
- **Player Impact:** Strategic map lenses are the #1 tool that makes a 705-province map feel like *EU4/CK3* instead of a backdrop. Right now, opening War mode makes simultaneous wars unreadable, opening Qi & Danger hides the best cultivation veins behind red danger wash, and returning from any fullscreen screen wipes out the legend.
- **Concrete Polish Proposal:**
  1. `XS` immediate fixes: Include `MapView.is_strategic_lens(_active_map_mode)` at `map_screen.gd:13294` and `8780`; feed `_sync_map_world_markers` (`map_screen.gd:2954`) directly from `GameQuery.diplo_war_lens` + `active_evergreen_cycles`.
  2. `S–M` **Diplo/War v2:** Adopt an EU4-style diplomatic palette anchored to the player's sect (or any clicked sect): Own Sect gold, Pacts jade/blue, Vassals soft gold, Feuds amber, Truces pale slate, Direct War Enemies crimson, Third-Party Wars distinct burnt-coral + draw warscore (`+14/30`) on badges and highlight the contested `w.goal` region border + show Compact Breach amber ring on breach `>= 1.5`.
  3. `S` **Qi & Danger v2:** Keep province fill strictly for **Ambient Qi richness** (with subtle player root-match star pips on high-fit provinces), and encode **Danger 3–4 / Beast Tide** via dark-crimson border hatching or corner warning markers so Danger-4 Spirit Veins remain clearly readable as "high risk, high Qi".
  4. `S` **Market/Auctions v2:** Draw dashed crimson lines for war-severed trade links, distinguish **Watched** & **Grand Auctions** with gilt double rings, and make lens markers clickable to select/jump to the venue or sect.
- **Effort:** `M` (modular `XS` + `S` pieces)

---

### [P1-2] `tong_chu` (Sect Head) Wallet Penalty Paradox, Blind Head Trial, & Dial-Nudge / Thiên Xu UX Gaps
- **Tag:** `Gameplay`
- **Verified Live `HEAD` Evidence:**
  - **Sect Head Pays `+50%` *More* Out of Pocket:** `assets/data/sects_members.json:589-594` & `src/gameplay/sects/sect_politics.gd:3572-3575`:
    ```json
    "rank_stone_mult": { "ngoai_mon": 1.0, "noi_mon": 1.0, "truong_lao": 1.25, "tong_chu": 1.5 }
    ```
    Becoming Supreme Sect Head *multiplies* your personal Spirit Stone cost by `1.5×` (on top of `realm_stone_mult` up to `12.0×`) for every diplomacy action and strategic lever — paid from `player.linh_thach`, NOT the sect treasury! Meanwhile, a `tong_chu` gets the exact same 3 levers as a `truong_lao` (only `nudge_dial` gets `0.5×` contribution discount at `sect_politics.gd:3607-3608`) and zero ability to steer which `SectWorks` candidate (`sect_window.gd:3258-3283`) or Great Project the sect treasury funds.
  - **Blind Rule-28 Head Succession Trial:** `src/ui/windows/sect_window.gd:3128-3173` & `src/gameplay/session/game_session.gd:10475-10540` — Shows only the rival's name (`opp_disp`), with ZERO realm/stage/power/odds preview, ZERO clickable link to inspect the rival Elder/Head, and ZERO `FightPrepOverlay` before launching a duel whose defeat costs `750 CP`, `-10` standing, and a 6-season lockout.
  - **Opaque Stance Dials & Snap-Back:** `src/ui/windows/sect_window.gd:3206-3220, 3385-3415` — Zero tooltips explaining what `tax`, `expansion`, `openness`, `war_readiness`, or `recruitment` actually affect; `-1`/`+1` buttons aren't disabled at `0`/`4` bounds (`dial_at_bound` error only after clicking); and `sect_politics.gd:1070-1087, 4690` stores only `bias_pull = ±1`, so nudging a dial 2 steps away from its AI target snaps back 1 step on the very next season.
  - **Silent Thiên Xu Petition Misfire:** `src/gameplay/sects/sect_politics.gd:1759-1761, 4843-4855` — Petitioning Thiên Xu costs Contribution + Spirit Stones to boost `compact_breach` by `+0.75`, yet `_maybe_compact_enforce` silently refuses to intervene whenever Thiên Xu is `strained` or `sk / so < 1.15` (`intervene_odds`) — with zero pre-flight indicator in `SectWindow:3419-3472`, and `compact_petitioned_by` (`sect_politics.gd:4847`) has 0 readers.
- **Player Impact:** Ascending to *Tông Chủ* should feel like a crowning *CK3/Xianxia* milestone — commanding a Great Sect's grand strategy without 4X micro. Currently it feels like paying a 50% tax to push the same opaque buttons as an Elder after blindly rolling a duel.
- **Concrete Polish Proposal:**
  1. `XS–S`: Invert `tong_chu` diplomacy stone burden (let `tong_chu` co-pay `50%` from the sect's own treasury via `MoneyLedger` when treasury > reserve, keeping zero money leak) + add **1 Head-only sovereign lever**: **Endorse Priority Work / Wonder** (pins 1 of the displayed Top-5 `SectWorks` or a Great Project as the sect treasury's next focus — zero province micro!).
  2. `S`: Add rival realm/power summary + profile link on the Rule-28 Succession panel and route `challenge_for_sect_head` through `FightPrepOverlay`.
  3. `XS–S`: Add crisp 1-line mechanical tooltips to all 5 stance dials, disable `-1`/`+1` at `0`/`cap_hi`, store `target_val` (with `±1` floor) in `dial_bias` for 8 seasons, and show Thiên Xu's live enforcement readiness (`Ready to Intervene` vs `Outmatched / Strained — Attitude Shift Only`) on the Petition button tooltip.
- **Effort:** `S–M`

---

### [P1-3] Missing Continental Sect Hegemony Ledger & Actionable Chronicle Links
- **Tag:** `Both`
- **Verified Live `HEAD` Evidence:**
  - `src/ui/windows/rankings_window.gd:415-433` — Tabs cover only the 5 individual cultivator realms + `Vấn Đỉnh Bảng` (`top`). There is **no Sect Power / Hegemony Leaderboard** anywhere in `RankingsWindow` or `SectWindow`, even though `SectPolitics.strengths()` computes live continental sect power, wars, weariness, vassals, and `compact_breach` every season.
  - `src/ui/windows/rankings_window.gd:291-450` — Shows static current rank (`#14`), with **zero season-over-season movement indicator (`▲+5 / ▼-2`)** and **zero Rising Prodigy / Tournament Champion / Cast Rival badges**, making it hard to *feel* rivals surging past you over decades.
  - `src/ui/windows/news_window.gd:690-745` — `_attach_entity_chips` already provides great Person/Place/Sect jump chips, **but** major actionable world events (Sect Wars, Grand Auctions, Sect Tournaments, Beast Tides, Great Projects) have **no direct strategic CTA chip** (`View War Lens`, `Open Auction`, `Jump to Tournament`, `Inspect Wonder`), forcing players to read news and manually hunt through 3 different menus to react.
- **Player Impact:** In *EU4/CK3*, half the magic of a living 5,000-NPC world is opening the Ledger/Rankings every decade and feeling the tectonic drift — watching a demonic sect snowball to #1, seeing Thiên Xu's breach meter tick up, spotting a 28-year-old prodigy rocket up 40 spots, and clicking straight from breaking news into action.
- **Concrete Polish Proposal:**
  1. `S–M`: Add a **"Sect Hegemony" tab** to `RankingsWindow` (pure read-only table of active Great Sects + notable Minors ranked by `SectPolitics.strengths`: Regions, Vassals, Active Wars, War Weariness, Compact Breach, Great Wonders, Status — clickable to open `SectWindow`).
  2. `S`: Store prior-season rank snapshot for top-50 + nearby rows to render `▲/▼` movement deltas and Prodigy/Tournament/Rival icons in `RankingsWindow`.
  3. `S`: Add 1 contextual CTA chip on actionable `NewsWindow` cards (`sect_war` → open War Lens; `evergreen_grand_auction` → open Auction / Economy Calendar; `evergreen_sect_tournament` → jump to venue / enter; `great_project_*` → `jump_to_great_project`).
- **Effort:** `M`

---

## P2 — Medium-Impact Long-Horizon (30–150y) Strategic Depth & Feel

### [P2-1] Great Projects (*Đại Công Trình*) Ledger: Missing Inspect/Jump Button, Funding ETA Forecast, & Head Priority Decree
- **Tag:** `Both`
- **Verified Live `HEAD` Evidence:**
  - `src/ui/windows/economy_window.gd:3173-3284` — Each Great Wonder row has ONLY a `"Travel"` button (`economy_window.gd:3264-3283`) and a bare progress bar (`3261`) with **zero `"Inspect / Locate on Map"` button** (forcing a multi-season trip just to check perks or funding pool!) and **zero estimated seasons-to-completion** based on the holding sect's current `gp_invest_share` (`0.25`, paused during war per `great_projects_sim.gd:358-360`).
  - `src/gameplay/world/great_projects_sim.gd:358-364, 994-1002` — Even as `tong_chu`, accelerating a sect Wonder requires pledging personal Spirit Stones; there is no sovereign toggle to temporarily raise sect `gp_invest_share` (`0.25 → 0.40`) at the tradeoff of slower regular track growth.
- **Concrete Polish Proposal:** Add `"Locate on Map"` (`jump_to_great_project`) + `"~N seasons at current sect pace (Paused: At War)"` ETA text to `EconomyWindow`'s Great Wonders Ledger (`XS–S`), and add an optional `tong_chu` **"Monument Priority"** toggle (`gp_invest_share: 0.25 → 0.40` for 8 seasons) (`S`).
- **Effort:** `S`

---

### [P2-2] Post-1350 `Living Era` Chronicle Is Flavor-Only & Years 1200–1249 Lack Continental Gatherings
- **Tag:** `Game Feel`
- **Verified Live `HEAD` Evidence:**
  - `src/gameplay/world/world_ticker.gd:1390-1613` (`_tick_living_era_chronicle`) — All 4 post-1350 Living Era events (`era_dao_congress`, `era_apex_cultivator`, `era_spirit_vein_surge`, `era_frontier_omen`) log text only with **zero mechanical world effect** — even `era_spirit_vein_surge` ("spirit vein erupts with a qi tide") never applies a temporary `LandQi` modifier!
  - `assets/data/world_generation.json:846-871` — All 4 `EvergreenWorldCycles` (`secret_realm`, `beast_tide`, `grand_gathering`, `prodigy_wave`) are hard-gated to `start_year: 1250` (and `1295`), meaning a player's entire first 50 in-game years (`1200–1249`) see zero Evergreen Grand Auctions or Great Sect Tournaments.
- **Concrete Polish Proposal:** Give `era_spirit_vein_surge` a real 12-season `+0.25` ambient Qi boost at `pl_id` and `era_dao_congress` a 4-season Dao insight / Way-glimpse visit bonus at `hq_id` (`S`); consider starting `grand_gathering` around Year `1215–1220` so Gen-1 players experience at least 1–2 headline continental gatherings before old age (`XS`).
- **Effort:** `S`

---

### [P2-3] `MapView._draw_travel_route()` Draws a Decorative Bezier Arc That Ignores `Fastest` vs `Safest Roads`
- **Tag:** `Game Feel`
- **Verified Live `HEAD` Evidence:**
  - `src/ui/map/map_view.gd:1444-1516` — Draws a single hardcoded quadratic Bezier arc directly between `_player_tile` and `dst_rec.tile`, completely ignoring `Travel.quickest(..., safe_roads)` / `TravelGrid.trip_safe_roads` waypoints and danger zones!
  - `src/ui/windows/places_panel.gd:742-788, 1970-1995` — Toggling `Fastest` vs `Safest Roads` changes travel ETA and encounter risk numbers in the panel, while the map's drawn voyage arc stays 100% identical.
- **Player Impact:** A core grand-strategy cartographic joy is *seeing* your route skirt around a Beast Tide mountain range or war-torn border via trunk roads and rivers. A decorative straight Bezier arc detaches the travel posture decision from the 705-province geography.
- **Concrete Polish Proposal:** Pass the planned route's sampled tile waypoints (and per-segment danger/Beast-Tide flag) into `MapView` so `_draw_travel_route()` traces the actual path across roads/rivers/wilds (jade dashes on safe trunk roads, amber/crimson dashes across Danger 3+ or Beast Tide stretches), visibly snapping between routes when toggling `Fastest` vs `Safest Roads`.
- **Effort:** `S–M`

---

## P3 — Low-Priority Polish & Explicit Scope Guardrails

### [P3-1] Fallen-Sect Diaspora Readout in `SectWindow` (`Game Feel`, `XS`)
- **Verified Evidence:** `src/gameplay/sects/sect_politics.gd:2585-2745` (`tick_fallen_loyalist_drift`) organically tracks surviving loyalists migrating to new sects after a fall, while `src/ui/windows/sect_window.gd:491-493` shows only `"Fell in year X (cause)"`.
- **Proposal:** Add a 1-line `"Surviving Loyalists / Diaspora: N (mostly in [Sect])"` readout on fallen sect panels — pure *Dwarf Fortress / CK3* historical texture for `XS` effort.

### [P3-2] EXPLICIT DEFERRALS (Anti-4X Bloat Guardrails)
- **Do NOT add:** Province-by-province construction queues, per-province tax sliders, manual army stacks/garrisons, or full custom sect founding (`Khai Sơn Lập Phái`) right now. Every geopolitical improvement above keeps the player firmly in the **cultivator-sovereign** role — making high-leverage strategic decrees (dials, levers, 1 Wonder/Work priority, truces/envoys/petitions, personal duels, tournament/defense bounties) that feed builds and xianxia fantasy without turning the game into a spreadsheet 4X.

---

## Summary Table

| ID | Pri | Tag | Title | Effort |
|---|---|---|---|---|
| **P0-1** | **P0** | `Gameplay` | Replace instant cross-continent oracle `corroborate_clue` with local probabilistic intel | `S` |
| **P0-2** | **P0** | `Both` | Finish Evergreen Cycles: fix `-4.0` Beast Tide sign bug, wire Defense Bounties & `tournament_renown`, surface Tournament CTAs outside EconomyWindow + `FightPrepOverlay` | `M` |
| **P1-1** | **P1** | `Both` | Upgrade 3 Strategic Map Lenses (EU4 Diplo palette, Qi/Danger decoupling, severed trade links, clickable badges) + fix legend/locale/4-season war-marker bugs | `M` |
| **P1-2** | **P1** | `Gameplay` | Fix `tong_chu` `1.5×` personal cost penalty + add 1 Head priority lever, Rule-28 Trial scouting/`FightPrepOverlay`, dial tooltips & snap-back, Thiên Xu odds preview | `S–M` |
| **P1-3** | **P1** | `Both` | Add Sect Hegemony Ledger tab + rank deltas/prodigy badges in `RankingsWindow` + actionable CTA chips on `NewsWindow` cards | `M` |
| **P2-1** | **P2** | `Both` | Great Wonders Ledger: add Locate-on-Map button, funding ETA forecast, and `tong_chu` Monument Priority toggle | `S` |
| **P2-2** | **P2** | `Game Feel` | Give post-1350 `Living Era` events real world modifiers + earlier `grand_gathering` start (~1215–1220) | `S` |
| **P2-3** | **P2** | `Game Feel` | Trace real `Fastest` vs `Safest Roads` waypoints & hazard segments in `MapView._draw_travel_route()` | `S–M` |
| **P3-1** | **P3** | `Game Feel` | Fallen-sect loyalist diaspora 1-line summary in `SectWindow` | `XS` |
