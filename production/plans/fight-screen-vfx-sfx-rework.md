# Plan: `FightScreen` Rework + 4-Tier Combat VFX & SFX (`feat/fight-vfx-sfx-rework`)

> **Status:** Proposed & Logged (`2026-12-06`) — **Side-branch experiment**. Do **not** merge into `main` until Phases 0–5 are complete and the user gives an explicit final merge decision (**D8**).
> **Scope:** `FightScreen` Duel Scroll layout rework + Option C Hybrid Combat VFX (`634` arts + `17` wards, 4-Tier Spectacle Ladder) + ElevenLabs/CC0 3-Layer & Hero Combat SFX (+ optional closure of `m3-audio-integration` story-004).
> **Sources:** `design/ux/fight-screen.md`, `design/art/art-bible.md`, `design/gdd/no-spatial-fight.md`, `assets/data/combat_library.json`, `assets/data/items_cong_phap.json`, `assets/data/items_named.json`, `assets/data/audio_config.json`, `docs/gemini-ultra-workflows.md`, `.agents/rules/art-generation.md`.

---

## 1. Side-Branch Isolation Strategy (Zero Risk to `main`)

- **Dedicated branch & worktree:** Execute all work on `feat/fight-vfx-sfx-rework` inside an isolated git worktree branched off `main`. No commits or merges touch `main` until Phases 0–5 finish and **D8** is approved.
- **Low-conflict file isolation:**
  - **Untouched:** `native/fight_core/`, `src/gameplay/combat/fight/`, `src/ui/fight/fight_playback.gd` (zero combat simulation changes).
  - **New files (bulk of work):**
    - `src/ui/fight/fight_vfx_layer.gd` + `src/ui/fight/shaders/*.gdshader`
    - `src/ui/audio/combat_sfx_mixer.gd`
    - `assets/data/vfx_recipes.json` + `assets/data/sfx_recipes.json`
    - `assets/vfx/masks/` (grayscale WebP masks)
    - `assets/audio/sfx/combat/` (+ optional `sfx/`, `ui/`, `ambience/` closure)
    - `tools/asset-pipeline/vfx/gen_vfx_masks.py`
    - `tests/unit/fight/vfx_sfx_recipe_test.gd`
  - **Minimal touched existing files:** `design/ux/fight-screen.md`, `src/ui/fight/fight_screen.gd`, `src/ui/audio/audio_manager.gd`, `src/core/data/game_data.gd` (or `data_registry.gd`).
- **Clean staging:** Keep all raw AI outputs, A/B bake-off sheets, and unapproved renders inside gitignored `build/vfx-sfx-staging/` until QC-approved. If **D8** decides not to merge, zero bloat touches `main`.
- **Standing project guardrails:**
  - Strictly 1v1, no spatial positioning (`no-spatial-fight.md`).
  - Province place-painting backdrop in the Duel Scroll is **pure visual atmosphere**, never a combat rule (`no-environment-conditions.md`).
  - Rosewood Campaign Table palette & Art Bible §4 contrast bans; Principle 1 (printed HP/Qi/damage numbers stay crisp and unobstructed).
  - New UI strings authored in VI/EN only; do not read/edit `zh_CN/` (`.agents/rules/l10n-zh-sync.md`).
  - Respect `reduced_motion`, colourblind Palette v2 tints, `1×/2×/4×` speed scaling, and scrub safety.

---

## 2. Decisions Needed Register

| ID | Gate / Timing | Decision Needed From User | Options / Proposed Default | Status |
|---|---|---|---|---|
| **D1** | Before Phase 0 | Confirm provider roles & branch setup | **ElevenLabs -> SFX**; **OpenAI `gpt-image-2` (`low`) vs. Gemini `gemini-nano-banana-2.1` A/B -> VFX masks**; branch `feat/fight-vfx-sfx-rework` | Approved (2026-12-06) |
| **D2** | Gate 0 (UX Spec) | Approve Duel Scroll + Build Engine wireframe | **Backpack Battles layout:** Top `~44–45%` Duel Scroll @1080p (`~41%` @720p; `200×250` / `145×180` vertical portraits, darkened place-art backdrop, open Clash Stage, Tier-3 Domain Takeover, Post-Fight Result Overlay Banner) + Bottom **2-column side-by-side Build Engine** (`FormationBoard` on outer edges beside `LowerTrays` on inner edges) + **hidden-until-opened Parchment Log Drawer** (`[Log (L)]` in `PlaybackStrip`, `z=18`) + **`Diagram: Off` straight-line arts box mode** expanding Duel Scroll further (`~55–58%` @1080p / `~48–50%` @720p) | Approved (2026-12-06) |
| **D3** | Gate 1 (Layout) | Eyes-on approval of refactored `FightScreen` | Review `1920×1080` & `1280×720` screenshots (VI/EN; normal `Diagram: On`/`Off`, blind, tribulation, `LogDrawer` open, post-fight result overlay) before wiring VFX/SFX | Approved (2026-12-06) |
| **D4** | Gate 3 (A/B Test) | Pick winning VFX mask provider | **Gemini `gemini-nano-banana-2.1`** *(included in €91.06/mo AI Studio credits; adds narrow VFX-mask exception to `.agents/rules/art-generation.md`)* vs. **OpenAI `gpt-image-2` (`low`)** | Approved (2026-12-06): gemini-nano-banana-2.1 |
| **D5** | Gate 3 (A/B Test) | Pick Option C mask granularity | **C2 Full Per-Art** (`634` arts + `72` T3 Domains + `17` wards + `30` base = `~753` masks, `~13 MB`) vs. **C1 Per-Scripture-Group** (`237` groups + `72` T3 Domains + `17` wards + `30` base = `~356` masks, `~6.5 MB`) | Approved (2026-12-06): C2 Full Per-Art HD — 1376×512 Domains, 512×512 Wards/T2-3, 256×256 T0-1 |
| **D6** | Gate 3 (Pilot) | Approve ElevenLabs SFX mix & scope | Confirm `-16 LUFS` combat mix, `-4 dB` music ducking on Tier-3 ultimates, and whether to bundle the `33` missing non-combat cues (`23` gameplay SFX, `9` UI, `1` ambience; closes `m3-audio-integration` story-004) | Approved (2026-12-06): -16 LUFS, -4 dB Tier-3 duck, bundle 33 story-004 cues |
| **D7** | Gate 4 (Pre-Batch) | Approve hard external API spend cap | `~$12–$15` total (if Gemini wins masks) or `~$27–$31` (if OpenAI wins masks) | Approved (2026-12-06): $15 ElevenLabs hard cap; $0 incremental Gemini via AI Studio credits |
| **D8** | Final Gate (Post Phase 5) | Final disposition of side branch | **Merge to `main`**, **keep on side branch for further polish**, or **discard** | Open |

---

## 3. Target Design: 4-Tier Xianxia Spectacle Ladder

Live inventory (`assets/data/combat_library.json`, `items_cong_phap.json`, `items_named.json`): **`634` arts** + **`17` wards** (`71` ward-tagged arts) across **`9` elements + physical**, **`237` scripture groups**.

| Tier | Live Scope | Duration *(1×)* | Visual Spectacle | Audio |
|---|---|---:|---|---|
| **Tier 0 — Foundation** | `~160` arts (`102` T0 *Công Pháp* + `58` common/family) | `0.25–0.35s` | **1-beat strike** using art's unique `256×256` ink/strike mask + element trail + crisp hit sparks | Unique 2-layer mixed recipe |
| **Tier 1 — Sect Core** | `~270` arts (`189` T1 *Công Pháp* + `82` authored / Grade 1–2 items) | `0.35–0.50s` | **2-beat sequence:** cast-sigil flare at portrait -> styled travel/strike with unique mask + particles + portrait lunge/recoil | Unique 3-layer mixed recipe |
| **Tier 2 — Grand / Profound** | `~150` arts (`118` T2 *Công Pháp* + `32` Grade-3 relic arts) | `0.50–0.75s` | **3-beat choreography:** Formation node qi-charge spark -> **Calligraphy Art Name Ribbon** -> **2 stacked masks** (aura/array + primary strike) + brief Duel Scroll flash & `0.5s` elemental afterglow | 3-layer recipe + heavy resonance/gong layer |
| **Tier 3 — Apex / Supreme Ultimates** | **`72` arts** (`45` T3 *Công Pháp* + `27` Grade-4 legendary relic arts) + **Heavenly Tribulation** | `0.75–1.10s` *(compressed at 2×/4×)* | **Full Duel-Scroll Domain Takeover:** (1) Backdrop dims & floods with unique **`1376×512` HD panoramic Domain mask**; (2) Caster portrait hero-glow + large gilded **Brush-Stroke Cut-In Banner**; (3) **3–4 chained climax beats** (charge mandala -> full-stage strike/barrage -> impact shatter + brief hit-stop + scroll shake) | **Bespoke ElevenLabs hero SFX clip** per art + temporary `-4 dB` music ducking |
| **Wards** | **`17` wards** (across `71` ward-tagged arts) | Persistent + shatter | **W1 Forward *Hộ Trận* Ward Barrier:** unique rotating `512×512` HD Ward Mandala floating ahead of `UnitInfoScrim` in the open Clash Stage (`172×172` @1080p / `112×112` @720p, pulses on absorb, cracks at `<= 30%`, shatters into shards on break) | **Bespoke ElevenLabs ward-raise & ward-shatter SFX** |

---

## 4. Step-by-Step Execution Plan

### Phase 0 — Branch Setup & UX Spec Rework (`~0.5 day` · `$0`)
1. Confirm **D1** (provider roles & branch name).
2. Create isolated worktree & branch `feat/fight-vfx-sfx-rework` off `main`.
3. Update `design/ux/fight-screen.md` to specify the **Backpack Battles Hidden Log Drawer + 2-Column Side-by-Side Build Engine** architecture:
   - Top Duel Scroll (`~44–45%` @1080p / `~41%` @720p; expanding to `~55–58%` @1080p / `~48–50%` @720p in `Diagram: Off` straight-line arts box mode) with tall vertical bust portraits (`200×250` @1080p, `145×180` @720p) framed in rosewood & brass.
   - Darkened/vignetted province place-painting backdrop (`assets/art/places/` + regional & *Thiên Kiếp* storm fallback).
   - Clean open Clash Stage (`~860–940 px` @1080p, `~460–520 px` @720p), portrait Ward Mandala rings, Spirit Beast / Swarm sidekick emblems, Tier-2 Calligraphy Ribbon, Tier-3 Domain Takeover cut-in, floating damage/ward numbers, and Post-Fight Result Overlay Banner (when log drawer is closed).
   - Bottom **2-column side-by-side Build Engine** (`BuildEngineRow`, two mirrored fighter bays: `FormationBoard` on outer edges beside `LowerTrays` on inner edges) + **hidden-until-opened Parchment Log Drawer** (`LogDrawer`, `z=18`, toggled via `[Fight Log (L)]` in `PlaybackStrip`, auto-opening on art filter click).
   - Document `reduced_motion`, colourblind tints, `1×/2×/4×` speed compression, and scrub-safety rules.
4. **Gate 0:** Review UX spec diff and lock **D2** (`Approved 2026-12-06`).

### Phase 1 — `FightScreen` Layout Refactor (`~2–3 days` · `$0`)
1. Refactor container hierarchy in `src/ui/fight/fight_screen.gd` (preserve all signals, tooltips, `FightPreparation`, `FightLogView`, `FormationBoard`, and `CombatArtsSection`; zero changes to `fight_playback.gd` or C++17 `fight_core`).
2. Wire province place-art atmospheric backdrop shader (read-only from fight context, graceful fallback when province has no painting).
3. Implement hidden-until-opened `LogDrawer` (`z=18`, `set_log_open` / `is_log_open` / `log_drawer_button`), 2-column outer-mirrored `BuildEngineRow`, dynamic `Diagram: Off` Duel Scroll expansion, Post-Fight Result Overlay Banner, vertical portrait framing (`200×250` / `145×180`), companion sidekick anchors, and named VFX anchor nodes (`vfx_anchors()`).
4. Verification:
   - Run targeted fight UI GdUnit4 suite (`python -I tools/run-tests-balanced.py --jobs 8 tests/unit/ui/ ...`).
   - Run `crawl_ui.gd` on the refactored screen (`0` runtime/layout/placeholder regressions).
   - Capture retained `1920×1080` and `1280×720` screenshots (VI & EN: normal `Diagram: On`/`Off`, blind, tribulation, `LogDrawer` open, post-fight result overlay) in `production/qa/evidence/fight-rework/`.
5. **Gate 1:** User visual sign-off (**D3**).

### Phase 2 — Multi-Beat `FightVfxLayer` & `CombatSfxMixer` Runtime Engines (`~3 days` · `$0`)
1. **Build `src/ui/fight/fight_vfx_layer.gd` + 5 shaders under `src/ui/fight/shaders/`:**
   - Multi-beat sequencer reading `assets/data/vfx_recipes.json` (`beats: [...]`), implementing **24–28 motion archetypes** (`single_slash`, `cross_x_cleave`, `crescent_wave`, `triple_flurry`, `spear_pierce`, `sword_rain_barrage`, `giant_descending_blade`, `palm_imprint_slam`, `chain_bind_pull`, `lightning_pillar`, `chain_lightning_fork`, `phoenix_sweep`, `tidal_surge`, `ice_lance_shatter`, `vine_snare_bloom`, `meteor_stone_drop`, `gale_vortex`, `eclipse_shadow_tear`, `starlight_constellation_drop`, `bagua_array_lock`, `calligraphy_talisman_stamp`, `guqin_acoustic_ripples`, `bell_shockwave_toll`, `soul_lantern_drain`, `blood_lotus_burst`, `spirit_beast_swoop`, `insect_swarm_cloud`, `mirror_reflect_prism`).
   - Shaders: *UV-Sweep Trail*, *Rotating Ward Mandala + Shatter*, *Ink-Dissolve Sigil Bloom*, *Panoramic Domain Wash*, and *Card/Portrait Juice* (slot-to-portrait qi spark, lunge, recoil, rim flash).
   - Safeguards: Palette v2 element tinting, `1×/2×/4×` duration clamping (`>= 120ms`), forward-playback-only scrub safety, `reduced_motion` calm fallback.
   - Generate ~15 procedural Python starter masks so the engine works immediately end-to-end.
2. **Build `src/ui/audio/combat_sfx_mixer.gd`:**
   - Reads `assets/data/sfx_recipes.json`; layers `cast_stem` + `elem_stem` + `impact_stem` (or bespoke Tier-3 hero `.ogg`) with ms offsets, pitch curve, filter cutoff, gain balance, and multi-hit bursts.
   - Safeguards: hard polyphony cap (`<= 6` simultaneous combat voices), `40–60ms` cooldown anti-spam, `±3%` micro-pitch jitter, silent while scrubbing, temporary `-4 dB` music ducking on Tier-3 ultimates via `AudioManager`.
3. **Wire `DataRegistry` / `GameData` & CI Validator (`tests/unit/fight/vfx_sfx_recipe_test.gd`):**
   - Enforce `634/634` arts + `17/17` wards covered, every referenced mask/stem exists, valid tier bounds, and zero duplicate recipes within the same scripture group.

### Phase 3 — Provider A/B Bake-Off & Live Showcase Pilot (`~1 day` · `~$2–$3`)
1. **VFX Mask Bake-Off (OpenAI `gpt-image-2` `low` vs. Gemini `gemini-nano-banana-2.1`):**
   - Create `tools/asset-pipeline/vfx/gen_vfx_masks.py` generating `#000000` pure-black background, high-contrast white/silver ink brushwork, centered, no text.
   - Generate the exact same **16 test subjects** on both providers into `build/vfx-sfx-staging/ab-test/`:
     - `10` regular strike/sigil masks (`256×256`): slashes, lightning, frost bloom, calligraphy seal, beast motif, dark tendril, palm, acoustic ripple, lotus, blade flurry.
     - `2` Ward Mandalas (`256×256`).
     - `4` Tier-3 Panoramic Domain masks (`512×256`): eclipsed sun, sea of blades, frozen mirror sky, tribulation storm.
   - Build side-by-side raw contact sheets AND live Godot shader-tinted comparison shots across elements.
2. **ElevenLabs SFX Pilot:**
   - Generate **12 pilot stems** via ElevenLabs (`7` atomic combat stems + `3` Tier-3 ultimate hero clips + `2` ward shatters), normalize to `-16 LUFS` `.ogg` via `tools/audio/install_audio.py`.
3. **Live Showcase Fight:** Run a curated Godot showcase fight demonstrating Tier 0, Tier 1, Tier 2, Ward Shatter, and a **Tier-3 Domain Takeover** side-by-side.
4. **Gate 3:** Lock **D4** (OpenAI vs. Gemini; update `.agents/rules/art-generation.md` on-branch if Gemini wins for VFX masks), **D5** (C2 `~753` vs. C1 `~356` masks), **D6** (SFX mix + story-004 bundle), and **D7** (hard spend cap).

### Phase 4 — Full Option C Asset Production & 651-Entry Recipe Authoring (`~3 days` · `~$12–$31`)
1. **VFX Masks (`assets/vfx/masks/`):**
   - Batch-generate approved masks (`256×256` & `512×256` WebP q=85) using the winning provider into `build/vfx-sfx-staging/`.
   - Run automated QC validator (rejects non-black borders, edge clipping, low contrast, accidental text), review contact sheets, then install approved WebPs into `assets/vfx/masks/`.
2. **SFX Stems & Hero Audio (`assets/audio/{sfx,ui,ambience}/`):**
   - Generate **~70 atomic combat stems** (ElevenLabs elemental/qi/martial energy + CC0 acoustic foley for crisp steel/wood/bells).
   - Generate **~95 bespoke Tier-3 Hero SFX** (`72` Tier-3 ultimates + `17` ward raise/shatter pairs + Heavenly Tribulation thunder).
   - *(If approved in **D6**)* Curate/generate the **`33` missing non-combat cues** (`23` gameplay SFX, `9` UI cues, `1` `map_default` ambience) to close `m3-audio-integration` story-004.
   - Normalize & install all files via `python -I tools/audio/install_audio.py install` (`-16 LUFS` SFX/UI, `-20 LUFS` ambience, `.ogg` libvorbis `-q:a 5`).
3. **Author `assets/data/vfx_recipes.json` & `assets/data/sfx_recipes.json` (`634` arts + `17` wards):**
   - Semantic authoring pass reading each art's `name`, `element`, `kind`, `tags`, `group`, `c_art`, `cooldown`, `effects`, and technique/item tier -> unique multi-beat VFX + 3-layer/hero SFX recipe per entry.
   - Pass `vfx_sfx_recipe_test.gd` with `0` errors.

### Phase 5 — Tier-3 Choreography Polish, Full QA & Merge Review (`~2 days` · `$0`)
1. Hand-tune choreography timing, hit-stop, and beat rhythm across all `72` Tier-3 ultimates, `17` wards, and Heavenly Tribulation waves.
2. Run complete verification suite on `feat/fight-vfx-sfx-rework`:
   - `python -I tools/run-tests-balanced.py --all --jobs 8`
   - `python -I tools/audio/install_audio.py status -v` (`100%` cue coverage)
   - `crawl_ui.gd` (`0` runtime/layout/placeholder findings) + retained `1080p` & `720p` (VI/EN, `reduced_motion` on/off) screenshots
   - Release export `.pck` check (verify total growth `<= ~35 MB` over `main`) + live windowed playtest.
3. **Final Gate (D8):** User playtests `feat/fight-vfx-sfx-rework` and decides whether to merge into `main`, continue iterating on the branch, or discard.

---

## 5. Estimated Budget & Footprint Summary

| Item | Count | Est. Cost | Est. `.pck` Growth |
|---|---:|---:|---:|
| VFX masks (C2 full per-art + 72 T3 Domains + 17 wards + 30 base) | `~753` | **Included** (Gemini) / `~$15–$16` (OpenAI `low`) | `~13 MB` |
| Combat atomic SFX + Hero SFX (`72` T3 + `17` wards + Tribulation) | `~165` | `~$10–$13` (ElevenLabs + CC0) | `~13 MB` |
| Optional non-combat audio (`story-004`: `23` SFX + `9` UI + `1` ambience) | `33` | `~$2` (ElevenLabs + CC0) | `~3 MB` |
| **Total** | **`~753` masks + `~200` SFX** | **`~$12–$15` (Gemini) / `~$27–$31` (OpenAI)** | **`~29 MB`** *(~1.4% of `.pck`)* |
