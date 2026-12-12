# Final Clean-Room Pre-Commit Review — *Ten Thousand Daos* (`main` @ `c909417ca` + working tree)

**Reviewers:** `@final-tech-auditor` (Technical / Engine / Parity / Release) & `@final-game-advocate` (Player Experience / Reachability / Xianxia Cohesion)  
**Mode:** 100% clean-room, zero-shared-context audit directly against source code, data JSONs, EN/VI catalogs, Python/WASM/site tooling, and `git diff HEAD` (263 modified files + untracked additions; excluding out-of-scope `zh_CN` bulk translation, `assets/portraits/cast/`, `assets/map/paper_hi/`, and `production/qa/p0-anatomy-audit-2026-12-12/`).  
**Verdict:** **BLOCKED on 1 P0** (`quests_window.gd:305` GDScript 4 parse error). **5 P1** high-ROI pre-commit fixes strongly recommended before tagging v1.0. **12 P2** polish/follow-up items ranked by player impact.

---

## P0 — Ship-Blocking (Must Fix Before Commit)

### P0-1. `super.show_view(...)` called inside a lambda — GDScript 4 parse error
- **Location:** `src/ui/windows/quests_window.gd:300-307` (specifically `:305`)
- **Mechanism:** `sort_opt.item_selected.connect(func(idx: int): ... super.show_view(view, "", locked) ...)`. In GDScript 4 (`GDScriptParser::parse_super()`), `super` is illegal inside a lambda (`Cannot use "super" inside a lambda.`), causing `quests_window.gd` to fail script compilation/load whenever the Quests window is instantiated.
- **Concrete Fix:** Extract the sort selection handler (or the `super.show_view(view, "", locked)` refresh) into a named method `_on_sort_selected(idx: int, skeys: Array[String], view: Dictionary, locked: bool) -> void` on `QuestsWindow` and connect via `.bind(...)`.

---

## P1 — High-Impact Pre-Commit Fixes (5)

### P1-1. Sect War Quests (`qt_p3_war_*`) permanently stop offering after 1 completion per war
- **Location:** `src/gameplay/session/game_session.gd:8773-8793`, `src/gameplay/quests/quest_service.gd:1719-1723`, `src/gameplay/quests/quest_generator.gd:372-374`
- **Mechanism & Player Impact:** `offer_sect_war_quest()` constructs a synthetic `war_fact["id"] = "war_front_%s" % war_key`. When the player completes one war quest, `QuestService` (`:1723`) marks that `fid` in `spent_facts`. Every subsequent `_maybe_offer_sect_war_quest()` for the remainder of that war fails with `no_source_fact`, locking players out of 7 of the 8 new war-front quests during any single war.
- **Concrete Fix:** Suffix the synthetic `war_fact["id"]` with the season index or offer sequence (e.g., `"war_front_%s_%d" % [war_key, s_idx]`) paired with an explicit 1–2 season re-offer cooldown on the war key.

### P1-2. Lv 110 Ascension (`[Ends current life]`) is Choice #0 (hotkey `1`) with zero confirmation
- **Location:** `assets/data/events_hooks.json:132656-132680, 132813-132831` (+ `assets/data/l10n/{en,vi}/events_hooks.json`), `src/ui/windows/centre_window.gd:297-305`
- **Mechanism & Player Impact:** `CentreWindow` maps digit key `1` directly to `Choice_0.pressed.emit()`. Placing the irreversible `ascend_upper_realm` choice at index `0` in both `ev_hook_pinnacle_hoa_than_110` and `ev_hook_pinnacle_ascend_revisit` risks accidentally ending a 100-hour Lv 110 run (permanently in One-Life mode) via a habitual `1` keypress or top-button click when the player meant to continue as a Living Ancestor.
- **Concrete Fix:** Move the `Ascend to the Upper Realm [Ends current life]` choice to the **last** choice index in both templates (and mirror the choice order in `assets/data/l10n/{en,vi}/events_hooks.json`). Optionally add an inline arm/confirm step in `CentreWindow` for choices containing `ascend_upper_realm`.

### P1-3. War-front quest `qt_p3_war_formation_sabotage` renders `{sect}` as `"that person"` in Quests UI
- **Location:** `src/ui/l10n/loc.gd:991-1032`, `src/gameplay/session/game_query.gd:6370-6445`, `assets/data/l10n/{en,vi}/quest_templates.json` (`qt_p3_war_formation_sabotage.offer_text[1]`)
- **Mechanism & Player Impact:** `qt_p3_war_formation_sabotage` is the only quest template using `{sect}`. `QuestGenerator._render_text()` resolves `{sect}`, but `QuestsWindow` re-renders via `Loc.render_quest()` where `_build_quest_subs()` never populates `subs["sect"]`, falling back (`loc.gd:1026-1031`) to `"that person"` (EN) / `"người đó"` (VI) (*"Until the enemy border array falls, that person's advance will remain pinned..."*).
- **Concrete Fix:** Expose `"offerer_sect_name"` in `GameQuery._quest_offer_view()` and `_quest_entry_view()`, and map it to `subs["sect"]` in `Loc._build_quest_subs()` (falling back to `offerer_name` when `offer_kind == "sect"`).

### P1-4. `free_slots_min_cd` parity gap in C++ / WASM build compiler
- **Location:** `native/fight_core/src/build_compiler.hpp:3297-3300, 5320-5360` vs `src/gameplay/combat/fight/{build_file_compiler,fighter_compiler}.gd`, `tools/design/combat_sim/fight.py:358-365,1399-1416`, `site/planner/engine.js:3076-3087,3810-3832`
- **Mechanism & Impact:** GDScript, Python, and Web Planner JS all enforce `free_slots_min_cd` (e.g., `Hundred Weapons Answer` requiring `cooldown >= 10.0` for its free `artifact_active` slot). `build_compiler.hpp` only parses `free_slots` and ignores `free_slots_min_cd`, so C++/WASM direct compilation accepts low-CD `artifact_active` arts claiming that free slot.
- **Concrete Fix:** Parse and store `free_slots_min_cd` per kind on `LibEffectEntry` & `BuildState` in `build_compiler.hpp`, enforce sorted threshold matching in step 10 (`:5322`), and rebuild `fight_core_py.dll` and `site/assets/wasm/fight_core.wasm`.

### P1-5. `The Sky Is Your Array` `carried_ground_share = 1.0` parity gap in Python / C++ / Web Planner
- **Location:** `src/gameplay/combat/fight/fighter_compiler.gd:1158-1172` vs `tools/design/combat_sim/fight.py:1102` & `native/fight_core/src/build_compiler.hpp:3817`
- **Mechanism & Impact:** `fighter_compiler.gd` overrides `life.carried_ground_share = 1.0` whenever `The Sky Is Your Array` is in `held + tech_effects`. `fight.py` pops `_carried_ground` unused, and `build_compiler.hpp` only sets a local `carried_ground` flag without overriding `life.carried_ground_share = 1.0` for raw build files or Web Planner `toBuildFile()` exports.
- **Concrete Fix:** Propagate `The Sky Is Your Array` -> `carried_ground_share = 1.0` in `fight.py` and `build_compiler.hpp` (or express it via a `life` field in `combat_effects.json`).

---

## P2 — Ranked Polish & Edge-Case Fixes (12)

1. **Batch brew (`Brew ×3/×5/Max`) aborts on a single RNG failure** — `src/ui/windows/abode_screen.gd:2092-2096` vs `src/gameplay/session/game_session.gd:3053-3054`. `alchemy_brew_count` only increments on `brew_success`; a failed RNG roll triggers `cur_brews <= _brew_batch_prev_total` and cancels remaining queued brews even when herbs/fuel remain, contradicting `ui.abode.brew_batch_confirm`. *Fix:* Track an explicit craft attempt counter/result or abort only when `!still_craftable || locked`.
2. **`is_sect_at_war` vs `active_wars_for` source-of-truth mismatch** — `src/gameplay/sects/sect_politics.gd:347-363` vs `:367-404, 531-685, 964`. `is_sect_at_war` checks both `srec.wars` and `world:w_wars`, while `active_wars_for` only reads `world:w_wars`; an orphan `srec.wars` entry causes `player_diplomacy_actions` to offer `send_pact_envoy`, which then rejects with `at_war`. *Fix:* Add the `srec.wars` fallback to `active_wars_for` (matching `game_query.gd:2747`).
3. **Sect Diplomacy action result `lines` hardcoded English in VI locale** — `src/gameplay/sects/sect_politics.gd:2887-3270` (`propose_truce`, `rally_war_banner`, `send_pact_envoy`). Matches pre-existing `sect_members.gd` convention (cards, confirms, and Chronicle logs are properly localized EN/VI), but immediate `result["lines"]` feedback is English-only in VI. *Fix:* Localize via `game_ui` PO keys or `EventResolver.pick_reason`.
4. **Lv 110 pinnacle celebration delayed if Lv 110 is crossed via pill/event/quest `tu_vi`** — `src/gameplay/session/game_session.gd:1290,1324,1406` vs `cultivation_rules.gd:147-149`. `_on_pinnacle_reached` (`chance_override: 1.0`) only fires when `add_tu_vi` crosses Lv 110 inside `_pass_season()`; crossing via pill/event falls back to the 25% `on_season_start` roll. *Fix:* Trigger `_on_pinnacle_reached` once in `_pass_season` whenever `PINNACLE_MILESTONE` is set and `ov_pinnacle_hoa_than_110` is not yet set.
5. **14 Prelude Hooks (`ev_hook_p3_prelude_01..14`) lack `year_min`/`year_max` gating against target SWEs** — `assets/data/events_hooks.json:132862+`. Early-era preludes (1208–1216 SWEs) can still fire in Continue-mode Year 1350+ setting dead flags, and Act 7 preludes (1303–1348) can fire ~100 years early. *Fix:* Add `year_max` (`swe_year`) to all 14 preludes and a `year_min` window (e.g., 20–30 years prior) to `07..14`.
6. **`rally_war_banner` grants 4× normal mission contribution-per-stone** — `src/gameplay/sects/sect_politics.gd:36-43, 3065-3081` vs `assets/data/sects_members.json:28` (`contribution_per_cash: 0.25`). 120 Spirit Stones -> +120 contribution + +4 standing + warscore every 2 seasons from Inner Disciple allows wealthy players to farm Elder promotion (3,000 contrib) at 1:1 instead of 4:1. *Fix:* Lower `_RALLY_CONTRIB_GAIN` to ~30–40 or raise cooldown to 4 seasons.
7. **`alchemy_view` `max_craftable` under-counts stacked herbs** — `src/gameplay/session/game_query.gd:3552-3571`. `reserved_herbs[str(raw_hid)] = true` excludes the entire `item_id` after 1 craft regardless of `qty`. *Fix:* Track remaining `qty` per `item_id`.
8. **`_raise_on_talk_hook` consumes `talk_scene_season` on empty pool/miss** — `src/gameplay/interaction/interaction_service.gd:674-676, 708-711`. For generic NPCs (`queue_only = true`), returns `"queued": true` even when `raise_event_hook` queued nothing. *Fix:* Return `"queued": true` only when an event was actually queued.
9. **Previous-pool music track exclusion lost on natural track end** — `src/ui/audio/music_director.gd:739-741` vs `:553`. `_on_track_finished` clears `_current_track` before `_switch_pool_state` reads `_current_track.id` for `_excluded_after_switch_id`, allowing shared tracks (e.g., `war_council_at_the_sect_gates`) to repeat across war->peace switches. *Fix:* Cache `_last_finished_track_id` from `finished_track` (and `stop_music`).
10. **Web Planner `toBuildFile()` hardcodes `talisman_stock: 4`** — `site/planner/engine.js:3878,3894`. Ignores `fight_stock_cap`, `World in a Sleeve` (+1), and `Thousand Talismans` (+2). *Fix:* Derive `talisman_stock` from `calc` matching `fighter_compiler.gd:2094-2097`.
11. **Belt `cleanse_debuffs` slot 0 vs slot 1+ parity nuance** — `native/fight_core/src/effect_runner.hpp:2754-2764` vs `fighter_compiler.gd:674-675` / `fight.py:772` / `engine.js:1278`. Slot 0 uses `V_BURN_PILL` (`belt_pill_mode == 3`, skips `status_cleanse_resist` and `EV_CLEANSED`), whereas slots 1+ lower to `V_CLEANSE`. *Fix:* Align slot 0 with `V_CLEANSE`.
12. **Pre-existing (`c909417ca`) 52 excluded `cast/*__p1.webp` entries still in `portraits.json`** — `export_presets.template.cfg:43` vs `portrait_picker.gd:76-83`. Because `assets/portraits/cast/` is untouched by standing ruling, add a `ResourceLoader.exists()` fallback in `portrait_picker.gd` so exported PCK builds gracefully fall back to base `cast/<name>.webp` rather than returning null for those 52 stage-1 variants.

### Low-Priority Defensive Hardening Notes (Not Blocking)
- `src/ui/audio/combat_sfx_mixer.gd:1656`: Guard `wd.get("tags", [])` with `if wt_raw is Array:` before iterating (matching `:1660-1668`).
- `src/ui/windows/full_screen_host.gd:732-742` & `src/ui/windows/window_host.gd:465-470`: Guard `if not _exiting: return` after `closed.emit(...)` in case a future listener synchronously re-opens a window.
- `src/ui/audio/audio_manager.gd:202-205`: Use `is_instance_valid(...)` or public `clear_stream_lru()` helpers for consistency with `combat_sfx`.

---

## Verified Clean (Read-Only Checks & Audits Passed)

- **Data, L10n & Integrity:** All modified/untracked JSONs parse cleanly; zero mojibake; 100% EN/VI overlay & placeholder parity on all new IDs (`events_hooks`, `events_templates`, `quest_templates`, `meta_achievements`, `ui_terms`); `tools/l10n/lint_strings.py` (0 violations, `C_ui(vi)=1.0`, `C_ui(en)=1.0`, `C_data(P0)=1.0`); `tools/qa/check_event_hooks.py` (15 hooks, 1,151 records, 0 orphaned); `tools/qa/check_world_flags.py` (1,103 setters, 242 scripted events, 1,266 flag refs, 0 errors).
- **Audio, Art & Assets:** 0 missing `res://` paths across `audio_config.json` (61 paths), `sfx_recipes.json` (3,083 stems), `ui_theme_assets.gd`, `art_staff_*` icons, beast portraits, and all changed `src/ui/` files; all 5 audio buses (`Master`, `Music`, `Ambience`, `SFX`, `UI`) valid in `default_bus_layout.tres`; `HardLimiter`/`Compressor` properties valid for Godot 4.7.
- **Core Systems & Save Safety:** `save_store.gd` split read caps (64 MiB compressed / 256 MiB decompressed + 128 MiB warning), `session_succession.gd` Ascension path / karma bonus / achievement trigger, `world_ticker.gd` deterministic post-1349 living eras, `world_ticker_demographics.gd` wild beast replenishment, Market T1 bulk-sell exclusions, Auction Watch/Skip stop guards, Closed-Door live duration preview, Tribulation pacing.
- **Parity, Site, CI & Packaging:** `export_combat_library.py --check` (0 problems), `test_combat_library_ssot.py` (12/12), `test_export_presets_static.py` (6/6), `test_package_windows_release.py` (OK), `test_engine.py` (0 failed), `parity_export.py --check --quick` (10/10 same), `tools/site/build_site.py --check` (0 drift; `wasm_lib.json` byte-exact; `fight_core.wasm` fresh), `tools/site/verify_site.py` (34/34 PASSED), `node --check` on `engine.js`/`shell.js`, `package_windows_release.py` + `LICENSE`/`THIRD_PARTY_LICENSES.txt`, `.github/workflows/{tests,site-pages}.yml`.
