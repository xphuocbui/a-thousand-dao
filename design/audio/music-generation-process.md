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

## 5b. Flow Music from T3 Code, end to end

Flow Music is a separate site from Google Flow (`flow.google.com`, the video and image tool, which links to it from its top bar).
It uses the same Google account. The Member plan came with the Google AI Ultra subscription; no separate purchase was made.

### One-time access (needs the user)

1. **Open the site in the T3 preview browser** (agent, from the shell, because `preview_open` is not exposed as a tool here):
   `'{"url":"https://www.flowmusic.app/"}' | & $env:T3_ACP_MCP_CALL preview_open -`.
   The shell of a T3 Antigravity session has these variables: `T3_ACP_MCP_CALL` (the command), `T3_ACP_MCP_NODE`,
   `T3_ACP_MCP_ENTRYPOINT`, `T3_ACP_MCP_ENDPOINT` and `T3_ACP_MCP_AUTHORIZATION`. The last one is a bearer secret: never print or log it.
2. **The user signs in.** In the thread's Preview panel the user clicks Log in, chooses Continue with Google and approves.
   The agent must not enter credentials. A signed-out page shows "Welcome to the studio" with Log in and Sign up buttons.
3. **Verify.** When signed in, the sidebar bottom shows the account name with a `MEMBER` badge and the composer reads
   `Let's create...`. The login then persisted across tabs and days. If the landing page returns, ask the user to sign in again.

### Tools to use with the opened tab

The other preview tools are exposed as normal tools and take the `tabId` from `preview_status`: `preview_status`,
`preview_evaluate` (page scripts), `preview_wait_for`, `preview_snapshot`, and `t3_preview_close`. There is no exposed click tool,
so clicks are done with page scripts as below.

### Working script recipes (run through `preview_evaluate`, one call each, under about 15 s)

```js
// Click helper. Flow Music menus need the full pointer sequence; a plain .click() is ignored.
const click = el => { const r = el.getBoundingClientRect();
  for (const t of ['pointerdown','mousedown','pointerup','mouseup','click'])
    el.dispatchEvent(new MouseEvent(t, {bubbles:true, cancelable:true, clientX:r.left+8, clientY:r.top+8, view:window})); };
const btn = label => [...document.querySelectorAll('button')].find(b => b.getAttribute('aria-label') === label);

// 1. Start a new session inside the app (keeps the script context) and submit a prompt
click(document.querySelector('a[href="/session"]'));            // then wait ~2.5 s
const ta = document.querySelector('textarea');                   // placeholder "Let's create..."
ta.focus();
Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value').set.call(ta, PROMPT);
ta.dispatchEvent(new Event('input', {bubbles:true}));            // React needs the native setter plus an input event
click(btn('Send message'));                                      // the URL becomes /session/<id>; wait ~4 s, then move on

// 2. Later, list the finished songs (newest first) and their durations
click(document.querySelector('a[href="/library/my-songs"]'));
[...new Set([...document.querySelectorAll('button')]
  .map(b => b.getAttribute('aria-label') || '').filter(l => /^More options for /.test(l)))];

// 3. Download one song as MP3 (the menu also offers WAV, M4A, stems and video)
click(btn('More options for ' + TITLE));
click([...document.querySelectorAll('[role=menuitem]')].find(e => /^Download/.test(e.innerText.trim())));
click([...document.querySelectorAll('[role=menuitem]')].find(e => e.innerText.trim() === 'MP3'));  // wait ~1.5 s per item

// 4. Read the credit balance: open the account button, then read the menu item that contains "credits"
click([...document.querySelectorAll('button')].find(e => /MEMBER/.test(e.innerText)));
[...document.querySelectorAll('[role=menuitem]')].map(e => e.innerText.trim()).find(t => /credits/.test(t));
```

After the clicks, the file appears in the `preview_status` downloads list a few seconds later; copy it as described in section 6.
Three downloads fit in one script call (about 3 s each). The full 13-track batch used one submit call per track, then four
download calls.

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
5. Register the new tracks in the review page and rate them there: open it with `prototypes/audio/review/start-review.cmd`; the full checklist (mp3, cover art, `tracks.json`, `--check`, AI judges) is in `prototypes/audio/review/README.md`.

## 10. Open items for the review pass

- Listening review and verdicts (keep, maybe, drop) for all 24 tracks; vocals check on the Flow tracks.
- Finalise the prompt template and the music style (which palette is the default; whether medieval and solo pools are used).
- Try Gemini Standard length and Flow Music WAV and stems for the final set.
- Install `ffmpeg` and decide the loudness target.
