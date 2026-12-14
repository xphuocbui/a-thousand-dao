# Unified Gameplay & Game Feel Polish Review (2026-12-14)

**Game:** *Ten Thousand Daos* (*Vạn Đạo Trường Sinh* — Godot 4.7.1, C++17 `native/fight_core`, 5,000-NPC living cultivation world)  
**Baseline Audited:** Live `HEAD` (`64b8fa496` + working tree, strictly post-Dec-13 Waves A–C.5 Gameplay Polish Campaign)  
**Review Architecture (3 Independent Clean-Room Streams, Zero Repo Edits):**
1. **7-Seat Swarm Council** (3-Wave Audit → Cross-Genre Debate [5× `6–0` unanimous, 1× `4–2`] → Chair Live-Code Verification): `@council-chair`, `@senior-designer`, `@playtester-rpg`, `@playtester-battler`, `@playtester-xianxia`, `@playtester-gsg`, `@playtester-econ`.
2. **Codex GPT-6.3 Astra (High)** — Independent clean-room source & native-core trace (`0 P0 · 6 P1 · 9 P2 · 4 P3`).
3. **Claude Opus 5.5 (High)** — Independent clean-room code audit + live 60-year headless `world_sim.gd` runs on Seeds 11 & 23 (`0 P0 · 6 P1 · 3 P2 · 3 P3`).

---

## 1. Executive Synthesis — Why Running All 3 Streams Paid Off Massively

All three streams converged on the same headline diagnosis: **the post-Dec-13 core architecture is rock-solid** (zero catastrophic progression blockers, exact `MoneyLedger` conservation `|gap|_max <= 2.8e-07`, strong deterministic C++ combat & buildcraft). What separates the current build from a true **10/10** is **truthful feedback, wired sensory payoffs, and curing a handful of silent structural loops**:

- **What the 7-Seat Swarm Council uniquely caught (Breadth, Feel, Crafting Economy & Debate):**
  - **Combat Visual Lies:** Shield Ward `qi_base` unit mismatch shattering every shield ward on Hit #1 (`fight_screen.gd:4544`), 100% dead Crit VFX/hit-stop/shake (`meta["is_crit"]` never passed), zero Evade VFX/SFX/callout, zero Fatigue floating numbers, frozen live Talisman counters (`kind == "talisman"`), and vanishing Slot-Hold badges (`cnt == 1`).
  - **Audio & Climax Blackout:** `54/139` `WindowRouter` actions completely silent, bespoke composed `ascension_beyond_mortal_dust.ogg` unused (`0` refs), and `0/8` portraits/flipbooks/SFX for Lv 110 `tk_asc_*` Ascension bosses.
  - **Buildcraft & Refining Traps:** `temper_elevate` (Grade 2→3) permanently omitting Masterwork Arts, `masterwork_authored_art()` filtering weapon type ONLY for Staff (`con`), `AuctionHouse`/`BarterWindow` discarding backend-built PoE2 `ItemCard`/`build_delta` + `BarterWindow` printing `1.00×` on every item (`mult_total` vs `wtp_mult`), and dead `than_thuc_cost_pct`.
  - **Crafting Margin Inversion & Dead World Hooks:** Alchemy as a `4×–18×` ATM vs Talismans (`-18%..-45%`) & Unbound T0–T2 Refining (`-30%..-72%`); `evergreen_world_cycles.gd:891` `maxf(0.0, -4.0)` sign bug; `tong_chu` paying `+50%` *more* out of pocket; hollow *Giang Hồ* dead hooks (`pin.companion`, `Ties.p_help`, `avenger_max`); `ToastStack` `0.0s` eviction bug; Batch Brew `×5` modal spam; and `tan_tu` hard-mode pre-selected on New Game.
- **What Codex GPT-6.3 Astra (High) uniquely caught (Surgical Live-Code Truth Bugs):**
  - **`First Steps` onboarding card is 100% suppressed on Season 0 of every real authored campaign** (`map_screen.gd:13034-13051` hides when `abs_season >= 12`, but Year 1200 starts at `abs_season = 4,800`!).
  - **`Death Refusal` (`"refused"`) and `Last-Act Windows` (`"window"`) display as actual DEFEAT** in `FightScreen` (`fight_playback.gd:414-415` treats all `LK_DOWN` subtypes as down — ruining cheat-death sustain payoffs!).
  - **Đạo Đồ Capability #23 (*Thiêu Thọ Phá Cảnh* — Burning Life to Break Through) is fully implemented in backend but 100% unreachable from UI** (`map_window_router.gd:385-386, 595` hardcodes `burn_life = false`).
  - **Breakthrough Confirmation disagrees with resolution** (ignores toggled talisman & `Tĩnh Thất` DB context; displays *pre-attempt* `tam_ma` Qi deviation risk while labeling it *"if the attempt fails"*).
  - **Autopsy counts the OPPONENT'S Fatigue damage as INCOMING DAMAGE to the player** (`fight_playback.gd:494-513` handles fatigue for side A only).
  - **Failed Escapes (`"failed"`) play the successful escape vanish VFX/SFX/callout** (`fight_screen.gd:5262-5265`), plus `corroborate_clue` dropping NPC `attitude`, Dual-Furnace Alchemy confirmation understating fees/ingredients, Main-Tree Plan apply returning `ok: true` on skipped nodes, and Market links reverting to `"Awaiting first season"` every year.
- **What Claude Opus 5.5 (High) uniquely caught (Live 60-Year Empirical World Sim + Game-Feel Craft):**
  - **Gained NPC traits collapse to `"Grieving"` within 20 years** (live Seed 11 & 23 60y sim: `16` diverse traits at Y1200 → **`319` Grieving vs `<= 3` every other trait** by Y1260! Authored traits fade after 10y via `fade_seasons: 40`, underdog duel winners earn nothing, and `grieving` evicts colorful traits).
  - **Endless re-declaration of the exact same war every decade** (live Seed 11 & 23: Phượng Minh Cung vs Thính Vũ Lâu repeats every decade Y1210–Y1260 because weariness triggers a 15-season truce leaving attitudes untouched).
  - **Autopsy → `"Set guard / reorder ▸"` direct jump** closing the `build → fight → diagnose → refine` loop in 1 click.
  - **Mismatched / flat crafting & UI audio cues:** Failed alchemy brew plays the success clink, crit brew has zero payoff, `equip`/`unequip` plays the forge hammer (`craft_forge`), and `learn*` plays the talisman brush (`craft_talisman`).
  - **English-substring quiet-season detector** (`turn_controller.gd:131-141`) risking localized wound/lifespan seasons being silently toasted.

---

## 2. High-Confidence Multi-Stream Convergences

Items independently discovered and verified on live `HEAD` by **2 or all 3** independent streams:

| # | Convergence Theme | Streams | Key Verified Evidence (`HEAD` `64b8fa496`) |
|---|---|---|---|
| **C1** | **Auto-Pace Defaults, Persistence & Hit-Stop Gate Bug** | **3/3** (Swarm + Opus + Codex) | `fight_screen.gd:294, 3327, 3492`; `fight_playback.gd:82-86, 170-195`; `ui_windows.json:35` — Auto-Pace is off by default, unsaved, slows on every basic art, and `hit_stop_dilated_delta()` gates on stale `_speed >= 3.5` instead of `effective_playback_speed()`. |
| **C2** | **Chronic 236-Season `P_max` Price Ceilings & Market Interpretability** | **3/3** (Swarm + Opus + Codex) | `craft_economy.gd:783-795, 1178-1193`; `world_economy.gd:1196-1236, 2198-2280`; `query_economy.gd:1052` — `pill3/4/5` & `special1` pin at `P_max` for 236–237 seasons; zero shortage world-fact quests emitted; UI hides cover/shortage/price-bound tooltips. |
| **C3** | **Autopsy & Missed-Cast Diagnostic Polish** | **3/3** (Swarm + Opus + Codex) | `fight_playback.gd:494-513, 572-586`; `fight_engine.hpp:6036`; `fight_screen.gd:7430-7477` — Side-B fatigue misattributed to Side A (Codex), mixed hold reasons labeled by first reason only (Codex), `LK_MISS` vanishes after `cnt == 1` (Swarm), and no 1-click Autopsy → Guard/Order editor jump (Opus). |
| **C4** | **Auction House Collapse (`47–53%` Unsold) & Venue Admission Clarity** | **3/3** (Swarm + Opus + Codex) | `economy.json:488` (`house_reserve_mult: 1.15`); `auction_house.gd:1181-1318`; `query_market.gd:1455-1535`; `economy_window.gd:2952-3169` — Half of lots go unsold (`35–40%` T4 bid rate), `+5%` click grind, dead `specialty_categories`, and travel badges hide embargo/expiry admission blockers. |
| **C5** | **Seclusion `wake_detail` Discarded & Recap Duplication** | **2/3** (Swarm + Codex) | `session_multi_runner.gd:213, 876-945, 1345-1373`; `map_screen.gd:14046-14057, 14411-14453` — Structured `wake_detail` has `0` UI readers (`Paused (watched_auction)` raw snake_case, `0` audio), and multi-pause retreats duplicate cumulative digests. |
| **C6** | **`corroborate_clue` Broken Contract (Oracle + Dropped `attitude`)** | **2/3** (Swarm + Codex) | `discovery.gd:452-544`; `game_query.gd:276-295, 11057-11083`; `places_panel.gd:826-956` — Cross-continent `5 LT` zero-season infallible oracle (Swarm) AND `people_at()` drops `attitude`, defaulting friends/hostiles to `0` (Codex). |
| **C7** | **Audio Cue Gaps & Mismatches Across Shipped Systems** | **2/3** (Swarm + Opus) | `audio_cue_router.gd:595-840`; `map_screen.gd:9448-9450` — `54/139` actions silent + unused `ascension_beyond_mortal_dust.ogg` (Swarm); failed brew plays success cue, crit brew silent, equip plays forge hammer, learn plays talisman brush (Opus). |
| **C8** | **First-Hour Onboarding Friction (`First Steps` Hidden + `tan_tu` Default)** | **2/3** (Swarm + Codex) | `map_screen.gd:13034-13051` (`abs_season = 4800 >= 12` hides First Steps completely, Codex) + `game_menu.gd:263` (pre-selects hardest `tan_tu` origin, Swarm) + `game_query.gd:7796` (missing `lives_completed`, Codex). |
| **C9** | **Alchemy / Crafting Confirmation & Margin Polish** | **2/3** (Swarm + Codex) | `abode_screen.gd:2237-2306, 2474-2534`; `items_recipes.json`; `crafting_talismans.json`; `crafting_refining.json` — Batch Brew `×5` modal spam (Swarm), dual-furnace confirmation understating fees/ingredients (Codex), and Alchemy `4×–18×` vs Talisman/Refining loss inversion (Swarm). |

---

## 3. Master Prioritized Polish Roadmap (All 3 Streams Merged & Deduplicated)

### Tier 1 — Immediate High-ROI Trust, Bug & Game-Feel Sweep (`XS–S` Each — Highest Impact ÷ Effort)

> [!TIP]
> Nearly every item in Tier 1 is a surgical `XS` or `S` fix to an already-built system. Zero rebalance loops, zero macro target risk, massive immediate jump in polish and player trust.

| ID | Tag | Effort | Source(s) | Polish Item & Verified Fix |
|---|---|---|---|---|
| **T1-01** | `Both` | `XS` | Codex `P1-01`, `P3-01` + Swarm `P0-4` | **Restore Onboarding & First-Hour Clarity:** Fix `First Steps` visibility to use elapsed seasons (`abs_season - start_abs_season < 12`, `map_screen.gd:13034`), expose `lives_completed` + persist dismissal (`game_query.gd:7796`), default New Game pre-selection to `tong_mon` (`game_menu.gd:263`, keeping `tan_tu` untouched 1 click away per Ruling #4), and fix broken Settings mute keys (`"breakthrough"`/`"lifespan"` at `map_screen.gd:13463,13477`). |
| **T1-02** | `Both` | `S` | Swarm `GP2-01` + Codex `P1-02, P1-05, P2-01, P2-03` + Opus `P1-1, P1-2, P1-3` | **Combat Playback, VFX & Autopsy Truth Bundle:** (a) Scale `w.shield`/`sh.size` by `qi_base` in `_compute_ward_state()` (`fight_screen.gd:4544`) + honor `tal_ward` `until_w` + emit `ward_raise` on recast; (b) Distinguish `LK_DOWN` `"refused"` / `"window"` / `"down"` (`fight_playback.gd:414`) and `escape` `"fled"` / `"failed"` (`fight_screen.gd:5262`); (c) Wire dead Crit VFX/hit-stop (`meta["is_crit"]`), Evade VFX/SFX/callout, Fatigue floating numbers, live `tal:*` counters (`fight_screen.gd:11997`), and recurring `LK_MISS` holds (`fight_engine.hpp:6036`); (d) Fix Autopsy Side-B fatigue misattribution (`fight_playback.gd:494`) + dominant/mixed hold breakdown (`fight_screen.gd:7448`) + 1-click **"Set guard / reorder ▸"** jump (`CharacterWindow.open_tab("fight")`); (e) Default & persist `fight_auto_pace`, check `effective_playback_speed()` for hit-stop (`fight_screen.gd:3327`), trigger slowdowns only on Tier 3–4/crits/ward-breaks/Act shifts, and honor `max(cfg_quiet, _speed)`. |
| **T1-03** | `Game Feel` | `S` | Swarm `GP2-02` + Opus `P2-1, P2-2` | **Audio, Ascension Climax & Breakthrough Ceremony:** Wire all `54` silent `WindowRouter` actions (`audio_cue_router.gd`), route Ascension to unused `ascension_beyond_mortal_dust.ogg` (`map_screen.gd:9448`), fix failed/crit Alchemy audio (`success:false` fail cue + crit sting) and mismatched `equip`/`learn` cues, map all `8` `tk_asc_*` Ascension bosses to Celestial/Void-Gold palette+flipbook+SFX (`XS` immediate fallback), celebrate `minor_stage_up` (`+37%` leaps) with chime/VFX + 2-line toast, and replace dry `"Roll 73 vs 70%."` text + fire Golden Dao-Lotus from Map HUD breakthroughs. |
| **T1-04** | `Both` | `S` | Swarm `GP2-03` | **Wire Pre-Built `ItemCard`/`build_delta` + Fix Barter `1.00×` Bug:** Fix `mult_total → wtp_mult` (`barter_window.gd:1501, 2944`), include `EquipSlots.EXTRA` (`query_market.gd:1239`), and render **2-tier progressive disclosure** (2 compact inline pills on rows + full pre-built `ItemCardView.build_compare()` in detail pane/locked tooltip) across `AuctionHouse`, `BarterWindow`, and `RefiningWindow` Tab 2–3. |
| **T1-05** | `Both` | `S` | Swarm `GP2-04` + Codex `P2-05, P2-06` + Opus `P3-1` | **Seclusion Intervention Card, `ToastStack` Stagger, Preflight & Camera Polish:** Render localized `wake_detail` intervention cards (View / End / Continue) + pause/done SFX + throttled ripples + deduplicated multi-pause digest; stagger `ToastStack` deferred flushes (`0.25s`, tint warnings); guard `multi_begin` (`seal_phu_bao`) + 7 missing `_pass_season` verbs, fix Batch Brew `×5` spam (1 preflight + clear on Cancel) & suppress `<25%` `partial_season_lost` modals; emit structured `line_meta` for `is_quiet_season_result` (`turn_controller.gd:131`); smooth-glide map camera on arrival/teleport + `KEY_HOME` recenter. |
| **T1-06** | `Gameplay` | `S` | Swarm `GP2-05` + Codex `P1-06, P3-02` | **Buildcraft & Refining Broken-Promise Fixes:** Roll `masterwork_authored_art()` on Grade 2→3 `temper_elevate` (`refinery.gd:2798`) & upgrade 3→4, extend base-type art filtering beyond Staff `con` (`item_factory.gd:454`) to all 32 bases, purge dead `than_thuc_cost_pct` mods, badge 10 `not_run` Named Items, expose Đạo Đồ Capability #23 (*Thiêu Thọ Phá Cảnh* `burn_life` retry toggle with lifespan/combined-odds quote, `character_window.gd:2972`), and align `dan_doc` character sheet display with toxicity immunity (`game_query.gd:2480`). |
| **T1-07** | `Both` | `S–M` | Codex `P1-04` | **Unified Read-Only Breakthrough Attempt Quote:** Share one quote across Advisor, CharacterWindow, TribulationScreen, and execution incorporating selected pill, toggled talisman, affordable `Tĩnh Thất` fee/bonus, projected post-failure `tam_ma`/cultivation/vitality, conditional Qi deviation risk *after* failure, and lethal-threshold warning. |
| **T1-08** | `Both` | `S` | Swarm `GP2-08` (pt 1) + Codex `P1-03` | **Fix `corroborate_clue` & Evergreen Sign Bug:** Take `absf()` on `vassal_loyalty_penalty` (`evergreen_world_cycles.gd:891`); populate real NPC `attitude` in `people_at()` / contact DTO (`game_query.gd:276, 11057`) AND restrict `corroborate_clue` to `in_clue_reg` + `0.15`s cost + probabilistic reliability (`62–85%`, guaranteed at 2 local witnesses or 1 pinned friend/`ket_nghia`). |

---

### Tier 2 — Structural Gameplay & Living-World Elevations (`S–M` Each)

| ID | Tag | Effort | Source(s) | Polish Item & Verified Fix |
|---|---|---|---|---|
| **T2-01** | `Both` | `M` | Swarm `GP2-06` + Opus `P1-5` + Codex `P3-03, P3-04` | **Cure 236-Season `P_max` Lock, Margin Inversion & Market Legibility:** Re-weight NPC workshop shares across locally-available inputs, allow crafted inter-market flows, and shift sect-works `special` draw off solo `special1`; unify craft margins to *novice `0.80–0.95×` / master `1.05–1.25×`* (`1.35×` on shortages, T3–T4 bound forging remains a true sink); emit `shortage` world facts after `shortage_streak_seasons` feeding existing errand templates + Market `"Chronic shortage"` badge; add cover/shortage/price-bound tooltips (`query_economy.gd:1052`) and fix `"Awaiting first season"` yearly reset (`economy_window.gd:1812`). |
| **T2-02** | `Both` | `S–M` | Swarm `GP2-07` + Codex `P2-04, P2-08` | **War Room 2-Col Debounced UX, Partial-Fill Diagrams, Policy Clarity & Atomic Plan Apply:** Fix `placed_arts_count` partial-fill checks + persist per-diagram placements; move `FightPrepOverlay` to 2-column scroll-preserving `250ms`-debounced layout & route Sect Tournaments, Rule-28 Head Trials & Tribulations through it; rename `"Always (default)"` → `"Automatic"` and show innate/auto/diagram/user guard layers; fix Sustain Telemetry (`drain` wards + `feed` haste + guarded finishers) + add 1-click **"Watch Sample Spar"** (Pure-Arena default + zero-consume Prep toggle); make Đạo Đồ plan apply atomic with single rating refresh (`game_session.gd:8283`). |
| **T2-03** | `Both` | `S–M` | Opus `P1-4, P1-6` | **Long-Horizon Living-World Richness (NPC Trait Vitality & War Memory):** Fix gained-trait collapse into `"Grieving"` (permanent/`seed_fade_mult` authored traits, `renowned` for underdog duel winners, `grudge` for duel-death kin, `scarred` for war survivors, stop `grieving` evicting live traits); add per-pair `war_count[pair]` memory (`sect_politics.gd:2392-2431`), weariness exhaustion damping + cold-peace attitude drift, escalating goals (site → vassal), and numbered chronicle titles (*"Second Phượng–Thính War"*). |
| **T2-04** | `Both` | `M` | Swarm `GP2-09` + Opus `P3-3` + Codex `P2-09` | **Auction House Revival & Venue Feasibility Clarity:** Lower `house_reserve_mult` (`1.15 → 0.90`) to cure `~50%` unsold lots (plus show returning lower-reserve indicator); add `+15%/+30%` Jump Bids & Proxy Max Auto-Bid; wire all 10 venues' `specialty_categories`; render *Vật Hoa Thị* silk screens; add telegraphed `"Rival Spite Bid!"` (`<= 1.45×` liquid purse cap, resale-locked); and separate Travel ETA vs Admission/Embargo vs Remaining Window badges on Auctions & Tournaments (`economy_window.gd:2952-3169`). |
| **T2-05** | `Both` | `M` | Swarm `GP2-08` (pt 2), `GP2-11` | **Evergreen Payoffs, Strategic Lenses v2, `tong_chu` Steering & Wonders Un-Stall:** Wire `evergreen_defense_quest_region_*` bounties & `tournament_renown` payoffs + HUD/`AliveLayer` markers; upgrade all 3 Map Lenses (multi-state Diplo/War, severed trade links, dual Qi+Danger, legend/locale preservation, live `w_wars` markers); fix `tong_chu` `rank_stone_mult → 1.0`, add 1 Head-Only Wonder/`SectWorks` Pin + `<=1/yr` conserved treasury co-pay (`>=25%` floor); cap `<=1` unbuilt monument/sect + horizon guard (`great_projects_sim.gd:464`); replace Goods Dossier gross spread with Net Margin + `"Needed for My Crafts"` chip; add Sect Hegemony tab & deltas in `RankingsWindow` + CTAs in `NewsWindow`. |
| **T2-06** | `Both` | `M` | Swarm `GP2-10` + Codex `P2-07` | **Buildcraft Chase Completion & Dual-Furnace Preview:** Wire `focus_category` Way Attunement picker (`WayGlimpseModal`), wire/replace the 19 dead `K` Way capstones, extend `build_delta()` to Dao Ways & Side-Trees, add regional Set Rumor Tracking (`168/173` sets — no GPS), expand rolled affixes `10 → ~24` (below Named/Set peaks), and share `quote_attempt()`/`quote_batch()` in Dual-Furnace Alchemy confirmation (`abode_screen.gd:2474`). |
| **T2-07** | `Both` | `M` | Swarm `GP2-12, P1-8` + Opus `P2-3` | ***Giang Hồ* Social Payoffs, `Tĩnh Tâm` Meditation, Story Re-Hooking & *Hắc Thị* Shadow Desk:** Wire `dao_lu` Co-Reside, backlash-only `su_do` *Hộ Pháp* + conserved `Ties.errand()`, traveling `companion` + `Ties.p_help()`, regional `feud` ambushes (Ambush Preset, closing `0%` loan attitude-farm); add solo `Tĩnh Tâm Điều Tức` (`1`s, `0 tu_vi`, `-6..-10 tam_ma`) + Heart Demon event at `tam_ma >= 40`; mint `clan_id` in `_clan_family()`, fix `open_abode` foot-walk & `sect_economy.gd:529` `p_loc`, re-hook 25–40 stories off `on_arrive`/`on_talk`, and ship conserved *Hắc Thị* Shadow Desk (Late P1). |

---

### Tier 3 — P2/P3 Polish Backlog (After Tiers 1–2)

1. **Expanded `REGULAR_ART_GUARDS` (`Own Qi >= 25% Ward Reserve` / `>= 65%`) + Scrub-Bar Turning-Point Ticks & Sustain/Mitigation Autopsy Bars** (`S`, Swarm `P2-1`, 6–0 unanimous).
2. **Bespoke Art/VFX/SFX Pass for 8 Lv 110 `tk_asc_*` Ascension Bosses** (`M`, Swarm `P2-2`: 16 portraits, 8 flipbooks, 8 ElevenLabs SFX after Tier 1's `XS` fallback).
3. **Endgame Archetype & Companion Polish** (`S–M`, Swarm `P2-3`: 3–4 Thiên-tier Body manuals, mechanical Cluster Masteries, non-Fire Đạo Đồ conversions, Qi Belt pills, Cave Abode `Global vs Home` badges, `BeastsWindow` multi-beast share & art-stack matches).
4. **Estate QoL, Real Waypoint Travel Arcs & Living Era Depth** (`S–M`, Swarm `P2-4, P2-5`: Harvest & Replant, tooltip lock ring, Great Wonders Locate/ETA, waypoint travel arcs, lootable `_npc_ruin` abodes, monster-core beast feeding, strip `"LLM-invented"` text at `character_attributes.json:7`).
5. **Open Macro Note (Opus `P3-2` — Observation Only, No Rebalance Requested):** In 60-year headless `world_sim.gd`, Trúc Cơ drifts `+27%` (`844 → ~1,073`) and Kết Đan `+25–33%` (`220 → ~284`), while `world_sim.gd:527` hardcodes targets to Year-0 census (`50 NA / 4 HT`) vs the memory target (`~27 NA / ~3 HT`). Clarify which census target is authoritative before any future balance pass.
6. **Explicit Deferrals / Cuts (6–0 Council Consensus + Standing Rulings):** Mid-fight manual combat buttons (Rejected — preserves deterministic auto-replay & parity), Global Defensive Qi Reserve slider (Folded into per-art `art_guards`), Custom Sect Founding & 4X province/tax micro (Deferred/Rejected), Dedicated merchant-caravan careers (Rejected), Buffing `tan_tu` starting stats (Rejected — Ruling #4), GPS-exact Set tracking (Rejected), and ~625 non-capstone `not_run` Way minors (P3).

---

## 4. Swarm Council Debate Summary (Wave 2)

| Debate | Result | Key Consensus |
|---|---|---|
| **D1: Bug/Feel Sweep vs. Macro Loops** | **6–0 Unanimous** | Hybrid P0: Ship all `XS–S` live bug/feel fixes + `P_max` / Crafting Margin fix first; stage *Giang Hồ* social hooks to P1 and bespoke 8-boss Ascension art to P2 (with `XS` Celestial fallback in P0). |
| **D2: Crafting Margins & `Tâm Ma`** | **6–0 Unanimous** | Target novice `0.80–0.95×` / master `1.05–1.25×` across all 3 crafts (T3–T4 bound forging stays a net sink; rolled affixes stay below Named/Set peaks). Solo `Tĩnh Tâm` (`1`s, `0 tu_vi`, `-6..-10 tam_ma`) preserves instant pill demand. |
| **D3: `corroborate_clue`, Set Rumors & *Hắc Thị*** | **6–0 / 6–0 / 4–2** | Local-only probabilistic `corroborate_clue` (`0.15`s, 2-witness certainty cap); Set Rumors routed via regional discovery/Auctions/*Hắc Thị* (no GPS); *Hắc Thị* Shadow Desk = Late P1. |
| **D4: War Room, Qi Reserve & Preflight** | **6–0 (all 4)** | 2-col debounced War Room for climaxes; **dropped** global Qi Reserve slider (`#21` concession → folded into per-art guards); suppress `<25%` `partial_season_lost` modals; Watch Spar = Pure-Arena default + zero-consume Prep toggle. |
| **D5: World Reactivity Guardrails** | **6–0 Unanimous** | Backlash-only *Hộ Pháp* (`0%` odds drift), conserved `Ties.errand()`, `tong_chu` `rank_stone_mult → 1.0` + 1 Wonder Pin + `<=1/yr` conserved co-pay, and telegraphed `<=1.45×` liquid-purse `feud` spite-bids. |
| **D6: Onboarding & Gear UI Density** | **6–0 Unanimous** | `tong_mon` pre-selected New Game default (`tan_tu` stats untouched); 2-tier progressive disclosure (2 inline pills on rows, full `ItemCardView` in inspector/tooltip). |

---

## 5. What Already Feels Great Across All 3 Streams (Do Not Regress)

1. **Deterministic C++ Combat Structure & Dramatic Climax:** 60s quadratic fatigue deadline, KO hold before verdict, win/loss sting discipline, 6-voice combat SFX mixer with scrub silence, and smoothstep Auto-Pace math (`fight_playback.gd:170-195`).
2. **Expressive Pre-Committed Buildcraft:** 301 Ways, 8,066-node Đạo Đồ search/Plan-Apply/pre-commit `build_delta`/tiered node SFX, active-loadout `SideTree` + refunds, stable Plain-Row ordering, and Diagram guard preservation.
3. **Exact Macro Economic Conservation:** `MoneyLedger` holds `|gap|_max <= 2.8e-07`, money drift `-0.5%/yr`, and zero insolvencies over 240 seasons across multiple seeds.
4. **C¹ Soft-Knee Breakthrough Overflow & Continue-Mode Legacy:** Overflow mitigation preserves macro targets while rewarding every investment; Heir Estate Picker + Cave Abode escrow give generational play real authorship.
5. **Consequential Living-World Skeleton:** Rule-28 `tong_chu`, Elder/Head levers, Enforcement Hall, Evergreen World Cycles, and quiet-season toast mode provide a high-ceiling foundation that Tier 1–2 unlocks completely.

---

## 6. Full Source Reports & Dossiers

- **Swarm Council Synthesis:** [COUNCIL-SYNTHESIS.md](COUNCIL-SYNTHESIS.md)
  - [council-01-senior-designer.md](council-01-senior-designer.md) · [council-02-minmax-rpg.md](council-02-minmax-rpg.md) · [council-03-autobattler-card.md](council-03-autobattler-card.md) · [council-04-xianxia.md](council-04-xianxia.md) · [council-05-grand-strategy.md](council-05-grand-strategy.md) · [council-06-economy-sim.md](council-06-economy-sim.md)
- **Codex Astra 6.3 (High) Full Report:** [REVIEW-CODEX-ASTRA.md](REVIEW-CODEX-ASTRA.md)
- **Claude Opus 5.5 (High) Full Report:** [REVIEW-CLAUDE-OPUS.md](REVIEW-CLAUDE-OPUS.md)
