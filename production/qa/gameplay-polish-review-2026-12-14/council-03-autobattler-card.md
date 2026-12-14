# Gameplay Polish Council Audit — Autobattler & Card/Deckbuilder Combat (`@playtester-battler`)

**Date:** 2026-12-14 (Fresh Post-Dec-13 Live `HEAD` Audit)  
**Lens:** Autobattler (*Mechabellum*, *Backpack Battles*, *TFT*, *Unicorn Overlord*) & Card-Game / Deckbuilder Combat Gameplay + Moment-to-Moment Game Feel  
**Standing User Rulings Observed:** Pure deterministic auto-replay (NO manual mid-fight buttons); sustain is king (30–60s fights, 60s+ quadratic fatigue, Linh Lực as true life bar); NO spatial positioning; NO multi-fighter combat; NO terrain/weather combat conditions; slightly OP builds OK; hold macro targets (`0.70/0.70/0.30/0.20`).

---

## Executive Summary

Waves A–C shipped an impressive foundation on `HEAD`: C++ `FightCore` now emits `LK_FATIGUE`, `LK_EVADE`, `LK_RHYTHM`, `LK_MISS`, `dry_at_ms`, and `LK_HIT` `{is_crit, ward_sh, body_sh, ward_drain}`; `FightScreen` gained a Foreseen War Room (`FightPrepOverlay`), 2-Tab Autopsy Scorecard, Act-Transition Ribbons, Slot-Hold badges, and Auto-Pace; `CharacterWindow` gained Sustain & Cap Telemetry, Regular-Art Guards, Plain-Row priority, and a 24-Fight Reference Benchmark.

**However, live `HEAD` inspection reveals three critical wiring bugs that actively break combat game-feel and tactical readability right now**, plus several high-ROI War Room, Auto-Pace, Formation, and Learning-Loop gaps:
1. **Every Shield Ward visually "shatters" on Hit #1** (`fight_screen.gd:4544, 4564` omits the `qi_base` multiplier used in `fight_engine.hpp:4845` and `fight_hud_telegraphs.gd:1187`).
2. **Critical Hit VFX/hit-stop/shake is 100% dead code** (`fight_screen.gd` never passes `is_crit` to `FightVfxLayer.play_art()`), **Evades have zero live VFX/SFX/callout**, and **Fatigue ticks emit zero floating damage numbers or visual pulses**.
3. **Live Talisman counters never decrement** (`fight_screen.gd:11997` checks nonexistent row kind `"talisman"`), and **Slot-Hold badges vanish permanently after an art casts once** (`fight_engine.hpp:6036` only logs `LK_MISS` on `cnt == 1`).
4. **Partial-fill Formation upgrades are still blocked in the War Room & Formation Editor** (`game_query.gd:6607, 7099`, `game_session.gd:6695`, `character_window.gd:4144`), and **swapping Foreseen diagrams in the War Room permanently wipes your previous custom node placement**.

---

## P0 — Critical Live Combat Feel & Telemetry Regressions

### [P0-1] Shield Ward Unit Mismatch Shatters Every Shield Ward on Hit #1 (`Both` · Effort: `S`)
- **Verified Evidence:**
  - `native/fight_core/src/fight_engine.hpp:4841-4845`: `bar.def.size = w.shield; bar.left = w.shield * s.qi_base;` — `w.shield` and `sh.size` serialized into `info["wards"]` / `info["shields"]` (`src/gameplay/session/game_query.gd:5752, 5758`) are **fractions of `qi_base`** (e.g., `0.25–0.45`), whereas `LK_HIT` `ward_sh` is in **absolute damage units** (e.g., `15–400`).
  - `src/ui/fight/fight_hud_telegraphs.gd:1186-1196` (`derive_act_transitions`) explicitly converts fractional shields: `if raw_w_sh > 0.0 and raw_w_sh <= 5.0 and qi_base > 0.0: raw_w_sh *= qi_base`.
  - **Bug:** `src/ui/fight/fight_screen.gd:4544, 4564` (`_compute_ward_state`) NEVER multiplies `w.shield` or `sh.size` by `qi_base`! It seeds `max = 0.30, cur = 0.30`. On the very first incoming hit (`ward_sh = 15.0`), `drain_stack(15.0)` (`L4594-4609`) zeroes the shield immediately.
  - **Consequence:** On Hit #1, the Ward Mandala vanishes, and `_dispatch_ward_soak_from_hit()` (`L5383-5390`) fires `trigger_ward_shatter`, 90 ms hit-stop, shatter SFX, `"WARD SHATTERED!"` callout, and the `"WARD BROKEN"` Act Ribbon when 90%+ of the ward is still intact — and every real subsequent absorb has zero mandala visual.
  - **Secondary gaps in `_compute_ward_state()`:** `tal_ward` (`L4619-4655`) never expires at `until_w` (`vals[1]`), and recast `model == "shield"` wards (`fight_engine.hpp:4829-4851`) emit no `ward_raise` row, so recast barriers never visually reappear.
- **Concrete Polish Proposal:**
  1. (`XS`) Mirror `fight_hud_telegraphs.gd:1180-1196`'s `qi_base` scaling inside `fight_screen.gd:_compute_ward_state()` (`L4535-4590`) and respect `tal_ward` `until_w` expiry (`vals[1] <= _t`).
  2. (`S`) When `log_enabled == true`, emit `LK_WARD_RAISE` (on cast-shield refresh at `fight_engine.hpp:4849`) and `LK_WARD_BREAK` (when a ward shield bar hits `<= 0`) so Ward Mandala fill ratios and shatter drama match engine truth 1:1.

### [P0-2] Crit VFX/Hit-Stop/Shake Is Dead Code, Evades Have Zero Feel, and Fatigue Has Zero Floating Numbers (`Game Feel` · Effort: `S`)
- **Verified Evidence:**
  - **Dead Crit Feel:** `src/ui/fight/fight_vfx_layer.gd:1496, 4263-4264, 4333, 4735` already implements `is_crit` hit-stop (`24 ms`), micro-shake (`1.8 px`), and impact flash (`should_flash = tier >= 1 or is_crit`). However, `src/ui/fight/fight_screen.gd:4847-4895` (`_build_art_vfx_meta`) NEVER sets `meta["is_crit"]`; `L5122-5137` dispatches `play_art()` on `"art"` without peeking same-instant `"hit"` rows for `is_crit` (unlike `_art_absorbed_by_ward_at()` on `L5130`); and `L5180-5192` constructs `basic_meta` without copying `r.get("is_crit", false)`. Also, colourblind floating crits (`L9049-9077`) lose their gold tint and lack any `"!"` / crit symbol.
  - **Invisible Evades:** C++ logs `LK_EVADE` (`"evade"`, `"decoy"`, `"untargetable"`) at `fight_engine.hpp:3703, 3714, 3760`, yet `_dispatch_forward_vfx_sfx()` (`fight_screen.gd:5100-5312`) has **zero `"evade"` case**! Dodged/decoyed strikes simply evaporate with zero callout, zero ghost-step VFX, and zero whoosh SFX.
  - **Silent Fatigue Kills:** Floating numbers (`fight_screen.gd:8934`) only process `["hit", "tick", "soul", "reflect", "return", "defend"]` — **`"fatigue"` is missing!** And `L5307-5311` only fires the initial `fatigue_onset` ribbon on the first tick, with zero per-tick fatigue VFX or escalating tension sound as 60s+ quadratic damage chunks HP.
- **Concrete Polish Proposal:**
  1. Pass `is_crit` from same-instant `"hit"` rows (and on `basic_meta`) into `_vfx_layer.play_art()` + add a subtle crit chime in `CombatSfxMixer` and a crisp `"!"` / diamond marker on crit floating numbers (colourblind-safe).
  2. Add `"evade"` to `_dispatch_forward_vfx_sfx()`: portrait sidestep ghost/shimmer + `"EVADE"` / `"DECOY"` / `"UNTARGETABLE"` state callout + `wind_gust` light whoosh SFX.
  3. Add `"fatigue"` to `fight_screen.gd:8934` (crimson-ash floating damage popups targeted to `r.side`) + a subtle crimson screen-edge pressure pulse when `t >= 60s` and fatigue is ticking.

### [P0-3] Live Talisman Counters Freeze at Full Stock & Slot-Hold Badges Vanish After First Cast (`Both` · Effort: `S`)
- **Verified Evidence:**
  - **Frozen Talisman Counters:** `src/ui/fight/fight_screen.gd:11996-12011` (`_render_talisman_tiles`) scans `_state.log` for `kind == "talisman"`. Neither `FightCore` (`native/fight_core/src/fight_core.cpp:362-366`) nor `FightLogRow.Kind` (`src/gameplay/combat/fight/fight_log_row.gd:5-34`) has a `"talisman"` row kind! Combat talismans log as `kind == "art"` with `art == "tal:<tpl>:t<tier>"` (`src/gameplay/combat/fight/fighter_compiler.gd:2335`) or `kind == "tal_ward"`. Thus `fired_counts` is always `{}` and live `×3` badges never decrement or dim on exhaustion.
  - **One-Shot Slot-Hold Badges:** `native/fight_core/src/fight_engine.hpp:6026-6043` (`record_art_miss`) only emits `LK_MISS` when `cnt == 1` per `(art_id, reason)`. Because `src/ui/fight/fight_playback.gd:300` clears `art_holds[art]` whenever `kind == "art"` fires, once an art fires even once after an early hold, every subsequent `guard`, `silenced`, `soul_locked`, `held_rest`, or `ai_guard` hold on that art is **permanently invisible** on the slot for the rest of the 30–60s fight (only OOM falls back to client-side `not slot.affordable` at `fight_screen.gd:5595`). Conversely, a `silenced` badge lingers up to 3.5s (`L5593`) after silence wears off.
- **Concrete Polish Proposal:**
  1. (`XS`) Match `kind == "art"` with `art.begins_with("tal:" + tmpl + ":")` and `kind == "tal_ward"` in `fight_screen.gd:11996-12011`.
  2. (`S`) Track per-slot `last_miss_reason` in `fc::Side` (reset when the art fires or when `t >= ready` without missing) and emit `LK_MISS` on **state transitions** (capped at e.g. 6 transitions/art to keep logs tiny), so Slot-Hold badges stay live and honest through Acts II & III.

---

## P1 — High-Impact Gameplay & Game-Feel Polish

### [P1-1] Partial-Fill Diagrams Still Blocked in War Room & Editor + War Room Preset Swap Wipes Custom Placements (`Gameplay` · Effort: `S`)
- **Verified Evidence:**
  - Data audit of `assets/data/crafting_diagrams.json` confirms 8/50 diagrams (`truong_xa`, `tam_tai`, `that_tinh`, `bat_quai`, `ba_hoa`, `lien_hoa`, `pha_quan`, `cuu_cung`) grow to `open_nodes > realm_min base slots`.
  - Although `Diagrams.can_set()` (`src/gameplay/crafting/diagrams.gd:283-303`) accepts `placed_arts_count`, **both `GameQuery` callers omit it**: `src/gameplay/session/game_query.gd:6607` (`_fight_prep_formation_presets`) and `L7099` (Formation Editor `known`), plus `src/gameplay/session/game_session.gd:6695` (`set_diagram_preset` passes `-1` when switching to a different diagram!).
  - `src/ui/windows/character_window.gd:4144-4154, 4190-4200` STILL emits a scary amber warning `"Foreseen/Ambush preset invalid: needs X slots, you have Y"` directly above the new `FormationPartialFillPill` (`L4439`) saying `"empty open nodes stay inert"`.
  - **Custom Placement Loss:** `player.known_diagrams` only stores `{"id", "level"}` (`game_session.gd:6732`). Swapping Foreseen from your custom-tuned Diagram A to Diagram B in the War Room (`game_session.gd:6690-6694`) and back **permanently destroys Diagram A's custom placement**, replacing it with greedy auto-placement (`Diagrams.place()`).
- **Concrete Polish Proposal:**
  1. (`XS`) Pass `placed_arts_count` (using current/saved placement or `mini(open_n, pool_size)`) at `game_query.gd:6607, 7099` and `game_session.gd:6695`, and change `character_window.gd:4144, 4190` to check `placed_count > slots_cap`.
  2. (`S`) Store per-diagram `placement` on `known_diagrams` (or `interaction_flags["diagram_placements"][id]`) whenever the player edits a diagram, so War Room 1-click diagram swapping preserves every custom *Backpack Battles* layout!

### [P1-2] War Room Prep Friction: Scroll Resets to Top on Every Click, Full Async Lockout Per Toggle, & Narrow 9-Section Tunnel (`Both` · Effort: `S–M`)
- **Verified Evidence:**
  - `src/ui/fight/fight_screen.gd:1723-1758` (`_rebuild_fight_prep_overlay`) fits **9 stacked sections** (Intel, Odds, Formation Presets, Companions & Swarms, Offense Prep, Defense Prep, Phù Bảo Latch, Combat Belt Pills, Dao Prep) into a `minf(560.0, ...)` vertical `ScrollContainer`.
  - Every single toggle (`L1847, 1989, 2048, 2189, 2223, 2795, 2871, 2951`) calls `_W.clear(_prep_overlay)` and instantiates a fresh `ScrollContainer.new()` with **zero `scroll_vertical` preservation** — snapping the scroll bar back to `0` on every Swarm `+`, Belt Pill `+`, or Dao Prep click!
  - `src/ui/greybox/map_screen.gd:5794-5853` wraps every single click in an async `_job.start(...)` + `_fight.set_fight_prep_busy(true)`, locking all War Room buttons and triggering a full odds simulation on each individual click.
- **Concrete Polish Proposal:**
  1. (`XS`) Capture `prev_scroll_v = old_scroll.scroll_vertical` before `_W.clear(_prep_overlay)` and restore it deferred after layout.
  2. (`S`) Widen `FightPrepOverlay` at desktop widths (`>= 1080px`) into a clean **2-column War Room** (Left: Opponent Intel + Live Odds + Formation Presets + Companions/Swarms; Right: Prep Talismans + Phù Bảo Latch + Combat Belt Pills + Dao Prep) so tactical prep requires zero scrolling.
  3. (`S`) Debounce `_request_prep_action_odds_preview` (`250 ms`) and keep non-conflicting prep toggles interactive while the Odds pill shows `"Recalculating..."`, only disabling `Begin Fight` while a mutation commits.

### [P1-3] Sustain Telemetry Omits Drain Wards & Feed Haste + Benchmark Lacks 1-Click "Watch Sample Spar" (`Gameplay` · Effort: `S`)
- **Verified Evidence:**
  - `src/gameplay/session/game_query.gd:9404-9436` (`combat_sustain_telemetry`):
    - `ward_qi_burn_s` (`L9428-9432`) ONLY counts cast wards (`w.cost > 0 and w.cooldown > 0`), **omitting `model == "drain"` extra wards (`w.drain`)** and main-ward hit-drain estimates — causing Drain-Ward builds to falsely report `"Sustainable Qi"`.
    - `art_qi_burn_s` (`L9404-9416`) ignores `prof.feeds` cooldown acceleration (under-reporting burn on feed-chain builds) and treats guarded emergency/finisher arts (`Own HP <= 50%`, `Foe HP <= 35%`) as burning on cooldown from `t = 0` (falsely warning `"Dry at ~20s"`).
  - `src/ui/windows/character_window.gd:6352-6432`: `"Benchmark (24 Fights)"` reports Win/Draw/Score % vs `typical` and `top_end` reference fighters, with **zero button to watch a 1-fight spar replay** (`FightScreen`) against either dummy. Players see *that* they have a 38% win rate vs Top-End, but cannot open the Autopsy to see *why*!
- **Concrete Polish Proposal:**
  1. (`S`) Add `w.drain / pulse_s` for drain wards into `ward_qi_burn_s`, apply an approximate `feed` rate multiplier, and split `art_qi_burn_per_s` into **Base Rotation** vs **Guarded/Situational** (showing both in the Qi Rates tooltip, using Base Rotation for the headline `"Dry at ~Xs"` badge).
  2. (`S`) Add `"Spar Typical"` / `"Spar Top-End"` buttons right inside `CharBenchmarkRow` (`character_window.gd:6354`) that launch `FightScreen` via `GameQuery.practice_fight`-style compilation against `FighterCompiler.from_data("typical"|"top_end", realm, gd)` (0 seasons, 0 consumables, 0 companion attrition) so players get the full *Backpack Battles / Mechabellum* Autopsy loop directly from the build sheet.

### [P1-4] Auto-Pace Slows on Every Basic Art Cast, Kills Hit-Stop When Toggled From `4×`, and Lacks Hotkey/Persistence (`Game Feel` · Effort: `S`)
- **Verified Evidence:**
  - `src/ui/fight/fight_playback.gd:82-86, 170-194`: `from_fight()` puts **every single `kind == "art"` on both sides** into `major_event_times_ms`, and `recommended_pace()` holds `1.0×` for `lead_ms (350) + trail_ms (650) = 1.0 s` plus `400 ms` ramps (`1.8 s` total per cast). With 201/668 arts at `≤ 3.5 s` CD (`combat_library.json`) across 8–12 combined slotted arts + `feed` links, an art fires every `0.5–1.0 s` in mid/late-realm fights — pinning Auto-Pace near `1.0×` or causing constant speed yo-yoing instead of smooth cruise-to-climax pacing.
  - **Hit-Stop Bug:** `src/ui/fight/fight_screen.gd:3327` (`hit_stop_dilated_delta`) checks `if _speed >= 3.5`, NOT `effective_playback_speed() >= 3.5`. Since `set_auto_pace(true)` (`L3492-3503`) leaves `_speed` untouched, enabling Auto-Pace after using `4×` silently disables all hit-stop even when Auto-Pace eases to `1.0×`!
  - `_auto_pace` defaults to `false` (`L294`), is never persisted in `PlayerSettings` (`L3459-3467`), and has no hotkey in `_input()` (`L3689-3708`).
- **Concrete Polish Proposal:**
  1. (`XS`) Fix `hit_stop_dilated_delta()` (`L3327`) to check `effective_playback_speed() >= 3.5`; persist `fight_auto_pace` in `PlayerSettings`; add hotkey `A` (or `5`); display live effective speed on the toggle (`Auto · 2.5×`).
  2. (`S`) Tier Auto-Pace beats in `FightPlayback.from_fight()`: `1.0×` for **Tier-2/3 arts, Phù Bảo channels, Ward Shatters, Act Transitions, Death Refusals, Cull, KO, and `<30%` HP climax**; `1.5×` for routine Tier-1 casts; `2.5×` cruise for basic-attack / OOM dead-air stretches.

---

## P2 — Tactical Depth, Learning Loop & 3-Act Drama Polish

### [P2-1] Expand Regular-Art Gambits (`art_guards`) & Add a Defensive Qi Reserve Floor (`Gameplay` · Effort: `S–M`)
- **Verified Evidence:**
  - `src/gameplay/combat/fight/fighter_compiler.gd:12` already supports `MAX_USER_ART_GUARDS = 2` and full `EffectCompiler` conditions, and `character_window.gd:235` already has a custom predicate editor for Talismans/Phù Bảo, yet `src/ui/formations/formation_board.gd:56-99` limits regular arts to **7 hardcoded presets** (`Always`, `HP <= 50%`, `HP <= 30%`, `Qi >= 40%`, `Foe HP <= 35%`, `Debuffed >= 1`, `After 6 s`).
  - Missing core autobattler gambits: **Opening Only (`fight.time <= 3.0s`)**, **High Qi (`own.qi_share >= 65%`)**, **While Foe Healthy (`foe.hp_share >= 50%`)**, **Own Qi >= 25% (Ward Reserve)**, and **When Empowered / Composed**.
  - There is no global **Defensive Qi Reserve Floor** toggle (`Off / 15% / 25% / 35%`) to hold offensive costed arts so Linh Lực stays above Ward collapse threshold.
- **Concrete Polish Proposal:**
  1. Expand `REGULAR_ART_GUARDS` from 7 → 12 curated presets (adding `Opening <= 3s`, `Own Qi >= 65%`, `Own Qi >= 25%`, `Foe HP >= 50%`, `Composed Only`), and allow opening the existing Guard Inspector for 2-predicate `AND` custom art guards (`S`).
  2. Add a 1-click **Defensive Qi Reserve Floor** (`Off / 15% / 25% / 35%`) in `CharacterWindow` (compiled as an automatic `own.qi_share >= floor` guard on non-defensive costed arts without touching core C++ combat math).

### [P2-2] Timeline Turning-Point Markers, Sustain/Mitigation Autopsy Bars & "Back to Scorecard" Flow (`Both` · Effort: `S–M`)
- **Verified Evidence:**
  - `src/ui/fight/fight_screen.gd:804-818`: `_scrub` is a plain `HSlider` with zero visual tick marks for `dry_at_ms`, `ward_broken`, `fatigue_onset`, `pb_start`, `combat_belt`, or `first_missed_art`.
  - Clicking `Seek` on an Autopsy card (`L7364, 7402, 7481`) hides `_result_overlay`, leaving no `"Return to Autopsy"` button (player must know to press `S` / `Skip to Result`).
  - `FightPlayback.compute_autopsy_breakdowns()` (`fight_playback.gd:468-542`) & `_build_autopsy_breakdown_tab()` (`fight_screen.gd:7530-7615`) show only Dealt, Incoming, and Qi Spent (top 5 rows, no `"Other"` sum), omitting **Mitigation & Sustain** (Ward Absorbed, Body Shield Absorbed, Total Healed, Qi Restored) and keeping `_talismans_used_btn` (`L1095, 12030`) detached outside the Autopsy card.
- **Concrete Polish Proposal:**
  1. (`S`) Paint lightweight colored tick pips directly beneath `_scrub` for Act Transitions (Blue = Qi Dry, Gold = Ward Break, Crimson = Fatigue 60s, Emerald = Belt Pill, Amber = First Missed Cast) with hover tooltips.
  2. (`XS`) When scrubbing an already-watched fight (`_verdict_emitted == true` and `_t < end_ms`), show a compact `"Autopsy"` jump-back button beside `Skip to Result`.
  3. (`S`) Add a 4th compact bar group in Tab 1 (**Mitigation & Sustain:** Ward Absorbed, Body Shield, Healed) + `"Other"` rollup for `>5` sources + click-a-row to filter the Fight Log to that art, and embed the Consumables/Phù Bảo/Belt Pill summary cleanly inside Tab 0.

### [P2-3] 3-Act Audio/Atmosphere Escalation & Debuff/Stack Overflow Readability (`Game Feel` · Effort: `M`)
- **Verified Evidence:**
  - `src/ui/fight/fight_screen.gd:3859-3870` (`_update_duel_momentum`) fires only one `climax_pulse` cue at `min_hp < 0.30` and ignores **Qi Exhaustion (Act II)** and **Fatigue 60s (Act III)** — `combat_sfx_mixer.gd:283-357, 467-606` has no cues for `qi_dry`, `fatigue_onset`, `crit`, or `evade`.
  - `fight_screen.gd:5604-5612` renders every active elemental buff/debuff/status chip flatly; late-realm curse/elemental soup builds can stack 8+ chips simultaneously, obscuring lethal statuses (`Silence`, `Soul Lock`, `Burn`, `Bleed`) amid minor stacks.
- **Concrete Polish Proposal:**
  1. Wire subtle 3-Act SFX & visual tension beats in `_dispatch_forward_vfx_sfx` / `_trigger_act_ribbon`: hollow crystal-drain cue on `qi_exhausted`, low war-drum/heartbeat pulse on `fatigue_onset` + gradual crimson vignette past 60s.
  2. Sort status/debuff bands by tactical lethality (**Control Locks** `Silence / Stun / Soul Lock` first → **DoT / Curse** → **Stat Debuffs**) and badge high-stack cashout threats cleanly.

---

## P3 — Nice-to-Have / Future Craft Polish

### [P3-1] Formation Board 1-Click Node Swap & Post-Formation Compiled Art Tooltips (`Gameplay` · Effort: `S`)
- **Verified Evidence:** `src/gameplay/session/game_session.gd:6890-6897` (`place_diagram_art`) overwrites `pl[node - 1]` and silently unplaces the displaced art instead of swapping when clicking an art already on another node; Formation Editor art cards don't show the art's **post-node effective CD / Qi cost / damage mult** (after `+`/`-`/`adj` scaling at current `S`).
- **Concrete Polish Proposal:** Swap nodes automatically when moving a placed art onto an occupied node, and show live compiled `CD / Qi / ×Mult` deltas on each node's hover tooltip.

### [P3-2] Multiple Named Foreseen Loadouts (`Gameplay` · Effort: `M` — Defer)
- Once per-diagram custom placements are preserved (`P1-1`), adding 2–3 named Foreseen loadouts (e.g., *Anti-Ward*, *Anti-Soul*, *Burst*) is a clean late-game convenience, safely deferred to P3.
