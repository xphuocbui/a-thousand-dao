# Clean-Room Polish Audit 01 — Core Loop, Onboarding, Ergonomics & 100-Year Pacing

**Auditor:** `@loop-feel-auditor`  
**Scope:** Live codebase & data on current `HEAD` (clean-room read-only inspection; zero prior audit docs or git history consulted).  
**Pillars respected:** Weak `tan_tu` start is intentional; builds-within-rules (not stat races); zero LLM required; non-spatial combat; Hán-Việt + English terminology.

---

## Executive Diagnosis

The structural backbone of *Ten Thousand Daos* (`Vạn Đạo Trường Sinh`) is impressively mature: quiet seasons default cleanly to non-blocking toasts, Spirit Fields already feature one-click **Harvest All Ripe** / **Plant All** + Plant Plan forecasting, Event Cards have `1–9` hotkeys with foreseen trial-fight odds, Refining has autofill and disciplined Esc unwinding, and the Gen-2 Succession / Karma / Codex loop is deeply wired.

The real remaining friction clusters in **four high-impact bottlenecks** that directly hurt player retention and climax payoff:
1. **First-10-minute front-door traps (`LF-01`, `LF-02`, `LF-06`, `LF-12`):** New Game defaults to **One Life (Ironman)** even though **Continue** is badged *"Recommended"*, opening the Destiny Perk picker silently drops the birth chronicle while hiding the player's rolled Spiritual Roots, and the `OnboardingHintBanner` suffers from hover-shadowing, a broken `F1` target, and a destructive full-screen close on `[Wiki (F1)]`.
2. **Combat prep & live-fight rough edges (`LF-07`, `LF-08`, `LF-09`):** `FightPrepOverlay` interrupts early-game fights even when the player holds zero prep options, hides win odds on Spar/Challenge, swallows `Space` on toggle buttons, mislabels Challenge duels as non-lethal Spars, skips fatal Challenge replays straight to Succession, and leaves `fight_speed` unlocalized and desynced from `FightScreen`.
3. **Climax anti-climax (`LF-03`):** Heavenly Tribulation (`Thiên Kiếp`) already has dramatic wave-by-wave `step_mode` reveal with per-wave SFX/VFX implemented in `TribulationScreen`, yet `step_mode` defaults to `false` and is never enabled in live play—spoiling all waves and death/survival at once.
4. **Mid-to-endgame 100-to-2,000-year pacing wall (`LF-04`, `LF-05`, `LF-11`):** Authored `world_scripted_events.json` stops completely at **Year 1349** (149 years into a 500–2,000y / multi-generation world), **Hóa Thần Đại Viên Mãn (Lv 110)** has no Ascension / Pinnacle closure, Closed-Door retreats cap at `10 yr` with slow `0.18 s`/season stepping and stale preview chips on duration change, and routine Alchemy brewing lacks batch crafting.

---

## Ranked Findings

### LF-01 — New Game Defaults to One Life (Ironman) Despite Badging Continue as "Recommended"
- **Proposed Severity:** `P0`
- **Player Impact:** A first-time player clicking **Title → New Life → Start New Game** silently starts in permadeath **One Life (Ironman)** on the intentionally hardest `tan_tu` origin (power 21 vs Luyện Khí median 68). Their first early death permanently locks the playthrough into read-only `ended` status, disables `F9` Quick-Load, and completely cuts them off from the game's signature Gen-2 Succession / Karma / Heir meta-loop.
- **Exact Verified Evidence:**
  - `src/ui/windows/game_menu.gd:234`: `var _new_mode: String = KarmicRules.MODE_ONE_LIFE` (and `:237` `var _new_origin: String = "tan_tu"`).
  - `src/ui/windows/game_menu.gd:1018-1027`: `KarmicRules.MODE_CONTINUE` is listed **first** with `ui.menu.recommended_badge`, while `KarmicRules.MODE_ONE_LIFE` is listed **second** with `ui.menu.ironman_badge`—yet `_new_mode` never initializes to `MODE_CONTINUE`.
  - `src/gameplay/session/game_session.gd:346`: fallback also defaults to `KarmicRules.MODE_ONE_LIFE`.
  - `src/ui/greybox/map_screen.gd:6868-6869`: `can_quickload_mode()` blocks `F9` whenever mode != `MODE_CONTINUE`.
- **Concrete Fix Proposal:** Change `game_menu.gd:234` default from `KarmicRules.MODE_ONE_LIFE` to `KarmicRules.MODE_CONTINUE` so the pre-selected mode matches the `"Recommended"` badge. Add a concise difficulty/playstyle tag on the 3 origin cards (`tan_tu` = *"Hardest · Rogue underdog"*, `tong_mon` = *"Guided · Sect structure"*, `gia_toc` = *"Resource · Clan estate"*) without altering `tan_tu` power balance.
- **Effort:** `XS` | **Cost:** `$0 in-repo`

---

### LF-02 — Birth Chronicle Silently Dropped & Rolled Spiritual Roots Hidden During Destiny Perk Pick
- **Proposed Severity:** `P1`
- **Player Impact:** On every normal New Game, players choose a permanent birth Destiny Perk (`Thiên Mệnh`) without seeing what Spiritual Roots (`Linh Căn`) or Thiên Phú stats they just rolled—even though perks like `Linh Căn Thuần Tịnh` (+8 purity to owned roots) and `Tổ Truyền Linh Điền` (Earth-root / field synergy) directly depend on their roll. After confirming the perk, the entire birth introduction (calendar, starting place, rolled roots, Đạo Đồ origin) is never shown.
- **Exact Verified Evidence:**
  - `src/ui/windows/game_menu.gd:1365`: emits `"defer_perk_pick": true`.
  - `src/gameplay/session/game_session.gd:418-438`: builds the 3-line arrival chronicle (era/year, name + origin + birthplace + `player.linh_can.describe(gd)`, Đạo Đồ origin node) in `result["lines"]`.
  - `src/ui/greybox/map_screen.gd:7308-7317`: `_on_start_new_game_done` returns early at `:7315-7316` when `_open_perk_picker_if_pending(false)` returns `true`, discarding `ng_res["lines"]`.
  - `src/ui/greybox/map_screen.gd:7328-7344` & `src/ui/windows/perk_picker_overlay.gd:262-271`: `pinfo` passes only `{name, realm_label, origin, held_perks}`—omitting Spiritual Roots and Thiên Phú stats.
  - `src/ui/greybox/map_screen.gd:7403-7410`: `_on_commit_perk_done` shows only `"Destiny Perk Chosen"` + `commit_perk` lines.
- **Concrete Fix Proposal:**
  1. Pass `linh_can_summary` and top/notable `thien_phu` values in `_build_pending_perk_view()` (`map_screen.gd:7328`) and render a compact 1-line roll strip in `PerkPickerOverlay`'s header so the player makes an informed build choice.
  2. Cache `ng_res["lines"]` on `MapScreen` when deferring to `_perk_picker`, and prepend them to the post-perk arrival summary card (`_on_commit_perk_done`) so every new life opens with its full birth chronicle.
- **Effort:** `S` | **Cost:** `$0 in-repo`

---

### LF-03 — Heavenly Tribulation (`Thiên Kiếp`) Spoils All Waves & Final Outcome at Once (`step_mode` Never Enabled)
- **Proposed Severity:** `P1`
- **Player Impact:** Reaching Core Formation → Nascent Soul (2 waves) or Nascent Soul → Deity Transformation (3 waves) is the dramatic peak of a 100–500-year life. Today, confirming the tribulation immediately dumps all waves and the final survival/death verdict onto one static page—completely bypassing the already-built wave-by-wave reveal, wave thunder SFX, and wave VFX.
- **Exact Verified Evidence:**
  - `src/ui/windows/tribulation_screen.gd:43`: `var step_mode: bool = false`.
  - `src/ui/windows/tribulation_screen.gd:149-185, 207-235`: full step-by-step progression (`reveal_next_wave()`, `reveal_all_waves()`, per-wave `combat/tribulation/trib_wave_reveal` SFX, and `_trigger_wave_reveal_vfx()`) is already implemented and gated solely on `step_mode or bool(v.get("step_mode", false))`.
  - Repo-wide grep confirms **0 callers** ever set `step_mode = true`: `src/ui/greybox/map_screen.gd:9051-9072` (`_tribulation_view`) sets only `res["mode"] = "result"`, and `src/gameplay/session/game_query.gd:5369-5418` (`tribulation_result`) never sets `step_mode`.
- **Concrete Fix Proposal:** Set `"step_mode": true` in `_tribulation_view("result")` (`map_screen.gd:9070`) for live interactive runs (keeping `step_mode = false` for `--shots` fixtures and unit tests). Pair `"Next Wave"` with a prominent `"Watch Wave N Live"` button and keep the existing `"Reveal All"` button (`reveal_all_waves()`) for players who want instant resolution.
- **Effort:** `XS` | **Cost:** `$0 in-repo`

---

### LF-04 — Late-Game & Multi-Generation World-Event Cliff (Year 1349 Cutoff) + Missing Hóa Thần Pinnacle Payoff
- **Proposed Severity:** `P1`
- **Player Impact:** The continent feels vibrant in Years 1204–1349, then authored world history abruptly goes silent just as a successful player enters Kết Đan (500y lifespan), Nguyên Anh (1,000y), Hóa Thần (2,000y), or Continue-mode Gen-2/Gen-3. Furthermore, reaching the absolute pinnacle of the ladder (**Hóa Thần Đại Viên Mãn, Level 110**) has no capstone Ascension (`Phi Thăng`) or Living Ancestor climax—tu vi simply caps and the player ticks seasons until old age.
- **Exact Verified Evidence:**
  - `assets/data/world_scripted_events.json` measured histogram (242 events total): `min year = 1204`, **`max year = 1349`** (`1200-1219`: 45, `1220-1239`: 49, `1240-1259`: 20, `1260-1279`: 29, `1280-1299`: 18, `1300-1319`: 32, `1320-1339`: 33, `1340-1359`: 16, **Year 1350+: 0 events**).
  - `assets/data/cultivation_realms.json`: lifespans are 120 / 200 / 500 / 1,000 / 2,000 years; `hoa_than` (`:163`) has `"bottleneck_bar": null`.
  - `src/gameplay/cultivation/cultivation_rules.gd:87-88`: `is_capped()` stops tu vi progression at `level_cap = 110`. Repo-wide search for `phi_thang` / `ascend` / endgame victory events returns **0** pinnacle ending flows.
  - `assets/data/events_stories.json`: all 330 stories have unrestricted realm starts; `events_templates.json` has 21/200 templates gated at Realm 4 (`hoa_than`). (Quest templates are healthier: 174 eligible at Realm 4, 22 exclusive.)
- **Concrete Fix Proposal:**
  1. Add a **Dynamic Era Event Engine** for Year 1350+ (cyclical macro-world upheavals every 15–30 years: Spirit Tide surges, Ancient Secret Realm openings, Demonic/Beast Tide incursions, Sect Hegemon shifts) so late-life and Gen-2/Gen-3 worlds remain eventful indefinitely.
  2. Add a **Hóa Thần Pinnacle Capstone (`Level 110` / Đại Viên Mãn)**: a dedicated climactic event/choice offering **(a) Shatter the Void / Ascension (`Phi Thăng`)**—granting a triumphant Codex Ascension crown, maximum Karma bonus, and optional Gen-2 continuation in the same world—or **(b) Remain as Living Ancestor** to shepherd a sect/heir/Great Project.
- **Effort:** `L` | **Cost:** `$0 in-repo` (core cyclical system + capstone event) or `[API ~$15–30]` if generating a large batch of late-era authored world events/stories.

---

### LF-05 — Late-Realm Closed-Door Retreat Wall (`10 yr` Cap, Slow `0.18 s`/Season Stepping & Stale Duration Preview)
- **Proposed Severity:** `P1`
- **Player Impact:** Climbing Kết Đan (`42,000` tu vi), Nguyên Anh (`276,000` tu vi), and Hóa Thần (`1,850,000` tu vi) spans hundreds of in-game years, yet Closed-Door Retreat caps at **10 years** and auto-steps at `0.18 s` + worker roundtrip per season (~8–15 s per 10 years, or minutes of dead waiting per realm). Worse, clicking `1y / 3y / 5y / 10y` in `FocusComparison` leaves the displayed tu vi gain, season count, upkeep, and risk chips stale for the *old* duration!
- **Exact Verified Evidence:**
  - `src/ui/greybox/map_screen.gd:382`: `const CLOSED_DOOR_YEAR_CHOICES := [1, 3, 5, 10]`.
  - `assets/data/cultivation_realms.json`: `climb_total / base_rate` = 102.5 seasons (Luyện Khí), 224 (Trúc Cơ), 700 (Kết Đan), 1,840 (Nguyên Anh), 4,625 (Hóa Thần).
  - `src/ui/greybox/map_screen.gd:11303-11305`: `_multi_auto_delay()` enforces `0.18 s` between every stepped season (`0.03 s` under reduced motion).
  - `src/ui/greybox/map_screen.gd:11380-11392` (`_attach_closed_door_duration_picker`): button callback sets `turn.closed_door_years = y_pick` and updates only `OptionTitle.text`; it never recomputes `GameQuery.focus_previews` or rebuilds the card's delta chips.
- **Concrete Fix Proposal:**
  1. Scale `CLOSED_DOOR_YEAR_CHOICES` by realm (e.g. `[1, 3, 5, 10]` at Luyện Khí–Trúc Cơ, adding `25y` / `50y` at Kết Đan+ plus an `"Until Bottleneck"` option that auto-caps at estimated seasons-to-bottleneck).
  2. Add a speed toggle (`Normal / Fast / Skip to Stop`) on `_multi_strip` (or batch multiple quiet seasons per frame while respecting all boundary stops in `session_multi_runner.gd`).
  3. Re-query `focus_previews` and re-render `OptionCard_closed_door` delta chips immediately when any duration button is clicked.
- **Effort:** `M` | **Cost:** `$0 in-repo`

---

### LF-06 — `OnboardingHintBanner` Hover-Shadowing, Broken `F1` Target & Destructive Full-Screen Close
- **Proposed Severity:** `P1`
- **Player Impact:** The contextual hint system is supposed to guide Turn 1–12 players without walls of text, but four compounding bugs break it in practice: hovering any HUD element permanently hijacks Turn 1's Focus hint with the tooltip-pin hint; pressing `F1` ignores the hint's advertised wiki article (and does nothing inside full-screen windows); clicking `[Wiki (F1)]` inside Abode, Đạo Đồ, Refining, or Talismans forcibly **closes** the player's open workbench/skill tree; and `hint_first_abode` / `hint_first_market_auction` are shadowed or suppressed.
- **Exact Verified Evidence:**
  - **Hover shadows Turn-1 Focus hint:** `src/ui/greybox/map_screen.gd:10951` sets `"tooltip_open": _tooltip_opened_once and not _tooltip_locked_once`. In `src/gameplay/session/advisor_focus.gd:13-29`, `hint_tooltip_pin` (index 0) precedes `hint_first_focus_turn` (index 1). Hovering any UI element once latches `_tooltip_opened_once = true` even after the tooltip closes, so `hint_tooltip_pin` overrides `hint_first_focus_turn` until the player locks a tooltip or hits `max_shows = 3`.
  - **`F1` ignores active hint target & dead in `_full`:** `src/ui/hud/onboarding_hint_banner.gd:139,217` advertises `[Wiki (F1)]` for `_wiki_target`, yet `src/ui/greybox/map_screen.gd:7695-7698` calls `_open_wiki("")` (generic index), and `:7626-7690` returns early when `_full.visible` is true before `KEY_F1` is checked.
  - **Clicking `[Wiki (F1)]` destroys open full-screen view:** `src/ui/greybox/map_screen.gd:8006-8010`: `if _full.visible: _close_full()` before opening Wiki.
  - **Abode hint shadowed & Market hint hidden at 720p:** `map_screen.gd:10955,10959` sets both `field_or_alchemy_open` and `abode_open` to `open_scr == "abode"`, so `hint_first_plant_brew` (index 3) always shadows `hint_first_abode` (index 7) for the first 3 visits regardless of Abode tab; `map_screen.gd:10997-10999` suppresses the banner whenever `_win.visible and _is_compact_height()` (`<= 760px`), hiding `hint_first_market_auction` at 1280×720.
- **Concrete Fix Proposal:**
  1. Change `map_screen.gd:10951` `"tooltip_open"` to `_tips != null and _tips.is_open() and not _tooltip_locked_once` so `hint_tooltip_pin` shows *only* while hovering a tooltip, restoring `hint_first_focus_turn` on Turn 1.
  2. Route `KEY_F1` to `_open_wiki(_hint_banner.current_wiki_target())` when `_hint_banner.visible` and allow `F1` inside `_full`.
  3. Open Wiki as a layer above `_full` (or push `_full`'s current kind onto a return stack and restore it when Wiki closes) instead of calling `_close_full()`.
  4. Gate `field_or_alchemy_open` on the active Abode tab (`field`/`alchemy`) rather than all of `abode`, and dock a compact hint strip on 720p Market instead of suppressing it.
- **Effort:** `S` | **Cost:** `$0 in-repo`

---

### LF-07 — `FightPrepOverlay` Dead-Click Empty Modal in Early Game, Missing Spar/Challenge Odds & Swallowed `Space` Key
- **Proposed Severity:** `P1`
- **Player Impact:** Brand-new Luyện Khí players hold zero Phù Bảo (requires Kết Đan+), zero Dao Prep choices, and often zero prep talismans or Combat Belt pills—yet every Foreseen event fight, Quest defeat, Spar, and Challenge forces them through a full-screen `FightPrepOverlay` displaying `"None held"` / `"SAFE (no Phù Bảo)"` just to click **Begin Fight**. In addition, Spar/Challenge prep hides win odds completely, and keyboard users cannot toggle any prep switch with `Space`.
- **Exact Verified Evidence:**
  - `src/ui/greybox/map_screen.gd:4091-4105` (Spar/Challenge), `:4601-4618` (Event combat), `:5191-5207` (Quest defeat): unconditionally invoke `_fight.open_fight_prep(prep_ctx)` regardless of whether the player owns any prep talismans, Phù Bảo, belt pills, or Dao prep choices.
  - `src/ui/greybox/map_screen.gd:4092`: passes `{}` for `odds_preview` on `spar`/`challenge`, causing `src/ui/fight/fight_screen.gd:2111` (`if odds.is_empty() and not _prep_odds_busy: return`) to omit the odds panel entirely.
  - `src/ui/fight/fight_screen.gd:2594-2606`: consumes `KEY_SPACE` for ALL controls while `_prep_open == true` unless `fo_p.name == "BeginFightBtn"`, blocking Spacebar toggling of `PhuBaoSafetyLatchBtn`, `OffensePrep_*`, `DefensePrep_*`, and `BeltPill_*`.
- **Concrete Fix Proposal:**
  1. Add a pure check `has_any_prep_options(prep_ctx)` (true if `held_prep`, `held_belt_pills`, `dao_prep_choices.choices`, or charged `slotted_phu_bao` is non-empty); when false *and* odds were already visible on the event card, either auto-bypass `FightPrepOverlay` or respect a `"Skip empty Fight Prep"` default-ON toggle.
  2. Pass foreseen odds preview into `fight_prep_context` for `spar`, `challenge`, and `quest_start_stage`.
  3. In `fight_screen.gd:2594-2606`, let `KEY_SPACE` pass through to focused toggle buttons inside `_prep_overlay`.
- **Effort:** `S` | **Cost:** `$0 in-repo`

---

### LF-08 — Challenge Duel Mislabeled as Non-Lethal Spar & Fatal Challenge Skips Live Fight Playback
- **Proposed Severity:** `P1`
- **Player Impact:** Challenging an NPC to a real duel shows the subtitle `"Spar (non-lethal foreseen fight)"`, spoils the result in the NPC reply panel before playback starts, and—if the player dies in the Challenge—immediately jumps to the Succession screen without ever showing the fight that killed them.
- **Exact Verified Evidence:**
  - `src/gameplay/interaction/interaction_service.gd:411-412`: both `"spar"` and `"challenge"` route through `_exec_spar`.
  - `src/ui/greybox/map_screen.gd:4119-4149` (`_on_interact_done`):
    - `:4130`: calls `_win.show_reply(lines)` **before** opening `FightScreen`.
    - `:4135-4137`: checks `if _needs_succession(): _open_full("succession"); return` **before** `:4140-4148` checks `result.has("fight_view")` (contrast with `_on_choice_done` at `:4726-4738`, which plays the live fight first and defers succession to `_finish_choice_after_fight`).
    - `:4148`: hardcodes `_t("ui.map.spar_non_lethal_foreseen_fight")` for both `spar` and `challenge`.
- **Concrete Fix Proposal:** Track the active verb (`spar` vs `challenge`), defer `_win.show_reply(lines)` and `_needs_succession()` into a `_pending_post_fight_interact` handler inside `_fight.closed` (matching `_pending_post_fight_choice`), and use a distinct Challenge subtitle when `verb == "challenge"`.
- **Effort:** `S` | **Cost:** `$0 in-repo`

---

### LF-09 — `fight_speed` Setting Orphaned, Unlocalized & Desynced from `FightScreen` Speed Buttons
- **Proposed Severity:** `P2`
- **Player Impact:** Opening Settings shows a raw unlocalized key `"fight_speed"` with no icon sitting inside **"Accessibility & Tooltips"**. Worse, Settings offers `1.5` and `3.0` options that do not exist on `FightScreen`'s 4 speed buttons, leaving no speed button highlighted in combat when selected.
- **Exact Verified Evidence:**
  - `assets/data/ui_windows.json`: `"fight_speed": {"default": 1.0, "options": [0.5, 1.0, 1.5, 2.0, 3.0, 4.0]}`.
  - `src/ui/windows/game_menu.gd`: **0 occurrences** of `"fight_speed"` in `SETTING_ICONS` (`:116-142`), `SETTING_GROUPS` (`:144-170`), or `labels` (`:1918-1944`), causing `:1978-1988` to dump it into `left_primary` (`accessibility_tooltips`) with raw key text.
  - `src/ui/fight/fight_screen.gd:58`: `const SPEEDS := [0.5, 1.0, 2.0, 4.0]` (4 buttons, hotkeys `1–4`); `:2556-2557` fails to highlight any button if `_speed` is `1.5` or `3.0`.
- **Concrete Fix Proposal:** Add `"fight_speed"` to `SETTING_ICONS` (`"sym_speed"`), `SETTING_GROUPS` (`"map_interface"`), and localized `labels` (`"Combat Playback Speed"`) in `game_menu.gd`, and unify the speed list between `ui_windows.json` and `fight_screen.gd` (`[0.5, 1.0, 2.0, 4.0]` or full 6-button bar with `1–6` keys).
- **Effort:** `XS` | **Cost:** `$0 in-repo`

---

### LF-10 — Keyboard Ergonomics Gaps Across Core Loop Windows (`Enter`/`Space`, Mercy `1–2`, Missing `M`/`T`, Dead `F5`/`F9` in Full-Screens)
- **Proposed Severity:** `P2`
- **Player Impact:** Keyboard-driven play breaks rhythm across frequently visited screens: Market and Talismans lack single-letter hotkeys despite 15 other windows having them; `Enter` does not confirm `FocusComparison` or close a finished `FightScreen` (while `Space` unexpectedly restarts a finished fight); the post-duel Mercy modal lacks `1`/`2` shortcuts; and `F5`/`F9` stop working while any full-screen window is open.
- **Exact Verified Evidence:**
  - `assets/data/ui_windows.json` (`window_buttons`) & `src/ui/greybox/map_screen.gd:5002-5024`: hotkeys bound for `C,I,R,S,V,J,K,N,P,D,A,X,F,B,E`, **none** for `market` (`M`) or `talismans` (`T`).
  - `src/ui/greybox/map_screen.gd:7626-7690`: returns early when `_full.visible` before checking `KEY_F1`, `KEY_F5`, `KEY_F9` (while `Ctrl+S`/`Ctrl+L` are handled at `:7575-7578`).
  - `src/ui/windows/centre_window.gd:290-311`: `1–9` works only when `not showing_mercy`; Mercy modal (`showing_mercy == true`) has no hotkeys; summary accepts `Enter` but not `Space`.
  - `src/ui/windows/focus_comparison.gd`: handles only `KEY_ESCAPE` (no `Enter` to confirm, no `1–6` to select option).
  - `src/ui/fight/fight_screen.gd:2634-2686`: `KEY_ENTER` is unhandled on ended fights (`ResultBackBtn` says `Esc`), while `KEY_SPACE` at `ended() == true` silently rewinds to `t = 0.0` and replays.
- **Concrete Fix Proposal:** Bind `M` → Market and `T` → Talismans; add `Enter` to confirm `FocusComparison` and close ended `FightScreen` (with `R` for Replay so `Space` isn't an accidental replay trap); add `1` (Spare) / `2` (Kill) to Mercy modal; route `F1`/`F5`/`F9` consistently when safe in `_full`.
- **Effort:** `S` | **Cost:** `$0 in-repo`

---

### LF-11 — Single-Pill Alchemy Confirm Churn & Missing Market Bulk-Sell for Common Exploration Loot
- **Proposed Severity:** `P2`
- **Player Impact:** While Spirit Fields are smooth (`Harvest All Ripe` + `Plant All`), routine Alchemy forces 2 clicks (arm + confirm) per individual pill with zero batch selector—painful when brewing 10–30 recovery/cultivation pills over a lifetime. Similarly, Market Sell has a per-stack quantity stepper but no multi-item "Sell All Surplus T1 Common Loot" action after exploration runs.
- **Exact Verified Evidence:**
  - `src/ui/windows/abode_screen.gd:2135-2159`: every recipe card calls `_act(..., {"action": "craft", "args": [rid, extra_arg], ...})` which arms `_confirm_rows(cbox)` for a single brew; no quantity stepper or batch craft exists.
  - `src/ui/windows/market_window.gd:1430-1620`: `_add_bulk_stepper_cluster` (`:1588`) adjusts quantity within one selected stack, but liquidating 10+ distinct T1 herbs/materials/trophies requires selecting, clicking Sell, and confirming each row separately.
- **Concrete Fix Proposal:**
  1. Add a `×1 / ×3 / ×5 / Max` batch toggle on non-breakthrough Alchemy recipes (single confirmation; stops automatically on missing herbs/fuel).
  2. Add a safe **"Sell All Common T1 Surplus"** preview-and-confirm button on Market Sell tab that strictly excludes T2+, natal, bound, equipped, reserved, Phù Bảo, and active Plant Plan herbs.
- **Effort:** `M` | **Cost:** `$0 in-repo`

---

### LF-12 — Turn 1–12 Orientation Gap for Intentional Weak `tan_tu` Start
- **Proposed Severity:** `P2`
- **Player Impact:** Because `tan_tu` starts intentionally weak (power 21 vs median 68), a brand-new player who doesn't yet know about spending their 2 birth Đạo Đồ points (`D`), checking their starting Formation/Preflight strip (`C`), using `Practice Fight` before risking real combat, or earning safe stones/herbs before exploring can wander into a Turn-3 fight and get crushed without understanding the core "build-within-rules" loop.
- **Exact Verified Evidence:**
  - `src/gameplay/session/game_session.gd:400, 404-409` grants starter diagram & starting talismans and `assets/data/cultivation_realms.json:249` grants `pts_birth = 2` Đạo Đồ points, yet combined with `LF-02` (dropped birth chronicle) and `LF-06` (`hint_first_focus_turn` shadowed), Turn 1 offers no compact ordered "First Steps" checklist.
  - `src/ui/greybox/map_screen.gd:4071` (`_open_practice_fight`) exists as a zero-risk combat sandbox, but new players encountering NPC `Challenge`/`Spar` verbs aren't nudged to test builds via Practice Fight when severely outmatched.
- **Concrete Fix Proposal:** Add a lightweight, dismissible 4-item **"First Steps"** card at the top of `OutlinerPanel` for Life 1 Turns 1–12 (*Spend 2 birth Đạo Đồ points (`D`) · Review Combat Tab & Formation (`C`) · Check Abode / Spirit Field (`A`) · Complete first Season Focus*), auto-clearing once done or dismissed, plus a tooltip hint pointing to **Practice Fight** whenever `Challenge` odds are heavily unfavorable. (Preserves intentional weak `tan_tu` stats 100%.)
- **Effort:** `S` | **Cost:** `$0 in-repo`

---

### LF-13 — Auction House Multi-Lot Pacing Drag (No Skip-to-Tracked-Lot Fast-Forward)
- **Proposed Severity:** `P3`
- **Player Impact:** Players attending a quadrennial Auction for one target item (e.g., Lot 5 Breakthrough Pill or T2 Manual) must manually click `Pass` on every preceding lot one-by-one, since leaving triggers a forfeit warning (`is_leave_confirm_open`).
- **Exact Verified Evidence:** `src/ui/windows/auction_house.gd:497-550, 958`: exposes per-lot `PassLotBtn` and full-auction `Leave`, with no lot-bookmark or `"Auto-pass until tracked lot"` control.
- **Concrete Fix Proposal:** Add a bookmark star on upcoming auction lots in the hall manifest and a `"Skip to Next Starred Lot"` button that auto-passes unstarred lots cleanly.
- **Effort:** `S` | **Cost:** `$0 in-repo`

---

## Verified Solid (Checked — No Action Needed)

To save Wave 2 effort, the following areas were inspected in live code/data and confirmed solid:
- **Quiet-Season Flow (`ui_windows.json`, `turn_controller.gd:96-142`, `map_screen.gd:4435-4456`):** Defaults to `"toast"` and accurately distinguishes routine seasons from bottlenecks, warnings, events, Great Project milestones, achievements, and deaths.
- **Spirit Field Batch Ergonomics & Plant Plan (`abode_screen.gd:1684-1980, 2164-2485`):** Has 1-click **Harvest All Ripe**, **Plant All** following the Plant Plan, manual-sow downgrade warnings, and scroll-position preservation across refreshes.
- **Refining Autofill & Esc Priority (`refining_window.gd:990`, `esc_router.gd:22-68`):** Autofill reduces material-picking friction, and `EscRouter.pick()` enforces a deterministic, IME-safe, tooltip-aware unwind order.
- **Event Card Choices, Odds & Utility Talisman Bar (`centre_window.gd:290-311`, `map_screen.gd:4512-4563, 11078-11203`):** Supports `1–9` choice hotkeys, foreseen trial-fight odds with lay-diagram override, non-spoiler enemy talisman caution chips, and in-context opt-in `Thần Hành` / `An Thần` event talismans.
- **Phù Bảo Safety Latch & Blind Auto-Skip (`fight_screen.gd:1465-1474`):** Blind encounters cleanly bypass prep, and Phù Bảo always defaults to `SAFE` (`false`), preventing accidental charge waste.
- **Custom Birth (`Tự Định`) UI (`game_menu.gd:1223-1350`):** Full in-UI controls exist for all 6 Thiên Phú stats, 5 elements/purities, and all 8 variant roots with qualification rules.
- **Succession, Karma & Codex Foundations (`session_succession.gd`, `karmic_rules.gd`, `succession_screen.gd`, `codex_window.gd`):** Cleanly handles heirs, lineage rebirth (with survival refund), 16-year rebirth gap, estate/companion inheritance, and Codex books/achievements.
- **Quest Scaling Across Realms 0–4 (`assets/data/quest_templates.json`):** 217 quest templates scale well across realms (52 / 87 / 144 / 185 / 174 eligible quests at Realms 0–4, with 22 Realm-4-exclusive templates).
