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

## Batch 4 (2026-12-05): Prompt Lab — 12 Approaches x 2 (Flow Music Direct Compose)

Generated via **Flow Music Direct Compose panel** (`Sound description` + native `Instrumental` switch + explicit `Title`, Model `Lyria 3.5`), bypassing the Producer chat rewriter that flattened earlier batches. Cost: `24 x 5 = 120` credits (balance `30,535 -> 30,445`, net `-90` after `+30` daily credits).

| File | Title | Approach | Length | Size (bytes) | Tempo / key |
|---|---|---|---|---|---|
| `flow-lab-a01a.mp3` | A01a Pipa & Clapper Courtyard | Lab A01: Tag-Soup (no prose) | 2:31 | 3,560,030 | 94 BPM, D Dorian |
| `flow-lab-a01b.mp3` | A01b Ironwood March | Lab A01: Tag-Soup (no prose) | 2:35 | 3,393,288 | 96 BPM, E minor |
| `flow-lab-a02a.mp3` | A02a Steps to the Jade Pavilion | Lab A02: Explicit Section Form | 1:51 | 2,745,604 | 88 BPM, D minor -> F major |
| `flow-lab-a02b.mp3` | A02b Tide of Ten Thousand Banners | Lab A02: Explicit Section Form | 2:56 | 4,000,824 | 98 BPM, A minor -> C major |
| `flow-lab-a03a.mp3` | A03a Edict of the Fallen Peak | Lab A03: Modal & Chord Gravity | 2:16 | 2,935,853 | 84 BPM, D harmonic minor |
| `flow-lab-a03b.mp3` | A03b Borderland Magistrate | Lab A03: Modal & Chord Gravity | 2:45 | 3,254,428 | 92 BPM, A Dorian |
| `flow-lab-a04a.mp3` | A04a Lantern Waltz of the Inner Court | Lab A04: Odd & Compound Meters | 2:59 | 3,763,706 | 102 BPM, G minor (3/4) |
| `flow-lab-a04b.mp3` | A04b Seven-Step Intrigue | Lab A04: Odd & Compound Meters | 2:57 | 3,444,942 | 112 BPM, D Dorian (7/8) |
| `flow-lab-a05a.mp3` | A05a Silk & Rosin Workshop | Lab A05: Bone-Dry Close-Mic Folk | 2:58 | 3,619,464 | 90 BPM, G Dorian |
| `flow-lab-a05b.mp3` | A05b Ferryman's Tea House | Lab A05: Bone-Dry Close-Mic Folk | 2:53 | 3,772,570 | 104 BPM, D Mixolydian |
| `flow-lab-a06a.mp3` | A06a Silk Road Caravan | Lab A06: East-Meets-West Chamber | 2:40 | 3,730,370 | 108 BPM, D Dorian |
| `flow-lab-a06b.mp3` | A06b Sovereign's Map Table | Lab A06: East-Meets-West Chamber | 2:49 | 3,580,419 | 86 BPM, C minor |
| `flow-lab-a07a.mp3` | A07a Drums of the Azure Pass | Lab A07: Percussion-First Propulsion | 2:57 | 3,650,501 | 96 BPM, D minor |
| `flow-lab-a07b.mp3` | A07b Night Patrol on the Wall | Lab A07: Percussion-First Propulsion | 2:52 | 3,699,283 | 100 BPM, E minor |
| `flow-lab-a08a.mp3` | A08a Rain on the Inkstone | Lab A08: Strict 2-Instrument Duet | 2:57 | 3,815,295 | 82 BPM, A minor |
| `flow-lab-a08b.mp3` | A08b Two Swords at Dusk | Lab A08: Strict 2-Instrument Duet | 2:57 | 3,743,718 | 94 BPM, E Dorian |
| `flow-lab-a09a.mp3` | A09a Crypt of the Blood Sovereign | Lab A09: Dark Occult / Demonic Sect | 3:01 | 3,556,257 | 74 BPM, C# Phrygian |
| `flow-lab-a09b.mp3` | A09b Sect of Ten Thousand Curses | Lab A09: Dark Occult / Demonic Sect | 2:38 | 3,460,965 | 90 BPM, F minor |
| `flow-lab-a10a.mp3` | A10a Minimalist: Fierce Chamber March | Lab A10: Ultra-Short Prompt (12 words) | 2:58 | 3,605,005 | 94 BPM, auto |
| `flow-lab-a10b.mp3` | A10b Minimalist: Bittersweet Imperial Waltz | Lab A10: Ultra-Short Prompt (12 words) | 2:57 | 3,483,524 | 3/4 auto |
| `flow-lab-a11a.mp3` | A11a Blade Over the Bamboo Sea | Lab A11: Theatrical Wuxia Virtuosity | 2:58 | 3,713,961 | 106 BPM, D minor |
| `flow-lab-a11b.mp3` | A11b Duel at the Cloud Bridge | Lab A11: Theatrical Wuxia Virtuosity | 2:42 | 3,420,543 | 116 BPM, E minor |
| `flow-lab-a12a.mp3` | A12a Embers of the Old Empire | Lab A12: Modern Indie-RPG Acoustic | 3:01 | 3,311,658 | 88 BPM, B minor |
| `flow-lab-a12b.mp3` | A12b Ascension Road | Lab A12: Modern Indie-RPG Acoustic | 2:43 | 3,108,981 | 102 BPM, D Dorian |

### Batch 4 exact prompts (Direct Compose Sound description)

#### flow-lab-a01a (A01a Pipa & Clapper Courtyard)

```
Chinese acoustic chamber folk, crisp plucked pipa riff, dry wooden clappers, incisive bowed erhu countermelody, low guqin bass pulse, D Dorian, 94 BPM, tight close-mic dry studio recording, punchy transients, analog tape warmth, memorable hook, clear instrument separation
```

#### flow-lab-a01b (A01b Ironwood March)

```
East Asian chamber march, dry taiko rim-clicks, resonant guqin bass riff, bold dizi flute hook, crisp pipa staccato, E minor, 96 BPM, close-mic studio mix, punchy transients, zero wash reverb, driving groove
```

#### flow-lab-a02a (A02a Steps to the Jade Pavilion)

```
Structured acoustic East Asian prestige score, 88 BPM, D minor. Intro: sparse dry solo guqin establishes a memorable 4-note motif. Section A: warm cello drone and crisp pipa ostinato join while dizi plays the main hook. Section B: modulates to F major with soaring bowed erhu and deep frame drum lift. Bridge: drops to whispered xiao. Finale: full ensemble returns triumphant and resolves cleanly.
```

#### flow-lab-a02b (A02b Tide of Ten Thousand Banners)

```
Structured acoustic grand-strategy anthem, 98 BPM, A minor. Intro: muted taiko pulse and low plucked bass set steady momentum. Section A: sharp pipa riff and bold dizi trade a memorable call-and-response hook. Section B: shifts to C major with rich strings and guzheng glissandi. Bridge: taut woodblock and bass breakdown. Finale: driving ensemble reprise with crisp ending.
```

#### flow-lab-a03a (A03a Edict of the Fallen Peak)

```
Dark noble chamber music in D harmonic minor with clear i-VI-III-V chord movement, 84 BPM. Deep resonant cello holds shifting bass roots beneath intricate plucked pipa arpeggios and a tragic, soaring erhu melody using chromatic leading tones and expressive slides. Subtle low frame drum on downbeats. Rich acoustic timber, dramatic harmonic tension and resolution, no pentatonic clichés.
```

#### flow-lab-a03b (A03b Borderland Magistrate)

```
Wry, dignified modal chamber folk in A Dorian cycling i-IV-VII-i, 92 BPM. Crystalline hammered yangqin dulcimer carries a crisp syncopated chord pattern, warm viola plays rich inner counterpoint, breathy xiao flute weaves an arched modal melody, light wooden percussion accents offbeats. Clear harmonic storytelling and warm wooden resonance.
```

#### flow-lab-a04a (A04a Lantern Waltz of the Inner Court)

```
Stately, bittersweet court waltz in strict 3/4 time signature, 102 BPM, G minor. Lilting waltz accompaniment on plucked pipa and deep bowed cello with clear one-two-three sway, topped by an elegant singing duet between erhu and wooden flute. Graceful rubato phrasing, memorable romantic-melancholic melody, crisp acoustic chamber recording.
```

#### flow-lab-a04b (A04b Seven-Step Intrigue)

```
Taut, clever palace intrigue music in asymmetric 7/8 time signature (2+2+3 pulse), 112 BPM, D Dorian. Hypnotic interlocking plucked ruan and pipa ostinato drives the odd meter, accented by dry hand drum and wooden clapper hits, while a nimble bamboo flute and sharp pizzicato strings dart in and out. Crisp, sneaky, intellectually thrilling.
```

#### flow-lab-a05a (A05a Silk & Rosin Workshop)

```
Raw, intimate live-in-room folk recording with bone-dry close microphones and zero hall reverb, 90 BPM, G Dorian. Audible fingernail plucks on silk strings of a solo ruan, gritty bow rosin and raw vibrato on a close-mic erhu, earthy heel-stomp and crisp wooden clapper keeping an infectious rustic groove. Unpolished, deeply human, alive.
```

#### flow-lab-a05b (A05b Ferryman's Tea House)

```
Lively tavern-courtyard acoustic folk recorded live in a small wooden room, dry and immediate, 104 BPM, D Mixolydian. Brisk fingerpicked lute and pipa lock into a buoyant rhythmic strum, wooden flute and fiddle trade jaunty folk phrases, dry bodhran hand drum propels the beat. Warm, tactile, zero gloss or reverb wash.
```

#### flow-lab-a06a (A06a Silk Road Caravan)

```
Rich Eurasian acoustic grand-strategy theme fusing Western chamber folk and East Asian instruments, 108 BPM, D Dorian. Driving fingerpicked medieval lute and deep resonant cello ostinato anchor the groove while agile dizi flute and folk fiddle trade bright, adventurous hooks over dry frame drum and tambourine. Crisp separation, wide stereo depth.
```

#### flow-lab-a06b (A06b Sovereign's Map Table)

```
Prestige imperial chamber score blending Western string trio with East Asian soloists, 86 BPM, C minor. Velvety cello and viola weave lush Baroque-influenced counterpoint beneath crystalline hammered yangqin patterns and a commanding, deeply expressive erhu lead. Noble, weighty, cinematic intimacy without loud brass.
```

#### flow-lab-a07a (A07a Drums of the Azure Pass)

```
Rhythm-driven acoustic war-map march built around interlocking percussion, 96 BPM, D minor. Deep dry taiko, crisp hardwood clappers, muted rim-clicks, and a punchy plucked bass ostinato create an irresistible forward pulse, leaving clean space for bold, sparse, unforgettable horn-like dizi and aggressive pipa stabs on top. Tight, focused, exhilarating.
```

#### flow-lab-a07b (A07b Night Patrol on the Wall)

```
Stealthy, propulsive nocturnal groove led by layered dry hand percussion, 100 BPM, E minor. Tight frame drum, wooden rattle, and muted low-register pipa riff establish a taut midnight march; tense sul ponticello cello tremolos and sharp low bamboo flute phrases pierce through the groove. High tension, razor-clean mix.
```

#### flow-lab-a08a (A08a Rain on the Inkstone)

```
Minimalist acoustic duet for ONLY two instruments: plucked pipa and solo cello, 82 BPM, A minor. The pipa plays an intricate, rippling rhythmic ostinato with crisp percussive strums while the solo cello sings a deeply emotional, wide-ranging lyrical melody in tight conversational counterpoint. Ultra-clean intimate recording, zero other instruments.
```

#### flow-lab-a08b (A08b Two Swords at Dusk)

```
Spirited acoustic duet for ONLY two instruments: fingerpicked medieval lute and bowed erhu, 94 BPM, E Dorian. The lute drives a brisk, dance-like arpeggio and chord rhythm while the erhu soars above with passionate, virtuosic phrasing and sharp rhythmic accents. Raw, clear, electrifying interplay, zero other instruments.
```

#### flow-lab-a09a (A09a Crypt of the Blood Sovereign)

```
Sinister, ancient occult xianxia dirge, 74 BPM, C-sharp Phrygian. Cavernous bowed double bass drone, massive weathered bronze temple bell tolls with dark overtones, eerie bent guqin harmonics, and slow heavy ceremonial funeral drums. Haunting, majestic, ominous ritual atmosphere with razor-sharp low end.
```

#### flow-lab-a09b (A09b Sect of Ten Thousand Curses)

```
Dark forbidden-sect chamber tension, 90 BPM, F minor. Unsettling scraping bowed strings and stark hammered dulcimer arpeggios interlock over crisp bone-like woodblock clicks, with a sinister low breathy bass flute intoning a creeping chromatic motif. Cold, menacing, unforgettable.
```

#### flow-lab-a10a (A10a Minimalist: Fierce Chamber March)

```
Fierce acoustic Chinese chamber march, driving pipa riff, soaring erhu hook, dry taiko, 94 BPM
```

#### flow-lab-a10b (A10b Minimalist: Bittersweet Imperial Waltz)

```
Bittersweet ancient imperial waltz in 3/4, warm solo cello, hammered dulcimer, bamboo flute, intimate
```

#### flow-lab-a11a (A11a Blade Over the Bamboo Sea)

```
Bold classic wuxia martial-arts film score, 106 BPM, D minor. Blazing virtuosic pipa tremolo and razor-sharp wooden clapper breaks launch into an unforgettable, heroic 4-note melody carried by soaring erhu and piercing dizi flute, with sudden dramatic dead-stop pauses and thunderous taiko punctuation. High drama, razor-sharp acoustic impact.
```

#### flow-lab-a11b (A11b Duel at the Cloud Bridge)

```
Electrifying Chinese martial opera chamber piece, 116 BPM, E minor. Crisp theatrical percussion of wooden clappers, small bronze cymbals, and taut drums drives a furious, nimble duel between virtuosic guzheng runs and fierce bowed erhu phrases. Thrilling dynamic contrast, tight live ensemble energy.
```

#### flow-lab-a12a (A12a Embers of the Old Empire)

```
Modern prestige indie-RPG chamber score with crystal-clear studio production, 88 BPM, B minor. Warm, intimate felt piano plays a haunting arpeggio ostinato joined by deep upright bass, tender cello swells, a soaring expressive erhu lead, and delicate brushed snare. Emotionally devastating, lush yet crisp and modern.
```

#### flow-lab-a12b (A12b Ascension Road)

```
Uplifting modern acoustic adventure theme fusing indie-folk production with East Asian leads, 102 BPM, D Dorian. Driving fingerpicked steel-string acoustic guitar and warm upright bass propel sparkling guzheng arpeggios and a joyful, anthemic bamboo flute melody with light organic percussion. Fresh, catchy, modern studio clarity.
```

## Batch 5 (2026-12-06): Fusion B — A08 + A11 + A12 Combined (10 Tracks, Direct Compose)

Generated via **Flow Music Direct Compose panel** (`Lyria 3.5` + native `Instrumental` switch + explicit `Title`), fusing the three winning Batch 4 directions: **A08** (uncluttered focused counterpoint) + **A11** (theatrical wuxia virtuosity, bold hooks, dramatic dead-stop contrast) + **A12** (crystal-clear modern indie-RPG acoustic studio production). Cost: `10 x 5 = 50` credits (balance `30,445 -> 30,425`, net `-20` after `+30` daily credits).

| File | Title | Pool | Length | Size (bytes) | Tempo / key |
|---|---|---|---|---|---|
| `flow-fusion-b01.mp3` | B01 Jade Sword at First Light | map_peace | 2:57 | 3,669,887 | 96 BPM, D Dorian |
| `flow-fusion-b02.mp3` | B02 Ashes of the Cloud Sect | map_peace | 2:59 | 3,817,686 | 86 BPM, B minor |
| `flow-fusion-b03.mp3` | B03 Lanterns Along the Sword Ridge | map_peace | 2:43 | 3,643,390 | 104 BPM, E Dorian |
| `flow-fusion-b04.mp3` | B04 Rain Over the Broken Pavilion | map_peace | 2:54 | 3,644,952 | 82 BPM, A minor |
| `flow-fusion-b05.mp3` | B05 Wind Through Ten Thousand Pines | map_peace | 2:39 | 3,445,295 | 108 BPM, E minor -> G major |
| `flow-fusion-b06.mp3` | B06 Oath of the Twin Blades | war | 2:53 | 3,686,017 | 112 BPM, D minor |
| `flow-fusion-b07.mp3` | B07 Storm on the Crimson Bridge | war | 2:42 | 3,535,744 | 118 BPM, E minor |
| `flow-fusion-b08.mp3` | B08 The Elder's Final Tea | map_peace_solo | 2:11 | 2,836,707 | 88 BPM, D minor |
| `flow-fusion-b09.mp3` | B09 Road to the Immortal Gate | menu | 2:53 | 3,556,699 | 94 BPM, C minor -> Eb major |
| `flow-fusion-b10.mp3` | B10 Thunder Over the Tribulation Peak | tribulation | 2:53 | 3,582,486 | 110 BPM, F# minor |

### Batch 5 exact prompts (Direct Compose Sound description)

#### flow-fusion-b01 (B01 Jade Sword at First Light)

```
Modern indie-RPG wuxia chamber theme with crystal-clear studio clarity, 96 BPM, D Dorian. Tight, uncluttered spotlight interplay: brisk fingerpicked steel-string acoustic guitar and warm upright bass lock into a nimble rhythmic pulse while a passionate bowed erhu and piercing dizi flute trade an unforgettable heroic 4-note hook, punctuated by rapid pipa tremolos, crisp wooden clapper accents, and sudden dramatic breath pauses. Thrilling dynamic contrast, lush yet razor-clean acoustic mix.
```

#### flow-fusion-b02 (B02 Ashes of the Cloud Sect)

```
Emotionally devastating modern indie-RPG wuxia chamber score with crystal-clear studio production, 86 BPM, B minor. Intimate warm felt piano plays a haunting arpeggio ostinato in tight conversational counterpoint with a fierce, weeping solo erhu and deep cello swells; mid-track drops to a sudden dramatic dead-stop pause before erupting into blazing virtuosic pipa tremolos and resonant taiko punctuation, then resolving back to intimate piano and erhu.
```

#### flow-fusion-b03 (B03 Lanterns Along the Sword Ridge)

```
Spirited modern indie-RPG martial folk chamber piece with crisp studio clarity, 104 BPM, E Dorian. Uncluttered conversational interplay between a brisk fingerpicked acoustic lute driving a dance-like rhythm and a virtuosic singing erhu soaring above, joined by warm upright bass, cascading guzheng flourishes, crisp wooden clapper breaks, and bold bamboo flute answer phrases. Alive, catchy, razor-clean instrument separation.
```

#### flow-fusion-b04 (B04 Rain Over the Broken Pavilion)

```
Intimate modern indie-RPG wuxia chamber piece with crystal-clear studio clarity, 82 BPM, A minor. Focused minimalist core: an intricate rippling plucked pipa ostinato and a deeply emotional solo cello weave tight conversational counterpoint over a tender felt piano harmonic halo, building into brief blazing pipa tremolo surges and dramatic dynamic swells before settling back into poignant quiet intimacy.
```

#### flow-fusion-b05 (B05 Wind Through Ten Thousand Pines)

```
Uplifting modern acoustic wuxia adventure theme with crisp indie-RPG studio production, 108 BPM, E minor to G major. Driving fingerpicked steel-string acoustic guitar and warm upright bass propel dazzling nimble guzheng runs and a joyful, unforgettable heroic dizi bamboo flute hook in uncluttered spotlight trade-offs, punctuated by crisp wooden clappers and light organic percussion. Fresh, bold, soaring.
```

#### flow-fusion-b06 (B06 Oath of the Twin Blades)

```
Electrifying wuxia martial chamber battle score with crisp modern indie-RPG acoustic clarity, 112 BPM, D minor. Blazing virtuosic pipa tremolo and brisk fingerpicked lute lock tightly with deep resonant cello and upright bass in razor-clean counterpoint against a fierce, soaring erhu and piercing dizi 4-note heroic theme, punctuated by razor-sharp wooden clapper breaks, sudden dead-stop pauses, and thunderous taiko strikes.
```

#### flow-fusion-b07 (B07 Storm on the Crimson Bridge)

```
Furious modern wuxia martial-opera duel with crystal-clear studio separation, 118 BPM, E minor. Crisp theatrical wooden clappers, small bronze cymbals, and taut drums ignite an electrifying spotlight duel between dazzling virtuosic guzheng runs and fierce bowed erhu phrases, grounded by a punchy fingerpicked acoustic guitar and driving cello bassline. Explosive dynamic contrast, zero muddiness.
```

#### flow-fusion-b08 (B08 The Elder's Final Tea)

```
Poignant, stripped-back modern indie-RPG wuxia chamber spotlight for three crisp voices, 88 BPM, D minor. Warm intimate felt piano, rippling plucked pipa, and a deeply expressive solo erhu converse in razor-clean counterpoint; builds with passionate wuxia vibrato, a sudden breathless dead-stop pause, and one soaring emotional swell before closing in hushed tenderness.
```

#### flow-fusion-b09 (B09 Road to the Immortal Gate)

```
Iconic main-menu theme fusing modern indie-RPG acoustic clarity with bold wuxia drama, 94 BPM, C minor shifting to E-flat major. Opens with haunting intimate felt piano and resonant solo cello in clean counterpoint, then launches via sweeping guzheng runs and a crisp wooden clapper break into an unforgettable heroic 4-note melody on soaring erhu and dizi with deep taiko punctuation and breathtaking dynamic contrast.
```

#### flow-fusion-b10 (B10 Thunder Over the Tribulation Peak)

```
High-drama wuxia tribulation climax with crystal-clear modern indie-RPG studio production, 110 BPM, F-sharp minor. Pounding low felt-piano octaves and fierce driving cello anchor blazing virtuosic pipa tremolos, razor-sharp wooden clapper breaks, bronze bell strikes, and thunderous taiko stops while a scorching solo erhu cuts cleanly through the storm with dramatic dead-stop pauses and a towering finale.
```

## Batch 6 (2026-12-06): Recipe 2 — Pure Wuxia Virtuosity (W01–W10, Direct Compose)

Generated via **Flow Music Direct Compose panel** (`Lyria 3.5` + native `Instrumental` switch + explicit `Title`), staying 100% loyal to **Recipe 2 (`A11` / `A08+A11` pure wuxia & martial-opera virtuosity)** — lean 42–50 word prompts, zero Western indie-folk / felt-piano collisions. Cost: `10 x 5 = 50` credits (balance `30,425 -> 30,375`).

| File | Title | Pool | Length | Size (bytes) | Tempo / key |
|---|---|---|---|---|---|
| `flow-wuxia-w01.mp3` | W01 Swordsman of the Misty Gorge | map_peace | 2:53 | 3,687,867 | 100 BPM, D minor |
| `flow-wuxia-w02.mp3` | W02 Ten Thousand Sabers at Dawn | war | 2:48 | 3,437,903 | 114 BPM, E minor |
| `flow-wuxia-w03.mp3` | W03 Ghost-Step on the Rooftops | war | 2:58 | 3,666,813 | 122 BPM, A minor |
| `flow-wuxia-w04.mp3` | W04 Banners of the Iron Sect | war | 2:59 | 3,760,759 | 96 BPM, C minor |
| `flow-wuxia-w05.mp3` | W05 Three Strikes at the Lotus Bridge | war | 2:59 | 3,618,015 | 118 BPM, D Dorian |
| `flow-wuxia-w06.mp3` | W06 Drunken Master's Courtyard | map_peace | 2:10 | 2,942,583 | 110 BPM, G Dorian |
| `flow-wuxia-w07.mp3` | W07 Vow Under Falling Petals | map_peace | 2:54 | 3,775,957 | 92 BPM, B minor |
| `flow-wuxia-w08.mp3` | W08 Breaking the Nine Formations | tribulation | 3:00 | 3,786,048 | 116 BPM, F minor |
| `flow-wuxia-w09.mp3` | W09 Shadow of the Jade Whip | war | 2:50 | 3,550,931 | 108 BPM, G minor |
| `flow-wuxia-w10.mp3` | W10 Ascent of the Sword Sovereign | menu | 2:43 | 3,104,565 | 102 BPM, D minor -> F major |

### Batch 6 exact prompts (Direct Compose Sound description)

#### flow-wuxia-w01 (W01 Swordsman of the Misty Gorge)

```
Bold classic wuxia martial-arts film score, 100 BPM, D minor. Crisp virtuosic pipa arpeggios and sharp wooden clapper accents launch into a proud, unforgettable 4-note heroic melody carried by soaring erhu and piercing dizi flute, with sudden dramatic breath pauses and resonant taiko punctuation. High drama, razor-sharp acoustic impact.
```

#### flow-wuxia-w02 (W02 Ten Thousand Sabers at Dawn)

```
Electrifying Chinese martial opera chamber piece, 114 BPM, E minor. Crisp theatrical percussion of wooden clappers, small bronze cymbals, and taut war drums drives a blazing, relentless duel between rapid virtuosic pipa tremolos and fierce bowed erhu phrases. Thrilling dynamic contrast, tight live ensemble energy.
```

#### flow-wuxia-w03 (W03 Ghost-Step on the Rooftops)

```
Razor-sharp classic wuxia stealth-and-pursuit chamber score, 122 BPM, A minor. Nimble staccato ruan and crisp bamboo clappers lock into a breakneck rhythmic sprint while darting piercing dizi flute and agile bowed erhu trade fierce rapid phrases across sudden dramatic dead-stop silences. Electrifying agility, tight acoustic impact.
```

#### flow-wuxia-w04 (W04 Banners of the Iron Sect)

```
Majestic classic wuxia war-march film score, 96 BPM, C minor. Thunderous low taiko and resonant bronze gong strikes frame a bold, unforgettable heroic anthem carried by fierce soaring erhu and piercing dizi over a driving low plucked pipa ostinato. Weighty, commanding, dramatic dynamic swells and crisp acoustic impact.
```

#### flow-wuxia-w05 (W05 Three Strikes at the Lotus Bridge)

```
Stripped-back Chinese martial-arts chamber duel for ONLY three voices: blazing plucked pipa, fierce virtuosic solo erhu, and razor-sharp wooden clappers, 118 BPM, D Dorian. Furious interlocking tremolos and passionate bowed runs trade explosive flourishes across sudden dramatic dead-stop pauses. Pure uncluttered virtuosity, live ensemble fire.
```

#### flow-wuxia-w06 (W06 Drunken Master's Courtyard)

```
Swaggering, playful classic wuxia martial-arts chamber piece, 110 BPM, G Dorian. Cheeky syncopated wooden clappers and taut hand drums drive jaunty virtuosic pipa and sanxian riffs while witty nimble dizi flute and spirited erhu trade dazzling acrobatic phrases. Tight live ensemble energy, bold comic-heroic flair.
```

#### flow-wuxia-w07 (W07 Vow Under Falling Petals)

```
Noble, bittersweet classic wuxia film score, 92 BPM, B minor. Sweeping virtuosic guzheng cascades and expressive pipa tremolos launch into a deeply passionate, unforgettable soaring erhu and breathy xiao melody, punctuated by sparse dramatic taiko swells and poised silent pauses. High emotional drama, razor-sharp acoustic clarity.
```

#### flow-wuxia-w08 (W08 Breaking the Nine Formations)

```
Fierce, high-stakes classic wuxia climax film score, 116 BPM, F minor. Furious cascading guzheng runs, thunderous taiko breaks, weathered bronze gong strikes, and razor-sharp wooden clappers drive a scorching heroic erhu and piercing dizi theme across sudden dramatic dead-stop pauses. Explosive dynamic contrast, breathtaking acoustic impact.
```

#### flow-wuxia-w09 (W09 Shadow of the Jade Whip)

```
Stripped-back Chinese martial-arts chamber duel for ONLY three voices: dazzling virtuosic guzheng, razor-sharp wooden clappers with taut rim drums, and a piercing fiery dizi bamboo flute, 108 BPM, G minor. Nimble cascading runs and sharp theatrical percussion trade sudden dramatic silences and breathless sprints. Crisp live ensemble energy.
```

#### flow-wuxia-w10 (W10 Ascent of the Sword Sovereign)

```
Iconic heroic classic wuxia main theme, 102 BPM, D minor rising to F major. Opens with lone blazing pipa tremolo and one sharp wooden clapper crack, then erupts into an unforgettable soaring 4-note anthem on passionate erhu and piercing dizi over thunderous taiko and glittering guzheng sweeps. Monumental wuxia drama, razor-sharp acoustic impact.
```

## Batch 7 (2026-12-06): Symphonic Hybrid Xianxia (C01–C10, Direct Compose)

Generated via **Flow Music Direct Compose panel** (`Lyria 3.5` + native `Instrumental` switch + explicit `Title`), lifting the old v0.1 "no synths / no brass / acoustic chamber only" restriction to test **widescreen modern Chinese symphonic hybrid film scoring** (sweeping Western orchestral strings, warm French horns/brass, subtle ambient synth pads & sub-bass, emotional piano, and soaring Chinese soloists `erhu`, `dizi`, `xiao`, `xun`, `guzheng`, `pipa`). Zero named IP or composers in prompts. Cost: `10 x 5 = 50` credits (balance `30,375 -> 30,325`).

| File | Title | Pool | Length | Size (bytes) | Tempo / key |
|---|---|---|---|---|---|
| `flow-symphonic-c01.mp3` | C01 Beyond the Starry Sea | map_peace | 2:57 | 3,701,154 | 88 BPM, D minor -> F major |
| `flow-symphonic-c02.mp3` | C02 Flight Over the Nine Heavens | menu | 2:56 | 3,566,638 | 96 BPM, E minor -> G major |
| `flow-symphonic-c03.mp3` | C03 Dust of a Thousand Years | map_peace | 2:56 | 3,470,484 | 74 BPM, A minor |
| `flow-symphonic-c04.mp3` | C04 Tempering the Dao Heart | map_peace | 2:59 | 3,751,698 | 80 BPM, C minor |
| `flow-symphonic-c05.mp3` | C05 The Path Is Not Alone | map_peace | 2:38 | 3,563,226 | 90 BPM, E minor -> G major |
| `flow-symphonic-c06.mp3` | C06 Song of Green Bamboo | map_peace | 2:38 | 3,388,241 | 84 BPM, D Dorian |
| `flow-symphonic-c07.mp3` | C07 Beneath the Shifting Heavens | calamity | 2:56 | 3,535,082 | 86 BPM, C# minor |
| `flow-symphonic-c08.mp3` | C08 Buried in the Ancient Abyss | calamity | 2:48 | 3,462,691 | 78 BPM, F minor |
| `flow-symphonic-c09.mp3` | C09 When the War Drums Rise | war | 2:49 | 3,122,740 | 114 BPM, D minor |
| `flow-symphonic-c10.mp3` | C10 Edge of the Shattering Blade | tribulation | 2:52 | 3,592,458 | 124 BPM, E minor |

### Batch 7 exact prompts (Direct Compose Sound description)

#### flow-symphonic-c01 (C01 Beyond the Starry Sea)

```
Widescreen modern Chinese xianxia symphonic hybrid film score, 88 BPM, D minor rising to F major. Opens with ethereal shimmering ambient synth pad, delicate piano, and airy xiao flute, then swells into sweeping lush orchestral strings, warm noble French horns, flowing guzheng arpeggios, and a soaring heroic dizi melody. Vast, wondrous, timeless cosmic scale.
```

#### flow-symphonic-c02 (C02 Flight Over the Nine Heavens)

```
Sweeping modern East Asian symphonic fantasy film score, 96 BPM, E minor lifting to G major. Lush widescreen orchestral string section, warm cinematic sub-bass, and rolling deep percussion carry a breathtaking, unforgettable melodic theme shared by soaring erhu, bright dizi flute, and shimmering harp and guzheng. Epic breadth, emotional wonder, pristine cinema mix.
```

#### flow-symphonic-c03 (C03 Dust of a Thousand Years)

```
Poignant modern Chinese xianxia cinematic score, 74 BPM, A minor. Intimate emotional piano and sparse crystalline guzheng notes float over a warm misty ambient synth pad; lush sustained orchestral cellos and violins swell gently underneath as a deeply melancholic solo erhu and breathy xiao carry a haunting, timeless melody of solitude and passing centuries.
```

#### flow-symphonic-c04 (C04 Tempering the Dao Heart)

```
Atmospheric modern East Asian symphonic film score, 80 BPM, C minor. Delicate solo piano, airy clay ocarina xun, and soft ambient electronic textures open in quiet contemplation, gradually blooming into rich warm orchestral strings, tender cello countermelody, and resonant bowed erhu with understated deep drum swells. Vast, serene, deeply moving.
```

#### flow-symphonic-c05 (C05 The Path Is Not Alone)

```
Heartfelt modern Chinese fantasy symphonic soundtrack, 90 BPM, E minor to G major. Warm lyrical piano and rippling acoustic guzheng build into sweeping emotional film strings, subtle modern atmospheric pads, and an unforgettable, bittersweet melody traded between expressive erhu and radiant bamboo dizi flute. Tender, uplifting, cinematic studio polish.
```

#### flow-symphonic-c06 (C06 Song of Green Bamboo)

```
Lyrical modern East Asian orchestral film score, 84 BPM, D Dorian. Flowing guzheng and gentle acoustic plucked strings accompany a memorable, wistful melody on warm dizi flute and singing erhu, supported by lush velvety orchestral strings, subtle warm horn harmonies, and delicate ambient shimmer. Nostalgic, expansive, rich modern cinema sound.
```

#### flow-symphonic-c07 (C07 Beneath the Shifting Heavens)

```
Dark modern Chinese xianxia cinematic thriller score, 86 BPM, C-sharp minor. Deep pulsing electronic sub-bass, moody ambient synth textures, and tense rhythmic low orchestral string ostinatos underlie eerie breathy xun ocarina, sharp plucked pipa accents, and ominous low brass swells. Cold, calculating, vast mystical suspense.
```

#### flow-symphonic-c08 (C08 Buried in the Ancient Abyss)

```
Ominous modern East Asian symphonic hybrid score, 78 BPM, F minor. Cavernous sub-bass drones, metallic atmospheric swells, and dark brooding cello and contrabass lines support haunting sparse guqin bends, mournful low xiao flute, and distant booming war drums with shadowy brass chords. Ruthless, mysterious, immense cinematic depth.
```

#### flow-symphonic-c09 (C09 When the War Drums Rise)

```
Epic modern Chinese xianxia hybrid orchestral battle score, 114 BPM, D minor. Thunderous hybrid cinematic drums, deep taiko, aggressive rhythmic orchestral string ostinatos, and powerful low brass swells propel blazing virtuosic pipa tremolos and a fierce, soaring heroic erhu and dizi melody. Huge widescreen impact, urgent, high-stakes intensity.
```

#### flow-symphonic-c10 (C10 Edge of the Shattering Blade)

```
High-octane modern East Asian symphonic action film score, 124 BPM, E minor. Driving hybrid electronic bass pulse, relentless orchestral string staccatos, booming cinematic percussion, and dramatic brass hits fuel furious rapid guzheng runs and scorching bowed erhu phrases cutting over a monumental symphonic climax. Thrilling, grand, modern blockbuster clarity.
```

## Batch 8 (2026-12-06): Guofeng Symphonic Rock (D01–D10, Direct Compose)

Generated via **Flow Music Direct Compose panel** (`Lyria 3.5`, `D01–D08` native `Instrumental` ON; `D09–D10` wordless choir test with `Instrumental` OFF and bracket-only section markers in Lyrics). Derived from the shared 3-part Guofeng Symphonic Rock architecture (intimate piano/guzheng/xiao opening → explosive distorted electric guitar + rock drums + full symphonic orchestra chorus → singable erhu/dizi/guitar anthem hook). Zero named IP or artists. Cost: `10 x 5 = 50` credits (balance `30,325 -> 30,310` net after daily bonus).

| File | Title | Pool | Length | Size (bytes) | Tempo / key |
|---|---|---|---|---|---|
| `flow-rock-d01.mp3` | D01 Breaking the Mortal Shell | tribulation | 2:54 | 3,595,457 | 132 BPM, E minor -> F# minor |
| `flow-rock-d02.mp3` | D02 No Ordinary Mortal | menu | 2:42 | 3,246,087 | 118 BPM, D minor -> E minor |
| `flow-rock-d03.mp3` | D03 Who Knows My Heart | map_peace | 2:53 | 3,539,081 | 88 BPM, A minor |
| `flow-rock-d04.mp3` | D04 Becoming Mortal Again | map_peace | 2:42 | 3,563,086 | 94 BPM, C minor |
| `flow-rock-d05.mp3` | D05 Alone Across Ten Thousand Ages | war | 2:58 | 3,727,821 | 124 BPM, B minor |
| `flow-rock-d06.mp3` | D06 Sword Light Over Cloud Sea | map_peace | 2:43 | 3,350,026 | 104 BPM, D Dorian |
| `flow-rock-d07.mp3` | D07 Defying the Heavenly Dao | war | 2:50 | 3,718,787 | 136 BPM, F minor |
| `flow-rock-d08.mp3` | D08 After the Tribulation Rain | event_special | 2:43 | 3,351,888 | 82 BPM, G minor -> Bb major |
| `flow-rock-d09.mp3` | D09 Crown of the Immortal Sea (Choir) | menu | 2:38 | 3,658,815 | 108 BPM, D minor -> E minor |
| `flow-rock-d10.mp3` | D10 Shattering the Nine Skies (Choir) | tribulation | 3:02 | 3,615,823 | 128 BPM, C# minor |

### Batch 8 exact prompts (Direct Compose Sound description)

#### flow-rock-d01 (D01 Breaking the Mortal Shell)

```
Epic modern Chinese guofeng symphonic rock instrumental anthem, 132 BPM, E minor lifting to F-sharp minor in the final chorus. Opens with tense dark orchestral strings and delicate piano, then erupts into an explosive, defiant chorus of heavy distorted electric guitar riffs, thundering rock drums, sweeping symphonic orchestra, and a soaring, unforgettable singable melody on piercing erhu and overdriven lead guitar. Unyielding, transcendent, blockbuster clarity.
```

#### flow-rock-d02 (D02 No Ordinary Mortal)

```
Heroic modern Chinese xianxia symphonic rock instrumental theme, 118 BPM, D minor rising to E minor. Opens spacious with sweeping strings, low brass, and airy dizi flute; builds through pulsing rock bass and crisp drums into a triumphant, blazing chorus where distorted electric guitar power chords, full symphonic orchestra, and passionate singing erhu and bright dizi trade a deeply memorable anthem hook. Resilient, grand, thrilling.
```

#### flow-rock-d03 (D03 Who Knows My Heart)

```
Emotional modern Chinese guofeng symphonic rock instrumental ballad, 88 BPM, A minor. Opens cold and lonely with crystalline solo piano, delicate guzheng arpeggios, and sparse sustained strings; verse adds restrained drums, then the chorus blossoms into warm soaring electric guitar chords, lush sweeping orchestral strings, and a deeply poignant, singable melody on weeping erhu and lyrical dizi. Bittersweet, proud, hauntingly beautiful.
```

#### flow-rock-d04 (D04 Becoming Mortal Again)

```
Poignant modern Chinese xianxia symphonic rock instrumental, 94 BPM, C minor. Begins intimate and desolate with breathy solo xiao flute, tender piano, and deep cello; gradually builds with pulsing bass and taut rock percussion into a sweeping, cathartic chorus of emotional overdriven electric guitar, full lush film orchestra, cascading guzheng, and soaring passionate erhu. Tragic nobility, huge emotional release.
```

#### flow-rock-d05 (D05 Alone Across Ten Thousand Ages)

```
Fierce, desolate modern Chinese guofeng symphonic rock instrumental, 124 BPM, B minor. Heavy downtuned distorted electric guitar riffs, pounding rock drums, and thunderous low bass collide with massive dark symphonic strings, bold brass, and a solitary, defiant crying erhu and sharp pipa tremolo cutting over the storm. Proud, ancient, untamed power.
```

#### flow-rock-d06 (D06 Sword Light Over Cloud Sea)

```
Uplifting modern Chinese xianxia symphonic rock instrumental, 104 BPM, D Dorian. Sparkling guzheng arpeggios and clean electric guitar chime open into a radiant, soaring chorus with warm crunchy guitar chords, steady driving rock drums, sweeping cinematic strings, and an unforgettable joyful heroic melody shared by bright dizi flute and singing erhu. Exhilarating, expansive, crisp modern mix.
```

#### flow-rock-d07 (D07 Defying the Heavenly Dao)

```
High-octane modern Chinese guofeng symphonic rock battle anthem, 136 BPM, F minor. Blazing distorted electric guitar chugs, relentless double-kick rock drums, and aggressive orchestral string ostinatos launch into a scorching chorus of soaring erhu, rapid virtuosic pipa, dramatic brass stabs, and screaming melodic lead guitar unison. Fierce, electrifying, arena-scale cinema rock.
```

#### flow-rock-d08 (D08 After the Tribulation Rain)

```
Cathartic modern East Asian guofeng symphonic rock instrumental, 82 BPM, G minor lifting to B-flat major. Starts hushed with warm felt piano, airy xiao, and solo cello, swells through shimmering ambient pads and tom builds into a breathtaking, triumphant slow-rock climax of sustained soaring electric guitar, full orchestral strings, French horns, and radiant erhu. Goosebump-inducing, majestic, emotionally shattering.
```

#### flow-rock-d09 (D09 Crown of the Immortal Sea (Choir))

```
Monumental modern Chinese guofeng symphonic rock anthem with dramatic wordless epic choir, 108 BPM, D minor lifting to E minor. Opens with cold piano, sparse guzheng, and ethereal wordless vocalise; explodes into a towering chorus of distorted electric guitar power chords, punchy rock drums, full symphonic orchestra, soaring erhu and dizi melody, and a majestic wordless choir sustaining grand harmonies. Strictly no spoken lyrics, wordless vocalise only.
```

#### flow-rock-d10 (D10 Shattering the Nine Skies (Choir))

```
Colossal modern Chinese xianxia symphonic rock climax with fierce wordless epic choir, 128 BPM, C-sharp minor. Heavy distorted electric guitar riffs, thunderous rock drums and taiko, relentless orchestral string ostinatos, bold brass, blazing pipa tremolos, and a scorching erhu lead backed by a dramatic wordless choir chanting powerful wordless harmonies. Strictly no lyrics, wordless choir only.
```


## Batch 9 (2026-12-08): 7 Great Sect Themes & Thin-Pool Expansion (S01–S14, E02, T03, M02 — Flow Music Direct Compose)

Generated via **Flow Music Direct Compose** (`Lyria 3.5`, native `Instrumental` ON) to populate all 7 Great Sects (`sect_theme`: 2 tracks each across `thien_xu`, `tung_dao`, `lac_ha`, `thinh_vu`, `bang_tam`, `thuy_vi`, `phuong_minh`) and reinforce thin pools (`event_special`, `tribulation`, `map_peace_medieval`). Normalized to `-18 LUFS` OGG Vorbis (`tools/audio/install_audio.py`). Cost: `17 × 5 = 85` credits (balance `30,205` credits remaining).

| File | Track ID | Title | Pool / Sect | Size (bytes) |
|---|---|---|---|---:|
| `flow-sect-s01-thien-xu.mp3` | `pivot_of_heaven` | Pivot of Heaven | `sect_theme` (`thien_xu`) | 3,778,357 |
| `flow-sect-s08-thien-xu-compact.mp3` | `scales_of_the_compact` | Scales of the Compact | `sect_theme` (`thien_xu`) | 3,670,275 |
| `flow-sect-s02-tung-dao.mp3` | `waves_of_ancient_pines` | Waves of Ancient Pines | `sect_theme` (`tung_dao`) | 3,522,439 |
| `flow-sect-s09-tung-dao-sword-oath.mp3` | `cloud_sea_sword_oath` | Cloud Sea Sword Oath | `sect_theme` (`tung_dao`) | 3,657,742 |
| `flow-sect-s03-lac-ha.mp3` | `sunset_over_crimson_cliffs` | Sunset Over Crimson Cliffs | `sect_theme` (`lac_ha`) | 3,389,611 |
| `flow-sect-s10-lac-ha-lanterns.mp3` | `lanterns_along_the_ridge` | Lanterns Along the Ridge | `sect_theme` (`lac_ha`) | 3,256,620 |
| `flow-sect-s04-thinh-vu.mp3` | `rain_on_the_sword_pavilion` | Rain on the Sword Pavilion | `sect_theme` (`thinh_vu`) | 3,072,139 |
| `flow-sect-s11-thinh-vu-midnight.mp3` | `blade_beneath_midnight_rain` | Blade Beneath Midnight Rain | `sect_theme` (`thinh_vu`) | 3,527,802 |
| `flow-sect-s05-bang-tam.mp3` | `stillness_of_the_glacier_peak` | Stillness of the Glacier Peak | `sect_theme` (`bang_tam`) | 3,577,631 |
| `flow-sect-s12-bang-tam-frost-sword.mp3` | `frost_sword_under_moon` | Frost Sword Under Moon | `sect_theme` (`bang_tam`) | 3,469,477 |
| `flow-sect-s06-thuy-vi.mp3` | `mist_of_the_medicine_valley` | Mist of the Medicine Valley | `sect_theme` (`thuy_vi`) | 3,531,785 |
| `flow-sect-s13-thuy-vi-emerald-furnace.mp3` | `incense_of_the_emerald_furnace` | Incense of the Emerald Furnace | `sect_theme` (`thuy_vi`) | 3,583,052 |
| `flow-sect-s07-phuong-minh.mp3` | `cry_of_the_rising_phoenix` | Cry of the Rising Phoenix | `sect_theme` (`phuong_minh`) | 3,285,691 |
| `flow-sect-s14-phuong-minh-solar-peak.mp3` | `wings_over_solar_peak` | Wings Over Solar Peak | `sect_theme` (`phuong_minh`) | 3,469,882 |
| `flow-pool-e02-dawn-new-realm.mp3` | `dawn_of_a_new_realm` | Dawn of a New Realm | `event_special` | 3,625,848 |
| `flow-pool-t03-nine-heavens-trial.mp3` | `nine_heavens_thunder_trial` | Nine Heavens Thunder Trial | `tribulation` | 3,604,547 |
| `flow-pool-m02-frontier-caravan-bells.mp3` | `frontier_caravan_bells` | Frontier Caravan Bells | `map_peace_medieval` | 3,735,462 |

## Batch 10 (2026-12-08): ElevenLabs Music v1 Expansion (4 tracks)

Generated via **ElevenLabs Music v1** (`music_v1`, `mp3_44100_192`, 150 s each) and normalized to `-18.0 LUFS` OGG Vorbis (`2-pass-linear`). Full prompts, normalization metrics, and health checks are recorded in `prototypes/audio/elevenlabs/elevenlabs_music_manifest.json`. Cost: `8,248` settled credits (`113,628` credits remaining).

| File | Track ID | Title | Pool | Raw Size (bytes) | Installed OGG (bytes) |
|---|---|---|---|---:|---:|
| `el_immortal_cloud_sea.mp3` | `immortal_cloud_sea` | Immortal Cloud Sea | `map_peace` | 3,601,180 | 2,753,163 |
| `el_iron_banners_at_pass.mp3` | `iron_banners_at_pass` | Iron Banners at the Pass | `war` | 3,601,807 | 2,853,414 |
| `el_heavenly_verdict_descent.mp3` | `heavenly_verdict_descent` | Heavenly Verdict Descent | `tribulation` | 3,601,180 | 2,836,216 |
| `el_ascension_beyond_mortal_dust.mp3` | `ascension_beyond_mortal_dust` | Ascension Beyond Mortal Dust | `event_special` | 3,601,180 | 2,821,235 |

- **Companion non-music ElevenLabs batch (`1,414` credits):** 5 seamless `-26 LUFS` Map Ambience loops installed to `assets/audio/ambience/map_default/` (`amb_bamboo_grove_stream.ogg`, `amb_cloud_pavilion_chimes.ogg`, `amb_courtyard_rain_eaves.ogg`, `amb_misty_mountain_wind.ogg`, `amb_twilight_valley_stillness.ogg`) plus 10 Combat Cinema/Ward SFX.

## Batch 11 (2026-12-08): ElevenLabs Great Sect Themes (EL05–EL12, Imperial Thiên Xu + 6 Great Sects)

Generated via **ElevenLabs Music v1** (`music_v1`, `mp3_44100_192`, `force_instrumental: true`, `150,000 ms` each) via `tools/asset-pipeline/sfx/gen_sect_music_elevenlabs.py` and normalized to `-18.0 LUFS` / `-1.5 dBTP` / `LRA=11` OGG Vorbis (`2-pass-linear`, `libvorbis -q:a 5`, `44.1 kHz`, stereo). Full normalization metrics and health checks are recorded in `prototypes/audio/elevenlabs/elevenlabs_sect_music_manifest.json`. Settled cost: **`16,496` credits** (`8 × 2,062`; subscription moved `17,372 -> 33,868 / 131,000`, **`97,132` credits remaining**).

| Review ID | File | Track ID | Title | Sect (`sect_theme`) | Tempo / Key | Duration | Raw MP3 (bytes) | Installed OGG (bytes) |
|---|---|---|---|---|---|---:|---:|---:|
| `el-05` | `el_sect_thien_xu_imperial_mandate.mp3` | `mandate_of_the_heavenly_pivot` | Mandate of the Heavenly Pivot | `thien_xu` (Thiên Xu) | 86 BPM, D minor -> F major | 150.05 s | 3,601,180 | 3,016,473 |
| `el-06` | `el_sect_thien_xu_sovereign_court.mp3` | `edict_of_the_jade_throne` | Edict of the Jade Throne | `thien_xu` (Thiên Xu) | 98 BPM, C minor -> D minor | 150.05 s | 3,601,180 | 2,867,444 |
| `el-07` | `el_sect_tung_dao_immortal_pines.mp3` | `song_of_the_immortal_pines` | Song of the Immortal Pines | `tung_dao` (Tùng Đào) | 84 BPM, E minor -> G major | 150.10 s | 3,601,180 | 2,920,015 |
| `el-08` | `el_sect_lac_ha_crimson_horizon.mp3` | `pavilion_of_the_crimson_horizon` | Pavilion of the Crimson Horizon | `lac_ha` (Lạc Hà) | 80 BPM, A minor -> C major | 150.05 s | 3,601,180 | 2,812,961 |
| `el-09` | `el_sect_thinh_vu_crimson_rain.mp3` | `sword_oath_in_crimson_rain` | Sword Oath in Crimson Rain | `thinh_vu` (Thính Vũ) | 120 BPM, B minor | 150.00 s | 3,599,926 | 2,877,520 |
| `el-10` | `el_sect_bang_tam_jade_glacier.mp3` | `lotus_on_the_jade_glacier` | Lotus on the Jade Glacier | `bang_tam` (Băng Tâm) | 82 BPM, F# minor | 150.10 s | 3,601,807 | 2,905,049 |
| `el-11` | `el_sect_thuy_vi_emerald_cauldron.mp3` | `spring_of_the_emerald_cauldron` | Spring of the Emerald Cauldron | `thuy_vi` (Thúy Vi) | 78 BPM, D Dorian | 150.05 s | 3,601,180 | 2,872,554 |
| `el-12` | `el_sect_phuong_minh_solar_crest.mp3` | `feathers_of_the_solar_crest` | Feathers of the Solar Crest | `phuong_minh` (Phượng Minh) | 112 BPM, G minor -> A minor | 150.05 s | 3,601,180 | 2,933,527 |

### Batch 11 exact prompts (`ElevenLabs music_v1`, `force_instrumental: true`)

#### el_sect_thien_xu_imperial_mandate (EL05 Thiên Xu — Mandate of the Heavenly Pivot)

```
Imperial Chinese xianxia celestial court symphonic score, 86 BPM, D minor rising to F major. Opens with majestic ceremonial bianzhong bronze chime bells, deep palace taiko drums, and solemn low brass, then swells into towering imperial orchestral strings, commanding regal French horn fanfare, stately guzheng chords, and a sovereign, awe-inspiring erhu and dizi royal theme. Imperial, august, supreme celestial mandate.
```

#### el_sect_thien_xu_sovereign_court (EL06 Thiên Xu — Edict of the Jade Throne)

```
Grand imperial modern Chinese xianxia symphonic hybrid anthem, 98 BPM, C minor lifting to D minor. Opens authoritative with resonant temple gongs, stately ceremonial brass chorale, and crisp marching court drums, building into monumental sweeping orchestral strings, gleaming hammered yangqin and guzheng, bold brass fanfares, and a proud commanding erhu melody. Regal, unshakeable, imperial palace splendor.
```

#### el_sect_tung_dao_immortal_pines (EL07 Tùng Đào — Song of the Immortal Pines)

```
Sweeping modern Chinese xianxia symphonic hybrid film score, 84 BPM, E minor lifting to G major. Opens serene with breathy xiao flute, sunlit shimmering ambient pad, and cascading guzheng like mountain pine wind, then swells into lush widescreen orchestral strings, noble warm French horns, flowing harp, and an unforgettable soaring melody traded by bright dizi and singing erhu. Righteous, boundless, cloud-sea grandeur.
```

#### el_sect_lac_ha_crimson_horizon (EL08 Lạc Hà — Pavilion of the Crimson Horizon)

```
Luminous modern East Asian xianxia symphonic hybrid film score, 80 BPM, A minor rising to C major. Opens warm and amber-lit with tender solo piano, resonant cello, and golden rippling guzheng over a glowing dusk ambient pad, expanding into sweeping lyrical orchestral strings, warm French horn harmonies, and a deeply poignant singing erhu and flute duet. Golden twilight, nostalgic, timeless beauty.
```

#### el_sect_thinh_vu_crimson_rain (EL09 Thính Vũ — Sword Oath in Crimson Rain)

```
Fierce modern Chinese guofeng symphonic rock instrumental anthem, 120 BPM, B minor. Opens cold and atmospheric with rain-drop piano, brooding low cellos, and sharp plucked guqin, then erupts into an explosive defiant chorus of heavy distorted electric guitar riffs, punchy rock drums, blazing virtuosic pipa tremolos, dark symphonic strings, and a razor-sharp crying erhu lead. Stormy, proud, lethal cinema clarity.
```

#### el_sect_bang_tam_jade_glacier (EL10 Băng Tâm — Lotus on the Jade Glacier)

```
Crystalline modern Chinese xianxia symphonic hybrid film score, 82 BPM, F-sharp minor. Opens pure and wintry with sparkling high piano, frosty shimmering ethereal synth pad, and clear solo xiao flute, rising into sweeping silvery orchestral strings, delicate harp and icy guzheng flourishes, subtle deep sub-bass, and a poised, soaring solo erhu sword-melody. Glacial, untarnished, breathtaking clarity.
```

#### el_sect_thuy_vi_emerald_cauldron (EL11 Thúy Vi — Spring of the Emerald Cauldron)

```
Lyrical modern East Asian xianxia symphonic hybrid film score, 78 BPM, D Dorian. Opens peaceful with warm clay xun ocarina, flowing acoustic guzheng, and soft emerald ambient shimmer, blooming into velvety lush orchestral strings, tender cello countermelody, gentle woodwinds, and an enchanting, restorative melody shared by warm bamboo dizi and expressive singing erhu. Verdant, serene, glowing studio warmth.
```

#### el_sect_phuong_minh_solar_crest (EL12 Phượng Minh — Feathers of the Solar Crest)

```
Triumphant modern Chinese guofeng symphonic rock and orchestral anthem, 112 BPM, G minor lifting to A minor. Opens radiant with sparkling guzheng cascades, soaring bright dizi flute, and warm brass swells, then ignites into a glorious heroic chorus of soaring electric guitar chords, driving cinematic drums, monumental orchestral strings, noble horns, and a blazing singable erhu melody. Fiery, majestic, exhilarating splendor.
```
