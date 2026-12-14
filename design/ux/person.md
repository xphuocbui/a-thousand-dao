# UX Spec: Person View (`CharacterWindow` — NPC Subject Mode & `Interact` Tab)

> **Status**: **Approved 2026-11-30** (independent Round 2 /ux-review: 0 blockers; synced to M0/M1/M2 decisions)
> **Screen / Flow Name**: `CharacterWindow` — NPC Subject Mode (`subject = person_id`; shared host with `design/ux/character-sheet.md`)
> **Author**: user + ux-designer
> **Last Updated**: 2026-12-14 (synced with `design/ux/observer-and-chronicle.md` Surfaces 5.3 & 6 and `design/ux/character-sheet.md`: added paginated `Biography` tab, detached Observer Mode default tab & omitted `Interact`, mortal `Friendly >= 30` / `knowledge.rumour_seen` Ambition visibility gate, contextual wood/brass Observer/Sandbox `C5` controls)
> **Journey Phase(s)**: Unknown (no `design/player-journey.md`; tracked in Open Questions)
> **Platform Target**: PC (Windows); keyboard and mouse primary, gamepad Partial, touch None (`design/ux/hud.md` Platform Adaptation, `design/accessibility-requirements.md`)
> **Accessibility Tier**: Standard + Reduced Motion + Menu/Panel Screen-Reader (AccessKit) + Tooltip Timing (`design/accessibility-requirements.md`)
> **Template**: UX Spec
> **Related GDDs**: `design/gdd/npc-interaction-dialogue.md`, `design/gdd/npc-relationships.md`, `design/gdd/npc-traits.md` (v2 catalogue), `design/gdd/character-stats.md`, `design/gdd/canh-gioi.md`, `design/gdd/cong-phap.md`, `design/gdd/power-rankings.md`, `design/gdd/artifact-refining.md` (`W4` look-only `Khí Đạo`, Natal Treasure), `design/gdd/market.md` (`BarterWindow`), `design/gdd/observer-god-mode.md` (`#50`), `design/gdd/npc-agency-and-arcs.md` (`#51`), `design/gdd/localization.md` (`+40%` / `en_PSEUDO` / IME)
> **Related ADRs**: `ADR-0003` (Fight-based Power Ratings), `ADR-0005` (`TooltipLayer` & `EscRouter`), `ADR-0006` (`GameSession` Facade & `BackgroundCall`), `ADR-0007` (`"frontend"` Save Block & Outliner Pins), `ADR-0010` (Localization Architecture, `TextNorm`, IME, AccessKit), `ADR-0013` (`StatSheet` & Structured `Breakdown`), `ADR-0014` (Living World Tick, Sparse Ties, Lazy Natal, S11 Compaction), `ADR-0017` (Observer Mode, Sandbox Interventions & Tiered NPC Agency)
> **Related UX Specs**: `design/ux/character-sheet.md` (shared host), `design/ux/observer-and-chronicle.md` (Surfaces 5.3 & 6), `design/ux/hud.md`, `design/ux/interaction-patterns.md`, `design/ux/market-window.md` (`BarterWindow`), `design/ux/refining-window.md` (`W4` `Khí Đạo`), `design/ux/relationships-page.md`, `design/ux/wiki.md`, `design/accessibility-requirements.md`
> **Scope**: `CharacterWindow` when inspecting any non-player person (`subject = person_id`) — specifically the **NPC-exclusive `Interact` tab** (default first tab in Mortal Play / `POSSESSED_SANDBOX`; omitted in detached Observer Mode where `Biography` opens first), the **NPC `C5` action bar** (`[Pin / Unpin]`, `[Relations]`, `[Practice fight]`, `[Travel there]`, plus contextual Observer/Sandbox `[★ Watch / Unwatch]`, `[✦ Intervene]`, `[⚡ Possess]`), the **unrestricted paginated `Biography` tab**, and the **look-only rules** applied across the shared `Overview`, `Biography`, `Combat`, `Equipment`, and `Fate & life` tabs (6 tabs in Mortal Play / `POSSESSED_SANDBOX`; 5 tabs in detached Observer Mode; user decision 2026-11-24: one shared `CharacterWindow` for both player and NPCs rather than a separate `1/3`-width standalone window). The known list, `BarterWindow` (`design/ux/market-window.md`), and `RelationshipsWindow` (`design/ux/relationships-page.md`) have their own specs and link directly from here.

---

## Purpose & Player Need

**The player arrives at an NPC's `CharacterWindow` wanting to** recognize who this person is, understand them as a cultivator and individual, see what they think of the player, and act with zero surprise refusals.

It serves four needs:

1. **Recognition.** Who is this: portrait, name, realm and stage, sect and rank, power rating (`~` when provisional/stale, `—` when unrated), and attitude to the player as a word, signed number, icon, and colour (`design/gdd/npc-interaction-dialogue.md`, Visual/Audio).
2. **Understanding.** Who they are as a cultivator — the player's top information priority (user decision 2026-11-22): **realm and stage, power rating, linh căn (elements and purities), stats, công pháp (main method, second technique, arts), equipped gear (including high-realm lazy Natal Treasure status), read-only `Khí Đạo` craft mastery, sect and rank** — followed by their character: **traits** (displayed as `40 px` painted medallions with full tooltip detail) and **ties** (master, đạo lữ, blood feud, debts). **The player always sees all of it** (user decision 2026-11-22): nothing is hidden by distance or acquaintance.
3. **Action with no surprise refusals.** Every verb on the `Interact` tab shows `✓ will accept` or `✗ won't accept` before selection, with plain-word score reasons, actionable levers, and decline consequences (`npc-interaction-dialogue.md`, Game Feel; `interaction-patterns.md` `Will / won't badge`).
4. **Memory.** What has passed between them: sparse ties (`ADR-0014`), favours owed, loans, inherited feuds, and recent history so a lender who arrives or a spared rival who greets differently is visibly explained on screen.

**Without it:** the 5,000+ cultivator world is a list of names, refusals feel arbitrary, and the data-driven NPC traits catalogue (`design/gdd/npc-traits.md` v2 — personality, calling, fate, and gained trait groups in `assets/data/traits.json`) has no living face. This view is the sole place where social, favour, conflict, and bond verbs execute and where NPC `Trade` launches `BarterWindow`.

---

## Player Context on Arrival

**When the player first meets this view:** a few seasons into a life, when they click a people bubble at a settlement, a highlighted person name in a news line or summary, an entry in a sect roster / market / quest window, or an outliner pin. It is one of the most-visited windows in the game.

**What they were just doing:**
- on the map at a place with a people bubble (*who is here?*);
- reading a name in a season summary, chronicle line, or nested tooltip (*who is that?*);
- browsing another panel such as `SectWindow`, `RelationshipsWindow`, `RankingsWindow`, `MarketWindow`, or a quest giver (*tell me more about this person*);
- clicking an outliner pin (*where are they now and what will they accept?*).

**What they arrive with:** the full NPC sheet immediately, regardless of distance or acquaintance, opening directly onto the **`Interact`** tab in Mortal Play / `POSSESSED_SANDBOX` (`Who they are`, `Ties`, `Recent history` + `"Full Biography →"`, `Verbs`) with the remaining tabs (`Overview`, `Biography`, `Combat`, `Equipment`, `Fate & life`) one step away — or directly onto the **`Biography`** tab in detached Observer Mode (`5` tabs, `Interact` omitted).

**Emotional state to assume:** curious and unhurried (turn-based; talk is free; nothing ticks while the panel is open), or cautious when negotiating a costly favour, gift, barter, or conflict with a stronger cultivator or rival.

**Voluntary or sent:** always voluntary; nothing opens an NPC sheet unprompted. During any active `GameSession.pending_blocker()` (`life_over → perk_pick → event → mercy`), it opens in **Look-only lock** (`interaction-patterns.md` `Look-only lock`): everything readable, every mutating verb locked with `GameWindow.lock_badge()` (`16 px`) and reason.

**Journey phase:** unknown (no `design/player-journey.md`; tracked in Open Questions).

---

## Navigation Position

- **Location**: **Map screen → Z6 `WindowHost` → `CharacterWindow` (NPC Subject Mode, `subject = person_id`)**.
- **Panel footprint (`ui_windows.json` `widths.character = 0.62`)**: occupies **`62%` of layout width** (`794 px` at `1280 × 720`, `1,190 px` at `1920 × 1080`) on the left while the map stays live on the right; only one Z6 panel is open at a time (`Side panel with history`).
- **Tab structure (NPC mode)**: **`6` tabs in Mortal Play / `POSSESSED_SANDBOX`**: **`Interact`** (default first tab), **`Overview`** (look-only), **`Biography`** (unrestricted paginated Biography & Lineage, Chapters, Fallen Epitaph, 2-Gen Lineage Tree, Ambition/Route strip gated strictly to `Friendly >= 30` per `assets/data/ui_hud.json` or fresh stored `knowledge.rumour_seen[pid]` — mortal Outliner pins stay presentation-only; see `design/ux/observer-and-chronicle.md` Surface 6), **`Combat`** (look-only), **`Equipment`** (look-only: Đạo Đồ, Gear with lazy Natal badge, read-only Crafts / `Khí Đạo`), **`Fate & life`** (look-only). In **Detached Observer Mode (`player == null`)**, mortal `Interact` is omitted (`5` tabs total) and **`Biography`** opens first by default with full omniscient Ambition/Route visibility. Reopening the same NPC preserves the active tab; switching to a different NPC resets to the mode default (`Interact` or `Biography`).
- **Context-dependent & browser history**: no dedicated top-level key opens "a person"; every person link replaces the current Z6 panel and pushes one step onto `WindowHost` history (`history_max = 20`; `Alt+← / Alt+→`, mouse `4 / 5`, frame `<` / `>` buttons). Opening a player's own name redirects to player `CharacterWindow` (`Overview` tab, 5 tabs including `Biography`, no `Interact` tab). When the `340 px` God-Mode Drawer opens `< 1600 px`, `CharacterWindow` clamps `<= 540 px` or tab-swaps cleanly (`design/ux/observer-and-chronicle.md`).
- **Primary focus element on open**: **the first live verb on the `Interact` tab** (or, when dead, elsewhere, or no live verbs exist, the active `Interact` tab button / first interactive header focus stop so keyboard and screen-reader users land immediately on an actionable control).
- **Dead, compacted, or missing subjects**: dead people display `" (died)"` in `C1` and a banner (`"Died in 1198, Winter: <cause>"`) over their frozen snapshot; S11-compacted dead strangers (`ADR-0014`, after `retain_full_years = 10` for non-exempt strangers) render a clean read-only stub; deleted/missing records render `"This window's subject is gone."` — in every case the history entry stays valid and `<` / `>` arrows work with zero errors.

---

## Entry & Exit Points

| Entry source | Trigger | Player carries this context |
|---|---|---|
| People bubble with one person | Click, or `Enter` on focused bubble | Person id; current place |
| People bubble with several | Opens `RelationshipsWindow` filtered to that place; selecting a person opens this view | Place filter; chosen person id |
| Highlighted person name anywhere (summary, news, tooltip, `SectWindow`, `RankingsWindow`, `MarketWindow`, quest giver) | Click, `Enter`, or `Q` on focused word | Person id; opener (for `WindowHost` history and focus return) |
| Outliner pin (`Z2`) | Click or `Enter` | Pinned person id; live location |
| Right-click a person (map or any window) | Right-click, **`V`** / `Shift+F10` on focused person, or Gamepad **`X`** | Person id; opens `Interact` tab scrolled straight to `VERBS` with first live verb focused |
| `WindowHost` History | `Alt+← / Alt+→`, mouse `4 / 5`, frame `<` / `>` | Re-reads person's current state (or dead/S11-stub/gone record) |
| Returning from Fight, Event, or `BarterWindow` | Closing `FightScreen`, Event Card, or stepping Back from `BarterWindow` | Person id refreshed; fight/event/barter outcome reflected |

| Exit destination | Trigger | Notes |
|---|---|---|
| Map (panel closes) | `Esc` (`EscRouter.pick()`), `×` close button, or `C` toggle | Unwinds tooltip → inline chooser → armed confirm → closes panel; focus returns to opener |
| **`BarterWindow`** (`design/ux/market-window.md`) | **`Trade`** verb on `Interact` tab (`open_requested("barter", npc_id)`) | Replaces Z6 panel (`width: 0.62`, pushes 1 `WindowHost` history step, strictly respecting 2-level nesting cap); Tier-1 Spare Goods (`neutral`) & Tier-2 Barter Tray (`warm >= 10` non-unique, `friendly >= 30` named/unique; Rule 9 equipped NPC gear never offered; async `BackgroundCall` mirror appraisal) |
| Another person's `CharacterWindow` | Partner name link in `Ties` (or master/parent link) | Replaces panel; current NPC remains in `WindowHost` history |
| `RelationshipsWindow` | `C5` `[Relations]` button (`person_relations [name]`) | Opens `RelationshipsWindow` filtered to this person (`1` history step) |
| `FightScreen` | `Spar`, `Provoke`, or `C5` `[Practice fight]` (`person_fight [id]`) | `Practice fight` opens preview fight (living non-beasts only, zero persistent state); `Spar` / `Provoke` run rated/real combat then return here with reply |
| Focus Comparison (`Travel`) | `C5` `[Travel there]` button (when elsewhere & alive) | Opens Focus Comparison with `Travel` to NPC's current place preselected |
| `SectWindow` / `WikiWindow` | Sect, realm, trait (`TooltipLayer` `"Open in wiki"`), or công pháp link | Replaces Z6 panel as a `WindowHost` history step |
| Across `End turn` | `End turn` (`Z5`) | Window stays open (inert/dimmed during `BackgroundCall`); refreshes cleanly once season summary closes |

**No irreversible exits:** closing or stepping back never loses unsaved changes. Costed or irreversible verbs confirm *before* executing via Cancel-first `Confirm in place`.

---

## Layout Specification

### ASCII Wireframe

Shown at `1280 × 720` (`0.62` width = `794 px`, compact single-column fold below `compact_width = 1500` px) and scaling to two-column parchment insets on wood ground at `1920 × 1080` (`1,190 px`). Sample values use ASCII here; runtime uses `Cormorant Garamond` + `Literata` with full Vietnamese diacritics (`ADR-0010`) and `Link styles`.

**View 1: `Interact` tab (default on open, top of body)**

```text
+-------------------------------------------------------------------+
| [<] [>]  Lam Thanh                                            [x] | C1 frame
| Lam Thanh             Age 47 / 220                 Rating ~4,210  | C2 sticky header
| [Interact*][Overview][Biography][Combat][Equipment][Fate & life]    | C2 tab bar (LT/RT)
+-------------------------------------------------------------------+
| +----------+  WHO THEY ARE   Truc Co so ky (L6)                   | C3 body (scrolls;
| |          |   Thanh Van Tong, noi mon · Herbalist                | dark wood ground,
| | Portrait |   Attitude: [Friendly +34 ^]  Where: Thanh Van (here)| parchment insets,
| | (framed) |   Home: Thanh Van Peak                               | SCROLL_MODE_
| +----------+   Traits: [T1][T2][T3][T4] (40px medallions; hover)  | SHOW_NEVER horiz)
|                                                                   |
| TIES (sparse: player first + up to 3 notable; cap 6 / 16)         |
|   (o) You          [Bond: Master-Disciple]                        |
|   (o) Du Lao       [Bond: Master]                                 |
|   (o) Hac Sa       [Feud: Blood Feud -> them]                     |
|   Favours & Loans: none owed                                      |
|                                                                   |
| RECENT HISTORY (last 5)                                           |
|   1203 Autumn · Won sect trial at Thanh Van Peak                  |
|   [Full Biography →]                                              |
|                                                                   |
| VERBS  (or [Locked] look-only: an event waits)                    |
|   Social                                                          |
|     Greet                 v will accept        free               |
|     Ask for news          v will accept        free               |
|     Give a gift           v will accept        costs item/stones  |
|   Favours                                                         |
|     Ask for teaching      v will accept        0.25 season        |
|     Ask for help          x won't accept       score -12:         |
|                           attitude -8, realm gap -4               |
|                           Lever: gift worth 40 stones flips to yes|
|     Trade                 v will accept        opens BarterWindow |
|   Conflict                                                        |
|     Spar                  v will accept        0.10 season        |
|     Provoke               v will accept        real fight (lethal)|
|   Bonds                                                           |
|     Swear brotherhood     -- greyed: needs close bond             |
+-------------------------------------------------------------------+
| Reply: "She thanks you quietly."  Attitude +3 (gift)          [x] | C4 reply strip
+-------------------------------------------------------------------+
| [Pin]  [Relations]  [Practice fight]  [Travel there]  (V: Verbs)  | C5 pinned bar
+-------------------------------------------------------------------+
```

**View 2: Look-only `Equipment` tab excerpt (showing M1 `W4` read-only `Khí Đạo` & `ADR-0014` lazy Natal badge)**

```text
+-------------------------------------------------------------------+
| GEAR (look-only)                                                  |
|   [64px Tile | BM: Active +12.5%]  Qingfeng Sword (Rare, T3)      |
|   [64px Tile]                      Cloud Silk Robe (Uncommon, T2) |
|                                                                   |
| CRAFTS (look-only; tooltip only — never opens RefiningWindow)     |
|   Khi Dao (Artifact Refining)      L4 / 9   (+12% quality bonus)  |
|   Alchemy                          L2 / 9                         |
+-------------------------------------------------------------------+
```

### Layout Zones

Shared `CharacterWindow` (`C1–C5`) chrome at `0.62` layout width (`ui_windows.json` `widths.character`), using `Wood ground and parchment inset` and `Scroll container` (`ScrollContainer.SCROLL_MODE_SHOW_NEVER` horizontal on both `scroll` and `_side_scroll` — zero horizontal scrollbars at every resolution and `+40%` expansion).

| Zone | Where | Behaviour & Compact Fold (`<= 1500` layout px) | Holds | Scrolls |
|---|---|---|---|---|
| **C1 Frame** | Top (`32 px`) | Persistent frame chrome | `<` / `>`, NPC name (`" (died)"` appended when dead), `×` close | No |
| **C2 Sticky Header** | Under `C1` | Above `1500 px`: Name line + Age/Rating line + 6-tab bar (`5`-tab bar in detached Observer Mode). At **`<= 1500 px` (`compact_width`)**: Name merges onto the numbers line so header is 2 compact rows (numbers + tab bar) | Name, Age / Lifespan, Power Rating (`~4,210` / `—`), 6-tab bar in Mortal Play / `POSSESSED_SANDBOX` (`Interact`, `Overview`, `Biography`, `Combat`, `Equipment`, `Fate & life`) / 5-tab bar in detached Observer Mode (`Interact` omitted; `Biography` default first) | No |
| **C3 Body** | Middle (`SIZE_EXPAND_FILL`) | Above `1500 px`: two-column parchment insets on dark wood ground (`Who they are` / `Ties` & `Recent history`, then full-width `Verbs`; shared tabs match `character-sheet.md` & `observer-and-chronicle.md` Surface 6). At **`<= 1500 px`**: folds cleanly into one vertical column; portrait shrinks smoothly without clipping | Active tab's sections in canonical `Section jumps` order (`Who they are`, `Ties`, `Recent history` + `"Full Biography →"`, `Verbs` on `Interact`; `Overview` / `Biography` / `Combat` / `Equipment` / `Fate & life` on other tabs). Empty sections always stay visible (`"none"`) | Yes (vertical only) |
| **C4 Reply Strip** | Pinned directly above `C5` | Collapses to `0 px` until a verb/action runs; up to 3 wrapped lines (`<= 72 px`, grows safely under `+40%` expansion) | Authored reply line + effect lines (or action refusal/error) + `×` dismiss | No |
| **C5 Pinned Action Bar** | Bottom (`>= 44 px`) | At most **4** mortal buttons, plus contextual Observer/Sandbox group strictly when `observer_mode == true` or `sandbox_mode == true` (zero nodes in `MORTAL_PLAY`; `HFlowContainer` wraps cleanly under `+40%` `en_PSEUDO`); `V` hotkey / `[Verbs]` jump targets `VERBS` | Mortal: `[Pin / Unpin]`, `[Relations]`, `[Practice fight]` (living non-beasts only), `[Travel there]` (elsewhere & alive only). **Contextual Observer/Sandbox group (`observer-and-chronicle.md` §5.3)**: wood-and-brass `[★ Watch / Unwatch]` (read-only safe), `[✦ Intervene]` (opens God Drawer Tab 1), `[⚡ Possess]` (opens Drawer Tab 4 Host Comparison; disabled when dead/beast/archived/already embodied) | No |

**Unified Gamepad `LT / RT` rule (aligned with `interaction-patterns.md`):** because `CharacterWindow` is a **tabbed window**, **`LT / RT` step the active tabs (6 in Mortal Play / 5 in detached Observer Mode, wrapping)** while `LB / RB` stay on HUD window buttons; within a tab, `D-Pad`, `Home / End`, and `V` (jump to `VERBS`) navigate section headings and rows.

### Component Inventory

Every control maps explicitly to a canonical pattern in `design/ux/interaction-patterns.md`.

| Zone | Component | Pattern Reference | Shows | Interactive |
|---|---|---|---|---|
| **C1** | Back / Forward / Close | [Side panel with history](interaction-patterns.md#side-panel-with-history), [Button](interaction-patterns.md#button-primary--secondary--destructive--link) | Window history (`history_max = 20`) & close | Click, `Alt+←/→`, mouse `4/5`, `Esc` |
| **C2** | Name | [Link styles](interaction-patterns.md#link-styles) | Subject name (bold relation colour; proper noun never translated) | Tooltip: standing (realm, level, sect & rank or `"loose cultivator (tán tu)"`) |
| **C2** | Age & Lifespan | [Breakdown](interaction-patterns.md#breakdown) | `"Age 47 / 220 (173 y left)"`; parchment amber `#6E4600` + `⌛` under `lifespan_warn_share` | Tooltip: structured `Breakdown.to_dict().steps` |
| **C2** | Power Rating | [Breakdown](interaction-patterns.md#breakdown), [Nested lockable tooltip](interaction-patterns.md#nested-lockable-tooltip) | Stored `ADR-0003` rating: **`~4,210`** (muted) when `Provisional` or `Stale`, **`—`** when unrated, exact integer when `Rated` | Tooltip: structured `ADR-0003` peek (`base`, `offset`, `n`, `state`); never triggers a rating panel |
| **C2** | Tab Bar (`6` tabs mortal / `5` tabs detached Observer) | [Tab bar](interaction-patterns.md#tab-bar) | `Interact` (default first in Mortal Play / `POSSESSED_SANDBOX`; omitted in detached Observer Mode), `Overview`, `Biography` (default first in detached Observer Mode), `Combat`, `Equipment`, `Fate & life`; active tab appends `", selected"` | Click, `Enter`, `Ctrl+Tab`/`Ctrl+Shift+Tab`, Gamepad `LT`/`RT` |
| **C3 Interact** | Portrait | [Portrait frame and round medallion](interaction-patterns.md#portrait-frame-and-round-medallion) | `PortraitPicker`: authored fixed-cast portrait or intentional type portrait; **missing art renders `PlaceholderArt`** (magenta-and-ink stripes + `"PLACEHOLDER"` + tooltip `"PLACEHOLDER · No portrait yet"`), never a finished-looking stand-in | Decorative (tooltip only on `PlaceholderArt`) |
| **C3 Interact** | Standing, Where & Home | [Link styles](interaction-patterns.md#link-styles) | Realm & stage, sect & rank, archetype, live place (`"(here)"` or distance in seasons), home | Realm, sect, place names open their window / wiki |
| **C3 Interact** | Attitude Badge | [State pill](interaction-patterns.md#state-pill), [Breakdown](interaction-patterns.md#breakdown) | `"Not met"` or band word (`hostile..close`) + signed number + directional mark on high-contrast pill (never colour alone) | Tooltip: structured attitude `Breakdown` |
| **C3 Interact** | Trait Medallions | [Trait icon](interaction-patterns.md#trait-icon), [Grid item](interaction-patterns.md#grid-item) | `40 × 40` px painted medallions in `HFlowContainer` for **all** traits from data-driven `npc-traits.md` v2 catalogue (never hidden); missing icon renders `PlaceholderArt` | Focus stop; `Q`/`F2`/hover shows name (+ Hán-Việt), group, stat lines, leanings, opposed trait, `"Open in wiki"` |
| **C3 Interact** | Ties, Favours & Feuds | [Portrait frame and round medallion](interaction-patterns.md#portrait-frame-and-round-medallion), [State pill](interaction-patterns.md#state-pill), [Link styles](interaction-patterns.md#link-styles) | Player's ties first, then up to 3 notable ties respecting **`ADR-0014` sparse caps** (`cap_ordinary = 6`, `cap_notable = 16`, overflow/mourner outside cap, lazy fade `s_now == 0` omitted so `0` never displays); `State pill`s with tie kind (EN + VI), glyph, direction; owed favours & loans (`"none owed"` when empty) | Partner name opens their `CharacterWindow` (`1` history step); right-click opens their `VERBS`; tooltips on favours/loans |
| **C3 Interact** | Recent History | [Log list](interaction-patterns.md#log-list) | Compact 3–5 line chronicle preview (`"none"` when empty) + **`"Full Biography →"`** button jumping to the unrestricted paginated **`Biography`** tab (`design/ux/observer-and-chronicle.md` Surface 6) | Wrapped lines (entity links) + `"Full Biography →"` tab jump |
| **C3 Interact** | Verb Groups (`Social`, `Favours`, `Conflict`, `Bonds`) | [List item](interaction-patterns.md#list-item), [Will / won't badge](interaction-patterns.md#will--wont-badge), [Inline chooser](interaction-patterns.md#inline-chooser), [Confirm in place](interaction-patterns.md#confirm-in-place), [Look-only lock](interaction-patterns.md#look-only-lock) | Every eligible verb (plus greyed Bond verbs) with `✓ will accept` / `✗ won't accept` + wrapped score parts + **actionable lever** (when a player action flips to yes) + cost/time; **`Trade`** → opens `BarterWindow`; look-only shows `GameWindow.lock_badge()` (`16 px`) | Click/`Enter`/`A`; `Q`/`F2`/`Y` opens tooltip with full score `Breakdown` + **decline consequence** (`"refusing costs nothing"` / `"they remember it"`); costed/irreversible verbs arm Cancel-first `Confirm in place` (with multi-warning merge) |
| **C3 Overview** *(look-only)* | Thiên phú, Cultivation, Linh căn, Vitals, Công pháp | [Icon tile](interaction-patterns.md#icon-tile), [Progress bar](interaction-patterns.md#progress-bar), [Slot card](interaction-patterns.md#slot-card), [Breakdown](interaction-patterns.md#breakdown) | Full cultivator profile (talent grades with base beside effective when differing; `#0B0D10`-backed §7.5 element chips + Hán marks + purities; vitals; công pháp cards with `[Change]` disabled/locked; no player bottleneck/cultivation rate) | Read-only focus stops; `Q`/`F2`/hover opens structured `Breakdown` tooltips |
| **C3 Biography** | Paginated Biography & Lineage (`design/ux/observer-and-chronicle.md` Surface 6) | [Log list](interaction-patterns.md#log-list), [Link styles](interaction-patterns.md#link-styles), [State pill](interaction-patterns.md#state-pill) | Unrestricted paginated life chronicle (`25/page` via `GameQuery.biography`), Realm/Rank Chapters, Fallen Epitaph (when dead), collapsible 2-Gen Lineage Tree, Ambition/Route strip (omniscient in Observer Mode; in Mortal Play gated strictly to `Friendly >= 30` or fresh `knowledge.rumour_seen[pid]` — Outliner pins stay presentation-only), `[Why?]` causal breadcrumbs, `[Spectate]` replay links, `✦ caused by your hand` ripple badges, and Pinned Reading Position during fast-forward | Entity links, filter pills, pagination, `[Why?]`, `[Spectate]`, Lineage Tree expand/collapse |
| **C3 Combat** *(look-only)* | Formation & Combat Tiles | [Formation diagram](interaction-patterns.md#formation-diagram), [Icon tile](interaction-patterns.md#icon-tile) | Compiled fight sheet stats (`Defence`, `Offence`, `Sustain`, `Resistances` with typed icons) | Read-only focus stops + tooltips |
| **C3 Equipment** *(look-only)* | Gear & Lazy Natal Treasure (*Bản Mệnh*) | [Rarity-framed item tile](interaction-patterns.md#rarity-framed-item-tile), [Item tooltip](interaction-patterns.md#item-tooltip), [State pill](interaction-patterns.md#state-pill) | Equipped items & wards; for high-realm (`Core Formation+`) NPCs with a Natal Treasure, renders top-left corner badge (`<= 30%` tile area): **`Active +X.X%`** vs. **`Paused — unslotted`** computed lazily on read (`0` `WorldDB` writes per `ADR-0014`) | Read-only focus stops; `Item tooltip` with Natal nourishment summary |
| **C3 Equipment** *(look-only)* | Crafts — **`W4` `Khí Đạo`** & Other Đạo Nghệ | [List item](interaction-patterns.md#list-item), [Nested lockable tooltip](interaction-patterns.md#nested-lockable-tooltip) | Displays **`Khí Đạo`** (`L / 9`, XP/bonuses where present) and other crafts (`"none yet"` when empty). **Strictly read-only on NPC sheets**: tooltip-only focus stop, **never** opens `RefiningWindow`, and **never** uses bare `"Luyện Khí"` as a refining label (`artifact-refining.md:591, 615`) | Focus stop + tooltip only (click is no-op) |
| **C3 Fate & life** *(look-only)* | Origin, Background, Lifespan Breakdown | [Breakdown](interaction-patterns.md#breakdown) | Origin, background, birth mode, lifespan breakdown | Read-only tooltips |
| **C4** | Reply Strip | [Reply strip](interaction-patterns.md#reply-strip) | Last verb's localized reply + effect lines, or refusal/error message | `×` dismiss button (`LIVE_POLITE` / `LIVE_ASSERTIVE`) |
| **C5** | Action Bar (`Pin / Unpin`, `Relations`, `Practice fight`, `Travel there`; plus Observer/Sandbox contextual group) | [Sticky header and pinned action bar](interaction-patterns.md#sticky-header-and-pinned-action-bar), [Button](interaction-patterns.md#button-primary--secondary--destructive--link) | Mortal: `Pin / Unpin` (outliner), `Relations` (filtered), `Practice fight` (living non-beasts only), `Travel there` (elsewhere & alive only); `V` hotkey jumps to `VERBS`. **Strictly when `observer_mode == true` or `sandbox_mode == true` (zero nodes in `MORTAL_PLAY`)**: adds wood-and-brass `[★ Watch / Unwatch]` (read-only safe), `[✦ Intervene]` (opens God Drawer Tab 1), and `[⚡ Possess]` (opens Drawer Tab 4 Host Comparison; disabled when dead/beast/archived/already embodied; `design/ux/observer-and-chronicle.md` §5.3) | Click, `Enter`, Gamepad `A`, `V` for verbs |

All patterns above are registered in `design/ux/interaction-patterns.md`; this spec introduces zero unregistered patterns.

### Information Hierarchy

Everything is shown (user decision 2026-11-22); hierarchy determines visual scanning order and tab structure:

1. **Identity & Strength (`C2` sticky header, always visible):** name, age/lifespan, power rating (`~` / `—`), 6-tab bar (`5`-tab bar in detached Observer Mode).
2. **Social Context & Immediate Action (`Interact` tab, default first in Mortal Play / `POSSESSED_SANDBOX`; omitted in detached Observer Mode):** portrait, standing, attitude, location, trait medallions, sparse ties/favours, recent history preview + `"Full Biography →"`, and grouped `Verbs` (with `Will / won't` verdicts, levers, and `Trade` → `BarterWindow`).
3. **Life Story, Ambition & Lineage (`Biography` tab, default first in detached Observer Mode):** Fallen Epitaph (when dead), Current Ambition & Route (`Friendly >= 30` / fresh rumour in Mortal Play; omniscient in Observer Mode), unrestricted Ties & 2-Gen Lineage Tree, and paginated Biography Chapters (`design/ux/observer-and-chronicle.md` Surface 6).
4. **Cultivator Build (`Overview` & `Combat` tabs, look-only):** linh căn, stats, công pháp, compiled fight profile.
5. **Possessions & Craft Mastery (`Equipment` tab, look-only):** Đạo Đồ summary, equipped gear (with lazy NPC Natal `Active`/`Paused` badge), read-only `Khí Đạo` (`L / 9`) and other crafts.
6. **History & Longevity (`Fate & life` tab, look-only):** origin, background, full lifespan `Breakdown`.

---

## States & Variants

| State / Variant | Trigger | What changes |
|---|---|---|
| **Default (Met, Here, Living)** | Living NPC the player has met, at the player's current place | Full 6-tab mortal sheet opening on `Interact` (`5` tabs opening on `Biography` in detached Observer Mode); all eligible verbs live with `✓ will accept` / `✗ won't accept`, reasons, levers, and decline consequences; `C5` shows `[Pin]`, `[Relations]`, `[Practice fight]` |
| **Not met** | NPC the player has never spoken to | Full 6-tab mortal sheet (nothing hidden; `5` tabs in detached Observer Mode); Attitude reads `"Not met"`; non-Greet verbs greyed with `"You haven't met: greet them first"`; `Greet` is live when here |
| **Elsewhere** | Living NPC at another place | Full 6-tab mortal sheet (`5` tabs in detached Observer Mode); all verbs greyed with `"Not here: <place>, <N> seasons away"`; `C5` adds **`[Travel there]`** opening Focus Comparison preselected to `Travel` |
| **Verb requirement fails** | Realm, sect, attitude band, flags, items, or traits unmet | Non-bond verbs omitted (`npc-interaction-dialogue.md` rule 5); **bond verbs** remain visible greyed with the exact missing requirement. Verbs opposing the player's own traits are never hidden/greyed — their cost is shown (rule 7) |
| **Won't accept** | Deterministic acceptance score `< 0` | Row shows `✗ won't accept`, wrapped score parts, and **actionable lever** when feasible; tooltip states **decline consequence** |
| **Verb on cooldown** | Verb cooldown or `interactions_per_person_per_season` (`2`) reached | Only that verb is disabled with plain-word reason; other verbs unaffected |
| **Look-only lock** | `GameSession.pending_blocker().kind != "none"` (`life_over → perk_pick → event → mercy`) | Full sheet stays readable; `VERBS` heading and every mutating verb display **`GameWindow.lock_badge()`** (carved `#2A1A12` + brass pill, **`16 px`** bone `#E8D9B5` text, zero raw OS emoji) + `"locked while an event waits (look only)"` (or `<blocker.reason>`); `[Pin]` and `[Relations]` stay live |
| **Season resolving (Busy)** | Off-thread `BackgroundCall` job active (`ADR-0006`) | Panel dimmed & inert; **zero session reads**; host-owned `TooltipLayer.busy: Callable` returns `true` (`ADR-0005` — window never assigns a `bool`); all mutating controls disabled; refreshes cleanly when summary closes |
| **Action Refused / Session Error** | `GameSession.interact()` returns `ok: false` OR `BackgroundCall.finish()` returns non-`Dictionary` (`ADR-0006`) | Displays localized refusal/error in **`C4` Reply strip** (persists until dismissed or replaced, `LIVE_ASSERTIVE`) AND a **`2.0 s` `Refusal note`** beside the offending verb; **zero state mutation**; view re-reads cleanly from `GameSession` |
| **Provisional / Stale rating** | `ADR-0003` `state ∈ {Provisional, Stale}` (or unrated) | Header shows **`~4,210`** in muted style (or **`—`** when unrated); accessible name `"Rating about 4,210, provisional"` / `"stale"`; tooltip Breakdown reads stored `base`, `offset`, `n`, `state` via pure `RatingService.peek_person` |
| **Dead person (Snapshot)** | `alive == false`, full death snapshot retained | `C1` appends `" (died)"`; body leads with `"Died in <year>, <season>: <cause>"` (and `Biography` leads with the Fallen Epitaph); frozen snapshot remains readable across all 6 mortal / 5 detached Observer tabs; medallion faded + `"†"`; every verb greyed with reason; **`[Practice fight]` and `[Travel there]` hidden**; **`[Pin]` and `[Relations]` stay** (aligned with `character-sheet.md:213`) |
| **S11 Compacted Dead Stub (`ADR-0014`)** | Non-exempt dead stranger compacted after `retain_full_years = 10` (vs. Rule 19 exemptions for fixed cast, known people, `past_ties`, chronicle; dead beasts erased per `ADR-0014:121`) | Renders a clean read-only stub (`name`, `died` year/season/cause, standing at death, `"Detailed record archived after 10 years"`) with zero errors, working `<` / `>` history arrows, and no mutating actions |
| **Missing Portrait** | Fixed-cast portrait file missing or unreadable | Renders **`PlaceholderArt`** (magenta-and-ink diagonal stripes + `"PLACEHOLDER"` label + tooltip `"PLACEHOLDER · No portrait yet"`), never a finished-looking stand-in (`MEMORY.md:89`). Ordinary NPC type portraits are intentional by design and not missing |
| **Beast** | Author/world creature record (`is_beast == true`) | Omits Sect, Ties, Verbs, and `[Practice fight]`; player-owned beasts route to `BeastsWindow` Tab 1 (`beasts-window.md:586`) |
| **Player's own name** | Clicking player's name link | Redirects to player `CharacterWindow` (`Overview` tab, 5 tabs including `Biography`, no `Interact` tab) |
| **Empty sub-sections** | No ties, favours, history, crafts, or slotted công pháp | Row stays visible with `"none"` / `"none owed"` / `"none yet"`; sections never disappear |
| **Missing / Gone record** | Stale history entry or erased record (`{gone: true}`) | Body shows `"This window's subject is gone."`; `<` / `>` history arrows remain active; zero errors |
| **Compact layout** | Layout width **`<= 1500` px (`compact_width`)** — covers `1280 × 720` @ `100%` and `1920 × 1080` @ `150%` | Panel stays `0.62` width; header condenses to 2 lines (numbers + tabs); two-column insets fold to 1 vertical column; zero horizontal scrollbars (`SCROLL_MODE_SHOW_NEVER`) |
| **Gamepad** | Controller input active | `D-Pad` moves double focus ring across rows (`follow_focus` scrolls body); **`LT / RT` step the active tabs (6 mortal / 5 detached Observer, wrapping)**; `LB / RB` stay on HUD window buttons; `A` uses verb/link; `Y` opens tooltip; `X` on focused person opens their `VERBS`; `B` unwinds via `EscRouter` |
| **Controller Disconnected** | Active gamepad disconnects mid-panel | Displays `3.0 s` polite **`Toast`** (`"Controller disconnected — keyboard & mouse active"`); instant KB/M fallback; focus and panel state unchanged |
| **Reduced motion** | `PlayerSettings.reduced_motion` OR `DisplayServer.accessibility_should_reduce_animation() == 1` | All panel fades, tab cross-fades, smooth jumps, and reply slides run in `0 ms`; floating `+3` attitude chip omitted (reply strip text carries the delta) |

**Timed / Auto-Dismiss Cues Summary:**
- **`Refusal note`**: `2.0 s` (`refusal_seconds`), retained in control tooltip until state changes.
- **`Toast`** (e.g., Controller Disconnected): `3.0 s` default (`toast_seconds`, player setting `2–6 s`).
- **`+3` Attitude delta chip**: `0.5 s` (`motion_slow`; omitted under reduced motion, fully backed by persistent `C4` Reply strip text).
- **`C4` Reply strip & `Confirm in place`**: **zero timeout** (errors and confirmations never auto-dismiss).

---

## Interaction Map

Supports **Keyboard & Mouse (primary)** and **Gamepad (Partial: every map-screen & panel action reachable)**; Touch is unsupported. `LB / RB` remain with the HUD; **`LT / RT` step the active tabs (6 mortal / 5 detached Observer, wrapping)** on `CharacterWindow`; `Home / End` and `V` jump headings. Opening the panel moves focus to its primary focus target (first live verb on `Interact` in Mortal Play, or top control on `Biography` in detached Observer Mode, else active tab / header); closing returns focus to the opener.

**`EscRouter.pick()` Tooltip-First Unwind Order (`ADR-0005`):** pressing `Esc` (or Gamepad `B`) unwinds strictly one layer per press:
1. Focused locked tooltip (`focus == "tooltip"`) → close top tooltip level and return focus.
2. Any remaining open tooltip (`tooltip_open`) → close tooltip chain.
3. Expanded `Inline chooser` (gift/lesson/loan picker) → collapse chooser and return focus to verb row.
4. Armed `Confirm in place` prompt → disarm with zero state change.
5. Close `CharacterWindow` → return focus to opener.

**Panel controls & read-only tabs**

| Component | Mouse | Keyboard | Gamepad | Feedback | Outcome |
|---|---|---|---|---|---|
| **Back / Forward** | Click `<` / `>`, or mouse `4 / 5` | `Alt+←` / `Alt+→` | `D-Pad` to `<` / `>`, `A` | Pressed state | Steps `WindowHost` history; refreshes target state |
| **Tab Bar (`6` mortal / `5` detached Observer)** | Click tab | `Ctrl+Tab` / `Ctrl+Shift+Tab`, `Tab` + `Enter` | **`LT / RT`** (wrap), or `D-Pad` + `A` | Lit active tab + `120 ms` cross-fade (`0 ms` RM); drops chooser/confirm | Switches tab; announces `"<Tab> tab"` (`LIVE_POLITE`) |
| **Close** | Click `×` or `C` | `Esc` (`EscRouter` step 5) | `B` (`EscRouter` step 5) | `80 ms` close (`0 ms` RM) | Closes panel; returns focus to opener |
| **Tooltipped readouts** (name, rating, attitude, linh căn, stats, công pháp, traits, ties, Natal badge, `Khí Đạo`) | Hover; middle-click or click inside to lock | `Q` or `F2` on focused element | `Y` on focused element | `TooltipLayer` (`ADR-0005`; suppressed while host `TooltipLayer.busy.call() == true`) | Opens nested tooltip with structured `Breakdown.to_dict().steps` |
| **Links** (sect, realm, công pháp, partner in `Ties`) | Click (right-click on person opens their `VERBS`) | `Enter` (`V` / `Shift+F10` on person opens their `VERBS`) | `A` (`X` on person opens their `VERBS`) | Pressed state | Opens linked `CharacterWindow`, `SectWindow`, or `WikiWindow` (`1` history step) |
| **`W4` `Khí Đạo` mastery row (`Equipment`)** | Hover (click is no-op) | `Tab` + `Q`/`F2` | `D-Pad` + `Y` | Tooltip only | Strictly read-only on NPC sheets — **never** opens `RefiningWindow` |
| **Section headings** | Click | `Tab` to heading; `Home / End` for first/last of active tab | `D-Pad` to heading | Double focus ring | Scrolls heading into view (`150 ms` / `0 ms` RM); nothing collapses |
| **Body scroll** | Wheel, drag antique-brass scrollbar | `↑/↓`, `PgUp`/`PgDn` | Right Stick | Smooth scroll (`0 ms` RM) | Scrolls vertically only (`SCROLL_MODE_SHOW_NEVER` horizontal) |
| **Reply strip (`C4`)** | Click `×` | `Tab` to `×`, `Enter` | `D-Pad` to `×`, `A` | Strip hides | Dismisses reply (does not intercept `Esc`) |

**Pinned Action Bar (`C5`)**

| Component | Mouse | Keyboard | Gamepad | Outcome |
|---|---|---|---|---|
| **Verbs Jump** *(shortcut)* | Click `VERBS` heading | **`V`** or `Shift+F10` | `X` on focused person | Switches to `Interact` tab if needed, scrolls to `VERBS`, focuses first live verb |
| **Pin / Unpin** | Click | `Enter` | `A` | Toggles person in Outliner (`Z2`); label flips; persists via `ADR-0007` |
| **Relations** | Click | `Enter` | `A` | Emits `person_relations [name]` → opens `RelationshipsWindow` filtered to this NPC |
| **Practice fight** *(living non-beasts only)* | Click | `Enter` | `A` | Emits `person_fight [id]` → opens zero-cost preview fight on `FightScreen` |
| **Travel there** *(elsewhere & alive only)* | Click | `Enter` | `A` | Opens Focus Comparison with `Travel` to NPC's current place preselected |

**Verbs (`Interact` tab — every row focusable, including greyed/locked rows)**

| Action | Mouse | Keyboard | Gamepad | Feedback | Outcome |
|---|---|---|---|---|---|
| **Free, safe verb** (`Greet`, `Ask for news`, `Ask about someone`) | Click | `Enter` | `A` | Row presses; soft UI cue | Dispatches `GameSession.interact` via `BackgroundCall`; result appears in `C4` Reply strip |
| **Costed / irreversible verb** (`Give a gift`, `Ask for help`, `Threaten`, `Provoke`, bond verbs, `Declare enmity`, `Repay`) | Click | `Enter` | `A` | Parameterized verbs expand `Inline chooser` first; then arm **Cancel-first `Confirm in place`**: `"Confirm: <cost / warnings>? [● Cancel] [Confirm]"` (initial focus on **`[Cancel]`**; `>= 2` simultaneous lossy triggers **merge** into one prompt; zero timeout) | Second press on `[Confirm]` runs via `BackgroundCall`; `[Cancel]` or `Esc` disarms with zero mutation. **`Give a gift`** visibly disables/refuses `bound: true`, `reserved: true` (`sealing_job`), `consigned: true`, equipped items, spent *Phù Bảo* (`charges <= 0`), and living beasts/colonies (`npc-interaction-dialogue.md:501-502`), and arms Natal-reset Confirm when targeting unbound `c.natal_item_id` (`artifact-refining.md:614`) |
| **Timed verb** (`Ask for teaching` `0.25`, `Spar` `0.10`) | Click | `Enter` | `A` | Row states time (`"0.25 season: focus yields 75%"`) | Runs immediately as a timed free action; lowers this season's focus yield by `1 − time_used`; refused if insufficient season time remains. **`Ask for teaching`** manual copies stamp permanent `bound: true` |
| **`Trade`** | Click | `Enter` | `A` | Opens `BarterWindow` (`width: 0.62`, `1` history step) | Emits `open_requested("barter", npc_id)` → launches Z6 **`BarterWindow`** (`market-window.md`: `neutral` Tier-1 Spare Goods; `warm >= 10` Tier-2 non-unique; `friendly >= 30` named/unique; Rule 9 equipped NPC gear never offered; async `BackgroundCall` mirror appraisal) |
| **Verb tooltip (score, lever, decline consequence)** | Hover | `Q` or `F2` | `Y` | `TooltipLayer` | Shows structured acceptance score `Breakdown`, actionable **lever**, and **decline consequence** |
| **Greyed or Look-only locked verb** | Hover / focus | `Q` / `F2` | `Y` | Row & `LockBadge` (`16 px`) show reason | Activation no-op (or `2.0 s` `Refusal note`) |

**Right-click policy:** right-click on any person's name opens their `CharacterWindow` directly on `Interact` → `VERBS`; right-click anywhere else inside the window is a strict **no-op** (never an engine context menu).

---

## Data Requirements

Reads exclusively via **`GameQuery.character(s, id)`** (deep copy via `duplicate(true)`, zero `WorldDB` references in `src/ui/`, `ADR-0006`) and writes exclusively through host-dispatched `GameSession` actions (`BackgroundCall`) or UI-owned `ADR-0007` pin updates. Zero real-time polling; zero reads while `BackgroundCall` is active.

| Data Element | Source System & Query | Owner (never UI) | Update Trigger | Format / ADR Contract | Null / Missing Handling |
|---|---|---|---|---|---|
| **Identity & Portrait** (`name`, `gender`, `age`, `archetype`, `portrait_key`, `alive`, `death_info`, `compacted`, `gone`) | World DB via `GameQuery.character(s, id)` | `WorldDB` (`people`) | Panel open, post-job refresh, `WindowHost` history step | Deep copy (`ADR-0006`); authored or type portrait via `PortraitPicker` | Missing portrait file → `PlaceholderArt`; `compacted == true` → S11 read-only stub; `gone == true` → `"This window's subject is gone."` |
| **Realm, Stage, Level, Progress, Lifespan** | Realms & Cultivation via `GameQuery.character(s, id)` | `WorldDB` / `Ladder` (`ADR-0013`) | Panel open, post-job refresh | Data-driven `cultivation_realms.json` (`TR-realms-001`); structured lifespan `Breakdown.to_dict().steps` | Cap realm → `"The highest realm"`; missing lifespan → `"—"` |
| **Stats & Combat Sheet** (Health, Linh lực, Thần thức, Vitality, Căn cốt, compiled combat tiles) | Character Stats & Combat via `StatSheet.build(c, gd, db, tree)` inside `GameQuery.character(s, id)` | `StatSheet` / `FighterCompiler` (`ADR-0013`) | Computed **once per refresh**, cached in non-serialized `GameSession._read_cache` (never per hover frame, `ADR-0006`) | Ephemeral `StatSheet`; structured **`Breakdown.to_dict().steps`** formatted via **`loc.fmt`** (bans `Breakdown._fmt()`/`lines()` in `src/ui/`) | Uncompilable fighter → `"—"` |
| **Power Rating** | Power Rankings via `RatingService.peek_person(s, id)` inside `GameQuery.character(s, id)` | `RatingService` (`ADR-0003`) | Panel open, post-season refresh | Pure peek (`0` panel fights, `0` RNG draws); stored `base`, `offset`, `n`, `state ∈ {Rated, Stale, Provisional, Gone}` → **`~4,210`** (`Provisional`/`Stale`), **`—`** (unrated) | Unrated / `Gone` → `"—"` with `"Not yet rated"` tooltip |
| **Linh căn & Thiên phú** | Character Stats via `GameQuery.character(s, id)` | `WorldDB` (`LinhCan`, `ADR-0004`) | Panel open, post-job refresh | Uncapped float purity rounded on display via `loc.fmt`; effective + base talent grade when differing; `#0B0D10`-backed §7.5 chips | Absent element → `"—"` |
| **Công pháp & Equipped Gear + Lazy NPC Natal Badge** | Công Pháp & Item DB via `GameQuery.character(s, id)` | `WorldDB` (`items`, `cong_phap`) | Panel open, post-job refresh | Deep copies; high-realm (`Core Formation+`) NPC Natal Treasure (*Bản Mệnh*) badge (`Active +X.X%` vs. `Paused — unslotted`) computed **lazily on read** from `natal_base_seasons`, `natal_anchor_season`, `natal_paused` (`0` `WorldDB` writes, `ADR-0014:91`) | Empty slot → `"Empty"`; no gear → `"none"`; no Natal → badge omitted |
| **`W4` Crafts — `Khí Đạo` & Other Đạo Nghệ** | Artifact Refining (`#16`) & Crafting via `GameQuery.character(s, id)` | `WorldDB` (`crafts`) | Panel open, post-job refresh | Read-only `L / 9` + XP/bonus where present; labeled `"Khí Đạo"` (never bare `"Luyện Khí"`); strictly tooltip-only on NPC sheets | No craft levels → `"none yet"` |
| **Traits (all groups)** | NPC Traits via `GameQuery.traits_view` inside `GameQuery.character(s, id)` | `WorldDB` + frozen `GameData` (`traits.json`, `ADR-0012`) | Panel open, post-job refresh | Data-driven `npc-traits.md` v2 catalogue (personality, calling, fate, gained); all traits shown; `40 px` medallions | Empty list → `"none"`; missing icon → `PlaceholderArt` |
| **Sparse Ties, Favours, Feuds, Loans & Opinion** | NPC Relationships (`Ties`) via `GameQuery.character(s, id)` (`person` block) | `WorldDB` (`ties`, `ADR-0014`) | Panel open, post-job refresh | Enforces `ADR-0014` sparse caps (`cap_ordinary = 6`, `cap_notable = 16`, overflow/mourner outside cap); lazy fade (`s_now == 0` reads absent so `0` never shows); F3 opinions computed on demand | Empty → `"none"` / `"none owed"` |
| **Attitude & `Interact` Verb List** | NPC Interaction (`GameQuery.person_verbs(s, id)` embedded in `person` block) | `InteractionService` / `WorldDB` | Panel open, post-action refresh | Single verdict per verb (`accept`, `score`, structured `Breakdown.to_dict().steps`, `lever`, `decline_consequence`, `cost`, `time_share`, eligibility & refusal guards for `Give` / `Trade` / `Teaching`) | Unmet → `"Not met"` & Greet-only; elsewhere → `"Not here: <place>"`; unbuilt verbs → explicit placeholder reason |
| **Location, Home, Route & Recent History** | World DB + `GameQuery.route_seasons` + `events_of` | `WorldDB` | Panel open, post-job refresh | Always live location; last 5 events | No events → `"none"`; unreachable route → `"No route"` |
| **Outliner Pin State** | Frontend UI Store (`ADR-0007`) | `MapScreen` / `OutlinerPins` (`ADR-0007`) | Panel open, Pin toggle, save/load | Live crash-resilient `user://outliner_pins.cfg` + `"frontend".outliner_pins` persisted in save via pre-job main-thread snapshot | Missing key on load → `[]` (unpinned) |
| **Execute Verb (`Write`)** | `GameSession.interact(npc_id, verb_id, params)` | `GameSession` (`ADR-0006`) | Player confirms verb | Single-job off-thread `BackgroundCall`; returns `{ok, lines, events}`; non-`Dictionary` treated as safe failure | `ok: false` / non-Dict → `C4` Reply error + `2.0 s` `Refusal note`, `0` state mutation |

**Architectural notes:**
1. **Verb system epic**: `GameQuery.person_verbs` and `GameSession.interact` are designed (`npc-interaction-dialogue.md`); only `Greet` is currently live in the greybox build — remaining verbs track under the Verb System epic (Open Questions #2).
2. **S11 compaction & dead snapshots (`ADR-0014`)**: death freezes a read-only snapshot; non-exempt dead strangers compact cleanly after `retain_full_years = 10` while fixed cast, known people, `past_ties`, and chronicle subjects remain exempt (dead beasts erase cleanly).

---

## Events Fired

No external analytics/telemetry system exists; events are `result.events` returned by `GameSession` (`ADR-0006` decision 7) plus `CharacterWindow` UI signals handled by `MapScreen`.

| Player action | Signal / `result.events` | Payload | Persistent state change |
|---|---|---|---|
| Open, close, tab switch, back/forward, scroll, tooltips, `W4` `Khí Đạo` hover | **None** (pure read / UI) | — | None (`to_dict()` and `session.rng` byte-identical; never marks an unmet NPC as met) |
| **Pin / Unpin (`C5`)** | `person_pin` / `pin_changed` | `[npc_id, pin_on]` | Updates `OutlinerPins` (`user://outliner_pins.cfg` + `"frontend".outliner_pins` on save per **`ADR-0007`**) |
| **Relations (`C5`)** | `person_relations` | `[npc_name]` | None (opens `RelationshipsWindow` filtered to NPC) |
| **Practice fight (`C5`)** | `person_fight` | `[npc_id]` | None (opens zero-cost preview fight on `FightScreen`; living non-beasts only) |
| **Travel there (`C5`)** | `person_travel` | `[place_id]` | None from here (opens Focus Comparison preselected to `Travel`) |
| **Greet** | `person_met` (first) / `attitude_changed` / `scene_started` | `npc_id`, `attitude_before/after`, `band` | Updates met list, starting attitude, deed record, or opens authored event card |
| **Ask for news** | `news_received` | learned event, place, or clue | Reveals place/clue; spends cooldown only if new info learned |
| **Ask about someone** | `person_described` | third `person_id` | Cooldown & attitude only (F3 opinion computed on demand, never stored, `ADR-0014`) |
| **Give a gift** | `gift_given`, `attitude_changed` | item or stones, attitude delta | Removes item/stones (`bound`, `reserved`, `consigned`, equipped, spent *Phù Bảo*, and living beasts/colonies refused; unbound Natal Treasure resets `c.natal_item_id` after Cancel-first Confirm); sets `gifted_by` above threshold |
| **Ask for work** | `quest_offered` | `quest_id` | Hands off to Quests |
| **Ask for teaching** | `lesson_taken`, `season_time_used` | manual or insight bonus; `0.25` season | Grants speed bonus or **permanent `bound: true` manual copy** (`npc-interaction-dialogue.md:500`); sets `taught`; scales focus yield by `0.75` |
| **Ask for help** | `loan_taken` / `guide_given` / `introduction_made` | terms, place, or sect | Adds stones + debt record + `owes_loan` flag due in `loan_term` seasons |
| **Trade** | `open_requested("barter", npc_id)` | `npc_id` | Opens Z6 **`BarterWindow`** (`design/ux/market-window.md`, `width: 0.62`, `1` history step); barter/Tier-1 trades emit `BarterWindow`'s own `GameSession` events |
| **Spar** | `fight_started` → fight result | opponent `npc_id`, `0.10` season | Counts as rated fight (`ADR-0003`); sets `sparred`; scales focus yield |
| **Threaten** | `threat_resolved` | success / failure | Heavy attitude drop + grudge flag; failure may trigger ambush fight |
| **Provoke** | `fight_started` | opponent `npc_id` | Attitude drop; real lethal fight; mercy choice on win |
| **Bond verbs** | `bond_formed` | bond kind, `npc_id` | Creates tie (`ADR-0014` sparse tie caps; any evicted tie named in Cancel-first Confirm before committing) |
| **Declare enmity** | `enmity_declared` | `npc_id` | `+30` mutual enmity (`npc-relationships.md` rule 8) |
| **Repay a debt** | `debt_repaid` | obligation id | Closes obligation; small attitude gain |

---

## Transitions & Animations

Aligned with `design/art/art-bible.md` §7.15 (*heavy rosewood furniture: fade + `2 px` settle, faster close, zero bounce*) and `design/ux/interaction-patterns.md` Animation Standards. Every tween routes through the central motion helper checking `PlayerSettings.reduced_motion OR (DisplayServer.accessibility_should_reduce_animation() == 1)`.

| Moment | Animation | Timing | Under reduced motion |
|---|---|---|---|
| **Open** (no Z6 panel open) | Fade in + `2 px` settle | `120 ms` (Art Bible §7.15) | `0 ms` instant appear |
| **Close** | Fade out (faster than open) | `80 ms` (Art Bible §7.15) | `0 ms` instant hide |
| **Tab switch** (`Interact` ↔ `Overview`/`Biography`/`Combat`/`Equipment`/`Fate & life`) | Content cross-fade; `C1`/`C2`/`C5` stay stationary | `120 ms` (`motion_fast` ceiling `150 ms`) | `0 ms` instant swap |
| **Replace / History back & forward** | Content cross-fade; frame stays put | `120 ms` (`motion_fast` ceiling `150 ms`) | `0 ms` instant swap |
| **Brass hover light** | Rim brightens on buttons/tabs/rows | `80 ms` (Art Bible §7.15) | `0 ms` instant rim change |
| **Section jump (`V`, heading, `Home`/`End`)** | Smooth vertical scroll | `150 ms` (`motion_fast`) | `0 ms` instant jump |
| **Verb runs (Reply strip `C4`)** | Reply strip appears above `C5` | `150 ms` (`motion_fast`) | `0 ms` instant appear |
| **Attitude changes** | Word/badge updates; `+3` delta chip fades | `500 ms` (`motion_slow`) | `0 ms` instant badge update; `+3` chip omitted (`C4` text carries delta) |
| **Verb arms `Confirm in place`** | Inline prompt replaces row with zero shift | `0 ms` (none) | Same (`0 ms`) |
| **Season resolves (`BackgroundCall`)** | Panel dims (`> 300 ms` grace for busy cue) | `120 ms` | `0 ms` instant dim |

**Deliberately not animated:** cultivation and linh căn bars never animate on open; zero looping pulses, flashes, parallax, or scroll-jacking. **Skippable:** any key or click completes an in-flight panel transition immediately (`design/ux/hud.md`, `.agents/rules/ui-code.md`).

---

## Input Method Completeness Checklist

Touch is unsupported for this PC project.

**Keyboard**
- [x] Every interactive element across `C1–C5` and all 6 mortal / 5 detached Observer tabs reachable with `Tab`, `Shift+Tab`, `Ctrl+Tab`, arrows, and `Home / End` (`F6` exits/enters Z6)
- [x] Numbered `Tab` order follows visual reading order (`C1 → C2 → Tabs → C3 → C4 → C5`, documented in Accessibility)
- [x] Every mouse action has a keyboard path (`Enter` on links/verbs, `V` / `Shift+F10` for `VERBS`, `Q` / `F2` for `TooltipLayer`, `Alt+←/→` for history)
- [x] Double focus ring visible at all times (`>= 3.0:1`), including greyed/locked verb rows, trait medallions, `W4` `Khí Đạo` row, and tooltip `LinkButton`s
- [x] Non-modal panel: no focus trap (`F6` reaches map and HUD zones)
- [x] `Esc` unwinds strictly via `EscRouter.pick()` tooltip-first stack and never quits the game

**Gamepad (Partial)**
- [x] Every control reachable via `D-Pad` (focus ring scrolls body via `follow_focus`)
- [x] Face buttons match HUD: `A` activates, `B` unwinds (`Stop` during multi-season run), `Y` opens tooltip, `X` on focused person opens their `VERBS`
- [x] Zero analog precision required (Right Stick scrolls body; `D-Pad` auto-scrolls)
- [x] Triggers follow unified tabbed-window rule (`interaction-patterns.md`): **`LT / RT` step the active tabs (6 mortal / 5 detached Observer, wrapping)**; `LB / RB` remain with HUD window buttons; `D-Pad` visits frame history arrows and headings
- [x] Controller disconnect displays `3.0 s` polite `Toast`, preserves state/focus, and switches seamlessly to KB/M

**Mouse**
- [x] Hover highlight (`80 ms`) defined for all buttons, tabs, links, medallions, and verb rows
- [x] Clickable hit targets **`>= 32 × 32` layout px** (rows padded to `>= 32 px`; trait medallions `40 × 40` px)
- [x] Right-click defined everywhere: person name opens their `VERBS`; everywhere else is a strict no-op
- [x] Scroll wheel and styled antique-brass vertical scrollbar work throughout `C3` body

---

## Accessibility

Tier: **Standard + Reduced Motion + Menu/Panel Screen-Reader (AccessKit) + Tooltip Timing** (`design/accessibility-requirements.md`).

### Text & Non-Text Contrast Table (Art Bible §4 & §7.4–7.6)

| Surface / Pair | Hexes | Measured / Target Ratio | Standard |
|---|---|---|---|
| **Body ink on parchment** (`C3` insets, verb text, reasons) | `#2B2118` on `#E3D4AE`–`#D8C7A0` | `10.0:1 / 9.4:1` (`>= 4.5:1`) | WCAG AA Text PASS |
| **Bone text on dark wood** (`C1`, `C2`, `C5` buttons, tabs) | `#E8D9B5` on `#2A1A12`–`#40291B` | `12.0:1 / 9.7:1` (`>= 4.5:1`) | WCAG AA Text PASS |
| **Links / cinnabar / gilt text on parchment** | `#84191B` / `#5E4316` / relation ink on `#E3D4AE`–`#D8C7A0` | `5.5–6.3:1` (`>= 4.5:1`) | WCAG AA Text PASS |
| **`State pill` & `GameWindow.lock_badge()` on parchment** | `#E8D9B5` (`16 px`) on `#84191B` / `#14523B` / `#1F4580` / `#5E4316` / `#2A1A12` | `>= 6.5:1` text; `>= 5.5:1` plate-to-parchment | WCAG AA + SC 1.4.11 PASS |
| **§7.5 Element chips on parchment (`Linh căn`)** | All §7.5 hues strictly on **`#0B0D10`** dark backing + near-white core + `#2B2118` ink label (never directly on `#E3D4AE` or `#2A1A12`) | `>= 3.08:1` (`Thủy` `3.08:1`, `Ám` `3.13:1`, all others `>= 3.86:1`) | WCAG SC 1.4.11 PASS |
| **Amber warnings on parchment** (low lifespan `⌛`, levers) | `#6E4600` on `#E3D4AE`–`#D8C7A0` (never wood-only `#E0A040` on parchment) | `>= 5.8:1` (`>= 4.5:1`) | WCAG AA Text PASS |
| **Double focus ring, bars, icons, rarity frames** | Double ring on wood & parchment; `LinkStyle.style_of("item", r, "wood")` on `#1B120C` tiles | `>= 3.0:1` | WCAG SC 1.4.11 PASS |
| **Banned pairs** | Brass `#C9A25A` text on parchment (`1.5:1`), cinnabar `#84191B` text on wood (`1.9:1`), `#5BD66B`/`#E5384F` directly on parchment | **FORBIDDEN** | Verified by screenshot audit |

### Numbered Focus Order (`Tab` / `Shift+Tab`, `F6` Zone Exit)

1. **`C1` Frame**: `1.` Back `<` → `2.` Forward `>` → `3.` Close `×`.
2. **`C2` Sticky Header**: `4.` Subject Name (standing tooltip) → `5.` Age / Lifespan (tooltip) → `6.` Power Rating `~` / `—` (tooltip) → `7–12.` Tab Bar (`Interact` [omitted in detached Observer Mode], `Overview`, `Biography`, `Combat`, `Equipment`, `Fate & life`).
3. **`C3` Active Tab Body** *(top to bottom, row-major)*:
   - On `Interact`: `13.` `WHO THEY ARE` heading → `14.` Standing/Sect/Where/Home links → `15.` Attitude pill → `16.` Trait medallions (left-to-right) → `17.` `TIES` heading & partner links / favour tooltips → `18.` `RECENT HISTORY` heading & `"Full Biography →"` jump link → `19.` `VERBS` heading → `20..N.` Verb rows (all eligible + greyed/locked rows; when expanded, `Inline chooser` / Cancel-first `Confirm in place` inserts directly in place).
   - On `Biography` and look-only tabs (`Overview`, `Biography`, `Combat`, `Equipment`, `Fate & life`): section headings, Biography filter pills/chapters/lineage/pagination, tiles, cards, gear tiles, and read-only `W4` `Khí Đạo` row in strict visual reading order.
4. **`C4` Reply Strip** *(when visible)*: `N+1.` Dismiss `×` button.
5. **`C5` Pinned Action Bar**: `N+2.` `[Pin / Unpin]` → `N+3.` `[Relations]` → `N+4.` `[Practice fight]` (when shown) → `N+5.` `[Travel there]` (when shown) → *(strictly when `observer_mode == true` or `sandbox_mode == true`; zero nodes in `MORTAL_PLAY`)* `N+6.` `[★ Watch / Unwatch]` → `N+7.` `[✦ Intervene]` → `N+8.` `[⚡ Possess]` (disabled when dead/beast/archived/already embodied).
- **`F6` / `Shift+F6`**: exits/enters Z6 `CharacterWindow` to adjacent HUD zones (`Z1`, `Z2`, `Z4`, `Z5`).

### Screen Reader, Godot 4.7.1 AccessKit & Tier Commitments

- **Godot 4.7.1 AccessKit contracts (`ADR-0005` Probe #4, `ADR-0010`)**:
  - Live regions strictly use **`Control.accessibility_live = AccessibilityServer.LIVE_POLITE`** (for `C4` normal verb replies, tab switches, and `Toast`s) and **`AccessibilityServer.LIVE_ASSERTIVE`** (for action refusals/errors, Look-only lock banners, and armed `Confirm in place` prompts) — never the removed `DisplayServer.AccessibilityLiveMode`.
  - OS accessibility queries strictly compare against **`== 1`** (`DisplayServer.accessibility_should_reduce_animation() == 1`, `DisplayServer.accessibility_screen_reader_active() == 1`, `DisplayServer.accessibility_should_increase_contrast() == 1`), never GDScript truthiness (`-1` is truthy).
  - AccessKit API bindings are verified on Godot 4.7.1 (`ADR-0005` Probe #4); live end-to-end **NVDA** reading verification is tracked as the **Track 2 / Release QA Gate** (ruling A2).
- **Type scale & legibility (Art Bible §7.11, `hud.md:826`)**: Follows the Art Bible §7.11 recommended type scale (`11–28 px` at `100%` scale — body typically `14–16 px`, secondary/tooltip `Breakdown` lines `14 px`, micro-labels/badges `11–13 px`, retiring the old hard `14/16 px` minimum font-size floor per 2026-12-01 ruling), governed by `>= 4.5:1` contrast, visual legibility review, and `75%–150%` `UiScale` + automatic scaling above `1080p`; **`GameWindow.lock_badge()`** remains `16 px` for glanceability, and Art Bible §7.6 corner badge plates (`<= 30%` tile area) are always repeated in tooltip & accessible name.
- **Colour never the only cue**: Attitude (word + signed number + directional mark on `State pill`), Will/won't (`✓` / `✗` + words + reasons), Rating (`~` / `—` + `"Rating about 4,210, provisional"`), Linh căn (element icon on `#0B0D10` + Hán glyph + purity number), Ties (word + glyph on `State pill`), Dead (`"†"` + `"died"`). Red-green colourblind swap preserves 100% distinction.
- **Known intentional limitation**: portraits carry no prose appearance description beyond the person's name (recorded in `design/accessibility-requirements.md:253`); every gameplay-relevant fact is exposed as text.

---

## Localization Considerations

- **100% dependency-injected `Loc` routing (`ADR-0010`)**: every player-facing string resolves through injected **`loc.t()`**, **`loc.tn()`**, **`loc.resolve_data()`**, and **`loc.fmt.*`** (`LocaleFormat`: EN `1,840` / `1.2`, VI `1.840` / `1,2`, float-safe plurals for `"1.4 seasons away"`). Bare `tr()`, `TranslationServer.translate()`, static `Loc.t()`, and Autoload `Loc` are **banned** in `src/ui/`.
- **`+40%` Expansion Budget (`en_PSEUDO` `««...»»`)**: every layout zone and control absorbs **`+40%` string expansion** over English baseline with zero clipping or horizontal overflow (`SCROLL_MODE_SHOW_NEVER`).
- **Fonts & Diacritic Line-Height Invariant (`ADR-0010`)**: renders in **`Cormorant Garamond`** (headings) + **`Literata`** (body/tabular numerals) + bundled **OFL CJK serif subset** (`<= 4.0 MB`) + **`< 50 KB` symbol fallback** (`✓`/`✗`/`⌛`/`†`/`✦`). Uppercase/diacritic Vietnamese headings strictly satisfy **`1.35 <= effective_line_height / px <= 1.55`** (`rendered_glyph_bbox_h <= effective_line_height`).
- **Search / IME & Naming Guards (`ADR-0010`)**: any text filtering uses Foundation **`TextNorm.fold()`**; `InputGuards.is_text_input_active()` guards `DisplayServer.ime_get_text()` / `ime_get_selection()` with `if DisplayServer.has_feature(DisplayServer.FEATURE_IME):`; refining mastery uses **`Khí Đạo`** (never bare `"Luyện Khí"`, preventing confusion with Qi Condensation realm).
- **Names & forms of address**: proper nouns are never translated; English reply lines preserve Vietnamese cultivation address forms (`tiền bối`, `đạo hữu`, `sư muội`) per key in the localized line library (user decision 2026-11-22).

| Element | EN Baseline | Max Chars | Expansion (`+40%`) | Overflow Behavior | Priority |
|---|---:|---:|---:|---|---|
| **`C2` Tab Labels** (`Interact`, `Overview`, `Biography`, `Combat`, `Equipment`, `Fate & life`) | `8–11` | `16` | `22` | Single-locale label only; `HFlowContainer` wraps tab row at `<= 1500` px if needed; never truncates | **HIGH** |
| **`C2` / `C3` Standing Line** (realm + stage, sect, rank) | `38` | `56` | `78` | `AUTOWRAP_WORD_SMART` up to 2 lines inside `Who they are` inset; never clips | **HIGH** |
| **`C3` Verb Name** (`Ask for teaching`, `Swear brotherhood`) | `17` | `24` | `34` | Wraps cleanly left of fixed `Will / won't` column | **HIGH** |
| **`C3` Will / Won't Verdict & Reason / Lever** | `48` | `72` | `100` | Verdict (`✓ will accept` / `✗ won't accept`) in fixed min-width column (`140 px`); score reason & lever wrap underneath — **never truncates** | **HIGH** |
| **`C4` Reply Strip** (dialogue line + effect lines) | `90` | `135` | `190` | `AUTOWRAP_WORD_SMART` up to 3 lines (`>= 72 px`, grows safely under `+40%`) | **HIGH** |
| **`C5` Action Bar Buttons** (`Pin`, `Relations`, `Practice fight`, `Travel there`) | `14` | `20` | `28` | `HFlowContainer` wraps into 2 rows at `<= 1500` px or shrinks to icon + short label; never overflows `0.62` width | **HIGH** |
| **`GameWindow.lock_badge()`** (`Locked`) | `6` | `10` | `14` | `16 px` bone on `#2A1A12`/brass pill; grows horizontally to fit | **HIGH** |
| **`C3` Trait Tooltip Title & Effect Line** | `52` | `80` | `112` | Wraps inside `340 px` `TooltipLayer` card; never truncates | Medium |
| **`C3` Tie `State pill` & `W4` `Khí Đạo` Label** | `22` | `32` | `45` | `HFlowContainer` wraps pills; `Khí Đạo` never shortened to `"Luyện Khí"` | Medium |
| **`C3` Section Headings** (`WHO THEY ARE`, `CHARACTER & TIES`, `VERBS`) | `16` | `24` | `34` | Uppercase with `1.35–1.55×` line height for stacked Vietnamese diacritics | Medium |
| **Attitude Band Words** (`Hostile`..`Close`, `Not met`) | `8` | `14` | `20` | Single-word glossary term inside `State pill` | Low |

---

## Acceptance Criteria

Tags: `[GdUnit]` automated test, `[Screenshot]` retained evidence in `production/qa/evidence/`, `[Manual]` QA verification.

**Core Purpose, Shared `CharacterWindow` Host & `ADR-0006` Purity**
- [ ] `[GdUnit]` **Full `GameQuery.character(s, id)` NPC payload**: For a living NPC (met, unmet, or elsewhere), `GameQuery.character(s, id)` (plus `GameQuery.biography(s, id, opts)` for `Biography`) returns deep copies of all 6 mortal / 5 detached Observer tabs' fields (`Interact` `person` block, `Overview`, `Biography`, `Combat`, `Equipment` incl. `W4` `Khí Đạo` & lazy Natal fields, `Fate & life`) with nothing hidden by distance or acquaintance (except mortal Ambition/Route visibility gated strictly to `Friendly >= 30` or fresh `knowledge.rumour_seen[pid]`); leaves `session.to_dict()` and `session.rng` byte-identical, runs zero rating panels, does not add an unmet NPC to `met_list`, and contains zero `WorldDB` references in `src/ui/`.
- [ ] `[GdUnit]` **6-Tab Mortal / 5-Tab Detached Observer NPC Mode & Focus on Open**: Opening `CharacterWindow` for any NPC in Mortal Play / `POSSESSED_SANDBOX` displays all 6 tabs in order (`Interact`, `Overview`, `Biography`, `Combat`, `Equipment`, `Fate & life`), defaults to `Interact`, places initial keyboard focus on the first live verb (or active tab/header when dead or no live verbs exist), and locks all self-mutating controls (`Change`, `Attempt breakthrough`) on the shared tabs; in detached Observer Mode (`player == null`), `Interact` is omitted (`5` tabs total) and `Biography` opens first by default; clicking the player's own name redirects to **5-tab** player mode (`Overview`, `Biography`, `Combat`, `Equipment`, `Fate & life`, no `Interact`).
- [ ] `[GdUnit]` **Performance & Per-Refresh Caching (`ADR-0006`/`0013`)**: Opening `CharacterWindow` on the `person_heaviest` fixture populates in `<= 50 ms` headless (`<= 6` frames / `100 ms` total) with `0` background jobs; `StatSheet.build()` runs once per refresh (cached in non-serialized `GameSession._read_cache`) and `0` times per hover frame.

**M0/M1/M2 System Sync (`ADR-0003`, `ADR-0007`, `ADR-0014`, `BarterWindow`, `W4` `Khí Đạo`)**
- [ ] `[GdUnit]` **`ADR-0003` Power Rating & Structured `Breakdown.to_dict().steps`**: Provisional/Stale ratings display **`~4,210`** (never `?`) with accessible name `"Rating about 4,210, provisional"` / `"stale"`, unrated displays **`—`**, and every stat/rating/attitude/verb tooltip renders structured `Breakdown.to_dict().steps` via `loc.fmt` (zero `Breakdown._fmt()` or `Breakdown.lines()` calls in `src/ui/`).
- [ ] `[GdUnit]` **M1 `Trade` → `BarterWindow` & Uniform Gift/Teaching Guards**: Activating `Trade` emits `open_requested("barter", npc_id)` opening Z6 `BarterWindow` (`width: 0.62`, `1` history step, max 2-level nesting); `Give a gift` visibly refuses `bound: true`, `reserved: true` (`sealing_job`), `consigned: true`, equipped items, spent *Phù Bảo* (`charges <= 0`), and living beasts/colonies, and arms Cancel-first `Confirm in place` (merged if `>= 2` lossy triggers) when gifting unbound `c.natal_item_id`; `Ask for teaching` manual copies stamp permanent `bound: true`.
- [ ] `[GdUnit]` **`W4` NPC Look-Only `Khí Đạo` & `PlaceholderArt`**: The `Equipment` tab shows `Khí Đạo` (`L / 9`) as strictly tooltip-only (click never opens `RefiningWindow`; never prints bare `"Luyện Khí"` as a refining label); missing NPC portraits or trait icons render **`PlaceholderArt`** (magenta stripes + `"PLACEHOLDER"` + tooltip `"PLACEHOLDER · No portrait yet"`).
- [ ] `[GdUnit]` **`ADR-0014` Sparse Ties, Lazy NPC Natal Badge, Dead Snapshot & S11 Stub**: Ties obey `6` / `16` sparse caps and omit lazy-faded `s_now == 0` entries; Core Formation+ NPCs with a Natal Treasure render the top-left `Active +X.X%` / `Paused — unslotted` badge (`<= 30%` tile area) with **`0` `WorldDB` writes**; dead NPCs display `" (died)"`, death banner, greyed verbs, hidden `[Practice fight]`/`[Travel there]`, and retained `[Pin]`/`[Relations]`; S11-compacted dead strangers (`retain_full_years = 10`) and `{gone: true}` records render clean read-only notices with working `<` / `>` history arrows and zero errors.
- [ ] `[GdUnit]` **`ADR-0007` Outliner Pins & `C5` Action Bar**: `[Pin / Unpin]` updates `user://outliner_pins.cfg` and persists via the pre-job `"frontend"` save block; `[Practice fight]` emits `person_fight [id]` (hidden for dead NPCs and beasts); `[Travel there]` appears only when elsewhere & alive and opens Focus Comparison preselected to `Travel`.

**Verbs, Locks, Errors & `EscRouter`**
- [ ] `[GdUnit]` **Verbs, `Will / won't` Levers, & Cancel-First `Confirm in place`**: Eligible verbs show deterministic `✓ will accept` / `✗ won't accept`, score parts, actionable **lever**, and tooltip **decline consequence**; non-bond unmet verbs are hidden while unmet bond verbs show greyed with reason; costed/irreversible verbs arm Cancel-first `Confirm in place` (`[● Cancel]` left focused, `[Confirm]` right, multi-warning merge, zero timeout); timed verbs deduct `time_used` from remaining season focus yield.
- [ ] `[GdUnit]` **Look-Only Lock (`16 px` `lock_badge()`), Busy Guard, & Session Error State**: Whenever `GameSession.pending_blocker().kind != "none"` (`life_over → perk_pick → event → mercy`), all mutating verbs disable with `GameWindow.lock_badge()` (`16 px` bone on `#2A1A12`/brass, zero raw OS emoji) while reading stays live; while `BackgroundCall` runs, host-owned `TooltipLayer.busy: Callable` returns `true` (`CharacterWindow` never assigns a `bool`) and `0` session reads occur; when `GameSession.interact()` returns `ok: false` or `BackgroundCall.finish()` returns non-`Dictionary`, `C4` Reply strip (persistent, `LIVE_ASSERTIVE`) and a `2.0 s` `Refusal note` surface the error with zero state mutation and view refreshed.
- [ ] `[GdUnit]` **`EscRouter` Tooltip-First Unwind & Navigation**: Pressing `Esc` peels strictly one layer per press (`focus == "tooltip"` → `tooltip_open` → `Inline chooser` → `Confirm in place` → close panel returning focus to opener); `V` focuses `VERBS`; right-click on a person opens their `VERBS`, elsewhere is a no-op; `LT / RT` steps the active tabs (6 mortal / 5 detached Observer, wrapping).

**Layout, Accessibility, Motion & Localization (`+40%` `en_PSEUDO`)**
- [ ] `[Screenshot]` **Dual-Resolution (`0.62` Width), Compact Fold (`<= 1500` px) & `UiScale`**: Retained screenshots in `production/qa/evidence/` at `1280 × 720` (`75%` and `100%` scale, `794 px` width, single-column compact fold) and `1920 × 1080` (`100%` and `150%` scale, `1,190 px` width) across `Interact`, `Biography`, and `Equipment` verify `SCROLL_MODE_SHOW_NEVER` zero horizontal scrollbars, Art Bible §7.11 type scale (`hud.md:826`, incl. `16 px` `GameWindow.lock_badge()`), `#0B0D10`-backed §7.5 element chips, dark-tinted `State pill`s on parchment, zero banned contrast pairs, and zero clipping.
- [ ] `[Screenshot / Manual]` **Colourblind, Reduced Motion & AccessKit / NVDA**: Greyscale and Coblis red-green screenshots preserve 100% distinction for attitude, `Will / won't`, elements, and ties; Reduced Motion (`setting` OR `DisplayServer.accessibility_should_reduce_animation() == 1`) makes all transitions `0 ms` and omits the `+3` chip; `Control.accessibility_live` uses `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE`; Track 2 / Release QA NVDA pass confirms numbered `C1–C5` reading order, verb verdicts/reasons, and reply announcements.
- [ ] `[GdUnit / Screenshot]` **Localization `+40%` `en_PSEUDO` & `ADR-0010` DI**: Running `en_PSEUDO` (`+40%` `««...»»`) and `vi` produces zero `[MISSING:...]` keys, zero clipped tabs, standing lines, verb reasons, `C4` replies, or `C5` buttons at `1280 × 720`, enforces `1.35–1.55×` Vietnamese uppercase line height, and passes static scan confirming 100% dependency-injected `loc.t()`/`loc.tn()`/`loc.fmt.*` (zero bare `tr()` or `TranslationServer.translate()`).

---

## Open Questions

| # | Question | Owner | Deadline | Resolution |
|---|---|---|---|---|
| 1 | **Player Journey map (`design/player-journey.md`)**: Author `design/player-journey.md` from `.agents/docs/templates/player-journey.md` so `Journey Phase(s)` and cross-screen emotional arc link directly to a ratified journey document. | `ux-designer`, `game-designer` | Before Vertical Slice gate | Open — tracked across all UX specs (`hud.md`, `refining-window.md`, `talisman-screen.md`). |
| 2 | **Verb System Implementation Epic**: Full NPC verb records, acceptance score formulas, levers/decline consequences, `GameQuery.person_verbs(s, id)`, and `GameSession.interact(npc_id, verb_id, params)` (`npc-interaction-dialogue.md`) remain to be built beyond live `Greet`. | `gameplay-programmer`, `ui-programmer` | M1/M2 NPC Interaction Epic | Open — `CharacterWindow` `Interact` tab layout, `Trade` → `BarterWindow` entry, and states are locked here ready for implementation. |
| 3 | **Live NVDA Screen-Reader Pass**: AccessKit APIs (`AccessibilityServer.LIVE_*`, tri-state `== 1`) are verified on Godot 4.7.1 (`ADR-0005` Probe #4); live NVDA pronunciation of Hán-Việt terms and nested `LinkButton` traversal inside `Breakdown` tooltips await the Track 2 / Release QA pass (ruling A2). | `ux-designer`, `qa-tester` | Track 2 / Release QA Gate | Open — tracked alongside `accessibility-requirements.md` OQ #4. |
