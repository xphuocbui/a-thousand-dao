# UX Spec: Game Menu and Settings

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Look**: Built in the illustrated style (`src/ui/windows/game_menu.gd` with `Illustrated.ground`, `Illustrated.inset`,
> `Illustrated.framed`): the Menu page opens on a framed place painting banner (`ui_windows.json` `menu.banner`,
> `res://assets/art/places/5.webp`) in a brass frame, and every page sits in a parchment inset on a darker wood ground.
> Buttons are dark wood plates with light text (`520 px` minimum centred modal width; scroll body sized by
> `GameMenu.fit_height`).
> **Author**: ux-designer
> **Last Updated**: 2026-12-14 (extends the shipped 4-key `"frontend"` save block to 8 keys per `ADR-0007` 2026-12-14 amendment; synced Observer load routing, detached default filename & slot badges)
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation), touch None
> **Accessibility Tier**: Standard (+ Reduced Motion + AccessKit for menus, panels, and HUD controls; `design/accessibility-requirements.md`)
> **Template**: UX Spec (lean: the headings of `design/ux/person.md`)
> **Related GDDs**: `design/gdd/save-load.md` (#5, `SAVE_VERSION = 3`, W8 sidecars, `AC-SL-03b`/`17`/`22`–`29`), `design/gdd/localization.md` (#34, `enabled_locales`, IME, `+40%`/`en_PSEUDO`), `design/gdd/market.md` (#20, `spirit_stone_format`), `design/gdd/codex-karmic-carryover.md` (`"ended"` mode & quarantine), `design/gdd/achievements.md` (profile store & quarantine), `design/gdd/world-generation.md` (shareable seed in pause & save rows)
> **Related ADRs**: `ADR-0005` (`TooltipLayer` / `EscRouter`), `ADR-0006` (Off-thread `BackgroundCall` / pure-peek), `ADR-0007` (extends the shipped 4-key `"frontend"` save block to 8 keys: 4 shipped mortal + 4 observer keys; `ADR-0007` 2026-12-14 amendment), `ADR-0010` (`Loc` / `TextNorm` / IME / AccessKit), `ADR-0011` (`SAVE_VERSION = 3`, `<dst>.swap`, W8 sidecars, rolling autosave, `SaveStore.delete()`, `"ended"`, quarantine), `ADR-0017` (Observer Mode, Sandbox Interventions & Tiered NPC Agency Facade)
> **Related UX Specs**: `design/ux/hud.md` (el. 4; HUD States; Tuning Knobs; Esc rules), `design/ux/interaction-patterns.md`, `design/ux/market-window.md` (`spirit_stone_format` sync), `design/ux/birth-creation.md` (post-load `perk_pick`), `design/accessibility-requirements.md`
> **Patterns used**: Centre window (as modal), Window sizes (`>= 520 px` centre modal, `GameMenu.fit_height`), Hero painting (banner), Wood ground and parchment inset, Confirm in place (extended with 3-button `[Save and quit]` `[Quit]` `[Cancel]`), Nested lockable tooltip (`TooltipLayer`), Reply strip (persistent `M4` status line; errors never auto-dismiss), Refusal note. **Library gaps tracked in `interaction-patterns.md`**: paged modal, save row, setting row (grouped under `"Settings controls"`).

---

## Purpose & Player Need

"Let me save, load, delete old slots, configure autosave and preferences, copy the world seed, or stop safely." The menu
is the one place for actions outside the simulated world: manual & rolling-autosave management, player settings
(language, UI scale, accessibility, tooltips, spirit-stone formatting, autosave, audio, notifications), world seed
sharing, and quitting. The game has no real-time pause (seasons are turns), so the menu changes nothing in the world; it
blocks input to the HUD while open.

## Player Context on Arrival

From `≡` in the top bar (element 4), `Esc` when nothing else answers it (`hud.md` Esc rules), `Ctrl+S` (Save), `Ctrl+L`
(Load), or Gamepad `Select / View`. The player is between actions; no job runs (the menu does not open while a season
resolves). On startup, if `CodexStore` or `AchievementStore` quarantined a corrupt profile file to `<dst>.corrupt.<ts>.bak`,
a non-auto-dismissing **Profile Quarantine Alert** banner surfaces until dismissed (`AC-SL-25a/b`).

## Navigation Position

A **modal centre window** over a dimmed screen (`hud.md` HUD States: `"Game menu (paused)"`), above Z6 and Z7, below
`TooltipLayer`. It hosts four pages in one frame: **Menu**, **Save**, **Load**, **Settings** (plus the **`Settings only`**
variant during a fight or tribulation, and the **`"ended"` read-only** variant when `playthrough_status == "ended"`).
It is not a Z6 window and has no history; `[Back]` on a sub-page returns to Menu.

**`EscRouter.pick()` precedence inside `GameMenu` (`ADR-0005` / `ADR-0010`):**
1. While Saving or Loading (`_busy()` is `true`): **consume `Esc`**, stay on the current page without closing or cancelling the job, and update `M4` status with `loc.t("err.busy.season_resolving")` (`"Not while the season resolves."`).
2. Active IME composition or focused Save-name `LineEdit`: cancel IME composition / blur the field on the **first `Esc`** (`InputGuards.is_text_input_active()`, guarding `DisplayServer.ime_get_text()` and `ime_get_selection()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`, `localization.md:188`).
3. Top open `TooltipLayer` level closes (returning focus to its source control).
4. Armed `Confirm in place` (`Quit` / `Overwrite` / `Load` / `Delete`) disarms (returning focus to the triggering button).
5. Sub-page (`Save` / `Load` / `Settings`) returns to `Menu` (or closes `GameMenu` directly in `Settings only` mode).
6. `Menu` closes `GameMenu` (`Resume`, returning focus to the opener control).

## Entry & Exit Points

| Entry | Opens at |
|---|---|
| `≡` (top bar) or `Esc` with nothing else to close | `Menu` (or `"ended"` Menu variant when `playthrough_status == "ended"`) |
| `Ctrl+S` | `Save` page (refused in `"ended"` mode with `"This life has ended"`, or while busy / in fight with `"Not while the season resolves."`) |
| `Ctrl+L` | `Load` page (refused while busy / in fight with `"Not while the season resolves."`) |
| Gamepad `Select / View` | `Menu` (`Start` is held for End turn, `hud.md`) |
| `Esc` in a fight or tribulation | **`Settings only`** (no Save, Load, Quit, Banner, or Back; `Esc` closes it) |
| `F1` | Opens the Wiki directly (a button on Menu shows the hint; Wiki answers `F1`) |

The menu may open over a blocking Z7 event card: it traps focus while open and returns focus to the card on close; the
card still blocks End turn.

**Exits & post-load modal routing (`save-load.md:191`):**
- `[Resume]` / `Esc` at base layer / Gamepad `B`: closes `GameMenu` and restores focus to the opener.
- `[New Game]` (shown in `"ended"` read-only mode): emits `new_game_requested()` to enter character/world creation.
- `[Quit]` / `[Save and quit]`: quits only after confirmation (and for `[Save and quit]`, **only** on `err == OK`; see `Quit & Save` contract below).
- **Successful Load**: closes `GameMenu`, swaps `session`, resets HUD delta baselines, restores the typed `save["frontend"]` block (extends the shipped 4-key block to 8 keys — 4 shipped mortal + 4 observer keys; `ADR-0007` 2026-12-14 amendment), closes stale panels, rebuilds map places, and routes strictly on playthrough & blocker state:
  1. `playthrough_status == "succession"` → opens `SuccessionScreen`.
  2. `playthrough_status == "ended"` → enters **read-only chronicle / world view** (`AC-SL-23`: End turn and all mutating actions disabled with `"This life has ended"`, `SuccessionScreen` never opened).
  3. `playthrough_status == "observer"` → loads `MapScreen` in the restored Observer Mode (`OBSERVER_READONLY`, `POST_DEATH_OBSERVER`, or `OBSERVER_GOD`) strictly **paused** (never auto-ticks on load), queues `save["frontend"].observer_last_run_speed` (`"1x" | "4x" | "10x"`, default `"1x"`) for Resume (`Space` / Play), and opens `observer_drawer_open` **only** when `sandbox_mode == true` (`design/ux/observer-and-chronicle.md` Surface 1G).
  4. Active save with `session.pending_blocker().kind == "perk_pick"` → immediately opens the **Destiny Perk picker** (`design/ux/birth-creation.md`) and syncs `TurnController` into `"Choose Destiny Perk"` until `commit_perk()` completes.
  5. Otherwise → returns to live `MapScreen` (including `POSSESSED_SANDBOX` with `playthrough_status == "active"` and `sandbox_mode == true`).

## Layout Specification

### ASCII Wireframe (centred modal, `520 px` minimum width, parchment inset on dark wood with brass frame)

Menu page (`"active"` vs. `"ended"` read-only mode):

```
+----------------------------------------------+
|  Game menu                               [×] |  M1 frame (title follows page)
|----------------------------------------------|
|  [⚠ Profile Quarantine Alert (if pending) ×] |  Non-auto-dismissing startup banner (AC-SL-25b)
| +------------------------------------------+ |  dark wood ground
| | [ painted banner, 150 px tall, brass ]   | |  M5 banner (Menu page only; decorative AccessKit)
| +------------------------------------------+ |
| | parchment inset                          | |
| |  [ Resume                 Esc ]          | |  M2 page body: wood-plate buttons
| |  [ New Game ]       *(shown in "ended")* | |
| |  [ Save game           Ctrl+S ]          | |  *(disabled in "ended": "This life has ended")*
| |  [ Load game           Ctrl+L ]          | |
| |  [ Settings ]                            | |
| |  [ Wiki                    F1 ]          | |
| |  [ Quit to desktop ]                     | |  *(arms: [Save and quit] [Quit] [Cancel])*
| +------------------------------------------+ |
|----------------------------------------------|
|  World seed 7 · Spring, Year 1200 [Copy seed]|  M3 footer: seed and date
|  status line (Saved to … / Finishing …)      |  M4 status (polite live region)
+----------------------------------------------+
```

The page body sits in a vertical-only scroll area (`520 px` high on tall viewports; on short screens `GameMenu.fit_height`
clamps it to `clamp(layout_height - 260, 280, 520)` so it never touches top/bottom edges at `1280×720`).

Save / Load page layout:
- **Save page**: Name `LineEdit` (default `"Lâm Phong, Spring Year 1200"` when `player != null`, or localized detached default **`"Observer, Spring Year 1200"`** when `player == null` so `Save` never dereferences a null `player.name`; `max_length` bound to `ui_windows.json` `saves.name_max = 48` UI chars), `[Save]`, then existing slots newest-first (`Autosave` slots tagged `Autosave`, rolling `divine_checkpoint_1..3` slots tagged with **`Divine Checkpoint`**, separated/badged so manual saves stay distinct), each showing name, single Playthrough Mode badge (`One Life` / `Continue`), mode/checkpoint badges (**`Observer`** [`assets/icons/ui/badge_observer_eye.png`], **`Sandbox`** [`assets/icons/ui/seal_sandbox.png`], and **`Divine Checkpoint`** [`assets/icons/ui/seal_thien_dao.png`] — Art Bible §7.17 painted `128×128` RGBA icons paired with legible text labels, zero raw Unicode dingbats), date, realm (or localized `"Observer View"` via `Loc` key **`ui.menu.observer_view`** + Observer emblem when detached, i.e., `playthrough_status == "observer"` or `realm_index < 0`, never `"Qi Refining Layer 1"` / crest `0`), **world seed**, file time, `[Overwrite]` (confirm in place), and **`[Delete]`** (confirm in place).
- **Load page**: Existing slots newest-first (manual + rolling `autosave_1..K` tagged `Autosave` + rolling `divine_checkpoint_1..3` tagged `Divine Checkpoint`), each showing name, single Playthrough Mode badge, painted Art Bible §7.17 mode/checkpoint badges (`Observer` / `Sandbox` / `Divine Checkpoint` with legible labels), date, realm (or localized `"Observer View"` via `Loc` key **`ui.menu.observer_view`** + Observer emblem when detached, i.e., `playthrough_status == "observer"` or `realm_index < 0`, never `"Qi Refining Layer 1"` / crest `0`), **world seed**, file time, `[Load]` (confirm in place) or refusal reason (greyed, focusable, full explanation in `TooltipLayer`), and **`[Delete]`** (confirm in place). Sidecar-less valid saves (`ok == true`) display `"No details for this file (an older save)."` cleanly without blank `" ·  · "` separators (`AC-SL-17`).

Settings page layout (parchment inset, label left, control right, then coming-soon note and `[Back]`):

```
|  Settings                                [×] |
|  Language                    [ English   v ] |  dynamic from l10n_config.json:enabled_locales
|  UI scale                    [ 100 %     v ] |  option row
|  Reduced motion              [ off (o)     ] |  toggle, on/off in words
|  Colourblind mode            [ off       v ] |  option row
|  Spirit Stone format         [ Plain     v ] |  plain / graded (synced with MarketWindow)
|  Tooltip delay         ---o---- 0.30 s       |  slider + value
|  Tooltip lock delay    ---o---- 0.80 s       |  slider + value
|  Tooltip close grace   ---o---- 0.50 s       |  slider + value
|  Tooltip lock modes    [✓] Delay [✓] Mid ... |  three toggles
|  Single-letter hotkeys       [ on (o)      ] |  toggle (Q and V stay on)
|  Map borders                 [ on (o)      ] |  toggle
|  Outliner shown              [ on (o)      ] |  toggle
|  Autosave cadence            [ Every 4 ssn ] |  option (Off / 1 / 2 / 4 / 8 seasons)
|  Autosave ring size          [ 3 slots   v ] |  option (K rolling slots: autosave_1..K)
|  Autosave on quit            [ on (o)      ] |  toggle
|  Audio volume (Music/SFX/UI/Ambience) 80%    |  4 sliders (0–100%, default 80%)
|  Notification settings       [ Toast / Kinds]|  toast duration + alert-kind toggles
|  Coming with the settings pass: Key bindings, brightness, End turn input.
|  [ Back ]                                    |
```

### Component Inventory

| Zone | Component | Type | Shows | Interactive |
|---|---|---|---|---|
| M1 | Title + close | Label + button | `"Game menu"`, `"Save game"`, `"Load game"`, `"Settings"` | `[×]` = Resume (refused while busy) |
| M1b | Profile Quarantine Alert | Non-auto-dismissing banner | Drains `CodexStore.take_notice()` / `AchievementStore.take_notice()` when corrupt profile stores are quarantined to `<dst>.corrupt.<ts>.bak` (`AC-SL-25a/b`); never shown for normal `<dst>.swap` recovery | `[Dismiss]` button (never auto-dismisses) |
| M5 Menu | Banner | Framed painting (`150 px` tall, brass frame) | `ui_windows.json` `menu.banner` (`res://assets/art/places/5.webp`), cropped to cover. Missing art renders `PlaceholderArt` (magenta stripes, `"No painting yet"`), never a blank or finished-looking frame (`design/ux/interaction-patterns.md` Hero painting / `.agents/rules/`). Menu page only; hidden in `Settings only` | No (explicitly marked decorative for AccessKit; zero text drawn over picture) |
| M2 | Parchment inset | Panel on dark wood ground | Holds page buttons, save/load rows, and settings rows | No |
| M2 Menu | Primary buttons | Wood-plate buttons with key hints | `[Resume]` (`Esc`), `[New Game]` (in `"ended"` mode), `[Save game]` (`Ctrl+S`; disabled in `"ended"` with `"This life has ended"`), `[Load game]` (`Ctrl+L`), `[Settings]`, `[Wiki]` (`F1`), `[Quit to desktop]` | Yes |
| M2 Quit | Confirm in place (3-button) | Inline row | `"Quit? Progress since your last save is lost."` `[Save and quit]` `[Quit]` `[Cancel]` (focus lands on `[Cancel]`). In `"ended"` mode, `[Save and quit]` is hidden | Yes (`Quit & Save` checks `_busy()` first, auto-disambiguates `_2`/`_3`, quits only on `err == OK`) |
| M2 Sub-pages | Back | Button (last in scroll body) | Returns to Menu (omitted in `Settings only`) | Yes |
| M2 Save | Name field + `[Save]` | `LineEdit` + button | Save display name (mortal default `"Lâm Phong, Spring Year 1200"`; detached `player == null` default `"Observer, Spring Year 1200"` via `loc.fmt`; `max_length` = `ui_windows.json` `saves.name_max`, default `48` UI chars; IME-safe) | Yes; `Enter` saves; `Esc` blurs first |
| M2 Save | Save rows | Rows | Name, **single visible Mode / Lifecycle badge** rendered via `GameMenu.mode_badge()` (`game_menu.gd:798-817`), `GameMenu._add_mode_badge()` (`game_menu.gd:1785-1814`), and `GameMenu._row_a11y_name()` (`game_menu.gd:1870-1873`) — displaying localized `One Life` / `Continue` for mortal slots, **`Observer`** / **`Observer · Sandbox`** for `playthrough_status == "observer"`, and **`<Mode> · Sandbox`** (`One Life · Sandbox` / `Continue · Sandbox`) for `playthrough_status == "active"` with `sandbox_mode == true`, with matching localized `TooltipLayer.set_tip()` summaries and AccessKit labels (`AC-SL-03b`), `Autosave` tag if `autosave_1..K`, painted Art Bible §7.17 `Observer` (`badge_observer_eye.png`) / `Sandbox` (`seal_sandbox.png`) / `Divine Checkpoint` (`seal_thien_dao.png`) badges with legible labels when applicable (deriving `Sandbox` strictly from the W8 `meta/<slot>.json` sidecar's `sandbox_mode: bool` with zero main-thread multi-MB save parsing per `ADR-0006`, distinguishing `OBSERVER_GOD` from `OBSERVER_READONLY` when `playthrough_status == "observer"` and `POSSESSED_SANDBOX` from `MORTAL_PLAY` when `playthrough_status == "active"`), game date, realm (or localized `"Observer View"` via `Loc` key `ui.menu.observer_view` + Observer emblem when detached), **world seed** (`world-generation.md:821`), file time; `[Overwrite]` (`Confirm in place`) and **`[Delete]`** (`Confirm in place`: `"Delete '<name>'? Cannot be undone. [Delete] [Cancel]"`) | Yes |
| M2 Load | Load rows | Rows | Same metadata — including localized `GameMenu.mode_badge()` / `_add_mode_badge()` / `_row_a11y_name()` badges, tooltips, and AccessKit labels (`Observer` / `Observer · Sandbox` for `playthrough_status == "observer"`, `<Mode> · Sandbox` for `playthrough_status == "active"` + `sandbox_mode == true`) and painted `Observer` / `Sandbox` / `Divine Checkpoint` badges (with `Sandbox` derived strictly from sidecar `meta/<slot>.json`'s `sandbox_mode: bool` — zero main-thread save parsing per `ADR-0006` — distinguishing `OBSERVER_GOD` vs `OBSERVER_READONLY` and `POSSESSED_SANDBOX` vs `MORTAL_PLAY`) + `[Load]` (`Confirm in place`: `"Load? Unsaved progress is lost."` beside `[Cancel]`) or incompatibility reason (greyed row stays focusable with `TooltipLayer.set_tip()` reason, zero `tooltip_text`), plus **`[Delete]`** (`Confirm in place`). Sidecar-less valid saves (`ok == true`) display `"No details for this file (an older save)."` without blank `" ·  · "` separators (`AC-SL-17`) | Yes |
| M2 Settings | **1. Language (`locale`)** | Option row | Dynamically populated from **`assets/data/l10n_config.json:enabled_locales`** (never a static `options` array in `ui_windows.json:settings.locale`, `ADR-0010`); native-script labels (`"Tiếng Việt"`, `"English"`, future `"简体中文"`, `"繁體中文"`). Applies live in `< 50 ms`, `0` `WorldDB`/`session.rng` writes; refused while busy | Yes, live |
| M2 Settings | **2. UI scale** | Option row | `75 / 90 / 100 / 115 / 125 / 150 %` (capped per window) | Yes, live |
| M2 Settings | **3. Reduced motion** | Toggle | `on` / `off` in words | Yes, live |
| M2 Settings | **4. Colourblind mode** | Option row | `off` / `red-green` | Yes, live |
| M2 Settings | **5. Spirit Stone format (`spirit_stone_format`)** | Option row | `Plain` (`"plain"`, default) / `Graded` (`"graded"`); registered in `ui_windows.json` `"settings"`, persisted in `PlayerSettings`, synced bidirectionally with `MarketWindow` `[Plain │ Graded]` toggle (`market-window.md:425`) | Yes, live |
| M2 Settings | **6–8. Tooltip timings** | 3 Sliders + values | Tooltip delay (`0–2 s`), Tooltip lock delay (`0.5–3 s`), Tooltip close grace (`0.3–2 s`) | Yes, live |
| M2 Settings | **9. Tooltip lock modes** | 3 Toggles | After delay / On middle click / On click (any combination) | Yes, live |
| M2 Settings | **10–12. Hotkeys, Map borders, Outliner** | 3 Toggles | Single-letter window hotkeys (`on`/`off`; `Q` & `V` stay on), Map borders (`on`/`off`), Outliner shown (`on`/`off`) | Yes, live |
| M2 Settings | **13–15. Rolling Autosave (`AC-SL-29`)** | 2 Options + Toggle | **Cadence** (`Off` / every `N` seasons), **Ring size `K`** (`autosave_1..autosave_K`), **Autosave on quit** (`on`/`off`); runs off-thread via `<dst>.swap`, never overwrites manual slots | Yes, live |
| M2 Settings | **16–19. Audio volume (4 buses)** | 4 Sliders + `%` | **Music**, **SFX**, **UI**, **Ambience** (`0–100%`, default `80%`, `accessibility-requirements.md:162` Basic tier; persisted in `PlayerSettings`; audio-bus DSP wiring awaits `#38` Audio) | Yes |
| M2 Settings | **20. Notification settings** | Slider / Toggle group | Toast duration & alert-kind visibility toggles (`interaction-patterns.md:432`) | Yes |
| M2 Settings | Coming soon note | Text | `"Coming with the settings pass: key bindings, brightness, and End turn input."` (Audio bus output connects when `#38` Audio lands.) | No |
| M3 | Seed and date | Text + `[Copy seed]` | `"World seed 7 · Spring, Year 1200"` (formatted via `loc.fmt`) | `[Copy seed]` copies seed to clipboard & confirms in `M4` |
| M4 | Status line | Text | `"Saved to …"`, `"Loaded"`, `"Deleted …"`, `"Finishing seasonal ratings before saving…"`, or persistent refusal/error reason | `AccessibilityServer.LIVE_POLITE` live region; errors never auto-dismiss |

Settings are profile-wide (`user://settings.cfg`), applied immediately on change; defaults live in
`assets/data/ui_windows.json` `"settings"` (with `locale` options injected exclusively from `l10n_config.json:enabled_locales`).

### Information Hierarchy

1. Primary modal action (`Resume`, `Save`, `Load`, `Settings`, `Quit`; plus `New Game` in `"ended"` mode).
2. Slot identity, safety warnings (`One Life`/`Continue` badge, seed, `Autosave` tag, confirmation prompts), and Profile Quarantine notices.
3. Persistent status feedback (`M4`) and shareable world seed (`M3`).

## States & Variants

| State | What changes |
|---|---|
| Menu (`"active"`) | Six buttons (`Resume`, `Save`, `Load`, `Settings`, `Wiki`, `Quit to desktop`) |
| **Menu (`"observer"`)** | Same six buttons as `"active"` (`[Save game]` and `[Save and quit]` remain **enabled** across all detached Observer states — `OBSERVER_READONLY`, `POST_DEATH_OBSERVER`, `OBSERVER_GOD` — with localized detached Save default `"Observer, Spring Year <year>"`; `[New Game]` is **omitted**, appearing only in `"ended"` mode) |
| **Menu (`"ended"` read-only mode, `AC-SL-23`)** | `[Save game]` disabled with `"This life has ended"` (`TooltipLayer` + inline reason); **`[New Game]`** button added above `[Load game]`; `[Resume]` returns to read-only chronicle/world view; `[Save and quit]` omitted from Quit confirm |
| Quit armed | 3-button confirm row (`[Save and quit]` `[Quit]` `[Cancel]`) replaces `[Quit to desktop]`; initial focus on `[Cancel]` |
| **Saving / Loading / Mid-season Drain (`BackgroundCall`)** | All mutating & navigation buttons disabled; `TooltipLayer.busy: Callable` returns `true`; `M4` shows `"Saving…"` / `"Loading…"` — or **`"Finishing seasonal ratings before saving…"`** when draining an in-flight mid-season `_rating_batch` (`save-load.md:154`); `Esc` is consumed and stays on the page with `"Not while the season resolves."` |
| **Quit & Save contract (`AC-SL-24`)** | Checks `if _busy():` **before** setting `_quit_after_save = true` (refusing with `loc.t("err.busy.season_resolving")`). If `default_name`'s normalized stem collides case-insensitively on disk, auto-disambiguates as `<stem>_2`, `<stem>_3`, … (trimming base stem to stay `<= 64` UTF-8 bytes) with no modal or manual-slot overwrite. Calls `get_tree().quit()` **only** on `err == OK`; on write failure, resets `_quit_after_save = false`, keeps `GameMenu` open, and displays the error in `M4` |
| Save failed | `M4` persistently displays the error; nothing else closes or mutates |
| Load refused | `M4` shows the session's refusal reason (e.g., retired v2 300-level ladder, mismatched `map_version`/`provinces_version`/`world_data_version`); current world stays intact |
| **Profile Quarantine Alert (`AC-SL-25a/b`)** | Non-auto-dismissing `M1b` banner displays `CodexStore.take_notice()` / `AchievementStore.take_notice()` after corrupt profile quarantine to `<dst>.corrupt.<ts>.bak` |
| No saves | Load page shows `"No saves yet."` |
| Event waiting | Saving and loading remain available; the menu does not answer the waiting event |
| Settings only | In a fight or tribulation: Settings page alone, no M5 Banner, no `[Back]`, `Esc` closes directly |
| **Name collision (case-insensitive, `AC-SL-22`)** | A new save whose `TextNorm.safe_slot_stem()` matches an existing slot **case-insensitively** arms `Confirm in place` targeting `"overwrite:" + matched_existing_slot` (preserving on-disk casing) and names the slot in `M4` |
| Delete armed (`AC-SL-29`) | Clicking `[Delete]` on a Save/Load row arms `"Delete '<name>'? Cannot be undone. [Delete] [Cancel]"` (focus on `[Cancel]`); confirming emits `delete_requested(slot)` |
| File unreadable / sidecar-less | Unreadable file shows `"Cannot read this file"` on its row; valid sidecar-less save (`ok == true`) shows `"No details for this file (an older save)."` without blank separators (`AC-SL-17`) |
| Banner art missing | M5 frame displays `PlaceholderArt` (`"No painting yet"`); buttons below are unaffected |
| Tall page / Compact (`1280×720`) | `GameMenu.fit_height` clamps scroll area to `clamp(layout_height - 260, 280, 520)`; vertical scroll only; title (`M1`), footer (`M3`), and status (`M4`) remain pinned in view |

## Interaction Map

| Input | Action |
|---|---|
| `≡` / `Esc` | Open menu; inside menu follows `ADR-0005`/`ADR-0010` `EscRouter.pick()` (busy consume → IME/LineEdit blur → top `TooltipLayer` → armed confirm → sub-page to Menu → close) |
| `Tab`, `Shift+Tab`, `Up` / `Down` | Move between buttons, Save/Load row controls, and Settings rows |
| `Left` / `Right` | Adjust focused Settings slider or cycle Option row |
| `Enter` / `Space` / click | Activate focused button or toggle Settings switch |
| `Ctrl+S` / `Ctrl+L` | Jump directly to Save / Load page (works when menu is closed, refused if busy/fight/ended-save) |
| `Q` / `F2` (Gamepad `Y`) | `tooltip_open`: opens `TooltipLayer` tooltip on focused disabled/incompatible row or setting control |
| Gamepad `Select / View`, `A` / `B`, D-pad | `Select / View` opens Menu; D-pad navigates rows (`Left`/`Right` adjusts sliders/options); `A` activates/toggles; `B` follows `EscRouter` unwind stack; `Y` opens tooltip |

Every key is rebindable once key-binding settings exist (`hud.md` Platform Adaptation).

**Initial focus & complete Focus Order:**
- Focus is trapped inside `GameMenu` while open and returns to the opener control on close.
- **Menu**: `M1 [×]` → `[M1b Quarantine Dismiss if visible]` → `[Resume]` (initial focus) → `[New Game]` (if `"ended"`) → `[Save game]` → `[Load game]` → `[Settings]` → `[Wiki]` → `[Quit to desktop]` (or armed `[Save and quit]` → `[Quit]` → `[Cancel]` with initial focus on `[Cancel]`) → `M3 [Copy seed]`.
- **Save**: `M1 [×]` → `Name LineEdit` (initial focus) → `[Save]` → for each row top-to-bottom: `[Overwrite]` → `[Delete]` (when armed: `[Confirm]` → `[Cancel]`, initial focus `[Cancel]`) → `[Back]` → `M3 [Copy seed]`.
- **Load**: `M1 [×]` → for each row top-to-bottom: `[Load]` (or focusable greyed-row label with `TooltipLayer` reason; initial focus on first enabled `[Load]`) → `[Delete]` (when armed: `[Confirm]` → `[Cancel]`, initial focus `[Cancel]`) → `[Back]` → `M3 [Copy seed]`.
- **Settings**: `M1 [×]` → each Setting row control top-to-bottom (initial focus on `Language`, then `UI scale` … `Notification settings`; `Up`/`Down` moves rows, `Left`/`Right` adjusts sliders/options, `Enter`/`Space`/`A` toggles switches) → `[Back]` (omitted in `Settings only`) → `M3 [Copy seed]`.

## Data Requirements

- **Canonical Slot Normalization (`ADR-0010` / `ADR-0011`)**: `GameMenu.slot_name()` and `SaveStore._path()` delegate strictly to Foundation **`TextNorm.safe_slot_stem(text, 64)`** (`src/core/text_norm.gd`): folds Vietnamese diacritics (`"Lâm Phong 2"` → **`"lam_phong_2"`**), strips ASCII control chars (`0x00–0x1F`, `0x7F`), collapses non-`[a-z0-9]` runs to `_`, maps `""`/`"."`/`".."` → `"save"`, truncates to **`<= 64` UTF-8 bytes** and re-trims trailing `_` **before** checking the 22 Windows DOS reserved device names (`CON`, `PRN`, `AUX`, `NUL`, `COM1`–`COM9`, `LPT1`–`LPT9`, prefixing `"slot_"` so folded `"Còn"`/`"Côn"` → **`"slot_con"`**). The Save `LineEdit` binds `max_length` to `ui_windows.json` `saves.name_max` (default `48` UI characters, distinct from the `64`-byte stem cap). Overwrite detection matches existing stems **case-insensitively** (`"overwrite:" + matched_existing_slot`, `AC-SL-22`).
- **Full Off-Thread Save Pipeline (`ADR-0006` / `ADR-0007` / `ADR-0011`)**:
  1. **Main thread (pre-job)**: Snapshot a deep copy of the **`save["frontend"]` block** (extends the shipped 4-key block to 8 keys — 4 shipped mortal + 4 observer keys; `ADR-0007` 2026-12-14 amendment: `{"outliner_pins": Array, "focus_baselines": Dictionary, "once_per_bottleneck": bool, "once_per_lifespan": bool, "observer_last_run_speed": String, "observer_auto_pause": Dictionary, "observer_drawer_open": bool, "map_traveler_filter": Dictionary}`) plus sidecar display metadata.
  2. **Worker thread (`BackgroundCall`)**: Execute `session.to_dict()` (calling `multi_end()` without cancelling a persisted `seal_phu_bao` `sealing_job`, and draining mid-season `_rating_batch` with status `"Finishing seasonal ratings before saving…"`), attach `"frontend"`, serialize via **`JSON.stringify(d, "", false, true)`** (`full_precision = true`), commit via **`SaveStore.write()`** (Windows-safe **`<dst>.swap`** atomic rename protocol; **`SAVE_VERSION = 3`**, fail-closed `w_meta`, `<= 25 MiB` budget / `64 MiB` hard read cap), write the W8 sidecar, and refresh `MapSaveCoordinator.build_save_rows()` (wrapped by `MapScreen._save_rows()`) — zero multi-MB serialization or disk I/O on the main thread.
- **W8 Typed `meta/<slot>.json` Sidecar (`ADR-0011`)**: Stores **19 canonical typed fields** (`name`, `date`, `realm`, `year`, `season`, `realm_index`, `stage`, `time`, `unix`, `playthrough_mode`, `playthrough_status`, `version`, `map_version`, `provinces_version`, `world_data_version`, `save_mtime`, `save_size`, `seed`, `sandbox_mode`), constructed across **`MapSaveCoordinator.build_save_request()` (`map_save_coordinator.gd:308-319`)** and **`MapSaveCoordinator.execute_save_job()` (`map_save_coordinator.gd:350-368`)** — where `execute_save_job()` writes **`"seed"` strictly as `String`** (`str(out.get("seed", ""))`, matching `session_persistence.gd:38` so 64-bit seeds never lose JSON float64 precision), and optional **`sandbox_mode: bool`** defaults to **`false`** on legacy sidecars and is populated on save from **`session.is_sandbox_mode()` / `sandbox_latched`**. For `playthrough_status == "observer"`, `build_save_request()` / `sidecar_meta` writes **`realm_index: -1, stage: -1`** and localized fallback `realm` via `Loc` key **`ui.menu.observer_view`**, AND `GameMenu.format_save_row_realm()` / `_save_realm_index()` checks **`str(s.get("playthrough_status", "")) == "observer" or int(s.get("realm_index", -1)) < 0`** to display localized `"Observer View"` (`ui.menu.observer_view`) + Observer emblem instead of `"Qi Refining Layer 1"` / crest `0`. **`GameMenu.mode_badge()` (`game_menu.gd:798-817`)**, **`GameMenu._add_mode_badge()` (`game_menu.gd:1785-1814`)**, and **`GameMenu._row_a11y_name()` (`game_menu.gd:1870-1873`)** lock localized badges, badge styling, `TooltipLayer.set_tip()` summaries, and AccessKit names for `playthrough_status == "observer"` (`Observer` / `Observer · Sandbox`) and `playthrough_status == "active"` + `sandbox_mode == true` (`<Mode> · Sandbox`) so Observer and Sandbox slots never misrender or announce as active mortal `[One Life]` / `[Continue]`. **`MapSaveCoordinator.build_save_rows()`** (wrapped by `MapScreen._save_rows()`) merges sidecars strictly via an **explicit 19-field typed allowlist** (never `row.merge(m, true)`), accepts `String` for `"seed"` while coercing legacy exact JSON ints via `str(int(v))`, derives the painted `Sandbox` badge strictly from sidecar `sandbox_mode: bool` (zero main-thread multi-MB save parsing per `ADR-0006`, cleanly distinguishing `OBSERVER_GOD` from `OBSERVER_READONLY` when `playthrough_status == "observer"` and `POSSESSED_SANDBOX` from `MORTAL_PLAY` when `playthrough_status == "active"`), verifies `save_mtime` and `save_size` against `<slot>.json` (treating mismatched sidecars as stale fallback), **fails closed** when a fresh sidecar omits `version`, `map_version`, `provinces_version`, or `world_data_version`, mirrors `load_dict()`'s dedicated v2 (300-level ladder) refusal message, and invalidates/deletes `meta/<slot>.json` on `SaveStore.delete(slot)` and `TerminalApp._save()`.
- **Off-Thread Load, Profile Injection, & `old.shutdown()` (`ADR-0006` / `ADR-0007` / `ADR-0011`)**: Load runs off-thread via `BackgroundCall`, injecting **`CodexStore`** and **`AchievementStore`** into `GameSession.new()` **before** `load_dict()` (`TR-codex-001`, never rolling back profile stores). On success, `MapScreen` swaps `session`, resets HUD baselines, restores the `save["frontend"]` block (extends the shipped 4-key block to 8 keys — 4 shipped mortal + 4 observer keys; `ADR-0007` 2026-12-14 amendment) with **per-field typed load guards** (`is Dictionary`, `is Array`, `is String`, `is bool`; clearing mortal `focus_baselines`, `once_per_bottleneck`, `once_per_lifespan` on Continue-mode succession while restoring `observer_last_run_speed`, `observer_auto_pause`, `observer_drawer_open` [only if `sandbox_mode == true`], and `map_traveler_filter` via `MapSaveCoordinator`), and runs **`old.shutdown()` off the main thread**, periodically reaping finished shutdown `Thread` handles in `_process()` and joining both `_job` and all pending shutdown threads on `NOTIFICATION_WM_CLOSE_REQUEST` / `NOTIFICATION_PREDELETE`.
- **Slot Deletion & Rolling Autosave (`AC-SL-29`, `ADR-0011`)**: `SaveStore.delete(slot)` removes `<slot>.json` + any orphaned `<slot>.json.swap`, and `MapScreen` deletes `meta/<slot>.json`. Rolling autosaves rotate off-thread via `<dst>.swap` across `autosave_1..autosave_K` without ever overwriting manual slots.
- **Unified Test-Run Isolation (`AC-SL-27`, `ADR-0011`)**: `--demo`, `--shot-and-quit`, and `--windowed-run` route through `MapScreen._is_test_run()` to isolate all five stores (`SaveStore`, `PlayerSettings`, `OutlinerPins`, `CodexStore`, `AchievementStore`) from real `user://` data.

| Data | Owner | Update Frequency / Trigger | Null Handling |
|---|---|---|---|
| Save / Load slot list | `SaveStore.list_slots()` + `MapSaveCoordinator.build_save_rows()` (wrapped by `MapScreen._save_rows()`) | On opening Save/Load page, after Save/Delete/Autosave | Empty → `"No saves yet."` |
| W8 `meta/<slot>.json` sidecar (19 canonical typed fields, incl. `year`, `season`, `realm_index`, `stage`, `seed: String`, and optional `sandbox_mode: bool`) | `MapScreen` / `MapSaveCoordinator` (`build_save_request()` `L308-319`, `execute_save_job()` `L350-368`, `build_save_rows()`) UI-owned sidecar index | Written off-thread on Save (`seed` written as `String` via `str(out.get("seed", ""))` matching `session_persistence.gd:38`; `sandbox_mode` from `session.is_sandbox_mode()` / `sandbox_latched`; detached `playthrough_status == "observer"` writes `realm_index: -1, stage: -1` & localized `ui.menu.observer_view` fallback `realm`); invalidated on `SaveStore.delete()` & `TerminalApp._save()` | Legacy exact JSON int `seed` → coerced via `str(int(v))`; missing `sandbox_mode` on legacy sidecar → `false`; detached `playthrough_status == "observer"` or `realm_index < 0` → `ui.menu.observer_view` + Observer emblem and `GameMenu.mode_badge()` / `_add_mode_badge()` / `_row_a11y_name()` `Observer` / `Observer · Sandbox` badge/tooltip/a11y; missing or stale (`mtime`/`size` mismatch) sidecar → valid `ok: true` row with `"No details for this file (an older save)."` (no blank separators) |
| `save["frontend"]` block (extends the shipped 4-key block to 8 keys) | `MapScreen` / `MapSaveCoordinator` / `OutlinerPins` / `TurnController` (`ADR-0007` 2026-12-14 amendment) | Deep-copied pre-job on Save; typed-guard restored on Load | Missing/mistyped key → per-field safe fallback (pins kept, baselines `{}`, flags `false`, observer keys fall back to `"1x"` / `story` preset / `false` / `{mortal: "off", observer: "watched"}`) |
| World seed & date (`M3`) | `GameQuery.world_seed(s)` & `GameQuery.clock(s)` (pure-peek) | On menu open, after Load, on `locale_changed` | Unavailable → `"—"` and `[Copy seed]` disabled |
| Player settings (`locale`, scale, format, autosave, audio, notifications) | `PlayerSettings` (`user://settings.cfg`) + `l10n_config.json:enabled_locales` | Loaded at boot; persisted immediately on every control change | Missing file/key → `ui_windows.json` defaults (and OS locale detection when `locale` unstored) |
| Profile Quarantine notices (`M1b`) | `CodexStore.take_notice()` / `AchievementStore.take_notice()` | Drained on `MapScreen` startup | Empty string → banner hidden |
| Status line (`M4`) & Busy / Drain state | `GameMenu` / `TurnController` (`BackgroundCall`) | Live on save/load/delete/drain/copy/refusal | Empty → blank line; error persists until next action |

## Events Fired

- Action / persistence signals (handled by `MapScreen` → `TurnController` / off-thread `BackgroundCall`):
  - `save_requested(slot)`
  - `load_requested(slot)`
  - `delete_requested(slot)` (invokes `SaveStore.delete(slot)` + removes `meta/<slot>.json`)
  - `quit_requested(save_first)`
  - `new_game_requested()` (from `"ended"` read-only mode)
- UI / settings signals (zero `GameSession` / `WorldDB` writes):
  - `wiki_requested()`
  - `setting_changed(key, value)` (including `locale` → live `< 50 ms` swap with `0` DB/RNG writes; `spirit_stone_format` → synced with `MarketWindow`; rolling autosave knobs)
- **Null-event UI-only actions** (emit zero session mutations): switching pages (`Menu`/`Save`/`Load`/`Settings`), clicking `[Copy seed]`, arming/cancelling confirms, and opening/closing `GameMenu`.

## Transitions & Animations

Fades in over `motion_fast` (`0 ms` instant under Reduced Motion, checking both `PlayerSettings.reduced_motion` and
`DisplayServer.accessibility_should_reduce_animation() == 1`); the dim backdrop is instant.

## Input Method Completeness Checklist

- [x] Keyboard: every button, Save/Load row action (`Overwrite`/`Load`/`Delete`), and Settings control reachable in deterministic Tab/arrow order; `Left`/`Right` adjusts sliders/options; `Q`/`F2` opens tooltips; `Esc` unwind stack
- [x] Mouse: everything clickable; hover tooltips via `TooltipLayer`
- [x] Gamepad: `Select`/`View` opens, D-pad navigates rows, `Left`/`Right` adjusts sliders/options, `A` activates/toggles, `Y` opens tooltip, `B` backs out (Partial)
- [x] No hover-only information: refusal reasons and incompatible-save explanations appear inline and in `TooltipLayer` (`Q`/`F2`/`Y`)

## Accessibility

- **Committed tier**: **Standard** (+ Reduced Motion + AccessKit for menus, panels, and HUD controls; `design/accessibility-requirements.md`).
- **Godot 4.7.1 AccessKit APIs (`ADR-0010` / `ADR-0005`)**:
  - `M4` status line sets `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` (never deprecated `DisplayServer.AccessibilityLiveMode`).
  - OS accessibility queries (`DisplayServer.accessibility_should_reduce_animation()`, `accessibility_should_increase_contrast()`, `accessibility_screen_reader_active()`) are checked strictly against **`== 1`** (tri-state `int`, never GDScript truthiness).
  - **Decorative Banner**: `M5` Banner is explicitly marked decorative for AccessKit (zero text drawn over it; skipped by screen readers).
  - **Tooltips**: Incompatible-save rows and disabled controls use **`TooltipLayer.set_tip()`** exclusively (zero built-in `Control.tooltip_text` or `PopupMenu.set_item_tooltip`).
- **Focus, scale, hit targets, & contrast**: Modal traps focus while open and returns focus to opener on close. Typography follows the Art Bible §7.11 recommended type scale (`11–28 px` at `100%` scale — body typically `14–16 px`, secondary/tooltip detail `14 px`, micro-labels/badges `11–13 px`, retiring the legacy `14/16 px` hard floor per the 2026-12-01 ruling in `design/ux/hud.md`), verified across **`75%–150%` UI scale**; all buttons, row controls, toggles, and sliders meet **`>= 24×24` screen px (`>= 32` layout px)** hit targets; contrast **`>= 4.5:1`** for text on parchment and wood plates, **`>= 3:1`** for controls and focus rings (never reduced by the backdrop dim). Toggles state `on`/`off` in words; Save/Load rows include the single Playthrough Mode badge (`One Life`/`Continue`) plus any applicable `Observer` / `Sandbox` / `Divine Checkpoint` badges in `accessibility_name` (`AC-SL-03b`).

## Localization Considerations

- **100% dependency-injected `Loc` (`ADR-0010`)**: Every UI label, button, confirmation, refusal message, date, and number routes through injected `loc.t()`, `loc.tn()`, `loc.resolve_data()`, and `loc.fmt.*` (bare `tr()`, `tr_n()`, `TranslationServer.translate()`, static `Loc.t()`, and Autoloads are **strictly forbidden** per `control-manifest.md:162`).
- **Vietnamese IME & Hotkey Safety (`ADR-0010`, `localization.md:188`)**: Save names accept full Vietnamese typing; `InputGuards.is_text_input_active()` checks `LineEdit` focus alongside `DisplayServer.ime_get_text()` / `ime_get_selection()` **guarded by `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`** so all single-letter hotkeys are suppressed while typing and the first `Esc` blurs/cancels the input instead of closing `GameMenu`.
- **`+40%` expansion & `en_PSEUDO` budget** inside the `520 px`-minimum modal (`1280×720` `100%` & `1920×1080` `150%` scale cap):

| Element | Max Char Budget (EN / `+40%`) | Overflow / Wrapping Behavior |
|---|---|---|
| M2 Menu primary buttons + hint | 22 / 31 label · 8 / 11 hint | Single line; button height grows & wraps if needed (`>= 32 px` min) |
| M2 Quit 3-button confirm row | 54 / 76 prompt · 16 / 22 per btn | Prompt wraps above; `[Save and quit]` `[Quit]` `[Cancel]` wrap to 2 rows cleanly inside `520 px` |
| M2 Save / Load row metadata + buttons | 48 UI chars name · 64 / 90 meta | Name & metadata word-wrap (never clip); `[Overwrite]`/`[Load]` + `[Delete]` wrap to right/sub-row cleanly |
| M2 Settings label / value control | 28 / 40 label · 20 / 28 value | Label wraps to 2 lines if needed; right-aligned control preserves min width |
| M3 World seed & date footer | 44 / 62 text · 14 / 20 button | Text wraps left of `[Copy seed]` (or stacks above button under `+40%`) |
| M4 Status line & M1b Quarantine alert | 140 / 196 chars | Multi-line word-wrap; never truncates errors or quarantine paths |

## Acceptance Criteria

- [ ] `[GdUnit]` Menu navigation & `EscRouter`: Menu shows primary buttons in order; `Esc` follows busy-consume → IME/LineEdit blur (`InputGuards.is_text_input_active()`, guarded by `FEATURE_IME`) → top `TooltipLayer` → armed confirm → sub-page to Menu → close; `Settings only` shows Settings without Banner or `[Back]` and closes on `Esc`.
- [ ] `[GdUnit]` Busy `Esc` & `TooltipLayer.busy`: **`Esc` while busy is consumed and stays on the page without closing or cancelling the job**, updating `M4` with `"Not while the season resolves."`, while `TooltipLayer.busy.call()` returns `true`.
- [ ] `[GdUnit]` Quit & `Quit & Save` (`AC-SL-24`): Quit arms 3-button confirm with focus on `[Cancel]`; Cancel disarms without emitting; Quit emits `quit_requested(false)`; `Save and quit` checks `_busy()` before arming `_quit_after_save`, auto-disambiguates colliding stems case-insensitively as `_2`/`_3` within `<= 64` UTF-8 bytes, and quits **only** on `err == OK` (resetting `_quit_after_save = false` and staying open with `M4` error on failure).
- [ ] `[GdUnit]` Save round-trip, `TextNorm.safe_slot_stem()`, & overwrite (`TR-save-001`, `AC-SL-22`): `SaveStore.write()` (`SAVE_VERSION = 3`, `<dst>.swap`, `full_precision = true`) round-trips `to_dict()` under **JSON-normalized structural equality** (whole-number floats equal ints, non-integral floats within `<= 1e-12 * max(1.0, |a|)`); `"Lâm Phong 2"` normalizes to `"lam_phong_2"` and `"Còn"` to `"slot_con"` within `<= 64` bytes (`LineEdit.max_length == 48`); case-insensitive slot collision arms `"overwrite:" + matched_existing_slot`.
- [ ] `[GdUnit]` Confirmed deletion & rolling autosave (`AC-SL-29`): `[Delete]` arms confirm and emits `delete_requested(slot)`, removing `<slot>.json`, `<slot>.json.swap`, and `meta/<slot>.json`; rolling autosave rotates off-thread across `autosave_1..autosave_K` via `<dst>.swap` without ever overwriting manual slots.
- [ ] `[GdUnit]` W8 sidecars, row metadata, detached save name, & refused loads (`AC-SL-03b`, `AC-SL-17`): `MapSaveCoordinator.build_save_request()` (`map_save_coordinator.gd:308-319`), `execute_save_job()` (`L350-368`), and `build_save_rows()` (wrapped by `MapScreen._save_rows()`) populate and merge all **19 canonical typed fields** (`name`, `date`, `realm`, `year`, `season`, `realm_index`, `stage`, `time`, `unix`, `playthrough_mode`, `playthrough_status`, `version`, `map_version`, `provinces_version`, `world_data_version`, `save_mtime`, `save_size`, `seed` written as `String` via `str(out.get("seed", ""))` matching `session_persistence.gd:38` and read as `String` with legacy exact JSON int coercion `str(int(v))`, optional `sandbox_mode: bool` defaulting to `false` on legacy sidecars and populated from `session.is_sandbox_mode()` / `sandbox_latched`) via explicit allowlist; for `playthrough_status == "observer"`, `build_save_request()` / `sidecar_meta` writes `realm_index: -1, stage: -1` and localized fallback `realm` via `Loc` key `ui.menu.observer_view`, and `GameMenu.format_save_row_realm()` / `_save_realm_index()` checks `str(s.get("playthrough_status", "")) == "observer" or int(s.get("realm_index", -1)) < 0` to display localized `"Observer View"` (`ui.menu.observer_view`) + Observer emblem instead of `"Qi Refining Layer 1"` / crest `0`; `GameMenu.mode_badge()` (`game_menu.gd:798-817`), `_add_mode_badge()` (`L1785-1814`), and `_row_a11y_name()` (`L1870-1873`) render localized badges, tooltips, and AccessKit names for `playthrough_status == "observer"` (`Observer` / `Observer · Sandbox`) and `playthrough_status == "active"` + `sandbox_mode == true` (`<Mode> · Sandbox`); validates `save_mtime`/`save_size`, fails closed on missing version keys, mirrors v2 refusal messages, shows a single non-duplicated mode/lifecycle badge + painted Art Bible §7.17 `Observer` / `Sandbox` / `Divine Checkpoint` badges with legible labels + world seed (deriving `Sandbox` strictly from sidecar `meta/<slot>.json`'s `sandbox_mode: bool` with zero main-thread multi-MB save parsing per `ADR-0006`, distinguishing `OBSERVER_GOD` from `OBSERVER_READONLY` when `playthrough_status == "observer"` and `POSSESSED_SANDBOX` from `MORTAL_PLAY` when `playthrough_status == "active"`), populates detached (`player == null`) Save page default filename as `"Observer, Spring Year <year>"` without dereferencing null `player.name`, and renders sidecar-less `ok == true` saves with `"No details for this file (an older save)."` without blank `" ·  · "` separators; refused load leaves current session intact.
- [ ] `[GdUnit]` `"ended"` mode, Observer post-load routing, & quarantine (`AC-SL-23`, `AC-SL-25b`): `"ended"` disables `[Save game]` (`"This life has ended"`) and offers `[New Game]` + `[Load game]`; loading routes `"succession"` → `SuccessionScreen`, `"ended"` → read-only view, `"observer"` → `MapScreen` strictly **paused** with `observer_last_run_speed` queued for Resume and `observer_drawer_open` opened only if `sandbox_mode == true`, and `perk_pick` → Destiny Perk picker; corrupt profile quarantine (`<dst>.corrupt.<ts>.bak`) surfaces non-auto-dismissing `M1b` notice.
- [ ] `[GdUnit]` Settings persistence, live `locale`, & `spirit_stone_format`: `PlayerSettings` returns defaults when absent, clamps ranges, dynamically populates `locale` from `l10n_config.json:enabled_locales`, switches locale live in **`< 50 ms`** with **`0` `WorldDB`/`session.rng` writes** (refused while busy), and syncs `spirit_stone_format` (`"plain"`/`"graded"`) bidirectionally with `MarketWindow`.
- [ ] `[GdUnit]` Off-thread performance & AccessKit: Menu opens in `<= 200 ms`, off-thread save/load completes in `<= 2.0 s` p95 (excluding mid-season `_rating_batch` drain wait), main-thread UI frame time stays **`<= 16.7 ms`** (never `> 33 ms`); missing banner renders `PlaceholderArt`; `M5` Banner is marked decorative; `M4` sets `AccessibilityServer.LIVE_POLITE`; zero `Control.tooltip_text` usages.
- [ ] `[Screenshot]` `1280×720` and `1920×1080` evidence in `production/qa/evidence/ui-windows/`: capture Menu (`"active"` and `"ended"`), Menu with Quit armed, Save with manual + `Autosave` + seed rows, Load with a greyed incompatible row and sidecar-less row, and Settings showing all **20 setting rows** (Language through Notification settings) inside `GameMenu.fit_height`; nothing clips or touches screen edges.
- [ ] `[Screenshot]` Localization `+40%` / `en_PSEUDO`: verify Menu, Quit confirm, Save, Load, and Settings under `--locale=en_PSEUDO` at `1280×720` (`100%`) and `1920×1080` (`150%` scale cap) — every string carries `««...»»` and zero `»»` closers clip.
- [ ] `[Manual]` Contrast `>= 4.5:1` text on parchment and wood plates, `>= 3:1` controls and focus ring, Art Bible §7.11 type scale at `75%–150%` UI scale; keyboard-only & gamepad navigation across Settings sliders/options and Save/Load rows; NVDA announces page names, toggle states, Playthrough Mode badges, and polite `M4` status updates while skipping decorative `M5` Banner.

## Open Questions

1. Pattern library gap: `Hero painting`, `Wood ground and parchment inset`, and `Window sizes` are now in `design/ux/interaction-patterns.md`. Paged modal, save row, and setting row remain grouped under the library's `"Settings controls"` gap.
2. Gamepad verification: manual QA pass needed once Settings sliders/options and Save/Load row focus traversal are wired to confirm full D-pad/stick ergonomics.
3. Key-binding capture, brightness, End turn input selector, and `#38` Audio bus DSP output wait for the settings/audio implementation passes (controls and schema are specified above).
4. First-launch photosensitivity notice belongs to the first-launch flow, with a re-open link in Settings once written.
5. (Decided 2026-11-24, UI owner: modal stays `520 px` minimum width, built illustrated look is target, banner stays `assets/art/places/5.webp`.)
