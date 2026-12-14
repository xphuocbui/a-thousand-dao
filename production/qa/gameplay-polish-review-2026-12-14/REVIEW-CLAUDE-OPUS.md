# Gameplay & Game Feel Polish Review: *Ten Thousand Daos*, live `HEAD` `64b8fa496` plus working tree (2026-12-14)

**Method.** This was a clean-room, read-only review. I did not read any 2026-12-14 review or scratch file. I skimmed `COUNCIL-SYNTHESIS.md` lines 1–120 and `todo.md` lines 303–326 only to skip what Waves A–C.5 already fixed.

To check the world-sim anomalies against current code, I re-ran `tools/balance/world_sim.gd` headless on `HEAD`:
- seed 11 for 60 years, plus seed 11 for 20 years in JSON;
- seed 23 for 60 years in JSON.

All output went to the session scratchpad, outside the repo. Afterwards `git status --porcelain` still showed exactly the 4 pre-existing modified files.

**Labels used below:**
- `[code]` / `[data]`: confirmed by reading the code or data at the cited line.
- `[sim]`: observed in the headless world sim with no player present.
- `[feel-inferred]`: what I expect the player to experience, inferred from code. I did not watch it run.

---

## 1. Executive verdict and top 8 opportunities

**Verdict.** I found no P0s. Waves A–C.5 closed the large structural gaps: autopsy telemetry, War Room, the SideTree exploit, the turn-clock guards and the Ascension climax.

What remains is mostly in two places:
- **Defaults and wiring around features that already exist.** Auto-Pace, hit-stop, the autopsy-to-loadout link and the alchemy audio branch are built, but the defaults or connections around them blunt their effect.
- **Long-horizon world behaviour.** Over 60 years the living world gets repetitive and loses texture: the same war is declared again and again, gained NPC traits collapse to mostly "Grieving", and some regional prices sit at the ceiling permanently. In the seeds I ran, these patterns are structural. None of them needs a numeric cap; each can be turned into gameplay.

| Rank | ID | Opportunity | Tag | Effort |
|---|---|---|---|---|
| 1 | P1-1 | Auto-Pace on by default, and saved as a setting | Game Feel | XS |
| 2 | P1-2 | Hit-stop gate uses the fixed speed, not the live speed, and Auto-Pace speeds are hard-coded | Game Feel | XS |
| 3 | P1-3 | Autopsy → "Fix this" link straight to the guards / plain-order editor | Both | S |
| 4 | P2-1 | A failed brew plays the success cue, and a crit brew has no payoff | Game Feel | XS |
| 5 | P1-4 | Gained NPC traits collapse to "Grieving": underdog winners earn nothing, and authored traits fade after 10 years | Both | S |
| 6 | P1-5 | Chronic regional price ceilings become a `shortage` world fact that feeds the existing quest templates | Gameplay | S |
| 7 | P1-6 | Endless re-declaration of the same war: add per-pair war memory and escalation | Both | S |
| 8 | P2-2 | Fix audio cues that don't match their action: equip plays the forge hammer, learn plays the talisman brush | Game Feel | XS |

---

## 2. Detailed findings

### P0
None found.

### P1

**P1-1: Auto-Pace is off by default and is not saved** (Game Feel · Combat playback)
- **Evidence** `[code]`/`[data]`:
  - `src/ui/fight/fight_screen.gd:294` has `var _auto_pace: bool = false`.
  - `set_settings()` (`fight_screen.gd:3459-3466`) restores only `fight_speed`.
  - `set_auto_pace()` (`3492-3502`) never writes a setting.
  - `assets/data/ui_windows.json:35` defines `fight_speed` but has no `fight_auto_pace` key.
  - There is one persistent `FightScreen` (`map_screen.gd:392`), so the toggle survives within a session but resets after a restart.
- **Why it hurts** `[feel-inferred]`: Auto-Pace was the fix the council agreed on for dead air in 30–60 s sustain fights. As shipped, a new player watches every fight at 1.0×. Only players who find the small toggle get the benefit, and they have to find it again every session.
- **Proposal:** Add `"fight_auto_pace": {"default": true}` to `ui_windows.json`. Read it in `set_settings()` and write it in `set_auto_pace()`. If an always-on default feels too strong, default it on after the first fight instead.

**P1-2: Hit-stop is switched off by the stale fixed speed, and Auto-Pace ignores the player's chosen speed** (Game Feel · Combat impact)
- **Evidence** `[code]`:
  - `fight_screen.gd:3327` gates hit-stop on `_speed >= 3.5`. Auto-Pace drives the separate `_auto_pace_effective_speed` (`3295-3302`).
  - `set_settings()` restores a saved 4× through `_set_speed(sp, false)`, which leaves Auto-Pace on (`3549`).
  - So a player with 4× saved who uses Auto-Pace never gets hit-stop. That includes the 1.0× action beats Auto-Pace slows down for so the hits can be seen.
  - Separately, `recommended_pace()` is always called with its built-in defaults: 2.5× quiet, 1.0× action, 350/650/400 ms (`fight_playback.gd:170-176`, called at `fight_screen.gd:1448, 3297, 3495`). A 4× player who turns on Auto-Pace gets slower quiet stretches than they chose.
- **Proposal:**
  - Gate hit-stop on `effective_playback_speed()`.
  - Move the pace constants into `ui_hud.json` `fight_screen`.
  - Set the quiet speed to `max(cfg_quiet, _speed)`.

**P1-3: The autopsy diagnoses but doesn't help the player fix anything** (Both · build → fight → diagnose → refine loop)
- **Evidence** `[code]`:
  - The autopsy shows Missed-Cast rows with hold-reason pills and seek-to-time (`fight_screen.gd:7430-7475`).
  - `FightScreen` emits only `settings_requested`, `closed`, `formation_diagram_toggled`, `fight_prep_changed`, `fight_prep_confirmed`, `speed_changed` and `fight_verdict_shown` (`46-60`). None of them opens a loadout.
  - The guard and plain-order editor lives only in `CharacterWindow`'s arts column (`character_window.gd:4480-4530`, `_build_guard_inspector` at `5211`). `CharacterWindow` already has an `open_tab(key)` hook (`885`).
- **Why it hurts** `[feel-inferred]`: The game's core pillar is "why did my art sit idle, and how do I change it?". Right now the player has to close the fight, open the Character window, find the right tab and find the art again, by memory.
- **Proposal:**
  - On each Missed-Cast row, add a "Set guard / reorder ▸" action that emits `loadout_edit_requested(art_id)`.
  - `MapScreen` routes it to `CharacterWindow.open_tab("fight")` with that art focused.
  - Read-only during the replay. No mid-fight control, so the deterministic auto-replay ruling holds.

**P1-4: Gained NPC traits collapse to "Grieving" within 20 years** (Both · Living world, social reactivity)
- **Evidence** `[sim]` on seed 11 and seed 23 (gained traits are shown below; census and other fields omitted):

  | Year | Seed 11 | Seed 23 |
  |---|---|---|
  | 1200 | 16 kinds, incl. renowned 69, battle-hardened 32, scarred 19, grudge 12, lovestruck 13 | (same start) |
  | 1220 | grieving 253, renowned 7 | grieving 264, renowned 8 |
  | 1260 | grieving 319, renowned 1, every other trait ≤ 3 | grieving 284, all others ≤ 7 |

- **Evidence** `[code]`/`[data]`:
  - **Authored traits get the normal fade.** `fade_seasons: 40` (`traits.json`). `grant_authored()` → `grant()` sets `expires = now + 40` (`npc_traits.gd:1977-1982`, `1793-1830`), called from `cast_life_engine.gd:757-759`. A famous cast member's authored *Renowned* is gone by about year 10.
  - **Only a few traits have a recurring source:**
    - `grieving`: every death, for all close ties (`world_ticker_demographics.gd:266-273`)
    - `humbled`: the *loser* of an underdog duel only; the winner gets nothing (`world_ticker.gd:1016-1019`)
    - `battle_hardened`, `shaken`, `embittered`: sect *leaders* only (`sect_politics.gd:2343-2370, 3389`)
    - Renowned, grudge, scarred, lovestruck, life-debt, oath-bound, hunted and disgraced have no recurring world source.
  - **Grieving pushes out the colourful traits.** *Grieving* is `notable` grade, and the 2-slot eviction prefers removing lower-grade traits (`npc_traits.gd:1815-1830`).
- **Why it hurts** `[feel-inferred]`: Traits drive NPC event behaviour (the project's NPC-traits memory). After about 15 in-game years, almost every NPC tooltip reads either nothing or "Grieving". The world feels flat exactly when a long Continue-mode run should feel richest.
- **Proposal** (all data-driven, no caps):
  - Underdog duel winners gain `renowned`.
  - A duel death gives the victim's close ties `grudge` targeted at the killer.
  - War casualties give `scarred` to survivors.
  - Authored seed traits get `expires = -1` (permanent) or a `seed_fade_mult` in `traits.json`.
  - Grieving should not evict a still-live trait; let it fall back to the coping-trait path instead.

**P1-5: Regional price ceilings last forever and nobody hears about them** (Gameplay · Economy, crafting, quests)
- **Evidence** `[sim]`:
  - Seed 11: market `mk:s1`, class `pill3`, sat at P_max for 236 straight seasons (the whole post-start run).
  - Seed 23: a different market, `mk:s7`, class `special1`, sat there for 237 seasons.
  - Seed 11 kind-mean prices were outside the design band (0.9–1.15) every decade from 1210 to 1260: pill 1.76–1.85, special 1.51–1.82, herb 0.78–0.82, beast 0.77–0.90.
  - Money conservation is clean: |gap|max is 2.8e-07.
- **Evidence** `[code]`:
  - `CraftEconomy.plan_next()` returns no supply when `plan_ref <= 0`. It also never raises the plan while `fill < fill_tol` (`craft_economy.gd:1178-1193`), so supply can't respond when the inputs aren't on the shelf.
  - The file's header lists "crafted flows between markets … regional crafted supply" as **Not yet** (`craft_economy.gd:11-12`).
  - The quest system has `shortage` facts (`quest_generator.gd:336-337`), and errand templates consume them (for example `qt_errand_herb_delivery` with `fact_kinds: ["shortage", …]`). But nothing in `src/gameplay` logs a `shortage` event from markets; that fact type only comes from disaster events.
  - I could not resolve `mk:s1` to a sect name. The ids are runtime sect ids (`world_economy.gd:230-231`).
- **Why it matters:** Following the balance-depth ruling, I'm not proposing a rebalance. The point is that a permanent regional pill or treasure shortage is a ready-made opportunity for crafters and storage-bag haulers, but nothing ever tells the player it exists.
- **Proposal:**
  - When a market class stays at P_max for at least `shortage_streak_seasons` (new key in `economy.json`), log a `shortage` world fact.
  - That feeds the existing shortage errand templates and adds a "Chronic shortage" badge in `MarketWindow`.
  - Optionally, follow up on why `plan_ref` is 0 for these classes.

**P1-6: The same war is re-declared forever** (Both · Sects and geopolitics)
- **Evidence** `[sim]`:
  - Seed 11: "Phượng Minh Cung tuyên chiến với Thính Vũ Lâu, nhắm Xuyên Lâm Môn" appears in the 1210 (×2), 1220, 1230 and 1240 decades. The same pair then targets Thu Phần Các in 1250 and 1260. Each round ends in a truce; none is ever decided.
  - Seed 23: the same pair re-declares on Xuyên Lâm Môn / Thu Phần Các every decade from 1220 to 1260. The fixed world makes this recur across seeds.
- **Evidence** `[code]` (the loop):
  1. War weariness builds at about 4.6 a season against a limit of 40 (`sects_members.json:520-526`). Weariness triggers a truce long before warscore reaches the site threshold of 30 (`sect_politics.gd:2013-2028`).
  2. The truce branch of `_conclude` leaves attitudes untouched (`2392-2411`). `_end_war` sets a 15-season truce (`2424-2431`).
  3. When the truce expires, the relation goes back to `peace` (`1347-1354`).
  4. Attitudes are still at or below `feud_line`, so the pair becomes `feud` again (`1382-1383 / 1405-1406`).
  5. `_declare_wars` picks the same pair and the same goal (`1807-1876`).
- **Why it hurts** `[feel-inferred]`: The News and Chronicle feed shows the same headline every few years. Grand-strategy players read that as scripted rather than alive. It also dilutes the war-quest warscore lever the waves just wired in.
- **Proposal** (data-driven, no caps):
  - Track `war_count[pair]`.
  - Each weariness truce adds `exhaustion` to `war_odds` for that pair, and drifts attitude toward a "cold peace" by a configurable amount.
  - Repeat wars escalate their goal (site → vassal) and get a numbered name ("Second Phượng–Thính War") in the chronicle text keys.
  - Optionally, raise a player hook when a third round is declared ("the border will burn again: pick a side?").

### P2

**P2-1: Alchemy outcomes all sound the same** (Game Feel · Crafting payoff)
- **Evidence** `[code]`:
  - `craft()` returns `ok: true` even when the brew fails, with `success` and `crit` flags (`game_session.gd:3398-3406`).
  - The router's `craft`/`brew` branch is a flat `_OK_ACTION_CUES` lookup (`audio_cue_router.gd:607-611, 834-836`). `pill_brewed` maps to `craft_pill` (`722`).
  - Only refining gets the fail cue and the crit cue plus `achievement_unlock` (`803-809`).
- **Impact** `[feel-inferred]`: A failed brew plays the success clink. A crit or high-grade brew, the alchemist's jackpot, gets no sting.
- **Proposal:** Add an alchemy branch: `success:false` → `sfx_refine_crack_fail` (or a new `craft_pill_fail`); `crit` → an extra `achievement_unlock` layer, with pitch keyed to the result's `quality`.

**P2-2: Audio cues that don't match their action** (Game Feel · Audio)
- **Evidence** `[code]`: in `audio_cue_router.gd`, `equip`/`unequip` → `craft_forge` (`647-648`); `use_item` → `craft_pill` (`612`); `learn`, `learn_blueprint`, `learn_sect_diagram` and `formation_build` → `craft_talisman` (`621-626`).
- **Impact** `[feel-inferred]`: During prep, every loadout swap sounds like a forge hammer, which muddies the meaning of the real crafting cues.
- **Proposal:** Route equip/unequip to a light `ui` cue (the `tab_switch`/`slider_tick` family) or a new `equip_item`. Route learn actions to `sfx_way_unlock_guqin` or a new `learn_scroll`.

**P2-3: Story starts are still mostly tied to arrival or talking** (Gameplay · Events; carried over and still live)
- **Evidence** `[data]`: `events_stories.json` start hooks are 239 `on_arrive` + 90 `on_talk` = 329/342, the same as on 2026-12-13.
- **Partial remedy** `[code]`: the post-seclusion emergence beat tries `on_breakthrough`/`on_year_start` stories (`event_engine.gd:327-356`), but only 2 stories use those hooks.
- **Proposal:** Re-hook about 25–40 existing stories, especially sect and relationship ones, to `on_year_start`, `on_breakthrough`, `on_realm_enter` or `on_rank_change`. This is content retagging only, no new systems. Effort M.

### P3

**P3-1: The quiet-season detector matches English text** (Both · Turn feel and localization)
- **Evidence** `[code]`: `turn_controller.gd:131-141` matches substrings such as `"wounded"`, `"lifespan"`, `"breakthrough"`, `"died"` and `"bình cảnh"`. Some result lines carry no `line_meta` kind, for example the mission wound line at `game_session.gd:2077`.
- **Risk:** Once result lines are localized under ADR-0010, a wound or lifespan season could be classified as "quiet" and shown only as a toast.
- **Proposal:** Emit `line_meta` kinds (`warning`/`wound`) at those sources and drop the substring checks. Effort XS–S.

**P3-2: Middle-realm census drift** (Gameplay · Macro; observation only)
- **Evidence** `[sim]`: over 60 years, Trúc Cơ goes 844 → 1068 / 1078 (+27%) and Kết Đan goes 220 → 292 / 276 (+25–33%), while Luyện Khí falls about 7.5%. Nguyên Anh holds at 50–54 and Hóa Thần at 3–5.
- **Open question, not a finding:** your brief gives the macro target as ~27 NA / ~3 HT, but the world starts at 50 NA / 4 HT. The sim's "targets" label is hard-coded to the year-0 census (`world_sim.gd:527`). Please confirm which target is authoritative before anyone acts on the drift. Under the balance-depth ruling I'm not recommending a rebalance.

**P3-3: Great-Seat auctions sell less than half their lots** (Gameplay · Economy; observation)
- **Evidence** `[sim]` (seed 11): 245 of 524 live lots sold (46.8%). Only 39.8% of T4 lots drew at least one bidder.
- **Proposal:** Treat this as a player opportunity rather than a fix. Show "unsold, returns next cycle at a lower reserve" in the auction view.

---

## 3. What already feels great (do not regress)

1. **Combat impact.** The pieces are all there:
   - Hit-stop time dilation (`fight_screen.gd:3326-3333`).
   - A KO hold before the verdict (`3307-3319`), with `play_ko_climax` and the `ko_finisher` cue (`4482-4504`).
   - The win/loss sting lands on the verdict beat, with a guard against playing twice (`map_screen.gd:2280-2296, 9277-9291`).
2. **The Auto-Pace curve.** It eases with a smoothstep between quiet and action speeds around major events (`fight_playback.gd:170-195`). The algorithm is good; it only needs P1-1 and P1-2.
3. **Đạo Đồ planning tools.** Search with notable/keystone/mastery/capability filters, Plan Apply/Reset, a pre-commit `build_delta_reader`, and a subtree-respec preview (`dao_do_screen.gd:6-7, 37-44, 81-93`). Allocation sounds are tiered by node type: mark, notable, keystone (`audio_cue_router.gd:540-566`).
4. **The autopsy.** Missed-Cast rows seek playback to the exact moment and classify the hold reason (`fight_screen.gd:7430-7475`). Evades are split into rolled and decoy.
5. **Economy conservation.** Over 240 seasons on both seeds: |gap|max 2.8e-07, money drift −0.5%/yr (inside the band), and 0 hoard violations.
6. **Combat audio discipline.** A 6-voice cap, speed compression and silence while scrubbing (`combat_sfx_mixer.gd:16-23`). The quiet-season toast mode also cuts modal fatigue (`map_screen.gd:5600-5619`).

---

## 4. Scope limits

- **No interactive Godot session.** Every game-feel point is inferred from code (`[feel-inferred]`). I did not run GdUnit4 or `crawl_ui`.
- **The only runtime evidence is headless `world_sim.gd`:** seed 11 for 60 and 20 years, and seed 23 for 60 years, with ratings off and no player. The three world findings (P1-4, P1-5, P1-6) describe the world without a player, so a player's actions would partly change them.
- **Not audited in depth:**
  - `native/fight_core` engine internals
  - the 301 Ways node by node, and Way and Đạo Đồ content values
  - SideTree, sets and affixes beyond what's cited
  - the Beasts, Abode, Talisman and Refining windows
  - Succession and Continue mode
  - the onboarding hint catalogue
  - `FightPrepOverlay` click counts
  - the 4 uncommitted working-tree files (read the diff only)
- **Unresolved items:**
  - I couldn't map runtime market ids `mk:s1` and `mk:s7` to sect names.
  - In my first audio check, 3 files showed as "missing". That was a false positive: the script matched the `supported_extensions` strings themselves, so it is not reported.
- **Side effects:** none in the repo. The two Godot headless runs wrote only to the session scratchpad, and `git status` is unchanged at the 4 pre-existing modified files.
