# Music Direction — Paradox-style Dynamic Soundtrack

> **Status**: v1.2 (2026-12-08) — approved direction & 66 music tracks installed across 9/9 pools (normalized to -18 LUFS OGG) + 5 seamless Map Ambience loops (`map_default`, -26 LUFS OGG).
> **Relates to**: system #38 Audio (`design/gdd/systems-index.md`, ADR-0012, owner `audio-director`).
> **Scope**: music direction, pools, prompt recipes, and soundtrack asset pipeline. SFX, UI sounds, and voice have their folder layout in `assets/audio/README.md` and `assets/data/audio_config.json` but are not designed here.
> **Companion doc**: `design/audio/music-generation-process.md` (Direct Compose workflow, browser automation, quotas, and `ffmpeg` installation).

## 1. Intent

A long xianxia grand-strategy session (seasons are turns, map-centric UI) needs music that balances **vast immortal atmosphere** with **defiant heroic stakes**, delivered through a Paradox-style dynamic soundtrack:

- Many standalone tracks, each with its own natural start and end (no artificial loops), shuffled and cycled.
- Silence between tracks (`4–12 s`). Music breathes and frames the session rather than forming an unbroken wall of sound.
- Condition-driven pools: war, calamity, tribulation, special story beats, and menus switch the active pool automatically.
- **Validated dual-layer sonic aesthetic** (replacing the v0.1 "strictly acoustic chamber / no synths / no brass / no choir" draft, which capped early batches at 24% keep and felt too flat over long sessions):
  1. **Layer 1 — Widescreen Symphonic Hybrid Xianxia (`C01–C10`, 10/10 keep [100%]):** Lush Western film orchestra (sweeping strings, warm French horns and low brass), subtle modern ambient synth pads and sub-bass for immortal/cosmic scale, intimate emotional piano, and soaring Chinese soloists (`erhu`, `dizi`, `xiao`, `xun`, `guzheng`, `pipa`). Ideal for `map_peace`, `calamity`, and atmospheric `menu`.
  2. **Layer 2 — Guofeng Symphonic Rock Anthem (`D01–D10`, 8/10 keep [80%]):** Cold intimate piano/guzheng/xiao opening that erupts into an explosive, defiant chorus of distorted electric guitar power chords/riffs, punchy rock drums, full symphonic orchestra, and a singable anthem melody on soaring `erhu`, `dizi`, and lead guitar (plus optional wordless epic choir, strictly zero spoken lyrics). Ideal for `war`, `tribulation`, `menu`, `event_special`, and high-spirit heroic `map_peace`.
  3. **Supporting textures kept:** Lean focused chamber duets (`map_peace_solo`, e.g., `Two Swords at Dusk`, `Dorian Lute Solitude`), classic wuxia virtuosity (`Blade Over the Bamboo Sea`, `Duel at the Cloud Bridge`, `Swordsman of the Misty Gorge`), pastoral/frontier folk (`Caravan at Dawn` in `map_peace_medieval`), and select acoustic council & indie-RPG chamber keeps (`War Council at the Sect Gates`, `Council at the Mountain Gates`, `Embers of the Old Empire`, `Ascension Road`, `The Ninth Bell`).

## 2. Pools (Live in `assets/data/audio_config.json`)

The runtime ships with **9 configured pools** and **66 installed tracks across 9/9 pools** (plus **5 seamless Map Ambience loops** in `map_default`). Priority `0` pools share the peaceful world-map slot and are chosen by pool weight.

| Pool | Priority | Interrupts | Condition | Weight | `min_repeat_gap` | Installed | Palette / mood |
|---|---:|:---:|---|---:|---:|---:|---|
| `menu` | 100 | **Yes** | `in_menu` | — | 2 | **4** | Grand symphonic hybrid & guofeng symphonic rock main themes (`Crown of the Immortal Sea`, `Flight Over the Nine Heavens`, `No Ordinary Mortal`, `Road to the Immortal Gate`) |
| `event_special` | 50 | **Yes** | `special_event` | — | 2 | **3** | Cathartic ascension, breakthrough, and major story-beat climaxes (`After the Tribulation Rain`, `Dawn of a New Realm`, `Ascension Beyond Mortal Dust`) |
| `tribulation` | 40 | **Yes** | `in_tribulation` | — | 1 | **4** | High-stakes Heavenly Tribulation (*Thiên Kiếp*, system #22) symphonic action & rock climaxes (`Breaking the Mortal Shell`, `Edge of the Shattering Blade`, `Nine Heavens Thunder Trial`, `Heavenly Verdict Descent`) |
| `calamity` | 30 | No | `in_calamity` | — | 3 | **3** | Dark xianxia thriller & ominous hybrid scores (sub-bass drones, `xun`/`xiao`, sparse `guqin`, low brass, temple bells: `Beneath the Shifting Heavens`, `Buried in the Ancient Abyss`, `The Ninth Bell`) |
| `war` | 20 | No | `at_war` | — | 3 | **8** | Defiant guofeng symphonic rock, epic hybrid battle orchestra, classic wuxia duels, and grave war-council pieces (`Alone Across Ten Thousand Ages`, `Blade Over the Bamboo Sea`, `Defying the Heavenly Dao`, `Duel at the Cloud Bridge`, `Iron Banners at the Pass`, `Storm on the Crimson Bridge`, `War Council at the Sect Gates`\*, `When the War Drums Rise`) |
| `sect_theme` | 5 | No | `sect_has_tracks` | — | 3 | **22** | Per-sect colour themes under `assets/audio/music/sects/<sect_key>/` across all 7 Great Sects — 4 for `thien_xu` (incl. 2 Imperial themes), 3 each for `tung_dao`, `lac_ha`, `thinh_vu`, `bang_tam`, `thuy_vi`, `phuong_minh` |
| `map_peace` | 0 | No | `always` | `1.0` | 5 | **18** (+1\*) | Core world-map rotation: widescreen symphonic hybrid xianxia (`C01, C03–C06`, `Immortal Cloud Sea`), heroic/poignant guofeng rock (`D04, D06`), modern chamber (`A12a, A12b, B03`), council & wuxia keeps |
| `map_peace_solo` | 0 | No | `always` | `0.45` | 5 | **2** | Quiet, uncluttered solo & 2-instrument chamber spotlights (`Dorian Lute Solitude`, `Two Swords at Dusk`) |
| `map_peace_medieval` | 0 | No | `always` | `0.35` | 5 | **2** | Spirited medieval-fantasy folk colour (`Caravan at Dawn`, `Frontier Caravan Bells`) |

*\*`War Council at the Sect Gates` lives in `assets/audio/music/war/` and is cross-listed in both `["war", "map_peace"]` in `assets/data/audio_config.json`, giving `map_peace` 19 effective tracks while keeping 66 unique files on disk.*

Seasons or cultivation realm may later bias pool weights (spring brighter, winter sparser, higher realms grander) without adding new pools.

## 3. Playback rules & implemented runtime

The runtime audio stack is implemented (ADR-0012) and consists of `AudioManager`, `MusicDirector`, `AudioCatalog`, `AudioBusController`, `AudioCueRouter`, and the HUD `MusicPlayerWidget`:

1. **Highest-priority active pool wins.** If several conditions hold, the highest-priority non-empty pool is chosen; ties at priority `0` (`map_peace`, `map_peace_solo`, `map_peace_medieval`) are broken by pool weight.
2. **Do not cut a track mid-phrase.** When the pool changes, the current track finishes naturally (or, if more than `long_remaining_sec` = `60.0 s` remain, fades out over `fade_sec` = `4.0 s`), unless the new pool has `interrupts: true` (`menu`, `event_special`, `tribulation`).
3. **Shuffle with memory.** No track repeats until at least `min_repeat_gap` (default `5`, per-pool overrides in config) other tracks have played; tracks from the previous pool are deprioritized immediately after a switch.
4. **Silence gap.** Random `4.0–12.0 s` silence between tracks (`gap_min_sec` / `gap_max_sec`).
5. **HUD Music Player (`MusicPlayerWidget`).** Displays the live **Now Playing** track title, with **Pause/Resume**, **Skip**, **Volume `-/+` / slider / mute**, and a **collapse toggle**. Audio bus sliders (`Master`, `Music`, `Ambience`, `SFX`, `UI`) are also wired through `AudioBusController` in Settings.
6. **Data-driven & drop-in.** Pools, priorities, timings, track metadata, and cue definitions live in `assets/data/audio_config.json`. `AudioCatalog` also auto-discovers any `.ogg`, `.mp3`, or `.wav` files dropped into the configured folders (supporting both editor runs and exported `.pck` `.import` entries) and derives clean titles from filenames when no override entry exists.

## 4. Data shape (`assets/data/audio_config.json`)

Runtime audio is driven by **`assets/data/audio_config.json`** (superseding the early `music_pools.json` proposal). It covers all five buses (`Master`, `Music`, `Ambience`, `SFX`, `UI`), pool rules, and optional per-track overrides (`title`, multi-pool membership, `weight`, provenance):

```json
{
  "schema_version": 1,
  "buses": ["Master", "Music", "Ambience", "SFX", "UI"],
  "supported_extensions": [".ogg", ".mp3", ".wav"],
  "music": {
    "gap_min_sec": 4.0,
    "gap_max_sec": 12.0,
    "fade_sec": 4.0,
    "long_remaining_sec": 60.0,
    "default_min_repeat_gap": 5,
    "sect_folder_root": "res://assets/audio/music/sects",
    "pools": {
      "war": {
        "priority": 20,
        "interrupts": false,
        "condition": "at_war",
        "min_repeat_gap": 3,
        "folder": "res://assets/audio/music/war"
      },
      "map_peace": {
        "priority": 0,
        "interrupts": false,
        "condition": "always",
        "weight": 1.0,
        "min_repeat_gap": 5,
        "folder": "res://assets/audio/music/map_peace"
      }
    },
    "tracks": [
      {
        "id": "beyond_the_starry_sea",
        "title": "Beyond the Starry Sea",
        "file": "res://assets/audio/music/map_peace/beyond_the_starry_sea.ogg",
        "pools": ["map_peace"],
        "weight": 1.0,
        "source": "flow-direct-compose",
        "generated": "2026-12-06"
      }
    ]
  }
}
```

Condition keys are evaluated through read-only state queries; `MusicDirector` never mutates game state and stays free of spatial/environment logic.

## 5. Style prompt kit (validated Direct Compose recipes)

All production prompts target **Flow Music Direct Compose** (`Model: Lyria 3.5`, native `Toggle instrumental mode`, direct `Sound description` textarea, `Details -> Add title (optional)`).

**Core prompt principles (proven across Batches 4–8):**
- **45–55 words of positive musical craft:** state the genre/scale, explicit tempo and key (plus chorus modulation where desired), opening texture → dynamic arc, lead/supporting instrument roles, and mix/emotional finish.
- **No negative-prompt bloat:** drop the v0.1 boilerplate (`"even dynamics"`, `"non-fatiguing background music"`, `"no modern synths, no brass, no choir"`). Those phrases flattened dynamics and caused Lyria to ignore or leak excluded elements.
- **Zero named IP, composers, shows, or artists:** describe orchestration, harmonic lift, and production qualities instead (avoids safety filters and IP/resemblance risk).
- **Stay cohesive to one sonic world per track:** Batch 5 (`B01–B10`, 30% keep) proved that blending Western felt-piano indie-RPG (`A12`) with martial-opera wooden clappers and dramatic dead-stop pauses (`A11`) creates jarring stylistic collisions. Keep each track committed to one clear recipe.

### Recipe 1 — Widescreen Symphonic Hybrid Xianxia (`C01–C10`, 10/10 keep)

Use with **`Toggle instrumental mode` = ON**.

**Template (~50 words):**
> `[Mood/scale] modern Chinese xianxia symphonic hybrid film score, [74–124] BPM, [key (optional: rising to relative major)]. Opens with [intimate opener: ethereal shimmering ambient synth pad / delicate piano / airy xiao or xun], then swells into sweeping lush orchestral strings, [warm noble French horns / low brass / sub-bass], flowing [guzheng / pipa], and a soaring [heroic / melancholic] [erhu / dizi] melody. [3–5 word scale & mix closer].`

**Pool tuning:**
- `map_peace` / `menu`: `74–96 BPM`, minor lifting to relative major (e.g., `D minor rising to F major`, `E minor lifting to G major`), shimmering ambient pads, delicate piano, warm French horns, soaring `erhu`/`dizi`.
- `calamity`: `78–86 BPM`, `C# minor` / `F minor`, pulsing sub-bass drones, moody ambient synths, `xun` ocarina or sparse `guqin` bends, tense low strings, ominous brass swells.
- `war` / `tribulation`: `114–124 BPM`, `D minor` / `E minor`, hybrid cinematic drums + deep taiko, aggressive orchestral string ostinatos, bold brass, blazing `pipa`/`guzheng` runs, fierce `erhu`/`dizi`.

### Recipe 2 — Guofeng Symphonic Rock Anthem (`D01–D10`, 8/10 keep)

**Default (`D01–D08`):** **`Toggle instrumental mode` = ON** (pure instrumental).

**Template (~50–55 words):**
> `[Epic / Heroic / Poignant / High-octane] modern Chinese guofeng symphonic rock instrumental [anthem / theme], [82–136] BPM, [key (optional: lifting a whole step in the final chorus)]. Opens [cold / intimate / spacious] with [solo piano / guzheng / breathy xiao / tense strings], then erupts into an explosive, defiant chorus of distorted electric guitar [power chords / riffs], punchy rock drums, full symphonic orchestra, and a soaring, singable melody on [piercing erhu / bright dizi / lead guitar]. [3–5 word emotional & mix closer].`

**Optional wordless epic choir variant (`D09`, keep):**
- Set **`Toggle instrumental mode` = OFF**, place **bracket-only section tags** (e.g., `[Intro]`, `[Verse]`, `[Chorus]`, `[Outro]`) in the Lyrics field with zero words, add `with dramatic wordless epic choir` to the opening line, and end `Sound description` with: `Strictly no spoken lyrics, wordless vocalise only.`

## 6. Asset pipeline

Step-by-step generation, browser automation, and download caveats live in `design/audio/music-generation-process.md`. Prototype MP3s live in `prototypes/audio/flow/` and `prototypes/audio/gemini/`; exact prompts and costs live in `prototypes/audio/SOURCE-LOG.md`; listening verdicts live in `prototypes/audio/review/data/verdicts.json` (served locally via `prototypes/audio/review/start-review.cmd`).

1. **Generate & stage raw MP3s** via Flow Music Direct Compose (`Lyria 3.5`), copying files into `prototypes/audio/flow/` before closing the preview tab and logging exact prompts in `prototypes/audio/SOURCE-LOG.md`.
2. **Review & select keeps** in the local review web app (`prototypes/audio/review/start-review.cmd` → `verdicts.json`).
3. **Normalize & install as shipping `.ogg`** using **`tools/audio/install_audio.py`** (`ffmpeg` `loudnorm` to **`-18 LUFS` integrated**, **`-1.5 dBTP` true peak**, `LRA=11`, Ogg Vorbis `-c:a libvorbis -q:a 5`):
   ```powershell
   python -I tools/audio/install_audio.py status
   python -I tools/audio/install_audio.py install --kind music --target map_peace --src path\to\track.mp3
   ```
4. **Register metadata** (custom title, multi-pool membership, `source`, `generated`) in `assets/data/audio_config.json` (while `AudioCatalog` also auto-discovers any drop-in file in `assets/audio/music/<pool>/`).
5. **Verify coverage** with `python -I tools/audio/install_audio.py status` and in-game playback via `MusicPlayerWidget`.

## 7. Size and budget

- **Installed soundtrack (v1.0):** **37 tracks** across 8 of 9 pools (~95 minutes of music; 34 full ~2:40–3:00 Flow Music tracks plus 3 early ~1:03 Gemini Short keeps). Normalized `-18 LUFS` OGG Vorbis (`-q:a 5`) keeps shipping size compact.
- **Observed Flow Music cost (Google AI Ultra 20x / Flow Music Member plan):** 5 credits per generation from a separate 30,000+ credit monthly pool (plus 30 free daily credits). Across Batches 4–8 (**64 tracks generated**, 320 gross credits), the observed balance moved from `30,535` to `30,310` (net `-225` credits).
- **Variation discipline:** Vary tempo, key, modulation, opener texture, and lead pairing across prompts rather than rerolling identical text.

## 8. Licensing and disclosure (checked 2026-11-28; not legal advice)

Findings from Google's current Terms of Service (effective 2026-07-30) and secondary sources:

- **Ownership**: Google does not claim ownership of generated content; "your content
  remains yours". The older Generative AI Additional Terms page states it no longer
  applies since 2024-05-22; the main Terms of Service now cover this.
- **Commercial use**: no clause in the Terms of Service restricts commercial use of
  generated output. The rules to respect are the Generative AI Prohibited Use Policy and
  the ban on bypassing safety features. Secondary sources agree commercial use is generally
  allowed.
- **Honesty about AI**: the Terms prohibit misleading others into thinking generative AI
  content was created by a human. Disclose the soundtrack as AI-generated.
- **SynthID**: tracks carry an imperceptible watermark; do not try to strip it.
- **Copyright**: a fully AI-generated track may not be protectable by copyright in many
  jurisdictions. Others could reuse an identical output, and the studio cannot rely on
  exclusive rights over it. Human editing and arrangement (selection, trimming, layering)
  strengthens the position but does not guarantee it.
- **No IP indemnity** is offered on the consumer app; the studio carries the risk of
  accidental resemblance to existing music. Do not prompt for named artists or songs.
- **Storefront**: Steam requires disclosing pre-generated AI music in the Content Survey;
  the store page then shows an AI-content label.
- **Before release**: re-read the Terms at ship time (they change), keep the source log,
  and get a legal opinion if the soundtrack becomes a selling point.

## 9. Decisions & open questions

### Resolved decisions (since v0.1)
- **Shipping format & loudness:** Decided — OGG Vorbis (`-q:a 5`), `-18 LUFS` integrated / `-1.5 dBTP` true peak via `tools/audio/install_audio.py`.
- **Generation tool & workflow:** Decided — **Flow Music Direct Compose** (`Lyria 3.5`), ~2:40–3:00 tracks, 5 credits each.
- **Runtime audio, HUD & pool hooks:** Built — `AudioManager`, `MusicDirector`, `AudioCatalog`, `AudioBusController`, `AudioCueRouter`, and `MusicPlayerWidget` driven by `assets/data/audio_config.json`.
- **Solo & medieval-folk pools:** Decided — kept as weighted priority-0 pools (`map_peace_solo` `0.45`, `map_peace_medieval` `0.35`) mixed alongside `map_peace` (`1.0`).

### Remaining open items
1. **`sect_theme` pool strategy:** Populate per major sect (50 sects) or per sect archetype/family under `assets/audio/music/sects/<sect_key>/`? (Currently 0 tracks.)
2. **Non-music audio assets:** Production plan for Ambience (`map_default`), Gameplay SFX (23 configured cues), and UI feedback (9 configured cues).
3. **Seasonal / realm weight bias:** Whether seasons (spring/winter) or player cultivation realm bias pool or track weights in a future pass.
4. **Targeted pool depth:** Whether to add 1–2 more tracks to `event_special` (1), `tribulation` (2), `map_peace_medieval` (1), or split `calamity` (plague vs. demonic incursion).

## 10. Generation results & hit-rate progression (Batches 1–8)

Switching from Flow Music Producer chat (which rewrote prompts into generic filler) to Direct Compose, then discovering the dual-layer Symphonic Hybrid + Guofeng Symphonic Rock recipes, lifted keep rates from **24%** to **80–100%**. All **37 keeps** are installed.

| Batch | Date | Workflow & focus | Generated / Rated | Keep | Maybe | Drop | Keep rate | Key takeaway |
|---|---|---|---:|---:|---:|---:|---:|---|
| **Batches 1–3** | 2026-11-28 – 11-30 | Gemini Short (8) + Flow Producer chat (22: baseline, council, medieval, solo, exciting) | 30 / 29\* | **7** | 15 | 7 | **24%** | Flow's 3-min tracks beat Gemini's 1-min clips, but Producer chat flattened prompts; strict acoustic-only rule lacked punch (`War Council at the Sect Gates` stood out) |
| **Batch 4** | 2026-12-05 | **Prompt Lab** — 12 distinct approaches × 2 (Direct Compose) | 24 / 24 | **8** | 8 | 8 | **33%** | Bypassing Producer chat unlocked separation; top winners were `A08` (focused duet), `A11` (wuxia virtuosity), `A12` (modern studio clarity), plus `A03b`, `A06a`, `A10a` |
| **Batch 5** | 2026-12-06 | **Fusion B** — `A08 + A11 + A12` combined (Direct Compose) | 10 / 10 | **3** | 4 | 3 | **30%** | Combining felt-piano indie-RPG with martial-opera clappers & dead-stops clashed stylistically; prompts must stay cohesive |
| **Batch 6** | 2026-12-06 | **Pure Wuxia Virtuosity** `W01–W10` (Direct Compose) | 10 / 2\*\* | **1** | 0 | 1 | 50% (2 rated) | Pivoted mid-listen to test widescreen symphonic hybrid (`W01` kept; 8 tracks parked unrated) |
| **Batch 7** | 2026-12-06 | **Symphonic Hybrid Xianxia** `C01–C10` (Direct Compose) | 10 / 10 | **10** | 0 | 0 | **100%** | Breakthrough **Layer 1** aesthetic — lush film orchestra + subtle ambient synth/sub-bass + soaring Chinese soloists |
| **Batch 8** | 2026-12-06 | **Guofeng Symphonic Rock** `D01–D10` (Direct Compose) | 10 / 10 | **8** | 1 | 1 | **80%** | Breakthrough **Layer 2** aesthetic — intimate opening → distorted rock guitar + drums + symphonic chorus (`D09` validated wordless choir) |
| **Total** | | **All batches** | **94 / 85** | **37** | **28** | **20** | — | **37 keeps installed** across 8/9 pools (`assets/data/audio_config.json`) |

*\*1 Batch 3 track (`Celestial Peaks`) was dropped immediately without downloading (counted under Drop above; 29 tracks downloaded and rated in `verdicts.json`).*
*\*\*8 Batch 6 tracks (`W02, W03, W05–W10`) remain parked unrated in `prototypes/audio/flow/` after the Batch 7/8 breakthrough.*
