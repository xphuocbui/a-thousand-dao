# UX Spec: Observer Mode, God Mode (*Thiên Đạo*) & World Chronicle

> **Status**: Draft — ready for /ux-review
> **Author**: ux-designer (headless design sub-agent)
> **Last Updated**: 2026-12-14
> **Platform Target**: PC (Windows, Steam / Epic); keyboard and mouse primary, gamepad Partial (`design/ux/hud.md` Platform Adaptation), touch None
> **Accessibility Tier**: Standard + Reduced Motion + Godot 4.7.1 AccessKit menu/panel screen-reader support (`design/accessibility-requirements.md`)
> **Visual Direction**: Rosewood Campaign Table (`design/art/art-bible.md` §§1–4, 7: dark rosewood `#2A1A12`, brass `#C9A25A` fittings on wood only, lamp-warm parchment `#E3D4AE`–`#D8C7A0`, iron-gall ink `#2B2118`, bone `#E8D9B5`, unified Art Bible §7.12 focus ring `Double ring: bone outside, ink inside — the same on wood and parchment`, cinnabar `#84191B` + bone `#E8D9B5` strictly on final irreversible confirmation commits)
> **Related GDDs**: `design/gdd/observer-god-mode.md` (`#50`, Rules 1–9, Formulas A–D, `AC-OG-01..26`), `design/gdd/npc-agency-and-arcs.md` (`#51`, Rules 1–8, Formulas A–K, `AC-NA-01..17`), `design/gdd/time-and-turn.md` (`#4`), `design/gdd/save-load.md` (`#5`), `design/gdd/codex-karmic-carryover.md` (`#12`), `design/gdd/achievements.md` (`#32`), `design/gdd/localization.md` (`#34`), `design/gdd/regional-economy-trade.md` (`#43`)
> **Related ADRs**: `ADR-0001` (`FightScreen` deterministic replay), `ADR-0002` (keyed RNG streams & speed-invariant determinism), `ADR-0003` (`RatingWorkerPool`), `ADR-0005` (`TooltipLayer` & `EscRouter`), `ADR-0006` (`GameSession` allowlist facade, `GameQuery` deep-copy reads, single off-thread `BackgroundCall`, `"WorldDB"` ban in `src/ui/`), `ADR-0007` (`save["frontend"]` typed UI preferences owned by `MapSaveCoordinator`), `ADR-0010` (dependency-injected `Loc` / `LocaleFormat` / `TextNorm.fold()` / IME guard / AccessKit), `ADR-0011` (`SAVE_VERSION = 3`), `ADR-0012` (external JSON configs `observer_mode.json`, `npc_agency.json`, `npc_emergent_arcs.json`, `ui_hud.json`), `ADR-0014` (tick & save budgets), `ADR-0017` (Observer Mode, Sandbox Interventions & Tiered NPC Agency Facade)
> **Related UX Specs**: `design/ux/hud.md`, `design/ux/outliner.md`, `design/ux/character-sheet.md`, `design/ux/person.md`, `design/ux/sect-window.md`, `design/ux/province-panel.md`, `design/ux/fight-screen.md`, `design/ux/game-menu.md`, `design/ux/birth-creation.md`, `design/ux/interaction-patterns.md`
> **Patterns Reused**: `Side panel with history` (`62%` illustrated wide variant with responsive arbitration `< 1600 px`), `Sticky header and pinned action bar`, `Tab bar`, `Wood ground and parchment inset`, `Link styles`, `Nested lockable tooltip` (`ADR-0005`), `Confirm in place` (`[Cancel]` default focus), `Refusal note`, `Reply strip`, `Toast` (`toast_seconds`), `Look-only lock`. **Godot 4.5–4.7 Controls & APIs Adopted (to verify in Story 2.3 Godot 4.7.1 API probe):** `FoldableContainer` (God-Mode Drawer accordion groups), Godot 4.6+ Dual-focus styling, per-button `BaseButton.disabled = true` + handler `if _busy: return` guards (never setting `Control.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED` on the Drawer root so hover and keyboard focus remain live) paired with pure static `String`/`Dictionary` tips in `TooltipLayer._hit()` / `_input()` while `busy.call() == true` and an inline Drawer header status banner (`"Finishing current season…"`), `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE`, `DisplayServer.accessibility_should_reduce_animation() == 1`, widened `CanvasItem` dashed-ink lines (4.7).

---

## Purpose & Player Need

This specification covers all **seven UI surfaces** required by **System `#50` (Observer & God Mode — *Thiên Đạo Mode*)** and **System `#51` (All-Agent NPC Agency, Travel & Emergent Arcs)** so players can:

1. **Watch the living continent unfold across centuries without altering its fate** (*Thiên Đạo Quan Sát*) with responsive `Pause / Step / 1× / 4× / 10× / Run Until…` clock controls, a bottom-left **Spotlight Strip & Follow Camera (`Z3`)**, a dedicated **`32`-living-NPC / `8`-Sect / `16`-Arc Watchlist** (with separate `64`-entry **Memorials**, **Ones to Watch** starter discovery, and **Live Dramas** arc board), coalesced auto-pause banners with **Fast-Forward Recaps**, and spoiler-safe zero-mutation `FightScreen` spectator replays — without perturbing RNG, agency tiers, or mortal Fated progression.
2. **Sculpt lives, weave fate, and incarnate at will** (*Thiên Đạo Can Thiệp* + *Nhập Thể*) through a bounded, deterministic, ledger-conserving `FoldableContainer` sandbox drawer with before/after stat previews, pre-duel & pre-tribulation win-odds cards, **Story Seeds** presets, **Divine Ripple** consequence tracking, automatic rolling pre-op checkpoints (`divine_checkpoint_1..3`), and side-by-side **Possession Host Comparison** — cleanly isolated behind an explicit irreversible `sandbox_mode` confirmation.
3. **Read every cultivator's complete life story and the continent's full history** via the upgraded paginated `CharacterWindow` **Biography & Lineage** tab (Realm/Rank Chapters, Fallen Epitaph, 2-Gen Lineage Tree, *"Why Did This Happen?"* causal breadcrumbs, and pinned reading position during fast-forward), the **World Legends (*Thiên Hạ Sử Ký*)** chronicle book (with Century Density Sparkline and Borders Time-Lapse Scrubber), `ProvincePanel` **Incoming Travelers** readouts, and clutter-free `MapView` Traveler overlays.

### Core UX Guardrails (Art Bible §§1–4, Accessibility & `ADR-0006` / `ADR-0017`)
- **Print over paint (§1.1):** Every clock numeral, stone clamp, Qi multiplier, odds preview, watchlist counter, and historical date is engine-drawn tabular text (`Literata tnum`) on plain parchment (`#E3D4AE`–`#D8C7A0`) or dark rosewood (`#2A1A12`–`#40291B`) — never baked into textures or placed over ornament.
- **Quiet table, loud build & Explicit Art Bible §4 Cinnabar Exception (§1.3 & §4):**
  - Frames, tabs, speed controls, contextual sheet launchers (`[✦ Intervene]`, `[✦ Weave / Qi]`), and the God-Mode Drawer toggle (`[✦ Thiên Đạo]`) **stay dark rosewood and brass (`#2A1A12` + `#C9A25A` rim)** — never cinnabar.
  - **Explicit Art Bible §4 Exception:** Saturated **cinnabar (`#84191B` fill + `#E8D9B5` bone text, `7.0:1`)** is permitted **ONLY** on **final irreversible confirmation commits** (*Accept & Enter Thiên Đạo Sandbox*, *Ascend to Observer View*, *Confirm Possess*, *Transfer Unique Artifact*, *Force Lethal Duel*, *Strike with Heavenly Tribulation*, *Declare Sect War*, *Force Vassal Rebellion*, *Force Sect Master Succession*, *Unleash Beast Tide / Demonic Incursion*).
- **Unified Focus Ring (Art Bible §4 & §7.12, `design/art/art-bible.md:575`):**
  - **Double ring: bone outside, ink inside — the same on wood and parchment** (bone `#E8D9B5` outer ring + iron-gall ink `#2B2118` inner ring, guaranteeing `>= 3:1` non-text contrast across both rosewood `#2A1A12`–`#40291B` and parchment `#E3D4AE`–`#D8C7A0` for keyboard and gamepad, paired with distinct hover styling under Godot 4.6+ Dual-focus hygiene). Brass (`#C9A25A`) text or focus rims remain **strictly banned on parchment** (`1.5:1`, Art Bible §4 — use gilt `#5E4316` `5.5:1` or iron-gall ink `#2B2118` `10.0 / 9.4:1`).
- **Rolling Flash & Audio Rate-Limiter:** A single global rolling limiter caps all divine commit luminance ripples and pause chimes to **`<= 2 flashes/s`** with a **`>= 500 ms` minimum gap** (stricter than the Art Bible `3/s` ceiling, matching `#50` & Master Plan) across rapid repeated God-Mode commits or fast-forward auto-pauses. Under `reduced_motion`, all ripples, camera jumps, and follows are static (`0 ms`).
- **Zero Direct `WorldDB` Access (`ADR-0006`):** Every read flows through deep-copy `GameQuery` DTOs (`observer_state`, `biography`, `world_ledgers`, `active_travelers`, `incoming_travelers`, `active_arcs`, `observer_recap`, `possession_compare`); every mutation routes serially through allowlisted `GameSession` actions (`enter_observer_mode`, `enable_sandbox_mode`, `finalize_sandbox_death` [post-action `POSSESSED_SANDBOX` host death transition into `OBSERVER_GOD`, matching `ADR-0017`], `observer_step`, `observer_refresh_ratings` [display-only preview — never calls `_finish_ratings(true)` or mutates live ratings], `god_mode_op`, `possess_npc`, `detach_to_observer(replace_pid = "")`, `observer_set_watch`, `observer_pin_replay`, `replay_spectator_fight`) via `MapScreen` / `TurnController` + `BackgroundCall`.
- **Non-Perturbing Read-Only Observer & Profile Isolation:** Read-only observation (`OBSERVER_READONLY`, `POST_DEATH_OBSERVER`) **never** sets `sandbox_mode = true` and **never** alters simulation RNG or NPC agency tier via `observer_watched` (watching governs reporting, auto-pause, replay retention, and archival preservation only; mortal Outliner pins stay strictly presentation-only). **Both** `observer_mode == true` AND `sandbox_mode == true` block all profile-global `CodexStore` discovery and `Lives` writes (normal mortal lives write their `Lives` record *before* entering `POST_DEATH_OBSERVER`).
- **In-World Player Copy Hygiene (Zero Internal Dev Jargon):** Player-facing strings, tooltips, and wireframes **never** expose internal terms (`S11`, `Tier 0`, `MoneyLedger`, `2s`, `WorldDB`, `compacted stub`, `agent.travel`). Use localized cultivation phrasing instead (*"Prominent"*, *"Watched lives keep their full history"*, *"2 Seasons"* via `loc.tn()`, *"Imperial Ledger"* / *"World spirit stones remain balanced"*, *"Life record archived"*).

### Wireframe Shorthand & Painted UI Icon Registry (Art Bible §7.17 & §8.7)

> **Mandatory Rule (Art Bible §7.17 & §8.7):** Raw Unicode geometric/dingbat glyphs (`◆`, `◈`, `✦`, `●`, `◇`, `★`, `▸`) and OS color emojis are **strictly prohibited in runtime UI chrome**. **Every** UI button, pill, badge, tab, traveler pip, and chronicle category icon **MUST** render a painted **`128×128` RGBA texture** under `assets/icons/ui/` (carved antique brass, aged bronze, lacquered dark wood, imperial jade, or vermilion wax; no thick black sticker outline) using Art Bible §8.7 prefixes (`badge_*`, `seal_*`, `medal_*`). ASCII/Unicode symbols appearing in markdown wireframes and tables below are **strictly documentation shorthand** mapping 1:1 to their painted texture; plain-text labels are restricted strictly to **headless terminal output** and **AccessKit `accessibility_name`**. Localized prose and numerals still pass `font_check.gd` (`G_tofu == 0`).

| Wireframe Shorthand | Painted `128×128` RGBA Asset (`assets/icons/ui/`, Art Bible §8.7) | Usage |
|---|---|---|
| `║` / `▶` / `▸\|` / `⏭` | `assets/icons/ui/badge_clock_pause.png`, `badge_clock_play.png`, `badge_clock_step.png`, `badge_clock_run_until.png` | Z1 Observer Clock controls |
| `★` / `★★` / `⚙` | `assets/icons/ui/badge_watch_star.png`, `badge_watch_star_double.png`, `badge_auto_pause_gear.png` | Watchlist priority stars & Auto-Pause rules |
| `📜` / `✦` / `⛨` | `assets/icons/ui/badge_world_legends.png`, `seal_thien_dao.png`, `seal_sandbox.png` | World Legends, *Thiên Đạo* Drawer & Sandbox seal |
| `⌖` / `📄` / `🔍` / `⚑` | `assets/icons/ui/badge_observer_eye.png`, `badge_biography_scroll.png`, `badge_search_lens.png`, `badge_war_banner.png` | Locate/Follow, Open Biography, Search, Quick-Branch Save / War |
| `†` / `⚔` / `◈` / `▲` / `♥` / `❖` | `assets/icons/ui/badge_cat_death.png`, `badge_cat_duel.png`, `badge_cat_relic.png`, `badge_cat_realm.png`, `badge_cat_bond.png`, `badge_cat_era.png` | Auto-Pause, Biography & World Legends category badges (paired with localized words for colourblind safety) |
| `✈` / `⚡` / `🔒` / `⚠` / `✓` / `✗` | `assets/icons/ui/badge_cat_travel.png`, `badge_cat_tribulation.png`, `badge_lock_brass.png`, `badge_warn_brass.png`, `badge_verdict_yes.png`, `badge_verdict_no.png` | Travel, Tribulation/Possess, Look-only Lock, Warnings & Verdicts |
| `☠` / `⏸` / `◎` | `assets/icons/ui/badge_memorial_tablet.png`, `assets/icons/ui/badge_clock_pause.png`, `assets/icons/ui/medal_observer_elite.png` | Fallen Memorial / Blood Feud badge, Paused Clock header / resume pill, Hóa Thần / Sect Master traveler pip |

> **Icon Production & Interim `PlaceholderArt` Rule:** The `~30` new `128×128` RGBA `assets/icons/ui/{badge,seal,medal}_*.png` textures listed above are authored in a dedicated pre-Story-1.4 icon production deliverable.
> During interim dev builds, missing icons fall back strictly to the project's `PlaceholderArt` magenta `"PLACEHOLDER"` texture (never raw Unicode dingbats in UI chrome), with all final painted textures required before `AC-OG-18` screenshot sign-off.

---

## Navigation Position, Zone Adaptation & `1280×720` Responsive Layout Arbitration

Observer Mode preserves the CK3-style `MapScreen` anatomy (`design/ux/hud.md` Layout Zones `Z1`–`Z7`) while reclaiming empty mortal zones and enforcing strict non-overlapping pixel budgets at both **`1280×720`** and **`1920×1080`**.

```text
+----------------------------------------------------------------------------------+
| Z1 OBSERVER TOP-BAR (56 px Rosewood Strip, full width)                           |
|  [║ Pause][▸| +1][1×][4×][10×][⏭▾] │ [★ Watch 14/32 · ⚙] │ [📜 Legends] │ [✦] │
|  [⛨ Sandbox] (sandbox_mode==true)                             ╒✿ Hạ, Y1214╕ ? ≡ |
+----------------------------------------------------------------------------------+
|   Z1a COALESCED SEASON PAUSE BANNER (y = BAR_TOP(16) + bar(56) + gap(6) = 78 px) |
|   width = clamp(vw * 0.54, 480, 780) · when Z6/Drawer opens, auto-docks to a     |
|   compact pill centered inside [Z6_right + 8, right_dock_left - 8] (0 px overlap)|
+----------------------------------------------------------------------------------+
| Z6 PANEL (left)               |                           | GOD DRAWER  | Z2     |
| CharacterWindow (Biography)   |       LIVE CONTINENT      | (Foldable   | [Rk]   |
| WorldLegendsWindow (5 views)  |            MAP            |  Container  | [Nw]   |
| SectWindow / ProvinceWindow   |   (Traveler discs >=32px  |  340 px     | [Lg]   |
| (<1600px w/ Drawer: clamps to |    hit box + cluster      |  right dock)| [Se]   |
|  <=540px OR mutually-exclusive|    picker + dashed ink)   |             | [Pr]   |
|  tab-swap so map >= 300px)    |                           |             | [Pl]   |
|                               |                           |             | [Ec]   |
| +---------------------------+ | Z4 [Modes][Bdr][Trvl▾][+-]| (Z5 hidden  | [Cd]   |
| | Z3 SPOTLIGHT STRIP (<=4)  | |                           |  in obs.)   | (52px  |
| | [P1 ⌖][P2 ⌖][P3][P4] (])  | |                           |             | slim   |
| +---------------------------+ |                           |             | <1600) |
| +---------------------------+ |                           |             |        |
+----------------------------------------------------------------------------------+
```

### Canonical 5-State Zone Mapping

| HUD Zone | `MORTAL_PLAY` (`observer=false, sandbox=false`) | `OBSERVER_READONLY` / `POST_DEATH_OBSERVER` (`observer=true, sandbox=false`) | `OBSERVER_GOD` (`observer=true, sandbox=true`) | `POSSESSED_SANDBOX` (`observer=false, sandbox=true`) |
|---|---|---|---|---|
| **Z1 Top Bar** | Mortal resource boxes + Date Cartouche + `[?]` (`F1`) `[≡]` | **Observer Clock** (`Pause / +1 / 1× / 4× / 10× / ⏭ Run Until…`) + Watchlist (`O`) + Legends (`L`) + *Thiên Đạo* (`G`) + Date Cartouche + `[?]` `[≡]` | Same + persistent brass **`⛨ Thiên Đạo · Sandbox`** seal badge | Mortal resource boxes + (`>= 1600 px`: **`⛨`** badge + `[Detach]` + `[✦ Thiên Đạo]` + `[📜 Legends]`; **`< 1600 px` (`vw < 1360`): folds `_box_power` and `_box_renown` to icon-only `48 px` (`resource_box_icon_width`, already supported by `map_screen.gd:2721-2725`, recovering `2 × 64 = 128 px`) AND folds the `⛨` Sandbox seal indicator directly into ONE compact `44 px` `✦` Sandbox Menu Button (+ `8 px` gap = `+52 px`) alongside `[Detach]`, `[✦ Thiên Đạo]`, and `[📜 Legends]` — zero uncounted widgets, fitting in `~1,136–1,156 px <= 1,228 px` usable `bar` width with `~72–92 px` free margin in EN and VI!**) + Date Cartouche + `[?]` `[≡]` |
| **Z1a Below Bar** | Mortal alert icons | **Coalesced Season Pause Banner** (or **Fast-Forward Recap** digest) anchored at `y = edge_margin (BAR_TOP) + top_bar_height + alert_row_gap` (`16 + 56 + 6 = 78 px` from `assets/data/ui_hud.json` & `map_screen.gd:14557, 14567`, pill `y = 78..114 px`; cartouche-cleared fallback `y = edge_margin + top_bar_height + cartouche_overhang + alert_row_gap = 16 + 56 + 12 + 6 = 90 px`, `y = 90..126 px`, matching `map_screen.gd:9074`); when Z6 or Drawer is active, auto-docks to a compact `36 px` resume pill centered strictly inside the open live-map corridor `[Z6_right + 8, right_dock_left - 8]` | Same | Mortal alert icons (no Observer Pause Banner during mortal turns) |
| **Z2 Right Column** | **12 shipped `ui_windows.json` buttons** (`C` Character, `I` Inventory, `R` Relationships, `S` Sect, `V` Province, `J` Quests, `K` Rankings, `N` News, `P` Places, `D` Đạo Đồ, `A` Abode, `X` Codex) + runtime `E` Economy (`13` buttons; `107 px` 2-col compact rail `< 1500 px` with Outliner toggle = `14` slots, `7×2`, `284 px` H) + 12-pin mortal Outliner | **8 world/reference buttons (7 shipped + `Lg` World Legends):** **Shown** — `S` Sect, `V` Province, `K` Rankings, `N` News, `P` Places, `X` Codex (read-only browse, zero `CodexStore` writes per `#50` Rule 3), runtime `E` Economy (read-only), plus **`Lg` World Legends (`L`)** (`107 px` 2-col compact rail = `4×2`, `161 px` H). **Hidden (6 player-only):** `C` Character, `I` Inventory, `R` Relationships (detached mode inspects any NPC's ties on `CharacterWindow` → `Biography` & Lineage), `J` Quests, `D` Đạo Đồ, `A` Abode. Plus **Watched Quick-Dock** (collapses to `52 px` 1-col slim icon rail, `8×1` = `325 px` H, whenever Drawer opens `< 1600 px`) | Same + `340 px` *Thiên Đạo* Drawer docks immediately left of Z2 | All **12 shipped `ui_windows.json` buttons** + runtime `E` Economy + **`Lg` World Legends (`L`)** (`14` window buttons + compact Outliner toggle = `15` slots fitting cleanly in the `107 px` 2-col compact rail at `325 px` H above `Z5`; when the `340 px` Drawer opens `< 1600 px` while `Z5` [`y = 596..704 px`] is visible, collapses to a **`52 px` 1-col slim icon rail** whose `14` window buttons shrink to **`32 px` button height + `2 px` separation** [`14 × 32 + 13 × 2 = 474 px` → `y = 88..562 px`, leaving **`34 px` clear above `Z5`** while honoring the `>= 32×32 px` hit-target floor; Outliner collapsed/via `O`]) + 12-pin mortal Outliner |
| **Z3 Bottom-Left** | Player portrait + health/qi/bands | **Collapsible Spotlight Strip** (up to `4` featured watched NPC medallions + `[⌖ Follow]` camera lock + `]` cycle; collapses to `36 px` pill or hides when Z6 is open) | Same | Possessed cultivator's portrait + health/qi/bands |
| **Z4 Map Controls** | Map modes + zoom + Borders + **Travelers (`Off` default)** | Map modes + zoom + Borders + **Travelers (`Watched` default)** | Same | Same (persists via `save["frontend"].map_traveler_filter` `Dictionary` `{mortal, observer}` with defaults `{mortal: "off", observer: "watched"}`) |
| **Z5 Turn Block** | Season focus + End Turn | **Hidden (`0 px`)** — replaced by Z1 Observer Clock | **Hidden (`0 px`)** | Standard mortal Season Focus + End Turn |
| **Z6 Side Panel** | Standard windows (`CharacterWindow` adds `Biography` tab; `WorldLegendsWindow` live) | Standard windows + **Contextual `[★ Watch]` / `[✦ Intervene]` / `[⚡ Possess]`** (wood/brass launchers) | Same | Same (`[⚡ Possess]` disabled on other NPCs until detached) |
| **Z7 Centre Modal** | Event cards, Season Summary, Confirm dialogs | Centered over full viewport (`540 px` min) above `35%` scrim suspending Z6 & Drawer: Continue-Mode Post-Death Confirm, Mid-Run Detach, First-Use Sandbox, Artifact Transfer | Same | Standard mortal Event Cards / Summaries + Sandbox confirm modals |

### Explicit Non-Overlapping Pixel Budgets (`1280×720` & `1920×1080`)

All widths are in **layout pixels** inside `16 px` left/right `edge_margin` (`usable_w = 1,248 px` at `1280×720`; `usable_w = 1,888 px` at `1920×1080`; inside `Z1`, the inner `bar` `HBoxContainer` adds `offset_left = 12`, `offset_right = -8` per `map_screen.gd:1417-1418`, yielding **`1,228 px`** usable `bar` width at `1280×720` and **`1,868 px`** at `1920×1080`).

| Combined Layout State | `1280×720` (`usable_w = 1,248 px`; `Z1 bar = 1,228 px`) Arithmetic | `1920×1080` (`usable_w = 1,888 px`; `Z1 bar = 1,868 px`) Arithmetic | Live Map Corridor / Status |
|---|---|---|---|
| **1. `Z1` Observer Top-Bar** | Compact: `Pause(44) + Step(44) + 1×/4×/10×(132) + ⏭(44) + Watch(80) + Legends(44) + ✦(48) + ⛨(44) + gaps(64) + Date(170) + ?/≡(80)` = **`794 px`** (of `1,228 px` `bar`) | Full labels + spacers + Date(170) + `?/≡(80)` = **`1,184 px`** (of `1,868 px` `bar`) | **`434 px` (`720p`) / `684 px` (`1080p`) free** — absorbs `+40%` `en_PSEUDO` & `vi` cleanly |
| **2. `Z1` `POSSESSED_SANDBOX` Top-Bar** | Live shipped `MORTAL_PLAY` compact bar (`_box_cult = 304`, `_box_life = 124`, remaining 4 boxes `4 × 112`, `_z1_boxes` dividers/seps `~926–946 px` + `_cartouche(170)` + `cgap(6)` + `wiki+menu(80)` + `bar` gaps = `~1,212–1,232 px` per `map_screen.gd:1417-1418, 2704-2726, 8513` & `assets/data/ui_hud.json:6-12`); at `< 1600×900` (`vw < 1360`), fold `_box_power` and `_box_renown` to icon-only **`48 px`** (`resource_box_icon_width`, recovering **`2 × 64 = 128 px`**) + single folded **`44 px` `✦` Sandbox Menu Button** (incorporating the `⛨` Sandbox seal indicator directly — zero separate uncounted badge) + `8 px` gap (`+52 px`) = **`~1,136–1,156 px <= 1,228 px`** | Full mortal boxes & cartouche (`~1,423 px`) + `[⛨]` + `[Detach]` + `[✦ Thiên Đạo]` + `[📜]` (`320 px`) = **`~1,743 px <= 1,868 px`** | **`~72–92 px` (`720p`) / `~125 px` (`1080p`) free** in both EN and VI — ZERO overflow or clipping of `[≡]` or Date Cartouche at `1280×720` |
| **3. `Z6` Open + Drawer Closed** | `Z6` (`62%` = `794 px`, or `ProvinceWindow` `392 px` / `746 px` wing) + `Z2` compact 2-col rail (`52×2 + 3` = **`107 px`**, `map_screen.gd:8922-8925`; `8` Observer buttons = `4×2` / `161 px` H; `12`+`E`+`Lg` `POSSESSED_SANDBOX` + Outliner toggle = `8×2` / `325 px` H `<= 500 px` above `Z5`) + gap (`16 px`) = **`917 px`** | `Z6` (`1,190 px`) + `Z2` desktop 1-col labelled rail (`220 px`, `map_screen.gd:8922`) + gap (`16 px`) = **`1,426 px`** | **`331 px` (`720p`) / `462 px` (`1080p`) map corridor** (`>= 300 px`) |
| **4. Drawer Open (`340 px`) + `Z6` Closed** | `Z2` auto-collapses to **`52 px` 1-col slim icon rail** (`8` Observer buttons = `8×1` / `325 px` H; in `POSSESSED_SANDBOX` where `Z5` is visible at `y = 596..704 px`, the `14` window buttons shrink to **`32 px` button height + `2 px` separation** = `14 × 32 + 13 × 2 = 474 px` → `y = 88..562 px`, leaving **`34 px` clear above `Z5`** while honoring the `>= 32×32 px` hit-target floor) + Drawer (`340 px`) + gap (`12 px`) = **`404 px`** | `Z2` (`220 px` labelled, or `107 px` 2-col compact) + Drawer (`340 px`) + gap (`16 px`) = **`576 px`** (`463 px` compact) | **`844 px` (`720p`) / `1,312 px` (`1080p`) map corridor** |
| **5. `Z6` Open + Drawer Open (`340 px`)** | **`< 1600 px` Arbitration:** `Z2` auto-collapses to **`52 px` slim icon rail**. (a) `ProvinceWindow` auto-folds Works Wing (`392 px`): `392 + 340 + 52 + 24 = 808 px` (**`440 px` map**). (b) Wide `Z6` (`CharacterWindow` / `SectWindow` / `WorldLegendsWindow`) clamps to **`<= 540 px`** (single-column compact layout): `540 + 340 + 52 + 16 = 948 px` (**`300 px` map**). (c) Whenever `Z6_min + 340 + 52 + 16 > usable_w - 300` (e.g., `150%` scale or `en_PSEUDO` overflow), **Mutually Exclusive Dock / Tab-Swap** parks `Z6` as a slim `44 px` left restore tab (`[◀ Sheet]`) giving **`800 px` map**; clicking swaps cleanly without losing scroll or focus! | `Z6` clamps to `min(1190, usable_w - 340 - 220 - 32 - 300) = 996 px` (or `1,109 px` when `Z2` switches to `107 px` 2-col icon rail): `996 + 340 + 220 + 32` = **`1,588 px`** | **`>= 300 px` live map guaranteed at BOTH `1280×720` and `1920×1080` — ZERO overlap** |
| **6. `Z1a` Season Pause Banner / Recap** | Anchored at config-driven **`y = edge_margin (BAR_TOP) + top_bar_height + alert_row_gap` (`16 + 56 + 6 = 78 px` from `assets/data/ui_hud.json` & `map_screen.gd:14557, 14567`)**; expanded width **`clamp(vw * 0.54, 480, 780)` = `691 px`** when `Z6` is closed. When `Z6` or Drawer opens, auto-docks to a `36 px` pill **centered strictly inside the open live-map corridor `[Z6_right + 8, right_dock_left - 8]`**, compacting label to `<= 240 px` (e.g. `[⏸ 11 ▾] [▶]`) when corridor `< 360 px`: (a) **`Z6 (540 px) + Drawer (340 px) + Z2 slim (52 px)`** → corridor `x = 564..864 px` (`300 px`), pill at **`x = 594..834 px`, `y = 78..114 px`** (`0 px` overlap vs `Z1` `16..72 px`, `Z6` `offset_top = 80` [horizontally inside `[Z6_right + 8, right_dock_left - 8]`], Drawer, `Z2`, and `Z1` cartouche `x >= 1022 px`); (b) **`Z6 (794 px) + Drawer closed + Z2 (107 px)`** → corridor `x = 818..1149 px` (`331 px`), clamped left of `Z1` cartouche overhang (`x <= 1014 px` = `196 px` clear width, or cartouche-cleared fallback **`y = edge_margin + top_bar_height + cartouche_overhang + alert_row_gap` = `16 + 56 + 12 + 6 = 90 px`**, `y = 90..126 px`, matching `map_screen.gd:9074`) → compact pill (`<= 180 px`) fits with **`0 px` overlap** | Expanded width **`780 px`** at **`y = edge_margin (BAR_TOP) + top_bar_height + alert_row_gap` (`78 px`)**; auto-docked `36 px` pill centers strictly inside `[Z6_right + 8, right_dock_left - 8]` (`>= 300 px` corridor, `y = 78..114 px`) | **Strictly `0 px` overlap against `Z1`, `Z1` cartouche, `Z6`, Drawer, and `Z2` across all combinations** |
| **7. `Z3` Spotlight Strip + `Z4` Map Controls** | `Z3` (`<= 312 px` W × `58 px` H, bottom-left, hides cleanly when Z6 opens) + `Z4` (`<= 480 px` W, bottom-center) = `792 px` with `>= 48 px` gap | `Z3` (`360 px`) + `Z4` (`560 px`) = `920 px` | Zero collision with `Z4` or `Z6` |
| **8. `Z7` Confirmation Modals (`540 px`)** | Full-viewport centered (`x = 370..910`) above `35%` dark scrim suspending Z6 & Drawer | Full-viewport centered (`x = 690..1230`) above `35%` scrim | Never squeezed beside `Z6`; `100%` readable |

---

## Surface 1: Entry & Exit Flows (Canonical 5-State Session Contract)

Covers all five canonical `session_mode` states (`MORTAL_PLAY`, `POST_DEATH_OBSERVER`, `OBSERVER_READONLY`, `OBSERVER_GOD`, `POSSESSED_SANDBOX`) and four `playthrough_status` values (`"active"`, `"succession"`, `"ended"`, `"observer"`) defined in `design/gdd/observer-god-mode.md` Rules 2–3 & 8 and `ADR-0017` Decision 1.

### 1.1 Entry & Exit State Table

| Flow | Entry Point | Confirmation / Modal | Session Action (`GameSession`) | Resulting State, Status & Profile Gate |
|---|---|---|---|---|
| **1A. New Game Observer Start** | `GameMenu` → New Game Creation: dedicated origin card **"Observer (*Thiên Đạo Quan Sát*)"** beside Fated (*Thiên Định*) and Self-made (*Tự Định*) | None required (read-only start, `sandbox_mode = false`). Card explicitly states: *"Watch the continent unfold from Year 1200 Spring with full visibility and no mortal vessel. Profile Codex and Fated Achievements do not record while observing. Enabling God Mode or Possession later permanently marks the save as Sandbox."* | `new_game(seed_v, {start_mode: "observer", ...})` | `session_mode = OBSERVER_READONLY`, `playthrough_status = "observer"`, `player = null`, `life_over = false`, `pending_blocker().kind == "none"`. **Skips `PerkPickerOverlay` (`birth-creation.md`).** Opens `MapScreen` paused at Year 1200 Spring (`CodexStore` & `Lives` writes blocked). |
| **1B. Post-Death Continuation & Possessed-Host Death** | **`MORTAL_PLAY` death:** `SuccessionScreen` (One Life or Continue mode) offers secondary wood-and-brass CTA **"Keep Watching World (*Tiếp Tục Quan Sát*)"** alongside End Life / Choose Heir / Rebirth.<br>**`POSSESSED_SANDBOX` host death:** **skips `SuccessionScreen`** completely and returns directly to `MapScreen` paused with a brief **death notice banner**. | **`MORTAL_PLAY` Continue mode (`playthrough_status == "succession"`):** **Mandatory Z7 Confirmation Modal (Section 1.2a)** warning that choosing *Keep Watching World* **finalizes and forfeits pending heir succession and settles any held estate/escrow** back into the world economy (zero orphaned stones/items/beasts; prior mortal `Lives` entry & earned achievements already recorded before entering Observer). **One Life mode:** 1-click transition (no held succession to forfeit).<br>**`POSSESSED_SANDBOX` host death:** No `SuccessionScreen` or modal — `SessionSuccession.end_life()` settles estate unconditionally once via the One-Life settlement branch (bypassing Continue-mode `_last_death_estate_held` while keeping `s.player` intact until the triggering action returns), then `MapScreen` / `TurnController` calls `GameSession.finalize_sandbox_death()` and posts the brief death notice banner. | `MORTAL_PLAY`: `enter_observer_mode("post_death")`<br>`POSSESSED_SANDBOX`: post-action `GameSession.finalize_sandbox_death()` (matching `ADR-0017`) | **`MORTAL_PLAY` death** → `session_mode = POST_DEATH_OBSERVER` (`sandbox_mode = false`), closes `SuccessionScreen`, opens `MapScreen` paused; `CodexStore` blocked thereafter.<br>**`POSSESSED_SANDBOX` host death** → skips `SuccessionScreen`, settles estate unconditionally once (zero `AchievementStore`/`CodexStore` writes), and transitions via `GameSession.finalize_sandbox_death()` directly into **`OBSERVER_GOD`** (`sandbox_mode = true` preserved) with a brief death notice banner. Both set `playthrough_status = "observer"`, `life_over = false`, `player = null`, `pending_blocker().kind == "none"`. |
| **1C. Mid-Run Detach** | `GameMenu` (below Save/Load) AND player `CharacterWindow` overflow menu: **"Ascend to Observer View (*Siêu Thoát Quan Sát*)"** | **Mandatory Z7 Confirmation Modal (Section 1.2b).** **Pre-check guard:** if `pending_blocker().kind != "none"` (event, mercy, perk pick, Way Glimpse, or running multi-action), button disables with `badge_lock_brass.png` badge and refusal tooltip `loc.t("err.observer.detach_blocked")`. **Pre-mutation Watchlist-32 check:** before invoking `enter_observer_mode("detach", replace_pid)`, the UI inspects `GameQuery.observer_state(s).watchlist_npcs.size()`; if `>= 32`, the UI opens the **Watchlist Replacement Picker modal** first so `[Cancel]` aborts cleanly with **zero** state change before any session action fires. | `enter_observer_mode("detach", replace_pid)` | `session_mode = OBSERVER_READONLY`, `playthrough_status = "observer"`, `player = null`. Session validates capacity pre-step-1 (failing closed with zero mutation if full without a valid `replace_pid`), then syncs former mortal vessel cleanly to `WorldDB` via shipped `SessionSuccession._mark_prior_player(s, prev_id, false, true)` (`zero_purse = true`, setting `old_rec["linh_thach"] = 0.0` before the `"detach"` transfer and invoking idempotent `_record_prior_player(s, prev_id)` internally at `session_succession.gd:685`; `is_player = false`, `prior_player = true`, `observer_watched = true`), auto-pins to top of Watchlist (unpinning `replace_pid` if supplied), and keeps its full history forever. |
| **1D. First-Use God-Mode Enablement** | Clicking Z1 `[✦ Thiên Đạo]` toggle, pressing `G`, or clicking contextual `[✦ Intervene]` / `[✦ Weave / Qi]` / `[⚡ Possess]` while `sandbox_mode == false` | **Mandatory Z7 Irreversible Sandbox Modal (Section 1.3)** with `[Cancel]` default focus AND an inline **`[Save a Copy First]`** button that writes a clean Fated backup slot before committing. | `enable_sandbox_mode()` (explicit allowlisted `## Action.`) | `session_mode = OBSERVER_GOD`, `sandbox_mode = true`, `sandbox_latched = true`, `cheated = true`. Writes rolling `divine_checkpoint_1`, displays brass **`⛨ Thiên Đạo · Sandbox`** seal badge in Z1, opens Drawer, and permanently blocks Fated Achievements, Karmic Carryover, and `CodexStore`/`Lives` writes for this save. |
| **1E. Incarnate / Possess (*Nhập Thể*)** | God-Mode Drawer Tab 4 (*Incarnate*) or contextual `[⚡ Possess]` wood/brass launcher on living non-beast `CharacterWindow` (disabled while already embodied in `POSSESSED_SANDBOX` — must detach first) | If `sandbox_mode == false`, chains consent + target validation cleanly via Modal 1.3 (zero taint if target invalid or cancelled). Displays **Host Comparison Card** ("What You Inherit", via `GameQuery.possession_compare(s, pid)`) + inline Cancel-first `Confirm in place` (cinnabar final commit). | `possess_npc(pid, confirm_sandbox = false)` | `session_mode = POSSESSED_SANDBOX`, `playthrough_status = "active"`, `observer_mode = false`, `sandbox_mode = true`, `cheated = true`. Hydrates exact `Character` via neutral `SessionSuccession.hydrate_player_from_record` (zero karma/perk/generation mutation, purse transfer booked cleanly in ledger). Restores mortal `Z1`/`Z3`/`Z5` HUD + Sandbox badge (`✦` folded menu `< 1600 px`). |
| **1F. Detach from Possessed Sandbox** | Z1 `[Detach]` (inside `✦` menu `< 1600 px`), Drawer Tab 4, or `GameMenu` while in `POSSESSED_SANDBOX` (blocked if `pending_blocker().kind != "none"`) | Inline Cancel-first `Confirm in place`: *"Release [Name] as an autonomous watched cultivator and return to Observer View?"* **Pre-mutation Watchlist-32 check:** if `GameQuery.observer_state(s).watchlist_npcs.size() >= 32`, the UI opens the **Watchlist Replacement Picker modal** **before** calling `detach_to_observer(replace_pid)` so `[Cancel]` aborts with **zero** state change. | `detach_to_observer(replace_pid)` | `session_mode = OBSERVER_GOD`, `playthrough_status = "observer"`, `observer_mode = true`, `sandbox_mode = true`, `player = null`. Validates capacity pre-step-1 (failing closed with zero mutation if full without a valid `replace_pid`), releases body with purse booked cleanly back into world total, unpins `replace_pid` if supplied, and preserves `prior_player` + `observer_watched`. |
| **1G. Load Save (`playthrough_status == "observer"`)** | `GameMenu` Load page (`save-load.md` / `ADR-0011`) | Save row renders distinct brass pill **`Observer`** or **`Observer · Sandbox`**. | `load_dict()` + `MapSaveCoordinator` | Restores exact 5-state `session_mode`. **Always loads paused** for safety (never auto-ticks on load); `Space` / `[Resume]` uses `save["frontend"].observer_last_run_speed` (`1x|4x|10x`). Restores typed `observer_auto_pause`, `observer_drawer_open` (sandbox only), and `map_traveler_filter` (`Dictionary` `{mortal, observer}`, defaults `{mortal: "off", observer: "watched"}`) with per-field guards. |

### 1.2a Continue-Mode Post-Death *"Keep Watching World"* Confirmation Modal (Z7 Centre Window, `540 px` min)

```text
+-------------------------------------------------------------------+
|  KEEP WATCHING THIS WORLD? (TIẾP TỤC QUAN SÁT)                [×] |
|-------------------------------------------------------------------|
|  [!] PENDING HEIR SUCCESSION WILL BE FORFEITED                    |
|                                                                   |
|  Entering Observer View ends your Continue-mode lineage:          |
|                                                                   |
|  • You will no longer be able to choose an heir or reincarnate    |
|    from this death.                                               |
|  • Your held estate, spirit stones, items, and companions will    |
|    settle normally into the world economy right now.              |
|  • All Fated Achievements and your Life Chronicle earned before   |
|    death are already saved and stay intact.                       |
|  • While observing, no further Fated Achievements or Codex        |
|    entries will be recorded.                                      |
|                                                                   |
|  [Return to Succession (Default)]     [Keep Watching World]       |
+-------------------------------------------------------------------+
```
- `[Return to Succession]` holds initial focus (wood/brass); `[Keep Watching World]` uses a cinnabar commit seal (`#84191B` + `#E8D9B5`, `7.0:1`) because forfeiting held succession is irreversible. Announced via `AccessibilityServer.LIVE_ASSERTIVE`.

### 1.2b Mid-Run Detach Confirmation Modal (Z7 Centre Window, `540 px` min)

```text
+-------------------------------------------------------------------+
|  ASCEND TO OBSERVER VIEW (SIÊU THOÁT QUAN SÁT)                [×] |
|-------------------------------------------------------------------|
|  You are about to detach from Lâm Phong (Kết Đan 2, Thanh Vân).   |
|                                                                   |
|  • Your cultivator continues living autonomously, is pinned to    |
|    your Watchlist, and keeps their complete life history forever. |
|  • ONE-WAY FOR FATED PLAY: While detached, Fated Achievements     |
|    and Codex discoveries do not record.                           |
|  • This life will not be recorded in your Lives ledger or earn    |
|    Karmic Carryover.                                              |
|  • Returning to any mortal vessel requires Possession (Nhập Thể), |
|    which permanently marks this save as Sandbox Mode.             |
|                                                                   |
|  [Keep Playing Mortal (Default)]     [Ascend to Observer View]    |
+-------------------------------------------------------------------+
```
- `[Keep Playing Mortal]` receives initial focus (wood/brass); `[Ascend to Observer View]` uses a cinnabar commit seal (`#84191B` + `#E8D9B5`, `7.0:1`). `Esc` closes with zero mutation and returns focus to opener.
- **Pre-Mutation Watchlist-32 Replacement Picker:** If `watchlist_npcs.size() >= 32` when the player confirms Detach (either Mid-Run Detach 1C or Possessed Detach 1F), the UI opens the **Watchlist Replacement Picker modal** (`[Cancel]` default focus) **strictly before** calling `enter_observer_mode("detach", replace_pid)` / `detach_to_observer(replace_pid)`. Selecting a watched cultivator passes its `replace_pid` into the single atomic detach action; clicking `[Cancel]` or pressing `Esc` aborts cleanly with **zero** state change.

### 1.3 First-Use God-Mode (`sandbox_mode = true`) Enablement Modal (Z7 Centre Window, `540 px` min)

```text
+-------------------------------------------------------------------+
|  ENABLE THIÊN ĐẠO SANDBOX MODE?                               [×] |
|-------------------------------------------------------------------|
|  [!] IRREVERSIBLE FOR THIS SAVE FILE                              |
|                                                                   |
|  Invoking divine interventions or possessing a cultivator         |
|  permanently switches this save into Sandbox Mode:                |
|                                                                   |
|  ✗ Fated-mode Achievements are disabled for this save.            |
|  ✗ Karmic Carryover earnings are disabled for this save.          |
|  ✗ Profile Codex discoveries and Life Records will not be saved.  |
|  ✓ Prior achievements earned before this moment stay intact.      |
|  ✓ Every divine act is recorded in World Chronicles, keeps the    |
|    world's spirit stones balanced, and creates automatic safety   |
|    checkpoints before irreversible decrees.                       |
|                                                                   |
|  [Save a Copy First]                                              |
|  [Cancel (Default)]    [Accept & Enter Thiên Đạo Sandbox]         |
+-------------------------------------------------------------------+
```
- `[!]` uses painted `badge_warn_brass.png` + `#84191B` cinnabar ink heading on parchment (`5.8:1`); `✗`/`✓` render painted `badge_verdict_no.png` / `badge_verdict_yes.png` icons paired with text (Art Bible §7.17 — zero raw Unicode dingbats in runtime UI chrome); **`[Save a Copy First]`** (wood/brass) writes a clean pre-sandbox backup slot and waits for completion confirmation before the player commits; `[Cancel]` holds initial focus; `[Accept & Enter Thiên Đạo Sandbox]` uses the cinnabar commit seal (`#84191B` + `#E8D9B5`, `7.0:1`).

---

## Surface 2: Observer Top-Bar Clock (`Z1` on `MapScreen`)

Replaces mortal resource boxes (`Z1` left) and mortal Turn Block (`Z5`) whenever `observer_mode == true`. Sits inside the `top_bar_height` (`56` layout px) carved rosewood strip (`design/ux/hud.md` Z1 & Art Bible §7.13).

### 2.1 Wireframe (`1920×1080`, `1280×720` Compact & `POSSESSED_SANDBOX` Compact)

> *(All symbols in wireframes below are strictly documentation shorthand mapping 1:1 to painted `128×128` RGBA textures under `assets/icons/ui/` per Art Bible §7.17 & §8.7 and the Icon Registry above — zero raw Unicode dingbats or emojis in runtime UI chrome.)*

**Observer Base (`1920×1080`, `observer_mode == true, sandbox_mode == true`):**
```text
+---------------------------------------------------------------------------------------------------------------+
| [║ Pause] [▸| +1] │ [1×][4×][10×] [⏭ Run Until▾] │ [★ Watch 14/32 · ⚙] │ [📜 Legends] │ [✦ Thiên Đạo▾] │ [⛨] |
|                                                                                     ╒✿ Hạ, Y1214╕  [?] [≡]   |
+---------------------------------------------------------------------------------------------------------------+
```

**Observer Compact (`1280×720`, `< 1600×900` — `794 px` of `1,228 px` usable `bar` width, `434 px` free):**
```text
+------------------------------------------------------------------------------------+
| [║][▸|] │ [1×][4×][10×][⏭▾] │ [★14 ⚙] │ [📜] │ [✦▾] │ [⛨]    ╒✿ Hạ, Y1214╕ [?] [≡] |
+------------------------------------------------------------------------------------+
```

**`POSSESSED_SANDBOX` Compact (`1280×720`, `< 1600×900` / `vw < 1360` — `~1,136–1,156 px` of `1,228 px` usable `bar` width, `~72–92 px` free):**
```text
+------------------------------------------------------------------------------------+
| [Boxes: 112 + 124 + 304 + 48(⚔) + 48(★) + 112] │ [✦▾]       ╒✿ Hạ, Y1214╕ [?] [≡] |
|  (_box_power & _box_renown icon-only 48px:     └─> Sandbox Menu (44px + 8px gap):  |
|   recovers 2×64 = 128px; ⛨ Sandbox seal           • Sandbox Status (⛨ N acts)      |
|   folded directly into 44px ✦ button;             • Open Thiên Đạo Drawer (G)      |
|   wiki + menu = 80px, cartouche = 170px)          • World Legends (L)              |
|                                                   • Detach to Observer View        |
+------------------------------------------------------------------------------------+
```

### 2.2 Component Inventory

| # | Component | Control Type | Shows | Visual State & Art Bible Rule | Action / Hotkey |
|---|---|---|---|---|---|
| `OC1` | **Pause / Resume** | `Button` (toggle, `>= 36×36` px) | `║ Pause` (compact `║`); shows quiet status pip `"…"` while single in-flight season finishes | Rosewood + **lit brass rim** (`#C9A25A`, `2 px`) when paused. **Latches visually in `<= 16 ms`** synchronously on press | Click / **`Space`** (`observer_pause_toggle`, intercepted **before** `ui_accept` so focused cinnabar buttons NEVER fire!). Toggles between `"pause"` and `observer_last_run_speed` (`1x`/`4x`/`10x`). |
| `OC2` | **Step (+1 Season)** | `Button` (`>= 36×36` px) | `▸\| +1` (compact `▸\|`) | Wood + brass rim; disabled with `"Finishing season…"` tooltip while `resolving == true` | Click / **`.`** (Period — always available over non-modal `Z6` windows and the God-Mode Drawer unless suppressed by text input, blocking modal, `GameMenu`, or `FightScreen`) OR **`Enter`** (restricted strictly to when focus is on `OC2`, the map, or `null` with **no `Z6` panel or God-Mode Drawer open**, matching `design/ux/hud.md`). Pauses auto-advance and runs one `observer_step(speed_id, auto_pause_prefs, run_until)` job (`observer_step("1x", auto_pause_prefs, {})`). Any pause-time rating refresh is strictly **display-only** — it never calls `_finish_ratings(true)` or mutates live ratings, instead displaying `"Ratings as of Y<year> <season>"` freshness or a read-only preview. |
| `OC3` | **Speed Radio Group** (`1×`, `4×`, `10×`) | 3 mutually exclusive `Button`s (`ButtonGroup`, `>= 36×36` px) | `1×`, `4×`, `10×` | Active speed takes **lit brass rim (`#C9A25A`) + small brass notch + bold bone `#E8D9B5`** (`12.0 / 9.7:1` on rosewood `#2A1A12`–`#40291B`); inactive uses **unlit brass rim + regular bone `#E8D9B5`** (Art Bible §4 & §7.12). Tooltip explains cadence (`~4.8 s/yr`, `~1.2 s/yr`, **`Max throughput (~5.0–7.5 seasons/s native with ratings ON; ~55–80 s/century)`**; matches `#50` & `ADR-0017` under `observer_season_fight_budget = 6,000`). | Click / **`1`** (`1×`), **`2`** (`4×`), **`3`** (`10×`). Selecting a speed while paused immediately resumes stepping and updates `observer_last_run_speed`. |
| `OC10` | ***"Run Until…" (`⏭`)* Smart Target** | `MenuButton` / `PopupPanel` (`>= 36×36` px) | `⏭ Run Until… ▾` (compact `⏭▾`); when armed shows target chip (`"→ Y1250"` + `[×]` cancel) | Wood + brass rim; lit brass rim while a smart target is running | Opens 5 smart stop-predicates running at `10×` with a **`40`-season (`10`-year) safety cap**: (1) *Next watched event*, (2) *Next arc climax*, (3) *Specific Year `N`*, (4) *Until `[Selected NPC]` breaks through or dies*, (5) *Next Era*. Halts cleanly on Pause Banner / Fast-Forward Recap! |
| `OC4` | **Watchlist & Auto-Pause Gear** | `Button` (`>= 36×36` px) | `★ Watch 14/32 · ⚙` (compact `★14 ⚙`); brass pip when auto-pause is active | Wood + brass rim; lit brass when Watchlist Popover is open | Click / **`O`** (`observer_watchlist_toggle`, rebound from `W` to match Outliner muscle memory and remove `[W]` Wiki clash). Opens Surface 3 Popover below `OC4`. |
| `OC5` | **World Legends Button** | `Button` (`>= 36×36` px) | `📜 Legends` (compact `📜`) | Wood + brass rim; lit brass when `WorldLegendsWindow` is open in Z6 | Click / bare **`L`** (`world_legends_toggle`, strictly guarded by `not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed` so shipped `Ctrl+L` Load Game at `map_screen.gd:11248` is never hijacked). Opens Surface 7 `WorldLegendsWindow` in Z6. |
| `OC6` | **God-Mode Drawer Toggle** | `Button` (toggle, `>= 36×36` px) | `✦ Thiên Đạo ▾` / `▴` (compact `✦▾`) | **Wood + brass rim (NEVER cinnabar!)**; lit brass when Drawer expanded. Opens Modal 1.3 first if `sandbox_mode == false`. | Click / **`G`** (`god_drawer_toggle`). Persists `observer_drawer_open` in `save["frontend"]` (sandbox only). |
| `OC7` | **Sandbox Seal Badge** | Focusable `Button` (`>= 36×36` px) | `⛨ Sandbox` (compact `⛨`) | **Shown strictly when `sandbox_mode == true`** (in `POSSESSED_SANDBOX` `< 1600 px` / `vw < 1360`, folded directly into the single `44 px` `✦` Sandbox Menu Button while `_box_power` and `_box_renown` fold to `48 px` icon-only via `resource_box_icon_width` so `Z1` stays strictly `~1,136–1,156 px <= 1,228 px` usable `bar` width with `~72–92 px` free). Carved brass emblem border on dark rosewood (`>= 7.0:1`). Hover/`Q`/`F2` explains Sandbox rules & `intervention_count`. | Hover / `Q` / `F2` / Click opens locked `TooltipLayer` summary (plus button to open Ripples Log). |
| `OC8` | **Calendar Date Cartouche** | Existing `hud.md` el. 3 | Season medallion + `"Hạ, Y1214"` + display-only rating freshness cue (`"Ratings as of Y<year> <season>"`) | Unchanged Rosewood hanging cartouche (`overhang <= 12 px`). Updates from immutable **`ObserverFrameSnapshot`** after every completed job; pause-time rating refresh is strictly **display-only** (never calls `_finish_ratings(true)` or mutates live ratings, showing `"Ratings as of Y<year> <season>"` or a read-only preview). In Observer Mode (`observer_mode == true`), `RankingsWindow` (`design/ux/rankings.md`) correspondingly relabels its `Change` column to **`Rank Δ`** (localized `ui.rankings.col_change_observer`, tooltip `"Change since last full rating batch (4 seasons)"`) because `RatingService.apply_batch()` invokes `snapshot_prev()` only on full stride batches (`not b.panels.is_empty() or not b.pairs.is_empty()`). | Hover / `Q` / `F2`: full date, seasons/year, snapshot tick time, and `"Ratings as of Y<year> <season>"` freshness in plain text & AccessKit. |
| `OC9` | **Wiki & Game Menu** | Existing `hud.md` el. 4 | **`[?]` (`F1`)** and `[≡]` (`Esc`) *(relabeled from `[W]` to `[?]`/`[F1]` for zero ambiguity)* | Unchanged. Opening `GameMenu` synchronously latches Observer Pause (`<= 16 ms`) so world never ticks behind pause menu. | **`F1`** (Wiki) / **`Esc`** (Game Menu per `hud.md` ranked list). |

### 2.3 Input Routing, Pre-`ui_accept` Safety, `<= 16 ms` Latch & `ObserverFrameSnapshot`
1. **Immediate Visual Latch (`<= 16 ms`):** Pressing `Space`, clicking `OC1`, clicking any God-Mode control, or opening `GameMenu` updates `ObserverClockController.desired_speed = "pause"` and redraws `OC1`'s lit brass rim **synchronously on the main thread within the current frame (`<= 16 ms`)**.
2. **`Space` Intercepted in `_input()` Before `ui_accept` (With Non-Destructive Toggle Pass-Through):** Whenever `observer_mode == true`, `!InputGuards.is_text_input_active(get_viewport())`, no blocking modal / `GameMenu` / `FightScreen` is active, **and keyboard focus is NOT on a non-destructive toggle control (`CheckBox`, `CheckButton`, or `FoldableContainer` header)**, `ObserverClockController` intercepts `Space` in **`_input()`** and consumes the event via **`get_viewport().set_input_as_handled()`**. Using `_input()` is mandatory because Godot 4.x's `Viewport` input pipeline runs `_input()` → `Control._gui_input()` → `_shortcut_input()` → `_unhandled_input()`: `Control._gui_input()` processes `ui_accept` (`Space`) *before* `_unhandled_input()`, so `_input()` guarantees that pressing `Space` while focused on a `Button` (including any cinnabar God-Mode commit button), the map, or `Z1` controls **always pauses/resumes the clock and NEVER activates the destructive button**! Conversely, letting `Space` pass through on focused `CheckBox`, `CheckButton`, and `FoldableContainer` headers preserves standard WCAG keyboard and screen-reader toggle activation (focused `Button`s still activate cleanly with `Enter` or Mouse Click, and `Enter` toggle support on `CheckBox` / `CheckButton` / `FoldableContainer` is verified in the Story 2.3 Godot 4.7.1 API probe).
3. **Observer Clock Hotkeys Over Non-Modal `Z6` Panels (Modifier-Guarded):** When `observer_mode == true`, bare clock & observer shortcuts (**`Space`, `.`, `1`, `2`, `3`, `O`, `L`, `G`, `]`**) remain active even while non-modal `Z6` windows (`CharacterWindow`, `SectWindow`, `WorldLegendsWindow`, `ProvinceWindow`) or the God-Mode Drawer are open, **and EVERY bare Observer shortcut MUST guard `not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed`** so bare `L` (World Legends) never hijacks shipped `Ctrl+L` (Load Game at `map_screen.gd:11248`) or other modifier chords (`Ctrl+S`). **`.`** (Period) is the always-available single-step hotkey over `Z6`/Drawer; **`Enter` → `Step (+1)`** is restricted strictly to when focus is on `OC2`, the map, or `null` with **no `Z6` panel or God-Mode Drawer open** (matching `design/ux/hud.md` mortal `Enter` rules so clicking a non-focusable parchment area in a Biography or Drawer and pressing `Enter` never steps a season unexpectedly). Active shortcuts are suppressed **ONLY** when:
   - `InputGuards.is_text_input_active(get_viewport())` is `true` (guarded by `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`), OR
   - a blocking Z7 confirmation modal, picker popover, or `GameMenu` is open, OR
   - `FightScreen` is active, OR
   - (`Space` only) keyboard focus sits on a non-destructive toggle control (`CheckBox`, `CheckButton`, or `FoldableContainer` header), which receives `Space` natively while `Button`, map, and `Z1` controls keep the pre-`ui_accept` pause intercept.
   - Single-letter shortcuts (`O`, `L`, `G`) obey the player's *"Single-letter window hotkeys"* setting (`hud.md`), while `Space`, `.`, `1`/`2`/`3`, and `]` stay active over `Z6`/Drawer (and `Enter` stays active when focus is on `OC2`, the map, or `null` with no `Z6` or God-Mode Drawer open). In detached Observer Mode (`player == null`), **`Home` (`KEY_HOME`)** recenters the map camera on the currently followed/selected Spotlight or watched NPC, falling back to `_map.zoom_fit()` when none is selected. When `observer_mode == false` (`POSSESSED_SANDBOX`), `Space`, `Enter`, and `Home` revert cleanly to mortal behavior.
4. **Live Inspection at `4×`/`10×` via `ObserverFrameSnapshot` (`ADR-0006` D6):** Every completed `observer_step()` job returns an immutable **`ObserverFrameSnapshot`** inside `result` (date, watchlist rows, spotlight medallions, traveler overlay, banner payload) so `MapScreen` refreshes live with **zero** extra `GameQuery` reads during the `16 ms` inter-tick window. Whenever a player requests a fresh full read (`CharacterWindow`, `WorldLegendsWindow`, tooltip), `ObserverClockController` defers the next tick dispatch cleanly until the read completes — zero `"busy"` hover stutter!
5. **Wall-Time Observer Autosave:** Rolling autosave runs **every `600 s` wall-time plus on manual Pause after `>= 20` seasons since last autosave** (matching `save-load.md` and `ADR-0017`) rather than per-N-seasons, so `10×` fast-forward never stalls on disk writes and rapid manual pauses do not rewrite `21+ MiB` saves.

### 2.4 Focus Traversal Order (`F6` & `Tab`) & Observer `Esc` Priority
- **`F6` / `Shift+F6` Zone Cycle (Observer Mode):** `Z1 Observer Top-Bar` → `Z1a Pause Banner / Recap (if open)` → `Z3 Spotlight Strip (if visible)` → `Z2 Right Column & Watch Dock` → `God-Mode Drawer (if open)` → `Watchlist / Cluster Picker Popover (if open)` → `Z4 Map Controls` → `Map` → `Z6 Open Panel`.
- **`Tab` Order Inside `Z1`:** `OC1 (Pause)` → `OC2 (Step +1)` → `OC3 (1× → 4× → 10×)` → `OC10 (⏭ Run Until…)` → `OC4 (Watchlist O)` → `OC5 (Legends L)` → `OC6 (Thiên Đạo G)` → `OC7 (Sandbox Seal, if visible)` → `OC8 (Date Cartouche)` → `OC9 (Wiki F1 → Game Menu)`.
- **Observer `Esc` Priority Ladder (Synced verbatim with `design/ux/hud.md`):** One action per press, consumed:
  1. Cancel active IME / blur focused text input
  2. Skip breakthrough banner
  3. Cancel armed *"Confirm end turn"* / close active blocking modal or inline confirm
  4. Close top locked tooltip
  5. Stop multi-season command / close God-Mode Drawer
  6. Close non-blocking Z7 window / dismiss Coalesced Season Pause Banner or Fast-Forward Recap
  7. Close Watchlist or Map Cluster Picker Popover / minimize mortal blocking event card
  8. Pause running Observer Clock (if running & no Z6 focused) or close open Z6 panel / leave full screen
  9. Open `GameMenu` (latches Observer Pause)

---

## Surface 3: Watchlist (`32` Living NPCs / `8` Sects / `16` Arcs), Memorials (`64`), Spotlight Strip (`Z3`) & Auto-Pause Popover

Separate from mortal play's `12`-pin presentation-only Outliner (`design/ux/outliner.md`). Anchored beneath `OC4` (`★ Watch · ⚙`) as a floating Rosewood & Parchment Popover (`480 px` wide × max `560 px` tall, clamped inside `edge_margin` at `1280×720`).

### 3.1 Watchlist Popover Wireframe (6 Tabs)

```text
+------------------------------------------------------------------------+
|  OBSERVER WATCHLIST & FATE THREADS                                 [×] |
|  [Cultivators 14/32] [Sects 3/8] [Live Dramas 4/16]                    |
|  [Ones to Watch] [Memorials 5/64] [⚙ Auto-Pause]                       |  HFlow brass tabs
|------------------------------------------------------------------------|
|  [🔍 Filter by name, sect, or place…                     ]  [Clear]    |  LineEdit (TextNorm.fold)
|------------------------------------------------------------------------|
|  [★★] Lâm Phong (Prior Host) · Kết Đan 2             [⌖] [📄] [×]     |  ★★ = Auto-pause
|       Thanh Vân Sơn · Traveling → Bạch Ngọc (2 Seasons) · In Arc       |
|  --------------------------------------------------------------------- |
|  [★ ] Liễu Mộ Tuyết · Nguyên Anh 1                   [⌖] [📄] [×]     |  ★ = Toast/Feed only
|       Băng Tâm Cung · Seclusion · 2 unread duels                       |
|------------------------------------------------------------------------|
|  Footer: Watched lives keep their full chronicle without altering fate |
+------------------------------------------------------------------------+
```

**Tab: `Ones to Watch` (*Fate Threads* — Curated Discovery & Empty-Watchlist Starter Cards):**
- When `watchlist_npcs` is empty (`0/32`), the Cultivators tab itself embeds **3 curated Starter Watch cards** drawn from live visible world facts (e.g., *"Rising outsider nearing Core Formation"*, *"Aging Sect Master without a chosen heir"*, *"Two blood rivals converging on Cổ Kiếm Bí Cảnh"* — or after mortal death: *former sect, heirs, and close ties*). Each card shows a 1-line reason and `[★ Watch]` (previewing never pins or perturbs simulation).
- The full **`Ones to Watch`** tab provides filter chips (`Prodigies`, `Arc Leads`, `Upset Winners`, `Relic Claimants`, `Successors`) with 1-click `[★ Watch]`.

**Tab: `Live Dramas` (Arc Board — First-Class Watched Arcs, max `16`):**
- Browsable directory of the live **`60–80` continent-wide emergent arcs**, sortable and filterable by **Family** (*Blood Vendetta, Forbidden Bond, Relic Scramble, Mentor Betrayal, Prodigy Rivalry, Sect Schism, Fallen Sect Revival, Hermit Inheritance*) and **Stage** (`Stage 1..4`, highlighting **`Climax Imminent`**).
- Each row shows Arc Title, Stage `k/4`, clickable participant links, current location, expected next beat, **`[★ Watch Arc]`** (first-class watch target, cap `16`, auto-pauses on stage advance & climax), and **`[★ Watch All Leads]`**! Also accessible directly inside `WorldLegendsWindow`.

**Tab: `Memorials (N/64)` (Dedicated Fallen Archive — Zero Watchlist Slot Theft):**
- Whenever a watched cultivator dies (`alive == false`), their entry moves automatically out of the `32`-slot living Watchlist into **`Memorials`** (up to **`64`** fallen watched NPCs, FIFO overflow notice, never eating living Watchlist slots!).
- Each row displays `†` + `[Fallen · Y<year>]` (cinnabar `#84191B` on parchment `5.8:1` + word + `†`), cause of death, killer link (if slain), `[Locate Last Place]`, `[📄 Full Biography]`, and `[× Remove]` (with deterministic sibling focus recovery).

**Tab: `⚙ Auto-Pause Rules` (3 Presets + Canonical 13-Key Trigger Catalog):**
```text
+------------------------------------------------------------------------+
|  AUTO-PAUSE PRESETS:   [Quiet]   [● Story (Default)]   [Everything]    |
|  DUEL SPOILERS:        [✓] Spoiler-Safe Duel Headlines (hide winner)   |
|------------------------------------------------------------------------|
|  WATCHED CULTIVATORS & ARCS  (★★ Pause · ★ Toast/Feed only)            |
|   [✓] Death of Watched NPC        [✓] Watched Duel (Spectate CTA)      |
|   [✓] Watched Arc Climax          [✓] Realm Breakthrough               |
|   [✓] Major Bond / Blood Feud     [ ] Watched Arc Stage Advance        |
|  WATCHED SECTS                                                         |
|   [✓] Sect War / Treaty           [✓] Succession / Rebellion / Fate    |
|  CONTINENT-WIDE & CLOCK                                                |
|   [✓] Hóa Thần+ Ascension         [✓] Catastrophe / Secret Realm Cycle |
|   [ ] Legendary Artifact Event    [✓] Living Era Change / Milestone    |
|   [✓] Run-Until Target Reached (when armed)                            |
|------------------------------------------------------------------------|
|  [Select All]  [Clear All]                            [Reset Defaults] |
+------------------------------------------------------------------------+
```

### 3.2 Canonical 13-Key Auto-Pause Trigger Catalog (`save["frontend"].observer_auto_pause`)

Mirrors the canonical `ADR-0017` Decision 3 trigger-key ↔ event `type` mapping table (aligned verbatim with `design/gdd/observer-god-mode.md` `#50` Rule 5). Every shipped event `type` matches live `WorldDB.log_event()` calls in `src/gameplay/`; every newly introduced event `type` is explicitly tagged with its emitter class and implementing Story ID:

| Priority | Canonical `trigger_key` | Scope | `Quiet` | `Story` (Default) | `Everything` | Category Badge (Painted Icon + Word) | Shipped Event `type` & Filter (`src/gameplay/`) | NEW Emits (Emitter Class & Story ID) |
|---:|---|---|:-:|:-:|:-:|---|---|---|
| **1** | `watched_npc_death` | `npc` (`★★`) | On | **On** | On | `† Death` | `tick_death` (`world_ticker_demographics.gd:175`), `tick_duel_kill` (`world_ticker.gd:1040`) — **deceased-actor filter:** matches ONLY when the `★★` watched `pid` is actually the deceased subject (`not bool(db.peek_record("people", watched_pid).get("alive", true))`, and specifically `refs.b` / `loser_id` on `tick_duel_kill` — never firing when a `★★` watched NPC *wins* a fatal duel on `refs.a` / `winner_id`, which matches Row 2 `watched_npc_duel` only) — **PLUS post-tick `<= 32`-entry `watchlist_npcs` liveness sweep inside `observer_step()`** that migrates newly dead watched NPCs into `memorials` (retaining `observer_watched = true`) and emits deterministic Priority-1 `watched_npc_death` (keyed `"war_death:%s:%d" % [pid, abs_season]`, backed by `death_cause` / `death_year`) for silent `db.mark_dead(pid)` paths such as `SectPolitics._war_losses()` (`sect_politics.gd:2217`) when no per-NPC death event matched | `divine_death` (`GodModeOps` via `WorldTicker.npc_death`, Story 2.1); `tribulation_death` (`TribulationRunner.npc_run` via `WorldTicker.npc_death`, Story 2.0); `npc_agency_death` (`NpcAgencyEngine` / `NpcArcEngine` via `WorldTicker.npc_death`, Stories 3.2 & 4.1) |
| **2** | `watched_npc_duel` | `npc` (`★★`) | Off | **On** | On | `⚔ Duel` | `tick_duel` (`world_ticker.gd:1025`), `tick_duel_kill` (`world_ticker.gd:1040`), `duel` (`quest_service.gd:2518`, `scripted_world_events.gd`), `cast_life` (`cast_life_engine.gd:1745` with `data.category == "war"` or duel outcome) | `forced_duel` (`GodModeOps.force_duel`, Story 2.1); `coloc_duel` (`NpcAgencyEngine`, Story 3.2); `arc_duel` (`NpcArcEngine`, Story 4.1) |
| **3** | `world_realm_ascension_hoa_than_plus` | `world` | On | **On** | On | `✦ Hóa Thần` | `tick_breakthrough` (`world_ticker.gd:796`, `world_ticker_s2.gd:289`), `realm_breakthrough` (`world_ticker_pruning.gd:377`), `breakthrough` (`scripted_world_events.gd`) — each extracting `realm_index` via a canonical helper reading (1) `data.get("realm_index", null)` (new emitters), else (2) `data.get("refs", {}).get("realm_index", null)` (or `data.get("text_params", {}).get("realm_index", null)` for shipped `WorldTicker` `tick_breakthrough`), else (3) for `ScriptedWorldEvents` `"breakthrough"` lacking numeric `realm_index`, `int(db.peek_record("people", str(ev.people[0])).get("realm_index", -1))` when `ev.people` is non-empty, and filtering on `realm_index >= 4` — plus `player_ascended` (`event_resolver.gd:2909`, `session_succession.gd:261`) | `tribulation_breakthrough` (`TribulationRunner.npc_run`, `realm_index >= 4`, Story 2.0); `divine_intervention` with `data.op == "advance_realm"` & `realm_index >= 4` (`GodModeOps`, Story 2.1) |
| **4** | `watched_sect_war_or_treaty` | `sect` | Off | **On** | On | `⚑ Sect War` | `sect_war` (`sect_politics.gd:1905, 1994`), `war` (`scripted_world_events.gd`), `sect_war_won` (`sect_politics.gd:2394, 2445, 2501`), `sect_war_failed` (`sect_politics.gd:2558`), `sect_truce` (`sect_politics.gd:2344, 2611`), `sect_truce_brokered` (`sect_politics.gd:4338`), `sect_pact` (`sect_politics.gd:1302, 1429`), `sect_pact_envoy_sealed` (`sect_politics.gd:4623`), `sect_feud` (`sect_politics.gd:1321, 1449, 1472`) | `sect_war_ended`, `sect_treaty_signed` (`SectPolitics.set_relation` / `close_scripted_war` facade & `WorldLedgers.record_war`, Stories 1.2 & 2.0) |
| **5** | `watched_sect_succession_or_rebellion` | `sect` | Off | **On** | On | `❖ Sect Fate` | `tick_succession` (`world_ticker_demographics.gd:252`), `sect_head_ascended` (`sect_members.gd:1178`), `vassal_rebellion` (`sect_politics.gd:3616`), `rebellion_crushed` (`sect_politics.gd:2533`), `vassal_new_lord` (`sect_politics.gd:3038`), `vassal_splinter_switch` (`sect_politics.gd:3523`), `vassal_splinter_independent` (`sect_politics.gd:3552`), `sect_fallen` (`sect_politics.gd:2695, 3449`), `sect_founded_new` (`sect_politics.gd:1016`), `sect_founded` (`world_ticker_pruning.gd:380`) | `sect_succession` (`SectPolitics.force_succession` & `WorldLedgers.record_succession`, Stories 1.2 & 2.0) |
| **6** | `world_catastrophe_or_cycle` | `world` | On | **On** | On | `◈ World Cycle` | `evergreen_secret_realm` (`evergreen_world_cycles.gd:579`), `evergreen_beast_tide` (`L970`), `evergreen_grand_auction` (`L1484`), `evergreen_sect_tournament` (`L1634`), `evergreen_sect_tournament_settled` (`L2055, L2272`), `evergreen_prodigy_wave` (`L2482`), `crisis` / `omen` / `tournament` (`scripted_world_events.gd`) | `divine_intervention` with `data.op == "trigger_world_cycle"` (`GodModeOps` / `EvergreenWorldCycles.force_cycle`, Stories 2.0 & 2.1) |
| **7** | `watched_npc_arc_climax` | `npc` (`★★`) / `arc` | Off | **On** | On | `✦ Arc Climax` | *(None — `#51` emergent arc subsystem is new)* | `arc_climax`, `arc_resolved`, `arc_fallback_resolved` (`NpcArcEngine`, Story 4.1) |
| **8** | `watched_npc_realm_breakthrough` | `npc` (`★★`) | Off | **On** | On | `▲ Breakthrough` | `tick_breakthrough` (`world_ticker.gd:796`, `world_ticker_s2.gd:289`), `realm_breakthrough` (`world_ticker_pruning.gd:377`), `breakthrough` (`scripted_world_events.gd`) — each extracting `realm_index` via the canonical helper ((1) `data.get("realm_index", null)`, else (2) `data.get("refs", {}).get("realm_index", null)` or `data.get("text_params", {}).get("realm_index", null)` for shipped `WorldTicker` `tick_breakthrough`, else (3) for `ScriptedWorldEvents` `"breakthrough"` lacking numeric `realm_index`, `int(db.peek_record("people", str(ev.people[0])).get("realm_index", -1))` when `ev.people` is non-empty) and filtering on `realm_index >= 1` | `tribulation_breakthrough` (`TribulationRunner.npc_run`, Story 2.0); `divine_intervention` with `data.op == "advance_realm"` (`GodModeOps`, Story 2.1) |
| **9** | `watched_npc_major_bond` | `npc` (`★★`) | Off | **On** | On | `♥ Bond / Feud` | `tick_npc_marriage` (`world_ticker_demographics.gd:1095`), `dao_lu` / `cast_courtship` (`cast_life_engine.gd:968`), `tie_end` (`ties.gd:833, 881`) *(shipped `TieTick.run()` logs no bond-formation events today)* | `tie_formed` with `data.tie_kind in {"dao_lu", "ket_nghia", "su_do", "feud"}` (`TieTick` / `Ties` hook Story 1.3; `GodModeOps.edit_tie` Story 2.1; `NpcAgencyEngine` / `NpcArcEngine` Stories 3.2 & 4.1) |
| **10** | `watched_arc_stage_advance` | `arc` | Off | Off | On | `✦ Arc Stage` | *(None — `#51` emergent arc subsystem is new)* | `arc_stage_advance` (`NpcArcEngine`, non-climax Stage `1→2→3`, Story 4.1) |
| **11** | `world_artifact_forged_or_claimed` | `world` | Off | Off | On | `◈ Relic` | *(None — dedicated artifact provenance chronicle emits are new)* | `artifact_forged`, `artifact_claimed`, `artifact_looted`, `artifact_transferred` (`WorldLedgers.record_artifact_event` from `ItemFactory` / `GodModeOps` / `NpcAgencyEngine` / `NpcArcEngine`, Stories 1.2, 2.1, 3.2 & 4.1) |
| **12** | `world_era_change` | `world` | Off | **On** | On | `❖ Era` | `era_dao_congress` (`world_ticker.gd:1488`), `era_apex_cultivator` (`L1531`), `era_spirit_vein_surge` (`L1563`), `era_frontier_omen` (`L1600`), `ScriptedWorldEvents` carrying non-empty `data.world_eras` (`scripted_world_events.gd:1910`) *(plus pre-1200 `era_boundaries` from `assets/data/observer_mode.json`)* | *(None — backed by shipped emitters mirrored into `WorldLedgers.record_era`, Story 1.2)* |
| **13** | `run_until_target_reached` | `clock` | On *(armed)* | **On** *(armed)* | On *(armed)* | `⏭ Target` | *(Clock synthetic — not a `WorldDB` event)* | Synthetic `{kind: "observer_auto_pause", trigger_key: "run_until_target_reached"}` on armed `"Run Until…"` predicate match or `40`-season cap (`GameSession.observer_step` / `TurnController`, Story 1.3) |

### 3.3 Bottom-Left Spotlight Strip (`Z3`) & Follow Camera (`]`)

In Observer Mode (`player == null`), `Z3` (bottom-left) is reclaimed as a sleek collapsible Rosewood **Spotlight Strip** (`<= 312 px` W @720p / `360 px` @1080p × `58 px` H; hides cleanly when `Z6` opens):

```text
+------------------------------------------------------+
| [ (P1) Kết Đan 2 · 2 Seasons →  [⌖] ] [ (P2) ... [⌖] ]|  Up to 4 featured watched NPCs
| [ (P3) Seclusion                [⌖] ] [ (P4) ... [⌖] ]|  Click = select · [⌖] = Follow
+------------------------------------------------------+
```
- **Featured Medallions (`<= 4`):** Populated automatically by the top `4` `★★` watched cultivators (or user-featured via pin icon in Watchlist). Each medallion (`>= 32×32` px hit targets) displays framed mini-portrait, realm badge, current activity or transit ETA (`"2 Seasons → Bạch Ngọc"`), and a **`[⌖ Follow]`** brass pin button.
- **Follow Camera:** Activating `[⌖ Follow]` locks the map camera to glide along the cultivator's travel route (`0 ms` stationary locator + snap under `reduced_motion`) and displays a persistent top-of-Z4 pill **`[⌖ Following: Lâm Phong · Stop]`**. Manual map pan/drag releases Follow immediately without fighting the player.
- **Cycle Hotkey (`]` / `Shift+]`):** Cycles selection and camera focus through living watched NPCs in order. If a followed NPC dies, the Follow pill offers **`[View Last Place]`** and **`[Follow Linked Life ›]`** (heir, disciple, or slayer).

### 3.4 Watchlist Behavioral Rules & Persistence
- **Per-NPC Star Levels (`★` vs `★★`):** Clicking the star badge on any living Watchlist row toggles between **`★★`** (*Auto-Pause + Feed*, default) and **`★`** (*Toast & Recap Digest only — never pauses fast-forward*). Eliminates popup fatigue during multi-decade runs.
- **Hard Separation & Caps:** `watchlist_npcs` (cap `32` living), `watchlist_sects` (cap `8`), `watchlist_arcs` (cap `16`), `memorials` (cap `64` fallen), `spotlight_npcs` (cap `4`), and `pinned_replays` (cap `8`) persist in `world:w_observer_state` via `GameSession.observer_set_watch(kind, entity_id, watched, star_level)` and `GameSession.observer_pin_replay(replay_id, pinned)`. Mortal `save["frontend"].outliner_pins` (`12`-pin cap) is never touched. Attempting to exceed a cap emits a polite `LIVE_POLITE` toast without mutating state. Because Watch / Star / Pin toggles are `## Action.` calls, they are **refused (disabled with `"Finishing current season…"` tooltip)** while `TurnController.resolving == true` until `BackgroundCall.finish()` (matching the God-Mode Drawer zero-queue rule, §5.3).
- **Observer Keys in `save["frontend"]` (extends the shipped 4-key block to 8 keys; `ADR-0007` 2026-12-14 amendment, owned by `MapSaveCoordinator`):**
  1. `observer_last_run_speed`: `String` in `{"1x", "4x", "10x"}` (default `"1x"`; saves always load paused).
  2. `observer_auto_pause`: `Dictionary` allowlisting the **13 canonical boolean `trigger_key -> bool` flags** PLUS the **2 explicitly declared non-trigger UI preference sub-keys** — `"preset"` (`"quiet" | "story" | "everything" | "custom"`, default `"story"`) and `"spoiler_safe_duels"` (`bool`, default `true`) — matching `ADR-0007`'s 15-sub-key `MapSaveCoordinator.parse_frontend_block()` allowlist.
  3. `observer_drawer_open`: `bool` (default `false`; restored only when `sandbox_mode == true`).
  4. `map_traveler_filter`: `Dictionary` `{mortal: String, observer: String}` where each value is in `{"off", "watched", "arc_leads", "elites"}` (defaults `{mortal: "off", observer: "watched"}`).

---

## Surface 4: Coalesced Season Pause Banner (`Z1a`) & Fast-Forward Recap

### 4.1 Coalesced Season Pause Banner Wireframe (Non-Blocking Parchment, `Z1a`)

```text
+----------------------------------------------------------------------------------+
|  ⏸ SEASON PAUSED — HẠ, YEAR 1214 (11 triggers · showing top 8)       [Dock ▴][×] |
|----------------------------------------------------------------------------------|
|  1. [⚔ Duel]        Lâm Phong clashed with Hàn Lệ at Bạch Ngọc  [Spectate][Reveal]|  Spoiler-safe default!
|     ↳ (+1 linked outcome deferred until replay or Reveal)                        |
|  2. [✦ Hóa Thần]    Tô Thanh Huyền ascended to Hóa Thần at Côn Lôn Đỉnh          |
|  3. [⚑ Sect War]    Thanh Vân Tông declared war on Hắc Phong Môn      [Why?]     |
|  4. [⚑ Rebellion]   Vũ Lâm Đường rebelled against Xích Diễm Tông      [Why?]     |
|  5. [◈ Secret Realm] Cổ Kiếm Bí Cảnh opened in Nam Cương                         |
|  6. [✦ Arc Beat]    Prodigy Rivalry reached Stage 3/4 (Climax Imminent)          |
|  7. [▲ Breakthrough] Liễu Mộ Tuyết broke through to Nguyên Anh 2                 |
|  8. [♥ Bond]        Bạch Linh & Mạc Trần formed Dao Companion (Đạo Lữ)           |
|----------------------------------------------------------------------------------|
|  [+3 more in News Log ›]                      [Dismiss (Stay Paused)] [Resume ▶] |
+----------------------------------------------------------------------------------+
```

### 4.2 Layout, Auto-Dock Pill, Spoiler-Safe Duels & Spectator Replay Rules
- **Non-Blocking Geometry & Auto-Dock (`1280×720` Safe):** Anchored cleanly below `Z1` (`16..72 px`) at config-driven **`y = edge_margin (BAR_TOP) + top_bar_height + alert_row_gap` (`16 + 56 + 6 = 78 px` from `assets/data/ui_hud.json` & `map_screen.gd:14557, 14567`)** (`0 px` overlap with `Z1` `16..72 px`), with expanded width **`clamp(vw * 0.54, 480, 780)`** (`691 px` @720p, `780 px` @1080p) and max height `360 px` (internal vertical `ScrollContainer`, zero horizontal scroll) when `Z6` is closed. **Whenever `Z6` is open or the player clicks into `Z6` / opens the God-Mode Drawer, `Z1a` auto-docks into a single `36 px` tall compact resume pill centered strictly inside the open live-map corridor `[Z6_right + 8, right_dock_left - 8]`** (matching `design/ux/hud.md`'s `Z1a` corridor rule), compacting its label to **`<= 240 px`** (e.g. `[⏸ 11 ▾] [▶]`) whenever the corridor is `< 360 px`:
  - `Z6 (540 px) + Drawer (340 px) + Z2 slim (52 px)` at `1280×720`: live-map corridor `x = 564..864 px` (`300 px` wide) → compact pill sits at **`x = 594..834 px`, `y = 78..114 px`** → **strictly `0 px` overlap** against `Z1` (`16..72 px`), `Z6` (`offset_top = 80`, horizontally separated inside `[Z6_right + 8, right_dock_left - 8]`), Drawer, `Z2`, and the `Z1` date cartouche (`x >= 1022 px`).
  - `Z6 (794 px) + Drawer closed + Z2 (107 px)` at `1280×720`: live-map corridor `x = 818..1149 px` (`331 px` wide), clamped left of the `Z1` cartouche overhang (`x <= 1014 px` = `196 px` clear width, or cartouche-cleared fallback **`y = edge_margin + top_bar_height + cartouche_overhang + alert_row_gap` = `16 + 56 + 12 + 6 = 90 px`**, `y = 90..126 px`, matching `map_screen.gd:9074`) → compact pill (`<= 180 px`) fits with **strictly `0 px` overlap**.
  Clicking the pill re-expands the full list.
- **Strict 13-Key Priority Ordering (`#50` Formula D):** Deduplicates by stable `event_id`, breaks ties by season sequence, sorts strictly by the 13-key catalog priority (`1..13`), caps at `max_banner_rows = 8`, and retains frozen titles / `event_id`s for the `"+N more"` overflow tooltip and News Log routing. Linked causal chains (*challenge → duel → death → succession*) group cleanly under an expandable headline while retaining exact trigger count.
- **Spoiler-Safe Duel Headlines:** When *"Spoiler-Safe Duel Headlines"* is enabled (default `ON`), `watched_npc_duel` rows hide the winner (*"A clashed with B at Place"*) and defer linked death/succession lines inside that event group until either `[Spectate]` playback concludes OR the player clicks `[Reveal]`. Closing `FightScreen` returns to the exact paused row with outcomes and Biography links expanded!
- **Spectator Replay Launch (`## Job.`, `AC-OG-09`):** Clicking **`[Spectate]`** dispatches allowlisted `## Job.` `GameSession.replay_spectator_fight(replay_id)` off-thread via `BackgroundCall` (zero simulation mutation, zero `session.rng` draws, using frozen pre-settlement fighter builds so lethal duels never fight a dead/unarmed loser) and opens `FightScreen` (`design/ux/fight-screen.md`) carrying:
  - **`"Authoritative"`** vs **`"Reenactment"`** provenance badge (outcome-conditioned deterministic reconstruction guaranteed to match `winner_id`);
  - Zero-mutation read-only banner;
  - **`[Skip to Result (S)]`** button;
  - **`[★ Pin Replay (N/8)]`** toggle to save up to **`8`** favorite fights permanently outside the `32`-entry rolling replay buffer.
- **Clickable Ink-Links & Causal Breadcrumbs:** Cultivator → `CharacterWindow` (`Biography`); Sect → `SectWindow`; Place → Map glide/snap + `ProvinceWindow`; `[Why?]` → opens the originating cause event in Chronicle/Biography.
- **Audio & AccessKit:** Plays at most one soft guqin chime governed by the global rolling limiter (`>= 500 ms` min gap, `<= 2 flashes/s`). Announced via `AccessibilityServer.LIVE_POLITE`.

### 4.3 Fast-Forward Recap (*"While You Watched…"*)
- **Trigger:** Appears cleanly in `Z1a` (same width & auto-dock pill contract as Surface 4.1) whenever a continuous `4×` or `10×` run (or *"Run Until…"* target) spans **`>= 1` year (`4+` seasons)** and pauses.
- **Content:** Parchment digest titled **`WHILE YOU WATCHED — Y1214 TO Y1222 (32 Seasons)`** listing the **top 10 historical highlights** across that span, ranked by watchlist relevance, 13-key priority, and arc climaxes, with clickable ink-links, `[Spectate]` on still-buffered duels, and `[Open Full Chronicle ›]`.
- **Recall:** Remains accessible after clicking `[Resume ▶]` via a subtle `[Last Digest]` button in the News Log header until the next multi-year run replaces it.

---

## Surface 5: God-Mode (*Thiên Đạo*) `FoldableContainer` Drawer & Contextual Sheet Controls

A collapsible Rosewood & Brass side drawer (**`340` layout px wide**, docking immediately left of `Z2`; `< 1600 px` auto-collapses `Z2` to a `52 px` 1-col slim icon rail — shrinking `POSSESSED_SANDBOX`'s `14` buttons to **`32 px` button height + `2 px` separation**, `14 × 32 + 13 × 2 = 474 px` → `y = 88..562 px`, leaving **`34 px` clear above `Z5` (`y = 596..704 px`)** while honoring the `>= 32×32 px` hit-target floor — and clamps `Z6 <= 540 px` or tab-swaps so live map stays `>= 300 px`) built with Godot 4.5+ **`FoldableContainer`** accordion groups inside **5 compact tabs** (`Sculpt`, `Weave`, `World`, `Incarnate`, `Ripples`).

### 5.1 Drawer Frame, Header Checkpoints & Zero-Queue Auto-Pause Safety Lock

```text
+--------------------------------------------------+
| ✦ THIÊN ĐẠO  [⛨ Sandbox] [⚑ Branch Save]     [×] |  Rosewood header (bone + brass)
| [Sculpt] [Weave] [World] [Incarnate] [Ripples]   |  5 wood/brass tabs (HFlow wraps)
|--------------------------------------------------|
| Target: [🔍 Lâm Phong · Kết Đan 2        ▾]      |  Synced to open Z6 or PopupPanel
|         [Pick Open Sheet]   [Pick on Map]        |  LineEdit + TextNorm.fold()
|--------------------------------------------------|
| ▾ Spirit Stones (Balanced World Ledger)          |  Godot 4.5+ FoldableContainer
|   Current Purse: 4,250 LT  (Limit: 1..1,000,000) |
|   Amount: [ 10,000        ] [1k][10k][100k]      |
|   Preview: 4,250 LT → 14,250 LT (+10,000 LT)     |  Live Before / After Preview!
|   [+ Grant Stones]          [− Drain Stones]     |
|--------------------------------------------------|
| ▸ Items & Named Artifacts (64-item cap)          |  Collapsed FoldableContainer
| ▸ Cultivation, Realm & Công Pháp                 |  Collapsed FoldableContainer
| ▸ Body, Lifespan & Traits                        |  Collapsed FoldableContainer
|--------------------------------------------------|
| Reply: Granted 10,000 LT to Lâm Phong. [View ›]  |  LIVE_POLITE + link to Biography
+--------------------------------------------------+
```

- **Zero-Queue Auto-Pause Safety Lock (Contract §2):**
  - Clicking **any** God-Mode or Possess control while the Observer Clock is running **synchronously latches `speed_id = "pause"` (`<= 16 ms`)**.
  - While an in-flight `observer_step()` `BackgroundCall` tick is completing (`TurnController.resolving == true`), the Drawer immediately sets per-button **`BaseButton.disabled = true`** + handler `if _busy: return` guards on all mutating controls (never setting `Control.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED` on the Drawer root so pointer hover and keyboard focus remain live), shows an inline Drawer header status banner (`"Finishing current season…"`), prints `"Finishing current season…"` in the Reply Strip, and renders the `"Finishing current season…"` disabled-hover tooltip (`TooltipLayer.set_tip()`, dimmed look, no rim per Art Bible §7.12) by allowing **`TooltipLayer._hit()` (`tooltip_layer.gd:429-432`) and `_input()` (`L360`) to serve pure static `String`/`Dictionary` tips** (strictly never invoking `Callable` tips that could touch `GameSession`) while `busy.call() == true` — **ZERO queued mutating clicks!** Once `BackgroundCall.finish()` completes (`~70–150 ms`), controls re-enable cleanly against the fresh post-tick snapshot.
- **Automatic Rolling Pre-Op Checkpoints & 1-Click Quick-Branch Save:**
  - Before the first sandbox commit and before every cinnabar irreversible commit, `MapSaveCoordinator` writes an automatic rolling off-thread checkpoint (**`divine_checkpoint_1..3`**, wall-time throttled) so history stays strictly append-only (*A World That Remembers*) while mistakes are trivially reversible by loading a checkpoint.
  - The Drawer header's **`[⚑ Branch Save]`** button saves an instant named branch (`sandbox_branch_Y<year><S>`) with a `LIVE_POLITE` toast confirmation.
- **Searchable Entity Pickers (`ADR-0010` / `ADR-0017` Risk 5):** All pickers (NPC, Item, Trait, Event/Arc, Place, Sect) use a `PopupPanel` + `LineEdit` (`TextNorm.fold()` diacritic-insensitive search) + virtualized `ItemList` verified across `vi` and `en`.
- **Visual & Audio Commit Feedback:**
  - Single brief **gold-seal ripple** (`#C9A25A` rim pulse on dark wood / `#5E4316` gilt outline on parchment) governed by the **global rolling limiter (`<= 2 flashes/s`, `>= 500 ms` min gap)**; becomes a static `2 px` outline for `800 ms` under `reduced_motion`.
  - One resonant bronze temple bell cue (also rate-limited).
  - Reply Strip with direct **`[View ›]`** link to the affected Biography / Map / Ledger entry + immediate refresh of open windows.

### 5.2 Complete 5-Tab Control, Before/After Preview & Bounds Specification

| Tab | `FoldableContainer` Section | Controls, Before/After Live Preview & Exact Bounds | `GodModeOps` Op | Final Commit Style |
|---|---|---|---|---|
| **1. Sculpt** | **Spirit Stones** | Live purse readout + **Before/After preview** (`"4,250 → 14,250 LT"`); integer `SpinBox` clamped **`1..1,000,000` LT** + presets (`1k / 10k / 100k / 1M`); `[+ Grant]` & `[− Drain]` (drain clamps to available purse `>= 0`; routes seamlessly through player or NPC/sect ledger buckets so world spirit stones stay conserved). | `grant_stones` / `drain_stones` | Wood/Brass |
| **1. Sculpt** | **Items & Artifacts** | Searchable catalog picker + Qty (`1..20`, locked `1` for unique artifacts) + `"Override 64-item cap"` checkbox. **Before/After preview** shows resulting slot count & unique status. **Unique Artifact Transfer Guard (`AC-OG-11`):** If already held/equipped/auctioned/escrowed elsewhere, prompts inline: *"[Artifact] is currently held by [A]. Transfer ownership to [B]?"* (`[Cancel]` default / `[Transfer Ownership]`). | `spawn_item` / `transfer_artifact` | Wood/Brass (**Transfer = Cinnabar** + Confirm) |
| **1. Sculpt** | **Cultivation & Realm** | `[Advance 1 Stage]`; Realm selector (`0 Luyện Khí`..`4 Hóa Thần`) + `[Force Breakthrough]` (**Before/After preview**: current realm/stage → new realm/stage + lifespan gain); searchable `Công Pháp` / `Đạo` Glimpse selector + `[Grant]`. | `advance_realm` / `grant_technique` | Wood/Brass |
| **1. Sculpt** | **Body, Lifespan & Traits** | `[Restore Vitality (100%)]`; Injury toggle (`Clear` / `Apply`); Lifespan delta **`-500..+2,000` years** (**Before/After preview**: `"Age 62 / 140 → Age 62 / 340"`, warning if negative delta ends life immediately); searchable trait picker + `[Add]` / `[Remove]`; **`[⚡ Strike with Heavenly Tribulation]`** (enabled on peak Kết Đan / Nguyên Anh; displays **Pre-Tribulation Survival Odds Preview Card** — estimated pass `%`, fatality risk `%`, realm target — before arming Confirm). | `restore_vitality`, `adjust_lifespan`, `edit_trait`, `trigger_tribulation` | Wood/Brass (**Tribulation & Lethal Lifespan = Cinnabar** + Confirm) |
| **2. Weave** | **Trigger Event / Arc** | Mode switch (`Event Template` / `Emergent Arc` — 8 families); Primary + optional Secondary Actor pickers with live eligibility badges (`✓ Eligible` / `✗ Reason`) and preview of expected opening beat; `[Trigger]`. | `trigger_event` / `trigger_arc` | Wood/Brass |
| **2. Weave** | **Manipulate Ties** | Actor A + Actor B pickers + Tie Kind (`friend`, `rival`, `feud`, `enmity`, `dao_lu`, `ket_nghia`, `master`, `disciple` — note: `master`/`disciple` maps to directed `su_do`, `feud`/`enmity` are directional from A → B, and `dao_lu` enforces age/vow/celibate-rank guards by default with an explicit labeled *"Override Vow/Rank Guard"* checkbox) + **Before/After preview** (`"Neutral → Blood Feud"`) + `[Strengthen]` `[Weaken]` `[Sever]`. | `edit_tie` | Wood/Brass (`Sever` = Confirm) |
| **2. Weave** | **Relocate NPC** | Target NPC + searchable place picker + **Before/After preview** (`"Thanh Vân Sơn → Bạch Ngọc Thành; cancels active transit"`) + `[Relocate]`. | `relocate_npc` | Wood/Brass |
| **2. Weave** | **Force Duel (Matchup & Odds Card)** | Fighter A + Fighter B pickers (rejects `A == B`, dead, or beast with reason) + side-by-side **Parchment Matchup & Win-Odds Preview Card** (`Realm`, `Rating`, **`Estimated Win %`**, **`Lethal Risk %`**, `Existing Tie`, `Wielded Relic`, + `[★ Watch Both]` checkbox) + toggle `Non-Lethal Spar` vs **`Fight to the Death (Lethal)`** + `[Launch Duel]` (commits outcome, triggers Sect Master succession if needed, opens `FightScreen` with `"Authoritative"` badge). | `force_duel` | Spar = Wood/Brass; **Lethal = Cinnabar** + Confirm |
| **2. Weave / 3. World** | **▸ Story Seeds (Collapsed Presets)** | Collapsed `FoldableContainer` offering 1-click xianxia compositions (*Shattered Alliance*, *Ancient Relic Awakening*, *Heavenly Tribulation Storm*, *Anoint an Underdog*, *Awaken Rival Prodigies*). Expanding previews exact targeted actors/sects and consequences, then arms Cancel-first Confirm before executing its composed `GodModeOps` sequence. | Composed `GodModeOps` | Wood/Brass (**Lethal/War seeds = Cinnabar** + Confirm) |
| **3. World** | **World Cycles & Crises** | Crisis selector (`Open Secret Realm`, `Beast Tide / Demonic Incursion`, `Grand Auction`, `Great Sect Tournament`, `Regional Market Shock`) + valid place/region picker + consequence preview + `[Trigger Crisis]`. | `trigger_world_cycle` | Wood/Brass (**Beast Tide/Incursion = Cinnabar** + Confirm) |
| **3. World** | **Land Spirit Qi** *(Divine Qi Blessing)* | Place picker + multiplier slider & numeric box strictly clamped **`0.25×..5.0×`** natural base; live **Before/After preview**: `"Base 1.20 × 3.00 → 3.60 (effective density with works: 4.10)"` + `[Reset to 1.0×]` (erases `place["qi_mult_divine"]` so `LandQi.effective_base_density()` restores the natural baseline and exact **`1.8`** settlement cap untouched) + `[Apply]`. **Settled-Place Cap Lift:** for the **451 settled places** (`village`, `town`, `city`, `market`, `sect_hall`), `LandQi.stacked_density()` lifts `settled_density_cap` to **`maxf(cap, d4_eff)`** whenever `qi_mult_divine > 1.0` so `5.0×` Divine Qi Blessings visibly empower settled places (reflected accurately in the live Before/After preview), while `[Reset to 1.0×]` restores the exact `1.8` settlement cap (plus any active Great Project cap lift). **DTO Read Boundary (`ADR-0006`):** UI place tooltips, land plates, and map overlays display the pre-computed **`dto["density"]`** projected by `GameQuery` (alongside optional `qi_mult_divine` badge metadata) without double-applying `qi_mult_divine`. | `shift_land_qi` (`divine_bless_qi`) | Wood/Brass |
| **3. World** | **Sect Geopolitics & Treasury** | Sect A + optional Sect B; **`[Declare Sect War]`** / `[End Sect War]`; Relation (`peace / pact / feud / war / truce`); Vassal Loyalty slider **`0..100`** (**Before/After preview**); **`[Force Vassal Rebellion]`**; **`[Force Sect Master Succession]`** (previews likely successor); Treasury Grant/Drain **`1..1,000,000` LT** (Before/After preview, ledger conserved). | `edit_sect_politics` / `edit_sect_treasury` | **War / Rebellion / Succession = Cinnabar** + Confirm |
| **4. Incarnate** | **Possess Cultivator (*Nhập Thể*)** | **Side-by-Side Host Comparison Card** (*"What You Inherit"*: Realm, Roots, Relics, Ties, Enemies, Active Arc, Active Wars, Travel State beside Current/Prior Host) + **`[⚡ Possess Cultivator]`** (disabled with explicit reason on dead, beast, archived stub, or while already embodied — must detach first; arms Cancel-first Confirm). Includes **`[Return to Previous Host]`** shortcut (enabled whenever a prior host is alive and unpossessed) and a compact **Possession History** list. | `possess_npc` / `detach_to_observer` | **Possess = Cinnabar** (Confirm); Detach = Wood/Brass |
| **5. Ripples** | **Intervention Log & Divine Ripples** | Chronological paginated log of every divine decree (`intervention_id`, date, summary, target link) + expandable **"What Happened Since"** tree tracing downstream events linked by `cause_ref` (arcs sparked, wars declared, duels fought, deaths caused), with clickable jump links to Biography & World Legends. | Read-only `GameQuery` | Read-only |

### 5.3 Contextual Sheet Controls (Injected Strictly in Observer / Sandbox Mode)

When `observer_mode == false` AND `sandbox_mode == false` (`MORTAL_PLAY`), **zero** Observer or God-Mode buttons exist anywhere in `CharacterWindow`, `SectWindow`, or `ProvinceWindow`. All contextual launchers below use **wood-and-brass styling (NEVER cinnabar)** — cinnabar appears only on the final irreversible confirmation button inside the Drawer or modal. **In-Flight Busy Guard (`ADR-0006`):** All Watch / Star / Pin toggles (`observer_set_watch`, `observer_pin_replay` — every `## Action.` button across sheets, Watchlist, Arc Board, and Replay controls) set **`BaseButton.disabled = true`** with the disabled-hover tooltip `"Finishing current season…"` (dimmed look, no rim per Art Bible §7.12) while `TurnController.resolving == true` until `BackgroundCall.finish()`, matching the God-Mode Drawer zero-queue rule (never queued).

| Host Window | Injection Anchor | Controls Added (only when `observer_mode == true` or `sandbox_mode == true`) | Behavior |
|---|---|---|---|
| **`CharacterWindow`** (`design/ux/character-sheet.md`, `person.md`) | `C5` Action Bar (compact wood/brass group on right side of NPC bar) | `[★ Watch / Unwatch]` · `[✦ Intervene]` · `[⚡ Possess]` *(wood/brass launchers; `[⚡ Possess]` disabled on dead/beast/archived/already-embodied)* | `Watch` calls `observer_set_watch("npc", pid, !watched)` (read-only safe, zero sandbox taint). `Intervene` opens Drawer Tab 1 pre-targeted to `pid` (gating via Modal 1.3 if `sandbox_mode == false`). `Possess` opens Drawer Tab 4 Host Comparison for `pid`. |
| **`SectWindow`** (`design/ux/sect-window.md`) | `S5` Action Bar (right side) | `[★ Watch Sect / Unwatch]` · `[✦ Intervene]` | `Watch Sect` calls `observer_set_watch("sect", sid, !watched)` (read-only safe). `Intervene` opens Drawer Tab 3 (*World & Sects*) pre-targeted to `sid`. |
| **`ProvinceWindow`** (`design/ux/province-panel.md`) | `P2` Sticky Header / Action Strip | `[✦ Weave / Qi]` *(wood/brass launcher)* + **`P3 Places` `Incoming Travelers (N)` readout** | `Weave / Qi` opens Drawer Tab 3 pre-targeted to `province_id` / primary `place_id` (auto-folding Works Wing `< 1600 px` to guarantee `>= 440 px` map corridor). `Incoming Travelers (N)` shows approaching cultivators & ETAs via `GameQuery.incoming_travelers(s, place_id)`. |

---

## Surface 6: Upgraded `CharacterWindow` Biography & Lineage Tab

Extends `design/ux/character-sheet.md` and `design/ux/person.md` by replacing the legacy 5-event / 3-tie display cap with an unrestricted, paginated **Biography** tab backed by `GameQuery.biography(s, pid, opts)`.

### 6.1 Tab Placement & Backward Ergonomics
- **Tab Order:**
  - *NPC Sheet (Mortal Play, 6 tabs):* `Interact` · `Overview` · **`Biography`** · `Combat` · `Equipment` · `Fate & life`. (`Interact` keeps a 3-line summary preview + **`"Full Biography →"`** jump link.)
  - *NPC Sheet (Detached Observer Mode, `player == null`, 5 tabs):* **`Biography`** opens **first by default** (mortal `Interact` tab omitted when detached).
  - *Player Sheet (5 tabs):* `Overview` · **`Biography`** · `Combat` · `Equipment` · `Fate & life`.

### 6.2 Wireframe (`Biography` Tab inside `CharacterWindow`)

```text
+-------------------------------------------------------------------+
| [FALLEN EPITAPH — shown for deceased legends only]                |
|  † Lâm Phong · Lived 184 Years · Peak: Nguyên Anh 3 (Thanh Vân)   |
|  Slain by Huyết Đao Ma at Vạn Kiếm Cốc · Relics: Thanh Long Kiếm  |
+-------------------------------------------------------------------+
| CURRENT AMBITION & ROUTE (Parchment Inset)                        |
|  Goal: Explore Open Secret Realm (Cổ Kiếm Bí Cảnh)  [Prominent ★] |
|  Arc:  Prodigy Rivalry — Stage 2/4: Breakthrough Race [★ Watch]   |
|  Route: Thanh Vân Sơn ──▶ Cổ Kiếm Bí Cảnh (2 Seasons)   [⌖ Follow]|
+-------------------------------------------------------------------+
| TIES & LINEAGE (14 total · zero 3-tie cap)   [▾ 2-Gen Lineage Tree]|
|  Lineage Tree:  Master: Trần Vân  ──▶  [Lâm Phong]  ──▶ Mộc Thanh |
|                 Mother: Tô Uyển †                  └──▶ Lâm Chi   |
|  Bonds & Rivals: [♥ Dao Companion] Liễu Mộ Tuyết · [⚔ Rival] Hàn  |
|                  [☠ Feud] Hắc Sát † · [✦ Friend] Bạch Linh        |
+-------------------------------------------------------------------+
| LIFE BIOGRAPHY (42 events · Snapshot: Hạ Y1214)  [↑ 3 new entries]|  Pinned Scroll Pill!
|  [All (42)] [Breakthroughs (7)] [Combats (9)] [Bonds & Arcs (12)] |
|  [Travels (11)] [✦ Divine (3)]  (Divine pill shown only if > 0)   |
|-------------------------------------------------------------------|
|  ── CHAPTER III: CORE FORMATION YEARS (Y1208–Y1214) ────────────  |  Realm/Rank Chapter Divider
|  Y1214 Hạ   [⚔ Combat]  Defeated Hàn Lệ at Bạch Ngọc  [Spectate]  |
|             ↳ ✦ caused by your hand (Decree #4) · [Why?]          |  Divine Ripple & Causal Link
|  Y1214 Xuân [✦ Divine]  Blessed with 10,000 LT by Thiên Đạo       |
|  Y1213 Đông [✈ Travel]  Departed Thanh Vân Sơn for Bạch Ngọc Thành|
|  ── CHAPTER II: FOUNDATION YEARS (Y1194–Y1207) ─────────────────  |
|  Y1207 Thu  [▲ Realm]   Broke through to Kết Đan 1                |
|-------------------------------------------------------------------|
|  [◀ Prev]              Page 1 of 2 (1–25 of 42)          [Next ▶] |
+-------------------------------------------------------------------+
```

### 6.3 Visibility Gate, Chapters, Causal Navigation & Pinned Reading Position
- **Current Ambition & Route Visibility Gate (`assets/data/ui_hud.json`, Contract §3):**
  - **`observer_mode == true` (Omniscient):** Always displays prominence badge (*Prominent / Notable / Ordinary*), current ambition, active emergent arc (`[★ Watch Arc]`), and live route (`Origin → Dest`, localized season ETA via `loc.tn()`, `[⌖ Follow]` / `[Locate]`).
  - **`observer_mode == false` (Mortal Play — Strict Rapport/Rumour Gate):** Reveals ambition & destination **ONLY** when **`attitude >= ambition_reveal_attitude` (`30`, `Friendly` band in `assets/data/ui_hud.json`)** OR stored **`knowledge.rumour_seen[pid]`** is fresh within `rumour_window_seasons = 8` (or on the player's own sheet). **Mortal Outliner pins NEVER unlock hidden ambitions.** Otherwise displays a veiled parchment inset: `"Ambition & travel plans unknown — build Friendly rapport or ask rumours."`
- **Biography Chapters, Fallen Epitaph & 2-Gen Lineage Tree:**
  - Events group automatically under parchment **Chapter Dividers** keyed by realm breakthroughs and sect-rank elevations (*Youth*, *Qi Refining*, *Foundation Years*, *Core Formation Years*, *Elder Tenure*, *Fallen*).
  - Deceased legends lead with a solemn **Fallen Epitaph** bar (*Lifespan · Peak Realm · Cause of Death · Killer Link · Relics Held*).
  - Collapsible **2-Gen Lineage Tree** renders Parents/Masters → Subject → Children/Disciples as clickable ink-links (keyboard-accessible row list).
- **"Why Did This Happen?" Causal Breadcrumbs & Divine Ripples:**
  - Pivotal events (duels, deaths, wars, betrayals, relic transfers) carry a compact **`[Why?]`** causal link tracing back to their recorded `cause_ref` (and **`✦ caused by your hand`** linking to Drawer Tab 5 *Ripples* when originating from a divine decree). Clicking pushes a full `WindowHost` history step preserving tab, filter, search text, scroll offset, selection, and keyboard focus on Back (`Alt+←`). Missing causes label honestly (*"Origin lost to history"*).
- **Pinned Reading Position During Fast-Forward (Zero Moving Rows):**
  - While the Observer Clock runs (`1×`/`4×`/`10×`), an open `Biography`, `WorldLegendsWindow`, or `NewsWindow` holds its scroll position anchored by the top visible `event_id` and increments a parchment pill **`[↑ N new entries]`** (click to refresh & jump to top). Snapshot date and ranking freshness render visibly in text and AccessKit.
- **Caching & Pagination (`ADR-0006` D2/D3):** `GameQuery.biography(s, pid, opts)` caches bounded slices keyed by `(state_revision, mode, subject, filter, page, page_size, locale)` completing in **`< 33 ms`**.
- **Inline `[Spectate]` & Archived Stubs:** Buffered duels (`<= 32` ring + `<= 8` pinned) display `[Spectate]` (with spoiler-safe option respected); dead/archived Tier-2 strangers render cleanly (`"Life record archived"`) with zero dead buttons.

---

## Surface 7: World Legends (*Thiên Hạ Sử Ký*) Window & `MapView` Traveler Overlay

### 7.1 World Legends (*Thiên Hạ Sử Ký*) Window (`Z6`, `62%` Width; Clamps/Swaps `< 1600 px` w/ Drawer)

A parchment chronicle book framed in carved rosewood & brass (`WindowHost` `kind: "legends"`, `history_max = 20`). Accessible in both Observer Mode and Mortal Play via Z1 `[📜 Legends]` (`OC5`), Z2 `[Lg]`, **`L`** hotkey, or `NewsWindow` header.

```text
+-----------------------------------------------------------------------------+
| < >  WORLD LEGENDS — THIÊN HẠ SỬ KÝ  (Snapshot: Hạ Y1214)  [↑ 4 new]   [×]  |  L1 Frame
|  [I. Era Timeline] [II. Wars & Treaties] [III. Sect Dynasties]              |  5 Brass Tabs
|  [IV. Artifacts]   [V. Live Dramas (68)]                                    |  (HFlow wraps)
|-----------------------------------------------------------------------------|
|  CENTURY SPARKLINE: Y0 ──|──||─|───||── Y1200 ──|||─|── Y1250 (click jump)  |  Tab I Density Strip
|  [🔍 Search names, places, wars, relics…          ] [Era: All ▾] [Filter ▾] |  L2 Search & Jump
|-----------------------------------------------------------------------------|
|  Y1214 Hạ   [⚑ War]    First Northern Schism began (Thanh Vân vs Hắc) [Why?]|  L3 Body (Scroll)
|  Y1214 Xuân [✦ Divine] Spirit Qi surged ×3.0 at Thanh Vân Sơn (Decree #2)   |
|  Y1200 Xuân [❖ Era]    The Age of Ten Thousand Daos began                   |
|  Y0982 Thu  [◈ Relic]  Thanh Long Kiếm forged by Kiếm Tông Founder          |
|-----------------------------------------------------------------------------|
|  [◀ Prev]                Page 1 of 42 (1–30 of 1,248)              [Next ▶] |  L4 Pagination Bar
+-----------------------------------------------------------------------------+
```

| Chapter Tab | Data Source (`GameQuery.world_ledgers(s, tab, opts)`) | Key Controls, Honest Seeding & Special Features | Clickable Ink-Links & Empty State |
|---|---|---|---|
| **I. Era Timeline (`Y0–present`)** | Unified `world_history.json` (merged once by source ID) + live `w_world_ledgers.eras` (from Year 1200 Spring onward, incl. `divine: true` entries with `[✦ Thiên Đạo]` gilt seal & ripple links) | `LineEdit` search (`TextNorm.fold()`), **Interactive Century Density Sparkline** (brass/ink tick-marks showing clusters of wars, Hóa Thần ascensions, and divine acts; click jumps pagination directly to that era), **Era Jump** dropdown sourced from a data-driven **`era_boundaries`** array in `assets/data/observer_mode.json` (authoring the pre-1200 historical year spans and merging live Y1200+ eras from `world:w_living_eras` / `WorldTicker._tick_living_era_chronicle()` / `ScriptedWorldEvents` / `WorldLedgers.eras`), Category filter (`All / Eras / Wars / Ascensions / Sects / Relics / Divine`), 30 rows/page, Pinned Reading Position. | Person → `CharacterWindow` (`Biography`); Sect → `SectWindow`; Place → Map glide/snap + `ProvinceWindow`; Relic → Tab IV; `[Why?]` → causal breadcrumb. Empty: `"No chronicles match your filter."` |
| **II. Wars & Treaties** | `w_world_ledgers.wars` (updated by `SectPolitics` with treaty transitions & commander links) | Sortable table (`Years ↕`, `War Name`, `Sides`, `Outcome / Treaty`, `Casualties ↕`, `Places Flipped ↕`) + expandable inline detail drawer (battles, commanders, flipped places) + **`[Map Time-Lapse Scrubber]`** button launching a read-only continent border-replay slider over `w_world_ledgers.wars.transferred_places` (`Y1200 → Present`, Play/Pause/Scrub, zero simulation mutation!). | Attacker/Defender → `SectWindow`; Commander → `CharacterWindow`; Place → Map glide + `ProvinceWindow`. Empty: `"No sect wars recorded yet."` |
| **III. Sect Dynasties** | `w_world_ledgers.dynasties` (seeded honestly from authored `world_history.json` headship records + live successions) | Split 2-column layout (stacks `< 1400 px`): Left searchable Sect list (`Active` + `[Fallen]`); Right chronological vertical **Succession Lineage** (`#1..#N`: portrait / painted rank badge, Leader link, `Y_start–Y_end`, reign duration, `end_reason` pill). **Honest Y1200 Seeding Copy:** Whenever historical records between Founder and Y1200 are unrecorded, renders a clean italic archival row **`"— Earlier lineage lost to history —"`** (never blank gaps). | Leader → `CharacterWindow`; Sect Header → `SectWindow`. Empty fallback: `"Founding lineage unavailable."` |
| **IV. Artifact Provenance** | `w_world_ledgers.artifacts` (`<= 32` entries/item: origin `forged` + latest `31` transfers, ordered by immutable event sequence) | Split 2-column layout (stacks `< 1400 px`): Left searchable Relic list (rarity word + Art Bible §4 colour); Right Relic Card with **Current Wielder / Location** + `[Locate]` + vertical ownership timeline (`Year · Kind · Person · Place`). **Honest Seeding & Elision Copy:** Shows `"— Earlier provenance unrecorded —"` for Y1200 gaps and `"(N earlier transfers archived)"` when `> 32`. | Wielder/Past Owner → `CharacterWindow`; Location → Map glide + `ProvinceWindow`. Empty: `"No legendary artifacts recorded."` |
| **V. Live Dramas (Arc Board)** | `GameQuery.active_arcs(s, opts)` (`w_npc_arcs`, live `60–80` arcs; visibility-filtered in Mortal Play) | Filterable by **Family** (8 families) and **Stage** (`1..4`, `Climax Imminent`), searchable via `TextNorm.fold()`; each card shows participants, location, stage progress, **`[★ Watch Arc]`** (first-class watched target, cap `16`), and **`[★ Watch All Leads]`**. | Participants → `CharacterWindow` (`Biography`); Place → Map glide + `ProvinceWindow`. Empty: `"No active dramas match your filter."` |

**`NewsWindow` Divine-Intervention Integration:**
- `"divine_intervention"` (`divine: true`) entries appear inline in `NewsWindow` carrying a compact gilt seal **`[✦ Thiên Đạo]`** (`#5E4316` gilt on parchment `5.5:1`) + ripple link, AND `NewsWindow` shows a conditional **`[✦ Divine]`** filter pill **strictly when `sandbox_mode == true`** (zero extra UI chrome in non-sandbox mortal play).

### 7.2 `MapView` (`alive_layer.gd`) Traveler Overlay & `ProvincePanel` Convergence Readout

- **Z4 Map Control Toggle:** Compact cycle/dropdown button beside `Borders` in `Z4`: **`Travelers: Off / Watched / Arc Leads / Elites`** persisted per play mode via `save["frontend"].map_traveler_filter` (`Dictionary` `{mortal, observer}`, defaults `{mortal: "off", observer: "watched"}`).
- **Strict Anti-Clutter & Visibility Filtering (`#51` Visual Requirements):** Queries `GameQuery.active_travelers(s, filter)` — **never** renders all 5,000 cultivators, and applies the **same mortal visibility predicate** (`Friendly >= 30` or fresh `knowledge.rumour_seen`) before emitting routes/endpoints/tooltips in Mortal Play so hidden destinations never leak:
  - `off`: Draws zero traveler markers or trails.
  - `watched`: Active travelers in `watchlist_npcs` (Observer, `<= 32`) or visible `outliner_pins` (Mortal, `<= 12`).
  - `arc_leads`: Active travelers headlining a live `w_npc_arcs` stage (`<= 40` capped in-transit leads; Observer / known arcs only).
  - `elites`: Active travelers who are **Hóa Thần (`realm 4`) or Sect Masters (`tong_chu`)** (aligned cleanly with `#51`, bounded cap `<= 40`).
- **Art Bible §3 Shape Language, `>= 32×32 px` Hit Areas & Cluster Picker Popover:**
  - **Traveler Badge:** Drawn as a dark carved disc (`#1E2227`, `18–24` layout px visible diameter) wrapped in a **`1–1.5 px` iron-gall ink (`#2B2118`) outer contour**, with antique brass (`#C9A25A`) kept strictly as an **inner ring inset against `#1E2227`** (or gilt `#5E4316` on far paper zoom) so `#C9A25A` brass never sits directly against `#E3D4AE` parchment (Art Bible §4, guaranteeing `>= 3:1` non-text contrast over both parchment and painted relief), holding a painted archetype icon and a painted `128×128` RGBA category pip (`assets/icons/ui/badge_watch_star.png` Watched, `medal_observer_elite.png` Hóa Thần / Sect Master, `seal_thien_dao.png` Arc Lead — never raw Unicode glyphs per Art Bible §7.17), wrapped inside an invisible **`>= 32 × 32` layout px hit area** (`>= 24 × 24` screen px at `75%` `UiScale`).
  - **Accessible Cluster Picker Popover:** Overlapping travelers at a shared waypoint/midpoint cluster into a single disc with a tabular count badge (`"×3"`). Clicking or pressing `Enter` / Gamepad `A` on a cluster opens a keyboard- & gamepad-navigable **Cluster Picker Popover** (`Up/Down` + `Enter` / `D-Pad` + `A` / `Esc` close) listing every member's name, realm, and destination so players can inspect or Follow any individual traveler cleanly.
  - **Godot 4.7 Widened Dashed-Ink Travel Trails:** Uses a **`3.0 px` dark ink core (`#2B2118`) over a `5.0 px` soft parchment halo (`#E3D4AE` at `70%` alpha)** with explicit dash segments (`10 px` dash / `6 px` gap) and destination arrowhead, compensating for Godot 4.7's thinner non-antialiased `CanvasItem` lines.
- **Interaction & Reduced Motion:**
  - Hover / `Q` / `F2` / Gamepad `Y`: `TooltipLayer` card showing Name, Realm, Ambition (visibility-gated in Mortal Play), Origin → Destination, and localized ETA (`"2 Seasons"`).
  - Click / `Enter` / `A`: Opens `CharacterWindow` (`Biography` in Observer Mode; `Interact` in Mortal Play).
  - **`reduced_motion == true` (or OS `== 1`):** Trails render 100% statically; discs snap cleanly without slide interpolation.
- **`ProvincePanel` Convergence Readout (`design/ux/province-panel.md`):** In Observer Mode, `ProvinceWindow` `P3 Places` displays a collapsible **`Incoming Travelers (N)`** list (`GameQuery.incoming_travelers(s, place_id)`) showing approaching cultivators and localized ETAs (`"3 cultivators converging — ETA 1–2 Seasons"`).

---

## Section 8: Accessibility, Localization (`ADR-0010`), Godot 4.7 Dual-Focus & Verification Matrix

### 8.1 Accessibility Compliance (`design/accessibility-requirements.md` — Standard + Reduced Motion + AccessKit)

| Requirement | Concrete Contract Across All 7 Surfaces |
|---|---|
| **Typography & `UiScale`** | Follows Art Bible §7.11 recommended type scale (`11–28 px` at `100%` scale — body `14–16 px`, secondary/tooltip `14 px`, micro-badges `11–13 px`) paired with `75%–150%` `UiScale` (capped so effective layout never drops below `1280×720`) and automatic scaling above `1080p`. Zero horizontal scroll (`SCROLL_MODE_SHOW_NEVER`); every hit target (including `MapView` Traveler discs) is **`>= 32 × 32` layout px** (`>= 24 × 24` screen px at `75%`). |
| **Contrast Ratios & Unified Focus Rings (Art Bible §4 & §7.12)** | Body text `>= 4.5:1`; icons, bars & focus rings `>= 3.0:1`. **Focus Rings (`design/art/art-bible.md:575`):** **Double ring: bone outside, ink inside — the same on wood and parchment** (bone `#E8D9B5` outer ring + iron-gall ink `#2B2118` inner ring on both rosewood `#2A1A12`–`#40291B` and parchment `#E3D4AE`–`#D8C7A0`). **Strict Bans (Art Bible §4):** Never brass `#C9A25A` text OR focus rims on parchment (`1.5:1` — use gilt `#5E4316` `5.5:1` or iron-gall ink `#2B2118` `10.0 / 9.4:1`); never dark cinnabar `#84191B` text on dark wood (`1.9:1` — use light cinnabar `#E88A78` `6.7 / 5.4:1` or bone `#E8D9B5` `12.0 / 9.7:1`); never wood-amber `#E0A040` on parchment (use parchment amber `#6E4600`); cinnabar commits (`#84191B`) always pair with bone `#E8D9B5` (`7.0:1`). |
| **Photosensitivity (Rolling Global Limiter)** | Single shared rolling flash & audio rate-limiter across all God-Mode commits and fast-forward auto-pauses enforces **`<= 2 flashes/s`** and **`>= 500 ms` minimum gap** (stricter than the Art Bible `3/s` ceiling, matching `#50` & Master Plan) between luminance ripples or chimes. Clock stepping (`4×`/`10×`) updates tabular numerals cleanly with zero flashing. |
| **Reduced Motion** | Checks both in-game toggle AND strict **`DisplayServer.accessibility_should_reduce_animation() == 1`** (never GDScript truthiness; **to verify (Story 2.3 probe)**). Drawer, Pause Banner, Auto-Dock pill, Recap, camera jumps, Follow-Cam, and tab switches snap in `0 ms`; divine ripples become a static `2 px` outline; `MapView` trails and Borders Time-Lapse frames render statically. |
| **Colourblind Mode (Protanopia + Deuteranopia)** | Every semantic state carries a mandatory non-colour backup via **painted `128×128` RGBA `assets/icons/ui/` icon (`badge_*` / `seal_*` / `medal_*`, Art Bible §7.17 & §8.7 — zero raw Unicode dingbats or emojis in UI chrome) + localized text** (plain-text labels restricted strictly to headless terminal output and AccessKit `accessibility_name`): speed controls (lit rim + bold text), `[Fallen]` (`badge_cat_death.png` + word), all 13 Auto-Pause & Biography categories (distinct painted `badge_cat_*` icons + words), Sandbox modal (`badge_verdict_no.png` / `badge_verdict_yes.png` + words), Artifact rarity (word + rim), Traveler discs (`badge_watch_star.png` / `medal_observer_elite.png` / `seal_thien_dao.png` pips), Watch priority (`badge_watch_star.png` vs `badge_watch_star_double.png`), and Before/After previews (signed directional arrows). |
| **AccessKit (`Godot 4.7.1`)** | Every icon-only button, speed toggle, Spotlight medallion, watch counter, and badge sets an explicit localized `accessibility_name`. `Control.accessibility_live` uses strictly **`AccessibilityServer.LIVE_POLITE`** (Pause Banner, Fast-Forward Recap, Watchlist full toast, divine commit reply strip, snapshot date & ranking freshness, pinned reading count, tab/page changes) and **`AccessibilityServer.LIVE_ASSERTIVE`** (Continue-Mode/Detach/Sandbox confirmation modals, pending-blocker refusals, invalid possession errors, failed jobs) — **never** removed `DisplayServer.AccessibilityLiveMode`. |
| **Godot 4.7 Dual-Focus & Input Hygiene** | Godot 4.6+ separates mouse/touch hover from keyboard/gamepad focus: all `ObserverClock` buttons, `FoldableContainer` headers, Pause Banner rows, Spotlight medallions, Cluster Picker rows, and Ledger tabs define distinct `hover` AND `focus` `StyleBox` overrides (Art Bible §7.12 double focus ring: bone `#E8D9B5` outside, iron-gall ink `#2B2118` inside — the same on wood and parchment) and are tested with simultaneous mouse hover on Control A + keyboard `Tab` focus on Control B. Input checks event classes / `InputEvent.DEVICE_ID_MOUSE` & `DEVICE_ID_KEYBOARD` — **never** `event.device == 0`. |

### 8.2 Localization (`ADR-0010`) & Text-Expansion Budget (`vi`, `en`, `en_PSEUDO +40%`)

- **100% Dependency-Injected `Loc` / `LocaleFormat`:** Every visible string, speed tooltip, modal warning, error reason, chronicle line, emergent arc beat, honest Y1200 archival notice, and AccessKit `accessibility_name` routes through `loc.t()`, `loc.tn()`, `loc.resolve_data()`, and `loc.fmt.*` — **zero** bare `tr()`, `tr_n()`, or hardcoded strings; bilingual authoring targets `assets/l10n/ui/en.po` and `vi.po`.
- **Vietnamese Double-Diacritic Line-Height:** Enforce `1.35 <= effective_line_height / px <= 1.55` across all Observer buttons, Pause Banner rows, Recap digests, Drawer `FoldableContainer` headers, Biography Chapter dividers, and Ledger tables.
- **Diacritic-Insensitive Search, Modifier Guard & IME Guard:** All search `LineEdit`s normalize via `TextNorm.fold()`; all bare Observer shortcuts (`Space`, `.`, `1`, `2`, `3`, `O`, `L`, `G`, `]`) strictly require **`not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed`** (protecting shipped `Ctrl+L` Load Game at `map_screen.gd:11248` and `Ctrl+S` Save) and suppress cleanly whenever **`InputGuards.is_text_input_active(get_viewport())`** is `true` (`DisplayServer.has_feature(DisplayServer.FEATURE_IME)`).

| Layout-Critical Element | EN Max Chars | VI Max Chars | `+40%` `en_PSEUDO` | Overflow / Compact Strategy |
|---|---:|---:|---:|---|
| Z1 Observer Clock labels (`Pause`, `+1`, `1×/4×/10×`, `Run Until`, `Watch`, `Legends`, `Thiên Đạo`, `Sandbox`) | 12 | 15 | 17 | Compacts cleanly to painted icon + counter (`794 px` of `1,228 px` usable `bar` @720p); `POSSESSED_SANDBOX` (`vw < 1360`) folds `_box_power`/`_box_renown` to `48 px` icon-only (`-128 px`) and folds `⛨` Sandbox seal + Sandbox actions into one `44 px` `✦` button (`+52 px`, totaling `~1,136–1,156 px <= 1,228 px` @720p) |
| Pause Banner / Recap row headline + `[Spectate]` `[Reveal]` | 68 | 82 | 95 | Headline wraps to 2 lines (`AUTOWRAP_WORD_SMART`); action buttons stay pinned right; auto-docks to `36 px` pill when Z6/Drawer active |
| God-Mode Drawer 5 tab headers (`Sculpt`, `Weave`, `World`, `Incarnate`, `Ripples`) | 10 | 13 | 15 | `HFlowContainer` wraps cleanly inside `340 px` drawer |
| `FoldableContainer` accordion titles & Before/After previews | 34 | 42 | 48 | Truncate-free 2-line wrap inside `340 px` drawer |
| `CharacterWindow` Biography filter pills & Chapter dividers | 18 | 22 | 26 | `HFlowContainer` wraps cleanly into 2 rows; Chapter dividers wrap cleanly with zero horizontal scroll |
| `WorldLegendsWindow` 5 chapter tabs & Century Sparkline | 20 | 24 | 28 | `HFlowContainer` wraps tabs cleanly; sparkline uses tabular `Y0..Y1200+` markers |

### 8.3 Retained Screenshot, Behavioral & `crawl_ui.gd` Verification Matrix (`AC-OG-18`, `AC-NA-16`)

All UI/Visual evidence screenshots are retained in **`production/qa/evidence/observer-and-chronicle/`** (with per-state filenames) and verified alongside automated GdUnit behavioral tests + `crawl_ui.gd` sweeps targeting **`0` layout / `0` text / `0` runtime / `0` orphan findings** across `MORTAL_PLAY`, `POST_DEATH_OBSERVER`, `OBSERVER_READONLY`, `OBSERVER_GOD`, and `POSSESSED_SANDBOX`.

| Shot / Gate ID | Surface & State Captured | Resolutions | Locales & Modes | Pass Gate |
|---|---|---|---|---|
| `obs-01-entry-modals` | New Game Observer card, Continue-mode *"Keep Watching World"* forfeit modal, Mid-Run Detach modal, & First-Use Sandbox modal (with `[Save a Copy First]`) | `1280×720`, `1920×1080` | `vi`, `en` | Zero clipping; cinnabar seal ONLY on final irreversible commits; `[Cancel]`/`[Return]` visibly focused; Art Bible §7.12 double focus ring (bone `#E8D9B5` outside, iron-gall ink `#2B2118` inside — the same on wood and parchment) |
| `obs-02-topbar-720p-arbitration` | `1280×720` combined stress states: (a) Observer Top-Bar compact (`794 px` of `1,228 px` usable `bar`), (b) `POSSESSED_SANDBOX` with `_box_power`/`_box_renown` folded to `48 px` icon-only (`vw < 1360`, recovering `128 px`) + single folded `44 px` `✦` menu (`~1,136–1,156 px <= 1,228 px`, `~72–92 px` free) + `52 px` 1-col slim `Z2` rail (`14` buttons at `32 px` H + `2 px` sep = `474 px`, `y = 88..562 px`, `34 px` clear above visible `Z5` at `y = 596..704 px`), (c) `Z6` (`<= 540 px` / tab-swap) + `340 px` God Drawer + `52 px` slim `Z2` rail + auto-docked `Z1a` resume pill anchored inside `[Z6_right + 8, right_dock_left - 8]` at `y = edge_margin (BAR_TOP) + top_bar_height + alert_row_gap` (`16 + 56 + 6 = 78 px`, pill `y = 78..114 px`; `x = 594..834 px` with Drawer open, and `<= 180 px` clear of `Z1` cartouche overhang or cartouche-cleared fallback `y = 90 px` / `90..126 px` matching `map_screen.gd:9074` with `Z6 = 794 px` and Drawer closed) | `1280×720` (`100%`), `1920×1080` (`100%`, `150%` `UiScale`) | `vi`, `en`, `en_PSEUDO` | **Automated rect-overlap assertion `== 0`** across `Z1`, `Z1` cartouche, `Z1a`, `Z2`, `Z3`, `Z4`, **`Z5`**, `Z6`, Drawer; live map corridor `>= 300 px`; painted `128×128` RGBA `assets/icons/ui/` icons (Art Bible §7.17); `G_tofu == 0` |
| `obs-03-pause-banner-spectate` | Non-blocking `Z1a` Season Pause Banner (`8` rows + `"+3 more"` + Spoiler-Safe `[Spectate]` `[Reveal]`) AND launched `FightScreen` with `"Authoritative"` vs `"Reenactment"` badge, Zero-Mutation banner, `[Skip to Result]`, and `[★ Pin Replay]` | `1280×720`, `1920×1080` | `vi`, `en` | Map live behind banner; auto-docks on Z6 click; Replay winner matches history; zero RNG/state mutation |
| `obs-04-god-drawer-contextual` | God-Mode `FoldableContainer` Drawer across all 5 tabs (`Sculpt`, `Weave`, `World`, `Incarnate`, `Ripples`), unique-artifact transfer confirm, and wood/brass contextual buttons on `CharacterWindow` / `SectWindow` / `ProvinceWindow` | `1280×720`, `1920×1080` | `vi`, `en`, `en_PSEUDO` | Zero cinnabar on launchers; clamps (`1..1,000,000`, `0.25×..5.0×`) visible; zero dev jargon in player copy |
| `obs-05-biography-lineage` | Upgraded `CharacterWindow` `Biography` tab (Realm/Rank Chapters, Fallen Epitaph, 2-Gen Lineage Tree, *"Why?"* breadcrumbs, `✦ caused by your hand` ripple, omniscient vs mortal `Friendly >= 30` veiled Ambition strip) | `1280×720`, `1920×1080` | `vi`, `en` | `> 5` events & `> 3` ties rendered; mortal veil holds at attitude `29`, reveals at `30` / fresh rumour |
| `obs-06-world-legends` | `WorldLegendsWindow` across all 5 tabs (*Era Timeline + Century Sparkline*, *Wars + Borders Time-Lapse Scrubber*, *Sect Dynasties w/ honest Y1200 archival row*, *Artifact Provenance*, *Live Dramas Arc Board*) | `1280×720`, `1920×1080` | `vi`, `en`, `en_PSEUDO` | 2-col split stacks cleanly `< 1400 px`; honest Y1200 copy present; `0` horiz. scroll |
| `obs-07-map-travelers-a11y` | `MapView` Traveler Overlay (`Watched / Arc Leads / Elites`) with `>= 32×32 px` hit targets, Cluster Picker Popover, widened 4.7 dashed-ink trails, `ProvincePanel` `Incoming Travelers (N)`, Reduced Motion & Red-Green Colourblind pass | `1280×720`, `1920×1080` | `vi`, `en`, `reduced_motion=true`, `colourblind=true` | Trails crisp over paper & relief; Cluster Picker keyboard/gamepad navigable; all Coblis backups readable |
| `obs-08-crawl-ui` | Automated `crawl_ui.gd` sweep covering all 7 surfaces across all 5 `session_mode` states (`MORTAL_PLAY`, `POST_DEATH_OBSERVER`, `OBSERVER_READONLY`, `OBSERVER_GOD`, `POSSESSED_SANDBOX`) | `1280×720`, `1920×1080` | `vi`, `en` | **`0` layout, `0` text, `0` runtime, `0` orphan findings** |
| `obs-09-spotlight-follow-and-arc-board` | `Z3` Spotlight Strip (`4` medallions + `[⌖ Follow]` active pill), Watchlist `Ones to Watch` empty-state starter cards, `Live Dramas` `[★ Watch Arc]` (`16` cap), `Memorials` (`64` cap), and `★`/`★★` star toggle + 3 Auto-Pause presets | `1280×720`, `1920×1080` | `vi`, `en` | Zero `Z3`/`Z4` overlap; `[Fallen]` rows never consume living `32`-slot Watchlist; Follow-Cam releases on pan |
| `obs-10-run-until-and-recap` | Observer Clock `⏭ Run Until…` target dropdown + armed target chip + Fast-Forward Recap (*"While You Watched…"*) top-10 digest + Pinned Reading Position (`[↑ N new entries]` pill) during fast-forward | `1280×720`, `1920×1080` | `vi`, `en`, `en_PSEUDO` | `40`-season safety cap halts cleanly; Biography/Legends scroll stays anchored by `event_id` while clock runs |
| `obs-11-god-preview-odds-ripples` | Live Before/After stat & ledger preview, Force Duel Matchup & Win-Odds Preview Card, Tribulation Odds Card, collapsed *Story Seeds* preset preview, Drawer Tab 5 *Ripples* log, and Tab 4 Possession Host Comparison + *Return to Previous Host* | `1280×720`, `1920×1080` | `vi`, `en` | Pre-commit deltas match post-commit state; rolling `divine_checkpoint_1..3` created before cinnabar commits |
| `obs-12-chronicle-chapters-timelapse` | Multi-century Biography Chapters + `"Why?"` causal traversal + `WindowHost` Back restoring scroll/focus + Borders Time-Lapse Scrubber replaying territory flips on continent map | `1280×720`, `1920×1080` | `vi`, `en`, `reduced_motion=true` | Causal Back restores exact tab/filter/scroll/focus; Time-Lapse performs zero `WorldDB` mutation |

---

## Acceptance Criteria

- [ ] `[GdUnit]` **Entry, Exit, Profile Isolation & Continue-Mode Settlement (`AC-OG-01..05`, `AC-OG-14..15`):** New Game Observer skips `PerkPickerOverlay` and starts paused at Y1200 Spring (`session_mode = OBSERVER_READONLY`, `playthrough_status = "observer"`, `sandbox_mode == false`); Continue-Mode Post-Death *"Keep Watching World"* shows the forfeit confirm modal, settles held estate/escrow with zero orphaned stones/items, and routes mortal death to `POST_DEATH_OBSERVER` (and `POSSESSED_SANDBOX` death via post-action `GameSession.finalize_sandbox_death()` into `OBSERVER_GOD`, clearing `life_over = false` and `player = null`); Mid-Run Detach and Possessed Detach block on any `pending_blocker().kind != "none"` and open the Watchlist Replacement Picker **before** calling `enter_observer_mode("detach", replace_pid)` / `detach_to_observer(replace_pid)` whenever `watchlist_npcs.size() >= 32` so `[Cancel]` aborts with zero state change; First-Use Sandbox modal defaults focus to `[Cancel]`, supports `[Save a Copy First]`, and irreversibly latches `sandbox_mode = true`; `CodexStore` and `Lives` writes are blocked in both `observer_mode == true` and `sandbox_mode == true`; direct host-to-host Possession is blocked until detached.
- [ ] `[GdUnit]` **1280×720 Layout Arbitration & Zero-Overlap Gate (`AC-OG-18`):** Automated layout-collision test at `1280×720` (`100%`) and `1920×1080` (`100%`, `150%`) asserts zero bounding-box overlaps across `Z1`, `Z1` cartouche, `Z1a`, `Z2`, `Z3`, `Z4`, **`Z5`**, `Z6`, and `340 px` God Drawer: `< 1600 px` Drawer open auto-collapses `Z2` (`107 px` 2-col compact rail for `8` Observer buttons / `14` `POSSESSED_SANDBOX` buttons) to a `<= 52 px` 1-col slim rail — in `POSSESSED_SANDBOX` (where `Z5` is visible at `y = 596..704 px`), shrinking the `14` window buttons to **`32 px` button height + `2 px` separation** (`14 × 32 + 13 × 2 = 474 px` → `y = 88..562 px`, leaving **`34 px` clear above `Z5`** while honoring the `>= 32×32 px` hit-target floor) — clamps `Z6 <= 540 px` (or activates tab-swap leaving `>= 300 px` map corridor), anchors `Z1a` at config-driven `y = edge_margin (BAR_TOP) + top_bar_height + alert_row_gap` (`16 + 56 + 6 = 78 px` from `assets/data/ui_hud.json` & `map_screen.gd:14557, 14567`, pill `y = 78..114 px`, `0 px` overlap vs `Z1` `16..72 px` and `Z6` `offset_top = 80`) and auto-docks `Z1a` to a `36 px` compact resume pill centered strictly inside the open live-map corridor `[Z6_right + 8, right_dock_left - 8]` (`<= 240 px` when corridor `< 360 px`, e.g. `x = 594..834 px`, `y = 78..114 px` with `Z6 = 540 px + Drawer + Z2 slim`, and `<= 180 px` clear of the `Z1` cartouche overhang or cartouche-cleared fallback `y = edge_margin + top_bar_height + cartouche_overhang + alert_row_gap = 90 px`, `y = 90..126 px`, matching `map_screen.gd:9074` with `Z6 = 794 px`, `Z2 = 107 px`, and Drawer closed — strictly `0 px` overlap), and in `POSSESSED_SANDBOX` at `< 1600×900` (`vw < 1360`), folds `_box_power` and `_box_renown` to icon-only `48 px` (`resource_box_icon_width`, recovering `2 × 64 = 128 px`) while folding the `⛨` Sandbox seal indicator and Sandbox actions into one `44 px` `✦` button (+ `8 px` gap = `+52 px`), totaling `~1,136–1,156 px <= 1,228 px` usable `bar` width (`~72–92 px` free margin in both EN and VI — zero overflow or clipping of `[≡]` or the Date Cartouche).
- [ ] `[GdUnit]` **Input, `Space` Pre-`ui_accept` Regression & Focus Hygiene (`AC-OG-06..07`, `AC-OG-25..26`, `ADR-0007`):** Pressing `Space` while keyboard focus sits on a `Button` (including any cinnabar God-Mode commit button), map, or `Z1` control intercepts in `_input()` (`get_viewport().set_input_as_handled()`) BEFORE `Control._gui_input()` processes `ui_accept`, latches Observer Pause within `<= 16 ms`, and **never** fires the destructive button; pressing `Space` while keyboard focus sits on a non-destructive toggle (`CheckBox`, `CheckButton`, or `FoldableContainer` header) passes through cleanly for standard WCAG keyboard/screen-reader toggling (and `Enter` toggle support across those controls is verified in the Story 2.3 Godot 4.7.1 API probe); Observer clock hotkeys (`Space`, `.`, `1`/`2`/`3`, `O`, `L`, `G`, `]`) strictly require `not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed` (backed by a GdUnit regression test verifying **`Ctrl+L` still opens `GameMenu("load")` in Observer Mode** rather than toggling `WorldLegendsWindow`) and remain active over non-modal `Z6` windows and the God-Mode Drawer (suppressing ONLY on `InputGuards.is_text_input_active(get_viewport())`, blocking modals, `GameMenu`, or `FightScreen`, plus `Space` pass-through on focused toggles), while `Enter` → `Step (+1)` is restricted strictly to when focus is on `OC2`, the map, or `null` with no `Z6` panel or God-Mode Drawer open (`.` stays always-available for single-stepping over `Z6`/Drawer); clicking any God-Mode/Possess commit or Watch/Star/Pin toggle (`## Action.`) while `TurnController.resolving == true` latches Pause (`<= 16 ms`) where applicable, sets per-button **`BaseButton.disabled = true`** + handler `if _busy: return` guards (never setting `Control.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED` on the Drawer root so hover and keyboard focus remain live), shows the inline Drawer header status banner (`"Finishing current season…"`), and displays the disabled-hover tooltip `"Finishing current season…"` (Art Bible §7.12) via `TooltipLayer._hit()` (`tooltip_layer.gd:429-432`) and `_input()` (`L360`) permitting pure static `String`/`Dictionary` tips (strictly never invoking `Callable` tips) while `busy.call() == true` until `BackgroundCall.finish()` (**zero queued mutating clicks**); `save["frontend"]` extends the shipped 4-key block to 8 keys (`observer_last_run_speed`, `observer_auto_pause` [13 canonical boolean trigger keys + `"preset"` & `"spoiler_safe_duels"`], `observer_drawer_open`, and `map_traveler_filter`) with typed load guards, and saves always load paused; in detached Observer Mode (`player == null`), `Home` (`KEY_HOME`) recenters the map camera on the currently followed/selected Spotlight or watched NPC and falls back to `_map.zoom_fit()` when none is selected; `RankingsWindow` relabels its `Change` column to **`Rank Δ`** (localized `ui.rankings.col_change_observer`, tooltip `"Change since last full rating batch (4 seasons)"`) when `observer_mode == true`.
- [ ] `[GdUnit]` **Watchlist, Memorials, Spotlight, Live Dramas & Auto-Pause (`AC-OG-08..09`, `AC-OG-25`):** Watchlist enforces `32` living NPCs / `8` Sects / `16` Watched Arcs independently of mortal `12`-pin Outliner; dead watched NPCs move to the `64`-slot `memorials` tab without eating living slots; `observer_watched` produces identical simulation hashes vs unwatched runs (non-perturbing read-only); `★` triggers toast/feed only while `★★` pauses; 3 presets (*Quiet / Story / Everything*) map cleanly to the canonical 13-key catalog; `⏭ Run Until…` respects the `40`-season safety cap; `>= 4`-season `4×`/`10×` runs open the top-10 Fast-Forward Recap; `11` same-season triggers coalesce into `8` priority-sorted rows + `"+3 more"` with spoiler-safe duel headlines; `[Spectate]` runs as `## Job.` `replay_spectator_fight`, matches recorded `winner_id` with pre-death builds, displays `"Authoritative"` vs `"Reenactment"` badge, `[Skip to Result]`, Zero-Mutation banner, and supports pinning up to `8` replays (`pinned_replays`).
- [ ] `[GdUnit]` **God-Mode Drawer, Previews, Checkpoints & Facade Hygiene (`AC-OG-10..13`, `AC-OG-19..24`, `AC-OG-26`, `ADR-0006`):** `ui_frontend_rule_test.gd` passes with `"WorldDB"` banned in `src/ui/`; Before/After previews, Force Duel Matchup/Odds, Tribulation Odds, Story Seeds, Ripples Log (`cause_ref`), and Host Comparison render without mutating state until confirmed; rolling `divine_checkpoint_1..3` saves before first sandbox & cinnabar commits; stone inputs clamp `1..1,000,000`, Qi clamps `0.25×..5.0×` (with `LandQi.stacked_density()` lifting `settled_density_cap` to `maxf(cap, d4_eff)` when `qi_mult_divine > 1.0` on settled places, `[Reset to 1.0×]` restoring the exact `1.8` settlement cap, and UI place tooltips/overlays displaying pre-computed `GameQuery` `dto["density"]` without double-applying `qi_mult_divine`), unique artifacts prompt transfer confirm; contextual controls stay absent (`0` nodes) in `MORTAL_PLAY`.
- [ ] `[GdUnit]` **Biography, World Legends, Visibility Gate & Traveler Overlay (`AC-OG-16`, `AC-NA-16`):** `GameQuery.biography()`, `world_ledgers()`, `active_arcs()`, `active_travelers()`, and `incoming_travelers()` return deep copies in `< 33 ms` without mutating `WorldDB` or `session.rng`; Biography renders Chapters, Fallen Epitaph, 2-Gen Lineage Tree, `[Why?]` causal breadcrumbs (restoring scroll/focus on Back), and Pinned Reading Position during fast-forward; mortal Ambition & Traveler endpoints stay veiled below `Friendly >= 30` (unless fresh `knowledge.rumour_seen` within `rumour_window_seasons = 8`); `WorldLegendsWindow` renders Century Sparkline, Borders Time-Lapse Scrubber (zero mutation), and honest Y1200 archival copy; `MapView` Traveler discs provide `>= 32×32` layout px hit areas, Cluster Picker Popover, and `>= 3.0 px` core + halo dashed-ink trails; `ProvinceWindow` displays `Incoming Travelers (N)` in Observer Mode.
- [ ] `[Screenshot + crawl_ui]` **Visual, Accessibility, L10n & Art Bible Gate (`AC-OG-18`, `AC-NA-16`):** All **12** Verification Matrix shots (`obs-01`..`obs-12`) retained in `production/qa/evidence/observer-and-chronicle/` at `1280×720` and `1920×1080` (`75%–150%` `UiScale`, `vi`, `en`, `en_PSEUDO +40%`, `reduced_motion`, `colourblind`) confirm Art Bible §7.12 double focus rings (`Double ring: bone outside, ink inside — the same on wood and parchment`, `#E8D9B5` / `#2B2118`), Art Bible §7.17 & §8.7 painted `128×128` RGBA `assets/icons/ui/` icons (`badge_*` / `seal_*` / `medal_*` — zero raw Unicode dingbats or emojis in UI chrome, and zero interim `PlaceholderArt` textures remaining), brass `#C9A25A` fittings/rims strictly on dark wood (never directly against `#E3D4AE` parchment; `Traveler Badge` wraps `#1E2227` with a `1–1.5 px` `#2B2118` outer contour and inset `#C9A25A` / far-zoom `#5E4316` gilt ring, `>= 3:1`), cinnabar `#84191B` strictly on final irreversible commits, `G_tofu == 0`, zero dev jargon in player copy, rolling `<= 2 flashes/s` (`>= 500 ms` min gap), dual-focus mouse+keyboard tests, `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE`, and `crawl_ui.gd` reporting **`0` findings**.

---

## Resolved Phase 0 Decisions

1. **`NewsWindow` Divine-Intervention Filter:** **Closed** — render `divine: true` entries inline with `[✦ Thiên Đạo]` gilt seal + ripple link, and expose the conditional `[✦ Divine]` filter pill strictly when `sandbox_mode == true`.
2. **Mortal-Mode Ambition/Travel Reveal Threshold:** **Closed** — aligned to **`Friendly >= 30`** (`assets/data/ui_hud.json`) OR fresh stored **`knowledge.rumour_seen[pid]`** (omniscient in Observer Mode; mortal Outliner pins stay presentation-only).
3. **Undo vs. Append-Only History:** **Closed** — World History remains strictly append-only (*A World That Remembers*); safe experimentation is provided via automatic rolling **`divine_checkpoint_1..3`** pre-op checkpoints + 1-click **`[⚑ Quick-Branch Save]`** + First-Use **`[Save a Copy First]`**.
4. **Searchable Pickers & Godot 4.7.1 API Probe:** **Closed** — standard `PopupPanel` + `LineEdit` (`TextNorm.fold()`) + virtualized `ItemList` is locked for deterministic `vi`/`en` diacritic folding; `FoldableContainer`, `Enter` toggle activation across `CheckBox` / `CheckButton` / `FoldableContainer`, per-button `BaseButton.disabled = true` + static-tip `TooltipLayer` busy pass-through (keeping hover/focus live with zero `mouse_behavior_recursive` root lock), Dual-focus styling, `AccessibilityServer.LIVE_*`, and `DisplayServer.accessibility_should_reduce_animation() == 1` are included in the Phase 2 (Story 2.3) Godot 4.7.1 API probe.
5. **Art Bible §4 Cinnabar Exception:** **Recorded** — cinnabar (`#84191B` + `#E8D9B5`) is strictly confined to final irreversible confirmation commits; all drawer launchers and contextual sheet buttons stay rosewood and brass.
