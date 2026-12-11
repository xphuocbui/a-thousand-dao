# Master Polish Backlog & Execution Roadmap — *Ten Thousand Daos* (`Vạn Đạo Trường Sinh`)

- **Date:** 2026-12-11
- **Synthesizer:** `@polish-critic` (Wave-2 Player Advocate & Master Prioritizer)
- **Baseline:** `main` HEAD `8341933b7` (Godot `4.7.1`, post-Acts I–XI, Buildcraft Sprints 1–5, Audio Expansion, Fight VFX, Celestial Astrolabe Đạo Đồ, Map UX & Paradox Rosewood UI/UX overhauls)
- **Inputs Audited & Cross-Examined:** All 6 Wave-1 reports (`72` raw findings across `01-loop-feel.md`, `02-systems-balance.md`, `03-ui-visual.md`, `04-narrative-l10n.md`, `05-sensory-juice.md`, `06-tech-release.md`), spot-verified directly against live source/data files and filtered through standing design rulings in `MEMORY.md`.

---

## 1. Executive Diagnosis

The 6-lane audit reveals one unmistakable pattern: ***Ten Thousand Daos* does not have a content, art, audio, or architecture deficit — it has a last-mile wiring, surfacing, and front-door gap.** The repo already ships an extraordinary volume of finished work (`66` mastered OST tracks, `402` combat SFX stems, `664` art VFX/SFX recipes, `301` Dao Ways, `7,276` Đạo Đồ nodes, `34` Alchemy pills, `28` herbs, `2,046` named portraits, `330` stories, `242` scripted world events, `310` reactive NPC lines, and a 9.5/10 Rosewood UI with `0` crawl layout/runtime errors and `0` P0/P1 build lints). Yet disconnected plumbing silently hides huge slices of that craft from real players: live story/quest fights never open `FightScreen` or `FightPrepOverlay`, Alchemy & Spirit Fields have zero GUI buttons, `ClosedDoor` throws `unsupported_kind`, `649` Dao Way nodes grant `+0%`, `25/66` OST tracks and `24/26` companion SFX stems can never trigger, `542/551` named NPCs are blocked from speaking reactive world lines, and `0/15` competent `Kết Đan` lives cross to `Nguyên Anh` — locking out Act XI's entire Heavenly Tribulation endgame.

Consolidating all `72` Wave-1 findings removes cross-lane duplication and filters out low-ROI refactors or balance-loop churn prohibited by `MEMORY.md`, yielding **`43` deduplicated Master Polish items (`9 P0`, `16 P1`, `11 P2`, `7 P3`)**. Crucially, **all `9` P0s, `14` of `16` P1s, and all `11` P2s (`34` core polish items) cost `$0 in-repo`** — unlocking massive already-built gameplay, audio, narrative, and packaging value purely through targeted wiring, UX ergonomics, and data fixes before spending a single optional dollar on API translation or extra art/foley.

| Priority Tier | Merged Items | `$0 in-repo` Items | Optional `[API]` Items | Scope |
|---|---:|---:|---:|---|
| **P0 — Fix Before Anything Else** | **9** | 9 | 0 | Broken live features, dead-wired pillars, `0/15` macro gate wall, ship/CI blockers |
| **P1 — High-Impact Player Polish** | **16** | 14 | 2 (`$3.50` VI + `$11.19` `zh_CN`) | Front door, click ergonomics, combat cadence, respec/Ways, audio revival, living world, saves |
| **P2 — Craft, Sensory & System Shine** | **11** | 11 | 0 | Milestone VFX, screen transitions, combat belt pills, Formation/Sect/Auction/Codex/Map polish |
| **P3 — Optional / API / Post-Launch** | **7** | 5 | 2 (`~$6–$11.80` audio/portraits) | Bespoke foley/ambience, portrait aging, mid-fight overrides, non-flagship trials, pre-1.0 tech |
| **Total** | **43** | **39** | **4 (`$3.50–$26.55`)** | **100% of 72 Wave-1 findings traced, merged, or explicitly deferred** |

---

## 2. Top 10 "Instant-ROI" Quick Wins (`$0 in-repo`, `S` Effort)

Every item below requires minimal, low-risk code or data edits, costs **`$0`**, and immediately unlocks major shipped content or fixes a live breakage:

1. **Revive `25 / 66` Dead Shipped OST Tracks (`MP-05` / `SJ-01`):** Export `"key"` and `"at_war"` from `GameQuery.sect()` (`game_query.gd:2617`) and wire `"key"` + `"in_calamity"` in `MapScreen._sync_music_context()` (`map_screen.gd:6098-6107`). Instantly unlocks all 22 Great Sect themes, all 3 Calamity tracks, and map war music (`~80 MiB` of already-packed OST).
2. **Switch On Already-Built Cluster Mastery Respec (`MP-16a` / `SB-04`):** Flip `"allow_reallocate": true` in `assets/data/dao_do_masteries.json:11` (backend + UI already shipped) and verify fee routing via `MoneyLedger.player_pay(..., "burn_respec")`.
3. **Unblock the `Kết Đan → Nguyên Anh` `0 / 15` Endgame Wall & `tong_mon` Start (`MP-07` / `SB-02 + LF-08`):** Lift `character_edges.json` `player.breakthrough_bonus_by_gate[2..3]` (strictly edge-side per `difficulty-targets.md` so NPC ~27 NA / ~3 HT scarcity stays intact) and align `tong_mon`'s starter technique/economy with its copy.
4. **Revive All `26` Bespoke Companion Strike SFX & Beast Sprites (`MP-14b` / `SJ-05 + SB-11`):** Include `"family": fid` and `"species": sid` in `FighterCompiler.compile_companions()` (`fighter_compiler.gd:1916-2012`), pass them to `CombatSfxMixer`, and add 12 alias entries for Sprint 2–3's +15 Spirit Beasts.
5. **Wake Up `310` Reactive World-Flag NPC Lines & Restore News GP Jump Links (`MP-22a` / `NL-06`):** Replace `and not has_person_lines` with a 50/50 reactive check in `dialogue_voice.gd:378` (unblocking `542/551` named NPCs!) and fix the broken `card.get_child(0) as VBoxContainer` cast in `map_screen.gd:10929`.
6. **Eliminate ~850–3,800 Quiet-Season Modal Clicks per Life (`MP-11` / `LF-06`):** Route routine quiet turns in `map_screen.gd:4038` to the existing `ToastStack` (with a `Toast / Modal` toggle in Settings) and trim `end_turn_cooldown` from `0.5 s` to `0.25 s`.
7. **Fix `OnboardingHintBanner` Suppression Killing 4–5 of 8 Hints (`MP-12` / `LF-05 + UV-12`):** Allow `_hint_banner` in a non-overlapping footer slot on `_full` workshops (`abode`, `dao_do`, `refining`, `talismans`) and `FightPrepOverlay`, exempt `hint_tooltip_pin` from `_tips.is_open()` (`map_screen.gd:9801-9846`), and suppress on Z6 side windows at `<= 760 px`.
8. **Fix Live `verify_site.py` Failure & Cut Release `.pck` by `~3 GiB` (`MP-09 + MP-08` / `TR-02 + TR-01 + TR-06 + TR-07`):** Update `verify_site.py:1549` for `256×256` symbols, add `build/*` + 2 unreferenced `94.6 MiB` map textures to `export_presets.cfg`, add 5 `.gdignore` files (reclaiming `24+ GiB` `.godot/imported` cache), and flip `1,522` lossless `.import` files to `compress/mode=1`.
9. **Fix `SectPolitics` `ws == 0` Forever-War Deadlock & Formation L2–L3 Cost Wall (`MP-29a + MP-28` / `SB-10 + SB-08`):** Add the missing `int(w.ws) == 0` truce check at `sect_politics.gd:1835` and fix `diagrams.gd:218`'s `level - 2` exponent so L2–L3 Formation polarity/feed puzzles become playable.
10. **Fix `DaoDoScreen` Hover-Card Clipping, `448` Colourblind Icon Calls & All `8` Godot 4.7 Warnings (`MP-19b + MP-20a + MP-34` / `UV-04 + UV-02 + TR-08`):** Defer `_card` size reset/clamp (`dao_do_screen.gd:2151`), add global `UiSymbols._global_cb` (`ui_symbols.gd:178`), and guard `focus_now()` (`window_ui_helpers.gd:901`).

---

## 3. Master Ranked Polish Backlog

### P0 — Fix Before Anything Else (Broken Live Features, Ship Blockers & Dead-Wired Pillars)

#### `MP-01` — Wire Live Event & Quest Combat into `FightPrepOverlay` + `FightScreen` Auto-Play
- **Source IDs:** `LF-01`
- **Player Impact:** Unlocks the entire 4-tier Fight VFX/SFX rework, Sprint 5 Live Combat HUD, and `FightPrepOverlay` (offense/defense talismans, Phù Bảo Safety Latch, R8 Dao Prep) for all `266` combat stories, `84` combat hooks, `78` combat pulses, `127` quest defeat stages, and road ambushes—which currently resolve invisibly into 3 lines of prose in `CentreWindow`. Auto-starting playback (`_playing = true`, with instant `Skip (S)`) removes the mandatory extra Play click on open.
- **Key File Anchors:** `src/gameplay/session/game_session.gd:7511-7675,7897-7948`, `src/gameplay/events/event_resolver.gd:18-19`, `src/ui/greybox/map_screen.gd:4189-4227`, `src/ui/fight/fight_screen.gd:1343,1406`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 1 (Core Loop Plumbing & Combat Unblockers)

#### `MP-02` — Wire Alchemy Cauldron (`craft`, 34 Pills) & Spirit Field (`plant`/`harvest`, 28 Herbs) UI + Brew VFX/SFX
- **Source IDs:** `LF-02 + SJ-06 + SJ-04[craft_pill]`
- **Player Impact:** Gives Godot players an actual way to brew all `34` Alchemy pills (essential for breakthrough progression—`67.7` crafts/life in autoplay), manually sow/harvest all `28` Spirit Herbs on their plots, unlock the deadlocked Codex `recipes` book, and finally trigger the already-built emerald-gold Alchemy cauldron VFX (`play_alchemy_brew_vfx`) and `craft_pill.ogg` SFX.
- **Key File Anchors:** `src/ui/greybox/map_window_router.gd:6-54,271-385`, `src/gameplay/session/game_session.gd:2814,5196,5214`, `src/gameplay/session/game_query.gd` (`abode()` + new `alchemy_view`/`field_plots`), `src/ui/windows/abode_screen.gd:133,833-852,1566-1840`
- **Cost:** `$0 in-repo` · **Effort:** `M–L` · **Execution Pass:** Swarm 1 (Core Loop Plumbing & Combat Unblockers)

#### `MP-03` — Fix Broken `ClosedDoor` (`unsupported_kind`), Add Duration Stepper & Auto-Stepper for Multi-Season Retreats / Sealing
- **Source IDs:** `LF-03`
- **Player Impact:** Fixes the immediate live error when choosing `"Closed-door retreat"` (`Unsupported multi-season command 'closed_door'`), adds a `1y / 3y / 5y / 10y` duration picker, and wires an auto-step timer (with instant `Stop (Esc)` and automatic boundary pauses) so `ClosedDoor`, `RetreatUntilRipe`, and `Seal Phù Bảo` no longer require 20–120 manual clicks per batch.
- **Key File Anchors:** `src/gameplay/session/session_multi_runner.gd:133-141`, `src/ui/greybox/map_screen.gd:1506-1524,3883-3889,4003-4005,10054-10161`, `src/ui/turn/turn_controller.gd:39,431`
- **Cost:** `$0 in-repo` · **Effort:** `S–M` · **Execution Pass:** Swarm 1 (Core Loop Plumbing & Combat Unblockers)

#### `MP-04` — Backfill & Wire `649` Dead Prose-Only Dao Way Nodes (`272 / 301` Ways)
- **Source IDs:** `SB-01`
- **Player Impact:** Eliminates the betrayal of spending `2` Đạo Đồ points per node (`dao_node_cost: 2`) on `629` Minor Notables and `20` Capstones across `90.4%` of all Dao Ways (including all `3/3` capstones of `ky_craft`) that currently grant literally `+0%` at runtime due to blank `mods_pack` columns and `not_run: true` stubs. Adds a CI guard so dead nodes can never regress.
- **Key File Anchors:** `assets/data/dao.json` (`nodes_pack`/`mods_pack`), `assets/data/combat_effects.json`, `src/gameplay/dao/dao_way.gd:16-24,2403-2514`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 2 (Buildcraft, Progression & Living-World Systems)

#### `MP-05` — Unblock `25 / 66` Dead Shipped OST Tracks (`22` Great Sect Themes + `3` Calamity + Map War Music)
- **Source IDs:** `SJ-01`
- **Player Impact:** Immediately brings `37.9%` of the shipped soundtrack (`~80 MiB` of mastered OGGs already in the `.pck`) to life when joining/visiting any of the 7 Great Sects, fighting a Sect War on the map, or enduring a continental Calamity—fixing the `"id"` (`"s1"`) vs `"key"` (`"thien_xu"`) mismatch, missing `"at_war"`, and hardcoded `"in_calamity": false`.
- **Key File Anchors:** `src/gameplay/session/game_query.gd:2617-2665`, `src/ui/greybox/map_screen.gd:6094-6111`, `assets/data/audio_config.json:501-840`
- **Cost:** `$0 in-repo` · **Effort:** `S` · **Execution Pass:** Swarm 3 (Audio, VFX & Sensory Juice Revival)

#### `MP-06` — Eliminate Active Runtime L10n Breakages (`31/32` Legacy Pulses, `ev_dao_glimpse_insight`, `25` `en.po` Mercy/Quest Keys, `65` `_is_en()` Switches, `"[tin đồn]"` Season Summary & `render_chronicle()` Overlays)
- **Source IDs:** `NL-01 + NL-02 + NL-03 + UV-10[centre_window locale]`
- **Player Impact:** Stops English players from hitting raw Vietnamese on `44.7%` of all seasonal pulses, the Dao Glimpse event, post-duel Mercy prompts, event-card situation tags (`Phục kích (ambush)`), and Season Summary rumours; removes `65` hardcoded `_is_en()` branches across 9 windows that break `zh_CN`; wires `world_scripted_events` / `cast_life_events` overlays into `Loc.render_chronicle()`; and hardens `lint_strings.py` to catch all of these automatically.
- **Key File Anchors:** `assets/data/l10n/en/{events_templates,events_cultivation}.json`, `assets/l10n/ui/en.po`, `src/gameplay/session/game_session.gd:1395-1418`, `src/ui/l10n/loc.gd:509-539`, `src/ui/windows/{quests_window,news_window,succession_screen,codex_window,companion_material_picker,centre_window,beasts_window,tribulation_screen}.gd`, `tools/l10n/lint_strings.py:41-43`
- **Cost:** `$0 in-repo` *(opt. `~$0.15` batch for 31 pulses)* · **Effort:** `M` · **Execution Pass:** Swarm 5A (Narrative Surfacing, Wiki & Runtime L10n)

#### `MP-07` — Calibrate `Kết Đan → Nguyên Anh` (`0 / 15` Brick Wall) via Player Edges & Fix `tong_mon` Origin Starvation
- **Source IDs:** `SB-02 + LF-08` *(Elevated from P1 → P0 per `difficulty-targets.md` & `balance-depth.md`)*
- **Player Impact:** Breaks the `0 / 15` (`4.38%` mean odds vs `30%` target) 350-year grind wall at `Kết Đan Đại viên mãn` so competent players can reach `Nguyên Anh`, `Hóa Thần`, Act VII/VIII's 43 late-game sagas, and Act XI's 2-step Heavenly Tribulation, while fixing `tong_mon` (`4/10` Luyện Khí stall at `23–34 LT`) to fulfill its promised `"better công pháp"` fantasy. **Standing Ruling Guardrail (`difficulty-targets.md`):** Tune strictly via `character_edges.json:player.breakthrough_bonus_by_gate[2..3]` — **never** ease base NPC `nguyen_anh.pill_chance`, preserving ~27 NA / ~3 HT world scarcity and keeping `tan_tu`'s weak start intentional (`weak-start-intended.md`).
- **Key File Anchors:** `assets/data/character_edges.json:26`, `assets/data/character_attributes.json` (`origins.tong_mon`), `src/gameplay/session/game_session.gd:558-560,1393`, `tools/balance/autoplay.gd`
- **Cost:** `$0 in-repo` · **Effort:** `S` · **Execution Pass:** Swarm 2 (Buildcraft, Progression & Living-World Systems)

#### `MP-08` — Fix Release `.pck` Bloat (`~5+ GiB → ~1.9 GiB`), `build/` Staging Leak, `.gdignore` Cache Explosion & Unreferenced Map Textures
- **Source IDs:** `TR-01 + TR-06 + TR-07`
- **Player Impact:** Cuts fresh Windows release `.pck` downloads by **`~2.7–3.0 GiB`** (blocking the `13.77 GiB` `build/` staging leak, dropping `94.59 MiB` of unreferenced `map_paper_16px.jpg`/`map_near_relief.jpg` textures from `.pck`, and switching `1,522` lossless `.import` banners/portraits/tiles to `compress/mode=1, quality=0.85`) while placing `.gdignore` in 5 non-runtime dirs to reclaim `~24+ GiB` of bloated `.godot/imported/` cache.
- **Key File Anchors:** `export_presets.cfg:42-43`, `assets/{art/places,art/tiles,portraits/cast,portraits/tribulation,portraits/beasts}/**/*.import`, `.gdignore` in `tools/`, `build/`, `dist/`, `reports/`, `prototypes/`
- **Cost:** `$0 in-repo` · **Effort:** `S` · **Execution Pass:** Swarm 5B (Tech, Save Budget & Release Packaging)

#### `MP-09` — Fix Live `verify_site.py` Compendium CI Regression (`256×256` Map Symbols)
- **Source IDs:** `TR-02`
- **Player Impact:** Repairs the currently broken (`EXIT 1`, `33/34`) Compendium Pages verification suite on `main` (which hardcoded `(128, 128)` for `map/symbols/city.png` prior to the `256×256` Map UX symbol upgrade) and adds `assets/map/**` to `site-pages.yml` triggers so map art upgrades never silently break deployment again.
- **Key File Anchors:** `tools/site/verify_site.py:1546-1550`, `.github/workflows/site-pages.yml:6-9`, `tools/site/export_map_geo.py:800-896`
- **Cost:** `$0 in-repo` · **Effort:** `S` · **Execution Pass:** Swarm 5B (Tech, Save Budget & Release Packaging)

---

### P1 — High-Impact Player Polish (Core Loop Feel, Visibility, Progression & Front Door)

#### `MP-10` — Build Front-Door Title / Landing Overlay, Gender Picker, `Tự Định` Birth Customizer & Year-1200 Opening Chronicle
- **Source IDs:** `LF-04 + UV-01 + TR-04[boot]` *(Downgraded `UV-01` from P0 → P1 #1)*
- **Player Impact:** Replaces the jarring 5.1 s hardcoded seed-7 male `Vô Danh` auto-boot and developer Power Rankings debug text with a Rosewood Title/Landing screen (`Continue Latest Save`, `New Life`, `Load`, `Codex`, `Language`, `Settings`, `Quit`), a proper 2-step Birth Creation flow with Gender, painted Origin cards, updated 2-step Thiên Kiếp copy, `defer_perk_pick: true`, and a working `Tự Định` (`Thiên Phú` + `Linh Căn` / Variant) customizer wired into `CharacterFactory.custom_player()` (in both `New Game` and `SuccessionScreen`).
- **Key File Anchors:** `src/app/bootstrap.gd:6,62-66`, `src/ui/greybox/map_screen.gd:550-556,789-805`, `src/ui/windows/game_menu.gd:687-847`, `src/ui/windows/succession_screen.gd:225,740-764`, `src/gameplay/session/game_session.gd:369-372,413-447`
- **Cost:** `$0 in-repo` *(opt. `[API ~$0.05]` title crest)* · **Effort:** `L` · **Execution Pass:** Swarm 4 (Front Door, Ergonomics, Accessibility & Visual Shine)

#### `MP-11` — Quiet-Season Non-Blocking Toast Mode & `end_turn_cooldown` Trim
- **Source IDs:** `LF-06`
- **Player Impact:** Eliminates `~850–3,800+` blocking `"The season ends"` modal dismissals per cultivation life by routing quiet routine turns (no event, milestone, warning, or fallback) to `ToastStack` + Z1 resource deltas (archived in `NewsWindow`), keeping the modal for notable turns (with a `Toast / Modal` Settings toggle) and trimming `end_turn_cooldown` `0.5 s → 0.25 s`.
- **Key File Anchors:** `src/ui/greybox/map_screen.gd:3994,4038`, `src/ui/hud/toast_stack.gd`, `src/ui/settings/player_settings.gd`, `assets/data/ui_windows.json:18-42`
- **Cost:** `$0 in-repo` · **Effort:** `S` · **Execution Pass:** Swarm 1 (Core Loop Plumbing & Combat Unblockers)

#### `MP-12` — Fix `OnboardingHintBanner` Over-Suppression on Workshops/Tooltips & Reconcile `720p` Side-Window Crowding
- **Source IDs:** `LF-05 + UV-12[hint_banner]`
- **Player Impact:** Restores 4–5 currently dead contextual onboarding hints (Cave Abode, Plant/Brew, Fight Formations, Đạo Đồ point spending, and Tooltip Pinning) right on the screens they teach—while reconciling `@ui-visual-auditor`'s `720p` finding by hiding the banner only when a Z6 side window (`_win.visible`) is open at compact height (`<= 760 px`).
- **Key File Anchors:** `src/ui/greybox/map_screen.gd:9801-9855`, `src/gameplay/session/advisor_focus.gd:13-80,689-726`
- **Cost:** `$0 in-repo` · **Effort:** `S` · **Execution Pass:** Swarm 4 (Front Door, Ergonomics, Accessibility & Visual Shine)

#### `MP-13` — Wire `4/9` Dead UI Audio Cues (`button_click`, `tab_switch`, `alert_warn`, `slider_tick`), `8/23` Orphaned Gameplay SFX & Fix Refining-Failure Hammer Audio
- **Source IDs:** `SJ-02 + SJ-04`
- **Player Impact:** Brings the entire 29-window carved-rosewood interface to tactile life via a global button/tab/slider audio binder + `FullScreenHost` open/close cues + `AlertRow` warning chime; wires missing combat (`combat_start`/`win`/`loss`), `auction_won`, `hatch_beast`/`hatch_insect`, and `multi_begin`/`multi_step` cues; and stops ruined `cracked_billet`/`safe_fail` crafts from playing the triumphant `craft_forge.ogg` success hammer!
- **Key File Anchors:** `src/ui/audio/audio_cue_router.gd:215-243,295`, `src/ui/greybox/map_screen.gd:4700,7848,9191`, `src/ui/hud/alert_row.gd`, `src/ui/fight/fight_screen.gd:1308-1363,3114-3136`, `src/ui/windows/auction_house.gd`
- **Cost:** `$0 in-repo` · **Effort:** `S–M` · **Execution Pass:** Swarm 3 (Audio, VFX & Sensory Juice Revival)

#### `MP-14` — Fix Music Transitions (A/B Crossfade, Instant Combat Music, Stop Pause-Menu Title Hijack, Breakthrough Stinger) & Unlock All `26` Bespoke Companion Strike SFX/Sprites
- **Source IDs:** `SJ-03 + SJ-05 + SB-11[compile_companions]`
- **Player Impact:** Replaces jarring 4 s fade-to-silence gaps with smooth A/B music crossfades, makes duels switch to war/tribulation music immediately instead of looping calm flute music for 60 s, stops pressing `Esc` from hijacking the soundtrack with Title music, plays `dawn_of_a_new_realm.ogg` on Realm Breakthroughs, and revives all `24` dead species-specific Spirit Beast / Insect strike SFX stems + Sprint 2–3 beast phantom sprites.
- **Key File Anchors:** `src/ui/audio/music_director.gd:22,275-278,330-364`, `src/ui/greybox/map_screen.gd:6090-6110`, `src/gameplay/combat/fight/fighter_compiler.gd:1916-1928,2003-2012`, `src/ui/audio/combat_sfx_mixer.gd:1214-1281`, `src/ui/fight/fight_screen.gd:3677-3678,3780`, `src/ui/fight/fight_vfx_layer.gd:10687-10718`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 3 (Audio, VFX & Sensory Juice Revival)

#### `MP-15` — Cut Combat Opening Dead Air (`0.45×` First-Art CD), Upgrade Tier-0 Starter Layer-1 Art Cadence & Basic-Attack Weapon Choreography
- **Source IDs:** `SB-06[Phase 1] + LF-07[starter cadence & choreography]`
- **Player Impact:** Eliminates the `2.0–4.0 s` empty opening wait at `t = 0` by starting each fighter's fastest active art at `0.45×` initial CD (across C++/GDScript/Python/WASM), eliminates `0`-art and `6–8 s` sole-art Tier-0 starter Công Pháp (using `MP-17`'s orphan quick arts so every beginner has brisk `2.0–2.8 s` Layer-1 exchanges), and adds alternating sword/saber/palm clash choreography on basic attacks without destabilizing global Elo balance.
- **Key File Anchors:** `native/fight_core/src/fight_engine.hpp:5800-5816`, `src/gameplay/combat/fight/fight.gd`, `tools/design/combat_sim/engine.py`, `assets/data/items_cong_phap.json`, `src/ui/fight/fight_vfx_layer.gd:7159`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 1 (Core Loop Plumbing & Combat Unblockers)

#### `MP-16` — Unlock Build Respec (`allow_reallocate: true` on Masteries + Đạo Đồ BFS Leaf-Respec) & Affinity-Weighted Dao Way Glimpses
- **Source IDs:** `SB-04 + SB-03`
- **Player Impact:** Eliminates irreversible 500-year build lock-in by immediately enabling already-built Cluster Mastery reallocation plus paid Linh Thạch / *Tẩy Mạch Đan* BFS leaf-node unallocation on `DaoDoTree` & `SideTree` (creating a lore-authentic Linh Thạch sink), and replaces the `3 / ~270` (`1.1%`) unweighted Way glimpse lottery with `5` affinity-slotted offers (`2` build-tag/element matched, `1` sect signature, `2` wild-card) plus a `1×` reroll.
- **Key File Anchors:** `assets/data/dao_do_masteries.json:11`, `src/gameplay/dao_do/{dao_do_mastery,dao_do_tree,side_tree}.gd`, `assets/data/dao.json`, `src/gameplay/dao/dao_way.gd:1488-1496`, `src/gameplay/session/game_session.gd:5570,6900`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 2 (Buildcraft, Progression & Living-World Systems)

#### `MP-17` — Unlock `65` Orphan `part_authored` Combat Arts, `3` Unreachable Công Pháp & `con` (Staff) Weapon Kits
- **Source IDs:** `SB-05 + SB-09[B8 Staff]`
- **Player Impact:** Surfaces `9.8%` of the game's hand-authored Combat Arts (`chain-sword`, `flare-up`, `banyan-shade`, `empty-blade-feint`, etc.—already complete with rules, icons, lore, VFX/SFX) via Grade-3+ masterwork Refining rolls and starter/generic Công Pháp tables, attaches the `3` orphaned multi-art Công Pháp to sect teachings/auctions, and adds `B8` Staff arts so `con` stops being the sole unused weapon base out of `32`.
- **Key File Anchors:** `src/gameplay/items/item_factory.gd:120`, `assets/data/{combat_library,items_cong_phap,sects_teaching}.json`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 2 (Buildcraft, Progression & Living-World Systems)

#### `MP-18` — Wire Four Built World-Exploration & Fast-Travel Actions (`teleport`, `search`, `open_abode`, `blink`) + Right-Click `"Travel Here"`
- **Source IDs:** `LF-09 + LF-10`
- **Player Impact:** Delivers on UI copy that already displays Teleport fees, Clue search areas, tile qi density, and Capability #21 (`Blink Mark`) by wiring clickable action buttons onto `PlaceLandPlate`, `PlacesPanel`, `FocusComparison`, and `MapContextMenu`, while cutting routine map travel from 5 clicks across 3 surfaces down to a 1-click right-click `"Travel to <Place>"` shortcut.
- **Key File Anchors:** `src/ui/greybox/map_window_router.gd:6-54`, `src/gameplay/session/game_session.gd:2061,2158,2324,2790`, `src/ui/greybox/map_screen.gd:2989-3049,4610-4613`, `src/ui/windows/{place_land_plate,places_panel,map_context_menu}.gd`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 1 (Core Loop Plumbing & Combat Unblockers)

#### `MP-19` — Fix `Đạo Đồ` 7,289-Node Search (Localized Terms, Capabilities, Masteries, `< Prev / Next >`, Filter Chips) & Hover-Card Viewport Clipping
- **Source IDs:** `UV-03 + UV-04`
- **Player Impact:** Makes the 7,289-node astrolabe actually searchable in EN/VI/`zh_CN` (indexing localized stat labels, capabilities, effect rules, lands, and Masteries with locale-switch cache invalidation, `< / >` buttons, `Shift+Enter`, and node-class filter pills) and stops the node hover card from stretching ~450 px past the bottom of the screen (`21_dao_do_map.png`).
- **Key File Anchors:** `src/ui/dao_do/dao_do_screen.gd:502,1971-2154,2217-2274`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 4 (Front Door, Ergonomics, Accessibility & Visual Shine)

#### `MP-20` — Global `UiSymbols` Colourblind Propagation (`448` Missing Calls), Full `_apply_accessibility()` Coverage & In-Game Display Mode / Settings Polish
- **Source IDs:** `UV-02 + UV-07 + TR-04[display]`
- **Player Impact:** Fixes `70.4%` (`448/636`) of `UiSymbols` calls ignoring colourblind mode via a global `UiSymbols.set_colourblind()`, wires `MapScreen._apply_accessibility()` to all 8+ missed surfaces (`TooltipLayer`, `AbodeScreen`, `TribulationScreen`, `CharacterWindow`, `RefiningWindow`, `TalismanScreen`, `FormationBoard`, `BuildPreflightStrip`), adds in-game `Display Mode` (`Fullscreen / Borderless / Windowed`) & `VSync` toggles (preserving Fullscreen default), replaces the 6 wrong audio icons, fixes misleading `(Q and V)` hotkey copy + duplicate `Outliner` icon, and clamps `Settings` modal height cleanly inside top/bottom bars.
- **Key File Anchors:** `src/ui/theme/ui_symbols.gd:178`, `src/ui/greybox/map_screen.gd:473-475,5751-5775`, `src/ui/windows/game_menu.gd:80-134,1250`, `assets/data/ui_windows.json:18-42`, `src/ui/formations/formation_board.gd:54`, `src/ui/windows/build_preflight_strip.gd:10-26`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 4 (Front Door, Ergonomics, Accessibility & Visual Shine)

#### `MP-21` — Add User-Controlled Sorting to `InventoryWindow`, `MarketWindow` & `PlacesPanel` (`1,494` Places) + Restyle `WayGlimpseModal` & `FormationBoard`
- **Source IDs:** `UV-06 + UV-05`
- **Player Impact:** Eliminates tedious manual scanning by adding compact brass `Sort:` dropdowns (Rarity/Tier/Value/Weight in Inventory; Bargain %/Price/Tier in Market; Distance/Qi/Development/Danger in Places), and brings the two remaining unstyled showcase surfaces (`WayGlimpseModal` with `0` art/icons and `FormationBoard`'s `#140E0B` void + empty `Plain Row` caverns) up to the Rosewood campaign-table standard.
- **Key File Anchors:** `src/ui/windows/{inventory_window,market_window,places_panel}.gd`, `src/ui/dao_do/way_glimpse_modal.gd:60-71`, `src/ui/formations/formation_board.gd:42,54`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 4 (Front Door, Ergonomics, Accessibility & Visual Shine)

#### `MP-22` — Living-World Surfacing & Wiki Completion: `NewsWindow` Pagination/Filters/Unread/GP-Link Fix, Unblock `542/551` NPCs on `world_flag_lines`, Rebalance `5.4×` Pulse Skew + Local Story Leads, and Wire Localized `WikiData` + `8` Missing Guides
- **Source IDs:** `NL-06 + NL-07 + NL-08`
- **Player Impact:** Surfaces hundreds of currently buried living-world events, NPC reactions, and Act VII–VIII sagas by lifting `NewsWindow`'s 50-item cap with category filters/unread badge/person-place chips/GP link fix, letting `542/551` named NPCs speak reactive `world_flag_lines`, rebalancing the `5.4×` legacy pulse skew + adding local story leads, and fixing `WikiData` to load localized `ui_terms` overlays plus `8` concise guides for shipped systems (Tribulation, Talismans, Beasts/Insects, Refining, Stances/Wards, Great Projects, Ties/Mercy, Succession/Codex).
- **Key File Anchors:** `src/gameplay/session/game_query.gd:5245-5262`, `src/ui/windows/news_window.gd:314-391`, `src/ui/greybox/map_screen.gd:10926-10930`, `src/gameplay/interaction/dialogue_voice.gd:378`, `assets/data/events_templates.json`, `src/ui/windows/wiki_data.gd:189-228`, `assets/data/ui_terms.json`
- **Cost:** `$0 in-repo` · **Effort:** `M–L` · **Execution Pass:** Swarm 5A (Narrative Surfacing, Wiki & Runtime L10n)

#### `MP-23` — Transparent Gzip Save Compression (`26.53 MiB → 2.88 MiB`) & Windows Release Branding
- **Source IDs:** `TR-03 + TR-05`
- **Player Impact:** Brings live saves from `26.53 MiB` (over `project.yaml`'s `25 MiB` budget) down `9.22×` to `2.88 MiB` via transparent gzip with magic-byte (`0x1F 0x8B`) backward compatibility for existing plain JSON saves, and ships a properly branded `TenThousandDaos.exe` (`.ico`, Windows product/version metadata, `export_console_wrapper=1` Debug-only, and visible `config/version` in `GameMenu` footer) with a fresh export build.
- **Key File Anchors:** `src/core/save/save_store.gd:9,28-30`, `project.godot:1-23`, `export_presets.cfg:57-63`, `src/ui/windows/game_menu.gd:148-150`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 5B (Tech, Save Budget & Release Packaging)

#### `MP-24` — `[API ~$3.50]` Vietnamese (`vi`) Home-Language Leak Backfill (`5,342` Data Strings + `642` `vi.po` Hybrids + `1,813` Đạo Đồ Names)
- **Source IDs:** `NL-05`
- **Player Impact:** Removes thousands of raw English prose leaks (`98.2%` province lore, `94.8%` set stories, `74.3%` cast appearances, `689` `"Hiệu ứng chiến đấu: <EN>"` combat effects, `1,813` EN-first Đạo Đồ node names) and `642` jarring UI hybrids (`"Tất cả-In Bid"`, `"Phẩm giai and slots"`) from *Vạn Đạo Trường Sinh*'s primary cultural home language, with a bidirectional EN-in-VI lint guard. **Must run before `MP-25` (`zh_CN`)** so Chinese does not translate broken source text.
- **Key File Anchors:** `assets/data/l10n/vi/{world_history,world_provinces,combat_effects,items_sets,dao_do_map,ui_terms}.json`, `assets/l10n/ui/vi.po`, `tools/l10n/lint_strings.py`
- **Cost:** `[API ~$3.50]` (`gemini-4-hydrogen` Batch) · **Effort:** `M` · **Execution Pass:** Swarm 6A (Optional API-Spend — L10n Parity)

#### `MP-25` — `[API ~$11.19]` Chunked `zh_CN` Full Localization Sync (`23,668` Entries + `2` Missing Tribulation Files + Font Subset Verification)
- **Source IDs:** `NL-04`
- **Player Impact:** Brings the live `zh_CN` Settings language from ~70% to true 100% parity (closing 100% missing Act XI Tribulation, 95% pulses, 74% quests, 72% NPC dialogue, 58% stories, Act IX/X provenance lore, and 86 `.po` keys) via 2 chunked `--limit 160` Batch runs (staying under the `3M` Tier-1 concurrent token cap) followed by `build_font_subsets.py` + `font_check.gd` (`G_tofu == 0`, `<= 4.0 MiB`). *(If deferring `zh_CN` post-launch, tag `zh_CN` as `Beta` in Settings until this runs.)*
- **Key File Anchors:** `assets/data/l10n/zh_CN/` (incl. missing `tribulation_bosses.json`, `tribulation_rules.json`), `assets/l10n/ui/zh_CN.po`, `tools/l10n/translate_zh_batch.py`
- **Cost:** `[API ~$11.19]` (`2×` Batch chunks) · **Effort:** `S` · **Execution Pass:** Swarm 6B (Optional API-Spend — L10n Parity)

---

### P2 — Craft, Sensory & System Shine (Going from "Great" to "Unforgettable")

#### `MP-26` — Combat Mechanic Audio Stings (`12` Silent Events + Sprint 5 Telegraphs), `$0` Core Action Audio (`Đạo Đồ`/Trade/Sect), Pitch Jitter, Reduced-Motion KO Guard & All `10` Ward Silhouettes
- **Source IDs:** `SJ-08 + SJ-07[$0 pass] + SJ-11[$0 jitter/duck] + SJ-12`
- **Player Impact:** Gives audible punch to `CULL!`, `EMPOWERED!`, `CLEANSED!`, `REFLECT!`, big `heal` washes, `Death-Refusal` pip shatters, and `7-Star Dipper` completions using existing stems; fixes `map_screen.gd:4698` wiping `tree_step` so Đạo Đồ allocations/promotions/quests gain `$0` audio feedback; adds `pitch_jitter` (`0.03–0.05`) + `-6 dB` fight ambience ducking; guards `FightVfxLayer.play_ko_climax()`'s 4×4 flipbook under `reduced_motion`; and activates all 5 unused painted ward silhouettes (`flame`, `earth`, `sword`, `talisman`, `hex_cloud`) across `27` `"porcelain"` wards.
- **Key File Anchors:** `src/ui/fight/{fight_screen,fight_hud_telegraphs,fight_vfx_layer}.gd`, `src/ui/audio/combat_sfx_mixer.gd`, `src/ui/greybox/map_screen.gd:4683-4700`, `assets/data/{audio_config,vfx_recipes}.json`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 3 (Audio, VFX & Sensory Juice Revival)

#### `MP-27` — Milestone Celebrations (`NonCombatVfxFx` on 6 Flat Peaks) & Crisp `reduced_motion`-Safe Screen Entrance Fades
- **Source IDs:** `SJ-09 + SJ-10`
- **Player Impact:** Elevates 6 major life peaks (`Auction Win`, `Way Unlock`, `Sect Rank-Up`, `Dao Companion Bond`, `Succession / Samsara`, `Destiny Perk Pick`) with reusable `NonCombatVfxFx` shader celebrations, and replaces harsh 1-frame window snaps with crisp `0.12–0.16 s` `WindowUiHelpers` fade/settle entrances (strictly `0 ms` instant under `reduced_motion` and headless tests).
- **Key File Anchors:** `src/ui/windows/{non_combat_vfx_fx,window_ui_helpers,window_host,full_screen_host,auction_house,sect_window,relationships_window,succession_screen,perk_picker_overlay,centre_window}.gd`, `src/ui/dao_do/way_glimpse_modal.gd`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 3 (Audio, VFX & Sensory Juice Revival)

#### `MP-28` — Re-Tune Combat Formation Diagram Raise & Fuel Costs (Unblock L2–L3 Polarity/Feed Puzzles)
- **Source IDs:** `SB-08`
- **Player Impact:** Stops the `50` Combat Formation Diagrams from staying trapped at Level 1 by fixing `diagrams.gd:218`'s off-by-one `2.5^(level - 1)` multiplier (bringing L1→L2 from `3–5×` realm wealth down to `~1.0×` realm budget) and dampening Grade 3–4 per-fight lay fuel (`fuel_growth 1.6 → 1.35`) so players actually unlock nodes 3–5 and directed cooldown `feed` chains.
- **Key File Anchors:** `assets/data/crafting_diagrams.json`, `src/gameplay/crafting/diagrams.gd:199-218`
- **Cost:** `$0 in-repo` · **Effort:** `S` · **Execution Pass:** Swarm 2 (Buildcraft, Progression & Living-World Systems)

#### `MP-29` — Fix `SectPolitics` `ws == 0` War-Truce Deadlock, High-Tier/Niche Auction Liquidity & `pill5` / Candidate #9 Macro Polish
- **Source IDs:** `SB-10`
- **Player Impact:** Fixes evenly matched sect wars deadlocking forever at `warscore == 0`, brings Great-Seat T4 rare artifact (`19.1%`), `beast_egg` (`0.9%`), and `cong_phap` (`0%`) auctions to life by letting continent-wide Nguyên Anh/Hóa Thần Elders bid on T4 lots and sect-treasury gifts, and adopts verified macro Candidate #9 (`inv_frac=0.6`, `reserve_mult=8`) after moving `economy_rules_test.gd` onto an inline fixture.
- **Key File Anchors:** `src/gameplay/sects/sect_politics.gd:1831-1841`, `src/gameplay/economy/{market_auctions_bidding,market_eval}.gd`, `assets/data/economy.json`, `tests/unit/economy/economy_rules_test.gd:99-107`
- **Cost:** `$0 in-repo` · **Effort:** `S` · **Execution Pass:** Swarm 2 (Buildcraft, Progression & Living-World Systems)

#### `MP-30` — Active Combat Belt Pills (`4–6` Brewed Alchemy Elixirs in `FightPrepOverlay`)
- **Source IDs:** `SB-07` *(Downgraded from P1 → P2; ship after `MP-02` Alchemy UI)*
- **Player Impact:** Delivers the signature Xianxia Alchemist fantasy by wiring `4–6` existing brewed pills (`hoi_xuan_dan`, `sinh_co_tao_hoa_dan`, `tu_khi_dan`, `thanh_doc_dan`, `tinh_tam_dan`) into a 1-slot Combat Belt selector inside `FightPrepOverlay` (auto-triggering at HP/Qi/debuff thresholds, scaled by pill quality + minor post-fight `dan_doc` cost) alongside existing `burn_pill` smoke builds.
- **Key File Anchors:** `assets/data/items_recipes.json`, `native/fight_core/src/effect_runner.hpp:2729-2756`, `src/gameplay/combat/fight/fighter_compiler.gd`, `src/ui/fight/fight_screen.gd` (`FightPrepOverlay`)
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 2 (Buildcraft, Progression & Living-World Systems)

#### `MP-31` — Companion & Side-Tree Depth: Seed `6–8` Wild Authored Spirit Beasts, `4–6` Spirit Insect Encounters & Free Side-Tree Mastery Allowance
- **Source IDs:** `SB-11[beasts, insects, side-trees]`
- **Player Impact:** Lets players hunt and tame memorable wild authored Spirit Beasts (currently `36/36` are NPC-owned, `0` wild, `0` NA/HT), encounter Spirit Insect swarms in the wild (`0/8` species have stories today), and invest in technique Side Trees via a small free 1–2 pt Technique Mastery sub-allowance instead of hoarding every point for the main Đạo Đồ.
- **Key File Anchors:** `assets/data/world_history.json` (`beasts`), `assets/data/{creatures_linh_trung,events_templates,dao_do_side_trees}.json`, `src/gameplay/dao_do/side_tree.gd:32-94,123-149`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 2 (Buildcraft, Progression & Living-World Systems)

#### `MP-32` — Elevate `Continue` (Succession) Discovery, Live Karma Readout, Post-Duel Mercy Consequence Chips & Character Vitals Quick-Heal Shortcuts
- **Source IDs:** `LF-11 + LF-12`
- **Player Impact:** Prevents new players from missing the entire Succession & Karma Carryover loop by highlighting `Continue` alongside `One Life (Ironman)` on Birth Creation, showing live `"Accrued Karma: +X"` in `CodexWindow` (and gently easing `known_per_karma 10 → 6` or `lineage_cost 3 → 2`), adding Spare vs Kill mechanical consequence chips (`TieTick` vendetta/sect-enmity vs rep/debt) to `CentreWindow.show_mercy_result()`, and putting 1-click `[Use <Pill>]` + recovery-season estimates directly on `CharacterWindow`'s Vitals strip.
- **Key File Anchors:** `src/ui/windows/{game_menu,codex_window,centre_window,character_window}.gd`, `assets/data/meta_codex.json:4-8`, `src/gameplay/session/{game_session,session_succession,advisor}.gd`
- **Cost:** `$0 in-repo` · **Effort:** `S–M` · **Execution Pass:** Swarm 1 (Core Loop Plumbing & Combat Unblockers)

#### `MP-33` — Far-Map Citadel Overlap (`THIÊN XU TÔNG`), Tundra/Subregion Contrast, `FullScreenHost` Context Bar, Post-Death `SuccessionScreen` Chrome & `720p` Character/Inventory Ergonomics
- **Source IDs:** `UV-08 + UV-09 + UV-12[720p char & inv workshop links]`
- **Player Impact:** Moves far-zoom citadels clear of `THIÊN XU TÔNG` lettering, strengthens `BĂNG TÂM CÁC` / `PHƯỢNG MINH CUNG` / near-zoom forest label legibility, hides `← Back to map` and alive Z1 vitals during post-death `SuccessionScreen`, populates the blank right slot of `FullScreenTopBar`, fits all 6 `Thiên Phú` tiles above the fold at `720p`, and adds matching `"Open Refining"` / `"Open Abode"` / `"Open Beasts"` buttons in `InventoryWindow`.
- **Key File Anchors:** `src/ui/map/map_view.gd:1147-1158`, `src/ui/windows/{full_screen_host,succession_screen,character_window,inventory_window}.gd`, `src/ui/greybox/map_screen.gd:9182-9196`
- **Cost:** `$0 in-repo` · **Effort:** `S–M` · **Execution Pass:** Swarm 4 (Front Door, Ergonomics, Accessibility & Visual Shine)

#### `MP-34` — Zero-Warning Clean Boot (`focus_now()` AccessKit + `2×` Boot Anchors), Abode Focus Box, Combat HUD Micro-Readability & Stale Harness Ref
- **Source IDs:** `TR-08 + UV-10[non-locale]`
- **Player Impact:** Achieves a completely clean `0`-warning Godot 4.7 boot & 632-screen UI crawl, removes the stray blue focus outline on `AbodeScreen`'s Plant Plan header, improves contrast on `FightStatBar` (`Soul`/`Health`), floating damage numbers, STATUS chips, and stripped preflight cards, and cleans the stale `missing_icon_placeholder.png` harness string.
- **Key File Anchors:** `src/ui/windows/window_ui_helpers.gd:900-902,945`, `src/ui/fight/fight_screen.gd:304`, `src/ui/tooltip/tooltip_layer.gd:229`, `src/ui/windows/{abode_screen,character_window}.gd`, `src/ui/greybox/map_shot_harness.gd:1280`
- **Cost:** `$0 in-repo` · **Effort:** `S` · **Execution Pass:** Swarm 4 (Front Door, Ergonomics, Accessibility & Visual Shine)

#### `MP-35` — Narrative Craft & Codex Hygiene (`67` Lock Hints + Overlays, `81` Spec-Jargon Scrub, `36` Spirit Beast Overlays + Codex IDs + `30` Token Fixes, `Narrator` Fix, `8–10` Act X/XI Achievements & `14` Short EN Labels)
- **Source IDs:** `NL-09 + NL-10 + NL-11 + NL-12[achievements & 14 short labels] + UV-09[Vein copy]`
- **Player Impact:** Removes immersion-breaking developer jargon (`cave-abode.md`, `AC-EV-36`, `#30`, `B_remaining`, `Formula G`, plus `"Ground tags: Vein"` on Tribulation), completes all `667` `visible_when_locked` hints across locales, brings all `36` named Spirit Beast backstories and readable Secret/Cast descriptions into Codex + Tier-2 overlays, fixes `30` `{token}` mismatches and `Narrator._talk_template`'s hardcoded male VI pronoun, adds `8–10` Act X/XI/Great Project achievements, and trims `14` `2.6×–3.9×` bloated EN short tab labels.
- **Key File Anchors:** `assets/data/{events_stories,meta_achievements,world_history}.json`, `assets/l10n/ui/{en,vi}.po`, `src/gameplay/meta/codex.gd:350-396`, `src/gameplay/narrative/narrator.gd:140-160`, `src/ui/windows/tribulation_screen.gd`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Swarm 5A (Narrative Surfacing, Wiki & Runtime L10n)

#### `MP-36` — CI Gate Hardening (Wire L10n, Build Linter, WASM Parity & `crawl_ui.gd` into GitHub Actions) + Round-2 UI Tests & Repo Cleanup
- **Source IDs:** `TR-09 + TR-10`
- **Player Impact:** Prevents future polish regressions from landing undetected on `main` by adding 3 sub-5-second static checks (`run_l10n_ci.py`, `lint_compiled_builds.py`, `verify_wasm.cjs`) and `crawl_ui.gd` to `.github/workflows/tests.yml`, adding targeted unit tests for Round-2 UI additions, and resolving the `21` untracked QA PNGs + stale `feat/map-qi-silk-ribbons` worktree.
- **Key File Anchors:** `.github/workflows/tests.yml`, `tests/integration/ui/`, `production/qa/evidence/`
- **Cost:** `$0 in-repo` · **Effort:** `S` · **Execution Pass:** Swarm 5B (Tech, Save Budget & Release Packaging)

---

### P3 — Optional / API-Spend / Post-Launch Nice-to-Have

#### `MP-37` — `[API ~$5–$10]` Bespoke ElevenLabs Xianxia Foley Pack (`10–12` Cues) & `4` Contextual Ambience Pools
- **Source IDs:** `SJ-07[API pack] + SJ-11[API ambience]`
- **Player Impact:** Upgrades the `$0` audio-reuse pass with bespoke Xianxia foley (Đạo Đồ jade/crystal chime, guqin Way unlock, spirit-stone trade clink, bronze sect bell, guzheng Dao Companion duo, cracked-billet shatter) and `4` `-26 LUFS` ambience beds (`abode_sanctum`, `market_auction`, `tribulation_storm`, `winter_peaks`) wired into `AudioCueRouter`'s existing A/B crossfader.
- **Key File Anchors:** `assets/audio/{sfx,ambience}/`, `assets/data/audio_config.json`, `src/ui/greybox/map_screen.gd`
- **Cost:** `[API ~$5–$10]` (ElevenLabs Creator) · **Effort:** `M` · **Execution Pass:** Swarm 6C (Optional API-Spend — Audio & Portrait Shine)

#### `MP-38` — `[API ~$1.00–$1.80]` Life-Phase Portrait Aging (`__p1`/`__p2` for Heroines & Major Cast) & `+24` High-Tier Generic Portraits
- **Source IDs:** `UV-11`
- **Player Impact:** Expands `PortraitPicker.phase_for()` visual aging coverage beyond `1.8%` by painting `__p1`/`__p2` portraits for the `22` Heroines + top `~40` recurring leaders/rivals and adding `+24` `high`-tier generic faces (eliminating late-game court/auction repetition while honoring `image-quality-low.md`).
- **Key File Anchors:** `assets/portraits/{cast,type}/`, `assets/portraits/portraits.json`, `src/ui/portraits/portrait_picker.gd:23-75`
- **Cost:** `[API ~$1.00–$1.80]` (OpenAI Batch `quality="low"`) · **Effort:** `M` · **Execution Pass:** Swarm 6C (Optional API-Spend — Audio & Portrait Shine)

#### `MP-39` — Opt-In Mid-Fight "Daoist Intervention" Tactical Overrides & `19 / 95` Effect Cluster Masteries
- **Source IDs:** `LF-07[mid-fight re-sim] + SB-11[19 effect masteries]`
- **Player Impact:** Optional post-`MP-01` combat depth expansion: adds 1–2 opt-in mid-fight deterministic branch triggers (manual Phù Bảo / pill / stance toggle re-simming `FightCore` from `t_ms`) and upgrades 1 signature option per Mastery group (`19/95`) to grant a combat Effect.
- **Key File Anchors:** `native/fight_core/src/fight_engine.hpp`, `src/ui/fight/fight_screen.gd`, `assets/data/dao_do_masteries.json`
- **Cost:** `$0 in-repo` · **Effort:** `L` · **Execution Pass:** Post-Launch / Expansion

#### `MP-40` — Diversify `40–60` Non-Flagship Dao Way Trial Hooks (`ev_dao_trial_*`)
- **Source IDs:** `NL-12[non-flagship trials]`
- **Player Impact:** Replaces the repetitive 4-choice zero-combat stat-check skeleton on `40–60` popular non-flagship Ways with varied phantom duels, crafting/pill offerings, and build-resonance shortcuts (best tackled *after* `MP-04` and `MP-16` make all Ways rewarding and reachable).
- **Key File Anchors:** `assets/data/events_hooks.json` (`ev_dao_trial_*`)
- **Cost:** `$0 in-repo` · **Effort:** `L` · **Execution Pass:** Post-Launch / Expansion

#### `MP-41` — Build Planning Math Transparency (`L1–L5` Layer Saturation Bar & Speculative Node Hover EHP/DPS Delta)
- **Source IDs:** `SB-12`
- **Player Impact:** Surfaces `L1–L5` multiplicative layer saturation (highlighting `L1 > 200%` soft-cap) inside `BuildPreflightStrip` and adds cached `"+X% EHP / +Y% Art DPS"` hover previews on `DaoDoScreen` / `WayGraphView` nodes for theorycrafters.
- **Key File Anchors:** `src/gameplay/combat/fight/build_preflight_analyzer.gd`, `src/ui/windows/build_preflight_strip.gd`, `src/ui/dao_do/dao_do_screen.gd`
- **Cost:** `$0 in-repo` · **Effort:** `M` · **Execution Pass:** Post-Launch / Expansion

#### `MP-42` — Surgical Residual Cast Polish (`32` Tier-C Traps, `28` Understatured Elders & `D13` Sect De-Cloning Sets)
- **Source IDs:** `SB-09[residual]`
- **Player Impact:** Optional 1-hour cast hygiene pass upgrading the worst `6` `-5k` Luyện Khí s2 builds, `10` Tier-A `UNDERSTATURED` elders, and `3` `hundred-herb-mending-scripture` trap kits plus `D13` de-cloning sets—while **explicitly leaving `verdant-cycle-scripture` unnerfed** (`balance-depth.md`) and keeping the `31` multi-fighter records parked (`no-spatial-fight.md`).
- **Key File Anchors:** `assets/data/world_history.json`, `assets/data/items_sets.json`
- **Cost:** `$0 in-repo` · **Effort:** `S` · **Execution Pass:** Post-Launch / Optional

#### `MP-43` — Pre-1.0 Save Version Major/Minor Migration Split & Opportunistic Monolith Helper Extractions
- **Source IDs:** `TR-12 + TR-11`
- **Player Impact:** Splits `world_data_version` into `(breaking_major, additive_minor)` right before public 1.0 launch so additive content patches don't lock out active 50-hour runs; treats GDScript monolith extraction (`fight_vfx_layer.gd`, `map_screen.gd`) strictly as an opportunistic guardrail when editing rather than a risky standalone refactor.
- **Key File Anchors:** `src/gameplay/session/session_persistence.gd:6-7,206-234`, `src/ui/greybox/map_save_coordinator.gd:123-154`
- **Cost:** `$0 in-repo` · **Effort:** `M–L` · **Execution Pass:** Pre-1.0 Launch Readiness

---

## 4. Items Challenged, Downgraded, Merged or Deferred

| Wave-1 ID | Wave-1 Verdict | Critic Disposition | Rationale (Standing `MEMORY.md` Ruling / Player ROI) |
|---|---|---|---|
| **`SB-02` + `LF-08`** | `P1` | **Elevated → `P0` (`MP-07`) + Guardrailed** | `0/15` (`0%` vs `30%`) breaks a documented macro target (`difficulty-targets.md`, `balance-depth.md`) and locks out Act XI Tribulation. **Rejected** `SB-02`'s fallback idea of lifting base `nguyen_anh.pill_chance`: `difficulty-targets.md` mandates tuning **player edges only**, never easing base rules. Kept `tan_tu` weak start untouched (`weak-start-intended.md`). |
| **`UV-01`** | `P0` | **Downgraded → `P1 #1` (`MP-10`)** | Merged with `LF-04` + `TR-04`. High priority, but the game boots and runs (`0` crashes), whereas P0s are reserved for literally broken live features, dead pillars, macro walls, and ship blockers. |
| **`SB-06` (Phase 2 global `basic` nerf)** | `P1` | **Challenged / Rejected** | Kept `0.45×` opening art CD + starter Tier-0 Layer-1 cadence (`MP-15`, P1), but **rejected** globally nerfing `basic_cooldown`/`basic_coef` + `+15%` art coefs: violates `balance-depth.md` (*"don't open a new rebalance round"*) and would churn `134k` precomputed cast ratings for marginal gain. |
| **`LF-07` (Mid-fight C++ live branch re-sim)** | `P1` | **Downgraded → `P3` (`MP-39`)** | Architecture-level **new game system**, not a polish fix. Ship `MP-01` (live `FightPrep` + `FightScreen`) + `MP-15` (opening cadence) first so players actually play live fights before adding mid-fight overrides. |
| **`SB-07` (Active Combat Belt Pills)** | `P1` | **Downgraded → `P2` (`MP-30`)** | New combat feature, not a broken live mechanic; players cannot even brew existing pills in the GUI yet (`MP-02`, P0). Ship Alchemy UI first. |
| **`SB-09` (`verdant-cycle` nerf + 31 parked records + 12 deferred)** | `P2` | **Partially Rejected / `P3` (`MP-42`)** | **Rejected** nerfing `verdant-cycle-scripture` (`balance-depth.md`: slightly OP builds are fine, `0` cross-realm breaks). **Kept parked** all `31` multi-fighter/ally records (`no-spatial-fight.md`). Promoted only `B8` Staff arts into `MP-17` (P1) and deferred residual Tier-C/elder tweaks to `P3`. |
| **`LF-05` vs `UV-12` (`OnboardingHintBanner`)** | `P1` / `P3` | **Reconciled (`MP-12`)** | Resolved direct tension: un-suppress on `_full` workshops & `hint_tooltip_pin` (`LF-05`), while suppressing on `_win` Z6 side windows only at `<= 760 px` (`UV-12`). |
| **`NL-12` (`189` non-flagship Way trials)** | `P2` | **Split → `P2` (`MP-35`) & `P3` (`MP-40`)** | Achievements + 14 bloated EN short labels are crisp `S`-effort `P2` polish; rewriting 40–60 Way trial hooks is `L`-effort content expansion deferred to `P3`. |
| **`UV-11`, `SJ-07` (API), `SJ-11` (API)** | `P2` | **Downgraded → `P3` (`MP-37`, `MP-38`)** | Base portraits are already `100%` (`0` placeholders) and `$0` audio revival (`MP-05`, `MP-13`, `MP-14`, `MP-26`) delivers 80%+ of sensory impact for `$0`. Keep API art/audio strictly optional in Swarm 6C. |
| **`TR-11` (GDScript monoliths)** | `P2` | **Downgraded → `P3` (`MP-43`)** | Zero direct player impact; big-bang refactoring `16.7k`/`11.5k`-line files during polish invites regressions and merge conflicts. Apply only opportunistically. |

---

## 5. Recommended Execution Roadmap (6 Focused Polish Swarms)

Run in execution order below. **Parallelism & Collision Rule:** `src/ui/greybox/map_screen.gd` (`11.4k` LOC) is a shared hub across Swarms 1, 3, 4, and 5A — **serialize Swarms 1 → 3 → 4 → 5A on `map_screen.gd`**. By contrast, **Swarm 2 (Gameplay/Data)** and **Swarm 5B (Packaging/Saves/CI)** have **zero file overlap** with `map_screen.gd` and can run cleanly in parallel with Swarm 1 or Swarm 3!

| Pass | Theme | Included Master IDs | Exclusive File-Ownership Boundaries | Cost | Est. Effort |
|---|---|---|---|---:|---|
| **Swarm 1** | **Core Loop Plumbing & Combat Unblockers** | `MP-01`, `MP-02`, `MP-03`, `MP-11`, `MP-15`, `MP-18`, `MP-32` *(3 P0, 3 P1, 1 P2)* | `src/gameplay/session/{game_session,session_multi_runner,session_succession,advisor}.gd`, `src/ui/greybox/{map_window_router,map_screen[loop/turn/fight]}.gd`, `src/ui/fight/fight_screen.gd`, `src/ui/windows/{abode_screen,centre_window,character_window,places_panel,place_land_plate,map_context_menu,codex_window}.gd`, `src/ui/hud/toast_stack.gd`, `native/fight_core/src/fight_engine.hpp`, `assets/data/{items_cong_phap,meta_codex}.json` | **`$0`** | `L` (2–3 days) |
| **Swarm 2** *(can run parallel to Swarm 1!)* | **Buildcraft, Progression & Living-World Systems** | `MP-04`, `MP-07`, `MP-16`, `MP-17`, `MP-28`, `MP-29`, `MP-30`, `MP-31` *(2 P0, 2 P1, 4 P2)* | `assets/data/{dao,combat_effects,character_edges,character_attributes,dao_do_masteries,dao_do_side_trees,combat_library,sects_teaching,crafting_diagrams,items_recipes,economy,world_history,creatures_linh_trung}.json`, `src/gameplay/{dao,dao_do,items,crafting,sects,economy}/**/*.gd`, `native/fight_core/src/effect_runner.hpp`, `tests/unit/economy/economy_rules_test.gd` | **`$0`** | `L` (2–3 days) |
| **Swarm 3** *(after Swarm 1)* | **Audio, VFX & Sensory Juice Revival** | `MP-05`, `MP-13`, `MP-14`, `MP-26`, `MP-27` *(1 P0, 2 P1, 2 P2)* | `src/ui/audio/**/*.gd`, `assets/data/{audio_config,vfx_recipes}.json`, `src/gameplay/session/game_query.gd` (`sect()`), `src/gameplay/combat/fight/fighter_compiler.gd`, `src/ui/fight/{fight_vfx_layer,fight_hud_telegraphs}.gd`, `src/ui/windows/{non_combat_vfx_fx,window_host,full_screen_host,auction_house,sect_window,relationships_window,perk_picker_overlay}.gd`, `src/ui/hud/alert_row.gd`, `map_screen.gd` (audio hooks) | **`$0`** | `M–L` (1.5–2 days) |
| **Swarm 4** *(after Swarm 3)* | **Front Door, Ergonomics, Accessibility & Visual Shine** | `MP-10`, `MP-12`, `MP-19`, `MP-20`, `MP-21`, `MP-33`, `MP-34` *(0 P0, 5 P1, 2 P2)* | `src/app/bootstrap.gd`, `src/ui/theme/ui_symbols.gd`, `src/ui/dao_do/{dao_do_screen,way_glimpse_modal}.gd`, `src/ui/formations/formation_board.gd`, `src/ui/map/map_view.gd`, `src/ui/tooltip/tooltip_layer.gd`, `src/ui/windows/{game_menu,inventory_window,market_window,succession_screen,window_ui_helpers,build_preflight_strip}.gd`, `src/ui/greybox/map_shot_harness.gd`, `assets/data/ui_windows.json`, `map_screen.gd` (boot/hints/accessibility) | **`$0`** | `L` (2–3 days) |
| **Swarm 5** *(5A after Swarm 4; 5B anytime!)* | **Track 5A: Narrative, Wiki & Runtime L10n** + **Track 5B: Packaging, Saves & CI** | **5A:** `MP-06`, `MP-22`, `MP-35` *(1 P0, 1 P1, 1 P2)* · **5B:** `MP-08`, `MP-09`, `MP-23`, `MP-36` *(2 P0, 1 P1, 1 P2)* | **5A:** `assets/data/l10n/en/*.json`, `assets/l10n/ui/{en,vi}.po`, `assets/data/{events_templates,events_stories,ui_terms,meta_achievements}.json`, `src/ui/l10n/loc.gd`, `src/ui/windows/{quests_window,news_window,wiki_data,tribulation_screen}.gd`, `src/gameplay/{interaction/dialogue_voice,meta/codex,narrative/narrator}.gd`, `tools/l10n/lint_strings.py` · **5B:** `export_presets.cfg`, `project.godot`, `src/core/save/save_store.gd`, `tools/site/verify_site.py`, `.github/workflows/{tests,site-pages}.yml`, `assets/**/*.import`, `.gdignore` | **`$0`** | `M–L` (2 days, 5A & 5B parallel) |
| **Swarm 6** *(strictly LAST — optional API spend)* | **API-Spend Trilingual Parity & Premium Asset Shine** | **6A:** `MP-24` (VI backfill) · **6B:** `MP-25` (`zh_CN` sync) · **6C:** `MP-37` + `MP-38` (Audio/Portraits) | **6A/6B:** `assets/data/l10n/{vi,zh_CN}/*.json`, `assets/l10n/ui/{vi,zh_CN}.po`, `assets/fonts/` (`font_check.gd`) · **6C:** `assets/audio/{sfx,ambience}/`, `assets/portraits/{cast,type}/`, `assets/portraits/portraits.json` | **`$3.50` – `$26.55`** *(modular)* | `M` (1–2 days, batch async) |

### Optional API Spend Breakdown (Modular — User Chooses Ceiling)

| Tier | Scope | Provider / Method | Estimated Spend | Recommendation |
|---|---|---|---:|---|
| **Core Game Polish (Swarms 1–5)** | All `9` P0s, `14` P1s, `11` P2s (`34` items) | In-repo engineering only | **`$0.00`** | **Do First (100% Mandatory)** |
| **Swarm 6A — VI Home-Language Scrub (`MP-24`)** | `5,342` EN-in-VI data overlays + `642` `vi.po` hybrids + `1,813` Đạo Đồ names | Gemini Batch (`gemini-4-hydrogen`) | **`~$3.50`** | **Strongly Recommended** (run before 6B) |
| **Swarm 6B — Full `zh_CN` Parity (`MP-25`)** | `23,668` entries + 2 missing Tribulation files (`2× --limit 160` chunks) + font check | Gemini Batch (`translate_zh_batch.py`) | **`~$11.19`** | **Required if shipping `zh_CN` non-Beta** |
| **Swarm 6C — Premium Portraits & Foley (`MP-37`, `MP-38`)** | `~148` portraits (`quality="low"` batch: `$1.00–$1.80`) + `10–12` foley & `4` ambience pools (`$5–$10`) | OpenAI Batch + ElevenLabs Creator | **`~$6.00–$11.80`** | **Optional Pre-Launch Luxury** |
| **Grand Total (if all optional tiers approved)** | Full EN/VI/`zh_CN` + Premium Audio/Portraits | — | **`~$20.70–$26.55`** | **`$0` needed to ship Swarms 1–5** |
