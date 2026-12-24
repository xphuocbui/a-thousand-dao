# R2-09: windows, overlays, drawer width, l10n and TS-to-Rust command wire

- **Reviewer:** Opus 5.6 (high), read-only
- **Snapshot:** working tree on `57d19570b`, uncommitted Wave 8 edits, lines read 2026-12-24 19:03-19:12 WEST. The tree was being edited by other agents, so re-locate by symbol if a line has moved.
- **Method:** static reading only, tracing TS dispatch -> `host_commands.rs` -> `actions/*` -> `views/*`. No build, test or live run. "Fix present" means the code reads correctly end to end, not that it was seen working.
- **Paths:** `UI` = `v2/apps/web/src/ui`, `S` = `v2/crates/sim-session/src`, `W` = `v2/crates/sim-world/src`.

## Verdict: FAIL (4 P0, 22 P1)

Most round-1 wiring fixes are present. Four P0s remain: player events never reach the player, perks can never be claimed, the now-working market trades the wrong goods at the wrong price, and imported v1 saves cannot take a turn.

## P0

### P0-1 (W-41, OPEN): player events are generated but never shown
- `v2/crates/sim-story/src/events/pulse.rs:219-255`: `deliver_player_event` writes choice events only to `db.world.extras["pending_event"]`.
- `S/views/lifecycle.rs:419` (`build_pending_modal`) and `S/ticker/helpers.rs:599` (`detect_blocker`) read only `session.pending_event`. Nothing copies one to the other. The only reader of the extras copy is `S/actions/story.rs:32-45`, when a choice is resolved.
- **Effect:** no event modal and no pause. `has_pending_event_in_world` (`pulse.rs:98`) then blocks every later pulse, so the player gets no more choice events.
- **Fix:** after the season step, move the inner `event` object of `extras["pending_event"]` (it is stored in a wrapper, see `S/actions/story.rs:40-42`) into `session.pending_event` and clear the extras key. Do this before `detect_blocker` runs. Add a test that ticks until an event is stored, then asserts `pending_modal.has_pending`, resolves it, and asserts a second event can arrive.

### P0-2 (W-02, REGRESSED): perks can never be claimed
- `S/views/lifecycle.rs:481-493` emits one card per queued *offer* and never expands `PerkOffer.options`. `PerkOffer` has `offer_id`, not `id` (`v2/crates/sim-story/src/events/mercy_perk.rs:41-47`), so the card id is always `perk_{i}`.
- The UI now disables Claim for exactly those ids: `UI/overlays/PerkPickerOverlay.tsx:213,278` and `UI/overlays/EventDialogueModal.tsx:517`.
- The Rust fallback that maps `perk_{i}` to an option (`S/actions/story.rs:400-405`) is therefore unreachable from the UI.
- **Fix:** build one `PerkOfferDto` per entry of `pending_perk_offer[0].options`, with the real perk id, name, rarity and summary from `GameData`. In `S/actions/story.rs:416` replace `pending_perk_offer.clear()` with removal of the first offer, or queued offers are lost.

### P0-3 (C05 P0-1, PARTIAL, new corruption): market trades at the wrong price and swaps goods
- **Price:** `S/actions/economy.rs:53-54` passes `unit_base_value = 10.0` for every good. `W/economy/market_ops.rs:249-293` uses that whenever it is above 0. The view prices goods with `market_good_base_value` (`S/views/world.rs:517,657`), so a good shown at 2,600 LT costs about 10.
- **Bought goods:** `UI/windows/market/route.tsx:189-197` sends a class id. `grant_bought_items` (`market_ops.rs:450-507`) creates an item whose `template_id` and `name` are the class id (`herb1`), not the chosen herb. It cannot be planted or used in a recipe.
- **Sold goods:** `UI/windows/market/MarketSellTab.tsx:80-83,174` also sends a class id, so Rust sells the first owned item of that class (`market_ops.rs:354-384`), which may be a different and more valuable one. It pays about 10 x p, while "Est. payout" (`:79,167`) shows full item value.
- **Refused goods:** the `known_good` gate (`economy.rs:42-51`) accepts only `classes` keys. Item ids and all `crafted` goods are refused. Pills, artifacts and manuals map to `special1/2` (`market_helpers.ts:129-145`).
- **Fix:** send the pool good id on buy and `item.id` on sell. Let the gate accept owned `i*` ids and `crafted` keys. Pass the good's real base value, and grant the chosen template. Compute the estimate with the same formula as Rust. Test that the shown price equals the ledger change, and that the sold id is the selected id.

### P0-4 (C05 P1-10, OPEN and wider than reported): an imported v1 save is stuck
- v1 stores "no event" as `{}` (the Y200 fixture has `"pending_event":{}`). Import decodes the session as is: `v2/crates/sim-state/src/import_json.rs:149`, then `S/host.rs:129-154`. Nothing turns `{}` into null.
- `S/host_commands.rs:174` then refuses **every turn verb** with `event_waiting`. Leaving a sect (`S/actions/sects.rs:59`), `S/actions/economy.rs:330` and `S/actions/turn_cult.rs:441,682` refuse too, and `S/ticker/helpers.rs:599` reports a blocker.
- `S/views/lifecycle.rs:419` shows a blank "Pending Event" with no choices, so there is no button that could clear it (`UI/overlays/EventDialogueModal.tsx:370`).
- The new `is_empty_pending_event` helper is used only in `S/actions/story.rs`.
- **Fix:** turn `{}` into null for `pending_event`, `pending_mercy`, `pending_meta`, `pending_way_glimpse` and `pending_tribulation_reward` on import. Use the helper at every check above. Add a test that imports the Y200 fixture without editing it and runs one turn verb.

## P1

| # | Finding | Proof | Fix |
|---|---|---|---|
| P1-1 | **Talismans cannot be drawn (new).** Draw and "Inscribe & Seal" send a talisman pattern id to `craft`, which accepts only alchemy recipes. The two id sets do not overlap (checked in data). Always `unknown_recipe`. | `UI/windows/talismans/TalismanArsenalTab.tsx:106-108`, `TalismanDrawCanvas.tsx:307-309`; `S/actions/economy_craft.rs:18-22` | Add a talisman craft branch backed by `crafting_talismans`. |
| P1-2 | **Forge "Craft" always fails (new).** The forge list is built from formation diagrams, whose ids are then sent to alchemy `craft`. Named artifact blueprints are never listed. | `S/views/craft_abode.rs:337`; `UI/windows/refining/RefiningRecipesTab.tsx:245-247` | List artifact blueprints and send `named_forge` or `custom_forge`. |
| P1-3 | **Named forge takes free text as a template id (new).** Typing a masterwork name gives `unknown_named_template`. | `UI/windows/refining/RefiningKilnAndNamedTab.tsx:147-152`; `S/actions/refining.rs:503` | Use a dropdown of known blueprint ids, with the inscription as a separate field. |
| P1-4 | **Two of three multi-season jobs are always refused (W-25, partial).** UI offers `seal_phu_bao, forge_artifact, refine_batch`; Rust accepts `closed_door, retreat_until_ripe, seal_phu_bao`. | `UI/windows/refining/refining_helpers.ts:48-52`; `S/actions/refining_talisman.rs:381-383` | Use the Rust list in the UI. |
| P1-5 | **Multi-season steps cost no world time (new).** Each `multi_step` adds a quarter-year of age and progress but never advances the season or checks `season_time_used`. The UI can reach a finished Phù Bảo in one season; `closed_door` gives unlimited `tu_vi` over the wire. | `S/actions/refining_talisman.rs:433-519` | Advance through the ticker, or refuse when `season_time_used >= 1`. |
| P1-6 | **"Open Cave" always fails (W-06, REGRESSED).** The UI sends a place id; Rust requires `"x,y"`. Always `not_open_wilderness`. | `UI/windows/abode/route.tsx:350-351`; `S/actions/abode_beasts.rs:244-256` | Send the tile from the map context menu. |
| P1-7 | **"Apply plan" always fails (W-09, OPEN).** The UI sends a recipe id; Rust looks it up in `combat_items`. None of the 35 recipe ids is among the 754 combat items. On success it would only store `plant_plan`, which nothing reads. | `UI/windows/abode/AbodePlotsSection.tsx:172-174`; `S/actions/abode_beasts.rs:606-624` | Validate against `items_recipes.recipes` and plant the plots. |
| P1-8 | **Auction view ignores live state (W-19 OPEN, W-18 PARTIAL).** Bid and leader are read from the lot, but live values sit in `live_state`, so they show 0 and "-". The first auction is used whatever its status. Lots are `pending`, so the UI treats lot 0 as live; once it is sold, later lots cannot be bid on. Lot ids are ignored. | `S/views/craft_abode.rs:187-216`; `W/auctions/bidding.rs:304-317`, `bidding_lots.rs:76`; `UI/windows/auction/AuctionLiveStage.tsx:61-65`; `S/actions/economy.rs:181,205` | Add an `auction_id` view param, prefer open auctions, join `live_state`, emit `live` for the current lot, and reject a lot id that is not current. |
| P1-9 | **Barter loads one fixed partner (W-21, OPEN).** The view takes the first 20 living people by id, not those nearby, and always loads the first. Offers need the same place, so most return `not_colocated`. The button quotes 10 LT per item; Rust charges item value. | `S/views/craft_abode.rs:575-617`; `S/actions/world_misc_auction.rs:30`; `UI/windows/barter/route.tsx:317-330,358` | Add `partner_id` to the view request, list people at the player's place, and show the real price. |
| P1-10 | **Character vitals show "-" (C05 P1-3, PARTIAL).** The invented numbers are gone, but the rows the UI reads are never sent: `khi_huyet_max`, `linh_luc_max`, `than_thuc_max`. Stat keys are sorted and cut at 48, which also drops `linh_luc_pct` and `than_thuc_pct`. | `S/views/character.rs:281-296`; `UI/windows/character/CharacterOverviewTab.tsx:91-95` | Push the three derived maxima, `tu_vi_req` and `tu_vi_rate_season` explicitly, and remove `.take(48)`. |
| P1-11 | **Sect levers move wrongly (new).** The UI sends an absolute value +/-0.1; Rust rounds it and adds it as a change. "-" on a dial at 2 sends 1.9, becomes +2, and lands on 4. Also, if the sect still uses its preset dials, the first change saves only that dial, so the others disappear from the view. | `UI/windows/sect/route.tsx:486,495`; `S/actions/sects.rs:391-396`; `W/sects/members.rs:333-339`; `S/views/world.rs:124-148` | Send `-1` or `+1`. Seed `sect.dials` from the archetype preset before the first change. |
| P1-12 | **Tribulation offers rewards that are refused (W-29, OPEN).** The view lists the whole boss pool; the action accepts only `pending.choices`. The default pick is the first of the pool. | `S/views/lifecycle.rs:343-352`; `S/actions/turn_cult_trib.rs:117,225-241`; `UI/windows/tribulation/route.tsx:119-120` | When a reward is pending, build the list from `choices`. |
| P1-13 | **Mercy never names the opponent (W-32, PARTIAL).** The three actions now differ, but the view reads `opponent_id`, `opponent_name` and `fight_id`, which `MercyChoice` lacks. Always "Defeated Foe". | `S/views/lifecycle.rs:462-478` | Resolve from `npc_id` and show `cost_stones`. |
| P1-14 | **The Formation Board does not affect fights (new; consider P0).** Fights add diagram arts only when `diagram.lay` is true, and no v2 command sets it; only an imported save can have it. Lay mode, slot conditions, art guards, prep talismans and the Foreseen and Ambush presets are saved and shown, but no fight code reads them. Every button reports success. | `S/views/fight_compile.rs:408-412` (only fight reader); `S/actions/observer.rs:157-166,214-226,313-328,377-410`; `UI/windows/fight/FormationBoard.tsx:17-19` | Set `lay` when a diagram is chosen. Pass lay mode, conditions, guards, prep and the right preset into the fight build. Test that changing each one changes the compiled fighter. |
| P1-15 | **Storyteller presets do nothing (W-36, OPEN).** The value is stored only, as the UI note says. New Game offers `story, quiet, everything`; the setter does not know `quiet` or `everything`. | `UI/overlays/ObserverJournalOverlay.tsx:235`; `S/actions/observer.rs:11-19,101-128`; `assets/data/observer_mode.json` | Use one id list and wire it into event pacing, or remove the control. |
| P1-16 | **Succession can dead-end (W-33, PARTIAL).** The label is honest now, but with no eligible heir the command returns `no_heir` and there is no rebirth path. | `S/actions/story.rs:660,691` | Add the rebirth path, or send the player to New Game or Observer. |
| P1-17 | **Chinese shows English in secondary windows and overlays (W-40, PARTIAL).** See the l10n section. | `UI/components/panel_styles.ts:39-41,67-76` | Pass `getWindowL10n()` to `trUiText`; add `zh` text, realm names and season names. |
| P1-18 | **Eight commands have no UI (H09 section 3, PARTIAL).** `set_cong_phap_slot`, `meditate_heart_demon`, `set_retreat_wake_prefs`, `atone_sect_expulsion`, `challenge_sect_head`, `claim_sect_succession`, `dispatch_disciple_errand`, `possess_npc`. The tribulation window tells the player to meditate, with no button for it. | `S/actions/mod.rs:154-190`, `S/host_commands.rs:89`; zero references in `v2/apps/web/src` | Add them to Character, Sect and Finder. Heart-demon meditation, technique slots and atonement first. |
| P1-19 | **Economy spreads are always flat (new).** The view reads `price_index` from the market record. The simulation writes it on the *region* record, so every market falls back to 1.0. The Market window's arbitrage banner uses the same data and always shows 0 routes (`UI/windows/market/market_helpers.ts:163-183`). | `S/views/craft_abode.rs:645-649`; `W/economy/world_economy.rs:424-438` | Average `classes[*].p` for the market. |
| P1-20 | **World Legends is mostly fixed text (H09 P1-10, PARTIAL).** One hard-coded era, "Age of Contending Sects", in every world. Legends are the first 40 people by id, sorted afterwards. | `S/views/observer_god.rs:119-144` | Read eras from `sim-story/src/agency/dynamic_ages.rs`; sort before taking 40. |
| P1-21 | **Most rail hotkeys are dead, and three open the wrong window (new).** The global handler knows only `a u f y b v k x e w`, plus `g`, `o` and F1. The rail also advertises C, I, D, P, S, R, J, N and L, none of which opens a window (S and D only pan the map). W and A both pan the map and open World Legends or Abode (`v2/apps/web/src/render/map/map_input.ts:124-131`). V is labelled Provinces but opens Barter; K is labelled Rankings but opens Finder. O is labelled Outliner but opens the Observer Journal (`UI/overlays/ObserverJournalOverlay.tsx:44`). The `hotkey` values in the window routes are registered but never looked up, and they disagree with the rail too. | `UI/shell/WindowIconRail.tsx:26-40`; `UI/shell/ShellWindowHosts.tsx:142-155`; `UI/hud/use_shell_hotkeys.ts:149-161`; `UI/shell/window_registry.ts:74,103-111` | Keep one hotkey table. Drive the rail badges, the global handler and the routes from it. |
| P1-22 | **"Reattune" fails by default (W-24, PARTIAL).** The box is pre-filled with a forge recipe id, which is a formation diagram; Rust needs a combat art id. It returns `unknown_art` unless the player types a valid art id by hand. | `UI/windows/refining/RefiningItemsTab.tsx:46-60`; `S/actions/refining_talisman.rs:152-162` | Replace it with a picker of combat arts. |

## P2

1. `UI/shell/WindowIconRail.tsx:121`: hotkey badge is 9px, the only font below 10px found.
2. `UI/windows/sect/SectActionDialogs.tsx:63-77`: "Desert (-40)" sends the same command as an amicable leave, and the note wrongly says leaving still marks expulsion. Remove the option and the note, or add a flag to the command.
3. `S/actions/story.rs:423-437` with `S/views/story.rs:57-72`: quest boards everywhere are listed, but Accept uses the player's place. The place is not shown, so remote offers fail.
4. `UI/windows/provinces/route.tsx:301,321`: Explore sends a target, but `S/ticker/turn_verbs.rs:101-141` always explores the player's own place.
5. `UI/overlays/PlacesPanelOverlay.tsx:145-148`: falls back to `l0` when no place resolves.
6. `S/actions/refining_talisman.rs:255-264`: `sealing_job` is never set, so "Cancel Sealing Job" can never work. The job is in `extras["multi_job"]`.
7. `S/views/craft_abode.rs:132-152`: `saved_lt` is always 0 and no work level is sent.
8. `UI/windows/abode/AbodePlotsSection.tsx`: "Harvest & Replant" is enabled on empty plots.
9. Beasts: "Reorder" is local only. `reorder_colony` and `set_colony_breed_target` have no UI.
10. `S/actions/story.rs:638-650`: naming a great project has no ownership check.
11. `UI/windows/auction`: "watch" can be set but not cleared, and `watched` is never written on the lot.
12. `UI/overlays/GameMenuOverlay.tsx:550`, `UI/windows/succession/route.tsx:310`: `retire_peacefully` is always `true`.
13. Dao Do Benchmark overwrites the last real fight with its 24 practice fights.
14. `FormationBoard` text is English only.
15. `UI/overlays/game_menu_storage.ts:105-150,164-238`: if a save fails to write to OPFS but fits in localStorage, the next session loads the older OPFS copy, because reads and slot details prefer OPFS. It needs a failed OPFS write and a save small enough for localStorage, so it is rare. On fallback, delete the old OPFS file or compare timestamps.

## Status of round-1 items

### C06 (W-01 to W-41)

| Status | Items |
|---|---|
| **Fix present** | W-01, W-03 (rare stale load, P2-15), W-04, W-05, W-07, W-08 (except P2-8), W-10 (re-build blocked), W-11, W-12, W-13, W-14, W-15, W-16, W-17, W-20 (price label wrong, P1-9), W-22 (custom forge; named forge is P1-3), W-23, W-26, W-27, W-28, W-30, W-31, W-34, W-35, W-37, W-38, W-39 (relic list gone) |
| **Partial** | W-18 (P1-8), W-24 (P1-22), W-25 (P1-4), W-32 (P1-13), W-33 (P1-16), W-40 (P1-17) |
| **Open** | W-41 (P0-1), W-09 (P1-7), W-19 (P1-8), W-21 (P1-9), W-29 (P1-12), W-36 (P1-15) |
| **Regressed** | W-02 (P0-2), W-06 (P1-6; it no longer burns 100 LT, but opening a cave is now impossible) |

F10's listed backend gaps: only **W-30** is closed: `S/actions/abode_beasts.rs:498-509` now uses the province the UI sends (`UI/windows/provinces/route.tsx:337`). `RankingsView` reads real ratings; Wealth, Renown and Beasts are now declared as unbacked. `EconomyDetailView` and `WorldLegendsView` remain wrong (P1-19, P1-20).

### C05

| Status | Items |
|---|---|
| **Fix present** | P0-2 (confirmation, and the server leaves amicably), P1-1, P1-2 (ladder fallback), P1-4 (opens the formation board), P1-5 (opens the fight), P1-6 (`set_observer_mode`), P1-7, P1-9, P1-12, P1-13 (static stock removed; lots section empty), P1-15 (showcase purchase), P1-16, P1-18, P1-21 |
| **Partial** | P0-1 (P0-3 above), P1-3 (P1-10), P1-14 (invented routes gone, but always 0: P1-19), P1-20 (choice offered and saved, never used in a fight: P1-14) |
| **Open** | P1-10 (P0-4); P1-11: no beast hall, enforcement hall, contribution treasury or vassal text found in `UI/windows/sect` |
| **Not re-verified** | P1-8 (member told "no sect"), P1-17 (wiki sorting; tabs now use backend categories), P1-19 (fight figures; now read from playback, not checked one by one) |

### H09

| Status | Items |
|---|---|
| **Fix present** | P0-01, P1-01, P1-04, P1-07, P1-09, P1-13, P1-14, P1-15, P1-17, P1-18 |
| **Partial** | P1-03 (P1-10), P1-08 (three ladders honest but empty), P1-10 (P1-20), P1-16 (one 9px font left), section 3 commands (P1-18) |
| **Not re-verified in full** | P1-02, P1-05, P1-06, P1-11, P1-12 |

## Flagship and general checks

| Check | Result |
|---|---|
| 794px drawer | **Pass by arithmetic.** 0.62 x 1280 = 794 for character, sect, market, wiki, relationships, rankings, codex, quests, beasts, barter. Inventory is 0.60 (768), news 0.58 (742). Windows without an override use 0.33. |
| Tooltips | **Fix present.** A null result becomes "Details unavailable" (`WindowTooltipPortal.tsx`). Cream-on-cream is fixed by ink overrides (`theme/rosewood.css:712-729`). Auto-dismiss was not verified. |
| Chinese, flagship | **Pass.** Every literal call has explicit Chinese: character 78/78, market 87/87, sect 47/47, wiki 13/13. |
| Chinese, elsewhere | **Fail.** See below. |
| Cultivation bar "90%" | Computed from the realm ladder (`CharacterOverviewTab.tsx:66-82`). The exact figure was not checked live. |
| Wiki | **Fix present.** No cut when a category or query is given; 500 cap only on unfiltered browsing. The total sums eight categories. I did not count it against 15,779. Back button works from links. |
| Accented search | **Fix present.** Both sides are folded. |
| Build Seeds and Benchmark | **Present.** Win codes match after lower-casing. |
| Save slots | **Fix present** (`UI/overlays/game_menu_storage.ts:105-238`): slots are listed from disk, new slots never overwrite, and a failed write is reported. One rare stale-load case is P2-15. No autosave was found. |
| `<PlaceholderArt>` | **Zero mounts.** |
| Images | **No broken literal path** in 498 `/assets/` strings. About 50 template-built paths were not resolved on disk. Blur needs a live look. |
| Fonts below 10px | **One** (P2-1). |

### Chinese coverage outside the flagships

Of 997 literal text calls that take a language, 225 have explicit Chinese and 34 are covered by the glossary. Another 115 have a translation in `zh_CN.po` that is never looked up, because `uiText` calls `trUiText` without the store. The other **623 have none and show English**.

Untranslated calls: overlays 163/200, refining 47/53, abode 46/51, inventory 38/50, economy 36/46, beasts 34/40, auction 27/38, provinces 26/34, finder 25/27, tribulation 23/24, succession 23/28, world_legends 23/30, talismans 22/32, barter 19/22, quests 15/24, codex 14/15, news 9/9, rankings 9/9, relationships 9/15.

Passing the store in `uiText` fixes the 115 at once.

## Suggested order

1. P0-4 (small), P0-1 and P0-2 together, then P0-3 and P1-14.
2. Wrong results that report success: P1-5, P1-8, P1-11, P1-19.
3. Buttons that always fail: P1-1 to P1-4, P1-6, P1-7, P1-9, P1-12, P1-22.
4. Add a contract test that sends every id the *views emit* through the matching command, and fails on `unknown_*`, `invalid_*` or `no_recipe`. Checking op names alone would miss most of the failures above.

## Limits

- Nothing was run. P0 and P1 items need a live or unit check after fixing.
- My scan found 143 dispatch sites and misses custom helpers, so I cannot claim that every payload was traced. Formation Board fields were traced into the fight build. Dao Do and other Fight ids were spot-checked only.
