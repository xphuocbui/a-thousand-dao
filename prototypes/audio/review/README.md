# Music Review Studio

Local page for listening to, rating and comparing the AI music candidates in `prototypes/audio/`.

## Open the page

| How | Command |
|---|---|
| Double-click or run (Windows) | `prototypes/audio/review/start-review.cmd` |
| Any shell, from the repo root | `python -I prototypes/audio/review/serve.py --open` |
| Server only, no browser | `python -I prototypes/audio/review/serve.py` then open <http://127.0.0.1:8765/review/> |

Python 3 with the standard library is enough. Close the console window (or Ctrl+C) to stop it. If the port is already in use the
command says so and, with `--open`, just opens the page. A different port: `serve.py 9000 --open`.

Your ratings are saved by the server into `review/data/verdicts.json` (and mirrored in the browser). Commit that file when you want
the ratings in git. Keys: Space play/pause, J/K previous/next, arrows seek 5 s, 1 keep, 2 maybe, 3 drop, 0 clear.

## When new music is created (checklist)

1. **Save the mp3** as `prototypes/audio/flow/<name>-NN.mp3` or `prototypes/audio/gemini/<name>-NN.mp3`
   (names: `flow-<pool or idea>-NN`, see `design/audio/music-generation-process.md` section 6). Verify the size and the `ID3` header.
2. **Save the cover art** as `prototypes/audio/art/<same file name>.jpg`, about 768 px wide.
   Flow: the image URL is in the library (`https://storage.googleapis.com/producer-app-public/assets/<id>.jpg`).
   Gemini: use the chat's *Video (audio with cover art)* download and take one frame. A resize recipe is in the git history of this
   folder (Pillow, `thumbnail((768, 768))`, quality 86). A track without art simply shows no picture.
3. **Register it** with one object in `review/tracks.json`: `id` (unique, short), `file` (path under `prototypes/audio/`),
   `title`, `source` (`Flow` or `Gemini`), `group` (a heading in the list), `pool`, optional `bpm`, `key`, `length` (seconds) and
   `idea`. Copy a neighbouring entry.
4. **Log it** in `prototypes/audio/SOURCE-LOG.md` (exact prompt, title, length, cost), as before.
5. **Check what is missing**: `python -I prototypes/audio/review/serve.py --check` lists mp3 files that are not in
   `tracks.json`, entries without an mp3, tracks without art and tracks without judge scores.
6. **Open the page.** The audio analysis (level, tempo estimate, note density, waveform) runs automatically for new tracks and is
   cached in `review/data/analysis_v2.json`.
7. **Run the AI judges** (optional but useful, each is about 15 s per track):
   - **Gemini**: new chat at <https://gemini.google.com/app>, attach the mp3, send the rubric prompt, read the JSON reply. The agent
     recipe is in the section below.
   - **Flow Producer** (Flow tracks only): open the track's session in Flow Music and send the same rubric to the Producer chat.
     The Producer chat costs no credits.
   Put the numbers into `review/data/scores.json` under the track id as `gemini_<metric>` / `flow_<metric>` (metrics: energy, hook,
   production_quality, arrangement_variety, repetitiveness, mood_fit, fatigue_risk, mass_appeal, overall) and the one-line reason
   and weakness into `review/data/judge_notes.json` (`notes.<id>.gemini` / `.flow`).
8. **Rate it yourself**, then commit `tracks.json`, the mp3, the art, the data files and `SOURCE-LOG.md` together.

## Files

- `index.html`: the page (list, waveform and loudness curve, measured numbers, verdict form, scatter plot, AI judge panel).
- `tracks.json`: one entry per mp3. `serve.py`: the server (also `--check`). `start-review.cmd`: launcher.
- `tools/up.ps1`: attaches local mp3 files to Gemini chats in the T3 preview browser (used by the agent for step 7).
- `data/`: `verdicts.json` (yours), `scores.json` and `judge_notes.json` (AI judges), `analysis_v2.json` (measured numbers).
- Cover art: `prototypes/audio/art/`.

## Numbers

Level, peak, dynamic variation, note density, brightness (spectral centroid) and length are direct measurements. Tempo is a rough
autocorrelation estimate and often lands on half or double time. The **excitement index** is a hand-made guess (not validated).
Rate each track's **energy feel** and your **score**: click the stars (left half of a star = half a star) or type a score from 0 to 10 in 0.1 steps; the two stay in sync (5 stars = 10). The header shows how well the index and each AI judge agree with you.

## AI judge scores

Scores are 1 to 10; `repetitiveness` and `fatigue_risk` are lower-is-better. First run: 2026-12-01, 29 Gemini scores and 21 Flow
Producer scores, one fresh chat per track, same rubric (strict and calibrated, background music for a xianxia grand-strategy game,
JSON only). Observed: both judges agree on energy (r = 0.91) and only moderately on overall (r = 0.53); Flow Producer is generous to
its own xianxia tracks and harsh on the medieval ones; a repeat of one track gave the same overall score.

Agent recipe (T3 preview browser, one chat per track): in the Gemini tab click `a[href="/app"]` for a new chat, open the
*Upload & tools* menu and click *Upload files*, attach the file with `tools/up.ps1 <tabId> <path relative to prototypes/audio>`
(`preview_act` upload to `input[type="file"] >> nth=1`), insert the rubric into the editor, click *Send message*, and parse the JSON
from the last `message-content`. Results can be collected in `localStorage` of the Gemini tab and read back in one call. Three tabs in
parallel work; the browser serialises them, so expect about 25 s per track overall.
