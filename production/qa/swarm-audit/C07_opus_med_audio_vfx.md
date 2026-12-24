# C07 — Audio, Fight VFX, Dao Do Renderer, Non-Combat FX

- **Reviewer:** Independent Adversarial Hunter C07 (Claude Opus 5.6)
- **Date:** 2026-12-24, on commit `57d19570b`
- **Mode:** read-only on the codebase and the v1 oracle; no commits. Test harnesses lived in a temp folder outside the repo.
- **Paths:** relative to `v2/apps/web/src/` unless they start with `v2/`, `crates/` (= `v2/crates/`) or `v1:` (= `my-game-oracle/src/`).

**Evidence tags**

- **EXECUTED**: I ran the shipped module (bundled unchanged) or the same call sequence in headless Chromium and measured the result.
- **STATIC**: read from source, with both ends of the path cited.

I did not run the full app or a live fight for this report. "Silent" and "invisible" claims rest on the sim's emitters and the client's handlers.

## Summary

| ID | Sev | Finding | Evidence |
|---|---|---|---|
| P0-1 | P0 | Every UI and game sound plays once, then is locked out | EXECUTED |
| P1-1 | P1 | Non-combat FX freeze at 0.18 s and stay on screen | EXECUTED |
| P1-2 | P1 | Fight textures draw upside down; flipbooks read rows bottom to top | EXECUTED |
| P1-3 | P1 | Music and ambience crossfades drop about 80% at once | EXECUTED |
| P1-4 | P1 | Fight sound dispatcher ignores six row kinds the sim emits | STATIC |
| P1-5 | P1 | Crits never detected, in sound or visuals | STATIC |
| P1-6 | P1 | Companion strikes have no companion sound or sprite | STATIC |
| P1-7 | P1 | Ward absorb and shatter never fire; ward mandala shows with no ward | STATIC |
| P1-8 | P1 | A refused death plays the KO gong and marks the fighter dead | STATIC |
| P1-9 | P1 | Damage numbers and HP bars use pre-mitigation damage | STATIC |
| P1-10 | P1 | Status auras appear on the attacker, not the target | STATIC |
| P1-11 | P1 | 15 cues have no caller; Dao Do allocation is silent | STATIC |
| P1-12 | P1 | Breakthrough stinger, war music and calamity music unreachable | STATIC |
| P1-13 | P1 | Ambience never rotates | STATIC |
| P1-14 | P1 | Dao Do halo cache stops at 8 and never evicts | STATIC |
| P1-15 | P1 | Tests feed rows the sim cannot emit, so the suite stays green | STATIC |

**Overlap with H08.** `H08_fight_daodo_vfx_audio.md` was already in this folder. I found P0-1, P1-1 and P1-13 before opening it. P1-2 was H08's lead, which I then tested. I had read the code behind P1-14 before opening H08, but only wrote it up afterwards. H08 rates P1-1 and P1-2 as P0; I rate them P1 because nothing is blocked or lost.

---

## P0

### P0-1 — Every UI and game sound plays once, then is locked out

- **Proof:** `audio/cue_router.ts:54` starts `clockSec` at 0, and only `step()` (`:103-115`) advances it. Nothing calls the router's `step()`; `ui/windows/fight/FightScreen.tsx:358` steps the combat mixer, a different object. `:147` then compares `0 < 0.05` forever.
- **EXECUTED:** four `playUi("button_click")` calls 300 ms apart returned `ok, cooldown, cooldown, cooldown`.
- **Reach:** all 9 UI and 37 game cues, including `button_click`, `tab_switch`, `refusal`, `turn_settle`, `combat_hit`, `combat_win`. The lock clears only through the router's `stopAll()`, called at `audio/audio_runtime.ts:274` (reconfigure) and `:418`.
- **Also:** voice slots never expire, so the pools fill and every new cue steals a slot.
- **Fix:** give the router a real clock.
  1. Add `now?: () => number` to its options, defaulting to `() => performance.now() / 1000`.
  2. At the top of `play()`, compute the time since the last call and pass it to `step()`.
  3. Keep `step()` for tests that inject a clock.
- **Test:** through `AudioRuntime`, play one cue twice more than 50 ms apart and expect both to play. `v2/apps/web/tests/wave7_audio.test.ts:521` plays each cue once, so it cannot catch this.

---

## P1

### P1-1 — Non-combat FX freeze at 0.18 s and stay on screen

- **Proof:** `render/fx/non_combat_fx.ts:309` `advance()` is the only thing that moves or removes an effect. The module has no timer and no CSS animation. Routes call it once per trigger: `ui/windows/abode/route.tsx:106`, `auction/route.tsx:102`, `refining/route.tsx:96`, `succession/route.tsx:116`, `talismans/route.tsx:87`, `tribulation/route.tsx:75, 92, 111`.
- **EXECUTED:** a 1.1 s `harvest` effect was still mounted 3 s later, at `elapsedSec` 0.18 with unchanged DOM.
- **Impact:** all 7 flipbooks stop on an early frame, and repeated actions stack more frozen effects until the window closes.
- **Fix:** add a `requestAnimationFrame` loop to the controller. Start it in `trigger()`, call `advance(dt)`, stop when `active` is empty, cancel in `dispose()`. Then delete the `advance(0.18)` and `advance(0.14)` calls.

### P1-2 — Fight textures draw upside down; flipbooks read rows bottom to top

- **Proof:** `render/fight/fight_scene_layers.ts:42-48` uploads textures so `v = 0` is the image bottom. `render/fight/shaders/common.ts:22` flips `vUv.y` so 0 is the quad top. Only the backdrop corrects for this (`shaders/backdrop_and_ui.ts:84`).
- **EXECUTED:** with the shipped upload function and shaders:
  - `vfx_projectile_sprite`: an image with a white top half drew white at the bottom.
  - `vfx_flipbook`: at progress 0.1 it showed the sheet's bottom row instead of its top row.
- **Not executed, same sampling pattern:** `vfx_flipbook_add` (`shaders/fields.ts:319`), `vfx_prop_burn` (`shaders/strokes_and_proj.ts:406-410`), domain wash (`backdrop_and_ui.ts:227`), ward shell (`:365`), textured particles (`common.ts:59`).
- **Fix:** sample with `vec2(uv.x, 1.0 - uv.y)` at each of those `texture2D` calls, after any `frameUv` maths. Do not change the upload: the sprite meshes using `MeshBasicMaterial` depend on it, and so does the backdrop's own correction.
- **Test:** render a sheet with four coloured rows and check the frame order.

### P1-3 — Music and ambience crossfades drop about 80% at once

- **Proof:** `audio/stream_deck.ts:193-203` calls `cancelAndHoldAtTime(now)` and then `linearRampToValueAtTime`. When the previous ramp has already finished, no event is held at `now`, so the new ramp runs from the old event's time. `audio/audio_engine.ts:98-119` has the same pattern.
- **EXECUTED:** the same call sequence in Chromium 161 (fade in 0–2 s, fade out starting at 10 s):

| Time (s) | Shipped gain | With an anchor |
|---|---|---|
| 9.90 | 1.000 | 1.000 |
| 10.01 | 0.199 | 0.996 |
| 11.00 | 0.100 | 0.501 |

- **Reach:** the outgoing deck in `audio/music_director.ts:450` and `audio/ambience_director.ts:172-173, 262`, and linear volume changes at `audio/audio_engine.ts:550`. The longer a track has played, the harder the cut. Incoming decks are safe because `setGain(0, 0)` anchors them. Browsers without `cancelAndHoldAtTime` are also safe.
- **Fix:** in both functions, read `const v = param.value` first, then after the cancel call `setValueAtTime(v, now)` before the ramp.

### P1-4 — Fight sound dispatcher ignores six row kinds the sim emits

- **Proof:** the sim's kinds are listed at `crates/sim-session/src/views/fight.rs:386-417`. `dispatchCombatRowAudio` (`audio/combat_cues.ts:353-451`) has no branch for these:

| Row kind | Sim emitter (`crates/sim-combat/src/`) | v1 sound (`v1:ui/fight/fight_screen.gd`) |
|---|---|---|
| `step` | `engine/act_pay.rs:65` | `combo_step` (`:5656`) |
| `empower` | `engine/act_pay.rs:105` | `empower` (`:5735`) |
| `escape` | `engine/defeat.rs:52` | `reflect` or `escape` (`:5661, 5670`) |
| `effect` named `ward_raise:*` | `engine/pulse.rs:221` | ward raise (`:5768`) |
| `return` | `effects/actions_advanced.rs:495` | `reflect` (`:5743`) |
| `pulse` | `engine/pulse.rs:242` | `heal` when the heal is at least 6% of max HP (`:5628`) |

- **Dead branches:** `combo`, `heal`, `pill`, `death_refusal`, `trib_phase2`, `trib_wave`, `tribulation`, `talisman`, `item`, `buff`, `dash` and `ward` are not kinds the sim can produce.
- **Wrong sound:** `status` rows fall through to `empower` (`:436-442`); v1 plays nothing for them.
- **Fix:** add the six branches using v1's mapping, make plain `status` silent, and delete the dead branches. Type the switch on a shared union of kinds so a missing case fails the build.

### P1-5 — Crits never detected, in sound or visuals

- **Proof:** `audio/combat_cues.ts:407` and `render/fight/vfx_timeline.ts:329-334` test `hit_kind === "crit"`. The sim's `hit_kind` for hits is only `art`, `basic`, `companion`, `trigger` or `phu_bao` (`crates/sim-combat/src/engine/hit.rs:13-21`). The crit flag is `values[6]` (`hit_dot_soul.rs:~206`), which v1 reads (`v1:ui/fight/fight_screen.gd:5527`).
- **Impact:** `combat_crit.ogg`, the "crit" number style and its larger scale never appear.
- **Fix:** add `isCritRow(row) = row.kind === "hit" && (row.values[6] ?? 0) >= 0.5` and use it in both files.

### P1-6 — Companion strikes have no companion sound or sprite

- **Proof:** the sim logs them as `hit` rows with `hit_kind "companion"`. The only `art` emitter is `act_fire.rs:177`, the art-cast path. The client looks for companions only on `art` rows (`audio/combat_cues.ts:385`) or `art`/`status` rows (`render/fight/vfx_timeline.ts:157-161`). v1 keys on the hit kind (`v1:ui/fight/fight_screen.gd:5529-5539`).
- **Impact:** strikes get the generic hit sound only. `playCompanionStrike`, the companion mesh (`render/fight/fight_mesh_bank.ts:256`) and its 8 textures are effectively dead with live data.
- **Fix:** in both files, treat `kind === "hit" && hit_kind === "companion"` as a companion row, before the generic hit branch. Give `phu_bao` hits their art sound, as v1 does at `:5550`.

### P1-7 — Ward absorb and shatter never fire; ward mandala shows with no ward

- **Proof, sound:** absorb needs `hit_kind` `block`, `blocked` or `ward` (`audio/combat_cues.ts:402`), and shatter needs it to contain `shatter` or `break` (`:417`). The sim emits neither, and `tal_ward` rows have an empty `hit_kind` (`act_fire.rs:143-148`). v1 works soak out from the hit values and plays shatter when the ward goes down (`v1:ui/fight/fight_screen.gd:5876-5900`).
- **Proof, visuals:** `render/fight/vfx_timeline.ts:530, 536` set `active: wardActive || hp > 0.25`, so both fighters show a ward for most of every fight.
- **Fix:**
  1. Track ward state per side from `effect` rows named `ward_raise:*` (`values[0]` left, `values[3]` cap) and from hit rows (`values[7]` ward soak, `values[9]` ward drain).
  2. Play absorb when `values[7] > 0`, and shatter when the remaining ward reaches 0.
  3. Drop the `hp > 0.25` condition.

### P1-8 — A refused death plays the KO gong and marks the fighter dead

- **Proof:** the sim logs `down` rows named `refused` (`defeat.rs:162`) and `window` (`:204`) when a fighter survives; a real KO is named `down` (`:232, 252`). `audio/combat_cues.ts:448` plays `ko_finisher` for all of them. `render/fight/vfx_timeline.ts:292-295` sets a permanent KO state and `:329` prints "KO!".
- **v1:** plays `death_refusal_trigger` (`v1:ui/fight/fight_screen.gd:5681, 5690`).
- **Fix:** in both files treat `down` as a KO only when `row.name === "down"`. Otherwise play `death_refusal_trigger` and show a "Refused" callout.

### P1-9 — Damage numbers and HP bars use pre-mitigation damage

- **Proof:** `render/fight/vfx_timeline.ts:138-141` and `audio/combat_cues.ts:365` read `values[0]`. For `hit` rows that is `d_in`; damage dealt is `values[1]` (`hit_dot_soul.rs:~200`). `tick` rows have the same order (`hit_dot_soul.rs:408`). HP is then `1 - total / max` (`vfx_timeline.ts:356-357`), so heals are ignored too.
- **Impact:** numbers are too high whenever anything mitigates. Bars can reach empty while the fighter is winning, and the "heavy hit" test fires too often.
- **Fix:** use `values[1]` for `hit` and `tick`, and keep `values[0]` for `soul` (`[lh, lq, dhp, dqi]`). For the bars, use the latest logged HP at or before the current time instead of summing damage:

| Row | HP value | Whose HP |
|---|---|---|
| `hit`, `soul`, `tick` | `values[2]` | defender |
| `hit` | `values[4]` | attacker |
| `pulse` | `values[0]` | `row.side` |

### P1-10 — Status auras appear on the attacker, not the target

- **Proof:** `crates/sim-combat/src/engine/statuses.rs:669-675` logs status rows with `side` = source and `other` = target. `render/fight/vfx_timeline.ts:277-291` uses `row.side`.
- **Fix:** `const side = row.other ?? row.side`, for the aura and for the ward-key assignment at `:279-280`.

### P1-11 — 15 cues have no caller; Dao Do allocation is silent

- **Proof:** I searched all literal call sites, the 20 call sites with computed arguments, and the Rust crates. I found no caller for these:
  - UI: `alert_warn`.
  - Game: `achievement_unlock`, `beast_tame`, `breakthrough_fail`, `sfx_dao_companion_guzheng`, `sfx_daodo_keystone_awaken`, `sfx_daodo_mark_allocate`, `sfx_daodo_notable_unlock`, `sfx_gp_pledge`, `sfx_gp_setback`, `sfx_gp_stage_complete`, `sfx_respec_meridian_clear`, `sfx_sect_rank_bell`, `sfx_trade_spirit_stones`, `sfx_way_unlock_guqin`.
- **v1 examples:** `map_screen.gd:12469` (achievement), `:12502` (alert), `:13257` (keystone), `:13359` (Way unlock).
- **Fix:** call `playGameSfx` on command success. For Dao Do, use `ui/windows/dao_do/DaoDoScreen.tsx:427-435` (allocate, choosing keystone, notable or mark by node kind) and the respec handler just below it. Wire the others in the sect, market, beasts, relationships and provinces routes, and `alert_warn` where alerts are raised.

### P1-12 — Breakthrough stinger, war music and calamity music unreachable

- **Proof:** `audio/music_director.ts:289` `triggerSpecialStinger` has no caller; v1 calls its equivalent in six places (for example `map_screen.gd:7670, 8760`). `ui/hud/TopHudBar.tsx:139-144` is the only world-context push, and it never sends `atWar` or `inCalamity`. The war pool therefore plays only inside a fight, and the calamity pool never plays.
- **Also missing:** biome, climate band, temperature and region name, which the ambience and music choices accept.
- **Fix:** expose the stinger on `AudioRuntime` and call it on breakthrough success. Add the missing fields to the HUD summary and pass them at `:139`.

### P1-13 — Ambience never rotates

- **Proof:** `audio/ambience_director.ts:199, 213` (`stepRotation`, `rotateNow`) have no outside callers. v1 arms a 120 s timer (`audio_cue_router.gd:241, 400`).
- **Impact:** one loop repeats for as long as the player stays in a context.
- **Fix:** start a 120 s interval calling `rotateNow()` when `useTimers` is on, and clear it in `dispose()`.

### P1-14 — Dao Do halo cache stops at 8 and never evicts

- **Proof:** `render/dao_do/medallion_atlas.ts:468` returns silently once 8 textures are loaded or loading (`medallion_tables.ts:12`). Nothing removes an entry. `render/dao_do/halo_mesh.ts:32` draws up to 24 halos, and `dao_do_halos.json` maps to 59 distinct images.
- **Impact:** after 8 images, new areas of the tree show no new halo images until the window reopens. The awakening pulse uses the same cache, so it can fail too.
- **Fix:** evict the least recently used texture not in the current visible set, dispose it, and raise the cap to at least 24. Load the awakening pulse outside the cap.

### P1-15 — Tests feed rows the sim cannot emit, so the suite stays green

- **Proof:** `v2/apps/web/tests/wave7_audio.test.ts:428-433` uses `hit_kind: "crit"`, `tal_ward` with `"shatter"`, art named `beast:frost_wolf` and kind `tribulation`. `wave7_fight_vfx.test.ts:217, 278` do the same for companions.
- **Impact:** none of these rows can expose P1-4 to P1-8.
- **Fix:** record a few real `run_practice_fight` outputs as fixtures, covering a crit, companion, ward break and death refusal. Test against those, and assert that every `LogKind` is handled or on an explicit ignore list.

---

## P2

| # | Finding | Where | Fix |
|---|---|---|---|
| 1 | Mute covers only the combat mixer; hit, start, win and loss sounds still play | `FightScreen.tsx:349`, bypassed at `:230, 340, 366, 376` | Gate those calls on `muted` |
| 2 | Mute and speed set while loading are lost | `FightScreen.tsx:214` | Apply both when the mixer is created |
| 3 | First duel starts at 550 ms, and rows at t=0 never sound | `FightScreen.tsx:227, 364` | Start at 0 and include rows at the start time |
| 4 | Preload uses `combat_hit`, lookup uses `sfx/combat_hit`: double load, late first hit | `combat_cues.ts:321`, `cue_router.ts:165` | Preload the `sfx/` key |
| 5 | Stopping combat audio stops every UI and game voice | `audio_runtime.ts:386` | Separate tracker for the mixer |
| 6 | Each duel load adds 3 geometries, 3 materials and up to 3 textures per fighter, freed only on unmount; mounting also loads once with no fight | `fight_scene.ts:122, 129, 234`, `fighter_visual.ts:249-344` | Child `ResourceScope` per load; skip when there is no playback |
| 7 | Image pixels are dropped after upload, so textures cannot return after a lost WebGL context | `fight_scene_layers.ts:52-54`, `medallion_atlas.ts:356-360` | Remount the scene on `webglcontextrestored` |
| 8 | A failed image load is cached as a permanent failure | `vfx_recipes_loader.ts:285-299`, `fight_scene.ts` `ensureTexture` | Remove the entry on failure |
| 9 | FX sparks bunch at the centre: `translate(%)` is relative to the 5–10 px dot | `non_combat_fx.ts:481` | Use pixels from `sizePx` |
| 10 | Reduced motion ignored in all six FX windows (`new NonCombatFxController(false)`) | `abode:74`, `auction:68`, `refining:67`, `succession:75`, `talismans:58`, `tribulation:69` | Pass the user setting |
| 11 | Eleven FX cues are never triggered: `heart_demon_clear`, `cultivation_surge`, `sect_rank_up`, `dao_companion_bond`, `destiny_perk`, `dao_do_allocate`, `beast_hatch`, `minor_stage_up`, `sect_head_accession`, `formal_adoption`, `subtree_respec` | `non_combat_catalog.ts` | Wire with P1-11 |
| 12 | `climax_pulse` never plays; v1 does at `fight_screen.gd:4379` | `combat_cues.ts:116` | Port the trigger |
| 13 | Ward hit ripple uniforms never change from their defaults | `fight_mesh_bank.ts:208-209` | Drive them from ward absorb events |
| 14 | Old ambience deck keeps decoding, inaudible, after a crossfade | `ambience_director.ts:168-174, 250-263` | Pause it after the fade |
| 15 | Resuming music after a context change while paused replays the old pool's track; a gap ending while paused can leave the director stuck in silence | `music_director.ts:~306-320, ~505-508` | Re-evaluate the context on resume |
| 16 | If `audio_config.json` fails to load, the game is silent with no retry or log | `use_shell_media.ts:110-115` | Log and retry |
| 17 | `needsUpdate = true` every frame on up to about 10 materials | `fight_scene_layers.ts:234, 248, 268, 281, 293, 304` | Set only when a map changes between null and non-null |
| 18 | Unrecognised statuses, including debuffs, show the "empowered" aura | `persistent_layer.ts:86` | Return none, or map by status type |

---

## Checked and clean

- **Audio files:** 583 `.ogg` files; the brief's 596 also counts 12 `.gitkeep` files and one `.md`.
- **Audio URLs:** no broken links. All 58 UI, game and ambience paths, 67 music tracks, 402 recipe stems and 25 literal combat stems exist. All 46 cue ids in `audio_config.json` map to a file.
- **VFX URLs:** no broken links among 69 literal paths, the 15 tribulation flipbooks and all recipe prop ids.
- **Shaders:** none dead. 16 of 17 are in the mesh bank and driven by the scene; `vfx_portrait_juice` is used by the portrait cards.
- **Autoplay lock:** gesture listeners stay until the audio context runs, and blocked decks restart (read, not executed).
- **Desktop packaging:** `assets/` ships as a resource and is served with Range support (read, not executed).
- **Cull rows:** the row's side is the victim, so the client marks the right fighter.
- **Unused by recipes:** 46 ward files, `combat/ward/{raise,shatter}_{bell,shell,veil}_*`. No code builds those names. This is a data choice, not a defect.

## Corrections after a second check

- **P1-3:** the 80% drop is for 8 s of play. A track that has run for minutes gets close to a full cut.
- **P1-5:** v1 has no `combat_hit` or `combat_crit` call in `fight_screen.gd`. It passes `is_crit` to `play_art` and plays `basic_attack` for hits with no art (`:5560-5587`).
- **P1-6:** the companion sprite is not fully dead. Its keyword match misfires on 5 of 668 art ids (`crane-descends`, `crane-edge-draw`, `phoenix-sings-high-ridge`, `the-white-wolf-falls`, `wolf-ring`), so drop that match as part of the fix. No art id triggers the companion sound.
- **P1-9:** exact lines are `hit_dot_soul.rs:200` (`d_in`), `:201` (dealt) and `:206` (crit).
- **Shaders:** "none dead" covers the fight shaders only.
- **URLs:** I also checked the fallback element, impact and resonance sound tables, and every texture, mask, icon and flipbook field in `vfx_recipes.json`. None are broken.

## Not reviewed

These files were in scope but I did not read them, so treat them as unknown, not clean:

- **Fight:** `rigs.ts`, `vfx_beats.ts`, and most of the GLSL in `shaders/` beyond texture sampling.
- **Dao Do:** `edge_mesh.ts`, `sky_shader.ts`, `way_graph.ts`, `grid_picker.ts`, `dao_labels.ts`.
- **UI:** `MusicPlayerWidget.tsx` and `FightScreen.tsx:460-580`.

## Suggested fix order

1. P0-1, P1-1, P1-3 and P1-13: small, self-contained timing fixes.
2. P1-15 fixtures, then P1-4 to P1-10 against them.
3. P1-2 with a render test.
4. P1-11, P1-12 and P1-14.
