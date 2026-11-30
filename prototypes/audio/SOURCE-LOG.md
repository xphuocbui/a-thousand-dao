# Music source log — `prototypes/audio/`

Provenance record for AI-generated music tests (see `design/audio/music-direction.md`).
Folders: `gemini/` (Gemini app tracks) and `flow/` (Google Flow Music tracks). File names below are given without the folder.
How the tracks were made: `design/audio/music-generation-process.md`. Index and verdicts: `README.md`.
All tracks are **AI-generated** (Google Gemini app, Create music; the Lyria model family, exact
version is not shown in the UI) and carry Google's SynthID watermark. Do not strip it. Disclose
AI-generated music at release (Steam Content Survey, Google Terms of Service).

## Common settings

| Setting | Value |
|---|---|
| Tool | Gemini app, Upload & tools, More tools, Create music |
| Vocals | Instrumental |
| Length | Short |
| Download | Audio only (MP3) |
| Account plan | Google AI Ultra 20x |
| Status of every track | Test / candidate. Not approved, not in the game |

## Tracks

| File | Title (from Gemini) | Pool | Generated | Length | Size (bytes) | Tempo / key |
|---|---|---|---|---|---|---|
| `main-map-preview-01.mp3` | Where the Mist Lingers | map_peace | 2026-11-28 | 1:09 | 1,681,643 | 68 BPM, D minor pent. |
| `main-map-preview-02.mp3` | Where the Mist Clears | map_peace | 2026-11-29 | 0:59 | 1,440,272 | 64 BPM, G major pent. |
| `main-map-preview-03.mp3` | Rain Against the Bamboo | map_peace | 2026-11-29 | 1:03 | 1,530,551 | 60 BPM, A minor pent. |
| `main-map-preview-04.mp3` | Valley of Lingering Snow | map_peace | 2026-11-29 | 1:04 | 1,563,152 | 58 BPM, D major pent. |
| `main-map-preview-05.mp3` | Beneath the Green Hills | map_peace | 2026-11-29 | 1:06 | 1,603,903 | 72 BPM, E minor pent. |
| `main-map-preview-06.mp3` | Moonlight in the Courtyard | map_peace | 2026-11-29 | 1:02 | 1,504,846 | 62 BPM, C minor pent. |
| `war-test-01.mp3` | Before the First Banner | war | 2026-11-28 | 1:00 | 1,459,707 | 84 BPM, D minor pent. |
| `calamity-test-01.mp3` | The Ninth Bell | calamity | 2026-11-28 | 1:03 | 1,531,805 | 52 BPM, D minor pent. |
| `flow-main-map-01.mp3` | Misty Peaks & Golden Hour | map_peace | 2026-11-29 | 2:48 | 3,365,272 | 68 BPM, D minor pent. (as prompted) |
| `flow-war-test-01.mp3` | War Council at the Sect Gates | war | 2026-11-29 | 3:00 | 3,835,016 | 84 BPM, D minor pent. (as prompted) |
| `flow-calamity-test-01.mp3` | Qi Calamity (Plague Motif) | calamity | 2026-11-29 | 2:54 | 3,744,622 | 52 BPM, D minor pent. (as prompted) |

The `flow-*` files come from **Google Flow Music** (see the section below), the others from the Gemini app.

Verdicts: 01 accepted by the user ("pretty good"); the rest are awaiting the user's listen.

## Prompts (exactly as submitted)

### main-map-preview-01

```
Traditional East Asian xianxia grand-strategy soundtrack, calm command and contemplative golden-hour warmth over misty mountains. Acoustic chamber ensemble featuring a resonant solo guqin with slow, deliberate plucked notes and subtle string slides, delicate guzheng arpeggios, a breathy xiao bamboo flute carrying a restrained pentatonic melody, and a gentle low erhu entering in the middle section for quiet gravitas. Very soft muted woodblock and distant frame drum keeping an unhurried pulse. 68 BPM, D minor pentatonic, natural acoustic hall reverb, even dynamics with generous breathing room so it works as a non-fatiguing background map theme. No modern synths, no cinematic trailer brass hits. Instrumental only, no vocals, no humming, no choir.
```

### main-map-preview-02 (dawn, guzheng lead)

Reworded retry. The first two attempts failed (music tool unavailable, then a generic error).

```
Traditional East Asian xianxia grand-strategy soundtrack, a quiet sunrise over misty mountains, warm golden light and gentle hope. Acoustic chamber ensemble led by a delicate guzheng with flowing arpeggios, a breathy xiao bamboo flute carrying a restrained pentatonic melody, a few resonant guqin notes underneath, and a very soft frame drum keeping an unhurried pulse. 64 BPM, G major pentatonic, natural acoustic hall reverb, even dynamics with generous breathing room so it works as a non-fatiguing background map theme. No modern synths, no cinematic trailer brass hits. Instrumental only, no vocals, no humming, no choir.
```

### main-map-preview-03 (autumn rain, erhu lead)

```
Traditional East Asian xianxia grand-strategy soundtrack, a soft autumn rain falling on a bamboo grove, wistful and tender, a quiet pause between long journeys. Acoustic chamber ensemble led by a warm, expressive erhu with slow bowed phrases and gentle vibrato, delicate guzheng plucks like falling raindrops, a soft low xiao underneath, and a very soft frame drum and muted woodblock keeping an unhurried pulse. 60 BPM, A minor pentatonic, natural acoustic hall reverb, even dynamics with generous breathing room so it works as a non-fatiguing background map theme. No modern synths, no cinematic trailer brass hits. Instrumental only, no vocals, no humming, no choir.
```

### main-map-preview-04 (winter snow, guqin and xiao)

Reworded retry. The first attempt was wrongly flagged by Gemini's safety filter.

```
Traditional East Asian xianxia strategy-game background music, a still winter morning in a snowy mountain valley, peaceful and clear. Acoustic chamber ensemble: a resonant solo guqin with slow plucked notes, a breathy low xiao bamboo flute carrying a sparse pentatonic melody, a few delicate guzheng notes that sparkle like snowflakes, and a very soft frame drum keeping a slow pulse. 58 BPM, D major pentatonic, natural acoustic hall reverb, even quiet dynamics with generous silence between phrases, gentle enough for hours of background listening. No modern synths, no trailer brass hits. Instrumental only, no vocals, no humming, no choir.
```

### main-map-preview-05 (spring river, dizi and pipa)

```
Traditional East Asian xianxia strategy-game background music, a gentle spring journey along a winding river, fresh green hills and a light, hopeful sense of travel. Acoustic chamber ensemble led by a bright dizi bamboo flute with a flowing, restrained pentatonic melody, a lightly plucked pipa weaving a gentle rhythmic pattern, soft guzheng arpeggios like flowing water, a few warm guqin notes, and a very soft frame drum keeping an unhurried walking pulse. 72 BPM, E minor pentatonic, natural acoustic hall reverb, even dynamics with generous breathing room, gentle enough for hours of background listening. No modern synths, no trailer brass hits. Instrumental only, no vocals, no humming, no choir.
```

### main-map-preview-06 (moonlit courtyard, guqin and erhu)

```
Traditional East Asian xianxia strategy-game background music, a calm moonlit night in a quiet mountain courtyard, silver light and contemplative stillness. Acoustic chamber ensemble: a resonant solo guqin with slow, deliberate plucked notes and subtle string slides, a soft low erhu with long bowed phrases, a distant breathy xiao bamboo flute carrying a restrained pentatonic melody, a few gentle guzheng notes like starlight, and a very soft distant frame drum keeping an unhurried pulse. 62 BPM, C minor pentatonic, natural acoustic hall reverb, even quiet dynamics with generous breathing room, gentle enough for hours of background listening. No modern synths, no trailer brass hits. Instrumental only, no vocals, no humming, no choir.
```

### war-test-01

```
Traditional East Asian xianxia grand-strategy soundtrack for a sect war, grave and steady rather than frantic, the tension of commanders at a war council. Acoustic chamber ensemble: low frame drum and muted taiko keeping a deliberate 84 BPM marching pulse, a plucked pipa ostinato, resonant low-register guqin drones, a firm dizi bamboo flute carrying a restrained pentatonic melody, and a low erhu adding weight in the middle section. D minor pentatonic, natural acoustic hall reverb, controlled dynamics that build slowly but never peak into explosive hits, so it works as non-fatiguing background music during a long war. No modern synths, no cinematic trailer brass hits, no choir. Instrumental only, no vocals, no humming.
```

### calamity-test-01

```
Traditional East Asian xianxia grand-strategy soundtrack for a plague or qi calamity sweeping the land, sparse, uneasy and mournful but restrained. Acoustic chamber ensemble: a solo guqin with long sustained notes and slow dissonant string slides, distant temple bells with long decay, a low breathy xiao, a faint bowed erhu drone, and a very soft distant frame drum like a slow heartbeat at 52 BPM. D minor pentatonic with occasional flat-second tension, large natural hall reverb, even quiet dynamics with generous silence between phrases, so it works as non-fatiguing background music during a long crisis. No modern synths, no cinematic trailer brass hits, no choir. Instrumental only, no vocals, no humming.
```

## Flow Music comparison tracks (`flow-*`)

Same prompts as the Gemini versions, submitted unchanged:
- `flow-main-map-01`: the `main-map-preview-01` prompt.
- `flow-war-test-01`: the `war-test-01` prompt.
- `flow-calamity-test-01`: the `calamity-test-01` prompt.

| Setting | Value |
|---|---|
| Tool | Google Flow Music (`flowmusic.app`), Producer chat, one new session per track |
| Instrument model | Lyria 3.5 (Chat settings) |
| Ghostwriter / Producer | Standard / Standard |
| Mode | Instrumental (the prompt also says instrumental only; vocals not verified by listening) |
| Download | MP3 (WAV, M4A, stems and video also offered; not downloaded) |
| Account plan | Google AI Ultra 20x, Flow Music Member |
| Cost | 5 credits per generation (3 tracks = 15 credits; balance 30,530 to 30,515) |

Flow Music's Producer rewrote each prompt into its own shorter style description and titled the track.
Tracks come out about 3 minutes long (2:48 to 3:00) versus about 1 minute for Gemini Short.
Privacy setting seen in Flow Music account settings: "Help improve Google Flow Music" is On
(content may be used to improve the service). It was not changed.

## Quota notes (Google AI Ultra 20x), 2026-11-28 / 2026-11-29

- Gemini usage meter (Settings > Usage limits): 1% used in the 5-hour window and 0% weekly
  after every generation checked, including all 8 delivered Gemini tracks.
- Google Flow Music has a separate monthly credit pool: 30,530 credits at the start, 5 credits per
  generation, 30,515 after the three comparison tracks. The Gemini-app tracks did not use it.

## Batch 2: Flow Music, 2026-11-29 (council, medieval, solo)

User feedback that led to this batch: liked `War Council at the Sect Gates`; wants the same sound reused for the
main map without war; wants instrumental medieval-fantasy music (gentle, folk-like); and some pieces with one instrument and a simple melody.
Prompts avoid naming any anime, composer or artist.

Settings as for the other `flow-*` tracks (Flow Music Producer chat, Lyria 3.5, instrumental, MP3). Cost: 5 credits each,
65 credits for 13 tracks (balance 30,480 after the batch). All are test candidates awaiting the user's listen.

| File | Title (from Flow Music) | Group | Length | Size (bytes) | Description |
|---|---|---|---|---|---|
| `flow-council-01.mp3` | Council at the Mountain Gates | map_peace (council sound, no war) | 2:36 | 3,415,564 | Peaceful council at the sect gates, pipa ostinato + dizi, 76 BPM D minor pent. |
| `flow-council-02.mp3` | First Light on the Mountain Steps | map_peace (council sound, no war) | 2:54 | 3,553,100 | Council at first light, guzheng ostinato + dizi, 70 BPM G major pent. |
| `flow-council-03.mp3` | Night Council in the Mountain Hall | map_peace (council sound, no war) | 2:52 | 3,797,586 | Lantern-lit night council, erhu lead + guqin drones, 66 BPM A minor pent. |
| `flow-medieval-01.mp3` | Journey Through the Green Countryside | map_peace_medieval (proposed) | 2:40 | 3,627,051 | Pastoral medieval fantasy folk, lute + wooden flute + harp, 76 BPM D Dorian |
| `flow-medieval-02.mp3` | Stone Village Twilight | map_peace_medieval (proposed) | 2:36 | 3,397,116 | Wistful evening, harp arpeggios + solo cello + flute, 62 BPM A minor |
| `flow-medieval-03.mp3` | Roadside Rest | map_peace_medieval (proposed) | 2:57 | 3,658,637 | Calm roadside folk, recorder + fiddle + lute + hand drum, 84 BPM G Mixolydian |
| `flow-medieval-04.mp3` | Remembering Old Friends | map_peace_medieval (proposed) | 3:00 | 3,736,924 | Reflective string quartet + harp, 58 BPM E minor |
| `flow-solo-guqin-01.mp3` | Guqin Solitude | solo (proposed) | 2:57 | 3,953,859 | Solo guqin, simple slow pentatonic melody, 56 BPM D minor pent. |
| `flow-solo-xiao-01.mp3` | Bamboo Whispers | solo (proposed) | 2:39 | 3,712,190 | Solo xiao, breathy simple melody, 54 BPM G minor pent. |
| `flow-solo-erhu-01.mp3` | Silent Solitude (Solo Erhu) | solo (proposed) | 2:47 | 3,167,967 | Solo erhu, slow expressive simple melody, 52 BPM A minor pent. |
| `flow-solo-lute-01.mp3` | Dorian Lute Solitude | solo (proposed) | 2:41 | 3,350,593 | Solo medieval lute, simple repeating folk melody, 72 BPM D Dorian |
| `flow-solo-harp-01.mp3` | Gentle Waters | solo (proposed) | 2:57 | 3,580,979 | Solo harp, simple arpeggios and melody, 60 BPM C major |
| `flow-solo-guzheng-01.mp3` | Silent Stream | solo (proposed) | 1:59 | 2,577,800 | Solo guzheng, simple flowing pentatonic melody, 58 BPM E minor pent. |

### flow-council-01 (Council at the Mountain Gates)

```
Traditional East Asian xianxia grand-strategy soundtrack, a peaceful council of sect elders gathered at the mountain gates, dignified, deliberate and calm, no war. Acoustic chamber ensemble: a plucked pipa ostinato at a gentle walking tempo, resonant low-register guqin drones, a firm dizi bamboo flute carrying a restrained pentatonic melody, a low erhu adding warmth in the middle section, and very soft low frame drum and muted taiko keeping a slow, relaxed pulse. 76 BPM, D minor pentatonic, natural acoustic hall reverb, controlled dynamics that never build into drama, so it works as non-fatiguing background music for the world map. No modern synths, no cinematic trailer brass hits, no choir. Instrumental only, no vocals, no humming.
```

### flow-council-02 (First Light on the Mountain Steps)

```
Traditional East Asian xianxia grand-strategy soundtrack, sect elders meeting at first light on the mountain steps, quiet confidence and settled order, no war. Acoustic chamber ensemble: a gentle plucked guzheng ostinato, resonant low guqin drones, a clear dizi bamboo flute carrying a restrained pentatonic melody, a soft low erhu entering in the middle section, and very soft frame drum and muted woodblock keeping a slow, relaxed pulse. 70 BPM, G major pentatonic, natural acoustic hall reverb, controlled dynamics that never build into drama, so it works as non-fatiguing background music for the world map. No modern synths, no cinematic trailer brass hits, no choir. Instrumental only, no vocals, no humming.
```

### flow-council-03 (Night Council in the Mountain Hall)

```
Traditional East Asian xianxia grand-strategy soundtrack, a lantern-lit night council in a quiet mountain hall, thoughtful and measured, no war. Acoustic chamber ensemble led by a warm low erhu with slow bowed phrases, a soft plucked pipa pattern, resonant low guqin drones, a gentle dizi answering the erhu with a restrained pentatonic melody, and very soft low frame drum keeping a slow, relaxed pulse. 66 BPM, A minor pentatonic, natural acoustic hall reverb, controlled dynamics that never build into drama, so it works as non-fatiguing background music for the world map. No modern synths, no cinematic trailer brass hits, no choir. Instrumental only, no vocals, no humming.
```

### flow-medieval-01 (Journey Through the Green Countryside)

```
Gentle medieval fantasy folk instrumental, a quiet journey through green countryside, nostalgic and warm, unhurried. Acoustic ensemble: a fingerpicked lute carrying a simple repeating pattern, a soft wooden flute with a simple, singable melody, a gentle harp, a light hand drum, and a small string section sustaining warm chords. 76 BPM, D Dorian, natural stone-hall reverb, even dynamics with generous breathing room, so it works as non-fatiguing background music for a strategy game map. No modern synths, no electric instruments, no drum kit, no choir. Instrumental only, no vocals, no humming.
```

### flow-medieval-02 (Stone Village Twilight)

```
Gentle medieval fantasy instrumental, a quiet evening in an old stone village, wistful memories and soft candlelight. Acoustic ensemble: flowing harp arpeggios, a warm solo cello carrying a slow tender melody, a soft silver flute answering it, and very light strings sustaining quiet chords. 62 BPM, A minor, natural stone-hall reverb, even quiet dynamics with generous breathing room, so it works as non-fatiguing background music for a strategy game map. No modern synths, no electric instruments, no drums, no choir. Instrumental only, no vocals, no humming.
```

### flow-medieval-03 (Roadside Rest)

```
Gentle medieval folk instrumental, a relaxed afternoon by a roadside inn, easygoing and friendly, not a dance. Acoustic ensemble: a simple recorder melody, a soft fiddle doubling it, a fingerpicked lute, a light hand drum, and a quiet drone underneath. 84 BPM, G Mixolydian, natural room reverb, even dynamics with generous breathing room, so it works as non-fatiguing background music for a strategy game map. No modern synths, no electric instruments, no drum kit, no choir. Instrumental only, no vocals, no humming.
```

### flow-medieval-04 (Remembering Old Friends)

```
Gentle fantasy instrumental, a small string quartet playing a slow, tender melody with a soft harp underneath, quiet and reflective, like remembering old friends after a long journey. Violin carries the melody, cello and viola sustain warm harmonies, harp adds sparse arpeggios. 58 BPM, E minor, natural chapel reverb, even quiet dynamics with generous breathing room, so it works as non-fatiguing background music for a strategy game map. No modern synths, no electric instruments, no drums, no choir. Instrumental only, no vocals, no humming.
```

### flow-solo-guqin-01 (Guqin Solitude)

```
A solo guqin only, no other instruments. A simple, slow pentatonic melody with long sustained notes, subtle string slides and silence between phrases, close and intimate recording with very light room reverb. 56 BPM, D minor pentatonic, gentle enough for hours of background listening. No layering, no accompaniment, no modern synths. Instrumental only, no vocals, no humming.
```

### flow-solo-xiao-01 (Bamboo Whispers)

```
A solo xiao bamboo flute only, no other instruments. A simple, breathy pentatonic melody with long held notes and gentle ornaments, plenty of silence between phrases, close and intimate recording with a hint of natural room reverb. 54 BPM, G minor pentatonic, gentle enough for hours of background listening. No layering, no accompaniment, no modern synths. Instrumental only, no vocals, no humming.
```

### flow-solo-erhu-01 (Silent Solitude (Solo Erhu))

```
A solo erhu only, no other instruments. A simple, slow, expressive pentatonic melody with long bowed phrases and gentle vibrato, plenty of silence between phrases, close and intimate recording with very light room reverb. 52 BPM, A minor pentatonic, gentle enough for hours of background listening. No layering, no accompaniment, no modern synths. Instrumental only, no vocals, no humming.
```

### flow-solo-lute-01 (Dorian Lute Solitude)

```
A solo medieval lute only, no other instruments. A simple, gentle fingerpicked folk melody over a steady repeating pattern, warm and unhurried, close and intimate recording with a hint of natural room reverb. 72 BPM, D Dorian, gentle enough for hours of background listening. No layering, no accompaniment, no modern synths. Instrumental only, no vocals, no humming.
```

### flow-solo-harp-01 (Gentle Waters)

```
A solo harp only, no other instruments. A simple, gentle melody over soft flowing arpeggios, warm and nostalgic with silence between phrases, close and intimate recording with natural hall reverb. 60 BPM, C major, gentle enough for hours of background listening. No layering, no accompaniment, no modern synths. Instrumental only, no vocals, no humming.
```

### flow-solo-guzheng-01 (Silent Stream)

```
A solo guzheng only, no other instruments. A simple, flowing pentatonic melody with soft plucked arpeggios and gentle glissandi, plenty of silence between phrases, close and intimate recording with a hint of natural room reverb. 58 BPM, E minor pentatonic, gentle enough for hours of background listening. No layering, no accompaniment, no modern synths. Instrumental only, no vocals, no humming.
```

## Batch 3 (2026-11-30): "more exciting" map_peace, Flow Music

User feedback: earlier tracks felt too calming. Prompts raised tempo (108-132 BPM), added driving rhythm and hooks, kept the standard exclusion line and "Instrumental only". Cost 6 x 5 = 30 credits (balance 30,510 afterwards).

| File | Flow title | Idea | BPM / key | Verdict |
|---|---|---|---|---|
| flow-exciting-01.mp3 | Rising Sect Across the Mist | taiko + pipa/guzheng ostinato, dizi hook | 118 D Dorian | pending |
| flow-exciting-02.mp3 | Sweeping Ambition | powerful taiko, galloping, erhu/dizi heroic | 108 E minor | pending |
| flow-exciting-03.mp3 | Morning of the New Era | fast guzheng arpeggios, joyful dizi | 126 G major pent. | pending |
| flow-exciting-04.mp3 | Caravan at Dawn | medieval folk dance, lute/fiddle/whistle | 132 A Mixolydian | pending |
| flow-exciting-05.mp3 | Rival Sect Gathering | syncopated pipa/guqin groove, tense | 112 C minor pent. | pending |
| (not downloaded) | Celestial Peaks | majestic celestial, harp/guzheng runs | 120 F Lydian | dropped: user said "extra bad" |

Exact prompts: see the first sentence of each row; the full text is in the Flow session history (titles above).
