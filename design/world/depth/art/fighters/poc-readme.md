# Fighter style demo

PROTOTYPE - NOT FOR PRODUCTION. 2026-12-19.

**Question:** what should a fighter look like in combat: a living portrait, an ink figure or a 3D figure?

**Status:** concluded 2026-12-19. The idea works; nothing is in the game. Open decisions: `NEXT-SESSION.md` section 8.
First round: user's first reaction (2026-12-19, while the recordings were running): "These looks really ass".
Work on the code-built fighters (2A, 2B, 3A, 3B) stopped there. 1B got no verdict and is overtaken by the painted fighters.

## Run
`C:/Godot/Godot_v4.7.1-stable_win64.exe --windowed --resolution 1920x1080 --path . -s res://prototypes/fighter-style-demo/fight.gd`

Keys 1-6 pick a look, 0 plays all, Esc quits. Needs `prototypes/vfx-motion-demo/` (the slash effect).
The live mode has not been run yet; only `--record` has.

| Look | What it is |
|---|---|
| 1A, 1B | Existing portraits bent by a shader; in their frames, or large and frameless |
| 2A, 2B | Robed figure as ink wash, or as brush strokes |
| 3A, 3B | The same figure as painted 3D, or cartoon 3D |

## Painted fighters (second round; the user picked A and C together, 2026-12-19)
`painted.gd`: two Nguyên Anh women, Lăng Hồng Tiêu and Sở Ngọc Hồ, in six styles painted with Codex's built-in image tool
(user's subscription, one picture per style, their game portraits as reference). Prompts: `painted/prompts.py`.
Styles: A pixel chibi, B anime RPG, C painted to match our portraits, D painted chibi, E guofeng ink, F bold comic.
Each fighter is one still picture bent by `shaders/puppet.gdshader`, so limbs do not move on their own yet.
Style C's right-hand picture was cut off at the edge by the generator; the edge is faded.
Record: `--fixed-fps 60 ... -s res://prototypes/fighter-style-demo/painted.gd -- --record <dir> --styles B-anime-rpg`

## Living avatars (third round)
User, 2026-12-19: have both A and C, move the portrait to a small square by the health bar, make C livelier (wavy hair, qi).
First read as both on screen at once (`--styles duo`). The user corrected that the same day: **one style at a time, chosen in
the settings, style C (painted) is the default, A (chibi) the other choice**; "Looks pretty good already".
`duo.gd`: `--styles avatar` and `--styles chibi` (the two choices, same fight), `--styles compare` (before and after), `--perf`
(measures `duo`). Live mode not run. Result: `results/style-option.mp4`.
Both styles stand on the same marks, 330 px in from each side (`results/same-place.jpg`).
Superseded: `results/living-fight.mp4`, `results/living-fight-screen.png` and `--styles duo` (both styles at once).
`painted/rig.py` turns a cut-out plus about 10 hand-marked points and lines into sway maps; run it again after changing a picture.
Shaders: `living` (waves, blink, qi), `motes` (embers, petals, snow), `bagua` (ground ring).

- One shader drives all four figures; only fire and ice qi exist.
- 1920x1080 on an RX 9070 XT, vsync off: strip empty 0.19 ms GPU, four figures 0.41 ms, with a slash 0.77 ms. Not tried on a weak GPU.
- Sway directions must be blurred and shrink to 0 where they flip, or hair tips tear off.
- Arms, legs and the sword arm still do not move on their own.
- Not tried: wards, status auras, companions, defeat, tribulation bosses (all hang on the old portrait frame), 1280x720, reduced motion.

## Stage 1: shared effects (fourth round)
User, 2026-12-19: "Let's just finish the demo first, also probably make the avatar smaller, so later on we could have boss as being big entities".
Fighters are now 290 px tall (painted, was 388) and 235 px (chibi, was 300), on the same marks.

`--fixed-fps 60 ... -s res://prototypes/fighter-style-demo/stage1.gd -- --record <dir> --styles <names>` (also `--every n --from s --to s`, or `--perf`):
- `avatar`, `chibi`: flying sword, bell ward, ice palm, frost, burning, formation rings. Results: `results/stage1-avatar.mp4`, `results/stage1-chibi.mp4`
- `cast1-C`, `cast2-C`, `cast1-A`, `cast2-A`: four new people made with no hand marking. Result: `results/four-new-people.mp4`
- `mix-C`, `mix-A`: the whole fight again with two of those new people, no change to any effect. Result: `results/new-people-fighting.mp4`
- `boss` (add `--boss`): the painted fighter against a living tribulation lord. Result: `results/boss-fight.mp4`. `results/boss-scale.jpg` is the older still
- Tags after a style: `.x2`, `.x4`, `.snow`, `.day`, `.busy`, for example `avatar.x4.snow`. Result: `results/final-checks.mp4`
- `dots-avatar`, `dots-chibi`: a dot on every named place, at rest, leaning and struck

Files: `figure.gd` (a fighter; `at("hand")` and so on), `slash_path.gd` (the slash along any path), `formation_ring.gd`, `shards.gd`, `stage1.gd` (the fight
as lists of times), shaders `piece`, `bell`, `palm`, `shards`, statuses in `living`. `painted/sword.py` lifts the sword out of the hand,
`painted/test4.py` paints and asks for points, `painted/autorig.py` builds the fighters, `painted/test4/points.jpg` shows the points.

Findings:
- One set of effects runs on both styles. The fight uses no typed positions: start and hit points come from the named places. Only the bell width and ring size have one number per style.
- The points can be found without hand work: Codex returned usable points for 12 of 12 pictures, 6 to 8 s each. Usable, not exact: one arm line
  crosses the chest (Bắc Dịch Thanh, painted), with no visible harm.
- **No blinking** (user, 2026-12-19: "blinking should not be a thing"). It also smeared the eyebrows on two chibi men. `stage1.gd` no longer uses it;
  `living.gdshader` still has the code from the earlier demo.
- **Proportions matter more than height.** The user saw the first painted captain and healer as "miniature" beside the two women, though all were about
  275 px tall. They were about 5.5 and 4 heads tall; the women are 6 to 7. The painted prompt now asks for a 7.5-head, long-legged, life-like
  adult, and both were repainted (`painted/test4/tries/`). The 0.96 size factor on new people is gone too.
- Still hand-made: the outline used to lift the flying sword out of the hand (`painted/sword.py`). None of the new people has a loose weapon yet.
- Codex limit, from its own log (whole per cents, so rough): 8 pictures moved the 5-hour meter from 0 to 10 %, 8 point readings from 11 to 13 %.
  That is about 1.2 % a picture. All 14 pictures of the day moved the weekly meter from 0 to 3 %: somewhere between 350 and 700 pictures a week,
  shared with any other Codex use.
- Pictures: 61 to 77 s each, four at a time.
- 1920x1080, RX 9070 XT, vsync off, GPU median: strip empty 0.19 ms, two fighters 0.35, bell 0.41, palm 0.52, slash through the bell 0.82 (p99 0.94). Script 0.1 ms.
- Not tried: 1280x720, 2x and 4x speed, reduced motion, flash limit, a weak GPU, bright backdrops, live play, several wards or statuses at once.
- Only fire and ice qi exist. At the hit the struck fighter is nearly white for a few frames.

## Last round: boss and checks (2026-12-19)
**Play it live:** `C:/Godot/Godot_v4.7.1-stable_win64.exe --windowed --resolution 1920x1080 --path . -s res://prototypes/fighter-style-demo/stage1.gd`
Keys: 1 2 4 speed, Space pause, A painted or chibi, B backdrop, F everything at once, Esc quit. Add `-- --boss` for the boss fight.
Both were run for 17 s with no errors; the keys themselves were not pressed in a test.

- **Boss** (`boss.gd`, `shaders/boss.gdshader`): made from the two finished paintings of Huyền Âm Băng Lôi, no new art. The storm turns, the lord forms out of it, fights, cracks
  and falls back into the storm. Only five places are marked by hand. The sword, bell, palm and frost are the same effects as before; the palm is simply bigger.
  The game's own storm emblem is hidden, because it hangs on the old portrait frame.
- **Struck fighter hidden:** the cause was the red smoke of the blow, not the flash or the splinters (tested with each one off). The blow now goes behind the fighter 0.05 s after the hit
  and a thin copy stays in front (`_step_back`, `shaders/thin.gdshader`). Bosses do not use this.
- **2x and 4x:** hair, mist and fire run on real time and only the fight speeds up, so nothing looks frantic. Every blow is still visible on stills at 4x.
- **1280x720:** the game lays the strip out again (1256x273). Drawing at a fixed height of 443 and scaling once fits it with no other change. Fighters are then about 180 px tall.
- **Bright places:** today's game always darkens the place painting to 38 %, so a truly bright strip cannot happen. At full daylight the fighters still read; the ice qi and the bell are the weakest.
- **Flashes, rough estimate:** quick brightenings over more than 6 % of the strip, counted from the recordings. Blows come at most about 2 a second at 4x. Not an accessibility test; "everything at once" at 4x was not counted.

## Why some fighters look smaller (2026-12-19)
The user: the other four "are not as good" as the two women, "they seem smaller". All six are exactly 290 px tall, so height was not the cause.
Tested by painting two of them again with one change at a time (`results/presence-one-change.jpg`: the women, as it was, pose, light, both, both plus reference).

| | body area | width | light (backdrop 0.22) | step between the feet |
|---|---|---|---|---|
| the two women | 36,800 / 40,400 px | 208 / 205 px | 0.45 / 0.65 | 131 / 124 px |
| the first four | 29,400 to 36,400 | 181 to 197 | 0.26 to 0.52, three of them under 0.33 | 96 to 104 |
| the new recipe | 38,600 to 43,100 | 209 to 218 | 0.44 to 0.68 | 123 to 179 |

- **Pose is the biggest cause.** Our words "calm, ready stance, feet a little apart" gave narrow, upright, stiff people. The women were asked to be daring and sweeping.
- **Light is the second.** Dark clothes on a dark backdrop lose their edge. A light shape on dark also looks larger than the same shape in dark (the irradiation illusion).
- **Words alone overshoot.** Asked for a strong pose, the painter draws a deep lunge. A crouching person scaled to 290 px then becomes a giant.
- **Showing a finished fighter as a second picture fixes the scale.** Pose words, light words and that picture together matched the women for all four people
  (`results/presence-before-after.jpg`; top as it was, bottom new). Not separated: how much the picture does without the words.
- User's verdict: okay for a demo. The old man looks good; the captain, healer and flute player still look "unnatural somehow". Size is fixed, naturalness is not.
- Costs: the four now share two poses; the bent old man stands straighter and lost some of his gloom; the men's tied hair came loose. The flute player and Lăng Hồng Tiêu now look alike.
- The recipe is the default in `painted/test4.py`. `painted/presence_compare.py` prints the four numbers and says which are out of range. The ranges come from these same
  pictures, so they are a warning to look, not a verdict. Pictures: `painted/presence/`. The demo videos still show the old four; the new ones are not rigged.

## Findings
- The body motion (CC0 clips by Quaternius, `models/LICENSE-quaternius-CC0.txt`, from opengameart.org
  "Universal Animation Library" 1 and 2) is usable. The figures built by code around it are not at the level of the game's paintings.
- 1B uses no hand-marked data, only the assumption that the figure is centred, so it should work on other portraits.
  Tried on two portraits only. Arms and weapons cannot move, and faces do not change.
- Cost was not measured.
