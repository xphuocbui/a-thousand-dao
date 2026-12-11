# Core Gameplay Loop, Onboarding, Ergonomics & Combat Feel Polish Audit

- **Date:** 2026-12-11
- **Baseline:** `main` HEAD `8341933b7` (post Acts I–XI, Buildcraft Sprints 1–5, Full Audio, Fight VFX, Celestial Astrolabe Đạo Đồ, Map UX, and Paradox Rosewood UI/UX overhauls)
- **Lane:** `@loop-feel-auditor` (Read-only inspection of `src/gameplay/`, `src/ui/`, `assets/data/`, `native/fight_core/`, `tools/balance/`, and `production/qa/`)
- **Design Rulings Respected:** Weak start intended (`weak-start-intended.md`), seasons are turns with no real-time pause/play (`map-centric-ui.md`), sustain-is-king 30–60s deterministic fights (`fight-length-and-economy.md`), no environment combat conditions (`no-environment-conditions.md`), no spatial fight positions (`no-spatial-fight.md`), LLM parked (`llm-parked.md`).

---

## Executive Summary

| Severity | Count | Finding IDs |
|---|---:|---|
| **P0 (Critical Loop Blockers)** | **3** | `LF-01`, `LF-02`, `LF-03` |
| **P1 (High-Impact Loop & Feel Gaps)** | **6** | `LF-04`, `LF-05`, `LF-06`, `LF-07`, `LF-08`, `LF-09` |
| **P2 (Ergonomics & Progression Polish)** | **3** | `LF-10`, `LF-11`, `LF-12` |
| **Total** | **12** | **All 12 fixes are `$0 in-repo` (zero external API spend)** |

### Top 3 Takeaways

1. **Three foundational gameplay loops are silently disconnected or broken in the live Godot frontend despite complete backend implementations (`LF-01`, `LF-02`, `LF-03`):**
   - **Live Event & Quest Combat (`266` story fights, `84` combat hooks, `78` combat pulses, `127` quest defeat stages, road ambushes) NEVER opens `FightScreen` or `FightPrepOverlay`** — `open_fight_prep()` has **zero callers repo-wide**, and real fights resolve invisibly into 3 lines of prose in `CentreWindow`, locking away the entire Fight VFX/SFX/HUD rework from normal play.
   - **Alchemy (`GameSession.craft`, all 34 pills) and manual Spirit Field management (`plant` / `harvest`, all 28 herbs) have ZERO UI** — neither `AbodeScreen` nor `map_window_router.gd` exposes a Brew Pill, Manual Plant, or Harvest button, even though 30-life autoplay proves **67.7 crafts/life** are mandatory to advance realms.
   - **`ClosedDoor` (`Bế quan`) multi-season retreat 100% fails** in the live UI (`MapScreen` passes `"closed_door"` to `SessionMultiRunner.multi_begin()`, which rejects it with `unsupported_kind`), while `RetreatUntilRipe` and `Seal Phù Bảo` lack an auto-stepper and force **1 manual click per season** (20–120 clicks per batch).
2. **The First 10 Minutes & Turn-to-Turn Cadence suffer from cold onboarding, broken contextual hints, and heavy click fatigue (`LF-04`, `LF-05`, `LF-06`, `LF-10`):**
   - The game skips any Title Screen or Birth Creation on launch, silently dropping first-time players into hardcoded `seed=7`, male `Vô Danh`, `Tán tu` (the poorest/hardest origin) with an auto-rolled Destiny Perk they never picked, greeted by raw debug-style worldgen/rating statistics. Meanwhile, `GameMenu -> New Game`'s `Tự Định` (Self-Made) mode has zero stat/root customizer.
   - Over-broad `OnboardingHintBanner` suppression (`_is_hint_banner_suppressed()` + `_tips.is_open()`) **silences 4–5 of the 8 canonical onboarding hints at the exact moment their triggers fire** (Abode, Plant/Brew, Fight Formations, Đạo Đồ, and Tooltip Pinning).
   - Every single turn — even a quiet Cultivate season — pops a blocking `"The season ends"` modal plus a `0.5 s` cooldown, translating to **~856 to ~3,872 clicks per life** just to pass seasons, while map right-click lacks a direct `"Travel here"` shortcut.
3. **Combat Feel & Late-Game Progression need targeted pacing and payoff polish (`LF-07`, `LF-08`, `LF-09`, `LF-11`, `LF-12`):**
   - Combat remains 100% passive auto-replay (`_playing = false` on open) with multi-second early-realm lulls (**`80.7%` of Tier-0 starter Công Pháp unlock only 1 art at Layer 1**, median CD `3.5 s`, library median `5.0 s`).
   - In the latest 30-life autoplay cohort (`autoplay-30lives-2026-12-10.txt`), **`0 / 15` (`0%`) Kết Đan lives crossed to Nguyên Anh** (`101` attempts, mean `4.38%` odds vs `30%` target), trapping players in a 350-year grind plateau short of Nguyên Anh / Hóa Thần / Thiên Kiếp; and **`4 / 10` `tong_mon` lives stalled permanently in Luyện Khí**. Meanwhile four built world actions (`teleport`, `search`, `open_abode`, `blink`) are teased in UI copy with zero buttons, and default `One Life` mode hides the entire Succession & Karma Carryover loop.

---

## Ranked Findings

### LF-01 — Live Event & Quest Combat Never Opens `FightScreen` or `FightPrepOverlay`
- **Severity:** `P0`
- **Player Impact:** Players never witness or prepare for actual story duels, road ambushes, sect tournaments, or quest defeat fights in the Godot client. All `266` combat stories, `84` combat hooks, `78` combat pulses, and `127` quest defeat stages resolve invisibly into a few lines of prose in `CentreWindow`, completely hiding the 4-Tier Xianxia Fight VFX, Fighting-Game Top HUD Bar, Multi-Ward Stacking, Sprint 5 Live Combat HUD, and Fight Preparation Talisman / Phù Bảo Safety Latch UI unless the player manually clicks "Practice Fight", spars an NPC, or reaches late-game Heavenly Tribulation replay.
- **Concrete Evidence:**
  - `src/ui/greybox/map_screen.gd:73, 3717, 3759, 7949` — The ONLY callers of `_fight.open_fight()` in the entire game are `debug_open_fight`, `_open_practice_fight`, `_on_interact_done` (non-lethal `spar` verb), and `_on_tribulation_replay_wave`.
  - `src/ui/fight/fight_screen.gd:1406` — `open_fight_prep(prep_ctx)` has **0 callers** across the entire `src/` tree; Fight Preparation Offense/Defense talismans, Phù Bảo Safety Latch arming, and R8 Dao Prep Choices are unreachable before live fights.
  - `src/gameplay/session/game_session.gd:7511-7675` (`choose()`) and `src/gameplay/session/game_session.gd:7897-7948` (`quest_start_stage()` defeat) never include a serialized `fight_view` in their return dictionary — even though `src/gameplay/events/event_resolver.gd:18-19` **already records `last_fight: FightResult` with its full timeline log**!
  - `src/ui/greybox/map_screen.gd:4189-4227` (`_on_choice_done`) goes straight to `show_mercy_result` or `_centre_summary("Outcome", lines)` without ever opening `_fight`.
  - Additionally, `src/ui/fight/fight_screen.gd:1343` initializes `_playing = false`, forcing an extra click/Space every time `FightScreen` opens.
- **Root Cause & Fix Sketch:** `$0 in-repo` · Effort `M`
  - **Root Cause:** `EventResolver` originally built `last_fight` for the debug terminal's `fightlog` command (`event_resolver.gd:18`), and the Godot UI wired `FightScreen` only for Practice Fight / Spar / Tribulation replay without completing the `Event Card -> FightPrep -> Combat Replay -> Mercy/Outcome` state chain.
  - **Fix:**
    1. In `GameSession.choose()` and `quest_start_stage()` (defeat), when `resolver.last_fight != null` was generated by this action, attach a pure `fight_view` DTO (using the same serializer as `GameQuery.practice_fight` / `spar`).
    2. In `MapScreen._on_option_chosen()`, if the chosen event option has `check.type == "combat"` and `situation != "blind"`, open `_fight.open_fight_prep(prep_ctx)` first (honoring the Blind auto-skip contract) and dispatch `session.choose(index)` on `fight_prep_confirmed`.
    3. In `MapScreen._on_choice_done()` (and quest defeat completion), if `result.has("fight_view")`, open `_fight.open_fight(result.fight_view, situation)` with **auto-play enabled** (`_playing = true`, configurable in Settings, with prominent `Skip to Result (S)`), then chain `_fight.closed` cleanly into Mercy / Outcome / Way Glimpse / Succession.
- **Cross-Lane Links:** `@sensory-juice-auditor` (`SJ-03` war music not interrupting calm map track; `SJ-04` silent `combat_start`/`combat_win`/`combat_loss` cues — fixing `LF-01` makes those combat audio fixes land in every real playthrough), `@ui-visual-auditor` (verify `FightPrepOverlay` at 720p/1080p once live-triggered).

---

### LF-02 — Alchemy (`craft`) and Manual Spirit Field (`plant` / `harvest`) Have Zero UI in the Godot Client
- **Severity:** `P0`
- **Player Impact:** Players in the Godot client **literally cannot brew a single pill** (none of the 34 Alchemy recipes — including Trúc Cơ Đan, Kết Đan Đan, Nguyên Anh Đan, Hóa Thần Đan, or Act X's 22 new Clean/Fierce `tu_vi`, stat, purity, cleanse, and lifespan pills), **cannot manually plant any of the 28 Spirit Herbs**, and **cannot harvest ripe herbs** except incidentally through the breakthrough-only `Apply Plan` button. Clicking an `"alchemy"` or `"field"` alert in `AlertRow` opens `AbodeScreen`, which has no cauldron, no recipe list, and no brew/plant/harvest buttons. It also deadlocks the Codex `recipes` book (`known_when: "The player crafts it once"`).
- **Concrete Evidence:**
  - `src/ui/greybox/map_window_router.gd:6-54, 271-385` — Neither `"craft"`, `"plant"`, nor `"harvest"` exists in any action allowlist (`_ACT_0`, `_ACT_S1`, etc.) or `match action:` block.
  - `src/gameplay/session/game_session.gd:2814, 5196, 5214` — `craft(recipe_id, extra_recipe_id)`, `plant(what)`, and `harvest(plot)` are fully implemented (including Đạo Đồ Capability #10 dual-furnace atomic brewing) yet have **0 UI callers** anywhere under `src/ui/`.
  - `src/ui/windows/abode_screen.gd:1566-1840` — Only exposes `apply_plant_plan` (next breakthrough pill schedule) plus a read-only `ManualSowHerbSelect` dropdown (`abode_screen.gd:1786-1811`) that previews downgrade warnings with no sow button.
  - `src/ui/windows/abode_screen.gd:133, 833-852` & `src/ui/audio/audio_cue_router.gd:227-230` — Alchemy VFX (`play_alchemy_brew_vfx`) and SFX (`craft_pill`) were built anticipating a brew flow that was never wired into `AbodeScreen` or `GameQuery.abode()`.
  - `production/qa/evidence/sprint5/autoplay-30lives-2026-12-10.txt` — **2,030 crafts across 30 lives (67.7 crafts/life average; 54–109 crafts on every Trúc Cơ/Kết Đan life)** prove Alchemy is the core progression spine of the game.
- **Root Cause & Fix Sketch:** `$0 in-repo` · Effort `M-L`
  - **Root Cause:** `AbodeScreen` was built around Cave Abode grades/works/formations + the Guidance Layer's `PlantPlan` widget, while manual herb plots and the Alchemy Cauldron remained terminal/autoplay-only commands.
  - **Fix:**
    1. Allowlist `"craft"`, `"plant"`, and `"harvest"` (plus a batch `"harvest_all_ripe"` convenience helper) in `map_window_router.gd`.
    2. Add a pure-peek `GameQuery.alchemy_view(session)` + `GameQuery.field_plots(session)` (also emitting `alchemy_brew_count` / `alchemy_brew_crit` so `abode_screen.gd:833-852` VFX fires cleanly!).
    3. Add **Spirit Field (Plots)** and **Alchemy Cauldron (Recipes)** sections/tabs in `AbodeScreen` (matching `RefiningWindow` / `TalismanScreen` parchment card craft): per-plot age/growth/fit/Harvest/Sow controls, `[Harvest All Ripe]`, filterable 34-recipe browser with ingredient readiness badges, fuel cost, success breakdown, and Capability #10 dual-furnace second-slot picker.
- **Cross-Lane Links:** `@sensory-juice-auditor` (`SJ-04` silent `craft_pill` cue; `SJ-06` `GameQuery.abode()` missing `alchemy_brew_*` keys), `@systems-balance-auditor` (Act X's 22 new pills & 17 herbs currently uncraftable in GUI), `@ui-visual-auditor` (layout & 720p check for new Abode Alchemy/Field sections).

---

### LF-03 — `ClosedDoor` (`Bế quan`) Multi-Season Retreat Is Broken (`unsupported_kind`) and `RetreatUntilRipe` / `Seal Phù Bảo` Lack an Auto-Stepper
- **Severity:** `P0`
- **Player Impact:** Selecting `"Closed-door retreat (5 yr)"` in `FocusComparison` and clicking **End Turn** immediately fails with a toast `"Unsupported multi-season command 'closed_door'."` — breaking the primary time-skip cultivation tool for multi-decade realms (200–2,000 year lifespans!). Worse, when players DO run `RetreatUntilRipe` or `Seal Phù Bảo`, the UI never auto-advances between seasons: players must manually click `"Advance season"` **once per season** (20–120 repetitive clicks for a single herb batch), making the `"Stop (Esc)"` latch button essentially useless between clicks.
- **Concrete Evidence:**
  - `src/ui/greybox/map_screen.gd:4003-4005` routes `FOCUS_CLOSED_DOOR` to `_start_multi_focus()` instead of `turn.end_turn()` (bypassing `turn_controller.gd:431`'s working `session.closed_door(closed_door_years)`).
  - `src/ui/greybox/map_screen.gd:10054-10067` calls `session.multi_begin("closed_door", params)`.
  - `src/gameplay/session/session_multi_runner.gd:133-141` ONLY handles `"retreat_until_ripe"` and `"seal_phu_bao"`, immediately returning `{"ok": false, "code": "unsupported_kind", "lines": ["Unsupported multi-season command 'closed_door'."]}` for `"closed_door"`.
  - `src/ui/turn/turn_controller.gd:39` hardcodes `closed_door_years: int = 5` with zero UI stepper in `FocusComparison` (`map_screen.gd:3883-3889`) to pick 1/3/5/10 years.
  - `src/ui/greybox/map_screen.gd:10123-10161` (`_on_multi_run_done`) updates progress and stops — it NEVER schedules the next `session.multi_step()` automatically while `_multi_active and not _multi_paused and not _multi_stop_latched`. Same for `_sealing_step_btn` (`map_screen.gd:1506-1524`).
- **Root Cause & Fix Sketch:** `$0 in-repo` · Effort `S-M`
  - **Root Cause:** `SessionMultiRunner` was built as a stepped boundary-safe runner for `seal_phu_bao` and `retreat_until_ripe`, `MapScreen` routed `closed_door` into it prematurely without implementing `"closed_door"` in `SessionMultiRunner`, and the UI's auto-step timer loop was left manual (`_multi_step_btn`).
  - **Fix:**
    1. Implement `"closed_door"` inside `SessionMultiRunner.multi_begin/multi_step/multi_continue` (reusing the exact same boundary stops: blocking event, bottleneck, lifespan warning, health < 50%, player stop, plus closed-door cultivation bonus & seclusion digest).
    2. Add an inline `1y / 3y / 5y / 10y` duration stepper directly on the `ClosedDoor` card in `FocusComparison`.
    3. Wire an auto-step continuation timer (`0.18 s` between seasons, or `0.03 s` / instant batching under `reduced_motion`) in `_on_multi_run_done()` and sealing completion whenever `not done and not paused and not _multi_stop_latched`, while keeping `Stop (Esc)` live at any moment and auto-pausing cleanly on boundary stops.
- **Cross-Lane Links:** `@sensory-juice-auditor` (`SJ-04` silent `multi_begin`/`multi_step`), `@tech-release-auditor` (add GdUnit4 regression test for `multi_begin("closed_door")` + UI auto-stepper).

---

### LF-04 — Cold First-Launch Boot (No Title Screen or Birth Creation) & Incomplete `New Game` (`Tự Định` Customizer Missing, Hardcoded Male Gender, Stale Tribulation Copy)
- **Severity:** `P1`
- **Player Impact:** A brand-new player launching the game sees no Title Screen, no Language Picker, no Origin choice, no Name/Gender input, and no Destiny Perk choice. Instead, the game immediately generates hardcoded `seed = 7`, male `Vô Danh`, `Tán tu` (the poorest/hardest start) with a silently auto-rolled Destiny Perk, and greets them with a dry developer-style summary (`"A new world: 20 regions, 1494 places... Power Rankings: the player's panel (24 fights)..."`). Even if they open `Esc -> New Game`, there is no Gender selector, selecting `Tự Định` (Self-Made) offers zero stat/spiritual-root/variant customization (silently giving flat average stats + 1 random base element while disabling achievements & Codex writes!), and the Thiên Kiếp toggle text is stale post-Act XI.
- **Concrete Evidence:**
  - `src/app/bootstrap.gd:6` launches directly into `res://src/ui/greybox/map_screen.tscn`.
  - `src/ui/greybox/map_screen.gd:550-556, 789` boots straight into `s.new_game(7, {"mode": "roll", "name": "Vô Danh", "gender": "male", "origin": "tan_tu"})` without `defer_perk_pick: true` (`game_session.gd:380-390, 453-457` silently applies `roll_perk_choices()[0]`).
  - `src/gameplay/session/game_session.gd:413-447` prints internal worldgen counts and `"Power Rankings: the player's panel (24 fights), 1869 precomputed cast ratings, and ... coarse panels rated at load"` directly into the player's `"A new life"` modal!
  - `src/ui/windows/game_menu.gd:687-847` (`_build_new_game`):
    - No gender selector anywhere; `map_screen.gd:804-805` hardcodes `clean["gender"] = "male"`.
    - When `_new_birth_mode == "tu_dinh"`, `_emit_new_game()` (`game_menu.gd:835-846`) passes `"mode": "custom"` with **zero `thien_phu`, `purities`, or `variants` keys**, causing `src/gameplay/character/character_factory.gd:46-53` to assign flat mean stats and 1 random base element!
    - `game_menu.gd:751` still reads `"ON · 3-wave Hóa Thần gauntlet"` even though Act XI shipped 2-step tribulations (`Kết Đan → Nguyên Anh` 2-wave + `Nguyên Anh → Hóa Thần` 3-wave).
- **Root Cause & Fix Sketch:** `$0 in-repo` · Effort `M-L`
  - **Root Cause:** `MapScreen` kept its greybox auto-boot harness (`--seed 7` immediate worldgen), and `GameMenu._build_new_game()` was added as a minimal mode selector before a dedicated Birth Creation screen was wired.
  - **Fix:**
    1. On normal interactive boot (not `--demo`/`--shot-and-quit`), present a Rosewood **Title / Landing Overlay** over the painted continent backdrop (`Continue Latest Save` if saves exist, `New Life`, `Load Game`, `Codex`, `Language`, `Settings`, `Quit`) — deferring heavy worldgen until `New Life` or `Load`.
    2. Upgrade `New Game` into a 2-step **Birth Creation** flow: Origin cards (with clear starter stats/stones/sect perks), Name + Gender + Seed, Playthrough Mode, updated 2-step Thiên Kiếp toggle, and — when `Tự Định` is chosen — an interactive **Thiên Phú + Spiritual Root / Variant Root** customizer feeding `spec.thien_phu`, `spec.purities`, `spec.variants`.
    3. Always pass `defer_perk_pick: true` so `PerkPickerOverlay` is the player's exciting first choice, and replace the raw Power Rankings debug text in `game_session.gd:413-447` with an atmospheric localized Year-1200 opening chronicle.
- **Cross-Lane Links:** `@ui-visual-auditor` (Title/Birth screen visual polish), `@narrative-l10n-auditor` (Year-1200 opening prose & updated 2-step Thiên Kiếp L10N keys), `@sensory-juice-auditor` (`SJ-03` title music actually plays on a real Title screen instead of Pause!).

---

### LF-05 — Over-Broad `OnboardingHintBanner` Suppression Kills 4–5 of the 8 Contextual Onboarding Hints Right When Their Triggers Fire
- **Severity:** `P1`
- **Player Impact:** Half of the carefully authored Paradox/PoE contextual onboarding hints (`OnboardingHintBanner`, `design/gdd/guidance-layer.md` Rule 10) **never appear on the screens they were designed to teach**! New players opening Cave Abode, Spirit Field/Plant Plan, Đạo Đồ, or their first Foreseen Event/Fight receive zero contextual guidance banner.
- **Concrete Evidence:**
  - `src/ui/greybox/map_screen.gd:9801-9825` (`_is_hint_banner_suppressed()`) returns `true` whenever `_full.visible` (Abode, Đạo Đồ, Refining, Talismans, Tribulation, Succession), `_fight.visible`, `_centre.visible`, `_dim.visible`, or `auction` is open.
  - `src/ui/greybox/map_screen.gd:9839` clears `_hint_banner` whenever `_tips.is_open()`.
  - Comparing against all 8 triggers in `src/gameplay/session/advisor_focus.gd:13-80, 689-726`:
    1. `hint_first_plant_brew` (`open_screen == "abode"`) -> **100% dead** (`_full.visible == true` suppresses it).
    2. `hint_first_abode` (`open_screen == "abode"`) -> **100% dead** (`_full.visible == true` suppresses it).
    3. `hint_first_fight_formation` (`foreseen_fight_open` / `_centre.visible` / `_fight.visible`) -> **100% dead** during both Event Cards and Fight Prep!
    4. `hint_first_dao_do_point` (`tree_points > 0`) -> vanishes the instant the player opens `DaoDoScreen` (`_full.visible == true`) to learn how to spend points.
    5. `hint_tooltip_pin` (`tooltip_open`) -> cleared by `_tips.is_open()` on line `9839`, so it only pops *after* the mouse leaves the tooltip!
  - Good news verified: all 8 `wiki:*` targets (`tooltips`, `seasons`, `breakthroughs`, `herbs_alchemy`, `dao_do`, `combat_formations`, `market_auctions`, `cave_abode`) DO exist in `assets/data/ui_terms.json` (`211–278` chars each).
- **Root Cause & Fix Sketch:** `$0 in-repo` · Effort `S`
  - **Root Cause:** Round 1 UI polish added `_is_hint_banner_suppressed()` broadly to prevent overlap on fights/modals/auctions, inadvertently including `_full.visible` and `_tips.is_open()`.
  - **Fix:** Allow `_hint_banner` to display in non-overlapping safe footer space on `_full` (`abode`, `dao_do`, `refining`, `talismans`) and inside `FightPrepOverlay` (suppressing only during active Fight Playback, `GameMenu`, `PerkPicker`, `WayGlimpse`, `FocusComparison`, `AuctionHouse`, and blocking Event Cards without a dedicated footer slot); exempt `hint_tooltip_pin` from the `_tips.is_open()` early return at `map_screen.gd:9839`.
- **Cross-Lane Links:** `@ui-visual-auditor` (verify `_hint_banner` footer docking inside `FullScreenHost` at 720p/1080p without clipping).

---

### LF-06 — Mandatory Blocking `"The season ends"` Modal on Every Quiet Turn Causes Severe Click Fatigue
- **Severity:** `P1`
- **Player Impact:** Even on an uneventful Cultivate turn where nothing happened except `+tu_vi` and 1 background rumour, the game forces a centered modal popup (`_centre_summary("The season ends", lines)`), dims the map, blocks End Turn, and stacks with the `0.5 s` `end_turn_cooldown`. Across a real life (`156` seasons to Trúc Cơ, `428` seasons to Kết Đan, `1,936` seasons for a 500-year Kết Đan life per `autoplay-30lives-2026-12-10.txt`), players endure **~850 to ~3,800+ modal dismissals** just to pass quiet seasons.
- **Concrete Evidence:**
  - `src/ui/greybox/map_screen.gd:4038` unconditionally invokes `_centre_summary(_t("ui.map.the_season_ends"), ...)` on every single `_on_turn_done()`.
  - `src/ui/greybox/map_screen.gd:3994` enforces `end_turn_cooldown` (`0.5 s`) after every turn completion.
  - `src/ui/settings/player_settings.gd` & `assets/data/ui_windows.json:18-42` have **no setting** to route quiet season summaries to the existing `ToastStack` (`src/ui/hud/toast_stack.gd`).
  - Note: `Enter` works to close `_centre` (`map_screen.gd:7105`) and start the next turn (`map_screen.gd:6595`), so keyboard rhythm exists, but mouse-primary players suffer constant modal bounce between bottom-right `End Turn` and center-screen `Continue`.
- **Root Cause & Fix Sketch:** `$0 in-repo` · Effort `S`
  - **Root Cause:** Early greybox loop routed every turn's CLI text lines into `CentreWindow` before `ToastStack`, Z1 delta animations, and `NewsWindow` existed.
  - **Fix:** Classify turn outcomes into **Quiet** (routine cultivation/travel step with no event, milestone, achievement, GP event, warning, or fallback) vs **Notable**. Route Quiet turns to a compact non-blocking `ToastStack` card + Z1 resource delta flash (with all lines still archived in `NewsWindow`), keeping `_centre_summary` for Notable turns and multi-season digests. Add a `"Quiet Season Summary"` toggle (`Toast` default / `Modal`) in `GameMenu -> Settings`, and trim `end_turn_cooldown` from `0.5 s` to `0.25 s` (or clear cooldown immediately upon explicit user click).
- **Cross-Lane Links:** `@ui-visual-auditor` (`ToastStack` visibility & contrast on quiet turns), `@sensory-juice-auditor` (subtle season-turn chime on quiet turns without modal fatigue).

---

### LF-07 — Combat Is 100% Passive Auto-Replay With Multi-Second Early-Realm Dead Air (No Mid-Fight Agency)
- **Severity:** `P1`
- **Player Impact:** Once a fight starts, the player has zero tactical agency — only VCR controls (`Play/Pause`, `0.5x–4x`, `Skip`). Worse, early-realm fights suffer noticeable rhythmic dead air: **80.7% of starter Tier-0 Công Pháp unlock only 1 active combat art at Layer 1** (and 2 unlock **0 arts** at Layer 1), with a median cooldown of `3.5 s` (up to `8.0 s`), while across all 664 library arts the median cooldown is `5.0 s`. Between casts, fighters trade plain `1.0 s` basic attacks with no active decisions, creating the "something is missing in real fights" feel already flagged in `production/todo.md:266, 268`.
- **Concrete Evidence:**
  - `src/ui/fight/fight_screen.gd:10-11, 2213-2231` — Explicit post-hoc replay architecture (`FightPlayback` only sums recorded rows; zero mid-fight player inputs).
  - Python audit of `assets/data/items_cong_phap.json` (`83` Tier-0 `Hoàng` templates) × `assets/data/combat_library.json` (`664` arts):
    - Layer-1 unlocked arts per Tier-0 technique: **`0` arts on `2` templates, `1` art on `67` templates (`80.7%`), `2` arts on `14` templates**.
    - Layer-1 art cooldowns (`n=95`): median **`3.5 s`**, mean **`3.93 s`**, max **`8.0 s`**.
    - All `664` combat arts: median **`5.0 s`**, mean **`4.95 s`** (`457 / 664 >= 4.0 s`; `243 / 664 >= 6.0 s`; `<= 2.5 s` is only `81 / 664 = 12.2%`).
  - `assets/data/combat_engine.json:25` & `native/fight_core/src/fight_engine.hpp:3258-3264` — Basic attacks fire on a flat `basic_cooldown = 1.0 s`, rendered as minimal Tier-0 arcs (`fight_vfx_layer.gd:7159`).
  - `production/qa/overnight-buildcraft-sprints-2026-12-10.md:114` — Native `FightCore` executes a full fight in **`0.29 ms`**, making deterministic mid-fight tactical re-sim completely feasible within 1 frame!
- **Root Cause & Fix Sketch:** `$0 in-repo` · Effort `M-L`
  - **Root Cause:** Deterministic auto-battler architecture prioritized fast batch rating sims (`134k` fights) over interactive player beats, and early-realm loadouts only expose 1 slow art alongside 1.0s basic hits.
  - **Fix (respecting canon 30–60s sustain-is-king, no spatial/environment rules):**
    1. **Lightweight Opt-In Mid-Fight Tactical Moments ("Daoist Intervention"):** Keep auto-battler deterministic & skippable, but add **1–2 manual override buttons** in `FightScreen` that trigger a deterministic `FightCore` branch from the current timestamp `t_ms` (via seeded replay prefix + override event): **(a) Manual Phù Bảo / Combat Talisman Fire** (override guard/trigger window at the exact moment a foe's ward drops or Tier-3 windup begins), **(b) Emergency Pill / Qi Breath** (1/fight manual timing), and **(c) Stance Tempo Toggle** (`Composed / Pressing` shift with brief cooldown). Players who prefer pure auto-battler simply let auto-guards run; engaged players gain genuine tactical clutch moments.
    2. **Early-Realm Exchange Pacing:** Ensure every Tier-0 starter technique unlocks at least 1 brisk (`2.0–2.8 s`) signature art at Layer 1 (eliminating the `2` 0-art templates and `6–8 s` sole-art starters), and add alternating **weapon-class clash choreography** on basic attacks (`fight_vfx_layer.gd`) so 1.0s exchanges read as lively sword/saber/palm sparring rather than filler ticks.
- **Cross-Lane Links:** `@systems-balance-auditor` (verify starter Tier-0 art unlocks & cooldown bounds preserve `cast_ratings.json` Elo invariants), `@sensory-juice-auditor` (`SJ-08` silent non-hit mechanics + weapon-clash SFX cadence).

---

### LF-08 — Severe Mid-to-Late-Game Progression Wall (`0 / 15` Kết Đan → Nguyên Anh) & `tong_mon` Early-Game Softlock
- **Severity:** `P1`
- **Player Impact:** Even an optimal Advisor-driven playthrough (`autoplay.gd`, `edge on`, 100% optimal planting/brewing/tree routing) hit a **0% wall at Kết Đan → Nguyên Anh (`0 / 15` crossed across `101` attempts, mean `4.38%` odds, max `7.53%`)** — causing all 15 Kết Đan lives to spend **~350 in-game years (~1,400 seasons!)** grinding herb-brew-fail loops at `Kết Đan Đại viên mãn` until dying of old age at 500, never seeing Nguyên Anh, Hóa Thần, or Act XI's 15 Heavenly Tribulation bosses! Simultaneously, **`tong_mon` (Sect Outer Disciple)** — promised `"stipend, sect missions, a better công pháp"` — actually underperforms `tan_tu` (`5/10` vs `7/10` Trúc Cơ) because **4 of 10 `tong_mon` lives stalled permanently in Luyện Khí** with `max LT 23–34`, `0` trips, and `0` breakthrough attempts!
- **Concrete Evidence:**
  - `production/qa/evidence/sprint5/autoplay-30lives-2026-12-10.txt:32-41` (latest Sprint 5 30-life cohort):
    - `Luyện Khí → Trúc Cơ`: `20/26 = 77%` (mean `26.84%`, 96 attempts) — **on target (`70%`)**.
    - `Trúc Cơ → Kết Đan`: `15/20 = 75%` (mean `21.68%`, 46 attempts) — **on target (`70%`)**.
    - `Kết Đan → Nguyên Anh`: **`0/15 = 0%`** (mean **`4.38%`**, max **`7.53%`**, `101` attempts!) vs `MEMORY.md` target **`30%`**!
    - `Nguyên Anh → Hóa Thần`: **`0/0`** (unreachable in the cohort).
    - `tong_mon` cohort (`lines 15, 18, 27, 30`): `4/10` lives died at age 120 in Luyện Khí (`max LT 23, 24, 31, 34`, `bt 0`, `trips 0`, `home sect g1 0/2`).
  - `assets/data/character_attributes.json` (`origins`): `tong_mon` says `"a better công pháp"`, yet sets `"cong_phap_tier": "hoang"` (identical to `tan_tu` & `gia_toc`) and only `1` starting herb (`ngung_khi_thao`) vs `tan_tu`'s `2` and `gia_toc`'s `2 + 1 8y hoàng tinh sâm`.
  - `assets/data/cultivation_realms.json`: R3 `nguyen_anh` has `pill_chance: 0.02`, `gate_factor: 0.32`, and `tam_ma_max: 20` — combined with Act XI Step 1 tribulation, effective per-attempt breakthrough odds collapse to ~4.4%.
- **Root Cause & Fix Sketch:** `$0 in-repo` · Effort `M`
  - **Root Cause:** Tight `pill_chance` (`0.02`) × `gate_factor` (`0.32`) at R3 leaves even a fully prepared Kết Đan player at `4–7%` per pill, turning a 500-year lifespan into a punishing grind plateau; meanwhile `tong_mon` starts in sect seats that often lack local markets or decent herb fit, with a low stipend (`12 LT/yr`, paid only if sect treasury holds it, `game_session.gd:1393`) and no actual technique advantage over `tan_tu`.
  - **Fix:**
    1. Escalate R3 `Kết Đan → Nguyên Anh` formula calibration to `@systems-balance-auditor` so a prepared player reaches the documented `~30%` per-life gate target (and `~20%` for R4), plus add **pity/comprehension momentum** or clearer milestone goals during Kết Đan Đại viên mãn (Dao Way trials, Great Projects, Heavenly Treasures) that visibly lift breakthrough odds.
    2. Align `tong_mon` origin with its own description: grant a stronger starter technique (or guaranteed starter sect contribution + free sect-hall herb/market access) so `tong_mon` never traps beginners at `23–34 LT` with `0` breakthroughs.
- **Cross-Lane Links:** `@systems-balance-auditor` (primary owner for R3 `gate_factor`/`pill_chance` macro calibration and `tong_mon` starting economy).

---

### LF-09 — Four Built World-Exploration & Fast-Travel Mechanics (`teleport`, `search`, `open_abode`, `blink`) Are Teased in UI Copy Yet Have Zero Action Buttons
- **Severity:** `P1`
- **Player Impact:** Players see `"Teleport 150 Spirit Stones"` pills on city cards (`PlaceLandPlate`) and `"Clue search areas"` lists in `PlacesPanel`, unlock Đạo Đồ Capability #21 (`Blink Mark`), and inspect high-qi wilderness dragon-vein tiles via right-click — yet **none of these four fully coded systems can be executed anywhere in the Godot UI**, leaving mid-to-late-game exploration and relocation feeling artificially sluggish and incomplete.
- **Concrete Evidence:**
  - Exhaustive diff of `src/gameplay/session/game_session.gd` vs `src/ui/greybox/map_window_router.gd`, `map_screen.gd`, and `turn_controller.gd` confirms **zero UI action wiring** for:
    1. `GameSession.teleport(dest_id)` (`game_session.gd:2158`) — despite `place_land_plate.gd:1857-1873` & `places_panel.gd:1081` displaying live `teleport_fee` badges!
    2. `GameSession.search()` (`game_session.gd:2061`) — despite `places_panel.gd:394` displaying `session.clue_lines()` (`"Clue search areas"`)!
    3. `GameSession.open_abode(x, y)` (`game_session.gd:2324`) — despite `map_screen.gd:3031-3038` showing tile qi density on right-click!
    4. `GameSession.blink(dest_id)` (`game_session.gd:2790`) — Đạo Đồ Capability #21 instant yearly travel to any visited place!
- **Root Cause & Fix Sketch:** `$0 in-repo` · Effort `M`
  - **Root Cause:** These commands were implemented in `GameSession` and surfaced as read-only inspection lines in `PlaceLandPlate`/`PlacesPanel`, without adding the matching command buttons to `map_window_router.gd` / `FocusComparison` / `MapContextMenu`.
  - **Fix:**
    1. Allowlist `"teleport"`, `"search"`, `"open_abode"`, and `"blink"` in `map_window_router.gd` (or `TurnController` for season-advancing `search`/`open_abode`).
    2. Add a clickable **`[Teleport (X LT)]`** button beside Travel on `PlaceLandPlate`, `PlacesPanel`, and `FocusComparison`'s Travel card whenever both ends have a teleport array (and **`[Blink (1/yr)]`** on visited places when Capability #21 is held).
    3. Add **`Search Wilds (1 season)`** to `FocusComparison` / `PlacesPanel` Here Actions when clues exist in the region, and **`Open Cave Abode Here (<cost> LT)`** to `MapContextMenu` on passable wilderness tiles.
- **Cross-Lane Links:** `@ui-visual-auditor` (button placement on `PlaceLandPlate`, `MapContextMenu`, `FocusComparison`), `@narrative-l10n-auditor` (discovering hidden secrets via `search()` unlocks the Codex Secrets book & hidden lore).

---

### LF-10 — High Travel & Map Navigation Click Overhead (5 Clicks Across 3 Surfaces; Missing Right-Click `"Travel Here"`)
- **Severity:** `P2`
- **Player Impact:** Planning a routine journey to a place already visible on the continent map requires **5 clicks across 3 distinct UI surfaces**: left-click place -> `TextPanel` -> click `Travel` -> `FocusComparison` modal -> click `Confirm` -> click `End Turn` -> dismiss summary modal. Right-clicking a place on the map only opens an inspection menu (`Place / Country / Province / Tile`), omitting a 1-click `"Travel here"` option.
- **Concrete Evidence:**
  - `src/ui/greybox/map_screen.gd:2989-3049` (`_on_map_context_requested`) constructs `MapContextMenu` items with only `"place"`, `"country"`/`"region"`, `"province"`, and `"tile"` — never emitting `"travel"`.
  - `src/ui/windows/map_context_menu.gd:43` already registers `"travel": "sym_travel"` in `ACTION_ICONS`!
  - `src/ui/greybox/map_screen.gd:4610-4613` routes `"person_travel"` through `_open_comparison(TurnController.FOCUS_TRAVEL, dest)` rather than setting travel focus directly (and showing a toast/route arc).
- **Root Cause & Fix Sketch:** `$0 in-repo` · Effort `S`
  - **Root Cause:** `MapContextMenu` was built for Paradox-style inspect layering first; travel stayed routed exclusively through `FocusComparison`.
  - **Fix:** Add `"Travel to <Place> (~X.X seasons)"` (and `"Teleport"` / `"Blink"` when eligible per `LF-09`) directly to `MapContextMenu` on right-clicking any known non-current place, immediately arming `turn.choose_travel(place_id, place_name)` and illuminating the cartographic gold travel arc on the map (while keeping `FocusComparison` available via Z5 if the player wants to toggle Travel Talismans or compare focuses).
- **Cross-Lane Links:** `@ui-visual-auditor` (`MapContextMenu` row count & height clamping).

---

### LF-11 — Default `One Life` Mode Hides the Entire Succession & Karma Carryover Loop, and Early-Life Karma Math Locks Out Lineage Rebirth
- **Severity:** `P2`
- **Player Impact:** Because `One Life (Nhất Sinh)` is the default playthrough mode, a player's first death abruptly ends the save in read-only `STATUS_ENDED` mode — hiding one of the game's most memorable xianxia hooks (`SuccessionScreen`, continuing as an Heir/Disciple, Lineage Rebirth, Past-Life Recognition events, and Codex Karma carryover). Furthermore, even in `Continue (Luân Hồi Kế Thừa)` mode, dying in Luyện Khí earns `0` realm karma and Trúc Cơ earns `1` realm karma (`+ floor(k_new / 10)` discovery karma), while Lineage Rebirth into your own sect/clan costs `3` karma — leaving most early/mid-game deaths unable to afford Lineage Rebirth!
- **Concrete Evidence:**
  - `src/ui/windows/game_menu.gd:190` sets `_new_mode = KarmicRules.MODE_ONE_LIFE` by default; `src/gameplay/session/game_session.gd:340` defaults `playthrough_mode` to `MODE_ONE_LIFE`.
  - `src/gameplay/session/session_succession.gd:124-126` forces `karma_earned = 0` and `playthrough_status = STATUS_ENDED` in `one_life`.
  - `assets/data/meta_codex.json:4-8`: `realm_karma = [0, 1, 2, 4, 6]`, `known_per_karma = 10`, `lineage_cost = 3`, `heir_cost = [0, 1, 3, 6, 10]`.
  - Meanwhile, there is no live "Karma accrued this life" readout in the Character or Codex header to teach players *before* death that Codex discoveries fund their next life.
- **Root Cause & Fix Sketch:** `$0 in-repo` · Effort `S`
  - **Root Cause:** `One Life` was chosen as the strict achievement-eligible default during early prototyping; karma thresholds were tuned assuming deep Codex runs across multiple realms.
  - **Fix:**
    1. Make `Continue (Luân Hồi Kế Thừa)` the highlighted recommended choice on Birth Creation (with clear side-by-side comparison to `One Life · Ironman` and its achievement badges), so new players naturally experience Succession on death.
    2. Show a compact live `"Accrued Karma this life: +X"` pill in `CodexWindow` (when in `Continue` mode) so players feel Codex exploration paying off in real time, and consider lowering `known_per_karma` from `10 -> 6` (or `lineage_cost` `3 -> 2`) so a Trúc Cơ life can reliably afford Lineage Rebirth.
- **Cross-Lane Links:** `@systems-balance-auditor` (verify `meta_codex.json` karma economy & achievement eligibility rules), `@sensory-juice-auditor` (`SJ-09` flat Succession ceremony polish).

---

### LF-12 — Post-Duel Mercy & Injury Recovery Loop Lacks Consequence Previews and Actionable Recovery Shortcuts
- **Severity:** `P2`
- **Player Impact:** Across 30 autoplay lives, players hit `286` post-duel Mercy decisions (`~9.5 / life`), yet in `CentreWindow` (`show_mercy_result`) Spare vs Kill appears abruptly without having watched the duel (`LF-01`) and without clear mechanical stakes pills (e.g., sect blood-feud/enmity risk vs loot/reputation/spared-ally callback). Conversely, after losing a non-lethal fight or suffering `dan_doc` / `tam_ma`, clicking the `khi_huyet` / `dan_doc` / `tam_ma` alert in `AlertRow` opens `CharacterWindow`, which shows the raw % bar without telling the player **how many seasons of rest** are needed to recover or offering a 1-click **"Take Healing / Cleanse Pill"** shortcut from the Vitals strip.
- **Concrete Evidence:**
  - `src/ui/windows/centre_window.gd:355-430` (`show_mercy_result`) renders the binary prompt (`"Bạn chọn tha mạng hay kết liễu?"`) and raw effect lines from the duel, with no structured consequence preview for Spare vs Kill (tied to `TieTick` vendetta / `spared_by` flags in `game_session.gd:7681-7705`).
  - `src/gameplay/session/advisor.gd:55-58, 353-396` routes `khi_huyet`, `dan_doc`, and `tam_ma` warnings to `target_window = "character"`, with text `"Rest (cultivate) before exploring"`, leaving the player to hunt manually through `InventoryWindow` for healing/cleanse pills or guess recovery duration.
- **Root Cause & Fix Sketch:** `$0 in-repo` · Effort `S`
  - **Root Cause:** Mercy buttons and Vitals alerts were wired to minimal text descriptors before Paradox-style consequence chips and inline quick-use pills were standardized.
  - **Fix:**
    1. On `CentreWindow.show_mercy_result()`, add crisp Paradox-style consequence chips under **Spare** (`+Rep / Spared Debt chance · Foe survives`) and **Kill** (`Loot drops · Blood Feud risk with foe's sect/kin: <Sect Name>`) derived from pure-peek `GameQuery` tie/sect data.
    2. In `CharacterWindow`'s Vitals strip, display `"~N seasons to full health / toxicity clear"` in the tooltip and surface a compact 1-click **`[Use <Pill>]`** button whenever the player owns an eligible healing, cleanse, or calming pill in inventory while injured/toxified.
- **Cross-Lane Links:** `@narrative-l10n-auditor` (Mercy consequence pill copy & L10N keys), `@ui-visual-auditor` (CharacterWindow Vitals compact layout).

---

## Recommended Implementation Sequence (Highest Player-Feel ROI First)

1. **Wave 1 — Unblock the Broken Core Loops (`$0`, `P0`):** `LF-03` (fix `ClosedDoor` + auto-stepper for multi-season retreat) -> `LF-02` (wire Alchemy Cauldron & Spirit Field Plant/Harvest UI in `AbodeScreen`) -> `LF-01` (wire `FightPrepOverlay` + `FightScreen` auto-play into live Event & Quest combat).
2. **Wave 2 — First-10-Minutes & Everyday Ergonomics (`$0`, `P1`):** `LF-05` (fix `OnboardingHintBanner` suppression on Abode/Đạo Đồ/Tooltips/Prep) -> `LF-06` (quiet-season Toast mode) -> `LF-04` (Title/Landing overlay + `Tự Định` customizer + `defer_perk_pick` on boot) -> `LF-10` (right-click `"Travel here"`).
3. **Wave 3 — Combat Feel, World Actions & Late-Game Payoff (`$0`, `P1/P2`):** `LF-08` (calibrate `KD → NA` breakthrough wall & `tong_mon` start with `@systems-balance-auditor`) -> `LF-09` (wire `teleport`, `search`, `open_abode`, `blink` buttons) -> `LF-07` (opt-in mid-fight tactical overrides + early-realm Layer-1 cadence) -> `LF-11` & `LF-12` (Succession default/karma readout + Mercy/Vitals shortcuts).
