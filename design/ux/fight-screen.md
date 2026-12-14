# UX Spec: Fight Screen (Duel Scroll + 2-Column Build Engine & Hidden Log Drawer)

> **Status**: **Approved (D2, 2026-12-06) — Ready for Phase 1 Implementation** *(reworks the 2026-11-30 / 2026-12-04 B2 Campaign Table layout on isolated branch `feat/fight-vfx-sfx-rework` into the user-approved **Backpack Battles Hidden Log Drawer + 2-Column Side-by-Side Build Engine** architecture: Top Duel Scroll `~44–45%` @1080p / `~41%` @720p [expanding further in `Diagram: Off`], Bottom 2-column mirrored Build Engine, and hidden-until-opened Parchment Log Drawer `[Fight Log (L)]` while preserving 100% of existing signals, tooltips, `FightPreparation`, `FightLogView`, `FormationBoard`, `CombatArtsSection`, `FightChip`, M1 Talismans, Companions/Swarms, Blind mode, and Heavenly Tribulation contracts)*
> **Author**: user + ux-designer (Phase 0 design pass, 2026-12-06; synced 2026-12-14 with `design/ux/observer-and-chronicle.md` & `ADR-0017` for Observer Spectator Replay header, `"Authoritative"` vs `"Reenactment"` badge, Zero-Mutation banner, *"Skip to Result"*, and Pin Replay)
> **Last Updated**: 2026-12-14
> **Journey Phase(s)**: Combat Resolution (aligned to HUD turn loop; no standalone `design/player-journey.md` yet)
> **Platform Target**: PC (Steam / Epic); keyboard and mouse, gamepad Partial (basic pad support, user 2026-11-22)
> **Visual Direction**: Rosewood Campaign Table (`design/art/art-bible.md` §§1–4, 7: dark rosewood board `#2A1A12`, lamp-warm parchment `#E3D4AE`–`#D8C7A0` log & trays, darkened/vignetted province place-art atmospheric backdrop inside the Duel Scroll, Palette v2 element & damage-type hues)
> **Template**: UX Spec
> **Sources**: `production/plans/fight-screen-vfx-sfx-rework.md`, `design/gdd/combat.md`, `combat-defence.md`, `combat-damage-types.md`, `effects.md`, `formations.md`, `no-spatial-fight.md`, `no-environment-conditions.md`, `talismans.md`, `spirit-beasts.md`, `thien-kiep.md`, `observer-god-mode.md` (`#50`), `design/ux/observer-and-chronicle.md`, `design/art/art-bible.md`, `design/accessibility-requirements.md`, `design/ux/interaction-patterns.md`, `design/ux/talisman-screen.md`, `design/ux/beasts-window.md`, `docs/architecture/ADR-0001`, `ADR-0005`, `ADR-0006`, `ADR-0010`, `ADR-0012`, `ADR-0013`, `ADR-0017`.
> **Simulation Boundary**: Combat events come strictly from the deterministic combat engine (`native/fight_core/` + `src/gameplay/combat/fight/`, immutable `FighterProfile`, `FightLogRow` allocated only when `log_enabled == true`, `ADR-0001`). `FightScreen` and `FightPlayback` never compute combat or mutate game state.

---

## Purpose & Player Need

The player arrives wanting two things simultaneously:

1. **Feel the xianxia spectacle of their cultivated build clashing against a rival** — seeing tall painted cultivators square off across a wide Duel Scroll backed by the world's landscape, watching rotating Ward Mandalas absorb strikes, Spirit Beasts swoop in, calligraphy banners sweep across the clash stage on grand techniques, and full-stage Domain Takeovers erupt on apex ultimates.
2. **Understand with forensic clarity why the fight went the way it did** — because fights are auto-resolved (`combat.md`: the choices that decide a fight are made before it) and strictly **1 side vs. 1 side with zero spatial positions or ranges** (`no-spatial-fight.md`), the player must still inspect every formation node firing, feed pulse, ward soak, talisman trigger, companion strike, stack/status buildup, and exact hit Breakdown.

Splitting the screen into a **generous uncluttered Duel Scroll (`~44–45%` @1080p / `~41%` @720p, expanding further in `Diagram: Off`)** for visceral 1v1 confrontation, a **spacious 2-column side-by-side Build Engine (`~42–43%` bottom)** with full-height formations on the outer edges beside compact trays on the inner edges, and a **hidden-until-opened Parchment Log Drawer (`LogDrawer`, `[Fight Log (L)]`)** for deep forensic inspection delivers both promises without cramping either the spectacle or the build mechanics—and without sacrificing Art Bible Principle 1 (*Print over paint*).

---

## Player Context on Arrival

The game sends the player here after **Fight Preparation** (`Foreseen`, `Ambush`, or `Heavenly Tribulation` via `open_fight_prep(prep_ctx)` modal overlay) or directly on a **Blind** encounter (sect ambush, unexpected hunt, skipping Fight Preparation and emitting `fight_prep_confirmed` immediately). In Foreseen and Ambush fights they have just set their arts, wards, Offense/Defense prep talismans, R8 Dao Preparation choices, *Phù Bảo* Safety Latch, and companion toggles and want to watch the build execute. Because fights are frequent from mid-game onward, the screen must remain effortless to read at `1×`, compress cleanly at `2×`/`4×`, scrub deterministically, and skip instantly with `S`.

---

## Navigation Position

- **Foreseen / Ambush / Tribulation**: World / event → Fight Preparation (`FightPrepOverlay`) → **Fight Screen** → Result screen / caller (event, map, sect, Tribulation wave view).
- **Blind**: World / event → **Fight Screen** (skips Fight Preparation) → Result screen / caller.
- **Practice / Spar**: Person window (`_open_practice_fight` / non-lethal spar) → **Fight Screen** → back to map/person on close (`closed` signal).
- **Spectator Replay (Observer / Chronicle, `#50` Rule 6 & `ADR-0017`):** Coalesced Season Pause Banner, `CharacterWindow` Biography, or `WorldLegendsWindow` (`[Spectate]`) → allowlisted `## Job.` `GameSession.replay_spectator_fight(replay_id)` via `BackgroundCall` (zero simulation mutation, zero `session.rng` draws, pre-settlement builds) → **Fight Screen** (`situation.is_spectator == true`) → returns cleanly to `MapScreen` with Observer Clock still paused and the originating Pause Banner / Biography row intact (expanding spoiler-safe consequence rows when launched from a spoiler-safe headline).
- Context-only: never opened from a standalone menu. Replays reopen the same screen starting paused at `0.0 s`.

---

## Entry & Exit Points

| Entry Source | Trigger | Context Carried |
|---|---|---|
| Fight Preparation (`Foreseen`) | `fight_prep_confirmed` ("Begin") | Both sides' loadouts, laid/carried formation (`100%` laid or `70%` carried), Offense/Defense prep toggles, R8 Dao Prep choices (`dao_prep_choices_state()`), *Phù Bảo* Safety Latch (`SAFE` / `ARMED`), per-fight companion overrides, fight request, and optional read-only visual backdrop metadata (`place_continent_id`, `region_id`) |
| Fight Preparation (`Ambush`) | `fight_prep_confirmed` ("Begin") | Both sides' loadouts with carried formations (`70%`), prep toggles, *Phù Bảo* Safety Latch (starts `SAFE`), companion overrides; foe's diagram shape shows with `"?"` nodes until each fires |
| Direct encounter (`Blind`) | Event starts Blind fight (skips Prep) | Current saved loadout as it stands; both formations carried at `50%`; Prep OFF; *Phù Bảo* governed by persistent `blind_auto_arm`; header displays `<= 24`-char `BlindBadge` (`"Blind · Prep OFF"` / `"Bất Ngờ · Tắt Chuẩn Bị"`); Combat Log opening line prints the full Blind notice; foe nodes show `"?"` until fired |
| Heavenly Tribulation (`#22`) | Wave trigger (`_on_tribulation_watch_fight`) | Multi-wave fight request carrying `tribulation_wave` / `tribulation_wave_count`, live `run_remaining[slot]` and `run_pb_charges` (`1`/wave max while `ARMED`), and `is_tribulation: true` (triggers the *Thiên Kiếp* storm Duel Scroll backdrop) |
| Practice / Spar / Replay | Preview, Spar, or `"Watch again"` | Recorded `fight` dictionary (`rows`, `a`, `b`, `winner`, `ending`, `seconds`, `engine_rules`, optional backdrop context) |
| **Spectator Replay (`#50` / `ADR-0017`)** | `[Spectate]` from Pause Banner, Biography, or World Legends (`## Job.` `replay_spectator_fight(replay_id)`) | Pre-settlement compiled fighter builds, `is_spectator: true`, `replay_id`, `replay_kind ∈ {"authoritative", "reenactment"}`, `pinned: bool`, `pinned_count: int`, `pinned_cap: 8`, historical date `(year, season)`, and recorded `winner_id` (guaranteed to match replay winner; zero `WorldDB` or `session.rng` mutation) |

| Exit Destination | Trigger | Notes |
|---|---|---|
| Caller / Result screen | Fight ends (`ended() == true`) and player clicks `"Back to the map (Esc)"` or presses `Esc`; or player skips with `S` | Outcome is fixed before playback; skipping changes nothing; Post-Fight `Talismans Used` summary and Hit Breakdown stay inspectable while ended |
| Settings-only menu | `Esc` while mid-fight (when Breakdown and pinned tooltips are closed) | Emits `settings_requested`; never flees or exits mid-fight (escape is a combat rule blocked by **Bound** *Phược Thân*, never a UI button) |

### Preserved Public Signal & API Contract (`src/ui/fight/fight_screen.gd`)

Phase 1 refactor **must preserve** every existing signal and public method signature:

- **Signals:** `settings_requested`, `closed`, `formation_diagram_toggled(shown: bool)`, `fight_prep_changed(action: String, params: Variant)`, `fight_prep_confirmed`.
- **Core entrypoints & state getters:** `apply_theme()`, `configure()`, `refresh_locale()`, `open_fight(fight, situation)`, `open_fight_prep(prep_ctx)`, `close_fight_prep()`, `set_fight_prep_odds()`, `is_fight_prep_open()`, `dao_prep_choices_state()`, `has_dao_prep_section()`, `toggle_inspect_mode()`, `is_inspect_mode()`, `ended()`, `close_screen()`, `set_reduced_motion()`, `set_colourblind()`, `is_colourblind()`, `set_show_formation_diagram()`, `is_showing_formation_diagram()`, `diagram_toggle_button()`, `art_slots(side)`, `chips(side, row)`, `companion_strip(side)`, `companion_tiles(side)`, `companion_overflow_chip(side)`, `recent_companion_flash_count()`, `talisman_slots(side)`, `phu_bao_slot(side)`, `talismans_used_lines()`, `log_view()`, `log_line_side(id)`, `log_button(key)`, `set_log_mode(mode)`, `set_log_filter(key, on)`, `art_filter()`, `toggle_art_filter()`, `clear_art_filter()`, `open_hit_breakdown()`, `close_hit_breakdown()`, `is_hit_breakdown_open()`, `hit_breakdown_panel()`, `compute_float_numbers()`, `step_hp_lag(delta)`.
- **New Phase 1 public hooks:** `set_log_open(open: bool)`, `is_log_open() -> bool`, `log_drawer_button() -> Button`, `vfx_anchors() -> Dictionary` (returns the named anchor contract for Phase 2 `FightVfxLayer`).

---

## Layout Specification

### Visual Direction & Art Bible Guardrails

Built in the **Rosewood Campaign Table** palette (`design/art/art-bible.md` §§1–4, 7): dark rosewood board (`#2A1A12`) framing the top header strip, Duel Scroll border, bottom 2-column Build Engine panels, playback bar, and centered Parchment Log Drawer (`LogDrawer`); lamp-warm parchment (`#E3D4AE`–`#D8C7A0`) for readable trays and the Fight Log parchment inset; `#1E2227` dark frames and `#0B0D10` dark icon/badge plates.

- **Art Bible Principle 1 (*Print over paint*)**: All mechanical numbers (HP, Linh Lực, Ward/Body Shields, floating damage/heal/Blood-Essence numbers, key stats, corner stock/charge badges, timestamps) are crisp engine-drawn tabular numerals (`Literata tnum`) on high-contrast troughs, plates, or outlines — never obscured by place-art backdrops or combat VFX masks.
- **Art Bible §4 contrast bans (mandatory)**:
  - **No brass `#C9A25A` text on parchment** (`#E3D4AE`–`#D8C7A0`; use gilt `#5E4316` or ink `#2B2118`).
  - **No dark cinnabar `#84191B` on dark wood** (`#2A1A12`–`#40291B`; measures `1.9:1`; use light cinnabar `#E88A78` or bone `#E8D9B5`).
  - **Dark icon chips (`#0B0D10`) behind all §7.5 icons** (`dtype`, element, companion) rendered on parchment Fight Log lines beside `#2B2118` ink text.
  - **Floating damage/ward/crit/status numbers** always draw a `#140D08` outline (`4–5 px`) + `#0B0604` drop shadow (or `#1A0F0A` dark plate for `Blocked` / `"-N Blood-Essence"`) so they retain `>= 4.5:1` contrast over any place painting, Domain wash, or VFX glow.
- **Pure Visual Atmosphere (`no-environment-conditions.md`, Combat Rule 26)**: The Duel Scroll's province place-painting backdrop is **100% decorative visual atmosphere**. It reads only optional visual location metadata (`place_continent_id` / `region_id` / `is_tribulation`) and **never** injects terrain, biome, weather, or spirit-vein modifiers into combat simulation.
- **Strictly 1v1 Non-Spatial (`no-spatial-fight.md`)**: The wide open Clash Stage (`~810–820 px` @1080p / `~450 px` @720p with `40 px` / `24 px` Duel Scroll outer portrait insets) is an expressive confrontation canvas between Side A (left) and Side B (right) — never a spatial grid, lane, distance meter, or multi-fighter battlefield. While `LogDrawer` is closed, the Duel Scroll stays **completely clean** (no ticker strip cluttering it — VFX, W1 Forward *Hộ Trận* Ward Barriers, floating numbers, and Tier-2/3 art name ribbons tell the story).

### Vertical Budget Allocation

| Band | `1920 × 1080` (`Diagram: On`) | `1280 × 720` (`Diagram: On`) | `Diagram: Off` (Straight-Line Arts Box) | `LogDrawer` Open (`z_index = 18`) |
|---|---|---|---|---|
| **Header Strip** (`HeaderStrip`, carved rosewood) | `48–52 px` (~4.8%) | `42 px` (~5.8%) | Unchanged | Dimmed behind backdrop scrim |
| **Duel Scroll** (`DuelScrollPanel`, top stage) | **`~470–480 px` (~44–45%)** (`200×250` portraits, `~860–940 px` Clash Stage) | **`~290–300 px` (~41%)** (`145×180` portraits, `~460–520 px` Clash Stage) | **Expands dynamically to `~55–58%` (`~595–625 px`) @1080p / `~48–50%` (`~345–360 px`) @720p** | Remains live behind dark scrim (`Color(0.05, 0.03, 0.02, 0.55)`); never squashed |
| **Bottom Build Engine** (`BuildEngineRow`, 2 mirrored bays) | **`~450–465 px` (~42%)**, two equal halves (`~935 px` W each) | **`~305–315 px` (~43%)**, two equal halves (`~620 px` W each) | Compacts vertically: full-bay-width **`CombatArtsSection`** (`48×48` square row) stacked above `LowerTrays` | Remains live behind scrim; click-to-filter still works |
| **Playback Strip** (`PlaybackStrip`, carved rosewood) | `48–52 px` (~4.8%) *(hosts `LogDrawerBtn`)* | `42 px` (~5.8%) *(hosts `LogDrawerBtn`)* | Unchanged | Always accessible / `L` & `Esc` toggle drawer |
| **Parchment Log Drawer** (`LogDrawer`, overlay) | Hidden by default (`is_log_open() == false`) | Hidden by default (`is_log_open() == false`) | Hidden by default (`is_log_open() == false`) | Centered `LogWindow` **`~700–780 px` W × `~78%` viewport H** above scrim |

---

### ASCII Wireframes

#### 1. Default State — `1920 × 1080` (`Diagram: On`, `LogDrawer` Closed)

```
┌──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ Kết Đan · Foreseen  [Blind·Prep OFF] [Wave 2/3·PB 2/3]  ⏱ 23.4 s · Pulse 23 [Playing] [Diagram: On]   (Result)  │ ← Header (~50px)
├──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│ ╔═══════════════════════════════════════════ DUEL SCROLL (~475 px, ~44–45%) ═══════════════════════════════════╗ │
│ ║  [Darkened/vignetted assets/art/places/<id>.webp backdrop — pure atmosphere, zero combat rules]              ║ │
│ ║  (Completely clean stage when LogDrawer is closed — zero ticker strips)                                      ║ │
│ ║  ╭─WardMandala─╮  Vô Danh (You)    [Blocked]                                  [−1,240 🔥]    Doãn Ngọc Hành  ║ │
│ ║  │ ┌─────────┐ │  ▓▓▓▓▓▓▓▓▓▓░░  Health 72%                                    Health 41%  ░░░░▓▓▓▓▓▓▓  ╭─WM─╮║ │
│ ║  │ │ Portrait│ │  ▒▒▒ Body │ ▔▔▔▔ Ward                                        Ward ▔▔▔▔ │ Body ▒▒▒    │┌──┐│║ │
│ ║  │ │ 200×250 │ │  ████████░░░▒  Linh lực               OPEN CLASH STAGE       Linh lực  ░░░░████████  ││P2││║ │
│ ║  │ │(top-crop│ │  [Composed] [PB ▓▓░ 1.2s]            (~860–940 px wide)      [Pressing]              ││200││║ │
│ ║  │ │ rosewood│ │                                 (1v1 non-spatial VFX canvas)                         ││×250│║ │
│ ║  │ │ + brass)│ │  [🐾][🐞] Sidekick Emblems      Tier 0–2 strikes, sigils &       Sidekick Emblems[🐾]│└──┘│║ │
│ ║  │ └─────────┘ │  (collapses 0px if none)        Calligraphy Art Name Ribbon                          ╰────╯║ │
│ ║  ╰───[Down]────╯                                                                                       [Down]║ │
│ ╚══════════════════════════════════════════════════════════════════════════════════════════════════════════════╝ │
├────────────────────────────────────────────────────────┬─────────────────────────────────────────────────────────┤
│ PLAYER BAY (~935 px W × ~460 px H)  [Outer-Edge Mirror]│ FOE BAY (~935 px W × ~460 px H)    [Exact Mirror]       │
│ ┌─ FormationBoard (~46% W ──┬─ LowerTrays (~54% W ───┐ │ ┌─ LowerTrays (~54% W ───┬─ FormationBoard (~46% W ───┐ │
│ │  full bay H ~380–400 px)  │  inner right edge)     │ │ │  inner left edge)      │  outer right edge,         │ │
│ │ FORMATION · Ngũ Hành 100% │ WARDS [⛨][⛨] ITEMS[⚱][⚱]│ │ │ ITEMS[⚱][⚱] WARDS [⛨][⛨]│  full bay H ~380–400 px)   │ │
│ │         (+◈1)             │                        │ │ │                        │ FORMATION · Thất Tinh 70%  │ │
│ │        ↗     ↘            │ BUFFS      │ DEBUFFS   │ │ │ DEBUFFS    │ BUFFS     │         (+◈1)              │ │
│ │  (?◈4)—(+◈0)—(−◈2)        │ 🔥×6 🌿×3  │ ❄×2       │ │ │ 🔥×12      │ ⚙×4       │        ↗     ↘             │ │
│ │        ↖     ↙            │                        │ │ │                        │  (?◈4)—(?◈0)—(?◈2)         │ │
│ │         (+◈3)             │ STATUS     │ KEY STATS │ │ │ KEY STATS  │ STATUS    │        ↖     ↙             │ │
│ │  (generous ~34px radius   │ ●●○Twin    │ Ward Blk  │ │ │ Ward Blk   │ [Bound]   │         (?◈3)              │ │
│ │   medallions, feed arcs)  │ [Composed] │ Evd  Crit │ │ │ Evd  Crit  │ [Pressing]│  ("?" in Ambush/Blind      │ │
│ │                           │ [PB ▓▓░]   │           │ │ │            │ [Esc ▓▓░] │   until each art fires)    │ │
│ │ plain [◈5][◈6]            │ COMP [🐾][🐞][🐾] [+2] │ │ │ [+1] [🐾][🐞]    COMP  │                            │ │
│ └───────────────────────────┴────────────────────────┘ │ └────────────────────────┴────────────────────────────┘ │
├────────────────────────────────────────────────────────┴─────────────────────────────────────────────────────────┤
│  ◀◀  ▶ Play / ⏸ Pause  ▶▶  [1×][2×][4×]  Skip (S)  ──────◆───────────  23.4 / 41.2 s  [Fight Log (L)]  [Back]    │ ← Playback (~50px)
└──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

#### 2. Compact Floor — `1280 × 720` (`Diagram: On`, `_is_short_screen() == true`, `LogDrawer` Closed)

```
┌───────────────────────────────────────────────────────────────────────────────────────────────┐
│ Kết Đan · Blind [Bất Ngờ·Tắt Chuẩn Bị] ⏱ 12.0s · Pulse 12 [Paused] [Diagram: On]             │ ← Header (42px)
├───────────────────────────────────────────────────────────────────────────────────────────────┤
│ ╔═══════════════════════════════ DUEL SCROLL (~295 px, ~41%) ═══════════════════════════════╗ │
│ ║ ╭─WM─╮ Vô Danh (You) [Blocked]                    [−840 ⚡]    Doãn Ngọc Hành    ╭─WM─╮   ║ │
│ ║ │145 │ ▓▓▓▓▓▓░░ HP 72%                                         HP 48% ░░▓▓▓▓▓▓   │145 │   ║ │
│ ║ │×180│ ▒▒Body│▔▔Ward            OPEN CLASH STAGE               Ward▔▔│Body▒▒     │×180│   ║ │
│ ║ │bust│ ██████░░ Linh lực        (~460–520 px wide)             Linh lực ░░████   │bust│   ║ │
│ ║ │    │ [🐾][🐞] (28px emblems)                                 (28px) [🐾]       │    │   ║ │
│ ║ ╰────╯                                                                           ╰────╯   ║ │
│ ╚═══════════════════════════════════════════════════════════════════════════════════════════╝ │
├───────────────────────────────────────────────┬───────────────────────────────────────────────┤
│ PLAYER BAY (~620 px W × ~310 px H)            │ FOE BAY (~620 px W × ~310 px H)               │
│ ┌─ FormationBoard (~46% ┬─ LowerTrays (~54% ┐ │ ┌─ LowerTrays (~54% ┬─ FormationBoard (~46% ┐ │
│ │  outer left, ~260px H)│  inner right,     │ │ │  inner left,      │  outer right, ~260px) │ │
│ │ FORMATION · 50%       │  scroll-safe wrap)│ │ │  scroll-safe wrap)│ FORMATION · 50%       │ │
│ │    (21px round        │ WARDS[⛨]|ITEMS[⚱] │ │ │ ITEMS[⚱]|WARDS[⛨] │   ("?" unknown        │ │
│ │     nodes, generous   │ BUFFS   | DEBUFFS │ │ │ DEBUFFS | BUFFS   │    nodes until        │ │
│ │     vertical room)    │ 🔥×4    | ❄×1     │ │ │ 🔥×6    | ⚙×2     │    each fires)        │ │
│ │                       │ STATUS  | W/B/E/C │ │ │ W/B/E/C | STATUS  │                       │ │
│ │                       │ COMP [🐾] (0px if)│ │ │ (0px if) [🐾] COMP│                       │ │
│ └───────────────────────┴───────────────────┘ │ └───────────────────┴───────────────────────┘ │
├───────────────────────────────────────────────┴───────────────────────────────────────────────┤
│ ◀◀ ▶ ▶▶ [1×][2×][4×] Skip(S) ──────◆────────────  12.0 / 28.4 s  [Fight Log (L)] [Back (Esc)] │ ← Playback (42px)
└───────────────────────────────────────────────────────────────────────────────────────────────┘
```

#### 3. `Diagram: Off` Mode — Straight-Line Arts Box Mode (`1920 × 1080` / `1280 × 720`)

```
┌──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ Kết Đan · Foreseen                     ⏱ 23.4 s · Pulse 23  [Playing]  [Diagram: Off]                            │ ← Header
├──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│ ╔═══════════════════════════════════ EXPANDED DUEL SCROLL (~55–58% @1080p / ~48–50% @720p) ════════════════════╗ │
│ ║  (Compacting the bottom engine dynamically yields extra vertical grandeur for portraits, place art & VFX)    ║ │
│ ║  ╭─WardMandala─╮  Vô Danh (You)                                                      Doãn Ngọc Hành  ╭─WM─╮  ║ │
│ ║  │  200×250 /  │  ▓▓▓▓▓▓▓▓▓▓░░ HP 72%            EXTRA-TALL CLASH STAGE            HP 41% ░░░▓▓▓▓▓▓  │200×│  ║ │
│ ║  │  145×180    │  ████████░░░  Linh lực                                            Linh lực ░░█████  │250 │  ║ │
│ ║  ╰─────────────╯                                                                                     ╰────╯  ║ │
│ ╚══════════════════════════════════════════════════════════════════════════════════════════════════════════════╝ │
├────────────────────────────────────────────────────────┬─────────────────────────────────────────────────────────┤
│ PLAYER BAY (Compact Vertically)                        │ FOE BAY (Compact Vertically, Mirrored)                  │
│ ┌─ CombatArtsSection (full bay width, 48×48 boxes) ──┐ │ ┌─ CombatArtsSection (full bay width, 48×48 boxes) ───┐ │
│ │ ARTS:  [◈0] [◈1] [◈2] [◈3] [◈4] [◈5]               │ │ │              [◈5] [◈4] [◈3] [◈2] [◈1] [◈0]  :ARTS │ │
│ └────────────────────────────────────────────────────┘ │ └─────────────────────────────────────────────────────┘ │
│ (ClassicModeSpacer collapsed 0px above LowerTrays)     │ (ClassicModeSpacer collapsed 0px above LowerTrays)      │
│ WARDS [⛨][⛨] │ ITEMS [⚱][⚱] │ BUFFS 🔥×6 │ DEBUFFS ❄×2 │ DEBUFFS 🔥×12 │ BUFFS ⚙×4 │ ITEMS [⚱][⚱] │ WARDS [⛨][⛨] │
│ STATUS [Composed] │ KEY STATS (W/B/E/C) │ COMP [🐾]    │ COMP [🐾] │ KEY STATS (W/B/E/C) │ STATUS [Pressing]     │
├────────────────────────────────────────────────────────┴─────────────────────────────────────────────────────────┤
│  ◀◀  ▶ Play / ⏸ Pause  ▶▶  [1×][2×][4×]  Skip (S)  ──────◆───────────  23.4 / 41.2 s  [Fight Log (L)]  [Back]    │ ← Playback
└──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

#### 4a. Hidden-Until-Opened Parchment Log Drawer (`LogDrawer`, `z_index = 18`) & `HitBreakdownPanel` (`z_index = 20`)

```
┌──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ ░░░░░░░░░░░░░░ [Subtle dark backdrop scrim Color(0.05, 0.03, 0.02, 0.55) — click outside / L / Esc closes] ░░░░░ │
│ ░░                    ╔═══════════════════ LogWindow (~700–780 px W × ~78% viewport H) ═══════════════════╗   ░░ │
│ ░░                    ║  FIGHT LOG                 [Summary | Full (M)]                  [Close Log (×)]  ║   ░░ │
│ ░░                    ║  Show: [You][Foe][Damage][Arts][Companions][Stacks][Status][Feeds][Linh lực]      ║   ░░ │
│ ░░                    ║  ┌─ LogArtFilterBanner (when filtered by slot/companion click) ── [Show all] ──┐  ║   ░░ │
│ ░░                    ║  ┌─ LogParchmentInset (FightLogView, lamp-warm #EFE9D8 parchment) ─────────────┐  ║   ░░ │
│ ░░                    ║  │ ★ Knockout: you won (41.2 s)                                                │  ║   ░░ │
│ ░░                    ║  │   Top reasons: 1. Twin Flame Echo (44%) · 2. Low Linh lực · 3. ...          │  ║   ░░ │
│ ░░                    ║  │ 41.0  You ◈ Nine Heavens Flame [🔥] 3,420                                   │  ║   ░░ │
│ ░░                    ║  │       ↳ ward shattered · 2,910 to Health   (click -> HitBreakdownPanel z=20)│  ║   ░░ │
│ ░░                    ║  │ 40.4  Foe ◈ Ironwall Ward broken                                            │  ║   ░░ │
│ ░░                    ║  │ 39.8  [Beast] Thanh Loan [⚡] 610 lightning                                 │  ║   ░░ │
│ ░░                    ║  │ ... (spacious 18–24+ lines, clean reading, zero cramping at 1080p & 720p)   │  ║   ░░ │
│ ░░                    ║  └─────────────────────────────────────────────────────────────────────────────┘  ║   ░░ │
│ ░░                    ║  [▾ Talismans Used] (visible when ended)                                          ║   ░░ │
│ ░░                    ║    • Fire Slip ×2 fired (1 preserved) · Phù Bảo 3/3 → 2/3 · Blood-Essence: 140 HP ║   ░░ │
│ ░░                    ╚═══════════════════════════════════════════════════════════════════════════════════╝   ░░ │
│ ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░ │
│  ◀◀  ▶ Play  ▶▶  [1×][2×][4×]  Skip (S)  ───────────────────◆   41.2 / 41.2 s  [● Fight Log (L)]  [Back (Esc)]   │
└──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

#### 4b. Post-Fight Result Overlay Banner (`ResultOverlayBanner`, inside Duel Scroll when `ended() == true` & `LogDrawer` Closed)

```
┌──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ ╔═══════════════════════════════════════════ DUEL SCROLL (Ended State) ════════════════════════════════════════╗ │
│ ║  ╭─WM─╮  Vô Danh (You)             ╔═════════════════════════════════════════════╗         Doãn Ngọc Hành    ║ │
│ ║  │200×│  ▓▓▓▓▓░░ Health 48%        ║       ★  KNOCKOUT: YOU WON (41.2 s)  ★      ║    Health 0%  ░░░░░░░░    ║ │
│ ║  │250 │  ████░░  Linh lực          ║  1. Twin Flame Echo dealt 44% of foe damage ║    Linh lực   ░░░░████    ║ │
│ ║  │    │                            ║  2. Foe spent 62% of fight low on Linh lực  ║                ╭──────╮   ║ │
│ ║  │    │                            ║  3. Fire was 58% of damage taken            ║                │ [Down]   ║ │
│ ║  ╰────╯                            ║  [ Open Fight Log (L) ] [ Back to map (Esc) ]║               ╰──────╯   ║ │
│ ║                                    ╚═════════════════════════════════════════════╝                           ║ │
│ ╚══════════════════════════════════════════════════════════════════════════════════════════════════════════════╝ │
└──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

#### 5. Tier-3 Domain Takeover Cut-In State (Apex Ultimates & Heavenly Tribulation)

```
┌──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ Hóa Thần · Foreseen              ⏱ 18.4 s · Pulse 18  [Playing]  [Diagram: On]                                   │ ← Header
├──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│ ╔═══════════════════════ DUEL SCROLL — TIER-3 DOMAIN TAKEOVER (0.75–1.10s @1×) ════════════════════════════════╗ │
│ ║ ░░░░░░ [Place backdrop dimmed 70% + flooded with 512×256 panoramic Domain mask tinted in Element Hue] ░░░░░░ ║ │
│ ║ ░                                                                                                          ░ ║ │
│ ║ ░ ╭══HERO GLOW══╮  Vô Danh (You)                     ╔══════════════════════════════╗       Doãn Ngọc Hành ░ ║ │
│ ║ ░ ║ ┌─────────┐ ║  ▓▓▓▓▓▓▓▓▓░░ Health 78%            ║  ✦  CỬU TIÊU LÔI VỰC  ✦     ║  Health 34% ░░░▓▓▓▓  ░ ║ │
│ ║ ░ ║ │ CASTER  │ ║  ██████░░░░  Linh lực              ║  Nine Heavens Thunder Domain ║  Linh lực ░░░░█████  ░ ║ │
│ ║ ░ ║ │ 200×250 │ ║                                    ╚══════════════════════════════╝  ╭─CRACKING─╮        ░ ║ │
│ ║ ░ ║ │ (rim    │ ║      ⚡ [Beat 1: Charge Mandala] ──▶ [Beat 2: Full-Stage Barrage] ──▶│┌────────┐│        ░ ║ │
│ ║ ░ ║ │  bloom) │ ║                                         [Beat 3: Impact Shatter      ││ TARGET ││        ░ ║ │
│ ║ ░ ║ └─────────┘ ║                                          + 40ms hit-stop + 4px shake]││ −4,820 ││        ░ ║ │
│ ║ ░ ╰═════════════╯                                     (Audio: Hero SFX + -4 dB music)  │└────────┘│        ░ ║ │
│ ║ ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░╰─SHATTER──╯░░░░░░░░░ ║ │
│ ╚══════════════════════════════════════════════════════════════════════════════════════════════════════════════╝ │
├────────────────────────────────────────────────────────┬─────────────────────────────────────────────────────────┤
│  (Bottom 2-Column Build Engine stays 100% crisp, unshaken, and readable — Art Bible Principle 1)                 │
├────────────────────────────────────────────────────────┴─────────────────────────────────────────────────────────┤
│   ◀◀   ⏸ Pause   ▶▶   [1×] [2×] [4×]   Skip to result (S)   ─────◆─────────────  18.4 / 36.0 s  [Fight Log (L)]  │ ← Playback
└──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

*(Under `reduced_motion`, Tier-3 Domain Takeover replaces hit-stop, scroll shake, and flash strobes with a clean soft backdrop dim, steady gilded Brush-Stroke Cut-In Banner fade, and readable callout numbers.)*

---

## Detailed Zone Specifications

### 1. Header Strip (`HeaderStrip`)

Carved dark rosewood strip (`_strip_row`, `48–52 px` @1080p, `42 px` @720p) with continuous `#1A0F0A` `StripScrim` so bar text never competes with carved fretwork:

- **Left cluster:** Situation title (`_situation`, `WoodHeading`), conditional `BlindBadge` (`<= 24` chars, `"Blind · Prep OFF"` / `"Bất Ngờ · Tắt Chuẩn Bị"`), conditional `TribulationWaveBadge` (`"Wave X/Y · PB C/M"`), conditional **`SpectatorModeBadge`** (strictly when `is_spectator == true`: displays **`"Authoritative"`** for live forced-duel transcripts OR **`"Reenactment"`** for outcome-conditioned deterministic reconstructions of abstract seasonal world rolls, paired with `Y<year> <Season>`), conditional **`SpectatorReadOnlyPill`** (`"Spectator Replay · Read-Only"` — zero-mutation notice with tooltip confirming world history & RNG are untouched), conditional `InspectModeBadge` (`"Inspect (R3)"`), fight clock (`_clock`), pulse counter (`_pulse`), `PlaybackPill` (`Paused` / `Playing` / `Ended`), and `DiagramToggle` (`Diagram: On` / `Diagram: Off`).
- **Center cluster:** Ending result (`_result`, e.g., `"Knockout: you won"`) appears only when `ended() == true`, costing zero extra vertical height.
- **Right cluster:** `_foe_realm` remains hidden (`visible = false`; fighter realm lives inside each fighter's `FighterCardView` dossier tooltip to keep the single-row header uncluttered at `1280×720`). In Spectator Replay mode (`is_spectator == true`), mounts a compact wood-and-brass **`[★ Pin Replay (N/8)]`** toggle button (`PinReplayBtn`, `>= 32×32` layout px) preserving this fight outside the `32`-entry rolling replay buffer (cap `8` pinned replays; polite toast if full); **`[Skip to Result (S)]`** (`_skip_btn`) remains prominent in `PlaybackStrip` so viewers can jump straight to the outcome at any moment.

### 2. Duel Scroll (`DuelScrollPanel`, ~44–45% @1080p / ~41% @720p; expands in `Diagram: Off`)

A carved rosewood-and-brass framed panoramic stage spanning the full screen width (`1896 px` @1080p, `1260 px` @720p) housing both fighters, their vitals, and the central open Clash Stage. In `Diagram: On` mode it occupies **`~470–480 px` (~44–45%)** at `1920×1080` and **`~290–300 px` (~41%)** at `1280×720`. When `DiagramToggle` switches to **`Diagram: Off`** (straight-line arts box mode), compacting the bottom engine lets `DuelScrollPanel` expand dynamically to **`~55–58%` @1080p / `~48–50%` @720p**. While `LogDrawer` is closed, the Duel Scroll remains **completely clean** — zero scrolling ticker strips cluttering the canvas.

#### 2a. Atmospheric Place-Painting Backdrop (`PlaceBackdropRect`)

- **Asset Source:** Reads optional visual context from the `fight` dictionary (`place_continent_id: int`, `region_id: String`, `is_tribulation: bool`). When `place_continent_id >= 0`, loads the `1536×864` WebP painting via `PortraitPicker.place_painting(place_continent_id)` (`assets/art/places/<continent_id>.webp`).
- **Fallback Chain (graceful, never shows `PlaceholderArt` stripes on backdrop):**
  1. **Heavenly Tribulation (`is_tribulation == true` or `tribulation_wave > 0`):** Overrides with a deep storm-slate *Thiên Kiếp* atmospheric gradient shader (cold near-black `#0D1018` sky, slow subtle drifting storm-cloud noise, restrained thunder-violet rim horizon; static gradient under `reduced_motion`).
  2. **Named Place Painting:** `assets/art/places/<continent_id>.webp` (`STRETCH_KEEP_ASPECT_COVERED`, centered).
  3. **Regional Fallback:** If `place_continent_id` has no painting, falls back to a regional palette wash keyed by `region_id` (or neutral dark mountain-ink wash `#1A1410` → `#261B14`).
- **Atmospheric Vignette & Darkening Shader:** Desaturates the place painting by `~35%`, darkens exposure to `~35–42%` luminance, and applies a heavy radial + top/bottom edge vignette (`#120B07`) so Art Bible Principle 3 (*Quiet table, loud build*) and Principle 1 (*Print over paint*) hold: painted portraits, HP/Qi bars, floating numbers, and luminous element VFX always dominate contrast over the background.
- **Zero Mechanical Rules (`no-environment-conditions.md`):** The backdrop is strictly read-only visual atmosphere; it displays no biome buff badge and never alters combat math.

#### 2b. Tall Vertical Bust Portraits (`PortraitAnchorA` / `PortraitAnchorB`)

- **Dimensions & Aspect:** Native portraits in `assets/portraits/{cast,type}/*.webp` are `1024×1536` (2:3 vertical). The Duel Scroll renders them as tall carved vertical bust frames:
  - **`1920 × 1080`:** **`200 × 250 px`** (`0.80` aspect, top-cropped via `Illustrated.portrait_frame` so heads and upper robes never slice off).
  - **`1280 × 720` (`_is_short_screen()`):** **`145 × 180 px`** (top-cropped via `Illustrated.portrait_frame`).
- **Frame & Fallback:** Carved dark rosewood inset (`#1A110B`) with `2 px` antique-brass border (`#C9A25A`), subtle corner fittings (kept strictly at corners, never over face), and side-colour interior accent (`#A8D0FF` / `#284177` Player vs. `#FFB890` / `#7A300C` Foe, or Okabe-Ito `#56B4E9` / `#F09248` in colourblind mode). When a named character has no installed portrait yet, renders `PlaceholderArt.make(...)` per `ui-code.md`.
- **Interactivity & States:**
  - Keeps `PortraitWrap` (`FOCUS_ALL`, `MOUSE_FILTER_STOP`), `PortraitRingOverlay` (warm brass hover highlight + Rosewood double focus ring), and `TooltipLayer` binding to the live **`FighterCardView`** dossier hover card (via hover, `Q`/`F2`, or gamepad `R3` Inspect).
  - Overlaid **`DownPill`** (`#84191B` fill, `#C9A25A` rim, `#E8D9B5` text) anchors cleanly at bottom-center when `st.down == true`, desaturating the portrait.
  - Supports **Portrait Juice** during Tier 1–3 strikes (subtle horizontal lunge toward Clash Stage on cast, brief recoil + rim flash on hit, caster hero-glow during Tier-3 Domain Takeover; all suppressed under `reduced_motion`).

#### 2c. Unobstructed Vitals & Callout Stack (`UnitInfoVBox`)

Anchored immediately inward of each fighter's vertical portrait inside the Duel Scroll (left-aligned for Side A, mirrored right-aligned for Side B), seated over a subtle translucent dark rosewood backing scrim (`Color("#160E09", 0.72)`) so printed numbers never sit directly on busy landscape detail:

1. **`NameCalloutRow`:** Fighter Name (`FighterNameLabel`, `WoodHeading`, triggers `FighterCardView` dossier on hover) + `CalloutLane` (`Blocked` / `"-N Blood-Essence"` high-contrast dark plates).
2. **`Health` (`FightStatBar`):** `24 px` @1080p (`22 px` @720p), `#C04040`, warm-gold trailing damage-lag bar (`hp_lag_hold_ms: 150`, `hp_lag_drain_ms: 600`), crisp tabular printed `cur / max (pct%)`.
3. **`ShieldBarsRow` (collapsible):** Side-by-side `BodyShieldBar` (`#735022` darkened) & hatched `WardShieldBar` (`#7AB8D8`, `hatched = true`), `18 px` @1080p (`16 px` @720p). **Collapses completely (`0 px`)** when neither shield exists; single active shield expands full width.
4. **`Linh lực` (`FightStatBar`):** `22 px` @1080p (`20 px` @720p), `#1F5498` azure with `#F8F4EC` crisp text and hatched reserved-share lock segment (covering both wards' and formation's reservation).
5. **Compact Stance / Channel Quick-Read (optional single-line pill row below Linh lực when active):** Mirrors active high-priority combat states (`Composed` / `Pressing` / `Bound` / `pb_windup` / `Escape`) while full detailed chip trays remain in the Build Engine below.

#### 2d. Option B Rectangular Portrait Ward Barrier Frame & Reactive Ward Mandala (`WardRingAnchorA` / `WardRingAnchorB`)

- **Persistent Rectangular Portrait Barrier Frame (`WardRingAnchorA` / `WardRingAnchorB`):** Anchored inside `WardBarrierLayer` (`z_index = 4`, strictly above `DuelScrollContent` `z=2` & portraits `z=3`, strictly below `VfxStage` `z=5`) **wrapping symmetrically and evenly around the outer edge of `PortraitAnchorA` / `PortraitAnchorB`** (`portrait_rect.grow(14.0)` -> `228×278 px` @1080p; `portrait_rect.grow(10.0)` -> `165×200 px` @720p; `FighterBay` separation `16 px` @1080p / `12 px` @720p so there is **ZERO overlap on `UnitInfoScrim`** and **0% interior coverage inside the portrait face**). Keeps the open Clash Stage `100%` unobstructed at idle and during panoramic Domain Takeovers!
- **Shader Craft (`vfx_ward_mandala.gdshader`):** Rounded-rectangle SDF elemental energy border hugging the antique-brass portrait rim with soft outward aura glow, slowly flowing directional qi wisps along the rectangular perimeter, and subtle glowing Daoist corner talisman accents at all 4 corners.
- **Reactive Ornate Ward Mandala Flash-on-Raise / Absorb / Shatter (`FightVfxLayer`):** Preserves the `512×512` HD Bagua / Lotus Ward Mandala masks (`11_ward_bagua`, `12_ward_lotus`, and per-ward masks) as **momentary reactive VFX** that NEVER linger at idle:
  - **Absent / Down (`ward_shield <= 0` and no active standing ward):** `WardRingAnchor` hidden (`visible = false`), costing zero visual clutter.
  - **Active (`> 30%` ward shield):** Sleek luminous rectangular barrier frame with gently flowing perimeter qi wisps, tinted by the active ward's element/ward recipe (or bone-grey `#BFB39A` for `kim_cuong` / silver-blue `#7AB8D8` default). In colourblind mode, adds a distinct double-dashed geometric perimeter pattern so it never relies on hue alone.
  - **Raise / Absorb Deflection (`trigger_ward_raise` / `trigger_ward_absorb`):** Pulses a crisp outward luminous ripple around the rectangular frame and spawns a sleek, translucent (`~0.72` opacity, `~0.38 s`) transient **Ward Mandala deflection seal** (`vfx_ink_dissolve`) beside the portrait's inner edge facing the Clash Stage (`portrait_center + Vector2(±75, 0)` @1080p); ward-absorbed hits route their impact spark cleanly to the portrait's inner edge (`±55 px`) so strike and seal meet cleanly without obscuring the portrait face.
  - **Low Shield (`<= 30%` remaining):** Unmistakable glowing amber/gold diagonal fracture cracks slicing across the rectangular barrier edges so low shield reads immediately at a glance.
  - **Shatter Burst (`trigger_ward_shatter` on `shield_broken` / ward reaching `0`):** Rectangular barrier perimeter breaks cleanly into outward-flying segments while a dramatic radial **Ward Mandala Shatter burst** (`vfx_ward_shatter` on the `512×512` Bagua / Lotus mask) erupts at the target portrait's inner edge + bespoke ElevenLabs ward-shatter SFX (`CombatSfxMixer`).
  - **Reduced Motion:** Static crisp rectangular barrier frame (no perimeter qi flow, no shard scatter; low-shield shows static amber-cracked frame; raise/absorb/shatter downgrade to calm fading translucent seals).

#### 2e. Spirit Beast / Swarm Sidekick Emblems (`SidekickAnchorA` / `SidekickAnchorB`)

- Anchored beside the inner-lower shoulder of each fighter's vertical portrait (`36 × 36 px` @1080p, `28 × 28 px` @720p, up to 3 emblems + `+N` pip; collapses to `0 px` when the fighter has `0` companions so portrait and vitals never shift).
- Mirrors the companion's painted icon (or `PlaceholderArt` fallback) with a subtle `1 px` brass rim and `#0B0D10` swarm count corner numeral (`×18`) when `count > 1`.
- Serves as the exact VFX origin anchor for `spirit_beast_swoop` and `insect_swarm_cloud` strikes arcing into the Clash Stage, while the full interactive `CompanionsStrip_A/B` (cooldown labels, hover tooltips, `+N` overflow list) remains preserved in the bottom Build Engine columns.

#### 2f. Wide Open Clash Stage (`VfxStage`, `~860–940 px` @1080p / `~460–520 px` @720p) & 4-Tier Spectacle Ladder

Strictly **1v1 non-spatial** (`no-spatial-fight.md`). The open central expanse (`~860–940 px` @1080p, `~460–520 px` @720p) between Side A's vitals and Side B's vitals hosts the **4-Tier Xianxia Spectacle Ladder** (`FightVfxLayer`, wired in Phase 2):

| Tier | Scope (`634` arts + `17` wards) | Base Duration (`1×`) | Visual Choreography Hooks (Duel Scroll) | Audio Hooks (`CombatSfxMixer`) |
|---|---|---|---|---|
| **Tier 0 — Foundation** | `~160` arts (`102` T0 *Công Pháp* + `58` common/family) | `0.25–0.35 s` | **1-beat strike:** Single `256×256` ink/strike mask travelling Side A ↔ Side B across `VfxStage` + Palette v2 element trail + crisp hit sparks at target portrait edge | 2-layer mixed recipe (`cast` + `impact`) |
| **Tier 1 — Sect Core** | `~270` arts (`189` T1 *Công Pháp* + `82` authored / Grade 1–2 items) | `0.35–0.50 s` | **2-beat sequence:** (1) Cast-sigil flare at caster portrait -> (2) styled travel/strike mask + elemental particles + subtle caster lunge & target recoil | 3-layer mixed recipe (`cast` + `elem` + `impact`) |
| **Tier 2 — Grand / Profound** | `~150` arts (`118` T2 *Công Pháp* + `32` Grade-3 relic arts) | `0.50–0.75 s` | **3-beat choreography:** (1) Qi-charge spark rising from firing `FormationBoard` slot up to caster portrait -> (2) **Calligraphy Art Name Ribbon** (`CalligraphyRibbonLayer`) sweeping cleanly across upper Clash Stage -> (3) 2 stacked masks (aura/array + primary strike) + brief Duel Scroll rim flash & `0.5 s` elemental afterglow | 3-layer recipe + heavy resonance/gong stem |
| **Tier 3 — Apex / Supreme Ultimates** | **`72` arts** (`45` T3 *Công Pháp* + `27` Grade-4 legendary relics) + **Heavenly Tribulation** | `0.75–1.10 s` *(compressed at `2×`/`4×`)* | **Full Duel-Scroll Domain Takeover:** (1) Place backdrop dims (`~70%`) and floods with unique **`1376×512` HD panoramic Domain mask** (`DomainBackdropLayer`, crisp aspect-cover, zero horizontal squash) in Palette v2 element tint; (2) Caster portrait hero-glow + gilded **Brush-Stroke Cut-In Banner** (`Tier3CutInLayer`, Cormorant Garamond SemiBold `>= 22 px` + Hán-Việt / localized art name, dark ink plate for `>= 7:1` contrast); (3) **3–4 chained climax beats** (charge mandala -> full-stage strike/barrage -> impact shatter + `35–50 ms` brief hit-stop + `3–5 px` Duel-Scroll-only micro-shake — bottom ledger never shakes) | **Bespoke ElevenLabs hero SFX clip** per art + temporary **`-4 dB` music ducking** via `AudioManager` |
| **Wards** | **`17` wards** (`71` ward-tagged arts) | Persistent + reactive flash/shatter | Option B **Rectangular Portrait Barrier Frame** (`WardRingAnchorA/B`, `portrait_rect.grow(14/10 px)`, `0%` interior face coverage, keeping Clash Stage `100%` clean) + momentary reactive `512×512` HD Bagua / Lotus **Ward Mandala deflection seal** on raise/absorb and radial shard **Ward Mandala Shatter burst** on break; unmistakable glowing amber diagonal cracks at `<= 30%` shield | Bespoke ward-raise, absorb & ward-shatter SFX |

#### 2g. Floating Damage, Ward, Crit & Status Callouts (`FloatNumOverlay`)

- Anchored over the struck fighter's Duel Scroll portrait shoulder / HP bar zone (`z_index = 15`, strictly above `VfxStage` and `Tier3CutInLayer` so Art Bible Principle 1 always wins).
- **Readability & Contrast:** `17 px` bold (`20 px` for crits with a small `✦` diamond glyph, never colour alone), `4 px` `#140D08` outline + `2 px` `#0B0604` drop shadow; `Blocked` and `"-N Blood-Essence"` render in `#1A0F0A` dark plates (`CalloutLane`) with `#E8D9B5` / `#E88A78` text.
- **Palette v2 & Colourblind Remap:** Damage types use Art Bible §7.5 hues (`phys` `#BFB39A`, `fire` `#FF7A1A`, `cold` `#C8F8FF`, `lightning` `#B060FF`, `force` `#E58FB5`, `chaos` `#C02CA8`, `soul` `#CFC4FF`, `heal` `#5BD66B`, `ward_absorb` `#7AB8D8` prefixed with `⛨`). Colourblind mode switches to the high-separation Okabe-Ito remap (`_float_color`) and prefixes damage-type/heal/ward glyphs.
- **Anti-Overlap & Speed Budget:** Deterministic horizontal stagger (`_deterministic_hash`) with bounding-box collision resolution; at `4×` speed merges strictly to `<= 1` floating damage number per side per pulse (`compute_float_numbers()`).

#### 2h. Post-Fight Result Overlay Banner (`ResultOverlayBanner`)

- Centered inside `DuelScrollPanel` (`z_index = 9`, visible only when `ended() == true` and `is_log_open() == false`, automatically hiding if the player opens `LogDrawer` or scrubs back before the end).
- Styled as a carved dark-rosewood & antique-brass summary plaque (`#1A110B` backing, `2 px` `#C9A25A` rim, `#E8D9B5` / `#F4E5C0` text — Art Bible §4 compliant) displaying:
  1. Fight outcome heading (e.g. `Knockout: you won (41.2 s)`).
  2. The **top 3 recorded summary reasons** from `FightLog.result()` (identical facts shown at the top of `FightLogView`).
  3. Two direct `>= 32 px` action buttons: **`[Open Fight Log (L)]`** (`set_log_open(true)`) and **`[Back to map (Esc)]`** (`close_screen()`).

---

### 3. Bottom Build Engine (`BuildEngineRow`, 2 Spacious Mirrored Fighter Bays, ~42–43% Bottom)

A **2-column** `HBoxContainer` (`stretch_ratio = 1.0` each — **NOT** 3 columns) giving both fighters generous room (`~450–465 px` H × `~935 px` W per bay at `1920×1080`; `~305–315 px` H × `~620 px` W per bay at `1280×720`) with **Outer-Edge Mirroring** (user approved):

| Bay | Layout (`Diagram: On`) | Layout (`Diagram: Off` — Straight-Line Arts Box Mode) |
|---|---|---|
| **Player Bay** (Left, `BoardPanel`, `~935 px` @1080p / `~620 px` @720p) | **Side-by-side split (`BaySplitA`, `HBoxContainer`):**<br>• **Outer Left Edge (~46% W, full bay H `~380–400 px` @1080p / `~260 px` @720p):** `FormationTitle` (click/Enter for Diagram Breakdown) + **`FormationBoard`** (`FormationCbOverlay`, generous round `FightSlot` nodes with clockwise gold cooldown arcs, polarity rings, curved feed arrows, dashed `"L<n>"` closed gates, carried dimming `70%`/`50%`, plain overflow slots).<br>• **Inner Right Edge (~54% W):** **`LowerTraysScroll` → `LowerTrays`** containing `TrayPair1` (**WARDS** beside **ITEMS** — `kim_cuong`, `than_hanh`, *Phù Bảo* interior monochrome banner, `11 px` `#0B0D10` corner numeral badges, zero `● ● ○` pips), `TrayPair2` (**BUFFS** beside **DEBUFFS** — 18 backgroundless element icons via borderless `FightChip` with `1 px` 4-way silhouette shadow & below-icon `#0B0D10` count plate), `TrayPair3` (**STATUS** including `Composed`/`Pressing`/`Bound`/`pb_windup`/`Escape` beside **4 Key Numbers** `ward`/`block`/`evade`/`crit`), and collapsible **`CompanionsStrip_A`** (`<= 4` tiles + `+N` overflow badge, `0 px` when `0` companions). | **Compact vertical stack (`set_show_formation_diagram(false)`):**<br>• `FormationBoard` is replaced by a compact **full-bay-width straight horizontal row `CombatArtsSection`** (`48×48` square `FightSlot`s in a box).<br>• **`ClassicModeSpacer`** sits immediately above `LowerTrays` collapsed to `0 px` (`SIZE_FILL`, `custom_minimum_size = Vector2.ZERO`, preserved for test compatibility) so `BuildEngineRow` shrinks vertically and **`DuelScrollPanel` grows dynamically (`~55–58%` @1080p / `~48–50%` @720p)** while keeping `CombatArtsSection` + `LowerTrays` crisp and unclipped. |
| **Foe Bay** (Right, `BoardPanel`, `~935 px` @1080p / `~620 px` @720p) | **Exact horizontal mirror (`BaySplitB`, `HBoxContainer`):**<br>• **Inner Left Edge (~54% W):** **`LowerTraysScroll` → `LowerTrays`** (`ITEMS` beside `WARDS`, `DEBUFFS` beside `BUFFS`, `KeyNumbers` beside `STATUS`, collapsible `CompanionsStrip_B`).<br>• **Outer Right Edge (~46% W, full bay H):** `FormationTitle` + **`FormationBoard`** (in Ambush & Blind encounters, unknown foe diagram nodes show `"?"` until each fires). | **Exact horizontal mirror:** Full-bay-width straight-line **`CombatArtsSection`** above collapsed `ClassicModeSpacer` + mirrored `LowerTrays`. |

- **720p Last-Resort Scroll Safety Guard (`LowerTraysScroll`):** Each bay wraps `LowerTrays` inside a subtle `ScrollContainer` (`horizontal_scroll_mode = SCROLL_MODE_DISABLED`, `vertical_scroll_mode = SCROLL_MODE_AUTO`, slim unobtrusive thumb) strictly as a last-resort overflow guard at `1280×720` if an extreme late-game build ever stacks `3+` rows of buffs/debuffs simultaneously. During normal fights it shows zero scrollbar and consumes zero extra chrome.

### 4. Playback Strip (`PlaybackStrip`, Bottom ~5%)

Carved dark rosewood strip (`_strip_row`, `48–52 px` @1080p, `42 px` @720p) cleanly separated below `BuildEngineRow` so controls never overlap the Duel Scroll or Build Engine:

- `◀◀` Previous event (`,`), `▶ Play / ⏸ Pause` (`Space`), `▶▶` Next event (`.`; `Shift` = whole pulse), Speed toggles `1×` / `2×` / `4×` (`1` / `2` / `3`), `Skip to result` (`S`), full-width brass diamond timeline scrubber (`_scrub`), boxed time readout (`23.4 / 41.2 s`), **`LogDrawerBtn`** (`"Fight Log (L)"` / `"Nhật ký (L)"`, `>= 32 px` H, showing a subtle brass/cinnabar indicator pip on fight end or when an art filter is active), and conditional `"Back to the map (Esc)"` button (`_back`, visible once `ended() == true`).

### 5. Hidden-Until-Opened Parchment Log Drawer (`LogDrawer`) & Overlays (`HitBreakdownPanel`, `FightPrepOverlay`)

- **`LogDrawer` (`z_index = 18`, Backpack Battles Drawer):**
  - **Hidden by default (`is_log_open() == false`)** whenever `open_fight()` runs, keeping the Duel Scroll and Build Engine completely uncluttered.
  - **Backdrop Scrim (`LogDrawerScrim`):** Full-rect `ColorRect` tinted `Color(0.05, 0.03, 0.02, 0.55)` (`MOUSE_FILTER_STOP`). Clicking anywhere outside `LogWindow` (or pressing `L` / `Esc` / clicking `LogCloseBtn`) closes the drawer cleanly.
  - **Centered Parchment Window (`LogWindow`, `WindowPanel`):** Carved-rosewood frame + lamp-warm parchment inset (`~700–780 px` wide × `~78%` viewport height, clamped cleanly inside viewport margins at `1280×720` so `LogFilterFlow` fits 1 row at `1080p` and wraps cleanly to 2 rows at `720p`). Houses **all preserved fight-log nodes**:
    - Header row: `FightLogTitle`, **`Summary | Full`** segmented toggle (hotkey **`M`** or **`Shift+L`** + clickable buttons), and **`LogCloseBtn`** (`>= 32 × 32 px`).
    - **`LogFilterFlow`**: `Show:` `You`, `Foe`, `Damage`, `Arts`, `Companions`, `Stacks`, `Status`, `Feeds`, `Linh lực`.
    - Collapsible **`LogArtFilterBanner`** (+ `LogArtFilterClearBtn` `"Show all"`).
    - **`LogParchmentInset`** housing **`FightLogView`** (newest-at-top, `#0B0D10` dark icon chips, Blind notice, UI-only `t = 0 ms` Swarm Overload header, `[Beast]`/`[Swarm]` lines, expandable folded repeats, finished-fight result + top 3 reasons summary).
    - Post-Fight collapsible **`TalismansUsedBtn` + `TalismansUsedPanel`** when `ended() == true` (all 8 exact non-fire reasons, `p_keep` preserved count, *Phù Bảo* charge transition & burn-to-ash alert, Blood-Essence total).
  - **Smart Auto-Open on Art Filter:** Clicking an art slot or companion tile to turn an art filter ON (`toggle_art_filter` activating a filter) **automatically calls `set_log_open(true)`** focused on that art; clearing the filter (`clear_art_filter` or toggling off) lets the player keep reading or close the drawer cleanly.
- **`HitBreakdownPanel` (`z_index = 20`):** Opens cleanly **above `LogDrawer` (`z_index = 18`)** (offset dynamically to stay inside viewport bounds at both `1080p` and `720p`). Renders strictly from structured `Breakdown.to_dict().steps` formatted via dependency-injected `loc.fmt` / `loc.t()` (`ADR-0013` / `ADR-0005`).
- **`FightPrepOverlay` (`z_index = 25`, `PRESET_CENTER`):** Unchanged modal pre-fight handoff for Foreseen, Ambush, and Tribulation encounters (Offense/Defense prep talismans, R8 Dao Prep choices, *Phù Bảo* Safety Latch defaulting to `SAFE`, asynchronous odds preview). Skipped automatically in Blind encounters.

---

## Named VFX & UI Anchor Contract (Phase 1 → Phase 2 Boundary)

Phase 1 (`src/ui/fight/fight_screen.gd`) establishes the exact container hierarchy, node names, z-ordering, and getter dictionary (`vfx_anchors()`) that Phase 2 (`src/ui/fight/fight_vfx_layer.gd` and `src/ui/audio/combat_sfx_mixer.gd`) bind to without modifying layout geometry.

### Scene Tree & Z-Order Hierarchy

```text
FightScreen (ColorRect, full rect, #2A1A12)
├── BoardTexture (_board, TextureRect, tiled wood, z=0)
├── BoardVignette (_vignette, TextureRect, radial edge darkening, z=0)
├── FightLiveRegion (_a11y_live_region, off-screen AccessibilityServer live label)
├── RootVBox (VBoxContainer, full rect with 12/10px margins @1080p, 10/8px @720p)
│   ├── HeaderStrip (_strip_row, StripScrim, _situation, BlindBadge, TribulationWaveBadge,
│   │                InspectModeBadge, _clock, _pulse, PlaybackPill, DiagramToggle, _result, _foe_realm)
│   ├── DuelScrollPanel (PanelContainer, carved rosewood + brass rim, clip_contents=true, SIZE_EXPAND_FILL, z=1)
│   │   │                (~44–45% @1080p / ~41% @720p in Diagram: On; ~55–58% @1080p / ~48–50% @720p in Diagram: Off)
│   │   ├── PlaceBackdropRect (TextureRect, darkened/vignetted assets/art/places/<id>.webp or storm shader, z=0)
│   │   ├── DomainBackdropLayer (Control, full-rect host for Tier-3 1376×512 HD panoramic Domain wash shader, z=1)
│   │   ├── DuelScrollContent (HBoxContainer, outer margins 40px H / 10px V @1080p, 24px H / 6px V @720p, z=2)
│   │   │   ├── FighterBayA (HBoxContainer, left-aligned)
│   │   │   │   ├── PortraitStageA (Control, hosts PortraitAnchorA)
│   │   │   │   │   └── PortraitAnchorA (Control, _portrait_a, 200×250 @1080p / 145×180 @720p, z=2)
│   │   │   │   │       └── PortraitWrap (FOCUS_ALL, Illustrated.portrait_frame, PortraitRingOverlay, DownPill)
│   │   │   │   └── UnitStackA (UnitInfoScrim -> UnitInfoVBox + SidekickAnchorA [0px when 0 companions])
│   │   │   ├── ClashStageSpacer (Control, SIZE_EXPAND_FILL, ~812px @1080p / ~450px @720p, mouse_filter=IGNORE)
│   │   │   └── FighterBayB (HBoxContainer, mirrored right-aligned)
│   │   │       ├── UnitStackB (UnitInfoScrim -> UnitInfoVBox + SidekickAnchorB [0px when 0 companions])
│   │   │       └── PortraitStageB (Control, hosts PortraitAnchorB)
│   │   │           └── PortraitAnchorB (Control, _portrait_b, 200×250 @1080p / 145×180 @720p, z=2)
│   │   │               └── PortraitWrap (FOCUS_ALL, Illustrated.portrait_frame, PortraitRingOverlay, DownPill)
│   │   ├── WardBarrierLayer (Control, full-rect over DuelScrollPanel, mouse_filter=IGNORE, z=4)
│   │   │   ├── WardRingAnchorA (Control, _ward_ring_a, Option B Rectangular Portrait Frame wrapping PortraitAnchorA +14px @1080p / +10px @720p, z=4, zero UnitInfoScrim overlap, hidden when inactive)
│   │   │   └── WardRingAnchorB (Control, _ward_ring_b, Option B Rectangular Portrait Frame wrapping PortraitAnchorB +14px @1080p / +10px @720p, z=4, zero UnitInfoScrim overlap, hidden when inactive)
│   │   ├── VfxStage (Control, _vfx_stage, full-rect over DuelScrollPanel, mouse_filter=IGNORE, z=5)
│   │   │   └── [Phase 2 FightVfxLayer attaches here: Tier 0–3 strike masks, trails, hit sparks, afterglow]
│   │   ├── CalligraphyRibbonLayer (Control, _ribbon_layer, upper Clash Stage band, mouse_filter=IGNORE, z=7)
│   │   │   └── [Tier-2 Calligraphy Art Name Ribbon]
│   │   ├── Tier3CutInLayer (Control, _cutin_layer, full DuelScrollPanel, mouse_filter=IGNORE, z=8)
│   │   │   └── [Tier-3 gilded Brush-Stroke Cut-In Banner + caster hero-glow overlay]
│   │   └── ResultOverlayBanner (PanelContainer, _result_overlay, centered when ended() && !is_log_open(), z=9)
│   │       └── [Outcome, top 3 summary reasons, Open Fight Log (L), Back to map (Esc)]
│   ├── BuildEngineRow (HBoxContainer, 2 equal mirrored bays, separation 12px @1080p / 8px @720p, z=2)
│   │   ├── PlayerBay (BoardPanel, stretch=1.0, ~450–465px H @1080p / ~305–315px H @720p in Diagram: On)
│   │   │   └── [Diagram: On]  BaySplitA (HBoxContainer):
│   │   │                      ├── FormationPaneA (~46% W, outer left: FormationTitle, FormationBoard+FormationCbOverlay, plain arts)
│   │   │                      └── LowerTraysScroll (~54% W, inner right, 720p safety scroll) -> LowerTrays
│   │   │                          [TrayPair1 (WARDS|ITEMS), TrayPair2 (BUFFS|DEBUFFS), TrayPair3 (STATUS|KeyNumbers), CompanionsStrip_A]
│   │   │       [Diagram: Off] Compact VBox: CombatArtsSection (full bay W, 48×48 boxes) -> ClassicModeSpacer (0px collapsed)
│   │   │                      -> LowerTraysScroll -> LowerTrays
│   │   └── FoeBay (BoardPanel, stretch=1.0, exact horizontal mirror of PlayerBay)
│   │       └── [Diagram: On]  BaySplitB (HBoxContainer):
│   │                          ├── LowerTraysScroll (~54% W, inner left) -> LowerTrays (mirrored + CompanionsStrip_B)
│   │                          └── FormationPaneB (~46% W, outer right: FormationTitle, FormationBoard+FormationCbOverlay, plain arts)
│   │           [Diagram: Off] Compact VBox: CombatArtsSection (full bay W, mirrored) -> ClassicModeSpacer (0px collapsed)
│   │                          -> LowerTraysScroll -> LowerTrays (mirrored)
│   └── PlaybackStrip (_strip_row, StripScrim, _prev_btn, _play, _next_btn, SpeedBtn_1x/2x/4x, _skip_btn,
│                      _scrub, _time, LogDrawerBtn, _back)
├── LinkOverlay (_overlay, full-rect Control, mouse_filter=IGNORE, z=10)
│   └── [Feed arrows between FormationBoard nodes, qi-charge sparks from slot to Duel Scroll portrait, CalloutLane plates]
├── FloatNumOverlay (_float_overlay, full-rect Control, mouse_filter=IGNORE, z=15)
│   └── [Floating damage / ward / crit / heal numbers strictly above all VFX & cut-ins — Art Bible Principle 1]
├── LogDrawer (_log_drawer, Control, full-rect, visible=false by default, z=18)
│   ├── LogDrawerScrim (ColorRect, Color(0.05, 0.03, 0.02, 0.55), MOUSE_FILTER_STOP, click-outside closes drawer)
│   └── LogWindow (WindowPanel, centered ~700–780px W × ~78% viewport H, MOUSE_FILTER_STOP)
│       └── [title_row (FightLogTitle, Summary/Full, LogCloseBtn), LogFilterFlow, LogArtFilterBanner
│            (+ LogArtFilterClearBtn), LogParchmentInset (FightLogView), TalismansUsedBtn, TalismansUsedPanel]
├── HitBreakdownPanel (_breakdown_panel, PanelContainer, z=20, MOUSE_FILTER_STOP — cleanly above LogDrawer)
└── FightPrepOverlay (_prep_overlay, PanelContainer, z=25, MOUSE_FILTER_STOP)
```

### Anchor Getter Contract (`vfx_anchors() -> Dictionary`)

| Key | Member Variable | Node Name | Anchor Semantics for Phase 2 (`FightVfxLayer`) |
|---|---|---|---|
| `"vfx_stage"` | `_vfx_stage` | `VfxStage` | Full Duel Scroll coordinate space (`clip_contents = true`) for Tier 0–3 projectile/slash/array/barrage masks & Duel-Scroll-only micro-shake |
| `"domain_backdrop"` | `_domain_layer` | `DomainBackdropLayer` | Behind portraits & bars (`z=1`) inside Duel Scroll for Tier-3 `1376×512` HD panoramic Domain takeover shader & dim wash |
| `"portrait_a"` | `_portrait_a` | `PortraitAnchorA` | Side A vertical bust rect (`200×250` / `145×180`, inset `40 px` @1080p / `24 px` @720p; `get_global_rect()` center = origin/target of strikes, lunge/recoil tween target, hero-glow emitter) |
| `"portrait_b"` | `_portrait_b` | `PortraitAnchorB` | Side B vertical bust rect (mirror of `portrait_a`) |
| `"ward_ring_a"` | `_ward_ring_a` | `WardRingAnchorA` | Side A Option B Rectangular Portrait Ward Barrier host wrapping `PortraitAnchorA` (`228×278` @1080p / `165×200` @720p, `z=4`, `0%` interior face coverage, zero `UnitInfoScrim` overlap; hidden when inactive) |
| `"ward_ring_b"` | `_ward_ring_b` | `WardRingAnchorB` | Side B Option B Rectangular Portrait Ward Barrier host wrapping `PortraitAnchorB` (`228×278` @1080p / `165×200` @720p, `z=4`, `0%` interior face coverage, zero `UnitInfoScrim` overlap; hidden when inactive) |
| `"sidekick_a"` | `_sidekick_a` | `SidekickAnchorA` | Side A companion emblem container (VFX launch anchor for `spirit_beast_swoop` / `insect_swarm_cloud`) |
| `"sidekick_b"` | `_sidekick_b` | `SidekickAnchorB` | Side B companion emblem container |
| `"ribbon_layer"` | `_ribbon_layer` | `CalligraphyRibbonLayer` | Upper Clash Stage horizontal band for Tier-2 Calligraphy Art Name Ribbon |
| `"cutin_layer"` | `_cutin_layer` | `Tier3CutInLayer` | Full Duel Scroll foreground layer (`z=8`, strictly below `FloatNumOverlay` `z=15`) for Tier-3 Brush-Stroke Cut-In Banner |
| `"link_overlay"` | `_overlay` | `LinkOverlay` | Full-screen overlay (`z=10`) enabling cross-zone Tier-2 Formation-slot-to-portrait qi-charge sparks & intra-board feed pulses |
| `"float_overlay"` | `_float_overlay` | `FloatNumOverlay` | Full-screen overlay (`z=15`) guaranteeing printed floating numbers always render above VFX masks and Domain banners |

**Test-Compatibility Preservation (`ui_fight_log_test.gd`):**
- All existing test-inspected node names (`StripScrim`, `BlindBadge`, `TribulationWaveBadge`, `InspectModeBadge`, `PlaybackPill`, `DiagramToggle`, `LogFilterFlow`, `LogArtFilterBanner`, `LogArtFilterClearBtn`, `LogParchmentInset`, `TalismansUsedBtn`, `TalismansUsedPanel`, `FormationBoard`, `FormationCbOverlay`, `CombatArtsSection`, `ClassicModeSpacer`, `LowerTrays`, `TrayPair1`, `TrayPair2`, `TrayPair3`, `KeyNumbers`, `CompanionsStrip_A/B`, `CompanionTile_A/B_i`, `CompanionOverflow_A/B`, `PortraitWrap`, `PortraitRingOverlay`, `DownPill`, `UnitInfoVBox`, `NameCalloutRow`, `CalloutLane`, `ShieldBarsRow`, `BodyShieldBar`, `WardShieldBar`, `FloatNumOverlay`, `HitBreakdownPanel`, `FightPrepOverlay`, `FightLiveRegion`) remain live in the scene tree (`FightLogView`, `LogFilterFlow`, `LogArtFilterBanner`, `TalismansUsedPanel` inside `LogDrawer`; `CombatArtsSection`, `ClassicModeSpacer`, `LowerTrays` inside `PlayerBay`/`FoeBay`) so `ui_fight_log_test.gd` continues passing with zero regressions.
- **Hidden-Drawer Focus & Layout Note for Phase 1:** Because `LogDrawer` starts hidden (`visible = false`) on `open_fight()`, any test or caller invoking `log_view().grab_focus()` or inspecting `LogFilterFlow` layout coordinates must either call `set_log_open(true)` first or tolerate focus-safe behavior when `LogDrawer` is hidden (Godot skips focus on hidden controls). Similarly, `ClassicModeSpacer` stays positioned immediately above `LowerTrays` in `Diagram: Off` (`spacer.get_index() < lower.get_index()`) while collapsed to `0 px` (`SIZE_FILL`), and the existing `KEY_L` unit test in `ui_fight_log_test.gd` updates in Phase 1 to match the D2-approved hotkey split (`L` toggles `LogDrawer`; `M` / `Shift+L` toggles `Summary | Full`).

---

## Fighter Dossier Hover Card (`FighterCardView`)

Opened from either side's tall portrait (`PortraitWrap`) or fighter name (`FighterNameLabel`, `FOCUS_ALL`, hover/focus/`Q`/`F2`/gamepad `R3` Inspect) via `TooltipLayer` (`ADR-0005`, lockable via timer, middle-click, or click). Unchanged `~400 px` `TooltipPanel` parchment grammar:

1. **Dark Rosewood Hero Banner (`#1E140D`, `#C9A25A` rim):** `64×64` circular portrait medallion, Name, side tag (`You`/`Foe`), Realm & Stage, Sect, Power Rating pill, `[Locked]` pill.
2. **Linh Căn Strip (`#EFE9D8`):** Root tier + Art Bible §7.5 `#0B0D10` element chips (`RosewoodTheme.make_element_chip`, colourblind-safe).
3. **Live Combat Vitals Grid:** Health, Linh lực (+ reserved %), Ward (`pts · layer · drain`), Body Shield.
4. **4-Up Secondary Stat Strip:** Block, Evade, Crit (`×mult`), Thần thức.
5. **Resistances & Soul Strip:** Typed resistance `#0B0D10` chips + Soul resistance.
6. **Công pháp (Techniques) Row** & **Formation Footer Strip** (active formation + laid/carried share).

---

## States & Variants

| State | When | Behavior |
|---|---|---|
| **Intro (`0.0 s`)** | Screen opens (`open_fight`) | Backdrop fades in; tall portraits (`200×250` / `145×180`) and bars initialize to starting values; **`LogDrawer` starts hidden (`is_log_open() == false`)** keeping Duel Scroll completely clean; laid formation records spirit-stone burn notice, carried dims (`70%`/`50%`); Blind opening notice and UI-only `t = 0 ms` `overload_notes` populate top of `FightLogView`; Ward Mandala rings appear immediately if fighter starts with an active ward/shield |
| **Playing** | Default active clock | Forward playback advances `_t`; `FightVfxLayer` triggers Tier 0–3 choreography and `CombatSfxMixer` plays layered/hero SFX respecting speed compression, `>= 120 ms` beat floor, and `<= 3 flashes/s` cap |
| **Paused** | `Space`, clicking a log line, or controller disconnect | Playback clock and transient VFX animations freeze cleanly (or settle gracefully); hover (`TooltipLayer`), filtering, `LogDrawer` (`L`), and Breakdown stay fully interactive |
| **Stepping** | `.` / `,` (or `Shift` = pulse) | Deterministic jump to next/prev event; backward step clears transient VFX & stays silent; forward single-event step may optionally show subtle highlight without audio spam |
| **Scrubbing / Skipping** | Dragging `_scrub` or pressing `S` | **Scrub-safe:** immediately clears all transient VFX masks, Domain overlays, cut-ins, hit-stop, and scroll shake; **suppresses all combat SFX**; reconstructs exact deterministic bars, Ward Mandala persistent state (active/cracked/absent), chips, and log via `FightPlayback.state_at(_t)` |
| **Log Drawer Open** | `[Fight Log (L)]` button, `L`, or clicking an art/companion to filter | `LogDrawer` (`z=18`) opens centered (`~700–780 px` W × `~78%` H) over dark backdrop scrim `Color(0.05, 0.03, 0.02, 0.55)`; `ResultOverlayBanner` hides while drawer is open; `HitBreakdownPanel` (`z=20`) opens cleanly above drawer; click-outside, `Esc`, `L`, or `LogCloseBtn` closes it |
| **`Diagram: Off`** | `DiagramToggle` turned Off | Replaces each bay's side-by-side `FormationBoard` with a compact full-bay-width straight horizontal row **`CombatArtsSection`** (`48×48` square boxes) above `LowerTrays` (`ClassicModeSpacer` collapsed `0 px`), allowing **`DuelScrollPanel` to expand dynamically (`~55–58%` @1080p / `~48–50%` @720p)** |
| **Fatigue (`60 s+`)** | Past `fatigue_start` | Header shows `"Fatigue"`; both health bars take labelled flat fatigue loss each pulse |
| **Down / Last Act** | Side reaches `0` with refusal/last act | Portrait desaturates; `DownPill` displays remaining refusal or last act; Ward Mandala hides |
| **Ended** | Fight concludes | Header center prints `Knockout` / `Draw` / `Flight`; **Post-Fight `ResultOverlayBanner`** appears inside the Duel Scroll (when `LogDrawer` is closed) showing outcome, top 3 reasons, `[Open Fight Log (L)]`, and `[Back to map (Esc)]`; `LogDrawerBtn` shows a badge indicator; `"Back to the map (Esc)"` appears in `PlaybackStrip`; `FightLogView` prepends finished-fight result + top 3 reasons and Post-Fight **`Talismans Used`** panel appears inside `LogDrawer` (slips fired, `p_keep` preserved, *Phù Bảo* charges `3/3 → 2/3`, `Blood-Essence paid: N HP`, burn-to-ash alert at `0/3`, all **8 exact non-fire reasons**) |
| **Replay Error** | Missing/corrupt record | `"This fight can't be replayed (<reason>)"` with `"Back to result"`; never crashes |

| Variant | Layout & Visual Behavior |
|---|---|
| **Foreseen** | Prep ran beforehand; formation `100%` laid (or `70%` carried); full foe preview; province place-painting backdrop |
| **Ambush** | Prep ran beforehand; formations carried at `70%`; foe's diagram shape shows `"?"` nodes until each fires; province place-painting backdrop |
| **Blind** | Skips Prep; formations carried at `50%`; header shows `<= 24`-char `BlindBadge`; log opens with full Blind notice; *Phù Bảo* governed by `blind_auto_arm`; foe nodes show `"?"` until fired |
| **Heavenly Tribulation (`#22`)** | Duel Scroll backdrop switches to **Storm *Thiên Kiếp* shader**; `TribulationWaveBadge` shows `Wave X/Y · PB C/M`; live `run_remaining[slot]` and `run_pb_charges`; tribulation thunder strikes use Tier-3 choreography hooks + bespoke thunder hero SFX |
| **Spectator Replay (`#50` / `ADR-0017`)** | Triggered via `## Job.` `replay_spectator_fight(replay_id)` with pre-settlement builds. Header renders **`SpectatorModeBadge`** (`"Authoritative"` vs `"Reenactment"` + historical date), **`SpectatorReadOnlyPill`** (zero-mutation banner), and **`[★ Pin Replay (N/8)]`** toggle (max `8` permanent pins outside the `32`-entry ring buffer). `PlaybackStrip` highlights **`[Skip to Result (S)]`** for instant resolution of spoiler-safe headlines. Closing returns cleanly to `MapScreen` paused on the originating Pause Banner / Biography row. |

---

## Interaction Map

**Focus:** Opens with focus on playback controls (`_play`). **`F6`** cycles layout zones (`HeaderStrip → DuelScrollPanel → PlayerBay → FoeBay → PlaybackStrip`, and cycles inside `LogDrawer` while open); **`Tab`** moves within a zone. Arrow keys navigate `FormationBoard` nodes, chip/companion rows, and log lines. Every interactive hit target is `>= 32 × 32 px` with a `>= 3:1` Rosewood double focus ring.

| Input | Action |
|---|---|
| `Space` | Play / pause (passes through if a clickable `FightSlot` is focused to toggle art filter) |
| `.` / `,` (always), or `→` / `←` when controls focused | Next / previous event; with `Shift`, a whole pulse |
| `1` / `2` / `3` | Speed `1×` / `2×` / `4×` |
| `S` | Skip to result |
| **`L`** | Toggle **`LogDrawer`** (`Open / Close Fight Log`, gated by `modal_open_check`) |
| **`M`** or **`Shift+L`** | Toggle Log mode: **`Summary` ↔ `Full`** (clickable `Summary | Full` buttons inside `LogDrawer` also always work) |
| Hover, or `Q` / `F2` (`tooltip_open`) | Open `TooltipLayer` (`ADR-0005`) on portrait, name, bar, node, link, ward, talisman, `pb_windup`, chip, key stat, companion tile, sidekick emblem, or `+N` overflow |
| Click / `Enter` on log line | Pause and open `HitBreakdownPanel` (`z=20`, cleanly above `LogDrawer` `z=18`) or expand/collapse folded repeat |
| Click / `Enter` on art slot, companion tile, or chip | Toggle art filter (`LogArtFilterBanner`) and pin tooltip; turning an art filter **ON auto-opens `LogDrawer`** focused on that art |
| Click / `Enter` on `FormationTitle` | Open Diagram Breakdown |
| Timeline scrubber (`_scrub`) | Drag, or focused `←`/`→` (event; `Shift` pulse), `PageUp`/`PageDown` (`±10 s`), `Home`/`End` |
| `Esc` (via `EscRouter.pick()`) | Strict priority chain: **`HitBreakdownPanel` → top pinned tooltip → `LogDrawer` → (if `ended() == true`) `close_screen()` → else `settings_requested`** (never flees/leaves mid-fight) |
| **Gamepad (Partial)** | `A` play/pause, `LB`/`RB` slower/faster, `Y` skip, `D-Pad ←/→` step, `D-Pad ↑/↓` log, `X` Breakdown, `B` close Breakdown / tooltip / `LogDrawer`, **`R3`** toggle Inspect mode (`InspectModeBadge`), `Select`/`Back` toggle `LogDrawer` |

---

## Data Requirements

Strictly **read-only** deep copies from `GameQuery` (`ADR-0006`); zero `GameSession` reads during `BackgroundCall`; host-owned `TooltipLayer.busy: Callable` (`ADR-0005`); zero built-in Godot tooltip APIs; Breakdown formatted strictly from `Breakdown.to_dict().steps` via `loc.fmt` / `loc.t()` (`ADR-0013`).

| Data | Source | Update Trigger | Null / Missing Handling |
|---|---|---|---|
| Fight record & `FightLogRow`s | Pure deterministic Combat Engine via `GameQuery` | Read once on `open_fight` | Replay error state |
| Playback state & tallies | `FightPlayback.from_fight()` / `state_at(_t)` | Every frame during play & on scrub | Last known reading, `"—"` in tooltip |
| **Visual Backdrop Context *(new, read-only)*** | Optional top-level keys on `fight` dict: `place_continent_id: int` (default `-1`), `region_id: String` (default `""`), `is_tribulation: bool` (inferred also if `tribulation_wave > 0`) | Read once on `open_fight` | Falls back: Tribulation storm → `PortraitPicker.place_painting(place_continent_id)` → regional ink wash → default dark rosewood/ink wash. **Never** drives combat mechanics (`no-environment-conditions.md`) |
| Diagrams, Talismans, *Phù Bảo*, Companions, Effects, `FighterCardView` sheet | `fight.a` / `fight.b` (`GameQuery.practice_fight` / combat `fight_view` / `_build_tribulation_replay`) | On open & per event | Plain Row if no diagram; `0 px` collapse if `0` companions; `"none"` in empty trays |
| VFX & SFX Recipes *(Phase 2)* | `assets/data/vfx_recipes.json` & `assets/data/sfx_recipes.json` via `DataRegistry` / `GameData` | Cached on load | Deterministic Tier-0 element-matched fallback recipe; never crashes if missing |

---

## Accessibility, Speed, Scrub-Safety & L10n Rules

### 1. Reduced Motion (`reduced_motion`)

Triggered whenever `DisplayServer.accessibility_should_reduce_animation() == 1` (strict `== 1` per Godot 4.7.1, never GDScript truthiness) **or** the player's `reduced_motion` toggle is active:

- **Zero camera/scroll shake** and **zero hit-stop** on all tiers (including Tier-3 ultimates and Heavenly Tribulation).
- **Zero strobe or repeating flashes:** Tier 0–2 strike flashes and `FightSlot` fire flashes downgrade to clean steady rim highlights (`1 s` fade-out) and crisp static/fading masks; Tier-3 Domain Takeover renders a calm soft backdrop dim (`0 ms` / gentle fade) + static gilded Cut-In Banner + readable callout numbers.
- **Ward Barrier & Reactive Mandala:** Renders as a static crisp rectangular portrait barrier frame (no perimeter qi flow, no shard scatter; low-shield shows static amber diagonal cracks; raise/absorb/shatter show calm fading translucent seals).
- **Bars, numbers & `LogDrawer`:** HP/Qi bars snap cleanly; floating numbers appear in place without rising (`dy = 0.0`); `LogDrawer` opens/closes in `0 ms` instant (zero backdrop fade or drawer slide); screen transitions are `0 ms`.

### 2. Photosensitivity & Colourblind Palette v2

- **Shared Screen-Wide Flash Cap:** When motion is enabled, `<= 3 flashes/s` across the entire screen (shared across Duel Scroll VFX flashes, `FightSlot`s, talisman tiles, and companion tiles on both sides). `4+` simultaneous flashes automatically downgrade to steady rim highlights.
- **Colourblind Mode (`set_colourblind(true)`) + Shape Redundancy:**
  - All Duel Scroll VFX masks, trails, Domain washes, and floating numbers inherit the colourblind-safe Palette v2 remap (Okabe-Ito accents `#2B7BBA` / `#D55E00`, player `#56B4E9` vs. foe `#F09248`, lifted high-luminance damage colours).
  - Never colour alone: damage callouts carry `dtype` / `⛨` ward / `✦` crit / `+` heal glyphs; Rectangular Ward Barrier frames use a distinct double-dashed geometric perimeter pattern; `FightChip` renders `↑`/`↓` inside its `#0B0D10` below-icon count plate with `1 px` 4-way dark silhouette shadow; node polarity uses `+`/`−`/condition glyphs.
- **Godot 4.7.1 AccessKit & Screen-Reader Support:**
  - `Control.accessibility_live` uses strictly `AccessibilityServer.LIVE_OFF` during active playback and `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE` on fight ending and Inspect toggle (never removed `DisplayServer.AccessibilityLiveMode`).
  - Inline icons in `FightLogView` use Godot 4.7.1 `RichTextLabel.ImageUnit`.

### 3. Speed Compression (`1× / 2× / 4×`) & Minimum Beat Duration Clamp

| Playback Speed | VFX Beat Scaling | Minimum Beat Floor | Tier-3 Domain Takeover | Floating Numbers & Flashes |
|---|---|---|---|---|
| **`1×`** | `1.0×` authored beat durations (`0.25–1.10 s`) | `>= 120 ms` | Full `0.75–1.10 s` 3–4 beat choreography + `35–50 ms` hit-stop + `-4 dB` music duck | Per-type staggered floats; `<= 3 flashes/s` cap |
| **`2×`** | `0.55×` compressed beat durations | **`>= 120 ms` clamp** | `~0.45–0.65 s` brisk cut-in, shortened hit-stop (`20 ms`), `-4 dB` duck | Standard grouping; `<= 3 flashes/s` cap |
| **`4×`** | `0.35×` compressed (single crisp pulse for T0/T1) | **`>= 120 ms` clamp** | `~0.28–0.38 s` snappy banner flash (no hit-stop, no shake so fast-forward never stutters), light `-2 dB` duck | **Merged `<= 1` float per side per pulse**; all tile flashes downgrade to steady rim highlights |

### 4. Scrub-Safety Contract (Zero Ghost VFX / Zero Audio Stutter)

- **Forward-Playback-Only Triggers:** Transient combat VFX (`FightVfxLayer`) and combat SFX (`CombatSfxMixer`) fire **only** when `_playing == true` and `_t` advances forward monotonically within a single frame delta (`0 < _t - prev_t <= 1500 ms`).
- **Immediate Teardown on Non-Monotonic Jump:** Calling `_seek()`, `_step(-1)`, `_skip()`, `_toggle()` restart-from-end, `open_fight()`, or `close_screen()` **immediately clears** all active transient strike masks, particles, Calligraphy Ribbons, Tier-3 Domain washes, Cut-In Banners, hit-stop timers, and Duel Scroll shake offsets, restores `AudioManager` music bus ducking to `0 dB`, and **mutes all combat SFX during scrub/seek**.
- **Deterministic Persistent State:** Health, Linh Lực, Body/Ward Shield bars, **Ward Mandala persistent ring state** (active / cracked `<= 30%` / hidden), buffs/debuffs/statuses, `DownPill`, and `FightLogView` always rebuild deterministically from `FightPlayback.state_at(_t)`, so scrubbing to `20.0 s` matches playing to `20.0 s` pixel-for-pixel in mechanical state.

### 5. `UiScale` & Responsive Floor Behavior

- Supports runtime `75%–150%` `UiScale` and automatic scaling above `1080p`, **capped so effective layout area never drops below the `1280 × 720` compact floor** (`_is_short_screen()`: `700 <= h < 900`).
- **Never shrinks text below §7.11 readability:** Body/log/tooltip text follows `art-bible.md` §7.11 (`14–16 px` primary, `11–13 px` micro-labels/timestamps/corner numerals) with `>= 4.5:1` contrast and Vietnamese double-diacritic line-height invariant (`1.35 <= effective_line_height / px <= 1.55`).
- Portrait framing (`200×250` @1080p → `145×180` @720p), Duel Scroll height (`~470–480 px` → `~290–300 px` in `Diagram: On`; `~55–58%` → `~48–50%` in `Diagram: Off`), Clash Stage width (`~860–940 px` @1080p → `~460–520 px` @720p), full-height outer `FormationBoard` (`~380–400 px` / `34 px` nodes → `~260 px` / `21 px` nodes), `LowerTraysScroll` safety guard at `720p`, and `FightChip` (`32 px` → `26 px`) adapt automatically inside `_apply_unit_frame_responsive()`.

### 6. Localization (Bilingual VI / EN Only — Zero `zh_CN` Touches)

- **100% Dependency-Injected `loc.t()` / `loc.tn()` / `loc.fmt` (`ADR-0010`).** Zero bare `tr()`, zero hardcoded locale branches.
- **Standing `zh_CN` Rule (`.agents/rules/l10n-zh-sync.md`):** Author new UI keys strictly in **`assets/l10n/ui/en.po`** and **`assets/l10n/ui/vi.po`**. **Do NOT read or edit `zh_CN/`** during this feature branch.
- **New Bilingual UI Keys Required for Phase 1 / Phase 2:**

| Key (`assets/l10n/ui/{en,vi}.po`) | English (`en`) | Vietnamese (`vi`, Hán-Việt accurate) | Layout Budget (`1280×720`) |
|---|---|---|---|
| `ui.fight.open_log` | `Fight Log` | `Nhật ký` | `<= 16` chars (`PlaybackStrip` button `"Fight Log (L)"` / `"Nhật ký (L)"`, `>= 32 px` H) |
| `ui.fight.close_log` | `Close Log` | `Đóng nhật ký` | `<= 18` chars (`LogCloseBtn` inside `LogDrawer`, `>= 32 px` H) |
| `ui.fight.open_log_tip` | `Open or close the Fight Log ledger (L)` | `Mở hoặc đóng Nhật ký chiến đấu (L)` | Tooltip wrapping |
| `ui.fight.duel_scroll_a11y` | `Duel Scroll` | `Chiến quyển giao đấu` | Screen-reader region name |
| `ui.fight.ward_mandala_active` | `Ward Mandala active ({p0} shield)` | `Hộ Trận đang vận hành ({p0} hộ thuẫn)` | Tooltip / a11y |
| `ui.fight.ward_shattered` | `Ward Shattered!` | `Hộ Trận Vỡ Nát!` | `<= 24` chars callout |
| `ui.fight.sidekick_emblems` | `Active Companions` | `Linh Thú & Trùng Đàn xuất chiến` | Tooltip / a11y |
| `ui.fight.domain_takeover_a11y` | `{caster} unleashes {art}` | `{caster} thi triển tuyệt kỹ {art}` | Screen-reader / banner |
| `ui.fight.spectator_authoritative` | `Authoritative · Y{year} {season}` | `Chính Sử · N{year} {season}` | `<= 28` chars (`HeaderStrip` badge) |
| `ui.fight.spectator_reenactment` | `Reenactment · Y{year} {season}` | `Tái Hiện · N{year} {season}` | `<= 28` chars (`HeaderStrip` badge) |
| `ui.fight.spectator_readonly` | `Spectator Replay · World unchanged` | `Quan Chiến · Lịch sử bất biến` | Zero-mutation header pill + tooltip |
| `ui.fight.pin_replay` | `Pin Replay ({n}/8)` | `Ghim Trận ({n}/8)` | `<= 20` chars (`PinReplayBtn`, `>= 32 px` H) |
| `ui.fight.unpin_replay` | `Pinned ({n}/8)` | `Đã Ghim ({n}/8)` | `<= 20` chars (`PinReplayBtn` active state) |
| `ui.fight.pin_replay_full` | `Pinned replays full (8 max)` | `Đã đầy 8 trận chiến được ghim` | `LIVE_POLITE` toast |

- **Expansion Budget (`+40%` `en_PSEUDO` & `vi`):** Existing budgets remain enforced (`Blind · Prep OFF` `<= 24` chars, formation title wraps max 2 lines, `[Beast]`/`[Swarm]` prefix `<= 14` chars, `pb_windup` `<= 20` chars, `"-N Blood-Essence"` `<= 26` chars, Post-Fight 8 non-fire reasons `<= 64` chars each); `LogDrawerBtn` sits cleanly in `PlaybackStrip` beside the time readout (`23.4 / 41.2 s`) and keeps single-line crispness at `1280×720` up to `150%` `UiScale`.

---

## Events Fired

Reserved telemetry names remain unchanged: `fight_viewed`, `fight_skipped`, `breakdown_opened`, `result_reached`. Toggling `LogDrawer`, speed, filters, scrub, or playing Tier 0–3 VFX fires no telemetry and mutates zero game state.

---

## Acceptance Criteria

1. `[GdUnit]` **Simulation & Playback Parity:** Playback at `1×`/`2×`/`4×`, skipping (`S`), and scrubbing to any timestamp `t` produce the exact health, Linh Lực, shield, status, and result recorded by the combat engine (`ADR-0001`), with zero edits to `native/fight_core/`, `src/gameplay/combat/fight/`, or `fight_playback.gd`.
2. `[GdUnit]` **Signal & Legacy Contract Preservation:** All 5 existing signals (`settings_requested`, `closed`, `formation_diagram_toggled`, `fight_prep_changed`, `fight_prep_confirmed`), all existing public methods, `FightPrepOverlay`, `HitBreakdownPanel` (`Breakdown.to_dict().steps` via `loc.fmt`), `DiagramToggle` (`CombatArtsSection` + `ClassicModeSpacer`), `FightLogView` filters/art-filter, `FightChip` backgroundless element icons, M1 Talismans (`kim_cuong`, `than_hanh`, *Phù Bảo*, `pb_windup`, 8 non-fire reasons), and M1 Companions/Swarms (`CompanionsStrip` `0 px` collapse, `overload_notes`, `comp_id` keying) remain live in the scene tree and pass `ui_fight_log_test.gd` (with Phase 1 update for `L` / `M` hotkey split and hidden-drawer focus safety) with zero regressions.
3. `[GdUnit]` **Named VFX Anchor Contract:** `vfx_anchors()` returns valid, live `Control` nodes for `vfx_stage`, `domain_backdrop`, `portrait_a`, `portrait_b`, `ward_ring_a`, `ward_ring_b`, `sidekick_a`, `sidekick_b`, `ribbon_layer`, `cutin_layer`, `link_overlay`, and `float_overlay`, with `FightPrepOverlay (25) > HitBreakdownPanel (20) > LogDrawer (18) > FloatNumOverlay (15) > LinkOverlay (10) > ResultOverlayBanner (9) > Tier3CutInLayer (8) > VfxStage (5) > DomainBackdropLayer (1)`.
4. `[GdUnit]` **Non-Spatial, Outer-Mirrored 2-Column & `Diagram: Off` Expansion Guardrails:** Layout is strictly 1 side vs. 1 side (`no-spatial-fight.md`) with `~860–940 px` Clash Stage width at `1920×1080` and `~460–520 px` at `1280×720`; bottom `BuildEngineRow` renders 2 mirrored fighter bays (`FormationBoard` on outer edges, `LowerTrays` on inner edges with `LowerTraysScroll` safety guard at `720p`); toggling `Diagram: Off` switches to straight-line full-bay `CombatArtsSection` above `LowerTrays` and expands `DuelScrollPanel` dynamically (`~55–58%` @1080p / `~48–50%` @720p); place-painting backdrop applies zero combat modifiers (`no-environment-conditions.md`).
5. `[GdUnit]` **Hidden Parchment Log Drawer & Post-Fight Result Overlay:** `LogDrawer` (`z=18`) starts hidden (`is_log_open() == false`) on `open_fight()` keeping the Duel Scroll completely clean (zero ticker strip); `LogDrawerBtn` (`log_drawer_button()`) or `L` toggles `set_log_open()`; `M` / `Shift+L` toggles `Summary | Full`; turning an art filter ON auto-opens `LogDrawer`; `HitBreakdownPanel` (`z=20`) opens cleanly above `LogDrawer`; `Esc` follows strict `HitBreakdownPanel → top pinned tooltip → LogDrawer → close_screen() (if ended) → settings_requested` order; when `ended() == true` and `is_log_open() == false`, `ResultOverlayBanner` displays outcome, top 3 summary reasons, `[Open Fight Log (L)]`, and `[Back to map (Esc)]` inside the Duel Scroll.
6. `[GdUnit]` **Scrub-Safety & Speed Clamping:** Seeking, stepping backward, or skipping clears all transient VFX/cut-ins/shake, restores music ducking, and emits zero combat SFX; forward playback clamps every VFX beat to `>= 120 ms` across `1×`/`2×`/`4×`; at `4×` speed `<= 1` floating number appears per side per pulse.
7. `[GdUnit + Manual]` **Accessibility & Reduced Motion:** Under `reduced_motion` (`DisplayServer.accessibility_should_reduce_animation() == 1` or toggle), zero shake, zero hit-stop, zero flashes/strobes, static Ward Mandalas, and `0 ms` instant `LogDrawer` / screen transitions; under normal motion, shared screen-wide flash cap `<= 3 flashes/s`; all actions reachable via keyboard (`F6`/`Tab`/arrows/`Q`/`F2`/`L`/`M`/`Shift+L`/`S`/`Space`/`Esc`), mouse, and Partial gamepad (`R3` Inspect, `Select`/`Back` `LogDrawer`); `Control.accessibility_live` uses `AccessibilityServer.LIVE_*` exclusively.
8. `[Screenshot]` **Art Bible §4 & Principle 1 Compliance:** Across `1920×1080` and `1280×720` (`75%–150%` `UiScale`), zero clipping or overlapping text, zero brass `#C9A25A` on parchment, zero cinnabar `#84191B` on dark wood, `#0B0D10` chips behind §7.5 log icons, crisp top-cropped vertical portraits (`200×250` / `145×180`) with `PlaceholderArt` fallback when missing, and unobstructed HP/Qi/Ward/floating numbers over darkened place paintings and Domain washes.
9. `[Screenshot + GdUnit]` **Bilingual VI / EN & Colourblind Parity:** All new (`ui.fight.open_log`, `ui.fight.close_log`, `ui.fight.open_log_tip`, plus Duel Scroll / Ward Mandala / Sidekick / Domain keys) and existing UI strings resolve via `loc.t()` in `en.po` and `vi.po` (zero `zh_CN/` edits), Vietnamese uppercase headers preserve `1.35 <= effective_line_height / px <= 1.55`, and greyscale/red-green colourblind mode distinguishes player/foe, buff/debuff, Ward Mandala, and damage types without relying on colour alone.
10. `[GdUnit]` **Performance Budget:** Screen opens within `<= 100 ms` and maintains `<= 16.7 ms` main-thread frame time during playback and scrubbing.
11. `[GdUnit + Screenshot]` **Spectator Replay Mode (`#50` / `ADR-0017`):** Launching via `## Job.` `replay_spectator_fight(replay_id)` renders `SpectatorModeBadge` (`"Authoritative"` vs `"Reenactment"`), `SpectatorReadOnlyPill` (zero-mutation banner), prominent `[Skip to Result (S)]`, and `[★ Pin Replay (N/8)]` (enforcing `8`-pin cap outside the `32`-entry rolling buffer), matches the recorded `winner_id` using pre-settlement fighter builds with zero `WorldDB` or `session.rng` mutation, and returns cleanly to `MapScreen` paused on close.

---

## Phase 1 Verification Checklist (Gate 1 — `D3` Sign-Off)

Before wiring Phase 2 `FightVfxLayer` & `CombatSfxMixer`, Phase 1 must pass every item below and present retained evidence in `production/qa/evidence/fight-rework/`:

- [ ] **Automated Fight UI Suite:** `python -I tools/run-tests-balanced.py --jobs 8 tests/unit/ui/ui_fight_log_test.gd tests/unit/ui/ui_fight_playback_test.gd` (plus new Phase 1 `LogDrawer`, `Diagram: Off` expansion, `ResultOverlayBanner`, anchor, and backdrop tests) passes with `0` failures.
- [ ] **UI Crawler Gate:** `crawl_ui.gd` on the refactored `FightScreen` reports `0` runtime errors, `0` layout overlaps/clipping, and `0` unexpected placeholder regressions.
- [ ] **Retained Visual Evidence Matrix (`production/qa/evidence/fight-rework/`):**
  - [ ] `1920×1080` — Normal Foreseen fight (`Diagram: On`, `LogDrawer` closed, EN + VI) showing `~44–45%` uncluttered Duel Scroll (zero ticker), darkened place-art backdrop, `200×250` vertical portraits, unobstructed HP/Shield/Linh lực bars, `~860–940 px` Clash Stage, 2-column outer-mirrored Build Engine (`FormationBoard` outer edges full bay H `~380–400 px`, `LowerTrays` inner edges), and `LogDrawerBtn` (`Fight Log (L)`) in `PlaybackStrip`.
  - [ ] `1280×720` — Compact floor (`Diagram: On`, `LogDrawer` closed, EN + VI) showing `~41%` Duel Scroll, `145×180` vertical portraits, `~460–520 px` Clash Stage, 2-column outer-mirrored Build Engine (`FormationBoard` `~260 px` H, `LowerTrays` with `LowerTraysScroll` safety guard), and zero clipping.
  - [ ] **`Diagram: Off` Mode (`1080p` & `720p`):** Straight-line full-bay `CombatArtsSection` (`48×48` boxes) above `LowerTrays`, dynamically expanded Duel Scroll (`~55–58%` @1080p / `~48–50%` @720p), crisp and unclipped.
  - [ ] **`LogDrawer` Open State (`1080p` & `720p`, EN + VI):** Centered `~700–780 px × ~78% H` Parchment Log Drawer (`z=18`) over scrim, `Summary | Full` (`M` / `Shift+L`), `LogFilterFlow` (1 row @1080p / 2 rows @720p), smart auto-open on art slot click, `HitBreakdownPanel` (`z=20`) cleanly above drawer, Post-Fight `Talismans Used` panel without clipping, and `Esc` priority chain verified.
  - [ ] **Post-Fight Result Overlay Banner (`1080p` & `720p`, `LogDrawer` closed):** Outcome + top 3 summary reasons + `[Open Fight Log (L)]` + `[Back to map (Esc)]` centered in Duel Scroll, plus badge indicator on `LogDrawerBtn`.
  - [ ] **Blind Mode (`1080p` & `720p`):** `BlindBadge` (`<= 24` chars), carried `50%` dimmed formations, `"?"` foe nodes, opening Blind notice inside `LogDrawer`.
  - [ ] **Heavenly Tribulation Mode (`1080p` & `720p`):** Storm *Thiên Kiếp* Duel Scroll backdrop, `TribulationWaveBadge`, live `run_remaining` / `run_pb_charges`.
  - [ ] **Companions Active vs. `0` Companions:** Sidekick emblems + `CompanionsStrip` visible when companions exist; `0 px` collapse with zero shift of portraits or vitals when `0` companions.
- [ ] **User Eyes-On Sign-Off (`D3`):** Approved in `production/plans/fight-screen-vfx-sfx-rework.md` before starting Phase 2.

---

## Open Questions (Carried Forward)

1. **Fight history retention (Resolved 2026-12-14 via `ADR-0017` & `design/ux/observer-and-chronicle.md`):** Rolling `32`-entry spectator replay buffer (`replay_descriptors`) plus up to **`8` permanently pinned replays** (`PinReplayBtn`).
2. **Ambush/Blind foe disclosure:** This spec retains `"?"` foe nodes on the diagram until each art fires (Combat Open Question 4).
3. **Boss phases:** Not modelled by the combat engine yet; fights remain strictly 1v1 (`no-spatial-fight.md`).
4. **Pattern library sync:** `Link line`, `Floating number`, and the new `Duel Scroll` / `Ward Mandala` VFX anchor pattern should be synced into `design/ux/interaction-patterns.md` once **D8** merges this branch into `main`.
