<!-- PROTOTYPE - NOT FOR PRODUCTION -->
<!-- Question: which AI-generated music prompts and styles fit the game's soundtrack? -->
<!-- Date: 2026-11-28 to 2026-11-29 -->

# Audio prototypes: AI-generated music tests

Candidate and test music pieces for the soundtrack described in
[`design/audio/music-direction.md`](../../design/audio/music-direction.md).
Nothing here is approved or used by the game. A later review pass will finalise the prompt, the
music style and the keepers.

- **How the pieces were made:** [`design/audio/music-generation-process.md`](../../design/audio/music-generation-process.md)
- **Exact prompts, titles, lengths, sizes, costs:** [`SOURCE-LOG.md`](SOURCE-LOG.md)
- **Licensing and disclosure notes:** section 8 of the music direction doc

All tracks are AI-generated (Google Lyria family) and carry a SynthID watermark. Disclose them as AI-generated
at release and do not strip the watermark.

`.gdignore` keeps Godot from importing this folder. When a track is approved it moves to
`assets/audio/music/<pool>/` (see the direction doc, section 6).

## Layout

| Folder | Source | Files | Length per track |
|---|---|---|---|
| `gemini/` | Gemini app, Create music (Short, instrumental) | 8 | about 1 minute |
| `flow/` | Google Flow Music (Producer chat, Lyria 3.5, MP3) | 16 | 2 to 3 minutes |

## Files and status

Verdict values: `pending` (not yet reviewed), `keep`, `maybe`, `drop`. Everything is `pending` except where noted.

### `gemini/`

| File | Pool | Idea | Verdict |
|---|---|---|---|
| `main-map-preview-01.mp3` | map_peace | Baseline: guqin, guzheng, xiao, erhu, 68 BPM | liked ("pretty good") |
| `main-map-preview-02.mp3` | map_peace | Dawn, guzheng lead | pending |
| `main-map-preview-03.mp3` | map_peace | Autumn rain, erhu lead | pending |
| `main-map-preview-04.mp3` | map_peace | Winter snow, guqin and xiao | pending |
| `main-map-preview-05.mp3` | map_peace | Spring river, dizi and pipa | pending |
| `main-map-preview-06.mp3` | map_peace | Moonlit courtyard, guqin and erhu | pending |
| `war-test-01.mp3` | war | Sect war council, 84 BPM | pending |
| `calamity-test-01.mp3` | calamity | Plague or qi calamity, 52 BPM | pending |

### `flow/`

| File | Pool | Idea | Verdict |
|---|---|---|---|
| `flow-main-map-01.mp3` | map_peace | Same prompt as the Gemini baseline | pending |
| `flow-war-test-01.mp3` | war / map_peace | War Council at the Sect Gates | favourite; also wanted as main-map music without war |
| `flow-calamity-test-01.mp3` | calamity | Qi Calamity (Plague Motif) | pending |
| `flow-council-01.mp3` to `-03.mp3` | map_peace | War Council sound without war: gates, first light, lantern-lit night | pending |
| `flow-medieval-01.mp3` to `-04.mp3` | map_peace_medieval (proposed) | Gentle medieval-fantasy folk and strings | pending |
| `flow-solo-guqin-01.mp3` | solo (proposed) | One instrument, simple melody | pending |
| `flow-solo-xiao-01.mp3` | solo (proposed) | One instrument, simple melody | pending |
| `flow-solo-erhu-01.mp3` | solo (proposed) | One instrument, simple melody | pending |
| `flow-solo-lute-01.mp3` | solo (proposed) | One instrument, simple melody | pending |
| `flow-solo-harp-01.mp3` | solo (proposed) | One instrument, simple melody | pending |
| `flow-solo-guzheng-01.mp3` | solo (proposed) | One instrument, simple melody | pending |

The user said on 2026-11-29 that the Flow Music tracks "are good".
