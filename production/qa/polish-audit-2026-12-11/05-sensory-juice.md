# Sensory, Audio, VFX & Micro-Feedback Polish Audit — *Ten Thousand Daos* (`Vạn Đạo Trường Sinh`)

- **Date:** 2026-12-11
- **Baseline:** `main` HEAD `8341933b7` (post-Audio Expansion #4, Fight VFX/SFX Rework, Act XI Tribulation VFX/SFX, Non-Combat VFX #7–#10, Buildcraft Sprints 1–5, Map UX Overnight)
- **Auditor:** `@sensory-juice-auditor` (read-only static & data-integrity inspection; zero game files modified)
- **Scope:** Audio mix & cue reachability, dynamic music transitions, ambience depth, combat VFX/SFX coverage & readability (including Sprint 2–3 `+30` arts / `+15` Spirit Beasts / `+13` wards / `+15` keystones), non-combat milestone celebrations, screen transitions, shaders, and `reduced_motion` accessibility.

---

## Executive Summary

*Ten Thousand Daos* already owns an unusually rich sensory library on disk — **66** normalized OGG music tracks, **5** map ambience loops, **23** gameplay SFX, **9** UI SFX, **402** verified combat SFX stems (`0` missing files on disk), **664/664** art VFX/SFX recipes, **58/58** Đạo Đồ keystone halos, and **20** custom `.gdshader` files. The core polish gap is **not missing asset generation — it is broken live-runtime plumbing** that leaves a massive fraction of already-shipped audio and VFX silently unreachable during actual play:

1. **Nearly 40% of the Shipped Soundtrack (`25 / 66` tracks) and Over Half of the UI/Gameplay Cue Libraries Are Dead Audio in Live Play:** Because `MapScreen._sync_music_context()` passes `GameQuery.sect()["sect"]["id"]` (auto-generated DB IDs `"s1".."s50"`) instead of `"key"` (`"thien_xu"`, `"tung_dao"`, etc.), hardcodes `"in_calamity": false`, and reads an absent `sv["at_war"]`, **all 22 Great Sect themes and all 3 Calamity tracks can never play**, and **all 8 War tracks never play on the map**. Meanwhile, **4/9 UI cues** (`button_click`, `tab_switch`, `alert_warn`, `slider_tick`), **~8/23 gameplay SFX cues** (combat lifecycle, `auction_won`, `craft_pill`, beast/insect hatch, talisman sealing), **all 26 bespoke companion SFX stems**, and **Alchemy's Non-Combat VFX #10** are orphaned by key/action mismatches or missing call sites.
2. **Audio Transitions Jolt & Combat/Milestone Pacing Feels Uneven:** `MusicDirector` uses a single `AudioStreamPlayer` with a 4.0 s fade-to-silence before hard-starting the next track, routes `in_fight` to a non-interrupting `war` pool (so peaceful map music plays across entire 30–60 s duels whenever `<= 60 s` remain), and lets the in-game Pause/Settings menu (`Esc`) hijack the soundtrack with Title Screen music. Inside `FightScreen`, 12 animated mechanical events (`heal`, `cull`, `empower`, `cleanse`, `reflect`, `escape`, `combo step`) play in complete silence, and victory vs. defeat has no distinct fanfare.
3. **High-Leverage `$0 in-repo` Polish Unlocks Transformative Game Feel:** Fixing the broken audio/VFX wiring (`SJ-01` through `SJ-06`), adding subtle micro-variation (`pitch_jitter`) and `reduced_motion`-guarded screen fades (`SJ-10`, `SJ-11`), and reusing existing `NonCombatVfxFx` celebrations on flat milestones (Dao Companion, Way Unlock, Auction Win, Sect Rank-Up, Succession — `SJ-09`) requires **zero external API spend** and immediately makes the whole game feel twice as alive.

### Live Sensory Coverage Snapshot

| Layer | Assets on Disk / Configured | Actually Reachable in Live Play | Key Gap |
|---|---:|---:|---|
| **Music Tracks** (`audio_config.json`) | 66 tracks (9 pools) | **41 / 66 (62.1%)** | 22 Great Sect + 3 Calamity tracks 100% unreachable (`SJ-01`) |
| **Ambience Pools** (`audio_config.json`) | 5 loops (`map_default` only) | 5 / 5 (single pool) | Zero biome, season, indoor Abode/Market, or storm contrast (`SJ-11`) |
| **UI SFX Cues** (`assets/audio/ui/`) | 9 cues | **5 / 9 (55.6%)** | `button_click`, `tab_switch`, `alert_warn`, `slider_tick` have **0 call sites** (`SJ-02`) |
| **Gameplay SFX Cues** (`assets/audio/sfx/`) | 23 cues | **~14 / 23 (60.9%)** | `combat_*` (5), `auction_won`, `craft_pill`, `tribulation_start` orphaned; hatch/seal mismatched (`SJ-04`) |
| **Combat Art VFX & SFX Recipes** | 664 / 664 arts (`0` missing stems) | 664 / 664 | Strong! Gap is non-hit combat events (`heal`/`cull`/`empower`/`reflect`) being silent (`SJ-08`) |
| **Companion Strike SFX** (`sfx_recipes.json`) | 26 stems (10 beast + 8 swarm + aliases) | **2 / 26 (`beast_generic` / `swarm_generic`)** | Live `comp_id` is `"beast:b1"` / `"colony:c1"`, bypassing all 24 species stems (`SJ-05`) |
| **Đạo Đồ Keystone/Start Halos** | 58/58 keystones + 11/11 starts | 69 / 69 visual, **0 audio** | Halos render cleanly; allocating any node/notable/keystone/mastery is 100% silent (`SJ-07`) |
| **Non-Combat VFX (#7–#10)** | 5 screens wired | **4 / 5 active** | Alchemy brew celebration (`abode_screen.gd`) reads nonexistent `alchemy_brew_*` DTO keys (`SJ-06`) |
| **Shader `reduced_motion` Guards** | 20 `.gdshader` files | 16/20 native + `AliveLayer` clock freeze | `FightVfxLayer.play_ko_climax` still plays 4×4 KO flipbook under `reduced_motion` (`SJ-12`) |

---

## Ranked Findings

### `SJ-01` (`P0`) — 37.9% of the Shipped Soundtrack (`25 / 66` Tracks: All 22 Great Sect Themes + All 3 Calamity Tracks) Is Unreachable Dead Audio, and War Music Never Plays on the Map

- **Severity:** `P0`
- **Player Impact:** Players who join *Thiên Xu Tông*, *Tùng Đạo Tông*, *Lạc Hà Tông*, *Thính Vũ Lâu*, *Băng Tâm Cốc*, *Thủy Vi Cốc*, or *Phượng Minh Cốc* — or who live through a continent-shaking Great Calamity or Sect War — **never hear a single bar of the 22 bespoke Great Sect tracks or 3 Calamity tracks** already shipped in the `.pck`. Every campaign loops only the generic `map_peace` pool on the overworld, starving faction identity and world-crisis dread of their strongest emotional anchor.
- **Concrete Evidence:**
  - `src/gameplay/world/world_builder.gd:254,288-289`: Stores the canonical slug in `rec["key"] = str(s.key)` (e.g., `"thien_xu"`), while `_db.add("sects", rec)` assigns an auto-incremented database ID via `WorldDB.reserve_id("sects")` (`src/gameplay/world/world_db.gd:14,1586-1597`), producing `"s1"`, `"s2"`, …, `"s50"`.
  - `src/gameplay/session/game_query.gd:2617-2665`: `GameQuery.sect()` builds `sect_view` with `"id": str(srec.id)` (`"s1"`) and **never exports `"key"`** (even though line 2667 uses `srec.get("key", "")` internally!). It also **never exports `"at_war"`** anywhere in the returned dictionary.
  - `src/ui/greybox/map_screen.gd:6094-6111`: `_sync_music_context()` executes:
    - Line 6098: `sect_key = str((sv["sect"] as Dictionary).get("id", ""))` → always passes `"s1".."s50"`, which **never matches** the 7 folder names in `assets/data/audio_config.json:501-840` (`bang_tam`, `lac_ha`, `phuong_minh`, `thien_xu`, `thinh_vu`, `thuy_vi`, `tung_dao`).
    - Line 6099: `if bool(sv.get("at_war", false)): at_war = true` → always `false` because `GameQuery.sect()` omits `"at_war"`.
    - Line 6107: `"in_calamity": false` → hardcoded `false` forever, leaving all 3 tracks in `assets/audio/music/calamity/` (`beneath_the_shifting_heavens.ogg`, `buried_in_the_ancient_abyss.ogg`, `the_ninth_bell.ogg`) 100% unreachable.
- **Root Cause & Fix Sketch:** `[ $0 in-repo | Effort: S ]`
  1. In `GameQuery.sect()` (`src/gameplay/session/game_query.gd:2617-2665`), add `"key": str(srec.get("key", ""))` to `sect_view` and `"at_war": _sect_is_at_war(s, sid)` to `out` (and expose an `active_calamity` boolean on `GameQuery.clock()` or `GameQuery.world_markers()` when a continent calamity/crisis is active).
  2. In `MapScreen._sync_music_context()` (`src/ui/greybox/map_screen.gd:6094-6111`), read `sect_key = str((sv["sect"] as Dictionary).get("key", ""))` (with fallback to `here_sect.key` when visiting a Great Sect seat as a rogue cultivator!) and wire `"in_calamity"` to active world calamities.
  3. Add a GdUnit4 regression test asserting that a player in each of the 7 Great Sects resolves `MusicDirector.select_active_pool(...) == "sect_theme"` with non-empty tracks.
- **Cross-Lane Links:** `@tech-release-auditor` (25 dead OGG files inflating `.pck` while unreachable), `@systems-balance-auditor` (Sect War & Calamity state visibility in `GameQuery`).

---

### `SJ-02` (`P1`) — Four of Nine Shipped UI Audio Cues (`button_click`, `tab_switch`, `alert_warn`, `slider_tick`) Have Zero Call Sites; Every Button, Tab, Slider, and Full-Screen Workshop Is Silent

- **Severity:** `P1`
- **Player Impact:** *Ten Thousand Daos* is a dense, menu-rich Paradox-style strategy RPG where players spend 80%+ of their time clicking buttons, flipping tabs across 29 windows, adjusting auction/barter/volume sliders, and entering full-screen workshops (*Cave Abode*, *Đạo Đồ*, *Refining*, *Talismans*, *Auction House*). Right now, **every single click, tab switch, slider drag, HUD alert appearance, and full-screen open/close produces zero audio feedback**, making the entire carved-rosewood UI feel papery and lifeless despite all 9 mastered OGG UI cues sitting ready in `assets/audio/ui/`.
- **Concrete Evidence:**
  - `assets/data/audio_config.json:956-997` + `python -I tools/audio/install_audio.py status -v`: Confirms `9/9` UI cues are installed on disk (`button_click.ogg`, `window_open.ogg`, `window_close.ogg`, `tab_switch.ogg`, `toast_notify.ogg`, `alert_warn.ogg`, `refusal.ogg`, `save_ok.ogg`, `slider_tick.ogg`).
  - Full codebase scan across `src/`:
    - `button_click`: **0 live call sites** (only mentioned in a doc comment at `src/ui/audio/audio_manager.gd:73`).
    - `tab_switch`: **0 call sites**.
    - `alert_warn`: **0 call sites** (`src/ui/hud/alert_row.gd` has `0` audio hooks when new alerts appear).
    - `slider_tick`: **0 call sites** (not even `src/ui/audio/music_player_widget.gd:511` or `src/ui/windows/game_menu.gd` settings sliders!).
    - `window_open` / `window_close`: ONLY wired to `WindowHost` (`src/ui/greybox/map_screen.gd:4886,4902`) and `GameMenu` (`map_screen.gd:5804`). **Silent** on `FullScreenHost` (`_open_full` / `_close_full` at `map_screen.gd:7843,9182`), `CentreWindow` (`centre_window.gd`), `PlacesPanel`, `TextPanel`, and `MapContextMenu`.
- **Root Cause & Fix Sketch:** `[ $0 in-repo | Effort: S–M ]`
  1. Add a lightweight global UI-click listener on `MapScreen` (or a tiny `UiAudioBinder` helper listening to `SceneTree.node_added` / `BaseButton.pressed` & `TabBar.tab_changed` & throttled `Slider.value_changed` with a 60 ms cooldown and opt-out metadata `&"ui_audio_silent"`) so every button, tab, and slider automatically plays `button_click` / `tab_switch` / `slider_tick` without touching 29 window scripts.
  2. Emit `_audio.play_ui("window_open")` / `"window_close"` in `MapScreen._open_full()` (`map_screen.gd:7848`) and `_close_full()` (`map_screen.gd:9191`), plus `_audio.play_ui("alert_warn")` when `AlertRow` adds a new high-priority warning pill.
  3. Add subtle `pitch_jitter: 0.04` to `button_click`, `tab_switch`, and `slider_tick` in `audio_config.json` (see `SJ-11`).
- **Cross-Lane Links:** `@ui-visual-auditor` (tactile responsiveness of carved-rosewood chrome & `GameMenu` sliders), `@loop-feel-auditor` (seasonal click satisfaction).

---

### `SJ-03` (`P1`) — Music Transitions Jolt & Stall: Single-Player Fade-to-Silence (No Crossfade), Combat (`war`) Deferred Behind Calm Map Music for Up to 60 s, and Opening Pause/Settings Kills the Active Track

- **Severity:** `P1`
- **Player Impact:** Entering a life-or-death duel (`30–60 s` typical length) while a serene bamboo-flute `map_peace` track has `<= 60 s` remaining leaves the peaceful music playing **through the entire fight**. Conversely, when a fight ends, war drums keep pounding on the peaceful overworld for up to a minute. Worse, pressing `Esc` to check Settings or save for 3 seconds **immediately triggers a 4-second fade-out and replaces your music with Title Screen music** (`in_menu` priority 100, `interrupts: true`), then fades out AGAIN when you close the menu. And when a pool switch *does* happen, there is no crossfade — the old track fades to total silence over 4 seconds, stops dead, and the new track starts abruptly at `0.0 dB`.
- **Concrete Evidence:**
  - `src/ui/audio/music_director.gd:22,330,339-364`: `MusicDirector` allocates only **one** `_player: AudioStreamPlayer`. `_begin_fade_out_to_pending()` tweens `_player.volume_db` to `MIN_DB` over `fade_sec` (`4.0 s`), stops `_player`, resets `volume_db = 0.0`, and starts the next track with zero overlap and zero fade-in.
  - `assets/data/audio_config.json:19-20,52-57`: `"war"` has `"interrupts": false`, and `"long_remaining_sec": 60.0`. `music_director.gd:275-278` returns `"defer_until_end"` whenever `not interrupts and remaining <= 60.0`.
  - `src/ui/greybox/map_screen.gd:6090-6110`:
    - `in_fight` reuses `"at_war": at_war` (non-interrupting!) instead of an interrupting combat trigger or fast crossfade.
    - `"in_menu": _menu != null and _menu.visible and not in_fight and not in_trib` fires whenever the in-game Pause/Settings overlay opens, not just on the Title/New-Game screen!
    - `"in_tribulation"` only checks `_full.visible and _tribulation_screen.visible` (`map_screen.gd:6091`) — when watching a Tribulation Boss fight in `FightScreen` via console (`fight tribulation`) or if `_full` hides during combat, `in_tribulation` drops to `false`.
    - `"special_event"` (`event_special` pool: 3 majestic tracks including `dawn_of_a_new_realm.ogg` and `ascension_beyond_mortal_dust.ogg`) **only fires on `SuccessionScreen`** (`map_screen.gd:6105`) — never on Major Realm Breakthroughs, Ascension, or Great Project completion!
- **Root Cause & Fix Sketch:** `[ $0 in-repo | Effort: M ]`
  1. Upgrade `MusicDirector` from 1 to **2 A/B `AudioStreamPlayer`s** (mirroring `AudioCueRouter`'s A/B ambience crossfader) with a clean `1.8–2.5 s` equal-power/dB crossfade (fast `0.9 s` crossfade on combat/tribulation interrupt).
  2. Split `in_fight` from map `at_war` (or set `interrupts: true` for active `FightScreen` combat, returning to map/sect music smoothly on fight close) and check `fight_screen.is_tribulation_fight()` for `in_tribulation`.
  3. Restrict `"in_menu"` to Title Screen / Birth Creation only (never in-game Pause/Settings; optionally apply a subtle `-4 dB` duck while Pause is open).
  4. Trigger `"special_event"` temporarily (1 track or 20 s stinger window) on Major Realm Breakthroughs and Great Project stage completions so `dawn_of_a_new_realm.ogg` actually plays at the dawn of a new realm!
- **Cross-Lane Links:** `@loop-feel-auditor` (combat tension curve & breakthrough payoff), `@ui-visual-auditor` (Pause/Settings menu UX).

---

### `SJ-04` (`P1`) — Eight of 23 Shipped Gameplay SFX Cues Are Orphaned or Mismatched (`combat_*`, `auction_won`, `craft_pill`, Hatch/Seal), and Refining Failure Plays the Success Hammer Sound

- **Severity:** `P1`
- **Player Impact:** Major gameplay payoffs either stay eerily silent or play the **wrong emotional sound**: starting a fight, winning vs. losing a duel (especially when skipping with `S` or timing out), winning an Auction lot, brewing an Alchemy pill, hatching a Spirit Beast egg / Insect brood, and inscribing a *Phù Bảo* step all fail to fire their dedicated OGG SFX cues. Worse, when a Refining attempt fails with a **cracked billet (`cracked_billet`)** or **safe fail (`safe_fail`)**, the player hears the exact same triumphant `craft_forge.ogg` forging chime as a masterpiece crit!
- **Concrete Evidence:**
  - **Combat lifecycle cues (`combat_start`, `combat_win`, `combat_loss`, `combat_hit`, `combat_crit`):** `src/ui/fight/fight_screen.gd:1308-1363` (`open_fight`) never plays `combat_start`; `fight_screen.gd:2229-2231,3114-3136` (`_trigger_live_ko_climax`) only plays `ko_finisher` (identical for win and loss, and skipped completely on `S` skip, Draw, or Timeout) and never calls `_audio_manager.play_sfx("combat_win" / "combat_loss")`. `src/gameplay/` emits **0** `"kind": "combat"` events.
  - **Action-name mismatches between `MapWindowRouter` (`src/ui/greybox/map_window_router.gd:6-53`) and `AudioCueRouter._OK_ACTION_CUES` (`src/ui/audio/audio_cue_router.gd:215-243`):**
    - Beast/Insect hatching emits `"hatch_beast"` and `"hatch_insect"`, whereas `_OK_ACTION_CUES` checks `"hatch"` and `"hatch_egg"` → **silent**.
    - Talisman / *Phù Bảo* sealing emits `"multi_begin"`, `"multi_step"`, `"multi_continue"`, `"multi_end"`, whereas `_OK_ACTION_CUES` checks `"craft_talisman"` / `"draw_talisman"` / `"seal_phu_bao"` → **silent on every inscription step**.
    - Auction clearing (`src/gameplay/economy/market_auctions_clearing.gd:86`) returns `{"winner": ..., "hammer": ...}` without an `events` entry `"kind": "auction_won"`, and `src/ui/windows/auction_house.gd` has **0** audio calls → `auction_won.ogg` **never plays**.
    - Alchemy runs via seasonal focus inside `end_season` (`turn_settle`), never emitting `craft_pill` or `pill_brewed` → `craft_pill.ogg` **never plays**.
  - **Refining failure plays success audio:** `src/gameplay/session/game_session.gd:3034,3089` sets `"outcome_kind": "cracked_billet"` / `"safe_fail"` while keeping `"ok": true`. `src/ui/greybox/map_screen.gd:4700` forwards `done_action` (`custom_forge`/`named_forge`/`tier_raise`) directly to `_audio.on_action_result()`, which checks only `ok` (`audio_cue_router.gd:295`) and fires `craft_forge.ogg` on ruined crafts!
- **Root Cause & Fix Sketch:** `[ $0 in-repo | Effort: S–M ]`
  1. Add `"hatch_beast": "beast_tame"`, `"hatch_insect": "beast_tame"`, `"multi_begin": "craft_talisman"`, `"multi_step": "craft_talisman"` to `AudioCueRouter._OK_ACTION_CUES`.
  2. In `AudioCueRouter.resolve_action_cues()`, inspect `res.get("outcome_kind", "")`: route `"cracked_billet"` / `"safe_fail"` to `"sfx_gp_setback"` or `"refusal"` (or a dedicated crack cue), and route `"crit"` to a slightly pitched-up (`1.08×`) `craft_forge` + `"achievement_unlock"` sparkle layer.
  3. Wire `FightScreen.open_fight()` → `_audio_manager.play_sfx("combat_start")` and Fight end overlay (both live KO and `S`/Draw/Timeout) → `_audio_manager.play_sfx("combat_win" if player_won else "combat_loss")`.
  4. Wire `AuctionHouse.on_step_result()` when `status == "sold"` and `winner_id == player_id` → `_audio.play_sfx("auction_won")`, and wire seasonal Alchemy pill completion in `end_season` → `craft_pill`.
- **Cross-Lane Links:** `@loop-feel-auditor` (combat, crafting, auction payoff loops), `@systems-balance-auditor` (refining/alchemy/auction result payloads).

---

### `SJ-05` (`P1`) — All 26 Bespoke Companion Strike SFX Stems Fall Back to Generic `beast_generic`/`swarm_generic` in Live Combat, and Sprint 2–3's +15 Spirit Beasts Lack Alias Coverage

- **Severity:** `P1`
- **Player Impact:** *Ten Thousand Daos* ships 26 handcrafted companion audio stems (`assets/audio/sfx/combat/companions/` — frost wolf howls, phoenix/luan cries, iron tortoise stomps, crane shrieks, and all 8 distinct Spirit Insect swarm species: *Thiết Khải*, *Lôi Châm*, *Bích Độc*, *Hàn Tằm*, *Huyết Sát*, *Xích Diễm*, *Thôn Linh*, *U Ảnh*). In live combat, **every single Spirit Beast and Spirit Insect swarm falls back to generic `beast_generic` or `swarm_generic`**, flattening Beast Tamer and Insect Swarm builds audibly — and several of Sprint 2–3's **+15 new Spirit Beasts** (`swallow`, `hawk`, `carp`, `petrel`, `jay`, `mare`, `moth`) also fall back to the default `"fox"` phantom strike sprite visually!
- **Concrete Evidence:**
  - `src/gameplay/combat/fight/fighter_compiler.gd:1891,1916-1925` & `1982,2003-2012`: Compiles beasts with `comp_id = "beast:" + bid` (runtime DB ID) and insect colonies with `comp_id = "colony:" + cid`. `side_info_companions` stores `{"id", "name", "kind", "dtype", "cd", "count", "tags"}` — it **omits `"family"` and `"species"`** (even though `fid = BeastKeeper.beast_family_id(gd, rec)` is computed 3 lines later at line 1928, and `sid` is already in `pub_tags` at line 1988!).
  - `src/ui/fight/fight_screen.gd:3677-3678,3780`: `_companion_vfx_info()` reads `cd.get("family", "")` and `cd.get("species", "")` (both always `""`!), and line 3780 calls `_sfx_mixer.play_companion_strike(art_id, c_is_swarm)` passing **only the opaque ID `"beast:<bid>"` / `"colony:<cid>"`**, never `cinfo.name`, `cinfo.family`, or `cinfo.tags`!
  - `src/ui/audio/combat_sfx_mixer.gd:1214-1281`: `_resolve_companion_key()` tries to match `"<bid>"` / `"<cid>"` against species keys and `alias_pairs`, fails every check, and hits line 1276 (`"swarm_generic"` / `"beast_generic"`).
  - Sprint 2–3 `+15` new Spirit Beasts in `assets/data/world_history.json` (`beasts`, 36 total) include `swallow`, `hawk`, `carp` (×2), `petrel`, `jay`, `mare`, `moth`, plus pre-existing `sparrow`, `drongo`, `magpie`, `kingfisher`, `cow`:
    - `combat_sfx_mixer.gd:1243-1269` (`alias_pairs`) is missing `swallow`, `hawk`, `carp`, `petrel`, `jay`, `mare`, `moth`, `sparrow`, `drongo`, `magpie`, `kingfisher`, `cow`.
    - `src/ui/fight/fight_vfx_layer.gd:10687-10718` (`_resolve_companion_sprite_key`) handles `sparrow`/`drongo`/`magpie`/`kingfisher`/`hawk`/`mare`/`moth`, but misses `swallow`, `petrel`, `jay` (should route to `"crane"`) and `carp` / `linh ngư` (should route to `"dragon"` water surge instead of falling through to `"fox"`!).
- **Root Cause & Fix Sketch:** `[ $0 in-repo | Effort: S ]`
  1. In `FighterCompiler.compile_companions()` (`fighter_compiler.gd:1916-1925,2003-2012`), include `"family": fid` on beast `side_info_companions` entries and `"species": sid` on colony entries.
  2. In `FightScreen` (`fight_screen.gd:3780`), pass a combined resolution key or `cinfo` (`family` / `species` / `tags` / `name`) into `CombatSfxMixer.play_companion_strike()` so all 24 species/family stems trigger reliably.
  3. Expand `combat_sfx_mixer.gd:1243-1269` `alias_pairs` and `fight_vfx_layer.gd:10697-10718` keyword tables to cover all 36 Spirit Beasts (`swallow`/`petrel`/`jay`/`hawk`/`sparrow`/`magpie`/`drongo`/`kingfisher` → bird/raptor; `carp`/`ngư` → aquatic/water_dragon; `mare` → `spirit_steed`; `cow` → `cattle_turtle`; `moth` → `swarm_generic` / `"insect"`).
- **Cross-Lane Links:** `@systems-balance-auditor` (36 Spirit Beast roster & companion build identity).

---

### `SJ-06` (`P1`) — Non-Combat VFX #10 Alchemy Brew Celebration Is Unreachable Dead Code in Live Gameplay (`GameQuery.abode()` Never Supplies `alchemy_brew_*` Keys)

- **Severity:** `P1`
- **Player Impact:** While Refining and Talismans both flash rewarding shader bursts on completion, **Alchemy pill brewing inside the Cave Abode never triggers its emerald-gold cauldron condensation celebration** (`play_alchemy_brew_vfx`) during live play — the player's herbs silently convert into pills across a season turn with neither VFX (`SJ-06`) nor `craft_pill.ogg` SFX (`SJ-04`).
- **Concrete Evidence:**
  - `src/ui/windows/abode_screen.gd:133-136,833-852`: `AbodeScreen` specifically watches `v.get("alchemy_brew_count", -1)`, `v.get("alchemy_brew_completed", false)`, and `v.get("alchemy_brew_crit", false)` to fire `play_alchemy_brew_vfx(brew_crit)` using `NonCombatVfxFx.TEX_GOLDEN_FURNACE` / `TEX_LOTUS_BLOOM`.
  - Full scan across `src/gameplay/`: **0 occurrences** of `alchemy_brew_count`, `alchemy_brew_completed`, or `alchemy_brew_crit` anywhere in `GameQuery` or `GameSession`. Those keys exist *only* in `abode_screen.gd` and its unit-test fixture!
  - Note also a redundant branch at `abode_screen.gd:845-848` (`if explicit_brew or ... elif explicit_brew:`).
- **Root Cause & Fix Sketch:** `[ $0 in-repo | Effort: S ]`
  1. Track cumulative pill brews (and last-season brew crit flag) in `GameSession` / `GameQuery.abode()` and populate `alchemy_brew_count`, `alchemy_brew_completed`, and `alchemy_brew_crit` in the abode DTO (plus fire a toast + `craft_pill.ogg` when a seasonal brew finishes on the map!).
  2. Clean up the duplicate `elif explicit_brew` branch at `abode_screen.gd:847`.
- **Cross-Lane Links:** `@loop-feel-auditor` (Alchemy loop payoff), `@tech-release-auditor` (test-only DTO contract drift).

---

### `SJ-07` (`P2`) — Silent Core Gameplay Verbs: Over 55 of ~75 Distinct Window Actions (Including All Đạo Đồ Node Allocations, Market/Barter Trades, Sect Promotion, and Dao Companion Bonds) Have Zero Audio

- **Severity:** `P2`
- **Player Impact:** The game's signature buildcraft moments — allocating a **Đạo Đồ** Dao mark, unlocking a Notable, awakening a Keystone (with its painted 60-halo constellation bloom!), claiming a Mastery, purchasing a rare manual at Market/Barter, equipping a freshly forged natal artifact, advancing to Inner Disciple / Elder in a Sect, traveling across the continent, or forming a **Đạo Lữ (Dao Companion)** bond — all happen in **total silence**. Compare Path of Exile's crystalline skill-point chime or CK3's coin clink / horn swell: right now the visual craft of Đạo Đồ and the Map outstrips its audio feedback by miles.
- **Concrete Evidence:**
  - `src/ui/greybox/map_window_router.gd:6-53` dispatches ~75 distinct session actions; `src/ui/audio/audio_cue_router.gd:215-243` maps only 18 action strings (several mismatched per `SJ-04`), leaving **55+ player actions silent**.
  - `src/ui/greybox/map_screen.gd:4683-4700`: For Đạo Đồ node allocation (`done_action == "tree_step"`), line 4698 explicitly wipes `done_action = ""` *before* line 4700 calls `_audio.on_action_result(done_action, result)`! Neither `dao_do_screen.gd`, `dao_do_canvas.gd`, `way_graph_view.gd`, nor `way_glimpse_modal.gd` has a single audio reference.
  - Major silent verbs verified across `src/ui/windows/`:
    - **Đạo Đồ / The Way:** `tree_step` (Dao mark / Notable / Keystone), `tree_mastery_apply`, `tree_choose_start`, `way_apply`, `side_tree_apply`.
    - **Economy & Gear:** `buy_bulk`, `sell_bulk`, `buy_showcase`, `pawn_item`, `commit_barter`, `barter_tier1`, `collect_claim_box`, `consign_auction_item`, `equip`, `unequip`, `use_item`, `learn`, `learn_blueprint`, `learn_talisman_pattern`, `learn_sect_diagram`, `place_diagram_art`, `raise_diagram`, `slot_talisman`.
    - **Progression, Social & World:** `promote`, `join_sect`, `leave_sect`, `person_verb` (chat / gift / romance / Dao Companion / spar), `quest_accept`, `quest_deliver`, `raise_abode`, `claim_abode`, `formation_build`, `build_work`, `fund_building`, `travel_place`, `succeed_heir`, `succeed_rebirth`.
- **Root Cause & Fix Sketch:** `[ $0 in-repo for immediate reuse | Optional API ~$2–$4 for 10–12 bespoke ElevenLabs SFX | Effort: M ]`
  1. **Zero-cost immediate pass (`$0`):** Preserve `done_action` on `tree_step` (with node kind metadata: normal / notable / keystone / mastery) and map existing cues with tasteful pitch scaling (`save_ok` / `toast_notify` / `sfx_gp_pledge` / `achievement_unlock` / `craft_forge` / `craft_talisman`) for key milestones (`promote`, `join_sect`, `formation_build`, `raise_abode`, `quest_deliver`, `succeed_heir`/`succeed_rebirth`).
  2. **Optional bespoke SFX pass (`[API ~$2–$4]` via ElevenLabs Creator, `-16 LUFS` OGG):** Generate 10–12 high-frequency Xianxia foley cues: `dao_mark_allocate` (jade/crystal chime, pitched up +15% for Notable, deep harmonic chord for Keystone/Mastery), `way_unlock` (guqin harmonic swell), `trade_coins` (spirit-stone crystal clink), `equip_gear` (silk/metal sheath), `scroll_learn` (parchment unfurl + ink chime), `sect_promote` (ceremonial bronze bell), `bond_dao_lu` (warm guzheng/flute duo), `map_travel` (brushstroke whoosh), `pill_consume` (warm jade gulp/chime), `craft_fail_crack` (ceramic/metal crack).
- **Cross-Lane Links:** `@loop-feel-auditor` (tactile satisfaction of buildcraft, trade, and social loops), `@ui-visual-auditor` (Đạo Đồ & Astrolabe polish).

---

### `SJ-08` (`P2`) — Twelve Animated Combat Mechanical Events (`heal`, `cull`, `empower`, `cleanse`, `reflect`, `escape`, `combo step`, etc.) and Sprint 5 Combat HUD Telegraphs Are Completely Silent

- **Severity:** `P2`
- **Player Impact:** Regular art casts, wards, and companions are richly scored by `CombatSfxMixer`, yet **every non-hit combat mechanic fires its visual callout and shader effect in complete silence**: executing a foe with `CULL!`, snapping an `EMPOWERED!` reticle, cleansing a lethal debuff (`CLEANSED!`), bouncing damage with `REFLECT!`, triggering a life-saving **1-HP Death-Refusal pip shatter** (Sprint 5 `E12`), completing the **7-Star Dipper constellation** (Sprint 5 `E14`), or bathing in a massive `heal` wash lacks any audible punctuation. Because *Ten Thousand Daos* fights are sustain-and-engine auto-replays (`30–60 s`), these inflection points are *the* dramatic beats that tell the player their build engine just popped off!
- **Concrete Evidence:**
  - `src/ui/fight/fight_screen.gd:3850-3909`: Dispatches 12 VFX calls — `play_heal_wash` (lines 3856, 3863), `play_cull_execute` (line 3865), `play_engine_feed` (line 3871), `play_engine_bank` (line 3875), `play_combo_step` (line 3879), `play_escape_vanish` (line 3881), `play_movement_shift` (line 3886), `play_status_pulse` (lines 3891, 3894, 3896, 3899, 3904), `play_empower_glow` (line 3900), `play_reflect_counter` (line 3907) — with **zero `_sfx_mixer` calls** across the entire 60-line block.
  - `src/ui/fight/fight_hud_telegraphs.gd:16-19,208-281,840-995`: Sprint 5's live combat telegraphs (`Death-Refusal` pip transitioning `REFUSAL_ARMED -> REFUSAL_SPENT`, `7-Star Dipper` reaching `7/7`, `EmpowerReticleBadge` arming, `CounterPipBadge` hitting `cap - 1` gold pulse) are pure static `_draw()` redraws with no audio sting or trigger flash animation.
  - Existing stems in `assets/audio/sfx/combat/` already contain compatible resonance/cast/shatter/water/metal/wind stems that `CombatSfxMixer` can layer immediately without new audio generation.
- **Root Cause & Fix Sketch:** `[ $0 in-repo | Effort: S–M ]`
  1. Add a lightweight `play_mechanic_cue(kind: String)` method on `CombatSfxMixer` (respecting the `6`-voice cap, `50 ms` cooldown, speed compression, and scrub silence) mapped to existing stems on disk:
     - `cull` → heavy metal/thunder resonance + `-3 dB` micro-duck
     - `empower` / `dipper_7` → rising pitched `qi_channel` / bell harmonic (`1.25×` pitch, `-4 dB`)
     - `heal` (only when `>= 6%` max HP to avoid spam) → soft water/jade shimmer (`-5 dB`)
     - `cleanse` → bright crystal chime (`1.3×` pitch, `-4 dB`)
     - `reflect` → crisp metallic parry ring (`ward_raise_sword_ring` / `ward_absorb` pitched `1.18×`)
     - `death_refusal_trigger` → dramatic `ward_shatter_bell` + brief gold-crimson callout `"DEATH REFUSED!"`
  2. Call `play_mechanic_cue()` from `fight_screen.gd:3858-3909` and when `FightHudTelegraphs` detects `REFUSAL_ARMED -> REFUSAL_SPENT` or `dipper_stars < 7 -> 7`.
- **Cross-Lane Links:** `@loop-feel-auditor` (combat excitement & build-engine readability), `@systems-balance-auditor` (Sprint 5 telegraph payoff).

---

### `SJ-09` (`P2`) — Major Non-Combat Milestones Feel Visually Flat Compared to Breakthroughs/Refining (`Dao Companion`, `Way Unlock`, `Auction Win`, `Sect Rank-Up`, `Succession`, `Perk Pick`)

- **Severity:** `P2`
- **Player Impact:** Non-Combat VFX #7–#10 elevated Realm Breakthroughs, Tribulation, Đạo Đồ, Refining, and Talismans into memorable Xianxia moments. By contrast, six equally monumental life milestones — **forming a Dao Companion (*Đạo Lữ*)**, **glimpsing/unlocking a Dao Way**, **winning a high-stakes Auction lot**, **earning a Sect Promotion**, **picking a Destiny Perk on Rebirth**, and **entering Samsara / Succession (`SuccessionScreen`)** — render as static parchment/text cards with zero particles, rings, or ceremonial shimmer.
- **Concrete Evidence:**
  - Full scan of `NonCombatVfxFx` calls across `src/ui/` (`45` total calls): confined strictly to 5 screens (`abode_screen.gd`, `character_window.gd`, `refining_window.gd`, `talisman_screen.gd`, `tribulation_screen.gd`).
  - `src/ui/windows/succession_screen.gd`, `src/ui/windows/auction_house.gd`, `src/ui/windows/sect_window.gd`, `src/ui/windows/relationships_window.gd`, `src/ui/windows/centre_window.gd`, `src/ui/windows/perk_picker_overlay.gd`, and `src/ui/dao_do/way_glimpse_modal.gd`: **0** `NonCombatVfxFx` calls and **0** `create_tween()` calls.
  - `NonCombatVfxFx.play_radial_celebration()` (`src/ui/windows/non_combat_vfx_fx.gd:296-462`) and `attach_spirit_array_layer()` (`587-659`) are already reusable, `MOUSE_FILTER_IGNORE`, zero-orphan, and `reduced_motion`-safe with 7 pre-cached additive flipbooks (`TEX_LOTUS_BLOOM`, `TEX_JADE_RAIN`, `TEX_GOLDEN_FURNACE`, `TEX_CINNABAR_SEAL`, `TEX_TALISMAN_DETONATE`, `TEX_HEAVEN_SHATTER`, `TEX_THUNDER_CLOUD`).
- **Root Cause & Fix Sketch:** `[ $0 in-repo | Effort: M ]`
  - Reuse `NonCombatVfxFx` (respecting `is_reduced_motion()` and calling `NonCombatVfxFx.cleanup_vfx_in(self)` on teardown/reset) at 6 milestone peaks:
    1. **Auction Win (`auction_house.gd`):** Gold-brass radial burst + `TEX_CINNABAR_SEAL` over the hammer card when `winner_id == player_id`.
    2. **Way Unlock (`way_glimpse_modal.gd` / `way_graph_view.gd`):** Celestial cyan-gold radial bloom + `TEX_LOTUS_BLOOM` (`include_aura_column = true`).
    3. **Sect Rank-Up (`sect_window.gd`):** Cinnabar-and-gold seal stamp burst (`TEX_CINNABAR_SEAL`) over the rank ladder header on `promote` success.
    4. **Dao Companion / Sworn Bond (`relationships_window.gd` / `centre_window.gd`):** Soft peach-gold lotus bloom (`TEX_LOTUS_BLOOM`) on bond formation.
    5. **Succession / Samsara (`succession_screen.gd`):** Subtle slow-rotating karma/reincarnation spirit-array backdrop (`attach_spirit_array_layer`, indigo-gold tint, opacity `0.18`, frozen under `reduced_motion`) behind the epitaph scroll.
    6. **Destiny Perk Pick (`perk_picker_overlay.gd`):** Brief golden spark burst when confirming a Destiny Perk.
- **Cross-Lane Links:** `@narrative-l10n-auditor` (emotional resonance of story/romance/succession beats), `@ui-visual-auditor` (overlay legibility & orphan safety).

---

### `SJ-10` (`P2`) — Abrupt Zero-Transition Screen Snaps Across `WindowHost`, `FullScreenHost`, `CentreWindow`, and `GameMenu`

- **Severity:** `P2`
- **Player Impact:** Opening or closing any side window, jumping into a full-screen workshop, popping an Event modal, or toggling `GameMenu` snaps instantaneously in 1 frame (`visible = true/false`). Combined with silent window transitions (`SJ-02`), navigating between the lush animated continent map and carved-rosewood panels feels abrupt rather than fluid and weighty — especially compared to `RefiningWindow`'s smooth R6 card reveal (`refining_window.gd`, which has 14 tweens).
- **Concrete Evidence:**
  - Full scan of `create_tween()` across the entire `src/ui/` tree: only **6 files** out of 100+ UI scripts use tweens (`refining_window.gd`: 14, `non_combat_vfx_fx.gd`: 2, `audio_cue_router.gd`: 2, `music_director.gd`: 1, `fight_screen.gd`: 1, `talisman_screen.gd`: 1).
  - `src/ui/windows/window_host.gd:278,348`: `visible = true` / `visible = false` with zero fade or subtle horizontal settle.
  - `src/ui/windows/full_screen_host.gd:444,507`: Hard `visible` flip on host and `_backdrop`.
  - `src/ui/windows/centre_window.gd`, `src/ui/windows/game_menu.gd`, `src/ui/windows/map_context_menu.gd`, `src/ui/hud/toast_stack.gd`: Zero entrance/exit tweens.
- **Root Cause & Fix Sketch:** `[ $0 in-repo | Effort: S–M ]`
  - Add a crisp, ultra-fast (`0.12–0.16 s`, `TRANS_CUBIC` / `EASE_OUT`) `modulate.a` + subtle `10 px` slide/settle entrance helper in `WindowUiHelpers` — **strictly bypassed (`0 ms` instant snap) whenever `reduced_motion` is enabled or in headless/test runs** so existing UI tests and screenshots remain 100% deterministic and zero-latency.
  - Apply to `WindowHost.open()`, `FullScreenHost.open()`, `CentreWindow` event cards, `MapContextMenu.open_at()`, and `ToastStack` slide-in.
- **Cross-Lane Links:** `@ui-visual-auditor` (visual polish & screenshot determinism), `@tech-release-auditor` (`crawl_ui.gd` zero-orphan/timing safety).

---

### `SJ-11` (`P2`) — Single-Pool Ambience (`map_default` Only) and Zero Cue Micro-Variation (`pitch_jitter: 0.0`, 1 Variant/Cue) Flatten Long-Session Immersion

- **Severity:** `P2`
- **Player Impact:** Over a 20–100 year cultivation life, the player hears the exact same 5 outdoor map ambience beds whether they are standing atop a blizzard-swept glacier peak, meditating inside an indoor Cave Abode spirit-array furnace, bidding inside a bustling Auction pavilion, or facing Heavenly Tribulation thunderclouds. Simultaneously, **21 of 23 gameplay SFX** and **all 9 UI cues** have `pitch_jitter: 0.0` and only a single audio file per cue, causing noticeable robotic "machine-gun" repetition on frequent actions (`turn_settle` every season, `auction_bid` every bid round, `window_open`, `button_click`).
- **Concrete Evidence:**
  - `assets/data/audio_config.json:843-857`: Defines only **1** ambience pool (`map_default`), called only twice at boot/session-start (`src/ui/greybox/map_screen.gd:538,905`) and never switched by screen, season, or region — even though `AudioCueRouter.set_ambience(pool_id)` (`src/ui/audio/audio_cue_router.gd:168-196`) already supports seamless `2.5 s` A/B crossfading between arbitrary pools!
  - `assets/data/audio_config.json:861-996`: `21/23` SFX cues (all except `sfx_gp_pledge: 0.04` and `sfx_gp_setback: 0.02`) and `9/9` UI cues configure `"pitch_jitter": 0.0`, and `install_audio.py status -v` confirms `1` file per cue across all 32 cues.
- **Root Cause & Fix Sketch:** `[ $0 in-repo for pitch jitter + ambience ducking | Optional API ~$3–$6 for 4–5 ambience pools + variant clips | Effort: S / M ]`
  1. **Zero-cost immediate win (`$0`, Effort `S`):** Add tasteful `"pitch_jitter": 0.03..0.05` in `audio_config.json` to high-frequency cues (`turn_settle`, `auction_bid`, `craft_forge`, `craft_pill`, `craft_talisman`, `button_click`, `tab_switch`, `window_open`, `window_close`, `slider_tick`) — `AudioCueRouter._play_from_pool()` (`audio_cue_router.gd:413-414`) already applies `pitch_jitter` natively! Also slightly attenuate map ambience (`-6 dB`) during `FightScreen` so combat SFX mix stays razor-clean.
  2. **Optional atmosphere upgrade (`[API ~$3–$6]`, Effort `M`):** Add 4 seamless 22 s `-26 LUFS` ambience pools leveraging the existing A/B crossfader: `abode_sanctum` (warm hearth + resonant spirit-vein hum), `market_auction` (distant pavilion murmur & tea-house chimes), `tribulation_storm` (low rolling thunder + high-altitude gale), and `winter_peaks` (crisp frost wind), switching automatically in `MapScreen._sync_music_context()`.
- **Cross-Lane Links:** `@ui-visual-auditor` (seasonal/workshop atmosphere alignment).

---

### `SJ-12` (`P3`) — Minor Reduced-Motion & Ward Visual Variety Gaps (`FightVfxLayer` KO Flipbook Strobe Under Reduced Motion; 27/57 Wards Stuck on Generic `"porcelain"` Style)

- **Severity:** `P3`
- **Player Impact:** Accessibility (`reduced_motion`) is extraordinarily well-implemented across almost the entire game (`16/20` shaders + `AliveLayer` + `NonCombatVfxFx` + `DaoDoCanvas` + `WayGraphView`), with one subtle leak: `FightVfxLayer.play_ko_climax()` still plays an animated `4×4` Heaven-Shatter flipbook (`opacity: 0.68`) when `reduced_motion` is enabled, risking frame-strobe for motion-sensitive players. Separately, although `FightVfxLayer` ships **10 bespoke painted ward silhouettes** (`ward_flame_phoenix_aegis`, `ward_earth_mountain_stele`, `ward_sword_array_ring`, `ward_talisman_vajra_seal`, `ward_hex_cloud_shell`, etc.), **nearly half of all wards (`27 / 57`, including 5 of Sprint 2's 13 new wards)** are stamped `"style": "porcelain"` in `vfx_recipes.json`, leaving 5 of the 10 painted silhouettes unused in the data table!
- **Concrete Evidence:**
  - `src/ui/fight/fight_vfx_layer.gd:2828-2841`: `play_ko_climax()` unconditionally spawns `FLIPBOOK_IMP_KO` (`4×4`, `840 ms`, `opacity: 0.68 if reduced else 0.96`), whereas `src/ui/windows/non_combat_vfx_fx.gd:396` explicitly skips 4×4 flipbooks under `reduced_motion` (`if not reduced_motion and flipbook_path != ""`) to avoid frame-strobe.
  - `assets/data/vfx_recipes.json` (`wards`, 57 entries) vs `src/ui/fight/fight_vfx_layer.gd:125-146` (`_WARD_STYLE_TEXTURES`, 10 distinct textures):
    - Current `vfx_recipes.json["wards"]` distribution uses only **5 of 10** styles: `porcelain` (27), `jade_lotus` (11), `obsidian` (9), `brass_bell` (8), `frost_aegis` (2).
    - **0 entries** use `"flame"`, `"earth"`, `"sword"`, `"talisman"`, or `"hex_cloud"` — even thematic matches like `phoenix-shell`, `s2a-a10-furnace-ash-veil`, `s2a-a11-blood-ward` (fire/flame), `boulder-shell`, `body-mountain-gate-ward`, `s2a-a4-cornerstone-reserved-ward` (earth/mountain), `blade-edge-hiding-veil` (sword), and `body-vajra-shell` (talisman/vajra) all declare `"style": "porcelain"`.
- **Root Cause & Fix Sketch:** `[ $0 in-repo | Effort: S ]`
  1. In `FightVfxLayer.play_ko_climax()` (`fight_vfx_layer.gd:2828`), guard `_spawn_flipbook_beat(...)` with `if not reduced:` (keeping the calm static crimson/gold ring & darkened defeat vignette under `reduced_motion`).
  2. Reassign thematic `"style"` tags in `assets/data/vfx_recipes.json["wards"]` from `"porcelain"` to `"flame"`, `"earth"`, `"sword"`, `"talisman"`, and `"hex_cloud"` across matching wards so all 10 painted ward silhouettes shine in Multi-Ward Stacking displays.
- **Cross-Lane Links:** `@ui-visual-auditor` (`reduced_motion` accessibility compliance & combat visual silhouette diversity), `@tech-release-auditor` (unused/underused ward art assets in `.pck`).

---

## Prioritized Polish Execution Plan

| Wave | Findings | Spend | Effort | Headline Impact |
|---|---|---:|---|---|
| **Wave 1 — Unblock Dead Shipped Assets (Highest ROI)** | `SJ-01`, `SJ-02`, `SJ-04`, `SJ-05`, `SJ-06` | **`$0 in-repo`** | `S–M` | Instantly revives **25 dead music tracks**, **4 dead UI cues**, **8 dead/mismatched gameplay SFX**, **24 dead companion SFX stems**, and **Alchemy VFX #10** already sitting in the repo. |
| **Wave 2 — Feel, Transitions & Milestone Juice** | `SJ-03`, `SJ-08`, `SJ-09`, `SJ-10`, `SJ-11` (jitter), `SJ-12` | **`$0 in-repo`** | `M` | True A/B music crossfades, instant combat music, silent-pause fix, combat mechanic SFX, 6 milestone celebrations, crisp `reduced_motion`-safe UI fades, pitch jitter, and all 10 ward silhouettes active. |
| **Wave 3 — Optional Bespoke Audio Expansion** | `SJ-07` (10–12 new foley cues) + `SJ-11` (4 indoor/storm ambience pools) | **`[API ~$5–$10]`** | `M` | Bespoke Đạo Đồ crystal chimes, spirit-stone trade clinks, Dao Companion guzheng stinger, cracked-billet shatter, and Abode/Market/Tribulation/Winter ambience beds. |
