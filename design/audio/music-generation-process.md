# Music generation process (AI music production)

> **Status**: v1.0 (2026-12-06). Documents the finalized **Flow Music Direct Compose** workflow, prompt anatomy, browser automation caveats, `ffmpeg` normalization (`tools/audio/install_audio.py`), and observed quotas across Batches 1–8.
> **Related**: `design/audio/music-direction.md` (approved direction, pools, and hit-rate results), `prototypes/audio/SOURCE-LOG.md` (per-track prompts and costs), `prototypes/audio/review/data/verdicts.json` (listening verdicts), `assets/audio/README.md` (drop-in folder guide).

## 1. Summary

| Route | Where | Output | Per track | Cost basis | Role |
|---|---|---|---|---|---|
| **Flow Music — Direct Compose** (**preferred**) | `https://www.flowmusic.app/` (Direct Compose panel) | 2:30–3:05 track, MP3 / WAV / M4A / stems | 20–40 s | 5 credits from separate 30,000+ monthly pool | **Production workflow** (Batches 4–8; 80–100% keep rate on validated recipes) |
| **Flow Music — Producer chat** (superseded) | `https://www.flowmusic.app/session` (`Let's create...`) | 2:30–3:00 track | 20–40 s | 5 credits | Legacy (Batches 1–3); Producer rewrote & flattened long prompts (24% keep rate) |
| **Gemini app** (legacy previews) | `https://gemini.google.com/app`, Create music | ~1:00 track (Short) | 40–60 s | General Gemini usage meter (<1% each) | Quick 1-minute previews only (Batch 1) |

All routes run on Google's Lyria music models and require a signed-in Google account with a suitable plan (here: Google AI Ultra 20x, which includes the Flow Music Member plan). Generation is non-deterministic with no exposed seed control; keep every file you approve.

## 2. Procedure A: Flow Music Direct Compose (preferred)

Direct Compose bypasses the Producer chat rewriter so your exact 45–55 word musical-craft prompt reaches **Lyria 3.5** verbatim, with native instrumental switching and deterministic user-set track titles.

1. Open `https://www.flowmusic.app/` (signed in with Google; Member badge visible in the sidebar) and open the **Direct Compose** panel.
2. Verify **Model: Lyria 3.5** is selected.
3. Set **`Toggle instrumental mode`**:
   - **ON** (default) for pure instrumental tracks (Symphonic Hybrid `C01–C10`, Guofeng Symphonic Rock `D01–D08`).
   - **OFF** only for intentional **wordless epic choir** tracks (`D09–D10`): place **bracket-only section tags** (e.g., `[Intro]`, `[Verse]`, `[Chorus]`, `[Outro]`) in the Lyrics box with no spoken words, and end `Sound description` with `Strictly no spoken lyrics, wordless vocalise only.`
4. Paste the 45–55 word prompt into the **`Sound description`** textarea.
5. Expand **`Details` -> `Add title (optional)`** and enter an explicit title (e.g., `C01 Beyond the Starry Sea`). Explicit titles make matching library rows to prompts deterministic.
6. Submit generation. Up to 16 generations can run concurrently on the Member plan; navigating or starting the next track does not cancel in-flight jobs.
7. Wait ~20–40 s, open the library (`/library/my-songs`, newest first), open each track's options menu (`...`) -> **Download** -> **MP3** (WAV, M4A, stems, and video are also free to download; credits are charged on generation only).
8. Check credit usage under Account settings (`/settings` -> Usage: `-5` per song) or the account menu.

Facts observed: 5 credits per generation; up to 16 concurrent jobs on Member plan; extra credits cost $3 per 500; monthly allowance is 30,000 credits plus bonuses and 30 free daily credits.

### Why Direct Compose replaced Producer chat

In Batches 1–3, the Producer chat (`Let's create...` on `/session`) rewrote prompts into its own shorter, generic style descriptions, stripping structural arcs and instrument separation and driving instrumental mode solely via prompt text. Switching to Direct Compose (Batches 4–8) preserved prompt craft verbatim, added the native `Toggle instrumental mode` switch and explicit `Details -> Add title (optional)`, and enabled the jump from 24% keep (Batches 1–3) to 100% (`C01–C10`) and 80% (`D01–D10`).

## 3. Procedure B: Gemini app (legacy / quick previews)

1. Open `https://gemini.google.com/app` in a new chat.
2. **Upload & tools** -> **More tools** -> **Create music**. Three chips appear: Length, Vocals, Genre.
3. Set Vocals = **Instrumental**, Length = **Short** (~1 minute; Standard was never needed once Flow Music delivered ~3-minute tracks).
4. Paste the prompt and send (~40–60 s generation).
5. **Download track** -> **Audio only (MP3 track)**.
6. Quota: `https://gemini.google.com/usage` (5-hour window and weekly limit).

### Gemini failure modes seen (3 of 11 attempts in Batch 1)

| Message from Gemini | Cause | Fix |
|---|---|---|
| "the music generation tool isn't available for this turn" | Transient | Retry in a fresh chat |
| "Something went wrong while generating your track... try slightly rephrasing" | Generic failure | Reword slightly and retry |
| "I had to hit the pause button on that one... steering clear of political, religious, or potentially sensitive topics" | False positive from safety filter on winter-snow prompt | Reword wording ("grand-strategy soundtrack" -> "strategy-game background music", etc.) |

Failed attempts did not visibly move the usage meter.

## 4. Prompt anatomy (45–55 word musical-craft standard)

Validated across Batches 4–8 (replacing the v0.1 `"even dynamics / non-fatiguing background music / no modern synths, no brass, no choir"` boilerplate, which flattened tracks and leaked excluded instruments):

1. **Genre & sonic world:** Commit to one cohesive aesthetic (`Widescreen modern Chinese xianxia symphonic hybrid film score` or `Epic modern Chinese guofeng symphonic rock instrumental anthem`).
2. **Tempo & key/modulation:** Explicit BPM and key, plus optional chorus modulation (`88 BPM, D minor rising to F major`, `132 BPM, E minor lifting to F-sharp minor in the final chorus`).
3. **Opening texture -> dynamic arc:** Define how the track enters and where it peaks (`Opens with ethereal shimmering ambient synth pad, delicate piano, and airy xiao flute, then swells into...` or `Opens cold and intimate with solo piano and guzheng, then erupts into an explosive, defiant chorus of...`).
4. **Ensemble & spotlight lead roles:** Name the rhythm/harmonic bed (lush orchestral strings, warm French horns/low brass, subtle sub-bass, or distorted electric guitar power chords & punchy rock drums) and the lead soloists carrying the singable melody (`soaring erhu`, `dizi`, `xiao`, `xun`, `guzheng`, `pipa`, `lead guitar`).
5. **Emotional tone & mix clarity closer:** 3–5 evocative words (`Vast, wondrous, timeless cosmic scale.` or `Unyielding, transcendent, blockbuster clarity.`).
6. **Optional wordless choir tail (only when `Toggle instrumental mode` is OFF):** `Strictly no spoken lyrics, wordless vocalise only.` (paired with bracket-only section tags in Lyrics).

Full templates for both winning recipes live in `design/audio/music-direction.md`, Section 5.

**Rules learned:**
- **Positive craft only:** describe what *is* in the arrangement; skip long negative-exclusion lists and `"non-fatiguing background"` boilerplate.
- **One cohesive sonic world per prompt:** never mix felt-piano indie-RPG (`A12`) with martial-opera wooden clappers and dramatic dead-stop pauses (`A11`) — Batch 5 proved that clash drags keep rate down to 30%.
- **Zero named IP, composers, shows, or artists:** avoids safety filters and IP/resemblance risk.
- **Vary tempo, key, modulation, and lead pairings** across tracks in a batch so pools feel distinct.
- **Log every submitted prompt verbatim** in `prototypes/audio/SOURCE-LOG.md`.

## 5. Driving the sites from an agent (T3 Code preview browser)

Tracks were generated by an agent driving the **T3 Code preview browser** (`preview_*` tools). Notes for repeating this cleanly:

- **Sign-in:** The preview browser has its own persistent profile. The user signs in to Google once (Flow Music); credentials stay with the user and persist across tabs and days.
- **Opening pages:** If `preview_open` is not directly exposed, use the ACP fallback from PowerShell:
  `'{"url":"https://www.flowmusic.app/"}' | & $env:T3_ACP_MCP_CALL preview_open -`.
  Check `preview_status` for the active `tabId`; close the tab only *after* copying downloads.
- **Page scripting (`preview_evaluate`):** Each call times out at ~15 s.
  - **React inputs:** Set `<textarea>` / `<input>` values using the native prototype setter (`HTMLTextAreaElement.prototype` / `HTMLInputElement.prototype`), then dispatch `new Event('input', { bubbles: true })`.
  - **Flow Music controls & menus:** Plain `.click()` is often ignored by Radix/React menus; dispatch the full sequence `pointerdown, mousedown, pointerup, mouseup, click`.
  - **Direct Compose fields:** Locate `Toggle instrumental mode` button/switch, the `Sound description` textarea, and expand `Details` -> `Add title (optional)` input before clicking submit.
  - Navigating or submitting the next track does not cancel an in-flight generation; tracks appear in `/library/my-songs` (newest first).
- **Matching tracks to prompts:** With `Details -> Add title (optional)` set on every Direct Compose submission, titles match 1:1 with prompts. Still verify durations and file sizes.
- **CRITICAL — Download eviction & cleanup caveats:**
  1. **`preview_status` keeps only the 20 most recent downloads.** On large batches (e.g., 24 tracks in Batch 4), download and copy in chunks of **<= 10–15 tracks** so earlier entries are not evicted from `preview_status` before you record their temp paths.
  2. **`t3_preview_close` deletes the temporary download directory** (`%USERPROFILE%\.t3\userdata\server-browser\downloads\<hash>\`). **Always copy downloaded MP3s into `prototypes/audio/flow/` and verify byte sizes + `ID3` headers BEFORE calling `t3_preview_close`.**
  3. Downloaded files land in that temp directory with **no file extension** (GUID filenames). Map them via `preview_status` download metadata, copy to `<target>.mp3`, verify exact byte size and `ID3` magic bytes.

### Dead ends (do not repeat)

- **Playwright MCP with `--extension`:** The T3 Antigravity session does not connect to the Chrome extension bridge reliably and has no interactive desktop capture handle. Use the T3 Code `preview_*` browser instead.
- Two Playwright extension tokens pasted during that early attempt should be treated as exposed and rotated; no tokens are stored in the repo.

## 5b. Flow Music from T3 Code, end to end

Flow Music (`flowmusic.app`) is a separate site from Google Flow (`flow.google.com`, video/image) using the same Google account and included in the Google AI Ultra Member plan.

### One-time access (needs the user)

1. Open `https://www.flowmusic.app/` in the T3 preview browser (`preview_open`). Never print or log `T3_ACP_MCP_AUTHORIZATION`.
2. User clicks **Log in -> Continue with Google** in the Preview panel (agent never enters credentials).
3. Verify the sidebar shows the account name with a `MEMBER` badge.

### Working script recipes (run through `preview_evaluate`, under ~15 s per call)

```js
// Click helper: Flow Music Radix menus need the full pointer sequence; plain .click() is ignored.
const click = el => { const r = el.getBoundingClientRect();
  for (const t of ['pointerdown','mousedown','pointerup','mouseup','click'])
    el.dispatchEvent(new MouseEvent(t, {bubbles:true, cancelable:true, clientX:r.left+8, clientY:r.top+8, view:window})); };
const setVal = (el, val) => {
  const proto = el.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
  el.focus();
  Object.getOwnPropertyDescriptor(proto, 'value').set.call(el, val);
  el.dispatchEvent(new Event('input', {bubbles:true}));
};
const btn = label => [...document.querySelectorAll('button')].find(b => b.getAttribute('aria-label') === label);

// 1. Direct Compose: set Instrumental switch, Sound description, optional Title, then generate
// (Inspect aria-label / placeholder via preview_snapshot if UI labels shift)
//   - Toggle instrumental mode: button[aria-label="Toggle instrumental mode"] (check aria-pressed / data-state)
//   - Sound description: textarea for Sound description -> setVal(descTa, PROMPT)
//   - Details -> Add title (optional): expand Details, setVal(titleInput, TITLE)
//   - Submit generate button; wait ~3-4 s before next submission

// 2. List finished songs in library (newest first)
click(document.querySelector('a[href="/library/my-songs"]'));
[...new Set([...document.querySelectorAll('button')]
  .map(b => b.getAttribute('aria-label') || '').filter(l => /^More options for /.test(l)))];

// 3. Download one song as MP3 (menu also offers WAV, M4A, stems, video)
// Keep batches <= 10-15 downloads per drain so preview_status (20-item cap) never evicts paths.
click(btn('More options for ' + TITLE));
click([...document.querySelectorAll('[role=menuitem]')].find(e => /^Download/.test(e.innerText.trim())));
click([...document.querySelectorAll('[role=menuitem]')].find(e => e.innerText.trim() === 'MP3'));

// 4. Read the credit balance
click([...document.querySelectorAll('button')].find(e => /MEMBER/.test(e.innerText)));
[...document.querySelectorAll('[role=menuitem]')].map(e => e.innerText.trim()).find(t => /credits/.test(t));
```

After downloads complete, read `preview_status`, copy all GUID files into `prototypes/audio/flow/<filename>.mp3`, verify byte counts and `ID3` headers, and **only then** call `t3_preview_close`.

## 6. File handling, normalization & installation

- **Prototype staging:** `prototypes/audio/flow/` and `prototypes/audio/gemini/` (`.gdignore` keeps Godot from importing prototypes).
- **Naming conventions:** Batch prefixes in prototypes (e.g., `flow-symphonic-c01.mp3`, `flow-rock-d01.mp3`), converted to clean snake_case shipping names in `assets/audio/music/<pool>/<track_id>.ogg` (e.g., `beyond_the_starry_sea.ogg`).
- **`ffmpeg` is installed** and wrapped by **`tools/audio/install_audio.py`** (pure Python stdlib under `python -I`).
- **Shipping loudness & codec (decided):** **`-18 LUFS` integrated**, **`-1.5 dBTP` true peak**, `LRA=11`, encoded to **OGG Vorbis** (`-c:a libvorbis -q:a 5`) via `ffmpeg`'s `loudnorm` filter.
- **Commands:**
  ```powershell
  # Check live coverage across all Music, Ambience, SFX, and UI slots
  python -I tools/audio/install_audio.py status

  # Normalize and install a single track or folder into a configured pool
  python -I tools/audio/install_audio.py install --kind music --target map_peace --src prototypes\audio\flow\flow-symphonic-c01.mp3

  # Or bulk-install from a structured staging folder mirroring assets/audio/
  python -I tools/audio/install_audio.py install --src path\to\staged_audio
  ```
- **Runtime config:** Register track metadata (`id`, `title`, `file`, `pools`, `weight`, `source`, `generated`) in **`assets/data/audio_config.json`** (replacing the early `music_pools.json` proposal). Any drop-in file in `assets/audio/music/<pool>/` is also auto-discovered by `AudioCatalog`.

## 7. Quota and cost observed (Batches 1–8)

| Period / Route | Tracks generated | Credit / quota impact | Notes |
|---|---:|---|---|
| **Batches 1–3 — Gemini app** (2026-11-28/29) | 8 delivered (11 attempts) | Stayed at 1% (5-hour) / 0% (weekly) | ~1-minute Short clips |
| **Batches 1–3 — Flow Music Producer chat** (2026-11-29/30) | 22 tracks | `110` gross credits (`30,530 -> 30,510` across days with +30 daily bonuses) | 24% combined keep rate across Batches 1–3 (7/29 rated) |
| **Batches 4–8 — Flow Music Direct Compose** (2026-12-05/06) | **64 tracks** (24 + 10 + 10 + 10 + 10) | `320` gross credits; observed balance **`30,535 -> 30,310`** (net `-225` after daily bonuses) | Yield jumped: Batch 4 (33%) -> Batch 7 Symphonic Hybrid (**100%**, 10/10) -> Batch 8 Guofeng Symphonic Rock (**80%**, 8/10) |
| **Installed soundtrack total** | **94 generated (85 rated)** | **37 keeps installed** | Normalized to `-18 LUFS` `.ogg` across 8/9 pools (`assets/data/audio_config.json`) |

Throughput: a 10-track Direct Compose batch takes ~5–7 minutes end-to-end (submission, waiting ~30–40 s for completion, downloading, copying before closing the tab, and logging).

## 8. Privacy and licensing pointers

- Flow Music account setting "Help improve Google Flow Music" was **On** (content may be used to improve the service). Not changed.
- Full licensing, SynthID watermark, Steam AI Content Survey disclosure, and copyright notes: `design/audio/music-direction.md`, Section 8.

## 9. Checklist for the next batch

1. Draft 45–55 word prompts using Recipe 1 (Symphonic Hybrid) or Recipe 2 (Guofeng Symphonic Rock) in `design/audio/music-direction.md`, Section 5. Vary BPM, key, modulation, and soloist pairings.
2. Generate in **Flow Music Direct Compose** (`Lyria 3.5`, native `Toggle instrumental mode`, explicit `Details -> Add title (optional)`).
3. Download MP3s in chunks of <= 10–15 (`preview_status` 20-download cap). **Copy all files to `prototypes/audio/flow/` and verify byte sizes + `ID3` headers BEFORE calling `t3_preview_close`.**
4. Log exact prompts, titles, durations, sizes, and credit balance in `prototypes/audio/SOURCE-LOG.md`.
5. Register new tracks in `prototypes/audio/review/` and rate them via `prototypes/audio/review/start-review.cmd` (`verdicts.json`).
6. Normalize and install keeps (`-18 LUFS` `.ogg`) via `python -I tools/audio/install_audio.py install ...`, update `assets/data/audio_config.json`, and confirm with `python -I tools/audio/install_audio.py status`.

## 10. Status & remaining pipeline items

### Completed (since v0.1)
- `ffmpeg` installed and integrated into `tools/audio/install_audio.py` (`-18 LUFS` integrated / `-1.5 dBTP` `.ogg` libvorbis `-q:a 5`).
- Direct Compose workflow, 45–55 word prompt recipes, and dual-layer aesthetic (Symphonic Hybrid + Guofeng Symphonic Rock) finalized.
- 37 approved tracks installed across 8 of 9 music pools and registered in `assets/data/audio_config.json`.

### Remaining optional / future work
- **Lossless mastering pass (optional):** Re-download WAV masters (or stems) from Flow Music `/library/my-songs` for the 37 keeps if a future mastering pass is desired.
- **Unrated Batch 6 tracks:** 8 pure-wuxia tracks (`W02, W03, W05–W10`) remain parked in `prototypes/audio/flow/` if additional acoustic wuxia cues are ever wanted.
- **Empty pools & non-music audio:** Populate `sect_theme` (`assets/audio/music/sects/<sect_key>/`), Ambience (`map_default`), Gameplay SFX (23 cues), and UI feedback (9 cues).
