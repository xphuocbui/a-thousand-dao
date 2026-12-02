# Drop-In Audio Folder Guide (`assets/audio/`)

All runtime audio buses (`Master`, `Music`, `Ambience`, `SFX`, `UI`), the Paradox-style dynamic `MusicDirector`, pooled `AudioCueRouter`, Settings sliders, and Windows Desktop `.pck` export filters (`*.ogg, *.mp3, *.wav, *.tres`) are wired and ready.

**To add audio to the game, simply drop finalized files into the folders below.** No GDScript edits are required; empty folders stay silent with zero warnings or errors.

---

## 1. Supported Formats & Loudness Target

| Property | Recommendation |
|---|---|
| **Preferred format** | **`.ogg` (Ogg Vorbis)** — smallest shipping footprint and seamless Godot 4.7.1 import |
| **Also auto-detected** | `.mp3`, `.wav` (case-insensitive) |
| **Loudness target** | **`-18 LUFS` integrated**, true peak **`<= -1.5 dBTP`** (consistent across all music pools so pool switches never jump in level) |
| **Export packaging** | `export_presets.cfg` `[preset.1]` ("Windows Desktop") already includes `*.ogg, *.mp3, *.wav, *.tres`, and `AudioCatalog` resolves both editor files and exported `.pck` `.import` entries automatically |

### Recommended `ffmpeg` Normalization Command (`-18 LUFS` → `.ogg`)

Single file:
```bash
ffmpeg -i input.mp3 -af "loudnorm=I=-18:TP=-1.5:LRA=11" -c:a libvorbis -q:a 5 output.ogg
```

Batch convert a folder of `.mp3` files in PowerShell:
```powershell
Get-ChildItem -Filter "*.mp3" | ForEach-Object {
    $out = [System.IO.Path]::ChangeExtension($_.FullName, ".ogg")
    ffmpeg -y -i $_.FullName -af "loudnorm=I=-18:TP=-1.5:LRA=11" -c:a libvorbis -q:a 5 $out
}
```

---

## 2. Drop-In Folder Map

### Music Pools (`bus: Music`)

Highest-priority active pool wins (`design/audio/music-direction.md`). Ties at priority `0` are broken by pool weight. Non-interrupting pools let tracks finish (or fade over `4 s` if `> 60 s` remain); random `4–12 s` silence sits between tracks.

| Pool ID | Folder | Priority | Interrupts | Condition / Use |
|---|---|---|---|---|
| `map_peace` | `assets/audio/music/map_peace/` | `0` (weight `1.0`) | No | Default world-map chamber ensemble & calm council pieces |
| `map_peace_solo` | `assets/audio/music/map_peace_solo/` | `0` (weight `0.45`) | No | Quiet single-instrument pieces (guqin, xiao, erhu, guzheng, lute, harp) |
| `map_peace_medieval` | `assets/audio/music/map_peace_medieval/` | `0` (weight `0.35`) | No | Gentle medieval-fantasy folk pieces (lute, harp, flute, strings) |
| `sect_theme` | `assets/audio/music/sects/<sect_key>/` | `5` | No | Per-sect colour themes (create a subfolder named after the sect ID, e.g. `sects/thanh_van_tong/`) |
| `war` | `assets/audio/music/war/` | `20` | No | Player sect at war or active combat screen |
| `calamity` | `assets/audio/music/calamity/` | `30` | No | Plague, demonic incursion, or qi calamity |
| `tribulation` | `assets/audio/music/tribulation/` | `40` | **Yes** | Heavenly Tribulation (*Thiên Kiếp*) gauntlet |
| `event_special` | `assets/audio/music/event_special/` | `50` | **Yes** | Ascension, death / succession, major story beats |
| `menu` | `assets/audio/music/menu/` | `100` | **Yes** | Game menu / loading screen |

### Ambience (`bus: Ambience`, A/B crossfade `2.5 s`)

| Pool ID | Folder | Use |
|---|---|---|
| `map_default` | `assets/audio/ambience/map_default/` | Gentle wind / mountain / map ambient bed |

### Gameplay SFX (`bus: SFX`, 8-voice pool)

Drop **either** a single file `assets/audio/sfx/<cue_id>.ogg` **or** multiple random variants in a subfolder `assets/audio/sfx/<cue_id>/*.ogg` (`.mp3` and `.wav` also work).

| Cue ID | Trigger |
|---|---|
| `turn_settle` | Season turn resolves |
| `breakthrough_success` | Realm / stage breakthrough succeeds |
| `breakthrough_fail` | Breakthrough attempt fails |
| `tribulation_start` | Heavenly Tribulation begins |
| `tribulation_wave` | Heavenly Tribulation wave resolves |
| `tribulation_pass` | Heavenly Tribulation survived |
| `tribulation_fail` | Heavenly Tribulation failed |
| `combat_start` | Combat / spar starts |
| `combat_hit` | Combat hit |
| `combat_crit` | Critical combat hit |
| `combat_win` | Combat victory |
| `combat_loss` | Combat defeat |
| `craft_forge` | Artifact refining / forging / tempering |
| `craft_pill` | Alchemy / pill brewing |
| `craft_talisman` | Talisman drawing / Phù Bảo sealing |
| `auction_bid` | Auction House bid placed |
| `auction_won` | Auction lot won |
| `beast_tame` | Spirit Beast tame / hatch / advance |
| `achievement_unlock` | Achievement unlocked |
| `event_open` | Blocking Event Card opens |

### UI Feedback (`bus: UI`, 4-voice pool)

Drop **either** `assets/audio/ui/<cue_id>.ogg` **or** `assets/audio/ui/<cue_id>/*.ogg`.

| Cue ID | Trigger |
|---|---|
| `button_click` | General button activation |
| `window_open` | Game Menu or Z6 window opens |
| `window_close` | Game Menu or Z6 window closes |
| `tab_switch` | Window tab switch |
| `toast_notify` | Generic HUD toast notification |
| `alert_warn` | Warning alert surfaced |
| `refusal` | Action refused / busy notice |
| `save_ok` | Save succeeded |
| `slider_tick` | Settings slider tick |

---

## 3. Track Titles & Optional Metadata Overrides

By default, `AudioCatalog` automatically converts each music filename into a clean **"Now Playing"** title:
- `war_council_at_the_sect_gates.ogg` → **`War Council at the Sect Gates`**
- `where_the_mist_lingers.ogg` → **`Where the Mist Lingers`**
- `the-ninth-bell.ogg` → **`The Ninth Bell`**

If you want a custom title, custom selection weight, multi-pool membership, or provenance metadata (`source`, `generated`), add an optional entry to `music.tracks` in `assets/data/audio_config.json`:

```json
{
  "id": "map_peace_01",
  "title": "Where the Mist Lingers",
  "file": "res://assets/audio/music/map_peace/map_peace_01.ogg",
  "pools": ["map_peace"],
  "weight": 1.0,
  "source": "gemini-lyria-3",
  "generated": "2026-11-28"
}
```

Any file not listed in `music.tracks` still plays automatically with weight `1.0` and its filename-derived title.
