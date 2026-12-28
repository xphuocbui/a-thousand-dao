# Next session: living fighters

PROTOTYPE - NOT FOR PRODUCTION. Written 2026-12-19. This is a proof of concept; nothing is in the game.

Read this, then `README.md` (how to run, what was measured). Watch `results/boss-fight.mp4`, `final-checks.mp4`, `stage1-avatar.mp4`, `stage1-chibi.mp4` and `new-people-fighting.mp4`.

**The demo is finished (2026-12-19).** Next: the decisions D1 to D8 in section 8, then section 6. No more demo work is planned.

## 1. Decided by the user

- Fighters are full-body paintings brought to life. **Style C (painted, matches the portraits) is the default.**
- **Style A (chibi) is the other choice in the settings.** One style on screen at a time.
- Both styles stand on **exactly the same marks**, near the sides, with the middle open. In the demo the point between the
  feet is 330 px in from each side of the 1892 px strip (`STAND` in `duo.gd`; first tried at 540, "too close to the middle").
- The portrait becomes a small square beside the health bar.
- **Fighters are smaller, so bosses can be big entities later** (user, 2026-12-19). 290 px painted and 235 px chibi: "looks about right".
- **No blinking** (user, 2026-12-19).
- **Everyone needs tall adult proportions in the painted style**, about 7 heads, or they look like miniatures beside the others (user, 2026-12-19).
  The prompt line that does it is `BUILD` in `painted/test4.py`. Check heads-tall on the contact sheet of every batch.
  Height and heads-tall were not enough: pose, light and a scale reference matter too (section 5, the painting recipe).
- **Every character gets their own fighter, in both styles** (user, 2026-12-19), not only the big names. The moves and effects are shared by all.
- The drawn slash with glow (version C in `prototypes/vfx-motion-demo/`) is "just the best".
- Rejected: fighters built from code shapes (ink, 3D). Superseded: both styles on screen together (`--styles duo`, `living-fight.*`).

Everything in sections 3 to 5 is a **proposal**, not a decision.

## 2. Stage 1, in order (all eight built 2026-12-19; results in `README.md`)

The aim is to prove that a ward, a different kind of art and a status effect all plug into the same fighter, **before**
touching the real fight screen. Stay in this folder.

1. **Build the sockets and layers of section 3** into the demo. Move the slash onto them: it must start at the weapon tip
   in both styles with no per-style numbers (today the start points are typed by hand in `duo.gd`).
2. **Flying sword.** Cut the sword out as its own picture, so it can leave her hand, strike and come back.
   This gives a real attack without animating an arm, and it suits the setting (ngự kiếm).
3. **One ward that fits the body**: the bell (`brass_bell`), with raise, hit, low and shatter.
4. **One art that is not a slash**: a palm or a lightning pillar.
5. **One status on the body**: burn or frost creeping up from the hem, stronger with more stacks.
6. **The ground ring shows the fighter's real combat formation** (Five Phases, Four Symbols and so on), each node lighting as its art fires.
7. **Picture test** (needs decision D2 first): paint 4 more characters, one per picture, all from one fixed pose guide.
   Question: can the points be found without any hand work? **With every character getting a fighter, this is the test that matters
   most** (section 5). Pick different people: a man, an elder, someone with no weapon, a non-sword weapon. Note how much of the subscription it uses.
8. Record both styles and show the user. Then the checks in section 7. Then ask for D1 to D8.

Only after that: spec, then the real build (section 6).

## 3. The contract that leaves room for later ideas

Three rules. Anything that follows them can be added later without changing the fighters or the other effects.

### 3.1 Sockets: effects ask for a place by name, never for a pixel

Every fighter, in every style, answers the same names. The answer moves with the body (lean, dash, recoil, breathing).

| Socket | Used by |
|---|---|
| `ground` | ring, shadow, pillars, frost or scorch on the floor |
| `core` (waist) | qi streams, healing, golden core glow |
| `chest` | where hits land |
| `head` | halo, soul and curse effects |
| `hand` | palms, spells, talismans |
| `weapon_base`, `weapon_tip` | slashes, flying sword; a fighter with no weapon answers with `hand` |
| `back` | large phantom behind the fighter, wings, banners |
| `above` | falling blades, thunder clouds, names |
| `outline` | the distance map (`*-out.png`): wards, auras, frost, anything that must hug the body |
| `loose` | the sway map (`*-map.png`): wind, burning hems, snow settling on sleeves |

A missing socket falls back to the nearest one (`weapon_tip` to `hand` to `chest`), so odd fighters such as beasts still work.

### 3.2 Layers: fixed order, so effects never fight over depth

backdrop, domain takeover, far phantom, ground, behind fighter, **fighter**, on the fighter (status, veins), ward shell,
flying things and slashes, sky band (art names, cut-ins), damage numbers. Numbers always stay on top.

The open middle belongs to arts. Wards, auras and status effects stay with their fighter.

### 3.3 Every effect is a picture of time

One function: "draw yourself at time t". Nothing is simulated from frame to frame. That is already how the slash, qi,
hair and particles work, and it gives pause, scrubbing, 2x and 4x speed and identical replays for free.

Each effect receives: the two fighters' sockets, element colours, tier, strength, a seed, playback speed, reduced motion on or off.

### 3.4 Optional art slots: later pictures drop in, nothing breaks without them

| Slot | Without it |
|---|---|
| Main picture | required; until it exists, that fighter keeps today's portrait frame |
| Weapon as its own piece | weapon stays in the hand, as now |
| Extra poses (wind-up, strike, cast, hit, defeated) | the main picture leans and dashes, as now |
| Faces (calm, fierce, hurt) | the main face |
| Phantom for the `back` socket | a glow in the element colour |
| Own qi look | the element's look |

## 4. Where creativity goes

### 4.1 Arts: 668 arts are about 28 moves

The game already describes every art in `assets/data/vfx_recipes.json`: 668 arts use **28 move types**, 12 elements and 4 tiers
(167, 317, 127 and 57 arts). So the job is 28 moves in 8 families, not 668 effects:

| Family | Move types |
|---|---|
| Blade trail (the slash, done once) | single_slash, cross_x_cleave, crescent_wave, triple_flurry, spear_pierce, sword_rain_barrage, giant_descending_blade |
| Stamp | palm_imprint_slam, calligraphy_talisman_stamp, bagua_array_lock, mirror_reflect_prism |
| Bolt | lightning_pillar, chain_lightning_fork |
| Flow | phoenix_sweep, tidal_surge, gale_vortex |
| Growth | vine_snare_bloom, ice_lance_shatter, blood_lotus_burst |
| Fall | meteor_stone_drop, starlight_constellation_drop |
| Sound ring | guqin_acoustic_ripples, bell_shockwave_toll |
| Spirit | soul_lantern_drain, spirit_beast_swoop, insect_swarm_cloud, eclipse_shadow_tear, chain_bind_pull |

Each art is then **move + element + motif + twist**:
- *Motif*: one small picture carried by the move (petal, feather, coin, character). Many already exist in `assets/vfx/`.
- *Twist*: one or two odd choices, such as "returns to the hand", "splits in three", "arrives late", "leaves frost behind".
- *Signature*: any art may replace all of this with its own scene. Meant for the 57 top-tier arts.

### 4.2 Wards: shells that fit the body

The old plan drew a rectangle round the portrait. With a body, the shell can follow the outline. The 57 wards use 10 looks:

| Look | Idea |
|---|---|
| brass_bell | see-through bell; rings and ripples from the point that was hit |
| jade_lotus | petals closed round the body, opening when it breaks |
| obsidian | black tortoise plates that lock together |
| earth | floating slabs of stone, fewer as it weakens |
| flame | a turning curtain of fire |
| talisman | paper slips circling; one burns up per hit |
| hex_cloud | cloud bank that thickens where it is struck |
| sword | a ring of blades that turn to meet the blow |
| frost_aegis | ice crystals growing over the robe |
| porcelain | smooth glaze that crazes, then shatters |

Same four moments for all: raise, hit, low (30 % or less), shatter. What is left should be readable from shape, not only colour.
Several wards at once: outer, middle, inner shells. The face stays clear.

### 4.3 Statuses worn on the body

Burn eats up from the hem; frost whitens the hair tips first; poison shows as green veins in the cloth; chains wrap the outline when
Bound; blood-loss drips light; soul damage makes the outline slip sideways. More stacks means further up the body.

### 4.4 The fighter's own state, visible without reading numbers

- **Realm**: the presence behind them grows. Luyện Khí faint wisps; Trúc Cơ steady qi; Kim Đan a golden core glowing at the waist;
  Nguyên Anh a small spirit figure above; Hóa Thần a towering phantom (pháp tướng).
- **Linh lực**: how bright the qi burns. Nearly empty, it gutters.
- **Health**: breathing gets heavier, hair comes loose, the stance sags. Clothes stay whole.
- **Roots**: two or three elements braid together in the qi.
- **Who is winning**: the two qi fields push against each other in the middle (the game already tracks this as battle momentum).

### 4.5 Staging

Entrances (arrive on a flying sword, step out of mist) and endings (kneel, scatter into light, sheathe the blade); blows light the
opponent and the ground; hair and robes blow back as a slash goes past; the backdrop shifts slightly for depth; the floor keeps
scorch or frost for the rest of the fight.

**All of this is only a picture.** There are no positions in the fight rules: a dash or a distance never means anything
(no-spatial-fight rule), and the place never changes the fight (no-environment rule).

## 5. Making many characters affordable

What slows it down is not the painting (about a minute each) but the **10 or so points marked by hand per picture**. Try in this order:
1. One fixed pose guide per style and weapon kind (sword, palm, spear, instrument, talisman), so one set of points fits many characters.
2. Ask the image model to return the points as numbers, and check them on a contact sheet.
3. Hand-marking only to fix the few that go wrong. At this number it cannot be the normal way.

Also: **one fighter per picture** (more detail, and no cut-off sleeve; the painted Sở Ngọc Hồ lost part of hers and needs a repaint),
the same eye line and foot line in every picture, and the weapon painted apart from the body.

Size of the job: 2,542 cast portraits (2,147 people plus 395 second looks) and 168 general portraits make **2,710 fighters, 5,420 pictures
in both styles**. The 16 beasts and 15 tribulation bosses come on top (D5).
- Painting: 55 to 72 s per picture, six at a time, gives about 7 to 9 hours per style, before repaints. Measured on six pictures only.
- **The subscription limit sets the calendar, not the speed.** Rough, from 14 pictures: 350 to 700 pictures a week, shared with any other Codex use.
  After 30 pictures the weekly meter read 8 %, so expect the low end, about 350 a week.
  Style C for everyone is then about 4 to 8 weeks, both styles 8 to 16. The 38 top names in both styles fit in one week.
- Points by hand are not needed: method 2 worked on 12 of 12 pictures. Open: cutting a weapon free without a hand-drawn outline (paint it apart from the body, or ask for its outline).
- Disk: about 720 MB for style C and 570 MB for chibi as WebP with sway maps, next to 624 MB of portraits today (from four pictures).

**The painting recipe: every fighter must have the same presence, not only the same height** (tested 2026-12-19; README, "Why some fighters look smaller"):
1. Always attach a finished, liked fighter as image 2, "match her scale and presence". Words alone drift.
2. Ask for one long diagonal or S-curve, a long step, one arm far from the body, sleeves and tails in one wide fan. Never "calm" or "ready" alone. Never a deep lunge:
   everyone is scaled to one height, so a crouching person turns into a giant.
3. The figure is light to middle in tone, the face lightest. Dark characters keep their colour but get light linings and an inner robe.
4. Run `painted/presence_compare.py` on every batch, then look at them beside the two women on the real backdrop.
5. **First paint 8 to 12 master fighters** with clearly different poses (sword, spear, palm, instrument, talisman, fists; young, old, stout) and let the user pick.
   With only two masters, 2,710 people would all stand the same way. Also say in each prompt what must not change: tied hair, bent back, gloomy colours.

**User's verdict on the new four (2026-12-19): "alright, not actually super good, but for a demo it's okay".** The two women are nice and the old man looks good;
the captain, healer and flute player look "a bit weird, unnatural somehow". So the recipe fixes size, not naturalness, and is **not ready for a bulk run**.
Guesses, not tested: a dramatic pose borrowed from someone else's body, a high bent front knee, cloth flying everywhere. The old man kept the most of himself.
Solve it on the master fighters (point 5), one person at a time, with a pose that fits who they are.

Run it in batches of about 50: an automatic check (one person, whole body, feet and weapon inside, clean edge), a contact sheet, a look by eye
beside the portrait, then the next batch. Order: the 38 top names first, then the rest by how often the player meets them. Style C for everyone before
chibi. Load only the two fighters on screen.

## 6. The real build, after the PoC is accepted

Prototype code is rewritten, not copied.

1. **Spec first**: `design/ux/fight-screen.md` sections 2b to 2f, the wireframes, the anchor table and the reduced-motion text all assume a
   200x250 portrait frame. Design docs need the user's go.
2. **New files**, not more code in `fight_vfx_layer.gd` (17,112 lines) or `fight_screen.gd` (12,829): a fighter view, a socket provider, one file per
   effect family.
3. **Move over gradually**: `FightVfxLayer` finds fighters through `vfx_anchors()` keys `portrait_a` and `portrait_b`. Point those at the body first so
   every old effect keeps playing, add sockets next, then replace one family at a time. An art with no new version uses its old one.
4. **Setting**: `assets/data/ui_windows.json`, `settings`, for example `"fighter_style": {"default": "painted", "options": ["painted", "chibi"]}`. The store
   (`PlayerSettings`) already handles pick-one options; the menu row and the VI and EN text are still to write.
5. **Things now hung on the portrait frame**: hover card and focus ring, defeat label, ward frames, status auras, heal and buff effects, after-images,
   companions, tribulation boss phases. Each needs a socket. Check the test files named `*fight*` and `*vfx*` for node names they look up.
6. **Art**: its own folder and index. Never `assets/portraits/`.

## 7. Checks

Done (2026-12-19, README "Last round"): 2x and 4x speed, 1280x720, a snow place, full daylight, several blows at once, the struck fighter staying visible, one real boss, running live.

Still not checked:
- Reduced motion, colour-blind mode, and a proper flash test (at most 3 a second), above all for many arts at 4x.
- A weak graphics card, and the boss's own cost: its speed was not measured.
- Companions, a fighter's defeat, beasts, other bosses. Wards: the bell only. Statuses: frost and burning only.
- A real fight from the game's own log. Everything so far follows a written script.

## 8. Decisions for the user

| | Question | Suggested answer |
|---|---|---|
| D1 | Which of the ideas in section 4 go in first? | Flying sword, real formation ring, body-fitting wards, realm presence |
| D2 | How are fighters painted? The written rule says `gpt-image-2` at low quality with the cost stated first; this demo used the Codex subscription | Codex subscription, written into the art rule in both `.claude` and `.agents` |
| D3 | Everyone gets a fighter; in what order? | The 38 top names, then everyone else in C, then everyone in chibi |
| D4 | What does someone show while their fighter is not painted yet? | Today's portrait frame |
| D5 | What stands there for a tribulation boss or a beast? | Their existing painting, large and alive, using the same sockets. Shown working for one boss in `results/boss-fight.mp4` |
| D6 | Should chibi have its own effects? | No: same effects, slightly smaller and rounder |
| D7 | Should the player's own character have a fighter? They are not in the cast | Yes: a few to choose from at birth |
| D8 | Where to build it? | A side branch, as the last fight rework did |
