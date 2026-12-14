# Gameplay Polish Council (2026-12-14) — Senior Game Designer & Game Feel Audit

**Auditor:** `@senior-designer` (Veteran Senior Game Designer & Game Feel Specialist)  
**Target:** *Ten Thousand Daos* (*Vạn Đạo Trường Sinh* — Godot 4.7.1, live `HEAD` post-Dec-13 Waves A–C)  
**Scope:** Core Loop & Pacing, Onboarding & Guidance Layer, Game Feel / Juice / Audio-VFX / Camera / Notification Cadence, Progression Arcs & Succession / Replayability.  
**Standing Rulings Honored:** Builds are the game (PoE-style); limitless scaling (cost growth, no arbitrary caps); macro balance targets only (no rebalance churn); weak `tan_tu` start is sacred (improve clarity/defaults, never buff stats); pure deterministic auto-replay combat (no spatial/weather/multi-fighter); fixed continent, seasonal turns, no LLM, original IP.

---

## Executive Summary

Waves A–C (commits `951ca6c51` and `d5caffd0f`) solved an extraordinary volume of Dec-13's foundational systemic gaps — War Room scouting, Post-Fight Autopsy, `SideTree` gating, Rule 28 `tong_chu` headship, Scripture Pavilion, 4-Wave Ascension Tribulation, Continue-mode Cave Abode Escrow, 3 Strategic Map Lenses, and Time-Action Preflight Guards are all live on `HEAD`.

However, **shipping 17,000+ lines of new gameplay and UI at sprint speed left a stark "Presentation & Ergonomics Membrane" gap** right across the newly-shipped systems AND untouched HUD/audio/VFX pipelines:
1. **The Silent Wave A–C Layer:** **54 of 139** `WindowRouter` actions — including almost every headline Wave A–C climax (`attempt_ascension`, `claim_sect_head_succession`, `learn_sect_cong_phap`, `respec_subtree`, `adopt_disciple_as_child`, `enter_evergreen_tournament`, `watch_auction`, `set_art_guard`) — have **0 SFX cues** in `AudioCueRouter`, and an already-composed Ascension soundtrack (`assets/audio/music/event_special/ascension_beyond_mortal_dust.ogg`) sits **100% unreferenced** while Ascension plays the post-tribulation rain track instead.
2. **Half-Wired Seclusion & Preflight Guards:** Multi-season wake stops display raw snake_case (`Paused (watched_auction)`, `Paused (upkeep_shortfall)`), ignore the already-packaged `wake_detail` payload (0 UI readers), fire zero wake/completion audio, and churn map ripples every 0.05s; meanwhile `talisman_screen.gd`'s `"multi_begin"` bypasses the `"seal_phu_bao"` preflight check, 7 more `_pass_season()` verbs lack preflight guards, and Batch Brew `×5` triggers the preflight modal 5 consecutive times without clearing its queue on Cancel.
3. **Onboarding & Tactile Friction:** New Game still pre-selects `"tan_tu"` (explicitly labeled in red as `"Hardest · Rogue underdog"`) as the default origin; Check-Focus mute lookups (`"bottleneck"`, `"warning"`) mismatch Settings keys (`"breakthrough"`, `"lifespan"`); minor-stage advancements (`+13 Đạo Đồ pts`) pass as silent `"quiet"` 3-second single-line toasts; `ToastStack` silently destroys 4th+ post-fight/tribulation toasts in `0.0s` on deferred flush; travel arrivals happen off-screen without camera glide or a `Home` hotkey; and `AliveLayer` is blind to all 4 newly-live Evergreen World Cycles.

Almost every P0 and P1 fix below is **`XS` or `S`** — pure high-leverage game-feel and UX finishing that will make the already-shipped Waves A–C feel like a 10/10 release-ready game.

---

## P0 — Critical Gameplay & Game-Feel Friction (Live `HEAD`)

### [P0-1] Wave A–C Audio & Musical Climax Blackout (54 Uncovered Router Actions + Orphaned `ascension_beyond_mortal_dust.ogg`)
- **Tag:** `Game Feel`
- **Effort:** `XS–S`
- **Verified Evidence (`HEAD`):**
  - `src/ui/greybox/map_window_router.gd:6-88, 345-481` vs `src/ui/audio/audio_cue_router.gd:595-840`: Out of `139` allowlisted session actions in `resolve_session_action()`, **`54` have zero entry** in `_OK_ACTION_CUES` or `resolve_action_cues()`. Notable silent headline actions include: `attempt_ascension`, `retire_peacefully`, `claim_sect_head_succession`, `challenge_for_sect_head`, `enter_evergreen_tournament`, `learn_sect_cong_phap`, `buy_sect_treasury_item`, `respec_subtree`, `unallocate_mastery`, `unallocate_way_node`, `adopt_disciple_as_child`, `use_sect_lever_dial`, `use_sect_lever_vassal`, `use_sect_lever_petition_thien_xu`, `atone_sect_expulsion`, `corroborate_discovery_clue`, `discard_discovery_clue`, `watch_auction`, `set_art_guard`, `reorder_plain_art`, `way_reroll_glimpse`, `commission_own_great_project`, `start_great_project_work`, `choose_tribulation_reward`, `bind_natal_beast`, `tend_beast`, `nurture`, and `open_abode`. Players click major milestone buttons and hear only a flat generic `button_click`.
  - `assets/data/audio_config.json` & `assets/audio/music/event_special/ascension_beyond_mortal_dust.ogg` vs `src/ui/greybox/map_screen.gd:9443-9470`: A bespoke composed track (`id: "ascension_beyond_mortal_dust"`, *"Ascension Beyond Mortal Dust"*) is shipped and registered in `audio_config.json`, yet has **0 references across all of `src/`**. Instead, `map_screen.gd:9448-9450` sets `special_track_id = TRIB_CALM_TRACK_ID` (`"after_the_tribulation_rain"`) for triumphant Ascension (`is_ascended_succ` and `is_ended_ascended`).
- **Concrete Polish Proposal:**
  1. Add mappings for all meaningful uncovered actions in `audio_cue_router.gd:_OK_ACTION_CUES` (reusing the 37 shipped SFX assets — all 37 verified present on disk — with bespoke pitch/dB sculpting in `_ACTION_STYLE_OVERRIDES`, e.g., `claim_sect_head_succession -> sfx_sect_rank_bell`, `respec_subtree/unallocate_* -> sfx_respec_meridian_clear`, `adopt_disciple_as_child -> sfx_dao_companion_guzheng`, `learn_sect_cong_phap -> sfx_way_unlock_guqin`, `buy_sect_treasury_item -> sfx_trade_spirit_stones`, `set_art_guard/reorder_plain_art -> sfx_talisman_brush_seal`, `attempt_ascension -> tribulation_start` / `breakthrough_success`).
  2. Add `const ASCENSION_TRACK_ID := "ascension_beyond_mortal_dust"` at `map_screen.gd:9468-9470` and route `is_ascended_succ` / `is_ended_ascended` to `ASCENSION_TRACK_ID` (keeping `TRIB_CALM_TRACK_ID` for survived non-ascension tribulations and `SUCCESSION_ELEGY_TRACK_ID` for death).
  3. Wire `NonCombatVfxFx` celebration bursts for `claim_sect_head_succession` (`play_sect_rank_up_burst`), `adopt_disciple_as_child` (`play_dao_companion_bond_burst`), and `respec_subtree` (`play_dao_do_allocate_vfx` in cool meridian cyan).

### [P0-2] Half-Wired Seclusion Wake-Stop UX: Raw Snake-Case Labels, Unread `wake_detail`, Silent Stops & Ripple Churn
- **Tag:** `Both`
- **Effort:** `S`
- **Verified Evidence (`HEAD`):**
  - `src/gameplay/session/session_multi_runner.gd:213-214, 265-266` emits structured `wake_detail` dictionaries and 17 internal `stop_reason` identifiers (`watched_auction`, `upkeep_shortfall`, `heart_demon`, `health_below_half`, `open_secret_realm`, `quest_deadline`, `ripe_herb`, `lifespan_warning`, `bottleneck`, ...).
  - `src/ui/greybox/map_screen.gd:14047` interpolates `_multi_stop_reason` raw into the HUD progress strip: `Paused (watched_auction)`, `Paused (upkeep_shortfall)`, `Paused (heart_demon)`.
  - Repo-wide check across `src/ui/**/*.gd`: **`wake_detail` has 0 readers in the entire UI layer!** When a 20-year retreat wakes you early, the HUD never tells you *which* auction venue, *which* quest, or *how much* upkeep shortfall triggered the pause.
  - `src/ui/greybox/map_screen.gd:14405-14453` (`_on_multi_run_done`): Plays **zero audio** on either emergency wake-pause (`_multi_paused`) or clean retreat completion (`done == true`). Conversely, `_refresh()` calls `_maybe_trigger_map_ripples` (`map_screen.gd:2892, 3051-3052`) on every `0.05s` tick, continuously churning `AliveLayer`'s 8-slot ripple buffer (`RIPPLE_CAPACITY := 8`, `alive_layer.gd:434`) while the player's pin sits still.
- **Concrete Polish Proposal:**
  1. Add a localized `multi_stop_reason_label(code, wake_detail)` formatter in `map_screen.gd` covering all 17 `stop_reason` codes + formatting `wake_detail` into a crisp warning toast (e.g., *"Retreat paused: Watched auction at Lạc Hà Thành opens in 2 seasons"* or *"Retreat paused: Heart Demon reached 40+"*).
  2. Play `_audio.play_ui("alert_warn")` when `_multi_paused` triggers on a safety/opportunity wake-stop, and `_audio.play_sfx("turn_settle")` when `done == true` completes cleanly.
  3. Gate `_map.trigger_season_ripple` in `map_screen.gd:3051` so mid-retreat auto-steps don't spam ripples at 20 Hz; fire one crisp emergence ripple on retreat completion or pause.

### [P0-3] Time-Action Preflight Guard Bypasses (`seal_phu_bao` Mismatch, 7 Unguarded Verbs) & Batch-Brew Modal Spam
- **Tag:** `Both`
- **Effort:** `S`
- **Verified Evidence (`HEAD`):**
  - `src/ui/windows/talisman_screen.gd:3019` emits `action_requested.emit("multi_begin", ["seal_phu_bao", current_seal_params()])`, while `src/ui/greybox/map_screen.gd:7112-7135` checks `action in [..., "seal_phu_bao"]`. Because `action` is `"multi_begin"`, **2–4 season Phù Bảo Sealing completely bypasses `preflight_time_action`!**
  - Seven additional `_pass_season()` modal actions are missing from `map_screen.gd:7113-7134`: `hatch_beast`, `hatch_insect`, `advance_beast`, `evolve_swarm` (`src/gameplay/session/game_session.gd:5438`), `commission_tier_raise` (`3595`), `open_abode` (`2844`), and `teleport` (`2666`).
  - `src/ui/windows/abode_screen.gd:2237-2306` (`__brew_batch__`): Batch Brew `×5` emits 5 sequential `"craft"` window actions. When any preflight conflict exists (e.g., an active quest deadline or watched auction), `map_screen.gd:6341-6344` resets `_preflight_bypass_once = false` immediately after pill #1 — forcing the player to click **Proceed Anyway 5 separate times**! Worse, clicking Cancel in `dismiss_preflight_warning` (`map_screen.gd:6159-6176`) never calls `_abode_screen._clear_brew_batch()`, leaving stale batch state armed until the next view reload.
- **Concrete Polish Proposal:**
  1. Map `action == "multi_begin"` with `args[0] == "seal_phu_bao"` into `preflight_time_action("seal_phu_bao", {"seasons": planned_seasons})` and add the 7 missing season-advancing actions to `map_screen.gd:7113-7134`.
  2. Preflight Batch Brew **once** before pill #1 with `opts = {"seasons": eff_count}`; latch batch preflight approval across the remaining steps of that batch, and hook `dismiss_preflight_warning(true)` to clear `_abode_screen._clear_brew_batch()`.

### [P0-4] First-30-Minutes Onboarding Trap (Default Origin = Hardest `tan_tu`) + Broken Notification Mute Keys
- **Tag:** `Gameplay`
- **Effort:** `XS`
- **Verified Evidence (`HEAD`):**
  - `src/ui/windows/game_menu.gd:263`: `var _new_origin: String = "tan_tu"`. Even though `game_menu.gd:1228-1235` renders `tan_tu`'s tag in danger red (`semantic_bad_paper`, *"Hardest · Rogue underdog"*), a brand-new player clicking `New Life -> Start New Game` drops directly into the hardest, poorest start (power 21 vs median 68, zero sect stipend, zero herb field). *(Honors Standing Ruling #4: never buff `tan_tu`'s stats — simply stop pre-selecting hard mode for first-timers!)*
  - `src/ui/greybox/map_screen.gd:13463, 13477` vs `src/ui/windows/game_menu.gd:49-68`: Check-Focus reads `_muted_alert_kinds.get("bottleneck", false)` and `_muted_alert_kinds.get("warning", false)`, whereas Notification Settings (`MUTABLE_ALERT_KINDS`) writes `"breakthrough"` (`L54`) and `"lifespan"` (`L50`). Muting either category in Settings silently does nothing for Check-Focus stops.
- **Concrete Polish Proposal:**
  1. Change `game_menu.gd:263` default `_new_origin` to `"tong_mon"` (adding a subtle `"Recommended first life"` badge next to `tong_mon`, keeping `tan_tu` 1 click away with its iconic `"Hardest · Rogue underdog"` identity intact).
  2. Fix `map_screen.gd:13463` to check `"breakthrough"` (or either `"breakthrough"` / `"bottleneck"`) and `map_screen.gd:13477` to check `"lifespan"`.

---

## P1 — High-Impact Core-Loop, Game-Feel & Clarity Polish

### [P1-1] Minor-Stage Advancement & Quiet-Season Feedback Blackout (`+13 Đạo Đồ Pts` Treated as Silent Routine Turn)
- **Tag:** `Both`
- **Effort:** `S`
- **Verified Evidence (`HEAD`):**
  - `src/gameplay/session/game_session.gd:1858-1899` (`cultivate`): Advancing a minor stage (*Sơ Kỳ → Trung Kỳ → Hậu Kỳ → Đại Viên Mãn*, granting **+13 Đạo Đồ points**!) appends `"+1 stage(s), +13 Đạo Đồ points"` inside `lines[0]` with `line_meta: "plain"` and emits **0 `events`**.
  - `src/ui/turn/turn_controller.gd:98-144` (`is_quiet_season_result`): Classifies minor-stage advancements as `"quiet"`.
  - `src/ui/greybox/map_screen.gd:5600-5619` (`quiet_season_mode == "toast"`, default at `assets/data/ui_windows.json:39`): Extracts **only `lines[0]`** (silently dropping `lines[1..]` such as herb aging, stipends, or minor notices), flashes a 3.0s generic `"Notice"` toast, and plays only routine `turn_settle` SFX — **zero celebratory chime, zero VFX!** Meanwhile, `character_window.gd:462-482` already built `play_breakthrough_celebration(false)` (jade-gold pulse), which never triggers during map turns.
- **Concrete Polish Proposal:**
  1. Emit `{"kind": "minor_stage_up", "stages": stages, "points": points, "realm_label": ...}` in `cultivate()` (and stepped `closed_door` steps) whenever `stages > 0`.
  2. On `minor_stage_up`, play `sfx_daodo_notable_unlock` (`-2 dB`), flash a brief jade-gold ring/glow on the top-bar Cultivation `ResourceBox` (respecting `reduced_motion`), and push a styled milestone toast (`"Stage Advanced: Luyện Khí Trung Kỳ · +13 Đạo Đồ pts (Press D)"`).
  3. In `quiet_season_mode == "toast"`, render up to 2 compact non-empty lines (`lines[0]` + first meaningful delta line) so quiet seasons never silently swallow secondary turn outcomes.

### [P1-2] `ToastStack` Deferred-Flush Eviction Bug & Flat Visual/Duration Hierarchy
- **Tag:** `Game Feel`
- **Effort:** `XS–S`
- **Verified Evidence (`HEAD`):**
  - `src/ui/hud/toast_stack.gd:130-138`: Leaving a fight, tribulation, or menu calls `set_deferred_mode(false)`, which flushes `_deferred_queue` in a single-frame loop (`for rec in pending: _show_record(rec)`). Because `MAX_TOASTS = 3` (`L19, 338-340`), whenever 4+ toasts accumulated during a fight or tribulation (e.g., 2 achievements + breakthrough + loot/delta), the oldest toasts are **evicted in `0.0s`** before rendering a single frame.
  - `src/ui/hud/toast_stack.gd:20, 351-355`: Every toast shares a flat `TOAST_SECONDS = 3.0` (too brief for wrapped 2–3 line warnings/achievements) and non-achievement toasts all share `#D4AE5E` gold borders + generic `"Notice"` eyebrows — even when `rec["kind"] == "warning"`.
- **Concrete Polish Proposal:**
  1. Drain `_deferred_queue` progressively (show up to `max_visible` immediately, keep overflow in `_deferred_queue`, and pop the next item whenever an active slot expires in `tick()`) so post-fight/post-tribulation milestones are never dropped.
  2. Differentiate `kind` styling cleanly (`warning` -> cinnabar `#D95B5B` border + `"Warning"` eyebrow; `milestone`/`stage_up` -> jade `#6CC496` border; `achievement` -> gold `#E8C46A`) and scale display duration slightly by content (`3.0s` short / `4.5s` wrapped or achievement / `5.0s` warning).

### [P1-3] Map Travel Camera Disconnection & Missing `Home` Recenter Hotkey
- **Tag:** `Game Feel`
- **Effort:** `XS`
- **Verified Evidence (`HEAD`):**
  - `src/ui/greybox/map_screen.gd:3035-3055` triggers `_map.trigger_travel_ripple(world_pos)` at the destination tile upon arrival, yet `_on_turn_done` (`L5563-5624`) and `_on_window_action_done` (`L7316` for `teleport`/`blink`/`open_abode`) **never glide the map camera** to the player's new location. When zoomed in (`region_zoom`), your cultivator teleports off-screen and the arrival ripple plays invisibly.
  - `src/ui/greybox/map_screen.gd:10170-10195`: No `KEY_HOME` shortcut exists to recenter on the player across the 705-province map.
- **Concrete Polish Proposal:**
  1. When player `location_id` changes after `Travel`, `Teleport`, `Blink`, or `Open Abode`, smoothly glide `_map.jump_to_place(location_id)` (1-frame snap under `reduced_motion`) whenever the destination tile falls outside the inner 60% of the viewport, keeping the arrival ripple visibly centered.
  2. Bind `KEY_HOME` (when no text field has focus) to glide/center the map on the player's current location.

### [P1-4] Living Map (`AliveLayer`) Blind to Evergreen World Cycles & Using Stale 4-Season News Heuristic
- **Tag:** `Both`
- **Effort:** `S`
- **Verified Evidence (`HEAD`):**
  - `src/ui/map/alive_layer.gd:733, 1795-1828`: Landmark pulse rings accept only 3 kinds (`"great_project"`, `"sect_war"`, `"calamity"`).
  - `src/ui/greybox/map_screen.gd:2899-2990` (`_sync_map_world_markers`): Still relies on the pre-Wave-B 4-season `event_news` window (`cur_abs - ev_abs > 4` at `L2972`) for war rings instead of reading live `GameQuery.diplo_war_lens(session)`, and never reads `GameQuery.active_evergreen_cycles(session)`! Active Beast Tides, Open Secret Realms, Grand Auctions, and Great Sect Tournaments have zero animated scroll presence on `AliveLayer`.
- **Concrete Polish Proposal:**
  1. Feed `sect_war` rings in `_sync_map_world_markers` directly from live `diplo_war_lens` active belligerent HQs.
  2. Add 4 lightweight Evergreen World Cycle landmark rings in `AliveLayer` (crimson Beast Tide pulse, celestial teal Secret Realm gate, gilt-gold Grand Auction beacon, cinnabar Sect Tournament ring — crisp static rings under `reduced_motion`) fed from `GameQuery.active_evergreen_cycles(session)`.

### [P1-5] Onboarding Gap for Wave A–C Buildcraft Pillars (`ONBOARDING_HINTS` Frozen at Pre-Wave-A 8 Hints)
- **Tag:** `Gameplay`
- **Effort:** `XS–S`
- **Verified Evidence (`HEAD`):**
  - `src/gameplay/session/advisor_focus.gd:16-83`: Only the original 8 `ONBOARDING_HINTS` exist. Zero contextual F7 hints teach players about:
    - `season_time_used` / focus-yield tax when socializing before `End Turn`;
    - Foreseen **War Room Scouting, Per-Art Guards & Post-Fight Autopsy** (newly shipped in Wave A–C!);
    - **Strategic Map Lenses** (`Diplomacy/War`, `Qi/Danger`, `Trade/Wonders`);
    - **Closed-Door Seclusion & Retreat Wake Toggles**;
    - **`HerbFit` soil affinity** when choosing a Cave Abode.
- **Concrete Polish Proposal:** Add 4–5 crisp F7-gated (`hint_max_shows = 3`, Life-1 auto-only) contextual hints in `advisor_focus.gd` triggered precisely on first encounter (first `season_time_used > 0`, first War Room open, first post-defeat Autopsy, first seclusion eligibility at Lv 5+, first `HerbFit < 0.45`).

---

## P2 — Medium-Impact Pacing, Estate Ergonomics & Late-Game Arcs

### [P2-1] Late-Game 500–2,000y Estate Micro Fatigue: Missing 1-Click "Harvest & Replant" / Per-Plot Auto-Replant
- **Tag:** `Gameplay`
- **Effort:** `S`
- **Verified Evidence (`HEAD`):** `src/ui/windows/abode_screen.gd:1880, 2040-2055` provides `Harvest All` (`harvest(-1)`) and `apply_plant_plan`, but `src/gameplay/session/game_session.gd` has `0` auto-replant support. Across 300–1,000 year *Nguyên Anh* and *Hóa Thần* lives, manually re-seeding 6–12 herb plots every cycle becomes pure click tax.
- **Concrete Polish Proposal:** Add a 1-click **"Harvest & Replant"** action (re-seeding each harvested plot with the same herb species if an owned seed exists) plus an opt-in per-plot **Auto-Replant** toggle in `AbodeScreen`.

### [P2-2] Unpaired `Tâm Ma` Wake-Stop (No Active *Tĩnh Tâm* Meditation Verb) & Missing *Hóa Thần* Lingering Goals
- **Tag:** `Gameplay`
- **Effort:** `M`
- **Verified Evidence (`HEAD`):** Wave B shipped the `tam_ma >= 40` seclusion wake stop (`src/gameplay/session/session_multi_runner.gd:11`), yet `src/gameplay/session/game_session.gd` still has **0** `tinh_tam` / quiet-contemplation meditation verbs (`tam_ma_natural_decay` remains a glacial `0.25`/season) and **0** tracked *Hóa Thần* legacy goals for cultivators who delay Lv 110 Ascension.
- **Concrete Polish Proposal:** Add **Quiet Contemplation (*Tĩnh Tâm Điều Tức*)** as a zero-stone 1-season focus/action (`-6..-12 tam_ma`, slight `dao_tam` steadying) so waking from Heart Demon intrusion immediately presents a meaningful xianxia counter-play, and track 2–3 optional *Hóa Thần* Legacy Goals in `Advisor` for post-Lv 110 lingerers.

### [P2-3] Multi-Season `seal_phu_bao` Audio Repetition (No Pitch Escalation or Final Outcome Payoff)
- **Tag:** `Game Feel`
- **Effort:** `XS`
- **Verified Evidence (`HEAD`):** `src/ui/greybox/map_screen.gd:7209, 7224-7238` + `src/ui/audio/audio_cue_router.gd:617-619`: `multi_begin`, `multi_step`, and `multi_continue` all fire identical `sfx_talisman_brush_seal` cues on every step, including the final resolution step — with zero pitch progression or rupture-vs-completion payoff distinction.
- **Concrete Polish Proposal:** Escalate pitch gently across `multi_step` progress (`0.96 -> 1.04 -> 1.12`) and route final `done == true` seal completion to `craft_talisman` + subtle bell harmonic on success vs `sfx_refine_crack_fail` on failure.

### [P2-4] Nested Tooltip Lock Anticipation Bar (CK3/Victoria 3 Tactile Clarity)
- **Tag:** `Game Feel`
- **Effort:** `XS`
- **Verified Evidence (`HEAD`):** `src/ui/tooltip/tooltip_chain.gd:15, 73-78` tracks exact `L.rest / chain.lock_delay` (`1.0s`), yet `src/ui/tooltip/tooltip_layer.gd` has **0** lock-progress indicators. Players browsing dense Đạo Đồ / Inventory / Combat grids cannot see how close a hover tooltip is to locking unless they watch for the border snap.
- **Concrete Polish Proposal:** Render a sleek 2px antique-brass progress bar along the bottom edge of `HeaderPlaque` in `tooltip_layer.gd` filling from `0% -> 100%` over `L.rest / lock_delay` (hidden/static under `reduced_motion`), giving immediate tactile lock feedback.

---

## P3 — Post-Launch / Nice-to-Have

### [P3-1] Birth Creation Archetype Preview Hint ("What Playstyle Does This Origin/Root Fit?")
- **Tag:** `Gameplay`
- **Effort:** `S`
- **Verified Evidence (`HEAD`):** `src/ui/windows/game_menu.gd:1194-1248` displays origin cards and custom root toggles, but doesn't preview how element count (1-root fast early vs 5-root `9.0×` late-game inversion) shapes pacing when creating a custom `Tự Định` character.
- **Concrete Polish Proposal:** Add a 1-line dynamic root-count pacing note under `CustomElementsBox` in `game_menu.gd` (e.g., *"5 Elements: slow Luyện Khí start (0.3×), huge Nguyên Anh / Hóa Thần scaling (6× / 9×)"*).

### [P3-2] Rapid End-Turn `turn_settle` Audio Softening & Quiet-Season Rhythm Polish
- **Tag:** `Game Feel`
- **Effort:** `XS`
- **Verified Evidence (`HEAD`):** `src/ui/audio/audio_cue_router.gd:596-598` + `assets/data/audio_config.json:896-899`: Repeatedly tapping `Enter` across 5–10 consecutive single-season turns plays `turn_settle` at constant `-1.0 dB` with only `0.03` pitch jitter, creating subtle rhythmic fatigue during early-game cultivation bursts.
- **Concrete Polish Proposal:** Track consecutive `turn_settle` calls within `2.5s` in `AudioCueRouter` and gently attenuate (`-1.5 -> -3.5 dB`) with slight harmonic pitch drift on rapid streaks while preserving full punch on single turns.

### [P3-3] One-Life / Ascension Shareable Chronicle Epitaph Summary Card
- **Tag:** `Game Feel`
- **Effort:** `S`
- **Verified Evidence (`HEAD`):** `src/ui/windows/succession_screen.gd:127-130` & `src/gameplay/session/session_succession.gd:145-166` compose evocative epitaphs and legacy stats, but there is no 1-click **"Copy Chronicle Epitaph"** button (like `Copy seed` in `game_menu.gd:202`) for players finishing a 100-hour *Nhất Sinh* or *Phi Thăng* run.
- **Concrete Polish Proposal:** Add a `Copy Chronicle` button on `SuccessionScreen` / ended-life summary copying Name, Realm, Age, Build Archetype, World Seed, and Epitaph to clipboard.

---

## Cross-Peer Tradeoffs & Questions for Wave 2 Debate

1. **Q1 (Pacing vs. Friction — For `@playtester-rpg`, `@playtester-xianxia`, `@playtester-econ`):** With Waves A–C adding `ModalPreflightWarningPanel`, `FocusComparison`, `War Room`, and 6 Retreat Wake Toggles, where is the exact line between **protective clarity** and **confirmation fatigue**? Specifically: should Batch Brew / Crafting / Refining warn ONLY on *irreversible/high-stakes* conflicts (quest expiry, watched auction, upkeep shortfall) and drop the `partial_season_lost` popup when `< 25%` of the season was used, or keep full strictness?
2. **Q2 (Game Feel vs. Simulation Restraint — For `@playtester-gsg`, `@playtester-battler`, `@playtester-xianxia`):** Now that Evergreen World Cycles, minor-stage breakthroughs, and 54 new Wave A–C actions are live, should we invest first in **audio/VFX/map-pulse payoff & camera follow** (`P0-1, P0-2, P1-1, P1-3, P1-4` — almost all `XS–S`!) so existing features *feel* alive, OR prioritize new mechanical verbs like *Tĩnh Tâm* meditation (`P2-2`) and estate Auto-Replant (`P2-1`)?
3. **Q3 (First-Life Onboarding — For `@playtester-xianxia`, `@playtester-rpg`):** Standing Ruling #4 protects `tan_tu`'s weak starting stats. Do peers agree that changing **only the New Game default pre-selection** from `tan_tu` to `tong_mon` (`game_menu.gd:263`, `XS`) is the cleanest way to improve first-30-minute retention without compromising `tan_tu`'s hardcore underdog fantasy?
