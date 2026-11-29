# Music Direction — Paradox-style Dynamic Soundtrack

> **Status**: Draft v0.1 (2026-11-28) — proposal for review, not a GDD.
> **Relates to**: system #38 Audio (`design/gdd/systems-index.md`, Full Vision / Polish, owner `audio-director`).
> **Scope**: music only. SFX, UI sounds and voice are out of scope for this document.
> **Why a separate doc**: the Audio GDD (#38) is designed late; this records the soundtrack
> direction and the generation workflow now, so test tracks have a target.

## 1. Intent

A long grand-strategy session (seasons are turns, map-centric UI) needs music that is
**calm, non-fatiguing and varied**, in the manner of Europa Universalis / Crusader Kings:

- Many standalone tracks, each with its own start and end (no loops), shuffled and cycled.
- Silence between tracks. Music is atmosphere, never a wall of sound.
- Condition-driven pools: war, calamity, tribulation and so on switch the pool, as the
  "at war" and "plague" playlists do in Paradox games.
- One consistent sonic identity: **acoustic Chinese chamber ensemble** (guqin, guzheng,
  xiao, dizi, erhu, pipa, frame drum, temple bells). No modern synths, no cinematic
  trailer brass hits, no choir, no vocals.

Reference tone for the baseline: `prototypes/audio/gemini/main-map-preview-01.mp3`
("Where the Mist Lingers", 68 BPM, D minor pentatonic) — accepted as "pretty good" by the
user on 2026-11-28.

## 2. Pools

| Pool | Trigger (proposed) | Palette / mood | Priority |
|---|---|---|---|
| `map_peace` | Default on the world map | Guqin, xiao, guzheng, soft erhu; 60-72 BPM; warm, contemplative. Also takes the **War Council sound without war** (pipa ostinato, low guqin drones, dizi, soft taiko; user liked `War Council at the Sect Gates`, 2026-11-29) | 0 |
| `map_peace_solo` (proposed) | Default on the world map, mixed into `map_peace` | One instrument, simple melody, little mixing: guqin, xiao, erhu, guzheng, plus lute and harp | 0 |
| `map_peace_medieval` (proposed) | Default on the world map, or for foreign / frontier regions | Gentle medieval-fantasy folk: lute, harp, flute, recorder, strings; nostalgic (user idea 2026-11-29) | 0 |
| `war` | Player's sect at war, or a battle/siege in progress | Low frame drum, muted taiko, pipa ostinato, dizi; 80-90 BPM; grave, not frantic | 20 |
| `calamity` | Plague, demonic incursion, qi disaster affecting the player's lands | Sparse guqin, temple bells, low breathy xiao, erhu drone; 48-56 BPM; uneasy, mournful | 30 |
| `tribulation` | A Heavenly Tribulation (Thiên Kiếp) in progress (system #22) | Gongs, thunder-like taiko, rising strings; builds over the track | 40 (interrupts) |
| `sect_<id>` | Player's sect or the viewed region's sect (CK3 "culture" analogue) | One instrument colour per major sect | 5 |
| `event_special` | Ascension, death, major story beats | Short one-off pieces | 50 (interrupts) |
| `menu` | Main menu / loading | Calm, short theme | n/a |

Seasons or cultivation realm may later bias pool weights (spring brighter, winter sparser)
without adding new pools.

## 3. Playback rules

1. **Highest-priority active pool wins.** If several conditions hold, the highest
   priority pool is chosen; ties are broken by weight.
2. **Do not cut a track mid-phrase.** When the pool changes, the current track finishes
   (or, if over 60 s remain, fades over 4 s), unless the new pool is flagged `interrupts`.
3. **Shuffle with memory.** No track repeats until at least `min_repeat_gap` (default 5)
   other tracks of the pool have played; a track from the previous pool is excluded for
   the first pick after a switch.
4. **Silence gap.** 4-12 s random silence between tracks (`gap_min` / `gap_max`).
5. **Track display.** Show the track title in a small toast and a "now playing" entry in
   the UI, as Paradox does; the title comes from the generator.
6. **Player controls.** Volume, skip, pause, and per-pool enable toggles in settings.
7. **Everything above is data.** Pools, triggers, weights and timings are read from
   config, never hardcoded in the director.

## 4. Data shape (proposal)

`assets/data/music_pools.json` — one entry per track; pools carry the conditions.

```json
{
  "pools": {
    "war": { "priority": 20, "interrupts": false, "condition": "player.sect_at_war", "min_repeat_gap": 3 },
    "map_peace": { "priority": 0, "condition": "always" }
  },
  "tracks": [
    {
      "id": "map_peace_01",
      "title": "Where the Mist Lingers",
      "file": "res://assets/audio/music/map_peace/map_peace_01.ogg",
      "pools": ["map_peace"],
      "weight": 1.0,
      "source": "gemini-lyria-3",
      "generated": "2026-11-28"
    }
  ]
}
```

Condition keys are read through the existing read-only query layer (proposed:
`GameQuery`); the music director never mutates game state. Conditions must stay free of
spatial/environment logic (project rules: no environment conditions, no spatial fight).

## 5. Style prompt kit (for generation)

All tracks use the same acoustic palette and avoid fatiguing peaks. Each pool then swaps
the mood sentence, tempo and instrument focus. Always end with:
`No modern synths, no cinematic trailer brass hits, no choir. Instrumental only, no vocals, no humming.`

- **Baseline (`map_peace`)**: see `prototypes/audio/gemini/main-map-preview-01.mp3` prompt in the
  session log; D minor pentatonic, 68 BPM.
- **War test**: grave sect-war council, low frame drum and muted taiko at 84 BPM, pipa
  ostinato, low guqin drones, firm dizi melody, low erhu in the middle, controlled dynamics.
- **Calamity test**: plague / qi calamity, sparse and mournful, long guqin notes with slow
  dissonant slides, temple bells with long decay, low breathy xiao, bowed erhu drone,
  heartbeat-like soft frame drum at 52 BPM, generous silence.

Generation settings: Gemini app, Create music, Vocals = Instrumental, Length = Short (~1:09)
for tests; Standard (longer) for final pieces once the pool sound is approved.

## 6. Asset pipeline

How tests are generated, step by step (both tools, automation notes, failure modes): `design/audio/music-generation-process.md`.
Test tracks live in `prototypes/audio/gemini/` and `prototypes/audio/flow/`; the index and verdicts are in `prototypes/audio/README.md`.

1. Generate and download the MP3 (Audio only).
2. Review in `prototypes/audio/` as `<pool>-test-NN.mp3`; approved tracks are renamed
   `<pool>_NN` and moved to `assets/audio/music/<pool>/`.
3. Normalise loudness to a common target (about -18 LUFS integrated) and trim silence;
   export OGG for shipping. ffmpeg is the proposed tool.
4. Register the track in `music_pools.json` with its generated title.
5. Keep a source log (prompt, date, settings) next to the files for provenance.

## 7. Size and budget

- First full set (proposed): about 12 `map_peace`, 6 `war`, 4 `calamity`, 2 `tribulation`,
  6 `sect_*`, a few `event_special` and one `menu`; about 30 tracks, roughly 35 minutes at Short length.
- Cost on the user's plan (Google AI Ultra 20x): the usage meter read 1% after the first
  Short track and still 1% after three Short tracks in total (2026-11-28), so a Short track
  costs well under 1%. Weekly limit was 0% used. Re-measure on Standard-length tracks.
- Variation comes from prompt changes (tempo, lead instrument, mood), not from rerolling
  an identical prompt.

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

## 9. Open questions

1. Final shipping format and loudness target (OGG, -18 LUFS proposed).
2. Whether sect themes are per sect (50) or per sect family.
3. Whether seasons or realms bias pool weights in v1.
4. Should `calamity` be one pool for all disasters or split (plague vs demonic incursion)?
5. Hook points: which events the Event Engine exposes as music conditions.
6. Medieval-fantasy palette inside an East Asian xianxia game: global default, foreign / frontier regions only, or a separate
   playlist the player can toggle? (Not decided; user asked for it as a mood reference, 2026-11-29.)
7. Solo-instrument pieces: share the `map_peace` pool, or play as a quiet pool of their own?
8. Tool choice: Flow Music gives about 3-minute tracks and 5 credits each from a separate 30,000-credit monthly pool;
   the Gemini app gives about 1 minute. Likely Flow Music for the real set.

## 10. Test results

| Test | File | Verdict |
|---|---|---|
| Baseline `map_peace` | `prototypes/audio/gemini/main-map-preview-01.mp3` ("Where the Mist Lingers", 1:09) | Accepted by user ("pretty good") |
| `map_peace` 02, dawn / guzheng lead, 64 BPM G major pent. | `prototypes/audio/gemini/main-map-preview-02.mp3` ("Where the Mist Clears", 0:59) | Generated 2026-11-29; awaiting user listen |
| `map_peace` 03, autumn rain / erhu lead, 60 BPM A minor pent. | `prototypes/audio/gemini/main-map-preview-03.mp3` ("Rain Against the Bamboo", 1:03) | Generated 2026-11-29; awaiting user listen |
| `map_peace` 04, winter snow / guqin + xiao, 58 BPM D major pent. | `prototypes/audio/gemini/main-map-preview-04.mp3` ("Valley of Lingering Snow", 1:04) | Generated 2026-11-29; awaiting user listen |
| `map_peace` 05, spring river / dizi + pipa, 72 BPM E minor pent. | `prototypes/audio/gemini/main-map-preview-05.mp3` ("Beneath the Green Hills", 1:06) | Generated 2026-11-29; awaiting user listen |
| `map_peace` 06, moonlit courtyard / guqin + erhu, 62 BPM C minor pent. | `prototypes/audio/gemini/main-map-preview-06.mp3` ("Moonlight in the Courtyard", 1:02) | Generated 2026-11-29; awaiting user listen |
| `war` test | `prototypes/audio/gemini/war-test-01.mp3` ("Before the First Banner", 1:00) | Generated 2026-11-28; awaiting user listen |
| `calamity` test | `prototypes/audio/gemini/calamity-test-01.mp3` ("The Ninth Bell", 1:03) | Generated 2026-11-28; awaiting user listen |
| `map_peace` (Flow Music, same prompt as 01) | `prototypes/audio/flow/flow-main-map-01.mp3` ("Misty Peaks & Golden Hour", 2:48) | Generated 2026-11-29; awaiting comparison vs 01 |
| `war` (Flow Music, same prompt) | `prototypes/audio/flow/flow-war-test-01.mp3` ("War Council at the Sect Gates", 3:00) | Generated 2026-11-29; awaiting comparison vs `war-test-01` |
| `calamity` (Flow Music, same prompt) | `prototypes/audio/flow/flow-calamity-test-01.mp3` ("Qi Calamity (Plague Motif)", 2:54) | Generated 2026-11-29; awaiting comparison vs `calamity-test-01` |

Flow Music findings (2026-11-29): same prompts yield about 3-minute tracks (Gemini Short is about 1 minute); 5 credits per
generation from a separate 30,000-credit monthly pool; MP3, WAV, M4A and stem downloads available. Quality comparison pending
the user's listen. Source details: `prototypes/audio/SOURCE-LOG.md`.

User feedback 2026-11-29: the Flow Music tracks are good; `War Council at the Sect Gates` is the favourite and should also serve
as main-map music without war.

Batch 2 (Flow Music, 2026-11-29, 13 tracks, all awaiting the user's listen; titles, prompts and sizes in `prototypes/audio/SOURCE-LOG.md`):

| Group | Files | Idea |
|---|---|---|
| Council, no war (3) | `flow-council-01..03.mp3` | War Council palette, calm: gates, first light, lantern-lit night |
| Medieval fantasy (4) | `flow-medieval-01..04.mp3` | Lute/flute/harp countryside; harp and cello evening; recorder and fiddle roadside; string quartet |
| Solo instrument (6) | `flow-solo-guqin-01`, `-xiao-01`, `-erhu-01`, `-lute-01`, `-harp-01`, `-guzheng-01` | One instrument, simple melody, no accompaniment |
