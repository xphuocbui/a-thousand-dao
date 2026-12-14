# HUD Design

> **Status**: **Approved 2026-11-22** (lean `/design-review` round 6, after full rounds 1–4 and lean round 5; history in `design/gdd/reviews/hud-review-log.md`) **Changed after approval, 2026-11-22 (user request):** map bubbles, elements 30–32 (Map bubbles); lean round 7 NEEDS REVISION (16 fixes applied), lean round 8 NEEDS REVISION (2 fixes applied), **lean round 9 APPROVED**, all the same day. **Changed after approval, 2026-11-22 (person window, `design/ux/person.md`):** current places for people bubbles and pins, the share of the season left in the Focus preview, numbers follow the language, gamepad X on a person; lean round 10 NEEDS REVISION (fixes applied), **lean round 11 APPROVED**. **Changed after approval, 2026-11-23 (user request):** grand-strategy resource boxes in the top bar (linh thạch, lifespan, cultivation, rating, renown, sect contribution; elements 2, 8, 10, 33–35); realm, cultivation and lifespan move up from Z3, which keeps the portrait; a Borders toggle on the map (element 13; provinces as a drawing layer only); lean round 12 NEEDS REVISION (3 blocking, 7 recommended, all applied); lean round 13 NEEDS REVISION (1 blocking: the alert row's width; 6 recommended; all applied); **lean round 14 APPROVED** (0 blocking; 5 recommended, applied). **Changed again 2026-11-23 (user request: "similar to Paradox games", CK3/EU4 layout picked):** one carved strip with the resources from the left in brass icon sockets, a date cartouche with season icons on the right, the alert row below the bar; lean round 15 NEEDS REVISION (1 blocking: the alert row's zone; 4 recommended; all applied); lean round 16 NEEDS REVISION (1 blocking: a stale order note; 4 recommended; all applied); **lean round 17 APPROVED** (0 blocking; 3 recommended, applied). **Changed again 2026-11-23 (user request):** one continuous map zoom with a transition band between the paper map and the relief, and the political map (sect territory, great sects' names) automatic at continent zoom (Map zoom and the political map); lean round 18 NEEDS REVISION (2 blocking: the mode rule and the border grammar; 6 recommended; all applied); lean round 19 **APPROVED** (0 blocking; 6 recommended, applied). Then (user): momentum zoom, gliding jumps and pan inertia; borders drawn as smoothed lines; lean round 20 **APPROVED** (0 blocking; 8 recommended, applied). **Amended 2026-12-02 (Great Projects #49, updated 2026-12-03 per user UX review):** unified borderless Style-G cream-and-sepia woodblock landmark silhouettes (`gp_<kind>.png`) on both the far paper map and the near relief map (zero dark circular stage photos, zero floating UI boxes or text pills), and Chronicle `great_project_*` news hooks.
> **Author**: user + ux-designer
> **Last Updated**: 2026-12-14 (Observer Mode & World Chronicle `#50`/`#51` sync: `Z1` Observer Top-Bar & `POSSESSED_SANDBOX` compact fold, `Z3` Spotlight Strip, `Z4` Traveler toggle, `O` Watchlist / `F1`/`?` Wiki hotkey sync, `Esc` Observer priority ladder — see `design/ux/observer-and-chronicle.md`)
> **Platform Targets**: PC (Steam / Epic); keyboard and mouse; gamepad partial (from `.claude/docs/technical-preferences.md`; `project.yaml` has no `platform` block)
> **Template**: HUD Design
> **Reviews**: `/ux-review` 2026-11-22 (headless Sonnet): NOT ASSESSED (no accessibility tier), 0 blocking, 6 advisory; all 6 fixed the same day (edge margin, Must Show vs MUST KEEP, area budget, M / Tab / F6 keys, performance criterion, split criteria). Round 2 2026-11-22 (headless Sonnet, after the tier was committed): **APPROVED**, 0 blocking, 5 advisory; 1–4 fixed the same day (committed tier cited, rebindable keys, colourblind mode and brightness in settings, End turn hold-or-confirm); 5 (Z2 budget at 1280×720) is checked on the first build screenshot
> **Scope**: the main map screen (the game board) and its chrome, plus the window, tooltip and turn rules every other screen follows
> **Reference**: Crusader Kings III's map, window and nested-tooltip model (user, 2026-11-21); Civilization's end-turn flow for the season turn; `design/gdd/great-projects.md` (`#49`, R2 `full` APPROVED `04591bb57`) for Great Project map overlays and Chronicle news hooks

---

## HUD Philosophy

**The map is the game board; everything else is a window on it.** The game is a world sim played on the continent map,
like CK2 and CK3. The map stays on screen almost all the time. The player reaches everything else through buttons and
through the people, places and things on the map. The HUD is **information-dense on demand**: a few readouts are always
visible, and everything else is one hover or one click away. Nothing is hidden: every number can explain itself
(Pillar 2, *Every Number Is Bounded and Visible*).

**Rules every later screen follows**

1. **Seasons are turns, as in Civilization.** In each season the player:
   - picks one season focus: cultivate, brew, explore, a mission, travel, and so on;
   - does any number of free actions around it: trade, talk, plant and harvest, equip, spend Đạo Đồ points, manage the
     abode;
   - then presses **End turn**, which resolves the focus and the world tick.

   There is no pause-and-play and no speed control. Commands that span several seasons (closed-door cultivation, long
   journeys) confirm first, then run their End turns in one go. *(User decision 2026-11-21, option A. Today's code passes
   the season inside each timed action, `src/gameplay/session/game_session.gd` `_pass_season`; the UI build splits
   choosing the focus from ending the turn. Time & Turn #4 keeps its per-season rates.)*
2. **End turn can be blocked.** An event or decision that needs an answer blocks End turn until the player answers it.
   The button names what's waiting. *(Matches today's code, which refuses timed actions while an event is pending.)*
   **While a blocking event waits, the player can look but not change** (user decision 2026-11-22), so nobody changes
   their build to dodge an event they have already seen. *Allowed:* opening any window, the map, the wiki and
   tooltips; pinning; choosing next season's focus; saving. *Locked until the event is answered* (and still locked
   while its card is minimised): equipping and unequipping, using pills and other consumables, spending Đạo Đồ points,
   changing technique slots, the formation editor, trading, gifts and other verbs that change a person, planting and
   harvesting, free brews (Capability #10's extra brew) and abode changes. A locked control shows a lock mark and its
   tooltip says why; on a full screen it is shown the same way. *(Today's code allows
   these free actions with an event pending, `_guard(false)`: a dependency on the session code.)*
3. **Windows, not menus.**
   - **Panels over the map:** the character sheet, a person card with traits, a place, a sect, inventory,
     relationships, journal, rankings, news.
   - **Their own full screens:** the cave abode, fight (`design/ux/fight-screen.md`), Đạo Đồ, brewing, the formation
     editor, tribulation, succession.
   - Windows link to each other: a name in one window opens that person's window. Back and forward history connects
     them.
4. **Hover anything for information.** Words, people, items, places and numbers all have a tooltip. Tooltips nest: a
   highlighted concept word inside a tooltip opens its own tooltip. A tooltip locks in place after a short delay or on a
   middle click, so the player can move onto it. Every number's tooltip is its Breakdown (its sources and any cap that
   applies). The key fact, such as a cost, a penalty or a risk, always sits in the first tooltip, never a level down.
5. **An in-game wiki** holds the reference material: the traits catalogue, Effects, modifiers, herbs, rules and the
   Codex. Highlighted concept words link to their wiki page.
6. **Right-click a person for their actions.** On the map or in any window, right-clicking a person opens their
   interaction verbs (NPC Interaction & Dialogue).

---

## Information Architecture

### Full Information Inventory

Gathered 2026-11-21 from the UI Requirements sections of 28 of the 31 system GDDs in `design/gdd/` (game-concept,
systems-index and gdd-cross-review are not systems). `sects.md`, `npc-traits.md` and `npc-traits-catalogue.md` have no
such section; the user confirmed sects and NPC traits need screens and the traits catalogue goes to the in-game wiki.
Items are what the **map screen** must carry or lead to; the detail inside each window belongs to that window's own UX
spec.

### Categorization

Approved by the user 2026-11-21, group by group. **Must Show** = always on screen; **Contextual** = appears when
relevant; **On Demand** = the player opens it; **Hidden** = never shown as text.

**Group 1: the character's readouts**

(Since 2026-11-23 realm, stage and level, the cultivation bar and lifespan show as top-bar resource boxes, elements 8 and 10, not in Z3.)

| Item | Category | Source |
|---|---|---|
| Realm, stage, level (the layer, tầng, in Luyện Khí) | Must Show | canh-gioi.md |
| Cultivation bar: progress; rate per season and seasons to the next level and the bottleneck on hover | Must Show | canh-gioi.md, cong-phap.md |
| Lifespan: age / lifespan (thọ nguyên) | Must Show | canh-gioi.md, living-world-tick.md |
| Health, linh lực | Contextual: a small bar shows when below full | combat-defence.md, character-stats.md |
| Heart demon, toxicity, vitality bands | Contextual: an icon on the portrait once past a band | character-stats.md |
| Power number (rating) | Must Show: a top-bar box (since 2026-11-23); the realm rank ("12th of 835 Trúc Cơ") on hover | power-rankings.md |
| Renown (danh vọng) | Must Show: a top-bar box (user, 2026-11-23) | character-stats.md (merit, incense, renown) |

**Group 2: resources and the turn**

Since 2026-11-23 (user) the character's readouts and resources show as **resource boxes** on the top bar, grand-strategy style (element 2's form): linh thạch, lifespan, cultivation (realm, level, progress and the rate here), rating, renown, and sect contribution while in a sect.

| Item | Category | Source |
|---|---|---|
| Linh thạch | Must Show | regional-economy-trade.md, item-database.md |
| Sect contribution (cống hiến) | Contextual: a top-bar box while the player is in a sect | sects.md |
| Season and year | Must Show | Time & Turn #4 |
| Season focus chosen, and the End turn button (blocked state names what's waiting) | Must Show | HUD Philosophy rules 1–2 |
| Unspent Đạo Đồ points | Contextual: a badge on the Đạo Đồ button when above 0 | dao-do.md |
| Multi-season command progress (closed door: years left) | Contextual | living-world-tick.md rule 17 |

**Group 3: the map**

| Item | Category | Source |
|---|---|---|
| The player's bubble (element 30) and the current place's name | Must Show | travel-map.md |
| The abode bubble (element 31) | Contextual: when the player has a home | cave-abode.md |
| Area bubbles: what can be done at nearby known places (element 32) | Contextual: region zoom only | travel-map.md, regional-economy-trade.md, sects.md, quests.md, npc-relationships.md, spirit-herbs.md |
| Places, sect seats, cities and region borders at region and continent zoom, with a legend | Must Show (the map is the board); region borders behind the Borders toggle (element 13), on by default | travel-map.md |
| Route preview when hovering or choosing a destination: seasons, danger, encounter chance, teleport fee | Contextual | travel-map.md (`route`) |
| Map modes: terrain, sect territory, qi density by element, prices last seen, specialties, danger, known people | On Demand (buttons) | travel-map.md, regional-economy-trade.md, trade-goods.md, npc-relationships.md |
| Place stat block (qi layers, the character's match and density) | On Demand (place tooltip and place panel) | travel-map.md (`place`) |
| The active clue's search area | Contextual | travel-map.md (`search`) |
| Great Project far-map borderless woodblock landmark symbol (element 36) | Contextual: continent zoom only, intact Stage-`N_k` monuments | great-projects.md (`#49`) |
| Great Project near-map Style-G woodblock landmark silhouette (element 37) | Contextual: region zoom only, `stage >= 1` (`standing_state != "unbuilt"`) | great-projects.md (`#49`) |

**Group 4: alerts** — a CK3-style row of icons on the top bar: hover for detail, click to open the window it concerns,
right-click to snooze until next season.

| Item | Category | Source |
|---|---|---|
| Breakthrough ready, or the bottleneck panel at great perfection | Contextual alert | canh-gioi.md |
| Herbs matured or Frozen; abode upkeep short or works fading; rent due | Contextual alert | spirit-herbs.md, cave-abode.md, travel-map.md |
| Quest deadline at risk; favours owed or presented; loans due | Contextual alert | quests.md, npc-relationships.md, npc-interaction-dialogue.md |
| Advisor warnings: toxic pill, heart demon before Nascent Soul, unused glimpse, a herb that can't grow at home | Contextual alert, snoozable | character-stats.md, dao.md, spirit-herbs.md |
| Great Project major completion (`great_project_completed`) or player-Patron setback (`great_project_setback` where `is_patron == true`) | Contextual alert, snoozable; one-click jump routed by `holder_kind`: opens `AbodeScreen` scrolled to `Monument` (`jump_to("monument")`) when `holder_kind == "player"`, otherwise glides camera to `place_id` (`region_zoom_px`) and opens `ProvinceWindow` `P3 Works` (`focus_place_id`) | great-projects.md (`#49`) |

**Group 5: what each season brings**

| Item | Category | Source |
|---|---|---|
| Season summary after End turn: the focus's result, up to 3 news lines, herbs matured, upkeep paid | Contextual: a window that opens after End turn | living-world-tick.md, spirit-herbs.md, cave-abode.md |
| Seclusion digest after a multi-season command (totals, at most 12 lines grouped by person) | Contextual (replaces the summary) | living-world-tick.md rule 17 |
| Event card: a centre window; options with costs, checks and odds | Contextual; blocks End turn | event-engine.md |
| Quest offer: as an event or from a place's board | Contextual | quests.md |
| News log; stories panel (including localized `great_project_*` Chronicle entries with jump links) | On Demand | living-world-tick.md, event-engine.md, great-projects.md (`#49`) |

**Group 6: windows behind buttons** (all On Demand)

| Window | Opens as | Source |
|---|---|---|
| Character sheet: talents, root, techniques, stats with Breakdowns, craft masteries, resistances, power | Panel over the map | character-stats.md, linh-can.md, cong-phap.md, combat.md, modifiers.md |
| Inventory and equipment | Panel | item-database.md |
| Relationships and the known list | Panel | npc-relationships.md, npc-interaction-dialogue.md |
| NPC screen with traits (from a person card) | Panel | npc-interaction-dialogue.md, npc-traits.md |
| Sect screen | Panel | sects.md |
| Rankings | Panel | power-rankings.md |
| Journal and quests | Panel | quests.md |
| Places (every known place as a list; the keyboard and screen-reader path to the map) | Panel | travel-map.md |
| Market and trade (at a market only) | Panel | regional-economy-trade.md, trade-goods.md |
| Wiki and Codex (traits catalogue, Effects, modifiers, herbs, rules, Lives) | Panel | codex-karmic-carryover.md, npc-traits-catalogue.md, effects.md, modifiers.md |
| Đạo Đồ; the Dao list and graphs | Full screen | dao-do.md, dao.md |
| Cave abode (fields, arrays, works) | Full screen | cave-abode.md, spirit-herbs.md, formations.md |
| Brewing | Full screen | alchemy.md |
| Formation diagram editor | Full screen | formations.md |
| Fight | Full screen | combat.md, `design/ux/fight-screen.md` |
| Tribulation | Full screen | thien-kiep.md |
| Succession (on death) | Full screen | codex-karmic-carryover.md |

**Group 7: hidden**

| Item | Why | Source |
|---|---|---|
| The world tick itself (no control; the player sees its news) | The world runs on its own | living-world-tick.md |
| The world seed's ledger; hidden tiles | Secrets stay secret | world-generation.md, travel-map.md |
| Debug-only views: the true map, the money ledger, event validator warnings | Testing tools, debug terminal only | travel-map.md, regional-economy-trade.md, event-engine.md |

**Philosophy check** (recounted 2026-11-23; confirmed 2026-12-02 after adding contextual Great Project map overlays 36–37): 9 Must Show *information* items (the cultivation box: realm, stage, level, progress and the rate here; lifespan; linh thạch; rating; renown; season and year; focus and End turn; marker and place (two elements, 17 and 30); the map). HUD Element Specifications adds 3 *controls* that are also always on screen (wiki and menu, window buttons, portrait), so with the marker-and-place item counting as two, **13 elements are Must Show** (elements 2, 3, 4, 5, 7, 8, 10, 14, 15, 17, 30, 33, 34). This fits "information-dense
on demand".

**Terms:** *Must Show* means on screen at the base layout. *MUST KEEP* (Information Hierarchy) means it never drops,
even in the compact layout. A Must Show control can be SHOULD KEEP: it stays on screen but may shrink (window buttons
lose their labels) when space runs short.

---

## Layout Zones

Arrangement A, "CK3 classic" (user choice 2026-11-21, over a Civ-style and a portrait-corner arrangement). Base layout
1920×1080 (16:9). The map fills the screen behind every zone. **Safe zone:** PC has no TV safe area; every zone keeps a
16 px margin from each screen edge (`edge_margin`).

```
+--------------------------------------------------------------+
| Z1 (◆)1,240▲30│(⧖)136y│(☯)TrucCo3 62%▲4│(⚔)1,512▲8│(★)340│(宗)85 ╒✿Ha,y3╕W≡|
|                    [!][!][!]  (alert row, below the bar)           |
+--------------------------------------------------------------+
| Z6 panel (opens over |                                 | Z2   |
|    the map, left)    |                                 | [Ch] |
|  < >  Character      |          Z7 event card /        | [In] |
|  ...                 |          season summary         | [Re] |
|                      |          (centre)               | [Se] |
|                      |                                 | [Qu] |
|                      |             M A P               | [Rk] |
|                      |                                 | [Nw] |
|                      |                                 | [Pl] |
|                      |                                 | [ĐĐ] |
|                      |                                 | [Ab] |
|                      |                                 |------|
|                      |                                 |outli-|
|                      |                                 | ner  |
| Z3 +--------+            Z4 [terrain][sect][qi][price][bdr] +----+
|    |portrait| (health, linh lực bars) | Z5 focus: [Cultivate▾]|
|    +--------+ (band icons)            |    [   END TURN    ]  |
+--------------------------------------------------------------+
```
(Numbers in the wireframe use the English format; the Vietnamese UI shows 1.240, Localisation. Z1's boxes, left to right: linh thạch, lifespan left, cultivation, rating, renown, sect contribution (in a sect); the glyphs stand for the painted icons.)

| Zone | Where | Holds |
|---|---|---|
| **Z1 Top bar** | Full width, top: one continuous carved strip (art bible 7.13), `top_bar_height` high | Grand-strategy layout (CK3/EU4; user pick 2026-11-23). Left: the resource boxes as one **left-anchored** group (elements 2, 10, 8, 33, 34, 35, left to right; the contextual sect contribution box is last, so its appearing or leaving never moves the others), separated by brass dividers. Right: the date cartouche (element 3), then the wiki (`[?]` / `F1`) and the game menu (`≡`) (CK3 keeps these bottom-right; here Z5 is reserved for the turn). The date cartouche may hang below the strip by at most `cartouche_overhang` (12 px); Z2 starts below that (its top is `edge_margin` + `top_bar_height` + 20), and Z1a, centred and sized to its icons, never reaches past the smaller of Z2's left edge and the cartouche's left edge (it shifts left, then folds alerts, before it would). **Z1a, below the bar** (part of Z1: it counts in Z1's area for `chrome_share_max` while shown, and stays with Z1 on full screens): the alert row (element 1), centred in the space between Z6's width and Z2, `alert_row_height` high and `alert_row_gap` below the strip, only while alerts are open. **Observer / Sandbox adaptation (`design/ux/observer-and-chronicle.md` Surface 2 & 4):** when `observer_mode == true`, Z1 replaces mortal resource boxes with the **Observer Clock Top-Bar** (`Pause / +1 / 1× / 4× / 10× / ⏭ Run Until…`, Watchlist `O`, World Legends `L`, *Thiên Đạo* `G`, Sandbox seal) and Z1a hosts the non-blocking **Coalesced Season Pause Banner** / **Fast-Forward Recap** anchored at config-driven `y = edge_margin (BAR_TOP) + top_bar_height + alert_row_gap` (`16 + 56 + 6 = 78 px` from `assets/data/ui_hud.json` & `map_screen.gd:14557, 14567`, pill `y = 78..114 px`, `0 px` overlap vs `Z1` `16..72 px` and `Z6` `offset_top = 80` because the docked pill sits horizontally inside `[Z6_right + 8, right_dock_left - 8]`; expanded width `clamp(vw * 0.54, 480, 780)` when Z6 is closed, auto-docking when Z6 or the God Drawer is active to a `36 px` compact resume pill centered strictly inside the open live-map corridor `[Z6_right + 8, right_dock_left - 8]`, compacting to `<= 240 px` when the corridor is `< 360 px` and `<= 180 px` clear of the `Z1` cartouche overhang or using the cartouche-cleared fallback `y = edge_margin + top_bar_height + cartouche_overhang + alert_row_gap` = `16 + 56 + 12 + 6 = 90 px` (`y = 90..126 px`, matching `map_screen.gd:9074`) when `Z6` is `794 px` with Drawer closed, guaranteeing strictly `0 px` overlap at `1280×720`). In `POSSESSED_SANDBOX` below `1600×900` (specifically `vw < 1360`, including `1280×720`, where `Z1`'s inner `bar` `HBoxContainer` has `1,228 px` usable width after `offset_left = 12` and `offset_right = -8` per `map_screen.gd:1417-1418`), `_box_power` and `_box_renown` fold to icon-only **`48 px`** (`resource_box_icon_width`, already supported by `map_screen.gd:2721-2725`, recovering `2 × 64 = 128 px` from the `~1,212–1,232 px` live `MORTAL_PLAY` bar) while the `⛨` Sandbox seal indicator folds directly into ONE compact `44 px` `✦` Sandbox Menu button alongside `[Detach]`, `[Thiên Đạo]`, and `[Legends]` (+ `8 px` gap = `+52 px`), bringing Z1 to **`~1,136–1,156 px <= 1,228 px`** (`~72–92 px` true free margin in both EN and VI with zero uncounted widgets and zero overflow or clipping of `[≡]` or the Date Cartouche) |
| **Z2 Right column** | Right edge | **12 shipped `ui_windows.json` window buttons**: Character (`C`), Inventory (`I`), Relationships (`R`), Sect (`S`), Province (`V`), Quests (`J`), Rankings (`K`), News (`N`), Places (`P`), Đạo Đồ (`D`), Abode (`A`), Codex (`X`) — plus runtime-injected Economy (`E`, `map_screen.gd:7476-7488`) and **`World Legends` (button `"Lg"`, hotkey `L`)**. Below them, the **outliner**: pinned people, places and quests, collapsible. In detached Observer Mode (`player == null`), **7 shipped world/reference buttons + `Lg` World Legends = 8 buttons** are shown (`Sect S`, `Province V`, `Rankings K`, `News N`, `Places P`, `Codex X` [read-only browse, zero `CodexStore` writes per `#50` Rule 3], `Economy E`, plus `World Legends` [button `"Lg"`, hotkey `L`]; **6 player-only buttons hidden**: `Character C`, `Inventory I`, `Relationships R`, `Quests J`, `Đạo Đồ D`, `Abode A`) + Watched Quick-Dock, collapsing automatically from its `107 px` 2-column compact icon rail (`4×2`, `161 px` H) to a `52 px` 1-column slim icon rail (`8×1`, `325 px` H) whenever the `340 px` God-Mode Drawer opens `< 1600 px` (`design/ux/observer-and-chronicle.md`). In `POSSESSED_SANDBOX`, all 12 `ui_windows.json` buttons + `Economy (E)` + `World Legends (Lg)` (`14` buttons + compact Outliner toggle = `15` slots) fit inside the `107 px` 2-col compact rail (`325 px` H above `Z5`); when the `340 px` God-Mode Drawer opens `< 1600 px` while `Z5` (`y = 596..704 px`) is visible, `Z2` collapses to a `52 px` 1-col slim rail whose `14` window buttons shrink to **`32 px` button height + `2 px` separation** (`14 × 32 + 13 × 2 = 474 px` → `y = 88..562 px`, leaving **`34 px` clear above `Z5`** while honoring the `>= 32×32 px` hit-target floor; Outliner collapsed/via `O`) |
| **Z3 Portrait cluster** | Bottom left | The player's portrait (click: character sheet). Contextual: health and linh lực bars, band icons. (Realm, cultivation and lifespan moved to Z1's boxes, 2026-11-23.) **Observer Mode (`player == null`, `design/ux/observer-and-chronicle.md` Surface 3.3):** reclaimed by the collapsible **Spotlight Strip** showing up to `4` featured watched cultivator medallions with `[⌖ Follow]` camera tracking (`]` cycle hotkey) |
| **Z4 Map controls** | Bottom centre | Map mode buttons; **Region view** (a glide to `region_zoom_px` around the player; on the region side it reads Continent view and glides back to the fit); the zoom buttons (+ and −, and a fit button that returns to the whole continent); the Borders toggle (it stays its own button when the compact layout folds the map modes into a dropdown); and the **Travelers** overlay cycle/dropdown (`Off / Watched / Arc Leads / Elites`, persisted per mode in `save["frontend"].map_traveler_filter.{mortal, observer}`, `design/ux/observer-and-chronicle.md` Surface 7.2) |
| **Z5 Turn block** | Bottom right | The season focus selector, the End turn button (a blocked state names what's waiting), progress of a multi-season command |
| **Z6 Panel area** | Left, about ⅓ of the width, over the map; from the bottom of Z1 to the top of Z3, so it never covers the portrait cluster | One panel at a time: character, person, place, sect and so on. Back and forward arrows step through the window history (the last `history_max`, 20, windows, like a browser: opening a new window after going back drops the forward entries); opening a name inside a panel replaces the panel |
| **Z7 Centre windows** | Centre of the map area; with a panel open, centred in the space right of Z6, so the two never overlap. A temporary overlay: its width is capped by `centre_width_max` and its height by the viewport minus Z1 and a fixed reservation for Z1a (`alert_row_gap` + `alert_row_height`, reserved whether or not alerts are open, so a window never resizes when the first alert appears), minus the tallest bottom zone (Z3, Z4 or Z5) it overlaps horizontally, minus 2 × `edge_margin`, scrolling inside when the content is taller (option buttons stay pinned below the scroll); one Z7 window shows at a time, the rest wait in order (a comparison opened while a blocking event card is up replaces it for the moment: the card is minimised); it does not count toward `panel_share_max` | Event cards, the season summary, quest offers, the multi-season confirm dialog. An event card can be minimised to its alert to look at the map first, but it still blocks End turn |
| **Tooltip layer** | Above everything | Nested, lockable tooltips (HUD Philosophy rule 4) |

**Full screens** (Đạo Đồ, abode, brewing, formation editor, fight, tribulation, succession) replace the map and all
zones except Z1: the top bar stays visible, with its Z1a alert row centred on the viewport (Z2 and Z6 are hidden).
There an alert opens only what can show over the full screen (its event card or another Z7 window, as an overlay); an
alert whose window is a panel is tooltip-only until the player is back on the map. Each has a back button to the map;
its focus order is Z1, Z1a, the back button, then the content. A full screen with uncommitted edits (a planned Đạo Đồ path, an unsaved formation layout) asks
before leaving: keep, discard, or cancel. An event that fires on a full screen opens as a modal overlay on it, with the
Z7 rules. **Exception:** the fight and tribulation screens hide the top bar too, and succession has no back button
(there is no map until the next life begins); they are context-only screens with no exit mid-fight, and the fight spec's
own header replaces it (user decision 2026-11-21). The fight screen keeps its own spec (`design/ux/fight-screen.md`);
its play/pause and 1×/2×/4× controls set **replay speed** and are not game time, so they do not conflict with HUD
Philosophy rule 1.

---

## HUD Element Specifications

What sits on the map screen. The contents of each window belong to that window's own UX spec. Approved by the user
2026-11-21; elements 23–28 added 2026-11-22 (full design review item 6), 29 after the re-review, 30–32 after approval at the user's request; elements 6 and 32 and the Focus preview changed
after approval for the person window (2026-11-22, lean rounds 10–11); elements 36–37 added 2026-12-02 for System `#49` Great Projects (`design/gdd/great-projects.md`).

| # | Element (zone) | Category | Shows | Form | Updates | Animation |
|---|---|---|---|---|---|---|
| 1 | Alert row (Z1a, below the bar, centred) | Contextual | One icon per open alert (Information Architecture, Group 4); hover: detail, click: opens the window concerned, right-click or Delete on a focused alert (gamepad X): snooze until next season; the row holds at most `alerts_shown_max` icons (`alerts_shown_max_compact` in the compact layout) and never more than fit in Z1a's width (between Z6's width and Z2); blocking alerts come first and are never hidden: those that do not fit fold into their own "+N !" icon, drawn with the blocking frame and always shown, whose tooltip lists them; the non-blocking rest fold into "+N" | Icon row, newest left | When a season resolves, or when an action changes a condition | A new icon slides in once; no pulsing |
| 2 | Linh thạch box (Z1) | Must Show | Amount held; change: what the last resolution did (▲ / ▼ with sign); hover: the season's income and costs; click: inventory | Resource box | Event-driven | The number ticks to its new value; a brief flash on a loss |
| 3 | Season and year (Z1, the date cartouche) | Must Show | The season's painted medallion and "Xuân, year 3"; hover: the date and seasons per year | A hanging rosewood cartouche with the season icon and text | On End turn | Changes in step with End turn |
| 4 | Wiki and menu (Z1) | Must Show | The wiki (`[?]` / `F1`) opens the wiki panel; `≡` opens save, settings and quit | Two icon buttons | Static | None |
| 5 | Window buttons (Z2) | Must Show | 12 shipped `ui_windows.json` buttons (`C` Character, `I` Inventory, `R` Relationships, `S` Sect, `V` Province, `J` Quests, `K` Rankings, `N` News, `P` Places, `D` Đạo Đồ, `A` Abode, `X` Codex) + runtime `E` Economy + `World Legends` (button `"Lg"`, hotkey `L`); badges such as unspent Đạo Đồ points or unread news | Icon buttons with number badges | Event-driven | A badge pops once when it appears |
| 6 | Outliner (Z2) | On Demand (collapsible) | Pinned people (where they are now; changed 2026-11-22, `design/ux/person.md`), places, quests (seasons left) | List; a click centres the map or opens the window | On End turn | None |
| 7 | Portrait (Z3) | Must Show | The player; hover: name, root line; click: character sheet | Portrait frame | On a realm change | None |
| 8 | Cultivation box (Z1) | Must Show | "Trúc Cơ 3" ("tầng 7" in Luyện Khí) and the % to the next level, with a thin progress strip under its text; change: ▲ the progress per season if the player cultivates **at the current place** (density and match here); hover: the rate-per-season Breakdown, seasons to the next level and to the bottleneck, and how this place compares with the abode; click: character sheet | Resource box, double width | On End turn; on a move (the rate) | Short glow on a breakthrough; the bar fills over `motion_slow` after End turn |
| 9 | (Merged into element 8, 2026-11-23) | — | The cultivation bar is the bar inside the cultivation box | — | — | — |
| 10 | Lifespan box (Z1) | Must Show | Years left ("136 y"); change: shown only when lifespan was gained or lost by something other than time (▲ 50 y after a breakthrough), never the season's own passing; hover: age / lifespan and the lifespan Breakdown; click: character sheet | Resource box | On End turn | Turns amber with an hourglass mark when `lifespan_warn_share` (10 %) or less of the lifespan is left |
| 11 | Health and linh lực (Z3) | Contextual | Only when below full | Thin bars under the portrait | Event-driven | Fade in and out |
| 12 | Band icons (Z3) | Contextual | Heart demon, toxicity or vitality once past a band; hover: the band and its effect | Small icons on the portrait | On End turn | Fade in |
| 13 | Map modes and zoom (Z4) | On Demand | Terrain, sect territory, qi by element, prices last seen, specialties, danger, known people; one continuous zoom with a transition band between continent and region zoom (+ and −, the wheel, the fit button and 0, R3 on the gamepad, and Region view; Map zoom and the political map); a **Borders** toggle: **region borders**, a thin plain ink line along the 20 regions over the painted map, in every mode, on by default, a player setting (one for all saves) (the user's "provinces" are this drawing layer only; tiles stay the rule unit, user 2026-11-23). Where the holding great sect changes, the border is a bold ink line instead (Map zoom and the political map: one border grammar for sect territory) | Toggle buttons; the active one lit | Player-chosen | The map cross-fades between modes |
| 14 | Season focus selector (Z5) | Must Show | The chosen focus; a click opens the focus comparison (element 29) | Button | Player-chosen | None |
| 15 | End turn (Z5) | Must Show | "End turn: <focus>"; armed: "Confirm end turn"; blocked, in this order of precedence: "Event waiting: <title>", "Check focus: <reason>", "Checking focus…"; a click (or Enter) on a blocked button opens the blocker; label changes are announced; a non-blocking reminder pip when Đạo Đồ points are unspent or a matured herb waits, with the details in its tooltip | Large button | Event-driven | A gentle glow when ready; none when blocked |
| 16 | Multi-season progress (Z5) | Contextual | "Closed door: year 2 of 5", and Stop (takes effect at the next season boundary) | Bar + text | Each simulated season | Steady fill |
| 17 | Current place name (map) | Must Show | The name of the place the player is at, beside their bubble (element 30); hover: the place tooltip | Map label | On a move | Moves with element 30 |
| 18 | Route preview (map) | Contextual | Hovering a place draws the route: seasons, danger, encounter chance, teleport fee | Line on the map + tooltip | On hover | Draws from the marker outwards |
| 19 | Clue search area (map) | Contextual | The active clue's area; seasons spent | Shaded area | On End turn | None |
| 20 | Panel frame (Z6) | On Demand | Title, back and forward arrows, close | Frame | — | Slides in from the left over about 0.15 s |
| 21 | Centre window frame (Z7) | Contextual | Event card, season summary, quest offer; minimise to an alert | Frame | — | Fades in |
| 22 | Tooltip | — | Content; highlighted concept words; a lock indicator | Floating box | On hover, or Q on the focused element | Appears after `tooltip_delay` (0.3 s); locks after `tooltip_lock_delay` (about 1 s), on a middle click or on a click (Tooltips) |
| 23 | Toast stack (above Z4) | Contextual | The result of a free action; at most 3, newest on top | Small text boxes | Event-driven | Fade in and out |
| 24 | Refusal note (beside the control) | Contextual | Why an action can't be done; reappears on hovering the control again | Small text box | On a refused click | None |
| 25 | Breakthrough banner (centre) | Contextual | The stage or realm reached | Banner | On a breakthrough | Fades in and out over `banner_seconds` |
| 26 | Back to map (full screens) | Contextual | Returns to the map screen | Button, top left under Z1 | Static | None |
| 27 | Multi-season confirm dialog (Z7) | Contextual | Seasons, lifespan spent and age at the end, expected gain, what stops it (The turn) | Centre window | On choosing a multi-season command | Fades in |
| 28 | Map legend (map, top left below Z1; right of Z6 when a panel is open) | Contextual | The active map mode's key: hues, patterns and icons, plus the bubble kind icons in every mode; announced on a mode change | Small box | On a map mode change | None |
| 29 | Focus comparison (Z7) | Contextual | Every focus the player can take, side by side, with its preview fields (The turn: Focus preview); unavailable focuses greyed with their reason; "Check focus" highlights the reason | Centre window; a table for screen readers; a list on gamepad | When opened, and at each season start | Fades in |
| 30 | Your bubble (map) | Must Show | A round portrait badge at the player's location, replacing a plain marker; a status mark while travelling (an arrow) or in closed-door cultivation; hover: name, realm, place; click: the character sheet | Map badge | On a move | Slides along the route (as element 17's marker did) |
| 31 | Abode bubble (map) | Contextual: when the player has a home, at every zoom | A house badge at the home's place; click: the cave abode full screen (changes that need the player present say so, and are locked while away) | Map badge | On a home change | None |
| 32 | Area bubbles (map) | Contextual: region zoom only | What can be done at the current place and at known places within `bubble_trip_seasons`: market, sect and quests, people the player knows who are there, explore and search; each an icon and a count (Map bubbles); hover: the place's name and what is there, and for another place the route's seasons, danger and fee (drawing the route preview, element 18); a merged bubble lists its parts; Q or F2 opens the tooltip from the keyboard | Map badges | At each season start and on a move | Fade in |
| 33 | Rating box (Z1) | Must Show | The power number (power-rankings.md); change: since last season (▲ / ▼ with sign); hover: the realm rank ("12th of 835 Trúc Cơ") and what moved it; click: rankings | Resource box | On End turn; after a rating fight | The number ticks to its new value |
| 34 | Renown box (Z1) | Must Show | Renown (danh vọng); change: last season's (▲ / ▼ with sign); hover: where it came from this season; click: character sheet | Resource box | On End turn; on an event | The number ticks |
| 35 | Sect contribution box (Z1) | Contextual: while in a sect | Contribution (cống hiến) held; change: last season's net; hover: earned and spent, and the next rank's need; click: sect window | Resource box | On End turn; on a sect action | Fades in on joining, out on leaving |
| 36 | Great Project far-map woodblock landmark symbol (map) | Contextual: continent zoom only, intact Stage `N_k` monuments | Borderless Style-G woodblock landmark sprite (`res://assets/map/symbols/gp_<kind>.png`, 10 `128×128` RGBA transparent silhouettes matching `great_seat.png`) drawn cleanly on the paper campaign map with zero box frame, zero kanji square badge, and zero `+R` text; tiny cinnabar wax-seal dot (`~6 px` circle with thin dark ink rim) tucked at the lower-right foot only when player is `Patron`; hover: lockable `TooltipLayer` card (`GameQuery`); click: opens `ProvinceWindow` scrolled to `P3 Works` (Great Project Map Overlays & Chronicle Hooks) | Borderless Style-G woodblock map symbol | On Stage `N_k` completion, setback, unpaid pause, or repair | Cross-fades out across `gp_emblem_fade_from_px`..`gp_emblem_fade_to_px`; instant under Reduced Motion |
| 37 | Great Project near-map Style-G woodblock landmark silhouette (map) | Contextual: region zoom only, `stage >= 1` (`standing_state != "unbuilt"`) | Borderless Style-G cream-and-sepia woodblock silhouette (`res://assets/map/symbols/gp_<kind>.png`, matching `great_seat.png`/`city.png`/`town.png` with zero dark circular stage photos and zero floating text pills): replaces the smaller generic place sprite cleanly when `stage >= 1` (`Stage 0`/unbuilt draws normal base settlement symbol only); Completed & Intact (`stage == N_k`) at full grand size (`58–66 px`, `Color(1.0, 0.99, 0.92, 1.0)`), Partial/Rising (`1 ≤ stage < N_k`, `intact`) at `~82%` in muted ivory (`Color(0.93, 0.90, 0.85, 0.95)`), Unpaid in weathered cool stone (`Color(0.76, 0.74, 0.70, 0.88)`), and Damaged at `~80%` in weathered sepia (`Color(0.84, 0.74, 0.68, 0.90)`); full `Stage S/N`, `Building`, `Unpaid`, and `Damaged` status lives cleanly in the hover `TooltipLayer` card | Borderless Style-G woodblock map silhouette (zero circular photos, zero floating pills) | On stage completion, setback, unpaid pause, repair, or work-phase change | Cross-fades in across the transition band; static under Reduced Motion |

**Resource box** (elements 2, 8, 10, 33–35; art bible 7.13): a slot on the bar's carved strip, not a framed plaque: the resource's painted medallion icon (`top_bar_icon`, 32 layout px) in a round brass socket, its tabular number in the bold face, and the season's change as ▲ or ▼ with a sign in the smaller face (never colour alone). Thin brass dividers separate the boxes. Each box has a fixed width (`resource_box_width`, 144 layout px; the cultivation box `cultivation_box_factor`, 2.25, times that; `resource_box_width_compact`, 112, in the compact layout), so a changing number never moves the bar. A number above 99,999 is shortened, always rounded down: thousands up to 999,999 ("123k", "999k"), then millions with one decimal ("1.2M" for 1,250,000; in Vietnamese "1,2M", numbers following the language), the full number in its tooltip and accessible name. Z1 is one row, `top_bar_height` (56 layout px) high; the cultivation box's progress bar is a thin strip under its text, so the realm name keeps the row. The strip, socket, divider and cartouche are `assets/ui/topbar/`; the icons `assets/icons/hud/`. A box is one focusable control: Q (or hover) opens its tooltip, Enter (or a click) opens its window, and its accessible name reads the resource, the number and the change ("Linh thạch 1,240, up 30 this season"). In the compact layout the change shows as the ▲ / ▼ mark only, the number moving into the tooltip (Visual Budget).

- **The change** is what the last season resolution did: the value right after it minus the value right before End turn. It is **frozen until the next End turn**: buying or earning during the season moves the number, not the change. The lifespan box compares the lifespan itself, not the years left, so time passing never shows as a change (a five-season closed door does not read ▼ 1¼ y). A multi-season command is one End turn, so its change is the whole command's. On a new game, after loading a save and after succession there is no baseline: no change shows until the next End turn.
- **Renown** shows "—" until the game tracks it: `character-stats.md` has the stat (≥ 0) but no sources or season change yet (Open Questions). Its accessible name then reads "Renown: not tracked yet"; it stays on screen (Must Show) so the bar's layout does not change when it starts.
- **The cultivation rate here** is the rate-per-season Breakdown the old cultivation bar already showed on hover (element 9, approved 2026-11-21: `canh-gioi.md`'s rate per season at the current place's density and qi, `CultivationRules.rate_per_season`), as a share of the level's requirement. No new rule: only a read added to the GameQuery contract (ADR-0006), `GameQuery.resources`. At the bottleneck or a realm cap (`GameQuery.resources` `held`, from `CultivationRules.at_bottleneck` and `is_capped`) the box shows no change and its tooltip says why; while travelling it is the rate at the place the player is in now.
- **Several boxes open the character sheet** (cultivation, lifespan, renown): intended, each on its own section.
- **On full screens** (Z1 stays) the boxes are tooltip-only: Enter or a click does nothing there, since Z6 is hidden.
- **A provisional rating** (from world generation, `power-rankings.md`) shows with a "~" before the number, in the box and its tooltip, and its accessible name reads "Rating about 1,512, provisional".

### Tooltips

Added 2026-11-22 after the full design review (blocker 4); revised after re-reviews 2 and 3. Godot's built-in tooltip
cannot lock, nest or be hovered into, so the game needs its own tooltip layer (a dependency; likely an ADR). Esc on a
tooltip follows the Esc rules in Platform Adaptation.

- **One chain.** Tooltips form one chain at a time: a root and its children. Hovering a new source while an unlocked
  chain is open replaces it; while a locked chain is open, hovering elsewhere opens nothing until the chain closes.
- **Opening.** Hovering opens a tooltip after `tooltip_delay`; hovering a highlighted word inside a tooltip opens the
  next level after the same delay. Moving the pointer into an open tooltip keeps it open.
- **Locking.** A tooltip locks once the pointer has rested in it for `tooltip_lock_delay`, on a middle click, or on a
  click inside it. **Click-to-lock on the source** works only for things that have no click action of their own
  (text, numbers, icons); a button or an alert keeps its click.
- **Depth.** At most `tooltip_depth_max` (5) levels. At the last level, highlighted words read "opens in the wiki":
  hovering them does nothing, and a click or Enter opens the wiki page.
- **Closing.**
  - **An unlocked tooltip** closes once the pointer has been off it, its source and its children for
    `tooltip_close_grace` (0.3 s by default, a player setting from 0.3 to 2 s), so the pointer can cross from a source
    into its tooltip.
  - **A locked tooltip never closes on a timer.** It closes on Esc, on a click outside the chain, when its source
    disappears, when the season changes, or when a window opens over it. The click outside is consumed: it does not
    also activate what is under it.
  - Leaving a child tooltip returns to its parent.
  - **Esc closes only the top tooltip**; pressing it again closes the next.
- **Placement.** Beside the thing described, flipping to stay inside `edge_margin`, never covering what it describes.
  Each child opens beside its parent, on alternating sides. When there is no room (a high UI scale), older levels
  shrink to a title strip at the Art Bible §7.11 compact label size; clicking or focusing a strip brings that level back.
- **Content.** The first tooltip always holds the name, the key fact (cost, penalty or risk) and a one-line summary,
  with the Breakdown below. A control that has a tooltip says so to screen readers ("has details: Q").
- **Link styles** (user decision 2026-11-22). Every piece of **text or number that has a tooltip is underlined**, in
  readouts, tooltips, panels and windows, then styled by what it is: terms and concepts in the term colour; numbers
  with a Breakdown bold; people bold, in their relation colour (friend, neutral, hostile); places italic; items in
  their rarity colour; sects bold italic, in the sect's colour. Buttons, map bubbles and icons keep their own look.
  The underline is the constant cue, so a style never relies on colour alone; the colours are data (`link_styles`,
  rarity colours to come from the art bible). In a readout only the part with the tooltip is styled ("Linh thạch
  **30**"); a resource box is one control, so its number is styled as a number.
- **Keyboard.** **Q** (or **F2**) opens the focused element's tooltip, already locked, **and moves focus into it**.
  Inside a tooltip, Tab and Shift+Tab move between its highlighted words and wrap around (zone Tab is suspended while a
  tooltip has focus; Shift+Tab from the first word reaches any title strips); Enter or Q on a word opens its tooltip;
  Esc closes the top one and returns focus to where it came from (the parent, or the source; End turn if the source is
  gone). A keyboard-opened tooltip does not close on pointer rules.
- **Gamepad.** Y opens the focused element's tooltip, locked, and moves focus into it; the d-pad moves between
  highlighted words; A opens one; B closes the top one.
- **Screen reader.** Each highlighted word is a real focusable control (a flat underlined link button in a flowing row
  of labels, not a rich-text link), and each tooltip has an "Open in wiki" button, so the content is reachable even if
  AccessKit cannot read rich-text links (Open Questions). The tooltip root has an accessible name and description, and
  an opened tooltip's text is announced.

### Places panel

Added 2026-11-22 after the full design review (blocker 5): the keyboard and screen-reader path to the map, which is
custom-drawn and exposes nothing to a screen reader.

- A **Places** window: key **P**, and a button in Z2.
- **Top row:** "You are here: <place>".
- **Below it:** every place the player knows, grouped by region and searchable. Each row shows its kind, the travel
  time in seasons, danger, the player's qi match there, the holder of its territory, how many known people are there,
  market and sect marks, the age of the last price seen ("prices seen 3 seasons ago"), an "in the clue's search area"
  flag, and **the actions available there, as in the Map bubbles table**; the current place's row offers its free
  actions as buttons, under the same locks and through the same focus comparison as the bubbles. Hidden places never appear: it reads the same map knowledge as the debug terminal's `map` view
  (`MapKnowledge.knows_place`).
- **Selecting a row** centres the map on the place and shows its route as text: seasons, danger, encounter chance,
  fee, and the travel modes available. **Enter** opens the place panel with its full details.
- **"Travel here"** opens the focus comparison with Travel to that destination preselected; the focus is set when the
  player confirms there.
- The active clue's search area is listed in text at the top of the panel while a clue is active.
- **The map in the focus order.** The map is a focus stop after Z4. With the map focused (or nothing focused), the
  arrow keys pan it and the focused place or bubble stays in view, clear of Z1–Z5 and an open panel. Tab visits the
  visible known places nearest first, and at each place that place's bubbles (the abode bubble and your bubble are
  visited at their place); Shift+Tab goes back. On a focused place, Enter opens its panel; on a focused bubble, Enter
  acts like a click; Enter ends the turn only when no place or bubble is focused (The turn: End turn input). Map modes (M) and zoom (+ and −, 0 for the fit) also have keys, so the map itself is usable without a mouse. With the
  mouse, dragging with the left or middle button pans.

### Map bubbles

Added 2026-11-22 at the user's request, after CK3's map bubbles (user decisions the same day). The map is where the
player acts from: bubbles show where they are, where their home is, and what can be done nearby.

- **Your bubble** (element 30) sits at the player's location at every zoom. **The abode bubble** (element 31) sits at
  the home's place at every zoom, when the player has a home.
- **Area bubbles** (element 32) show **only at region zoom**, at the current place and at known places within
  `bubble_trip_seasons` (1 season) of travel, measured from a full season (a season shortened by timed free actions
  does not shrink the reach; the focus comparison shows the real time). At continent zoom only elements 30 and 31 show.
- **Kinds**, each an icon and a count ("2 quests"): **market** (trade); **sect** (visit the sect); **quests** (open
  quests on the board); **people you know**: who is there now, at the current place and elsewhere (changed after
  approval, 2026-11-22, user decision in `design/ux/person.md`: the player always sees everything about everyone, so
  bubbles show where people are now, not where they were last seen); **explore and search**
  (discovered herb grounds and secret domains, and the active clue's search area, anchored on the nearest known place
  inside the area, or on the area's centre at region zoom). Quests at another place are those open on its board as last
  seen, with the same age.
- **What a click does:**

  | Bubble | At the current place | At another place |
  |---|---|---|
  | Market | The trade window (a free action) | The focus comparison with Travel to the place preselected |
  | Sect | The sect panel (free) | As above |
  | Quests | The quest board in the journal (free); a mission or quest stage opens the focus comparison with it preselected (a season action) | As above |
  | People you know | One person: their person card; several: the relationships list filtered to that place (free) | As above |
  | Explore and search | The focus comparison with Explore (or Search) preselected (a season action) | As above |

  The focus is set only when the player confirms in the comparison (The turn); no click ends a turn. The comparison's
  Travel label names what is at the destination ("market, 2 quests").
- **Clutter.** At most `bubbles_max` (12) area bubbles show, counted after merging. "Nearest" means route seasons from
  the player's place, ties broken by place id; the current place's bubbles are never dropped; places beyond the cap stay
  reachable through the Places panel. Bubbles merge only within one place's cluster; hovering a merged bubble lists its
  parts and clicking it opens that place's panel. A bubble under Z1–Z5 or an open Z6 panel is not drawn and not
  clickable. Every bubble is a click target of at least 24×24 screen pixels at the 75 % UI scale. When a bubble sits on
  a route line or a place marker, the bubble's tooltip wins.
- **Only what the player knows.** Only known places (`MapKnowledge.knows_place`) and people the player knows get
  bubbles; a hidden place, secret or person never does. A remote bubble's count of quests reads the player's
  last-seen data; its count of people is the true current count (2026-11-22, see People you know above). A person
  travelling between places counts at the place they left, and the tooltip names them "travelling to <place>"; a
  pinned person who dies stays in the outliner as "died" until the player unpins them.
- **While a blocking event waits**, bubbles whose window changes something (trade, gifts and verbs, abode changes) show
  the lock mark and still open their window for looking, with its changing controls locked (HUD Philosophy rule 2).
  Season-action and Travel bubbles stay active, since choosing next season's focus is allowed; the click minimises the
  blocking event card (it stays an alert and still blocks End turn) and opens the comparison, and closing the comparison
  restores the card. A locked bubble's tooltip
  and accessible name give the reason.
- **During a multi-season command**, area bubbles and the abode bubble are inert: hovering works, clicks open nothing,
  and Stop stays in Z5. Mid-journey, area bubbles are measured from the next place on the route.
- **Keyboard, gamepad and screen reader.** Tab and Enter on the map follow the map focus rules (Places panel: The map in
  the focus order). On the gamepad, the map cursor snaps to bubbles as well as places, and A acts like a click. Each
  bubble has an accessible name ("Market at Lạc Hà Thành, 1 season away"), including the lock reason when locked. The
  Places panel lists the same actions in each row, as the text equivalent.
- **Colour is never the only cue:** each kind has its own icon shape, and the count is a number.
- **Dependency:** the game code must say what can be done at a place (market, sect, open quests, known people present,
  explore sites), from what the player knows.

### Map zoom and the political map

User request 2026-11-23 (Paradox style: "a zoom in and out system for the map, at one point a transition from the 2
modes; the outer map shows the border and colouring of the country as an overlay"); answers: the political colouring
is automatic when zoomed out, great sects' names are drawn large.

- **One continuous zoom**, measured in **screen px per tile** so it means the same at every resolution. The **fit** is
  the zoom at which the whole continent fills the map view (the full screen behind the HUD; an open panel does not
  change it), and the view never zooms out past it; the deepest zoom is `zoom_max_px` (18 px per tile: the relief at
  1.5× its painted 12, accepted by the user 2026-11-23, with a light sharpening pass on that layer). At 1920×1080 the
  fit is 3 px per tile, so the range there is 1× to 6× the fit. The wheel zooms by `zoom_step` (×1.25 a notch) about
  the point under the cursor; + and − step about the view's centre and 0 returns to the fit (keyboard); on the
  gamepad the right and left triggers zoom in and out and R3 returns to the fit; Z4's + , − and fit buttons do the
  same. Pan stops at the continent's edges at every zoom; at the fit the continent is centred.
- **The motion feels like Paradox's** (user, 2026-11-23: "smooth, with acceleration and deceleration"). The zoom has
  **momentum**: each wheel notch or key press adds to the zoom's speed (in log scale, so every step is the same
  ratio), and friction (`zoom_friction`) brings it smoothly to rest: one notch travels about `zoom_step`, a quick
  burst of notches builds speed (up to `zoom_speed_max`), and the zoom stops softly at the fit and at the deepest
  zoom. **Jumps** (the fit button or 0, a Places panel click, Region view) **glide**: zoom and pan move together with
  an ease-in-out over `glide_seconds`. **Panning** has inertia too: a drag released while moving carries on and
  slows to a stop (`pan_friction`, at most `fling_max`); held arrow keys speed up to `pan_speed` (`pan_accel`) and
  glide to a stop when released. A new input takes over from any motion under way (a wheel notch or a drag ends a
  glide; a glide ends the zoom's momentum and a fling). With reduced motion on, steps, jumps and arrow keys land at
  once (an arrow key moves one `PAN_STEP`, 40 px, per press or key repeat) and nothing carries on.
  - **The model** (every update uses the frame's real `dt`, so it is the same at any frame rate): the zoom is held as
    `ln(px per tile)`; a notch adds `ln(zoom_step) × zoom_friction` to its speed `v` (capped at ±`zoom_speed_max`);
    each frame `ln px += v·dt`, then `v ×= exp(−zoom_friction·dt)`, so one notch travels `ln(zoom_step)` in total.
    The anchor is the point under the cursor **at the last notch** (it stays under that screen point while the zoom
    moves); + and − anchor on the view's centre. Held arrows: `v += (target − v)(1 − exp(−pan_accel·dt))` with the
    target `pan_speed` in the held direction (`pan_accel` per second), and `v ×= exp(−1.5·pan_friction·dt)` after
    release; a fling starts at the drag's speed over its last 100 ms and decays by `exp(−pan_friction·dt)`. A glide
    interpolates `ln px` and the centre together with `e = 3t² − 2t³` over `glide_seconds`, ending with the target at
    the centre of the full map view (an open panel does not shift it). Every motion stops at the fit, at the deepest
    zoom and at the continent's edges, losing its speed there.
  - Holding + or − repeats a notch at the system's key repeat; a gamepad trigger is one notch per press past 0.6.
- **Two named ranges.** **Continent zoom** is any zoom below `near_from_px` (6.6 px per tile); **region zoom** is any
  zoom at or above `near_to_px` (9.6). Every rule in this spec written for "continent zoom" or "region zoom" means
  these ranges (area bubbles, place names, place art, the legend, the Places panel). Between them is the
  **transition band**. On a 4K screen the fit (6 px per tile) is still continent zoom.
- **Small screens.** At 1280×720 the fit is about 2 px per tile, so the paper map (8.5) is shown at about a quarter of
  its painted size: both layers are imported with mipmaps, so it never shimmers (the 1280×720 screenshot checks it).
- **The transition** (art bible Section 1, Principle 2: one map, two distances). Below the band the paper map (far
  layer, painted at 8.5 px per tile on 2026-11-23, so it is never shown much larger than painted) shows; above it the
  painted relief (near layer) with the place art. Inside the band the two cross-fade by the zoom's position in the
  band (a smooth step), so there is no jump; the political tint, the sect and region names fade out with the paper
  map, and place names, place art and area bubbles fade in with the relief. A faded-in thing is **drawn, hit-tested
  and counted** (toward `bubbles_max`) only once its weight is at least 0.5; below that it is decoration only.
- **Clicking a place in the Places panel** pans to it and zooms to `region_zoom_px` (12 px per tile), or keeps the
  zoom when it is already deeper.
- **The political map** is the Sect territory overlay. Zooming out turns it on in the Terrain mode, Paradox-style;
  it never replaces another mode the player chose:

  | Zoom | Chosen map mode | Sect tint | Legend (element 28) | Lit Z4 button |
  |---|---|---|---|---|
  | Continent zoom | Terrain (the default) | On (the political map) | The great sects, each with its swatch and border | Terrain |
  | Continent zoom | Sect territory | On, with minor sects' seats emphasised | The great sects | Sect territory |
  | Continent zoom | Any other (qi, prices, specialties, danger, known people) | Off: that mode's overlay | That mode's key | That mode |
  | Transition band | Terrain | Fades out with the paper map | The great sects until the band's middle, then the bubble kinds | Terrain |
  | Transition band | Sect territory | On throughout (it is the chosen mode) | The great sects | Sect territory |
  | Transition band | Any other | That mode's overlay throughout | That mode's key | That mode |
  | Region zoom | Terrain | Off | The bubble kinds | Terrain |
  | Region zoom | Sect territory | On, over the relief | The great sects | Sect territory |
  | Region zoom | Any other | That mode's overlay | That mode's key | That mode |

- **How it draws.** Each region is tinted in its holding great sect's colour (`sect_colours`: muted, never a
  saturated element hue, art bible Section 6; `political_alpha` 0.35 over the paper). Every region belongs to one
  great sect (`sects.md` rule 3: territory belongs to great sects, a region at a time), so there are no split or
  contested regions to draw. **One thickness, three patterns** (user, 2026-11-23: "double border for country borders,
  dash for regions, dash + dot for provinces, one thickness"): where the holder changes the border is a **double ink
  line**; between two regions of the same sect it is a **dashed** line (element 13's Borders toggle). This is the one border grammar for sect
  territory, at every zoom. **Provinces** (2026-11-23, user: "provinces like real borders"; 273 provinces in
  `assets/map/continent_11_provinces.json`, made by `tools/design/map/provinces.py`) add a third, faintest line
  between two provinces of one region, **dash-dot**, in the same ink and width as the others: hidden at
  the fit on any screen, it fades in from `province_from_fit` (1.15 × the fit) to `province_full_fit` (1.7 × the fit)
  and stays at region zoom. The Borders toggle hides it with the region line; the hover tooltip and the legend do not
  name provinces until the economy revision. All three lines come from that one file, so a holder line, a region line and a province
  line never double up. Provinces are becoming the economy's units (user, 2026-11-23); until
  `regional-economy-trade.md` is revised they are drawn only.
- **Smoothing.** All three lines are drawn **smooth**. The provinces file's lines are smoothed by its generator: the
  grid's tile-edge steps are chained into lines, each step's corner is replaced by the midpoints of its edges (a
  staircase becomes a straight diagonal), two passes of corner cutting round it, and a gentle sideways wobble is added;
  ends stay where three provinces meet. If the file is missing, the map chains the region and holder lines from the
  grid at load in the same way (without the wobble) and draws no province lines. Every line is `border_px` (1.4) wide
  at `border_alpha` (0.8); the double line's two strokes are `border_double_gap` (3 px) apart; `border_dash` and
  `border_dash_dot` are the patterns' on/off lengths in screen px. The double line is part of the overlay: it shows and fades with the tint (so not at region
  zoom in the Terrain mode); the Borders toggle hides only the dashed region and dash-dot province lines. Over the relief (region zoom in the
  Sect territory mode) the tint uses the same `political_alpha`. Holders are live for the great sects (`travel-map.md` rule 14: the overview map is common
  knowledge). Minor sects hold places, not regions, inside a great sect's territory: their seats show as diamonds,
  as the player last heard of them (rule 14), with no tint or border of their own.
- **Names.** At continent zoom each great sect's name is drawn large and letter-spaced across its territory (its size
  from the territory's width, `realm_name_px` 18–40), in the calligraphy-style display face of art bible 7.14, ink
  with a paper halo; region names are smaller (13–20) beneath. Both are engine-drawn and fade with the band. A
  territory's name is not drawn when it would not fit inside the territory; it is then still in the hover tooltip and
  the legend.
- **Hover.** Whenever the tint is on, at any zoom, hovering the map (outside a place's marker or a bubble) shows the
  region's tooltip: its name, its holder great sect and that sect's standing with the player.
- **Accessibility.** The tint never stands alone: the bold border, the sect's name (or, where it does not fit, the
  hover tooltip and the legend) carry who holds what; with the red-green colourblind mode the tint uses
  `sect_colours_cb` (approved from a screenshot in that mode).
- **Alive layer** (user, 2026-11-23: "animated water, cloud shadows, seasonal snow, chimney smoke";
  `src/ui/map/alive_layer.gd`, `canvas_map_terrain.gdshader` group `alive`, `ui_hud.json` `greybox.alive` and the
  shader keys in `greybox.terrain_shader`). The map lives without asking anything of the player:
  - **Water:** two ripple layers drift slowly apart on the sea and lakes (`water_motion`); small glints come and go,
    only when zoomed in (`water_glint`, from 12 px per tile); the rivers carry a slow light shimmer (`river_flow`).
  - **Clouds:** soft cloud shadows drift with the wind over land and water (`cloud_shadow` darkness, `cloud_scale`
    size, `cloud_wind` tiles per second, `cloud_cover` how much sky is cloud).
  - **Seasonal snow:** a paper-white wash with fine blue hatching where the season's temperature is below freezing:
    the world's mean temperature per tile (`assets/map/terrain/temp.bin`) plus the season's shift
    (`season_temp_shift`, C for Xuân, Hạ, Thu, Đông: -1, +7, +1, -7), from `snow_on_c` (1.5 C, starts) to
    `snow_full_c` (-2.5 C, covers) at `snow_strength`. It changes at the season turn; it is a state, not motion, so
    it stays under reduced motion.
  - **Chimney smoke:** soft pale puffs rise and drift from settlements whose symbol shows (`smoke.kinds`), from
    `smoke.from_px` (14 px per tile) up.
  - **Reduced motion:** the clock stands at zero (water and clouds still) and no smoke is drawn; `alive.enabled`
    false turns the whole layer off.

### Great Project Map Overlays & Chronicle Hooks

Added 2026-12-02 for **System `#49`: Great Projects (*Đại Công Trình*)** (`design/gdd/great-projects.md`, R2 `full` APPROVED `04591bb57`), anchored to `design/art/art-bible.md` Section 1 (*Rosewood Campaign Table* Principles 1–3), `design/accessibility-requirements.md`, and `assets/map/places/stages/manifest.json`. All continent-wide map-overlay reads use pure-peek **`GameQuery.map_great_projects(s) -> Array[Dictionary]`** (sparse over `db.table("great_projects")`, filtered by `MapKnowledge.knows_place`, returning deep copies per `ADR-0006` with zero simulation mutation) and `TooltipLayer` (`ADR-0005`).

#### Far-Map Borderless Woodblock Landmark Symbol (Paper Campaign Map zoom band — element 36)

- **Visibility rule (quiet far map, Art Bible §1 Principle 3):** Rendered **only** when a known place (`MapKnowledge.knows_place`, including Year-0 common-knowledge landmarks) has a Great Project with **`stage == N_k` AND `standing_state == "intact"`**. Hidden for any unfinished stage (`stage < N_k`), for `standing_state == "unpaid"` (`effective_stage == 0`), and for `standing_state == "damaged"` (`effective_stage == stage − 1 < N_k`), keeping the paper campaign map legible and uncluttered.
- **Zoom band & interaction threshold:** Drawn on the paper campaign map below `gp_emblem_fade_from_px` (`6.6` px/tile, matched to `near_from_px`) and cross-faded out monotonically across the paper-to-relief transition band (`gp_emblem_fade_from_px`..`gp_emblem_fade_to_px`, `6.6`..`9.6` px/tile). Following Map zoom's transition rule, a landmark symbol is hit-tested, keyboard-focusable, and clickable **only while its paper-layer weight is `≥ 0.5`**; below `0.5` it is non-interactive decoration. Symbols occluded behind Z1–Z5 or an open Z6 panel are clipped and take no click.
- **Visual form & quiet far-map default (updated 2026-12-02 per user UX review):** **Zero boxed rectangular kanji badges (`[城]`, `[閣]`, `[陣]`) and zero box frames.** Render the borderless **Style-G woodblock landmark sprite** (`res://assets/map/symbols/gp_<kind>.png`, 10 `128×128` RGBA transparent symbols matching `great_seat.png`, drawn at `28–32` logical px cleanly over the landmark tile — or directly beside a `great_seat` silhouette — with full transparent edges and built-in woodblock contrast). Exactly **10 distinct woodblock symbols** map 1-to-1 to the 10 canonical project kinds (`tu_linh_dai_tran`, `linh_mach_cu`, `linh_dien`, `thien_the`, `thuong_hoi_quan`, `hai_de`, `ho_thanh_dai_tran`, `tang_kinh_cac`, `dan_lo`, `tinh_that`). **Patron accent:** If `patron_ids[player.id] == true`, tuck only a tiny tasteful cinnabar wax-seal dot (`~6 px` circle with a thin dark ink rim) at the lower-right foot of the silhouette — never a text box. **Quiet far-map default:** Refinement **`+R` is NOT printed on the far map** (`great-projects.md` Open Question #4); `+R` appears solely in the hover tooltip and `ProvinceWindow` (`P3 Works`).
- **Missing-art fallback:** If a custom/unknown project kind has no woodblock texture, render a borderless cartographic brass diamond pin (or circular warning dot if an explicit `gp_emblem_textures` override path is broken) — never a rectangular kanji box.
- **Hover & Click (`ADR-0005`, `ADR-0006`):**
  - **Hover** (or `Q` / `F2` on keyboard, `Y` on gamepad) over the symbol or place name opens a lockable `TooltipLayer` card reading from pure-peek **`GameQuery.map_great_projects(s) -> Array[Dictionary]`** (sparse over `db.table("great_projects")`, filtered by `MapKnowledge.knows_place`) containing:
    1. Project name in English + Hán-Việt (e.g., *Great Gathering Array · Tụ Linh Đại Trận*);
    2. Stage and refinement readout (`Stage 5/5` or `Stage 5/5 +2`, locale-formatted);
    3. Holder sect name (or `Unheld` for wild landmarks such as `continent_id 181` *Phụ Tinh Phong*);
    4. **`Patron`** cinnabar seal badge (`Patron` / *Công Đức Chủ*) whenever `patron_ids[player.id] == true` (the single player-ownership saturated accent allowed on parchment per Art Bible §1 Principle 3);
    5. 1-line **Signature Landmark Perk** summary (localized via `loc.t` + typed `text_params`, with underlined highlighted concept terms linking into nested tooltips / wiki).
  - **Click** (or `Enter` on keyboard, `A` on gamepad) on the symbol directly opens `ProvinceWindow` (`Z6`) on that place's province **scrolled directly to `P3 Works`** (displaying the Great Project card at the top of `P3 Works`) and does not end the turn (matching focused places and bubbles in *The turn*). Clicking the place diamond/name itself keeps standard place routing.
  - **Hit target & priority:** Every interactive symbol maintains at least a `24×24` screen-px hit target at the `75%` minimum `UiScale` (`32` layout px). Where an area bubble overlaps near the transition boundary, the area bubble's tooltip and click priority wins (Map bubbles).

#### Near-Map Unified Style-G Woodblock Monument Silhouettes (Painted Relief zoom band — element 37)

- **Unified Style-G visual grammar (updated 2026-12-03 per user UX review):** The near relief map renders **zero dark circular `assets/map/places/stages/*.png` stage photos** and **zero floating white/parchment rectangular text pills** (`Stage X/N`, `||!`, `3s`, hammer/cracked-stone boxes) on the map canvas. Instead, every built Great Project (`stage >= 1`, `standing_state != "unbuilt"`) renders its matching **borderless Style-G cream-and-sepia woodblock silhouette** (`res://assets/map/symbols/gp_<kind>.png`, grounded cleanly on the place tile with a soft sepia contact shadow, replacing the smaller generic place sprite just as `great_seat.png` / `city.png` / `town.png` sit on the relief).
- **Stage & standing visual hierarchy (at-a-glance, zero text boxes):**
  - **Stage `0` / Unbuilt (`stage <= 0` or `standing_state == "unbuilt"`):** Draws the normal base settlement symbol only (no GP silhouette).
  - **Completed & Intact (`stage == N_k`, `standing_state == "intact"`):** Full grand monument size (`58–66 px`, smoothly screen-scaled across near zoom, slightly grander than `great_seat.png`/`city.png`) in crisp warm ivory (`Color(1.0, 0.99, 0.92, 1.0)`).
  - **Partial / Rising (`1 ≤ stage < N_k`, `standing_state == "intact"`):** Slightly smaller (`~82%` of completed size) in soft muted ivory (`Color(0.93, 0.90, 0.85, 0.95)`) so players distinguish completed wonders from rising works at a glance.
  - **Unpaid (`standing_state == "unpaid"`):** Keeps its stage silhouette size in soft cool weathered stone (`Color(0.76, 0.74, 0.70, 0.88)`) so the monument reads as stalled rather than demolished; if `ruin_seasons` (`4`) decay lowers `stage` to `0` (`"unbuilt"`), reverts immediately to the base settlement symbol.
  - **Damaged (`standing_state == "damaged"`):** Reduced scale (`~80%` of completed size) in weathered sepia (`Color(0.84, 0.74, 0.68, 0.90)`).
- **Hit-testing & nameplate clearance:** Grounding the silhouette foot on the place tile matches `great_seat.png`/`city.png` so `_place_at()` hit-testing covers the exact silhouette bounds and `_plan_place_labels()` places the place name banner cleanly below or above the silhouette with zero overlap.
- **Hover tooltip enrichment (zero canvas clutter):** Hovering any place with a Great Project opens an enriched `TooltipLayer` card showing the place name, project EN + Hán-Việt name, `Stage S/N` (`+R`), holder / `Patron` badge, Signature Landmark Perk, and live state lines (`Building · Xs`, `Unpaid X/4`, `Damaged — Repair needed`, `Funding`).
- **`Reduced Motion` compliance:** When `DisplayServer.accessibility_should_reduce_animation() == 1` OR the user's in-game **Reduced Motion** setting is enabled, zero looping shimmer, aura pulse, or glow tweens run on monuments — rendering crisp static Style-G silhouettes only, and making transition-band swaps and camera jumps instant.
- **Behaviour across HUD states:** Elements 36–37 are live on **Map** and **Panel open**, visible but non-interactive during **Multi-season command** (matching area bubbles), and hidden on **Full screen** and **Combat**.

#### Chronicle / News Feed, Alerts & Audio Integration

- **Localized Chronicle & HUD keys (`ADR-0010`):** All seven `great_project_*` Chronicle / news entries (`history.great_project_{founded, stage, completed, refined, setback, repaired, decayed}`) and Great Project HUD overlays render strictly through `loc.t(text_key, text_params)` with typed parameters (place, project, stage/refinement, holder, Patron name) in the Season Summary, News Log (`Unread news badge`), and map overlays, guaranteeing clean live re-rendering on mid-save locale switches (`vi ↔ en ↔ zh_CN`) with zero raw key strings. Shared domain keys match `province-panel.md` and `abode-screen.md` identically: `gp.kind.<key>.{name, name_han, stage.<n>, perk_name, perk_desc}`, `gp.state.{unbuilt, intact, unpaid, damaged}`, `gp.work.{idle, funding, building, stage, refinement, repair}`, `gp.maintenance.{permanent, upkept}`, `gp.access.{free_member, free_patron, free_unheld, free_honored, outsider_fee, refused_closed, refused_hostile}`, `gp.refusal.{below_min_pledge, exceeds_remaining, insufficient_stones, hostile_or_war, sect_closed, province_project_busy, look_only_lock, away, ineligible_terrain, grade_or_density_low}`, and `history.great_project_{founded, stage, completed, refined, setback, repaired, decayed}`; HUD-specific chrome copy lives strictly under **`ui.hud.gp.*`**.
- **Major completion & player-Patron setback banner + alert:** `great_project_completed` (any known Stage-`N_k` completion) and `great_project_setback` where `is_patron == true` emit:
  1. a **non-blocking Z1a alert icon** (distinct monument-complete or cracked-stone silhouette, snoozable until next season, counting inside `alerts_shown_max` and folding into `"+N"` without displacing blocking alerts);
  2. a **non-blocking Chronicle news banner** (above Z4, lasting `gp_banner_seconds` = `4.5 s` and pausing on hover; never blocking End turn or interrupting an active blocking event card);
  3. an **AccessKit live announcement** via `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` (exact Godot 4.7.1 enum constant; **never** removed Godot 4.6 `DisplayServer.AccessibilityLiveMode`, per `docs/engine-reference/godot/breaking-changes.md:21` & `ADR-0010`); and
  4. a **one-click jump action** (on the banner, the Z1a alert, every `great_project_*` Chronicle / News Log link, and Season Summary lines) that inspects **`holder_kind`**: if **`holder_kind == "player"`** (Phase-2 own-ground monument), it opens **`AbodeScreen` scrolled to `Monument` (`jump_to("monument")`)** (panning the map on return); otherwise (all sect-held and unheld landmarks), it smoothly glides the camera to `place_id` at `region_zoom_px` (`12` px/tile; instant under Reduced Motion) and opens **`ProvinceWindow` scrolled to `P3 Works` focusing `focus_place_id`**.
- **Audio cues (Audio System `#38`, paired with visual backups per `design/accessibility-requirements.md`):** `sfx_gp_stage_complete` on stage / Stage-`N_k` completion (richer chord on Stage `N_k`), `sfx_gp_setback` on war/beast-tide setback or `Unpaid` decay, and `sfx_gp_pledge` on confirmed pledge inside `ProvinceWindow`.
- **Places panel text parity:** Known places with a Great Project include a compact monument summary (project name, stage/`+R`, standing/work state, and jump to `ProvinceWindow` `P3 Works`) in their `Places` panel (`P`) row so keyboard-only and screen-reader players have full non-visual parity with the custom-drawn map.

### The turn

Added 2026-11-22 after the full design review (blockers 1 and 3); revised after re-reviews 2 and 3 (user decisions
Q2–Q4).

**End turn input**
- **One End turn gate.** The End turn button's press and the `end_turn` action both go through one gate that owns the
  input mode, the cooldown and every inhibitor below, so a click, Enter and the action always behave the same.
- **Enter ends the turn when focus is on End turn, on nothing (a read-only label counts as nothing), or on the map
  with no place or bubble focused.** On a focused place, Enter opens that place's panel; on a focused bubble, Enter acts
  like a click. On any other focused control (a row, a
  list, a slider, a dropdown, a button, a text field), that control uses Enter. Key repeat is ignored: one press ends
  at most one turn. Enter (or a click) on a blocked End turn opens the blocker.
- **The gate refuses End turn** while any of these holds: a full screen is open; a fight or tribulation runs; the game
  menu is open; a Z7 window is open (the season summary included: user decision 2026-11-22, so Enter closes the
  summary and Enter again ends the turn); a season is resolving; the post-turn sequence (the banner, the summary and
  any queued Z7 windows) has not finished; `end_turn_cooldown` (0.5 s) has not passed since the last inhibitor
  cleared; a multi-season command runs; a blocking event waits; "Check focus" is pending; the preview is still
  computing (user decision 2026-11-22: the press is refused with "Checking focus…", never queued).
- The **End turn input** setting (Tuning Knobs):
  - *single press* (keyboard and mouse default);
  - *press, then confirm* (user decision 2026-11-22; the gamepad default): the first press turns the button into
    **"Confirm end turn"**; a second press ends the turn. It is cancelled by Esc, by a click on any other control, by
    any window key, or by focus leaving End turn. No timeout, so it is not a timed input;
  - *hold* (gamepad only, optional): hold Start for `end_turn_hold` (0.6 s by default, a player setting from 0.3 to
    1.5 s) while a ring fills (a static fill with reduced motion on); releasing early, losing focus or a card opening
    cancels it.
- **While a season resolves**, focus stays where it was and controls stay focusable but do nothing; input that arrives
  meanwhile is discarded when the season returns, **except Stop, which is latched** (see Multi-season commands). When
  the season summary opens it takes focus. After it closes, focus goes to the next queued Z7 window; the control that
  had focus before End turn gets it back only when the queue is empty.
- **While a blocking event waits**, free actions that change the character are locked (HUD Philosophy rule 2).
- The season's random stream is part of the save, so reloading and making the same choices gives the same season
  (a dependency on the session code).

**Default focus** (user decisions 2026-11-21 and 2026-11-22: carry over, break on a risk change)
- Each new season starts on last season's focus, and on Cultivate in the first season and after a multi-season
  command, so a routine season is two key presses: Enter closes the summary, Enter again ends the turn (three with "press,
  then confirm").
- If last season's focus can't be done again (the journey ended, no recipe can be brewed, the mission is over), the
  focus falls back to Cultivate and the selector names the old focus and the reason; Cultivate's baseline is set as
  below.
- **Risk band.** The game code gives each focus a risk band: *none*, *low*, *medium*, *high* or *can kill*, from its
  danger, encounter chance and fight odds (the worst of the three decides), with the thresholds in data. "Can kill"
  means a possible outcome of the focus is death with at least a data-set minimum chance.
- **Baseline.** Each (focus, params) pair has a baseline, saved with the game. It is set only by a player act:
  choosing the focus, confirming it in the comparison, or **ending a season on it, which sets it to that season's band**
  (user decision 2026-11-22, so a band that falls and rises again asks again). There are two stated exceptions: the
  fallback to Cultivate sets Cultivate's baseline to its current band, and a pair with no baseline takes its band when
  it is first set. Succession clears every baseline and the once-per-bottleneck and lifespan flags. A confirm accepts
  risk only up to the band confirmed. **The risk band and every stop read only what the player knows**, as the preview
  does.
- The selector **stops and asks** when:
  - at a season's start, or when End turn is pressed (free actions may have changed the fight odds, or a timed free
    action shortened the season), the focus's band is higher than its baseline;
  - the player has just reached the bottleneck (asked once per bottleneck);
  - the lifespan warning has just started (asked once).
  The once-per-bottleneck and lifespan flags are saved with the game.
- While stopped, End turn reads **"Check focus: <reason>"**. A click opens the focus comparison with the reason
  highlighted; confirming there sets the new baseline and does not end the turn (End turn is pressed as usual). Picking
  a focus from the gamepad radial or any list opens the same comparison; nothing sets a focus around it.
- **Reminders.** End turn's pip shows idle reminders (unspent Đạo Đồ points, a matured herb). A reminder whose cost
  grows when ignored (a quest deadline at risk, a matured herb still unharvested) becomes a "Check focus" stop after
  `reminder_escalate_seasons` (2) seasons ignored, so a one-key routine cannot run past it.

**Focus preview** (element 29): every focus the player can take, side by side, each with:
- expected gain as a range; for Explore, Travel and Mission, the **possible outcomes** instead;
- seasons it takes;
- lifespan used, in years;
- **the share of the season left** when free actions took time this season (a lesson 0.25, a spar 0.1): the expected
  gain and distance are scaled by it (changed 2026-11-22, `design/ux/person.md` and the dialogue GDD rule 4). A Travel
  focus covers that share of a season's distance and is never refused for it: a 1-season trip with 75 % left arrives a
  season later, and "seasons it takes" and "lifespan used" count the extra season;
- the risk band, with its danger, encounter chance and fight odds; "can kill" when it can;
- the bottleneck state after it;
- cost in linh thạch and fuel.

**What the UI needs from the game code** (a dependency on the session code, not designed here): `chosen_focus`,
`can_do(focus, params)` (ok, or the reason), `preview(focus, params)`, `end_turn()`, `blocker()` (none, event,
check focus, or pending while the preview computes), and a stop reason (blocking event, fight, breakthrough,
bottleneck, lifespan warning, death, health below half, player stop, done). `params` names the destination (Travel),
the recipe (Brew) or the mission.
- **Deterministic.** `preview` never draws from the game's random streams. Its trial fights use their own generator
  seeded from the game seed, the season, the focus, its params and a hash of the known inputs the preview reads (the
  player's sheet, the route, the opponent values the player knows, and the share of the season left after timed free
  actions), so the same known state always gives the same
  preview, and equipping then unequipping an item gives the preview back unchanged. Its seeds never collide with the
  rating fights' seeds (`power-rankings.md` rule 13). The state revision number is only the cache key.
- **Only what the player knows.** The preview reads only what the player knows: an opponent's strength as the player
  sees it (the shown power number or an estimate), places through map knowledge (`MapKnowledge.knows_place`), and no
  hidden tile or secret. It must be identical with and without a hidden secret on the route.
- **Cost.** It may cost a trial fight or two (about 13 ms each), so it is computed at the season's start and when the
  comparison opens, cached until the state revision changes, and shows "…" while it computes; End turn is refused, not
  queued, and reads "Checking focus…" until it is ready (The turn: the gate).

**Death in the turn flow**
- A death during a season: the season summary shows it, then the succession full screen opens
  (codex-karmic-carryover.md).
- A death in a fight or from an event card: that result screen shows it, then succession.
- A multi-season command stops on death.

**Multi-season commands** (closed-door cultivation, long journeys)
- **The confirm dialog shows** the seasons, the lifespan spent and the age at the end (or "your lifespan ends in year
  N" when it would run out), the expected gain, the worst risk band along the way (for a journey, the worst band on
  any leg of the route), and what stops it.
- **It stops only for what needs an answer** (user decision 2026-11-22), checked at each season boundary: a blocking
  event, a fight, a breakthrough, reaching the bottleneck, the lifespan warning, death, or health below half (strictly
  below 50 %). Events that need no answer go into the seclusion digest. After a stop, "Continue" resumes the run. After a
  stop for health below half, that stop does not fire again until health is back at 50 % or more. Every other stop (a
  blocking event, a fight, a breakthrough, reaching the bottleneck, the lifespan warning, death) always stops the
  run.
- **Stop** (the button, Esc, or B on the gamepad) is **latched**: it is never discarded, not even while a season
  resolves or during the cooldown, and it takes effect at the next season boundary; seasons can't be split. Stop is
  the focused control in Z5 while a run is active.
- **Progress shows season by season**, and the map updates each season. This needs the session to step one season at
  a time (today `closed_door` loops inside itself): a dependency on the session code.

---

## HUD States by Gameplay Context

Approved by the user 2026-11-21. The four review contexts map to this game as: exploring = the map, dialogue = talking
to someone, cutscene = an event card, paused = the game menu (the game is turn-based, so nothing runs in any state
until End turn).

| State | Trigger | What changes |
|---|---|---|
| **Map (default, "exploring")** | Normal play | Every Must Show element; contextual ones as their conditions hold |
| **Panel open** | A window button, a portrait, a name or a place | Z6 slides in over the left third. The map stays live: hover and right-click still work, and End turn still works |
| **Talking to someone ("dialogue")** | Open a person card, or right-click → a verb | It's a panel, so the Panel open rules apply; the reply appears in the card |
| **Event card ("cutscene")** | An event fires at End turn or on an action | Z7 card in the centre; the map behind it dims by about 30 %; End turn is blocked and names the event; the card can be minimised to its alert |
| **Season resolving** | End turn pressed | Focus stays; controls stay focusable but do nothing for the moment it takes (input arriving meanwhile is discarded, except a latched Stop); the season and year readout changes, bars fill, and the season summary opens in Z7. If resolving takes longer than `resolve_notice_delay` (0.3 s), "The world turns…" shows in Z5 |
| **Multi-season command** | Closed door, or a long journey | Z5 shows the progress and Stop; the map updates each season; it stops by itself on the stops listed in The turn, and opens the seclusion digest at the end (or succession, on death) |
| **Full screen** | Đạo Đồ, abode, brewing, formation editor, succession | The map and Z2–Z7 are hidden; Z1 stays (with its Z1a alert row, so a minimised event card can be reopened), plus a back button (none on succession); End turn is unavailable until the player returns to the map; an event opens as an overlay on the full screen |
| **Tooltip locked** | A lock (timer, middle click, click, or Q) | The chain stays open until Esc, a click outside, its source disappearing, a season change or a window opening over it; a lock mark shows |
| **Check focus** | The focus's band rose, the bottleneck was reached, the lifespan warning started, or a reminder escalated | End turn reads "Check focus: <reason>" and opens the focus comparison |
| **Confirm armed** | First press with "press, then confirm" | End turn reads "Confirm end turn" until a second press or a cancel |
| **Hold in progress** | Start held with "hold" | A ring fills on End turn over `end_turn_hold`; release, focus loss or a card cancels it |
| **Blocking event waits** | An event needing an answer | End turn names it; character-changing free actions show a lock mark (HUD Philosophy rule 2) |
| **Combat** | A fight or tribulation | Everything is hidden, the top bar too (Layout Zones exception); the fight spec's header and controls take over |
| **Game menu ("paused")** | ≡ or Esc | A modal menu over a dimmed screen: save, load, settings, wiki, quit; it shows the world seed so it can be shared (world-generation.md) |
| **Low lifespan** | `lifespan_warn_share` (10 %) or less left | The lifespan box turns amber with an hourglass mark, and an alert appears once |
| **Nothing to show** | No alerts, no pins | The alert row is empty with no placeholder; the outliner shows "Pin people, places or quests here" |
| **No data on the map** | A map mode or route with nothing known | Prices mode: markets never visited are hatched "not seen"; route preview to an unreachable place: "No route" and the reason (for example, needs flight); known-people mode with no one known here: "You know no one here yet." |

---

## Information Hierarchy

Approved by the user 2026-11-21. The order in which elements drop when space runs short (Visual Budget).

| Tier | Elements | What carries it when hidden |
|---|---|---|
| **MUST KEEP** | End turn and focus; the cultivation box (realm, stage, level, progress); the lifespan box; season and year; the linh thạch box; the player's bubble and place name (elements 30 and 17); blocking alerts | — (never hidden on the map) |
| **SHOULD KEEP** | Window buttons; portrait; wiki and menu; map mode buttons; non-blocking alerts; the rating, renown and sect contribution boxes (their change shrinks to a mark in the compact layout); Far-Map Borderless Woodblock Landmark Symbol (element 36, at continent zoom); Near-Map Diegetic Painted Diorama Miniature (element 37, at region/local zoom) | Keyboard shortcuts open every window; map modes fold into one dropdown; Great Project overlays fall back to `ProvinceWindow` (`P3 Works`) & `Places` panel (`P`) |
| **CAN HIDE** | Outliner (collapses); health and linh lực bars; band icons; route preview; clue area; Great Project news banner (ephemeral) | The window buttons and the boxes' tooltips; band states also raise an alert; Great Project news banner falls back to Chronicle / News Log (`N`) & Z1a alert |
| **ALWAYS HIDE** | Information Architecture, Group 7 | Nothing (debug only) |

---

## Visual Budget

Approved by the user 2026-11-21; every number is a tuning knob. **Screen share is the budget.** The 36 live elements in HUD
Element Specifications (37 numbers; element 9 is merged into 8; elements 36–37 are contextual map-canvas overlays added 2026-12-02 that add 0 % to Z1–Z5 chrome share and clip cleanly behind Z1–Z6), with their sub-indicators (the autosave indicator, "The world turns…", lock marks, the hold
ring, tooltip title strips), are the complete list for the map screen; adding one is a change to this spec, not a
build decision.

- **The bare map** (no panel open): the HUD chrome (Z1–Z5) covers at most `chrome_share_max` **15 %** of the screen,
  measured as the union of the zone rectangles; in the compact layout the target is `chrome_share_max_compact`
  **20 %**.
- **A panel open**: at most `panel_share_max` **45 %** (`panel_share_max_compact` **50 %** in the compact layout),
  measured as the combined area the HUD covers (overlaps counted once, not a sum of zone sizes). Z7 is not counted:
  it is a temporary overlay, at most `centre_width_max` **40 %** of the screen width, its height capped as in Layout
  Zones.
- **Alerts**: at most `alerts_shown_max` **8** icons at once, and never more than fit in the alert row's space (below
  Z1, centred between Z6's width and Z2, so it never overlaps an open panel or the window buttons); blocking alerts come first and are never hidden: those that do not fit fold into their own "+N !" icon, drawn with the blocking frame and always shown, whose tooltip lists them; the non-blocking rest fold into "+N".
- **Drop order** when the layout area (in layout pixels, Platform Adaptation: Scaling rule) is smaller than
  `compact_below` (1600×900):
  1. Collapse the outliner.
  2. Fold the map modes into one dropdown.
  3. Show window buttons as icons only, without labels.
  4. Resource boxes narrow to `resource_box_width_compact` and show their change as the ▲ / ▼ mark only (the number moves into the tooltip), and the alert row shows at most `alerts_shown_max_compact` (4) alert icons (the fold icons do not count toward either cap), folding as in Alerts above ("+N !" for blocking overflow, "+N" for the rest).
  5. Below `boxes_icon_below` (layout width; 0, off, since the alerts left the bar: set it if a language's strings
     overflow, which the fit AC measures) the rating and renown boxes show their icon and change mark only, the number
     in the tooltip and the accessible name (they are SHOULD KEEP; the MUST KEEP boxes never shrink further).

  Fit at 1280×720 (layout px; alerts are below the bar; `_z1` spans `1,248 px` between the `16 px` margins and its inner `bar` `HBoxContainer` has `offset_left = 12`, `offset_right = -8` per `map_screen.gd:1417-1418`, yielding **`1,228 px`** usable `bar` width): live shipped `MORTAL_PLAY` compact widths (`assets/data/ui_hud.json:6-12`, `map_screen.gd:2704-2726, 8513`) are `_box_cult = 304`, `_box_life = 124` (`maxf(w, 124.0)`), the remaining 4 boxes (`_stones`, `_box_power`, `_box_renown`, `_box_sect`) `4 × 112`, 5 dividers + `_z1_boxes` `separation = 3` (`~926–946 px`), `_cartouche = 170`, `cgap = 6`, `wiki + menu = 80` (`2 × 40 px`), and `bar` HBox gaps — already **`~1,212–1,232 px`** in `MORTAL_PLAY`. In **`POSSESSED_SANDBOX` at `< 1600×900` (specifically `vw < 1360`)**, `_box_power` and `_box_renown` fold to icon-only **`48 px`** (`resource_box_icon_width`, already supported by `map_screen.gd:2721-2725`, recovering **`2 × 64 = 128 px`**) while the `⛨` Sandbox seal indicator folds directly into the single compact **`44 px` `✦` Sandbox Menu button** alongside `[Detach]`, `[Thiên Đạo]`, and `[Legends]` (+ `8 px` gap = **`+52 px`**), bringing the verified `1280×720` total to **`~1,136–1,156 px <= 1,228 px`** (**`~72–92 px` true free margin** in both EN and VI, zero uncounted widgets, and zero overflow or clipping of `[≡]` or the Date Cartouche — matching `design/ux/observer-and-chronicle.md` §Navigation). An AC measures it in both languages.

  MUST KEEP elements never drop. At `1280×720` (`< compact_width 1500 px`), Z2 switches to its shipped **2-column compact icon rail** (`52×38 px` buttons, `3 px` separation, **`107 px`** wide per `map_screen.gd:8919-8992`) with the outliner collapsed behind its slot toggle (`500 px` vertical budget above `Z5`; `616 px` in Observer Mode where `Z5` is hidden): in `MORTAL_PLAY`, all 12 `ui_windows.json` buttons + runtime `E` Economy + Outliner toggle (`14` slots, `7×2`) occupy `107 × 284 px`; in `POSSESSED_SANDBOX`, adding `World Legends` (`Lg`) gives `15` slots (`8×2`, `107 × 325 px <= 500 px`), collapsing when the `340 px` Drawer opens `< 1600 px` (while `Z5` is visible at `y = 596..704 px`) to a `52 px` 1-col slim rail whose `14` window buttons shrink to **`32 px` button height + `2 px` separation** (`14 × 32 + 13 × 2 = 474 px` → `y = 88..562 px`, leaving **`34 px` clear above `Z5`** while honoring the `>= 32×32 px` hit-target floor; Outliner collapsed/via `O`); in detached Observer Mode, the `8` world/reference buttons (`S, V, K, N, P, X, E, Lg`) occupy `107 × 161 px` (`4×2`, or `52 × 325 px` in 1-col slim rail when the Drawer opens). The first build screenshot confirms it.

---

## Feedback & Notification Systems

Approved by the user 2026-11-21.

| Type | Trigger | Where | Lasts | Max at once | Queue behaviour |
|---|---|---|---|---|---|
| **Alert icon** | A standing condition (Information Architecture, Group 4) | Z1a alert row (below the bar) | Until resolved, or snoozed until next season | `alerts_shown_max` (8; 4 compact) and what fits, then "+N !" for blocking overflow and "+N" for the rest | Blocking alerts first, then newest |
| **Toast** | The result of a free action ("Bought 3 herbs", "Planted Huyết Linh Thảo") | Bottom centre, above Z4 | `toast_seconds` (3 s) | 3 stacked, newest on top | A 4th pushes out the oldest |
| **Refusal** | A click that can't be done ("Not enough linh thạch (need 120)") | Next to the control clicked | `refusal_seconds` (2 s), or until the mouse leaves; reappears on hovering or focusing the control again, and on Q; it is also the control's accessible description | 1 | Never queued; replaces the last |
| **Season summary** | End turn | Z7 centre | Until closed | 1 | Opens **first**; the season's events follow it. It also lists the season's toasts under "This season" |
| **Seclusion digest** | A multi-season command ends | Z7 | Until closed | 1 | Replaces that run's summaries |
| **Event card** | An event fires | Z7 | Until answered (can be minimised) | 1 shown | FIFO, shown "1 of N"; each blocks End turn |
| **Breakthrough banner** | A stage or realm breakthrough | Centre, over the map | `banner_seconds` (2.5 s), or until a click or Esc skips it | 1 | Shown before the summary, and listed in it; the summary waits for it |
| **Unread news badge** | News lines from a season (including localized `great_project_*` Chronicle entries via `loc.t` + `text_params`) | The news button (Z2) | Until the news log is opened | — | Counts up |
| **Great Project news banner & alert** | Major completion (`great_project_completed`) or player-Patron setback (`great_project_setback` where `is_patron == true`) | Non-blocking banner above Z4 + snoozable Z1a alert icon | `gp_banner_seconds` (4.5 s, pauses on hover); Z1a alert until resolved or snoozed | 1 banner at once; alert shares Z1a `alerts_shown_max` (folds into "+N", never displaces blocking alerts) | FIFO behind any active banner; one-click jump inspects `holder_kind` (`holder_kind == "player"` opens `AbodeScreen` scrolled to `Monument` via `jump_to("monument")`; otherwise glides camera to `place_id` at `region_zoom_px` + opens `ProvinceWindow` at `P3 Works` focusing `focus_place_id`); pairs with `sfx_gp_stage_complete` / `sfx_gp_setback` and AccessKit `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` (never removed `DisplayServer.AccessibilityLiveMode`) |
| **Save failed** | A save that could not be written | Z7 | Until closed | 1 | Never auto-dismissed; an autosave indicator shows in Z1 while saving |

**Order after End turn:** breakthrough banner, then the season summary, then event cards one by one, so the player
sees what happened before being asked to choose. **The summary opens in the frame after the banner ends**, or in the
frame after the season finishes resolving when there is no banner. One Z7 window shows at a time; the rest wait in
this order. If the player died, succession follows the summary (The turn). **Alert order** is written here once:
blocking alerts first, then the newest. Blocking alerts cannot be snoozed.

**During other states:**
- In a fight or tribulation, everything waits and shows afterwards in the order above. Refusals are the exception, as
  they belong to the fight screen.
- On a full screen (abode, brewing), toasts and refusals still show; an event triggered there opens as a modal overlay
  on the full screen, with the Z7 rules.
- The game menu holds everything until it closes.

---

## Platform Adaptation

Approved by the user 2026-11-21. PC (Steam / Epic); keyboard and mouse first; gamepad partial.

- **Screen sizes:** 1920×1080 is the base. 16:10 and 21:9 widen the map, and the zones stay anchored to their edges.
  The minimum is 1280×720, which uses the compact drop order (Visual Budget).
- **Scaling rule** (added 2026-11-22, full design review blocker 2): **a smaller window gives less room, never smaller
  text.**
  - UI size = the UI scale setting × an automatic factor. **The automatic factor is max(1, min(window width ÷ 1920,
    window height ÷ 1080))**, so it never shrinks the UI and a tall or narrow window does not inflate it: at 1280×720
    text stays at its 100 % Art Bible §7.11 scale size and the compact layout takes over; at 2560×1440 everything is 1.33× larger; at
    3840×2160, 2×.
  - **The layout area never drops below 1280×720.** The layout area is the window size ÷ (UI scale × automatic
    factor), so the UI scale's maximum is **floor(100 × min(window width ÷ 1280, window height ÷ 720) ÷ automatic
    factor) %**, never below the 75 % minimum: 150 % at 1920×1080, 2560×1440, 3840×2160, 1920×1200 and 2560×1080;
    100 % at 1280×720 and at 1280×1600; 106 % at 1366×768. **The setting's range is 75–150 %** (user decision
    2026-11-22), default 100 %; the slider shows the cap for the window ("max 106 % at this window size"). The
    effective scale is recomputed on every resize as min(the saved setting, the cap); the saved setting is kept. The 150 % ceiling is a Known Intentional Limitation in
    `design/accessibility-requirements.md`.
  - **The window cannot be made smaller than 1280×720.**
  - **Type scale & legibility (2026-12-01 ruling):** The old hard `14/16 px` minimum font-size floor is retired (`design/art/art-bible.md` §7.11 & `design/accessibility-requirements.md`). Typography follows the Art Bible §7.11 recommended type scale (`11–28 px` at `100 %` scale — body typically `14–16 px`, secondary/tooltip detail `14 px`, micro-labels/badges `11–13 px`), governed by `>= 4.5:1` contrast, visual legibility review at `1280×720` and `1920×1080`, and `75–150 %` `UiScale` + automatic scaling above `1080p`. Below `100 %`, the player has chosen smaller text.
  - `compact_below` is measured in layout pixels, not screen pixels, so a high UI scale on a large monitor also gets
    the compact layout. The compact layout applies when the layout area is narrower **or** shorter than it.
  - `edge_margin` is in layout pixels.
  - Which Godot window-scaling setting gives this behaviour is NOT SOURCEABLE from `docs/engine-reference/godot/`; the
    greybox build verifies it on screen.
- **Every binding below is a default and can be rebound** (keys, mouse buttons and gamepad buttons; `design/accessibility-requirements.md` Motor Accessibility). A rebind that clashes with another shows a warning.
- **Keyboard:**
  - Every window has a key (`assets/data/ui_windows.json:83-93` + runtime rail): `C` character, `I` inventory, `R` relationships, `S` sect, `V` province, `J` quests/journal, `K` rankings, `N` news,
    `P` places, `D` Đạo Đồ, `A` abode, `X` codex, `E` economy, **`O` Outliner / Observer Watchlist** (never `W`, preventing collision with Wiki), **`L` World Legends (button `"Lg"`)**, **`G` *Thiên Đạo* God-Mode Drawer** (Observer/Sandbox only), **`F1` (`[?]`) Wiki**; Q opens the focused element's tooltip (Tooltips); + and − zoom the map, 0 returns to the fit.
  - **Observer Mode clock & navigation keys (`design/ux/observer-and-chronicle.md` §2.2–2.3):** **`Space`** pauses/resumes the Observer Clock — **intercepted in `_input()`** (consuming the event via `get_viewport().set_input_as_handled()` when `observer_mode == true`, `!InputGuards.is_text_input_active(get_viewport())`, no blocking modal / `GameMenu` / `FightScreen` is active, and keyboard focus is NOT on a non-destructive toggle control) **BEFORE Godot 4.x `Control._gui_input()` processes `ui_accept`** (`_input` runs before `_gui_input` → `_shortcut_input` → `_unhandled_input`), so pressing `Space` while keyboard focus sits on a `Button` (including cinnabar God-Mode commit buttons), the map, or `Z1` controls always pauses/resumes the clock and never activates the destructive decree. When keyboard focus sits on a non-destructive toggle (`CheckBox`, `CheckButton`, or `FoldableContainer` header), **`Space` passes through** for standard WCAG keyboard and screen-reader operation (`Enter` toggle support across those controls is verified in the Story 2.3 Godot 4.7.1 API probe). **`.`** (Period) is the always-available single-step (`+1` season) hotkey over non-modal `Z6` windows and the God-Mode Drawer; **`Enter`** steps `+1` season **strictly when focus is on `OC2`, the map, or `null` with no `Z6` panel or God-Mode Drawer open** (matching the mortal `Enter` rule below); **`1`/`2`/`3`** select `1×`/`4×`/`10×`; **`]`** / **`Shift+]`** cycle watched NPCs. In Observer Mode, `Space`, `.`, `1`/`2`/`3`, `O`, `L`, `G`, and `]` remain active over non-modal `Z6` windows (`CharacterWindow`, `SectWindow`, `WorldLegendsWindow`, `ProvinceWindow`) and the God-Mode Drawer, suppressing **only** when `InputGuards.is_text_input_active(get_viewport())`, a blocking modal, `GameMenu`, or `FightScreen` is active (plus `Space` toggle pass-through on focused `CheckBox` / `CheckButton` / `FoldableContainer` headers; `O`, `L`, `G` respect the single-letter window hotkeys setting; `Space`, `.`, `1`/`2`/`3`, `]` stay on over `Z6`/Drawer, and `Enter` stays on when no `Z6` or God-Mode Drawer is open). In `POSSESSED_SANDBOX`, `Space` and `Enter` revert cleanly to mortal behavior.
  - Enter ends the turn in Mortal Play from End turn, from nothing, or from the map with no place focused (The turn: End turn
    input).
  - **Esc first acts on the window that holds focus** (user decision 2026-11-22): a modal (rebind capture, the keep /
    discard / cancel prompt, Observer/Sandbox confirm modal, settings, the game menu) cancels or closes; a tooltip opened with Q closes; a focused
    panel closes; a focused Z7 window does its step below (6 or 7). Only when focus is on the map, on Z1–Z5 or on
    nothing does Esc follow the ranked list. Closing a panel therefore never minimises a card or stops a run. Gamepad B
    follows the same rules.
  - **The ranked list: Esc does exactly one thing per press, the first that applies, and the press is consumed (synced verbatim with `design/ux/observer-and-chronicle.md`):**
    1. Cancel active IME / blur focused text input
    2. Skip breakthrough banner
    3. Cancel armed *"Confirm end turn"* / close active blocking modal or inline confirm
    4. Close top locked tooltip
    5. Stop multi-season command / close God-Mode Drawer
    6. Close non-blocking Z7 window / dismiss Coalesced Season Pause Banner or Fast-Forward Recap
    7. Close Watchlist or Map Cluster Picker Popover / minimize mortal blocking event card
    8. Pause running Observer Clock (if running & no Z6 focused) or close open Z6 panel / leave full screen
    9. Open `GameMenu` (latches Observer Pause)

    *(Observer overlay unwind summary: **IME/Text → Confirm/Modal → Tooltip → God Drawer → Pause Banner / Recap → Watchlist / Cluster Popover → Pause Clock / Z6 Panel → GameMenu**; in Mortal Play, a minimised blocking event card becomes an alert and Esc leaves it alone, and succession has no map so "leave full screen" is skipped there.)*

    In a fight or tribulation, Esc opens settings only (the fight spec allows no exit mid-fight; in Spectator Replay, Esc unwinds Breakdown → tooltip → LogDrawer → close replay when ended → settings).
  - V (or Shift+F10) on a focused person opens their verbs; the person card also has a Verbs button.
  - Delete on a focused alert snoozes it until next season.
  - **Single-letter hotkeys are off whenever a text control or IME composition is active** (guarded by
    `InputGuards.is_text_input_active(get_viewport())` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` per `ADR-0010`): every letter types, Q and V included (they are letters in
    Vietnamese, as in "quên" and "về"), and + and − type too, so typing in the Places search opens no window. F2 and
    Shift+F10 still work there.
    A setting turns single-letter window hotkeys off entirely; **Q and V stay on** (they act only on the focused
    element) and have non-letter keys too (F2 for a tooltip, Shift+F10 for verbs), so the setting never removes a
    function.
  - Keys are bound by physical position, so AZERTY and Dvorak keyboards get the same layout.
  - With a blocking event card open, window keys still open their panels (look, don't change); focus moves into the
    panel and returns to the card when the panel closes.
  - Alt+←/→ and mouse buttons 4/5 step back and forward through the window history.
  - M cycles the map modes (Shift+M backwards).
  - Tab and Shift+Tab move keyboard focus within a zone; F6 and Shift+F6 jump between zones in the focus order
    (Accessibility). With the map focused, Tab / Shift+Tab also visits visible far-map Great Project landmark emblems
    (element 36, when paper-layer weight `≥ 0.5`) alongside visible known places nearest-first: `Q` / `F2` opens the
    emblem's locked `TooltipLayer` card, and `Enter` opens `ProvinceWindow` scrolled directly to `P3 Works`; `Enter` on
    a focused Great Project Z1a alert inspects `holder_kind` — opening `AbodeScreen` scrolled to `Monument`
    (`jump_to("monument")`) when `holder_kind == "player"`, or gliding the camera to `place_id` (`region_zoom_px`) and
    opening `ProvinceWindow` at `P3 Works` (`focus_place_id`) for all sect-held and unheld landmarks.
- **Mouse:** hover for tooltips (including far-map Great Project woodblock symbols and near-map staged places);
  middle-click (or a click) locks a tooltip; left-click a far-map Great Project woodblock symbol to open `ProvinceWindow` at
  `P3 Works`; left-click a Great Project news banner, Z1a alert, Season Summary line, or Chronicle link to route by
  `holder_kind` (`holder_kind == "player"` opens `AbodeScreen` scrolled to `Monument` via `jump_to("monument")`, panning
  the map on return; otherwise glides camera to `place_id` at `region_zoom_px` + opens `ProvinceWindow` at `P3 Works`
  focusing `focus_place_id`); right-click a person for verbs or an alert to snooze it; the wheel zooms.
- **Gamepad (partial):** follows CK3's console approach, without a virtual mouse.
  - Shoulder buttons cycle the window buttons; the right and left triggers zoom the map in and out, R3 returns to the
    fit (Map zoom and the political map).
  - A radial menu holds the map modes, the season focus list and the window buttons; it toggles on a press (not a
    hold) and has a plain list form.
  - One button switches focus between the map and the open panel.
  - The map cursor snaps to places, to map bubbles, and to visible far-map Great Project landmark emblems (when weight
    `≥ 0.5`); A on a bubble acts like a click, A on a snapped Great Project landmark emblem opens `ProvinceWindow`
    scrolled to `P3 Works`, and A on a focused Great Project Z1a alert routes by `holder_kind` (`holder_kind == "player"`
    opens `AbodeScreen` scrolled to `Monument` via `jump_to("monument")`; otherwise glides camera to `place_id` at
    `region_zoom_px` and opens `ProvinceWindow` scrolled to `P3 Works` focusing `focus_place_id`).
  - Y opens the focused thing's tooltip (including Great Project emblems and staged places), locked, with focus in it;
    A on a highlighted word opens its nested tooltip (Tooltips).
  - End turn on Start defaults to "press, then confirm"; "hold" is an optional setting (The turn). B means Stop while
    a multi-season command runs.
  - **The game menu is on Select/View**, because Start is held for End turn. X on a focused alert snoozes it.
  - **X on a focused person opens their verbs** (their window scrolled to the verb list; the twin of V and
    right-click; added 2026-11-22, `design/ux/person.md`). On a dead person, who has no verbs, it opens their window
    at the death banner; on a person's name inside a tooltip it opens their verbs too (A there still opens the nested
    tooltip).
  - "Partial" means every map-screen action is reachable. Dense full screens such as Đạo Đồ may stay mouse-first **on
    the gamepad only**: the keyboard reaches everything everywhere (`design/accessibility-requirements.md`).

---

## Accessibility

Approved by the user 2026-11-21. **Tier: Standard**, plus reduced motion and menu and panel screen-reader support, committed 2026-11-22 in `design/accessibility-requirements.md`; that document wins where the two differ.

- **Focus order:** Z5 (End turn) → Z3 → Z1 resource boxes → Z1a alerts → Z2 buttons → Z4 → the map → the open panel → a non-blocking Z7
  window. F6 jumps between these zones;
  Tab moves within one. Every interactive element can be reached with the keyboard, including tooltips (Q) and the
  map (the Places panel). **Opening a panel moves focus to its first control**; Back and Forward keep focus in the
  panel; closing it returns focus to the control that opened it. **When a Z7 window opens, focus moves into it**; a
  blocking event card keeps focus (and F6) inside it until it is answered or minimised, while F6 leaves a non-blocking
  window. Closing a Z7 window returns focus to the control that had it before (End turn, if that control is gone).
- **Non-text contrast:** icons, bars, and the focus ring at least 3:1 against what is behind them. The focus ring
  shows after keyboard or gamepad focus, including after a mouse click moved focus.
- **Hit targets:** every click target is at least 24×24 screen pixels at the 75 % minimum UI scale (32 layout pixels).
- **Text:** a contrast ratio of at least `4.5:1`. Per the 2026-12-01 user ruling (`design/art/art-bible.md` §7.11 and
  `design/accessibility-requirements.md`), the old hard `14/16 px` minimum font-size floor is retired in favour of the
  Art Bible §7.11 recommended type scale (`11–28 px` at `100 %` scale — body typically `14–16 px`, secondary/tooltip
  detail `14 px`, micro-labels/badges `11–13 px`), governed by `>= 4.5:1` contrast, visual legibility review at
  `1280×720` and `1920×1080`, and `75–150 %` `UiScale` + automatic scaling above `1080p`. Vietnamese diacritics must be
  legible at the smallest size. Great Project far-map woodblock landmark symbols (`gp_<kind>.png`, Style-G warm ivory & sepia-ink
  silhouettes with built-in woodblock drop shadows matching `great_seat.png`) render borderless over bare paper and political tints
  with zero floating text boxes, while detailed Great Project tooltips, `Places` rows, and `ProvinceWindow` cards stay at `≥ 4.5:1`
  text contrast.
- **Never colour alone:** each alert has its own glyph shape, and blocking alerts also have a distinct frame and sort
  first; the amber lifespan box also shows an hourglass mark and its accessible name adds "little lifespan left" (announced once when it starts); each box's change is a ▲ / ▼ mark with a sign; the cultivation box reads "Cultivation: Trúc Cơ 3, 62 percent, up 4 percent a season here"; band icons carry their band number; health and linh lực bars
  carry their own icons; sect territory has a bold ink border where the holder changes and the sect's name (or its hover tooltip and the legend); price changes show arrows and
  numbers; map modes have a legend with patterns, not only hues; Great Project overlays pair 10 distinct far-map
  woodblock landmark silhouettes with full localized project names, stage/work/standing text in place tooltips (`TooltipLayer`),
  `Places` panel rows, and `ProvinceWindow` (`P3 Works`), and pair the tiny cinnabar `Patron` wax-seal dot with
  an explicit `"Patron"` text label in tooltips and panels. With reduced motion on, the linh thạch loss flash is
  replaced by a "−12" change shown beside the number, and the boxes' number ticks, the cultivation fill and the sect
  box's fade happen at once.
- **Compact labels:** when the compact layout drops the window buttons' labels, each label stays in the button's
  tooltip and accessible name.
- **Reduced motion:** a setting (and the OS `DisplayServer.accessibility_should_reduce_animation() == 1` signal) turns
  off slides, glows, cross-fades, the filling bars (cultivation and multi-season
  progress and the End turn hold ring), the bubble slide and the area bubbles' fade-in, the toast fade, the tooltip appearance fade and the breakthrough banner's fade (the banner still shows
  for `banner_seconds`), the map's camera (zoom momentum, glides, the fling and the held-arrow ramp: Map zoom, plus
  Great Project alert/banner jump glides), and all looping shimmer/aura/lantern/spire glows on near-map Great Project
  miniatures (such as Stage-5 *Tụ Linh Đại Trận* spires, *Thiên Thê* lanterns, *Hộ Thành Đại Trận* domes, and *Đan Lô*
  furnaces — rendering crisp static stage art only); the End turn glow becomes a static highlight; changes become instant. One central motion helper owns every UI animation, so the setting reaches them all.
  Flashes and glows are limited to one per element per second.
- **Tooltips:** settings for the hover delay (0–2 s), the lock mode (any of timer, middle-click and click) and the
  close grace (0.3–2 s). "Click to lock" helps players who can't hold the mouse still, and a locked tooltip never
  closes on a timer.
- **Localisation:** every player-facing string goes through translation keys (Vietnamese and English, plus `zh_CN` for
  Great Projects `loc.t` + `text_params` per `ADR-0010`); layouts leave room for text 30 % longer than the English, and
  Great Project landmark tooltips, `Places` panel summaries, and Chronicle
  `great_project_*` news entries leave **`+40%` text expansion room** beyond English so Vietnamese diacritics and longer
  translations never clip or overflow on mid-save locale switches. **Numbers follow the language** (user decision 2026-11-22,
  `design/ux/person.md`): one locale-aware formatter everywhere, so the Vietnamese UI shows 1.240 and 1,5 and the
  English UI 1,240 and 1.5.
- **Screen readers:** Godot 4.5+ Control nodes work with AccessKit (`docs/engine-reference/godot/modules/ui.md`). Every
  icon button gets an accessible name, and alerts and toasts are announced. Great Project major completions
  (`great_project_completed`) and player-Patron setbacks (`great_project_setback` where `is_patron == true`) announce
  via `Control.accessibility_live = AccessibilityServer.LIVE_POLITE` (exact Godot 4.7.1 enum constant; **never** removed
  Godot 4.6 `DisplayServer.AccessibilityLiveMode`, per `docs/engine-reference/godot/breaking-changes.md:21` &
  `ADR-0010`), and every known place's Great Project summary and jump action is exposed in text inside the `Places`
  panel (`P`) and `ProvinceWindow` (`P3 Works`) for non-visual parity with the custom-drawn map.

---

## Tuning Knobs

Approved by the user 2026-11-21.

**Player settings**

| Setting | Range | Default |
|---|---|---|
| UI scale | 75–150 %, capped per window (Scaling rule) | 100 % |
| Tooltip delay (`tooltip_delay`) | 0–2 s | 0.3 s |
| Tooltip lock | any of: timer, middle-click, click | all three |
| Tooltip lock delay (`tooltip_lock_delay`) | 0.5–3 s | 1 s |
| Tooltip close grace (`tooltip_close_grace`) | 0.3–2 s | 0.3 s |
| Reduced motion | on / off | off |
| Toast duration (`toast_seconds`) | 2–6 s | 3 s |
| Outliner | shown / collapsed | shown |
| Borders (element 13) | on / off, one setting for all saves | on |
| Alerts by kind | on / off per kind (blocking alerts can't be turned off) | all on |
| Colourblind mode | off / red-green | off |
| Brightness (map and art) | slider | default |
| End turn input | single press / press, then confirm (any input); hold (gamepad only) | single press (keyboard and mouse); press, then confirm (gamepad) |
| End turn hold (`end_turn_hold`) | 0.3–1.5 s | 0.6 s |
| Single-letter window hotkeys | on / off (Q and V always stay on) | on |
| Key bindings | every default binding rebindable | as in Platform Adaptation |

**Designer knobs** (a data file such as `assets/data/ui_hud.json`; not yet created)

| Knob | Default | Used in |
|---|---|---|
| `lifespan_warn_share` | 0.10 | Element 10; Low lifespan state |
| `resource_box_width` | 144 px (the cultivation box × `cultivation_box_factor`, 2.25) | Resource box (elements 2, 8, 10, 33–35) |
| `resource_box_width_compact` | 112 px (the cultivation box × 2.25) | Resource box, compact layout |
| `top_bar_height` | 56 px | Z1 (one row, the carved strip) |
| `top_bar_icon` | 32 px | Resource box icons (the season icon in the cartouche 28 px) |
| `alert_row_height` | 40 px | Z1a (element 1) |
| `alert_row_gap` | 6 px | Z1a's gap below the strip |
| `cartouche_overhang` | 12 px | Element 3's frame below the strip (Z2 starts below it) |
| `zoom_max_px` | 18 (screen px per tile) | Map zoom: the deepest zoom |
| `zoom_step` | 1.25 (× a wheel notch or key press) | Map zoom |
| `zoom_friction` / `zoom_speed_max` | 8 per s / 6 (log per s) | Map zoom: momentum |
| `glide_seconds` | 0.45 s | Map zoom: jumps (ease-in-out) |
| `pan_speed` / `pan_accel` / `pan_friction` / `fling_max` | 900 px per s / 6 per s / 6 per s / 2400 px per s | Map zoom: pan inertia and held arrows (the model in Map zoom) |
| `near_from_px` / `near_to_px` | 6.6 / 9.6 (screen px per tile) | Map zoom: the transition band |
| `region_zoom_px` | 12 (screen px per tile) | Map zoom: a Places panel click |
| `political_alpha` | 0.35 | The political map's tint |
| `sect_colours`, `sect_colours_cb` | one colour per great sect, keyed by the sect's authored key (ui_hud.json; each approved from a screenshot, the second in the red-green mode) | The political map |
| `realm_name_px` | 18–40 | Great sects' names at continent zoom |
| `province_from_fit` / `province_full_fit` | 1.15 / 1.7 (× the fit) | Province lines: where they start and finish fading in |
| `border_px` / `border_alpha` | 1.4 px / 0.8 | Every border line's width and ink (one thickness for all three kinds) |
| `border_double_gap` | 3 px | Country (holder) border: the gap between its two strokes |
| `border_dash` / `border_dash_dot` | [9, 5] / [9, 4, 1.6, 4] px | Region and province line patterns (on, off ...) |
| `boxes_icon_below` | 0 = off (step 5 never applies); a layout width in px turns it on | Visual Budget drop order step 5 |
| `resource_box_icon_width` | 48 px | Visual Budget drop order step 5 (icon-only boxes) |
| `alerts_shown_max_compact` | 4 | Visual Budget drop order (compact layout) |
| `chrome_share_max` | 0.15 | Visual Budget |
| `chrome_share_max_compact` | 0.20 | Visual Budget (compact layout) |
| `panel_share_max` | 0.45 | Visual Budget |
| `panel_share_max_compact` | 0.50 | Visual Budget (compact layout) |
| `centre_width_max` | 0.40 | Visual Budget |
| `alerts_shown_max` | 8 | Visual Budget; Feedback |
| `compact_below` | 1600×900 | Visual Budget drop order |
| `resolve_notice_delay` | 0.3 s | Season resolving state |
| `banner_seconds` | 2.5 s | Feedback (breakthrough banner) |
| `edge_margin` | 16 px | Layout Zones (safe zone) |
| `end_turn_cooldown` | 0.5 s | The turn (End turn input) |
| `tooltip_depth_max` | 5 | Tooltips |
| `history_max` | 20 | Layout Zones (Z6 window history) |
| `bubble_trip_seasons` | 1 | Map bubbles (how far area bubbles reach) |
| `bubbles_max` | 12 | Map bubbles (area bubbles on screen at once) |
| `motion_fast` | 0.15 s | Panel slide, fades |
| `motion_slow` | 0.5 s | Cultivation box progress fill |
| `refusal_seconds` | 2 s | Feedback (refusal) |
| `reminder_escalate_seasons` | 2 | The turn (reminders) |
| `gp_emblem_px` | 28 px (32 px on high-rank seats/cities, `≥ 32×32` layout hit box) | Element 36: far-map borderless Style-G woodblock Great Project landmark symbol size (`res://assets/map/symbols/gp_<kind>.png`) |
| `gp_emblem_fade_from_px` / `gp_emblem_fade_to_px` | 6.6 / 9.6 (screen px per tile, matched to `near_from_px` / `near_to_px`) | Element 36: paper-to-relief zoom band where far-map landmark symbols cross-fade out (interactive at weight `≥ 0.5`) |
| `gp_banner_seconds` | 4.5 s (pauses on hover) | Feedback: non-blocking Great Project completion / player-Patron setback news banner duration |

---

## Acceptance Criteria

Rewritten 2026-11-22 after the full design review (items 7 and 8). Each criterion carries its evidence: `[GdUnit]` an
automated test, `[Screenshot]` a retained screenshot in `production/qa/evidence/`, `[Manual]` a played check written
up beside the screenshots. Timings are counted in simulated frames at a fixed 1/60 s step (9 frames = 0.15 s, 18 =
0.3 s, 30 = 0.5 s, 36 = 0.6 s, 120 = 2 s, 150 = 2.5 s, 180 = 3 s), with ±1 frame except where a criterion names an
exact boundary; "appears" means `visible` becomes true. Rows marked `[GdUnit]` drive input through simulated events and an injected clock.

**Layout and scaling**
- [ ] `[Screenshot]` At 1920×1080 on the bare map, all 13 Must Show elements are visible (elements 2, 3, 4, 5, 7, 8,
      10, 14, 15, 17, 30, 33, 34).
- [ ] `[GdUnit]` Each resource box keeps its rectangle when its number changes from 1 to 1,000,000 (the neighbours do
      not move, and 1,000,000 shows as "1.0M" inside the box with the full number in its tooltip); the sect
      contribution box appears on joining a sect and disappears on leaving, and no other box moves either time; adding
      or removing alerts moves no box.
- [ ] `[GdUnit]` After End turn each box's change equals the value right after the resolution minus the value right
      before End turn, and a purchase during the season changes the number but not the change; a five-season
      closed door shows the whole command's change; after loading a save or a succession no change shows until the next
      End turn.
- [ ] `[GdUnit]` The Borders toggle is on in a new game, draws region borders in every map mode, is saved as a
      setting, is reachable with Tab in Z4 and stays a button when the map modes fold into a dropdown.
- [ ] `[GdUnit]` On a full screen, Enter or a click on a box opens no window; Q opens its tooltip.
- [ ] `[GdUnit]` At 1280×720, in English and in Vietnamese, the measured widths of the Z1 children (the boxes and
      dividers, the date cartouche, wiki and menu, gaps) sum to at most the bar's width; and with `boxes_icon_below` set to a
      test value (1,360) at 1280×720 the rating and renown boxes show icon and mark only, at `resource_box_icon_width`.
- [ ] `[GdUnit]` The lifespan box turns amber with an hourglass mark at `lifespan_warn_share` and its accessible name adds
      "little lifespan left", announced once; a provisional rating shows "~1,512" and reads "Rating about 1,512,
      provisional"; renown shows "—" and reads "Renown: not tracked yet"; with `boxes_icon_below` set to 1,360 at
      1280×720 the rating and renown boxes hide their number and keep it in the accessible name; the "+N !" and "+N" icons are reached with Tab
      in Z1a and Q opens their list; on a full screen the Z1a alert row shows centred on the viewport, an event alert opens its card as an overlay, and a
      panel alert opens nothing (tooltip only).
- [ ] `[GdUnit]` A box shows 99,999 as "99,999", 100,000 as "100k", 999,999 as "999k" and 1,000,000 as "1.0M"; in Vietnamese 1,250,000 shows as "1,2M" and
      1,240 as "1.240" (numbers follow the language).
- [ ] `[GdUnit]` A box's change shows ▲ with a + sign for a gain, ▼ with a − sign for a loss and no mark for no change;
      the lifespan box shows no change mark for a season that only passed, and ▲ for a breakthrough's gain.
- [ ] `[GdUnit]` The cultivation box's rate equals the rate-per-season Breakdown's total at the current place, and it
      changes after a move to a place of different density or match.
- [ ] `[GdUnit]` Enter (or a click) on each box opens its window (inventory, character sheet, rankings, sect), and Q
      opens its tooltip; its accessible name reads resource, number and change.
- [ ] `[Screenshot]` At 1280×720 (compact) and 1920×1080, Z1 holds all six boxes with their icons, the date cartouche
      with the season's icon, wiki and menu with no overlap or clipping, the compact boxes showing the change mark only,
      and the alert row sits below the bar, clear of Z6 and Z2.
- [ ] `[GdUnit]` At 1920×1080 on the bare map, the union of the Z1–Z5 rectangles covers at most `chrome_share_max`
      (15 %) of the viewport, both with no alert open and with Z1a at its widest (8 alerts plus both fold icons).
- [ ] `[GdUnit]` At 1280×720 and at 2560×1080 (21:9), every HUD control's rectangle lies inside the layout area
      inset by `edge_margin` (16 layout pixels), and the compact drop order applies at 1280×720.
- [ ] `[GdUnit]` The compact layout applies at a layout area of 1599×900 and 1600×899, and not at 1600×900.
- [ ] `[GdUnit]` `[Screenshot]` In a `1280×720` window at `100 %` UI scale, HUD and panel typography follows
      `design/art/art-bible.md` §7.11's recommended type scale (`11–28 px`, body typically `14–16 px`, micro-labels/badges
      `11–13 px` — retiring the old `14/16 px` hard floor per 2026-12-01 ruling), scales cleanly across `75–150 %`
      `UiScale` + automatic scaling above `1080p`, and maintains `>= 4.5:1` contrast and visual legibility at `1280×720`
      and `1920×1080`.
- [ ] `[GdUnit]` The UI scale cap (rounded down) is 150 % at 1920×1080, 2560×1440, 3840×2160, 1920×1200 and
      2560×1080; 100 % at 1280×720 and 1280×1600; 106 % at 1366×768; at each cap the layout area is at least
      1280×720.
- [ ] `[GdUnit]` Resizing from 2560×1440 at a 150 % setting to 1366×768 gives an effective 106 % and keeps the saved
      150 %.
- [ ] `[Screenshot]` At 2560×1440 and 100 % UI scale, every element is 1.33× (±0.01) its 1080p size and the layout is
      intact.
- [ ] `[GdUnit]` The slider cannot go past the window's cap and shows the cap with its reason.
- [ ] `[GdUnit]` The window's minimum size is 1280×720.
- [ ] `[GdUnit]` In the compact layout at 1280×720, the union of the Z1–Z5 rectangles covers at most
      `chrome_share_max_compact` (20 %).
- [ ] `[GdUnit]` With a panel open, the union of the HUD rectangles covers at most `panel_share_max` (45 %); Z6 does
      not intersect Z3; Z7 does not intersect Z1, Z2, Z3, Z4, Z5 or Z6. At 1280×720 the compact budget
      `panel_share_max_compact` (50 %) holds.
- [ ] `[GdUnit]` Z7 is never wider than `centre_width_max` (40 %) of the viewport.
- [ ] `[GdUnit]` The `tallest_event_card` fixture (the longest Vietnamese event text with 4 options) scrolls inside the
      Z7 height cap, with its options pinned, at 1280×720, 1920×1080 and 2560×1080.
- [ ] `[GdUnit]` With the `tallest_event_card` fixture open, Z7 does not intersect Z3, Z4 or Z5 at those sizes.

**The turn**
- [ ] `[GdUnit]` With an event pending, End turn reads "Event waiting: <title>", a click opens the card, and Enter
      does not end the turn.
- [ ] `[GdUnit]` With another button, a Places row, a list, a slider or a text field focused, Enter is used there and
      does not end the turn. With a place focused on the map, Enter opens its panel; with a bubble focused, Enter acts
      like a click on it. With nothing, a read-only label, the map with no place or bubble focused, or End turn focused,
      a held Enter ends exactly one turn.
- [ ] `[GdUnit]` A click on End turn, Enter and the `end_turn` action give the same result in every input mode, and
      each is refused while any gate inhibitor holds (full screen, fight, game menu, Z7 window including the summary,
      resolving, post-turn sequence, cooldown, multi-season command, blocking event, Check focus, preview computing).
- [ ] `[GdUnit]` An End turn within `end_turn_cooldown` (30 frames) after the last inhibitor cleared is refused; one
      at 30 frames is accepted.
- [ ] `[GdUnit]` While the banner of the previous turn shows, End turn is refused.
- [ ] `[GdUnit]` With the summary open, Enter closes it and does not end the turn; a second Enter ends the turn.
- [ ] `[GdUnit]` "Press, then confirm": the first press shows "Confirm end turn"; a second press ends the turn; Esc, a
      click on another control, a window key or focus leaving End turn cancels it; after 10 minutes of simulated time
      it is still armed.
- [ ] `[GdUnit]` Gamepad hold: holding Start for `end_turn_hold` (36 frames) ends the turn and fills the ring;
      releasing at 35 frames ends no turn; a card opening mid-hold cancels it.
- [ ] `[GdUnit]` Input that arrives while a season resolves is discarded, except Stop. When the summary opens it has
      focus; with two queued events, closing the summary moves focus to "1 of 2", and only after the last queued
      window closes does focus return to the control focused before End turn.
- [ ] `[GdUnit]` While a blocking event waits (and while its card is minimised), equipping, using a pill, spending Đạo
      Đồ points, changing technique slots, the formation editor, trading, verbs that change a person, planting,
      harvesting, a free brew and abode changes are refused with a reason and a lock mark; opening windows, the wiki
      and the focus selector still works; once the event is answered, all of them work again.
- [ ] `[GdUnit]` After a brewing season, the next season starts on Brew; if no recipe can be brewed, it starts on
      Cultivate and the selector says so.
- [ ] `[GdUnit]` When the carried-over focus's risk band rises above its baseline, End turn reads "Check focus:
      <reason>"; confirming in the comparison sets the new baseline, does not end the turn, and the next season does not
      ask again unless the band rises further. The baseline survives a save and reload.
- [ ] `[GdUnit]` Ending a season on a focus sets its baseline to that season's band: a band that falls from high to low
      and rises to medium asks again.
- [ ] `[GdUnit]` After the fallback to Cultivate, Cultivate's baseline is its current band; succession clears every
      baseline and the bottleneck and lifespan flags.
- [ ] `[GdUnit]` A free action that raises the focus's fight odds into a higher band makes End turn read "Check
      focus" when pressed.
- [ ] `[GdUnit]` Reaching the bottleneck asks once; the following seasons at the same bottleneck do not ask, also
      after a save and reload.
- [ ] `[GdUnit]` A reminder ignored for `reminder_escalate_seasons` (2) seasons becomes a "Check focus" stop.
- [ ] `[GdUnit]` `preview(focus, params)` returns the same values when called twice on the same state, and the
      session's random streams are unchanged after it.
- [ ] `[GdUnit]` Equipping and then unequipping an item gives the same preview as before.
- [ ] `[GdUnit]` The preview is identical with and without a hidden secret on the route, and never names a place
      the player does not know.
- [ ] `[GdUnit]` While the preview computes, End turn reads "Checking focus…" and is refused; when the preview is
      ready, no turn has ended.
- [ ] `[GdUnit]` An End turn with a breakthrough and 2 events shows the banner, then the season summary, then
      "1 of 2", then "2 of 2".
- [ ] `[GdUnit]` A death during a season shows the summary, then opens succession.
- [ ] `[GdUnit]` Stop (the button, Esc or B) during a multi-season command, pressed even while a season resolves,
      takes effect at the next season boundary, and the digest opens.
- [ ] `[GdUnit]` A multi-season command stops on each of: a blocking event, a fight, a breakthrough, reaching the
      bottleneck, the lifespan warning, death, health below 50 % (and not at exactly 50 %); an event that needs no
      answer goes into the digest and does not stop it. After "Continue" from a health stop, health below half does
      not stop it again until health has been back at 50 % or more; a later blocking event still stops it.
- [ ] `[GdUnit]` With a breakthrough, the summary opens in the frame after the banner ends (150 frames, or at once if
      the banner is skipped); without one, in the frame after the season finishes resolving (the tick's and the
      rating fights' own time belong to `living-world-tick.md` and `power-rankings.md`).
- [ ] `[GdUnit]` Rebinding End turn to a key already used by another action shows a conflict warning, and the new
      binding is loaded after a restart.
- [ ] `[Manual]` With the gamepad, End turn on Start needs a press then a confirm by default; with "hold" set, a held
      Start; the game menu opens on Select/View.
- [ ] `[GdUnit]` Reloading a save and making the same choices gives the same season.

**Windows, Esc and focus**
- [ ] `[GdUnit]` Esc acts on the focused window first, then the ranked list (Platform Adaptation), one step per press,
      each press consumed. Reachable cases:
      - a pointer-locked tooltip over an open summary (focus in the summary): the first Esc closes the summary, and the
        tooltip closes with it, because its chain closes when its source disappears or a window opens over it;
      - a tooltip opened with Q from a panel control: Esc closes the tooltip and focus returns to the control; Esc
        again closes the panel;
      - an armed "Confirm end turn" with a pointer-locked tooltip open: the first Esc cancels the confirm, the second
        closes the tooltip;
      - a banner with a tooltip open: the first Esc skips the banner;
      - a blocking card with a panel opened over it (focus in the panel): Esc closes the panel and focus returns to the
        card; Esc again minimises the card and the event stays pending;
      - the game menu over a panel: Esc closes the menu;
      - a closed-door run with a panel focused: Esc closes the panel and the run goes on; Esc again stops it;
      - on succession: Esc opens the game menu.
- [ ] `[GdUnit]` Opening a panel with its key moves focus to the panel's first control; closing it returns focus to
      the opener.
- [ ] `[GdUnit]` With a blocking event card open, F6 keeps focus inside the card.
- [ ] `[GdUnit]` Back and forward step through the window history; opening a new window after going back drops the
      forward entries; the history keeps the last `history_max` (20) windows.
- [ ] `[GdUnit]` Opening a Z7 window moves focus into it; closing the last queued Z7 window returns focus to the
      control that had it.
- [ ] `[GdUnit]` A panel starts opening in the frame after its click and finishes in `motion_fast` (0.15 s, 9
      frames); with reduced motion on, it is fully open in the frame after the click.
- [ ] `[GdUnit]` On a full screen (Đạo Đồ, abode, brewing, formation editor, succession) End turn is refused.
- [ ] `[Screenshot]` On a full screen the top bar shows; in a fight or tribulation it is hidden; succession has no back
      button.
- [ ] `[GdUnit]` An event that fires on a full screen opens as an overlay on it, and the full screen keeps its state.
- [ ] `[GdUnit]` Leaving a full screen with uncommitted edits asks keep, discard or cancel.
- [ ] `[Screenshot]` The game menu shows the world seed.

**Notifications**
- [ ] `[GdUnit]` With 10 non-blocking alerts, 8 show plus "+2"; in the compact layout 4 show plus "+6"; with 6 blocking
      and 4 other alerts at 1280×720, the row shows the blocking alerts that fit, a "+N !" icon for the rest of them and
      a "+N" for the others, and its rectangle never intersects Z1, Z2 or an open Z6.
- [ ] `[GdUnit]` A snoozed alert whose condition still holds comes back at the next season.
- [ ] `[GdUnit]` A 4th toast pushes out the oldest; at most 3 show.
- [ ] `[GdUnit]` A refused click shows the refusal beside the control; hovering or focusing the control again, or Q,
      shows it again; it is the control's accessible description.
- [ ] `[GdUnit]` A blocking alert cannot be snoozed.

**Changes after approval, 2026-11-22 (person window)**
- [ ] `[GdUnit]` The focus comparison shows the share-of-season-left line only after a timed free action this season,
      and the expected gain and distance scale by it; a 1-season Travel with 75 % left is not refused, previews arriving
      a season later, and its lifespan used counts the extra season.
- [ ] `[GdUnit]` The same known state gives the same preview seed; the same state with a different share of the season
      left gives a different seed. A timed free action that pushes a focus's band above its baseline makes the selector
      stop and ask.
- [ ] `[GdUnit]` One number formatter: the Vietnamese UI shows 1.240 and 1,5, the English UI 1,240 and 1.5, checked on
      the Places panel, a HUD readout and a tooltip Breakdown.
- [ ] `[GdUnit]` On a gamepad, X on a focused person opens their window scrolled to the verbs; on a dead person it
      opens at the banner; on a person's name inside a tooltip it opens their verbs while A opens the nested tooltip; X on
      a focused alert still snoozes it.

**Tooltips**
- [ ] `[GdUnit]` A tooltip never appears before `tooltip_delay` (18 frames), and appears within 2 frames after it.
- [ ] `[GdUnit]` Moving the pointer from a source into its unlocked tooltip within `tooltip_close_grace` keeps it
      open; staying off it longer closes it; hovering a highlighted word there opens a second tooltip; a middle click
      locks it.
- [ ] `[GdUnit]` A locked tooltip stays open with the pointer away for 10 minutes of simulated time; it closes on
      Esc, a click outside (which does not reach the control underneath), its source being freed, a season change or
      a window opening over it.
- [ ] `[GdUnit]` Clicking a window button with a tooltip open activates the button and does not lock the tooltip.
- [ ] `[GdUnit]` A 6th level of nesting opens the wiki page instead (`tooltip_depth_max` 5).
- [ ] `[GdUnit]` With the keyboard only: Q (or F2) opens the focused element's tooltip, locked, with focus in it; Tab
      selects a highlighted word and wraps; Enter opens its tooltip; Esc closes the levels one at a time from the top
      and returns focus to the source.
- [ ] `[GdUnit]` With single-letter window hotkeys off, Q and V still work, and F2 and Shift+F10 do the same.
- [ ] `[GdUnit]` Changing the tooltip delay, lock mode and close grace in settings changes the behaviour at once.

**Keyboard, screen reader and accessibility**
- [ ] `[Manual]` With the keyboard only, the player travels to a known place through the Places panel (P, select a
      row, Travel here, confirm in the focus comparison, End turn).
- [ ] `[GdUnit]` A place the player does not know (`knows_place` false) never appears in the Places panel.
- [ ] `[GdUnit]` Each Places row shows kind, seasons, danger, qi match, holder, known people, market and sect marks,
      price age, the clue flag and its bubble actions; the current place's row offers its free actions as buttons.
- [ ] `[GdUnit]` With a text control as the focus owner, every letter key, Q, V, + and − included, types and opens
      no window; F2 and Shift+F10 still work.
- [ ] `[Manual]` Typing Vietnamese with real Telex (Windows keyboard), Unikey and EVKey into the Places search opens
      no window.
- [ ] `[GdUnit]` With the map focused, the arrow keys pan it and keep the focused place in view.
- [ ] `[GdUnit]` F6 visits Z5, Z3, Z1 (the resource boxes, then the Z1a alerts), Z2, Z4, the map, the open panel and a non-blocking Z7 window in that order, and
      Tab reaches every control inside each.
- [ ] `[Manual]` With NVDA running, every map-screen button is announced with its name and role, and an opened
      tooltip's text, a selected Places row, a new alert and a toast are announced.
- [ ] `[GdUnit]` `[Screenshot]` Text in Z1–Z7 at `1920×1080` and `1280×720` (`100 %` UI scale) conforms to the
      `design/art/art-bible.md` §7.11 recommended type scale (`11–28 px`, body typically `14–16 px`, micro-labels/badges
      `11–13 px` — no hard `14/16 px` floor per 2026-12-01 ruling), grows monotonically with `75–150 %` `UiScale` +
      automatic scaling above `1080p`, and preserves legible Vietnamese diacritics and `>= 4.5:1` contrast.
- [ ] `[Screenshot]` A contrast checker on the screenshot gives at least 4.5:1 for text on its plate (in Z1, on the carved
      strip, sampled at the lightest point of the fret carving under the text) and 3:1 for icons, bars and the focus
      ring, in Z1–Z7.
- [ ] `[GdUnit]` With reduced motion on, no UI tween is running after any state change, and each element shows its
      final value in the same frame (the alert slide-in, the linh thạch tick and flash, the badge pop, the
      breakthrough glow and banner fade, the cultivation box fill, the multi-season progress fill, the hold ring, the
      health and linh lực fades, the band icon fade, the toast fade, the tooltip fade, the map mode cross-fade, the End
      turn glow, the bubble slide and the area bubbles' fade-in, the route draw, the panel slide, the centre window fade).
- [ ] `[Screenshot]` With the red-green colourblind mode on, a Coblis simulation of the map modes and the alert row
      still shows every backup listed in the accessibility doc's colour audit.

**Map bubbles**
- [ ] `[GdUnit]` At continent zoom only the player's bubble and the abode bubble show; at region zoom area bubbles show
      at the current place and at known places within `bubble_trip_seasons` (1 season), and at no place farther.
- [ ] `[GdUnit]` With the `crowded_region` fixture (20 qualifying bubbles at region zoom, 1280×720), at most
      `bubbles_max` (12) show after merging, nearest by route seasons with ties by place id; the current place's
      bubbles are always among them; two at one place that would overlap merge into one with a count.
- [ ] `[GdUnit]` At the current place, clicking a market bubble opens the trade window; clicking an explore bubble opens
      the focus comparison with Explore preselected; the focus is set only on confirm, and no turn ends.
- [ ] `[GdUnit]` Clicking a bubble at another place opens the focus comparison with Travel to <place> preselected, its
      label naming what is there; the focus is set only on confirm, and no turn ends.
- [ ] `[GdUnit]` A people bubble with one person opens their person card; with several, the relationships list
      filtered to that place.
- [ ] `[GdUnit]` A place the player does not know, and a person they do not know, never gets a bubble.
- [ ] `[GdUnit]` A remote **quest** bubble's count reads the player's last-seen data and shows its age; changing the
      world's true state at that place without the player seeing it does not change the bubble. A **people** bubble's
      count equals the number of known living people actually at that place now, and shows no age (2026-11-22).
- [ ] `[GdUnit]` A known person travelling between places counts at the place they left, and their bubble's tooltip
      names them "travelling to <place>"; a pinned person who dies stays in the outliner as "died" until unpinned.
- [ ] `[GdUnit]` An outliner pin shows the person's current place; it changes when they move, with no visit by the
      player.
- [ ] `[GdUnit]` While a blocking event waits, a market bubble shows the lock mark and opens the trade window with its
      buy and sell controls locked; an explore bubble minimises the event card and opens the comparison, and closing the
      comparison restores the card; the locked bubble's accessible name
      gives the reason.
- [ ] `[GdUnit]` With the map focused, Tab visits places nearest first and each place's bubbles after it; Enter on a
      focused bubble acts like a click and does not end the turn.
- [ ] `[GdUnit]` Without a home, there is no abode bubble; with one, it shows at continent and region zoom.
- [ ] `[GdUnit]` During a multi-season command, clicking an area bubble or the abode bubble opens nothing.
- [ ] `[GdUnit]` A bubble under Z1–Z5 or the open Z6 panel is not drawn and does not take a click; every bubble's click
      target is at least 24×24 screen pixels at 75 % UI scale.
- [ ] `[GdUnit]` With reduced motion on, the bubble slide and the area bubbles' fade-in do not animate.
- [ ] `[Manual]` On the gamepad, the map cursor snaps to bubbles and A acts like a click.
- [ ] `[GdUnit]` Clicking the player's bubble opens the character sheet; clicking the abode bubble opens the abode screen.
- [ ] `[Screenshot]` Region zoom with area bubbles, at 1280×720 and 1920×1080.
- [ ] `[GdUnit]` The wheel zooms by `zoom_step` about the cursor (the tile under the cursor stays under it within 1 px);
      the zoom stays within the fit and `zoom_max_px`; at the fit the continent is centred; + and − step about the
      centre and 0 (and the fit button, and R3) returns to the fit; one notch travels `zoom_step` (±3 %) within 0.6 s and
      three notches 0.1 s apart reach a higher speed than one (stepped at a fixed 1/60 s); a glide's speed is near 0 at
      its first and last frames, peaks once in the middle, and the glide ends within `glide_seconds` ±1 frame; a
      wheel notch during a glide ends it; held arrows reach 95 % of `pan_speed` within 0.6 s and stop within 1 s of
      release; a fling stops within 1.5 s, or at once at a continent edge; the zoom stops at the fit and at the
      deepest zoom with no overshoot; with reduced motion on a step, a glide and a fling land at once and an arrow
      press moves 40 px; at
      1920×1080, 2560×1440 and 3840×2160 the deepest zoom draws 18 px per tile (±0.5).
- [ ] `[GdUnit]` In the Terrain mode, below `near_from_px` the drawn layer is the paper map with the political tint
      (weight 1, tint at `political_alpha`); at or above `near_to_px` the relief with place art and no tint (weight 1);
      inside the band both draw, their weights summing to 1 and moving monotonically with the zoom; each row of the
      political map's state table holds (tint, legend, lit button) for Terrain, Sect territory and Qi.
- [ ] `[GdUnit]` Province lines have weight 0 at the fit and at or below `province_from_fit` × the fit, at 1280×720,
      1920×1080 and 3840×2160.
- [ ] `[GdUnit]` Province lines have weight 1 at or above `province_full_fit` × the fit at those sizes.
- [ ] `[GdUnit]` A file line is a province line exactly when both its provinces share a region.
- [ ] `[GdUnit]` Every file line lands in exactly one of the three sets: holder + region + province line counts equal
      the file's line count.
- [ ] `[GdUnit]` The Borders toggle hides region and province lines and never the holder lines.
- [ ] `[GdUnit]` With the provinces file missing, the map loads and draws region and holder lines and no province lines.
- [ ] `[Screenshot]` Provinces at the fit, mid-zoom, the band and region zoom at 1920×1080 (`14-provinces-*`).
- [ ] `[GdUnit]` Inside the band an area bubble or place name with weight below 0.5 takes no click and is not counted
      toward `bubbles_max`; at 0.5 or more it does and is.
- [ ] `[GdUnit]` A Places panel click pans to the place at `region_zoom_px` (12), and keeps a deeper zoom.
- [ ] `[GdUnit]` A great sect's name is not drawn when it does not fit inside its territory; the legend lists every
      great sect with its swatch, and hovering a region at continent zoom shows its name, holder and standing.
- [ ] `[GdUnit]` At continent zoom every region is tinted in its holding great sect's colour (`sects.md` rule 3: every
      region has one), and a holder change (a region changing hands) recolours it at the next refresh without rebuilding the map.
- [ ] `[Screenshot]` Continent zoom with the political map and the great sects' names, the middle of the transition
      band, and region zoom, at 1280×720 and 1920×1080; and the continent zoom again in the red-green mode.

**HUD states**
- [ ] `[Screenshot]` One windowed screenshot per row of HUD States by Gameplay Context (17 rows), named
      `production/qa/evidence/hud/<state>-<width>x<height>.png`, each showing what its row says.

**Great Projects (`#49`) map overlays & chronicle hooks**
- [ ] **AC-HUD-GP-01** `[Screenshot]` `[GdUnit]` *(matches `AC-GP-22` — far-map woodblock symbol visibility, quiet default & zoom band)*
      **GIVEN** `continent_id 39` (*Tử Điện Thành*) advancing `tu_linh_dai_tran` across Stages `1..5` (and Year-0 intact
      Stage `4/4` `continent_id 5` *Thiên Xu Tông*), **WHEN** viewed on the far paper campaign map
      (`< gp_emblem_fade_from_px = 6.6` px/tile), **THEN** zero symbol appears at Stages `1..4`, the borderless Style-G
      woodblock landmark sprite (`res://assets/map/symbols/gp_<kind>.png`, zero rectangular box frame and zero kanji
      badge; tiny `~6 px` cinnabar wax-seal dot at the lower-right foot only when player is `Patron`) appears cleanly on
      the map at Stage `5` (`standing_state == "intact"`), Refinement `+R` is NOT printed on the far map (tooltip and
      `ProvinceWindow` only), the symbol disappears immediately on `standing_state == "unpaid"` or `"damaged"`
      (`effective_stage < N_k`), and fades monotonically across `gp_emblem_fade_from_px..gp_emblem_fade_to_px`
      (hit-tested and clickable iff weight `≥ 0.5`).
- [ ] **AC-HUD-GP-02** `[GdUnit]` `[Screenshot]` *(`ADR-0005`, `ADR-0006` — far-map symbol tooltip & click routing)*
      **GIVEN** intact Stage-`N_k` landmarks on the far map (`continent_id 5`, `21`, `39` at Stage `5` with `R = 2` and
      `patron_ids[player.id] == true`, and unheld `181`), **WHEN** hovering a landmark symbol (or focusing via keyboard
      `Tab` / gamepad snap and pressing `Q` / `F2` or `Y`), **THEN** a lockable `TooltipLayer` card opens via pure-peek
      **`GameQuery.map_great_projects(s) -> Array[Dictionary]`** (sparse over `db.table("great_projects")`, filtered by
      `MapKnowledge.knows_place`) showing English + Hán-Việt project name, `Stage 5/5 +2` (locale-formatted), holder sect
      (or `Unheld`), cinnabar `Patron` seal when applicable, and 1-line Signature Landmark Perk summary with `+40%`
      expansion room and zero clipping; clicking (or pressing `Enter` / gamepad `A`) on the symbol opens `ProvinceWindow`
      scrolled directly to `P3 Works`.
- [ ] **AC-HUD-GP-03** `[Screenshot]` `[GdUnit]` *(matches `AC-GP-22`, `AC-GP-23` — unified Style-G woodblock silhouettes on near map)*
      **GIVEN** all 8/8 Year-0 landmarks (`continent_id 5, 39, 21, 12, 34, 33, 47, 181`) at region zoom
      (`≥ near_to_px = 9.6` px/tile) plus a non-example place advancing a Great Project to Stage `2/3` and an unbuilt
      Stage `0` site, **THEN** every built Great Project (`stage >= 1`) renders its borderless Style-G cream-and-sepia
      woodblock silhouette (`res://assets/map/symbols/gp_<kind>.png`, loaded via `ResourceLoader`) cleanly grounded on
      the place tile with zero dark circular `assets/map/places/stages/*.png` photos and zero floating text pills
      (`Stage X/N`, `||!`, `3s`), Completed & Intact (`stage == N_k`) draws at full grand size (`58–66 px`, warm ivory),
      Partial/Rising (`1 ≤ stage < N_k`) draws at `~82%` in soft muted ivory, Stage `0` / unbuilt reverts cleanly to the
      normal base settlement symbol, and place name banners sit cleanly clear of the silhouette with zero overlap.
- [ ] **AC-HUD-GP-04** `[Screenshot]` `[GdUnit]` *(Style-G near-map standing states, enriched tooltips & Reduced Motion)*
      **GIVEN** near-map places in `work_phase == "building"` (`3` seasons left), `standing_state == "unpaid"` (`2/4`),
      and `standing_state == "damaged"`, **THEN** `unpaid` renders the Style-G silhouette in cool weathered stone
      (`Color(0.76, 0.74, 0.70, 0.88)`), `damaged` renders at `~80%` scale in weathered sepia
      (`Color(0.84, 0.74, 0.68, 0.90)`), zero floating UI pills or circular stage photos appear on the map canvas, and
      hovering each place opens its enriched `TooltipLayer` card reporting full `Stage S/N`, `Building`, `Unpaid`, and
      `Damaged` status; **WHEN** `DisplayServer.accessibility_should_reduce_animation() == 1` OR the in-game Reduced
      Motion setting is enabled, **THEN** zero looping shimmer, aura, lantern, smoke, or spire glow tweens/shaders run on
      monuments (crisp static Style-G silhouettes only) and alert jump camera moves land in 1 frame.
- [ ] **AC-HUD-GP-05** `[GdUnit]` `[Manual]` *(matches `AC-GP-25` — Chronicle news hooks, one-click jump & AccessKit)*
      **GIVEN** a season resolving all 7 `great_project_*` events (`founded`, `stage`, `completed`, `refined`, `setback`,
      `repaired`, `decayed`) across both sect-held/unheld landmarks (`holder_kind != "player"`) and a Phase-2 own-ground
      monument (`holder_kind == "player"`), **WHEN** inspecting the Season Summary, News Log, and Z1a alert row and
      switching locale mid-save (`vi ↔ en ↔ zh_CN`), **THEN** every entry renders cleanly via `loc.t` + typed
      `text_params` with zero raw key strings, `great_project_completed` and player-Patron `great_project_setback` emit a
      non-blocking Z1a alert + news banner with audio cues (`sfx_gp_stage_complete`, `sfx_gp_setback`) and
      **`Control.accessibility_live = AccessibilityServer.LIVE_POLITE`** (zero removed `DisplayServer.AccessibilityLiveMode`),
      and clicking the jump action routes by `holder_kind` — opening **`AbodeScreen` scrolled to `Monument`
      (`jump_to("monument")`)** when `holder_kind == "player"`, or gliding the camera to `place_id` at `region_zoom_px`
      (`12`) and opening **`ProvinceWindow` scrolled to `P3 Works` focusing `focus_place_id`** for all sect-held and
      unheld landmarks.
- [ ] **AC-HUD-GP-06** `[GdUnit]` `[Manual]` *(keyboard, gamepad, screen-reader parity & Visual Budget)*
      **GIVEN** the map at `1280×720` and `1920×1080` across `75–150 %` `UiScale`, **THEN** elements 36–37 add `0 %` to
      Z1–Z5 `chrome_share_max`, far-map symbols occluded by Z1–Z5 or an open Z6 panel take no click, every clickable far-map
      symbol keeps a `≥ 24×24` screen-px hit target at `75 %` `UiScale`, keyboard `Tab`/`Enter`/`Q` and gamepad
      snap/`A`/`Y` reach visible landmarks, and every known place's Great Project summary and jump action is exposed in text
      inside the `Places` panel (`P`) for screen readers.

---

## Revision: weak-point pass (2026-11-24)

From `production/plans/ui-weakpoints-2026-11-24.md` (#7, #8, #9): Z1's date cartouche grows with its text, so it is
never cut by the wiki button; the wiki and menu buttons are 40 px, as big as a resource socket. Z2's window buttons carry
their painted medallion (ui_windows.json `icon`) left of the label; the column is 180 px. Buttons and map modes not
built yet (Quests, News; the Sect, Qi and Prices map modes) are hidden in play and shown with `--show-unbuilt`. The
greybox note is gone; a 14 px "Dev: rating fights off for this run." shows only in such runs.

The cultivation box's progress strip is 6 px with a brass rim, readable at 0 %. Dropdown lists (PopupMenu) are a rosewood
panel with a brass rim and bone text, a brass wash on the hovered item (RosewoodTheme). Map: a great sect's name shrinks
until it clears the names already drawn; on the far paper map the place diamonds are sized and faded by rank
(greybox.map_zoom marker_rank_scale / marker_rank_alpha), easing to one size on the relief.

## Open Questions

- **Great Projects (`#49`) far-map symbol art & Refinement pip (2026-12-02, synced with `great-projects.md` OQs #2 & #4):**
  All 8/8 Year-0 landmarks (`5, 39, 21, 12, 34, 33, 47, 181`) and 2 Stage-0 examples (`145, 4`) ship 35 painted
  near-map diorama stage sprites in `assets/map/places/stages/manifest.json`, and all 10 borderless Style-G woodblock
  far-map landmark symbols (`assets/map/symbols/gp_<kind>.png`, `128×128` RGBA matching `great_seat.png`) are installed
  with zero floating boxes or near-map pills. Confirm in Phase D visual review whether Refined monuments (`R ≥ 3`) stay
  completely quiet on the far map (current default: woodblock symbol only, `+R` in tooltip and `ProvinceWindow`) or gain
  a subtle brass pip.
- **Resource box data (2026-11-23):** `GameQuery.resources` gives the rate here, the power number and contribution (ADR-0006); the season changes come from the HUD's End-turn baseline (Resource box). **Renown** has no sources or season rule in `character-stats.md` yet (the GDD session's), so its box shows "—" until it does. The icons for the six boxes are new art (art bible 7.13).

- Player journey map not yet created. Author it from the template at `.claude/docs/templates/player-journey.md` to
  establish player context for this screen.
- **Art Bible §1–4 & §7 (resolved):** `design/art/art-bible.md` §1–4 (Rosewood Campaign Table identity, mood, shape, colour) and §7 (including §7.11 type scale updated 2026-12-01) are now authored and approved; this spec defines HUD zones and behaviour anchored to that approved look.
- `sects.md` and `npc-traits.md` have no UI Requirements section; the user confirmed both need screens (a sect screen;
  an NPC screen showing traits). `npc-traits-catalogue.md` content goes to the in-game wiki.
- **Time & Turn GDD (authored & approved):** `design/gdd/time-and-turn.md` (`#4`) now exists and is approved alongside
  `living-world-tick.md`. **The session code** turn-split dependency (splitting choosing the focus from ending the turn
  rather than passing the season inside each timed action in `game_session.gd` `_pass_season`) remains tracked in build
  stories. Capability #10's second brew becomes a free extra brew.
- **Dismissing an alert:** resolved 2026-11-22: dismissing snoozes an alert until next season while its condition
  still holds.
- **Map modes and the outliner:** the final list of map modes; whether the outliner has a pin limit.
- **Gamepad per full screen:** how much gamepad support each full screen gets is decided in that screen's spec.
- **The look** (palette, frames, fonts) waits on the mood board and the art bible.
- **AccessKit and rich text:** can AccessKit read nested tooltips built from `RichTextLabel` meta links? NOT
  SOURCEABLE from `docs/engine-reference/godot/`; the focusable word buttons and "Open in wiki" (Tooltips) are the
  fallback. Check in the greybox.
- **Carried into the build stories** (user decision 2026-11-22: settled while building, not by more spec rounds; from
  the full re-review):
  - acceptance criteria for the remaining untested rules (tooltip placement and strips at 150 %, hold and cooldown
    feedback, every default-focus trigger, the preview fields, the multi-season dialog contents);
  - screen-reader live-region tiers (assertive for refusals, blocking alerts, "Check focus" and death; polite for
    toasts; none for value ticks), coalescing after End turn, and a status-readout hotkey;
  - the full screenshot list per screen touched (Places panel, event card, summary, confirm dialog, save failed, alert
    row with "+N", toasts and refusals, a 3-level tooltip, the compact layout), taken windowed per
    `.claude/docs/run-and-observe.md`;
  - reminders against autopilot play (urgent versus idle reminders on the End turn pip);
  - an interim table of free versus focus actions, with the rule that free actions never advance the clock or use
    lifespan;
  - history entries store a window kind and subject id (a dead or forgotten subject shows a note instead); outliner
    pins at succession and for dead or finished subjects;
  - the `_pass_season` news overwrite (`out.news` is replaced after the abode and works lines are added), a code bug
    for `production/todo.md`;
  - from re-review 4 (deferred by the reviewer): the "can kill" measure (per season or per run); a clearing rule for
    reminder stops and their counter during multi-season commands; re-checking the band each season of a run; the
    lock list as an allow-list (dropping, selling, learning manuals, quests, costed verbs); saving during a blocking
    event; "Travel here" opening the comparison; element 29's form at 40 % width (scrolling, pinned header, screen
    reader and gamepad forms); tooltip lock details (chain granularity, a click on a locked chain's source, middle
    click versus middle-drag pan, a first click swallowed by a locked tooltip); the preview compute model (snapshot,
    worker or sliced; cancelling a stale run); panel-opener focus after mouse opens (restore focus only after a
    keyboard or gamepad open); announcements for discarded input, the latched Stop, the cooldown refusal, "…" and the
    armed state; lock marks for screen readers; Z7 scroll keys; hit-target
    checks for inline link buttons; more colour-only cues (the lit mode button, greyed foci, the clue area, the End turn
    glow); rebind capture rules; toast and banner timing against WCAG 2.2.1; the F6 ring on full screens; screen-reader
    criteria for the event card, summary, confirm dialog and comparison; one injected clock for timed criteria;
    integer or epsilon scale maths tested as a pure function (with an off-grid case such as 2000×1125); restating the
    focus ring after a mouse click as a goal to verify (4.6 dual focus); `is_echo()` for key repeat; a 1366×768 laptop
    and the 1280×720 window; splitting bundled criteria; criteria for `refusal_seconds`, `toast_seconds`,
    `resolve_notice_delay`, `lifespan_warn_share`, death in a fight or event, blocked-label precedence and preview
    cache invalidation; risk-band thresholds in the knobs table; the preview using actual stats versus the
    one-season-late power number.
- **Build notes from the engine review** (godot-specialist, re-review 3; NOT SOURCEABLE from
  `docs/engine-reference/godot/`, so each is checked in the greybox, not decided here):
  - scaling: drive the root window's content scale factor from code on each resize, with the `canvas_items` stretch
    mode, fractional scaling and a 1280×720 minimum size. Corrected 2026-11-22 after the greybox measurement (user
    approved): the content scale size is set to the window's own size on each resize, not left unset, because unset
    makes Godot stretch from the project's default 1152×648 (`production/qa/evidence/hud-greybox/README.md`);
  - tooltip bodies as a flowing container of labels and flat underlined link buttons (a `RichTextLabel` cannot hold
    focusable controls); sources leave Godot's own `tooltip_text` empty; the pointer grace uses rectangle tests;
  - one Esc router node that marks the input handled; `focus_next` / `focus_previous` on zone-edge controls for F6;
  - re-check Enter and focus after clicks given the 4.6+ dual-focus changes, and the focus-ring theme;
  - time the gamepad hold with `Time.get_ticks_msec()`; key repeat is handled by the gate's cooldown and busy flag;
  - if the season resolves on the main thread, show "The world turns…" first and wait two frames before resolving;
  - the gamepad menu on `JOY_BUTTON_BACK`; check Steam Input's remaps and 4.7's mouse and keyboard device IDs.
- **Fonts:** a font that covers Vietnamese diacritics at 14–16 px is still to choose (art bible typography); Godot 4.7
  changed the dynamic-font hinting default, so small-text sharpness must be re-checked on the first build
  (godot-specialist).
- **Dependencies on other work** (named here, owned elsewhere; full design review item 14):
  - what can be done at a place, from what the player knows (Map bubbles);
  - a shared Breakdown format that every tooltip and panel reads;
  - an alerts model: who raises and clears each alert, and the snooze state saved with the game;
  - outliner pins saved with the game; an NPC whose current place is not in the data shows "unknown";
  - the season running off the main thread or one step at a time, so "The world turns…" and multi-season progress
    can draw (today the tick is synchronous); the one-season-late rating rule (`power-rankings.md` rule 13,
    2026-11-22) removes the largest wait;
  - the custom tooltip layer, the scaling approach and the motion helper (each likely an ADR).
- **Pattern library (resolved):** `design/ux/interaction-patterns.md` now exists and is approved, documenting all 7
  original HUD patterns (nested lockable tooltip, alert row, side panel with history, toast, refusal note, End turn
  blocker, season focus selector) alongside the shared panel and full-screen patterns.
- **Screens outside the HUD:** the new-game, origin list, build progress and save list screens (world-generation.md,
  codex-karmic-carryover.md) need their own specs.
