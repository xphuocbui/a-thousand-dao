# Sensory & Juice Audit — *Ten Thousand Daos* (`Vạn Đạo Trường Sinh`)

**Auditor:** `@sensory-juice-auditor` (Clean-Room Pass on `HEAD`)  
**Scope:** Audio Mix & Loudness, Music/Ambience State Machine & Transitions, UI & Gameplay SFX Coverage, Combat Audio/VFX Choreography & Hit Feel, Non-Combat Milestone Payoffs & Screen Transitions  
**Method:** Read-only code inspection, `audio_config.json` / `sfx_recipes.json` / `vfx_recipes.json` static integrity checks, Ogg Vorbis header inspection across all 575 audio assets, and `ffmpeg volumedetect` loudness/peak measurements across all 117 music/ambience/UI/non-combat/cinema assets plus sampled combat SFX subfolders.

---

## Executive Diagnosis

*Ten Thousand Daos* has an impressively deep sensory foundation — 575 cleanly organized `.ogg` audio assets (zero broken file references across 66 music tracks, 9 ambience beds, 42 UI/gameplay cues, 397 `sfx_recipes.json` stems, and 885 `vfx_recipes.json` paths), a Paradox-style A/B crossfading `MusicDirector`, 28 combat VFX motion archetypes, and a reusable `NonCombatVfxFx` celebration kit. However, **critical wiring, mix-calibration, and timing faults severely undercut that investment in live play**: joining any of the 7 Great Sects permanently locks out 22 of 66 shipped music tracks; glaring loudness anomalies (a `+18.6 dB` `refusal.ogg` ear-blast, a `21.2 dB` ambience spread with inverted offsets, and Tier-2/3 ultimates averaging `4.5–15 dB` quieter than basic Tier-0/1 attacks) destabilize the mix without a Master limiter; `CombatSfxMixer` overrides 40 bespoke `ward_unique` stems with generic clips while ignoring 2,143 authored `lowpass_hz` cues; and combat's dramatic KO climax, hit-stop, and screen shake are blunted because `ResultOverlayBanner` immediately covers the KO flipbook on frame 0 while shake only jitters particles instead of the arena and portraits. Fixing the `$0 in-repo` routing, mix-leveling, and timing bugs below will unlock massive perceived AAA-indie polish from assets the project already owns.

---

## Ranked Findings

### SJ-01 — `sect_theme` Priority Lockout Permanently Silences 22 Map-Peace Tracks for Sect Members
- **Proposed Severity:** `P1`
- **Player Impact:** The moment a player joins any of the 7 Great Sects (the dominant gameplay path), the soundtrack locks exclusively into that sect's 3–4 tracks in a rigid, deterministic loop (`min_repeat_gap: 3` on a 3-track folder = `A -> B -> C -> A -> B -> C` forever). All 22 peaceful exploration tracks (`map_peace` 18 + `map_peace_solo` 2 + `map_peace_medieval` 2 — a full third of the 66-track OST) become **100% unreachable** for the rest of that cultivator's life.
- **Exact Verified Evidence:**
  - `assets/data/audio_config.json:63-93`: `sect_theme` has `"priority": 5`, while `map_peace` (18 tracks, weight `1.0`), `map_peace_solo` (2 tracks, weight `0.45`), and `map_peace_medieval` (2 tracks, weight `0.35`) all have `"priority": 0`.
  - `src/ui/audio/music_director.gd:244-255`: `select_active_pool()` picks strictly the highest-priority matching pool (`prio > best_priority` clears lower-priority candidates).
  - `src/ui/greybox/map_screen.gd:7087-7099`: `_sync_music_context()` unconditionally populates `sect_key` from the player's own sect membership (`GameQuery.sect(session).sect.key`) regardless of player location or open screen.
  - Asset counts: 6 of 7 sect folders (`bang_tam`, `lac_ha`, `phuong_minh`, `thinh_vu`, `thuy_vi`, `tung_dao`) have 3 tracks; `thien_xu` has 4 tracks; `map_peace*` totals 22 tracks.
- **Concrete Fix Proposal:** Demote `sect_theme` to `"priority": 0` with `"weight": 0.75` (so sect identity weaves organically alongside the 22 continent exploration tracks when roaming), OR keep `sect_theme` at priority `5` **only** when the player is physically at a sect headquarters / viewing `SectWindow`, passing `sect_key = ""` elsewhere on the map. Cap `min_repeat_gap` dynamically below track count (`tracks.size() - 1` works, but a 3-track pool still cycles rigidly without blending).
- **Effort:** `XS`
- **Cost:** `$0 in-repo`

---

### SJ-02 — Severe Audio Loudness Anomalies (`+18.6 dB` Refusal Blast, `21.2 dB` Inverted Ambience Mix, Quiet Ultimates/Celebrations) & Missing Master Limiter
- **Proposed Severity:** `P1`
- **Player Impact:** Players suffer startling volume shocks when clicking invalid actions, jarring `+16 dB` ambient surges during 120-second map ambience rotations, barely audible bamboo-grove/rain/abode beds, and anticlimactic audio hierarchy where winning an auction, succeeding a breakthrough, unlocking a Đạo Đồ Notable, or unleashing a Tier-3 Ultimate sounds noticeably **quieter** than mundane actions. Without a Master bus limiter, simultaneous 6-voice combat bursts + music + UI cues risk digital clipping.
- **Exact Verified Evidence (`ffmpeg volumedetect` across shipped `.ogg` files + `audio_config.json`):**
  - **UI ear-blast (`18.6 dB` spread across 9 UI cues):** `assets/audio/ui/refusal/refusal.ogg` measures **`-8.1 dB` mean RMS** (`volume_db: 0.0` at `audio_config.json:1045`) vs `button_click.ogg` (`-26.7 dB`), `slider_tick.ogg` (`-26.3 dB`), `tab_switch.ogg` (`-25.5 dB`), and UI median (`-22.1 dB`).
  - **Inverted ambience offsets (`21.2 dB` effective spread across 9 beds, base `ambience.volume_db = -10.0` at `audio_config.json:850-876`):**
    - `amb_bamboo_grove_stream.ogg`: raw `-31.0 dB` + track `-6.0 dB` + base `-10.0 dB` = **`-47.0 dB`** (inaudible).
    - `amb_courtyard_rain_eaves.ogg`: raw `-31.7 dB` + track `-4.0 dB` + base `-10.0 dB` = **`-45.7 dB`** (inaudible).
    - `amb_twilight_valley_stillness.ogg` (`-32.5 dB` raw -> `-42.5 dB`), `abode_sanctum_01.ogg` (`-31.7 dB` -> `-41.7 dB`), `winter_peaks_01.ogg` (`-31.5 dB` -> `-42.5 dB`).
    - Conversely, in the **same** `map_default` pool: `amb_misty_mountain_wind.ogg` is `-17.8 dB` raw (`-30.8 dB` eff., **`+16.2 dB` louder** than bamboo stream!) and `amb_cloud_pavilion_chimes.ogg` is `-22.8 dB` raw (`-32.8 dB` eff.).
    - `tribulation_storm_01.ogg` is `-16.8 dB` raw **plus `+1.0 dB` pool boost** = **`-25.8 dB`** effective (`+21.2 dB` over bamboo stream, nearly competing with music at `-20.1 dB` median!).
  - **Inverted celebration & progression loudness (`13.1 dB` spread across 33 non-combat SFX):**
    - `auction_won.ogg` (`-27.0 dB`) is **`7.5 dB` quieter** than `auction_bid.ogg` (`-19.5 dB`).
    - `breakthrough_success.ogg` (`-24.5 dB`) is **`4.9 dB` quieter** than `breakthrough_fail.ogg` (`-19.6 dB`).
    - `sfx_daodo_mark_allocate.ogg` (minor node: `-18.6 dB` raw, `-19.6 dB` eff.) is **`3.5 dB` louder** than `sfx_daodo_notable_unlock.ogg` (`-23.1 dB`) and `1.3 dB` louder than `sfx_daodo_keystone_awaken.ogg` (`-20.9 dB` eff.).
    - `ward_raise_talisman.ogg` measures `-34.4 dB` mean RMS vs `ward_raise_bell.ogg` at `-18.0 dB` (`16.4 dB` gap).
  - **Inverted combat tier loudness (sampled 12 files per subfolder):** Multi-layer Tier-0/1 stems (`combat/cast` avg `-18.4 dB`, `combat/impact` avg `-18.6 dB`) stack 3–4 voices (~`-14 dB` summed), whereas single-voice Tier-2 (`combat/t2` avg `-23.1 dB`, min `-33.8 dB`) and Tier-3 ultimates (`combat/hero` avg `-22.6 dB`, min `-31.8 dB`) play solo at `hero_gain_db: 0.0` — making signature/ultimate arts sound **4.5–15 dB quieter** than basic arts.
  - **Music source spread (mild but audible):** `flow-direct-compose` averages `-19.8 dB` (up to `-17.5 dB`) vs `elevenlabs-music-v1` at `-21.0 dB` (down to `-21.4 dB`), a `4.9 dB` full-OST spread (`-22.4` to `-17.5 dB`).
  - **Zero peak protection:** `default_bus_layout.tres:1-31` defines `Master`, `Music`, `Ambience`, `SFX`, `UI` at `0.0 dB` with **zero** effects (`AudioEffectHardLimiter` / `AudioEffectCompressor`).
- **Concrete Fix Proposal:**
  1. Run an offline loudness-normalization pass (`ffmpeg loudnorm` or calibrated `audio_config.json` + `sfx_recipes.json` gain offsets) targeting consistent integrated loudness bands: Music `-18 LUFS`, Ambience `-30 LUFS` (fixing the inverted `track_volumes_db` for bamboo/rain/wind/storm), UI `-22 LUFS` (immediately pulling `refusal` down by `-14 dB`), Standard SFX `-18 LUFS`, Major Celebrations & Tier-2/3 Hero Clips `-15 to -16 LUFS`.
  2. Add an `AudioEffectHardLimiter` (`ceiling_db = -1.0`) to `Master` and a gentle `AudioEffectCompressor` on `SFX` in `default_bus_layout.tres`.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### SJ-03 — Combat KO Climax Choreography Is Instantly Covered by `ResultOverlayBanner` at `t = 0 ms`, and `combat_win`/`combat_loss` Play Only on Screen Close
- **Proposed Severity:** `P1`
- **Player Impact:** Every live duel's big payoff moment is robbed of drama: on the exact frame the opponent hits 0 HP, an opaque `440 px` dark verdict card snaps instantly over the center of the Duel Scroll — **physically hiding** the `840 ms` `imp_ko_heaven_shatter` flipbook, camera focus zoom, lacquer shard burst, and `1080 ms` golden winner Dao-seal triumph flare underneath it. Worse, `combat_win.ogg` / `combat_loss.ogg` does **not** play when the verdict appears; it randomly blasts seconds later when the player clicks "Back to Map", colliding with `window_close.ogg`.
- **Exact Verified Evidence:**
  - `src/ui/fight/fight_screen.gd:2437-2446`: `_process()` clamps `_t` to `end_ms` (L2437), immediately calls `_render()` (L2441) — which invokes `_render_result_overlay()` (`fight_screen.gd:5878-5966`), setting `_result_overlay.visible = true` at `z_index = 9` (L698, L5965) with zero delay or fade — and **only afterward** calls `_trigger_live_ko_climax()` (L2446)!
  - `src/ui/fight/fight_vfx_layer.gd:2908-3005`: `play_ko_climax()` schedules `180 ms` hit-stop, `340 ms` shake, `840 ms` `VfxKoFinisherFlipbook`, `760 ms` lacquer shard burst, and `1080 ms` winner Dao-seal flare — all below `z_index = 9`.
  - `src/ui/greybox/map_screen.gd:1929-1940`: `combat_win` (L1937) and `combat_loss` (L1939) are wired exclusively to `_fight.closed`, with zero calls inside `fight_screen.gd`.
- **Concrete Fix Proposal:** Add a `~0.85 s` live-KO reveal timer (`_result_overlay_delay_sec`, bypassed immediately on Skip `S`, timeline scrub, `reduced_motion`, or headless) after `_trigger_live_ko_climax()` so the player witnesses the Heaven-Shatter KO and winner flare unobstructed before `_result_overlay` fades in (`0.16 s` `play_entrance_fade`). Emit a `fight_verdict_shown(winner: String)` signal from `FightScreen` when the banner appears to fire `combat_win`/`combat_loss` on the actual verdict beat (with the existing `_fight_result_sfx_played` guard preventing double-play on close).
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### SJ-04 — Combat Screen Shake Only Moves `_vfx_stage` (Leaving Portraits & Arena Still), and `FightScreen` Ignores Hit-Stop
- **Proposed Severity:** `P1`
- **Player Impact:** Heavy crits, Ward Shatters, Tier-3 Ultimates, and KO Finishers feel "pasted on top" instead of visceral: while `FightVfxLayer` triggers `2.2–6.8 px` camera shake and `90–180 ms` hit-stop, the arena backdrop, fighter portraits, and ward barriers **never move a pixel** during shake (only the floating particles jitter), and `FightScreen._t` keeps advancing right through hit-stop — firing subsequent attacks, draining HP bars, and spawning new floating numbers while the impacted strike is frozen.
- **Exact Verified Evidence:**
  - `src/ui/fight/fight_screen.gd:2767-2774`: Registers 5 camera targets (`_place_backdrop`, `_domain_layer`, `_duel_margins`, `_ward_barrier_layer`, `_vfx_stage`) via `_vfx_layer.set_camera_targets(...)`.
  - `src/ui/fight/fight_vfx_layer.gd:16152-16170`: `_apply_shake_sample()` and `_reset_shake()` ONLY mutate `_anchor_control("vfx_stage").position` — completely ignoring `_camera_targets` (unlike `_apply_camera_targets_scale()` right below at L16203-16216).
  - `src/ui/fight/fight_screen.gd:2434-2447`: `_process()` advances `_t = minf(float(_pb.end_ms), _t + delta * 1000.0 * _speed)` unconditionally without consulting `_vfx_layer.current_hit_stop_remaining()` (which is exposed at `fight_vfx_layer.gd:3316` specifically for inspection, yet has 0 callers in `fight_screen.gd`).
- **Concrete Fix Proposal:**
  1. In `_apply_shake_sample()` / `_reset_shake()`, apply `_shake_offset` across all valid `_camera_targets` using Godot 4.7's container-safe `Control.offset_transform_position` (`offset_transform_enabled = true`, restored to `Vector2.ZERO` / `false` on reset — same pattern as `WindowUiHelpers.play_entrance_fade`), so portraits, wards, backdrop, and VFX shake as one cohesive camera.
  2. In `FightScreen._process()`, scale `delta` by `0.08` (matching `fight_vfx_layer.gd:3148`) when `_vfx_layer.current_hit_stop_remaining() > 0.0` (skipped at `4×` / `reduced_motion` / scrub) so timeline events, HP drain, and floating numbers pause cleanly with the impact freeze.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### SJ-05 — `CombatSfxMixer` Shadows 40 Bespoke `ward_unique` Stems, Silently Discards 2,143 Authored `lowpass_hz` Filters, and Has 13 Broken Fallback Stem Paths
- **Proposed Severity:** `P1`
- **Player Impact:** Over a third of the game's hand-generated unique Ward audio library is dead code at runtime — iconic wards like *Golden Bell (Kim Chung Tráo)*, *Golden Light Shield*, *Body Vajra Shell*, *Ice Glacier Shell*, and *Blade Edge-Hiding Veil* all collapse into 7 generic `combat/cinema/ward_*` clips instead of playing their bespoke `combat/ward_unique/*` recordings. Meanwhile, 2,143 combat layers authored with low-pass warmth (`lowpass_hz`) play completely unfiltered (bright/harsh), and any fallback art/ward/tribulation recipe resolves to non-existent file paths (total silence).
- **Exact Verified Evidence:**
  - **Ward shadowing (`src/ui/audio/combat_sfx_mixer.gd:250-255`):** Calls `_resolve_material_ward_stem(clean_ward, ward_def, kind)` **before** reading `ward_def.get(stem_key)` from `sfx_recipes.json`. Static simulation across all 57 wards in `sfx_recipes.json` confirms **20/57 wards (`40/114` `combat/ward_unique/*` raise/shatter stems)** are intercepted and replaced by `combat/cinema/ward_raise_*` / `ward_shatter_*`. Additionally, 46 of 72 stems under `assets/audio/sfx/combat/ward/` are unreferenced in `sfx_recipes.json`.
  - **Ignored `lowpass_hz` (`combat_sfx_mixer.gd:974, 983, 1121`):** `sfx_recipes.json` authors `lowpass_hz > 0` on **2,143 layers**, and `CombatSfxMixer` copies the float into `v["lowpass_hz"]`, but never attaches or routes through an `AudioEffectLowPassFilter`.
  - **13/13 broken fallback paths (`combat_sfx_mixer.gd:255, 1561-1593, 1621-1649`):** Hardcoded fallbacks (`combat/cast_basic`, `combat/elem_%s`, `combat/impact_%s`, `combat/resonance_heavy`, `combat/ward_%s`, `combat/cast_lightning`, `combat/elem_lightning`, `combat/impact_lightning`, `combat/resonance_lightning`) omit subfolders and have **0/13 files on disk** (actual assets live under `combat/cast/`, `combat/elem/`, `combat/impact/`, `combat/resonance/`, `combat/ward/`).
- **Concrete Fix Proposal:**
  1. In `play_ward_event()`, check `ward_def.get(stem_key)` via `_stem_exists()` **first**, falling back to `_resolve_material_ward_stem()` only when no authored unique stem exists, then to real subfolder defaults (`combat/ward/raise_shell_phys`, etc.).
  2. Repoint all 13 fallback stem paths in `_build_fallback_art_recipe()` / `_build_fallback_tribulation_recipe()` to existing assets (`combat/cast/blade_draw`, `combat/elem/phys_crack` or `metal_shing`, `combat/impact/heavy_thud`, `combat/resonance/thunder_roll`, etc.).
  3. Add a dedicated `SFX_Warm` bus (sent to `SFX` with `AudioEffectLowPassFilter` at `2200 Hz`) in `default_bus_layout.tres` and route any voice with `lowpass_hz > 0.0` (e.g., `<= 3200 Hz`) to `&"SFX_Warm"`.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### SJ-06 — `tab_switch.ogg` Is 100% Unreachable, and Major Milestones & Daily Interactions Are Silent (Way Glimpse, Destiny Perk, Mercy, Spirit Fields, Formation Board, Unequip, Travel)
- **Proposed Severity:** `P1`
- **Player Impact:** Switching tabs across all 14 tabbed windows plays the generic button click instead of the shipped `tab_switch.ogg` parchment/wood sound. More glaringly, three of the game's biggest story/progression beats — **unlocking a Dao Way via Way Glimpse**, **committing a Destiny Perk**, and **deciding Execute vs Spare (Định Đoạt Sinh Tử)** — play **zero SFX** (the shipped `sfx_way_unlock_guqin.ogg` is completely skipped by Way Glimpse!). High-frequency daily actions (planting/harvesting Spirit Fields, unequipping gear, slotting arts on the Combat Formation Board, toggling Spirit Beasts/Insect Colonies, SpinBox arrows, and traveling/teleporting) also lack tactile confirmation audio.
- **Exact Verified Evidence:**
  - **Dead `tab_switch.ogg`:** `src/ui/audio/audio_cue_router.gd:1071-1078` only binds `tab_switch` to `TabContainer` and `TabBar`, and L1125 checks `&"ui_audio_cue"` meta. Static scan of all `src/ui/**/*.gd` confirms **`0` `TabContainer`/`TabBar` instances** (all 14 tabbed windows use `Button` tabs) and **`0` calls setting `ui_audio_cue` meta** anywhere in the codebase.
  - **Silent Z7 Milestones & Mercy (`src/ui/greybox/map_screen.gd`):**
    - `_on_way_pick_glimpse_done` (L7484-7500) fires visual `NonCombatVfxFx.play_way_unlock_burst(_centre, rm)` but calls `_finish_z7_blocker` (L7378-7396), which **never calls `_audio.play_sfx("sfx_way_unlock_guqin")`** or `on_action_result` (`way_pick_glimpse` is absent from `AudioCueRouter._OK_ACTION_CUES`).
    - `_on_commit_perk_done` (L7403-7410) fires visual `play_destiny_perk_burst` with **zero SFX**.
    - `_on_mercy_done` (L4783-4793) has **zero audio call** (`on_action_result` / `play_sfx` omitted).
  - **35 unmapped UI actions** (compared against `AudioCueRouter._OK_ACTION_CUES` at `audio_cue_router.gd:500-578`): notably `plant`, `harvest`, `abode_sleep` (`abode_screen.gd:1217, 1708, 1869`); `unequip` (`inventory_window.gd:1772`, asymmetric with `equip`); `place_diagram_art`, `place_diagram_preset_art`, `set_diagram`, `set_diagram_lay`, `set_diagram_preset`, `set_slot` (`character_window.gd`); `toggle_beast_active`, `set_colony_deploy`, `set_colony_mode` (`beasts_window.gd`); `travel_place`, `person_travel`, `search` (`sect_window.gd`, `character_window.gd`, `places_panel.gd`); plus `SpinBox` controls across 8 windows (arrows are not `BaseButton`s, so `bind_ui_tree` skips them).
- **Concrete Fix Proposal:**
  1. Set `btn.set_meta(AudioCueRouter.UI_AUDIO_CUE_META, "tab_switch")` inside `WindowUiHelpers.style_active_tab`, `style_tab_toggle`, `style_tab_active`, and custom window tab builders.
  2. Wire `_audio.play_sfx("sfx_way_unlock_guqin")` in `_on_way_pick_glimpse_done`, `_audio.play_sfx("sfx_daodo_keystone_awaken")` (or `achievement_unlock`) in `_on_commit_perk_done`, and contrasting Execute vs Spare cues in `_on_mercy_done`.
  3. Add `_OK_ACTION_CUES` entries (with tailored pitch/gain in `_ACTION_STYLE_OVERRIDES`) for `plant`/`harvest`, `unequip` (`craft_forge` at `0.86x`, `-4 dB`), Formation Board slot/preset actions (`sfx_talisman_brush_seal` at `1.12x`, `-4 dB`), `toggle_beast_active`/`set_colony_deploy` (`beast_tame` at `1.06x`, `-4 dB`), and `travel_place`/`teleport`/`blink`/`search`; bind `SpinBox.value_changed` (debounced like sliders) in `AudioCueRouter._attach_ui_node`.
- **Effort:** `M`
- **Cost:** `$0 in-repo` (optional `[API]` for bespoke Spirit Field / Mercy SFX — see SJ-13)

---

### SJ-07 — Music & Ambience State-Transition Mood Mismatches (Succession Plays Ascension Music, Tribulation Victory Keeps Storm Blasting, Title Screen Plays Outdoor Ambience)
- **Proposed Severity:** `P2`
- **Player Impact:** Four key state transitions break emotional immersion:
  1. **Death / Succession (`SuccessionScreen`):** A solemn epitaph memorial has a **67% chance** of playing triumphant breakthrough tracks (*Dawn of a New Realm* or *Ascension Beyond Mortal Dust*) because it shares the `event_special` pool.
  2. **Tribulation Victory (`TribulationScreen` survived result):** After surviving Heavenly Tribulation, intense battle music (`tribulation`) and loud storm ambience (`tribulation_storm` at `-25.8 dB`) keep blasting while the player reads their victory rewards — even though `event_special/after_the_tribulation_rain.ogg` was specifically authored for this moment (and `MusicDirector:325` actively cancels special stingers whenever `in_tribulation` is true!).
  3. **Title Screen & Pause Menu:** On the Title Screen (`session == null`), outdoor `map_default` ambience (rain/wind/chimes) plays over the Title Menu music; opening the Pause Menu (`_menu.visible`) never gently ducks music or ambience.
  4. **Workshops & Barter:** Full-screen `RefiningWindow` and `TalismanScreen` play outdoor `map_default` instead of indoor `abode_sanctum`, and `BarterWindow` misses `market_auction`.
- **Exact Verified Evidence:**
  - `src/ui/greybox/map_screen.gd:7153-7154`: `"special_event": _full != null and _full.visible and _succession_screen != null and _succession_screen.visible`.
  - `src/ui/greybox/map_screen.gd:7070-7073`: `in_trib` remains `true` whenever `_tribulation_screen.visible`, even when `_tribulation_screen.active_mode() == "result"` and `survived == true` and `_tribulation_screen.showing_final()`.
  - `src/ui/audio/music_director.gd:325-326`: `if bool(ctx.get("in_tribulation", false)): _clear_stinger_state()`.
  - `src/ui/greybox/map_screen.gd:557, 582, 1005, 7122-7149`: `amb_ctx` has no `in_menu` check (resolves to `"map_default"` on Title Screen), `in_abode` checks only `_abode_screen` (L7102-7107), and `in_market_auction` checks only `_auction_screen` and `_market_win` (L7108-7121).
- **Concrete Fix Proposal:**
  1. On `TribulationScreen` survived final result, clear `in_tribulation` for music/ambience and trigger `event_special` with preferred track `"after_the_tribulation_rain"` + calm `map_default` ambience.
  2. On `SuccessionScreen`, prefer `"after_the_tribulation_rain"` or `"map_peace_solo"` (`Dorian Lute Solitude`) instead of random `event_special` (until a dedicated elegy track is added).
  3. Fade out ambience (`set_ambience("")`) when `on_title_screen` is true; apply a gentle `-4.0 dB` music/ambience duck while the in-game Pause Menu is open.
  4. Route `_refining_screen` / `_talisman_screen` to `abode_sanctum` and `_barter_win` to `market_auction`.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### SJ-08 — 37/66 Music Tracks Shipped at 192 kHz (126.8 MB) & Unbounded Runtime Audio Stream Caches
- **Proposed Severity:** `P2`
- **Player Impact:** Over half the soundtrack is encoded at ultrasonic `192,000 Hz` (4.35× standard `44.1 kHz`), inflating build size, RAM footprint, and real-time resampling CPU with zero audible benefit. Compounded with zero eviction in `AudioCatalog._stream_cache` and `CombatSfxMixer._stream_cache`, multi-hour playthroughs accumulate hundreds of decoded/cached `AudioStreamOggVorbis` resources in memory indefinitely.
- **Exact Verified Evidence:**
  - Ogg Vorbis ID header inspection across all 66 music tracks: **37 tracks at `192,000 Hz`** (`126.79 MB`, avg `3.43 MB`/track) and **29 tracks at `44,100 Hz`** (`86.74 MB`). All 458 combat stems, 33 non-combat SFX, 9 ambience beds, and 9 UI cues are `44,100 Hz`.
  - `src/ui/audio/audio_catalog.gd:44, 158-174`: `_stream_cache` inserts every loaded music/ambience/SFX stream and is only cleared manually via `rescan_audio()`.
  - `src/ui/audio/combat_sfx_mixer.gd:58, 1241-1261`: `_stream_cache` retains every combat stem indefinitely across fights.
- **Concrete Fix Proposal:** Offline batch-resample the 37 `192 kHz` Ogg tracks to `44.1 kHz` stereo (`ffmpeg -ar 44100 -c:a libvorbis -q:a 6`) to save ~45–60 MB and cut decode overhead ~4×; add simple FIFO/LRU caps (`MAX_MUSIC_CACHE = 4` in `AudioCatalog`, `MAX_COMBAT_STREAM_CACHE = 64` in `CombatSfxMixer`).
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### SJ-09 — Same-Frame Audio Stacking Clashes (`on_action_result` + `toast_notify`, `button_click` + `window_open`), Plus Belt-Pill Bypassing `CombatSfxMixer`
- **Proposed Severity:** `P2`
- **Player Impact:** Clean gameplay SFX (forging, pill brewing, trading, Đạo Đồ allocation) are immediately stepped on at `0 ms` by a `640 ms` `toast_notify.ogg` chime whenever the action produces a stat/inventory delta toast. Similarly, clicking any button that opens/closes a panel stacks a `480 ms` `button_click.ogg` directly underneath `window_open.ogg` / `window_close.ogg`. In combat, Belt-Pill triggers bypass `CombatSfxMixer`'s mute, cooldown, and 6-voice cap by calling `AudioManager.play_sfx()` directly.
- **Exact Verified Evidence:**
  - `src/ui/greybox/map_screen.gd:5296` & `5359`: `_audio.on_action_result(done_action, result)` returns `played_action_cues`, yet line 5359 unconditionally calls `_audio.play_ui("toast_notify")` whenever `act_lines` is non-empty.
  - `src/ui/audio/audio_cue_router.gd:1115-1127` + `map_screen.gd:1909, 5590, 5608`: every sidebar/window-open button triggers `button_click` on press, immediately followed by `window_open`/`window_close` on the same frame.
  - `src/ui/fight/fight_screen.gd:4219-4225`: Belt-pill trigger calls `_audio_manager.play_sfx("craft_pill", 1.08, -2.5)` directly instead of routing through `_sfx_mixer`, bypassing `_sfx_mixer.is_muted()`, `MAX_VOICES`, and `4×` speed compression.
- **Concrete Fix Proposal:**
  1. Guard `map_screen.gd:5359` with `if played_action_cues.is_empty(): _audio.play_ui("toast_notify")` (so toasts only chime when no bespoke action SFX already confirmed the action).
  2. Mark top-level window-opener/closer chrome buttons with `ui_audio_silent = true` (letting `window_open` / `window_close` carry the sole crisp transient).
  3. Add a `"belt_pill"` case to `CombatSfxMixer.play_mechanic_cue()` (playing `craft_pill` or an elixir stem under the 6-voice cap, mute, and cooldown rules).
- **Effort:** `XS`
- **Cost:** `$0 in-repo`

---

### SJ-10 — Abrupt Screen Transitions (Instant Close Pop-Off, `FullScreenBackdrop` Black-Flash Before Fade) & Stale Track Title in `MusicPlayerWidget` During Silence Gaps
- **Proposed Severity:** `P2`
- **Player Impact:** While opening panels feels smooth (`0.14 s` cubic fade + slide), closing any side panel or full screen snaps off in a single frame. Worse, opening any full screen (`Abode`, `Đạo Đồ`, `Refining`, `Auction`, `Tribulation`, `Succession`) first slaps an opaque `#1A0F0A` backdrop at 100% alpha over the map before `FullScreenHost` fades in from `0 -> 1`, producing a harsh dark-flash blink. Finally, during the `4–12 s` intentional Paradox-style silence gap between music tracks, `MusicPlayerWidget` falsely displays the finished track as still `"Playing"`.
- **Exact Verified Evidence:**
  - `src/ui/windows/full_screen_host.gd:526-529`: `_sync_backdrop()` (L527) makes opaque `_backdrop` immediately visible at full alpha before `_UI.play_entrance_fade(self, ...)` (L529) sets `self.modulate.a = 0.0`.
  - `src/ui/windows/window_host.gd:369-377` & `src/ui/windows/full_screen_host.gd:596-604`: `close_panel()` and `close_screen()` immediately set `visible = false` with no exit fade.
  - `src/ui/audio/music_director.gd:584-598`: `_on_track_finished()` schedules `_gap_timer` (`4–12 s`) without clearing `_current_track` or emitting a signal; `src/ui/audio/music_player_widget.gd:524-538` therefore keeps rendering the finished track's title and `"Playing"` tooltip throughout the silent gap.
- **Concrete Fix Proposal:**
  1. Sync `_backdrop.modulate.a` with `FullScreenHost`'s `play_entrance_fade` so the rosewood backdrop and screen content fade in smoothly together (instant under `reduced_motion`/headless).
  2. Add a lightweight `0.10 s` exit fade helper (`play_exit_fade`, non-blocking `mouse_filter = IGNORE` during fade, immediately cancelled if re-opened, `0 ms` under `reduced_motion`/headless) for `WindowHost` and `FullScreenHost`.
  3. Emit `track_ended` (or clear `_current_track` and emit `track_started({})`) in `MusicDirector._on_track_finished()` so `MusicPlayerWidget` displays `"Quiet interval…"` / idle during gaps.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### SJ-11 — Non-Combat Milestone VFX Gaps (Đạo Đồ Node Allocation, Spirit Field Harvest, Beast Hatch/Evolution) & Unconfigured `CombatSfxMixer` on Pre-Fight Tribulation
- **Proposed Severity:** `P2`
- **Player Impact:** Committing a hard-earned Đạo Đồ Keystone or Notable plays audio, but the star-chart canvas itself shows zero ink-ring/spark celebration burst. Harvesting Spirit Fields (`AbodeScreen`) and hatching/advancing a Spirit Beast or Insect Swarm (`BeastsWindow`) likewise lack any visual celebration burst. Additionally, if a player enters `TribulationScreen` before ever opening `FightScreen` in a session, `AudioManager.get_combat_sfx()` creates an **unconfigured** `CombatSfxMixer` (`_recipes = {}`), silently dropping any authored `sfx_recipes.json["special"]` gain/ducking parameters for `trib_wave_reveal` / `trib_survived_ascend` / `trib_death_fall`.
- **Exact Verified Evidence:**
  - `src/ui/dao_do/dao_do_screen.gd`: `0` `NonCombatVfxFx` calls across the entire file (`way_glimpse_modal.gd` has a burst, but the Đạo Đồ canvas itself has none on allocation/respec).
  - `src/ui/windows/abode_screen.gd:131-154, 886-892`: celebrates `play_formation_upgrade_vfx()` and `play_alchemy_brew_vfx()`, but has **no burst on Spirit Field `harvest`**.
  - `src/ui/windows/beasts_window.gd`: `0` `NonCombatVfxFx` calls on `hatch_beast`, `hatch_insect`, `advance_beast`, or `evolve_swarm`.
  - `src/ui/windows/refining_window.gd:799-807`: Refining failure hardcodes `reduced_motion = true` (L805) even in normal mode, collapsing a cracked-billet moment into a barely visible `0.35 s` muted wash.
  - `src/ui/windows/tribulation_screen.gd:266-269` + `src/ui/audio/audio_manager.gd:174-196`: `TribulationScreen` calls `am.get_combat_sfx()`, which spawns an unconfigured mixer unless `FightScreen` has already called `configure_combat_sfx()`.
- **Concrete Fix Proposal:**
  1. Call `_audio.configure_combat_sfx(gd.file("sfx_recipes"))` once during `MapScreen` startup (right alongside `_audio.configure(gd.file("audio_config"), _settings)`).
  2. Trigger a localized `NonCombatVfxFx.play_radial_celebration` at committed Notable/Keystone nodes on `DaoDoScreen`, a jade harvest burst on `AbodeScreen`, and a beast/insect hatch-evolution burst on `BeastsWindow`; give refining failure an animated ember-dissipate cue when `not is_reduced_motion()`.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### SJ-12 — Combat VFX Polish: Stacked-Ward Additive Over-Saturation, `VfxClashFlipbook` Animating Under `reduced_motion`, and Identical Basic-Attack Audio Across Weapon Classes
- **Proposed Severity:** `P3`
- **Player Impact:** When 3–4 concentric wards stack on a fighter, additive inner layers stay too bright (`0.74–0.86` each under a `0.92` outer layer), creating visual washout around the portrait edge instead of a clear outer-absorbs-first hierarchy. Under `reduced_motion`, mid-stage clashes still play an animated `4×4` additive flipbook (`imp_clash_shockwave.webp`), inconsistent with KO climax and non-combat celebrations that suppress 4×4 flipbooks to avoid frame-strobe. Finally, basic attacks visually vary by `weapon_class`, yet `CombatSfxMixer` plays the same audio whether a cultivator swings a Sword, Spear, Heavy Blade, Palm, or Guqin.
- **Exact Verified Evidence:**
  - `src/ui/fight/fight_vfx_layer.gd:14442-14448`: stacked ward layer opacities are `0.92` (outer) + `0.86` + `0.81` + `0.76` (inner), summing >3.3 additive weight.
  - `src/ui/fight/fight_vfx_layer.gd:11970-11985`: `mid_stage_clash` unconditionally calls `_spawn_flipbook_beat(...)` even when `reduced == true` (only lowering opacity to `0.64`), unlike `play_ko_climax` (`fight_vfx_layer.gd:2936`) and `NonCombatVfxFx` (`non_combat_vfx_fx.gd:420`).
  - `src/ui/fight/fight_screen.gd:4112-4116` + `src/ui/audio/combat_sfx_mixer.gd:211-222`: `basic_meta["weapon_class"]` is passed to `_sfx_mixer.play_art("basic_attack", basic_meta)`, but `CombatSfxMixer` never inspects `meta.weapon_class`.
- **Concrete Fix Proposal:** Taper inner stacked-ward opacities (`0.90` outer -> `0.50` -> `0.32` -> `0.20`); skip `VfxClashFlipbook` when `reduced == true` (relying on the calm static ink-ring + bloom); branch `basic_attack` cast stem in `CombatSfxMixer` by `meta.weapon_class` using already-shipped stems (`sword_whip`, `blade_draw`, `spear_thrust`, `heavy_swing`, `palm_gather`, `guqin_pluck`, `chain_rattle`, `talisman_snap`).
- **Effort:** `XS`
- **Cost:** `$0 in-repo`

---

### SJ-13 — High-ROI `[API]` Audio Additions Where No In-Repo Asset Exists (Solemn Succession Elegy, Contextual Ambience Variety, Mercy/Harvest Stings)
- **Proposed Severity:** `P3`
- **Player Impact:** Even after fixing all `$0` routing and mix bugs, three sensory blind spots stem from thin asset variety rather than code: (1) `SuccessionScreen` has no true death-elegy music; (2) four contextual ambience pools (`abode_sanctum`, `market_auction`, `winter_peaks`, `tribulation_storm`) each contain only **1 single 22-second loop**, disabling `rotate_sec = 120.0` rotation and making long Abode/Auction/Winter stretches loop audibly every 22 s; and (3) Execute/Spare Mercy verdicts and Spirit Field harvests have no dedicated timbre.
- **Exact Verified Evidence:**
  - `assets/audio/ambience/`: `map_default` has 5 × 22 s beds (enabling rotation), whereas `abode_sanctum` (1), `market_auction` (1), `winter_peaks` (1), and `tribulation_storm` (1) all have `file_count == 1`, hitting `audio_cue_router.gd:946` (`if file_count < 2: return`, rotation disabled).
  - `assets/audio/music/event_special/`: 3 uplifting/triumphant tracks only; `0` solemn elegy tracks for `SuccessionScreen`.
  - `assets/audio/sfx/`: `0` clips for Mercy verdict (`execute` / `spare`) or Spirit Field `plant` / `harvest`.
- **Concrete Fix Proposal:** Generate a compact, high-ROI pack:
  1. **1–2 solemn guqin/xiao elegy tracks** (`assets/audio/music/succession/` or dedicated `event_special` IDs) for `SuccessionScreen` (`[API: ElevenLabs Music / Flow]`).
  2. **1–2 extra 22–30 s beds each** for `abode_sanctum`, `market_auction`, and `winter_peaks` (3–6 clips total, unlocking smooth 120 s rotation) (`[API: ElevenLabs SFX]`).
  3. **3–4 signature foley stings:** Mercy Execute (solemn blade/seal), Mercy Spare (warm jade bell), Spirit Field Plant/Harvest (herb rustle + spirit dew) (`[API: ElevenLabs SFX]`).
- **Effort:** `S`
- **Cost:** `[API: ElevenLabs Music + ElevenLabs SFX, ~$3–8 total]`

---

## Verified Strong Areas (Do Not Regress)

1. **Zero Broken Asset Wiring Across Huge Catalogs:** All 66 music tracks, 9 ambience beds, 9 UI cues, 33 non-combat SFX cues, 397 `sfx_recipes.json` stem references, and 885 `vfx_recipes.json` asset paths resolve cleanly to existing files on disk (`0` missing assets, `0` peak-clipping files `>= -0.1 dB`).
2. **Pure-Presentation, Zero-Simulation-Coupling Architecture:** `AudioManager`, `MusicDirector`, `AudioCueRouter`, `CombatSfxMixer`, `FightVfxLayer`, and `NonCombatVfxFx` strictly keep private presentation RNGs, pre-allocated `AudioStreamPlayer` pools (zero runtime node spawning), deterministic cleanup (`cleanup_vfx_in` / `_exit_tree`), and headless/scrub-safe guards.
3. **Rich Combat Choreography & Telegraph Vocabulary:** `FightVfxLayer` (28 motion archetypes, Song-Ming mineral-pigment + Okabe-Ito colourblind palettes, 120 ms minimum beat floor, `<= 3 flashes/s` photosensitivity budget, charge anticipation, companion phantom strikes, 15 portrait-synced Act XI Tribulation boss palettes) and `FightHudTelegraphs` (E12–E16 threshold notches, 1-HP Death-Refusal pips, 7-Star Dipper constellation, Empower reticles, Dual Soul track, Ward-Intent badges) are remarkably cohesive.
4. **Thoughtful `MusicPlayerWidget` & Ambience Resolver Design:** `MusicPlayerWidget` handles desktop docked / compact 720p / collapsed pill states cleanly with custom-drawn anti-tofu glyphs and bidirectional `PlayerSettings` sync; `AudioCueRouter.resolve_ambience_pool()` uses exact word/token boundaries to prevent false Vietnamese/English substring triggers (e.g., `"hàn"` inside `"Thành"`).
5. **Broad Non-Combat Celebration Coverage Already Built:** `NonCombatVfxFx` is already cleanly integrated into `CharacterWindow` (minor/major breakthroughs), `TribulationScreen` (storm sky + wave lightning + survival/failure bursts), `AbodeScreen` (persistent spirit-array + formation upgrade + alchemy brew), `RefiningWindow` (normal/crit forge), `TalismanScreen`, `AuctionHouse` (lot win), `SectWindow` (rank-up), `RelationshipsWindow` (Dao Companion bond), `SuccessionScreen` (Samsara backdrop), `WayGlimpseModal`, and `PerkPickerOverlay`.
