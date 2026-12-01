# Music Review Studio

Local page for listening to, scoring and judging the AI music candidates in `prototypes/audio/`.

## Run

```
python -I prototypes/audio/review/serve.py        # then open http://127.0.0.1:8765/review/
```

Standard-library Python only. It serves `prototypes/audio/` (mp3s with Range support) and saves your input to
`review/data/verdicts.json` (keep/maybe/drop, stars, energy feel, tags, pools, notes) and the in-browser audio
analysis to `review/data/analysis_v2.json`. Everything is also mirrored in the browser's localStorage.

## Files

- `index.html`: the page (list, waveform + loudness curve, measured numbers, verdict form, tempo/excitement scatter).
- `tracks.json`: one entry per mp3 (title, source, group, pool, prompted BPM/key, idea, optional `seed` verdict).
  Add a line here for every new track.
- `serve.py`: the server.
- `data/scores.json` (optional): AI judge scores, `{"<track id>": {"audiobox_enjoyment": 7.1, "gemini_hook": 6}}`.
  Any numeric keys are shown in the "AI judges" panel.

## Numbers (all computed in the browser from the decoded audio)

Level, peak, dynamic variation, note density, brightness (spectral centroid) and length are direct measurements.
Tempo is a rough autocorrelation estimate and often lands on half or double time. The **excitement index** is a hand-made
guess (not validated). Rate each track's **energy feel**; the header shows how well the index matches your ear, and the
weights can be refitted from your ratings.

## Keys

Space play/pause, J/K previous/next, arrows seek 5 s, 1 keep, 2 maybe, 3 drop, 0 clear.

## Cover art

`prototypes/audio/art/<mp3 name>.jpg` (768 px, resized from the originals). Flow covers come from the public image URLs in the Flow library; Gemini covers are frames from the *Video (audio with cover art)* download of each chat. Missing art is simply hidden. The page looks for `art/<mp3 basename>.jpg`.

## AI judge scores

`data/scores.json` holds numeric scores per track id (`gemini_*`, `flow_*`; 1-10, repetitiveness and fatigue_risk are lower-is-better), `data/judge_notes.json` the one-line reason and weakness. Both were produced on 2026-12-01 through the websites, one fresh chat per track, same rubric:

- **Gemini web**: track uploaded to a new chat from the T3 preview browser (`tools/up.ps1` attaches the file; the page script sends the rubric and reads the JSON reply). 29 tracks, plus one repeat of War Council (overall 7 both times).
- **Flow Producer**: the rubric is sent to the Producer chat of each track's own session. 21 Flow tracks. It made the tracks, so expect generosity.

The prompt is in `SOURCE-LOG.md` terms: strict, calibrated, 1-10, game background music for a xianxia strategy game, JSON only.
