# Gameplay Polish Review — Council Member #3: Autobattler & Card Game Playtester

**Reviewer:** `@playtester-battler` (Autobattler & Deckbuilder Lens: *Slay the Spire / TFT / Backpack Battles / Mechabellum*)  
**Date:** 2026-12-13  
**Scope:** Combat core (`native/fight_core`), Formation Diagrams (`crafting_diagrams.json`, `diagrams.gd`, `FormationBoard`), art sequencing & sustain economy, Talismans / Phù Bảo / Combat Belt Pills, Spirit Beasts & Spirit Insects in combat, Fight Preparation, playback pacing, and post-fight diagnostics on live `HEAD`.

---

## 1. What Works Great as a Tactical Battler (Do Not Break)

1. **Deterministic C++17 Sustain-First Combat Core (`native/fight_core/src/fight_engine.hpp`, `assets/data/combat_engine.json`)**  
   The underlying combat math is genuinely special for an autobattler: a 1.0s pulse heartbeat (`K.pulse: 1.0`), logarithmic Linh Lực regeneration (`fight_engine.hpp:1626-1628`, `regen_base: 0.035`, `regen_k: 0.08`), 3-layer defence (Body / Ward / Soul), 60s+ quadratic Fatigue (`fatigue_start: 60.0`, `fatigue_pow: 2.0`), 668 authored arts (`combat_library.json`), 6,051 effect definitions (`combat_effects.json`), 34 distinct statuses, and 8 buff + 8 debuff elemental stack types. Because Linh Lực pays both offensive arts AND ward drain (`fight_engine.hpp:1639, 3411-3536`), fights naturally create genuine *Slay the Spire* mana-attrition arcs instead of 3-second stat checks.
2. **Formation Diagrams as a *Backpack Battles*-Style Loadout Graph (`assets/data/crafting_diagrams.json`, `src/gameplay/crafting/diagrams.gd`, `src/ui/formations/formation_board.gd`)**  
   Turning art slots into a geometric graph of 50 formations with `+`/`-`/`?` polarity nodes, **147 directed `feed` cooldown-reduction links** (`fight_engine.hpp:473-494`), **79 `adj` adjacency links**, Linh Lực reservation tradeoffs (`0.02..0.14`), and **Dual Presets** (Foreseen Laid 100% / Carried 70% vs Ambush/Blind 70%/50% at 0 Linh Thạch; `diagrams.gd:197-202, 781-840`) is a standout signature mechanic. The `FormationBoard` presentation with rosewood lacquer, Okabe-Ito colourblind shapes, hover-illuminated feed pills, and attached live `FightSlot` widgets is already high-craft.
3. **High-Agency Pre-Fight Consumable & Way-Prep Hooks (`src/ui/fight/fight_screen.gd:1483-2100`, `assets/data/combat_engine.json:885-1127`)**  
   Optional-by-default Prep Talismans, the **Phù Bảo Safety Latch** (`SAFE` default, cross-realm windup channel + blood-essence HP cost risk; `talismans.gd:3116-3171`), threshold-triggered **Combat Belt Pills** (`items_recipes.json`: 12 recipes across 4 clean triggers, consuming and adding Đan Độc *only* when triggered; `event_resolver.gd:1317-1335`), and **13 Way-specific R8 `PREP_CHOICES`** (`thien_vows`, `kiep_trials`, `vuc_rules`, `hoang_decree`, `thien_dao_law`, etc.) create an exciting pre-fight ritual.
4. **Tier-4 Live Combat Telegraphs (`src/ui/fight/fight_hud_telegraphs.gd`)**  
   Sprint 5's HUD telegraphs—calibrated HP/Qi threshold notches, shattering 1-HP Death-Refusal pips, 7-Star Dipper constellation, Empower reticles, Jade Composed Stillness halo + dual coexisting stances, Indigo Soul Integrity parallel track, and Ward-Intent glyphs (`CANOPY`, `REFLECT`, `RESERVE`, `DRAIN`, `CAST`)—dramatically elevate live combat readability.
5. **Synergy-Driven Companion Hooks (`assets/data/creatures_linh_thu.json`, `creatures_linh_trung.json`, `fighter_compiler.gd:2251-2700`)**  
   All 8 Beast Families and 8 Insect Species fire real buildcraft hooks on `hit_landed` (elemental buff/debuff stacks, Bleed, Qi Disruption, Mana Burn with `to_self` siphon, Body Shield, +10% Ward%), balanced by Swarm Load budgets, Natal/multi-beast diminishing returns (`[1.0, 0.75, 0.55]`), and F6 post-fight attrition (`combat_service.gd:113-138`).

---

## 2. Ranked Gameplay Polish Findings

### P0 — Critical Gameplay Friction / Broken Tactical Loops

#### P0-1: Fight Preparation Has Zero Opponent Scouting & Zero Loadout Counter-Building ("Blind Prep for Foreseen Fights")
- **Evidence:**
  - `src/gameplay/session/game_query.gd:5605-5653` (`fight_prep_context`): Passes `enemy_id` and `odds_preview`, but **zero enemy build information**—not even enemy name, realm, primary damage layers (Body/Qi/Soul), elements, resistances, wards, formation, or companions.
  - `src/ui/fight/fight_screen.gd:1624-1802` (`_rebuild_fight_prep_overlay`): Renders only Offense/Defense prep talismans, Phù Bảo Safety Latch, Combat Belt Pills, and R8 Dao Prep choices. There is **no opponent scouting strip**, **no Foreseen Formation switcher**, and **no Companion Active / Swarm Deploy toggle**—even though `fighter_compiler.gd:2272-2277` and `validate_fight_prep` (`2203-2247`) **already support `fight_prep.beast_active` and `fight_prep.deploy_overrides`**!
  - `src/ui/windows/character_window.gd:3919`: Locks the Formation Editor (`look_only = locked or bool(f.get("event_waiting", false))`) whenever an event is pending, so players cannot switch formations or re-slot arts before clicking a Foreseen combat option.
  - Contrast: `src/ui/windows/tribulation_screen.gd:1010-1050` already implements clean element badges and Body/Qi/Soul offense-share bars for Tribulation boss scouting.
- **Root Cause:** `FightPrepOverlay` was designed as a consumable confirmation modal rather than a *Mechabellum / TFT* counter-building war room. Showing a generic win-% pill (`58%`) without showing *what the enemy actually does* turns Prep Talisman / Belt Pill / R8 Dao Prep picks into blind guesses (e.g., should I load `Thanh Độc Đan` for debuffs, `Tĩnh Tâm Đan` for Soul, or `Tụ Khí Đan` for Qi burn?).
- **Concrete Polish Proposal:**
  1. Add a compact **Opponent Intel Strip** to `FightPrepOverlay` for Foreseen encounters (reusing `TribulationScreen`'s element badges + Body/Qi/Soul damage-share bar, plus Ward Intent tags, curse/DoT warning icon, and active companion icons—optionally scaled by Divine Sense gap vs foe).
  2. Wire the already-implemented `fight_prep.beast_active` and `fight_prep.deploy_overrides` controls (`fighter_compiler.gd:2272-2277`) plus a **1-click Foreseen Formation Preset selector** (choosing among known valid formations + Lay vs Carry toggle) directly into `FightPrepOverlay` so players can actively counter-build Foreseen rivals/bosses.
- **Effort:** M

#### P0-2: Broken Post-Fight Diagnostics — "Why Did I Lose?" Drops Fatigue, Shield Splits, Evades/Crits, Ward Drain, and Talisman Telemetry
- **Evidence:**
  - **Silent Talisman/Phù Bảo Telemetry Drop:** `src/ui/fight/fight_screen.gd:10680-10773` (`_render_talismans_used`) reads `_fight.get("talisman_usages")`, `_fight.get("talisman_non_fire_reasons")`, `_fight.get("phu_bao_charges_used")`, and `_fight.get("blood_essence_hp_paid")`. Yet `GameQuery.serialize_fight_view` (`src/gameplay/session/game_query.gd:5527-5542`) **never serializes any of those fields** from `r: FightResult`, nor `r.deciding_layer`, `r.a_end`/`r.b_end` (`fat`, `ward_paid`, `healed`, `spent`, `fired`), or `r.life_costs`! (`fight_view_from_snapshot` at `5562-5569` doesn't add them either.)
  - **Invisible Fatigue Deaths:** `native/fight_core/src/fight_engine.hpp:1700-1710` applies quadratic fatigue (`s.hp -= f; s.fat += f; note_dmg(s, 3);`) with **zero `log_row()` call**. When a 60s+ sustain duel ends to Fatigue, `FightLog` never records a fatigue damage row and `ResultOverlayBanner` cannot tell the player Fatigue killed them.
  - **Missing Combat Causality in `LK_HIT` & `HitBreakdown`:** `fight_engine.hpp:4029` logs only `{d_in, dealt, dfn.hp, dfn.qi, att.hp, att.qi}`—dropping `is_crit`, block, ward-shield soak, body-shield soak, and per-hit ward Qi drain. Consequently, `fight_screen.gd:7181-7189` prints *"Detailed ward and body shield splits are not recorded..."* on **every live hit**. Evades (`3680-3688`), Decoy/Untargetable avoids (`3635-3653`), and direct Heals (`2667-2719`) also emit **zero `log_row()` entries**.
  - **Underpowered Verdict Engine:** `src/ui/fight/fight_log.gd:247-310` (`FightLog.result`) only checks 4 coarse stats and only reports `qi_low` if you sat below your cheapest art's cost for `>= 50%` of the *entire* fight (`qi_low_share = 0.5`). If you fought evenly for 35s, went dry at 35s, and died at 48s (27% dry time), `FightLog.result()` **completely misses** that Linh Lực exhaustion lost you the duel (`s.dry_at_ms` isn't even exported in `fight_core.cpp:406-435`)!
- **Root Cause:** The C++ engine already computes high-value sustain counters (`fat`, `ward_paid`, `spent`, `healed`, `dry_at_ms`, `deciding_layer`, `talisman_non_fire_reasons`), but they get severed at the `FightCore -> GameQuery.serialize_fight_view -> FightLog.result` handoff.
- **Concrete Polish Proposal:**
  1. **Immediate Quick Win (XS):** Populate `talisman_usages`, `talisman_non_fire_reasons`, `phu_bao_charges_used`, `blood_essence_hp_paid`, `deciding_layer`, `life_costs`, and `a_end`/`b_end` summary dicts (plus exporting `dry_at_ms` from `fight_core.cpp:406-435`) in `GameQuery.serialize_fight_view`. This immediately brings `_render_talismans_used()` back to life.
  2. **Log Causality (S):** When `log_enabled == true`, emit `LK_FATIGUE` and `LK_EVADE` rows and append `{is_crit, ward_sh, body_sh, ward_drain}` to `LK_HIT` so `HitBreakdown` displays true defence splits on live fights.
  3. **Post-Fight Autopsy Scorecard (M):** Add a compact 2-tab view to `ResultOverlayBanner` (Tab 1: Verdict + smart causal bullets including "Went dry at XX.Xs", "Ward drain ate X% of Qi", "Fatigue dealt X"; Tab 2: Side-by-side **Damage by Art/Companion/Tick**, **Incoming by Layer/Type**, and **Linh Lực Budget [Spent vs Ward Drain vs Burned]**).
- **Effort:** M (XS for DTO fix + S–M for log rows & scorecard)

---

### P1 — High-Impact Gameplay Elevation

#### P1-1: Formation Editor Displays Unscaled Numbers (`formation_power_pct = 0.0`) & Allows Silent Phù Bảo Trap Placements
- **Evidence:**
  - `src/gameplay/session/game_query.gd:5673`: `diagram_view()` computes `var s_now: float = Diagrams.strength(gd, int(rec.get("grade", 0)), l_eff, 0.0)`—hardcoding `formation_power_pct = 0.0`, whereas actual combat (`src/gameplay/crafting/diagrams.gd:930, 1100`) scales every `+`/`?` node bonus and every `feed` arrow's seconds by `sheet.total("formation_power_pct")`. Dedicated Trận Pháp builds see artificially low numbers in the editor and on `FightScreen`!
  - `src/gameplay/crafting/diagrams.gd:580-585, 726-736`: Placing a **Phù Bảo** on any `+` node (`+damage_pct`, `+art_speed_pct`, `-art_cost_pct`) gives it **zero** bonus (`_set_phu_bao_mod` ONLY applies `-` drawbacks: `art_cost_pct > 0` increases `ready_cd`, `damage_pct < 0` cuts damage), and placing it on a `feed` node leaves `node_art[ni] == null`, silently breaking the feed link (`diagrams.gd:698`). Yet `character_window.gd` allows slotting Phù Bảo onto any node with zero warning.
- **Root Cause:** `diagram_view` lacks a `formation_power_pct` parameter, and the editor gives no live match/mismatch validation when placing arts or Phù Bảo onto nodes.
- **Concrete Polish Proposal:**
  1. Pass `sheet.total("formation_power_pct")` into `GameQuery.diagram_view()` everywhere it's built for a real character so WYSIWYG numbers match live combat 1:1.
  2. Add live **Node Match/Trap indicators** on `FormationBoard` in the editor: crisp jade check when an art activates a scoped `mod` or `adj_mod`, amber warning when an art misses a node's tag scope, when an `adj_mod` lacks its required neighbor tag, or when a Phù Bảo is placed on a `+`/feed node that ignores it.
- **Effort:** S

#### P1-2: Regular Combat Arts Lack Programmable Guards & Slot Priority — Causing Hardcoded C++ AI Patches Instead of Deckbuilder Agency
- **Evidence:**
  - `src/ui/windows/character_window.gd:4944-5035` (`_build_guard_inspector`): Condition guards can ONLY be edited for **slotted talismans** and **Phù Bảo**, not for the 668 regular combat arts or 12 Combat Belt Pills.
  - `native/fight_core/src/fight_engine.hpp:2821-2873`: Because players cannot set sequencing rules on their arts, the engine hardcodes 6 brittle art-specific AI exceptions in C++ (`coin-shot` <35% Qi hold, deferring rolled strikes within 1.5s of a payoff while Empower is active, `deep-lake-stance` / `marching-dirge` stance exit thresholds, `when-the-season-comes` / `bank-the-furnace` <=65% HP heal hold, `plant-the-stele` <=3 cap).
  - `fight_engine.hpp:2757-2952`: Ready arts execute strictly in slot index order `0..N-1`. On a Plain Row (no diagram), players have no way to reorder art priority to control same-timestamp execution or which art gets first claim on regenerating Linh Lực when near OOM.
- **Root Cause:** In a pure autobattler (no mid-fight buttons), **pre-fight conditional programming** (*FFXII* Gambits / *Unicorn Overlord* Tactics) is the single highest-leverage source of player skill expression. Right now only talismans and 24 fixed diagram `?` nodes expose it.
- **Concrete Polish Proposal:**
  1. Allow **1 lightweight tactical Guard/Gambit per slotted art** (drawn from the engine's existing `EffectRunner::holds` guard vocabulary, e.g.: *Always*, *Hold until HP ≤ 50%/70%*, *Hold until Qi ≥ 35%/50%*, *Hold until Foe has ≥ N Debuffs/Curses*, *Hold until Empower Ready*, *Opening Only*)—gated or expanded cleanly by `max_guards_per_art` (`game_query.gd:5070` already exists!).
  2. Allow **slot priority reordering** on Plain Row so players can decide whether their Ward/Heal/Cleanse or their Finisher gets priority on the same pulse or low-Qi recovery.
  3. Let players set a **Qi Reserve Floor** toggle (e.g., *Reserve 20% Qi for Defensive/Cleanse arts*) to prevent cheap filler arts from starving a crucial heal or ward recast.
- **Effort:** M

#### P1-3: Formation Diagram Puzzle Depth Is Narrower Than 50 Diagrams Suggest (3 Mod Keys, 72% Drawback-Free, Topology-Blind Auto-Fit)
- **Evidence:**
  - `assets/data/crafting_diagrams.json` + `src/gameplay/crafting/diagrams.gd:712-724`: Across all **50 diagrams (234 nodes)**, `_set_mod` supports **only 3 modifier keys**: `damage_pct` (90 nodes), `art_speed_pct` (75), and `art_cost_pct` (45). Zero nodes affect stack generation, status duration, crit, healing, ward efficiency, or Composed/Pressing synergy.
  - `crafting_diagrams.json`: **36 of 50 diagrams (72%) have zero `-` drawback nodes**, **31 of 50 (62%) have zero `?` gate nodes**, and **28 of 50 (56%) have zero `adj` links**. Many diagrams therefore play as flat stat multipliers + feed arrows rather than juicy *Backpack Battles* spatial tradeoffs.
  - Several diagram scope/adjacency tags barely exist in the 668-art pool (`bulwark`: 3 arts across `tho_bich` and `kim_cuong`; `spear`: 9 arts on `pha_quan`; `summon`: 10 arts—yet `van_thu` demands `summon` on 6 nodes!).
  - `src/gameplay/crafting/diagrams.gd:264-488` (`_build_plan`, `place`, `choose`): Both NPC diagram selection (`choose`) and player auto-placement (`set_diagram_preset`, `game_session.gd:6274`) **completely ignore `adj_mod` neighbor tag pairs and `feed` cooldown direction**, and skip every negative node (`sc <= 0.0` at `diagrams.gd:279`)—leaving `-` nodes empty instead of slotting 0-cost/utility/talisman arts there!
- **Root Cause:** Restricting diagram nodes to 3 numeric keys and greedy tag-only placement keeps the puzzle surface shallower than the 50-diagram art/figure catalogue promises.
- **Concrete Polish Proposal:**
  1. **Topology-Aware `Diagrams.place()` (S):** Score `adj_mod` neighbor synergies, match fast-CD arts onto `feed` sources and high-CD/payoff arts onto `feed` targets, and slot 0-cost/defensive arts onto `-` cost nodes. Improves both NPC build competence and player onboarding ("Auto-Fit" becomes a genuine teacher).
  2. **Expand Node Vocabulary (M):** Add 4–5 engine-native node keys to `_set_mod` (`stack_grant`, `status_dur_pct`, `crit_chance_pct`, `heal_pct`, `opening_haste_pct`) and audit/broaden dead scope tags (`bulwark`, `spear`, `summon`) or allow multi-tag OR scopes so Grade 2–4 formations unlock true archetype-bending puzzles.
  3. **Diagram Inscribing / Tuning (L, optional):** Let Trận Pháp crafters customize 1 node or reverse 1 feed arrow on a mastered diagram at the Abode (`source: "crafted"` is already in the `diagrams.gd:9` schema comment!), turning diagrams into a living endgame crafting sink.
- **Effort:** M (S for smart placement, M for expanded node keys, L for crafting/tuning)

#### P1-4: Opening Dead-Air & Silent OOM Stalls Dampen 30–60s Fight Pacing
- **Evidence:**
  - `native/fight_core/src/fight_engine.hpp:5800-5826`: At `t = 0`, every art starts on full CD except the single fastest non-escape art (`* 0.45`, floored at `0.5s`). Across all 668 arts (`combat_library.json`), median CD is `5.0s` (`381/668` are `>= 4.5s`). During opening gaps and mid-fight cooldown/OOM troughs, fights fall back to repetitive `1.0s` `basic` hits (`fight_engine.hpp:3258-3264`).
  - `fight_engine.hpp:3475`: When a fighter cannot afford an art's Linh Lực cost, `pay()` returns `false` and `act()` silently `continue`s with **zero log row and zero visual state on the `FightSlot`**. During sustain battles (especially 35s–65s when both fighters hover near OOM waiting on `3.5%/s` base regen), players see fully charged art slots sitting idle without knowing whether they are **OOM**, **Guard-held**, **Silenced**, or on **Soul Lockout**.
- **Root Cause:** Because *Sustain is King* (30–60s fights, Linh Lực as the true life bar), the moment a cultivator runs dry IS the dramatic climax—yet the screen doesn't telegraph *why* slots stall or compress pure basic-attack filler.
- **Concrete Polish Proposal:**
  1. Add **live Slot-Hold Badges** on `FightSlot` when off-cooldown (`charge >= 1.0`) but stalled: blue empty-droplet (`Need Qi`), padlock (`Guard`), chains (`Silenced/Held`), or purple seal (`Soul Lockout`).
  2. Fire clear **Act-Transition Callout Ribbons** on `DuelScrollPanel` for *"Linh Lực Exhausted!"* (first crossing `< 5%` Qi), *"Ward Broken!"*, and *"Fatigue Sets In (60s)!"* so the 30–60s sustain arc reads with unmistakable 3-act tension.
  3. Add an optional **"Auto-Pace" toggle** next to `1× / 2× / 4×` on the Playback Strip that runs `1×` during arts, crits, triggers, and climaxes while smoothly gliding `2.5×` over pure basic-attack dead-air pulses.
- **Effort:** S

---

### P2 — Medium-Impact Polish & Depth

#### P2-1: Talisman Catalogue Has Glaring Elemental & Archetype Blind Spots (Only 3 Slotted + 5 Prep Talismans)
- **Evidence:**
  - `assets/data/crafting_talismans.json` defines only **12 talismans total** (`3` `slotted_combat`: Fireball, Diamond-Body Shield, Clear-Mind Cleanse; `5` `fight_prep`; `3` `world_utility`; `1` `breakthrough`).
  - **Offense Prep** only buffs **Fire** (`liet_hoa_phu`), **Metal** (`canh_kim_phu`), and **DoT/over_time** (`doc_sat_phu`). Water, Ice, direct Wood, Earth, Thunder, Wind, Light, Dark, Chaos, and Soul builds have **zero matching Offense Prep talisman**.
  - **Defense Prep** only buffs **Body** (`thiet_cot_phu`) and **Shield Wards** (`huyen_thuan_phu`, disabled unless a shield-payload ward is equipped at `fight_screen.gd:1819`). Drain/Reserved/Reflect Ward builds and Soul-defense builds have **zero matching Defense Prep talisman**.
  - Because `map_screen.gd:5099` bypasses `FightPrepOverlay` when a player holds zero usable prep items, non-Fire/Metal/DoT/Body builds barely experience Fight Preparation at all until they brew Combat Belt Pills.
- **Root Cause:** The initial 12-talisman roster was scoped as a vertical slice, leaving >60% of elemental and defensive archetypes without counter-building talismans.
- **Concrete Polish Proposal:**
  1. Add **4–6 high-utility counter-building Prep Talismans** (e.g., *Elemental Ward Prep* for Drain/Reserved ward efficiency, *Soul-Anchor Prep* for Soul Res + anti-Tâm Ma, *Spirit-Surge Prep* for generic Qi/Elemental offense or Water/Ice/Thunder/Wind coverage, and *Anti-Curse / Status-Resist Prep*).
  2. Allow **Belt Pill Trigger Threshold tuning** (`25% / 40% / 55%` presets) inside `FightPrepOverlay` for the 12 `combat_belt` pills (`items_recipes.json`) so players can tune heal/qi/cleanse timing per matchup (e.g., popping `Tĩnh Tâm Đan` early at 70% vs a Soul assassin vs late at 40% in a sustain duel).
- **Effort:** S–M

#### P2-2: Companions Act as Passive Auto-Turrets Without Tactical Posture or Fight-Prep Attrition Controls
- **Evidence:**
  - `native/fight_core/src/fight_engine.hpp:3308-3319`: Companions fire fixed-CD `hit()` calls with zero Linh Lực interaction, zero guards, zero Formation Diagram interplay, and zero combat stances/postures.
  - `src/gameplay/combat/fight/combat_service.gd:113-138`: Post-fight F6 attrition can inflict up to **60% insect colony loss** and **90% beast injury** on narrow wins or losses, yet players **cannot toggle a beast inactive or dial down insect `deploy_count` in `FightPrepOverlay`** (despite `fighter_compiler.gd:2272-2277` already implementing `beast_active` and `deploy_overrides`!).
  - `src/ui/fight/fight_log.gd:72-73`: Companion hits are segregated out of the `"damage"` filter group and their inline hook procs (e.g. `seal_aquatic` +10% Ward, `thon_linh` Qi Siphon) are not attributed back to the companion in any summary readout.
- **Root Cause:** Companion combat hooks exist under the hood (`creatures_linh_thu.json`, `creatures_linh_trung.json`), but the tactical risk/reward dial ("do I risk my prized Frost-Silk swarm on this tough boss?") isn't surfaced at Fight Prep or summarized post-fight.
- **Concrete Polish Proposal:**
  1. Expose `beast_active` checkboxes and insect `deploy_count` sliders in `FightPrepOverlay` with a live **F6 Attrition Risk preview** ("At risk on Narrow Win/Loss: ~X% colony / ~Y% injury").
  2. Add **2–3 lightweight Companion Postures** (*Strike*, *Support/Hook-Focus*, *Guard/Intercept* leveraging `companion_sink` in `fight_engine.hpp:3764`) selectable per beast/colony so companions feel like active tactical units.
- **Effort:** M

#### P2-3: Upgrading a Formation Diagram Can Silently Brick Both Active Presets Back to Plain Row
- **Evidence:**
  - `assets/data/crafting_diagrams.json` vs `combat_library.json` (`slots_by_realm: [3, 4, 5, 6, 7]`): **8 of 50 diagrams** unlock more nodes at higher levels than `slots_by_realm[realm_min]` (`truong_xa`, `tam_tai`, `ba_hoa` at R0 [4 > 3]; `lien_hoa`, `pha_quan` at R1 [5 > 4]; `that_tinh` [7 > 5], `cuu_cung` [9 > 5] at R2; `bat_quai` [8 > 6] at R3).
  - `src/gameplay/session/game_session.gd:6316-6365`: `diagram_raise_check()` checks Trận Pháp skill cap, home location, and Linh Thạch—**never `open_count(rec, target) <= slot_count`**. So `raise_diagram()` burns Linh Thạch and bumps the active Foreseen & Ambush presets' level.
  - `src/gameplay/crafting/diagrams.gd:244-246, 904-914`: `can_set()` hard-rejects any diagram where `open_count(diagram, l_eff) > slot_count`! On the very next fight, **both presets silently fail validation and fall back to Plain Row!**
- **Root Cause:** Treating `open_count > slot_count` as an illegal diagram rather than allowing partial occupancy—even though `Diagrams.apply()` (`diagrams.gd:554, 612`) ALREADY handles empty nodes cleanly as inert!
- **Concrete Polish Proposal:**
  1. **Change `can_set()` (`diagrams.gd:244-246`)** to validate `placed_arts_count <= slot_count` instead of `open_count <= slot_count`. Letting a 5-slot Core Formation cultivator choose *which 5 of 7–9 open nodes* (and which feed paths!) to occupy in `that_tinh` or `cuu_cung` eliminates an accidental self-brick bug **and** creates a rich *Backpack Battles* partial-fill optimization puzzle!
  2. Show the newly unlocked node/link and new lay-fuel cost in `RaiseFormation` tooltip before spending Linh Thạch.
- **Effort:** XS

---

### P3 — Nice-to-Have / High-Craft Polish

#### P3-1: Zero-Friction "Tweak & Re-Spar" Build Sandbox (Using Native `run_pairs_batch`)
- **Evidence:** `src/ui/greybox/map_screen.gd:4424-4435` (`_open_practice_fight`) runs a single fixed seed (`game_query.gd:5253`) and `FightScreen` only exits back to the map (`fight_screen.gd:6319`). Testing a single formation swap takes 6+ clicks and always replays the same RNG seed.
- **Concrete Polish Proposal:** On Practice Fight results, add a **"Quick-Tweak & Re-Spar"** drawer (swap formation placement / belt pill / guards in place) plus a **"Sim 20x Win%"** button backed by the already-threaded native `FightCore.run_pairs_batch` (`fight_core.cpp:723`). Gives *Mechabellum / Path of Building* build-lab joy in seconds.
- **Effort:** M

#### P3-2: Bounded Mid-Fight Agency — Keep Core Combat Pure Autobattler, Test Only Optional "Crisis Seals" If Demanded
- **Evidence:** `fight_screen.gd:10-11` establishes pure pre-simulated replay (*"The outcome is fixed before playback"*), which underpins accurate Foreseen odds (`Advisor`), Tribulation multi-wave resolution, and the 5,000-NPC Power Ranking engine (`run_panels_batch`).
- **Concrete Polish Proposal:** Do **not** bolt real-time manual casting onto core arts—it would break odds previews, turn 200+ fights per life into repetitive babysitting, and dilute the game's PoE-buildcraft + Formation-puzzle identity. Instead, invest 90% of agency polish into **Pre-Fight Scouting + Programmable Art Guards + Formation Topology + Fight-Prep Counter-Building** (P0-1, P1-2, P1-3). Only if playtesting still feels too passive in marquee boss/tribulation duels, consider 1 optional **"Commander Seal"** mid-fight override (manual trigger for Phù Bảo / Escape / Belt Pill with an Auto default)—see Debate Question #1 below.
- **Effort:** L (if interactive) vs M (for pre-fight Gambits + Scouting)

---

## 3. Debate Questions for Wave 2 Council Moderation

1. **Mid-Fight Agency vs. Deeper Pre-Fight Autobattler Craft:**  
   Should *Ten Thousand Daos* stay 100% pure pre-simulated autobattler (investing heavily in **Pre-Fight Opponent Scouting**, **Programmable Art Guards/Gambits**, **Slot Priority**, and **Formation Topology**) to preserve odds-preview integrity and *Path of Exile / Mechabellum* buildcraft purity—OR does a marquee duel (rivals, Heavenly Tribulation) need 1–2 live mid-fight manual interventions (e.g., triggering Phù Bảo, Escape, or a Stance Shift on reaction)? Where does `@playtester-xianxia` vs `@senior-designer` vs `@playtester-rpg` land on the "tactician watching their formation execute" vs "cultivator reacting in the heat of battle" fantasy?
2. **Formation Diagrams — Static Taught Relics vs. Customizable Endgame Loadout Puzzle:**  
   Right now all 50 diagrams are static taught blueprints using only 3 mod keys (`damage_pct`, `art_speed_pct`, `art_cost_pct`), 72% have zero drawback nodes, and `open_count > slot_count` locks you out. Should we (a) keep the 50 diagrams strictly authored/taught while expanding node mod variety + allowing partial-fill occupancy (`P2-3`), OR (b) also allow Trận Pháp crafters to **inscribe/customize nodes & feed directions** (turning formations into a true *Backpack Battles* crafting endgame alongside Refining/Alchemy)?
3. **Fixing 30–60s Fight Dead-Air Without Violating "Sustain Is King":**  
   Standing Ruling #3 locks in 30–60s sustain duels with 60s+ fatigue. When both sides run low on Linh Lực or sit on 5s+ art cooldowns, watching 1.0s basic attacks can feel flat. Which solves this better for player feel: **(a) Presentation & Readability** (live Slot-Hold OOM/Guard badges, Act-transition ribbons for Qi Exhausted / Fatigue, plus an "Auto-Pace" playback toggle that glides 2.5× through basic-attack lulls), OR **(b) Mechanical Pacing** (e.g., giving basic attacks elemental/rhythm flavor or minor Qi-recovery interaction while preserving the 30–60s duration target)?
