# Music generation process (AI music tests)

> **Status**: Draft v0.1 (2026-11-29). Records how the test tracks in `prototypes/audio/` were made, what worked,
> what failed and what each step costs, so the process can be repeated or improved at the review pass.
> **Related**: `design/audio/music-direction.md` (direction and pools), `prototypes/audio/SOURCE-LOG.md` (per-track
> prompts and costs), `prototypes/audio/README.md` (index and verdicts).

## 1. Summary

| Route | Where | Output | Per track | Cost basis |
|---|---|---|---|---|
| **Flow Music** (preferred) | `https://www.flowmusic.app/` | 2 to 3 minute instrumental, MP3 / WAV / M4A / stems | 20 to 40 s | 5 credits from a separate monthly pool |
| **Gemini app** | `https://gemini.google.com/app`, Create music | about 1 minute (Short) | 40 to 60 s | General Gemini usage meter, well under 1% each |

Both run on Google's Lyria music models, both need a signed-in Google account with a suitable plan (here: Google AI Ultra 20x,
which includes the Flow Music Member plan). Generation is not deterministic and no seed control was seen, so the same prompt
gives a different track each time. Keep the files you like.

## 2. Procedure A: Flow Music

1. Open `https://www.flowmusic.app/session` (signed in with Google). A fresh session per track keeps results separate.
2. Check Chat settings once: Instrument model is **Lyria 3.5**; Ghostwriter and Producer stay on **Standard**.
3. Type the prompt into the composer (`Let's create...`) and send. The Producer starts generating a song immediately.
   It rewrites the prompt into its own shorter style description, picks a title and offers follow-up chips
   (for example "Deepen the guqin drones"). Instrumental is driven by the prompt text ("Instrumental only, no vocals").
4. Wait 20 to 40 s. The song appears in the session and in the library (`/library/my-songs`, newest first, with its duration).
5. Open the song's options menu (`...`), then **Download**, then **MP3** (also offered: WAV, M4A, stems, video).
   Downloads are free. Credits are charged on generation only.
6. The generation cost shows under Account settings (`/settings`), Usage: -5 per song. The balance is in the account menu.

Facts observed: 5 credits per generation; 16 generations can run at once on the Member plan; extra credits cost $3 per 500;
the monthly allowance for the Member plan is 30,000 credits plus small bonuses and 30 free daily credits.

## 3. Procedure B: Gemini app

1. Open `https://gemini.google.com/app` in a new chat.
2. **Upload & tools**, then **More tools**, then **Create music**. Three chips appear: Length, Vocals, Genre.
3. Vocals: **Instrumental**. Length: **Short** (about 1 minute); Standard is longer and not yet tried.
4. Paste the prompt and send. "Generating your track" appears for 40 to 60 s (once about 2 minutes).
5. **Download track**, then **Audio only (MP3 track)**. The file is named after the track title Gemini chose.
6. Quota: `https://gemini.google.com/usage` shows a whole-percent meter for the 5-hour window and a weekly limit.

### Failure modes seen (3 of 11 attempts) and what fixed them

| Message from Gemini | Cause | Fix |
|---|---|---|
| "the music generation tool isn't available for this turn" | Transient | Retry in a fresh chat |
| "Something went wrong while generating your track... try slightly rephrasing" | Generic failure | Reword slightly; it then worked |
| "I had to hit the pause button on that one... steering clear of political, religious, or potentially sensitive topics" | False positive from the safety filter on a winter-snow prompt; the exact trigger is unknown | Reword (several changes at once, including "grand-strategy soundtrack" to "strategy-game background music", "serene" to "peaceful", "falling snow" to "snowflakes"). It then worked |

Failed attempts did not visibly move the usage meter.

## 4. Prompt anatomy (what the prompts share)

1. Opening line: genre plus situation and mood ("Traditional East Asian xianxia grand-strategy soundtrack, a lantern-lit night council...").
2. Ensemble with roles: lead instrument, supporting instruments, rhythm (very soft frame drum, muted woodblock).
3. Tempo and key ("68 BPM, D minor pentatonic").
4. Space ("natural acoustic hall reverb").
5. Dynamics intent ("even dynamics with generous breathing room so it works as a non-fatiguing background map theme").
6. Exclusions ("No modern synths, no cinematic trailer brass hits, no choir").
7. Closing line: "Instrumental only, no vocals, no humming."

Solo template: "A solo <instrument> only, no other instruments. A simple, <character> melody with long sustained notes and silence
between phrases, close and intimate recording with <room>. <BPM>, <key>, gentle enough for hours of background listening.
No layering, no accompaniment, no modern synths. Instrumental only, no vocals, no humming."

Rules learned:
- Do not name an artist, song or anime in a prompt (safety filters and licensing risk). Describe the style instead.
- Keep tempo and key explicit; vary them between tracks to avoid sameness.
- Each retry that rewords a prompt is logged in `SOURCE-LOG.md` (the exact text that worked).

## 5. Driving the sites from an agent (T3 Code preview browser)

The tracks were made by an agent driving the **T3 Code preview browser**. Notes for repeating that:

- **Sign-in**: the preview browser has its own profile, not the user's Chrome. The user signs in to Google once
  (Gemini, then Flow Music). The login persisted across tabs and the next day. Credentials stay with the user.
- **Opening pages**: in the Antigravity session the `preview_open` tool is not exposed. Use the documented ACP fallback from the shell:
  `'{"url":"https://www.flowmusic.app/session"}' | & $env:T3_ACP_MCP_CALL preview_open -`. Each open creates a new tab id
  (check `preview_status`); close the tab when done.
- **Page scripting** (`preview_evaluate`): each call times out at about 15 s. Typical per-track call fits that.
  - React inputs: set the textarea value with the native setter, then dispatch an `input` event.
  - Flow Music menus: plain `.click()` is not enough; dispatch `pointerdown, mousedown, pointerup, mouseup, click`.
  - Gemini menus worked with plain `.click()`.
  - Clicking the sidebar `a[href="/session"]` link navigates inside the app, so one script call can start a new session and submit.
  - Navigating away right after submitting does not cancel generation. Tracks appear later in the library.
- **Matching tracks to prompts**: the library lists newest first, so submission order maps to titles. Verify with the description text
  and the durations.
- **Downloads**: `preview_status` lists them a few seconds late. Files land under
  `%USERPROFILE%\.t3\userdata\server-browser\downloads\<hash>\<guid>` with **no extension**. Copy each into the repo with its final
  name, then check the byte size against the reported size and the `ID3` header (valid MP3).
- **Progress checks**: `preview_wait_for` with the selector `button[aria-label="Download track"]` works for Gemini; poll the
  library for Flow Music.

### Dead ends (do not repeat)

- **Playwright MCP with `--extension`**: the T3 Antigravity session loaded only the `t3-code` MCP server (it ignores
  `~/.gemini/config/mcp_config.json`). Running the Playwright MCP by hand opened the connect page, but the extension never connected
  and the user saw no Chrome window. A screen capture from the shell failed with "handle is invalid", so that shell has no
  interactive desktop. Outside the repo these remain and can be removed: a `playwright` MCP entry in `~/.claude.json` and
  `~/.claude_account2/.claude.json`, a copied `mcp_config.json` in the Antigravity ACP app-data directory.
- Two Playwright extension tokens were pasted into the chat during that attempt. Treat them as exposed and rotate them at the
  extension's manage page. No token is stored in the repo.

## 6. File handling

- Folders: `prototypes/audio/gemini/` and `prototypes/audio/flow/`. `.gdignore` stops Godot importing them.
- Names: Gemini `main-map-preview-NN`, `war-test-NN`, `calamity-test-NN`; Flow `flow-<pool or idea>-NN`, `flow-solo-<instrument>-NN`.
- After every download: copy, rename, verify size and `ID3`, then add a row and the exact prompt to `SOURCE-LOG.md`.
- Approved tracks move later to `assets/audio/music/<pool>/` and into `music_pools.json` (direction doc, sections 4 and 6).
- Final masters should come from Flow Music as WAV (not yet downloaded). `ffmpeg` is not installed on this machine, so
  loudness normalisation and OGG export need it installed first.

## 7. Quota and cost observed (2026-11-28 / 2026-11-29)

| Item | Result |
|---|---|
| Gemini app | 8 tracks from 11 attempts; usage meter stayed at 1% (5-hour window) and 0% (weekly) |
| Flow Music | 16 tracks, 5 credits each = 80 credits; balance 30,530 at the first check, 30,480 after the second batch (30 free daily credits added in between) |
| Time | Flow batch of 13 tracks: about 6 minutes from first submit to last download (13 submit calls, 4 download calls), plus logging |

## 8. Privacy and licensing pointers

- Flow Music account setting "Help improve Google Flow Music" was **On** (content may be used to improve the service). Not changed.
- Licensing, disclosure (SynthID, Steam AI disclosure, copyright caveats): `design/audio/music-direction.md`, section 8.

## 9. Checklist for the next batch

1. Decide the prompts (use section 4) and the pool and file names.
2. Generate in Flow Music (section 2); use Gemini only for quick 1-minute previews.
3. Match titles to prompts, download MP3, copy and verify, log prompts and costs.
4. Update the verdict tables in `prototypes/audio/README.md` and `design/audio/music-direction.md` after listening.

## 10. Open items for the review pass

- Listening review and verdicts (keep, maybe, drop) for all 24 tracks; vocals check on the Flow tracks.
- Finalise the prompt template and the music style (which palette is the default; whether medieval and solo pools are used).
- Try Gemini Standard length and Flow Music WAV and stems for the final set.
- Install `ffmpeg` and decide the loudness target.
