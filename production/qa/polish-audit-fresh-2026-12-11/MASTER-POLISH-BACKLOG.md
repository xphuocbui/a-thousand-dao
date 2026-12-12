# Master Polish Backlog — *Ten Thousand Daos* (`Vạn Đạo Trường Sinh`)

**Wave 2 synthesis by `@polish-critic` (Adversarial Council Chair) — 2026-12-11, `HEAD`**
**Inputs:** only the 6 fresh Wave-1 reports in this folder (`01`–`06`), direct reads of live files on `HEAD`, and one debate round on the swarm board (#14 → #15–#20). No earlier polish audit or backlog was read.
**Standing rulings applied** (`MEMORY.md`): weak `tan_tu` start is intended · no rebalance loops; slightly OP builds are fine (`balance-depth`) · ~27 NA / ~3 HT scarcity · no spatial fight; ally-count records stay parked · no environment conditions · game must run with no LLM · fixed world with authored pre-game history · keep the painted map's fidelity (`paper_hi/`) · paint at low image quality and ask before medium/high · placeholder art stays visibly a placeholder.

**Anchor legend:** ✔ = the Chair re-read the line on `HEAD` (or re-ran the check). **A** = verified by the Wave-1 auditor and defended in the debate, but not re-read by the Chair.

---

## 1. Executive Diagnosis

**What is genuinely strong today (do not regress):**
- **Engineering core:** a single C++17 `FightCore` shared by Godot, Python and WASM (`max_diff ≤ 3.6e-12`); deterministic 5,000-cultivator worldgen in 8.7 s; crash-safe gzip atomic saves (save p95 1.3 s, load p95 1.4 s); zero `TODO`/`FIXME` markers in `src/`; ADR-0006 UI boundary enforced; the release `.exe` boots headless with 0 warnings.
- **Content integrity:** 8,066-node Đạo Đồ graph and 301 Ways with 0 broken edges; 731 named items and 173 sets with 0 broken references; 1,494/1,494 places painted and lore-complete in 3 locales; 1,994/1,994 cast portraits present; 575 audio files and 885 VFX paths with 0 missing files.
- **Craft:** a cohesive Rosewood & Brass UI; the painted near-zoom continent; `SideTreeView` and `TribulationScreen` layouts; strong VI/EN prose with almost no AI clichés; VI/EN L10n CI at 1.0000/1.0000; a deep combat VFX vocabulary; UI scaling that never shrinks text.

**What still holds it back from a 10/10 ship. Five themes, each with one root cause:**
1. **Built but never switched on.** This is the largest theme by far. Finished content and features never reach the player because a single line of wiring is missing:
   - 4 event hooks are never raised, so **221 authored scenes** never fire (90 multi-stage stories, including every Dao-awakening and Đạo Lữ arc).
   - `TribulationScreen` has a finished wave-by-wave reveal behind `step_mode`, and nothing ever turns it on.
   - 22 peaceful map tracks go silent once the player joins a sect.
   - `sfx_way_unlock_guqin` and `tab_switch.ogg` never play.
   - The game's biggest news (Great Projects, sect wars) never reaches the News window.
   - 3 of the 5 Grade-4 formation diagrams can never be obtained.
   - 6 Way nodes that grant `free_slots` do nothing.

   Almost all of these are `$0`, `XS`–`M` fixes.
2. **Item and node cards that promise more than the game does.** One keystone applies only its penalty (*Thousand Talismans*). 18 signature artifacts and 1 Way capstone promise rules no engine runs. 10 Way descriptions cite night, weather or terrain conditions, which break the standing no-environment-conditions rule.
3. **The payoff moment gets stepped on.** At a KO, the verdict card covers the KO flipbook on frame 0, and the win/loss sting plays only when the screen closes. Screen shake moves only the particles. Loudness is inverted in places: a success or ultimate is quieter than a fail or basic attack, `refusal.ogg` is +14 dB hot, and the Master bus has no limiter.
4. **Rough edges in the first 10 minutes and in Settings.** New Game defaults to One Life even though Continue carries the "Recommended" badge. The birth chronicle is dropped when the perk picker opens. Onboarding hints shadow each other. The Settings screen shows a raw `fight_speed` row with `0% / 1% / 1%` labels. `Alt+F4` skips the autosave.
5. **Ship and CI hygiene.** Two CI gates are red on `HEAD` (combat-library SSOT drift, and the `crawl_ui.gd` hang). There is no Credits or third-party licenses screen, and `LICENSE` still reads "Donchitos". The decompressed save read cap is 64 MiB, which could brick very long runs. The `.pck` is 2.65 GiB, with zero-risk savings still available. The world tick is 2.65× slower than its ADR-0014 baseline on the same harness.

**Verdict:** the game is content-rich, technically sound, and mostly held back by wiring and presentation. **About 80% of the player-visible lift sits in `$0`, `XS`/`S` work.** No new system is needed to reach ship quality. The `L` expansions (dynamic era engine, sect diplomacy verbs, ascension) are post-launch options, not polish.

---

## 2. Top 10 "Instant-ROI" Quick Wins (`$0 in-repo`, `XS`/`S`)

| # | FP | Fix | Effort | Why it pays |
|---|---|---|---|---|
| 1 | FP-04 | New Game defaults to `MODE_CONTINUE`, the mode badged "Recommended" (`game_menu.gd:234` ✔) | XS | Stops first-timers from silently starting permadeath on the hardest origin |
| 2 | FP-05 | Set `"step_mode": true` in `_tribulation_view("result")` (`map_screen.gd:9068-9071` ✔), plus calm music once the final wave is survived | XS | Turns the life's climax into a finished wave-by-wave drama with SFX/VFX that already exist |
| 3 | FP-07 | `fight_speed` Settings row: icon, group, `_t("ui.settings.fight_speed")`, `"%gx"` labels, one shared speed list (`game_menu.gd:1856` ✔) | XS | Removes the most visible "unfinished beta" blemish in Settings |
| 4 | FP-10 | Drop `sect_theme` priority 5 → 0 with weight ~0.75 (`audio_config.json:63-69` ✔) | XS | Brings back 22 OST tracks (1/3 of the score) for every sect member |
| 5 | FP-06a | Delay the KO verdict by ~0.85 s and fire `combat_win`/`combat_loss` on the verdict beat (`fight_screen.gd:2437-2446` ✔) | S | Every fight's climax becomes visible and audible |
| 6 | FP-11a | Add `"newsworthy"` to Great Projects, `SectPolitics`, `MapChange`, `ProvincesEvents` (`great_projects_sim.gd:2039` ✔, `event_engine.gd:670` ✔) | S | The living world shows up in the News window at once, including Year 1350+ |
| 7 | FP-09a | Raise `SaveStore.MAX_READ_BYTES` for the decompressed payload to 256 MiB and add a write-side guard (`save_store.gd:10,249` ✔) | XS | Removes a save-bricking risk in long or multi-generation runs |
| 8 | FP-08 | Save on `WM_CLOSE_REQUEST` with `set_auto_accept_quit(false)` (`map_screen.gd:8031-8043` ✔, 0 callers ✔) | S | `Alt+F4` no longer throws away up to 3 seasons |
| 9 | FP-21a | Add SFX for Way Glimpse unlock, Destiny Perk and Mercy, and set the `tab_switch` meta in the tab helpers (`map_screen.gd:7484/7403/4783` **A**) | XS | Three of the biggest story beats stop being silent; a shipped sound gets used |
| 10 | FP-30 | Strip dev jargon from `.po` files (`W6`, `AC-*`, `Bước 13b`, `pb_ready_cd`…) and add the missing `ui.talisman.sealing_exhaustion*` key | XS | No more spec IDs or `[MISSING:]` in player tooltips |

**Runners-up (also `$0`, `XS`/`S`):** FP-13 *Thousand Talismans* trap · FP-16 the 5 special diagrams made obtainable · FP-31 the 10 environment-condition texts (rule compliance) · FP-47 audio stacking guard · FP-55a `_on_world_ready` null-crash guard · FP-45 13 broken SFX fallback paths.

---

## 3. Deduplicated Master Polish Backlog

**Field order for each item:** source IDs · player impact · verified anchors · fix · effort · cost.

### P0 — Fix Immediately (broken live features, CI blockers, large unreachable content)

**FP-01 — 221 authored scenes never fire: 4 hooks are never raised**
- **Source:** NL-01 (the 90/90-unreachable count was defended in debate #19); absorbs part of LF-04
- **Player impact:** 90 multi-stage stories (all 69 Dao-awakening arcs, all 16 Đạo Lữ romance arcs, 4 cast arcs) and 89 hook scenes (33 seasonal, 13 mourning, 34 talk, 9 interaction) are dead. That is 27% of all stories.
- **Anchors:**
  - `interaction_service.gd:535-541` ✔: greet calls only `generate_on_talk` and never `raise_hook`.
  - `event_template_source.gd:1016` ✔: legacy templates file only.
  - `event_engine.gd:150-188` ✔: the story-starter loop is reachable only through `raise_hook`.
  - `game_session.gd:1303` ✔: calls `on_season_start(...)`, never `raise_hook("on_season_start")`.
  - `on_known_death`: 0 occurrences in `src/` ✔.
  - Hook counts ✔: `events_hooks.json` has on_season_start 33, on_talk 34, on_known_death 13, interaction 9; `events_stories.json` has 90 stories starting on on_talk.
- **Fix:**
  1. Raise `on_talk` from `_exec_greet`. `hook_templates()` at `event_template_source.gd:573` ✔ already merges both files.
  2. Raise `on_season_start` with `queue_only:true`, and drop `hooks.on_season_start.chance` from 1.0 to 0.25–0.30 (pacing guardrail conceded in #19).
  3. Raise `on_known_death` when a met or tied NPC dies.
  4. Re-tag the 9 `interaction` templates to `on_talk`, or dispatch them after social verbs.
  5. Add a CI check that every authored hook has an emitter.
- **Effort:** M · **Cost:** `$0 in-repo`

**FP-02 — CI blocker: `combat_library.json` vs `fight.py` SSOT drift**
- **Source:** TR-01, with guardrail from SB (#18)
- **Player impact:** Every push and PR fails `registry-and-python-parity`. Anyone who runs the exporter without `--check` deletes 145 arts, 10 weapon bases and 134 items.
- **Anchors:**
  - Re-ran `export_combat_library.py --check`: `DRIFT …combat_library.json`, exit 1 ✔.
  - `.github/workflows/tests.yml:63` ✔ (blocking).
  - Last commits: `combat_library.json` at `9388f50ff` (today, 16:35); `fight.py` and the exporter at `3d549c4f7` (12-10) ✔.
- **Fix:**
  - **Council ruling: `combat_library.json` is canonical** (668 arts, 32 bases, 731 items, 34 tech effects, matching the Compendium and WASM).
  - Either carry `export_combat_library.py` forward to read the new sources, or retire the reverse check and replace it with a schema/referential-integrity lint.
  - Never regenerate the JSON from the stale `fight.py`.
  - Coordinate with whichever parallel session committed `9388f50ff`.
- **Effort:** M · **Cost:** `$0 in-repo`

**FP-03 — CI blocker: `crawl_ui.gd` hangs past its 90 s watchdog**
- **Source:** TR-02
- **Player impact:** The blocking UI gate (text leaks, overflow, locale switches) hangs, so UI regressions ship unseen.
- **Anchors:**
  - `tools/qa/crawl_ui.gd:40-42` ✔: the `SceneTree` timer cannot fire during a synchronous stall.
  - `tests.yml:362-366` ✔ (blocking).
  - Hang reproduced 2/2 by the auditor (**A**). The Chair did not launch Godot, per the rules.
- **Fix:** Add wall-clock phase checkpoints (`Time.get_ticks_msec()`) and a wall-clock watchdog check at phase and screen boundaries. Then bisect to the stalling screen and fix the stall or infinite rebuild. Target under 45 s.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-04 — New Game silently defaults to One Life (Ironman)**
- **Source:** LF-01
- **Player impact:** The pre-selected mode contradicts the "Recommended" badge on Continue. One early death on the intentionally weak `tan_tu` start then locks the playthrough, disables `F9`, and cuts the player off from Succession.
- **Anchors:** `game_menu.gd:234` ✔ (`_new_mode = MODE_ONE_LIFE`); `game_session.gd:346` **A** (fallback); `map_screen.gd:6868` **A** (`F9` block).
- **Fix:** Default to `MODE_CONTINUE`. Optionally add playstyle tags to the origin cards ("Hardest · Rogue underdog" on `tan_tu`). Starting power is untouched, honouring `weak-start-intended`.
- **Effort:** XS · **Cost:** `$0 in-repo`

### P1 — High-Impact Player Polish

**FP-05 — Heavenly Tribulation (Thiên Kiếp) reveals everything at once, and the storm keeps raging after victory**
- **Source:** LF-03 + SJ-07 (tribulation part); cross-endorsed in #20
- **Player impact:** The climax of a 100–500-year life skips the finished wave reveal, the wave thunder SFX and the lightning VFX. After surviving, battle music and storm ambience keep blasting over the rewards.
- **Anchors:**
  - `tribulation_screen.gd:43,207` ✔: `step_mode` defaults to false.
  - `step_mode` has 0 setters in `src/` ✔.
  - `map_screen.gd:9068-9071` ✔: the result view never sets it.
  - `map_screen.gd:7070-7073` **A**: `in_trib` stays true on the survived result.
  - `music_director.gd:325` **A**.
- **Fix:**
  - Set `step_mode` true for live runs (keep it false for `--shots` and tests) and keep "Reveal All".
  - Once the final wave is survived, clear `in_tribulation` and play `event_special/after_the_tribulation_rain` with calm ambience.
- **Effort:** XS + S · **Cost:** `$0 in-repo`

**FP-06 — The combat climax is covered and blunted**
- **Source:** SJ-03 + SJ-04
- **Player impact:**
  - The 440 px verdict card appears on the KO frame and hides the 840 ms Heaven-Shatter flipbook and the winner flare.
  - The win/loss sting fires only when the screen closes, colliding with `window_close`.
  - Shake moves only the particles, not the portraits, wards or backdrop.
  - The timeline keeps running through hit-stop.
- **Anchors:**
  - `fight_screen.gd:2437-2446` ✔: `_render()` (which shows the overlay) runs before `_trigger_live_ko_climax()`.
  - `fight_screen.gd:5878-5965` ✔.
  - `map_screen.gd:1929-1940` **A**: the sting is wired to `_fight.closed`.
  - `fight_vfx_layer.gd:16152-16170` ✔: shake only moves `vfx_stage`.
  - `current_hit_stop_remaining()` has 0 callers **A**.
- **Fix:**
  - **(a)** Delay the overlay ~0.85 s, skipped on `S`, scrub, `reduced_motion` or headless. Emit `fight_verdict_shown` and play the sting there, with a guard against double-play.
  - **(b)** Apply the shake offset to every camera target through `offset_transform_position`.
  - **(c)** Scale `delta` by 0.08 while hit-stop is active (except at 4×, `reduced_motion` or scrub).
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-07 — Broken Settings row: `fight_speed`**
- **Source:** TR-03 + LF-09 (merged)
- **Player impact:** Settings shows a raw `fight_speed` key under "Accessibility & Tooltips", with options `0% 1% 1% 2% 3% 4%`. The 1.5× and 3× options have no matching combat button.
- **Anchors:**
  - `game_menu.gd:1854-1856` ✔: `str(int(opt))+"%"`.
  - `ui_windows.json:34` ✔ (6 options) vs `fight_screen.gd:58` **A** (4 speeds).
  - `en.po`/`vi.po` already have `ui.settings.fight_speed` **A**.
- **Fix:**
  - Add the key to `SETTING_ICONS` (`sym_speed`), to `SETTING_GROUPS` (`map_interface`) and to `labels`.
  - Format options with `"%gx"`.
  - Use one shared list (`[0.5,1,2,4]`, or 6 buttons bound to keys 1–6).
  - Add the `zh_CN` key.
- **Effort:** XS · **Cost:** `$0 in-repo`

**FP-08 — `Alt+F4` or the window `×` skips autosave**
- **Source:** TR-07
- **Player impact:** Up to 3 seasons of progress are lost silently, despite `autosave_on_quit: true`.
- **Anchors:** `map_screen.gd:8031-8043` ✔: shutdown without a save; `set_auto_accept_quit` has 0 callers ✔.
- **Fix:** Call `set_auto_accept_quit(false)` on interactive runs. On close, run a rolling autosave and then quit, with a guard so a second close forces the quit.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-09 — Save read cap could brick long runs**
- **Source:** TR-08
- **Player impact:** The decompressed payload is already about 27.4 MiB at Year 10, and the read cap is 64 MiB. A multi-century save could write fine and then fail to load as `corrupt_gzip`.
- **Anchors:**
  - `save_store.gd:10` ✔ (`MAX_READ_BYTES = 67108864`).
  - `save_store.gd:248-251` ✔: the cap applies to the decompressed size.
  - The 27.4 MiB figure is from the auditor's `gp-bench` run (**A**).
- **Fix:**
  - **(a) XS:** split the caps (compressed 64 MiB, decompressed 256 MiB) and warn at write time when the decompressed size exceeds half the cap.
  - **(b) M:** run an 800-season save-growth soak, trim non-player `people`/`items` fields, and report the uncompressed size against ADR-0011.
- **Effort:** XS + M · **Cost:** `$0 in-repo`

**FP-10 — Joining a sect permanently silences 22 map tracks**
- **Source:** SJ-01
- **Player impact:** On the main play path, the score collapses to a 3-track loop for the rest of the life.
- **Anchors:**
  - `audio_config.json:63-69` ✔ (`sect_theme` priority 5) vs `:70-93` ✔ (map_peace* at priority 0).
  - `music_director.gd:244-255` ✔: only the highest priority wins.
  - `map_screen.gd:7090-7093` ✔: `sect_key` is always set from membership.
- **Fix:** Priority 0 with weight ~0.75 (preferred), or priority 5 only at the sect seat or with `SectWindow` open.
- **Effort:** XS · **Cost:** `$0 in-repo`

**FP-11 — The living world is invisible: news drops major events, and the Sect window has no diplomacy view**
- **Source:** NL-03 + SB-03 (the P1 slice agreed in #18) + LF-04 (perceived silence after 1349, conceded in #15 and #19)
- **Player impact:**
  - Great Project completions, sect wars, pacts and feuds, secret-realm openings and province disasters never reach the News window.
  - The Sect window never shows wars, allies or truces, even to an Elder or Sect Master.
  - Years after 1349 feel silent even though the simulation keeps running.
- **Anchors:**
  - `event_engine.gd:666-683` ✔: only `newsworthy` or a met person counts.
  - `great_projects_sim.gd:2039` ✔ sets `"news"`, not `"newsworthy"`.
  - `sect_politics.gd` has 0 `newsworthy` **A**; `map_change.gd:125,153,216` **A**.
  - `game_query.gd:2789` **A**: only an `at_war` bool, and the Sect window never renders it.
- **Fix:**
  - **(a) S:** add `newsworthy` to these sources and stop passing the hard-coded `name_en` project name.
  - **(b) S:** return `diplomacy{wars, allies, truces, rivals}` from `GameQuery.sect()` and render a parchment "Diplomacy & Wars" inset in `SectWindow`.
  - Unit tests for `event_news()`.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-12 — 1,496 Vietnamese names show English first ("Rime Lotus (Sương Liên)")**
- **Source:** NL-02 (defended in #19)
- **Player impact:** About 90% of arts, techniques and named items break the immersion of the game's home locale. This contradicts the GDD.
- **Anchors:**
  - `l10n/vi/combat_library.json` ✔ (e.g. `a-branch-in-spring` → `"A Branch in Spring (Xuân Phát Chi)"`).
  - `design/gdd/localization.md:624` ✔ (**AC-L10N-10**: `vi` renders pure Hán-Việt).
  - Names without parentheses are already pure VI (15/70/26) **A**.
- **Fix:** A deterministic normalizer keeps the parenthetical Hán-Việt as the `vi` name in `combat_library`, `items_named` and `items_cong_phap`. Add a lint rule banning `ASCII (VI)` names in `vi`. Leave the EN overlay as is; its bilingual name is the EN convention.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-13 — The *Thousand Talismans* keystone is a pure trap**
- **Source:** SB-01
- **Player impact:** It applies −30% damage to non-talisman arts, but its "first 2 uses free" upside is `pending` with zero code, even though Talismans are shipped.
- **Anchors:**
  - The string `"Thousand Talismans"` appears in `src/` and `native/` only at `native_dao_do_allocator.gd:221` ✔ (a greedy-skip list).
  - `combat_effects.json` holds only the closing record plus `pending` **A**.
- **Fix:** Implement the free stock uses in `FighterCompiler` and the post-fight talisman stock, then remove `pending`.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-14 — 6 headline `free_slots` Way nodes do nothing**
- **Source:** SB-02 (WIRE, #18)
- **Player impact:** *Nine Furnaces*, *Heaven and Earth in a Sleeve*, *World in a Sleeve*, *Hundred Weapons Answer*, *Pill Belt* and *Thrown Pill* cost 20+ points and grant nothing.
- **Anchors:**
  - Every `free_slot_kind` hit in `fighter_compiler.gd` is a read (`:1514`, `:1728`) ✔; the only writer is `build_file_compiler.gd:1629`.
  - `build_file_compiler.gd:1381-1402` ✔ and `build_compiler.hpp:5305+` ✔ already validate the budget.
  - `free_slots_min_cd` has 0 hits anywhere ✔.
- **Fix:**
  - Have `FighterCompiler` emit overflow artifact, escape, feint and palm arts tagged with `free_slot_kind` up to the budget, enforcing `free_slots_min_cd`.
  - Let the belt take `1 + free_slots.pill` pills.
  - Pair with FP-53.
- **Effort:** M · **Cost:** `$0 in-repo`

**FP-15 — Signature artifacts and a Way capstone promise rules no engine runs**
- **Source:** SB-04 (split in #18)
- **Player impact:** Item cards lie about peak buildcraft rewards.
- **Anchors:**
  - `combat_effects.json`: 15 `not_run` effects with `records: []`, and `carried_count: 2` read by 0 engines **A**.
  - Escape is live: `effect_runner.hpp:270` **A**.
- **Fix:**
  - **WIRE (S):** *Cold Feet* and *Beneath Notice* (5 items); *Stone Answers* (ward absorb → `return_damage`); `hs-purple-smoke-furnace`, `pm-ash-seat-censer`, `tx-touchstone`.
  - **REWRITE/RETAG (XS):** *Seal of Full Payment*; *The Sky Is Your Array* becomes a carried-share bonus; the 8 story-key relics become "Lore / Relic Note".
- **Effort:** S + XS · **Cost:** `$0 in-repo`

**FP-16 — 3 of the 5 Grade-4 formation diagrams (plus 2 more) can never be obtained**
- **Source:** SB-05
- **Player impact:** Formation builds hit an endgame wall.
- **Anchors:**
  - `sects_teaching.json` `special` = `[con_bang, thai_cuc_vo_cuc, hon_don, luan_hoi, chu_thien]` ✔.
  - `thai_cuc_vo_cuc` and `chu_thien` appear only in the diagrams and teaching files plus the L10n overlays ✔.
  - `diagrams.gd:85` excludes them **A**.
- **Fix:** Wire each one into an existing reachable source that matches its `taught_by` lore: Thiên Xu Elder/Master rank, high-realm ruins, Great Auction lots, or a tribulation stele.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-17 — Birth chronicle is dropped and rolled roots are hidden during the perk pick**
- **Source:** LF-02
- **Player impact:** The player picks a permanent Destiny Perk without seeing the Linh Căn they rolled, then never sees the arrival chronicle.
- **Anchors:**
  - `map_screen.gd:7313-7316` ✔: returns early and discards `ng_res.lines`.
  - `_build_pending_perk_view` (`:7320`) **A**: no roots passed.
- **Fix:** Pass a roots/Thiên Phú strip to `PerkPickerOverlay`. Cache the chronicle lines and prepend them to the post-perk summary.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-18 — Onboarding hint banner is broken four ways**
- **Source:** LF-06
- **Player impact:**
  - Hovering any element once hijacks the Turn-1 Focus hint.
  - `F1` ignores the hint's target.
  - The Wiki button closes the open full-screen view.
  - The Abode hint is shadowed.
- **Anchors:**
  - `map_screen.gd:10951` ✔ (`_tooltip_opened_once` latch).
  - `map_screen.gd:10955,10959` ✔: the same `open_scr == "abode"` test is used for both keys.
  - `:7695-7698` and `:8006-8010` **A**.
- **Fix:**
  - Show the tooltip hint only while a tooltip is open.
  - Route `F1` to `current_wiki_target()` and allow it in `_full`.
  - Layer the Wiki over `_full` (or use a return stack).
  - Gate on the Abode tab.
  - Dock the hint compactly at 720p.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-19 — Empty Fight Prep modal, no Spar/Challenge odds, and `Space` swallowed**
- **Source:** LF-07
- **Player impact:** Early-game players click through a modal that says "None held" on every fight. Spar odds are hidden. Toggles can't be keyboard-switched.
- **Anchors:**
  - `fight_screen.gd:2594-2606` ✔: `Space` is consumed unless `BeginFightBtn` has focus.
  - `map_screen.gd:4091-4105, 4601, 5191` **A**.
  - `map_screen.gd:4092` passes `{}` odds **A**.
- **Fix:**
  - Auto-bypass when `has_any_prep_options()` is false and odds were already shown on the card.
  - Pass foreseen odds for spar, challenge and quests.
  - Let `Space` reach the focused toggle.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-20 — Inverted loudness and no Master limiter**
- **Source:** SJ-02 (approach agreed in #20)
- **Player impact:**
  - `refusal.ogg` blasts at −8.1 dB against a −22 dB UI median.
  - Ambience beds swing 21 dB.
  - Successes, wins and ultimates are quieter than fails, bids and basic attacks.
  - Clipping is possible.
- **Anchors:** auditor `ffmpeg volumedetect` table (**A**); `default_bus_layout.tres` has zero effects **A**.
- **Fix:**
  - Use gain offsets in `audio_config.json` and `sfx_recipes.json`.
  - Add an `AudioEffectHardLimiter` (−1 dB) on Master and a gentle compressor on SFX.
  - Re-encode only the assets beyond the `_safe_gain_db` +6 dB headroom: `refusal`, `ward_raise_talisman`, and T2/hero stems below −28 dB.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-21 — Silent milestones and an unreachable `tab_switch` sound**
- **Source:** SJ-06
- **Player impact:**
  - Way unlock, Destiny Perk and Mercy play no sound.
  - The tab sound is shipped but never plays.
  - Field, unequip, formation-board, beast and travel actions have no confirmation sound.
- **Anchors:**
  - `audio_cue_router.gd:1071-1078` **A**: binds only `TabContainer`/`TabBar`, and the game has 0 of them.
  - `map_screen.gd:7484-7500, 7403-7410, 4783-4793` **A**.
- **Fix:**
  - **(a) XS:** set the meta in `WindowUiHelpers` tab stylers, and add three `play_sfx` calls.
  - **(b) S:** add `_OK_ACTION_CUES` entries for the 35 unmapped actions, plus a debounced `SpinBox` sound.
- **Effort:** XS + S · **Cost:** `$0 in-repo`

**FP-22 — The Market "Buy" detail pane shows no item stats**
- **Source:** UV-03 (defended in #17)
- **Player impact:** The player can't see what an item does before spending; about 45% of the pane is blank.
- **Anchors:** `market_window.gd:1330-1423` **A**: `_build_buy_detail` never embeds `ItemCardView`.
- **Fix:** Embed a compact scrollable `ItemCardView` in the buy, sell and pavilion details, reusing the Inventory component.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-23 — Colourblind mode is bypassed (first slice)**
- **Source:** UV-01 (slice from #17)
- **Player impact:** Red-green polarity cues ignore `colourblind = red_green` in every tooltip link and in the core polarity bars.
- **Anchors:** `link_style.gd:35-49` **A**; `economy_window.gd:43-44,1926`, `sect_window.gd:14,1223-1226`, `relationships_window.gd:342-345`, `outliner_panel.gd:269,407,569`, `province_window.gd:1784,1798,2885` **A**.
- **Fix:** Add CB overrides to `LinkStyle.style_of()` and switch these 5 windows to `RosewoodTheme`'s semantic CB helpers. The remaining windows and the site are FP-44.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-24 — No Credits or third-party licenses; template boilerplate in `LICENSE`/`README`**
- **Source:** TR-05
- **Player impact:** A 1.0 legal blocker: the Godot MIT notice, font licenses and godot-cpp notice are not shown anywhere.
- **Anchors:** `LICENSE:3` ✔ ("Copyright (c) 2026 Donchitos"); `game_menu.gd:70` **A** (no credits page).
- **Fix:**
  - Add a `credits` page to `GameMenu` (Title and Pause) showing the version, credits, `Engine.get_license_text()` and the font/godot-cpp licenses.
  - Ship `THIRD_PARTY_LICENSES.txt`.
  - Rewrite `LICENSE` and `README` (the user decides the license terms).
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-25 — `.pck` packaging: zero-risk savings**
- **Source:** TR-06 (trimmed and guardrailed in #16 and #17)
- **Player impact:** A 2.65 GiB download. These steps remove about 30+ MiB plus brittle hacks, with no visual risk.
- **Anchors:**
  - `export_presets.cfg:43` ✔: hand-written list excluding 61 dead `__p1` portraits.
  - `map_paper_overview.jpg.import` `compress/mode=0` **A** (33.7 MiB).
  - `.console.exe` shipped **A**.
- **Fix:**
  - Import the overview as lossy.
  - Delete the 61 unreferenced `__p1` files and remove the exclusion hack.
  - Add `package_windows_release.py`: export, strip the console wrapper, `verify_export_pck`, bundle licenses, zip.
  - **Guardrail:** do not recompress `paper_hi/` (BPTC → lossy would cost ~4× VRAM and risk fidelity) or the portraits (banding risk on low-quality paintings) without A/B crops judged by the user's eye. That work is FP-77.
- **Effort:** S · **Cost:** `$0 in-repo`

**FP-26 — Wiki and Codex bypass L10n; broken first glossary link; developer copy shown to players**
- **Source:** NL-06
- **Player impact:**
  - VI and ZH players get walls of English in the F1 Wiki and the X Codex.
  - The first glossary entry links `[[dao_nguyen]]` to a dead page.
  - Formations show the developer note "Not obtainable yet…".
- **Anchors:** `wiki_data.gd:515-524, 401-442, 378, 579-588, 733` **A**; `glossary.json` `terms[0]` **A**; `meta_codex.json` has no overlay **A**.
- **Fix:**
  - **(a) XS:** add the `dao_nguyen` term (or retarget the link) and replace the line-733 copy with a localized diegetic line.
  - **(b) M:** add `resolve_data()` for traits, items, realms, elements and formations; localize `Diagrams.rule_words`; add a `meta_codex` overlay; replace the hard-coded `codex.gd` builders with `.po` templates.
- **Effort:** XS + M · **Cost:** `$0 in-repo`

**FP-27 — About 60 `log_event` calls bake raw VI or EN prose and snake_case IDs**
- **Source:** NL-04 + LF-08(c) (the `"Spar (foreseen): VICTORY"` line)
- **Player impact:**
  - EN and ZH players read Vietnamese deeds; VI players read English Dao capstones.
  - Raw slugs (`dao_lu`, `timed_out`, `region_id`) appear in prose.
- **Anchors:**
  - `interaction_service.gd:1182-1188` ✔ (hard-coded "giao đấu / luận bàn") and `:1196` ✔ (hard-coded English).
  - `sect_politics.gd` (18 calls), `dao_way.gd:2280,2617`, `game_session.gd:2458` **A**.
- **Fix:** Migrate the calls to W10 `text_key`/`text_params` with `history.*` templates in 3 locales, resolve slugs through `Loc`, and add a CI check for `log_event` without `text_key`.
- **Effort:** M · **Cost:** `$0 in-repo`

**FP-28 — `zh_CN` (Beta) ships ungated with large gaps (code slice)**
- **Source:** NL-05 (split in #19)
- **Player impact:** In `zh_CN`, 461 cast voices vanish (there is no per-entry fallback), 4 `{other}` tokens are dropped, and the game shows an EN/ZH patchwork.
- **Anchors:** `loc.gd:405-410` **A** (returns the overlay wholesale); `l10n_config.json:enabled_locales` **A**.
- **Fix:**
  - **$0 XS:** merge the `npc_dialogue_lines` overlay per entry, fix the 4 tokens, add ZH news keywords, and either show a clear "Beta" opt-in or hide the locale until it is translated (user's call).
  - Full translation is FP-62.
- **Effort:** XS · **Cost:** `$0 in-repo`

**FP-29 — Closed-door retreat wall and stale preview**
- **Source:** LF-05
- **Player impact:**
  - Picking 1y, 3y, 5y or 10y leaves the gain, upkeep and risk chips showing the old duration.
  - At Kết Đan and above, 10 years is the cap, stepped at 0.18 s per season.
- **Anchors:** `map_screen.gd:11380-11391` ✔ (only the title updates); `CLOSED_DOOR_YEAR_CHOICES` at `:382` **A**.
- **Fix:**
  - **(a) S:** re-query `focus_previews` and rebuild the chips on pick.
  - **(b) S:** add realm-scaled 25y/50y and "Until bottleneck" choices.
  - **(c) S:** add a faster stepping mode that respects every stop.
- **Effort:** M (total) · **Cost:** `$0 in-repo`

**FP-30 — Dev jargon in `.po` files and a missing L10n key**
- **Source:** NL-08
- **Player impact:** Players see spec IDs (`W6`, `AC-TG-26`, `Bước 13b`) and code variables in tooltips, and a missing key can show a `[MISSING:]` sentinel.
- **Anchors:** 27 strings across 3 `.po` files **A**; `locale_format.gd:393-401` **A** (`ui.talisman.sealing_exhaustion*` absent).
- **Fix:** Scrub to diegetic text, add the missing keys, and add a denylist regex to `lint_strings.py`.
- **Effort:** XS · **Cost:** `$0 in-repo`

**FP-31 — 10 Way texts cite night, weather or terrain (standing-rule violation)**
- **Source:** SB-13, **upgraded P3 → P1** because it breaks the `no-environment-conditions` ruling in shipped text
- **Player impact:** Tooltips mislead the player about how the build works.
- **Anchors:** `combat_effects.json:74688` ✔ ("Travel at night…"), `:93990` ✔ ("Weather events…"), `:153670` ✔ ("+12% stealth during night exploration").
- **Fix:** Rewrite the 10 rule texts (and their 3-locale overlays) to state the real unconditional effect, keeping the imagery as flavour.
- **Effort:** XS · **Cost:** `$0 in-repo`

### P2 — Craft, Ergonomics & System Shine

| FP | Source | Player impact | Anchors | Fix | Effort | Cost |
|---|---|---|---|---|---|---|
| FP-32 | TR-04 (**P1→P2** pending a release-build number) | Season tick is 192.8 ms mean / 396 ms p99, 2.65× the ADR-0014 baseline of 72.75 ms on the same editor_debug harness; worldgen went from 3.84 s to 8.68 s | `world_ticker.gd:1190-1220` **A**; `bootstrap.gd:12` loads an excluded `tools/perf/` profiler **A** | Profile and stagger the `S8_interact_events` spike (CastLife/EventEngine yearly scan); confirm native `S2_people`; make the release profiler loadable; add a scheduled perf check | M | $0 |
| FP-33 | LF-08 (**trimmed P1→P2**: the fatal-challenge part is debunked) | The reply panel spoils the spar/challenge result before playback; challenge reuses the spar subtitle | `map_screen.gd:4130` ✔ (`show_reply` before the fight), `:4148` ✔ (one subtitle) | Defer the reply to `_fight.closed`; give challenge its own subtitle | XS | $0 |
| FP-34 | LF-10 | No `M`/`T` hotkeys; `Enter` doesn't confirm Focus or close an ended fight; `Space` replays an ended fight; Mercy has no `1`/`2`; `F5`/`F9` are dead in full-screens | `map_screen.gd:5002-5024, 7626-7690`, `centre_window.gd:290-311`, `fight_screen.gd:2634-2686` **A** | Bind the keys; `R` for replay; route F-keys in `_full` where safe | S | $0 |
| FP-35 | LF-11 | Alchemy takes 2 clicks per pill; no bulk-sell of common loot | `abode_screen.gd:2135-2159`, `market_window.gd:1588` **A** | ×1/×3/×5/Max brew; safe "Sell all common T1 surplus" with exclusions | M | $0 |
| FP-36 | LF-12 | A Turn 1–12 orientation gap for the intentionally weak start | `game_session.gd:400-409`, `map_screen.gd:4071` **A** | Dismissible 4-item "First Steps" card plus a Practice Fight nudge (starting power untouched) | S | $0 |
| FP-37 | UV-02 (**P1→P2** until it reproduces on HEAD; screenshot taken at 03:26, HEAD at 17:25) | Đạo Đồ hover card balloons with empty space | `dao_do_screen.gd:2366-2380` ✔ (`_reposition_card` measures again without width-locking the wrapped labels) | Get one HEAD screenshot; if it reproduces, set label `min.x = inner_w` and reset the scroll min before measuring | S | $0 |
| FP-38 | UV-04 (**P1→P2**, needs a fresh screenshot) | Event-card prose clipped mid-line | `centre_window.gd:607-646` **A** | 5-line minimum at ≥900p, snap to whole lines, bottom fade | S | $0 |
| FP-39 | UV-06 | Far zoom: dark letterbox, the Thiên Xu realm title collides with its seat nameplate, forest-province names are low contrast | `map_view.gd:1093-1095, 2225-2265, 2722-2743` **A** | Paper-sea backdrop *outside* `map_rect`; suppress the duplicate nameplate; stronger halo. **Guardrail:** no change to the painted tiles themselves | S | $0 |
| FP-40 | UV-07 | Kim root bar at 1.25:1 contrast; Compendium below WCAG AA; site Kim colour differs from the game's | `character_window.gd:3000-3007`, `site/assets/theme.css` **A** | Iron-slate Kim fill; raise `--text-dim`/`--crimson`; align element tokens | S | $0 |
| FP-41 | UV-09 | Damage numbers sit on the portrait bezel; formation headers wrap unevenly | `fight_screen.gd:7458-7479` **A** | Move numbers inward; clip headers to one line plus a tooltip | XS | $0 |
| FP-42 | UV-10 | No search or sort in Sect roster and Quests; no `Ctrl+F` in Barter, Auction, Beasts | per-window matrix **A** | Add `Ctrl+F` handlers, roster search and sort, quest sort | S | $0 |
| FP-43 | UV-11 | Unclear affordances: Abode jump bar, Succession toggles, Codex "Known" shown in warning red, Tribulation pool clipped | `abode_screen.gd:789-805`, `succession_screen.gd:864-891`, `codex_window.gd:404` **A** | Standard buttons, semantic-good tint, active-section underline, scroll fade | S | $0 |
| FP-44 | UV-01 remainder | Colourblind bypass in Abode, Centre, Beasts, Refining, WayGraph, Tribulation and the site | per-file list **A** | Centralise in `RosewoodTheme`; site `data-cb` toggle | M | $0 |
| FP-45 | SJ-05 (**P1→P2**; ward-stem precedence is deliberate, low-pass bus dropped) | 13 hard-coded fallback SFX paths point to non-existent files, so fallback recipes play silence | `combat_sfx_mixer.gd:255` ✔ (`"combat/ward_%s"`), `:1561-1649` **A** | Repoint to the real subfolder stems | XS | $0 |
| FP-46 | SJ-07 remainder | Succession plays triumphant music; title screen plays outdoor ambience; the pause menu doesn't duck; workshops and Barter use the wrong ambience | `map_screen.gd:7153-7154, 7102-7149` **A** | Prefer a calm track on Succession; title → no ambience; pause → −4 dB duck; route the pools | S | $0 |
| FP-47 | SJ-09 | `toast_notify` steps on action SFX; `button_click` stacks under `window_open`; belt-pill sound bypasses the mixer | `map_screen.gd:5359`, `fight_screen.gd:4219-4225` **A** | Guard on `played_action_cues`; silent meta on opener buttons; `belt_pill` mechanic cue | XS | $0 |
| FP-48 | SJ-10 | Close is an instant pop-off; full-screen backdrop flashes black; music widget shows "Playing" during silences | `full_screen_host.gd:526-529, 596-604`, `music_director.gd:584-598` **A** | Fade the backdrop with the screen; 0.10 s exit fade; emit `track_ended` | S | $0 |
| FP-49 | SJ-11 | No VFX on Đạo Đồ allocation, field harvest or beast hatch; Tribulation can run on an unconfigured SFX mixer | `dao_do_screen.gd` (0 calls), `tribulation_screen.gd:266-269` **A** | Call `configure_combat_sfx` at MapScreen startup (XS); add 3 local celebration bursts | S | $0 |
| FP-50 | SB-08 | Python sim, native packer and Compendium planner miss side trees, belt pills and `art_tag_grant` | `fight.py`, `_native_pack.py`, `site/planner/engine.js` **A** | Port the fields; export side trees; wire the planner. Do this after FP-02 settles the SSOT | M | $0 |
| FP-51 | SB-09 (mapping part) | Phantom `"dao"` side-tree base; 15 weapon bases fall back to the caster tree | `dao_do_side_trees.json`, `side_tree.gd:89-97` **A** | Data fix: remove `dao`, map the martial bases and the 3 families | XS | $0 |
| FP-52 | SB-11 | 43 balanced `part_common` arts can never be obtained | `item_factory.gd:414-432` **A** | Grade-2 roll pool or cheap basic manuals | S | $0 |
| FP-53 | SB-12 | Only 6 of 34 recipes can go on the belt; nothing for late realms | `items_recipes.json`, `fighter_compiler.gd:448-473` **A** | Add `combat_belt` specs to 4–6 existing mid/late recipes (pair with FP-14) | S | $0 |
| FP-54 | SB-10 | The 44 wild beasts deplete and never respawn; spirit insects have no presence in the wild | `world_ticker_demographics.gd:121-168` **A** | Light replenishment pass to ~40–60 beasts; 4–6 repeatable den/nest hooks | M | $0 |
| FP-55 | TR-09 | (a) A failed boot job hard-crashes `_on_world_ready`; (b) the window freezes on cold boot before frame 1 | `map_screen.gd:938-944, 988-1012`, `:502-578` **A** | (a) XS guard matching `_on_start_new_game_done` (`:7309` ✔); (b) S branded splash frame plus deferred load | XS + S | $0 |
| FP-56 | TR-10 | The public Characters page loads 38.7 MiB synchronously and exposes internal dev QA scores | `site/characters/index.html` **A** | Put review panels behind `?dev=1` and lazy-load them; lazy cross-reference bundles; dist size check | M | $0 |
| FP-57 | TR-11 (build-scoring part conceded) | PRs that edit `assets/**` skip site verification, so the Pages deploy breaks on `main`; no export gate | `tests.yml:141` ✔ | Widen the path regex; static check of the export preset; optional tag-triggered export job | S | $0 |
| FP-58 | TR-13 + UV-14 | 26.85 GiB of bogus imports from `tools/asset-pipeline/` (developer velocity only) | `tools/asset-pipeline/.gdignore` absent ✔; `_src` already excluded from export ✔ | Add `.gdignore`, delete the 10,296 sidecars, rebuild imports | XS | $0 |
| FP-59 | NL-07 | 123 branches in 68 scripted world events require `ov_*` flags that nothing ever sets | `world_scripted_events.json` (e.g. `ov_cr_desert_toll_truce` appears only in that file ✔) | Rebind to live flags where they match; flag-integrity CI check; new prelude hooks are FP-74 | M | $0 |
| FP-60 | NL-09 | Hóa Thần players roll Luyện Khí pulses; 6 of 232 templates are `npc_capable`; `Narrator` hard-codes VI | `narrator.gd:151-172` **A** | Realm-relevance weighting; tag ~25 more templates; route Narrator through `DialogueVoice` | S | $0 |
| FP-61 | LF-04 (narrow slice, #15) | Reaching Lv 110 Hóa Thần Đại Viên Mãn passes with no acknowledgment | `cultivation_rules.gd:87-88` **A** | One authored pinnacle milestone event plus a Codex/achievement mark (no ascension system) | S | $0 |
| FP-62 | NL-05 (translation) | `zh_CN` has 413 UI keys, 1,951 Tier-2 records and 667 lock hints untranslated | `zh_CN.po`, `l10n/zh_CN/` **A** | Batch-translate with `translate_zh_batch.py`, then re-subset the CJK font. Do this only if `zh_CN` ships at 1.0 | L | **[API ~$8–15]** |
| FP-63 | UV-05 (**P1→P2**, #15) | 4 staff arts fall back to the element icon; 8 named beasts reuse family paintings | `assets/icons/arts/` has no `staff*` files ✔; `combat_library` has the 4 staff arts ✔; `vfx_recipes.json:49741` ✔ | Paint 4 icons at low quality; index or paint the 8 beasts | XS | **[API ~$0.08]** |

### P3 — Optional / Expansion / Post-Launch

| FP | Source | What | Effort | Cost |
|---|---|---|---|---|
| FP-64 | UV-08 | Expand the most-used `type` portrait buckets from 1 to 3 variants; paint the 33 missing `__p2` featured-cast portraits; vary the P2 pose prompts | M | **[API ~$1.10–1.50, low quality]** |
| FP-65 | SJ-13 | Succession elegy (1–2 tracks); extra ambience beds for abode, market and winter; Mercy and field foley stings | S | **[API ~$3–8]** |
| FP-66 | SJ-08 (**corrected**) | Resample the 37 tracks at 192 kHz to 44.1 kHz: saves ~7–22 MB, not 45–60 MB; mainly a decode CPU/RAM win. Add LRU caps to the stream caches | S | $0 |
| FP-67 | SJ-12 | Taper stacked-ward opacity; no clash flipbook under `reduced_motion`; per-weapon basic-attack stems | XS | $0 |
| FP-68 | UV-12 | Raise 10–11 px overrides to a 12 px floor; fit all 6 THIÊN PHÚ cards at 1080p | S | $0 |
| FP-69 | UV-13 | Use the 2× theme textures when `UiScale ≥ 1.5` | S | $0 |
| FP-70 | SB-07 (**P2→P3 watch**, #18) | Hóa Thần formation lay fuel of 15k–70k LT per fight. Re-check only with live HT purse telemetry; no rebalance round (`balance-depth`) | XS | $0 |
| FP-71 | SB-14 | "Call In Favour" verb; clan attitude ripples | M | $0 |
| FP-72 | SB-03 (expansion) | War-front missions; Elder/Master diplomacy verbs | L | $0 |
| FP-73 | LF-04 (expansion) | Dynamic era event engine for 1350+; Ascension (Phi Thăng) capstone | L | $0, or **[API ~$15–30]** for authored late-era content |
| FP-74 | NL-07 / NL-09 (authoring) | New prelude hooks that set the `ov_*` flags; 20–30 Kết Đan+ pulse events | M | **[API ~$3–6]** + **[API ~$3–5]** |
| FP-75 | LF-13 | Auction: star a lot and skip to it | S | $0 |
| FP-76 | TR-14 | One Life F5/load messaging; written 1.0 save-compatibility contract; "Reset settings to defaults" | S | $0 |
| FP-77 | TR-06 (guardrailed) | Portrait/place mipmap and quality tuning; `paper_hi/` format study. **Only with A/B crops and a VRAM measurement, judged by the user's eye** | M | $0 |
| FP-78 | SB-09 (content) | 2–4 named items each for staff (`con`), spear (`thuong`), bow (`cung`) and hammer (`bua_ren`) | M | $0 (hand-authored) |

---

## 4. Adversarial Council Debate Ledger

| Wave-1 ID | Verdict | Reasoning (evidence) |
|---|---|---|
| **TR-12** | **KILLED** | Godot 4 removes connections when the receiver is freed, so the `size_changed` connection doesn't leak; it is style only. Conceded in #16. |
| **UV-14** | **DEBUNKED (ship impact) → merged into FP-58** | `export_presets.cfg:43` ✔ already excludes `assets/icons/dao_do/_src/*`. Only the repo/import overhead is left. Conceded in #17. |
| **SB-06** (Way respec) | **KILLED as polish; gated on the user** | `docs/architecture/adr-0016…md` (Constraints) ✔: "**No respec** … bought Way nodes are permanent." Reversing that needs a user ADR decision. Raised by `@tech-release-auditor` in #16. |
| **LF-08** | **PARTLY DEBUNKED → FP-33 (P2/XS)** | `_exec_spar` serves both verbs and forces `player.alive = true` (`interaction_service.gd:1160-1166` ✔, AC-NI-17), so a fatal Challenge is unreachable and the "non-lethal" subtitle is accurate. The pre-playback spoiler is real. The hard-coded EN line was merged into FP-27. Conceded in #15. |
| **SJ-05** | **DOWNGRADED P1→P2, trimmed to FP-45** | Material-first ward routing is pinned by `vfx_sfx_recipe_test.gd:3439-3452` ✔ (deliberate). All 2,143 `lowpass_hz` values are 11.5–18 kHz, so a 2200 Hz bus would muddy the mix; that proposal is dropped. The 13 broken fallback paths stay. Conceded in #20. |
| **TR-11** | **TRIMMED** | `continue-on-error` is documented at `tests.yml:102-105` ✔ as 2 benign calibration shifts, which is deliberate. The site path regex and the missing export gate stay (FP-57). Conceded in #16. |
| **SB-07** | **DOWNGRADED P2→P3 watch** | `linh_thach_max` is a budget cap, not the purse. There is no HT purse telemetry, and a retune now would open a rebalance round (`balance-depth`). Conceded in #18. |
| **LF-04** | **SPLIT: era engine → P3 (FP-73); Lv110 milestone → P2 (FP-61)** | The pre-game history ending at 1349 follows the fixed-world ruling; the simulation keeps running after it. The perceived silence is NL-03 dropping news plus NL-01's dead seasonal hooks. #15 and #19 agree. |
| **SB-03** | **SPLIT: view slice → P1 (FP-11); war/diplomacy verbs → P3 (FP-72)** | `L` new feature work is not polish. Rendering the existing simulation is S. Agreed in #18. |
| **NL-05** | **SPLIT: $0 code slice → P1 (FP-28); translation → P2 [API] (FP-62)** | `zh_CN` is Beta. The fallback merge prevents silent voice loss for $0. Agreed in #19. |
| **TR-06** | **GUARDRAILED + split** | `paper_hi/` BPTC → lossy would mean ~4× VRAM per tile and a fidelity risk (MEMORY: preserve the painted map). Portrait recompression risks banding on low-quality paintings (`@ui-visual-auditor`, #17). Only zero-risk items stay in P1 (FP-25); the rest are P3 behind the user's eye (FP-77). |
| **TR-04** | **DOWNGRADED P1→P2 (FP-32), pending a release number** | It is a real 2.65× regression on the ADR harness (#16), but the release build hasn't been measured and the release profiler path is excluded from the export. |
| **UV-02, UV-04** | **DOWNGRADED P1→P2 pending a HEAD screenshot** | The evidence screenshots date from 03:26 and HEAD from 17:25 (#17). `_present_card` (`dao_do_screen.gd:2349-2355` ✔) does reset the minimums, so the "never reset" claim was half-true. |
| **UV-05** | **DOWNGRADED P1→P2 (FP-63)** | The fallbacks degrade gracefully and the fix costs ~$0.08. Raised by `@loop-feel-auditor` in #15. |
| **SJ-08** | **DOWNGRADED P2→P3; estimate corrected** | A measured re-encode saves 7–22 MB, not 45–60 MB (#20). |
| **SB-13** | **UPGRADED P3→P1 (FP-31)** | Shipped text breaks a standing user ruling (`no-environment-conditions`); the fix is XS. |
| **LF-01** | **CONFIRMED P0 (FP-04)** | `game_menu.gd:234` ✔. XS fix with high first-session impact. |
| **NL-01** | **CONFIRMED P0 with a pacing guardrail (FP-01)** | 90/90 stories confirmed unreachable after checking direct starts (#19). `on_season_start` chance must drop to 0.25–0.30, with `queue_only`. |
| **TR-01** | **CONFIRMED P0, plus an SSOT ruling (FP-02)** | Re-ran it: exit 1 ✔. `combat_library.json` is canonical (#16, #18); never regenerate it from `fight.py`. |
| **SJ-01, LF-03, SJ-03, SJ-04, TR-03, TR-07, TR-08** | **CONFIRMED** | Each anchor was re-read by the Chair (✔ in §3). |
| **LF-09 + TR-03** | **MERGED → FP-07** | Same root cause: `fight_speed` is missing from three `game_menu.gd` tables, plus a mismatched options list. |
| **SB-03 + NL-03 (+ LF-04, NL-07)** | **MERGED → FP-11** | One root cause: the living-world simulation isn't surfaced (news flags plus the Sect window). |
| **UV-14 + TR-13 (+ TR-06 hygiene)** | **MERGED → FP-58 / FP-25** | Repo/import hygiene is separate from the shipped `.pck`. |
| **SJ-03 + SJ-04 (+ LF-08 timing)** | **MERGED → FP-06** | One fight-climax timing pass in `fight_screen` and `fight_vfx_layer`. |
| **LF-03 + SJ-07 (tribulation)** | **MERGED → FP-05** | `step_mode` unlocks `trib_wave_reveal` and the lightning; the music transition is paired with it (#20). |
| **NL-04 + LF-08(c)** | **MERGED → FP-27** | Same W10 `text_key` migration. |
| **SB-02 + SB-12** | **LINKED (FP-14 ↔ FP-53)** | A multi-pill belt needs both the compiler wiring and the recipes. |
| **SB-04** | **SPLIT wire / retag (FP-15)** | Recommendation per item from #18: card text must never lie. |

---

## 5. Recommended Execution Roadmap & Modular Cost Breakdown

**Hub rule:** `map_screen.gd` (11k+ lines), `fight_screen.gd`, `game_menu.gd`, `tests.yml`, `combat_effects.json` and the `.po` catalogs get **exactly one owner per wave**. Lanes inside a wave touch disjoint paths. Run targeted tests per lane and the full suite at each wave end (`run-tests-less`). Every player-visible change gets a retained screenshot in `production/qa/evidence/`.

### Wave A — Unblock CI + P0 + the quick wins (all `$0`)

| Lane | Owns (disjoint) | Items |
|---|---|---|
| A1 CI/tools | `tests.yml`, `tools/design/combat_sim/export_combat_library.py`, `tools/qa/crawl_ui.gd` | FP-02, FP-03, FP-57 |
| A2 Events | `interaction_service.gd`, `event_engine.gd`, `event_template_source.gd`, `game_session.gd` (hook raise sites), `events_hooks.json` | FP-01 |
| A3 Menu | `game_menu.gd`, `ui_windows.json`, `.po` keys for those rows | FP-04, FP-07, FP-24 |
| A4 MapScreen #1 | `map_screen.gd` only | FP-05 (view + music ctx), FP-08, FP-55a, FP-21a handlers, FP-47 toast guard, FP-06 sting rewire |
| A5 Fight | `fight_screen.gd`, `fight_vfx_layer.gd` | FP-06, FP-19 (Space key + odds consumer), FP-41 |
| A6 Audio | `audio_config.json`, `sfx_recipes.json`, `default_bus_layout.tres`, `combat_sfx_mixer.gd`, `audio_cue_router.gd`, `window_ui_helpers.gd` | FP-10, FP-20, FP-45, FP-21 (tab meta + cue map) |

### Wave B — Make the content honest + the world visible (all `$0`)

| Lane | Owns | Items |
|---|---|---|
| B1 Combat compiler | `fighter_compiler.gd`, `build_file_compiler.gd`, `build_compiler.hpp`, `combat_effects.json`, `items_recipes.json` | FP-13, FP-14, FP-15, FP-53, FP-31 (rule texts in `combat_effects.json`/`dao.json`) |
| B2 World/news/sect | `great_projects_sim.gd`, `sect_politics.gd`, `map_change.gd`, `provinces_events.gd`, `game_query.gd` (sect), `sect_window.gd`, `discovery.gd`, `dao_way.gd` (log lines) | FP-11, FP-27 |
| B3 L10n data | `assets/data/l10n/**`, `assets/l10n/ui/*.po`, `loc.gd`, `wiki_data.gd`, `codex*.gd`, `glossary.json`, `tools/l10n/lint_strings.py` | FP-12, FP-30, FP-28, FP-26 |
| B4 Content reach | `sects_teaching.json`, `diagrams.gd`, `item_factory.gd`, `dao_do_side_trees.json`, event/quest grant data | FP-16, FP-52, FP-51 |
| B5 Save/packaging | `save_store.gd`, `world_ticker_profile.gd`, `export_presets*.cfg`, `*.import`, `tools/build/`, `.gdignore` | FP-09, FP-25, FP-58 |
| B6 MapScreen #2 | `map_screen.gd`, `perk_picker_overlay.gd`, `onboarding_hint_banner.gd`, `focus_comparison.gd` | FP-17, FP-18, FP-29, FP-33, FP-19 (prep bypass + odds producer) |

### Wave C — UI and sensory craft, systems shine (all `$0`)

| Lane | Items |
|---|---|
| C1 UI windows | FP-22, FP-23 → FP-44, FP-42, FP-43, FP-40 (game part), FP-68 |
| C2 Map/Đạo Đồ visuals (screenshot first) | FP-37, FP-39, FP-49 (Đạo Đồ burst) |
| C3 Centre/transitions | FP-38, FP-48, FP-46 (needs one `map_screen.gd` owner slot; run after B6) |
| C4 Systems | FP-50 (after FP-02), FP-54, FP-60, FP-61, FP-59 |
| C5 Perf/site | FP-32, FP-56, FP-40 (site), FP-36, FP-34, FP-35 |

### Wave D — Optional P3 and expansions (user picks)
FP-64…FP-78. FP-72 and FP-73 are new-system work and need a GDD and user approval first (`user-decides-gdd-rewrites`).

### Optional `[API]` spend (separate budget; the game stays playable with no LLM, since everything ships as authored data)

| Item | What it buys | Est. spend | Notes |
|---|---|---|---|
| FP-63 (UV-05) | 4 staff art icons + 8 named-beast portraits | **~$0.08** | Low quality by default (`image-quality-low`); count repaints |
| FP-64 (UV-08) | ~140–200 portrait variants + 33 elder P2 portraits | **~$1.10–1.50** | Low quality; vary the P2 pose prompts |
| FP-65 (SJ-13) | Elegy tracks, ambience beds, Mercy/field stings | **~$3–8** | ElevenLabs Music/SFX |
| FP-74 (NL-07/NL-09) | `ov_*` prelude hooks + Kết Đan+ pulses | **~$6–11** | Bulk-authoring gates (~50 per batch, checker up front) |
| FP-62 (NL-05) | Full `zh_CN` translation + font re-subset | **~$8–15** | Only if `zh_CN` ships at 1.0 |
| FP-73 (LF-04) | Late-era authored world events | **~$15–30** | P3; needs a design decision first |

**Budget tiers:**
- **$0:** Waves A–C. This delivers essentially the full ship-quality lift.
- **≈ $1.60:** adds FP-63 and FP-64 (no visible clone faces, complete icons).
- **≈ $5–13:** adds the audio pack.
- **≈ $20–40:** adds `zh_CN` and the narrative extras.
- **≈ $35–65:** everything, including late-era content.

---

### Open decisions for the user
1. **FP-02:** confirm `combat_library.json` as canonical, then choose between carrying the exporter forward or retiring the reverse check.
2. **FP-28 / FP-62:** does `zh_CN` ship at 1.0 (translate it) or stay an opt-in Beta (hide or flag it)?
3. **SB-06:** keep ADR-0016's "no Way respec", or reverse it?
4. **FP-24:** the license terms for `LICENSE` and the credits content.
5. **FP-77:** any portrait or `paper_hi/` recompression happens only after the user approves the A/B crops.
